# Golden games

These are recorded games and positions from the server's rules engine (`server/src/engine`). The app's offline engine is written in GDScript (see `docs/design/offline-play.md`). It replays these files and must get exactly the same results, so the two copies of the rules cannot drift apart.

Do not edit these files by hand. `server/src/engine/golden.ts` writes them.

- **Check:** `npm test` in `server/` records everything again in memory and fails if a file here differs. It names the game and the first field that changed. CI runs it on every push, so a rule or bot change cannot merge with stale recordings.
- **The app's copy:** `client/tests/golden.gd` replays every file here through the GDScript engine in `client/scripts/game/engine` and fails on the first difference in each recording. CI runs it on every push, so a rule change has to land in `server/src/engine` and in the GDScript engine together.
- **Re-record** after an intended rule or bot change: run `cd server && npm run golden`, then commit this folder together with the change. Each game that now plays differently fails on its own, so the test output lists them all.
- Files are compared byte for byte, with keys sorted. They must keep LF line endings (`.gitattributes` makes sure of that).

## Files

- `index.json` lists the game files, `dividends.json` and `bot_cases.json`.

### `<name>.json` (one game)

- `spec` holds:
  - `seed`: the game seed.
  - `botSeed`: the seed of the bot's random numbers.
  - `stepSeconds` and `clockStart`.
  - `policies`: one per seat, in the order the seats were defined.
- `seats` are the seat definitions passed to `createGame`:
  - Seats with policy `bot` or `auto` get ids `bot:<i>` and are bots.
  - Seats with `timeout` or `flaky` get `p<i>` and stand in for humans.
  - The game shuffles the seats. To find a seat's policy, match `state.seats[k].id` to `seats[i].id` and take `spec.policies[i]`.
- `start` is what `createGame(seats, seed, { stepSeconds }, clockStart)` returns.
- `steps` has one line per move. Every step carries:
  - `n`, `now` (the clock passed to `applyAction`, 0 without a clock) and `seat`.
  - `legal` and `drawCost`: the active seat's view of them before the move.
  - `bot`: the heuristic bot's pick.
  - `botDraws`: how many random numbers the bot drew to make that pick.
  - `auto`: what `autoAction(state, 0)` picks.
  - `action` and `auto_move`: the move applied, and the flag passed to `applyAction`.
  - `events` returned by `applyAction`.
  - `after`: a summary of the state after the move, with keys:
    - `active`, `phase`, `turn`, `seq`, `tookCompany`, `deadline` and `tokens`, as in the state.
    - `supply`: the number of shares left in the Supply.
    - `seats`: per seat, `[bronze, gold, autoMoves, hand size, portfolio size]`.
    - `market`: the coins on each Market share, in Market order.

  Every 7th step and the last step also carry:
  - `view`: the active seat's whole view before the move.
  - `state`: the full state after the move.
  - `spectator`: a spectator's view after the move.
  - `seatViews`: every seat's view after the move (a waiting seat sees its own hand and no draw cost).

  An odd interval means checkpoints land on take and play steps alike. The last step's `state` is the final state.
- `endViews` holds every seat's view once the game has ended, then a spectator's.

### Seat policies

| Policy | Picks | Auto move? |
|---|---|---|
| `bot` | `bot` | no |
| `auto` | `auto` (as the tutorial's bots do) | no |
| `timeout` | `auto` | yes, every turn, so `autoMoves` climbs |
| `flaky` | `auto` on 3 of every 5 of its own turns, `bot` on the other 2 | only on the turns it times out, so `autoMoves` reaches 3, then resets |

For `flaky`, the seat's own turn is `floor((turn - 1) / seat count)`. It times out when that number mod 5 is below 3.

Turning a seat into a bot after 3 timeouts is the match host's job (`server/src/match/actions.ts`). It is not recorded here.

### `dividends.json`

Random dividend-day positions. Each case gives `seats` (portfolio, bronze, gold), what `computeDividends` returns, and each seat's coins afterwards in `after`. To replay a case, build a state with those seats, empty hands and no tokens, then call `computeDividends`. Full games rarely end in shared ranks or deep shortfalls; these cases hit them many times.

### `bot_cases.json`

The first 3 take-step and 3 play-step checkpoints of each game, in these variants:

- `as_played`: the position as it happened.
- `stall_edge` and `stalled`: the turn number set so the Market takes so far (`turn - 1 - draws`) equal the bot's stall bound (`3 * draws + 15`, not stalled), or one more (stalled). The guard never fires in natural games. A stalled bot draws when it takes, and keeps the Market from growing when it plays.
- `crowded`: shares moved from the top of the Supply onto the Market (share `k` of the Market gets `k mod 3` coins) until there are 4, 5, 6 or 7 (cycling through the crowded cases in file order), or one share is left in the Supply. This covers draw costs above 3, and the timeout move keeping lone shares when the Market holds 4 or more.

Each case gives `state`, the active seat's `legal` and `drawCost`, `rngSeed`, the bot's pick `bot`, `botDraws`, and `auto`, what `autoAction(state, 0)` picks. The bot decides from `playerView(state, state.active)`, using its own stream, `makeRng(rngSeed)`.

## Bot randomness

In a game, the heuristic bot draws from one mulberry32 stream seeded with `spec.botSeed`, separate from the game seed. The recorder asks the bot for its pick on every step, whatever the seat's policy, and before `autoAction`.

The bot draws one number for each move in its scored list, in list order. It draws none when it has only one legal move, or when it returns early (drawing while the table is stalled). `botDraws` records the count, so a port can tell a desynced stream from a scoring difference.

## Notes for a port

- mulberry32 needs 32-bit unsigned arithmetic. GDScript ints are 64-bit, so mask with `& 0xFFFFFFFF` and emulate `Math.imul`.
- Keep the bot's sums in the same order. The bot uses `exp` and `pow`, which can differ in the last bit between platforms. The noise term keeps near-ties about 1e-11 apart, so a flip is unlikely, but it would show up as a differing `bot` pick with the same `botDraws`.
- Godot parses every JSON number as a float. Compare numbers by value.
- `autoAction`'s `tieBreak` argument is always 0 in the game and cannot change a pick (it adds the same amount to every option), so a port may leave it out.
