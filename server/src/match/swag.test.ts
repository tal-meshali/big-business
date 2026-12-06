import { describe, expect, it } from 'vitest';
import { readOwned, syncOwned } from './purchases';
import { rpcGetProfile } from './rpc_profile';
import { rpcGrantUnlock } from './rpc_store';
import { activeOwned, normalizeOwned, swagTier } from './store';
import { publishSwag, readSwag } from './swag';
import { ALICE, BOB, call, fakeNk, logger, serverCtx, userCtx } from './test_support';

describe('Founder includes Designer and the paid skins', () => {
  it('a bought Founder brings Designer and every paid skin, not Plus', () => {
    const owned = activeOwned(normalizeOwned({ owned: ['founder'] }), Date.now());
    expect(owned).toEqual(expect.arrayContaining(['founder', 'designer', 'back_gilded', 'back_blueprint', 'table_walnut']));
    expect(owned).not.toContain('plus');
  });

  it('Designer alone stays Designer alone', () => {
    expect(activeOwned(normalizeOwned({ owned: ['designer'] }), Date.now())).toEqual(['designer']);
  });

  it('holds through a RevenueCat sync of a bought Founder', () => {
    const { nk } = fakeNk({ subscriber: { entitlements: { founder: { expires_date: null } } } });
    syncOwned(nk, logger, { REVENUECAT_API_KEY: 'sk_test' }, ALICE);
    expect(readOwned(nk, ALICE).owned).toEqual(expect.arrayContaining(['founder', 'designer', 'table_walnut']));
  });
});

describe('swag tier', () => {
  it('Founder outranks Designer; nothing for neither', () => {
    expect(swagTier(['designer', 'founder'])).toBe('founder');
    expect(swagTier(['designer'])).toBe('designer');
    expect(swagTier(['plus', 'back_gilded'])).toBe('');
  });

  it('is published to the account metadata on a grant and dropped on revoke, keeping other keys', () => {
    const { nk, metadata } = fakeNk();
    (nk as unknown as { sqlQuery: () => unknown[] }).sqlQuery = () => [];
    metadata.set(ALICE, { named: true });
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'designer' });
    expect(metadata.get(ALICE)).toEqual({ named: true, swag: 'designer' });
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'founder' });
    expect(metadata.get(ALICE)!.swag).toBe('founder');
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'founder', revoke: true });
    call(rpcGrantUnlock, serverCtx, nk, { userId: ALICE, id: 'designer', revoke: true });
    expect(metadata.get(ALICE)).toEqual({ named: true });
  });

  it('get_profile answers the tier and backfills the metadata', () => {
    const { nk, rows, metadata } = fakeNk();
    rows.set(`purchases/owned/${ALICE}`, { collection: 'purchases', key: 'owned', userId: ALICE, value: { owned: [], syncedAt: 0, expires: {}, granted: ['all'] }, version: '1', permissionRead: 1, permissionWrite: 0, createTime: 0, updateTime: 0 } as nkruntime.StorageObject);
    expect(call(rpcGetProfile, userCtx(ALICE), nk, {}).swag).toBe('founder');
    expect(metadata.get(ALICE)!.swag).toBe('founder');
    expect(readSwag(nk, BOB)).toBe('');
  });

  it('never throws when the account cannot be written', () => {
    const { nk } = fakeNk();
    (nk as unknown as { accountUpdateId: () => void }).accountUpdateId = () => { throw new Error('down'); };
    expect(publishSwag(nk, logger, ALICE, ['founder'])).toBe('founder');
  });
});
