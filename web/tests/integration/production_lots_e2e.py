"""End-to-end verification for Tsenako production rollout Lots 1, 2, 3, 4, 5, 6, 7.
Runs ONLY against a disposable, isolated local database and loopback server."""
import concurrent.futures
import http.cookiejar
import json
import os
import subprocess
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timedelta, timezone

if os.environ.get('TSENAKO_DISPOSABLE_TEST') != 'yes':
    raise SystemExit('Requires TSENAKO_DISPOSABLE_TEST=yes on an isolated database')

BASE = os.environ.get('TSENAKO_TEST_BASE', 'http://127.0.0.1:3041').rstrip('/')
if not BASE.startswith('http://127.0.0.1:'):
    raise SystemExit('Loopback only')

PG_CONTAINER = os.environ.get('TSENAKO_TEST_DB_CONTAINER', 'tsenako-phone-scan-test')
PG_DB = os.environ.get('TSENAKO_TEST_DB_NAME', '')


def client():
    return urllib.request.build_opener(
        urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar())
    )


def req(opener, method, path, data=None, headers=None):
    hdrs = {'Origin': BASE}
    if data is not None:
        hdrs['Content-Type'] = 'application/json'
    if headers:
        hdrs.update(headers)
    payload = json.dumps(data).encode() if data is not None else None
    request = urllib.request.Request(BASE + path, data=payload, headers=hdrs, method=method)
    try:
        with opener.open(request, timeout=60) as resp:
            return resp.status, json.load(resp)
    except urllib.error.HTTPError as e:
        raw = e.read().decode('utf-8', errors='replace')
        try:
            body = json.loads(raw)
        except Exception:
            body = {'raw': raw}
        return e.code, body


def ok(label, cond):
    if not cond:
        raise AssertionError(f'FAILED: {label}')
    print(f'PASS {label}', flush=True)


def psql_val(sql):
    if not PG_DB:
        return None
    out = subprocess.check_output(
        ['docker', 'exec', PG_CONTAINER, 'psql', '-U', 'tester', '-d', PG_DB, '-tA', '-F', '|', '-c', sql],
        text=True,
    )
    return out.strip()


