# Big Business: theme and companies

Working theme: a bright, slightly retro world of six ambitious companies fighting for market dominance. Players are investors collecting shares. Everything is friendly and readable for all ages: no casino imagery, no gambling language.

**Visual direction (decided 2026-09-28): title-deed cards on a board-green table.** The look borrows the language of classic property-trading board games: off-white cards with a black border and a solid colour band naming the company, black text, a pale green playing surface with a darker green rim, and white panels with ink borders. It must not copy any specific board game's logo, mascot, property names or exact board layout.

**Game finish (decided 2026-11-15): "After-hours trading floor".** Research on Clash Royale, Brawl Stars, casual hits and Balatro (direction page: https://claude.ai/artifact/4vBjfqE9DCKq12jtw6XrrD) gave the app the finish of a top mobile game around the unchanged cards:

- Lobby room: royal purple glow (`UiTheme.NIGHT`, `ROYAL`, `ROYAL_GLOW`) with slow gold rays and rising sparkles (`LobbyBackdrop`). The table room still follows the picked felt.
- Buttons (`GlossBox`) are raised keys: a rounded face lit from above, on a darker side of its own colour (12 px deep, 16 on the tall Play, 6 dp on the HUD tiles and 9 dp on the lobby's three cards), with a soft shadow. A press moves the whole face and its label down onto the base in 0.06 s and it springs back in 0.2 s (`ButtonPress`); the base stays still. A picked toggle stays part-way down, and a button that is off lies flat, grey. With reduced motion the face is simply down while held. Play uses Archivo Black. Other controls use Nunito Sans ExtraBold. Gold and cream carry dark labels. Violet, green and red carry white labels. A pale ring marks keyboard focus.
- Text boxes (`SlotBox`) are the counterpart of a raised key: a slot of pale glass cut into a violet frame that stands on a darker side, with ink text. The glass carries the room's light: a bright upper half with a curved edge and two slanted streaks near the end (`GlossBox.reflect`). While typing the frame turns gold and glows, and the glass warms (0.14 s in, 0.22 s out; at once with reduced motion). A field that is off has a grey frame. Longer text sits in the same slot (`SlotBox.frame_for`).
- Dropdowns (`Dropdown`) are violet keys with the same reflection on the face and a violet arrow on a cream disc. The list is cream with ink words, the same on every phone (Tal's call, 2026-12-25: the game's own theme everywhere, no system menus). A tap presses the key in, turns the arrow and opens the list out of the key in 0.16 s, above it when there is no room below. The picked word is a gold key in the list, scrolled into view; a half row at the foot shows there is more. A tap elsewhere or Android's back closes only the list.
- Capital (`CapitalChip`): a glossy minted coin (copper `#C7742E` for capital, gold `#FFC83D` for dividends; pale spot up-left, dark rim, ink lip) with the count beside it in Archivo Black and no backing: solid ink on a light surface, cream with a thick ink outline on a dark one (`CapitalChip.draw(..., on)` picks by the surface colour; the word beside it is quieter: 65% ink, or lilac on dark). Opponent plates, your strip, Market shares and flying coins all use it, and coins fly to and from the chip's coin. When a count changes it ticks: the number swells to 1.35x out of the coin (from its left edge) and flashes gold, the coin nudges 1.12x (0.08 s up, 0.22 s back; on light surfaces the gold count grows an ink outline while it flashes; the word fades while the count swells over it), and a mint "+N" or red "-N" shows right after its count where there is room, holds, then fades. With reduced motion on, only the flash and the fade remain.
- Wordmark (`LogoTitle`): two-tone gold face, ink outline, brown extrusion, tilted -3 degrees, with a glint every 4 s. The same drawing slams in as "YOUR TURN" at the table.
- App icon and boot splash: the lobby's room (royal purple glow, sixteen gold rays at the lobby's width and colour, two gold glints) behind three share cards fanned like a hand (Pinecone 6, Redline 10 on top, Tidewater 7; white numbers with an ink outline) and a glossy gold capital coin struck with a rising arrow. Outlines are heavier than in the game (22/1024) so they hold at home-screen size, and the icon has no text. The Android adaptive icon puts the room alone in the background layer and the cards and coin, inside the 66 dp safe circle, in the foreground. The splash is portrait (drawn at 1620x2880, stretch mode Cover) and starts as the lobby's first frame: the same room with the rays in the same place, and the BIG BUSINESS wordmark at `LogoTitle`'s size and position, so at the cut only the hand changes. Source: `tools/logo_art.py` writes the SVGs (`client/icon.svg`, `tools/art/`); `tools/make_icons.gd` rasterises them into `client/icons/`.
- Lobby HUD: avatar with a level diamond, name over the XP bar, streak flame, season trophy and the daily gift (wiggles with a red "!" while a bonus waits). The PLAY button breathes and has a light sweep. A dock along the bottom edge holds Friends, Quests (red badge = quests ready to claim), Shop, Clubs and More, as pictures over their names (`IconTile`).
- The dock is the game's own on every phone (Tal's call, 2026-12-25; it was Apple's tab bar before): cream with an ink edge, like the bar under the table, with five cheerful pictures in the emoji spirit, ink outlines and smiling faces (`client/icons/dock/*.svg`), over ink captions. A finger on it brings a piece of lavender glass (`DockSlide`, `dock_lens.gdshader`) that runs along with it on a spring: tabs blur as it passes over them, and the one it stops on is clear and a little larger, with a violet caption and the phone's own light tick at each (`Sfx.tick`; on iPhone through `BBHaptics`). Nothing opens until the finger lifts; lifting away from the bar cancels. The picked picture gives a small hop. With reduced motion the glass follows without the spring and nothing hops.
- Motion is short (0.06 to 0.3 s) and always tied to something that happened or something waiting for a tap; only one element per screen loops for attention.
- Pop-ups move like the phone's own sheets (`SheetMotion`): up from the bottom edge (about 0.35 s), under the finger one to one when pulled down, and back down when closed (about 0.25 s). A pull past a third of the way or a quick flick closes; a shorter one returns. One critically damped spring drives it all, so a sheet flicked away can be caught on the way and never bounces; one closed by its button finishes. The room behind dims with the sheet's position. A list scrolls first and hands the finger to the sheet only at its top; text fields, sliders and the crop box keep their own drags. A short bar at the top says a sheet can be pulled. The first name, and a picture being edited or cropped, cannot be pulled away; unsaved Founder changes are kept. Android's back closes the top sheet. With reduced motion, a 0.12 s fade replaces the slide. Moments of the game itself (get ready, dividend day, the earnings report, the wait after Play again, reconnecting) are not sheets and keep their own entrances.
- Dividend day's cut scene (`DividendShow`, Tal's call, 2026-12-26: a shareholder meeting, picked over an earlier bowling alley): the last shares lie open on the table for a second, then each company is one item in a boardroom high over the city at dusk. Its screen comes down with name and logo, its holders sit along the table, each as the avatar they dressed (Avatars, below) behind a name plate in the colour of their top (yours is gold), and hold up a share card with how many they have ("Who holds the most shares?"), and the player with the majority sits in the gold chair at the head. The gavel comes down: MOTION PASSED!, the head's card turns gold, the line below says who has the majority, and the others' copper coins slide up the table to the head, turning gold on the way. No majority leaves the gold chair empty and the meeting ADJOURNED ("Tied at 2 shares, no dividend"); a company nobody else holds has NOBODY ELSE at the table, one nobody holds at all has NOBODY CAME, and holders with no capital left shrug at NO COINS. The agenda on top keeps who collected what. The boardroom doors close between two companies. It ends with the winner crowned behind the big desk as chair of the board, then the standings slide up from the bottom edge (0.42 s) as it fades. About 3 s per company, some 20 s in all; the coins shown are the ones really paid when a player cannot cover a debt; a tap closes the doors for the next one and Skip leads straight to the standings, whose buttons take no press for the first 0.45 s. With reduced motion each company is two still pictures and the standings fade in. This is the one place where motion runs longer than 0.3 s for show.
- Earnings report (`EarningsReport`, after the Dividend day standings): a cream panel like the standings (`UiTheme.panel` under a gold band, lavender `well` rows). The XP total is violet and gold is kept for the band and the one gold button; the level bar and the quest bar are mint. Its one moment is the XP counting up while the level bar fills (0.55 s), and on a level-up the level plate lighting up pale gold with a gold rim and the badge bouncing as the bar crosses over. A tap skips it, and a device that reports a reduce-motion setting gets the end state (not every platform reports one to Godot). The buttons take no press for the first 0.35 s, so a double tap on Continue cannot land on Play again.

