"""Creates records. Run only against a disposable, isolated local database."""
import concurrent.futures, copy, http.cookiejar, json, os, subprocess, urllib.request, urllib.error, uuid
if os.environ.get('TSENAKO_DISPOSABLE_TEST') != 'yes':
    raise SystemExit('Requires TSENAKO_DISPOSABLE_TEST=yes and an isolated database')
base=os.environ.get('TSENAKO_TEST_BASE','http://127.0.0.1:3017').rstrip('/')
if not base.startswith('http://127.0.0.1:'): raise SystemExit('Loopback only')
def client(): return urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
def post(c,path,data,origin=base):
    r=urllib.request.Request(base+path,data=json.dumps(data).encode(),headers={'Content-Type':'application/json','Origin':origin})
    try:
        with c.open(r,timeout=120) as x: return x.status,json.load(x)
    except urllib.error.HTTPError as e: return e.code,json.load(e)
def ok(name,cond):
    if not cond: raise AssertionError(name)
    print('PASS',name,flush=True)
a=client(); other=client(); anon=client()
for path in ['/api/products','/api/cash/accounts','/api/alerts','/api/report/profit','/api/stock/available','/api/backup/sales-csv']:
    try:
        with anon.open(base+path,timeout=30) as response: status=response.status
    except urllib.error.HTTPError as error: status=error.code
    ok('lecture anonyme refusée : '+path,status==401)
status,store=post(a,'/api/auth/signup',{'storeName':'Transactions test','pin':'1234'});ok('magasin',status==200)
status,_=post(a,'/api/auth/login',{'pin':'1234','storeId':store['storeId']});ok('connexion',status==200)
with a.open(base+'/api/cash/accounts',timeout=30) as result: accounts=json.load(result)
cash=next(x for x in accounts if x['accountType']=='cash')
status,_=post(a,'/api/cash/sessions/open',{'cashAccountId':cash['id']});ok('ouverture de caisse',status==200)
status,_=post(a,'/api/cash/sessions/open',{'cashAccountId':cash['id']});ok('ouverture de caisse concurrente refusée',status==409)
status,_=post(anon,'/api/products',{'name':'Intrus','internalCode':'X','salePriceMinor':1});ok('catalogue anonyme refusé',status==401)
status,prod=post(a,'/api/products',{'storeId':store['storeId'],'name':'Produit stock test','internalCode':'STOCK-1','salePriceMinor':1000});ok('produit',status==200)
receipt={'operationId':str(uuid.uuid4()),'productId':prod['id'],'qtyScaled':3000,'costMinor':300,'lot':'LOT-1','expiry':'2099-12-31'}
status,_=post(anon,'/api/receiving',receipt);ok('réception anonyme refusée',status==401)
status,_=post(a,'/api/receiving',receipt,'https://foreign.invalid');ok('origine étrangère refusée',status==401)
status,r=post(a,'/api/receiving',receipt);print('réception :',status,r,flush=True);ok('réception atomique',status==200 and not r.get('duplicate',False))
status,r2=post(a,'/api/receiving',receipt);ok('réception rejouée une fois',status==200 and r2['duplicate'] and r2['id']==r['id'])
status,_=post(a,'/api/receiving',{**receipt,'qtyScaled':4000});ok('réception modifiée refusée',status==409)
status,otherstore=post(other,'/api/auth/signup',{'storeName':'Autre test','pin':'5678'});ok('autre magasin',status==200)
status,_=post(other,'/api/auth/login',{'pin':'5678','storeId':otherstore['storeId']});ok('autre connexion',status==200)
status,_=post(other,'/api/receiving',{**receipt,'operationId':str(uuid.uuid4())});ok('produit autre magasin refusé',status==404)
with other.open(base+'/api/products',timeout=30) as result: other_products=json.load(result)
ok('catalogue inter-magasin isolé',all(p['id'] != prod['id'] for p in other_products))
def sale(op,qty,price=1000):return {'operationId':op,'lines':[{'product':{'id':prod['id'],'salePriceMinor':price},'qty':qty}]}
status,_=post(anon,'/api/sales',sale(str(uuid.uuid4()),1));ok('vente anonyme refusée',status==401)
status,_=post(other,'/api/sales',sale(str(uuid.uuid4()),1));ok('vente inter-magasin refusée',status==404)
status,_=post(a,'/api/sales',sale(str(uuid.uuid4()),1,1));ok('prix client falsifié refusé',status==409)
ids=[str(uuid.uuid4()),str(uuid.uuid4())]
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    outcomes=list(pool.map(lambda i: post(a,'/api/sales',sale(ids[i],2)), range(2)))
ok('stock concurrent non survendu',sorted(x[0] for x in outcomes)==[200,409])
win=next(i for i,x in enumerate(outcomes) if x[0]==200);loser=1-win
container=os.environ.get('TSENAKO_TEST_DB_CONTAINER')
if container:
    sql = f"SELECT s.\"netAmountMinor\", (SELECT count(*) FROM \"SaleLine\" l WHERE l.\"saleId\"=s.id), (SELECT COALESCE(sum(m.\"quantitySignedScaled\"),0) FROM \"StockMovement\" m WHERE m.\"operationId\"=s.\"operationId\"), (SELECT count(*) FROM \"Payment\" p WHERE p.\"saleId\"=s.id), (SELECT count(*) FROM \"CashLedgerEntry\" c WHERE c.\"operationId\"=s.\"operationId\") FROM \"Sale\" s WHERE s.\"operationId\"='{ids[win]}'"
    data=subprocess.check_output(['docker','exec',container,'psql','-U','tester','-d','phone_scan_test','-tA','-F','|','-c',sql],text=True).strip()
    ok('vente persistée avec lignes, stock, paiement et caisse',data=='2000|1|-2000|1|1')
