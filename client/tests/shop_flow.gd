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
	_arrive({"coins": 1500})
	await process_frame
	_check(_shop._status.text == "+1,500 coins. Thank you!", "a late payment is thanked for: '%s'" % _shop._status.text)
	_shop.visible = false
	_arrive({"coins": 500, "test": true})
	await process_frame
	_check(not _shop._status.text.contains("+500"), "nothing is said to a shut shop")
	_shop.visible = true
	_shop._tell_news()
	_check(_shop._status.text == "+500 coins. A test purchase: no money was charged.", "it is said when the shop opens: '%s'" % _shop._status.text)
	_shop.founder_panel.visible = true
	_arrive({"founder": true, "coins": 1500})
	for i in 5:
		await process_frame
	_check(_shop.founder_panel._status.text == "Founder is yours. Welcome! +1,500 coins.", "the Founder page says it when it is on top: '%s'" % _shop.founder_panel._status.text)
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
	_shop._status.text = "+1,500 coins. Thank you!"
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_check(_shop._status.text == "+1,500 coins. Thank you!", "a refresh leaves the thanks standing")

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
	_check(_shop._pages.current == 0, "and the coin stacks are shown")
	_shop._pages.go(2, false)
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

	await _pages_checks()

	# Founder owned: its two rooms open, its price is gone.
	_shop.apply_owned(["founder", "designer", "back_gilded", "back_blueprint", "table_walnut"])
	_check(not _shop._founder_buy.visible and _shop._founder_button.visible and _shop._designer_button.visible, "an owner sees their companies and card art")
	_check(_shop._row_by_id("back_gilded")["button"].text == "Use", "Founder brings every card back")
	_check(not _shop._restore_button.visible, "with everything here there is nothing to restore")
	RemoteConfig.apply({"companiesEnabled": false})
	_shop._pages.go(2, false)
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_check(_shop._tabs.tab_count() == 2 and _shop._pages.page_count() == 2 and _shop._pages.current == 1, "without Founder its page leaves, and the Looks stay in view")
	_shop.apply_owned([])
	_check(_shop._restore_button.is_visible_in_tree(), "and what was bought can still be restored")
	RemoteConfig.reset()
	_shop.apply_catalog(ScreenshotShop.catalog([], 340))
	_check(_shop._tabs.tab_count() == 3 and _shop._pages.current == 2, "and it comes back in its place")

	Purchases.plugin_override = null
	print("SHOP FLOW OK" if _failures == 0 else "SHOP FLOW FAILED (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


## Three pages, none taller than a phone gives it, turned by a finger.
func _pages_checks() -> void:
	var catalog := ScreenshotShop.catalog([], -260)
	catalog["unlocks"].append({"id": "plus", "productId": "bb_plus_monthly"})
	var pages: SwipePages
	# A tablet, a short phone and a tall one with a notch and a home bar.
	for screen in [Vector2i(960, 0), Vector2i(1280, 40), Vector2i(1560, 172)]:
		var tall: int = screen.x
		root.size = Vector2i(720, tall)
		UiTheme.layout_scale(root.size)
		RemoteConfig.apply({"plusEnabled": true})
		# A sheet is measured in the points of the screen it was made for.
		var shop = load("res://scripts/ui/shop_panel.gd").new()
		root.add_child(shop)
		shop.size = Vector2(720 - UiTheme.dp(24), tall - screen.y - UiTheme.dp(24))
		pages = shop._pages
		_net.set_coins(-260)
		shop.apply_catalog(catalog)
		shop._status.text = "Two lines of words, as long as the shop ever says them, to take the most room away from the pages."
		for i in pages.page_count():
			pages.go(i, false)
			await process_frame
			await process_frame
			var page: Control = pages.get_child(i)
			_check(page.get_combined_minimum_size().y <= pages.size.y + 0.5, "page %d fits a %d px screen: %s of %s" % [i, tall, page.get_combined_minimum_size().y, pages.size.y])
		shop.queue_free()
	RemoteConfig.reset()
	_net.set_coins(340)
	_shop._status.text = ""
	_shop.size = Vector2(672, 1512)
	pages = _shop._pages
	pages.go(0, false)
	await process_frame

	# Dragged from a stack: the page turns and nothing is bought.
	_store.asked.clear()
	var tile: Control = _shop.packs[1]
	var from := tile.get_global_rect().get_center()
	await _drag(from, Vector2(-300, 10), true)
	_check(pages.current == 1 and _shop._tabs.current == 1, "a swipe turns the page and the tab")
	_check(_store.asked.is_empty() and not _shop._busy, "a swipe from a stack buys nothing")
	await _until(func(): return not pages.is_processing())
	_check(pages.get_child(1).visible and not pages.get_child(0).visible and not pages.get_child(2).visible, "one page shows at rest")
	for by in [Vector2(0, -50), Vector2(10, -60)]:
		pages.go(0, false)
		await process_frame
		await _drag(from, by, false)
		_check(_store.asked.is_empty() and not _shop._busy, "a finger moving up from a stack buys nothing")
	pages.go(1, false)
	await process_frame
	await _drag(from, Vector2(-60, 0), false)
	_check(pages.current == 1, "a short slow drag springs back")
	await _drag(from, Vector2(-40, 260), true)
	_check(pages.current == 1, "a pull down turns nothing")
	await _until(func(): return not pages.is_processing())
	await _drag(from, Vector2(-300, 0), true)
	await _until(func(): return not pages.is_processing())
	await _drag(from, Vector2(-300, 0), true)
	_check(pages.current == 2, "the last page stays when swiped on")
	await _until(func(): return not pages.is_processing())
	_shop._on_action("back_blueprint")
	pages.go(1)
	_check(_shop._confirming == "" and _shop._status.text == "", "a turned page takes its question along")
	_shop._tabs._pick(0)
	_check(pages.current == 0, "a tab turns the page")
	await _until(func(): return not pages.is_processing())

	# Changing one's mind: dragged on, then flicked back, in one touch.
	for way in [1, -1]:
		pages.go(1, false)
		await process_frame
		await _drag(from, Vector2(-300 * way, 0), true, Vector2(-120 * way, 0))
		_check(pages.current == 1, "flicked back, the page it came from stays, got %d" % pages.current)
		await _until(func(): return not pages.is_processing())
	pages.go(0, false)
	await process_frame

	# The pill dragged from Coins to Looks takes the pages along and stays.
	var strip: TabStrip = _shop._tabs
	var tab := strip.global_position + strip.tab_rect(0).get_center()
	await _drag(tab, Vector2(strip.tab_rect(2).get_center().x - strip.tab_rect(0).get_center().x, 0), false)
	_check(strip.current == 2 and pages.current == 2 and strip._pill_at > 1.9 and pages._at > 1.9, "a dragged pill does not jump back: %s, pages %s" % [strip._pill_at, pages._at])
	await _until(func(): return not pages.is_processing())

	# The shop shut with the pill in hand opens in order.
	pages.go(0, false)
	await process_frame
	_touch(tab, true)
	_move(tab + Vector2(80, 0))
	_check(strip._sliding, "the pill is held")
	_shop.visible = false
	_touch(tab + Vector2(80, 0), false)
	_shop.visible = true
	_check(not strip._sliding and strip._pill_at == 0.0 and pages._at == 0.0, "a pill held while the shop shut is back in place")

	# Two quick flicks turn two pages; a touch on a passing page only stops it.
	pages.go(0, false)
	await process_frame
	await _drag(from, Vector2(-200, 0), true)
	await _drag(from, Vector2(-200, 0), true)
	_check(pages.current == 2, "two quick flicks turn two pages, got %d" % pages.current)
	await _until(func(): return not pages.is_processing())
	pages.go(0)
	for i in 5:
		await process_frame
	_touch(from, true)
	_touch(from, false)
	_check(pages.current == 0 and _store.asked.is_empty(), "a touch on a passing page presses nothing")
	await _until(func(): return not pages.is_processing())


## A finger from `from` by `by` (and on to `back`), let go on the move
## (`flick`) or after a stop.
func _drag(from: Vector2, by: Vector2, flick: bool, back := Vector2.INF) -> void:
	_touch(from, true)
	for i in 6:
		await process_frame
		OS.delay_msec(4)
		_move(from + by * (i + 1) / 6.0)
	if back != Vector2.INF:
		for i in 4:
			await process_frame
			OS.delay_msec(4)
			_move(from + by.lerp(back, (i + 1) / 4.0))
		by = back
	if not flick:
		OS.delay_msec(100)
	_touch(from + by, false)
	await process_frame


func _move(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move)


func _touch(at: Vector2, down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = at
	press.global_position = at
	press.pressed = down
	root.push_input(press)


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
