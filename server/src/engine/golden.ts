/**
 * Golden games: full games recorded from fixed seeds, so a second copy of the
 * rules (the GDScript engine the app uses offline, docs/design/offline-play.md)
 * can replay them and prove it plays exactly like this one.
 *
 * Every step stores what a port must reproduce: the active seat's legal moves
 * and draw cost, the move the heuristic bot picks (and how many random numbers
 * it drew), the timeout move, the move actually applied, its events, and a
 * summary of the state after it. Checkpoint steps add the whole view and
 * state. Bot randomness comes from its own seeded mulberry32 stream, so bot
 * choices are reproducible too.
 *
 * Pure engine code (no fs, no Nakama). golden.test.ts writes and checks the
 * files in shared/golden/.
 */
import { autoAction } from './auto';
import { botAction, botActionFromView } from './bot';
import { MAX_SEATS, MIN_SEATS } from './companies';
import { applyAction, cloneState, computeDividends, createGame, type SeatDef } from './game';
import { makeRng } from './rng';
import type { Action, Card, DividendResult, GameEvent, GameState, PlayerView, Seat } from './types';
import { playerView } from './view';

/**
 * How a seat chooses its moves in a recorded game.
 * - `bot`: the heuristic bot (real games), rng from the game's bot stream.
 * - `auto`: autoAction with tie-break 0 (tutorial bots, and timeouts).
 * - `timeout`: a human who never moves; autoAction tie-break 0, applied as an
 *   auto move so the seat's autoMoves count climbs.
 * - `flaky`: a human who times out three turns in a row, then plays two
 *   (as the heuristic bot would), so autoMoves climbs to 3 and resets.
 */
export type SeatPolicy = 'bot' | 'auto' | 'timeout' | 'flaky';

/** Turns in each `flaky` cycle, and how many of them time out. */
const FLAKY_CYCLE = 5;
const FLAKY_TIMEOUTS = 3;

/**
 * The state after a move, small enough for every step. WHY: full states on
 * every step made the set 5 MB; this catches a port drifting on the very step
 * it drifts, and the checkpoints then show the exact field.
 */
export interface GoldenSummary {
  active: number;
  phase: GameState['phase'];
  turn: number;
  seq: number;
  tookCompany: GameState['tookCompany'];
  deadline: number;
  supply: number;
  /** Per seat: [bronze, gold, autoMoves, hand size, portfolio size]. */
  seats: number[][];
  /** Coins on each Market share, in Market order. */
  market: number[];
  tokens: GameState['tokens'];
}

export interface GoldenSpec {
  name: string;
  /** Game seed: shuffles the deck and the seat order. */
  seed: number;
  /** Seed of the separate rng stream the heuristic bot draws from. */
  botSeed: number;
  /** One policy per seat, in the order the seats are defined (before shuffling). */
  policies: SeatPolicy[];
  /** Seconds per step; with `clockStart` > 0 this exercises deadlines. */
  stepSeconds: number;
  /** Epoch ms of the first step; 0 leaves every deadline at 0. Each move adds 1000. */
  clockStart: number;
}

export interface GoldenStep {
  /** Number of the step in this game, from 1. */
  n: number;
  /** Clock passed to applyAction (0 when the game runs without a clock). */
  now: number;
  seat: number;
  /** The active seat's legal moves and draw cost before the move (its view's `legal` and `drawCost`). */
  legal: Action[];
  drawCost: number | null;
  /** The active seat's whole view before the move, on checkpoint steps only. */
  view?: PlayerView;
  /** What the heuristic bot would pick here. */
  bot: Action;
  /** How many numbers the bot drew from the bot stream to pick it (0 when it had one move or returned early). */
  botDraws: number;
  /** What autoAction picks here with tie-break 0. */
  auto: Action;
  /** The move applied, and whether it went in as an auto move. */
  action: Action;
  auto_move: boolean;
  events: GameEvent[];
  after: GoldenSummary;
  /** Full state after the move, on checkpoint steps only. */
  state?: GameState;
  /** A spectator's view after the move, on checkpoint steps only. */
  spectator?: PlayerView;
}

export interface GoldenGame {
  format: 1;
  spec: GoldenSpec;
  seats: SeatDef[];
  /** createGame's result. */
  start: GameState;
  /** The last step carries the final state. */
  steps: GoldenStep[];
  /** Every seat's view, then a spectator's (null), once the game has ended. */
  endViews: PlayerView[];
}

/**
 * Bump when the file layout changes (not when the rules do), once the
 * GDScript port reads these files; until then the layout may still change.
 */
export const GOLDEN_FORMAT = 1;

/**
 * Every CHECKPOINT-th step, and the last one, carries the whole view and
 * state. WHY odd: a turn is two steps (take, then play), so an odd interval
 * checkpoints take steps and play steps alike.
 */
export const CHECKPOINT = 7;

/** Stops a broken engine from looping forever; a real game ends well before this. */
const MAX_STEPS = 400;

const BOT_NAMES = ['Ada', 'Bo', 'Cal', 'Dee', 'Eli', 'Fay', 'Gus'];

