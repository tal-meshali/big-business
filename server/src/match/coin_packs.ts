/**
 * Coin stacks sold for real money (decision D34): the packs, and the pure
 * parsing of RevenueCat's records of them. Crediting is in coin_purchases.ts.
 *
 * WHY consumables are read from the purchase list and not from entitlements:
 * an entitlement says "owns it", which cannot count a pack bought twice.
 * RevenueCat lists every consumable purchase under `non_subscriptions`, each
 * with its own id, and that id is what is credited once.
 */

import { TEST_STORE } from './store';

export interface CoinPack {
  /** App Store / Play product id (a consumable), the same in both stores. */
  productId: string;
  name: string;
  coins: number;
}

/**
 * Smallest first, against avatar pieces of 40 to 900 coins and about 20 coins
 * a game; each step gives more coins for the money. The store holds
 * the price; suggested prices are in docs/store-setup.md.
 * WHY no amount in the ids: a product id can never be reused, and the amount
 * may have to change.
 */
export const COIN_PACKS: ReadonlyArray<CoinPack> = [
  { productId: 'bb_coins_pocket', name: 'Pocket money', coins: 500 },
  { productId: 'bb_coins_stack', name: 'Coin stack', coins: 1500 },
  { productId: 'bb_coins_briefcase', name: 'Briefcase', coins: 4000 },
  { productId: 'bb_coins_vault', name: 'Vault', coins: 12000 },
];

export function packByProduct(productId: string): CoinPack | null {
  for (const p of COIN_PACKS) if (p.productId === productId) return p;
  return null;
}

/** One consumable purchase, as RevenueCat reports it. */
export interface CoinPurchase {
  /** RevenueCat's id of this purchase: credited once, whoever asks. */
  id: string;
  productId: string;
  /** Purchase time, epoch seconds (RevenueCat's list has no finer one). */
  boughtAt: number;
  /** The store's own transaction id when RevenueCat gives it, else ''. */
  storeTx: string;
  /** A free test purchase (TestFlight, sandbox, license tester). */
  sandbox: boolean;
}

function record(v: unknown): { [k: string]: unknown } {
  return (typeof v === 'object' && v !== null && !Array.isArray(v) ? v : {}) as { [k: string]: unknown };
}

const ID_MAX = 120;

function idText(v: unknown): string {
  return typeof v === 'string' && v.length <= ID_MAX ? v : '';
}

/**
 * Every coin pack purchase in a `GET /v1/subscribers/{id}` body; those from
 * RevenueCat's Test Store only with `testStore`. Never throws.
 */
export function coinPurchases(body: unknown, testStore = false): CoinPurchase[] {
  const list = record(record(record(body)['subscriber'])['non_subscriptions']);
  const out: CoinPurchase[] = [];
  for (const pack of COIN_PACKS) {
    const bought = list[pack.productId];
    if (!Array.isArray(bought)) continue;
    for (const raw of bought) {
      const p = record(raw);
      const id = idText(p['id']);
      if (!id || (!testStore && p['store'] === TEST_STORE)) continue;
      const at = typeof p['purchase_date'] === 'string' ? Date.parse(p['purchase_date']) : NaN;
      out.push({
        id,
        productId: pack.productId,
        boughtAt: isFinite(at) ? Math.floor(at / 1000) : 0,
        storeTx: idText(p['store_transaction_id']),
        sandbox: p['is_sandbox'] === true,
      });
    }
  }
  return out;
}

/** What a refund webhook says about a coin pack. */
export interface CoinRefund {
  /** RevenueCat's id of the event, the same each time it is sent; '' when missing. */
  eventId: string;
  /** The store took the refund back (Apple does this after a dispute): the coins return. */
  reversed: boolean;
  productId: string;
  storeTx: string;
  boughtAt: number;
}

/**
 * The refunded coin pack in a RevenueCat webhook body, or null for any other
 * event. A refund arrives as CANCELLATION with reason CUSTOMER_SUPPORT, and
 * one that was undone as REFUND_REVERSED.
 */
export function coinRefund(body: unknown): CoinRefund | null {
  const ev = record(record(body)['event']);
  const reversed = ev['type'] === 'REFUND_REVERSED';
  if (!reversed && (ev['type'] !== 'CANCELLATION' || ev['cancel_reason'] !== 'CUSTOMER_SUPPORT')) return null;
  const productId = idText(ev['product_id']);
  if (!packByProduct(productId)) return null;
  const at = ev['purchased_at_ms'];
  return { eventId: idText(ev['id']), reversed, productId, storeTx: idText(ev['transaction_id']), boughtAt: typeof at === 'number' && isFinite(at) ? Math.floor(at / 1000) : 0 };
}
