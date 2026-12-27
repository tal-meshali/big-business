extends SceneTree
## The wardrobe against a running Nakama at 127.0.0.1:7350: a new player
## opens it, buys a hat with their first coins, dresses, and is seen that way
## in their profile, in the account metadata friends read, and at the table.
## Run: godot --headless --path client --script res://tests/e2e_avatar.gd


func _init() -> void:
	_run.call_deferred()


func _fail(why: String) -> void:
	print("E2E AVATAR FAILED: ", why)
	quit(1)


func _run() -> void:
	create_timer(60.0).timeout.connect(_fail.bind("timed out"))
	SheetMotion.instant = true
	var net: Node = root.get_node("Net")
	net.host = "127.0.0.1"
	# An account of its own: other tests have played, and earned, on this
	# machine's.
	net._make_client()
	net.session = await net.client.authenticate_device_async("avatar-%s" % Crypto.new().generate_random_bytes(8).hex_encode(), null, true)
	if net.session.is_exception() or not await net._open_socket():
		return _fail("could not connect")
	# WHY by path: these name the Net autoload, which is not there yet when
	# this script is compiled.
	var api = load("res://scripts/net/avatar_api.gd")
	var state: Dictionary = await api.state()
	if state.has("error") or net.coins != 100 or net.look != AvatarLook.starter(net.user_id):
		return _fail("a new player has 100 coins and the starter look, got %d %s" % [net.coins, state.get("error", "")])
	var refused: Dictionary = await api.buy("top_space", 400)
	if refused.get("error", "") != "not enough coins":
		return _fail("a piece beyond the coins should be refused, got '%s'" % refused.get("error", ""))
	refused = await api.buy("hat_beanie", 1)
	if refused.get("error", "") != "price changed":
		return _fail("a price the player never saw should be refused, got '%s'" % refused.get("error", ""))
	refused = await api.wear(net.look.merged({"kind": "dinosaur"}, true))
	if refused.get("error", "") != "locked piece":
		return _fail("a level piece should be refused at level 1, got '%s'" % refused.get("error", ""))

	var panel = load("res://scripts/ui/avatar_panel.gd").new()
	root.add_child(panel)
	panel.open()
	await _until(func() -> bool: return not panel.tiles.is_empty())
	panel.show_slot("hat")
	_press(panel, "hat_beanie")
	panel._action.pressed.emit()
	await _until(func() -> bool: return net.coins == 60 and not panel._busy)
	if net.coins != 60 or panel._look["hat"] != "hat_beanie":
		return _fail("buying a beanie should take 40 coins and put it on, got %d coins" % net.coins)
	panel.show_slot("kind")
	_press(panel, "fox")
	panel.close()
	await _until(func() -> bool: return panel._look == panel._saved)
	var wanted: Dictionary = panel._look
	if wanted["kind"] != "fox" or net.look != wanted:
		return _fail("closing the wardrobe saves at once")

	net.look = {}
	net.coins = 0
	await net.get_profile()
	if net.look != wanted or net.coins != 60:
		return _fail("the profile should bring the look and the coins back, got %s, %d" % [net.look, net.coins])
	var account = await net.client.get_account_async(net.session)
	if AvatarLook.from_metadata(account.user.metadata, "") != wanted:
		return _fail("friends read the look from the metadata, got %s" % account.user.metadata)

	if not await net.play_bots(2):
		return _fail("could not start a bot game")
	await _until(func() -> bool: return not net.last_view.is_empty())
	var seats: Array = net.last_view.get("seats", [])
	var me := int(net.last_view.get("you", -1))
	if me < 0 or AvatarLook.of_seat(seats[me]) != wanted:
		return _fail("the table should seat the player as they dressed, got %s" % [seats])
	await net.leave_match()
	print("E2E AVATAR OK")
	quit(0)


func _press(panel: Control, id: String) -> void:
	for t in panel.tiles:
		if t.piece["id"] == id:
			t.pressed.emit()


func _until(done: Callable) -> void:
	var waited := 0.0
	while not done.call() and waited < 10.0:
		await create_timer(0.1).timeout
		waited += 0.1
