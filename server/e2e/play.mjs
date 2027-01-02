/**
 * End-to-end test against a running Nakama (see README). Drives real matches
 * through the public API with the Nakama JS client:
 *   1. private room: 3 humans, ready-up, get-ready countdown, random legal
 *      play until dividend day
 *   2. illegal and malformed actions are rejected with OP_ERROR (match survives)
 *   3. leave and rejoin mid-game restores a view
 *   4. forfeit: a bot takes the seat, no rejoin, the match closes when
 *      every player has forfeited
 *   5. friends: mutual add, room invite notification, join by code, refusals
 *   5b. bad RPC payloads and the report rate limit are rejected cleanly
 *   6. quick play: 1 human, lobby wait, bots fill, game completes
 *   6b. play vs bots: a solo game starts at once and refuses strangers;
 *      "start now" ends a public lobby's wait, and only a private room's
 *      host may use it
 *   7. shop, Remote Config, push tokens and the analytics report (store and
 *      FCM keys are not set, so the shop answers "not configured")
 *   8. Designer: refused until unlocked (the unlock is seeded through the
 *      console API, as no store is configured), age gate, upload, the
 *      moderation queue, and the host's deck reaching a private room
 *   9. Plus: listed only when offered, ten deck slots, quick play opt-in,
 *      the host's skins on every seat, and stats recorded after a game
 * Exit code 0 on success.
 */
import WebSocket from 'ws';
import { Client } from '@heroiclabs/nakama-js';

globalThis.WebSocket = WebSocket;

const HOST = process.env.NAKAMA_HOST || '127.0.0.1';
const PORT = process.env.NAKAMA_PORT || '7350';
const KEY = process.env.NAKAMA_KEY || 'defaultkey';
const HTTP_KEY = process.env.NAKAMA_HTTP_KEY || 'defaulthttpkey';
const CONSOLE_PORT = process.env.NAKAMA_CONSOLE_PORT || '7351';
const CONSOLE_USER = process.env.NAKAMA_CONSOLE_USER || 'admin';
const CONSOLE_PASSWORD = process.env.NAKAMA_CONSOLE_PASSWORD || 'password';
const WEBHOOK_AUTH = process.env.REVENUECAT_WEBHOOK_AUTH || 'local-webhook-secret';

const OP_ACTION = 1, OP_READY = 2, OP_EMOTE = 3, OP_FORFEIT = 4, OP_START_NOW = 5, OP_VIEW = 10, OP_EVENTS = 11, OP_LOBBY = 12, OP_ERROR = 13, OP_EMOTE_SHOWN = 14, OP_FORFEITED = 15, OP_DECK = 16, OP_EARNINGS = 17;
const INVITE_CODE = 100; // notification code, see src/match/protocol.ts
const STARTING_COINS = 10;

const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);
const fail = (msg) => { console.error('FAIL:', msg); process.exit(1); };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function waitFor(check, ms, what) {
  const t0 = Date.now();
  while (!check()) {
    if (Date.now() - t0 > ms) fail(what);
    await sleep(50);
  }
}

let seed = 12345;
const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };

async function makePlayer(name) {
  const client = new Client(KEY, HOST, PORT, false);
  const session = await client.authenticateDevice(`e2e-${name}-${Date.now()}`, true, `${name}${Date.now() % 100000}`);
  const socket = client.createSocket(false, false);
  await socket.connect(session, true);
  const p = { name, client, session, socket, view: null, lobby: null, errors: [], events: [], emotes: [], forfeits: [], matchId: null, userId: session.user_id };
  socket.onmatchdata = (m) => {
    const data = JSON.parse(m.data instanceof Uint8Array ? new TextDecoder().decode(m.data) : m.data);
    if (m.op_code === OP_VIEW) p.view = data;
    else if (m.op_code === OP_EVENTS) p.events.push(...data.events);
    else if (m.op_code === OP_LOBBY) p.lobby = data;
    else if (m.op_code === OP_ERROR) p.errors.push(data);
    else if (m.op_code === OP_EMOTE_SHOWN) p.emotes.push(data);
    else if (m.op_code === OP_FORFEITED) p.forfeits.push(data);
    else if (m.op_code === OP_DECK) p.deck = data;
    else if (m.op_code === OP_EARNINGS) p.earnings = data;
  };
  socket.ondisconnect = () => { p.disconnected = true; };
  return p;
}

async function rpc(p, id, payload) {
  const r = await p.client.rpc(p.session, id, payload || {});
  return typeof r.payload === 'string' ? JSON.parse(r.payload) : r.payload;
}

/** Calls an RPC that must fail; returns the server's message (best effort) or fails the run. */
async function rpcRejected(p, id, payload, what) {
  try {
    await rpc(p, id, payload);
  } catch (e) {
    try {
      if (e && typeof e.json === 'function') return String((await e.json()).message || 'error');
    } catch (_) { /* not a JSON body */ }
    return String((e && e.message) || e);
  }
  fail(`${what} should be rejected`);
}

/** Joins a match; a private room also needs its code in the join metadata. */
async function join(p, matchId, code) {
  await p.socket.joinMatch(matchId, undefined, code ? { code } : undefined);
  p.matchId = matchId;
}

function send(p, op, obj) {
  return p.socket.sendMatchState(p.matchId, op, JSON.stringify(obj || {}));
}

function totalCoins(view) {
  let n = 0;
  for (const s of view.seats) n += s.bronze + s.gold;
  for (const m of view.market) n += m.coins;
  return n;
}

/** Play until the game ends. Each player acts when its view says it is active. */
async function playOut(players, { maxMs = 120000, onTurn } = {}) {
  const start = Date.now();
  let lastSeq = -1;
  while (Date.now() - start < maxMs) {
    let ended = null;
    for (const p of players) {
      const v = p.view;
      if (!v) continue;
      if (v.phase === 'ended') { ended = v; break; }
      if (v.you !== null && v.active === v.you && v.legal.length > 0 && v.seq !== p.actedSeq) {
        if (onTurn) await onTurn(p, v);
        const action = v.legal[Math.floor(rnd() * v.legal.length)];
        p.actedSeq = v.seq;
        await send(p, OP_ACTION, action);
      }
      if (v.seq !== lastSeq) {
        lastSeq = v.seq;
        if (totalCoins(v) !== v.seats.length * STARTING_COINS) fail(`coins not conserved at seq ${v.seq}`);
      }
    }
    if (ended) return ended;
    await sleep(60);
  }
  fail('game did not end in time');
}

