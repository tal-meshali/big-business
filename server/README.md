# Big Business server

Nakama runtime for the authoritative game. Two layers:

- `src/engine/`: the pure rules engine. No Nakama imports, no clock, no global randomness. `game.ts` holds the rules, `view.ts` the per-seat views, `auto.ts` the simple auto-move and `bot.ts` the heuristic bot; covered by `game.test.ts` and `bot.test.ts`. This is the reference implementation of `docs/design/rules-spec.md`.
- `src/match/`: the Nakama match handler (lobby, seats, bots, timers, per-seat views, reconnection) and the wire protocol.
- `src/main.ts`: registers the match handler and the RPCs listed below. Every RPC is wrapped by `guardRpc` and reads its payload through `src/match/input.ts` (pure validators, unit-tested): malformed JSON, arrays, wrong types and out-of-range numbers are rejected with a short message, and any other failure is logged and returned as `internal error`. `src/match/ratelimit.ts` holds the per-user rate limits (fixed one-minute windows in the `ratelimit` storage collection, atomic through versioned writes).

## Commands

```
npm install
npm run check        # typecheck + tests + bundle
npm test             # engine tests only
npm run build        # bundles src/main.ts to build/index.js for Nakama
docker compose up    # Postgres + Nakama 3.28 with build/ mounted as the module dir
```

Nakama console: http://127.0.0.1:7351 (admin / password). API on port 7350 with server key `defaultkey`. All keys in `local.yml` are development values.

## End-to-end tests

With Nakama running (Docker Compose, or a local binary against Postgres):

```
node e2e/play.mjs                       # Node client: private room + quick play, ~2 minutes
godot --headless --path ../client --script res://tests/e2e_client.gd   # real Godot client vs bots
```

Purchases have their own run, `tools/store-e2e.sh` in the repo root: `e2e/store.mjs` and the client's `tests/e2e_shop.gd` against a Nakama it starts itself beside a stand-in for RevenueCat (`e2e/fake_revenuecat.mjs`).

`e2e/play.mjs` verifies room codes, ready gating, hidden information, illegal and malformed action rejection (the match survives), timeout auto-move, leave and rejoin, coin conservation on every state, dividend day, friend requests with room invites delivered as notifications (and refused for strangers), bad RPC payloads and the report rate limit, quick play filling with bots after the lobby wait, and the shop, Remote Config, push-token and analytics RPCs (including the server-to-server ones over the http_key). Both scripts exit non-zero on failure.

## Production

`Dockerfile` bakes `build/index.js` into the official Nakama image. `docker-compose.prod.yml` plus `Caddyfile` run Postgres, Nakama and automatic TLS on one VPS; see `docs/deploy.md`.

## Wire protocol

Payloads are JSON strings.

| Direction | Opcode | Payload |
|---|---|---|
| client -> server | 1 `OP_ACTION` | `{"type":"take_supply"}` / `{"type":"take_market","cardId":n}` / `{"type":"play_portfolio","cardId":n}` / `{"type":"play_market","cardId":n}`; anything else (or over 256 bytes) gets `OP_ERROR` `bad action payload` |
| client -> server | 2 `OP_READY` | empty; marks the sender ready in a private lobby |
| client -> server | 3 `OP_EMOTE` | `{"emote":"<id>"}` from `EMOTE_IDS`; 2 s cooldown per player, checked before parsing; unknown ids and payloads over 128 bytes dropped |
| server -> client | 10 `OP_VIEW` | `PlayerView` for that seat (see `src/engine/types.ts`), sent after every accepted action, join and leave |
| server -> client | 11 `OP_EVENTS` | `{seq, events: GameEvent[]}` for animations |
| server -> client | 12 `OP_LOBBY` | `LobbyMessage` while waiting to start |
| server -> client | 13 `OP_ERROR` | `{message, action?}` |
| server -> client | 14 `OP_EMOTE_SHOWN` | `{seat, emote}` relayed to everyone at the table |
| server -> client | 17 `OP_EARNINGS` | `EarningsMessage` (`src/match/earnings.ts`): what the game that just ended paid this player, line by line, with the level before and after, season points, open quests and newly unlocked looks. Sent once after the last view, and again to a player who rejoins the ended match |

## RPCs

