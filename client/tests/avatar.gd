extends SceneTree
## Avatars without a server: looks as data, every piece drawn in every way,
## and the wardrobe's taps (AvatarPanel) on a catalog like the server's.
## Run: godot --headless --path client --script res://tests/avatar.gd

const Shots := preload("res://tests/screenshot_avatars.gd")

var _failures := 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		push_error(what)
		print("FAIL ", what)


func _run() -> void:
	# A script error stops only _run: end the test rather than hang.
	create_timer(60.0).timeout.connect(func() -> void:
		print("AVATAR FAILED: timed out")
		quit(1))
	root.get_window().size = Vector2i(720, 1280)
	await process_frame
	_look_checks()
	await _draw_checks()
	# In place at once: the page is measured, not its slide.
	SheetMotion.instant = true
	await _wardrobe_checks()
	await _slow_line_checks()
	await _still_drawn_checks()
	print("AVATAR OK" if _failures == 0 else "AVATAR FAILED: %d" % _failures)
	quit(0 if _failures == 0 else 1)


func _look_checks() -> void:
	_check(AvatarLook.normalize(null).is_empty() and AvatarLook.normalize([1]).is_empty() and AvatarLook.normalize({}).is_empty(), "what is not a look is {}")
	var look := AvatarLook.normalize({"kind": "unicorn", "hat": "top_suit", "top": 7, "skin": 99, "topColor": 3.0, "shoesColor": -1})
	_check(look["kind"] == "person" and look["hat"] == "hat_none" and look["top"] == "top_suit", "a piece this client cannot draw, or in the wrong slot, becomes the first")
	_check(look["skin"] == 0 and look["topColor"] == 3 and look["shoesColor"] == 0, "colours out of range become the first; JSON's floats are read")
	_check(AvatarLook.starter("u-1") == AvatarLook.starter("u-1") and AvatarLook.starter("u-1") != AvatarLook.starter("u-2"), "a starter look belongs to its player")
	var free := {}
	for it in Shots.wardrobe():
		if it["price"] == 0 and it["level"] == 0:
			free[it["id"]] = true
	for i in 40:
		var s := AvatarLook.starter("player %d" % i)
		for slot in AvatarLook.SLOTS:
			_check(free.has(s[slot]), "a starter look wears free pieces only, got %s" % s[slot])
	_check(AvatarLook.from_metadata("", "u-1") == AvatarLook.starter("u-1") and AvatarLook.from_metadata("not json", "u-1") == AvatarLook.starter("u-1"), "no metadata, starter look")
	_check(AvatarLook.from_metadata("{\"look\":{\"kind\":\"owl\"}}", "u-1")["kind"] == "owl", "the look in the metadata")
	_check(AvatarLook.of_seat({"id": "bot", "name": "CEO Cal", "isBot": true})["kind"] == "bull", "a bot has its own look")
	_check(AvatarLook.of_seat({"id": "u-9", "name": "CEO Cal", "isBot": false}) == AvatarLook.starter("u-9"), "a person named like a bot does not")
	_check(AvatarLook.slot_of("hat_top") == "hat" and AvatarLook.slot_of("nothing") == "", "slot_of")
	for bot in AvatarLook.BOTS:
		for slot in AvatarLook.BOTS[bot]:
			_check(AvatarLook.COLORS.has(slot) or AvatarLook.PIECES[slot].has(AvatarLook.BOTS[bot][slot]), "%s wears a piece that exists" % bot)


## Every piece as a figure in every mood, as a bust and as a head.
func _draw_checks() -> void:
	var board := Control.new()
	board.size = Vector2(720, 1280)
	var drawn := [0]
	board.draw.connect(func() -> void:
		for slot in AvatarLook.SLOTS:
			for id in AvatarLook.PIECES[slot]:
				var look := AvatarLook.starter(id)
				look[slot] = id
				for mood in AvatarArt.Mood.values():
					AvatarArt.figure(board, Vector2(300, 600), 200, look, mood, 0.4, {"legs": AvatarArt.LEGS, "votes": 2, "up": 0.5})
				AvatarView.portrait(board, Vector2(100, 100), 28, 1.85, look, Color.WHITE, "founder", true)
				AvatarArt.head(board, Vector2(200, 100), 20, look)
				_check(AvatarArt.top_of(look) >= 0.9 and AvatarArt.top_of(look) < 1.6, "%s has a sane height" % id)
				drawn[0] += 1)
	root.add_child(board)
	await process_frame
	await process_frame
	_check(drawn[0] == Shots.wardrobe().size(), "drew %d pieces, the server has %d" % [drawn[0], Shots.wardrobe().size()])
	board.queue_free()


