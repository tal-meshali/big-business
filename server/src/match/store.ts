/**
 * What the shop sells besides coin stacks (coin_packs.ts): the unlocks sold
 * for real money, the skins sold for coins, and the pure parsing of
 * RevenueCat's subscriber record into what a player owns.
 *
 * WHY entitlements are read on the server (decision D5): the client is
 * untrusted, so it never says what it bought. It buys through the store
 * plugin, then asks the server to sync; the server asks RevenueCat with the
 * secret key and stores the result in a row only the server writes.
 */
import { COSMETICS, PLUS_OWNED_ID, type CosmeticSlot } from './cosmetics';

export const PURCHASE_COLLECTION = 'purchases';
/** The ledger of paid-out coin stacks (coin_purchases.ts). */
export const COIN_PURCHASE_COLLECTION = 'coin_purchases';
export const PURCHASE_KEY = 'owned';

export interface Skin {
  /** Cosmetic id (cosmetics.ts), also the client's id. */
  id: string;
  slot: CosmeticSlot;
  name: string;
  /** Price in coins. */
  coins: number;
  /** App Store / Play product id; the same id in both stores. */
  productId: string;
  /** RevenueCat entitlement that the product grants. */
  entitlement: string;
}

/**
 * Coin price of each paid skin (decision D34: real money buys coins and
 * Founder, coins buy looks).
 */
const SKIN_COINS: { [id: string]: number } = {
  back_gilded: 400,
  back_blueprint: 300,
  table_walnut: 350,
};

/**
 * WHY skins keep a product and an entitlement although the app sells them
 * for coins now: an operator can still give or sell one through RevenueCat,
 * and an entitlement someone has keeps working.
 *
 * Product ids are `bb_skin_<cosmetic id>`, entitlements `skin_<cosmetic id>`. */
export const SKINS: ReadonlyArray<Skin> = COSMETICS.filter((c) => c.paid).map((c) => ({
  id: c.id,
  slot: c.slot,
  name: c.name,
  coins: SKIN_COINS[c.id] || 0,
  productId: 'bb_skin_' + c.id,
  entitlement: 'skin_' + c.id,
}));

export function skinById(id: string): Skin | null {
  for (const s of SKINS) if (s.id === id) return s;
  return null;
}

/** A one-time feature unlock (non-consumable), not a cosmetic. */
export interface Unlock {
  id: string;
  name: string;
  productId: string;
  entitlement: string;
}

/**
 * Designer (decision D5): custom card designs in private rooms. Its id
 * shares the owned list with the skins, so it must never equal a cosmetic id.
 */
export const DESIGNER = 'designer';
/**
 * Plus: a monthly subscription (plus.ts). Its entitlement expires, so the
 * owned row keeps the expiry and readers drop it once passed.
 */
export const PLUS = PLUS_OWNED_ID;
/**
 * Founder: the player's own companies (name, colour, logo) in the private
 * rooms they host (founder.ts). A one-time unlock like Designer; Plus
 * includes its companies feature (not the Designer, skins or swag that
 * Founder itself brings: founderIncludes).
 */
export const FOUNDER = 'founder';
export const UNLOCKS: ReadonlyArray<Unlock> = [
  { id: DESIGNER, name: 'Designer', productId: 'bb_designer', entitlement: 'designer' },
  { id: PLUS, name: 'Plus', productId: 'bb_plus_monthly', entitlement: 'plus' },
  { id: FOUNDER, name: 'Founder', productId: 'bb_founder', entitlement: 'founder' },
];

/** Every product the server reads from RevenueCat: skins, then unlocks. */
const PRODUCTS: ReadonlyArray<{ id: string; entitlement: string }> = (SKINS as ReadonlyArray<{ id: string; entitlement: string }>).concat(UNLOCKS);

function isProductId(id: string): boolean {
  for (const p of PRODUCTS) if (p.id === id) return true;
  return false;
}

/**
 * Granted id meaning "every skin and unlock, now and later": the owner's
 * own account and the team (grant_unlock with id "all").
 */
export const ALL_UNLOCKS = 'all';