| RPC | Payload | Returns |
|---|---|---|
| `quick_play` | `{}` or `{"tutorial": true}` | `{matchId}` (open public lobby or a new one; tutorial match when asked); 12 per minute per user |
| `create_room` | `{stepSeconds?, maxSeats?}` | `{code, matchId}`; `stepSeconds` 0 (no timer) or clamped to 5..120 (default 30), `maxSeats` to 2..7 (default 7); 6 per minute per user |
| `join_room` | `{code}` | `{code, matchId}`; error `invalid code` or `room not found` (a code whose match has ended is removed). Join the match with `{code}` as join metadata: a private room refuses a join without its code |
| `get_profile` | `{}` | `{progress: {xp, level, gamesPlayed, wins, streak, lastDailyClaim, bestRank, trackXp, quests, equipped}, dailyAvailable, quests: {daily: [...], weekly: [...]}, trackXp, unlocked, equipped: {cardBack, table}, track: [{xp, cosmeticId}]}`; each quest row is `{id, text, target, xp, progress, claimable, claimed}` |
| `claim_daily` | `{}` | `{claimed, xpAwarded, progress}`; once per UTC day, streak grows on consecutive days |
| `claim_quest` | `{id}` | `{ok, progress, trackXp, unlocked}`; pays a completed quest's XP, once. Quests are normally collected when the game that finishes them ends; this is for a leftover (a concurrent claim or daily claim of the same row fails with `try again`) |
| `equip_cosmetic` | `{slot, id}` | `{ok, equipped}`; `slot` is `cardBack` or `table`, `id` must be unlocked on the track or an owned shop skin |
| `store_catalog` | `{}` | `{configured, coins, packs: [{productId, name, coins}], skins: [{id, slot, name, coins, owned}], unlocks, owned}`; `configured` is false until `REVENUECAT_API_KEY` is set. Money prices come from the store plugin on the device, skins cost `coins` |
| `buy_skin` | `{id, price}` | `{ok, coins, owned, unlocked}`; pays a card back or table felt with coins; errors `not enough coins`, `already yours`, `unknown item`, `price changed`; 20 per minute per user |
| `sync_purchases` | `{}` | `{configured, owned, credited: [{id, productId, coins, sandbox}], waiting, coins, equipped, unlocked}`; re-reads the caller's RevenueCat purchases, pays out coin stacks not paid yet (`credited` repeats each for ten minutes, by `id`, in case an answer got lost, `waiting` counts those to ask for again; after a purchase, and for Restore Purchases), stores them in the server-only `purchases/owned` row and puts a refunded skin that was equipped back to the default; 12 per minute per user; `store unavailable, try again` when RevenueCat cannot be reached |
| `get_remote_config` | `{}` | `{shopEnabled, pushEnabled, pushCooldownMinutes, tutorialAutoRoute, quickPlayWaitSeconds}` |
| `register_push_token` | `{token, platform}` | `{ok}`; an FCM registration token, `platform` `android` or `ios`; keeps the 3 newest devices; 6 per minute per user |
| `unregister_push_token` | `{token}` | `{ok}` |

Server-to-server RPCs refuse player sessions; call them with `?http_key=<runtime http_key>&unwrap` (`docs/deploy.md` "Shop, push and analytics"):

| RPC | Payload | Returns |
|---|---|---|
| `set_remote_config` | any subset of the Remote Config keys | the whole config; unknown keys dropped, numbers clamped |
| `analytics_report` | `{days?}` (1..60, default 14) | `{cohorts: [{day, installs, d1, d7, d1Rate, d7Rate, tutorial, firstGame, peopleGame, purchase}]}`, newest install day first |
| `revenuecat_webhook` | a RevenueCat webhook body | `{ok, synced}`; needs the `REVENUECAT_WEBHOOK_AUTH` value as the Authorization header, then re-syncs every Nakama user id the event names; a coin stack's refund takes its coins back and an undone refund returns them |
| `report_player` | `{userId, reason, matchId?, note?}` | `{ok}`; `userId` must be an existing user other than the caller, `note` is cut to 200 characters; written to the `reports` storage collection (system user, console-only) as one row per UTC day, reporter and reported player with a `count` and the first 10 reports' `{reason, matchId, note, at}` in `entries`; 5 per minute per user |
| `find_player` | `{name}` | `{userId, username}`; username match in any letter case (the exact spelling first), never the caller; error `not found` otherwise; 20 per minute per user |
| `invite_friend` | `{userId, code}` | `{ok}`; caller and target must be mutual friends (Nakama friend state 0), the target must not have blocked the caller, and the code must be a live room. Sends a persistent in-app notification, code 100 (`INVITE_CODE`), subject `Room invite`, content `{code, fromName, fromUserId}` where `fromName` is the caller's server-side username cut to 32 characters; 10 per minute per user |
| `set_name` | `{name}` | `{name}`; gives the caller the name other players see, under the rules in `src/match/names.ts` (2 to 16 characters; letters from a list of alphabets, digits, spaces, `_` and `-`; at least one letter and at most 6 digits; one separator between words and none at the ends; marks only on a letter of their alphabet, three in a row at most; no mixing of Latin with Greek or Cyrillic; a word list, read through look-alike letters; nothing that looks like the game, its staff or its bots; not held by another account in any letter case) and marks the account `named`. A refusal is a sentence to show the player. Refused with `nameLocked: true` in the account's metadata (set by hand after a name report). 10 per minute per user. Before-hooks drop a refused username at sign-up, refuse the sign-in methods the game does not offer (custom, email, Facebook, Game Center, Steam) and refuse Nakama's own account update from clients, so this is the only way to a name (decision D17). At start-up the module adds a unique index on `lower(username)`, or a plain one when the database already holds two names that differ only in case |
| `account_links` | `{}` | `{apple, google, device, username, named, nameLocked}`; `named` is false until the player has picked a name with `set_name` (or an operator has locked one); `nameLocked` is true when an operator set the name after a report; which sign-in methods the caller's account has (from `accountGetId`), so the lobby can show link state without parsing the raw account. Linking and unlinking Apple / Google use Nakama's own link API from the client; see `docs/deploy.md` "Social sign-in" |

