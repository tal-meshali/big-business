extends SceneTree
## The shop from tap to coins, with a stand-in for the store plugin
## (fake_store.gd) and no server, whose answers are fed in by hand (with a
## real server: server/e2e/store.mjs). Run from the repo root:
##   godot --headless --path client --fixed-fps 60 --script res://tests/shop_flow.gd

const FakeStore := preload("res://tests/fake_store.gd")
const ScreenshotShop := preload("res://tests/screenshot_shop.gd")
var _failures := 0
var _shop
var _net: Node
var _store: Node


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		_failures += 1


func _run() -> void:
	SheetMotion.instant = true
	await process_frame
	_net = root.get_node("Net")
	_check(not Purchases.available(), "no store on a desktop")

	# Without a store: nothing for sale, and the shop says why.
	_shop = load("res://scripts/ui/shop_panel.gd").new()
	root.add_child(_shop)
	await process_frame
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_check(_shop.packs.size() == 4 and _shop.packs.all(func(t): return t.disabled), "stacks cannot be bought without a store")
	_check(_shop._status.text == _shop.NO_STORE, "the shop says where buying works: '%s'" % _shop._status.text)

	# Not signed in to the store yet: every purchase is refused, none hangs.
	_store = FakeStore.new()
	root.add_child(_store)
	Purchases.plugin_override = _store
	_check(await Purchases.purchase("bb_founder") == Purchases.Result.FAILED, "no purchase before the player is known")
	Purchases.configure("user-1")
	_check(_store.user == "user-1", "the store learns the player's id")
	Purchases.configure("user-2")
	_check(_store.user == "user-2", "another account logs in to the store")

	# Prices: a product the store does not know cannot be bought.
	_store.missing = ["bb_coins_vault"]
	_net.set_coins(340)
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_shop.apply_prices(await Purchases.prices(PackedStringArray(["bb_coins_pocket", "bb_coins_stack", "bb_coins_briefcase", "bb_coins_vault", "bb_founder"])))
	_check(_shop.packs[1].price == "$2.99" and not _shop.packs[1].disabled, "a known stack shows the store's price")
	_check(_shop.packs[3].disabled and _shop.packs[3].note == "Not available", "an unknown stack is not for sale")
	_check(_shop._founder_buy.text.contains("$4.99") and not _shop._founder_buy.disabled, "Founder shows the store's price")

	# Every way a payment ends. The server is offline here, so a paid stack
	# says it is on its way and stays marked for the next connection.
	for ending in [["cancelled", "Nothing was bought."], ["pending", "Waiting for approval"], ["failed", "couldn't finish"]]:
		_store.next = ending[0]
		await _shop._on_buy_pack(_shop.packs[1])
		_check(String(_shop._status.text).contains(ending[1]), "%s says '%s', got '%s'" % [ending[0], ending[1], _shop._status.text])
		_check(not Purchases.unconfirmed and not _shop._busy and not _shop.packs[1].waiting, "%s leaves the shop ready" % ending[0])
	_store.next = "bought"
	_store.asked.clear()
	_shop._on_buy_pack(_shop.packs[1])
	_check(_shop.packs[0].disabled and _shop._founder_buy.disabled, "nothing else can be bought while the sheet is open")
	_shop._on_buy_pack(_shop.packs[0])
	_shop._on_buy_founder()
	await _until(func(): return not _shop._busy)
	_check(_store.asked == ["bb_coins_stack"], "one tap, one payment sheet: %s" % [_store.asked])
	_check(_shop._status.text == StoreWords.PAID_OFFLINE, "paid with the server away: '%s'" % _shop._status.text)
	_check(Purchases.unconfirmed, "the next connection asks the server again")
	Purchases.unconfirmed = false

	# The server's answer: coins counted, thanked for, and named as a test.
	_check(_shop._thank({"credited": [{"coins": 600, "sandbox": true}]}), "credited coins are announced")
	_check(_shop._status.text == "+600 coins. A test purchase: no money was charged.", "a test purchase says so: '%s'" % _shop._status.text)
	_shop._thank({"credited": [{"coins": 1500, "sandbox": false}, {"coins": 600, "sandbox": false}]})
	_check(_shop._status.text == "+2,100 coins. Thank you!", "two purchases add up: '%s'" % _shop._status.text)
	_check(not _shop._thank({"credited": []}), "nothing credited, nothing said")
	_net.set_coins(940)
	_check(_shop._balance._target == 940, "the balance follows the server")

	# Spending coins: too few points at the stacks; enough asks once more.
	_net.set_coins(340)
	_shop._on_action("back_gilded")
	_check(String(_shop._status.text).begins_with("60 more coins"), "too few coins: '%s'" % _shop._status.text)
	_check(_shop._confirming == "", "nothing to confirm with too few coins")
	_shop._on_action("back_blueprint")
	_check(_shop._row_by_id("back_blueprint")["button"].text == "Buy?", "the first tap asks")
	await create_timer(_shop.CONFIRM_SECONDS + 0.2).timeout
	_check(_shop._row_by_id("back_blueprint")["button"].text.strip_edges() == "300", "the question goes away by itself")

	# Founder owned: its two rooms open, its price is gone.
	_shop.apply_owned(["founder", "designer", "back_gilded", "back_blueprint", "table_walnut"])
	_check(not _shop._founder_buy.visible and _shop._founder_button.visible and _shop._designer_button.visible, "an owner sees their companies and card art")
	_check(_shop._row_by_id("back_gilded")["button"].text == "Use", "Founder brings every card back")

	Purchases.plugin_override = null
	print("SHOP FLOW OK" if _failures == 0 else "SHOP FLOW FAILED (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _until(done: Callable) -> void:
	for i in 1800:
		if done.call():
			return
		await process_frame
	_check(false, "timed out")
