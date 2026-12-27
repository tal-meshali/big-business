/**
 * End-to-end test of real-money purchases against a running Nakama with a
 * real Postgres, and RevenueCat's stand-in (fake_revenuecat.mjs):
 *   1. a bought stack pays its coins once, however often and however
 *      parallel the app, a restore and the webhook ask
 *   2. a second stack of the same kind pays again
 *   3. coins buy a skin once; too few coins buy nothing
 *   4. Founder brings Designer and every skin
 *   5. a refund takes the coins back once, below zero if they were spent,
 *      also when the list had no store id, and an undone refund returns them
 *   6. while RevenueCat is down nothing is lost, and the webhook asks to be
 *      sent again
 * Nakama needs REVENUECAT_API_KEY=sk_e2e and REVENUECAT_API_URL pointing at
 * the stand-in; tools/store-e2e.sh starts all of it. Exit code 0 on success.
 */
import { Client } from '@heroiclabs/nakama-js';

const HOST = process.env.NAKAMA_HOST || '127.0.0.1';
const PORT = process.env.NAKAMA_PORT || '7350';
const HTTP_KEY = process.env.NAKAMA_HTTP_KEY || 'defaulthttpkey';
const STORE = process.env.FAKE_STORE || 'http://127.0.0.1:18080';
const WEBHOOK_AUTH = process.env.REVENUECAT_WEBHOOK_AUTH || 'local-webhook-secret';

const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);
const fail = (msg) => { console.error('FAIL:', msg); process.exit(1); };
const same = (got, want, what) => { if (JSON.stringify(got) !== JSON.stringify(want)) fail(`${what}: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`); };

const client = new Client('defaultkey', HOST, PORT, false);

async function player(name) {
  const session = await client.authenticateDevice(`e2e-store-${name}-${Date.now()}`, true, `${name}${Date.now() % 1000000}`);
  const call = async (id, body) => (await client.rpc(session, id, body || {})).payload;
  await call('get_profile');
  return { id: session.user_id, session, call };
}

async function post(path, body) {
  return (await fetch(STORE + path, { method: 'POST', body: JSON.stringify(body) })).json();
}

const buy = (p, product, sandbox = true, noTx = false) => post('/test/buy', { user: p.id, product, sandbox, noTx });

async function webhook(event) {
  const res = await fetch(`http://${HOST}:${PORT}/v2/rpc/revenuecat_webhook?http_key=${HTTP_KEY}&unwrap`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: WEBHOOK_AUTH }, body: JSON.stringify({ event }),
  });
  return res.status;
}

const refund = (p, product, sale) => webhook({ type: 'CANCELLATION', cancel_reason: 'CUSTOMER_SUPPORT', app_user_id: p.id, product_id: product, transaction_id: sale.storeTx, purchased_at_ms: sale.at });