/** The stored purchase row. */
export interface OwnedRow {
  owned: string[];
  /** Epoch ms of the last successful sync with RevenueCat; 0 when never. */
  syncedAt: number;
  /** RevenueCat's own time of the answer `owned` came from, so an older answer that arrives late is dropped. */
  asOf: number;
  /** Expiry (epoch ms) of owned ids that expire, such as Plus; lifetime ids are absent. */
  expires: { [id: string]: number };
  /**
   * Ids the operator gave this account without a purchase (grant_unlock,
   * rpc_grant.ts), such as the owner's own account. A RevenueCat sync never
   * touches them, and they never expire.
   */
  granted: string[];
  /** Skins bought with coins. Like `granted`, a RevenueCat sync leaves them alone. */
  coinBought: string[];
}

/** Keeps only known skin and unlock ids, once each; anything else in a stored row is dropped. */
export function normalizeOwned(raw: unknown): OwnedRow {
  const obj = (typeof raw === 'object' && raw !== null ? raw : {}) as { owned?: unknown; syncedAt?: unknown; asOf?: unknown; expires?: unknown; granted?: unknown; coinBought?: unknown };
  const owned = knownIds(obj.owned);
  const granted = knownIds(obj.granted);
  if (Array.isArray(obj.granted) && obj.granted.indexOf(ALL_UNLOCKS) >= 0) granted.push(ALL_UNLOCKS);
  const syncedAt = epoch(obj.syncedAt);
  const expires: { [id: string]: number } = {};
  const rawExpires = (typeof obj.expires === 'object' && obj.expires !== null ? obj.expires : {}) as { [id: string]: unknown };
  for (const id of owned) {
    const t = rawExpires[id];
    if (typeof t === 'number' && isFinite(t)) expires[id] = t;
  }
  return { owned, syncedAt, asOf: epoch(obj.asOf), expires, granted, coinBought: knownIds(obj.coinBought).filter((id) => skinById(id) !== null) };
}

function epoch(v: unknown): number {
  return typeof v === 'number' && isFinite(v) && v > 0 ? v : 0;
}

function knownIds(raw: unknown): string[] {
  const ids: string[] = [];
  if (Array.isArray(raw)) {
    for (const id of raw) {
      if (typeof id === 'string' && isProductId(id) && ids.indexOf(id) < 0) ids.push(id);
    }
  }
  return ids;
}

/**
 * What Founder includes (Tal, 2026-12-06: "founder gets designer and
 * everything else"): the top one-time tier carries Designer and every paid
 * skin, now and later. Plus stays its own subscription: its monthly skins
 * and extra deck slots are not part of a one-time purchase.
 */
export function founderIncludes(): string[] {
  return [DESIGNER].concat(SKINS.map((s) => s.id));
}

/**
 * Owned ids still active at `nowMs`: an expired subscription drops out
 * without waiting for a sync, and Founder brings what it includes.
 */
export function activeOwned(row: OwnedRow, nowMs: number): string[] {
  const active = row.owned.filter((id) => !(id in row.expires) || (row.expires[id] as number) > nowMs);
  const gifts = row.granted.indexOf(ALL_UNLOCKS) >= 0 ? PRODUCTS.map((p) => p.id) : row.granted;
  for (const id of gifts.concat(row.coinBought)) if (active.indexOf(id) < 0) active.push(id);
  if (active.indexOf(FOUNDER) >= 0) {
    for (const id of founderIncludes()) if (active.indexOf(id) < 0) active.push(id);
  }
  return active;
}

/**
 * Swag: the prestige mark others see on a player's avatar. Founder (crown,
 * gold ring) outranks Designer (paint brush, blue ring); '' for neither.
 * WHY only the one-time unlocks: they are owned for good, so the mark never
 * comes and goes with a subscription.
 */
export type SwagTier = 'founder' | 'designer' | '';

export function swagTier(owned: ReadonlyArray<string>): SwagTier {
  if (owned.indexOf(FOUNDER) >= 0) return 'founder';
  if (owned.indexOf(DESIGNER) >= 0) return 'designer';
  return '';
}

/** True for a skin or unlock id the store knows, or "all" (grant_unlock checks with it). */
export function isKnownProduct(id: string): boolean {
  return id === ALL_UNLOCKS || isProductId(id);
}

/**
 * Skins and unlocks owned according to a RevenueCat `GET /v1/subscribers/{id}` body.
 * An entitlement counts while it has no expiry (non-consumables) or its
 * expiry is in the future. A refunded purchase loses its entitlement in
 * RevenueCat, so it drops out here on the next sync. Never throws.
 */
export function ownedFromSubscriber(body: unknown, nowMs: number): string[] {
  return entitlementsFromSubscriber(body, nowMs).owned;
}

