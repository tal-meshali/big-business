import { describe, expect, it, vi } from 'vitest';
import { COIN_PACKS, coinPurchases, coinRefund, packByProduct } from './coin_packs';
import { COIN_PURCHASE_COLLECTION } from './store';
import { loadProfile, saveProfile } from './profile';
import { START_COINS } from './progression';
import { readOwned, syncOwned } from './purchases';
import { beforeWriteStorageObjects } from './reports';
import { rpcBuySkin, rpcRevenueCatWebhook, rpcStoreCatalog, rpcSyncPurchases } from './rpc_store';
import { ALICE, BOB, call, fakeNk, logger, userCtx } from './test_support';
import { changeCoins } from './wallet';

const ENV = { REVENUECAT_API_KEY: 'sk_test', REVENUECAT_WEBHOOK_AUTH: 'hook' };

interface Bought { id: string; at?: string; tx?: string; sandbox?: boolean; store?: string }

/** A Nakama whose RevenueCat answers with what `store` holds at that moment. */
function shop() {
  const store = { packs: {} as { [product: string]: Bought[] }, entitlements: {} as { [id: string]: unknown }, code: 200, calls: 0, asked: 0, raw: null as unknown, during: () => {} };
  const { nk, rows } = fakeNk();
  const n = nk as unknown as { httpRequest: () => unknown; sqlQuery: (q: string, p: string[]) => unknown[]; accountGetId: () => unknown };
  n.httpRequest = () => {
    store.calls++;
    store.during();
    const non: { [p: string]: unknown[] } = {};
    for (const p of Object.keys(store.packs)) non[p] = store.packs[p]!.map((b) => ({ id: b.id, purchase_date: b.at || '2026-12-26T10:00:00Z', is_sandbox: b.sandbox === true, store: b.store || 'app_store', ...(b.tx ? { store_transaction_id: b.tx } : {}) }));
    return { code: store.code, headers: {}, body: JSON.stringify(store.raw || { request_date_ms: store.asked, subscriber: { entitlements: store.entitlements, non_subscriptions: non } }) };
  };
  // The refund lookup of coin_purchases.ts, over the in-memory rows.
  n.sqlQuery = (q, p) => (q.indexOf('FROM storage') < 0 ? [] : [...rows.values()].filter((r) => {
    const v = r.value as { productId: string; storeTx: string; refundTx: string; boughtAt: number };
    return r.collection === p[0] && v.productId === p[1] && ((v.storeTx !== '' && v.storeTx === p[2]) || (v.refundTx !== '' && v.refundTx === p[2]) || String(v.boughtAt) === p[3]);
  }).map((r) => ({ key: r.key })));
  const coins = (u = ALICE) => loadProfile(nk, u).progress.coins;
  const sync = (u = ALICE) => call(rpcSyncPurchases, userCtx(u, ENV), nk, {});
  const hook = (event: unknown) => call(rpcRevenueCatWebhook, { userId: '', env: ENV, headers: { Authorization: ['hook'] } } as unknown as nkruntime.Context, nk, { event });
  return { nk, rows, store, coins, sync, hook };
}

describe('coin packs', () => {
  it('give more coins per step and are all consumables with their own id', () => {
    for (let i = 1; i < COIN_PACKS.length; i++) expect(COIN_PACKS[i]!.coins).toBeGreaterThan(COIN_PACKS[i - 1]!.coins);
    expect(new Set(COIN_PACKS.map((p) => p.productId)).size).toBe(COIN_PACKS.length);
  });

  it('reads junk as no purchases', () => {
    for (const junk of [null, 'x', {}, { subscriber: 1 }, { subscriber: { non_subscriptions: { bb_coins_stack: 'x' } } }, { subscriber: { non_subscriptions: { bb_coins_stack: [null, {}, { id: 5 }], other: [{ id: 'a' }] } } }]) expect(coinPurchases(junk)).toEqual([]);
    for (const junk of [null, {}, { event: { type: 'CANCELLATION', cancel_reason: 'UNSUBSCRIBE', product_id: 'bb_coins_stack' } }, { event: { type: 'CANCELLATION', cancel_reason: 'CUSTOMER_SUPPORT', product_id: 'bb_founder' } }]) expect(coinRefund(junk)).toBeNull();
  });
});

