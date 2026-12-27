/**
 * Player progression: XP and levels awarded at the end of a game, a daily
 * streak bonus, and the points written to the monthly season leaderboard.
 * XP (decision D23) fills the career level and the cosmetic track; coins
 * (decision D33) buy avatar pieces.
 * Pure functions; storage is handled by the caller.
 */

import { normalizeLook, normalizeWardrobe, type AvatarLook } from './avatar';

export const PROFILE_COLLECTION = 'profile';
export const PROFILE_KEY = 'progress';
export const SEASON_LEADERBOARD = 'season';

/** Progress on one quest: how far along and whether its XP was collected. */
export interface QuestProgress {
  progress: number;
  claimed: boolean;
}

/** Quest state keyed by the UTC day and ISO week it belongs to. */
export interface QuestState {
  /** UTC date (YYYY-MM-DD) the daily entries belong to, or ''. */
  day: string;
  daily: { [questId: string]: QuestProgress };
  /** ISO week (YYYY-Www) the weekly entries belong to, or ''. */
  week: string;
  weekly: { [questId: string]: QuestProgress };
}

export function emptyQuestState(): QuestState {
  return { day: '', daily: {}, week: '', weekly: {} };
}

export interface Progress {
  xp: number;
  level: number;
  gamesPlayed: number;
  wins: number;
  /** Consecutive daily claims. */
  streak: number;
  /** UTC date (YYYY-MM-DD) of the last daily claim, or ''. */
  lastDailyClaim: string;
  bestRank: number;
  /**
   * XP counted toward the free cosmetic track (cosmetics.ts TRACK). Every XP
   * award adds here too (addXp), so the track reads the one XP number of
   * decision D23 while a profile keeps the place it had on the track.
   */
  trackXp: number;
  quests: QuestState;
  /** Selected cosmetics by slot; ids from match/cosmetics.ts. */
  equipped: { cardBack: string; table: string };
  /** Coins to spend on avatar pieces (decision D33, wallet.ts). Below zero only after a refund. */
  coins: number;
  /** Avatar pieces bought with coins (avatar.ts). */
  wardrobe: string[];
  /** What the avatar wears; null until the player first dresses it. */
  look: AvatarLook | null;
}

/** Coins every player starts with: enough for a first piece or two. */
export const START_COINS = 100;
/** Coins for each level gained. */
export const LEVEL_COINS = 25;
/** Coins with the daily bonus. */
export const DAILY_COINS = 10;

export function emptyProgress(): Progress {
  return {
    xp: 0,
    level: 1,
    gamesPlayed: 0,
    wins: 0,
    streak: 0,
    lastDailyClaim: '',
    bestRank: 0,
    trackXp: 0,
    quests: emptyQuestState(),
    equipped: { cardBack: 'back_classic', table: 'table_green' },
    coins: START_COINS,
    wardrobe: [],
    look: null,
  };
}

/**
 * Fills fields missing from rows stored before quests and cosmetics existed.
 * WHY: storage rows are never migrated in place; every reader normalises.
 */
export function normalizeProgress(raw: (Partial<Progress> & { trackPoints?: unknown }) | null | undefined): Progress {
  const base = emptyProgress();
  if (!raw || typeof raw !== 'object') return base;
  const q = raw.quests;
  const e = raw.equipped;
  // Counters are finite non-negative integers; anything else falls back.
  const count = (v: unknown, fallback: number): number =>
    typeof v === 'number' && isFinite(v) && v >= 0 ? Math.floor(v) : fallback;
  const level = Math.max(1, count(raw.level, base.level));
  return {
    xp: count(raw.xp, base.xp),
    level,
    gamesPlayed: count(raw.gamesPlayed, base.gamesPlayed),
    wins: count(raw.wins, base.wins),
    streak: count(raw.streak, base.streak),
    lastDailyClaim: typeof raw.lastDailyClaim === 'string' ? raw.lastDailyClaim.slice(0, 10) : base.lastDailyClaim,
    bestRank: count(raw.bestRank, base.bestRank),
    // WHY: rows written before D23 hold quest points. Converting at the
    // rate the thresholds were scaled by keeps every unlocked cosmetic
    // unlocked and the bar at the same fraction.
    trackXp: raw.trackXp !== undefined ? count(raw.trackXp, base.trackXp) : count(raw.trackPoints, 0) * TRACK_XP_PER_POINT,
    quests: q && typeof q === 'object'
      ? { day: q.day || '', daily: q.daily || {}, week: q.week || '', weekly: q.weekly || {} }
      : base.quests,
    equipped: e && typeof e === 'object'
      ? { cardBack: typeof e.cardBack === 'string' ? e.cardBack : base.equipped.cardBack, table: typeof e.table === 'string' ? e.table : base.equipped.table }
      : base.equipped,
    // WHY: rows from before coins existed start with what their levels would have paid.
    coins: raw.coins !== undefined ? (typeof raw.coins === 'number' && isFinite(raw.coins) ? Math.trunc(raw.coins) : 0) : START_COINS + LEVEL_COINS * (level - 1),
    wardrobe: normalizeWardrobe(raw.wardrobe),
    look: normalizeLook(raw.look),
  };
}