async function testPrivateRoom() {
  log('--- private room: 3 humans');
  const [a, b, c] = await Promise.all([makePlayer('Alice'), makePlayer('Bob'), makePlayer('Cara')]);
  const created = await rpc(a, 'create_room', { stepSeconds: 5, maxSeats: 4 });
  if (!/^[A-Z2-9]{6}$/.test(created.code)) fail(`bad room code ${created.code}`);
  await join(a, created.matchId, created.code);
  const resolved = await rpc(b, 'join_room', { code: created.code.toLowerCase() });
  if (resolved.matchId !== created.matchId) fail('join_room resolved a different match');
  // Private rooms: the match id alone is not enough, and listings never show the code.
  for (const bad of [undefined, 'ZZZ999']) {
    let refused = false;
    try { await c.socket.joinMatch(created.matchId, undefined, bad ? { code: bad } : undefined); } catch (e) { refused = true; }
    if (!refused) fail(`joining a private room with ${bad ? 'a wrong code' : 'no code'} must be refused`);
  }
  const privateList = await c.client.listMatches(c.session, 100, true, undefined, 0, 10, '+label.mode:private');
  if ((privateList.matches || []).some((m) => String(m.label || '').includes(created.code))) fail('match labels must not carry room codes');
  await join(b, resolved.matchId, created.code);
  await join(c, resolved.matchId, created.code);
  await sleep(600);
  if (!a.lobby || a.lobby.seats.length !== 3) fail(`lobby should list 3 seats, got ${JSON.stringify(a.lobby)}`);
  if (a.lobby.roomCode !== created.code) fail('lobby should carry the room code');

  await send(a, OP_READY); await send(b, OP_READY);
  await sleep(600);
  if (a.view) fail('game must not start until everyone is ready');
  await send(c, OP_READY);
  await sleep(800);
  if (!a.view || !b.view || !c.view) fail('all players should have a view after start');
  if (a.view.seats.length !== 3) fail('3 seats expected');
  if (a.view.seats.some((s) => s.isBot)) fail('no bots expected with 3 humans');
  // Hidden information: only own hand is visible.
  for (const p of [a, b, c]) {
    const v = p.view;
    v.seats.forEach((s, i) => {
      if (i === v.you && (!s.hand || s.hand.length !== 3)) fail('own hand missing');
      if (i !== v.you && s.hand) fail('other hand leaked');
      if (s.handCount !== 3) fail('handCount wrong');
    });
    if ('supply' in v || 'seed' in v) fail('secret state leaked');
  }

  // Get ready: a countdown before the first turn, with no legal moves until it ends.
  if (!(a.view.startsInMs > 0)) fail(`views should count down to the first turn, got startsInMs ${a.view.startsInMs}`);
  if ([a, b, c].some((p) => p.view.legal.length > 0)) fail('nobody may move during the get-ready countdown');
  const first = [a, b, c].find((p) => p.view.active === p.view.you);
  await send(first, OP_ACTION, { type: 'take_supply' });
  await waitFor(() => first.errors.length > 0, 2000, 'a move during the countdown should be rejected');
  if (!/not started/.test(first.errors[0].message)) fail(`unexpected countdown error: ${first.errors[0].message}`);
  first.errors.length = 0;
  await waitFor(() => first.view.startsInMs === 0 && first.view.legal.length > 0, 8000, 'the first turn should open after the countdown');
  log('get-ready countdown ended; first turn open');

  // Illegal action: a non-active player tries to draw.
  const inactive = [a, b, c].find((p) => p.view.active !== p.view.you);
  await send(inactive, OP_ACTION, { type: 'take_supply' });
  await sleep(500);
  if (inactive.errors.length === 0) fail('illegal action should produce OP_ERROR');
  log('illegal action rejected:', inactive.errors[0].message);

  // Malformed actions from the active player: each gets OP_ERROR and none
  // ends the match (the timeout auto-move below proves the loop still runs).
  const activeP = [a, b, c].find((p) => p.view.active === p.view.you);
  const seqBeforeBad = activeP.view.seq;
  for (const raw of ['null', '5', '[]', '{', '{"type":"cheat"}', '{"type":"take_market","cardId":"1"}', '{"type":"take_supply","cardId":' + '9'.repeat(400) + '}']) {
    await activeP.socket.sendMatchState(activeP.matchId, OP_ACTION, raw);
  }
  await sleep(600);
  if (activeP.errors.length < 7) fail(`malformed actions should each produce OP_ERROR, got ${activeP.errors.length}`);
  if (activeP.view.seq !== seqBeforeBad) fail('malformed actions must not change the game');
  if (activeP.disconnected) fail('malformed actions must not end the match');
  log('malformed actions rejected:', activeP.errors.map((e) => e.message).join(', '));

  // Timeout: nobody acts for > 5s, the server auto-moves the active seat.
  const seqBefore = a.view.seq;
  await sleep(6500);
  if (a.view.seq === seqBefore) fail('server should auto-move after the step deadline');
  log('timeout auto-move observed, seq', seqBefore, '->', a.view.seq);

  // Emotes: valid ids relay to everyone, unknown ids are dropped, and a
  // second emote inside the cooldown is dropped.
  await send(a, OP_EMOTE, { emote: 'wave' });
  await send(a, OP_EMOTE, { emote: 'laugh' });
  await send(b, OP_EMOTE, { emote: 'not_an_emote' });
  await sleep(600);
  if (c.emotes.length !== 1 || c.emotes[0].emote !== 'wave' || c.emotes[0].seat !== a.view.you) fail(`emote relay wrong: ${JSON.stringify(c.emotes)}`);
  log('emote relayed with cooldown');

  // Report: files into the moderation queue; self-report rejected.
  const rep = await rpc(a, 'report_player', { userId: b.userId, reason: 'behaviour', matchId: a.matchId, note: 'e2e test report' });
  if (!rep.ok) fail('report_player should succeed');
  await rpcRejected(a, 'report_player', { userId: a.userId, reason: 'other' }, 'self report');
  await rpcRejected(a, 'report_player', { userId: 'not-a-user-id', reason: 'other' }, 'report with a junk user id');
  await rpcRejected(a, 'report_player', { userId: ['x'], reason: { a: 1 }, note: 5 }, 'report with wrong field types');

  // Leave and rejoin mid-game.
  const leaver = b;
  await leaver.socket.leaveMatch(leaver.matchId);
  await sleep(400);
  const seatIdx = a.view.seats.findIndex((s) => s.id === leaver.userId);
  if (a.view.seats[seatIdx].connected) fail('left seat should show disconnected');
  await join(leaver, created.matchId);
  await sleep(600);
  if (!leaver.view || leaver.view.you !== seatIdx) fail('rejoin should restore the same seat');
  if (!a.view.seats[seatIdx].connected) fail('rejoined seat should show connected');
  log('rejoin restored seat', seatIdx);

  const final = await playOut([a, b, c]);
  log('private game ended after', final.turn, 'turns; scores', final.result.scores.map((s) => `${final.seats[s.seat].name}:${s.score}(#${s.rank})`).join(' '));
  if (final.result.companies.length !== 6) fail('6 company dividends expected');
  if (final.supplyCount !== 0) fail('supply should be empty at the end');
  for (const s of final.seats) if (!s.hand || s.hand.length !== 0) fail('hands should be merged into portfolios');
  if (!a.events.some((e) => e.type === 'game_ended')) fail('game_ended event missing');

  // Progression: XP and a season record for a game with humans.
  await sleep(800);
  const prof = await rpc(a, 'get_profile');
  if (prof.progress.gamesPlayed !== 1 || prof.progress.xp <= 0) fail(`profile not awarded: ${JSON.stringify(prof)}`);
  // The earnings receipt: every seat gets its own, and it adds up to the profile.
  for (const p of [a, b, c]) {
    const mine = final.result.scores.find((s) => final.seats[s.seat].id === p.userId);
    const e = p.earnings;
    if (!e) fail(`${p.session.username} got no earnings receipt`);
    const capital = e.lines.find((l) => l.kind === 'capital');
    const finish = e.lines.find((l) => l.kind === 'finish');
    const sum = e.lines.reduce((n, l) => n + l.xp, 0);
    if (e.rank !== mine.rank || e.seats !== 3 || e.capital !== mine.score || e.botsOnly) fail(`receipt does not match the result: ${JSON.stringify(e)}`);
    if (capital.xp !== 2 * mine.score || finish.xp !== 20 || sum !== e.xp || e.xpBefore !== 0 || e.xpAfter !== e.xp) fail(`receipt XP wrong: ${JSON.stringify(e)}`);
    const after = await rpc(p, 'get_profile');
    if (after.progress.xp !== e.xpAfter || after.trackXp !== e.xp) fail(`profile ${JSON.stringify(after.progress)} does not match receipt ${JSON.stringify(e)}`);
    for (const q of [...after.quests.daily, ...after.quests.weekly]) if (q.claimable) fail(`a finished quest should be collected at game end: ${JSON.stringify(q)}`);
  }
  log('earnings receipts: capital', [a, b, c].map((p) => `${p.earnings.capital} -> +${p.earnings.xp} XP`).join(', '));
  const winner = final.result.scores.find((s) => s.rank === 1);
  const winnerPlayer = [a, b, c].find((p) => p.userId === final.seats[winner.seat].id);
  const wp = await rpc(winnerPlayer, 'get_profile');
  if (wp.progress.wins !== 1 || wp.progress.bestRank !== 1) fail('winner should have a win');
  // Last place earns no season points, so a 3-seat game writes 2 records; the winner leads.
  // Read the requested owners' records, not the top 10: on a database that
  // has seen earlier runs the top 10 is full of equal scores from other games.
  const lb = await a.client.listLeaderboardRecords(a.session, 'season', [a.userId, b.userId, c.userId], 10);
  const seen = new Set();
  const mine = [...(lb.owner_records || []), ...(lb.records || [])]
    .filter((r) => [a.userId, b.userId, c.userId].includes(r.owner_id))
    .filter((r) => !seen.has(r.owner_id) && seen.add(r.owner_id));
  if (mine.length !== 2) fail(`season leaderboard should have 2 records for this game, got ${JSON.stringify(lb.records)}`);
  const top = mine.sort((x, y) => Number(y.score) - Number(x.score))[0];
  if (top.owner_id !== winnerPlayer.userId || Number(top.subscore) !== 1) fail('winner should lead the season records with a win');
  // The season resets at 00:00 UTC on the 1st (cron '0 0 1 * *'), so every record expires then.
  const now = new Date();
  const nextReset = Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1);
  for (const r of mine) {
    if (Date.parse(r.expiry_time || '') !== nextReset) {
      fail(`season record should expire at the monthly reset ${new Date(nextReset).toISOString()}, got ${r.expiry_time}`);
    }
  }
  log('progression: xp', prof.progress.xp, 'level', prof.progress.level, '; season records', lb.records.length, '; season resets', new Date(nextReset).toISOString());

  // Daily bonus: once per day, streak starts at 1.
  const d1 = await rpc(a, 'claim_daily');
  if (!d1.claimed || d1.progress.streak !== 1 || d1.xpAwarded !== 15) fail(`daily claim wrong: ${JSON.stringify(d1)}`);
  const d2 = await rpc(a, 'claim_daily');
  if (d2.claimed) fail('daily claim should be once per day');
  const prof2 = await rpc(a, 'get_profile');
  if (prof2.dailyAvailable) fail('dailyAvailable should be false after claiming');
  log('daily bonus claimed, streak', d1.progress.streak);
  for (const p of [a, b, c]) p.socket.disconnect(true);
}

