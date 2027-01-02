extends SceneTree
## Offline play with no server (docs/design/offline-play.md slice 3): the
## lobby that cannot reach a server keeps Bots on and says games are
## practice; a bot game then runs on the phone through the real table scene
## to Dividend day, with the practice note in place of an earnings report;
## Play again deals another offline game; a player who keeps timing out is
## handed to a bot and gets the seat back by playing; leaving goes home.
## Run: godot --headless --path client --script res://tests/offline_game.gd

const BOTS := 3
## How many times faster the bots think here.
const SPEED := 30.0
const LOGO_HASH := "abababababababababababababababababababababababababababababababab"

var _net: Node
var _saved: Array = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# A script error stops only _run: end the test rather than hang.
	create_timer(180.0, true, false, true).timeout.connect(_fail.bind("timed out"))
	_net = root.get_node("Net")
	# A new install opens on the welcome screen, which would cover the lobby.
	_net.welcomed = true
	# WHY: the lobby saves the address and the bot count; a developer's
	# own settings come back when the test ends (_restore).
	_saved = [_net.server_address(), _net.bot_count]
	_net.local_overrides = {"speed": SPEED}
	# The table's animations too: the bots are sped up apart.
	Engine.time_scale = 4.0
	# Nothing listens on port 9, so every sign-in fails fast.
	_net.set_server_address("127.0.0.1:9")
	change_scene_to_file("res://scenes/main.tscn")
	if not await _until(func() -> bool: return current_scene != null and current_scene.name == "Main", 5.0):
		return _fail("the lobby did not open")
	var lobby: Control = current_scene
	if not await _until(func() -> bool: return _net.unreachable and not lobby._bots_button.disabled, 20.0):
		return _fail("with no server, Bots should stay on (unreachable=%s)" % _net.unreachable)
	if not lobby._offline_note.visible:
		return _fail("the lobby should say offline games are practice")
	if not lobby._buttons[0].disabled:
		return _fail("PLAY needs a server and should stay off")
	lobby._open_bots_sheet()
	if lobby._bots_hint.text != lobby.BOTS_HINT_OFFLINE:
		return _fail("the bots sheet should say the game plays on the phone")
	if lobby._bot_buttons.any(func(b: Button) -> bool: return b.disabled):
		return _fail("every table size should be on offline")
	var views: Array = []
	var errors: Array = []
	_net.server_error.connect(func(m: String) -> void: errors.append(m))
	# A move sent during the countdown is refused as the server refuses it.
	_net.view_updated.connect(func(view: Dictionary) -> void:
		views.append(view)
		if views.size() == 1:
			_net.send_action({"type": "take_supply"}))
	# The look the server last sent with the profile (rpc_profile.ts tableLook).
	var custom := {"name": "Rocket Mail", "color": "teal", "logo": "rocket", "picture": LOGO_HASH}
	_net._save_profile({"tableLook": {"owner": _net.user_id, "back": null, "art": [null, null, null, null, null, null],
		"companies": [null, null, custom, null, null, null]}}, "someone" if _net.user_id.is_empty() else _net.user_id)
	var logo := Image.create(192, 192, false, Image.FORMAT_RGB8)
	CardArt.add_art(LOGO_HASH, Marshalls.raw_to_base64(CardArt.encode(logo)))
	lobby._on_play_bots(BOTS)
	if not await _until(_on_table, 5.0):
		return _fail("an offline bot game should open the table")
	if Companies.name_of(2) != "Rocket Mail" or Companies.picture_of(2) == null or Companies.name_of(1) != "Pinecone Foods":
		return _fail("an offline bot game should show the player's own companies, got %s" % Companies.name_of(2))
	var table: Control = current_scene
	var v: Dictionary = views[0]
	var you := int(v["you"])
	if v["seats"].size() != BOTS + 1 or v["seats"][you]["id"] != LocalMatch.PLAYER_ID or v["seats"][you]["isBot"]:
		return _fail("expected %d seats with the player at 'you', got %s" % [BOTS + 1, v["seats"]])
	if not v["legal"].is_empty() or float(v.get("startsInMs", 0)) <= 0:
		return _fail("the first view should count down with no moves")
	if not (v["seats"][0]["bronze"] is float):
		return _fail("views should carry floats like a server's JSON")
	if _net.is_connected_to_server() or not _net.match_id.is_empty():
		return _fail("an offline game has no server match")

	if not await _until(func() -> bool: return not errors.is_empty(), 3.0) or errors[0] != "the game has not started yet":
		return _fail("a move in the countdown should be refused, got %s" % [errors])
	errors.clear()
	# The lobby's retries going on in the background leave the game alone.
	_net.reconnecting.emit(1)
	_net.connection_failed.emit("Could not reach the server.")
	_net.reconnected.emit()
	if table._reconnect_overlay.visible:
		return _fail("an offline game should never show Reconnecting")
	if table._leave_button.text != "Leave":
		return _fail("offline, Leave should leave rather than forfeit")
	var turns := await _play_to_end(table)
	if turns < 0:
		return _fail("the offline game never reached Dividend day")
	if table._reconnect_overlay.visible:
		return _fail("an offline game should never show Reconnecting")
	if not errors.is_empty():
		return _fail("moves were refused: %s" % [errors])
	# The table animates the last moves and the dividends before the standings.
	if not await _until(func() -> bool: return table._result_backdrop.visible, 60.0):
		return _fail("the standings should show at the end")
	if not table._result_away.visible or table._result_away.text != table.PRACTICE_TEXT:
		return _fail("the standings should carry the practice note")
	if table._result_continue.visible or not table._result_again.visible:
		return _fail("no earnings report offline: Play again should lead")
	print("offline game ended after %d of my turns" % turns)

	# Play again: another offline game at the same table size.
	# WHY the id: the first game's node is freed once it is left.
	var first: int = _net.local_game.get_instance_id()
	# A short turn timer, so a deal that seats the player first still
	# reaches a bot's turn soon (the pause check below waits for one).
	_net.local_overrides = {"speed": SPEED, "step_seconds": 1}
	table._on_play_again()
	if not await _until(func() -> bool: return _net.local_game != null and _net.local_game.get_instance_id() != first and not table.view.is_empty() and table.view.get("phase") != "ended", 3.0):
		return _fail("Play again should deal a new offline game")
	if table.view["seats"].size() != BOTS + 1 or not _net.bots_game:
		return _fail("Play again should keep %d bots" % BOTS)
	if not await _until(func() -> bool: return not table._wait_overlay.visible, 3.0):
		return _fail("the wait should clear once the new game is there")

	# Time in the background does not count: every clock moves on by it.
	# On a bot's turn once play is on, so a move would come if it could.
	var bot_turn := func() -> bool:
		var bv: Dictionary = _net.last_view
		return float(bv.get("startsInMs", 1)) == 0.0 and not bv.get("seats", []).is_empty() and bv["seats"][int(bv["active"])]["isBot"]
	if not await _until(bot_turn, 20.0):
		return _fail("never reached a bot's turn to pause on")
	var lm: LocalMatch = _net.local_game
	var bot_at: int = lm._bot_act_at
	var deadline := int(lm.game["deadline"])
	var seq := int(lm.game["seq"])
	lm._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await create_timer(0.6, true, false, true).timeout
	if int(lm.game["seq"]) != seq:
		return _fail("nothing should move while the app is in the background")
	lm._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	if lm._bot_act_at - bot_at < 500 or (deadline > 0 and int(lm.game["deadline"]) - deadline < 500):
		return _fail("a pause should push the bots and the turn timer back")

	# Leaving goes home and ends the game on the phone.
	table._on_leave()
	if not await _until(func() -> bool: return current_scene != null and current_scene.name == "Main", 5.0):
		return _fail("Leave should go back to the lobby")
	if _net.is_local_game():
		return _fail("leaving should end the offline game")

	# Timeouts: three missed turns hand the seat to a bot, one move takes it back.
	lobby = current_scene
	if not await _until(func() -> bool: return not lobby._bots_button.disabled, 5.0):
		return _fail("back home with no server, Bots should be on at once")
	_net.local_overrides = {"speed": SPEED, "step_seconds": 1}
	lobby._on_play_bots(2)
	if not await _until(_on_table, 5.0):
		return _fail("the second offline game should open the table")
	if not await _until(func() -> bool: return _seat_is_bot(), 30.0):
		return _fail("three missed turns should hand the seat to a bot")
	errors.clear()
	var take_back := func() -> bool:
		if _seat_is_bot() and _my_turn():
			_net.send_action(_net.last_view["legal"][0])
		return not _seat_is_bot()
	if not await _until(take_back, 15.0):
		return _fail("a move of the player's own should take the seat back")
	if not errors.is_empty():
		return _fail("taking the seat back should not be refused: %s" % [errors])
	current_scene._on_leave()
	if not await _until(func() -> bool: return current_scene != null and current_scene.name == "Main", 5.0):
		return _fail("Leave should go back to the lobby again")
	if not _net.last_view.is_empty():
		return _fail("leaving should forget the game's view")
	print("OFFLINE GAME OK")
	_restore()
	quit(0)


