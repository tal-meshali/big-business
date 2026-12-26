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
  /** Coin packs paid out by this sync. */
  credited: CreditedPack[];
}

/**
 * Asks RevenueCat what `userId` bought, stores the unlocks and pays out coin
 * packs not paid yet. Throws when RevenueCat
 * cannot be reached or answers with an error, so a failed call never
 * wipes what the player already owns.
 */
export function syncOwned(nk: nkruntime.Nakama, logger: nkruntime.Logger, env: { [key: string]: string } | undefined, userId: string): SyncResult {
  const key = revenueCatKey(env);
  const before = readOwned(nk, userId);
  if (!key) return { configured: false, owned: before.owned, credited: [] };
  const res = nk.httpRequest(revenueCatUrl(env) + encodeURIComponent(userId), 'get', { Authorization: 'Bearer ' + key, Accept: 'application/json' }, undefined, HTTP_TIMEOUT_MS);
  if (res.code !== 200) throw new Error('revenuecat answered ' + res.code);
  const now = Date.now();
  const body: unknown = JSON.parse(res.body);
  const bought = entitlementsFromSubscriber(body, now);
  let row: OwnedRow;
  for (let i = 1; ; i++) {
    // WHY read again after the call to RevenueCat: a skin bought with coins
    // or an operator grant may have landed meanwhile, and both are kept.
    const stored = loadPurchases(nk, userId);
    row = { ...stored.row, owned: bought.owned, syncedAt: now, expires: bought.expires };
    try {
      nk.storageWrite([purchaseWrite(userId, row, stored.version)]);
      break;
    } catch (e) {
      if (i >= TRIES) throw e;
    }
  }
  const credited = creditCoinPurchases(nk, logger, userId, coinPurchases(body), now);
  const owned = activeOwned(row, now);
  publishSwag(nk, logger, userId, owned);
  const added = newlyOwned(before.owned, owned);
  if (added.length > 0) logger.info('purchases for %s: +%s', userId, added.join(','));
  if (added.length > 0 || credited.length > 0) {
    trackMilestone(nk, logger, userId, 'purchase', now);
  }
  return { configured: true, owned, credited };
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
 * Buys the skin `id` with coins: the coins leave and the skin arrives in one
 * storage batch. Returns '' or why not, in words for the player.
 */
export function buySkin(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, id: string): string {
  const skin = skinById(id);
  if (!skin || skin.coins <= 0) return 'unknown item';
  const { row, version } = loadPurchases(nk, userId);
  if (activeOwned(row, Date.now()).indexOf(id) >= 0) return 'already yours';
  const next: OwnedRow = { ...row, coinBought: row.coinBought.concat(id) };
  if (changeCoins(nk, userId, -skin.coins, [purchaseWrite(userId, next, version)], true)) {
    logger.info('coins: %s bought %s (-%d)', userId, id, skin.coins);
    return '';
  }
  return readProgress(nk, userId).coins < skin.coins ? 'not enough coins' : 'try again';
}
