extends SceneTree
## Renders the wardrobe (AvatarPanel) on every kind of tab, and a sheet of all
## characters, hats and frames as portraits. Needs a display, no server:
##   xvfb-run -a godot --rendering-driver opengl3 --path client --script res://tests/screenshot_avatars.gd -- out_dir [height]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "screenshots"
	var height := int(args[1]) if args.size() > 1 else 1280
	DirAccess.make_dir_recursive_absolute(out)
	root.get_window().size = Vector2i(720, height)
	await process_frame
	var net: Node = root.get_node("Net")
	net.look = AvatarLook.normalize({"kind": "person", "skin": 3, "hair": "hair_curly", "hairColor": 1, "top": "top_blouse", "topColor": 6, "pants": "pants_trousers", "pantsColor": 9, "shoes": "shoes_loafers", "shoesColor": 1, "glasses": "glasses_round", "item": "item_coffee"})
	net.coins = 165
	# WHY load: the panel names the Net autoload, which a --script main loop
	# is compiled too early to know.
	var panel = load("res://scripts/ui/avatar_panel.gd").new()
	panel.s = UiTheme.dp_scale()
	panel.theme = UiTheme.get_theme()
	root.add_child(panel)
	panel.open()
	panel._notice = ""
	panel.apply({"level": 5, "items": wardrobe()})
	await create_timer(0.8).timeout
	for slot in ["kind", "hair", "top", "pants", "shoes", "hat", "glasses", "item", "frame"]:
		panel.show_slot(slot)
		await _save("%s/wardrobe_%s.png" % [out, slot])
	panel.show_slot("hat")
	_tap(panel, "hat_top")
	await _save(out + "/try_buy.png")
	panel.show_slot("top")
	_tap(panel, "top_tuxedo")
	await _save(out + "/try_short.png")
	panel.sells_coins = true
	panel._show_coins()
	await _save(out + "/try_shop.png")
	panel.show_slot("kind")
	_tap(panel, "giraffe")
	panel.stage.cheer()
	await _save(out + "/try_level.png")
	panel.queue_free()

	var board := Control.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.draw.connect(_draw_board.bind(board))
	root.add_child(board)
	await _save(out + "/portraits.png")
	print("SCREENSHOTS OK")
	quit(0)


func _tap(panel: Control, id: String) -> void:
	for t in panel.tiles:
		if t.piece["id"] == id:
			t.pressed.emit()


## The server's catalog for a level 5 player who bought two pieces, read
## from the server's own source so that it never lags behind.
static func wardrobe() -> Array:
	var source := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../server/src/match/avatar.ts"))
	var re := RegEx.create_from_string("(free|coins|level)\\('(\\w+)', '(\\w+)', ['\"]([^\"\\n]+?)['\"](?:, (\\d+))?\\)")
	var out := []
	for m in re.search_all(source):
		var how := m.get_string(1)
		var number := int(m.get_string(5))
		var id := m.get_string(3)
		out.append({"id": id, "slot": m.get_string(2), "name": m.get_string(4), "price": number if how == "coins" else 0, "level": number if how == "level" else 0,
			"owned": how == "free" or (how == "level" and number <= 5) or id in ["hat_party", "top_stripes"]})
	return out


func _draw_board(b: Control) -> void:
	b.draw_rect(Rect2(Vector2.ZERO, b.size), UiTheme.PLATE)
	var n := 0
	for slot in ["kind", "hat", "frame", "hair", "glasses"]:
		for id in AvatarLook.PIECES[slot]:
			var look := AvatarLook.starter("board%d" % n)
			if slot != "kind" and n % 3 > 0:
				look["kind"] = "person" if slot == "hair" else AvatarLook.PIECES["kind"][n % 13]
			look[slot] = id
			var at := Vector2(62 + (n % 7) * 98, 70 + (n / 7) * 112)
			AvatarView.portrait(b, at, 40, 2.6, look, AvatarView.BACKS[n % 7], ["", "founder", "designer"][n % 3] if slot == "frame" else "", n % 7 == 6 and slot == "kind")
			n += 1


func _save(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
