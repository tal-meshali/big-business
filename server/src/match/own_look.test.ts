import { describe, expect, it } from 'vitest';
import { chooseRoomDeck, sendDeck } from './room_deck';
import { writeArt } from './designer_store';
import { readCompanies, writeCompanies } from './founder_store';
import { rpcGetCardArt, rpcSetAgeBracket } from './rpc_designer';
import { rpcModerateCardArt } from './rpc_moderation';
import { rpcGetProfile } from './rpc_profile';
import type { MatchState } from './state';
import { ALICE, BOB, call, fakeNk, logger, serverCtx, userCtx } from './test_support';

const LOGO = 'ab'.repeat(32);

/** The player owns Founder and has one company with the logo LOGO. */
function founder(nk: nkruntime.Nakama, userId: string, active = true): void {
  nk.storageWrite([{ collection: 'purchases', key: 'owned', userId, value: { owned: ['founder'], syncedAt: 1 }, permissionRead: 1, permissionWrite: 0 }]);
  const rocket = { name: 'Rocket Mail', color: 'teal', logo: 'rocket', picture: LOGO };
  writeCompanies(nk, userId, { companies: [null, null, rocket, null, null, null], active }, readCompanies(nk, userId).version);
}

function room(hostId: string, isPrivate = true): MatchState {
  const seats = [ALICE, BOB];
  const presences: { [id: string]: nkruntime.Presence } = {};
  for (const id of seats) presences[id] = { userId: id, sessionId: 's' + id, username: id, node: 'n' } as nkruntime.Presence;
  const seatByUser: { [id: string]: number } = {};
  seats.forEach((id, i) => (seatByUser[id] = i));
  return {
    params: { isPrivate, minSeats: 3, maxSeats: 5, stepSeconds: 30, lobbyWaitSeconds: 20, tutorial: false, solo: false, seed: 0, hostId },
    presences, seatByUser, game: { seats: seats.map((id) => ({ id })) }, customDeck: null,
  } as unknown as MatchState;
}

/** A game against bots: one human, however it was started. */
function botGame(userId: string, params: object = { solo: true }): MatchState {
  const s = room(userId, false);
  s.params = { ...s.params, ...params };
  s.presences = { [userId]: s.presences[userId]! };
  s.seatByUser = { [userId]: 0 };
  s.game = { seats: [{ id: userId }, { id: 'bot:0' }, { id: 'bot:1' }] } as unknown as MatchState['game'];
  return s;
}

function dispatcher() {
  const sent: Array<{ deck: any; to: string[] }> = [];
  const d = { broadcastMessage: (_op: number, data: string, to: nkruntime.Presence[]) => sent.push({ deck: JSON.parse(data), to: to.map((p) => p.userId).sort() }) } as unknown as nkruntime.MatchDispatcher;
  return { sent, d };
}

/** Alice uses her companies; their logo picture waits for review. */
function withPendingLogo(nk: nkruntime.Nakama): string {
  founder(nk, ALICE);
  writeArt(nk, LOGO, { owner: ALICE, part: 'logo', data: 'QUJD', status: 'pending', createdAt: 1, reports: 0 }, '*');
  return LOGO;
}

describe('the look in the player\'s own games', () => {
  it('shows companies in bot games, however they started, but not the tutorial', () => {
    const { nk } = fakeNk();
    withPendingLogo(nk);
    for (const params of [{ solo: true, hostId: ALICE }, { solo: false, hostId: undefined }]) {
      const s = botGame(ALICE, params);
      chooseRoomDeck(s, nk, logger);
      expect(s.customDeck!.companies![2]).toMatchObject({ name: 'Rocket Mail' });
    }
    const t = botGame(ALICE, { tutorial: true });
    chooseRoomDeck(t, nk, logger);
    expect(t.customDeck).toBeNull();
    expect(t.ownLook).toBeNull();
    // Another person at a public table: the standard companies.
    const pub = room(ALICE, false);
    chooseRoomDeck(pub, nk, logger);
    expect(pub.customDeck).toBeNull();
    expect(pub.ownLook).toBeNull();
  });

  it('shows a picture under review to its uploader only', () => {
    const { nk } = fakeNk();
    const hash = withPendingLogo(nk);
    const pictures = (s: MatchState) => {
      const { sent, d } = dispatcher();
      chooseRoomDeck(s, nk, logger);
      sendDeck(s, nk, d);
      return sent.map((m) => [m.to, m.deck.companies && m.deck.companies[2].picture]);
    };
    expect(pictures(botGame(ALICE))).toEqual([[[ALICE], hash]]);
    expect(pictures(room(ALICE))).toEqual([[[ALICE], hash], [[BOB], null]]);
    // Rejoining gets the same version.
    const s = room(ALICE);
    chooseRoomDeck(s, nk, logger);
    for (const [id, want] of [[ALICE, hash], [BOB, null]] as const) {
      const { sent, d } = dispatcher();
      sendDeck(s, nk, d, [s.presences[id]!]);
      expect(sent).toHaveLength(1);
      expect(sent[0]!.deck.companies[2].picture).toBe(want);
    }
    call(rpcModerateCardArt, serverCtx, nk, { hash, verdict: 'approve' });
    expect(pictures(room(ALICE))).toEqual([[[ALICE, BOB].sort(), hash]]);
    call(rpcModerateCardArt, serverCtx, nk, { hash, verdict: 'reject', strike: false });
    expect(pictures(room(ALICE))).toEqual([[[ALICE, BOB].sort(), null]]);
  });

  it('shows a bot game\'s look to friends watching only as a public one, 13 or older', () => {
    const { nk } = fakeNk();
    withPendingLogo(nk);
    const s = botGame(ALICE);
    s.presences[BOB] = room(ALICE).presences[BOB]!;
    chooseRoomDeck(s, nk, logger);
    const lookOfBob = () => {
      const { sent, d } = dispatcher();
      sendDeck(s, nk, d);
      const owner = sent.find((m) => m.to.indexOf(ALICE) >= 0)!;
      expect(owner.deck.public).toBeUndefined();
      return sent.find((m) => m.to.indexOf(BOB) >= 0);
    };
    expect(lookOfBob()).toBeUndefined();
    call(rpcSetAgeBracket, userCtx(BOB), nk, { bracket: '16plus', region: 'US' });
    expect(lookOfBob()!.deck).toMatchObject({ public: true });
    expect(lookOfBob()!.deck.companies[2].picture).toBeNull();
  });

  it('serves a waiting picture to everyone who uploaded it, and nobody else', () => {
    const { nk } = fakeNk();
    const hash = withPendingLogo(nk);
    const got = (id: string) => Object.keys(call(rpcGetCardArt, userCtx(id), nk, { hashes: [hash] }).art);
    expect(got(ALICE)).toEqual([hash]);
    expect(got(BOB)).toEqual([]);
    // The same picture uploaded by Bob: one row, still under Alice.
    founder(nk, BOB);
    expect(got(BOB)).toEqual([hash]);
  });

  it('puts the look on the profile, for games with no server', () => {
    const { nk } = fakeNk();
    expect(call(rpcGetProfile, userCtx(BOB), nk, {}).tableLook).toBeNull();
    const hash = withPendingLogo(nk);
    expect(call(rpcGetProfile, userCtx(ALICE), nk, {}).tableLook.companies[2]).toMatchObject({ name: 'Rocket Mail', picture: hash });
    founder(nk, ALICE, false);
    expect(call(rpcGetProfile, userCtx(ALICE), nk, {}).tableLook).toBeNull();
  });
});
