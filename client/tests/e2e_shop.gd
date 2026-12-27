extends SceneTree
## The shop through the real client stack against a running Nakama, with
## stand-ins for the store plugin (fake_store.gd) and for RevenueCat
## (server/e2e/fake_revenuecat.mjs). Taps a stack, Founder, a skin and
## Restore, and reads what the player sees. Started by tools/store-e2e.sh:
##   godot --headless --path client --script res://tests/e2e_shop.gd -- [server] [stand-in]

const FakeStore := preload("res://tests/fake_store.gd")
var _failures := 0
var _net: Node
var _store: Node
var _shop
var _revenuecat := "http://127.0.0.1:18080"


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok:
		_failures += 1


## The store has taken a payment and told RevenueCat.
func _tell_revenuecat(product: String) -> void:
	var req := HTTPRequest.new()
	root.add_child(req)
	req.request(_revenuecat + "/test/buy", [], HTTPClient.METHOD_POST, JSON.stringify({"user": _store.user, "product": product}))
	await req.request_completed
	req.queue_free()


func _run() -> void:
	SheetMotion.instant = true
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		_revenuecat = args[1]
	_net = root.get_node("Net")
	_store = FakeStore.new()
	_store.paid = _tell_revenuecat
	root.add_child(_store)
	Purchases.plugin_override = _store
	_net.display_name = "Shopper"
	_net.set_server_address(args[0] if args.size() > 0 else "127.0.0.1:7350")
	_net._make_client()
	_net.session = await _net.client.authenticate_device_async("e2e-shop-%d-%d" % [Time.get_ticks_usec(), randi()], "Shopper%d" % (randi() % 1000000), true)
	_check(not _net.session.is_exception(), "signed in")
	await _net._open_socket()
	Purchases.configure(_net.session.user_id)

	_shop = load("res://scripts/ui/shop_panel.gd").new()
	root.add_child(_shop)
	_shop.visible = false
	await _shop.open()
	_check(_shop.packs.size() == 4 and _shop.packs[1].price == "$2.49" and not _shop.packs[1].disabled, "the four stacks show the store's prices")
	var start: int = _net.coins

	await _shop._on_buy_pack(_shop.packs[1])
	_check(_net.coins == start + 1500, "1,500 coins arrive (%d to %d)" % [start, _net.coins])
	_check(_shop._status.text == "+1,500 coins. A test purchase: no money was charged.", "the shop says it: '%s'" % _shop._status.text)
	_check(Purchases.awaited.is_empty(), "nothing left to wait for")

	_shop._on_action("back_blueprint")
	await create_timer(_shop.CONFIRM_GUARD_MSEC / 1000.0 + 0.1).timeout
	await _shop._on_action("back_blueprint")
	_check(_net.coins == start + 1200 and _shop.owned.has("back_blueprint"), "300 coins buy the blueprint back")
	_check(_shop._row_by_id("back_blueprint")["button"].text == "In use" and Cosmetics.card_back == "back_blueprint", "and it is put on")

	await _shop._on_buy_founder()
	_check(_shop.owned.has("founder") and _shop.owned.has("designer") and not _shop._founder_buy.visible, "Founder is owned: '%s'" % _shop._status.text)
	_check(_net.coins == start + 1200, "Founder costs no coins")
	await _shop._on_restore()
	_check(_shop._status.text == "Your purchases are up to date.", "restore: '%s'" % _shop._status.text)

	# RevenueCat lists a paid stack only a few seconds later.
	_store.paid = Callable()
	await _shop._on_buy_pack(_shop.packs[0])
	_check(_shop._status.text == StoreWords.PAID_LATE, "a slow RevenueCat: '%s'" % _shop._status.text)
	await create_timer(3.5).timeout
	await _tell_revenuecat("bb_coins_pocket")
	await create_timer(6.5).timeout
	_check(_net.coins == start + 1700 and _shop._status.text.begins_with("+500 coins"), "its coins are followed and thanked for: '%s'" % _shop._status.text)
	_store.paid = _tell_revenuecat

	# A payment approved later arrives with the shop open and nobody asking.
	_store.next = "pending"
	await _shop._on_buy_pack(_shop.packs[0])
	await _tell_revenuecat("bb_coins_pocket")
	await create_timer(4.5).timeout
	_check(_net.coins == start + 2200 and _shop._status.text.begins_with("+500 coins"), "an approval arrives by itself: '%s'" % _shop._status.text)
	_store.next = "bought"
	_store.refuse_restore = true
	await _shop._on_restore()
	_check(_shop._status.text.begins_with("The store did not answer"), "a failed restore says so: '%s'" % _shop._status.text)

	# Paid, and the app was shut before the server heard of it.
	await _tell_revenuecat("bb_coins_pocket")
	await _shop.open()
	_check(_net.coins == start + 2700, "a payment missed last time lands when the shop opens")
	await create_timer(0.5).timeout
	_check(_shop._status.text.begins_with("+500 coins"), "and the thanks stay: '%s'" % _shop._status.text)

	Purchases.plugin_override = null
	print("SHOP E2E OK" if _failures == 0 else "SHOP E2E FAILED (%d)" % _failures)
	quit(0 if _failures == 0 else 1)
