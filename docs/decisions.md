# Decision record

Decisions made by the project owner on 2026-09-27, after the research in `docs/research/`. Each entry is short on purpose: what was decided, why, and what it implies.

## D1. Name and theme: "Big Business", fully re-themed

- **Decision:** the app is called Big Business. It reimplements the mechanics of Startups (Jun Sasaki, Oink Games) with original company names, icons, art and rule text. No licence is sought.
- **Why:** mechanics are not protected by copyright; names, art and rule prose are. Re-theming removes the IP risk without waiting on a licensor that competes with its own app.
- **Implies:** nothing from Oink may appear in the app or store listing: not the title, the six company names, the animal mascots, the card art, the chip art, the colour scheme, or rulebook sentences. The companies are defined in `docs/design/theme.md`. The rules are written in our own words in `docs/design/rules-spec.md`. The app and store copy do not mention Startups or Oink.

## D2. Engine: Godot 4.6 with GDScript

- **Decision:** the client is built in Godot 4.6 using GDScript.
- **Why:** solo developer, zero licensing, small builds, strong 2D tween and UI nodes, official Nakama client, official StoreKit 2 and Play Billing plugins as of 4.6.
- **Implies:** no C# on mobile (export still experimental). Godot 4.6 is pinned; upgrades are deliberate.

## D3. Backend: Nakama, self-hosted, TypeScript match handlers

- **Decision:** Nakama runs the authoritative game. Match logic is a pure TypeScript rules engine wrapped by a Nakama match handler.
- **Why:** it bundles auth, friends, groups, chat, leaderboards, storage and matchmaking, and has an official Godot 4 client. Self-hosting costs $20 to 40 a month.
- **Implies:** clients send intents only; the server shuffles, deals and scores. The engine is pure and unit-tested independently of Nakama.

## D4. Audience: every age

- **Decision:** the app targets all ages.
- **Why:** the game has no gambling; framed as investing it fits a 4+ / PEGI 3 rating.
- **Implies:**
  - No casino framing anywhere: no "bet", "gamble", poker chips, slot iconography or "casino" in store copy. Currency is "capital" and cards are "shares".
  - No free-text chat for anyone under 13. Ship preset phrases and emotes only at launch; free-text chat, if ever added, is gated behind a 13+ declared age.
  - Custom card upload (the premium feature) is gated at 13+ (16+ where the EU requires it), because photos are personal data under COPPA. Younger players can still see custom decks in private rooms only if the host opts in.
  - Ask for age at first launch (neutral age screen, not a yes/no gate), store only the age bracket, and keep analytics and advertising SDKs configured for mixed audiences (no personalised ads). Without an ad network configured for families, ship with no ads at all.
  - Contact info, report and block are available to every player.

## D5. Premium: one-time "Designer" unlock first

*Changed by D32 (Founder includes Designer) and D34 (coins and Founder are what is sold).*

- **Decision:** premium launches as a one-time, non-consumable purchase ("Designer", $4.99 to 9.99, final price to be tested) that unlocks custom card designs. No subscription at launch.
- **Why:** a one-time cosmetic unlock reviews cleanly with Apple and Google and does not require the ongoing-value promise a subscription needs. A subscription can be layered on later if there is enough rotating content.
- **Implies:** entitlements are checked server-side via RevenueCat. Custom decks display in private rooms only at launch. Restore Purchases is required on both stores. No loot boxes, no virtual currency at launch; curated skins, if sold, are priced in real money.

## D6. Portrait-first

- **Decision:** the table is designed for portrait, one-handed play. Landscape is not planned.
- **Why:** real-money poker apps and every premium casual card game moved to portrait; landscape-forcing apps get complaints.

## D7. Working directories

- `docs/` research, design and decisions.
- `server/` Nakama TypeScript runtime: pure rules engine in `server/src/engine`, match handler in `server/src/match`.
- `client/` Godot 4.6 project.

## D8. Shop, analytics, Remote Config and push stay on our server

- **Decision:** store entitlements are read by the Nakama server from RevenueCat and kept in a server-only row; analytics are aggregate counts per install day in Nakama storage; Remote Config lives in Nakama storage; "your turn" pushes are sent by the server through FCM HTTP v1. Firebase is used only for FCM delivery and, later, Crashlytics.
- **Why:** D5 requires server-side entitlements and Restore Purchases. D4 (every age, no personalised ads) is easiest to keep when no analytics SDK collects device data: D1 / D7 and the first-session funnel need only install day, active days and first-time steps. The server itself reads some switches (push off, quick-play wait), so Remote Config has to be where it can read them.
- **Implies:** the client never says what it owns; it buys through the store plugin and asks the server to sync. Server-to-server RPCs (Remote Config, analytics report, RevenueCat webhook) need the runtime http_key, which is a production secret. Without RevenueCat or FCM keys the shop reports "opens soon" and nothing is pushed. Pushes are capped (one per cooldown per player and match) and only sent when a turn starts for a player who is away.