async function testForfeit() {
  log('--- forfeit: 2 humans and a bot; one forfeits, then the other');
  const [f, g] = await Promise.all([makePlayer('Quitter'), makePlayer('Stayer')]);
  const created = await rpc(f, 'create_room', { stepSeconds: 30, maxSeats: 3 });
  await join(f, created.matchId, created.code);
  await join(g, created.matchId, created.code);
  await sleep(400);
  await send(f, OP_READY);
  await send(g, OP_READY);
  await waitFor(() => f.view && g.view, 3000, 'the forfeit room should start');
  const seat = f.view.you;
  await send(f, OP_FORFEIT);
  await waitFor(() => g.forfeits.length > 0, 2000, 'the other player should hear about the forfeit');
  if (g.forfeits[0].seat !== seat) fail(`OP_FORFEITED should name seat ${seat}: ${JSON.stringify(g.forfeits)}`);
  await waitFor(() => g.view.seats[seat].isBot, 2000, 'a bot should take the forfeited seat');
  await f.socket.leaveMatch(f.matchId);
  let refused = false;
  try { await f.socket.joinMatch(created.matchId); } catch (e) { refused = true; }
  if (!refused) fail('a forfeited player must not rejoin the seat');
  const prof = await rpc(f, 'get_profile');
  if (prof.progress.gamesPlayed !== 1 || prof.progress.xp !== 0 || prof.progress.wins !== 0) {
    fail(`a forfeit should count as a game played with no XP: ${JSON.stringify(prof.progress)}`);
  }
  // The game goes on: the bot plays the forfeited seat in turn.
  const botTurns = () => g.events.filter((e) => e.type === 'played' && e.seat === seat).length;
  const t0 = Date.now();
  while (botTurns() < 2) {
    if (Date.now() - t0 > 30000) fail('the bot should play the forfeited seat');
    const v = g.view;
    if (v.you !== null && v.active === v.you && v.legal.length > 0 && v.seq !== g.actedSeq) {
      g.actedSeq = v.seq;
      await send(g, OP_ACTION, v.legal[Math.floor(rnd() * v.legal.length)]);
    }
    await sleep(60);
  }
  // Once every player has forfeited, the match closes.
  await send(g, OP_FORFEIT);
  await sleep(1000);
  await rpcRejected(g, 'join_room', { code: created.code }, 'joining a room whose match closed after the last forfeit');
  log('forfeit: bot took seat', seat, 'and played on; rejoin refused; match closed after the last forfeit');
  for (const p of [f, g]) p.socket.disconnect(true);
}

async function testQuickPlay() {
  log('--- quick play: 1 human, bots fill after the lobby wait');
  const solo = await makePlayer('Solo');
  const t0 = Date.now();
  const { matchId } = await rpc(solo, 'quick_play');
  await join(solo, matchId);
  await sleep(1000); // match label indexing is asynchronous
  const again = await rpc(solo, 'quick_play');
  if (again.matchId !== matchId) fail('quick_play should return the open lobby, not create another');
  while (!solo.view && Date.now() - t0 < 40000) await sleep(250);
  if (!solo.view) fail('quick play game did not start');
  log('quick play started after', ((Date.now() - t0) / 1000).toFixed(1), 's with', solo.view.seats.length, 'seats,', solo.view.seats.filter((s) => s.isBot).length, 'bots');
  if (solo.view.seats.length < 3) fail('bots should fill to 3 seats');
  // WHY: two heuristic bots favour Market shares over drawing, so this game runs
  // about 70 turns (100 s of bot think time) against about 50 with the old policy.
  const final = await playOut([solo], { maxMs: 240000 });
  log('quick play game ended; my rank', final.result.scores.find((s) => s.seat === final.you).rank);
  solo.socket.disconnect(true);
}