async function refused(p, id, body, what) {
  try { await p.call(id, body); } catch (e) {
    // Nakama adds "Error: " and where it was thrown.
    return String((typeof e.json === 'function' ? (await e.json()).message : e.message) || e).replace(/^Error: /, '').replace(/ at \w+ \(.*$/, '');
  }
  fail(`${what} should be refused`);
}

const coins = async (p) => (await p.call('store_catalog')).coins;

const a = await player('Buyer');
const cat = await a.call('store_catalog');
same(cat.configured, true, 'the store is set up (is Nakama started with the stand-in?)');
same(cat.packs.map((x) => x.coins), [500, 1500, 4000, 12000], 'packs');
const start = cat.coins;

// 1. Once, whoever asks.
const first = await buy(a, 'bb_coins_stack');
const answers = await Promise.all([
  a.call('sync_purchases'), a.call('sync_purchases'), a.call('sync_purchases'),
  webhook({ type: 'NON_RENEWING_PURCHASE', app_user_id: a.id, product_id: 'bb_coins_stack' }),
  webhook({ type: 'NON_RENEWING_PURCHASE', app_user_id: a.id, product_id: 'bb_coins_stack' }),
].map((x) => x.catch((e) => e)));
same(answers.slice(3), [200, 200], 'webhooks');
same(await coins(a), start + 1500, 'one purchase, asked for five times');
const paid = answers.slice(0, 3).flatMap((x) => x.credited || []);
paid.push(...(await a.call('sync_purchases')).credited);
same([...new Set(paid.map((c) => c.id))].length, 1, 'purchases the player was told of');
log('a stack is paid once under parallel requests');

// 2. The same stack again.
await buy(a, 'bb_coins_stack', false);
const again = await a.call('sync_purchases');
same(again.credited.filter((c) => !paid.some((x) => x.id === c.id)).map(({ id, ...c }) => c), [{ productId: 'bb_coins_stack', coins: 1500, sandbox: false }], 'second purchase');
same(again.coins, start + 3000, 'coins after the second');
log('bought again, paid again');

// 3. Coins buy looks.
const skin = await a.call('buy_skin', { id: 'back_gilded', price: 400 });
same([skin.coins, skin.owned], [start + 2600, ['back_gilded']], 'buy_skin');
same(await refused(a, 'buy_skin', { id: 'back_gilded', price: 400 }, 'a second gilded back'), 'already yours', 'bought twice');
same((await a.call('equip_cosmetic', { slot: 'cardBack', id: 'back_gilded' })).ok, true, 'equip');
same((await a.call('sync_purchases')).owned, ['back_gilded'], 'a sync keeps what coins bought');
const poor = await player('Poor');
same(await refused(poor, 'buy_skin', { id: 'back_gilded', price: 400 }, 'a skin without coins'), 'not enough coins', 'too few coins');
log('coins buy a skin once, and only with enough');

// 4. Founder.
const f = await player('Founder');
await buy(f, 'bb_founder');
const owned = (await f.call('sync_purchases')).owned;
for (const id of ['founder', 'designer', 'back_gilded', 'back_blueprint', 'table_walnut']) if (!owned.includes(id)) fail(`Founder should bring ${id}: ${owned}`);
log('Founder brings Designer and every skin');

// 5. Refunds, on real Postgres. Spend first, so the balance goes below zero.
await a.call('buy_skin', { id: 'back_blueprint', price: 300 });
await a.call('buy_skin', { id: 'table_walnut', price: 350 });
await a.call('avatar', { do: 'buy', id: 'top_space', price: 900 });
const before = await coins(a);
same(await refund(a, 'bb_coins_stack', first), 200, 'refund webhook');
same(await coins(a), before - 1500, 'a refund takes the coins');
await refund(a, 'bb_coins_stack', first);
same(await coins(a), before - 1500, 'a refund sent twice takes them once');
if (before - 1500 >= 0) fail('the test meant to go below zero');
same((await a.call('sync_purchases')).credited.length, 1, 'a refunded stack is neither paid nor told again');
same((await a.call('store_catalog')).owned.length, 3, 'what the coins bought stays');
const r = await player('Refund');
const twins = [await buy(r, 'bb_coins_stack', true, true), await buy(r, 'bb_coins_stack', true, true)];
await r.call('sync_purchases');
for (const sale of [twins[0], twins[0], twins[1]]) same(await refund(r, 'bb_coins_stack', sale), 200, 'refund without a store id');
same(await coins(r), start, 'two alike without store ids, both refunded, one told twice');
const undo = { type: 'REFUND_REVERSED', app_user_id: r.id, product_id: 'bb_coins_stack', transaction_id: twins[0].storeTx, purchased_at_ms: twins[0].at };
await webhook(undo);
await webhook(undo);
same(await coins(r), start + 1500, 'a refund undone returns the coins once');
same(await webhook({ type: 'NON_RENEWING_PURCHASE', app_user_id: '00000000-1111-4222-8333-444444444444' }), 200, 'webhook for an account that is gone');
log('a refund takes the coins back once');

// 6. RevenueCat down.
await post('/test/down', { down: true });
await buy(poor, 'bb_coins_pocket');
same(await refused(poor, 'sync_purchases', {}, 'a sync while RevenueCat is down'), 'store unavailable, try again', 'down');
if ((await webhook({ type: 'NON_RENEWING_PURCHASE', app_user_id: poor.id })) === 200) fail('the webhook must ask to be sent again');
same((await f.call('store_catalog')).owned.includes('founder'), true, 'Founder survives an outage');
await post('/test/down', { down: false });
same((await poor.call('sync_purchases')).credited.length, 1, 'paid once RevenueCat is back');
log('an outage loses nothing');
console.log('STORE E2E OK');
