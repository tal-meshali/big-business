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
  /** The store's id in the refund event, which later events name too; '' when never refunded. */
  refundTx: string;
  /** Ids of the refund events already applied, so one that is sent twice counts once. */
  refundEvents: string[];
  /** When the app was first told, for its thank-you line; 0 while the webhook paid and nobody was there to tell. */
  toldAt: number;
}

/** A purchase that was just paid out, for the app's thank-you line. */
export interface CreditedPack {
  /** RevenueCat's purchase id: the app thanks once for each. */
  id: string;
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

/** How long a purchase goes on being told: an answer can get lost on the way, and the app knows what it has said until it is restarted. */
const TELL_MS = 60 * 1000;

/** What to tell `userId` about a purchase paid before; null when it is old news or not theirs. */
function tell(nk: nkruntime.Nakama, stored: nkruntime.StorageObject, userId: string, nowMs: number): CreditedPack | null {
  const row = stored.value as CoinPurchaseRow;
  if (row.userId !== userId || row.refundedAt || (row.toldAt && nowMs - row.toldAt > TELL_MS)) return null;
  if (!row.toldAt) {
    try {
      nk.storageWrite([rowWrite(stored.key, { ...row, toldAt: nowMs }, stored.version)]);
    } catch (e) {
      // Another call told it just now, or a refund landed; the next sync knows.
      return null;
    }
  }
  return { id: stored.key, productId: row.productId, coins: row.coins, sandbox: row.sandbox };
}

/**
 * Pays out every purchase in `list` that was not paid yet. `forApp` when the
 * answer reaches the player: then purchases the webhook paid before are
 * reported too, for a minute.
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
      creditedAt: nowMs, refundedAt: 0, refundTx: '', refundEvents: [], toldAt: forApp ? nowMs : 0,
    };
    if (!known[p.id] && changeCoins(nk, userId, pack.coins, [rowWrite(p.id, row, '*')])) {
      logger.info('coins: %s bought %s (+%d)%s', userId, p.productId, pack.coins, p.sandbox ? ' as a test' : '');
      if (forApp) out.credited.push({ id: p.id, productId: p.productId, coins: pack.coins, sandbox: p.sandbox });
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
    const news = forApp ? tell(nk, paid, userId, nowMs) : null;
    if (news) out.credited.push(news);
  }
  return out;
}

interface Found {
  id: string;
  row: CoinPurchaseRow;
  version: string;
}

/**
 * The purchase a first refund means, or null. The store's transaction id
 * settles it. RevenueCat's list does not always carry that id, so otherwise
 * it is a purchase of the same product in the same second by one of `users`
 * (the accounts the event names) that has not been refunded.
 */
function refundTarget(refund: CoinRefund, users: ReadonlyArray<string>, found: ReadonlyArray<Found>): Found | null {
  const open = found.filter((f) => !f.row.refundTx && !f.row.refundedAt);
  const exact = open.filter((f) => refund.storeTx !== '' && f.row.storeTx === refund.storeTx);
  const near = open.filter((f) => refund.boughtAt > 0 && f.row.boughtAt === refund.boughtAt && users.indexOf(f.row.userId) >= 0);
  // Two alike bought in one second: either will do, the coins are the same.
  return exact[0] || near.filter((f) => f.row.storeTx === '')[0] || near[0] || null;
}

/**
 * Takes the coins of a refunded purchase back, once, or returns them when
 * the store undid the refund. The balance may go below zero when they were
 * already spent: pieces stay, and coins earned later fill the gap first.
 * Returns false when no purchase on record fits, or the change could not be
 * stored: the event must come again. WHY also for no fit: events can
 * overtake each other, a refund its own purchase or an undo its refund.
 */
export function refundCoinPurchase(nk: nkruntime.Nakama, logger: nkruntime.Logger, refund: CoinRefund, users: ReadonlyArray<string>, nowMs: number): boolean {
  const keys = nk.sqlQuery(
    "SELECT key FROM storage WHERE collection = $1 AND value->>'productId' = $2 AND ((value->>'storeTx' <> '' AND value->>'storeTx' = $3) OR (value->>'refundTx' <> '' AND value->>'refundTx' = $3) OR value->>'boughtAt' = $4) LIMIT 50",
    [COIN_PURCHASE_COLLECTION, refund.productId, refund.storeTx, String(refund.boughtAt)]
  );
  const found: Found[] = keys.length === 0 ? [] : nk
    .storageRead(keys.map((k) => ({ collection: COIN_PURCHASE_COLLECTION, key: String(k['key']), userId: SYSTEM_USER })))
    .map((o) => ({ id: o.key, row: o.value as CoinPurchaseRow, version: o.version }));
  if (refund.eventId && found.some((f) => f.row.refundEvents.indexOf(refund.eventId) >= 0)) return true;
  // Refunded before: the row keeps the refund's id, so nothing is guessed.
  const known = found.filter((f) => refund.storeTx !== '' && f.row.refundTx === refund.storeTx)[0];
  if (known && known.row.refundedAt > 0 !== refund.reversed) return true;
  const hit = known || (refund.reversed ? null : refundTarget(refund, users, found));
  if (!hit) {
    logger.warn('coin refund of %s (%s): no purchase on record fits', refund.productId, refund.storeTx);
    return false;
  }
  const { id, row } = hit;
  const write = rowWrite(id, {
    ...row,
    refundedAt: refund.reversed ? 0 : nowMs,
    refundTx: row.refundTx || refund.storeTx,
    refundEvents: row.refundEvents.concat(refund.eventId || []).slice(-10),
  }, hit.version);
  if (nk.usersGetId([row.userId]).length === 0) {
    nk.storageWrite([write]); // The account is gone, and its coins with it.
  } else if (!changeCoins(nk, row.userId, refund.reversed ? row.coins : -row.coins, [write])) {
    logger.warn('coin refund of purchase %s could not be stored', id);
    return false;
  }
  logger.info('coins: refund of %s for %s %s (%d)', row.productId, row.userId, refund.reversed ? 'undone' : 'taken', row.coins);
  return true;
}
