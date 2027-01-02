extends SceneTree
## A first launch without a server, headless: every line of play of the
## tutorial's deal is won by the learner (TutorialDeal), then the welcome
## screen's button opens the table, the coach leads through the first two
## turns with only its own moves possible, and dividend day leads home.
## Run: godot --headless --path client --script res://tests/e2e_tutorial.gd
## WHY no server: the tutorial is played on the phone, whatever the network.

const SPEED := 20.0
## Least lead over the second player in any line: a clear win.
const MIN_LEAD := 4

var _net: Node
var _saved: Array = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_net = root.get_node("Net")
	_saved = [_net.server_address(), _net.welcomed, _net.named]
	if not _check_every_line():
		return
	_net.local_overrides = {"speed": SPEED}
	Engine.time_scale = 4.0
	# Nothing listens on port 9, so every sign-in fails fast.
	_net.set_server_address("127.0.0.1:9")
	_net.welcomed = false
	_net.named = false
	change_scene_to_file("res://scenes/main.tscn")
	if not await _until(func() -> bool: return current_scene != null and current_scene.name == "Main", 5.0):
		return _fail("the lobby did not open")
	var welcome: WelcomeScreen = current_scene._welcome
	if welcome == null or not welcome.is_visible_in_tree():
		return _fail("a first launch should open on the welcome screen")
	welcome._play.pressed.emit()
	if not await _until(func() -> bool: return current_scene != null and current_scene.name == "Table" and not current_scene.view.is_empty(), 5.0):
		return _fail("Deal me in should open the table with no server")
	var table: Control = current_scene
	if _net.welcomed:
		return _fail("an app closed in the middle of the first game should offer it again")
	var coach: Coach = table.coach
	if coach == null:
		return _fail("the tutorial should have its coach")
	if not await _until(coach.is_touring, 2.0):
		return _fail("the coach should open with its tour")
	for i in Coach.TOUR.size():
		if String(coach._step.get("id")) != Coach.TOUR[i]["id"]:
			return _fail("line %d of the tour should be %s, got %s" % [i, Coach.TOUR[i]["id"], coach._step])
		coach.go_on()
	# The first turns: what the coach asks for is the only move there is.
	var moves := [["take_market", Coach.KEEP_COMPANY], ["play_portfolio", Coach.KEEP_COMPANY], ["take_supply", -1], ["play_market", Coach.SELL_COMPANY]]
	var ids := ["take_market", "keep", "draw", "sell"]
	for i in moves.size():
		if not await _until(_my_move.bind(table), 20.0):
			return _fail("never got to coached move %d" % i)
		if coach._step.get("id") != ids[i]:
			return _fail("coached move %d should show %s, got %s" % [i, ids[i], coach._step])
		var open := _open_moves(table)
		if open.is_empty() or open.any(func(m: Array) -> bool: return m != moves[i]):
			return _fail("coached move %d should be %s only, got %s" % [i, moves[i], open])
		var looks := _looks_wrong(table, moves[i])
		if looks != "":
			return _fail("coached move %d: %s" % [i, looks])
		_play(table, moves[i])
		if not await _until(func() -> bool: return not _my_move(table), 5.0):
			return _fail("coached move %d was not played" % i)
	# The last turn is free: play the first move there is, twice.
	for i in 2:
		if not await _until(_my_move.bind(table), 20.0):
			return _fail("never got to the last turn")
		if _open_moves(table).size() < 2:
			return _fail("the last turn should be a choice, got %s" % [_open_moves(table)])
		_play(table, _open_moves(table)[0])
		await _until(func() -> bool: return not _my_move(table), 5.0)
	for id in ["lead", "token", "new_lead", "bot_paid", "last_take", "last_play"]:
		if not coach.seen.has(id):
			return _fail("the coach never said %s, only %s" % [id, coach.seen.keys()])
	if not await _until(func() -> bool: return table._result_backdrop.visible, 90.0):
		return _fail("the standings should show at the end")
	if coach.visible or not table._result_continue.visible or table._result_again.visible or table._result_leave.visible:
		return _fail("the standings should lead on with Continue alone")
	table._on_result_continue()
	if not await _until(func() -> bool: return current_scene != null and current_scene.name == "Main", 5.0):
		return _fail("Continue should go home")
	var lobby: Control = current_scene
	if not _net.tutorial_won or not _net.welcomed or lobby._welcome != null or _net.tutorial_mode:
		return _fail("home after a win, with no second welcome: won %s" % _net.tutorial_won)
	# The server's answer that the account has no name brings the name step.
	lobby._ask_name_if_new({"username": "xQz", "named": false})
	if not lobby._name_prompt.is_open() or lobby._name_prompt._title.text != lobby.WON_GREETING:
		return _fail("the name step should greet the winner, got '%s'" % lobby._name_prompt._title.text)
	_restore()
	print("E2E TUTORIAL OK")
	quit(0)