/** XP one retired track point is worth; the track thresholds were scaled by the same factor. */
export const TRACK_XP_PER_POINT = 12;

/** The two numbers that turn a finished game into XP; operators tune them in Remote Config. */
export interface XpRates {
  /** XP for finishing a game. */
  base: number;
  /** XP per coin of final capital. */
  perCoin: number;
}

export const DEFAULT_XP_RATES: XpRates = { base: 20, perCoin: 2 };

/** The profile with `delta` more coins; the only place the balance changes (stored by wallet.ts or with the rest of the row). */
export function addCoins(p: Progress, delta: number): Progress {
  return { ...p, coins: p.coins + Math.trunc(delta) };
}

/** Adds XP to the career total and the cosmetic track, recomputes the level and pays the coins of each level gained. */
export function addXp(p: Progress, amount: number): Progress {
  const gain = Math.max(0, Math.floor(amount));
  const xp = p.xp + gain;
  const level = levelForXp(xp);
  return addCoins({ ...p, xp, level, trackXp: p.trackXp + gain }, LEVEL_COINS * Math.max(0, level - p.level));
}

/** Level thresholds grow quadratically: level n needs 50 * (n-1)^2 XP. */
export function levelForXp(xp: number): number {
  return Math.floor(Math.sqrt(Math.max(0, xp) / 50)) + 1;
}

export function xpForLevel(level: number): number {
  return 50 * (level - 1) * (level - 1);
}

/** What one finished game pays, split the way the earnings report shows it. */
export interface GameXp {
  /** XP for finishing. */
  finish: number;
  /** XP for the capital the player ended with. */
  capital: number;
  /** XP per coin after the bot-only halving; the report prints "capital x rate". */
  rate: number;
}

/**
 * XP for finishing a game: a fixed part plus a part linear in final capital
 * (decision D23). There is no win bonus: the winner already holds the most
 * capital. Games against only bots pay half.
 */
export function xpForGame(capital: number, humanCount: number, rates: XpRates = DEFAULT_XP_RATES): GameXp {
  const scale = humanCount >= 2 ? 1 : 0.5;
  const rate = rates.perCoin * scale;
  return {
    finish: Math.round(rates.base * scale),
    capital: Math.round(Math.max(0, capital) * rate),
    rate,
  };
}

/** The two numbers that turn a finished game into coins; operators tune them in Remote Config. */
export interface CoinRates {
  base: number;
  perCapital: number;
}

export const DEFAULT_COIN_RATES: CoinRates = { base: 5, perCapital: 1 };

/** Coins for finishing a game: the capital you end with goes home with you. Half against only bots, like XP. */
export function coinsForGame(capital: number, humanCount: number, rates: CoinRates = DEFAULT_COIN_RATES): number {
  const scale = humanCount >= 2 ? 1 : 0.5;
  return Math.round((rates.base + Math.max(0, capital) * rates.perCapital) * scale);
}

/** Season points: rank-based, only for games with at least two humans. */
export function seasonPointsForGame(rank: number, seatCount: number, humanCount: number): number {
  if (humanCount < 2) return 0;
  return Math.max(0, seatCount - rank) * 3 + (rank === 1 ? 5 : 0);
}

export function applyGameResult(p: Progress, rank: number, capital: number, humanCount: number, rates: XpRates = DEFAULT_XP_RATES): Progress {
  const game = xpForGame(capital, humanCount, rates);
  return {
    ...addXp(p, game.finish + game.capital),
    gamesPlayed: p.gamesPlayed + 1,
    wins: p.wins + (rank === 1 ? 1 : 0),
    bestRank: p.bestRank === 0 ? rank : Math.min(p.bestRank, rank),
  };
}

/** A forfeit counts as a game played, with no XP, win or season points. */
export function applyForfeit(p: Progress): Progress {
  return { ...p, gamesPlayed: p.gamesPlayed + 1 };
}

export function utcDate(ms: number): string {
  return new Date(ms).toISOString().slice(0, 10);
}

export interface DailyClaim {
  claimed: boolean;
  progress: Progress;
  xpAwarded: number;
}

/** Daily bonus: 10 XP plus 5 per streak day up to 7, and DAILY_COINS. Missing a day resets the streak. */
export function claimDaily(p: Progress, nowMs: number): DailyClaim {
  const today = utcDate(nowMs);
  if (p.lastDailyClaim === today) return { claimed: false, progress: p, xpAwarded: 0 };
  const yesterday = utcDate(nowMs - 86_400_000);
  const streak = p.lastDailyClaim === yesterday ? p.streak + 1 : 1;
  const xpAwarded = 10 + 5 * Math.min(streak, 7);
  const paid = addXp(p, xpAwarded);
  return { claimed: true, xpAwarded, progress: { ...addCoins(paid, DAILY_COINS), streak, lastDailyClaim: today } };
}
