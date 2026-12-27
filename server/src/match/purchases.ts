/**
 * The server's copy of what a player bought: read from RevenueCat with the
 * secret API key and kept in a row only the server writes. store.ts holds
 * the pure parsing.
 *
 * Config (Nakama runtime env, docs/deploy.md): REVENUECAT_API_KEY is the
 * RevenueCat *secret* key (sk_...). Without it, syncing reports
 * `configured: false` and the owned list stays as stored (empty).
 */
import { trackMilestone } from './metrics';
import { coinPurchases } from './coin_packs';
import { creditCoinPurchases, type CreditedPack } from './coin_purchases';
import { readProgress } from './profile';
import { publishSwag } from './swag';
import { activeOwned, ALL_UNLOCKS, entitlementsFromSubscriber, isKnownProduct, newlyOwned, normalizeOwned, PURCHASE_COLLECTION, PURCHASE_KEY, skinById, type OwnedRow } from './store';
import { changeCoins } from './wallet';

const REVENUECAT_API = 'https://api.revenuecat.com/v1/subscribers/';
const HTTP_TIMEOUT_MS = 5000;
/** Tries at a purchase-row write that another write may race. */
const TRIES = 4;

export function revenueCatKey(env: { [key: string]: string } | undefined): string {
  return env && typeof env['REVENUECAT_API_KEY'] === 'string' ? env['REVENUECAT_API_KEY'].trim() : '';
}

/** REVENUECAT_API_URL points the end-to-end test at a stand-in; unset everywhere else. */
function revenueCatUrl(env: { [key: string]: string } | undefined): string {
  return (env && env['REVENUECAT_API_URL']) || REVENUECAT_API;
}

/**
 * True where purchases from RevenueCat's Test Store count. Only for a server
 * nobody plays on: that store is free for whoever has its key.
 */
function testStoreAllowed(env: { [key: string]: string } | undefined): boolean {
  return !!env && env['REVENUECAT_ALLOW_TEST_STORE'] === 'true';
}

/** RevenueCat's answer for `userId`, or an exception when there is no usable one. */
function fetchSubscriber(nk: nkruntime.Nakama, env: { [key: string]: string } | undefined, userId: string): { body: unknown; asOf: number } {
  const res = nk.httpRequest(revenueCatUrl(env) + encodeURIComponent(userId), 'get', { Authorization: 'Bearer ' + revenueCatKey(env), Accept: 'application/json' }, undefined, HTTP_TIMEOUT_MS);
  // 201 is its answer for a player it has not seen before.
  if (res.code !== 200 && res.code !== 201) throw new Error('revenuecat answered ' + res.code);
  const body = JSON.parse(res.body) as { subscriber?: unknown; request_date_ms?: unknown } | null;
  // Without this check a strange answer would read as "owns nothing".
  if (!body || typeof body.subscriber !== 'object' || body.subscriber === null) throw new Error('revenuecat answered without a subscriber');
  const at = body.request_date_ms;
  return { body, asOf: typeof at === 'number' && isFinite(at) ? at : 0 };
}

/** The purchase row as stored, with its version ('*' when there is none yet). */
function loadPurchases(nk: nkruntime.Nakama, userId: string): { row: OwnedRow; version: string } {
  const raw = nk.storageRead([{ collection: PURCHASE_COLLECTION, key: PURCHASE_KEY, userId }])[0];
  // Same rule as the profile row: a row the client wrote itself is ignored.
  return { row: normalizeOwned(raw && raw.permissionWrite === 0 ? raw.value : null), version: raw ? raw.version : '*' };
}

function purchaseWrite(userId: string, row: OwnedRow, version: string): nkruntime.StorageWriteRequest {
  return { collection: PURCHASE_COLLECTION, key: PURCHASE_KEY, userId, value: row, version, permissionRead: 1, permissionWrite: 0 };
}

/** What the player owns now: the stored row with expired subscriptions dropped. */
export function readOwned(nk: nkruntime.Nakama, userId: string): OwnedRow {
  const stored = loadPurchases(nk, userId).row;
  return { ...stored, owned: activeOwned(stored, Date.now()) };
}

/** True for an account granted "all" (the owner's and the team's): it may use anything, avatar pieces included. */
export function ownsEverything(nk: nkruntime.Nakama, userId: string): boolean {
  return readOwned(nk, userId).granted.indexOf(ALL_UNLOCKS) >= 0;
}