async function testBotGame() {
  log('--- play vs bots: no lobby wait; start now in a waiting lobby');
  const [me, stranger] = await Promise.all([makePlayer('Botter'), makePlayer('Stranger')]);
  const t0 = Date.now();
  const created = await rpc(me, 'quick_play', { bots: true });
  if (!created.bots) fail('quick_play {bots:true} should return a bot game');
  try {
    await stranger.socket.joinMatch(created.matchId);
    fail('a stranger joined someone else\'s bot game');
  } catch (e) { /* refused, as it should be */ }
  await join(me, created.matchId);
  while (!me.view && Date.now() - t0 < 8000) await sleep(100);
  if (!me.view) fail('bot game did not start');
  log('bot game started after', ((Date.now() - t0) / 1000).toFixed(1), 's');
  if (me.view.seats.length !== 3 || me.view.seats.filter((s) => s.isBot).length !== 2) fail('bot game needs 1 human + 2 bots');
  if (me.view.deadline === 0 && me.view.startsInMs === 0) fail('bot game should keep the normal timer');
  const pub = await rpc(stranger, 'quick_play');
  if (pub.matchId === created.matchId) fail('public quick play joined a bot game');
  await send(me, OP_FORFEIT);
  me.socket.disconnect(true);

  // Start now: a public lobby's wait ends at once.
  await join(stranger, pub.matchId);
  await waitFor(() => stranger.lobby, 5000, 'public lobby message');
  const t1 = Date.now();
  await send(stranger, OP_START_NOW);
  while (!stranger.view && Date.now() - t1 < 5000) await sleep(100);
  if (!stranger.view) fail('start now did not start the public lobby');
  log('start now started a public lobby after', ((Date.now() - t1) / 1000).toFixed(1), 's');
  await send(stranger, OP_FORFEIT);
  stranger.socket.disconnect(true);

  // Private room: a guest's start now is ignored, the host's starts it.
  const [host, guest] = await Promise.all([makePlayer('Host'), makePlayer('Guest')]);
  const room = await rpc(host, 'create_room', {});
  await join(host, room.matchId, room.code);
  await join(guest, room.matchId, room.code);
  await send(guest, OP_START_NOW);
  await sleep(1500);
  if (guest.view) fail('a guest started the host\'s private room');
  await send(host, OP_START_NOW);
  await waitFor(() => host.view && guest.view, 5000, 'host start now');
  if (host.view.seats.length !== 3 || host.view.seats.filter((s) => s.isBot).length !== 1) fail('host start now should fill to 3 seats with 1 bot');
  log('private start now: guest ignored, host started with', host.view.seats.length, 'seats');
  for (const p of [host, guest]) { await send(p, OP_FORFEIT); p.socket.disconnect(true); }
}

async function testTutorial() {
  log('--- tutorial: solo, starts immediately, no timer, deterministic');
  const learner = await makePlayer('Learner');
  const t0 = Date.now();
  const created = await rpc(learner, 'quick_play', { tutorial: true });
  if (!created.tutorial) fail('quick_play {tutorial:true} should return a tutorial match');
  await join(learner, created.matchId);
  while (!learner.view && Date.now() - t0 < 8000) await sleep(100);
  if (!learner.view) fail('tutorial did not start');
  const v = learner.view;
  log('tutorial started after', ((Date.now() - t0) / 1000).toFixed(1), 's');
  if (Date.now() - t0 > 5000) fail('tutorial should start within a few seconds');
  if (v.seats.length !== 3 || v.seats.filter((s) => s.isBot).length !== 2) fail('tutorial needs 1 human + 2 bots');
  if (v.you !== 0 || v.active !== 0) fail('the learner should take the first turn');
  if (v.deadline !== 0) fail('tutorial must have no turn timer');
  if (v.startsInMs !== 0 || v.legal.length === 0) fail('the tutorial skips the get-ready countdown');
  // Deterministic: a second tutorial deals the same opening hand.
  const other = await makePlayer('Learner2');
  const created2 = await rpc(other, 'quick_play', { tutorial: true });
  await join(other, created2.matchId);
  while (!other.view && Date.now() - t0 < 12000) await sleep(100);
  if (JSON.stringify(other.view.seats[0].hand) !== JSON.stringify(v.seats[0].hand)) fail('tutorial seed should be fixed');
  // Public quick play must never land in a tutorial match.
  const pub = await rpc(learner, 'quick_play');
  if (pub.matchId === created.matchId || pub.matchId === created2.matchId) fail('public quick play joined a tutorial match');
  const final = await playOut([learner], { maxMs: 360000 }); // tutorial bots think slowly on purpose
  log('tutorial game ended after', final.turn, 'turns');
  learner.socket.disconnect(true);
  other.socket.disconnect(true);
}

async function testRejections() {
  log('--- rejections: bad payloads and the report rate limit');
  const [p, target] = await Promise.all([makePlayer('Picky'), makePlayer('Target')]);
  log('join_room junk code:', await rpcRejected(p, 'join_room', { code: 123456 }, 'join_room with a numeric code'));
  await rpcRejected(p, 'join_room', { code: ['ABC234'] }, 'join_room with an array code');
  await rpcRejected(p, 'join_room', { code: 'ABC10O' }, 'join_room with characters outside the alphabet');
  await rpcRejected(p, 'join_room', { code: 'ZZZZZZ' }, 'join_room for a room that does not exist');
  await rpcRejected(p, 'invite_friend', { userId: 42, code: 'ABC234' }, 'invite with a numeric user id');
  await rpcRejected(p, 'find_player', { name: { $ne: '' } }, 'find_player with an object name');
  // Junk numbers never break create_room: they are clamped or defaulted.
  const created = await rpc(p, 'create_room', { stepSeconds: -1e12, maxSeats: 'seven' });
  if (!/^[A-Z2-9]{6}$/.test(created.code)) fail('create_room with junk numbers should still create a room');
  // Reports: 5 per minute per reporter, then 'too many requests'.
  for (let i = 0; i < 5; i++) {
    const rep = await rpc(p, 'report_player', { userId: target.userId, reason: 'other', note: `spam ${i}` });
    if (!rep.ok) fail(`report ${i} should succeed`);
  }
  log('6th report in a minute:', await rpcRejected(p, 'report_player', { userId: target.userId, reason: 'other' }, 'a 6th report within a minute'));
  // Server-owned storage: a client can neither pre-seed nor delete it.
  let seedRefused = false;
  try {
    await p.client.writeStorageObjects(p.session, [{ collection: 'profile', key: 'progress', value: { xp: 1e9, trackXp: 1e6 }, permission_read: 1, permission_write: 0 }]);
  } catch (e) { seedRefused = true; }
  if (!seedRefused) fail('a client write to the profile collection must be refused');
  const seeded = await rpc(p, 'get_profile');
  if (seeded.progress.xp !== 0) fail(`a refused profile write must not count: ${JSON.stringify(seeded.progress)}`);
  let deleteRefused = false;
  try { await p.client.deleteStorageObjects(p.session, { object_ids: [{ collection: 'ratelimit', key: 'report_player' }] }); } catch (e) { deleteRefused = true; }
  if (!deleteRefused) fail('a client delete in the ratelimit collection must be refused');
  // One friend request naming many players is charged per player.
  let bulkRefused = false;
  try { await p.client.addFriends(p.session, undefined, Array.from({ length: 25 }, (_, i) => `nobody${i}x${Date.now()}`)); } catch (e) { bulkRefused = true; }
  if (!bulkRefused) fail('a friend request naming 25 players must be refused');
  log('client storage writes and bulk friend requests refused');
  for (const q of [p, target]) q.socket.disconnect(true);
}

