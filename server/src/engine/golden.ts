/**
 * Golden games: full games recorded from fixed seeds, so a second copy of the
 * rules (the GDScript engine the app uses offline, docs/design/offline-play.md)
 * can replay them and prove it plays exactly like this one.
 *
 * Every step stores what a port must reproduce: the active seat's view (which
 * carries the legal moves and the draw cost), the move the heuristic bot
 * picks, the timeout move, the move actually applied, its events, and the
 * full state after it. Bot randomness comes from its own seeded mulberry32
 * stream, so bot choices are reproducible too.
 *
 * Pure engine code (no fs, no Nakama). golden.test.ts writes and checks the
 * files in shared/golden/.
 */
import { autoAction } from './auto';
import { botAction } from './bot';
import { MAX_SEATS, MIN_SEATS } from './companies';
import { applyAction, computeDividends, createGame, type SeatDef } from './game';
import { makeRng } from './rng';
import type { Action, Card, DividendResult, GameEvent, GameState, PlayerView, Seat } from './types';
import { playerView } from './view';

/**
 * How a seat chooses its moves in a recorded game.
 * - `bot`: the heuristic bot (real games), rng from the game's bot stream.
 * - `auto`: autoAction with tie-break 0 (tutorial bots, and timeouts).
 * - `auto_tie`: autoAction with a tie-break drawn from the bot stream.
 * - `timeout`: a human who never moves; autoAction tie-break 0, applied as an
 *   auto move so the seat's autoMoves count climbs.
 */
export type SeatPolicy = 'bot' | 'auto' | 'auto_tie' | 'timeout';

export interface GoldenSpec {
  name: string;
  /** Game seed: shuffles the deck and the seat order. */
  seed: number;
  /** Seed of the separate rng stream the bot and auto_tie seats draw from. */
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
  /** What the heuristic bot would pick here (draws one value per call from the bot stream when it scores). */
  bot: Action;
  /** What autoAction picks here with tie-break 0. */
  auto: Action;
  /** The move applied, and whether it went in as an auto move. */
  action: Action;
  auto_move: boolean;
  events: GameEvent[];
  /** Full state after the move, on checkpoint steps only. */
  state?: GameState;
}

export interface GoldenGame {
  format: 1;
  spec: GoldenSpec;
  seats: SeatDef[];
  /** createGame's result. */
  start: GameState;
  steps: GoldenStep[];
  /** The final state (also on the last step). */
  end: GameState;
  /** Every seat's view, then a spectator's (null), once the game has ended. */
  endViews: PlayerView[];
}

/** Bump when the file layout changes (not when the rules do). */
export const GOLDEN_FORMAT = 1;

/**
 * Every CHECKPOINT-th step, and the last one, carries the whole view and
 * state. WHY not every step: that made the set 5 MB; the legal lists, bot
 * choices and events of every step already catch a port drifting within a
 * step or two, and the checkpoints pin down exactly which field drifted.
 */
export const CHECKPOINT = 8;

/** Stops a broken engine from looping forever; a real game ends well before this. */
const MAX_STEPS = 400;

const BOT_NAMES = ['Ada', 'Bo', 'Cal', 'Dee', 'Eli', 'Fay', 'Gus'];

/** Seat definitions for a spec: `bot` seats are bots, the rest stand in for humans. */
export function goldenSeats(spec: GoldenSpec): SeatDef[] {
  return spec.policies.map((p, i) => ({
    id: p === 'bot' || p === 'auto' || p === 'auto_tie' ? `bot:${i}` : `p${i}`,
    name: BOT_NAMES[i] as string,
    isBot: p !== 'timeout',
  }));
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
    const bot = botAction(state, botRng.next);
    const auto = autoAction(state, 0);
    const policy = policyById[(state.seats[seat] as { id: string }).id] as SeatPolicy;
    let action: Action;
    if (policy === 'bot') action = bot;
    else if (policy === 'auto_tie') action = autoAction(state, botRng.next());
    else action = auto;
    const autoMove = policy === 'timeout';
    const result = applyAction(state, seat, action, now, autoMove);
    state = result.state;
    const step: GoldenStep = {
      n,
      now,
      seat,
      legal: view.legal,
      drawCost: view.drawCost,
      bot,
      auto,
      action,
      auto_move: autoMove,
      events: result.events,
    };
    if (n % CHECKPOINT === 0 || state.phase === 'ended') {
      step.view = view;
      step.state = state;
    }
    steps.push(step);
  }

  const endViews: PlayerView[] = [];
  for (let i = 0; i < state.seats.length; i++) endViews.push(playerView(state, i));
  endViews.push(playerView(state, null));
  return { format: GOLDEN_FORMAT, spec, seats, start, steps, end: state, endViews };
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
    ['auto_tie', 'auto_tie', 'auto_tie', 'auto_tie'],
    ['timeout', 'bot', 'bot'],
    ['timeout', 'auto', 'bot', 'auto_tie', 'bot'],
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
    clockStart: 1_700_000_000_000,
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
