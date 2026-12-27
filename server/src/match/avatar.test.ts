import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { AVATAR_COLORS, AVATAR_ITEMS, AVATAR_SLOTS, avatarItem, buyProblem, canWear, levelPieces, normalizeLook, priceOf, type AvatarLook } from './avatar';
import { settleGame, type SeatResult } from './awards';
import { claimDaily, coinsForGame, DEFAULT_XP_RATES, emptyProgress, LEVEL_COINS, normalizeProgress, START_COINS } from './progression';
import { rpcAvatar } from './rpc_avatar';
import { rpcGetProfile } from './rpc_profile';
import { rpcGrantUnlock } from './rpc_store';
import { ALICE, call, fakeNk, serverCtx, userCtx } from './test_support';
import { noteLook } from './views';
import { changeCoins } from './wallet';

const look = (over: Partial<AvatarLook> = {}): AvatarLook => ({ ...(normalizeLook({}) as AvatarLook), ...over });
const profileRow = (rows: Map<string, nkruntime.StorageObject>) => rows.get(`profile/progress/${ALICE}`)!;
const seed = (nk: nkruntime.Nakama, value: object) => nk.storageWrite([{ collection: 'profile', key: 'progress', userId: ALICE, value, permissionRead: 1, permissionWrite: 0 }]);

describe('catalog', () => {
  it('has unique ids, a free default per slot, and one way to get each piece', () => {
    expect(new Set(AVATAR_ITEMS.map((i) => i.id)).size).toBe(AVATAR_ITEMS.length);
    for (const slot of AVATAR_SLOTS) {
      const first = AVATAR_ITEMS.find((i) => i.slot === slot)!;
      expect([first.price, first.level]).toEqual([0, 0]);
    }
    for (const i of AVATAR_ITEMS) expect(i.price > 0 && i.level > 0).toBe(false);
  });

  it('matches the pieces the client draws, slot by slot and in order', () => {
    const gd = readFileSync('../client/scripts/game/avatar_look.gd', 'utf8');
    const block = gd.slice(gd.indexOf('const PIECES'), gd.indexOf('const COLORS'));
    for (const slot of AVATAR_SLOTS) {
      const line = block.split('\n').find((l) => l.trim().startsWith(`"${slot}":`))!;
      const ids = (line.slice(line.indexOf('[')).match(/"[^"]+"/g) || []).map((q) => q.slice(1, -1));
      expect(ids).toEqual(AVATAR_ITEMS.filter((i) => i.slot === slot).map((i) => i.id));
    }
    for (const key of Object.keys(AVATAR_COLORS) as Array<keyof typeof AVATAR_COLORS>) expect(gd).toContain(`"${key}": ${AVATAR_COLORS[key]}`);
  });

  it('gates rare animals by level and lists what a level brings', () => {
    const at = (level: number) => ({ level, wardrobe: [], everything: false });
    expect(canWear('dinosaur', at(14))).toBe(false);
    expect(canWear('dinosaur', at(15))).toBe(true);
    expect(levelPieces(6, 7)).toEqual(['giraffe']);
    expect(canWear('hat_top', { level: 99, wardrobe: [], everything: false })).toBe(false);
    expect(canWear('constructor', { level: 99, wardrobe: [], everything: true })).toBe(false);
  });

  it('scales prices by the operator percentage, to the nearest 5, never free', () => {
    const item = avatarItem('hat_beanie')!;
    expect([priceOf(item, 100), priceOf(item, 50), priceOf(item, 10), priceOf(item, 133)]).toEqual([40, 20, 5, 55]);
    expect(priceOf(avatarItem('lion')!, 100)).toBe(0);
  });
});

describe('looks', () => {
  it('repairs unknown pieces, wrong slots and colours out of range', () => {
    expect(normalizeLook(null)).toBeNull();
    expect(normalizeLook([])).toBeNull();
    const l = normalizeLook({ kind: 'cat', hat: 'cat', top: 'nope', skin: 99, topColor: 2.5, hairColor: 7 })!;
    expect(l).toMatchObject({ kind: 'cat', hat: 'hat_none', top: 'top_suit', skin: 0, topColor: 0, hairColor: 7 });
  });

  it('saves only pieces the player has, and shows them to friends', () => {
    const { nk, metadata, rows } = fakeNk();
    metadata.set(ALICE, { named: true });
    expect(() => call(rpcAvatar, userCtx(ALICE), nk, { do: 'wear', look: look({ kind: 'dinosaur' }) })).toThrow('locked piece');
    expect(() => call(rpcAvatar, userCtx(ALICE), nk, { do: 'wear' })).toThrow('invalid look');
    expect(rows.has(`profile/progress/${ALICE}`)).toBe(false);
    call(rpcAvatar, userCtx(ALICE), nk, { do: 'wear', look: look({ kind: 'fox', topColor: 3 }) });
    expect(metadata.get(ALICE)).toMatchObject({ named: true, look: { kind: 'fox', topColor: 3 } });
    expect(call(rpcGetProfile, userCtx(ALICE), nk, {}).progress.look.kind).toBe('fox');
  });

  it('puts the look on the seat and drops a piece whose grant was taken back', () => {
    const { nk } = fakeNk();
    seed(nk, { ...emptyProgress(), look: look({ kind: 'dinosaur', hat: 'hat_cap' }) });
    const s = {} as Parameters<typeof noteLook>[0];
    noteLook(s, nk, ALICE);
    expect(s.looks![ALICE]).toMatchObject({ kind: 'person', hat: 'hat_cap' });
  });

  it('takes a revoked piece off the stored look and off the copy friends see', () => {
    const { nk, metadata } = fakeNk();
    (nk as unknown as { sqlQuery: unknown }).sqlQuery = () => [];
    metadata.set(ALICE, { named: true });
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'all' });
    call(rpcAvatar, userCtx(ALICE), nk, { do: 'wear', look: look({ kind: 'dinosaur', hat: 'hat_cap' }) });
    expect(metadata.get(ALICE)).toMatchObject({ look: { kind: 'dinosaur' } });
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'all', revoke: true });
    expect(metadata.get(ALICE)).toMatchObject({ named: true, look: { kind: 'person', hat: 'hat_cap' } });
    expect(call(rpcGetProfile, userCtx(ALICE), nk, {}).progress.look.kind).toBe('person');
  });

  it('of two saves on the same row the second is told to try again, and nothing is lost', () => {
    const { nk, rows } = fakeNk();
    seed(nk, { ...emptyProgress(), coins: 100 });
    const write = nk.storageWrite;
    let raced = false;
    (nk as { storageWrite: typeof nk.storageWrite }).storageWrite = (reqs) => {
      if (!raced && reqs[0]!.collection === 'profile') {
        raced = true;
        changeCoins(nk, ALICE, 500);
      }
      return write(reqs);
    };
    expect(() => call(rpcAvatar, userCtx(ALICE), nk, { do: 'wear', look: look({ kind: 'fox' }) })).toThrow('try again');
    expect((profileRow(rows).value as { coins: number }).coins).toBe(600);
  });
});