status,replay=post(a,'/api/sales',sale(ids[win],2));ok('vente rejouée idempotente',status==200 and replay['duplicate'] and replay['id']==outcomes[win][1]['id'])
status,_=post(a,'/api/sales',sale(ids[win],1));ok('vente rejouée avec contenu changé refusée',status==409)
status,_=post(a,'/api/sales',sale(ids[loser],2));ok('stock insuffisant sans écriture',status==409)

status,closed=post(a,'/api/cash/sessions/close',{'cashAccountId':cash['id'],'countedBalanceMinor':2000})
ok('clôture avec montant attendu',status==200 and closed['expectedBalanceMinor']==2000 and closed['differenceMinor']==0)
status,_=post(other,'/api/cash/sessions/open',{'cashAccountId':cash['id']});ok('caisse inter-magasin refusée',status==404)
lockclient=client()
status,lockstore=post(lockclient,'/api/auth/signup',{'storeName':'Verrouillage test','pin':'4321'});ok('magasin de verrouillage',status==200)
for _ in range(5):
    status,_=post(lockclient,'/api/auth/login',{'storeId':lockstore['storeId'],'pin':'0000'})
    if status!=401: raise AssertionError('tentative invalide')
status,_=post(lockclient,'/api/auth/login',{'storeId':lockstore['storeId'],'pin':'4321'})
ok('limitation des tentatives persistante',status==429)

# Replaying a copied cookie after logout must not restore the owner session.
stolen=client()
source_jar=next(h.cookiejar for h in a.handlers if isinstance(h, urllib.request.HTTPCookieProcessor))
target_jar=next(h.cookiejar for h in stolen.handlers if isinstance(h, urllib.request.HTTPCookieProcessor))
for cookie in source_jar: target_jar.set_cookie(copy.copy(cookie))
status,created=post(a,'/api/phone-scan',{'action':'create'});ok('session scan avant déconnexion',status==200)
phone=client();status,claimed=post(phone,'/api/phone-scan',{'action':'claim','token':created['token']});ok('téléphone associé',status==200)
status,_=post(a,'/api/phone-scan',{'action':'approve','id':created['id'],'code':claimed['verificationCode']});ok('téléphone confirmé',status==200)
status,_=post(a,'/api/auth/logout',{});ok('déconnexion',status==200)
status,_=post(stolen,'/api/sales',sale(str(uuid.uuid4()),1));ok('cookie copié révoqué',status==401)
status,_=post(phone,'/api/phone-scan',{'action':'scan','id':str(uuid.uuid4()),'barcode':'12345678'});ok('téléphone révoqué à la déconnexion',status==403)
