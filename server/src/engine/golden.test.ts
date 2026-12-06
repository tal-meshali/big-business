/**
 * Golden games (see golden.ts). The committed files in shared/golden/ must
 * match what this engine records now, byte for byte. That one check means
 * both "the engine still plays these games the same way" and, in CI, "the
 * recordings are current". After an intended rule or bot change, re-record
 * with `npm run golden` and commit shared/golden/ with the change.
 */
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { applyAction } from './game';
import { DIVIDEND_CASES, DIVIDEND_SEED, GOLDEN_SPECS, recordBotCases, recordDividendCases, recordGame, type GoldenGame } from './golden';
import type { GameState } from './types';

const DIR = join(__dirname, '../../../shared/golden');
const DIVIDENDS_FILE = 'dividends.json';
const BOT_FILE = 'bot_cases.json';
const INDEX_FILE = 'index.json';
const WRITE = process.env['GOLDEN_WRITE'] === '1';

/**
 * Rebuilds objects with their keys sorted. WHY: comparing files byte for byte
 * would otherwise fail on a harmless reorder of fields in an engine literal.
 */
function sorted(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(sorted);
  if (value !== null && typeof value === 'object') {
    const o = value as Record<string, unknown>;
    const out: Record<string, unknown> = {};
    for (const k of Object.keys(o).sort()) if (o[k] !== undefined) out[k] = sorted(o[k]);
    return out;
  }
  return value;
}

function line(value: unknown): string {
  return JSON.stringify(sorted(value));
}

/** One step per line, so a rule change shows in a diff as the steps it changed. */
function serialize(game: GoldenGame): string {
  const { steps, endViews, ...head } = game;
  const h = head as Record<string, unknown>;
  const lines: string[] = ['{'];
  for (const k of Object.keys(h).sort()) lines.push(`${JSON.stringify(k)}: ${line(h[k])},`);
  lines.push('"steps": [', steps.map(line).join(',\n'), '],');
  lines.push('"endViews": [', endViews.map(line).join(',\n'), ']');
  lines.push('}');
  return lines.join('\n') + '\n';
}

function serializeList(items: unknown[]): string {
  return '[\n' + items.map(line).join(',\n') + '\n]\n';
}

/** First place two recordings differ, as "game.steps[11].events[0].cost: 2 != 3". */
function firstDifference(want: unknown, got: unknown, path: string): string | null {
  if (typeof want !== typeof got || Array.isArray(want) !== Array.isArray(got) || (want === null) !== (got === null)) {
    return `${path}: ${JSON.stringify(want)} != ${JSON.stringify(got)}`;
  }
  if (want !== null && typeof want === 'object') {
    const w = want as Record<string, unknown>;
    const g = got as Record<string, unknown>;
    for (const k of new Set([...Object.keys(w), ...Object.keys(g)])) {
      const d = firstDifference(w[k], g[k], Array.isArray(want) ? `${path}[${k}]` : `${path}.${k}`);
      if (d) return d;
    }
    return null;
  }
  return want === got ? null : `${path}: ${JSON.stringify(want)} != ${JSON.stringify(got)}`;
}

/** Fails with the first differing field when a committed file is not what the engine makes now. */
function expectFile(file: string, fresh: string, label: string): void {
  const path = join(DIR, file);
  if (!existsSync(path)) throw new Error(`${path} is missing: run npm run golden`);
  const text = readFileSync(path, 'utf8');
  if (text === fresh) return;
  const diff = firstDifference(JSON.parse(text), JSON.parse(fresh), label);
  throw new Error(
    `${diff ?? `${label}: same data, different layout (Windows line endings? shared/golden must be LF)`}\n` +
      'The engine no longer plays this recording the same way. If the rule or bot change is intended, run `npm run golden` and commit shared/golden/.',
  );
}

// WHY catch here: games are recorded when the file loads, so an engine that
// throws would otherwise fail the whole file without naming the game.
const recorded = GOLDEN_SPECS.map((spec) => {
  try {
    return { spec, game: recordGame(spec), error: null as string | null };
  } catch (e) {
    return { spec, game: null, error: `${spec.name}: the engine threw while recording: ${String(e)}` };
  }
});
const games = recorded.map((r) => r.game).filter((g): g is GoldenGame => g !== null);
const dividends = recordDividendCases(DIVIDEND_SEED, DIVIDEND_CASES);
const botCases = recordBotCases(games);
const crashes = recorded.map((r) => r.error).filter((e): e is string => e !== null);
const gameFiles = GOLDEN_SPECS.map((s) => `${s.name}.json`);

if (WRITE && crashes.length === 0) {
  mkdirSync(DIR, { recursive: true });
  for (const f of readdirSync(DIR)) if (f.endsWith('.json')) rmSync(join(DIR, f));
  for (const g of games) writeFileSync(join(DIR, `${g.spec.name}.json`), serialize(g));
  writeFileSync(join(DIR, DIVIDENDS_FILE), serializeList(dividends));
  writeFileSync(join(DIR, BOT_FILE), serializeList(botCases));
  writeFileSync(join(DIR, INDEX_FILE), JSON.stringify({ games: gameFiles, dividends: DIVIDENDS_FILE, botCases: BOT_FILE }, null, 1) + '\n');
}