## D9. Left-to-right layout, larger type (2026-10-02)

- **Decision:** the client always lays out left to right (`internationalization/rendering/root_node_layout_direction=1`), and UI text is about 20% larger than the first pass (labels 19 px, buttons and inputs 22 px on the 720 px canvas; seat cards widened to 220 px).
- **Why:** on the owner's first local run (macOS in Hebrew) Godot mirrored the whole table: the supply pile jumped to the right and the hand fan rendered off screen. The app has no translations, so the locale should not flip the layout. Text was also too small on a phone.
- **Implies:** if Hebrew or Arabic translations ever ship, right-to-left support is a deliberate project: the table's absolute positions (`_hand_slot`, seat slots) assume left to right. New UI uses the larger sizes as the floor.

## D10. The "3D table" design (2026-10-02)

- **Decision:** the client follows the "Big Business — 3D Table" design: a felt table tilted 32 degrees in perspective with printed zones, opponents on plates around the far side, the hand standing at the near edge, a cream bottom bar, Archivo Black and Nunito Sans (bundled, OFL), and a start page with a fanned set of shares over a small felt. Layouts are written in design points of the 390 x 844 artboard and scaled by `UiTheme.layout_scale`, so the same layout fills a 16:9 and a 19.5:9 phone. The tutorial coach dims the table except the area its step is about.
- **Why:** the owner asked for the design to be implemented. Scaling from the artboard also fixes the remaining "too small on a phone" complaint from D9: the design's 44-point buttons become 67 to 81 px on the 720 px canvas, and nothing on the table is under the 48 px touch target.
- **Implies:** the tilt is drawn in 2D (`TableBoard.project`), not with a 3D scene, so cards stay ordinary Controls and every smoke and e2e hook still works. D9 still holds: the layout is pinned left to right, and Hebrew-locale screenshots match the default ones. Company art is drawn in code (sun, pine, anchor, gear, cloud, bolt) until the commissioned art in TODO-local F replaces the art window. The browser table (`web/big-business.html`) follows the same design: the felt is tilted with a CSS 3D transform, and its start page lists the app-only features (clubs, gifts and watching, Designer, online tables). Its opponents' plates show their kept shares as small stacks per company, and a Monopolies row above the plates shows who holds each company's regulator token; a gold crown chip marks a monopoly everywhere it appears (2026-10-02).

## D11. Designer: art windows and backs, rendered on the device, reviewed before others see it (2026-10-02)

- **Decision:** a custom deck is a card back plus one picture per company that fills the art window on the card face; the frame, company name and share count are always drawn by the client. The device crops and encodes each picture as a WebP at a fixed size (back 250 x 350, window 324 x 228, 64 KB at most); the server checks the header, size and length, stores it once per content hash, and serves it by hash. A picture shows to other players only once it is approved, by the Cloud Vision scan when a key is set or by the operator. Only the host's selected deck shows, only in private rooms (and in games against bots, D35). The age question (D4) is asked inside Designer for now.
- **Why:** Nakama's JavaScript runtime cannot decode or resize images, so rendering has to happen on the device, and a fixed template means the server can verify what it stores without decoding it. Keeping the frame in code means a custom deck can never hide which company a card is. Approval before display, private rooms only, and the host's deck only keep the moderation surface small enough for one operator (research 05 section 4).
- **Implies:** the art travels as RPC payloads (about 90 KB), within Nakama's HTTP request limit; the socket message limit is untouched. Refused pictures are deleted, not kept; three strikes end uploads for an account. Plus (more slots, public-match opt-in) builds on the same deck row.

## D12. Plus is built but switched off (2026-10-02)

- **Decision:** the Plus subscription (research section 7, Phase 3) is in the code and is offered only while Remote Config `plusEnabled` is on; it ships off. Plus includes Designer, ten deck slots instead of three, the deck in quick play (opt-in on both sides, never to players under 13), a dated Plus skin each month, full lifetime stats, and a Plus host's card back and felt on every seat of their private room. Members keep every benefit while the switch is off.
- **Why:** D5 launches without a subscription; a subscription needs ongoing value the store reviewers can see, which the monthly skin provides only once its art exists. Building it now behind a switch lets the operator turn it on after the Designer launch without a release.
- **Implies:** the purchase row keeps each subscription's expiry and readers drop it once passed, so a lapsed Plus ends without waiting for a webhook; an equipped Plus skin falls back to the default. Stats are recorded for every player, so joining Plus shows a full history. Quick play custom decks reach only players who said they are 13 or older and switched them on.