async function testFriendsAndInvites() {
  log('--- friends: add both ways, invite to a private room, strangers refused');
  const [host, guest, stranger] = await Promise.all([makePlayer('Host'), makePlayer('Guest'), makePlayer('Stranger')]);
  const invites = [];
  // Nakama also pushes its own friend-request notices (code -2); keep only room invites.
  guest.socket.onnotification = (n) => { if (Number(n.code) === INVITE_CODE) invites.push(n); };

  // find_player: exact username, never the caller, unknown names rejected.
  const found = await rpc(host, 'find_player', { name: guest.session.username });
  if (found.userId !== guest.userId || found.username !== guest.session.username) fail(`find_player wrong: ${JSON.stringify(found)}`);
  let selfFound = false;
  try { await rpc(host, 'find_player', { name: host.session.username }); selfFound = true; } catch (e) { /* expected */ }
  if (selfFound) fail('find_player must not return the caller');
  let unknownFound = false;
  try { await rpc(host, 'find_player', { name: 'nobody-' + Date.now() }); unknownFound = true; } catch (e) { /* expected */ }
  if (unknownFound) fail('find_player should reject unknown names');

  // A one-sided friend request is not a friendship: the invite is refused.
  if (!(await host.client.addFriends(host.session, [guest.userId]))) fail('addFriends (host -> guest) failed');
  const created = await rpc(host, 'create_room', { stepSeconds: 5, maxSeats: 3 });
  await join(host, created.matchId, created.code);
  let pendingRejected = false;
  try { await rpc(host, 'invite_friend', { userId: guest.userId, code: created.code }); } catch (e) { pendingRejected = true; }
  if (!pendingRejected) fail('invite must be refused while the friend request is pending');

  // Adding back makes the friendship mutual (state 0 on both sides).
  if (!(await guest.client.addFriends(guest.session, [host.userId]))) fail('addFriends (guest -> host) failed');
  const mutual = await host.client.listFriends(host.session, 0, 10);
  if (!(mutual.friends || []).some((f) => f.user && f.user.id === guest.userId)) fail(`friends should be mutual: ${JSON.stringify(mutual)}`);

  // The invite reaches the guest's socket with the room code and the sender.
  const sent = await rpc(host, 'invite_friend', { userId: guest.userId, code: created.code.toLowerCase() });
  if (!sent.ok) fail('invite_friend should succeed for a mutual friend');
  const t0 = Date.now();
  while (invites.length === 0 && Date.now() - t0 < 5000) await sleep(100);
  const inv = invites[0];
  if (!inv || Number(inv.code) !== INVITE_CODE) fail(`invite notification missing: ${JSON.stringify(invites)}`);
  if (!inv.content || inv.content.code !== created.code || inv.content.fromUserId !== host.userId || !inv.content.fromName) {
    fail(`invite content wrong: ${JSON.stringify(inv.content)}`);
  }
  if (inv.sender_id !== host.userId) fail('invite sender should be the host');
  // Persistent: a client that connects later still finds it.
  const listed = await guest.client.listNotifications(guest.session, 10);
  if (!(listed.notifications || []).some((n) => n.code === INVITE_CODE && n.content && n.content.code === created.code)) {
    fail(`invite should be persisted: ${JSON.stringify(listed)}`);
  }
  log('invite delivered from', inv.content.fromName, 'for room', inv.content.code);

  // The guest joins by the code from the notification.
  const resolved = await rpc(guest, 'join_room', { code: inv.content.code });
  if (resolved.matchId !== created.matchId) fail('invite code should resolve to the host room');
  await join(guest, resolved.matchId, inv.content.code);
  await sleep(600);
  if (!host.lobby || host.lobby.seats.length !== 2) fail(`lobby should list host and guest, got ${JSON.stringify(host.lobby)}`);

  // Refusals: a non-friend, an unknown room, self, and a friend who blocked the caller.
  let strangerRejected = false;
  try { await rpc(host, 'invite_friend', { userId: stranger.userId, code: created.code }); } catch (e) { strangerRejected = true; }
  if (!strangerRejected) fail('invite to a non-friend must be rejected');
  let badRoomRejected = false;
  try { await rpc(host, 'invite_friend', { userId: guest.userId, code: 'ZZZZZZ' }); } catch (e) { badRoomRejected = true; }
  if (!badRoomRejected) fail('invite to an unknown room must be rejected');
  let selfRejected = false;
  try { await rpc(host, 'invite_friend', { userId: host.userId, code: created.code }); } catch (e) { selfRejected = true; }
  if (!selfRejected) fail('self invite must be rejected');
  if (!(await guest.client.blockFriends(guest.session, [host.userId]))) fail('blockFriends failed');
  let blockedRejected = false;
  try { await rpc(host, 'invite_friend', { userId: guest.userId, code: created.code }); } catch (e) { blockedRejected = true; }
  if (!blockedRejected) fail('invite must be rejected once the target has blocked the caller');
  if (invites.length !== 1) fail(`only one invite should have been delivered, got ${invites.length}`);
  log('non-friend, unknown room, self and blocked invites rejected');
  for (const p of [host, guest, stranger]) p.socket.disconnect(true);
}

/** Server-to-server RPC with the runtime http_key, as the operator or a webhook calls it. */
async function serverRpc(id, body, headers = {}) {
  const res = await fetch(`http://${HOST}:${PORT}/v2/rpc/${id}?http_key=${encodeURIComponent(HTTP_KEY)}&unwrap`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: JSON.stringify(body),
  });
  return { status: res.status, body: await res.json().catch(() => null) };
}

async function testServices() {
  log('--- shop, Remote Config, push tokens, analytics');
  const p = await makePlayer('Shopper');
  await rpc(p, 'get_profile');
  const cat = await rpc(p, 'store_catalog');
  if (cat.configured !== false || cat.skins.length !== 3 || cat.owned.length !== 0) fail(`store_catalog: ${JSON.stringify(cat)}`);
  const synced = await rpc(p, 'sync_purchases');
  if (synced.configured !== false || synced.owned.length !== 0) fail(`sync_purchases without a key: ${JSON.stringify(synced)}`);
  const eq = await rpc(p, 'equip_cosmetic', { slot: 'cardBack', id: 'back_gilded' });
  if (eq.ok) fail('a paid skin that was never bought must not equip');
  let ownedSeedRefused = false;
  try {
    await p.client.writeStorageObjects(p.session, [{ collection: 'purchases', key: 'owned', value: { owned: ['back_gilded'] }, permission_read: 1, permission_write: 0 }]);
  } catch (e) { ownedSeedRefused = true; }
  if (!ownedSeedRefused) fail('a client write to the purchases collection must be refused');
  log('shop: catalog listed, purchases not configured, unbought skin refused, purchase row server-only');

  // Webhook: refused without the shared secret; with it, a sync per named user.
  const noAuth = await serverRpc('revenuecat_webhook', { event: { app_user_id: p.userId } });
  if (noAuth.status === 200) fail('webhook without Authorization must be refused');
  const hook = await serverRpc('revenuecat_webhook', { event: { type: 'CANCELLATION', app_user_id: p.userId } }, { Authorization: WEBHOOK_AUTH });
  if (hook.status !== 200 || !hook.body || hook.body.synced !== 1) fail(`webhook with the secret: ${JSON.stringify(hook)}`);
  log('webhook: refused without the secret, synced with it');

  const cfg = await rpc(p, 'get_remote_config');
  if (cfg.shopEnabled !== true || cfg.pushEnabled !== true || typeof cfg.quickPlayWaitSeconds !== 'number') fail(`get_remote_config: ${JSON.stringify(cfg)}`);
  await rpcRejected(p, 'set_remote_config', { shopEnabled: false }, 'set_remote_config from a player');
  await rpcRejected(p, 'analytics_report', {}, 'analytics_report from a player');
  const set = await serverRpc('set_remote_config', { tutorialAutoRoute: true, quickPlayWaitSeconds: 999, junk: 1 });
  if (set.status !== 200 || set.body.tutorialAutoRoute !== true || set.body.quickPlayWaitSeconds !== 60 || 'junk' in set.body) fail(`set_remote_config: ${JSON.stringify(set)}`);
  const cfg2 = await rpc(p, 'get_remote_config');
  if (cfg2.tutorialAutoRoute !== true) fail('players should see the new config');
  await serverRpc('set_remote_config', { tutorialAutoRoute: cfg.tutorialAutoRoute, quickPlayWaitSeconds: cfg.quickPlayWaitSeconds });
  log('remote config: players read it, only the server writes it, values clamped');

  const token = 'e2eToken_' + 'x'.repeat(40) + ':APA91b';
  const reg = await rpc(p, 'register_push_token', { token, platform: 'android' });
  if (!reg.ok) fail('register_push_token should accept an FCM-shaped token');
  await rpcRejected(p, 'register_push_token', { token: 'short', platform: 'android' }, 'a malformed push token');
  await rpcRejected(p, 'register_push_token', { token, platform: 'windows' }, 'an unknown push platform');
  const unreg = await rpc(p, 'unregister_push_token', { token });
  if (!unreg.ok) fail('unregister_push_token should succeed');
  log('push tokens: registered, malformed refused, unregistered');

  // The games above ran through awards: today's cohort has installs and every
  // funnel step but purchase. Awards land a tick after the game ends, so poll.
  const steps = ['installs', 'tutorial', 'firstGame', 'peopleGame'];
  let today = null;
  for (let i = 0; i < 25; i++) {
    const report = await serverRpc('analytics_report', { days: 2 });
    today = report.body && report.body.cohorts && report.body.cohorts[0];
    if (report.status !== 200 || !today || today.day !== new Date().toISOString().slice(0, 10)) fail(`analytics_report: ${JSON.stringify(report)}`);
    if (steps.every((k) => today[k] >= 1)) break;
    await sleep(200);
  }
  for (const k of steps) if (!(today[k] >= 1)) fail(`analytics cohort ${k} should be counted: ${JSON.stringify(today)}`);
  log('analytics today:', JSON.stringify(today));
  p.socket.disconnect(true);
}

