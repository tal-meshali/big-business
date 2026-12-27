# Store setup: real purchases, free while testing

The shop (decision D34) sells coin stacks and Founder through the App Store's and Google Play's own payment sheets. RevenueCat sits between the stores and our server: it checks every purchase with Apple or Google, and the server pays out only what RevenueCat confirms.

Until the steps below are done the shop shows its stacks as "Soon", and coins earned in games already work.

**Nothing below charges you while testing.** A purchase in a TestFlight build, or by a Google Play license tester, opens the real payment sheet and goes through the real flow, but Apple and Google charge nothing. After such a purchase the shop says "A test purchase: no money was charged."

## What to sell

The same product ids in both stores. An id can never be used again once deleted, so copy them exactly.

| Product id | Type | What the player gets | Suggested price |
|---|---|---|---|
| `bb_coins_pocket` | Consumable | 500 coins | $0.99 |
| `bb_coins_stack` | Consumable | 1,500 coins | $2.49 |
| `bb_coins_briefcase` | Consumable | 4,000 coins | $5.99 |
| `bb_coins_vault` | Consumable | 12,000 coins | $14.99 |
| `bb_founder` | Non-consumable | Founder, with Designer and every card back and table sold in the shop | $4.99 |

The app shows whatever price the store has, in the player's currency, so a price can change without a new build. The coin amounts are in `server/src/match/coin_packs.ts`.

## 1. RevenueCat (free, about 10 minutes)

