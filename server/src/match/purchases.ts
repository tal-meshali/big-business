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
import { publishSwag } from './swag';
import { activeOwned, ALL_UNLOCKS, entitlementsFromSubscriber, isKnownProduct, newlyOwned, normalizeOwned, PURCHASE_COLLECTION, PURCHASE_KEY, type OwnedRow } from './store';

const REVENUECAT_API = 'https://api.revenuecat.com/v1/subscribers/';
const HTTP_TIMEOUT_MS = 5000;

export function revenueCatKey(env: { [key: string]: string } | undefined): string {
  return env && typeof env['REVENUECAT_API_KEY'] === 'string' ? env['REVENUECAT_API_KEY'].trim() : '';
}

/** What the player owns now: the stored row with expired subscriptions dropped. */
export function readOwned(nk: nkruntime.Nakama, userId: string): OwnedRow {
  const row = nk.storageRead([{ collection: PURCHASE_COLLECTION, key: PURCHASE_KEY, userId }])[0];
  // Same rule as the profile row: a row the client wrote itself is ignored.
  if (!row || row.permissionWrite !== 0) return normalizeOwned(null);
  const stored = normalizeOwned(row.value);
  return { ...stored, owned: activeOwned(stored, Date.now()) };
}

/** True for an account granted "all" (the owner's and the team's): it may use anything, avatar pieces included. */
export function ownsEverything(nk: nkruntime.Nakama, userId: string): boolean {
  return readOwned(nk, userId).granted.indexOf(ALL_UNLOCKS) >= 0;
}

export interface SyncResult {
  configured: boolean;
  owned: string[];
}

/**
 * Asks RevenueCat what `userId` owns and stores it. Throws when RevenueCat
 * cannot be reached or answers with an error, so a failed call never
 * wipes what the player already owns.
 */
export function syncOwned(nk: nkruntime.Nakama, logger: nkruntime.Logger, env: { [key: string]: string } | undefined, userId: string): SyncResult {
  const key = revenueCatKey(env);
  const before = readOwned(nk, userId);
  if (!key) return { configured: false, owned: before.owned };
  const res = nk.httpRequest(REVENUECAT_API + encodeURIComponent(userId), 'get', { Authorization: 'Bearer ' + key, Accept: 'application/json' }, undefined, HTTP_TIMEOUT_MS);
  if (res.code !== 200) throw new Error('revenuecat answered ' + res.code);
  const now = Date.now();
  const bought = entitlementsFromSubscriber(JSON.parse(res.body), now);
  // Operator grants are kept: RevenueCat knows nothing about them.
  const row = { owned: bought.owned, syncedAt: now, expires: bought.expires, granted: before.granted };
  nk.storageWrite([{ collection: PURCHASE_COLLECTION, key: PURCHASE_KEY, userId, value: row, permissionRead: 1, permissionWrite: 0 }]);
  const owned = activeOwned(row, now);
  publishSwag(nk, logger, userId, owned);
  const added = newlyOwned(before.owned, owned);
  if (added.length > 0) {
    logger.info('purchases for %s: +%s', userId, added.join(','));
    trackMilestone(nk, logger, userId, 'purchase', now);
  }
  return { configured: true, owned };
}

/**
 * Gives `userId` the skin or unlock `id` without a purchase, or takes a
 * grant back (`revoke`). Returns what the account owns afterwards. Bought
 * entitlements are left alone, so revoking a grant never takes away
 * something the player paid for.
 */
export function setGranted(nk: nkruntime.Nakama, userId: string, id: string, revoke: boolean, logger: nkruntime.Logger | null = null): string[] {
  if (!isKnownProduct(id)) throw new Error('unknown id');
  const raw = nk.storageRead([{ collection: PURCHASE_COLLECTION, key: PURCHASE_KEY, userId }])[0];
  const stored = normalizeOwned(raw && raw.permissionWrite === 0 ? raw.value : null);
  const granted = stored.granted.filter((g) => g !== id);
  if (!revoke) granted.push(id);
  const row: OwnedRow = { ...stored, granted };
  nk.storageWrite([{ collection: PURCHASE_COLLECTION, key: PURCHASE_KEY, userId, value: row, permissionRead: 1, permissionWrite: 0, version: raw ? raw.version : '*' }]);
  const owned = activeOwned(row, Date.now());
  publishSwag(nk, logger, userId, owned);
  return owned;
}