/** Seat definitions for a spec: `bot` seats are bots, the rest stand in for humans. */
export function goldenSeats(spec: GoldenSpec): SeatDef[] {
  return spec.policies.map((p, i) => ({
    id: p === 'bot' || p === 'auto' ? `bot:${i}` : `p${i}`,
    name: BOT_NAMES[i] as string,
    isBot: p !== 'timeout' && p !== 'flaky',
  }));
}

export function summarize(state: GameState): GoldenSummary {
  return {
    active: state.active,
    phase: state.phase,
    turn: state.turn,
    seq: state.seq,
    tookCompany: state.tookCompany,
    deadline: state.deadline,
    supply: state.supply.length,
    seats: state.seats.map((s) => [s.bronze, s.gold, s.autoMoves, s.hand.length, s.portfolio.length]),
    market: state.market.map((m) => m.coins),
    tokens: state.tokens.slice(),
  };
}

/** Plays one game to the end and records it. Deterministic for a given spec. */
export function recordGame(spec: GoldenSpec): GoldenGame {
  const seats = goldenSeats(spec);
  const policyById: { [id: string]: SeatPolicy } = {};
  seats.forEach((d, i) => {
    policyById[d.id] = spec.policies[i] as SeatPolicy;
  });
  const botRng = makeRng(spec.botSeed);
  const now0 = spec.clockStart;
  let state = createGame(seats, spec.seed, { stepSeconds: spec.stepSeconds }, now0);
  const start = state;
  const steps: GoldenStep[] = [];

  while (state.phase !== 'ended') {
    if (steps.length >= MAX_STEPS) throw new Error(`${spec.name}: no end after ${MAX_STEPS} steps`);
    const n = steps.length + 1;
    const now = now0 > 0 ? now0 + n * 1000 : 0;
    const seat = state.active;
    const view = playerView(state, seat);
    // WHY both choices every step: the port must match each policy in every
    // position, not just the one this seat happens to use. The bot draws from
    // the shared stream each time, so the stream position is part of the
    // record and the port must call it in the same order.
    let botDraws = 0;
    const bot = botAction(state, () => {
      botDraws++;
      return botRng.next();
    });
    const auto = autoAction(state, 0);
    const policy = policyById[(state.seats[seat] as { id: string }).id] as SeatPolicy;
    // The seat's own turn number (0, 1, 2...), for the flaky cycle.
    const ownTurn = Math.floor((state.turn - 1) / state.seats.length);
    const timesOut = policy === 'timeout' || (policy === 'flaky' && ownTurn % FLAKY_CYCLE < FLAKY_TIMEOUTS);
    let action: Action;
    if (policy === 'auto' || timesOut) action = auto;
    else action = bot;
    const autoMove = timesOut;
    const result = applyAction(state, seat, action, now, autoMove);
    state = result.state;
    const step: GoldenStep = {
      n,
      now,
      seat,
      legal: view.legal,
      drawCost: view.drawCost,
      bot,
      botDraws,
      auto,
      action,
      auto_move: autoMove,
      events: result.events,
      after: summarize(state),
    };
    if (n % CHECKPOINT === 0 || state.phase === 'ended') {
      step.view = view;
      step.state = state;
      step.spectator = playerView(state, null);
    }
    steps.push(step);
  }

  const endViews: PlayerView[] = [];
  for (let i = 0; i < state.seats.length; i++) endViews.push(playerView(state, i));
  endViews.push(playerView(state, null));
  return { format: GOLDEN_FORMAT, spec, seats, start, steps, endViews };
}

/**
 * The recorded set. Covers every table size (3 to 7), both bot policies, the
 * tutorial policy, timed-out humans, a running clock, and enough games that
 * dividend shortfalls, majority ties and shared ranks all occur (golden.test.ts
 * checks that they do, so a re-recorded set cannot quietly lose them).
 */
export const GOLDEN_SPECS: GoldenSpec[] = (() => {
  const specs: GoldenSpec[] = [];
  const policySets: SeatPolicy[][] = [
    ['bot', 'bot', 'bot'],
    ['bot', 'bot', 'bot', 'bot'],
    ['bot', 'bot', 'bot', 'bot', 'bot'],
    ['bot', 'bot', 'bot', 'bot', 'bot', 'bot'],
    ['bot', 'bot', 'bot', 'bot', 'bot', 'bot', 'bot'],
    ['auto', 'auto', 'auto'],
    ['auto', 'bot', 'auto', 'bot'],
    ['timeout', 'bot', 'bot'],
    ['timeout', 'auto', 'bot', 'auto', 'bot'],
    ['flaky', 'bot', 'bot', 'flaky'],
  ];
  policySets.forEach((policies, i) => {
    for (let k = 0; k < 2; k++) {
      specs.push({
        name: `${policies.length}p-${policies.join('-')}-${k + 1}`,
        seed: 1000 + i * 37 + k * 101,
        botSeed: 7000 + i * 13 + k * 59,
        policies,
        stepSeconds: 30,
        clockStart: 0,
      });
    }
  });
  // A running clock, so deadlines are recorded as numbers rather than 0.
  specs.push({
    name: '4p-clock',
    seed: 424242,
    botSeed: 99,
    policies: ['timeout', 'bot', 'auto', 'bot'],
    stepSeconds: 20,
    clockStart: 1700000000000,
  });
  return specs;
})();

