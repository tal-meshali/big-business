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
	_check(_shop._status.text == StoreWords.no_store(), "the shop says where buying works: '%s'" % _shop._status.text)

	# Not signed in to the store yet: every purchase is refused, none hangs.
	_store = FakeStore.new()
	root.add_child(_store)
	Purchases.plugin_override = _store
	_check(await Purchases.purchase("bb_founder") == Purchases.Result.FAILED, "no purchase before the player is known")
	Purchases.configure("user-1")
	await _until(func(): return _store.user == "user-1")
	# Another account signs in while the network is away: nothing may be
	# bought for the last one, and the next try signs in again.
	_store.refuse_player = true
	Purchases.configure("user-2")
	_check(await Purchases.purchase("bb_founder") == Purchases.Result.FAILED and _store.asked.is_empty(), "no purchase for the last player")
	_store.refuse_player = false
	_check(not (await Purchases.prices(PackedStringArray(["bb_founder"]))).is_empty() and _store.user == "user-2", "another account logs in to the store")
	# A late answer to another question is not taken for this one.
	_store.bought.emit.call_deferred(JSON.stringify({"for": "bb_plus_monthly", "result": "bought"}))
	_store.next = "cancelled"
	_check(await Purchases.purchase("bb_founder") == Purchases.Result.CANCELLED, "each answer belongs to its own purchase")

	# Prices: a product the store does not know cannot be bought.
	_store.missing = ["bb_coins_vault"]
	_net.set_coins(340)
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_shop.apply_prices(await Purchases.prices(PackedStringArray(["bb_coins_pocket", "bb_coins_stack", "bb_coins_briefcase", "bb_coins_vault", "bb_founder"])))
	_check(_shop.packs[1].price == "$2.49" and not _shop.packs[1].disabled, "a known stack shows the store's price")
	_check(_shop.packs[3].disabled and _shop.packs[3].note == "Not available", "an unknown stack is not for sale")
	_check(_shop._founder_buy.text.contains("$4.99") and not _shop._founder_buy.disabled, "Founder shows the store's price")

	# Every way a payment ends. The server is offline here, so a paid stack
	# says it is on its way and stays marked for the next connection.
	for ending in [["cancelled", "Nothing was bought."], ["pending", "Waiting for approval"], ["failed", "couldn't finish"]]:
		_store.next = ending[0]
		await _shop._on_buy_pack(_shop.packs[1])
		_check(String(_shop._status.text).contains(ending[1]), "%s says '%s', got '%s'" % [ending[0], ending[1], _shop._status.text])
		_check((not Purchases.awaited.is_empty()) == (ending[0] != "cancelled"), "%s is%s asked about again" % [ending[0], " not" if ending[0] == "cancelled" else ""])
		Purchases.awaited.clear()
		_check(not _shop._busy and not _shop.packs[1].waiting, "%s leaves the shop ready" % ending[0])
	_store.next = "bought"
	_store.asked.clear()
	_shop._on_buy_pack(_shop.packs[1])
	_check(_shop.packs[0].disabled and _shop._founder_buy.disabled, "nothing else can be bought while the sheet is open")
	_shop._on_buy_pack(_shop.packs[0])
	_shop._on_buy_founder()
	_check(await Purchases.purchase("bb_founder") == Purchases.Result.BUSY, "the Founder page hears that a sheet is open")
	await _until(func(): return not _shop._busy)
	_check(_store.asked == ["bb_coins_stack"], "one tap, one payment sheet: %s" % [_store.asked])
	_check(_shop._status.text == StoreWords.PAID_OFFLINE, "paid with the server away: '%s'" % _shop._status.text)
	_check(Purchases.awaited == ["bb_coins_stack"], "the next connection asks the server again")
	Purchases.awaited.clear()

	# A payment that arrives later: with the shop open, shut, and under the
	# Founder page. Whoever the player is looking at says it, once.
	_arrive({"coins": 600})
	await process_frame
	_check(_shop._status.text == "+600 coins. Thank you!", "a late payment is thanked for: '%s'" % _shop._status.text)
	_shop.visible = false
	_arrive({"coins": 200, "test": true})
	await process_frame
	_check(not _shop._status.text.contains("200"), "nothing is said to a shut shop")
	_shop.visible = true
	_shop._tell_news()
	_check(_shop._status.text == "+200 coins. A test purchase: no money was charged.", "it is said when the shop opens: '%s'" % _shop._status.text)
	_shop.founder_panel.visible = true
	_arrive({"founder": true, "coins": 600})
	for i in 5:
		await process_frame
	_check(_shop.founder_panel._status.text == "Founder is yours. Welcome! +600 coins.", "the Founder page says it when it is on top: '%s'" % _shop.founder_panel._status.text)
	_shop.founder_panel.visible = false
	_check(not _shop._tell_news(), "and it is said once")

	# An account switch that answered too late to be waited for: going back
	# to the first account must sign in again, not assume.
	_store.silent = true
	Purchases.configure("user-3")
	await process_frame
	_check(Purchases._user.is_empty(), "while a switch is open the store holds nobody we know")
	_store.silent = false
	_store.started.emit(JSON.stringify({"for": "user-3", "ok": true}))
	await _until(func(): return Purchases._user == "user-3")
	# The store moved on to another player behind our back: the purchase is
	# refused, the player signed in again, and it goes to the right one.
	_store.user = "user-2"
	_store.next = "cancelled"
	_store.asked.clear()
	_check(await Purchases.purchase("bb_founder") == Purchases.Result.CANCELLED and _store.user == "user-3" and _store.asked == ["bb_founder"], "a purchase never goes to the player before")

	# An unlock is news whichever answer brings it first, and only once.
	_shop.visible = false
	_net._owned = []
	_net._note_owned(["founder"])
	_check(_net.take_purchase_news() == {"founder": true}, "the catalog may bring a late Founder")
	_net._note_owned(["founder"])
	_check(_net.take_purchase_news().is_empty(), "and only once")
	_shop.visible = true
	_shop._status.text = "+600 coins. Thank you!"
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_check(_shop._status.text == "+600 coins. Thank you!", "a refresh leaves the thanks standing")

	# Restore with the server away.
	await _shop._on_restore()
	_check(_shop._status.text == StoreWords.restored({}, false), "restore says the server is away: '%s'" % _shop._status.text)
	_check(StoreWords.restored({"configured": true, "restored": false}, false).contains("store did not answer"), "restore says the store failed")

	# The server's answer: coins counted, thanked for, and named as a test.
	_check(StoreWords.thanks({}) == "", "nothing arrived, nothing said")
	_check(StoreWords.thanks({"coins": 2100}) == "+2,100 coins. Thank you!", "two purchases add up")
	_check(StoreWords.after_paying({"configured": true}) == StoreWords.PAID_LATE, "paid but not listed yet says it is on its way")
	_net.set_coins(940)
	_check(_shop._balance._target == 940, "the balance follows the server")

	# Spending coins: too few points at the stacks; enough asks once more.
	_net.set_coins(340)
	_shop._on_action("back_gilded")
	_check(String(_shop._status.text).begins_with("60 more coins"), "too few coins: '%s'" % _shop._status.text)
	_check(_shop._confirming == "", "nothing to confirm with too few coins")
	_shop._on_action("back_blueprint")
	_check(_shop._row_by_id("back_blueprint")["button"].text == "Buy?", "the first tap asks")
	_check(_shop._status.text.begins_with("Buy Blueprint for 300 coins?"), "and names what and how much: '%s'" % _shop._status.text)
	await _shop._on_action("back_blueprint")
	_check(_shop._confirming == "back_blueprint" and not _shop._busy, "a double tap does not pay")
	await create_timer(_shop.CONFIRM_SECONDS + 0.2).timeout
	_check(_shop._row_by_id("back_blueprint")["button"].text.strip_edges() == "300", "the question goes away by itself")
	_net.set_coins(-260)
	_check(_shop._debt.visible, "a balance below zero is explained")
	_net.set_coins(340)
	_check(not _shop._debt.visible, "and only then")

	# Founder owned: its two rooms open, its price is gone.
	_shop.apply_owned(["founder", "designer", "back_gilded", "back_blueprint", "table_walnut"])
	_check(not _shop._founder_buy.visible and _shop._founder_button.visible and _shop._designer_button.visible, "an owner sees their companies and card art")
	_check(_shop._row_by_id("back_gilded")["button"].text == "Use", "Founder brings every card back")

	Purchases.plugin_override = null
	print("SHOP FLOW OK" if _failures == 0 else "SHOP FLOW FAILED (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


## What Net does when a sync brought something.
func _arrive(news: Dictionary) -> void:
	_net._news = news
	_net.purchases_arrived.emit()


func _until(done: Callable) -> void:
	for i in 1800:
		if done.call():
			return
		await process_frame
	_check(false, "timed out")
