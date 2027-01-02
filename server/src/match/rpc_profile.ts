/** Profile RPCs: get_profile and claim_daily. Registered by main.ts. */
import { availableCosmetics, dropUnavailable } from './cosmetics';
import { requireUser } from './input';
import { trackActive } from './metrics';
import { loadCaller, readProgress, saveProfile } from './profile';
import { claimDaily, utcDate } from './progression';
import { readOwned } from './purchases';
import { profileExtras } from './rpc_quests';
import { hostLook } from './room_deck';
import { DESIGNER, FOUNDER, PLUS, swagTier } from './store';
import { publishSwag } from './swag';

export const rpcGetProfile: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  void payload;
  const now = Date.now();
  const userId = requireUser(ctx);
  // The lobby loads the profile on every visit, so this is the day-active signal.
  trackActive(nk, logger, userId, now);
  const stored = readProgress(nk, userId);
  const ownedRow = readOwned(nk, userId);
  const owned = ownedRow.owned;
  // WHY here too: accounts granted or bought before swag existed get their
  // mark the next time they open the lobby, with no sync needed. Only for
  // owners and for a timed unlock that may have lapsed (no sync removes
  // that): any other loss is published by the sync or grant that removed
  // it, so most players cost no extra account read.
  const tier = swagTier(owned);
  const timed = FOUNDER in ownedRow.expires || DESIGNER in ownedRow.expires;
  const swag = tier || timed ? publishSwag(nk, logger, userId, owned) : tier;
  // A lapsed Plus (or a refund the webhook missed) shows the default skin.
  const p = { ...stored, equipped: dropUnavailable(stored.equipped, availableCosmetics(stored.trackXp, owned, now)) };
  return JSON.stringify({ progress: p, dailyAvailable: p.lastDailyClaim !== utcDate(now), swag, ...tableLook(nk, logger, userId, owned), ...profileExtras(p, now, owned) });
};

/**
 * `tableLook`: the player's own card art and companies as their games show
 * them to themself (a DeckMessage, or null), for the phone to keep: games it
 * plays with no server show them too. Left out when it could not be read, so
 * the phone keeps the one it has.
 */
function tableLook(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string, owned: ReadonlyArray<string>): { tableLook?: ReturnType<typeof hostLook> } {
  if ([DESIGNER, FOUNDER, PLUS].every((id) => owned.indexOf(id) < 0)) return { tableLook: null };
  try {
    return { tableLook: hostLook(nk, userId, true) };
  } catch (e) {
    logger.warn('table look of %s failed: %s', userId, String(e));
    return {};
  }
}

/** RPC claim_daily: once per UTC day; streak grows on consecutive days. */
export const rpcClaimDaily: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  void logger; void payload;
  const row = loadCaller(ctx, nk);
  const userId = row.userId;
  const result = claimDaily(row.progress, Date.now());
  if (result.claimed) saveProfile(nk, userId, result.progress, row.version);
  return JSON.stringify({ claimed: result.claimed, xpAwarded: result.xpAwarded, coinsAwarded: result.progress.coins - row.progress.coins, progress: result.progress });
};

/**
 * RPC report_player: files a report into a moderation queue that only the
 * console can read (Apple 1.2 / Play UGC). Blocking is done client-side
 * through Nakama's friends API.
 *
 * WHY one row per (day, reporter, reported): repeated reports of the same
 * player update that row's count instead of growing the collection, and the
 * per-user rate limit bounds how many distinct rows a day one account adds.
 */
