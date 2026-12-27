extends SceneTree
## Renders swag (Founder crown + gold ring, Designer brush + blue ring) on
## every avatar it appears on, and saves PNGs. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --path client --script res://tests/screenshot_swag.gd -- out_dir
## Output: table.png (seats, active and away), table_tall.png (a 19.5:9
## phone), lobby.png (the HUD avatar), profile.png and profile_designer.png
## (the investor card), friends.png, and zoom.png (the marks at 2x and 4x).

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := "screenshots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_window().size = Vector2i(720, 1280)
	await process_frame
	var net: Node = root.get_node("Net")

	for tall in [false, true]:
		root.get_window().size = Vector2i(720, 1560) if tall else Vector2i(720, 1280)
		var table = load("res://scenes/table.tscn").instantiate()
		root.add_child(table)
		await process_frame
		table._on_view(_view())
		await _settle()
		await create_timer(0.6).timeout
		await _save(out_dir + ("/table_tall.png" if tall else "/table.png"))
		table.queue_free()
		await _settle()
	root.get_window().size = Vector2i(720, 1280)

	var previous_name: String = net.display_name
	var previous_named: bool = net.named
	# A server that happens to run would ask this player for a name.
	net.port = 1
	net.display_name = "Tal"
	net.named = true
	net.swag = "founder"
	var previous_look: Dictionary = net.look
	net.look = AvatarLook.normalize({"kind": "lion", "top": "top_suit", "topColor": 4, "hat": "hat_top", "frame": "frame_laurel"})
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle()
	main._show_name()
	main._apply_progress({"xp": 1240, "level": 5, "gamesPlayed": 42, "wins": 11, "streak": 4}, false)
	main._apply_swag()
	await _settle()
	await _save(out_dir + "/lobby.png")
	main._open_profile()
	main._profile_panel.apply_club({"club": {"name": "Golden Partners 412"}})
	await create_timer(1.3).timeout
	await _save(out_dir + "/profile.png")
	net.swag = "designer"
	main._apply_swag()
	await _settle()
	await _save(out_dir + "/profile_designer.png")
	main._profile_panel.close()
	await create_timer(0.5).timeout

	main._friends_sheet.visible = true
	await _settle()
	var friends = main._friends_panel
	friends.set_friends([
		{"userId": "u-1", "name": "Maya", "online": true, "state": 0, "swag": "founder"},
		{"userId": "u-2", "name": "Avi", "online": false, "state": 0, "swag": "designer"},
		{"userId": "u-3", "name": "Noa", "online": true, "state": 0, "swag": ""},
		{"userId": "u-4", "name": "Bartholomew-Featherstonehaugh", "online": false, "state": 2, "swag": "founder"},
	])
	await _settle()
	await _save(out_dir + "/friends.png")
	main.queue_free()
	net.display_name = previous_name
	net.named = previous_named
	net.swag = ""
	net.look = previous_look
	await _settle()

	# The marks alone, at the seat size and larger, on a plate and on night.
	var board := Control.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.draw.connect(func() -> void:
		board.draw_rect(Rect2(0, 0, 720, 640), Color.WHITE)
		board.draw_rect(Rect2(0, 640, 720, 640), UiTheme.NIGHT)
		var scales := [1.0, 2.0, 3.5]
		var tiers := ["founder", "designer", ""]
		for half in 2:
			var y := 70.0 + half * 640.0
			for k in scales:
				var r: float = 15.0 * 1.85 * float(k) * 0.5
				for i in tiers.size():
					var c := Vector2(130.0 + i * 230.0, y + r)
					Swag.draw_disc(board, c, r, 1.85 * float(k) * 0.5, AvatarView.BACKS[2], tiers[i])
					Swag.draw_medal(board, c, r, 1.85 * float(k) * 0.5, tiers[i])
				y += r * 2.0 + 40.0
		)
	root.add_child(board)
	await _settle()
	await _save(out_dir + "/zoom.png")
	quit()


## The main screenshot's table, with swag on three seats and Maya's turn.
func _view() -> Dictionary:
	return {
		"you": 0,
		"seats": [
			{"id": "a", "name": "Tal", "isBot": false, "connected": true, "handCount": 3, "swag": "designer", "look": {"kind": "person", "skin": 2, "hair": "hair_curly", "hairColor": 1, "top": "top_suit", "topColor": 0, "glasses": "glasses_round", "frame": "frame_plain"},
			 "hand": [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}],
			 "portfolio": [{"id": 9, "company": 5}, {"id": 10, "company": 5}, {"id": 11, "company": 3}], "bronze": 7, "gold": 0, "tokens": [5]},
			{"id": "b", "name": "Broker Bo", "isBot": true, "connected": true, "handCount": 3,
			 "portfolio": [{"id": 12, "company": 2}, {"id": 13, "company": 2}], "bronze": 10, "gold": 0, "tokens": [2]},
			{"id": "c", "name": "Maya", "isBot": false, "connected": true, "handCount": 3, "swag": "founder", "look": {"kind": "giraffe", "top": "top_tuxedo", "topColor": 9, "frame": "frame_candy"},
			 "portfolio": [{"id": 14, "company": 0}, {"id": 15, "company": 1}], "bronze": 12, "gold": 0, "tokens": [0]},
			{"id": "d", "name": "Analyst Avi", "isBot": true, "connected": true, "handCount": 3,
			 "portfolio": [{"id": 16, "company": 4}, {"id": 17, "company": 4}, {"id": 18, "company": 1}], "bronze": 8, "gold": 0, "tokens": [4]},
			{"id": "e", "name": "Noa", "isBot": false, "connected": false, "handCount": 3, "swag": "founder", "look": {"kind": "fox", "top": "top_stripes", "topColor": 2, "hat": "hat_beanie", "frame": "frame_plain"},
			 "portfolio": [{"id": 19, "company": 1}], "bronze": 9, "gold": 0, "tokens": []},
		],
		"market": [{"card": {"id": 20, "company": 1}, "coins": 2}, {"card": {"id": 21, "company": 5}, "coins": 0}, {"card": {"id": 22, "company": 2}, "coins": 3}],
		"supplyCount": 14, "removedCount": 5, "active": 2, "phase": "take", "turn": 11,
		"tookCompany": null, "tokens": [2, null, 1, null, 3, 0], "seq": 20,
		"deadline": Time.get_unix_time_from_system() * 1000.0 + 21000.0,
		"drawCost": 2,
		"legal": [{"type": "take_supply"}, {"type": "take_market", "cardId": 20}, {"type": "take_market", "cardId": 22}],
		"result": null,
	}


func _settle() -> void:
	for i in 6:
		await process_frame


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("saved ", path, " (", img.get_width(), "x", img.get_height(), ") err=", err)