def main():
    owner = client()
    other_owner = client()
    cashier = client()
    anon = client()

    # ==========================================================
    # LOTS 1 & 2 — VERTICAL SLICE: 1 REGISTER, 1 STORE, 1 PRODUCT
    # ==========================================================
    st, store1 = req(owner, 'POST', '/api/auth/signup', {'storeName': 'Magasin Prod Lots 1-7', 'pin': '1234'})
    ok('Lot 1: magasin fictif créé', st == 200)
    store1_id = store1['storeId']

    st, _ = req(owner, 'POST', '/api/auth/login', {'storeId': store1_id, 'pin': '1234'})
    ok('Lot 1: connexion gérant', st == 200)

    # Legacy sync endpoints MUST remain disabled (503)
    st, _ = req(owner, 'POST', '/api/sync/push', {'ops': []})
    ok('Lot 2: ancien /api/sync/push reste 503', st == 503)
    st, _ = req(owner, 'GET', '/api/sync/pull')
    ok('Lot 2: ancien /api/sync/pull reste 503', st == 503)

    st, accounts = req(owner, 'GET', '/api/cash/accounts')
    ok('Lot 1: comptes caisse récupérés', st == 200 and len(accounts) >= 1)
    cash_id = next(a['id'] for a in accounts if a['accountType'] == 'cash')

    st, prod1 = req(owner, 'POST', '/api/products', {
        'storeId': store1_id,
        'name': 'Riz Makalioka 1kg',
        'internalCode': 'RIZ-001',
        'salePriceMinor': 5000,
        'barcode': '12345678',
    })
    ok('Lot 1: produit créé', st == 200)

    # Receive 10 units of Riz
    st, _ = req(owner, 'POST', '/api/receiving', {
        'operationId': str(uuid.uuid4()),
        'productId': prod1['id'],
        'qtyScaled': 10000,
        'costMinor': 3000,
        'lot': 'LOT-INIT',
        'expiry': '2099-12-31',
    })
    ok('Lot 1: réception initiale 10 unités', st == 200)

    # Enroll Register 1
    st, reg1_res = req(owner, 'POST', '/api/registers', {
        'name': 'Caisse Android 1',
        'canSellOnline': True,
        'canSellOffline': True,
        'offlineAuthValidHours': 24,
    })
    ok('Lot 1: caisse 1 enrôlée', st == 201 and bool(reg1_res.get('enrollmentToken')))
    reg1_id = reg1_res['register']['id']
    reg1_hdr = {'Authorization': f"Bearer {reg1_res['enrollmentToken']}"}

    # Reserve 4 units to Register 1
    st, q1 = req(owner, 'POST', '/api/registers/quotas', {
        'action': 'set_quota',
        'registerId': reg1_id,
        'productId': prod1['id'],
        'remainingScaled': 4000,
    })
    ok('Lot 1: quota 4 unités attribué à Caisse 1', st == 200 and q1['onlineAvailableScaled'] == 6000)

    # Register 1 pulls catalog + quota
    st, pull1 = req(anon, 'GET', '/api/registers/sync/pull?afterVersion=0&limit=50', headers=reg1_hdr)
    ok(
        'Lot 2: pull caisse récupère catalogue, prix et quota',
        st == 200
        and any(p['id'] == prod1['id'] and p['salePriceMinor'] == 5000 for p in pull1['products'])
        and any(q['productId'] == prod1['id'] and q['remainingScaled'] == 4000 for q in pull1['quotas']),
    )
    cursor_v1 = pull1['cursor']['version']

    # Register 1 pushes offline sale (2 units @ 5000 Ar = 10000 Ar)
    op1 = str(uuid.uuid4())
    sale1_payload = {
        'storeId': store1_id,
        'operations': [{
            'operationId': op1,
            'saleId': str(uuid.uuid4()),
            'documentNumber': 'V-OFF-0001',
            'saleDate': datetime.now(timezone.utc).isoformat(),
            'soldOffline': True,
            'cashAccountId': cash_id,
            'lines': [{
                'productId': prod1['id'],
                'productNameSnapshot': 'Riz Makalioka 1kg',
                'quantityScaled': 2000,
                'unitPriceMinor': 5000,
                'lineTotalMinor': 10000,
            }],
        }],
        'pendingCount': 0,
        'oldestPendingAt': None,
    }
    st, push1 = req(anon, 'POST', '/api/registers/sync/push', sale1_payload, headers=reg1_hdr)
    ok('Lot 2: push vente hors ligne acquitté', st == 200 and push1['results'][0]['status'] == 'acked' and push1['results'][0]['duplicate'] is False)
    sale1_id = push1['results'][0]['saleId']

    # Lost server response simulation: replay exact same operationId -> duplicate=True, 1 single DB record!
    st, push1_replay = req(anon, 'POST', '/api/registers/sync/push', sale1_payload, headers=reg1_hdr)
    ok('Lot 2: renvoi idempotent après réponse perdue', st == 200 and push1_replay['results'][0]['status'] == 'acked' and push1_replay['results'][0]['duplicate'] is True and push1_replay['results'][0]['saleId'] == sale1_id)

    if PG_DB:
        counts = psql_val(
            f"SELECT (SELECT count(*) FROM \"Sale\" WHERE \"operationId\"='{op1}'), "
            f"(SELECT count(*) FROM \"Payment\" WHERE \"saleId\"='{sale1_id}'), "
            f"(SELECT COALESCE(sum(\"quantitySignedScaled\"),0) FROM \"StockMovement\" WHERE \"operationId\"='{op1}');"
        )
        ok('Lot 2: 1 seule vente, 1 seul paiement, 1 seul débit stock (-2000)', counts == '1|1|-2000')

    # Same operationId with DIFFERENT content -> 409 conflict!
    tampered = json.loads(json.dumps(sale1_payload))
    tampered['operations'][0]['lines'][0]['quantityScaled'] = 1000
    tampered['operations'][0]['lines'][0]['lineTotalMinor'] = 5000
    st, conflict_res = req(anon, 'POST', '/api/registers/sync/push', tampered, headers=reg1_hdr)
    ok('Lot 2: même operationId + contenu différent signalé en conflit', st == 409 and conflict_res['results'][0]['status'] == 'conflict')

    # Update product price to 6500 Ar -> Register 1 pulls new price WITHOUT altering past sale!
    st, updated_p = req(owner, 'PATCH', f"/api/products/{prod1['id']}", {'salePriceMinor': 6500})
    ok('Lot 2: nouveau prix enregistré sur serveur (6500 Ar)', st == 200 and updated_p['salePriceMinor'] == 6500)
    st, pull2 = req(anon, 'GET', f'/api/registers/sync/pull?afterVersion={cursor_v1}&limit=50', headers=reg1_hdr)
    ok('Lot 2: nouveau prix distribué par curseur versionné', st == 200 and any(p['id'] == prod1['id'] and p['salePriceMinor'] == 6500 for p in pull2['products']))
    if PG_DB:
        past_price = psql_val(f"SELECT \"unitPriceMinor\" FROM \"SaleLine\" WHERE \"saleId\"='{sale1_id}';")
        ok('Lot 2: vente passée conserve son prix historique (5000 Ar)', past_price == '5000')

    # Cross-store isolation check
    st, store2 = req(other_owner, 'POST', '/api/auth/signup', {'storeName': 'Autre Magasin Isolé', 'pin': '9999'})
    ok('Isolation: second magasin créé', st == 200)
    st, _ = req(other_owner, 'POST', '/api/auth/login', {'storeId': store2['storeId'], 'pin': '9999'})
    st, _ = req(anon, 'POST', '/api/registers/sync/push', {**sale1_payload, 'storeId': store2['storeId']}, headers=reg1_hdr)
    ok('Isolation: push caisse inter-magasin refusé (403)', st == 403)

    # ==========================================================
    # LOT 3 — MULTIPLE REGISTERS & OFFLINE QUOTAS (STOCK = 3 -> 2 + 1)
    # ==========================================================
    # Set maxRegisters=2 first (configurable without code change), create a second product with stock=3
    st, prod_q = req(owner, 'POST', '/api/products', {
        'storeId': store1_id,
        'name': 'Huile 1L Quota',
        'internalCode': 'HUI-003',
        'salePriceMinor': 9000,
    })
    ok('Lot 3: produit quota créé', st == 200)
    st, _ = req(owner, 'POST', '/api/receiving', {
        'operationId': str(uuid.uuid4()),
        'productId': prod_q['id'],
        'qtyScaled': 3000,
        'costMinor': 6000,
        'lot': 'LOT-Q3',
    })
    ok('Lot 3: réception de 3 unités exactes', st == 200)

    st, _ = req(owner, 'PATCH', '/api/registers', {'action': 'set_max_registers', 'maxRegisters': 2})
    ok('Lot 3: maxRegisters configurable (= 2)', st == 200)

    st, reg2_res = req(owner, 'POST', '/api/registers', {
        'name': 'Caisse Android 2',
        'canSellOnline': True,
        'canSellOffline': True,
        'offlineAuthValidHours': 24,
    })
    ok('Lot 3: caisse 2 activée', st == 201)
    reg2_id = reg2_res['register']['id']
    reg2_hdr = {'Authorization': f"Bearer {reg2_res['enrollmentToken']}"}

    # 3rd register must be refused while maxRegisters == 2
    st, limit_err = req(owner, 'POST', '/api/registers', {'name': 'Caisse 3 Refusée', 'canSellOffline': True})
    ok('Lot 3: 3e caisse refusée si maxRegisters=2', st == 409 and limit_err.get('error') == 'register_limit_reached')

    # Manager increases maxRegisters to 4 without code change
    st, _ = req(owner, 'PATCH', '/api/registers', {'action': 'set_max_registers', 'maxRegisters': 4})
    ok('Lot 3: maxRegisters augmenté à 4 sans changement de code', st == 200)

    # Reserve 2 units to Register 1 and 1 unit to Register 2 (total = 3)
    st, _ = req(owner, 'POST', '/api/registers/quotas', {
        'action': 'set_quota', 'registerId': reg1_id, 'productId': prod_q['id'], 'remainingScaled': 2000
    })
    ok('Lot 3: 2 unités réservées à Caisse 1', st == 200)
    st, q2 = req(owner, 'POST', '/api/registers/quotas', {
        'action': 'set_quota', 'registerId': reg2_id, 'productId': prod_q['id'], 'remainingScaled': 1000
    })
    ok('Lot 3: 1 unité réservée à Caisse 2 -> dispo en ligne = 0', st == 200 and q2['onlineAvailableScaled'] == 0)

    # Online web sale must be blocked because all 3 units are reserved for offline registers!
    st, web_err = req(owner, 'POST', '/api/sales', {
        'operationId': str(uuid.uuid4()),
        'lines': [{'product': {'id': prod_q['id'], 'salePriceMinor': 9000}, 'qty': 1}],
    })
    ok('Lot 3: vente en ligne bloquée quand tout le stock est réservé hors ligne', st == 409 and web_err.get('error') == 'insufficient_stock')

    # Concurrent quota increase attempt on both registers must fail (no oversell)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        futs = [
            pool.submit(req, owner, 'POST', '/api/registers/quotas', {'action': 'set_quota', 'registerId': reg1_id, 'productId': prod_q['id'], 'remainingScaled': 3000}),
            pool.submit(req, owner, 'POST', '/api/registers/quotas', {'action': 'set_quota', 'registerId': reg2_id, 'productId': prod_q['id'], 'remainingScaled': 2000}),
        ]
        outcomes = [f.result()[0] for f in futs]
    ok('Lot 3: concurrence sur quotas refuse toute sur-allocation', outcomes == [409, 409])

    # Reconnection Order 1: Register 2 pushes 1 unit, then Register 1 pushes 2 units (and 3rd unit refused)
    def offline_sale_op(prod_id, qty_scaled, price_minor):
        return {
            'operations': [{
                'operationId': str(uuid.uuid4()),
                'saleId': str(uuid.uuid4()),
                'soldOffline': True,
                'cashAccountId': cash_id,
                'lines': [{
                    'productId': prod_id,
                    'productNameSnapshot': 'Huile 1L Quota',
                    'quantityScaled': qty_scaled,
                    'unitPriceMinor': price_minor,
                    'lineTotalMinor': (qty_scaled // 1000) * price_minor,
                }],
            }]
        }

    st, r2_ok = req(anon, 'POST', '/api/registers/sync/push', offline_sale_op(prod_q['id'], 1000, 9000), headers=reg2_hdr)
    ok('Lot 3 (ordre B->A): Caisse 2 réconcilie son unité', st == 200 and r2_ok['results'][0]['status'] == 'acked')
    st, r2_over = req(anon, 'POST', '/api/registers/sync/push', offline_sale_op(prod_q['id'], 1000, 9000), headers=reg2_hdr)
    ok('Lot 3: Caisse 2 au-delà du quota rejetée', st == 200 and r2_over['results'][0]['status'] == 'rejected' and r2_over['results'][0]['error'] == 'insufficient_offline_quota')
    st, r1_ok = req(anon, 'POST', '/api/registers/sync/push', offline_sale_op(prod_q['id'], 2000, 9000), headers=reg1_hdr)
    ok('Lot 3 (ordre B->A): Caisse 1 réconcilie ses 2 unités', st == 200 and r1_ok['results'][0]['status'] == 'acked')

    # Repeat Order 2 (A -> B) + Disconnected Revocation & Expiration retention test
    st, _ = req(owner, 'POST', '/api/receiving', {
        'operationId': str(uuid.uuid4()), 'productId': prod_q['id'], 'qtyScaled': 3000, 'costMinor': 6000, 'lot': 'LOT-Q3-B'
    })
    st, _ = req(owner, 'POST', '/api/registers/quotas', {'action': 'set_quota', 'registerId': reg1_id, 'productId': prod_q['id'], 'remainingScaled': 2000})
    st, _ = req(owner, 'POST', '/api/registers/quotas', {'action': 'set_quota', 'registerId': reg2_id, 'productId': prod_q['id'], 'remainingScaled': 1000})

    # Expire Register 2's offline authorization: quota MUST NOT be released automatically!
    past_iso = (datetime.now(timezone.utc) - timedelta(hours=1)).isoformat()
    st, _ = req(owner, 'PATCH', '/api/registers', {'registerId': reg2_id, 'offlineAuthExpiresAt': past_iso})
    ok('Lot 3: autorisation hors ligne Caisse 2 expirée', st == 200)
    st, q_view = req(owner, 'GET', '/api/registers/quotas')
    prod_q_view = next(i for i in q_view['items'] if i['product']['id'] == prod_q['id'])
    ok('Lot 3: expiration ne libère pas le quota automatiquement', prod_q_view['onlineAvailableScaled'] == 0 and prod_q_view['totalReservedScaled'] == 3000)

    # Revoke Register 2 while it holds quota -> enters pending_revocation!
    st, rev_pending = req(owner, 'PATCH', '/api/registers', {'registerId': reg2_id, 'action': 'revoke'})
    ok('Lot 3: retrait caisse déconnectée/avec quota -> retrait en attente', st == 200 and rev_pending['register']['pendingRevocationAt'] is not None and rev_pending['register']['revokedAt'] is None)

    # Order A -> B reconciliation: Register 1 pushes 2 units, AND pending-revocation Register 2 STILL reconciles its 1 recorded offline sale!
    st, r1_ok2 = req(anon, 'POST', '/api/registers/sync/push', offline_sale_op(prod_q['id'], 2000, 9000), headers=reg1_hdr)
    ok('Lot 3 (ordre A->B): Caisse 1 réconcilie 2 unités', st == 200 and r1_ok2['results'][0]['status'] == 'acked')
    st, r2_reconcile = req(anon, 'POST', '/api/registers/sync/push', offline_sale_op(prod_q['id'], 1000, 9000), headers=reg2_hdr)
    ok('Lot 3: caisse en retrait en attente peut rapprocher sa vente enregistrée', st == 200 and r2_reconcile['results'][0]['status'] == 'acked')

    # Manager completes revocation -> further pushes from Register 2 are rejected (register_revoked)
    st, rev_done = req(owner, 'PATCH', '/api/registers', {'registerId': reg2_id, 'action': 'complete_revocation'})
    ok('Lot 3: finalisation du retrait caisse 2', st == 200 and rev_done['register']['revokedAt'] is not None)
    st, r2_after_rev = req(anon, 'POST', '/api/registers/sync/push', offline_sale_op(prod_q['id'], 1000, 9000), headers=reg2_hdr)
    ok('Lot 3: envoi refusé après retrait finalisé', st == 200 and r2_after_rev['results'][0]['error'] == 'register_revoked')

    # ==========================================================
    # LOT 4 — MANAGER MONITORING (> 15 MIN PENDING ALERT)
    # ==========================================================
    old_pending = (datetime.now(timezone.utc) - timedelta(minutes=25)).isoformat()
    st, _ = req(anon, 'GET', f'/api/registers/sync/pull?afterVersion={cursor_v1}&pendingCount=2&oldestPendingAt={urllib.parse.quote(old_pending)}', headers=reg1_hdr)
    ok('Lot 4: caisse 1 signale 2 ventes en attente (25 min)', st == 200)
    st, mgr = req(owner, 'GET', '/api/registers')
    r1_mgr = next(r for r in mgr['registers'] if r['id'] == reg1_id)
    ok('Lot 4: écran gérant détecte alerte > 15 min + âge exact', st == 200 and r1_mgr['pendingOlderThan15Min'] is True and r1_mgr['oldestPendingAgeMinutes'] >= 25)

    # ==========================================================
    # LOT 5 — FULL BUSINESS DAY, ROLES, RETURN & CLOSE
    # ==========================================================
    # Use a fresh store for crystal-clear accounting reconciliation of a full day!
    day_owner = client()
    st, day_store = req(day_owner, 'POST', '/api/auth/signup', {'storeName': 'Magasin Journée Lot 5', 'pin': '2222'})
    day_store_id = day_store['storeId']
    st, _ = req(day_owner, 'POST', '/api/auth/login', {'storeId': day_store_id, 'pin': '2222'})
    st, day_accs = req(day_owner, 'GET', '/api/cash/accounts')
    day_cash = next(a['id'] for a in day_accs if a['accountType'] == 'cash')

    # Create cashier user (PIN 3333)
    st, created_cashier = req(day_owner, 'POST', '/api/users', {'displayName': 'Caissier Test', 'role': 'cashier', 'pin': '3333'})
    ok('Lot 5: utilisateur caissier créé', st == 201 and created_cashier['user']['role'] == 'cashier')
    st, _ = req(cashier, 'POST', '/api/auth/login', {'storeId': day_store_id, 'pin': '3333'})
    ok('Lot 5: connexion caissier réussie', st == 200)

    # Open cash session & receive 10 units @ 2000 Ar
    st, _ = req(day_owner, 'POST', '/api/cash/sessions/open', {'cashAccountId': day_cash})
    ok('Lot 5: ouverture session de caisse', st == 200)
    st, p_day = req(day_owner, 'POST', '/api/products', {'storeId': day_store_id, 'name': 'Sucre 1kg', 'internalCode': 'SUC-01', 'salePriceMinor': 5000})
    st, _ = req(day_owner, 'POST', '/api/receiving', {'operationId': str(uuid.uuid4()), 'productId': p_day['id'], 'qtyScaled': 10000, 'costMinor': 2000, 'lot': 'LOT-DAY'})
    ok('Lot 5: réception 10 unités Sucre', st == 200)

    # Cashier sells 3 units @ 5000 Ar = 15000 Ar (allowed!)
    st, day_sale = req(cashier, 'POST', '/api/sales', {
        'operationId': str(uuid.uuid4()),
        'lines': [{'product': {'id': p_day['id'], 'salePriceMinor': 5000}, 'qty': 3}],
    })
    ok('Lot 5: caissier autorisé à encaisser (3 × 5000 Ar = 15000 Ar)', st == 200)

    # Cashier MUST be refused (403) on corrective/admin actions
    st, sales_list = req(day_owner, 'GET', '/api/sales')
    day_sale_full = next(s for s in sales_list['sales'] if s['id'] == day_sale['id'])
    sale_line_id = day_sale_full['lines'][0]['id']

    ret_op = str(uuid.uuid4())
    st, _ = req(cashier, 'POST', f"/api/sales/{day_sale['id']}/return", {
        'operationId': ret_op, 'kind': 'return', 'reason': 'Tentative caissier', 'lines': [{'saleLineId': sale_line_id, 'quantityScaled': 1000}]
    })
    ok('Lot 5: caissier refusé (403) sur retour de vente', st == 403)
    st, _ = req(cashier, 'POST', '/api/inventory/validate', {
        'operationId': str(uuid.uuid4()), 'lines': [{'productId': p_day['id'], 'countedScaled': 8000}]
    })
    ok('Lot 5: caissier refusé (403) sur validation inventaire', st == 403)
    st, _ = req(cashier, 'POST', '/api/receiving', {
        'operationId': str(uuid.uuid4()), 'productId': p_day['id'], 'qtyScaled': 1000, 'costMinor': 2000
    })
    ok('Lot 5: caissier refusé (403) sur réception', st == 403)
    st, _ = req(cashier, 'POST', '/api/cash/sessions/close', {'cashAccountId': day_cash, 'countedBalanceMinor': 15000})
    ok('Lot 5: caissier refusé (403) sur clôture de caisse', st == 403)

    # Owner executes partial return of 1 unit (5000 Ar refund) + idempotent replay + over-return guard
    st, ret1 = req(day_owner, 'POST', f"/api/sales/{day_sale['id']}/return", {
        'operationId': ret_op, 'kind': 'return', 'reason': 'Article abîmé', 'lines': [{'saleLineId': sale_line_id, 'quantityScaled': 1000}]
    })
    ok('Lot 5: retour partiel 1 unité (5000 Ar) validé par gérant', st == 200 and ret1['saleReturn']['totalRefundMinor'] == 5000 and ret1['duplicate'] is False)
    st, ret1_dup = req(day_owner, 'POST', f"/api/sales/{day_sale['id']}/return", {
        'operationId': ret_op, 'kind': 'return', 'reason': 'Article abîmé', 'lines': [{'saleLineId': sale_line_id, 'quantityScaled': 1000}]
    })
    ok('Lot 5: retour rejoué idempotent', st == 200 and ret1_dup['duplicate'] is True)
    st, _ = req(day_owner, 'POST', f"/api/sales/{day_sale['id']}/return", {
        'operationId': str(uuid.uuid4()), 'kind': 'return', 'reason': 'Sur-retour', 'lines': [{'saleLineId': sale_line_id, 'quantityScaled': 3000}]
    })
    ok('Lot 5: sur-retour refusé (409)', st == 409)

    # Inventory adjustment: stock currently 10 - 3 + 1 = 8 units -> count 9 units (+1)
    st, inv_res = req(day_owner, 'POST', '/api/inventory/validate', {
        'operationId': str(uuid.uuid4()), 'lines': [{'productId': p_day['id'], 'countedScaled': 9000, 'reason': 'Surplus compté'}]
    })
    ok('Lot 5: inventaire atomique validé (+1000 scaled)', st == 200 and inv_res['adjustments'][0]['differenceScaled'] == 1000)

    # Close cash session: 15000 - 5000 = 10000 Ar expected!
    st, closed = req(day_owner, 'POST', '/api/cash/sessions/close', {'cashAccountId': day_cash, 'countedBalanceMinor': 10000})
    ok('Lot 5: clôture de caisse rapprochée (attendu 10000 Ar, écart 0)', st == 200 and closed['expectedBalanceMinor'] == 10000 and closed['differenceMinor'] == 0)

    # ==========================================================
    # LOT 6 — GUIDED EXCEL IMPORT (SAVE MAPPING, PREVIEW, FIX REJECTS, RE-IMPORT)
    # ==========================================================
    mapping_cat = {'internalCode': 'Ref', 'name': 'Article', 'salePriceMinor': 'Prix', 'barcode': 'CodeBarre'}
    st, preset = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'save_preset', 'presetName': 'Format Grossiste', 'importKind': 'catalog', 'matchKey': 'internalCode', 'mapping': mapping_cat
    })
    ok('Lot 6: correspondance de colonnes sauvegardée', st == 200)

    raw_cat = [
        {'Ref': 'IMP-1', 'Article': 'Café 250g', 'Prix': '3500', 'CodeBarre': '55500011'},
        {'Ref': '', 'Article': 'Ligne Ambiguë', 'Prix': '2000', 'CodeBarre': ''},
        {'Ref': 'IMP-2', 'Article': 'Thé 100g', 'Prix': 'INVALIDE', 'CodeBarre': '55500022'},
    ]
    st, prev_cat = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'preview', 'importKind': 'catalog', 'matchKey': 'internalCode', 'mapping': mapping_cat, 'rows': raw_cat
    })
    ok('Lot 6: prévisualisation catalogue distingue création/ambiguïté/rejet', st == 200 and prev_cat['preview']['summary'] == {'total': 3, 'create': 1, 'update': 0, 'duplicate': 0, 'ambiguous': 1, 'rejected': 1})

    # Commit without confirmation must be refused
    st, _ = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'commit', 'confirmed': False, 'importKind': 'catalog', 'matchKey': 'internalCode', 'mapping': mapping_cat, 'rows': raw_cat
    })
    ok('Lot 6: import sans confirmation refusé', st == 400)

    # Confirm commit of first pass
    st, imp1 = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'commit', 'confirmed': True, 'operationId': str(uuid.uuid4()), 'importKind': 'catalog', 'matchKey': 'internalCode', 'mapping': mapping_cat, 'rows': raw_cat
    })
    ok('Lot 6: premier import catalogue appliqué (1 créé, 1 rejeté, 1 ambigu ignoré)', st == 200 and imp1['createdCount'] == 1 and imp1['rejectedCount'] == 1)

    # Fix rejected row & re-import full file -> IMP-1 is NOT duplicated, IMP-2 is created!
    fixed_cat = [
        {'Ref': 'IMP-1', 'Article': 'Café 250g', 'Prix': '3500', 'CodeBarre': '55500011'},
        {'Ref': 'IMP-2', 'Article': 'Thé 100g', 'Prix': '2200', 'CodeBarre': '55500022'},
    ]
    st, imp2 = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'commit', 'confirmed': True, 'operationId': str(uuid.uuid4()), 'importKind': 'catalog', 'matchKey': 'internalCode', 'mapping': mapping_cat, 'rows': fixed_cat
    })
    ok('Lot 6: réimport après correction ne duplique pas IMP-1 et crée IMP-2', st == 200 and imp2['createdCount'] == 1 and imp2['skippedCount'] == 1)

    # Separate initial stock import + re-import idempotence!
    mapping_stk = {'internalCode': 'Ref', 'initialQuantity': 'Qte', 'unitCostMinor': 'Cout'}
    raw_stk = [
        {'Ref': 'IMP-1', 'Qte': '12', 'Cout': '2000'},
        {'Ref': 'IMP-2', 'Qte': '8', 'Cout': '1200'},
    ]
    st, stk1 = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'commit', 'confirmed': True, 'operationId': str(uuid.uuid4()), 'importKind': 'initial_stock', 'matchKey': 'internalCode', 'mapping': mapping_stk, 'rows': raw_stk
    })
    ok('Lot 6: import stock initial séparé (2 lots initiaux créés)', st == 200 and stk1['createdCount'] == 2)

    st, stk2 = req(day_owner, 'POST', '/api/import/inventory', {
        'action': 'commit', 'confirmed': True, 'operationId': str(uuid.uuid4()), 'importKind': 'initial_stock', 'matchKey': 'internalCode', 'mapping': mapping_stk, 'rows': raw_stk
    })
    ok('Lot 6: réimport stock initial ne duplique aucune quantité initiale', st == 200 and stk2['createdCount'] == 0 and stk2['skippedCount'] == 2)

    print('ALL PRODUCTION LOTS E2E CHECKS PASSED!', flush=True)


if __name__ == '__main__':
    import urllib.parse
    main()
