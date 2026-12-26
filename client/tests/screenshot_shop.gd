extends SceneTree
## Renders the shop in its states, with a stand-in store for the prices.
## Run from the repo root with a display:
##   godot --path client --fixed-fps 60 --script res://tests/screenshot_shop.gd -- <folder> [height px]
## Output: shop_new.png (nothing owned, for sale), shop_new_end.png (the
## same, scrolled down), shop_confirm.png, shop_short.png (too few coins),
## shop_debt.png (below zero after a refund),
## shop_opening.png, shop_bought.png, shop_founder.png (Founder owned),
## shop_soon.png (server not set up), shop_no_store.png, shop_worst.png
## (long prices, huge balance).

const FakeStore := preload("res://tests/fake_store.gd")
var _dir := "screenshots"
## Untyped: a script the engine starts with cannot name one that uses Net.
var _shop


func _init() -> void:
	_run.call_deferred()


static func catalog(owned := [], coins := 340, configured := true) -> Dictionary:
	return {
		"configured": configured, "coins": coins, "owned": owned,
		"packs": [
			{"productId": "bb_coins_pocket", "name": "Pocket money", "coins": 200},
			{"productId": "bb_coins_stack", "name": "Coin stack", "coins": 600},
			{"productId": "bb_coins_briefcase", "name": "Briefcase", "coins": 1500},
			{"productId": "bb_coins_vault", "name": "Vault", "coins": 4000},
		],
		"skins": [
			{"id": "back_gilded", "slot": "cardBack", "coins": 400},
			{"id": "back_blueprint", "slot": "cardBack", "coins": 300},
			{"id": "table_walnut", "slot": "table", "coins": 350},
		],
		"unlocks": [{"id": "designer", "productId": "bb_designer"}, {"id": "founder", "productId": "bb_founder"}],
	}


func _run() -> void:
	SheetMotion.instant = true
	# Only the frames that are saved are drawn (much faster without a GPU).
	# Needs --fixed-fps, and must go if the shop gets GPU particles.
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var tall := int(args[1]) if args.size() > 1 else 1560
	root.get_window().size = Vector2i(720, tall)
	root.size = Vector2i(720, tall)
	await process_frame
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle()
	var net: Node = root.get_node("Net")
	# Keeps the name question of a first launch off the shop.
	net.display_name = "Dana"
	net.named = true
	main._set_named(true)
	main._name_prompt.visible = false
	_shop = main._shop_panel
	_shop.visible = true
	_shop.apply_catalog(catalog([], 0, true))
	await _shot("shop_no_store")
	_shop.apply_catalog(catalog([], 0, false))
	await _shot("shop_soon")

	var store := FakeStore.new()
	root.add_child(store)
	Purchases.plugin_override = store
	Purchases.configure("someone")
	await _settle()
	net.set_coins(340)
	_shop.apply_catalog(catalog())
	_shop.apply_prices(FakeStore.PRICES)
	await _shot("shop_new")
	_shop._scroll.scroll_vertical = 5000
	_shop._on_action("back_blueprint")
	await _shot("shop_confirm")
	_shop._confirming = ""
	_shop._on_action("back_gilded")
	await _shot("shop_short")
	net.set_coins(-260)
	_shop._scroll.scroll_vertical = 0
	_shop._status.text = ""
	await _shot("shop_debt")
	net.set_coins(340)
	_shop._set_busy(true)
	_shop.packs[1].waiting = true
	_shop._status.text = "Opening the store…"
	await _shot("shop_opening")
	_shop.packs[1].waiting = false
	_shop._set_busy(false)
	net.set_coins(940)
	_shop._thank({"credited": [{"productId": "bb_coins_stack", "coins": 600, "sandbox": true}]})
	await create_timer(1.2).timeout
	await _shot("shop_bought")
	_shop.apply_owned(["founder", "designer", "back_gilded", "back_blueprint", "table_walnut"])
	_shop._status.text = "Founder is yours. Welcome!"
	await _shot("shop_founder")
	net.set_coins(1234567)
	_shop.apply_catalog(catalog([], 1234567))
	_shop.apply_prices({"bb_coins_pocket": "₪3.90", "bb_coins_stack": "IDR 1,249,000.00", "bb_coins_briefcase": "₪ 27.90", "bb_founder": "IDR 1,249,000.00"})
	await _shot("shop_worst")
	Purchases.plugin_override = null
	print("SHOP SCREENSHOTS OK")
	quit(0)


func _settle() -> void:
	for i in 8:
		await process_frame


func _shot(name: String) -> void:
	await _settle()
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var err := root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, name])
	RenderingServer.render_loop_enabled = false
	print("saved %s/%s.png err=%d" % [_dir, name, err])