1. Make an account at [app.revenuecat.com](https://app.revenuecat.com) and a project "Big Business".
2. **Project settings > API keys**: make a *secret* key (`sk_...`). It goes to the server only, in step 4.
3. After the Apple and Google steps below, add the two apps and import the five products. On Google, set each coin product's type to **Consumable** and Founder's to **Non-consumable**: RevenueCat uses it to decide whether a product can be bought again.
4. **Product catalog > Entitlements**: make one entitlement, `founder`, and attach `bb_founder` from both stores. The coin stacks need none.
5. **Integrations > Webhooks**: URL `https://big-business-server.fly.dev/v2/rpc/revenuecat_webhook?http_key=<NAKAMA_HTTP_KEY>&unwrap`, Authorization header = your `REVENUECAT_WEBHOOK_AUTH`. It brings refunds (and refunds a store undoes), and purchases approved later by a parent.
6. **Restore behavior**: keep "Transfer to new App User ID", so Founder follows the player to a new phone. Coins already paid out are never paid twice. It also means that on a phone two people share, Restore purchases moves Founder to whoever pressed it last; the other gets it back by pressing it on their own account.

## 2. Apple

1. [App Store Connect > Business](https://appstoreconnect.apple.com/business): accept the **Paid Apps Agreement** and fill in bank and tax details. Until it says Active, prices do not load, not even in TestFlight.
2. Your app > **In-App Purchases**: create the five products above with a name, a price and a review screenshot of the shop. "Ready to Submit" is enough for TestFlight; the first ones go to review together with the first App Store version.
3. Users and Access > Integrations > **In-App Purchase**: make a key and upload it to the RevenueCat app settings (Apple). RevenueCat then shows the public key `appl_...`: put it in `REVENUECAT_APPLE_KEY` in `client/scripts/game/app_info.gd`.
4. On the Mac: `tools/ios-store.sh` once, then the usual `tools/ios-release.sh` and upload (`docs/testflight.md`).

**Test it free:** install the build from TestFlight and buy. The sheet names your own Apple account and the real price, and nothing is charged. This works for every TestFlight tester.

A build run straight from Xcode uses a Sandbox Apple Account instead (Users and Access > Sandbox; sign in to it on the phone under Settings > Developer).

## 3. Google Play

1. A [Play Console](https://play.google.com/console) account ($25 once) with a payments profile, and an app with the id `com.talmeshali.bigbusiness`.
2. Make the upload key, once, and keep it and its password somewhere safe outside the repo:

   ```
   keytool -genkeypair -v -keystore ~/keys/bigbusiness-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
   ```

3. On the Mac: `tools/android-store.sh` once, then

   ```
   export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=~/keys/bigbusiness-upload.jks
   export GODOT_ANDROID_KEYSTORE_RELEASE_USER=upload
   export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=...
   tools/android-release.sh
   ```

   and upload `build/android/big-business.aab` to **Testing > Internal testing**. Products can only be created after a build with billing is uploaded.
4. **Monetize > One-time products**: create the five products and activate them.
5. Connect Play to RevenueCat with a service account ([RevenueCat's steps](https://www.revenuecat.com/docs/service-credentials/creating-play-service-credentials)); Google can take a day or two to let it in. Put the public key `goog_...` in `REVENUECAT_GOOGLE_KEY` in `app_info.gd` and build again.

**Test it free:** Play Console > Settings > **License testing**, add the testers' Google accounts, and have them install from the internal testing link. Their payment sheet offers "Test card, always approves". An account that is not on that list pays real money, even in internal testing.

## 4. The server

Put `REVENUECAT_API_KEY` (the `sk_...` key) and a long random `REVENUECAT_WEBHOOK_AUTH` in `.env.fly`, and deploy (`docs/deploy.md`). The server must be updated **before** a phone build with this shop goes out.

Test purchases give coins on the real server, on purpose: that is how the whole path is tested. They are marked `sandbox: true` in the `coin_purchases` rows, visible in the Nakama console.

## Without any store account

RevenueCat's **Test Store** sells pretend products in a debug build, which is enough to click through the shop on a phone before the accounts above exist. Create the products in RevenueCat's Test Store, attach `founder`, and put its `test_...` key in `REVENUECAT_TEST_KEY`. Our server ignores those purchases, because anyone who has the key could make them: start a test server with `REVENUECAT_ALLOW_TEST_STORE=true` to have them pay out (`server/local.yml` does). Release and TestFlight builds do not use the key, and the release scripts refuse to build while it is filled in.

## Checklist on a phone

- [ ] The shop shows four stacks and Founder with prices in your currency.
- [ ] Buy a stack: the coins count up, and the shop says it was a test purchase.
- [ ] Buy the same stack again: it pays again.
- [ ] Close the payment sheet: "Nothing was bought", and nothing changes.
- [ ] Turn on airplane mode right after paying: the coins arrive once the phone is back online.
- [ ] Android: pay with a card that asks for approval in the bank's app, go there and come back: the payment finishes.
- [ ] Buy Founder, delete the app, install it again, tap Restore purchases on the shop's Founder page: Founder is back.
- [ ] Refund a stack (RevenueCat > the customer > the purchase > Refund, or Play Console > Order management): the coins leave.

## How it works

`client/scripts/net/purchases.gd` talks to our own small plugin, BBStore (`ios/store`, `android/store`), which wraps RevenueCat's SDK. After a payment the app calls `sync_purchases`; the server asks RevenueCat what this player bought, and pays each coin purchase once: its RevenueCat id becomes a row in `coin_purchases` in the same database step that raises the balance. The app, a retry and the webhook can all ask at the same moment and the coins still arrive once. When a payment is waiting for approval, or the answer got lost, the app keeps asking for a few minutes and again whenever it comes back to the front. A refund takes the coins back; if they were spent the balance goes below zero and earned coins fill it first. RevenueCat tells us of a refund five times in about 80 minutes; if our server was down for all of that, send the event again from the customer's page in RevenueCat.

When you delete an account by hand, its purchase rows stay under the system user in `coin_purchases` (find them by `userId`): keep them for as long as a refund can still come, then delete them, and delete the customer in RevenueCat.

Tests that need no store: `client/tests/shop_flow.gd` (the shop with a stand-in plugin) and `tools/store-e2e.sh` (a real server with a stand-in RevenueCat).