const POCKET = packByProduct('bb_coins_pocket')!.coins;
const STACK = packByProduct('bb_coins_stack')!.coins;

describe('buying coins', () => {
  it('pays each purchase once, however often it is synced', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', sandbox: true }];
    expect(s.sync()).toMatchObject({ configured: true, coins: START_COINS + STACK, credited: [{ productId: 'bb_coins_stack', coins: STACK, sandbox: true }] });
    expect(s.sync().coins).toBe(START_COINS + STACK);
    s.hook({ type: 'NON_RENEWING_PURCHASE', app_user_id: ALICE });
    expect(s.coins()).toBe(START_COINS + STACK);
    // The same pack bought again is a new purchase.
    s.store.packs['bb_coins_stack']!.push({ id: 'b' });
    s.store.packs['bb_coins_pocket'] = [{ id: 'c' }];
    expect(s.sync().coins).toBe(START_COINS + STACK * 2 + POCKET);
  });

  it('never pays one purchase to a second account', () => {
    const s = shop();
    s.store.packs['bb_coins_vault'] = [{ id: 'a' }];
    s.sync();
    expect(s.sync(BOB)).toMatchObject({ coins: 100, credited: [] });
  });

  it('pays once, and thanks the player, when the webhook lands in the middle of the app\'s sync', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }];
    s.store.during = () => { s.store.during = () => {}; syncOwned(s.nk, logger, ENV, ALICE); };
    expect(s.sync()).toMatchObject({ coins: START_COINS + STACK, credited: [{ coins: STACK }] });
    expect(s.coins()).toBe(START_COINS + STACK);
  });

  it('tells the app of coins the webhook paid while it was away, for a minute in case an answer is lost', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', sandbox: true }];
    s.hook({ type: 'NON_RENEWING_PURCHASE', app_user_id: ALICE });
    expect(s.sync()).toMatchObject({ coins: START_COINS + STACK, credited: [{ productId: 'bb_coins_stack', coins: STACK, sandbox: true }] });
    expect(s.sync().credited).toMatchObject([{ id: 'a' }]);
    const later = vi.spyOn(Date, 'now').mockReturnValue(Date.now() + 61 * 1000);
    expect(s.sync()).toMatchObject({ coins: START_COINS + STACK, credited: [] });
    later.mockRestore();
  });

  it('says so when a purchase could not be stored, and pays it later', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }];
    const n = s.nk as unknown as { storageWrite: (r: { collection: string }[]) => unknown };
    const write = n.storageWrite;
    n.storageWrite = (r) => { if (r.some((x) => x.collection === COIN_PURCHASE_COLLECTION)) throw new Error('storage down'); return write(r); };
    expect(s.sync()).toMatchObject({ coins: 100, credited: [], waiting: 1 });
    expect(() => s.hook({ type: 'NON_RENEWING_PURCHASE', app_user_id: ALICE })).toThrow('try again');
    n.storageWrite = write;
    expect(s.sync()).toMatchObject({ coins: START_COINS + STACK, waiting: 0 });
  });

  it('accepts the answer for a player RevenueCat had not seen, and no answer without a player in it', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }];
    s.store.entitlements = { founder: { expires_date: null, product_identifier: 'bb_founder' } };
    s.store.code = 201;
    expect(s.sync()).toMatchObject({ coins: START_COINS + STACK });
    s.store.raw = { message: 'odd' };
    expect(() => s.sync()).toThrow('store unavailable');
    expect(readOwned(s.nk, ALICE).owned).toContain('founder');
  });

  it('an older answer that arrives late does not take a new purchase away', () => {
    const s = shop();
    s.store.asked = 2000;
    s.store.entitlements = { founder: { expires_date: null, product_identifier: 'bb_founder' } };
    s.sync();
    s.store.asked = 1000;
    s.store.entitlements = {};
    expect(s.sync().owned).toContain('founder');
    s.store.asked = 3000;
    expect(s.sync().owned).toEqual([]);
  });

  it('pretend purchases of the Test Store count only where the server allows them', () => {
    const s = shop();
    s.store.packs = { bb_coins_stack: [{ id: 'a', store: 'test_store' }], bb_founder: [{ id: 'f', store: 'test_store' }] };
    s.store.entitlements = { founder: { expires_date: null, product_identifier: 'bb_founder' } };
    expect(s.sync()).toMatchObject({ coins: 100, credited: [], owned: [] });
    const open = { ...ENV, REVENUECAT_ALLOW_TEST_STORE: 'true' };
    expect(call(rpcSyncPurchases, userCtx(ALICE, open), s.nk, {})).toMatchObject({ coins: START_COINS + STACK });
    expect(readOwned(s.nk, ALICE).owned).toContain('founder');
  });

  it('a webhook about a deleted account is answered and not sent again', () => {
    const s = shop();
    (s.nk as unknown as { usersGetId: () => unknown[] }).usersGetId = () => [];
    expect(s.hook({ type: 'NON_RENEWING_PURCHASE', app_user_id: ALICE })).toEqual({ ok: true, synced: 0 });
    expect(s.store.calls).toBe(0);
  });

  it('keeps the coins when a game or claim saves the profile at the same moment', () => {
    const s = shop();
    const row = loadProfile(s.nk, ALICE);
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }];
    s.sync();
    expect(() => saveProfile(s.nk, ALICE, row.progress, row.version)).toThrow();
    expect(s.coins()).toBe(START_COINS + STACK);
  });

  it('a store outage changes nothing and asks RevenueCat to send the event again', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }];
    s.store.code = 500;
    expect(() => s.sync()).toThrow('store unavailable');
    expect(() => s.hook({ type: 'NON_RENEWING_PURCHASE', app_user_id: ALICE })).toThrow('try again');
    expect(s.coins()).toBe(100);
    s.store.code = 200;
    s.hook({ type: 'NON_RENEWING_PURCHASE', app_user_id: ALICE });
    expect(s.coins()).toBe(START_COINS + STACK);
  });

  it('without the RevenueCat key nothing is sold or paid', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }];
    expect(call(rpcSyncPurchases, userCtx(ALICE), s.nk, {})).toMatchObject({ configured: false, credited: [], coins: 100 });
    expect(s.store.calls).toBe(0);
  });

  it('the purchase record is written by the server only', () => {
    expect(() => beforeWriteStorageObjects(userCtx(ALICE), logger, fakeNk().nk, { objects: [{ collection: COIN_PURCHASE_COLLECTION, key: 'a' }] } as never)).toThrow('server-only');
  });
});

