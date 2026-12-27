class_name AppInfo
## Contact details the stores require every app to publish (Apple
## guideline 1.2, Google Play's user-generated content and families
## policies). The Help screen shows them; fill both before any public build.

## Address players can write to about problems or other players.
const SUPPORT_EMAIL := "meshalital@gmail.com"
## Public page with the privacy policy: site/privacy/index.html, published
## by .github/workflows/pages.yml (docs/testflight.md, section 1).
const PRIVACY_URL := "https://tal-meshali.github.io/big-business/privacy/"

## The deployed server (docs/deploy.md: Fly.io, Frankfurt), for builds
## handed to players:
## the address the lobby starts with until the player types another one,
## and its NAKAMA_SERVER_KEY from .env (embedded in the app, not a secret).
## Empty keeps the local default, 127.0.0.1 with "defaultkey". Editor runs and
## tests always start on the local server.
const SERVER_ADDRESS := "https://big-business-server.fly.dev"
const SERVER_KEY := "35bd519ec107d4960bf69ce4042b98e83d5d125cd146ce9dbacc29638de1cfed"


## RevenueCat's public app keys (docs/store-setup.md): "appl_...", "goog_..."
## and the Test Store's "test_...". Public by design: they can only start a
## purchase. The secret key (sk_...) belongs to the server and never here.
## Empty means the shop shows but cannot sell on that platform.
const REVENUECAT_APPLE_KEY := ""
const REVENUECAT_GOOGLE_KEY := ""
## Debug builds only: pretend purchases without any store account.
const REVENUECAT_TEST_KEY := ""


static func version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "dev"))


static func has_contact() -> bool:
	return not SUPPORT_EMAIL.is_empty() and not PRIVACY_URL.is_empty()