describe('golden games', () => {
  it('names are unique', () => {
    expect(new Set(gameFiles).size).toBe(gameFiles.length);
  });

  it('index lists exactly the recorded files', () => {
    const index = JSON.parse(readFileSync(join(DIR, INDEX_FILE), 'utf8')) as unknown;
    expect(index).toEqual({ games: gameFiles, dividends: DIVIDENDS_FILE, botCases: BOT_FILE });
    const onDisk = readdirSync(DIR).filter((f) => f.endsWith('.json') && f !== INDEX_FILE).sort();
    expect(onDisk).toEqual(gameFiles.concat(DIVIDENDS_FILE, BOT_FILE).sort());
  });

  for (const r of recorded) {
    it(`${r.spec.name} plays as recorded`, () => {
      if (!r.game) throw new Error(r.error ?? 'not recorded');
      expectFile(`${r.spec.name}.json`, serialize(r.game), r.spec.name);
    });
  }

  it('dividend cases resolve as recorded', () => {
    expectFile(DIVIDENDS_FILE, serializeList(dividends), 'dividends');
  });

  it('bot cases decide as recorded', () => {
    expectFile(BOT_FILE, serializeList(botCases), 'botCases');
  });

  it('the set still covers the cases a port must get right', () => {
    const seatCounts = new Set<number>();
    const crowdedSizes = new Set<number>();
    const seen = {
      tokenMoves: 0,
      soldAfterDraw: 0,
      saleBarredAfterMarketTake: 0,
      drawUnaffordable: 0,
      takeBarredByOwnToken: 0,
      botStallReturn: 0,
      autoMovesReach3: 0,
      autoMovesReset: 0,
      deadlines: 0,
      takeCheckpoints: 0,
      playCheckpoints: 0,
      tiedMajority: 0,
      shortfall: 0,
      sharedRank: 0,
      drawCostAbove3: 0,
      botStallPlay: 0,
      autoCrowded: 0,
    };
    for (const g of games) {
      seatCounts.add(g.seats.length);
      let state: GameState = g.start;
      for (const s of g.steps) {
        const prev = state;
        state = applyAction(prev, s.seat, s.action, s.now, s.auto_move).state;
        const me = prev.seats[s.seat];
        if (!me) throw new Error('bad seat');
        if (state.deadline > 0) seen.deadlines++;
        for (const e of s.events) if (e.type === 'token_moved') seen.tokenMoves++;
        if (s.view) {
          if (s.view.phase === 'take') seen.takeCheckpoints++;
          else seen.playCheckpoints++;
        }
        if (prev.phase === 'take') {
          if (prev.supply.length > 0 && !s.legal.some((a) => a.type === 'take_supply')) seen.drawUnaffordable++;
          const barredTake = prev.market.some(
            (m) => prev.tokens[m.card.company] === s.seat && !s.legal.some((a) => a.type === 'take_market' && a.cardId === m.card.id),
          );
          if (barredTake) seen.takeBarredByOwnToken++;
        } else {
          if (s.action.type === 'play_market' && prev.tookCompany === null) seen.soldAfterDraw++;
          const barred = me.hand.some(
            (c) => !s.legal.some((a) => a.type === 'play_market' && a.cardId === c.id),
          );
          if (barred) seen.saleBarredAfterMarketTake++;
          const after = state.seats[s.seat]?.autoMoves ?? 0;
          if (after >= 3) seen.autoMovesReach3++;
          if (me.autoMoves > 0 && after === 0) seen.autoMovesReset++;
        }
      }
      expect(state, g.spec.name).toEqual(g.steps[g.steps.length - 1]?.state);
    }
    for (const b of botCases) {
      if (b.botDraws === 0 && b.legal.length > 1) seen.botStallReturn++;
      if (b.variant === 'stalled' && b.state.phase === 'play') seen.botStallPlay++;
      if (b.variant === 'crowded' && b.state.phase === 'play' && b.state.market.length >= 4) seen.autoCrowded++;
      if (b.variant === 'crowded') crowdedSizes.add(b.state.market.length);
      if ((b.drawCost ?? 0) > 3) seen.drawCostAbove3++;
    }
    for (const d of dividends) {
      for (const c of d.result.companies) {
        if (c.majority !== null) continue;
        const holders = d.seats.filter((seat) => seat.portfolio.some((card) => card.company === c.company)).length;
        if (holders >= 2) seen.tiedMajority++;
      }
      const owedBy: number[] = d.seats.map(() => 0);
      for (const c of d.result.companies) for (const p of c.payments) owedBy[p.from] = (owedBy[p.from] as number) + p.coins;
      d.seats.forEach((seat, i) => {
        if ((owedBy[i] as number) > seat.bronze) seen.shortfall++;
      });
      const ranks = d.result.scores.map((sc) => sc.rank);
      if (new Set(ranks).size < ranks.length) seen.sharedRank++;
    }
    expect(crashes).toEqual([]);
    expect([...seatCounts].sort()).toEqual([3, 4, 5, 6, 7]);
    expect([...crowdedSizes].sort()).toEqual([4, 5, 6, 7]);
    for (const k of Object.keys(seen)) expect(seen[k as keyof typeof seen], k).toBeGreaterThan(0);
  });
});