describe('coin refunds', () => {
  const refund = (extra: object) => ({ type: 'CANCELLATION', cancel_reason: 'CUSTOMER_SUPPORT', product_id: 'bb_coins_stack', app_user_id: ALICE, ...extra });

  it('take the coins back once, below zero when they were spent', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', tx: 'T1' }, { id: 'b', tx: 'T2' }];
    s.sync();
    expect(changeCoins(s.nk, ALICE, 200 - STACK * 2)).toBe(true);
    s.hook(refund({ transaction_id: 'T1' }));
    s.hook(refund({ transaction_id: 'T1' }));
    expect(s.coins()).toBe(300 - STACK);
    // The purchase still listed by RevenueCat is not paid again.
    expect(s.sync()).toMatchObject({ coins: 300 - STACK, credited: [{ id: 'b' }] });
  });

  it('find the purchase by its time when RevenueCat gave no store id', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', at: '2026-12-26T10:00:00Z' }, { id: 'b', at: '2026-12-26T11:00:00Z' }];
    s.sync();
    s.hook(refund({ transaction_id: 'T9', purchased_at_ms: Date.parse('2026-12-26T11:00:00Z') + 321 }));
    expect(s.coins()).toBe(START_COINS + STACK);
    s.hook(refund({ transaction_id: 'T9', purchased_at_ms: Date.parse('2026-12-26T11:00:00Z') }));
    // Nothing on record fits: asked for again, in case it overtook its purchase.
    expect(() => s.hook(refund({ transaction_id: 'T8', purchased_at_ms: Date.parse('2026-12-01T11:00:00Z') }))).toThrow('try again');
    expect(s.coins()).toBe(START_COINS + STACK);
  });

  it('two alike bought in one second are refunded one by one, and only this player\'s', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'x' }];
    s.sync(BOB);
    s.store.packs['bb_coins_stack'] = [{ id: 'a' }, { id: 'b' }];
    s.sync();
    const at = Date.parse('2026-12-26T10:00:00Z');
    s.hook(refund({ transaction_id: 'T1', purchased_at_ms: at }));
    s.hook(refund({ transaction_id: 'T1', purchased_at_ms: at }));
    expect(s.coins()).toBe(START_COINS + STACK);
    s.hook(refund({ transaction_id: 'T2', purchased_at_ms: at }));
    expect(s.coins()).toBe(100);
    expect(() => s.hook(refund({ transaction_id: 'T3', purchased_at_ms: at }))).toThrow('try again');
    expect([s.coins(), s.coins(BOB)]).toEqual([100, START_COINS + STACK]);
  });

  it('matches by time when the event carries another id than the list did', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', tx: 'LIST' }];
    s.sync();
    s.hook(refund({ transaction_id: 'EVENT', purchased_at_ms: Date.parse('2026-12-26T10:00:00Z') }));
    expect(s.coins()).toBe(100);
  });

  it('come back once when the store undoes the refund', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', tx: 'T1' }];
    s.sync();
    const undone = { type: 'REFUND_REVERSED', product_id: 'bb_coins_stack', app_user_id: ALICE, transaction_id: 'T1' };
    // The undo overtook its refund: it must come again.
    expect(() => s.hook(undone)).toThrow('try again');
    s.hook(refund({ id: 'e1', transaction_id: 'T1' }));
    s.hook(undone);
    s.hook(undone);
    s.hook(refund({ id: 'e1', transaction_id: 'T1' }));
    expect(s.coins()).toBe(START_COINS + STACK);
    // Refunded once more, for good.
    s.hook(refund({ id: 'e2', transaction_id: 'T1' }));
    s.hook(refund({ id: 'e2', transaction_id: 'T1' }));
    expect(s.coins()).toBe(100);
  });

  it('of a deleted account are noted and not sent again', () => {
    const s = shop();
    s.store.packs['bb_coins_stack'] = [{ id: 'a', tx: 'T1' }];
    s.sync();
    (s.nk as unknown as { usersGetId: () => unknown[] }).usersGetId = () => [];
    expect(s.hook(refund({ transaction_id: 'T1' }))).toMatchObject({ ok: true });
    expect(s.coins()).toBe(START_COINS + STACK);
  });
});

