import { describe, expect, it } from 'vitest';
import { readOwned, syncOwned } from './purchases';
import { rpcGrantUnlock } from './rpc_store';
import { ALICE, BOB, call, fakeNk, logger, serverCtx, userCtx } from './test_support';

function named(nk: nkruntime.Nakama, users: { [name: string]: string }) {
  (nk as unknown as { sqlQuery: (q: string, p: string[]) => unknown[] }).sqlQuery = (_q, params) =>
    Object.keys(users).filter((n) => n.toLowerCase() === String(params[0]).toLowerCase()).map((n) => ({ id: users[n], username: n }));
}

describe('grant_unlock', () => {
  it('gives an account Founder without a purchase, by name or id', () => {
    const { nk } = fakeNk();
    named(nk, { Tal: ALICE });
    expect(readOwned(nk, ALICE).owned).toEqual([]);
    // Founder includes Designer and every paid skin.
    expect(call(rpcGrantUnlock, serverCtx, nk, { username: 'Tal', id: 'founder' })).toMatchObject({ userId: ALICE, username: 'Tal' });
    expect(readOwned(nk, ALICE).owned.sort()).toEqual(['back_blueprint', 'back_gilded', 'designer', 'founder', 'table_walnut']);
    expect(call(rpcGrantUnlock, serverCtx, nk, { username: 'tal', id: 'founder' }).username).toBe('Tal');
    call(rpcGrantUnlock, serverCtx, nk, { userId: BOB, id: 'designer' });
    expect(readOwned(nk, BOB).owned).toEqual(['designer']);
  });

  it('is for the operator only and checks what it is given', () => {
    const { nk } = fakeNk();
    named(nk, { Tal: ALICE });
    expect(() => call(rpcGrantUnlock, userCtx(ALICE), nk, { userId: ALICE, id: 'founder' })).toThrow('forbidden');
    expect(() => call(rpcGrantUnlock, serverCtx, nk, { username: 'Nobody', id: 'founder' })).toThrow('no player with that name');
    expect(() => call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'gold' })).toThrow('unknown id');
    expect(() => call(rpcGrantUnlock, serverCtx, nk, { userId: 'x', id: 'founder' })).toThrow('invalid user');
  });

  it('survives a RevenueCat sync, and revoking never takes a purchase away', () => {
    const bought = { subscriber: { entitlements: { designer: { expires_date: null } } } };
    const { nk } = fakeNk(bought);
    named(nk, {});
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'founder' });
    const env = { REVENUECAT_API_KEY: 'sk_test' };
    expect(syncOwned(nk, logger, env, ALICE).owned.sort()).toEqual(['back_blueprint', 'back_gilded', 'designer', 'founder', 'table_walnut']);
    expect(readOwned(nk, ALICE).owned.sort()).toEqual(['back_blueprint', 'back_gilded', 'designer', 'founder', 'table_walnut']);
    expect(call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'designer', revoke: true }).owned.sort()).toEqual(['back_blueprint', 'back_gilded', 'designer', 'founder', 'table_walnut']);
    expect(call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'founder', revoke: true }).owned).toEqual(['designer']);
  });

  it('"all" gives every skin and unlock, and keeps doing so', () => {
    const { nk } = fakeNk();
    named(nk, { Tal: ALICE });
    const owned: string[] = call(rpcGrantUnlock, serverCtx, nk, { username: 'Tal', id: 'all' }).owned;
    expect(owned).toEqual(expect.arrayContaining(['founder', 'designer', 'plus', 'back_gilded']));
    expect(readOwned(nk, ALICE).owned).toEqual(expect.arrayContaining(['founder', 'designer']));
    expect(call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'all', revoke: true }).owned).toEqual([]);
  });
});

describe('reset_age', () => {
  it('lets the operator undo a mistaken age, so the app asks again', async () => {
    const { rpcSetAgeBracket } = await import('./rpc_designer');
    const { rpcResetAge } = await import('./rpc_moderation');
    const { readStanding } = await import('./designer_store');
    const { nk } = fakeNk();
    named(nk, { Tal: ALICE });
    call(rpcSetAgeBracket, userCtx(ALICE), nk, { bracket: 'under13' });
    expect(readStanding(nk, ALICE).standing.ageBracket).toBe('under13');
    // The app itself never takes an older answer.
    expect(() => call(rpcSetAgeBracket, userCtx(ALICE), nk, { bracket: '16plus' })).toThrow();
    expect(() => call(rpcResetAge, userCtx(ALICE), nk, { userId: ALICE })).toThrow('forbidden');
    expect(call(rpcResetAge, serverCtx, nk, { username: 'tal' })).toEqual({ userId: ALICE, was: 'under13' });
    expect(readStanding(nk, ALICE).standing.ageBracket).toBe('');
    call(rpcSetAgeBracket, userCtx(ALICE), nk, { bracket: '16plus' });
    expect(readStanding(nk, ALICE).standing.ageBracket).toBe('16plus');
  });
});
