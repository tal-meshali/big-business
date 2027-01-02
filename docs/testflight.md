# Getting the iOS build onto TestFlight

From a Godot export to testers' phones. The Godot side is `client/export_presets.cfg` (preset "iOS") and `tools/ios-release.sh`; the rest happens in Xcode, the Apple Developer portal and App Store Connect. Apple renames menus from time to time; where this guide is unsure of a current name it says so.

## 1. Prerequisites

1. **Apple Developer Program**: a paid membership (99 USD a year), enrolled by you at developer.apple.com with your own Apple ID. The free personal team that runs debug builds on your iPhone cannot upload to App Store Connect. After enrolling, check the Team ID on the Membership page; it must match `application/app_store_team_id` in the iOS preset (`K6X8PQ2VZN` today).
2. **Final bundle id**: `com.talmeshali.bigbusiness` is a placeholder. Pick the permanent one now; it cannot change after the first upload. Set it in both presets (`application/bundle_identifier` for iOS, `package/unique_name` for Android) and in the server's `APPLE_BUNDLE_ID` (`docs/deploy.md`, Social sign-in).
3. **Deployed server**: done. The server runs on Fly.io (`docs/deploy.md`) at `https://big-business-server.fly.dev`, and `SERVER_ADDRESS` / `SERVER_KEY` in `client/scripts/game/app_info.gd` already point at it, so testers connect there without typing anything. Deploy the server to Fly (`docs/deploy.md`, "Deploy an update") before each build so it matches the client (Beta App Review plays the game too). The home PC server (`docs/home-server.md`) is the fallback.
4. **Privacy policy page**: written in `site/privacy/index.html` and published by GitHub Pages at `https://tal-meshali.github.io/big-business/privacy/` (already in `PRIVACY_URL`). The page goes live only from the default branch (`claude/startups-mobile-card-game-c51fs4`), so the pull request that added it must be merged first. Then turn Pages on once: on GitHub, the repository's Settings, Pages, Build and deployment, Source: **GitHub Actions**. Then open Actions, "Public pages", Run workflow (it also runs by itself whenever `site/` changes on the default branch). If the run triggered by the merge failed because Pages was not on yet, that is expected: run it again after turning Pages on. The page should load at that address within a minute or two. The site's home page (`site/index.html`, `https://tal-meshali.github.io/big-business/`) works as the support URL App Store Connect asks for, and its "Delete your account" section (`#delete`) is the web deletion page Google Play asks for.
5. **Support email**: done. `meshalital@gmail.com` is in `SUPPORT_EMAIL` (`client/scripts/game/app_info.gd`, the Help screen's "Email support" button), the privacy policy's Contact section and the support page. If it changes, update all three. Use it as the feedback email in App Store Connect for external testing.
6. **Xcode 27 or later** (from the Mac App Store; it needs macOS 26.6 or later). From April 2027 App Store Connect only takes apps built with the iOS 27 SDK, which comes with Xcode 27, and that target iOS 15 or later. Until then Xcode 26 still uploads, with a warning. The project meets both upload rules: the iOS preset targets iOS 15 (`application/min_ios_version`), and Godot 4.6.3 already uses the UIScene life cycle that iOS 27 needs to launch an app built with its SDK. Apps built with that SDK can also be resized by the system even though this one is portrait and full screen, so look at the lobby and table on an iPhone Duo before the App Store release. In Xcode, Settings, Accounts, add the Apple ID that holds the paid membership.

## 2. App ID and app record

1. **App ID** (developer.apple.com, Certificates, Identifiers & Profiles, Identifiers, "+"): type App IDs, then App. Description "Big Business", Bundle ID "Explicit" with the final bundle id. Tick Sign in with Apple only when the native Apple sign-in plugin is added (`docs/TODO-local.md` E); capabilities can be added later. Xcode's automatic signing can also create the App ID on first archive, but registering it yourself makes the next step simpler.
2. **App record** (appstoreconnect.apple.com, Apps, "+", New App):
   - Platforms: iOS.
   - Name: "Big Business" (must be unique on the store; if it is taken, add a word, for example "Big Business: Startups". The name under the home-screen icon stays as set in Godot).
   - Primary language: English (U.S.), or the language the store page is written in.
   - Bundle ID: pick the App ID from step 1 in the dropdown.
   - SKU: any private string you will recognise, for example `bigbusiness-ios`.
   - User access: Full Access.
3. Nothing else on the app record is needed for internal TestFlight testing.

## 3. Version and build numbers

In `client/export_presets.cfg`, preset "iOS" (`[preset.1.options]`):

1. `application/short_version` is the version players see (`CFBundleShortVersionString`, today `0.1.0`). Keep it equal to `config/version` in `client/project.godot`, which the app shows as its version.
2. `application/version` is the build number (`CFBundleVersion`, today `1`).
3. **Every upload needs a new build number** for the same version: App Store Connect refuses a duplicate. `tools/ios-release.sh` adds 1 to `application/version` on every run (`--no-bump` keeps it, for re-exporting the same build; a failed run can skip a number, which is fine); commit the change after the upload so the next one starts from it. When `short_version` goes up, the build number may restart, but always increasing is simplest.
4. **iPhone only**: `application/targeted_device_family=0` (iPhone). The layout is drawn for tall phones, and an app that lists iPad needs iPad screenshots and is reviewed on an iPad; iPad support can be added in a later version but never removed once a version ships with it. iPads can still run the iPhone app in its phone-sized window, and Apple may review it that way, so open it on an iPad once before external review. Godot requires an A12 chip or newer (`iphone-ipad-minimum-performance-a12`), so iPhone XS / XR and later can install it; iPhone X and older cannot.

## 4. Export, archive and upload

1. **Export a release project.** On the default branch (`git checkout claude/startups-mobile-card-game-c51fs4 && git pull`), run:

   ```
   tools/ios-release.sh
   ```

   Before the first export (and after `ios/photo_picker/src` changes), run `tools/ios-photo-picker.sh` once: it builds the Photos picker that Founder and Designer open for pictures (`ios/photo_picker/README.md`). Without it iOS shows Godot's own file browser instead. Run `tools/ios-store.sh` once too: it builds the store plugin, without which the shop cannot sell (`docs/store-setup.md`).

   It bumps the build number (section 3), exports the "iOS" preset with `--export-release` into a fresh `build/ios-release/` (`tools/ios-export.sh` stays for debug runs on your phone and the simulator: it uses the debug engine and the x86_64 simulator edit), and stops with a list if something App Store Connect would reject is wrong: an iOS target below 15, a Photos picker plugin that is out of date, an empty privacy usage description, an encryption key that is missing or not false, an empty team id, a version that differs from `config/version`, an empty server address or privacy URL. With `export_project_only=true` Godot writes the Xcode project, not an `.ipa`. Set `GODOT=/path/to/Godot` if Godot is not at `~/Applications/Godot.app`.
2. **Open** `build/ios-release/BigBusiness.xcodeproj` in Xcode.
3. **Signing**: select the BigBusiness project, target BigBusiness, Signing & Capabilities. Tick "Automatically manage signing", Team: your paid team (not "(Personal Team)"). Check the Bundle Identifier is the final one. Xcode creates the distribution certificate and provisioning profile itself.
4. **Destination**: in the toolbar's run destination menu choose "Any iOS Device (arm64)". Archive is greyed out while a simulator is selected.
5. **Archive**: Product, Archive. The Organizer opens with the new archive when it finishes. To check it before uploading, right-click it, Show in Finder, and run `tools/ios-check-archive.sh <path to the .xcarchive>`: it reports a low iOS target, an old SDK and missing debug symbols, which App Store Connect otherwise reports only after the upload.
6. **Upload**: in the Organizer select the archive, Distribute App, choose App Store Connect (in recent Xcode versions the option may be labelled "App Store Connect" or "TestFlight & App Store"; pick the one that uploads), then Upload. Keep the defaults (upload symbols, automatic signing) and confirm.
7. Re-exporting from Godot overwrites the Xcode project, so redo step 3 after every export unless the team is already right (the preset's team id carries over).
8. **Commit the build number**: `git commit -m "iOS build N" client/export_presets.cfg`, then push (or let a Claude session do it), so the next export does not reuse it.

## 5. Export compliance

Apple asks whether the app uses encryption. Big Business only uses HTTPS and WSS through the system's TLS, which is exempt, so the answer is "no non-exempt encryption".

1. **Godot 4.6.3 already writes the key.** The exported `build/ios-release/BigBusiness/BigBusiness-Info.plist` contains `ITSAppUsesNonExemptEncryption` set to `false`, so App Store Connect should not show the question. `tools/ios-release.sh` checks it after each export.
2. Do **not** add the key again through `application/additional_plist_content`: the plist would then hold it twice. Only if a future Godot version stops writing it, append it to the existing value:

   ```
   application/additional_plist_content="<key>NSLocalNetworkUsageDescription</key><string>Connect to a Big Business server on your local network.</string><key>ITSAppUsesNonExemptEncryption</key><false/>"
   ```

3. If a build still shows "Missing Compliance" in TestFlight, open the build and answer the encryption question by hand (none / exempt standard encryption). It applies to that build only.

## 6. App privacy answers

Apple asks two things about data, and the answers must match `site/privacy/index.html`.

1. **Privacy manifest** (in the build): the iOS preset's `privacy/collected_data/*` options make Godot write `PrivacyInfo.xcprivacy` with the data the game collects, none of it used for tracking. Change them when the game starts collecting something new (sign-in, push) and update the policy at the same time.
2. **App Privacy in App Store Connect** (your app, App Privacy; needed before the App Store, and for external TestFlight it does no harm to fill it now). Answer "Yes, we collect data", none of it used for tracking, all of it linked to the player's account:

   | Category, type | Why (Apple's purpose) | Where it comes from |
   |---|---|---|
   | Contact Info, Name | App Functionality | the player name, and the optional name in feedback |
   | Contact Info, Email Address | App Functionality | optional, only in feedback, 13 and older |
   | User Content, Photos or Videos | App Functionality | Designer card art and Founder logos |
   | User Content, Gameplay Content | App Functionality | progress, game results, stats |
   | User Content, Customer Support | App Functionality | feedback messages |
   | User Content, Other User Content | App Functionality | Club names, Founder company names, report reasons |
   | Purchases, Purchase History | App Functionality | coin stacks and Founder, read from RevenueCat |
   | Identifiers, User ID | App Functionality | the game account id |
   | Identifiers, Device ID | App Functionality | the guest login (identifier for vendor) |
   | Usage Data, Product Interaction | Analytics | first-30-day active days and first-session steps, on our own server |
   | Diagnostics, Other Diagnostic Data | App Functionality | optional device details in feedback |
   | Other Data, Other Data Types | App Functionality | age range and country code, for the upload age rules |

   Not collected today: location, contacts, browsing, payment details (Apple keeps those), crash data, advertising data. Age rating: answer the questionnaire with no objectionable content; the app has no chat and no web browsing, but does have user-generated pictures and names: pictures are reviewed, names pass a word filter, and pictures, player names and company names can be reported (a club name only through Send feedback).
3. **Account deletion**: Apple's guideline 5.1.1(v) asks apps that create accounts to let players delete them inside the app. The guest account is created automatically, so this applies before the App Store release (internal TestFlight does not check it, and Beta App Review usually does not). Until there is an in-app button, the policy and the support page tell players to ask through feedback. To delete by hand: in the Nakama console find the account and delete it (this removes its own storage, friends and leaderboard records), then run `home\feedback.ps1 -Player <user id>` for its feedback; rows the server keeps under the system user (reports, whose key contains the reporter and reported user ids, and the card art and company queues) can be found by the user id and removed in the console's Storage view. An in-app "Delete my account" button backed by a server RPC that does all of this is the proper fix before the App Store.

## 7. TestFlight

1. **Processing**: after the upload, the build appears in App Store Connect, your app, TestFlight, usually within 5 to 30 minutes (sometimes longer). Apple emails you when it is ready, or when it is rejected with an ITMS error.
2. **Internal testers** (no review): people on your App Store Connect team, up to 100. Add them in Users and Access first (any role works; they accept an email invitation), then in TestFlight create an internal group, add them, and add the build to the group. "Automatic distribution" sends every new build to the group.
3. **External testers** (anyone with an email address or a public link, up to 10,000): create an external group and add the build. The first build of each version goes through Beta App Review (often a day or less). Before submitting, fill Test Information: beta app description, feedback email (use `SUPPORT_EMAIL`), contact details, privacy policy URL, and sign-in information. Big Business signs in as a guest, so say no sign-in is required. Reviewers need the deployed server running.
4. **Installing**: testers install the TestFlight app from the App Store, then open the invitation email (or the public link) on the iPhone and tap Accept or Install. Updates arrive in the TestFlight app. Builds expire 90 days after upload.
5. Testers send screenshots and comments from the TestFlight app; they appear under TestFlight, Feedback in App Store Connect.

## 8. Common failures

- **Missing or invalid 1024 icon**: the App Store icon must be 1024x1024 PNG with no alpha channel. `client/icons/icon_1024.png` is 1024 px and has no alpha today (`sips -g hasAlpha client/icons/icon_1024.png` prints `no`). If a new icon has alpha, flatten it: `sips -s format jpeg icon.png --out /tmp/i.jpg && sips -s format png /tmp/i.jpg --out icon_1024.png`. The preset's `icons/icon_1024x1024` must point at it.
- **Missing Compliance** on a build: see section 5; answer it in the build's page or check the plist key.
- **Invalid bundle id / no matching app record** at upload: the bundle id in Xcode must match the App ID and the app record exactly (case included). Fix `application/bundle_identifier`, re-export, re-archive.
- **Signing or provisioning errors** ("No profiles for ... were found", "requires a development team"): in Signing & Capabilities pick the paid team, keep automatic signing on, and make sure Xcode, Settings, Accounts shows the membership. A profile left over from the personal team can be cleared with "Download Manual Profiles" or by removing and re-adding the account. "Communication with Apple failed" usually means the App ID is not registered under the paid team (section 2, step 1).
- **Duplicate build number** ("bundle version must be higher"): bump `application/version` (section 3) and export again.
- **ITMS-90683 missing purpose string**: Godot always writes `NSCameraUsageDescription` and `NSMicrophoneUsageDescription`, empty unless set, and Apple can reject empty ones. The iOS preset now fills both ("Big Business does not use the camera/microphone.") and `privacy/photolibrary_usage_description` for Designer; `tools/ios-release.sh` stops if any is empty. If a later feature uses the camera or microphone, replace the sentence with what it does.
- **"The archive did not include a dSYM for the libbb_photo_picker.framework"**, or `tools/ios-release.sh` says the plugin is out of date: run `tools/ios-photo-picker.sh` again, then export and archive again.
- **iPhone Duo screenshots**: from April 2027 App Store Connect asks for them for any app built with the iOS 27.1 SDK or later. This is for the App Store page.
- **Archive greyed out**: a simulator is selected; choose "Any iOS Device (arm64)".
- **Testers cannot connect**: the build still points at the local default. Check `SERVER_ADDRESS` and `SERVER_KEY` in `app_info.gd` before exporting, and that `curl https://<domain>/` answers.
