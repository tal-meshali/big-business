/**
 * Skin shop RPCs. The purchase itself happens on the device through the
 * store plugin; these only read and refresh what the server believes the
 * player owns (store.ts, purchases.ts). Their answers carry `at`, the
 * server's time, because a slow one can reach the app after a newer one.
 */
import { COIN_PACKS, coinRefund } from './coin_packs';
import { refundCoinPurchase } from './coin_purchases';
import { availableCosmetics, dropUnavailable } from './cosmetics';
import { isClientError, isUserId, parseBody, readString, refuse, reject, requireServer, requireUser } from './input';
import { loadProfile, readProgress, saveProfile } from './profile';
import { buySkin, readOwned, revenueCatKey, setGranted, syncOwned } from './purchases';
import { fitLook } from './rpc_avatar';
import { checkRate } from './ratelimit';
import { readRemoteConfig } from './rpc_config';
import { catalog, isKnownProduct, PLUS, unlockCatalog, webhookUserIds } from './store';

/** RevenueCat webhook bodies run to a few KB; anything far larger is not one. */
const WEBHOOK_MAX_BYTES = 65536;

/**
 * After a sync, a refunded skin that is still equipped goes back to the
 * default. Best effort: a racing profile write just leaves it for the next sync.
 */
function unequipLost(nk: nkruntime.Nakama, userId: string, owned: string[]): { cardBack: string; table: string } {
  const row = loadProfile(nk, userId);
  const p = row.progress;
  const equipped = dropUnavailable(p.equipped, availableCosmetics(p.trackXp, owned));
  if (equipped !== p.equipped) {
    try {
      saveProfile(nk, userId, { ...p, equipped }, row.version);
    } catch (e) {
      return p.equipped;
    }
  }
  return equipped;
}

/** RPC store_catalog: coin stacks, unlocks and skins on sale, the caller's coins and what they own. */
export const rpcStoreCatalog: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  void logger; void payload;
  const userId = requireUser(ctx);
  const owned = readOwned(nk, userId).owned;
  // Plus is listed only while it is offered; members always see it as owned.
  const plusOffered = readRemoteConfig(nk).plusEnabled;
  const unlocks = unlockCatalog(owned).filter((u) => u.id !== PLUS || plusOffered || u.owned);
  return JSON.stringify({ at: Date.now(), configured: revenueCatKey(ctx.env) !== '', coins: readProgress(nk, userId).coins, packs: COIN_PACKS, skins: catalog(owned), unlocks, owned });
};

/** RPC buy_skin {id, price}: buys a card back or table felt with coins, at the price the player was shown. */
export const rpcBuySkin: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  const userId = requireUser(ctx);
  checkRate(nk, userId, 'buy_skin', Date.now());
  const req = parseBody(payload);
  refuse(buySkin(nk, logger, userId, readString(req, 'id', 64), req['price']));
  const owned = readOwned(nk, userId).owned;
  const p = readProgress(nk, userId);
  return JSON.stringify({ at: Date.now(), ok: true, coins: p.coins, owned, unlocked: availableCosmetics(p.trackXp, owned) });
};

/**
 * RPC sync_purchases: re-reads the caller's entitlements from RevenueCat.
 * The client calls it after a purchase and for Restore Purchases (after
 * the store plugin's own restore has reached RevenueCat).
 */
export const rpcSyncPurchases: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  void payload;
  const userId = requireUser(ctx);
  checkRate(nk, userId, 'sync_purchases', Date.now());
  let result;
  try {
    result = syncOwned(nk, logger, ctx.env, userId, true);
  } catch (e) {
    if (isClientError(e)) throw e;
    logger.warn('purchase sync failed for %s: %s', userId, String(e));
    reject('store unavailable, try again');
  }
  const equipped = unequipLost(nk, userId, result.owned);
  const p = loadProfile(nk, userId).progress;
  return JSON.stringify({ at: Date.now(), configured: result.configured, owned: result.owned, credited: result.credited, waiting: result.waiting, coins: p.coins, equipped, unlocked: availableCosmetics(p.trackXp, result.owned) });
};

function header(ctx: nkruntime.Context, name: string): string {
  const headers = ctx.headers || {};
  for (const k of Object.keys(headers)) {
    if (k.toLowerCase() === name) {
      const v = headers[k];
      return v && v.length > 0 ? String(v[0]) : '';
    }
  }
  return '';
}