/** RevenueCat's store name for its pretend shop, whose key ships in debug builds. */
export const TEST_STORE = 'test_store';

/**
 * True when `productId` was only ever bought in RevenueCat's Test Store.
 * WHY it matters: anyone who reads that key out of a debug build could "buy"
 * for free, unlike Apple's and Google's test modes, which only testers reach.
 */
function onlyTestStore(sub: { [k: string]: unknown }, productId: unknown): boolean {
  if (typeof productId !== 'string') return false;
  const bought: unknown[] = [];
  const once = ((sub['non_subscriptions'] || {}) as { [id: string]: unknown })[productId];
  if (Array.isArray(once)) for (const p of once) bought.push(p);
  const plan = ((sub['subscriptions'] || {}) as { [id: string]: unknown })[productId];
  if (plan) bought.push(plan);
  return bought.length > 0 && bought.every((p) => typeof p === 'object' && p !== null && (p as { store?: unknown }).store === TEST_STORE);
}

/**
 * Like ownedFromSubscriber, with the expiry of every owned id that has one.
 * Test Store purchases count only with `testStore`.
 */
export function entitlementsFromSubscriber(body: unknown, nowMs: number, testStore = false): { owned: string[]; expires: { [id: string]: number } } {
  const root = (typeof body === 'object' && body !== null ? body : {}) as { subscriber?: unknown };
  const sub = (typeof root.subscriber === 'object' && root.subscriber !== null ? root.subscriber : {}) as { entitlements?: unknown };
  const ents = (typeof sub.entitlements === 'object' && sub.entitlements !== null ? sub.entitlements : {}) as { [id: string]: unknown };
  const owned: string[] = [];
  const expiry: { [id: string]: number } = {};
  for (const product of PRODUCTS) {
    const e = ents[product.entitlement];
    if (typeof e !== 'object' || e === null) continue;
    if (!testStore && onlyTestStore(sub as { [k: string]: unknown }, (e as { product_identifier?: unknown }).product_identifier)) continue;
    const expires = (e as { expires_date?: unknown }).expires_date;
    if (expires === null || expires === undefined) {
      owned.push(product.id);
      continue;
    }
    const t = typeof expires === 'string' ? Date.parse(expires) : NaN;
    if (isFinite(t) && t > nowMs) {
      owned.push(product.id);
      expiry[product.id] = t;
    }
  }
  return { owned, expires: expiry };
}

/** Skins in `next` that were not in `prev`: new purchases, for analytics. */
export function newlyOwned(prev: ReadonlyArray<string>, next: ReadonlyArray<string>): string[] {
  return next.filter((id) => prev.indexOf(id) < 0);
}

/** One skin row for the client. */
export interface CatalogRow {
  id: string;
  slot: CosmeticSlot;
  name: string;
  /** Price in coins. */
  coins: number;
  owned: boolean;
}

export function catalog(owned: ReadonlyArray<string>): CatalogRow[] {
  return SKINS.map((s) => ({ id: s.id, slot: s.slot, name: s.name, coins: s.coins, owned: owned.indexOf(s.id) >= 0 }));
}

/** The unlocks on sale, for the client; prices come from the store plugin. */
export function unlockCatalog(owned: ReadonlyArray<string>): Array<{ id: string; name: string; productId: string; owned: boolean }> {
  return UNLOCKS.map((u) => ({ id: u.id, name: u.name, productId: u.productId, owned: owned.indexOf(u.id) >= 0 }));
}

/**
 * The app user ids a RevenueCat webhook event concerns. Only Nakama user
 * ids count (the client logs in to RevenueCat with its Nakama user id);
 * anonymous RevenueCat ids are ignored. TRANSFER events name both sides.
 */
export function webhookUserIds(body: unknown, isUserId: (v: unknown) => boolean): string[] {
  const root = (typeof body === 'object' && body !== null ? body : {}) as { event?: unknown };
  const ev = (typeof root.event === 'object' && root.event !== null ? root.event : {}) as { [k: string]: unknown };
  const candidates: unknown[] = [ev['app_user_id'], ev['original_app_user_id']];
  for (const key of ['transferred_from', 'transferred_to', 'aliases']) {
    const list = ev[key];
    if (Array.isArray(list)) for (const v of list) candidates.push(v);
  }
  const out: string[] = [];
  for (const c of candidates) {
    if (isUserId(c) && out.indexOf(c as string) < 0) out.push(c as string);
  }
  return out.slice(0, 10);
}
