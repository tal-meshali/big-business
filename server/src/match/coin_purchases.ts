/**
 * Bought coins reach the player's balance here, once per purchase.
 *
 * Every purchase has a ledger row (`coin_purchases`, owned by the server and
 * keyed by RevenueCat's purchase id) that is created in the same storage
 * batch as the new balance. WHY: the app, a retry and the webhook may all
 * ask for one purchase at the same moment. The row can only be created once,
 * so the batch of the second asker fails as a whole and its coins with it.
 *
 * WHY one ledger for everybody and not one per player: restoring on another
 * account can move a purchase there in RevenueCat, and it must not pay twice.
 */
import { packByProduct, type CoinPurchase, type CoinRefund } from './coin_packs';
import { SYSTEM_USER } from './rooms';
import { COIN_PURCHASE_COLLECTION } from './store';
import { changeCoins } from './wallet';

/** A ledger row. */
interface CoinPurchaseRow {
  userId: string;
  productId: string;
  coins: number;
  boughtAt: number;
  storeTx: string;
  sandbox: boolean;
  creditedAt: number;
  /** When the store refunded it and the coins were taken back; 0 when not, or when the refund was undone. */
  refundedAt: number;
  /** The store's id in the refund event, so the same event sent twice is known; '' when never refunded. */
  refundTx: string;
  /** Whether the app was told, for its thank-you line. The webhook may pay first, with nobody there to tell. */
  announced: boolean;
}

/** A purchase that was just paid out, for the app's thank-you line. */
export interface CreditedPack {
  productId: string;
  coins: number;
  sandbox: boolean;
}

/** What paying out a purchase list did. */
export interface CreditResult {
  /** Purchases to tell the player about. */
  credited: CreditedPack[];
  /** Purchases that could not be stored and must be asked for again. */
  waiting: number;
}

function read(nk: nkruntime.Nakama, id: string): nkruntime.StorageObject | null {
  return nk.storageRead([{ collection: COIN_PURCHASE_COLLECTION, key: id, userId: SYSTEM_USER }])[0] || null;
}

function rowWrite(id: string, value: CoinPurchaseRow, version: string): nkruntime.StorageWriteRequest {
  return { collection: COIN_PURCHASE_COLLECTION, key: id, userId: SYSTEM_USER, value, version, permissionRead: 0, permissionWrite: 0 };
}

/** A purchase that was paid with nobody told yet, marked as told now; null when there is nothing to tell `userId`. */
function announce(nk: nkruntime.Nakama, stored: nkruntime.StorageObject, userId: string): CreditedPack | null {
  const row = stored.value as CoinPurchaseRow;
  if (row.announced || row.userId !== userId || row.refundedAt) return null;
  try {
    nk.storageWrite([rowWrite(stored.key, { ...row, announced: true }, stored.version)]);
  } catch (e) {
    return null; // Another call told the player just now.
  }
  return { productId: row.productId, coins: row.coins, sandbox: row.sandbox };
}

/**
 * Pays out every purchase in `list` that was not paid yet. `forApp` when the
 * answer reaches the player: then purchases the webhook paid before are
 * reported too, once.
 */
export function creditCoinPurchases(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, list: ReadonlyArray<CoinPurchase>, nowMs: number, forApp: boolean): CreditResult {
  const out: CreditResult = { credited: [], waiting: 0 };
  if (list.length === 0) return out;
  const known: { [id: string]: nkruntime.StorageObject } = {};
  for (const o of nk.storageRead(list.map((p) => ({ collection: COIN_PURCHASE_COLLECTION, key: p.id, userId: SYSTEM_USER })))) known[o.key] = o;
  for (const p of list) {
    const pack = packByProduct(p.productId);
    if (!pack) continue;
    const row: CoinPurchaseRow = {
      userId, productId: p.productId, coins: pack.coins, boughtAt: p.boughtAt, storeTx: p.storeTx, sandbox: p.sandbox,
      creditedAt: nowMs, refundedAt: 0, refundTx: '', announced: forApp,
    };
    if (!known[p.id] && changeCoins(nk, userId, pack.coins, [rowWrite(p.id, row, '*')])) {
      logger.info('coins: %s bought %s (+%d)%s', userId, p.productId, pack.coins, p.sandbox ? ' as a test' : '');
      if (forApp) out.credited.push({ productId: p.productId, coins: pack.coins, sandbox: p.sandbox });
      continue;
    }
    // Paid before, or by another call just now; without a row the balance
    // kept changing, and the caller asks again.
    const paid = known[p.id] || read(nk, p.id);
    if (!paid) {
      out.waiting++;
      logger.warn('coins for purchase %s of %s wait for the next sync', p.id, userId);
      continue;
    }
    const news = forApp ? announce(nk, paid, userId) : null;
    if (news) out.credited.push(news);
  }
  return out;
}