export interface SyncResult {
  configured: boolean;
  owned: string[];
  /** Coin packs to thank the player for (only filled for the app, not the webhook). */
  credited: CreditedPack[];
  /** Coin packs that could not be stored now: ask again. */
  waiting: number;
}

/**
 * Asks RevenueCat what `userId` bought, stores the unlocks and pays out coin
 * packs not paid yet. Throws when RevenueCat cannot be reached or answers
 * with an error, so a failed call never wipes what the player already owns.
 * `forApp` when the result goes to the player's own phone.
 */
export function syncOwned(nk: nkruntime.Nakama, logger: nkruntime.Logger, env: { [key: string]: string } | undefined, userId: string, forApp = false): SyncResult {
  const before = readOwned(nk, userId);
  if (!revenueCatKey(env)) return { configured: false, owned: before.owned, credited: [], waiting: 0 };
  const testStore = testStoreAllowed(env);
  const { body, asOf } = fetchSubscriber(nk, env, userId);
  const now = Date.now();
  const bought = entitlementsFromSubscriber(body, now, testStore);
  let row: OwnedRow;
  for (let i = 1; ; i++) {
    // WHY read again after the call to RevenueCat: a skin bought with coins
    // or an operator grant may have landed meanwhile, and both are kept.
    const stored = loadPurchases(nk, userId);
    // Two syncs can cross: the answer RevenueCat gave last wins, not the one stored last.
    if (asOf > 0 && stored.row.asOf > asOf) {
      row = stored.row;
      break;
    }
    row = { ...stored.row, owned: bought.owned, syncedAt: now, asOf, expires: bought.expires };
    try {
      nk.storageWrite([purchaseWrite(userId, row, stored.version)]);
      break;
    } catch (e) {
      if (i >= TRIES) throw e;
    }
  }
  const paid = creditCoinPurchases(nk, logger, userId, coinPurchases(body, testStore), now, forApp);
  const owned = activeOwned(row, now);
  publishSwag(nk, logger, userId, owned);
  const added = newlyOwned(before.owned, owned);
  if (added.length > 0) logger.info('purchases for %s: +%s', userId, added.join(','));
  if (added.length > 0 || paid.credited.length > 0) {
    trackMilestone(nk, logger, userId, 'purchase', now);
  }
  return { configured: true, owned, credited: paid.credited, waiting: paid.waiting };
}

/**
 * Gives `userId` the skin or unlock `id` without a purchase, or takes a
 * grant back (`revoke`). Returns what the account owns afterwards. Bought
 * entitlements are left alone, so revoking a grant never takes away
 * something the player paid for.
 */
export function setGranted(nk: nkruntime.Nakama, userId: string, id: string, revoke: boolean, logger: nkruntime.Logger | null = null): string[] {
  if (!isKnownProduct(id)) throw new Error('unknown id');
  const { row: stored, version } = loadPurchases(nk, userId);
  const granted = stored.granted.filter((g) => g !== id);
  if (!revoke) granted.push(id);
  const row: OwnedRow = { ...stored, granted };
  nk.storageWrite([purchaseWrite(userId, row, version)]);
  const owned = activeOwned(row, Date.now());
  publishSwag(nk, logger, userId, owned);
  return owned;
}

/**
 * Buys the skin `id` with coins, if the price is still the one the player
 * saw: the coins leave and the skin arrives in one storage batch. Returns ''
 * or why not, in words for the player.
 */
export function buySkin(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, id: string, seen: unknown): string {
  const skin = skinById(id);
  if (!skin || skin.coins <= 0) return 'unknown item';
  const { row, version } = loadPurchases(nk, userId);
  if (activeOwned(row, Date.now()).indexOf(id) >= 0) return 'already yours';
  if (seen !== skin.coins) return 'price changed';
  const next: OwnedRow = { ...row, coinBought: row.coinBought.concat(id) };
  if (changeCoins(nk, userId, -skin.coins, [purchaseWrite(userId, next, version)], true)) {
    logger.info('coins: %s bought %s (-%d)', userId, id, skin.coins);
    return '';
  }
  return readProgress(nk, userId).coins < skin.coins ? 'not enough coins' : 'try again';
}
