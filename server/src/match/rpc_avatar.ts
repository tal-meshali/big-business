/**
 * The avatar RPC: the wardrobe with its prices, buying a piece with coins, and
 * saving what the player wears. Rules and catalog are in avatar.ts; coins,
 * bought pieces and the look are fields of the profile row, so a purchase
 * takes the coins and gives the piece in one versioned write.
 */
import { publishKey } from './account_meta';
import { allowedLook, avatarCatalog, avatarItem, buyProblem, lockedPiece, normalizeLook, priceOf, type AvatarItem, type AvatarLook, type Closet } from './avatar';
import { parseBody, readString, refuse, type Body } from './input';
import { loadCaller, loadProfile, readProgress, saveProfile } from './profile';
import { addCoins, type Progress } from './progression';
import { ownsEverything } from './purchases';
import { checkRate } from './ratelimit';
import { readRemoteConfig } from './rpc_config';

/** Account metadata key of the look; the friends list reads it. */
export const LOOK_KEY = 'look';

type Caller = ReturnType<typeof loadCaller>;

function closetOf(p: Progress, everything: boolean): Closet {
  return { level: p.level, wardrobe: p.wardrobe, everything };
}

/** The look `userId` shows others, or null when they never dressed. */
export function readLook(nk: nkruntime.Nakama, userId: string): AvatarLook | null {
  const p = readProgress(nk, userId);
  return p.look ? allowedLook(p.look, closetOf(p, ownsEverything(nk, userId))) : null;
}

/**
 * After an "all" grant was given or taken back: takes off what `userId` may
 * not wear any more, in the profile row and in the copy friends see. Never
 * throws: every reader that seats the look checks it again (readLook).
 */
export function fitLook(nk: nkruntime.Nakama, logger: nkruntime.Logger, userId: string): void {
  try {
    const { progress, version } = loadProfile(nk, userId);
    if (!progress.look) return;
    const look = allowedLook(progress.look, closetOf(progress, ownsEverything(nk, userId)));
    if (JSON.stringify(look) !== JSON.stringify(progress.look)) saveProfile(nk, userId, { ...progress, look }, version);
    publishKey(nk, logger, userId, LOOK_KEY, look);
  } catch (e) {
    logger.warn('look of %s not refitted: %s', userId, String(e));
  }
}

function state(p: Progress, everything: boolean, percent: number): string {
  const closet = closetOf(p, everything);
  return JSON.stringify({ coins: p.coins, level: p.level, look: allowedLook(p.look, closet), items: avatarCatalog(closet, percent) });
}

function buy(nk: nkruntime.Nakama, logger: nkruntime.Logger, row: Caller, req: Body, everything: boolean, percent: number): Progress {
  const id = readString(req, 'id', 32);
  const seen = typeof req['price'] === 'number' ? (req['price'] as number) : 0;
  const p = row.progress;
  refuse(buyProblem(id, seen, p.coins, percent, closetOf(p, everything)));
  const next = addCoins({ ...p, wardrobe: p.wardrobe.concat([id]) }, -priceOf(avatarItem(id) as AvatarItem, percent));
  saveProfile(nk, row.userId, next, row.version);
  logger.info('avatar piece %s bought by %s', id, row.userId);
  return next;
}

function wear(nk: nkruntime.Nakama, logger: nkruntime.Logger, row: Caller, req: Body, everything: boolean): Progress {
  const look = normalizeLook(req['look']);
  if (!look) return refuse('invalid look') as never;
  refuse(lockedPiece(look, closetOf(row.progress, everything)) ? 'locked piece' : '');
  const next: Progress = { ...row.progress, look };
  saveProfile(nk, row.userId, next, row.version);
  publishKey(nk, logger, row.userId, LOOK_KEY, look);
  return next;
}

/**
 * RPC avatar {do}: "state" (or nothing) reads, "buy" {id, price} buys a
 * piece at the price the player was shown, "wear" {look} saves what they
 * wear. Each answers {coins, level, look, items: [{id, slot, name, price,
 * level, owned}]}.
 * WHY one RPC: the wardrobe screen always wants the whole state back.
 */
export const rpcAvatar: nkruntime.RpcFunction = (ctx, logger, nk, payload) => {
  const row = loadCaller(ctx, nk);
  const req = parseBody(payload);
  const what = readString(req, 'do', 8);
  const everything = ownsEverything(nk, row.userId);
  const percent = readRemoteConfig(nk).avatarPricePercent;
  let p = row.progress;
  if (what === 'buy' || what === 'wear') checkRate(nk, row.userId, what === 'buy' ? 'avatar_buy' : 'avatar_wear', Date.now());
  if (what === 'buy') p = buy(nk, logger, row, req, everything, percent);
  if (what === 'wear') p = wear(nk, logger, row, req, everything);
  return state(p, everything, percent);
};
