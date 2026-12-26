class_name Purchases
## Real-money purchases through the App Store and Google Play. The store's
## own payment sheet takes the payment; our BBStore plugin opens it through
## RevenueCat's SDK, which reports the purchase to RevenueCat.
## Bottom layer: no references to Net or ui. The server never trusts the
## device: after a purchase or a restore, `Net.sync_purchases()` asks the
## server to read what was bought from RevenueCat itself.
##
## The plugin is ios/store and android/store, the same methods and signals in
## both, built by tools/ios-store.sh and tools/android-store.sh
## (docs/store-setup.md); a build without it, or without the public key of
## its store in app_info.gd, has no store and the shop says so.

const PLUGIN := "BBStore"
## Longest wait for product prices, and for the store to answer anything
## that shows no sheet.
const ANSWER_SECONDS := 20.0
## Longest wait for a payment sheet: a player may stop to fetch a card. A
## purchase finished later still arrives with the next sync.
const SHEET_SECONDS := 600.0

## How a purchase ended.
enum Result {
	BOUGHT,
	## The player closed the sheet.
	CANCELLED,
	## Waiting for someone or something: a parent's approval, a cash payment.
	PENDING,
	FAILED,
}

## Stand-in for the plugin in tests: an object with its methods and signals.
static var plugin_override: Object = null
## Bought on this device and not yet confirmed by the server, so the shop
## and the next connection know to ask again.
static var unconfirmed := false
static var _user := ""
static var _busy := false


## True when this build can sell: on a phone, with the plugin and its key.
static func available() -> bool:
	return plugin_override != null or (Engine.has_singleton(PLUGIN) and not _key().is_empty())


static func _plugin() -> Object:
	return plugin_override if plugin_override != null else Engine.get_singleton(PLUGIN)


## The public app key of this phone's store. WHY debug builds may use the
## Test Store key: it sells pretend products with no store account at all,
## and RevenueCat stops any release build that carries it.
static func _key() -> String:
	if OS.is_debug_build() and not AppInfo.REVENUECAT_TEST_KEY.is_empty():
		return AppInfo.REVENUECAT_TEST_KEY
	match OS.get_name():
		"iOS":
			return AppInfo.REVENUECAT_APPLE_KEY
		"Android":
			return AppInfo.REVENUECAT_GOOGLE_KEY
	return ""


## Ties purchases to this player: the server looks them up by the Nakama
## user id. Call after every sign-in.
static func configure(app_user_id: String) -> void:
	if app_user_id.is_empty() or app_user_id == _user or not available():
		return
	if _user.is_empty():
		_plugin().call("start", _key(), app_user_id)
	else:
		_plugin().call("switch_user", app_user_id)
	_user = app_user_id


## Localised prices by product id, e.g. {"bb_coins_stack": "$2.99"}. A
## product the store does not know (or {} on failure) has no price, and must
## not be offered.
static func prices(product_ids: PackedStringArray) -> Dictionary:
	if not available() or _user.is_empty():
		return {}
	var plugin := _plugin()
	return await _ask(plugin, "prices", func() -> void: plugin.call("load_prices", ",".join(product_ids)), ANSWER_SECONDS)


## Opens the store's payment sheet for one product.
static func purchase(product_id: String) -> Result:
	if not available() or _user.is_empty() or _busy:
		return Result.FAILED
	_busy = true
	var plugin := _plugin()
	var data := await _ask(plugin, "bought", func() -> void: plugin.call("buy", product_id), SHEET_SECONDS)
	_busy = false
	match String(data.get("result", "failed")):
		"bought":
			unconfirmed = true
			return Result.BOUGHT
		"cancelled":
			return Result.CANCELLED
		"pending":
			return Result.PENDING
	push_warning("purchase of %s failed: %s" % [product_id, data.get("error", "no answer")])
	return Result.FAILED


## Restore Purchases (required by both stores): asks the store to resend
## past purchases to RevenueCat. True when it finished.
static func restore() -> bool:
	if not available() or _user.is_empty():
		return false
	var plugin := _plugin()
	var data := await _ask(plugin, "restored", func() -> void: plugin.call("restore"), ANSWER_SECONDS * 3.0)
	return data.get("ok", false)


## Runs `start` and returns what the plugin's signal `answer` brings (a
## JSON object, which crosses both plugin bridges unharmed), or {}
## when nothing came in `seconds`. WHY a limit: the plugin stays silent when
## the phone puts the app away at the wrong moment, and the shop would wait
## for ever.
static func _ask(plugin: Object, answer: String, start: Callable, seconds: float) -> Dictionary:
	var got := [null]
	var on_answer := func(json: String) -> void: got[0] = json
	plugin.connect(answer, on_answer, CONNECT_ONE_SHOT)
	start.call()
	var tree := Engine.get_main_loop() as SceneTree
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while got[0] == null and Time.get_ticks_msec() < until:
		await tree.process_frame
	if plugin.is_connected(answer, on_answer):
		plugin.disconnect(answer, on_answer)
	var data = JSON.parse_string(got[0]) if got[0] != null else null
	return data if data is Dictionary else {}