describe('buying', () => {
  it('takes the coins and gives the piece once', () => {
    const { nk, rows } = fakeNk();
    const after = call(rpcAvatar, userCtx(ALICE), nk, { do: 'buy', id: 'hat_bowler', price: 80 });
    expect(after.coins).toBe(START_COINS - 80);
    expect(after.items.find((i: { id: string }) => i.id === 'hat_bowler').owned).toBe(true);
    expect((profileRow(rows).value as { wardrobe: string[] }).wardrobe).toEqual(['hat_bowler']);
    expect(() => call(rpcAvatar, userCtx(ALICE), nk, { do: 'buy', id: 'hat_bowler', price: 80 })).toThrow('already owned');
    expect(() => call(rpcAvatar, userCtx(ALICE), nk, { do: 'buy', id: 'hat_party', price: 60 })).toThrow('not enough coins');
    expect(call(rpcAvatar, userCtx(ALICE), nk, {}).coins).toBe(20);
  });

  it('refuses free, level and unknown pieces, and a price the player was not shown', () => {
    const c = { level: 1, wardrobe: [], everything: false };
    expect(buyProblem('hat_cap', 999, 999, 100, c)).toBe('not for sale');
    expect(buyProblem('lion', 999, 999, 100, c)).toBe('not for sale');
    expect(buyProblem('nope', 999, 999, 100, c)).toBe('not for sale');
    expect(buyProblem('hat_party', 60, 999, 150, c)).toBe('price changed');
    expect(buyProblem('hat_party', 60, 999, 50, c)).toBe('');
  });
});

describe('coins', () => {
  it('pay the base plus the final capital, half against only bots', () => {
    expect(coinsForGame(15, 3)).toBe(20);
    expect(coinsForGame(15, 1)).toBe(10);
    expect(coinsForGame(-3, 2)).toBe(5);
  });

  it('come with levels and the daily bonus, and older profiles get what their levels would have paid', () => {
    expect(normalizeProgress(null).coins).toBe(START_COINS);
    expect(normalizeProgress({ xp: 1240, level: 5 }).coins).toBe(START_COINS + 4 * LEVEL_COINS);
    expect(normalizeProgress({ xp: 1240, level: 5, coins: 3 }).coins).toBe(3);
    expect(normalizeProgress({ coins: -40 }).coins).toBe(-40);
    expect(claimDaily(emptyProgress(), Date.now()).progress.coins).toBe(START_COINS + 10);
  });

  it('are on the receipt with the pieces a level unlocked', () => {
    const r: SeatResult = { rank: 1, seats: 4, capital: 20, humans: 2, coins: 25 };
    const before = { ...emptyProgress(), xp: 440, level: 3 };
    const { progress, earnings } = settleGame(before, r, null, DEFAULT_XP_RATES, Date.now());
    expect(progress.level).toBe(4);
    expect(earnings).toMatchObject({ coins: 25 + LEVEL_COINS, coinsAfter: START_COINS + 25 + LEVEL_COINS, pieces: ['lion'] });
    expect(settleGame(before, { ...r, coins: undefined }, null, DEFAULT_XP_RATES, 0).earnings.coins).toBe(LEVEL_COINS);
  });

  it('changeCoins writes the balance and its record together, once', () => {
    const { nk, rows } = fakeNk();
    const record = (): nkruntime.StorageWriteRequest => ({ collection: 'purchases', key: 'tx-1', userId: ALICE, value: { n: 1 }, version: '*', permissionRead: 0, permissionWrite: 0 });
    expect(changeCoins(nk, ALICE, 500, [record()])).toBe(true);
    expect(changeCoins(nk, ALICE, 500, [record()])).toBe(false);
    expect((profileRow(rows).value as { coins: number }).coins).toBe(START_COINS + 500);
    expect(changeCoins(nk, ALICE, -9999, [], true)).toBe(false);
    expect(changeCoins(nk, ALICE, -1000)).toBe(true);
    expect((profileRow(rows).value as { coins: number }).coins).toBe(START_COINS - 500);
  });
});