/** Writes a server-owned storage row through the console API, as the operator could. */
async function consoleWrite(collection, key, userId, value) {
  const auth = await fetch(`http://${HOST}:${CONSOLE_PORT}/v2/console/authenticate`, { method: 'POST', body: JSON.stringify({ username: CONSOLE_USER, password: CONSOLE_PASSWORD }) });
  const { token } = await auth.json();
  const res = await fetch(`http://${HOST}:${CONSOLE_PORT}/v2/console/storage/${collection}/${key}/${userId}`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${token}` },
    body: JSON.stringify({ value: JSON.stringify(value), permission_read: 1, permission_write: 0 }),
  });
  if (res.status !== 200) fail(`console write ${collection}/${key}: ${res.status}`);
}

/** Bytes of a WebP header at this size; the server checks only the header and length. */
function fakeWebp(width, height, total = 2000) {
  const b = Buffer.alloc(total);
  b.write('RIFF', 0, 'ascii');
  b.writeUInt32LE(total - 8, 4);
  b.write('WEBPVP8 ', 8, 'ascii');
  b.writeUInt32LE(total - 20, 16);
  b[23] = 0x9d; b[24] = 0x01; b[25] = 0x2a;
  b.writeUInt16LE(width, 26);
  b.writeUInt16LE(height, 28);
  for (let i = 30; i < total; i++) b[i] = (i * 31 + Date.now()) & 255;
  return b.toString('base64');
}

async function testDesigner() {
  log('--- Designer: unlock, age gate, upload, moderation, room deck');
  const host = await makePlayer('Designer');
  const guest = await makePlayer('Viewer');
  const back = fakeWebp(250, 350);
  const state0 = await rpc(host, 'designer_state');
  if (state0.owned !== false || state0.slots !== 0 || state0.blocker !== 'not_owned') fail(`designer_state before the unlock: ${JSON.stringify(state0)}`);
  const notOwned = await rpcRejected(host, 'upload_card_art', { slot: 0, part: 'back', image: back }, 'an upload without the unlock');
  let artSeedRefused = false;
  try {
    await host.client.writeStorageObjects(host.session, [{ collection: 'card_art', key: 'a'.repeat(64), value: { owner: host.userId, part: 'back', data: back, status: 'approved' }, permission_read: 1, permission_write: 1 }]);
  } catch (e) { artSeedRefused = true; }
  if (!artSeedRefused) fail('a client write to the card_art collection must be refused');

  await consoleWrite('purchases', 'owned', host.userId, { owned: ['designer'], syncedAt: Date.now() });
  await rpcRejected(host, 'upload_card_art', { slot: 0, part: 'back', image: back }, 'an upload before the age answer');
  const age = await rpc(host, 'set_age_bracket', { bracket: '16plus', region: 'US' });
  if (age.blocker !== '') fail(`set_age_bracket: ${JSON.stringify(age)}`);
  await rpcRejected(host, 'upload_card_art', { slot: 0, part: 'c0', image: back }, 'a back image as an art window');
  const up = await rpc(host, 'upload_card_art', { slot: 0, part: 'back', image: back });
  if (!/^[0-9a-f]{64}$/.test(up.hash) || up.status !== 'pending') fail(`upload_card_art: ${JSON.stringify(up)}`);
  const own = await rpc(host, 'get_card_art', { hashes: [up.hash] });
  const other = await rpc(guest, 'get_card_art', { hashes: [up.hash] });
  if (own.art[up.hash] !== back || Object.keys(other.art).length !== 0) fail('pending art is for its uploader only');
  log(`designer: refused until unlocked (${notOwned}), age set, upload pending, preview for the owner only`);

  await rpcRejected(host, 'moderation_queue', {}, 'moderation_queue from a player');
  const queue = await serverRpc('moderation_queue', {});
  const item = queue.body && queue.body.items && queue.body.items.find((i) => i.hash === up.hash);
  if (queue.status !== 200 || !item || item.reason !== 'unscanned' || item.data !== back) fail(`moderation_queue: ${JSON.stringify(queue.status)} ${item ? item.reason : 'missing'}`);
  const approved = await serverRpc('moderate_card_art', { hash: up.hash, verdict: 'approve' });
  if (approved.status !== 200 || approved.body.status !== 'approved') fail(`moderate_card_art: ${JSON.stringify(approved)}`);
  await rpc(host, 'select_deck', { slot: 0 });
  log('moderation: queued without a scanner, approved by the operator');

  const created = await rpc(host, 'create_room', { stepSeconds: 30, maxSeats: 3 });
  await join(host, created.matchId, created.code);
  await join(guest, created.matchId, created.code);
  await waitFor(() => host.lobby && host.lobby.seats.length === 2, 5000, 'both players in the Designer room');
  send(host, OP_READY);
  send(guest, OP_READY);
  await waitFor(() => host.deck && guest.deck, 8000, 'the custom deck should reach both seats');
  if (guest.deck.back !== up.hash || guest.deck.owner !== host.userId || guest.deck.art.length !== 6) fail(`OP_DECK: ${JSON.stringify(guest.deck)}`);
  const fetched = await rpc(guest, 'get_card_art', { hashes: [guest.deck.back] });
  if (fetched.art[up.hash] !== back) fail('approved art should be served to room members');
  const rep = await rpc(guest, 'report_card_art', { hash: up.hash, matchId: created.matchId });
  if (!rep.ok) fail('report_card_art should succeed');
  log('room deck: sent to both seats, art fetched by the guest, report filed');
  for (const p of [host, guest]) p.socket.disconnect(true);
}

async function testPlus() {
  log('--- Plus: offer switch, decks, quick play opt-in, host skins, stats');
  const host = await makePlayer('PlusHost');
  const guest = await makePlayer('PlusGuest');
  const listed = async () => (await rpc(host, 'store_catalog')).unlocks.map((u) => u.id).join(',');
  if ((await listed()) !== 'designer,founder') fail('Plus must not be listed until offered');
  await serverRpc('set_remote_config', { plusEnabled: true });
  if ((await listed()) !== 'designer,plus,founder') fail('Plus should be listed once offered');
  await serverRpc('set_remote_config', { plusEnabled: false });
  await rpcRejected(host, 'set_public_deck', { on: true }, 'quick play opt-in without Plus');
  await consoleWrite('purchases', 'owned', host.userId, { owned: ['plus', 'table_walnut'], syncedAt: Date.now(), expires: { plus: Date.now() + 86_400_000 } });
  const st = await rpc(host, 'designer_state');
  if (!st.plus || st.slots !== 10) fail(`designer_state with Plus: ${JSON.stringify({ plus: st.plus, slots: st.slots })}`);
  if (!(await rpc(host, 'set_public_deck', { on: true })).publicDeck) fail('set_public_deck with Plus');
  const eq = await rpc(host, 'equip_cosmetic', { slot: 'cardBack', id: 'back_ticker' });
  const eq2 = await rpc(host, 'equip_cosmetic', { slot: 'table', id: 'table_walnut' });
  if (!eq.ok || !eq2.ok) fail('a Plus member can equip the Plus skin and an owned felt');
  const free = await rpc(guest, 'equip_cosmetic', { slot: 'cardBack', id: 'back_ticker' });
  if (free.ok) fail('the Plus skin must not equip without Plus');
  log('plus: listed only when offered, ten decks, quick play opt-in, Plus skin for members only');

  const created = await rpc(host, 'create_room', { stepSeconds: 5, maxSeats: 3 });
  await join(host, created.matchId, created.code);
  await join(guest, created.matchId, created.code);
  await waitFor(() => host.lobby && host.lobby.seats.length === 2, 5000, 'both players in the Plus room');
  send(host, OP_READY);
  send(guest, OP_READY);
  await waitFor(() => guest.deck, 8000, "the Plus host's table should reach the guest");
  if (guest.deck.cardBack !== 'back_ticker' || guest.deck.table !== 'table_walnut' || guest.deck.back !== null) fail(`host skins: ${JSON.stringify(guest.deck)}`);
  log("host skins: the guest's table shows the host's back and felt");
  await playOut([host, guest], { maxMs: 120000 });
  // WHY both: the match writes each seat's stats in turn, so an RPC can land between them.
  let stats = null;
  let guestStats = null;
  for (let i = 0; i < 50; i++) {
    stats = await rpc(host, 'get_stats');
    guestStats = await rpc(guest, 'get_stats');
    if (stats.games >= 1 && guestStats.games >= 1) break;
    await sleep(200);
  }
  if (!stats.plus || stats.games !== 1 || !Array.isArray(stats.majorities) || stats.recent.length !== 1 || stats.bestScore !== stats.recent[0].score) fail(`get_stats with Plus: ${JSON.stringify(stats)}`);
  if (guestStats.plus !== false || guestStats.games !== 1 || 'majorities' in guestStats) fail(`get_stats without Plus: ${JSON.stringify(guestStats)}`);
  log(`stats: recorded for both; full breakdown for Plus (capital ${stats.bestScore}, place ${stats.recent[0].rank}), games and wins otherwise`);
  for (const p of [host, guest]) p.socket.disconnect(true);
}

async function testClubs() {
  log('--- Clubs: create, join, closed group API and chat, league points from a game');
  const owner = await makePlayer('ClubOwner');
  const member = await makePlayer('ClubMember');
  // Unique per run: a club outlives the test on a server that is kept.
  const typed = `Wolf Pack ${Date.now() % 1000000}`;
  const club = await rpc(owner, 'club_create', { name: `  ${typed} `, crest: 3 });
  if (club.name !== typed) fail(`club_create: ${JSON.stringify(club)}`);
  await rpcRejected(owner, 'club_create', { adjective: 0, noun: 0, crest: 0 }, 'a second club');
  const listed = await rpc(member, 'club_list');
  if (!listed.clubs.some((c) => c.id === club.id)) fail('the new club should be listed');
  await rpcRejected(member, 'club_create', { name: typed.toLowerCase(), crest: 0 }, 'a taken club name in another letter case');
  await rpcRejected(member, 'club_create', { name: 'Sh1t Club', crest: 0 }, 'a club name the word filter refuses');
  // Builds from before typed names pick two words; the server adds a number.
  const picked = await rpc(member, 'club_create', { adjective: 4, noun: 2, crest: 3 });
  if (!/^Golden Partners \d+$/.test(picked.name)) fail(`club_create, older build: ${JSON.stringify(picked)}`);
  await rpc(member, 'club_leave');
  let apiBlocked = false;
  try { await member.client.createGroup(member.session, { name: 'typed name', open: true }); } catch (e) { apiBlocked = true; }
  let joinBlocked = false;
  try { await member.client.joinGroup(member.session, club.id); } catch (e) { joinBlocked = true; }
  if (!apiBlocked || !joinBlocked) fail('the client group API must be closed');
  await rpc(member, 'club_join', { clubId: club.id });
  let chatBlocked = false;
  try { await member.socket.joinChat(club.id, 3, true, false); } catch (e) { chatBlocked = true; }
  if (!chatBlocked) fail('club chat must be closed');
  log('clubs: typed names, one club each, group API and chat closed');

  const created = await rpc(owner, 'create_room', { stepSeconds: 5, maxSeats: 2 });
  await join(owner, created.matchId, created.code);
  await join(member, created.matchId, created.code);
  await waitFor(() => owner.lobby && owner.lobby.seats.length === 2, 5000, 'both club members seated');
  send(owner, OP_READY);
  send(member, OP_READY);
  await playOut([owner, member], { maxMs: 120000 });
  let st = null;
  for (let i = 0; i < 50; i++) {
    st = await rpc(member, 'club_state');
    // The league table can trail the club's own record by a moment, and
    // each seat's league and weekly records land one after the other.
    if (st.club && st.club.score > 0 && st.league.some((c) => c.id === club.id) && st.club.members.reduce((n, m) => n + m.week, 0) === st.club.score) break;
    await sleep(200);
  }
  const sum = st.club.members.reduce((n, m) => n + m.week, 0);
  if (!st.club || st.club.score <= 0 || st.club.rank < 1 || sum !== st.club.score || !st.league.some((c) => c.id === club.id && c.score === st.club.score)) fail(`club_state after a game: ${JSON.stringify(st)}`);
  log(`league: the game added ${st.club.score} points, ranked ${st.club.rank}`);

  await rpcRejected(member, 'club_kick', { userId: owner.userId }, 'a member removing the owner');
  await rpc(owner, 'club_kick', { userId: member.userId });
  if ((await rpc(member, 'club_state')).club !== null) fail('a removed member should have no club');
  await rpc(owner, 'club_leave');
  if ((await rpc(member, 'club_list')).clubs.some((c) => c.id === club.id)) fail('the last member out closes the club');
  log('clubs: owner removes a member; the last one out closes the club');
  for (const p of [owner, member]) p.socket.disconnect(true);
}

async function testGiftsAndWatching() {
  log('--- Gifts and watching: friends only, XP, a seatless view');
  const [a, b, c, stranger] = await Promise.all([makePlayer('GiftA'), makePlayer('GiftB'), makePlayer('GiftC'), makePlayer('Nosy')]);
  await rpcRejected(a, 'send_gift', { userId: b.userId }, 'a gift before being friends');
  await a.client.addFriends(a.session, [b.userId]);
  await b.client.addFriends(b.session, [a.userId]);
  await rpc(a, 'send_gift', { userId: b.userId });
  await rpcRejected(a, 'send_gift', { userId: b.userId }, 'a second gift the same day');
  const before = await rpc(b, 'get_profile');
  const st = await rpc(b, 'gift_state');
  if (st.waiting !== 1 || st.names[0] !== a.session.username) fail(`gift_state: ${JSON.stringify(st)}`);
  const claim = await rpc(b, 'claim_gifts');
  if (st.xp !== 15 || claim.claimed !== 1 || claim.xp !== st.xp || claim.trackXp !== before.trackXp + st.xp || claim.progress.xp !== before.progress.xp + st.xp) {
    fail(`claim_gifts: ${JSON.stringify(claim)} (before ${JSON.stringify(before.progress)})`);
  }
  log(`gifts: friends only, once a day, +${st.xp} XP collected`);

  const created = await rpc(a, 'create_room', { stepSeconds: 5, maxSeats: 2 });
  await join(a, created.matchId, created.code);
  await join(c, created.matchId, created.code);
  await waitFor(() => a.lobby && a.lobby.seats.length === 2, 5000, 'both players seated');
  send(a, OP_READY);
  send(c, OP_READY);
  await waitFor(() => a.view, 8000, 'the game to start');
  let playing = [];
  for (let i = 0; i < 20 && playing.length === 0; i++) {
    playing = (await rpc(b, 'friends_playing')).playing;
    if (playing.length === 0) await sleep(200);
  }
  if (playing.join() !== a.userId) fail(`friends_playing: ${JSON.stringify(playing)}`);
  await rpcRejected(stranger, 'watch_friend', { userId: a.userId }, 'a stranger watching');
  let sneaked = false;
  try { await stranger.socket.joinMatch(created.matchId, undefined, { watch: '1' }); sneaked = true; } catch (e) { /* expected */ }
  if (sneaked) fail('joining with watch metadata but no pass must be refused');
  const pass = await rpc(b, 'watch_friend', { userId: a.userId });
  if (pass.matchId !== created.matchId) fail(`watch_friend: ${JSON.stringify(pass)}`);
  await b.socket.joinMatch(pass.matchId, undefined, { watch: '1' });
  b.matchId = pass.matchId;
  await waitFor(() => b.view, 5000, 'the watcher to get a view');
  if (b.view.you !== null || b.view.seats.some((s) => s.hand) || b.view.legal.length !== 0) fail(`a watcher sees no hands and has no moves: ${JSON.stringify({ you: b.view.you, legal: b.view.legal })}`);
  send(b, OP_FORFEIT);
  await playOut([a, c], { maxMs: 120000 });
  await waitFor(() => b.view && b.view.phase === 'ended', 5000, 'the watcher to see the end');
  if (a.forfeits.length + c.forfeits.length > 0) fail("a watcher's forfeit must do nothing");
  log('watching: friends only, by pass, no hands or moves, saw the game to the end');
  for (const p of [a, b, c, stranger]) p.socket.disconnect(true);
}

/** Names: set_name's rules, a name taken in any casing, the named flag, and the ways round it closed. */
async function testNames() {
  const a = await makePlayer('nina');
  const b = await makePlayer('omar');
  const before = await rpc(a, 'account_links');
  if (before.named !== false) fail(`a new account is not named yet: ${JSON.stringify(before)}`);
  const stamp = Date.now() % 1000000;
  const name = `Nina ${stamp}`;
  // Too short, too long, a symbol, a staff name behind a digit, a zero-width space, a variation selector,
  // an emoji, a Hangul filler, a listed word in full-width letters, a Cyrillic letter in a Latin name.
  for (const [bad, why] of [['a', 'Too short.'], ['x'.repeat(17), 'Too long.'], ['nina@home', 'Use letters, numbers and spaces only.'], ['Adm1n', 'Pick a different name.'],
    ['Nina\u200b', 'Use letters'], ['Nina\ufe0f', 'Use letters'], ['\ud83d\ude42\ud83d\ude42', 'Use letters'], ['\u3164\u3164\u3164', 'Use letters'],
    ['\uff46\uff55\uff43\uff4b', 'Pick a different name.'], ['Nin\u0430', 'one alphabet'],
    // An accent on a listed word, a dotless i in a staff name, a phone number, fifteen marks on one Thai letter.
    ['f\u00fcck', 'Pick a different name.'], ['Adm\u0131n', 'Pick a different name.'], ['0544123456', 'no more than 6 numbers'], ['_Nina', 'between words'], ['Suppor\u0167', 'Pick a different name.'], ['\u0e01' + '\u0e47'.repeat(15), 'Use letters']]) {
    const said = await rpcRejected(a, 'set_name', { name: bad }, `the name ${JSON.stringify(bad)}`);
    if (!said.includes(why)) fail(`set_name ${JSON.stringify(bad)} should say "${why}", said "${said}"`);
  }
  const set = await rpc(a, 'set_name', { name: `  ${name}  ` });
  const after = await rpc(a, 'account_links');
  if (set.name !== name || after.named !== true || after.username !== name) fail(`set_name: ${JSON.stringify({ set, after })}`);
  for (const taken of [name, name.toUpperCase()]) {
    const said = await rpcRejected(b, 'set_name', { name: taken }, `the taken name ${taken}`);
    if (!said.includes('That name is taken')) fail(`a taken name should say so, said "${said}"`);
  }
  // The holder may change the casing of their own name.
  if ((await rpc(a, 'set_name', { name: name.toLowerCase() })).name !== name.toLowerCase()) fail('changing the case of your own name');
  // No way round the rules: not the account update, not a username at sign-up.
  let updated = false;
  try { await a.client.updateAccount(a.session, { username: 'Admin' }); updated = true; } catch (e) { /* expected */ }
  if (updated) fail('a direct account update must be refused');
  const client = new Client(KEY, HOST, PORT, false);
  const sneaky = await client.authenticateDevice(`e2e-sneaky-${Date.now()}`, true, name.toUpperCase());
  if (sneaky.username.toLowerCase() === name.toLowerCase()) fail('signing up with a name someone holds in another casing must not give it');
  // The sign-in methods the game does not offer would create an account under any name.
  for (const [how, signIn] of [['custom', () => client.authenticateCustom(`e2e-custom-${Date.now()}`, true, 'Admin')], ['email', () => client.authenticateEmail(`e2e${Date.now()}@example.com`, 'password-1234', true, 'Admin')]]) {
    let signedIn = false;
    try { await signIn(); signedIn = true; } catch (e) { /* expected */ }
    if (signedIn) fail(`${how} sign-in must be refused`);
  }
  // Friends find each other by name in any letter case.
  const found = await rpc(b, 'find_player', { name: name.toUpperCase() });
  if (found.userId !== a.userId) fail(`find_player in another casing: ${JSON.stringify(found)}`);
  // A fresh token carries the new name into the next room.
  const fresh = await a.client.sessionRefresh(a.session);
  if (fresh.username !== name.toLowerCase()) fail(`a refreshed session should carry the new name, got ${fresh.username}`);
  log('names: rules, taken in any casing, named flag, account update, sign-up and unused sign-ins closed, found in any casing, refresh carries the name');
  for (const p of [a, b]) p.socket.disconnect(true);
}

try {
  await testNames();
  await testPrivateRoom();
  await testForfeit();
  await testFriendsAndInvites();
  await testRejections();
  await testQuickPlay();
  await testBotGame();
  await testTutorial();
  await testServices();
  await testDesigner();
  await testPlus();
  await testClubs();
  await testGiftsAndWatching();
  log('E2E OK');
  process.exit(0);
} catch (e) {
  console.error(e);
  process.exit(1);
}
