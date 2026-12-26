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
import { SYSTEM_USER } from './protocol';
import { changeCoins } from './wallet';

export const COIN_PURCHASE_COLLECTION = 'coin_purchases';

/** A ledger row. */
interface CoinPurchaseRow {
  userId: string;
  productId: string;
  coins: number;
  boughtAt: number;
  storeTx: string;
  sandbox: boolean;
  creditedAt: number;
  /** When the store refunded it and the coins were taken back; 0 when never. */
  refundedAt: number;
}

/** A purchase that was just paid out, for the app's thank-you line. */
export interface CreditedPack {
  productId: string;
  coins: number;
  sandbox: boolean;
}

function read(nk: nkruntime.Nakama, id: string): nkruntime.StorageObject | null {
  return nk.storageRead([{ collection: COIN_PURCHASE_COLLECTION, key: id, userId: SYSTEM_USER }])[0] || null;
}

function rowWrite(id: string, value: CoinPurchaseRow, version: string): nkruntime.StorageWriteRequest {
  return { collection: COIN_PURCHASE_COLLECTION, key: id, userId: SYSTEM_USER, value, version, permissionRead: 0, permissionWrite: 0 };
}

/** Pays out every purchase in `list` that was not paid yet. */
export function creditCoinPurchases(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, list: ReadonlyArray<CoinPurchase>, nowMs: number): CreditedPack[] {
  const out: CreditedPack[] = [];
  for (const p of list) {
    const pack = packByProduct(p.productId);
    if (!pack || read(nk, p.id)) continue;
    const row: CoinPurchaseRow = { userId, productId: p.productId, coins: pack.coins, boughtAt: p.boughtAt, storeTx: p.storeTx, sandbox: p.sandbox, creditedAt: nowMs, refundedAt: 0 };
    // A false answer means the balance kept changing or another call paid
    // this purchase first; the next sync settles which.
    if (!changeCoins(nk, userId, pack.coins, [rowWrite(p.id, row, '*')])) {
      if (!read(nk, p.id)) logger.warn('coins for purchase %s of %s wait for the next sync', p.id, userId);
      continue;
    }
    logger.info('coins: %s bought %s (+%d)%s', userId, p.productId, pack.coins, p.sandbox ? ' as a test' : '');
    out.push({ productId: p.productId, coins: pack.coins, sandbox: p.sandbox });
  }
  return out;
}

/**
 * Takes the coins of a refunded purchase back, once. The balance may go
 * below zero when they were already spent: pieces stay, and coins earned
 * later fill the gap first. Returns true when coins were taken.
 */
export function refundCoinPurchase(nk: nkruntime.Nakama, logger: nkruntime.Logger, refund: CoinRefund, nowMs: number): boolean {
  // RevenueCat's list may not carry the store's transaction id, so a row
  // without one is matched by product and purchase second.
  const found = nk.sqlQuery(
    "SELECT key FROM storage WHERE collection = $1 AND value->>'productId' = $2 AND ((value->>'storeTx' <> '' AND value->>'storeTx' = $3) OR (value->>'storeTx' = '' AND value->>'boughtAt' = $4)) LIMIT 2",
    [COIN_PURCHASE_COLLECTION, refund.productId, refund.storeTx, String(refund.boughtAt)]
  );
  if (found.length !== 1) {
    logger.warn('coin refund of %s (%s): %d purchases match, nothing taken', refund.productId, refund.storeTx, found.length);
    return false;
  }
  const id = String(found[0]!['key']);
  const stored = read(nk, id);
  if (!stored) return false;
  const row = stored.value as CoinPurchaseRow;
  if (row.refundedAt) return false;
  if (!changeCoins(nk, row.userId, -row.coins, [rowWrite(id, { ...row, refundedAt: nowMs }, stored.version)])) {
    // Thrown so the webhook answers with an error and RevenueCat sends it again.
    throw new Error('refund of ' + id + ' could not be stored');
  }
  logger.info('coins: refund of %s for %s (-%d)', row.productId, row.userId, row.coins);
  return true;
}