## Plays every line the coach leaves open against the tutorial's bots.
func _check_every_line() -> bool:
	var coach := Coach.new()
	var state := TutorialDeal.make([{"id": "me", "name": "You", "isBot": false}, {"id": "b0", "name": "Ivy", "isBot": true}, {"id": "b1", "name": "Avi", "isBot": true}])
	var ids := {}
	for zone in [state["supply"], state["removed"], state["market"].map(func(m: Dictionary) -> Dictionary: return m["card"])] \
			+ state["seats"].map(func(s: Dictionary) -> Array: return s["hand"] + s["portfolio"]):
		for card in zone:
			ids[card["id"]] = true
	var out := {"lines": 0, "lead": 999, "turns": {}, "keep_lines": 0}
	_walk(state, coach, out)
	coach.free()
	print("tutorial: %s" % out)
	if ids.size() != 45:
		_fail("the deal should hold each of the 45 shares once, got %d" % ids.size())
		return false
	if out["keep_lines"] < 1:
		_fail("taking the last Market share should bring the line that asks for no sale")
		return false
	if out["lines"] < 2 or out["lead"] < MIN_LEAD or out["turns"].keys() != [3]:
		_fail("the learner should win every line by %d or more in three turns" % MIN_LEAD)
		return false
	return true


func _walk(state: Dictionary, coach: Coach, out: Dictionary) -> void:
	while state["phase"] != "ended" and state["active"] != 0:
		state = Rules.apply_action(state, state["active"], RulesAuto.auto_action(state, 0.0))["state"]
	if state["phase"] == "ended":
		var scores := {}
		for sc in state["result"]["scores"]:
			scores[sc["seat"]] = sc["score"]
		out["lines"] += 1
		out["lead"] = mini(out["lead"], scores[0] - maxi(scores[1], scores[2]))
		return
	var view := RulesView.player_view(state, 0)
	var turn := coach.my_turn(view)
	if turn == Coach.COACHED_TURNS + 1 and state["phase"] == "take":
		out["turns"][turn] = true
	elif turn > Coach.COACHED_TURNS + 1:
		out["turns"][turn] = true
	var asked := coach.restriction(view)
	if turn <= Coach.COACHED_TURNS and asked.is_empty():
		out["lead"] = -999
		return
	# The last line must be one the rules let the learner follow.
	if turn > Coach.COACHED_TURNS and state["phase"] == "play":
		out["keep_lines"] += 0 if Coach.can_sell_spare(view) else 1
		var led := Companies.tokens_of(view["seats"][0])
		if not view["seats"][0]["hand"].any(func(c: Dictionary) -> bool: return led.has(int(c["company"]))):
			out["lead"] = -999
	for action in Rules.legal_actions(state, 0):
		if _asked_for(asked, action, state):
			_walk(Rules.apply_action(state, 0, action)["state"], coach, out)


func _asked_for(asked: Dictionary, action: Dictionary, state: Dictionary) -> bool:
	if asked.is_empty():
		return true
	var types := {"supply": "take_supply", "market_coins": "take_market", "portfolio": "play_portfolio", "market": "play_market"}
	if action["type"] != types[asked.get("take", asked.get("play"))]:
		return false
	if not asked.has("company"):
		return true
	var cards: Array = state["seats"][0]["hand"] + state["market"].map(func(m: Dictionary) -> Dictionary: return m["card"])
	return cards.any(func(c: Dictionary) -> bool: return c["id"] == action["cardId"] and c["company"] == asked["company"])


func _my_move(table: Control) -> bool:
	return not table._animating and table._pending_events.is_empty() and table._is_my_turn() and not table.view.get("legal", []).is_empty()


## What the table lets the player do now: [type, company], company -1 for a draw.
func _open_moves(table: Control) -> Array:
	var out := []
	for a in table.view.get("legal", []):
		var id := int(a.get("cardId", -1))
		if table._allowed(a["type"], id):
			out.append([a["type"], table._company_in_play(id) if id >= 0 else -1])
	return out


## What the table shows must match the one move it takes: "" or what does not.
func _looks_wrong(table: Control, move: Array) -> String:
	if table._prompt.text != String(table._restriction["hint"]):
		return "the prompt should give the coach's reason, got '%s'" % table._prompt.text
	if table.view["phase"] == "take":
		if table._draw_button.disabled != (move[0] != "take_supply"):
			return "Draw should be on only when drawing is the move"
		for cv in table._market_row.get_children():
			if cv is CardView and cv.selectable != (move[0] == "take_market" and cv.company == move[1]):
				return "Market share %d of company %d looks wrong" % [cv.card_id, cv.company]
		return ""
	for cv in table._hand_cards:
		if cv.selectable != (cv.company == move[1]):
			return "hand share %d of company %d looks wrong" % [cv.card_id, cv.company]
		if cv.company == move[1]:
			table._on_hand_card_pressed(cv.card_id)
	var wrong: bool = table._keep_button.disabled == (move[0] == "play_portfolio") or table._sell_button.disabled == (move[0] == "play_market")
	table._on_cancel_pressed()
	return "Keep and Sell should follow the coach" if wrong else ""


func _play(table: Control, move: Array) -> void:
	for a in table.view["legal"]:
		var id := int(a.get("cardId", -1))
		if a["type"] != move[0] or (id >= 0 and table._company_in_play(id) != move[1]):
			continue
		match move[0]:
			"take_supply":
				table._on_draw_pressed()
			"take_market":
				table._on_market_card_pressed(id)
			_:
				table._on_hand_card_pressed(id)
				if move[0] == "play_market":
					table._on_sell_pressed()
				else:
					table._on_keep_pressed()
		return


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _restore() -> void:
	Engine.time_scale = 1.0
	_net.set_server_address(_saved[0])
	_net.welcomed = _saved[1]
	_net.named = _saved[2]
	_net.save_settings()


func _fail(why: String) -> void:
	_restore()
	print("E2E TUTORIAL FAILED: ", why)
	quit(1)
