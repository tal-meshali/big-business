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
import { DIVIDEND_CASES, DIVIDEND_SEED, GOLDEN_SPECS, recordDividendCases, recordGame, type GoldenGame } from './golden';
import type { GameState } from './types';

const DIR = join(__dirname, '../../../shared/golden');
const DIVIDENDS_FILE = 'dividends.json';
const INDEX_FILE = 'index.json';
const WRITE = process.env['GOLDEN_WRITE'] === '1';

/** One step per line, so a rule change shows in a diff as the steps it changed. */
function serialize(game: GoldenGame): string {
  const { steps, endViews, ...head } = game;
  const lines: string[] = ['{'];
  const h = head as Record<string, unknown>;
  for (const k of Object.keys(h)) lines.push(`${JSON.stringify(k)}: ${JSON.stringify(h[k])},`);
  lines.push('"steps": [', steps.map((s) => JSON.stringify(s)).join(',\n'), '],');
  lines.push('"endViews": [', endViews.map((v) => JSON.stringify(v)).join(',\n'), ']');
  lines.push('}');
  return lines.join('\n') + '\n';
}

function serializeList(items: unknown[]): string {
  return '[\n' + items.map((i) => JSON.stringify(i)).join(',\n') + '\n]\n';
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
    `${diff ?? `${label}: same data, different layout`}\n` +
      'The engine no longer plays this recording the same way. If the rule or bot change is intended, run `npm run golden` and commit shared/golden/.',
  );
}

const games = GOLDEN_SPECS.map(recordGame);
const dividends = recordDividendCases(DIVIDEND_SEED, DIVIDEND_CASES);
const gameFiles = games.map((g) => `${g.spec.name}.json`);

if (WRITE) {
  mkdirSync(DIR, { recursive: true });
  for (const f of readdirSync(DIR)) if (f.endsWith('.json')) rmSync(join(DIR, f));
  games.forEach((g, i) => writeFileSync(join(DIR, gameFiles[i] as string), serialize(g)));
  writeFileSync(join(DIR, DIVIDENDS_FILE), serializeList(dividends));
  writeFileSync(join(DIR, INDEX_FILE), JSON.stringify({ games: gameFiles, dividends: DIVIDENDS_FILE }, null, 1) + '\n');
}

describe('golden games', () => {
  it('names are unique', () => {
    expect(new Set(gameFiles).size).toBe(gameFiles.length);
  });

  it('index lists exactly the recorded files', () => {
    const index = JSON.parse(readFileSync(join(DIR, INDEX_FILE), 'utf8')) as { games: string[]; dividends: string };
    expect(index).toEqual({ games: gameFiles, dividends: DIVIDENDS_FILE });
    const onDisk = readdirSync(DIR).filter((f) => f.endsWith('.json') && f !== INDEX_FILE).sort();
    expect(onDisk).toEqual(gameFiles.concat(DIVIDENDS_FILE).sort());
  });

  games.forEach((game, i) => {
    it(`${game.spec.name} plays as recorded`, () => {
      expectFile(gameFiles[i] as string, serialize(game), game.spec.name);
    });
  });

  it('dividend cases resolve as recorded', () => {
    expectFile(DIVIDENDS_FILE, serializeList(dividends), 'dividends');
  });

  it('the set still covers the cases a port must get right', () => {
    const seatCounts = new Set<number>();
    const seen = { tokenMoves: 0, soldAfterDraw: 0, barredSale: 0, autoToBot: 0, deadlines: 0, tiedMajority: 0, shortfall: 0, sharedRank: 0 };
    for (const g of games) {
      seatCounts.add(g.seats.length);
      let state: GameState = g.start;
      for (const s of g.steps) {
        const prev = state;
        state = applyAction(prev, s.seat, s.action, s.now, s.auto_move).state;
        if (state.deadline > 0) seen.deadlines++;
        for (const e of s.events) if (e.type === 'token_moved') seen.tokenMoves++;
        if (prev.phase === 'play' && s.action.type === 'play_market' && prev.tookCompany === null) seen.soldAfterDraw++;
        const hand = prev.seats[s.seat]?.hand ?? [];
        if (prev.phase === 'play' && hand.some((c) => c.company === prev.tookCompany)) seen.barredSale++;
        if ((state.seats[s.seat]?.autoMoves ?? 0) >= 3) seen.autoToBot++;
      }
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
    expect([...seatCounts].sort()).toEqual([3, 4, 5, 6, 7]);
    for (const k of Object.keys(seen)) expect(seen[k as keyof typeof seen], k).toBeGreaterThan(0);
  });
});