export interface GoldenDividendSeat {
  portfolio: Card[];
  bronze: number;
  gold: number;
}

export interface GoldenDividendCase {
  /** Seats at dividend day: portfolios and coins. Build a state with these seats (empty hands) and call computeDividends. */
  seats: GoldenDividendSeat[];
  /** computeDividends' answer, and the seats' coins after it. */
  result: DividendResult;
  after: Array<{ bronze: number; gold: number }>;
}

/**
 * Random dividend-day positions with their results. WHY on top of the games:
 * full games rarely end in shared ranks or deep shortfalls, while these hit
 * majority ties, partial payment and tie-broken ranks hundreds of times.
 */
export function recordDividendCases(seed: number, count: number): GoldenDividendCase[] {
  const rng = makeRng(seed);
  const out: GoldenDividendCase[] = [];
  for (let k = 0; k < count; k++) {
    const seatCount = MIN_SEATS + rng.int(MAX_SEATS - MIN_SEATS + 1);
    const defs: SeatDef[] = [];
    for (let i = 0; i < seatCount; i++) defs.push({ id: `p${i}`, name: `P${i}`, isBot: false });
    const state = createGame(defs, 1 + rng.int(0x7fffffff), { stepSeconds: 0 });
    // Deal every share outside `removed` to a random seat's portfolio (or
    // leave it out), and give small, often equal, coin counts so ties happen.
    const pool: Card[] = state.supply.concat(...state.seats.map((s) => s.hand));
    for (const s of state.seats) {
      s.hand = [];
      s.portfolio = [];
      s.bronze = rng.int(6);
      s.gold = rng.int(3);
    }
    state.supply = [];
    for (const card of pool) {
      const pick = rng.int(seatCount + 2);
      if (pick < seatCount) (state.seats[pick] as Seat).portfolio.push(card);
    }
    const seats = state.seats.map((s) => ({ portfolio: s.portfolio.slice(), bronze: s.bronze, gold: s.gold }));
    const result = computeDividends(state);
    out.push({ seats, result, after: state.seats.map((s) => ({ bronze: s.bronze, gold: s.gold })) });
  }
  return out;
}

export const DIVIDEND_SEED = 31337;
export const DIVIDEND_CASES = 150;

export interface GoldenBotCase {
  /** `as_played`, `stalled` (turn pushed later) or `crowded` (extra Market shares). */
  variant: string;
  /** The position. The bot decides from playerView(state, state.active). */
  state: GameState;
  /** That view's legal moves and draw cost. */
  legal: Action[];
  drawCost: number | null;
  /** First number of the bot stream for this case: makeRng(rngSeed). */
  rngSeed: number;
  bot: Action;
  botDraws: number;
}

/**
 * Bot decisions from the first checkpoints of each recorded game (take and
 * play steps), as played and altered. WHY: the bot's stall guard (draw when the
 * table keeps cycling Market shares) never fires in natural games, so
 * `stalled` pushes the turn number STALL_PUSH turns later; `crowded` covers
 * draw costs above 3. Each view also checks a port's playerView.
 */
export function recordBotCases(games: GoldenGame[]): GoldenBotCase[] {
  const out: GoldenBotCase[] = [];
  let rngSeed = 1;
  for (const g of games) {
    const taken = { take: 0, play: 0 };
    for (const step of g.steps) {
      const state = step.state;
      if (!state || state.phase === 'ended' || taken[state.phase] >= BOT_CASES_PER_GAME) continue;
      taken[state.phase]++;
      // WHY play steps too: a stalled bot also plays differently (it keeps the
      // Market from growing); crowding only matters for a take.
      const variants = state.phase === 'take' ? ['as_played', 'stalled', 'crowded'] : ['as_played', 'stalled'];
      for (const variant of variants) {
        const pushed = cloneState(state);
        if (variant === 'stalled') pushed.turn += STALL_PUSH;
        // WHY crowded: real games rarely hold more than 3 Market shares, so
        // this moves Supply shares onto the Market to record draw costs and
        // legal lists with 4 to 7 of them.
        if (variant === 'crowded') {
          while (pushed.market.length < CROWDED_MARKET && pushed.supply.length > 1) {
            pushed.market.push({ card: pushed.supply.pop() as Card, coins: pushed.market.length % 3 });
          }
        }
        const view = playerView(pushed, pushed.active);
        const rng = makeRng(rngSeed);
        let botDraws = 0;
        const bot = botActionFromView(view, () => {
          botDraws++;
          return rng.next();
        });
        out.push({ variant, state: pushed, legal: view.legal, drawCost: view.drawCost, rngSeed, bot, botDraws });
        rngSeed++;
      }
    }
  }
  return out;
}

const STALL_PUSH = 40;
const CROWDED_MARKET = 7;
/** Checkpoints used per game and phase (from its start), to keep the file small. */
const BOT_CASES_PER_GAME = 3;
