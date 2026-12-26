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
## The plugin's error when the store holds another player than the one named.
const NO_PLAYER := "wrong player"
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
	## Another payment sheet or restore is still open.
	BUSY,
}

## Stand-in for the plugin in tests: an object with its methods and signals.
static var plugin_override: Object = null
## Product ids of payments made here whose goods the server has not named
## yet: paid, waiting for approval, or failed without saying whether money
## moved. While there are any, Net asks the server again.
static var awaited: Array[String] = []
## The player the store has confirmed, and the one it should have.
static var _user := ""
static var _wanted := ""
static var _signing := false
static var _busy := false


## True when this build can sell: on a phone, with the plugin and its key.
static func available() -> bool:
	return plugin_override != null or (Engine.has_singleton(PLUGIN) and not _key().is_empty())


static func _plugin() -> Object:
	return plugin_override if plugin_override != null else Engine.get_singleton(PLUGIN)


## The public app key of this phone's store. WHY debug builds may use the
## Test Store key: it sells pretend products with no store account at all.
## Release builds must not carry it (the release scripts check), and a
## server counts its purchases only when told to.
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
	if app_user_id.is_empty() or not available():
		return
	_wanted = app_user_id
	_player_known()


## True once the store knows the signed-in player. WHY everything below
## waits for it: right after an account switch the store may still hold the
## last player, and a purchase then would go to them.
static func _player_known() -> bool:
	if _wanted.is_empty() or not available():
		return false
	var tree := Engine.get_main_loop() as SceneTree
	while _signing:
		await tree.process_frame
	_signing = true
	while _user != _wanted:
		var player := _wanted
		var plugin := _plugin()
		# WHY forgotten first: a sign-in that answers after we gave up on it
		# still happens, so until one succeeds the store holds nobody we know.
		_user = ""
		var data := await _ask(plugin, "started", player, func() -> void: plugin.call("start", _key(), player), ANSWER_SECONDS)
		if data.get("ok", false):
			_user = player
		elif player == _wanted:
			push_warning("the store did not take the player: %s" % data.get("error", "no answer"))
			break
	_signing = false
	return _user == _wanted


## Localised prices by product id, e.g. {"bb_coins_stack": "$2.99"}. A
## product the store does not know (or {} on failure) has no price, and must
## not be offered.
static func prices(product_ids: PackedStringArray) -> Dictionary:
	if not await _player_known():
		return {}
	var plugin := _plugin()
	var ids := ",".join(product_ids)
	var data := await _ask(plugin, "prices", ids, func() -> void: plugin.call("load_prices", ids), ANSWER_SECONDS)
	var found = data.get("prices", {})
	return found if found is Dictionary else {}


## Opens the store's payment sheet for one product. Panels call Net.buy,
## which also keeps asking the server for what was paid.
static func purchase(product_id: String) -> Result:
	if _busy:
		return Result.BUSY
	_busy = true
	var data := await _ask_as_player("bought", product_id, func(who: String) -> void: _plugin().call("buy", product_id, who), SHEET_SECONDS)
	# No answer at all may also be a payment; a store without the player is not.
	if data.get("result", "") != "cancelled" and data.get("error", "") != NO_PLAYER:
		awaited.append(product_id)
	_busy = false
	match String(data.get("result", "failed")):
		"bought":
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
	if _busy:
		return false
	_busy = true
	var data := await _ask_as_player("restored", "", func(who: String) -> void: _plugin().call("restore", who), ANSWER_SECONDS * 3.0)
	_busy = false
	return data.get("ok", false)


## _ask for what belongs to a player: `start` gets their id, and the plugin
## refuses with NO_PLAYER when the store holds someone else by then (an
## earlier sign-in that answered late). That gets one new sign-in.
static func _ask_as_player(answer: String, about: String, start: Callable, seconds: float) -> Dictionary:
	for attempt in 2:
		if not await _player_known():
			break
		var data := await _ask(_plugin(), answer, about, start.bind(_user), seconds)
		if data.get("error", "") != NO_PLAYER:
			return data
		_user = ""
	return {"error": NO_PLAYER}


## Runs `start` and returns what the plugin's signal `answer` brings (a
## JSON object, which crosses both plugin bridges unharmed), or {} when
## nothing came in `seconds`. The plugin repeats what it was asked about in
## "for", so a late answer to an earlier question is not taken for this one.
## WHY a limit: the plugin stays silent when the phone puts the app away at
## the wrong moment, and the shop would wait for ever.
static func _ask(plugin: Object, answer: String, about: String, start: Callable, seconds: float) -> Dictionary:
	var got := [{}]
	var on_answer := func(json: String) -> void:
		var data = JSON.parse_string(json)
		if data is Dictionary and String(data.get("for", "")) == about:
			got[0] = data
	plugin.connect(answer, on_answer)
	start.call()
	var tree := Engine.get_main_loop() as SceneTree
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while got[0].is_empty() and Time.get_ticks_msec() < until:
		await tree.process_frame
	plugin.disconnect(answer, on_answer)
	return got[0]