## D13. Clubs: picked names, no chat, a weekly league (2026-10-02)

- **Decision:** a club is a Nakama group that only the server creates and joins. Its name is an adjective and a noun from fixed lists plus a number ("Golden Partners 412"), its crest one of the six company icons; there is no description and no club chat. One club per player, 30 members. Season points a player earns (games with other people only) also go to their club's weekly league and to their own part of it; both reset on Monday with the weekly quests. Moving clubs starts the player's part from zero; the old club keeps what they earned.
- **Why:** D4 rules out free text for players under 13, and a typed club name or a club chat would be the first text one player shows another, needing a moderation queue. Picked names and no chat keep clubs open to every age with nothing to review. Tying the league to season points rewards playing with people, which the game needs for its liquidity, and adds no new grind.
- **Changed by D36 (2026-12-31):** the founder now types the club's name.
- **Implies:** the client's own group calls (create, update, join, add users) and every chat channel join are refused by before hooks, so a modified client cannot get around the rules. If a weekly reward is added later it must be a free cosmetic, never anything sold. If clubs ever get chat, it needs the 13+ gate and moderation from D4 first.

## D14. Gifts are track points; only friends watch (2026-10-02)

- **Decision:** a friend gift is 5 points on the free cosmetic track: one a day to each mutual friend, ten sends a day, five collected a day, kept 7 days. Watching is for mutual friends only: the friend's match grants a short pass and the watcher joins with no seat, seeing what a player without a seat sees (no hands) and sending nothing the game acts on; at most 8 watch a game, and never the tutorial.
- **Why:** the research's "gift free currency" does not fit D5 (real money only, no virtual currency), so the gift is the one free thing players already earn. Small daily caps keep a ring of spare accounts from buying the track. Friends only matches the invite rule (D4): a stranger cannot find a child's game, and watching shows nothing a seat at the table would not.
- **Changed by D23 (2026-11-23):** track points are retired; a gift is now 15 XP, with the same caps.
- **Implies:** gifts and the `playing` rows are server-only storage. Nobody can be watched by a stranger, but friends can watch without asking; if players ask for it, add a setting to turn watching off. A watcher sees emotes but cannot send one.

## D15. Opponents' shares lie on the felt, with a chip for each regulator token (2026-10-02)

- **Decision:** each opponent's kept shares are drawn face up on the felt between their hand and the Supply, one small stack per company with its count, and a gold "R" chip edged in the company's colour sits on the corner of every stack whose regulator token that player holds. Your own Portfolio gets the same chip. The plate pips and the stamp when a token changes hands stay.
- **Why:** the plate pips were the only place to see who holds what, and they are small on a phone; the playtest list (TODO-local, section C) already asks whether players lose track of who holds a token. Stacks in front of each player read like a real table, and one chip shape everywhere makes a token easy to spot at a glance.
- **Implies:** the Supply's count label moved onto the Market's line so the right-hand opponent's shares do not cover it. At five or six opponents the stacks shrink to fit. The browser table (web/) shows the same stacks and a monopoly row.

## D16. "Play vs bots" instead of waiting, on the server (2026-10-02)

- **Decision:** the lobby offers "Play vs bots now" (a one-player game with two bots, now 2 to 4, see D28, and the normal timer that starts as soon as you join) and, while waiting in a lobby, "Start now with bots" (bots fill the empty seats at once). In a public lobby anyone waiting may start it; in a private room only the host may. These are real games: they count for XP, quests and stats like a quick play game that bots filled.
- **Why:** waiting 20 seconds for players who are not there is the worst part of a quiet server. The rules engine runs only on the server (TypeScript in `server/src/engine`), so a truly offline game would need a second engine in GDScript; the bot game reuses the server's bots and anti-cheat for free.
- **Implies:** a bot game is labelled `solo`, so quick play never lists it, and only its creator may join it. Playing with no network at all still needs a client-side engine; the browser table (web/) is that for now.

## D17. Players type their own name, under rules (2026-11-21)

