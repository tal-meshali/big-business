# Big Business mobile design review

The fan of company shares and the gold Play button explain the game before a player reads a line. The biggest friction came one step later, when the interface offered a choice the player couldn't make. Keep the visual system and put the price, rule or correction where the player acts.

## Priorities

| Priority | Element | Problem | Impact | Change |
| --- | --- | --- | --- | --- |
| P1 | fDraw | Price buried in the instructions | Players have to reread the prompt before spending | Show the exact capital cost or free draw on the button. Use legal moves to detect unaffordable draws even when the server supplies a price. Implemented. |
| P1 | Play | Keep and Sell were both suggested when Sell was disabled | The player had to infer the restriction | Explain the Market pickup and offer Keep or another selection. Let coached moves use their own hint. Implemented. |
| P1 | Private rooms | Letter-only instructions, partial submissions and errors behind the sheet | Valid codes look wrong and retries lack context | Accept formatted codes, check the server alphabet locally, enable gold Join only when ready, and show retry guidance by the field. Implemented. |
| P1 | Offline lobby | The main learning action was disabled while connecting | A new player couldn't easily discover the rules | Open the local illustrated guide from How to play until the guided match is available. Implemented. |
| P2 | Friends | Long names cut off next to three row actions | Similar names can be hard to distinguish | Show the full name above Remove friend. Implemented and checked with similar prefixes. |
| P2 | Six-seat table | Capital, tokens and player labels compete at small sizes | Difficult to scan opponents on short phones | Show the full human opponent name and capital total above moderation actions. Implemented without resizing the board. |

## Scorecard

Subjective assessment of the original mobile interface, out of ten.

| Area | Score | Evidence |
| --- | --- | --- |
| Hierarchy | 8 | Gold directs attention to Play and Continue. Draw cost is less prominent. |
| Composition | 8 | The hand anchors the table. The busiest Market crowds the center. |
| Typography | 7 | Archivo Black makes totals distinctive. Small seat labels are harder to read. |
| Spacing and alignment | 8 | Stable row edges and fixed Close actions support long lists. |
| Color and contrast | 7 | Cream on night reads well. Small lilac captions deserve device checks. |
| Components | 8 | Consistent wells, buttons and progress bars across social and reward panels. |
| Usability | 6 | Room entry and disabled moves needed clearer feedback. |
| Accessibility | 6 | Company symbols supplement color. Small labels remain a concern. Assistive technology unverified. |
| Identity | 9 | Company marks, felt and the investor card form a recognizable family. |
| Perceived quality | 8 | Polished transitions between standings and earnings. Error recovery was less complete. |

## Direction and verification

Keep the purple lobby, green felt, ink outlines, company symbols and minted coins. Reuse UiTheme.GOLD for the available main action, WELL for recessed fields, 14-unit body text, 8-unit row gaps, 12-unit sheet gaps and 44–48-unit controls. Keep animation brief and respect reduced motion. The five immediate changes above cover draw price, constrained moves, code entry, retry feedback and offline learning.

Reviewed Godot portrait fixtures at 720 × 1280 and 720 × 1560 across lobby, naming, profile, rules, tutorial, rooms, social panels, quests, shop, designer, feedback, gameplay, standings and earnings. Long lists scroll with reachable exits. Follow up on hardware with the native keyboard, VoiceOver, native bottom controls and live room failures. The browser demo and marketing pages were outside this mobile review.

## Follow-up tasks and acceptance checks

| Owner | Task | Acceptance check |
| --- | --- | --- |
| Friends | Identify the selected friend before removal | Two names sharing a prefix are distinguishable in the menu. The heading cannot trigger removal. Rebuilding the list preserves the selected user ID. |
| Seats | Make opponent details readable on a full table | Tapping a human seat reveals the full name and capital, including gold worth three each. Mute, Report and Block retain their action IDs. |
| Room | Help players recover from a failed join | Explain a full room, started game, invalid code or connectivity failure when the server identifies it. Clear stale feedback on edit and keep Close above the keyboard. |
| Integration | Verify all three changes together | Run the Godot smoke suite and inspect the long-name menus and retry sheet with the panel screenshot fixture. |
