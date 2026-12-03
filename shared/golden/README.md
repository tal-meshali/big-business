# Golden games

Recorded games and dividend cases from the server's rules engine (`server/src/engine`). The app's offline engine (GDScript, see `docs/design/offline-play.md`) replays these and must get exactly the same results, so the two copies of the rules cannot drift apart.

Do not edit these files by hand. They are written by `server/src/engine/golden.ts`.

- **Check:** `npm test` in `server/` re-records every game in memory and fails if a file here differs, naming the first field that changed. CI runs it on every push, so a rule or bot change cannot merge with stale recordings.
- **Re-record** after an intended rule or bot change: `cd server && npm run golden`, then commit this folder with the change. The diff shows which games now play differently.

## Files

- `index.json`: the game files and the dividend file.
- `<name>.json`, one per game:
  - `spec`: seeds and each seat's policy (`bot`, `auto`, `auto_tie` or `timeout`, see `golden.ts`).
  - `seats`: the seat definitions passed to `createGame`.
  - `start`: what `createGame` returns.
  - `steps`: one line per move, each with:
    - `legal`, `drawCost`, `bot` and `auto`, worked out before the move.
    - `action` and `auto_move`: the move that was applied.
    - `events`: what `applyAction` returned.
    - `view` and `state`: the active seat's whole view before the move and the full state after it. These appear on every 8th step and the last one.
  - `end`: the final state.
  - `endViews`: every seat's view once the game has ended, then a spectator's view.
- `dividends.json`: random dividend-day seats, with what `computeDividends` returns and each seat's coins afterwards.

## Bot randomness

The heuristic bot and the `auto_tie` seats draw from one mulberry32 stream seeded with `spec.botSeed`, separate from the game seed. At every step the recorder:

1. Calls the bot first. The bot takes one draw for each move in its scored list, in list order. It takes none when it has only one legal move, or when it returns early (for example, drawing while the table is stalled).
2. Calls `autoAction(state, 0)`.
3. Takes one more draw if the seat's policy is `auto_tie`.

A port has to make the same calls in the same order.