func _tile(panel: Control, id: String) -> AvatarTile:
	for t in panel.tiles:
		if t.piece["id"] == id:
			return t
	return null


func _wardrobe_checks() -> void:
	var net: Node = root.get_node("Net")
	net.look = AvatarLook.normalize({"kind": "person", "top": "top_tee"})
	net.coins = 100
	var panel = load("res://scripts/ui/avatar_panel.gd").new()
	root.add_child(panel)
	panel.open()
	await process_frame
	_check(panel._retry.visible and panel._note.text.contains("offline"), "without a server the wardrobe says so and offers to try again")
	panel.apply({"level": 5, "items": Shots.wardrobe() + [{"id": "hat_from_the_future", "slot": "hat", "name": "?", "price": 1, "level": 0, "owned": true}]})
	_check(not panel._retry.visible and panel.tiles.size() == 13 and _tile(panel, "person").worn, "the characters, yours marked")
	_check(panel._swatches.get_child_count() == 8, "skin colours for a person")

	# Owned: on at once, and it is what gets saved.
	_tile(panel, "fox").pressed.emit()
	_check(panel._look["kind"] == "fox" and _tile(panel, "fox").worn and not panel._action.visible, "a piece you have goes on")
	_check(not panel._tabs["hair"].visible and not panel._swatches.get_parent().visible, "a fox has neither hair nor skin colour to pick")
	_check(not panel._save_timer.is_stopped(), "the change is saved soon")

	# Not owned: tried on only.
	panel.show_slot("hat")
	_check(_tile(panel, "hat_from_the_future") == null, "a piece this build cannot draw is not offered")
	_tile(panel, "hat_bowler").pressed.emit()
	_check(panel.stage.look["hat"] == "hat_bowler" and panel._look["hat"] == "hat_none", "a piece you do not have is only tried on")
	_check(panel._action.visible and not panel._action.disabled and panel._action.text == "Buy for 80 coins", "with its price, got %s" % panel._action.text)
	_tile(panel, "hat_top").pressed.emit()
	_check(not panel._action.visible and panel._note.text.contains("40 more"), "too few coins: how many are missing, got %s" % panel._note.text)
	panel.sells_coins = true
	var wanted := [0]
	panel.coins_wanted.connect(func() -> void: wanted[0] += 1)
	panel._show_foot()
	panel._action.pressed.emit()
	_check(panel._action.text == "Get coins" and wanted[0] == 1, "where coins are sold, the way to them")
	net.set_coins(500)
	_check(panel._action.text == "Buy for 140 coins", "coins that arrive meanwhile count at once")
	_tile(panel, "hat_halo").pressed.emit()
	_check(not panel._action.visible and panel._note.text.contains("level 12"), "a level piece says its level")
	panel.show_slot("glasses")
	_check(panel.stage.look["hat"] == "hat_none" and not panel._action.visible, "leaving the tab takes the tried piece off")

	# The catalog as it comes back after a refused buy.
	panel.show_slot("hat")
	_tile(panel, "hat_bowler").pressed.emit()
	var dearer := Shots.wardrobe().map(func(it: Dictionary) -> Dictionary: return it.merged({"price": it["price"] * 2}, true))
	panel.apply({"level": 5, "items": dearer})
	_check(panel._action.text == "Buy for 160 coins", "a price that changed shows on the button too, got %s" % panel._action.text)
	panel.apply({"level": 5, "items": dearer.map(func(it: Dictionary) -> Dictionary: return it.merged({"owned": true}, true) if it["id"] == "hat_bowler" else it)})
	_check(panel._trying.is_empty() and not panel._action.visible, "a piece that turns out to be yours is not for sale")
	panel.apply({"level": 5, "items": Shots.wardrobe()})

	# A colour for a piece on trial is not put on one's own clothes.
	panel.show_slot("top")
	var color: int = panel._look["topColor"]
	_tile(panel, "top_blouse" if not _tile(panel, "top_blouse").owned() else _locked(panel)).pressed.emit()
	panel._swatches.get_child((color + 1) % 10).pressed.emit()
	_check(panel._look["topColor"] == color and panel.stage.look["topColor"] == (color + 1) % 10, "a colour picked during a try is tried too")
	_check(_tile(panel, panel._look["top"]).worn, "what you wear keeps its tick during a try")
	panel.show_slot("kind")
	_check(panel.stage.look["topColor"] == color, "and comes off with it")

	# A change the server never got stays on, over closing and opening.
	_tile(panel, "bear").pressed.emit()
	panel.close()
	panel.open()
	_check(panel._look["kind"] == "bear" and panel._look != panel._saved, "a change made offline is kept")
	panel._busy = true
	panel._look = panel._look.merged({"kind": "cat"}, true)
	panel.open()
	_check(panel._look["kind"] == "cat", "opening during a save keeps the page's look")
	panel._busy = false
	panel.apply({"level": 5, "items": Shots.wardrobe()})

	var outfit: Dictionary = panel._look
	panel._on_shuffle()
	panel._on_shuffle()
	panel._undo.pressed.emit()
	_check(panel._look == outfit and not panel._undo.visible, "Undo brings the outfit from before Surprise me back")
	for i in 20:
		panel._on_shuffle()
		for slot in AvatarLook.SLOTS:
			var id: String = panel._look[slot]
			_check(Shots.wardrobe().any(func(it: Dictionary) -> bool: return it["id"] == id and it["owned"]), "Surprise me uses what you have, got %s" % id)
	for size in [Vector2i(720, 1280), Vector2i(720, 1560)]:
		root.get_window().size = size
		for slot in AvatarLook.SLOTS:
			panel.show_slot(slot)
			await process_frame
			await process_frame
			var foot: float = panel._close_button.get_global_rect().end.y
			_check(foot <= size.y and panel._scroll.size.y >= 150, "%s fits a %s screen: foot at %.0f, pieces %.0f high" % [slot, size, foot, panel._scroll.size.y])
			for tile in panel.tiles:
				_check(tile.get_global_rect().end.x <= size.x, "%s fits across" % tile.piece["id"])
	panel.queue_free()