describe('buying looks with coins', () => {
  it('takes the price and gives the skin, once', () => {
    const s = shop();
    changeCoins(s.nk, ALICE, 500);
    expect(call(rpcBuySkin, userCtx(ALICE), s.nk, { id: 'back_gilded', price: 400 })).toMatchObject({ ok: true, coins: 200, owned: ['back_gilded'] });
    expect(() => call(rpcBuySkin, userCtx(ALICE), s.nk, { id: 'back_gilded', price: 400 })).toThrow('already yours');
    expect(() => call(rpcBuySkin, userCtx(ALICE), s.nk, { id: 'back_blueprint', price: 300 })).toThrow('not enough coins');
    expect(() => call(rpcBuySkin, userCtx(ALICE), s.nk, { id: 'back_blueprint', price: 1 })).toThrow('price changed');
    expect(() => call(rpcBuySkin, userCtx(ALICE), s.nk, { id: 'founder' })).toThrow('unknown item');
    expect(s.coins()).toBe(200);
    // A store sync knows nothing of it and keeps it.
    expect(s.sync().owned).toEqual(['back_gilded']);
    expect(call(rpcStoreCatalog, userCtx(ALICE, ENV), s.nk, {})).toMatchObject({ configured: true, coins: 200, packs: COIN_PACKS });
  });

  it('a skin bought while a sync is on its way is not lost', () => {
    const s = shop();
    changeCoins(s.nk, ALICE, 500);
    s.store.during = () => { s.store.during = () => {}; call(rpcBuySkin, userCtx(ALICE), s.nk, { id: 'back_gilded', price: 400 }); };
    expect(s.sync().owned).toEqual(['back_gilded']);
    expect(readOwned(s.nk, ALICE).owned).toEqual(['back_gilded']);
  });
});