/**
 * RPC revenuecat_webhook (server-to-server, called by RevenueCat with the
 * http_key and `unwrap`): re-syncs every Nakama user the event names, so a
 * refund or a purchase on another device lands without the app open.
 *
 * WHY the event body is not trusted: the Authorization header proves the
 * caller knows REVENUECAT_WEBHOOK_AUTH, but entitlements are still read back
 * from RevenueCat's API, so a replayed or forged event can only trigger a sync.
 * The one thing taken from the body is a coin stack's refund, because the API
 * does not say it of a consumable; it can only take back coins of a
 * purchase we have on record, once.
 */
export const rpcRevenueCatWebhook: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  requireServer(ctx);
  const secret = ctx.env && ctx.env['REVENUECAT_WEBHOOK_AUTH'] ? ctx.env['REVENUECAT_WEBHOOK_AUTH'].trim() : '';
  if (!secret || header(ctx, 'authorization') !== secret) reject('forbidden');
  if (typeof payload !== 'string' || payload.length > WEBHOOK_MAX_BYTES) reject('bad payload');
  let body: unknown = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    reject('bad payload');
  }
  const refund = coinRefund(body);
  // Synced first, so a refund that comes soon after its purchase finds the row.
  const named = webhookUserIds(body, isUserId);
  // WHY: an account deleted here still lives in RevenueCat; failing on it
  // would only make RevenueCat send the event again.
  const users = named.length > 0 ? (nk.usersGetId(named) || []).map((u) => u.userId) : [];
  let failed = 0;
  for (const userId of users) {
    try {
      const result = syncOwned(nk, logger, ctx.env, userId);
      unequipLost(nk, userId, result.owned);
      if (result.waiting > 0) failed++;
    } catch (e) {
      failed++;
      logger.warn('webhook sync failed for %s: %s', userId, String(e));
    }
  }
  if (refund && !refundCoinPurchase(nk, logger, refund, named, Date.now())) failed++;
  // An error answer makes RevenueCat send the event again, five times in about 80 minutes.
  if (failed > 0) reject('try again');
  return JSON.stringify({ ok: true, synced: users.length });
};

/**
 * Operator grants: give an account a skin or unlock without a purchase,
 * such as the owner's own account or a tester. Server-to-server with the
 * runtime http_key; a player session is refused. The grant sits beside the
 * bought entitlements in the purchases row (purchases.ts setGranted), so a
 * RevenueCat sync keeps it.
 *
 * RPC grant_unlock {userId? | username?, id, revoke?}: `id` is a store id
 * such as "founder" or "designer". Answers {userId, username, owned}.
 */
export const rpcGrantUnlock: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  requireServer(ctx);
  const req = parseBody(payload);
  const id = readString(req, 'id', 64);
  refuse(isKnownProduct(id) ? '' : 'unknown id');
  let userId = req['userId'];
  let username = '';
  if (userId === undefined) {
    const name = readString(req, 'username', 64);
    // Names are unique in any letter case (rpc_names.ts), so "tal" finds "Tal".
    const found = name ? nk.sqlQuery('SELECT id, username FROM users WHERE lower(username) = lower($1) LIMIT 1', [name]) : [];
    // An old name or a typo is the usual reason a gift "does not work": say
    // which account it went to so the operator can check it is the phone's.
    refuse(found.length === 1 ? '' : 'no player with that name');
    userId = String(found[0]!['id']);
    username = String(found[0]!['username']);
  }
  refuse(isUserId(userId) ? '' : 'invalid user');
  const revoke = req['revoke'] === true;
  const owned = setGranted(nk, userId as string, id, revoke, logger);
  fitLook(nk, logger, userId as string);
  logger.info('grant_unlock %s %s %s', revoke ? 'revoked' : 'granted', id, userId as string);
  const seen = nk.sqlQuery('SELECT username, create_time, update_time FROM users WHERE id = $1::uuid', [userId as string])[0];
  return JSON.stringify({
    userId, username: seen ? String(seen['username']) : username, owned,
    created: seen ? String(seen['create_time']) : '', lastSeen: seen ? String(seen['update_time']) : '',
  });
};