interface Found {
  id: string;
  row: CoinPurchaseRow;
}

/**
 * The purchase a refund event means, or null. The store's transaction id
 * settles it. RevenueCat's list does not always carry that id, so otherwise
 * it is a purchase of the same product in the same second by one of `users`
 * (the accounts the event names) that has not been refunded.
 */
function refundTarget(refund: CoinRefund, users: ReadonlyArray<string>, found: ReadonlyArray<Found>): Found | null {
  // The row keeps the id of the refund that took its coins, so undoing one needs no guess.
  if (refund.reversed) return found.filter((f) => f.row.refundedAt > 0 && refund.storeTx !== '' && f.row.refundTx === refund.storeTx)[0] || null;
  const open = found.filter((f) => f.row.refundedAt === 0);
  const exact = open.filter((f) => refund.storeTx !== '' && f.row.storeTx === refund.storeTx);
  if (exact.length > 0) return exact[0]!;
  const near = open.filter((f) => refund.boughtAt > 0 && f.row.boughtAt === refund.boughtAt && users.indexOf(f.row.userId) >= 0);
  // Two alike bought in one second: either will do, the coins are the same.
  return near.filter((f) => f.row.storeTx === '')[0] || near[0] || null;
}

/**
 * Takes the coins of a refunded purchase back, once, or returns them when
 * the store undid the refund. The balance may go below zero when they were
 * already spent: pieces stay, and coins earned later fill the gap first.
 * Returns true when the balance changed.
 */
export function refundCoinPurchase(nk: nkruntime.Nakama, logger: nkruntime.Logger, refund: CoinRefund, users: ReadonlyArray<string>, nowMs: number): boolean {
  const found = nk.sqlQuery(
    "SELECT key FROM storage WHERE collection = $1 AND value->>'productId' = $2 AND ((value->>'storeTx' <> '' AND value->>'storeTx' = $3) OR (value->>'refundTx' <> '' AND value->>'refundTx' = $3) OR value->>'boughtAt' = $4) LIMIT 50",
    [COIN_PURCHASE_COLLECTION, refund.productId, refund.storeTx, String(refund.boughtAt)]
  );
  const rows: Found[] = [];
  const versions: { [id: string]: string } = {};
  if (found.length > 0) {
    for (const o of nk.storageRead(found.map((f) => ({ collection: COIN_PURCHASE_COLLECTION, key: String(f['key']), userId: SYSTEM_USER })))) {
      rows.push({ id: o.key, row: o.value as CoinPurchaseRow });
      versions[o.key] = o.version;
    }
  }
  // An event sent twice: its id is already on the row, whether or not the refund was undone since.
  if (!refund.reversed && refund.storeTx && rows.some((f) => f.row.refundTx === refund.storeTx)) return false;
  const hit = refundTarget(refund, users, rows);
  if (!hit) {
    logger.warn('coin refund of %s (%s): no open purchase matches, nothing changed', refund.productId, refund.storeTx);
    return false;
  }
  const { id, row } = hit;
  const next: CoinPurchaseRow = refund.reversed ? { ...row, refundedAt: 0 } : { ...row, refundedAt: nowMs, refundTx: refund.storeTx };
  if (!changeCoins(nk, row.userId, refund.reversed ? row.coins : -row.coins, [rowWrite(id, next, versions[id]!)])) {
    // Thrown so the webhook answers with an error and RevenueCat sends it again.
    throw new Error('refund of ' + id + ' could not be stored');
  }
  logger.info('coins: refund of %s for %s %s (%d)', row.productId, row.userId, refund.reversed ? 'undone' : 'taken', row.coins);
  return true;
}