## Plays the player's turns with the first legal move until the end;
## returns how many it played, or -1 if it never ended.
func _play_to_end(_table: Control) -> int:
	var acted := -1
	var mine := 0
	var end := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < end:
		await process_frame
		# WHY the host's view, not the table's: the table animates each
		# move first, and moves are queued in order anyway.
		var v: Dictionary = _net.last_view
		if v.get("phase") == "ended":
			return mine
		if int(v.get("active", -1)) != int(v.get("you", -2)) or int(v.get("seq", 0)) == acted:
			continue
		var legal: Array = v.get("legal", [])
		if legal.is_empty():
			continue
		acted = int(v["seq"])
		mine += 1
		_net.send_action(legal[mine % legal.size()])
	return -1


func _on_table() -> bool:
	return current_scene != null and current_scene.name == "Table" and not current_scene.view.is_empty()


func _seat_is_bot() -> bool:
	var you := int(_net.last_view.get("you", -1))
	return you >= 0 and _net.last_view["seats"][you]["isBot"]


func _my_turn() -> bool:
	return int(_net.last_view.get("active", -1)) == int(_net.last_view.get("you", -2)) and not _net.last_view.get("legal", []).is_empty()


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _fail(why: String) -> void:
	print("OFFLINE GAME FAILED: ", why)
	_restore()
	quit(1)


func _restore() -> void:
	if _saved.is_empty():
		return
	_net.set_server_address(_saved[0])
	_net.bot_count = _saved[1]
	_net.save_settings()
	_net.forget_profile()
	DirAccess.remove_absolute("%s/%s.webp" % [CardArt.CACHE_DIR, LOGO_HASH])