- **Decision:** a new account gets a random name from the server, and the first launch asks the player for a nickname before anything else; the profile changes it later. Names go through one RPC, `set_name`: 2 to 16 characters, made only of letters from a list of alphabets (Latin with its European and Vietnamese accents, Greek, Cyrillic, Hebrew, Arabic, Devanagari, Thai, Japanese, Chinese, Korean), digits, spaces, `_` and `-`. Everything else is refused, which covers emoji, symbols and every invisible character. A name needs at least one letter and holds at most 6 digits (so it cannot be a phone number), has one space, `_` or `-` between words and none at its ends, and carries at most three vowel or tone marks in a row, each on a letter of its own alphabet. A name may not mix Latin with Greek or Cyrillic letters, goes through a list of refused words (matched through spacing, accents, digits standing in for letters, and Greek, Cyrillic and other letters that look like Latin ones), may not look like the game, its staff or its bots, and may not be held by another account in any letter case. A username sent at sign-up passes the same rules or is dropped for a random one; the sign-in methods the game does not offer (custom id, email, Facebook, Game Center, Steam) and Nakama's own account update are refused by hooks, so no name gets round the rules.
- **Why:** before this, the name a player typed in the lobby never reached the server, so everyone showed under a random string, while a modified client could give itself any name at all. Tal chose typed names over picked ones (as clubs had until D36) because a name is the player's identity at the table. A name is the one piece of free text every player shows every other, including children (D4), so it is short and filtered; the word list is English and a first line only, and `report_player` covers what it misses.
- **Limits:** the word list is English and short; words that are also ordinary names are refused only as a whole word ("Nazir" and "Yamashita" pass), so some rude compounds pass too, and so do staff-like compounds of the short words ("gamemod"). A staff word is refused anywhere inside one word and where the whole name starts with it ("Ad min"), not across later spaces, so "Mad Miner" passes; a word split by a number is read as its parts, so "Bot4ny" is refused. The staff words are English too: the Russian word for admin passes. Look-alike letters are read as Latin for the word list only: a name written wholly in Greek or Cyrillic capitals, or with a letter such as the dotless "ı", can still look like another player's name ("МАХ" beside "MAX"). Letters outside ASCII fold to one case only as far as the database's locale does. Reports (`reason: name`) cover the rest: the operator renames the account in the Nakama console and adds `nameLocked: true` to its metadata, after which `set_name` refuses that account, the profile says a moderator set the name, and the account counts as named (it is never sent to the name step). The old name stays on the season and club boards until that player's next game that counts (delete their records there in the console to remove it at once), and at tables until their session renews, two hours at most.
- **Implies:** the server must be deployed before or with the client. A client talking to an older server gets no `named` flag and asks nobody; an older client on the new server keeps working but can no longer name an account. The session token carries the name, so the client refreshes its session after a change and the next room seats the player under the new name. Friends are found by name in any letter case, so a rename breaks the name a friend remembers, not the friendship. Season and club boards show the name the player had when their row was last written, so a new name appears there after the next game that counts.

## D22. A share drawn from the Supply may be sold the same turn (2026-11-22)

- **Decision:** only a share taken from the Market restricts the Play step: the player may not sell a share of that company back to the Market that turn. After a Supply draw any share in hand, the drawn one included, may be sold.
- **Why:** the owner's call on how the game should play; it departs from most rules summaries, which restrict after a draw too.
- **Implies:** draw-then-sell cycling is bounded only by the draw cost and the finite Supply (rules-spec section 9). `tookCompany` in the state and view is set only by a Market take. Numbered D22 because D17 to D21 are taken by open PRs.

## D23. One reward, XP, and it follows capital (2026-11-21)

- **Decision:** players earn XP only; there is no spendable game currency. XP after a game is linear in the capital the player ends with (proposed: 20 for finishing plus 2 per coin of final score). Quests, gifts and the daily reward pay XP, and the cosmetic track reads XP; track points are retired.
- **Why:** the owner wants the coins a player ends with to matter beyond the result. One number keeps D5 (no virtual currency) and needs no economy to balance.
- **Implies:** season points stay based on finishing place. D14's gift becomes XP with the same caps. The full plan is `docs/design/engagement-plan.md`.
- **Away seats (2026-11-24):** a seat whose player timed out three turns running is played by a bot. If a bot is still playing it when the game ends, the game is recorded like a forfeit: it counts as played and pays no XP, quest credit, season points or win, and for the others at the table that seat was a bot (as after a forfeit), so nothing can be earned by leaving an account idle. Playing a turn or rejoining before the end makes the seat the player's again, and the game then pays in full. The standings tell an away player why there is no earnings report.

