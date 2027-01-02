# Deploying the server

One small VPS runs everything until well past 10k monthly players. Steps:

1. **Provision** a 2 vCPU / 4 GB Linux VPS with Docker installed, and point a DNS A record for your domain (for example `play.example.com`) and `console.play.example.com` at it.
2. **Clone** the repo on the VPS and build the runtime there: `cd server && npm ci && npm run build` (Node 22). The root `Dockerfile` copies `server/build/index.js` into the image; commit nothing from `build/`.
3. **Configure**: from the repo root, `tools/make-prod-env.sh play.example.com > .env`. It fills every secret with `openssl rand -hex 32` and leaves the store keys empty. `.env` is git-ignored; keep a copy in a password manager. `NAKAMA_SERVER_KEY` is the key the Godot client uses (set it in `client/scripts/net/net.gd` or the in-app host field later).
4. **Start**: from the repo root, `docker compose -f docker-compose.prod.yml up -d --build`. Caddy obtains TLS certificates automatically once the DNS record points at the VPS. The client connects with scheme `https` on port 443, and the socket uses `wss`.
5. **Check the keys took**: `docker compose -f docker-compose.prod.yml logs nakama | grep "insecure default"` must print nothing. A line there means Nakama fell back to a default key (CI's "Production compose stack" job checks the same).
6. **Verify**: `curl https://play.example.com/` returns Nakama's status. The console is not published; open it through an SSH tunnel (`ssh -N -L 7351:127.0.0.1:7351 user@play.example.com`, then `http://127.0.0.1:7351`).
7. **Update**: `git pull`, `cd server && npm ci && npm run build`, then from the repo root `docker compose -f docker-compose.prod.yml up -d --build nakama`. Matches in progress are terminated on restart; deploy during quiet hours until rolling restarts are set up.

## Home Windows PC

The server can also run on a Windows PC with Docker Desktop, published through Tailscale Funnel: see `docs/home-server.md` (`home/setup.ps1` does the whole setup).

## Fly.io (current deployment)

The server runs on Fly.io at https://big-business-server.fly.dev (free TLS on the fly.dev name; a custom domain can be added later with `fly certs add`). Files: `fly.toml`, `fly/Dockerfile`, `fly/start.sh` (the same Nakama flags as `docker-compose.prod.yml`).

- **Apps**: `big-business-server` (one shared-cpu-1x 512 MB machine in fra, never auto-stopped because matches live in memory) and `big-business-db` (Fly Postgres, attached, which sets `DATABASE_URL`).
- **Secrets**: generated into `.env.fly` (git-ignored; keep a copy in a password manager) and loaded with `fly secrets import -a big-business-server < .env.fly`. The client's `AppInfo.SERVER_KEY` must equal `NAKAMA_SERVER_KEY`.
- **Deploy an update**: `cd server && npm run build && cd .. && fly deploy --ha=false` (keep one machine: a second one would split matches).
- **Console**: `fly proxy 7351 -a big-business-server`, then http://127.0.0.1:7351 with `NAKAMA_CONSOLE_USER` / `NAKAMA_CONSOLE_PASSWORD`.
- **Logs**: `fly logs -a big-business-server`. Check that `insecure default` never appears.
- **Privacy policy**: `site/privacy/index.html` names Fly.io as the host and Frankfurt as the place; moving the server means updating it in the same change. Two of its promises need the operator:
  - Backups are kept for at most 14 days. Fly keeps the database volume's daily snapshots for 5 days by default. Check with `fly volumes list -a big-business-db` and `fly volumes show <volume id> -a big-business-db`; do not raise the retention above 14. Delete `pg_dump` files, and dumps left on the home PC, after 14 days.
  - Feedback is normally deleted within 90 days. `home\feedback.ps1` only reaches the home PC server, so on Fly run this about once a week: `curl -X POST "https://big-business-server.fly.dev/v2/rpc/feedback_done?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"olderThanDays": 83}'`.
- **Server-to-server RPCs** (Remote Config, analytics, moderation) use `https://big-business-server.fly.dev/v2/rpc/...?http_key=$NAKAMA_HTTP_KEY&unwrap` exactly as below.

## Social sign-in

Players start as guests: the first launch authenticates with a device id and nothing else. The lobby's Account row then offers "Link Apple" (iOS) and "Link Google" (Android) so the same account comes back after a reinstall or on a new phone; the next launch signs in with that provider first and falls back to the device id. Server-side:

- **Apple**: set `APPLE_BUNDLE_ID` in `.env` to the app's bundle id (the same value as in the iOS export preset). It is passed as `--social.apple.bundle_id`; Nakama refuses Apple sign-in while it is empty. For local Docker Compose use `social.apple.bundle_id` in `server/local.yml`.
- **Google**: Nakama 3.28 verifies Google id tokens against Google's public certificates and needs no server setting. Record the OAuth *web* client id from the Google Cloud console in `.env` (`GOOGLE_CLIENT_ID`) and put it in the Android sign-in plugin config on the client (`client/scripts/net/social_tokens.gd` says which plugin).

The token acquisition itself (the native Sign in with Apple sheet and the Google account picker) needs the platform plugins and store accounts; `docs/TODO-local.md` section E lists that step.

## Shop, push and analytics

All three run without any account: the shop says it "opens soon", no push is sent, and analytics count in Nakama storage from day one. Each piece switches on with `.env` values (passed to the runtime as `--runtime.env`, read through `ctx.env`):

- **Shop (RevenueCat, decision D34)**: coin stacks and Founder for money, card backs and table felts for coins. `docs/store-setup.md` has every step: products, RevenueCat, keys, webhook and free test purchases. On the server it needs the *secret* API key in `REVENUECAT_API_KEY` and a random `REVENUECAT_WEBHOOK_AUTH`. The client buys through the store plugin and calls `sync_purchases`; the server reads the purchases back from RevenueCat, keeps unlocks in a server-only `purchases` row and pays each coin purchase once (`coin_purchases`). The webhook triggers the same read, so a forged event cannot grant anything; a refund event can only take back coins of a purchase on record.
- **"Your turn" push (FCM)**: in the Firebase project, create a service account with the "Firebase Cloud Messaging API Admin" role and download its JSON key. Copy `project_id`, `client_email` and `private_key` (one line, `\n` escapes kept) into `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL` and `FCM_PRIVATE_KEY`. The server sends a push when a turn starts for a player who is away from the match, in untimed games or steps of 30 seconds or more, at most once per `pushCooldownMinutes` per player and match. The client side (plugin, permission prompt, token) is `client/scripts/net/push_tokens.gd`.
- **Remote Config**: switches in Nakama storage (`server/src/match/remote_config.ts`): `shopEnabled`, `pushEnabled`, `pushCooldownMinutes`, `tutorialAutoRoute` (only builds from before D37 read it), `quickPlayWaitSeconds`, `designerEnabled`, `companiesEnabled`, `plusEnabled`, and the game XP rates `xpGameBase` (20) and `xpPerCoin` (2). Change them without a release:

  ```
  curl -X POST "https://<domain>/v2/rpc/set_remote_config?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"quickPlayWaitSeconds": 15}'
  ```

  Unknown keys are dropped and numbers clamped; the answer is the whole config. Players read it with `get_remote_config` on every sign-in.
- **XP and the cosmetic track (decision D23)**: the server that introduced `trackXp` rewrites each profile on its first save (old track points count 12 XP each) and drops `trackPoints`. That is one-way: a server from before the change would read those profiles as an empty track. Do not roll the server back past it, and ship the server before the client build that reads `trackXp` (an older client against the new server shows zeros in Quests, a newer client against an older server shows no earnings report).
- **Analytics (D1 / D7 and the funnel)**: counted per install day, nothing personal and nothing sent to a third party (decision D4). Read the last two weeks with:

  ```
  curl -X POST "https://<domain>/v2/rpc/analytics_report?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"days": 14}'
  ```

  Each row has `installs`, `d1` and `d7` (active on exactly day 1 / day 7, UTC days) with their rates, and the funnel steps `tutorial`, `firstGame`, `peopleGame` (a game with another person) and `purchase`. A day's D7 is final a week after it. Crashlytics needs the Firebase SDK on a device and is a local task.

## Designer (custom card art)

The Designer unlock (decision D5, `server/src/match/designer.ts`) runs with no extra account: uploads wait in a moderation queue until the operator approves them.

- **Store**: Designer comes with Founder (decisions D32 and D34) and is not sold alone. The server still honours a `designer` entitlement.
- **Automated scan (optional)**: enable the Cloud Vision API in a Google Cloud project, create an API key restricted to it, and put it in `GOOGLE_VISION_API_KEY`. Clean pictures then go live at once, clear adult or violent ones are refused, and uncertain ones wait in the queue. Without the key every new picture waits for a person.
- **Reviewing pictures**: run `tools/review-pictures.sh` on the Mac (it reads the address and key of the Fly server from `.env.fly`). It opens each waiting picture and asks whether to approve it. Until then only the player who uploaded a picture sees it.
- **Moderation queue**: the script uses two server-to-server RPCs, which also work by hand. The queue holds pictures not yet reviewed and reported ones (three reports hide a picture until it is reviewed again). Each item carries the base64 WebP in `data`:

  ```
  curl -X POST "https://<domain>/v2/rpc/moderation_queue?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"limit": 20}'
  curl -X POST "https://<domain>/v2/rpc/moderate_card_art?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"hash": "<hash>", "verdict": "approve"}'
  curl -X POST "https://<domain>/v2/rpc/moderate_card_art?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"hash": "<hash>", "verdict": "reject", "note": "DMCA notice 2026-10-02"}'
  ```

  A refusal deletes the picture, shows the standard card wherever it was used, and gives the uploader a strike (pass `"strike": false` for an honest mistake). Three strikes stop that account's uploads for good (repeat-infringer policy). Apple and Google expect reports handled within a day; check the queue daily once Designer is on sale.
- **Kill switch**: Remote Config `designerEnabled: false` stops uploads and custom decks in rooms without touching anyone's decks.
- **Founder (decision D30, custom companies)**: sold in the shop (`docs/store-setup.md`; Plus includes it). Logo pictures use the same moderation queue as card art. Reported company names wait in their own queue:

  ```
  curl -X POST "https://<domain>/v2/rpc/company_queue?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"limit": 20}'
  curl -X POST "https://<domain>/v2/rpc/moderate_companies?http_key=$NAKAMA_HTTP_KEY&unwrap" -d '{"userId": "<id>", "verdict": "reset"}'
  ```

  `reset` puts the six standard companies back and gives a strike (`"strike": false` for an honest mistake); `keep` just clears the report. Remote Config `companiesEnabled: false` hides custom companies in rooms and stops edits.
- **Plus (decision D12)**: an auto-renewing subscription `bb_plus_monthly` attached in RevenueCat to an entitlement `plus`. It reaches the server through the same sync and webhook (an `EXPIRATION` event triggers a re-read; an expiry date passing ends it even without one). The shop lists it only while Remote Config `plusEnabled` is true, which it is not by default.

Backups: `docker exec <postgres container> pg_dump -U postgres nakama > backup.sql` on a cron job. Nakama's data is small at this stage.

## Security checklist

What the code and compose files already do, and what only the operator can do. Tick every item before the first public build.

Done by the repository (verify, do not repeat):

- Every RPC validates its payload (`server/src/match/input.ts`) and returns short errors; internal failures are logged and reported as `internal error`.
- Storage: `profile` and `purchases` rows are server-owned (clients read their own, write nothing); `designer` (decks), `founder` (custom companies), `standing` (age bracket and strikes) and `stats` are server-owned the same way; `gifts` (friend gifts waiting and sent) and `playing` (the game each player is seated in, for watching) are unreadable by clients; `rooms`, `reports`, `ratelimit`, `analytics`, `analytics_cohort`, `config`, `push`, `card_art`, `art_queue`, `company_queue` and `feedback` are unreadable by clients; before-hooks refuse every client write or delete in all of them. The season leaderboard and the weekly club boards (`club_league`, `club_week`) are authoritative. Clubs are Nakama groups: before-hooks refuse the client's own create, update, join and add-users calls (the club RPCs do them), and every chat channel join is refused, so players cannot write to each other (decision D13). To close a club by hand, delete its group in the console.
- Server-to-server RPCs (`set_remote_config`, `analytics_report`, `revenuecat_webhook`, `moderation_queue`, `moderate_card_art`, `company_queue`, `moderate_companies`, `grant_unlock`, `reset_age`, `feedback_list`, `feedback_done`) refuse any player session; they need the runtime http_key, and the webhook also its Authorization secret. Store entitlements are read from RevenueCat by the server, never taken from the client.
- Private rooms: joining needs the room code, and match labels never carry it, so listing matches does not reveal a way in.
- Per-user rate limits (`server/src/match/ratelimit.ts`): find_player 20/min, invite_friend 10/min, report_player 5/min, create_room 6/min, quick_play 12/min, sync_purchases 12/min, buy_skin 20/min, register_push_token 6/min, set_age_bracket 6/min, set_name 10/min, club_create 10/min, upload_card_art 10/min, get_card_art 30/min, report_card_art 5/min, save_company 20/min, upload_company_logo 10/min, report_companies 5/min, and friend requests 20 players/min through a before-hook. Reports are one row per (day, reporter, reported) with a count and the first 10 reports' details, so the collection cannot be grown by a single account.
- Invite notifications carry the sender's server-side username (32 characters at most), never a client-supplied string.
- The match handler drops oversized or malformed messages before parsing them and never lets a client message throw.
- Production sessions last 2 hours with a 7 day refresh token (the defaults are 60 seconds and 1 hour, which the client does not refresh yet).
- `runtime.js_read_only_globals` stays on; `socket.max_message_size_bytes` stays at Nakama's default (4 KB) in production.

Operator actions:

- [ ] `.env`: every value replaced (`openssl rand -hex 32` for the keys). `NAKAMA_HTTP_KEY` and `REVENUECAT_WEBHOOK_AUTH` are secrets: anyone with the http key can change Remote Config and read the analytics report. `NAKAMA_SERVER_KEY` is embedded in the client and is not a secret, but must not be `defaultkey`; `NAKAMA_SESSION_KEY` and `NAKAMA_REFRESH_KEY` are secrets; rotating them logs every player out.
- [ ] Console: only reachable over the SSH tunnel (the compose file binds it to `127.0.0.1:7351`). Confirm from outside: `curl -m 5 https://console.play.example.com` must fail and port 7351 must be closed on the VPS firewall. Use a long console password; the console has no lockout. The `console.` DNS record from step 1 is only needed if you enable the commented allow-list block in `Caddyfile`.
- [ ] Firewall: only 22, 80 and 443 open. Postgres is not published (verify with `ss -ltn` on the VPS).
- [ ] SSH: key-only login, no root password.
- [ ] Backups: the `pg_dump` cron job runs and a restore was tested once. Reports contain user ids and free-text notes (200 characters, from the reporter): treat backups as personal data.
- [ ] Feedback: someone reads player feedback (`home\feedback.ps1`, or `feedback_list` with the http key) at least weekly (decision D29).
- [ ] Moderation: someone reads the `reports` collection (console, Storage, collection `reports`, user `00000000-0000-0000-0000-000000000000`) at least weekly, and the support address in the Help screen is monitored (store policies for an all-ages app).
- [ ] Friend requests: Nakama refuses requests to users who blocked the sender and the client offers block and report on every player; names go through `set_name` and its word list (decision D17), which is English and a first line only, so name reports (`reason: name`) must still be handled by hand: rename the account in the Nakama console and add `"nameLocked": true` to its metadata, or the player can take the name back. To clear the old name at once, also delete that player's records on the season and club boards in the console; otherwise it stays there until their next game that counts, and at tables until their session renews (two hours at most). The index that keeps names unique in any letter case (`users_username_lower_key`) is made by the game module at start-up, outside Nakama's own migrations: a clash on it from a console rename or a sign-up race shows as a generic database error, not Nakama's "username taken".
- [ ] Club names go through the same rules (decision D36). There is no report button for a club, so watch the club list in the Nakama console (Groups) and rename a bad one there; its row on the `club_league` board keeps the old name until a member's next game that counts, unless you delete it. A founder who is alone in the club can leave and start it again under the old name; ban an account that keeps doing so. Club names are unique in any letter case through `groups_name_lower_key`, made like the index above.
- [ ] Console users: create a personal read-only console account per moderator instead of sharing the admin login (Console, Settings, Users).
- [ ] Optional hardening: `--session.single_match true` prevents one account sitting in two matches, and `--socket.max_request_size_bytes` can stay at its 4 KB default; both are safe with this client.
- [ ] After each Nakama upgrade, re-check this list: config keys move between versions.

Cost reference: see `docs/research/04-tech-stack-multiplayer.md` section 6.
