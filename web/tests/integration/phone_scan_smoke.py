import http.cookiejar, json, os, ssl, urllib.request, urllib.error, uuid

# This test creates a store and records. Run only against a disposable isolated database.
if os.environ.get("PHONE_SCAN_DISPOSABLE_TEST") != "yes":
    raise SystemExit("Set PHONE_SCAN_DISPOSABLE_TEST=yes only for an isolated disposable database")
base=os.environ.get('PHONE_SCAN_TEST_BASE', 'http://127.0.0.1:3017').rstrip('/')
if not base.startswith('http://127.0.0.1:'):
    raise SystemExit('Test server must use a loopback HTTP address')
phone_base=os.environ.get('PHONE_SCAN_TEST_PHONE_BASE', base).rstrip('/')
if not (phone_base.startswith('http://127.0.0.1:') or phone_base.startswith('https://127.0.0.1:')):
    raise SystemExit('Phone test server must use loopback')
ca=os.environ.get('PHONE_SCAN_TEST_CA')
def client():
    handlers=[urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar())]
    if ca: handlers.append(urllib.request.HTTPSHandler(context=ssl.create_default_context(cafile=ca)))
    return urllib.request.build_opener(*handlers)
admin=client(); phone=client(); stranger=client()
def post(c,path,data,origin=base,target=base):
    body=json.dumps(data).encode(); headers={'Content-Type':'application/json'}
    if origin: headers['Origin']=origin
    req=urllib.request.Request(target+path,data=body,headers=headers)
    try:
        with c.open(req,timeout=100) as r: return r.status,json.load(r)
    except urllib.error.HTTPError as e: return e.code,json.load(e)
def post_phone(c,data): return post(c,'/api/phone-scan',data,origin=phone_base,target=phone_base)
def expect(label, condition):
    if not condition: raise AssertionError(label)
    print('PASS',label,flush=True)
status, store=post(admin,'/api/auth/signup',{'storeName':'Test isolé','pin':'1234'})
expect('magasin isolé créé',status==200)
status, login=post(admin,'/api/auth/login',{'pin':'1234','storeId':store['storeId']})
expect('connexion propriétaire',status==200)
status, product=post(admin,'/api/products',{'storeId':store['storeId'], 'name':'Produit test', 'internalCode':'TEST-01', 'salePriceMinor':100, 'barcode':'12345678'})
expect('produit de test créé',status==200)
status,_=post(stranger,'/api/phone-scan',{'action':'create'})
expect('création non authentifiée refusée',status==401)
status,_=post(admin,'/api/phone-scan',{'action':'create'},'https://example.invalid')
expect('origine étrangère refusée',status==403)
status, created=post(admin,'/api/phone-scan',{'action':'create'})
expect('session créée',status==200)
other=client()
status, other_store=post(other,'/api/auth/signup',{'storeName':'Autre magasin isolé','pin':'4321'})
expect('deuxième magasin créé',status==200)
status,_=post(other,'/api/auth/login',{'pin':'4321','storeId':other_store['storeId']})
expect('deuxième propriétaire connecté',status==200)
status,_=post(other,'/api/phone-scan',{'action':'status','id':created['id']})
expect('accès inter-magasin refusé',status==404)
status, claimed=post_phone(phone,{'action':'claim','token':created['token'],'name':'Test'})
expect('association reçue',status==200)
status,_=post_phone(stranger,{'action':'claim','token':created['token']})
expect('QR à usage unique',status==400)
event_id=str(uuid.uuid4())
status,_=post_phone(phone,{'action':'scan','id':event_id,'barcode':'12345678'})
expect('scan interdit avant approbation',status==403)
status,_=post(admin,'/api/phone-scan',{'action':'approve','id':created['id'],'code':'999999' if claimed['verificationCode']!='999999' else '000000'})
expect('mauvais code refusé',status==400)
status,_=post(admin,'/api/phone-scan',{'action':'approve','id':created['id'],'code':claimed['verificationCode']})
expect('association confirmée',status==200)
status,event=post_phone(phone,{'action':'scan','id':event_id,'barcode':'12345678'})
expect('scan produit confirmé',status==200 and event['event']['productName'] == 'Produit test' and event['event']['lookupStatus']=='found')
status,event2=post_phone(phone,{'action':'scan','id':event_id,'barcode':'12345678'})
expect('rejeu idempotent',status==200 and event2['event']['id']==event_id)
status,_=post_phone(phone,{'action':'scan','id':event_id,'barcode':'12345679'})
expect('rejeu différent refusé',status==409)
status,state=post(admin,'/api/phone-scan',{'action':'status','id':created['id']})
expect('scan visible sur PC une seule fois',status==200 and len(state['events'])==1)
first_cursor=state['cursor']
for n in range(101):
    status,_=post_phone(phone,{'action':'scan','id':str(uuid.uuid4()),'barcode':str(90000000+n)})
    if status != 200: raise AssertionError('envoi de la page de scans')
status,page1=post(admin,'/api/phone-scan',{'action':'status','id':created['id'],'after':first_cursor})
expect('première page de 100 scans',status==200 and len(page1['events'])==100 and page1['hasMore'])
status,page2=post(admin,'/api/phone-scan',{'action':'status','id':created['id'],'after':page1['cursor']})
expect('reprise du curseur sans perte',status==200 and len(page2['events'])==1 and not page2['hasMore'] and page2['cursor']>page1['cursor'])
status,_=post(admin,'/api/phone-scan',{'action':'status','id':created['id'],'after':-1})
expect('curseur invalide refusé',status==400)
status,_=post(admin,'/api/products',{'storeId':store['storeId'], 'name':'Doublon test', 'internalCode':'TEST-02', 'salePriceMinor':200, 'barcode':'12345678'})
expect('code-barres dupliqué refusé',status==409)
last=page2
status,_=post(admin,'/api/phone-scan',{'action':'revoke','id':created['id']})
expect('liaison révoquée',status==200)
status,_=post_phone(phone,{'action':'scan','id':str(uuid.uuid4()),'barcode':'12345678'})
expect('scan refusé après révocation',status==403)
status,state=post(admin,'/api/phone-scan',{'action':'status','id':created['id'],'after':last['cursor']})
expect('aucun événement supplémentaire après révocation',status==200 and state['cursor']==last['cursor'] and len(state['events'])==0)

status,_=post(admin,'/api/sync/push',{'storeId':store['storeId'],'ops':[]})
expect('ancienne synchronisation refuse sans acquitter',status==503)