Rate-limited calls beyond their budget fail with `too many requests`. Friend requests (Nakama's own `AddFriends` API) are limited the same way by a before-hook, 20 players per minute (a request naming several players costs one per player).

Storage permissions: `profile/progress` and `purchases/owned` are readable by their owner only and never client-writable; `rooms`, `reports`, `ratelimit`, `analytics`, `analytics_cohort`, `config` and `push` are server-only; the `season` leaderboard is authoritative. Before-hooks on Nakama's WriteStorageObjects and DeleteStorageObjects refuse any client request touching those collections (`SERVER_COLLECTIONS` in `src/match/reports.ts`), so a client cannot pre-seed a row the server would trust (and a profile or purchase row the client created anyway is ignored).

Match labels carry the mode, open flag and seat counts, never the room code: any client can list matches.

Progression (`src/match/progression.ts`, pure and unit-tested) is applied by the match handler once when a game ends: XP that follows the capital the player ends with (`xpGameBase` 20 plus `xpPerCoin` 2 per coin of final score, both in Remote Config; halved for games against bots only; decision D23), and season points on the `season` leaderboard (monthly reset, only for games with at least two humans). Adding, accepting, removing and blocking friends use Nakama's friends API from the client; the social RPCs (`src/match/social.ts`, invite rules unit-tested) only look players up and deliver room invites as Nakama in-app notifications (no push).

Shop, analytics, Remote Config and push: curated skins are cosmetics with `paid: true` (`src/match/cosmetics.ts`), owned only through RevenueCat entitlements read by the server (`src/match/store.ts`, `purchases.ts`). Analytics (`src/match/analytics.ts`, `metrics.ts`) count installs, D1 / D7 and the funnel per install day from `get_profile` and game ends. Remote Config (`src/match/remote_config.ts`) holds switches the server and client both read. "Your turn" pushes (`src/match/push.ts`, `push_sender.ts`, `turn_push.ts`) go through FCM HTTP v1 when a turn starts for a player who is away from the match. Without their `.env` keys the shop reports `configured: false` and no push is sent.

Quests (`src/match/quests.ts`): three daily quests picked deterministically from the UTC date and two weekly ones from the ISO week (seeded, so every player sees the same list and nothing is stored per selection). The handler advances them from each finished game's stats (Market takes and their coins from the action log, gold, majorities and tokens at the end, human count, rank). A finished quest pays its XP when the game ends (`awards.ts` `settleGame`, which also builds the earnings receipt). All XP also counts toward the free cosmetic track (`src/match/cosmetics.ts`): card backs and table felts unlock at XP thresholds, and a profile from before the change keeps its place (old track points count 12 XP each); nothing on the track is sold (decision D5).

## Match lifecycle

0. `quick_play` with `{"tutorial": true}` creates a solo tutorial match: one human seat, two bots with a longer think delay and deterministic tie-breaks, no step timer, a fixed seed, and the learner always seated first. Its label mode is `tutorial`, so public quick play never joins it.
1. `quick_play` RPC returns an open public match id (or creates one). Public lobbies start when full (5 seats) or 20 seconds after the first player joins, filling empty seats with bots to reach 3.
2. `create_room` RPC returns a 6-character code and a private match id; `join_room` resolves a code. Joining a private lobby needs the code as join metadata (`{code}`); players already in the lobby and seated players rejoining a started game do not. Private rooms start when everyone has sent `OP_READY` and there are at least 2 humans (a bot fills the third seat).
3. During play the server applies bot moves after a short delay and auto-moves a human seat when its deadline passes. Real-game bots use the heuristic bot (`src/engine/bot.ts`); timeouts and tutorial bots use the simple `autoAction` (rules-spec section 8). Three consecutive timeouts convert a seat to a bot, which then plays with the heuristic bot; rejoining reclaims it.
4. Reconnection: a user whose seat exists may rejoin the match and receives a fresh view. A second socket of the same user takes the seat over (views go to the newest session; the older session's leave is ignored), so a phone that changed networks reconnects before the server has noticed the drop. The action log is kept in match state for a future replay feature.
5. The match ends 45 seconds after the game ends or when everyone leaves.

## Runtime constraints

Nakama runs JavaScript in goja, so the bundle targets ES2016 and the engine avoids `structuredClone`, `Array.prototype.flat`, `Object.fromEntries` and `at()`. Type definitions are vendored in `types/nakama-runtime/` from heroiclabs/nakama-common (see `VERSION`).