## D24. Retention is kind, not aggressive (2026-11-21)

- **Decision:** nothing a player earned is taken away, nothing is "last chance", a day's goals fit in 15 to 20 minutes, reminders are opt-in and rare, and nobody is shamed. The streak is forgiving: rewards sit on a calendar that never moves back.
- **Why:** the owner asked for it in those words, and D4 (every age) already rules out pressure tactics.
- **Implies:** no streak reminders, no rank demotion, no expiring rewards, no countdown offers. A feature that breaks one of the seven rules in the plan is redesigned or dropped.

## D25. A monthly season with ranks (2026-11-21)

- **Decision:** the cosmetic track restarts each month with about 6 free rewards, on the existing season reset. Season points also give a rank, Bronze to Blue Chip, that only goes up within a season.
- **Why:** the leaderboard already resets monthly and Plus already promises a monthly skin (D12); the owner asked for ranks.
- **Implies:** about 6 new cosmetics a month. A missed season's rewards return later. Thresholds are fixed numbers, not percentiles, while the player base is small.

## D26. Tags, special roles and swag (2026-11-21)

- **Decision:** the server grants tags shown beside a player's name: Owner (the owner's account only), Team, Founding Investor (every account created before the public launch, plus anyone the owner adds), and earned ones such as Top Recruiter and Season Champion. "Swag" is what shows on a player at the table to display prestige: frame, rank emblem, tag, nameplate, card back, win effect. The store sorts cosmetics into categories.
- **Why:** the owner asked for ranks, special roles for himself and for veterans, store categories and swag.
- **Implies:** tags, titles, rank emblems and rank frames are never sold. Tags live in server-only storage and are set by operator RPC. Swag never covers game information.

## D27. Growth inside the app, with an invite tournament (2026-11-21)

- **Decision:** this plan covers invite rewards, a shareable result card and an invite tournament the owner can start by operator command; the top inviter earns a tag after the owner approves the board. Store page and soft-launch planning are separate.
- **Why:** the owner chose in-app growth and asked for the tournament.
- **Implies:** an invite counts only when a new account on a new device reaches level 3. The tournament is hidden from players under 13.

## D28. The player picks 2, 3 or 4 bots (2026-11-26)

- **Decision:** "Vs bots" opens a small sheet with three table sizes: 2, 3 or 4 bots (3 to 5 players). A tap starts that game at once; there is no confirm step. The size played last is remembered on the device and shown gold; a new player sees 2 gold. `quick_play` takes `botCount` (clamped 2 to 4, default 2) and answers with the count it used.
- **Why:** Tal asked to choose how many bots to play against. A bigger table plays differently: the share supply is fixed, so each player gets fewer turns (bot-only simulation: about 17 turns each at 3 seats, 11 at 4, 7.5 at 5) and a win is harder.
- **Implies:** an older client sends no count and gets 2 bots, as before. The server must be deployed before a client that sends `botCount`; until then the client is told 2 and remembers 2.

- **Play again (2026-12-25):** it repeats the kind of game that just ended. After a game against bots it starts another with the same number of bots at once; after the tutorial it starts a bot game too (the size last picked, 2 for a new player), so nobody waits right after learning the rules; after any other game it is a quick play, and the table shows the wait for players (count, countdown, Start with bots, Leave). Before this it was always a quick play, so a bot game was followed by a wait of up to 20 seconds and then two bots.

## D29. Players can write to the team from the app (2026-11-26)