func _locked(panel: Control) -> String:
	for t in panel.tiles:
		if not t.owned() and not t.piece["id"] in ["top_robe"]:
			return t.piece["id"]
	return ""


## The wardrobe on a connection where answers are slow, lost or refused.
func _slow_line_checks() -> void:
	var net: Node = root.get_node("Net")
	var kept := [net.client, net.socket, net.session, net.user_id]
	var server = load("res://tests/fake_wardrobe.gd").new()
	server.catalog = Shots.wardrobe()
	var line = server.Line.new()
	root.add_child(line)
	net.client = server
	net.socket = NakamaSocket.new(line, "nowhere", 1, "ws")
	net.session = NakamaSession.new()
	net.user_id = "u-1"
	var panel: Control
	var fresh := func() -> Control:
		if panel != null:
			panel.queue_free()
		line.up = true
		server.plan.clear()
		server.calls.clear()
		server.row = {"look": AvatarLook.normalize({"kind": "person"}), "coins": 500, "owned": []}
		net.look = server.row["look"]
		net.coins = 500
		var p: Control = load("res://scripts/ui/avatar_panel.gd").new()
		root.add_child(p)
		p.open()
		await _settled(p)
		return p

	panel = await fresh.call()
	_check(panel.tiles.size() == 13, "the wardrobe opens")
	line.up = false
	_tile(panel, "fox").pressed.emit()
	panel.close()
	await _settled(panel)
	_check(panel._note.text.contains("saved when you are back"), "offline: the change waits, got %s" % panel._note.text)
	line.up = true
	server.plan.assign([{"delay": 0.3}, {"delay": 0.05}])
	panel.open()
	await _settled(panel)
	_check(server.row["look"]["kind"] == "fox" and panel._look["kind"] == "fox" and net.look["kind"] == "fox", "a change made offline survives opening the page again")

	panel = await fresh.call()
	line.up = false
	_tile(panel, "fox").pressed.emit()
	await _settled(panel)
	line.up = true
	server.plan.assign([{"delay": 0.3}, {"delay": 0.05}])
	net.reconnected.emit()
	await _settled(panel)
	_check(server.row["look"]["kind"] == "fox" and panel._look["kind"] == "fox" and panel._note.text == "", "and is sent when the connection is back")

	panel = await fresh.call()
	server.plan.assign([{"delay": 0.3}])
	net.reconnected.emit()
	_try_hat(panel)
	panel._action.pressed.emit()
	_check(panel._action.disabled and panel._action.text == "Buying…", "a purchase waits its turn")
	_tile(panel, "hat_bowler").pressed.emit()
	_check(panel._action.disabled, "and no second one starts beside it")
	await _settled(panel)
	_check(server.calls.count("buy") == 1 and net.coins == 360 and panel._look["hat"] == "hat_top" and _tile(panel, "hat_top").owned(), "a purchase during a slow load stays bought and on, got %d coins" % net.coins)

	panel = await fresh.call()
	_try_hat(panel)
	server.plan.assign([{"lost": true}, {"delay": 0.2}])
	panel._action.pressed.emit()
	await create_timer(0.1).timeout
	panel.close()
	panel.open()
	await _settled(panel)
	_check(panel._look["hat"] == "hat_top" and server.row["look"]["hat"] == "hat_top" and net.coins == 360, "a lost answer, closed and opened meanwhile: bought and on, got %s" % panel._note.text)

	panel = await fresh.call()
	_try_hat(panel)
	server.plan.assign([{"lost": true}, {"fail": "timeout"}])
	panel._action.pressed.emit()
	await _settled(panel)
	_check(panel._note.text.contains("is yours") and panel._retry.visible and not panel._action.visible, "nothing known: says so and offers to look again, got %s" % panel._note.text)
	panel._retry.pressed.emit()
	await _settled(panel)
	_check(_tile_owned(panel, "hat_top"), "which shows it")

	panel = await fresh.call()
	_try_hat(panel)
	line.up = false
	panel._action.pressed.emit()
	await _settled(panel)
	_check(panel._note.text.contains("offline") and server.calls.count("buy") == 0, "buying offline says offline, got %s" % panel._note.text)
	line.up = true
	server.plan.assign([{"fail": "price changed"}, {"fail": "timeout"}])
	panel._action.pressed.emit()
	await _settled(panel)
	_check(panel._note.text.contains("price"), "a refusal is told as it is, got %s" % panel._note.text)

	panel = await fresh.call()
	server.plan.assign([{"fail": "try again"}])
	_tile(panel, "fox").pressed.emit()
	panel.close()
	await _settled(panel)
	_check(panel._note.text.contains("Trying again") and not panel._save_timer.is_stopped(), "a failed save is tried again by itself")
	panel._save_timer.timeout.emit()
	await _settled(panel)
	_check(server.row["look"]["kind"] == "fox", "and then gets there")

	panel = await fresh.call()
	server.plan.assign([{"fail": "locked piece"}])
	_tile(panel, "fox").pressed.emit()
	panel._save()
	await _settled(panel)
	_check(panel._look["kind"] == "person" and panel._note.text.contains("not yours") and server.calls[-1] == "state", "a piece taken back: said, and the wardrobe is read again, got %s" % panel._note.text)

	_check(panel.stage.look["kind"] == "person" and _tile(panel, "person").worn, "and is off the page too")

	panel = await fresh.call()
	server.plan.assign([{"fail": "locked piece", "delay": 0.1}, {"fail": "timeout"}])
	_tile(panel, "fox").pressed.emit()
	panel._save()
	panel.show_slot("hat")
	_tile(panel, "hat_cap").pressed.emit()
	await _settled(panel)
	panel._save()
	await _settled(panel)
	_check(panel.stage.look["kind"] == "person" and server.row["look"]["hat"] == "hat_cap", "what was put on meanwhile is kept, and saved")

	# The save arrived, its answer did not.
	panel = await fresh.call()
	server.plan.assign([{"lost": true}])
	_tile(panel, "fox").pressed.emit()
	panel._save()
	await _settled(panel)
	_tile(panel, "person").pressed.emit()
	panel._save()
	await _settled(panel)
	_check(server.row["look"]["kind"] == "person", "going back after a lost answer is sent")
	server.plan.assign([{"lost": true}])
	_tile(panel, "fox").pressed.emit()
	panel.close()
	panel.open()
	await _settled(panel)
	_check(panel._note.text == "" and panel._fails == 0, "a look that turns out saved says nothing, got %s" % panel._note.text)

	# Each message under its own piece.
	panel = await fresh.call()
	server.plan.assign([{"fail": "timeout"}, {"fail": "not enough coins", "delay": 0.1}])
	_tile(panel, "fox").pressed.emit()
	panel._save()
	_try_hat(panel)
	await _settled(panel)
	_check(panel._note.text.contains("140 of your"), "a failed save leaves the price in sight, got %s" % panel._note.text)
	panel._action.pressed.emit()
	_tile(panel, "hat_viking").pressed.emit()
	await _settled(panel)
	_check(panel._note.text.contains("level 8"), "a refusal does not stand under another piece, got %s" % panel._note.text)
	panel._drop_trial()
	_check(panel._note.text.begins_with("Top hat: "), "without one it names its own, got %s" % panel._note.text)
	panel._save()
	await _settled(panel)
	_check(panel._note.text.begins_with("Top hat: "), "a save that gets through leaves it")

	panel = await fresh.call()
	panel.show_slot("top")
	_tile(panel, "top_hoodie").pressed.emit()
	panel._on_swatch(3)
	server.plan.assign([{"delay": 0.1}])
	panel._action.pressed.emit()
	panel._on_swatch(7)
	await _settled(panel)
	_check(panel._look["top"] == "top_hoodie" and panel._look["topColor"] == 7, "the colour picked last goes on with a purchase")

	panel = await fresh.call()
	_try_hat(panel)
	server.plan.assign([{"lost": true, "delay": 0.1}, {"fail": "timeout"}])
	panel._action.pressed.emit()
	await process_frame
	panel.close()
	panel.open()
	await _settled(panel)
	panel._load()
	await _settled(panel)
	_check(panel._look["hat"] == "hat_top" and panel._note.text == "", "an unclear purchase is settled by the next look, got %s" % panel._note.text)

	panel = await fresh.call()
	panel.show_slot("hair")
	panel._trying = panel._piece("frog")
	panel._show_foot()
	panel._action.pressed.emit()
	await _settled(panel)
	_check(panel._look["kind"] == "frog" and panel._slot == "kind", "turning into an animal leaves the hair tab")

	panel = await fresh.call()
	server.plan.assign([{"delay": 0.3}])
	_tile(panel, "fox").pressed.emit()
	panel.close()
	await process_frame
	net.user_id = "u-2"
	net.look = {}
	server.row = {"look": null, "coins": 7, "owned": []}
	panel.open()
	_check(panel._look == AvatarLook.starter("u-2"), "another account opens on its own look")
	await _settled(panel)
	_check(panel._look == AvatarLook.starter("u-2") and server.row["look"] == null and net.coins == 7, "and gets nothing of the one before")

	# Opened before anyone is signed in.
	net.user_id = ""
	line.up = false
	panel.open()
	await _settled(panel)
	line.up = true
	net.user_id = "u-3"
	net.connected.emit()
	await _settled(panel)
	_check(panel.tiles.size() == 13 and panel._owner == "u-3", "opened before the first connection, it fills by itself")
	panel.queue_free()
	line.queue_free()
	net.client = kept[0]
	net.socket = kept[1]
	net.session = kept[2]
	net.user_id = kept[3]


