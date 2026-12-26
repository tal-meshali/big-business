/**
 * A stand-in for RevenueCat, for the store end-to-end tests. Answers
 * `GET /v1/subscribers/{id}` in RevenueCat's shape from purchases made
 * through its own test routes:
 *   POST /test/buy     {user, product, sandbox?}   -> {id, storeTx, at}
 *   POST /test/down    {down: true|false}          every read answers 503
 * Run: node e2e/fake_revenuecat.mjs [port]   (18080 by default)
 */
import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';

const PORT = Number(process.argv[2] || 18080);
const KEY = 'sk_e2e';
const UNLOCKS = { bb_founder: 'founder', bb_plus_monthly: 'plus' };
const users = new Map();
let down = false;

function user(id) {
  if (!users.has(id)) users.set(id, { entitlements: {}, non_subscriptions: {}, subscriptions: {} });
  return users.get(id);
}

function buy({ user: id, product, sandbox = true }) {
  const at = new Date().toISOString();
  const entry = { id: randomUUID().slice(0, 10), is_sandbox: sandbox, purchase_date: at, original_purchase_date: at, store: 'app_store', store_transaction_id: String(Date.now()) + Math.floor(Math.random() * 1000) };
  const u = user(id);
  (u.non_subscriptions[product] ||= []).push(entry);
  if (UNLOCKS[product]) u.entitlements[UNLOCKS[product]] = { expires_date: null, product_identifier: product, purchase_date: at };
  return { id: entry.id, storeTx: entry.store_transaction_id, at: Date.parse(at) };
}

createServer(async (req, res) => {
  const answer = (code, body) => { res.writeHead(code, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); };
  let text = '';
  for await (const part of req) text += part;
  const read = req.method === 'GET' && /^\/v1\/subscribers\/([^/?]+)$/.exec(req.url);
  if (read) {
    if (down) return answer(503, { code: 7000 });
    if (req.headers.authorization !== `Bearer ${KEY}`) return answer(401, { code: 7225, message: 'Invalid API Key.' });
    const id = decodeURIComponent(read[1]);
    return answer(200, { request_date: new Date().toISOString(), subscriber: { original_app_user_id: id, ...user(id) } });
  }
  if (req.url === '/test/buy') return answer(200, buy(JSON.parse(text)));
  if (req.url === '/test/down') { down = JSON.parse(text).down === true; return answer(200, {}); }
  answer(404, {});
}).listen(PORT, '127.0.0.1', () => console.log(`stand-in RevenueCat on ${PORT}`));