- **Decision:** More has "Send feedback or report a bug". The sheet picks Bug, Idea or Other, takes up to 1000 characters, and has a switch for device details (app version, system, phone model, screen size), on for bugs and off otherwise, with the exact line shown under it. Two optional fields take a name and an email so the team can answer (Tal's request, 2026-11-28), and the sheet opens with "Anything you want to tell us, please feel free, and we will answer as soon as we can 😊". The email is used only to answer. The fields show only to players 13 or older: when the app has no age answer yet, the sheet asks the same neutral age question as Designer (and saves it); a player under 13 sees a kind line instead ("ask a grown-up to write to us"), and the server also drops a name or email from an account whose saved bracket is under 13 (COPPA). The server keeps each message as a server-only row in the `feedback` collection (account id, game name, the optional contact name and email, category, text, details when sent, time). The operator reads them with `home\feedback.ps1` on the server PC (or the `feedback_list` RPC, or the console) and clears handled ones with `-Done`. Limits: 3 a minute and 20 in 24 hours per account.
- **Why:** Tal asked for a way for players to send bug reports or anything else to the team. Storing on our own server needs no new account or service and keeps the words between the player and the team. Free text is allowed for every age here because no other player sees it (D4 keeps free text away from what players show each other; contact with the team is something D4 asks for). No log, location or account detail is attached.
- **Implies:** the server must be deployed before the client build (an older server refuses `send_feedback`, and the sheet says it could not send). Answers go by email from Tal's own address; there is no reply channel inside the app. Messages are kept at most 90 days: each listing with `home\feedback.ps1` deletes older ones (`feedback_done {olderThanDays}`), and `-Player <id>` deletes everything one player sent, for a deletion request. Possible later steps: a notice to Tal when one arrives (email or push, needs an account), and recent client errors attached to bug reports.

## D30. Founder: your own companies in the rooms you host (2026-11-23)

- **Decision:** a one-time unlock "Founder" (`bb_founder`, entitlement `founder`; Plus includes it) lets a player give any of the six companies their own name, a colour from a fixed palette of twelve and a logo: one of eighteen drawn logos, or for players 13 and older (16 in the EEA, as for Designer) their own logo picture. Each custom company keeps its slot's share count, so only the look changes. The six at a table must differ in name, in the name on the colour band, and in colour and logo, where too-alike pairs count as one (green and lime, blue and navy, orange and brown, red and pink; pine and mountain, bolt and globe), because chips on the felt show only the colour. With "Use my companies in rooms I host" on, every seat of a private room the player hosts sees them; quick play, the tutorial and other hosts' rooms keep the standard six (games against bots show them too since D35). Logo pictures go through the Designer art store and review; until one is approved others see the drawn logo. Names follow fixed rules (2 to 18 characters, letters, digits, spaces and `& ' - .`, a word filter); players report them from the report menu, and the operator can reset a player's companies with a strike that counts with picture strikes.
- **Why:** the owner asked for it ("create your own companies with logo, color and name, and use it for games you invite too"), and chose both drawn logos and uploaded pictures (2026-11-23). Reskinning the fixed six keeps the rules engine untouched; fixed colours and drawn silhouettes keep the companies apart for colourblind players and keep text readable on the band; private rooms only keeps typed names among people who chose to play together (the same scope as D11).
- **Implies:** players of every age may type company names, as they type their player names (D17); only the logo picture is 13+. Company names are the second typed text one player shows another, after player names; they are covered by the report menu and the `company_queue` / `moderate_companies` operator RPCs. The "Show other players' custom cards" setting hides them too, and blocking the host hides them. The browser table (web/) does not show custom companies. The server must be updated (Tal's Windows PC) before a client build with the Founder screen ships.

## D31. Offline games against bots, as practice (proposed 2026-11-27)

- **Decision (proposed, Tal to confirm):** with no connection, "Vs bots" and the tutorial still play, run on the phone by a GDScript copy of the rules and bots. Offline games earn no XP, quests, stats or season points. With a connection, Vs bots stays on the server as today (D16). Pass-and-play on one phone comes later, on the same local engine. Plan: `docs/design/offline-play.md`.
- **Why:** a game you can't open on a plane or when the home server is down feels broken. The engine is already pure TypeScript, but Godot can't run JavaScript on a phone, and embedding a JavaScript runtime means native builds per platform and review risk, so a GDScript port is the safer route. The phone owns an offline game end to end, so the server cannot trust its result: counting it would be a free XP button for a modified client.
- **Implies:** two engines. Recorded "golden" games (fixed seeds, fixed bot randomness) are replayed by both in CI, and CI fails if they disagree or the recordings are stale, so a rule change must land in both. The table screen is unchanged: a local match host sends it the same views and events the server does.

## D32. Swag by role, and Founder includes Designer (2026-12-06)

- **Decision:** a player's avatar shows their top one-time unlock to everyone: Founder a gold ring and a crown medal, Designer a blue ring and a paint brush medal; owning both shows Founder. It appears on table seats (including the player's own strip), the lobby avatar, the profile card (whose footer then reads "Level 5 Founder") and the friends list. Founder now includes Designer and every paid card back and table, now and later; Plus stays a separate subscription (its monthly skins and extra deck slots are not part of Founder), and Plus alone gives no swag.
- **Why:** Tal asked for "SWAG according to role" with exactly these marks, and for Founder to be the top tier that "gets designer and everything else" (he chose Designer plus all paid skins, not Plus perks, 2026-12-06). Only owned-for-good unlocks give swag, so a mark never comes and goes with a subscription.
- **Implies:** the server computes the tier (`swag.ts`): table seats get it in the view (`seats[].swag`, read when a player joins), `get_profile` answers it, and it is copied into the account metadata (`metadata.swag`) so the friends list, which comes straight from Nakama, can show it. Only the server writes metadata, so a client cannot fake a crown. The copy is refreshed on every purchase sync, grant and profile load, so accounts that owned an unlock before this change get their mark the next time they open the lobby. The server must be updated (`home\update.ps1`) before a client build with swag ships; an older server sends no tier and avatars stay plain. This amends engagement-plan section 10, where frames are earned and never sold: the Founder and Designer ring and medal are the one bought frame, because they mark what the player built rather than how they rank. A seat a bot plays after a forfeit shows no swag. The plan's "plain table" setting that hides other players' swag is not built yet. Known race: `set_name` and the swag copy both rewrite the account metadata without a version check; both write rarely, and a lost swag key comes back on the next lobby visit.

## D33. Avatars, and coins to dress them (2026-12-26)

- **Decision:** every player has an avatar: a person (eight skin tones) or one of twelve animals, dressed from a wardrobe of tops, trousers, shoes, hats, glasses and things to hold, in a frame. It is drawn in code, so one look serves a 30 point seat, the profile card and the cut scenes. At the table, in the lobby, on the profile card and in the friends list a player is their avatar from the shoulders up, in place of the initial; on dividend day the same avatars sit at the boardroom table. A piece is free, or costs coins (40 to 900), or comes with a level (lion 4, giraffe 7, elephant 10, dinosaur 15, and some clothes and frames): one of the three, never two. Coins are a second currency next to XP: a game pays 5 plus 1 per point of capital the player ends with (half against bots only, nothing in the tutorial), a new level 25, the daily bonus 10, and a new account starts with 100. Coins are also sold in stacks for real money (D34).
- **Why:** Tal asked for it (2026-12-26): "have a screen where you can customize your avatar, and unlock new props for them with coins and xp", rare animals at higher levels, the avatar in the game "from shoulders and above, and a frame that can also be customized as SWAG", and the same avatars in the videos; and on coins, "You receive coins after games too, and you can buy bulks of them for money". This replaces the "no virtual currency" part of D5 and D23. The kind rules of the engagement plan stay: nothing earned is taken away, nothing is last-chance, there are no random boxes, and every price is shown before the tap that pays it.
- **Implies:** coins, bought pieces and the look are fields of the profile row on the server (`avatar.ts`, `rpc_avatar.ts`, `wallet.ts`), so buying takes the coins and gives the piece in one versioned write; the client sends the price it showed, and a changed price is refused. The look is copied into the account metadata for the friends list, as swag is (D32), and read into the seat when a player joins and again when the game starts. A player who never dressed gets a starter look made from their id, the same on every phone. Bots have looks of their own. Accounts granted everything (`home\grant.ps1`) may wear everything. Players who already have levels start with 25 coins for each. A frame other than Plain takes the place of the Founder or Designer ring; the medal stays, now on the lower right where it hides no face. Remote Config can change what games pay and every price at once (`coinsGameBase`, `coinsPerCapital`, `avatarPricePercent`). The server must be deployed before a client build with the wardrobe; with an older one the avatar shows, and the wardrobe opens without pieces and says why. New pieces need both `avatar.ts` and `avatar_look.gd` (a server test compares them) and a drawing in `avatar_art.gd`.

## D34. The shop: money buys coins and Founder, coins buy looks (2026-12-26)

- **Decision:** real money buys two things, through the App Store's and Google Play's own payment: coin stacks (500, 1,500, 4,000 and 12,000 coins) and Founder. Coins are also earned after games (D33) and buy looks: avatar pieces in the wardrobe, card backs and table felts in the shop (300 to 400 coins). Designer is no longer sold alone; it comes with Founder. Plus stays switched off. Purchases while testing use the stores' own free test modes (TestFlight, Google license testers), not a fake of ours.
- **Why:** Tal's request (2026-12-26): "in game purchases are coin stacks, and founder costs real money too", with "the play store or app store's actual payment but without paying during testing". This replaces D5's "no virtual currency" and its real-money skins. Coins never buy an advantage in a game, there are no random boxes, and coins do not expire, so the store rules on odds and expiry have nothing to bite on. The stacks were made two and a half to three times larger, and the animals and fanciest pieces dearer, on 2026-12-27 because Tal found the first prices too high for what they bought.
- **Implies:** RevenueCat stays the judge of what was paid (D8). Coins are consumables, which entitlements cannot count, so the server pays each purchase in RevenueCat's list once, keyed by its id, in the same storage step as the balance. A refund takes the coins back, below zero if they were spent; what they bought stays. The plugin is our own (`ios/store`, `android/store`), a thin wrapper over RevenueCat's SDK: the ready-made Godot plugins are tied to one engine version and bring RevenueCat's paywall screens, which we do not use. The "Android" export preset now builds with Gradle and makes an app bundle, which the plugin and Google Play both need. Setup steps: `docs/store-setup.md`.

## D35. Your own cards in bot games, and your own pictures at once (2026-12-29)

- **Decision:** a player's Founder companies and Designer deck, when switched on, also show in games where they are the only human: Vs bots, a quick play or lobby that bots filled, and games played offline on the phone. The tutorial keeps the standard cards. A picture still waiting for review shows to the player who uploaded it, in every game they host; everyone else keeps seeing the drawn logo or standard card until it is approved. A refused picture shows to nobody.
- **Why:** Tal asked for it (2026-12-29): the kit chosen for hosted games "should also be shown in bot games", and "the photos I uploaded are not seen in a game". No scan key is set on the server, so every picture waited for a person, and its owner saw nothing either. Review exists to protect other people (D11); a bot game has none.
- **Implies:** the server sends the owner their own OP_DECK message when it differs from the others' (`room_deck.ts`), and `get_profile` carries the same look as `tableLook`, which the phone keeps with the saved profile for offline games. Friends watching a game against bots outside a private room get the look only under the quick play rules (13 or older, public custom cards on). The "show other players' custom cards" setting no longer hides a player's own. Friends see pictures only after review: `tools/review-pictures.sh` goes through the waiting ones. Deploy the server before the client build.

## D36. The founder types the club's name (2026-12-31)

- **Decision:** starting a club asks for a typed name instead of two picked words and a number. It follows the rules for player names (D17: the alphabets, digits, separators and refused words in `names.ts`), with 2 to 20 characters, and no two clubs share a name in any letter case. The name cannot be changed later. The crest is still picked, and clubs still have no description and no chat (D13).
- **Why:** Tal asked why club names were restricted. D13 kept them picked because they would have been the first text one player shows another; since D17 player names already are, under an automatic filter, so the same filter can carry club names.
- **Limits:** the word list is English and short, so some rude names will pass, and the list of open clubs shows a name to every player. A club has no report button; players can write through Send feedback, and the operator renames a bad one in the Nakama console (`docs/deploy.md`). Nothing stops its founder closing the club and starting another under the old name.
- **Implies:** the server must be deployed before the client build: an older server refuses a typed name, and the app says the club could not start. The server still takes two picks from the old word lists, so builds from before this can start clubs. Clubs that exist keep their names.

## D37. A new player plays before anything else (2027-01-02)

- **Decision:** a first launch opens on a welcome screen (`WelcomeScreen`) with one sentence and one button, "Deal me in", which opens the tutorial at once on the phone. "I already know how to play" goes past it. An app closed in the middle of that game opens on the welcome screen again. The name step (D17) comes after the tutorial, or on the way past it. The tutorial is a game already under way (`TutorialDeal`): the learner leads a company and holds its regulator token, the Market has coins on it, and they have three turns left. The coach (`Coach`) says one short line at a time and names the moves of the first two turns; the learner wins whatever they do on the last one. The home screen has one gold PLAY over "Play bots" and "Play with friends" (open a room, or join by code); the tutorial can be played again from More.
- **Why:** players complained that the app's landing was "too long and uninviting". A new player met a greyed home screen, a name form, and a home screen with thirteen buttons before the first card; then Play waited for players and explained nothing, or Learn put ten cards of text over a full game. Tal chose the shorter launch and asked for the tutorial to start in the middle of a play, "so that the game won't be long, and they will also see everything first", and that a new player "probably should win the first game".
- **Changes:** D17 (the name was asked before anything else), D28 (Play again after the tutorial: it now leads home instead) and the lobby's three cards. D4 is unchanged: no age is asked at first launch, only where it matters (D11, D29).
- **Implies:** the tutorial needs no server, pays no XP and counts for nothing (D31), so the funnel step `tutorial` stays at zero for builds from here on, and the switch `tutorialAutoRoute` does nothing in them. The server still deals the old tutorial to older builds. The deal is worked out against the simple bot policy: after a change to it, to the rules or to `RulesAuto`, run `client/tests/e2e_tutorial.gd`, which plays every line.