func _try_hat(panel: Control) -> void:
	panel.show_slot("hat")
	_tile(panel, "hat_top").pressed.emit()


func _tile_owned(panel: Control, id: String) -> bool:
	return bool(panel._piece(id).get("owned", false))


## Until the page wants nothing more from the server.
func _settled(panel: Control) -> void:
	await process_frame
	for i in 300:
		if not panel._busy:
			return
		await create_timer(0.02).timeout
	_check(false, "the wardrobe never came to rest")


## Moving figures make new shapes all the time; what was drawn once and never
## again must still have its meshes after thousands of them.
func _still_drawn_checks() -> void:
	var board := Control.new()
	board.size = Vector2(720, 1280)
	var look := AvatarLook.normalize({"kind": "fox", "item": "item_piggy", "top": "top_hoodie"})
	var t := [0.0]
	board.draw.connect(func() -> void: AvatarArt.figure(board, Vector2(300, 600), 200, look, AvatarArt.Mood.HAPPY, t[0]))
	root.add_child(board)
	await process_frame
	board.queue_redraw()
	await process_frame
	var kept: Array = AvatarArt._meshes.values()
	var count := kept.size()
	for i in 700:
		t[0] += 0.0137
		board.queue_redraw()
		await process_frame
	var now: Array = AvatarArt._meshes.values()
	_check(count > 20 and kept.all(func(m: Mesh) -> bool: return now.has(m)), "a mesh in use is never dropped")
	_check(now.size() < count + 200 and AvatarArt._seen.size() <= AvatarArt.MESHES, "shapes that move are not kept, got %d after %d" % [now.size(), count])
	board.queue_free()