## Vocabulary

| Concept | In-app word | Never use |
|---|---|---|
| Card | Share | Card (in UI copy), stock (ambiguous) |
| Chip value 1 / value 3 | Capital (bronze coin) / Capital (gold coin, worth 3) | Chip, bet, wager |
| Market row | The Market | Pool, table |
| Face-up cards in front of you | Your Portfolio | Tableau |
| Anti-Monopoly chip | Regulator token | Anti-Monopoly (Oink's term) |
| Draw pile | Share supply | Deck (fine in code, avoid in UI) |
| End-of-game payout | Dividend day | Scoring |
| Match | Round / Game | Hand (poker term) |

## The six companies

Share counts must be 5, 6, 7, 8, 9, 10 (45 shares). Each company has a unique hue **and** a unique icon silhouette, so colorblind players can tell them apart by shape. The share count is printed on every card so a player never has to remember it.

| # | Company | Shares | Sector | Band colour (hex) | Icon silhouette | Personality |
|---|---|---|---|---|---|---|
| 0 | **Sunny Side Solar** | 5 | Energy | Yellow `#F2C230` (ink text on band) | Sun (circle with rays) | Cheerful, scarce, the "small majority" company |
| 1 | **Pinecone Foods** | 6 | Food | Green `#3F9E4F` | Pinecone (tall triangle) | Wholesome, steady |
| 2 | **Tidewater Freight** | 7 | Shipping | Blue `#2E6FD8` | Anchor | Reliable, big volume |
| 3 | **Cogwheel Robotics** | 8 | Tech | Orange `#F07A1E` | Gear (toothed circle) | Busy, ambitious |
| 4 | **Nimbus Air** | 9 | Travel | Violet `#7B4FC6` | Cloud | Glamorous, expensive to hold |
| 5 | **Redline Motors** | 10 | Automotive | Red `#D6262C` | Wheel with lightning bolt | The giant everyone fights over |

Palette: table `#C7DFC9` with rim `#9BBE9F`; card face `#FFFDF6`; panels white; ink `#1C1C1C`; bronze coin `#B8722E` (capital coins on the table now use the `CapitalChip` copper, see above); gold coin `#E2B23A`; coach band orange `#F7941D`; dividend band gold; alerts and the title plate red `#D6262C`. All text is ink on light surfaces, or white on a colour band (ink on the yellow band).

Contrast rule: yellow and orange are the closest pair, so their icons (sun vs gear) are the most different silhouettes, and every band also carries the share count.

## Card face layout (portrait 5:7), title-deed style

```
+----------------------+
|  7  |   FREIGHT      |
|  Tidewater Freight   |
|                      |
|     COMPANY SEAL     |
|                      |
|   7 shares issued    |   deed-style footer line
+----------------------+
```

- The band is at the top, so the share count and name stay visible in a fanned hand.
- The art window contains a company seal with fine radial lines and two concentric rings. A custom design replaces only this window. The count, name and footer remain visible. The seal shrinks and moves up when a coin badge is present.

## Card back

Off-white with an ink border, a row of six company-colour stripes top and bottom with an ink rule under each, and "BIG BUSINESS" set in ink. Custom decks may replace the back with any 5:7 image (premium).

## Table

The "3D table" design (2026-10, canvas "Big Business — 3D Table": start page, tutorial, table). Sizes below are design points on a 390 x 844 phone; the client multiplies them by `UiTheme.layout_scale` (about 1.85 on a 720 px wide canvas).

- Room: a dark radial glow derived from the picked felt (`UiTheme.room_colors`), so every felt skin gets a matching room.
- Felt: a 380 x 620 rounded table tilted 32 degrees away from you and seen in perspective (`TableBoard`), with a 14 dp rim in the edge colour and two darker layers under it for thickness. Printed on it in spaced capitals: the Market in the middle, your Portfolio near you; the supply pile at the far end carries only its count. Zones are dashed outlines that fill and pulse when you can use them.
- Cards on the felt shrink with distance: Market shares at half size in up to two rows, the supply pile face down with its stacked edges, your kept shares in one small stack per company.
- Your hand stands at the near edge of the felt, fanned 7 degrees per card. Anything you can tap now (the supply, Market shares, hand cards) has an orange ring; a Market share your own token blocks is hatched.
- A share you can play is tapped, then Keep or Sell, or dragged to where it goes (`HandDrag`). The carried share shrinks to 0.62 and rides 30 dp above the finger; the zones it may go to are outlined in ink, and the one it is over fills with gold, its shares make room and a ringed copy of the share lies where it will land. Letting go plays only what is lit: a flick does not, because a play cannot be taken back, and the finger must have moved 30 dp up first, so a slip or a sweep along the hand plays nothing. A shorter slide counts as a tap. Anywhere else the share glides back.
- Opponents sit on white plates with an ink edge around the far side (left, top, right, clockwise from your left), with their face-down hands fanned on the felt in front of them. A plate shows avatar, name with a "bot" or "away" tag, capital, and a pip per company held with a gold "R" seal for each token. Names are ink (a softer ink while away); the "bot" or "away" tag is ink on a pale lilac pill. The seat whose turn it is turns pale gold with a gold rim, with the timer arc around its avatar.
- The table keeps its light surfaces: seat plates and the bottom bar are white and cream with ink text, not the royal night colours (Tal's call, 2026-11-23). What opens over the table (dividend day, forfeit, reconnecting, the emote bar, the seat menu, notices) is cream too, over a dark shade.
- Top bar (on the room's own background, no band): on a phone with a Dynamic Island (or an Android punch hole) the logo sits left of the camera and the timer and Forfeit right of it, in the strip above the safe area, scaled down a little if needed; where they do not fit there (the notch iPhones) they stand in a row under the safe area. The logo on the left, no words, then the timer in a cream pill (gold rim on your own turn, red in the last seconds), then a quiet cream Leave on the right, which becomes a red Forfeit once leaving would cost the game. No status words: the gold plate says whose turn it is, the panels and the prompt say the rest (Tal's call, 2026-11-27). Bottom bar (cream, rounded top, ink text): you (capital and pips), emotes, rules, the prompt (what to do, or what the others just did), and the move buttons.
- The lobby's pop-ups (Friends, Quests, Shop, Clubs, More, Join, Bots, Season standings, Send feedback) are cream sheets under a violet title band, with ink text, lavender rows and a quiet outlined Close (`UiTheme.panel`). The dark purple is kept for the rooms, the dock and the shade behind a sheet, never for a box, a row or a sheet (Tal's call, 2026-12-25).
- Sheets with several kinds of content are pages to swipe between, not one long scroll (Tal's call, 2026-12-26): `SwipePages` under a `TabStrip`. The pages follow the finger, the pill follows the pages, and each page must fit a 720x1280 screen without scrolling (`shop_flow.gd` checks the shop's).
- The shop has three pages: Coins, Founder and Looks. The tab pill is cream there, as gold means money. The coin balance sits in the title band as a cream pill (`CoinBalance`), coin stacks are whole-tile 3D keys (`CoinPackTile`) whose picture grows with the amount (`CoinPile`). Gold means real money and nothing else on this sheet, except the one key that asks "Buy?"; a price in coins is a violet key with a coin before the number.
- Every panel is cream with an ink edge, a soft shadow and a band in the action colour; the title is ink on gold and orange, cream on violet and red.
- The More menu uses left-aligned navigation rows.
- The rules are a full-height cream sheet with tabs instead of a title band (`UiTheme.paper_sheet_style`, `TabStrip`); Quests has the same tabs under its band. The pill of a tab strip can be dragged from tab to tab.
- Type: Archivo Black for titles, counts and scores; Nunito Sans (ExtraBold for labels and buttons, Bold for paragraphs). Buttons are violet by default, gold for the main action, mint for rewards, red for danger, cream for quiet ones (Close, Leave). Gold is the one main action of a screen, or of a row in a list (Accept, Join); it also marks the thing in use (the picked crest, the card back you play with). A tab strip inside a form that already has a gold button (Send feedback's Bug / Idea / Other) picks with a cream pill instead, so the action stays the only gold. A disabled button is grey whatever its colour was. Display type gets a slightly wider word space, so two-word labels do not close up under their outline.
- Start page: a little felt with the six shares fanned above it (they sway, and flip when tapped), the title card on a red band, your portfolio (name, level, XP, streak, daily bonus, season standings), Play now, How to play, private rooms; friends, quests, the shop, rules, account and server below the fold.
- The wait after Play again is a cream panel under a violet band over the finished table: "Finding players" with the count, the countdown, Start with bots in gold and a quiet Leave. It keeps one size from the start, so its buttons do not move. A game against bots starts at once; "Next game" shows only if that takes about a second, with Leave after 3 seconds.

## Text on screen

One rule decides where words go: a name touches the thing it names, a sentence goes where there is room for it, and a message that passes goes in a place that passes.

- Roles (sizes in design points, see `UiTheme.TYPE_*`): title 20 (panel bands, big scores), heading 16 (names, the line that leads a row), body 14 (sentences), label 13 (detail lines under a name, notices, small buttons), caption 11 (section names in spaced capitals). Nothing is smaller than 11, the lobby's level and XP figures included.
- Colours on the table's light surfaces (seat plates, bottom bar): ink `#1A1238` for text, soft ink `#6B6585` for an away name, pale lilac `#D3CBF2` behind a "bot" or "away" tag, pale gold `#FFF1C9` for the active plate.
- Colours on sheets: ink for text, soft ink `#6B6585` for quieter text, violet `#5B32C8` for figures and key words, green `#0B6B3E` for "live", amber `#8A5200` for "waiting"; rows are lavender `#EEE8FF` with a `#CDC1F6` edge.
- Colours on dark surfaces (the rooms): cream `#FFF6DE` for text, lilac `#B7AEE6` for quieter text, gold for scores and the thing in use, mint for rewards and "live". Button labels use contrast without outlines.
- On the felt: "THE MARKET" and "YOUR PORTFOLIO" are printed in the felt's own dark tone, standing on the top-left of each zone's outline; while a zone can be used its name turns into gold letters on an ink tab. When the Market wraps to a second row, which reaches over the Portfolio's top line, "YOUR PORTFOLIO" becomes an ink tab on the zone's bottom line, drawn above your shares so a tall stack cannot hide it. The supply shows only its count: a gold number on an ink tab at the foot of the pile; the prompt and the Draw button name it.
- The top bar has no status words. Sentences about the game go to the prompt in the bottom bar. One-off messages (muted, report sent, a forfeit, an error from the server) show in a notice pill of two lines at most in the strip between the top bar and the highest seat plate, and fade. Where that strip has no room for two lines (notched phones, many players, a tall prompt) the pill stands over the felt just above your hand instead, never on the top bar or the players' names. A lost connection dims the table under a Reconnecting panel ("Connection lost. Reconnecting" with stepping dots) and a small quiet Leave game, which asks the forfeit question first; in a game it keeps trying until the network is back, and the timer hides meanwhile. If the game cannot be rejoined the panel turns to "Connection lost" with Back to lobby in gold. On the results screen a drop leaves the standings up. "YOUR TURN" slams with its hint only on your first three turns of a game.
- Lists are rows on lavender plates: a name over a quieter detail line, the figure in violet on the right. Standings rows carry a medal with the place; your own row is pale gold, on dividend day too. A list that can outgrow the screen scrolls inside its panel with Close fixed under it; in the season standings your own place past the top ten stays pinned under the list. Facts (the stats panel) are rows too: the name on the left, the figure in violet on the right.
- Rare or irreversible actions leave the row: a friend row keeps Invite, Watch and Gift, and "Remove friend" sits in the menu behind "•••"; "Leave club" is the last, quiet, narrow button of its panel and asks for a second tap.
- Helpers in `client/scripts/ui/ui_theme.gd`: `panel`, `well`, `standing_row`, `title`, `body`, `caption`, `meter`, `ink_box`, `dot_icon`. `client/tests/screenshot_panels.gd` renders every panel for a look; pass a locale and a height after the folder (`... -- out en 1280`) to check the shortest screen.

## Profile and the name step

The profile opens from the avatar and name in the lobby's HUD (`ProfilePanel`), in the lobby's purple room.

- The hero is the investor card (`InvestorCard`): the player drawn as a share, in the same title-deed layout as the six companies. The gold band carries the level where a share prints its count, then "INVESTOR" and the name; the name line carries the club, or "Independent investor"; the art window holds the avatar on a sunburst; the footer reads "Level N investor". It sits at the logo's tilt, and a tap turns it over to the card back the player has equipped.
- It slides up like every pop-up; then the XP bar runs up to its value and one sheen crosses the card.
- Under the card: the XP bar with the XP inside it (the level is on the card), then the record on a cream panel set like a deed's rent table, a label, a dotted leader and the value in Archivo Black (`LedgerRow`). Games played, wins, best finish and daily streak inform; under a hairline, Season, Club and Look have a chevron and open the standings, the clubs and the card-back picker.
- Plus members get a second panel: win rate, average and best capital, top-three finishes, games with people, six company-colour chips with the majorities held, and the last ten finishes as round chips (a win is gold). While Plus is on offer and the player has none, the panel is one sentence and a "See Plus" button; otherwise it is hidden.
- Last, quiet on the purple: Change name and Copy name, how the account is kept (guest or linked) and the link buttons.
- Room is left for what the XP and quests plan adds: a career title can take the card's name line or footer, a rank emblem and a picked tag chip fit the band and the art window's corners, and badges and streak history are further panels in the scroll.

The name step (`NamePrompt`) is an orange deed sheet that rises at the bottom of the screen with one field, under a tilted investor card that fills in as the player types. It covers the screen with the purple room, so nothing of the lobby reads through. It is shown once at first launch ("Pick a name", "Let's play", no way out but a name) and from the profile ("Change your name", with Cancel beside Save; a tap outside the sheet cancels too, unless a new name was typed, when it only puts the keyboard away). With the keyboard up, the card gives up height so the name being typed stays on screen. The copy asks for a nickname, not a real name, because players of every age see each other's names. One line under the field gives the rules ("2 to 16 letters or numbers.") and turns red with what is wrong when a name is refused, while the field shakes once. If saving fails for a reason that is not the name (no connection, an outage, too many tries), a "Not now" button appears, so a new player is never locked out; the lobby asks again at the next connection. Until a name is picked, the HUD reads "New investor" and the card "Your name", never the random string the server made, and Change name starts from an empty field; the lobby remembers this between launches.

## Avatars

An avatar (decision D33) is data in `client/scripts/game/avatar_look.gd` and a drawing in `client/scripts/ui/avatar_art.gd`: ink outlines as thick as the cards', flat cloth colours, big round heads that read at 30 points. `AvatarArt.figure` draws the whole character in a mood (calm, worried, glum, happy, a shrug), `bust` the shoulders-up portrait, `head` the head alone. Points are scaled, not the canvas, or the feathered edges blur. A frog's eyes stay in front of any hat.

- **Portraits** (`AvatarView.portrait`) are the only way to show a player: frame, bust, then the role's medal. Ears and hats rise over the frame's top, the shoulders are cut by it.
- **Frames** (`avatar_frames.gd`) stay inside the disc, so the turn timer runs round them, and never move.
- **The wardrobe** (`AvatarPanel`) is a full-screen page in the purple room, opened by the gold button on the profile: the avatar on a gold podium with its portrait beside it, and a paper sheet with one tab per slot. Each piece is shown on the player's own avatar, framed on where it is worn. A tap on a piece they have puts it on and saves by itself. A tap on any other tries it on: the foot then says what it costs or at which level it comes, and gold is for Buy alone. Nothing is bought by the first tap, and leaving the tab takes the tried piece off. A colour picked during a try belongs to the try. "Surprise me" has an Undo until the next change. The page talks to the server one request at a time, keeps a change the server has not got yet, and sends it again by itself. A lost answer to a purchase is settled by what the account owns, never by a guess.
- **Motion:** a 0.24 s squash as a piece goes on, and a cheer of 1.3 s after buying or when the avatar is tapped. With reduced motion there is neither squash nor hop.
- **Coins to spend** are the gold coin (`CapitalChip.coin`, gold). Capital at the table stays copper until dividend day.
- `client/tests/screenshot_avatars.gd` renders the wardrobe and a sheet of portraits.

## Swag on avatars

Swag (decision D32) is drawn by `client/scripts/ui/swag.gd` for every avatar: the ring replaces the plain white ring (gold `#FFC83D` with a deeper lower band and a light upper arc for Founder, blue `#3D8BFF` for Designer, with an ink line between ring and fill), and a medal sits on the lower right at 45 degrees, on the shoulder, where it hides neither face nor hat: an ink crown on gold (cream jewels on its tips at profile size), or a paint brush on blue (thin ink handle, metal band, fat gold head: a head wider than the handle is what tells a brush from a pencil). The lower left is for the presence dot (friends list, `AvatarView`) and the level diamond (lobby). Small medals drop the crown's jewels, which read as eyes. At the table the medal is drawn under the turn timer, which must never be covered, and seat plates pull it in (`Swag.SEAT_REACH`, `SEAT_SCALE`) so the arc only crosses its rim. A disconnected seat greys the ring and medal with the rest of the avatar. Swag never animates: it is on screen all game. `client/tests/screenshot_swag.gd` renders every place it appears.

## Regulator token

A small round token in the company colour with a white "R" and the company icon. Tooltip on first appearance: "You hold the most Tidewater shares. You can't take Tidewater from the Market, but you don't pay onto Tidewater shares when you draw."

## Coins

- Bronze coin: capital 1. Gold coin: capital 3.
- Dividend day flips coins from bronze to gold with a satisfying spin. Coins never show a currency symbol.

## Bots

Named after office archetypes so they read as friendly, not fake people: Intern Ivy, Analyst Avi, Broker Bo, Auditor Ada, CEO Cal, Investor Ines. Bots have a small "bot" badge; no bot is ever presented as a human.
