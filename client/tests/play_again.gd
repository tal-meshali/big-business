extends SceneTree
## Play again starts the same kind of game: a bot game starts at once with as
## many bots as before, and an online game shows its wait for players.
## Needs a running Nakama at 127.0.0.1:7350 (the CI e2e job starts one).
## Run: godot --headless --path client --script res://tests/play_again.gd

const BOTS := 4

var _net: Node
var _table: Control


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# A script error stops only _run: end the test rather than hang.
	create_timer(60.0).timeout.connect(_fail.bind("timed out"))
	_net = root.get_node("Net")
	# WHY the whole address: reconnect.gd runs before this in CI and leaves
	# its proxy's port in the saved settings.
	_net.set_server_address("127.0.0.1:7350")
	# A refusal (the server allows 12 new games a minute) names itself.
	_net.server_error.connect(func(m: String) -> void: print("server error: ", m))
	if not await _net.connect_to_server():
		return _fail("could not connect")

	# A bot game, brought to its end by a made-up last view.
	if not await _net.play_bots(BOTS) or not await _until(func() -> bool: return not _net.last_view.is_empty(), 10.0):
		return _fail("the first bot game never started")
	_table = load("res://scenes/table.tscn").instantiate()
	root.add_child(_table)
	await process_frame
	_end_game()
	var first_match: String = _net.match_id
	var began := Time.get_ticks_msec()
	_table._on_play_again()
	if not _table._wait_overlay.visible or _table._result_backdrop.visible:
		return _fail("Play again should swap the result for the wait at once")
	if not await _until(_playing, 5.0):
		return _fail("a bot game should start again within 5 s")
	print("bot game again after %d ms" % (Time.get_ticks_msec() - began))
	if _net.match_id == first_match or not _net.bots_game or _table.view["seats"].size() != BOTS + 1:
		return _fail("Play again should seat %d bots again, got %d seats" % [BOTS, _table.view["seats"].size()])
	if not await _until(func() -> bool: return not _table._wait_overlay.visible, 2.0):
		return _fail("the wait should clear once the game is there")

	# Backing out while the join is on its way leaves no seat behind.
	# WHY from a bot game: it always gets a new match, while the server's list
	# of open games lags and can offer the one just left.
	var asked: String = _net._joining_id
	_net.play_again()
	if not await _until(func() -> bool: return _net._joining_id != asked, 5.0):
		return _fail("Play again never asked to join")
	_net.leave_match()
	await create_timer(1.5).timeout
	if not _net.match_id.is_empty():
		return _fail("a game the player backed out of must not seat them")
	if _net.bots_game:
		return _fail("a game the player backed out of must not count as the current one")

	# A reconnect putting the player back at the finished game must not stop
	# their Play again.
	if not await _net.play_bots(BOTS):
		return _fail("a bot game to reconnect to")
	var finished: String = _net.match_id
	_net._joining_id = ""
	_net._try_reconnect()
	if not await _until(func() -> bool: return _net._joining_id == finished, 10.0):
		return _fail("the reconnect never rejoined")
	if not await _net.play_again() or _net.match_id == finished or not _net.bots_game:
		return _fail("Play again during a reconnect should still start the next game")

	# The tutorial leads on to a bot game, not to a wait for players.
	_net.bots_game = false
	_net.tutorial_mode = true
	_end_game()
	_table._on_play_again()
	if not await _until(_playing, 5.0) or not await _until(func() -> bool: return _net.bots_game, 2.0):
		return _fail("Play again after the tutorial should start a bot game")
	if _net.tutorial_mode or _table.view["seats"].size() != BOTS + 1:
		return _fail("the game after the tutorial should be a real one with %d bots" % BOTS)

	# An online game waits for players: it says so and can be cut short.
	await _net.leave_match()
	if not await _net.quick_play():
		return _fail("quick play")
	_end_game()
	_table._on_play_again()
	if not await _until(func() -> bool: return _table._wait_label.text.contains("Starting in"), 5.0):
		return _fail("the wait for players should count down, got '%s'" % _table._wait_label.text)
	print("online wait: ", _table._wait_label.text.replace("\n", " "))
	_table._render()
	if _table._result_backdrop.visible:
		return _fail("a resize while waiting must not bring the old result back")
	if not _table._wait_start.is_visible_in_tree():
		return _fail("the wait for players should offer Start with bots")
	_table._show_reconnect("Connection lost. Reconnecting", false)
	if _table._wait_panel.is_visible_in_tree():
		return _fail("Reconnecting should stand alone, not on top of the wait")
	_table._on_reconnected()
	if not _table._wait_start.is_visible_in_tree():
		return _fail("the wait should be back after a reconnect")
	_table._wait_start.pressed.emit()
	if not await _until(_playing, 5.0):
		return _fail("Start with bots should start the game")
	if _net.bots_game:
		return _fail("an online game filled with bots is still an online game")
	await _net.leave_match()
	print("PLAY AGAIN OK")
	quit(0)


func _playing() -> bool:
	return _table.view.get("phase") != "ended"


func _end_game() -> void:
	var v: Dictionary = _table.view.duplicate(true)
	v["phase"] = "ended"
	v["startsInMs"] = 0
	v["legal"] = []
	v["result"] = {"scores": [], "companies": []}
	_table._on_view(v)


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _fail(why: String) -> void:
	print("PLAY AGAIN FAILED: ", why)
	quit(1)
