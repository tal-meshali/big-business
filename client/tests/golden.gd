## Replays the server's recorded games (shared/golden/, see its README)
## through the app's GDScript rules engine and bot, and fails on the first
## difference in each recording. This is what keeps the offline engine
## (client/scripts/game/engine) playing exactly like the server.
## Run: godot --headless --path client --script res://tests/golden.gd
extends SceneTree

const CHECKPOINT := 7
const FLAKY_CYCLE := 5
const FLAKY_TIMEOUTS := 3

var dir := ""
var fails := 0
var checks := 0


func _init() -> void:
	dir = ProjectSettings.globalize_path("res://").path_join("../shared/golden").simplify_path()
	var started := Time.get_ticks_msec()
	var index = _load("index.json")
	if not (index is Dictionary and index.get("games") is Array and not index["games"].is_empty()):
		_fail("index.json", "no games listed")
		_finish()
		return
	for file in index["games"]:
		_replay_game(file)
	_replay_dividends(index["dividends"])
	_replay_bot_cases(index["botCases"])
	print("golden: %d checks in %d ms" % [checks, Time.get_ticks_msec() - started])
	if checks == 0:
		_fail("golden", "nothing was checked")
	_finish()


func _finish() -> void:
	if fails > 0:
		print("GOLDEN FAILED: %d recording(s) differ" % fails)
		quit(1)
	else:
		print("GOLDEN OK")
		quit(0)


## Reads a recording, with every whole number as an int (JSON numbers parse
## as floats in Godot, the engine works in ints).
func _load(file: String) -> Variant:
	var text := FileAccess.get_file_as_string(dir.path_join(file))
	if text.is_empty():
		_fail(file, "missing or empty at %s" % dir.path_join(file))
		return null
	var data = JSON.parse_string(text)
	if data == null:
		_fail(file, "not valid JSON")
		return null
	return _ints(data)


static func _ints(v: Variant) -> Variant:
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		var out := []
		for x in v:
			out.append(_ints(x))
		return out
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _ints(v[k])
		return out
	return v


func _fail(where: String, what: String) -> void:
	fails += 1
	push_error("golden: %s: %s" % [where, what])
	print("FAIL %s: %s" % [where, what])


## First difference between two values, as "path: want != got", or "".
static func _diff(want: Variant, got: Variant, path: String) -> String:
	if want is Dictionary and got is Dictionary:
		var keys := {}
		for k in want:
			keys[k] = true
		for k in got:
			keys[k] = true
		var sorted := keys.keys()
		sorted.sort()
		for k in sorted:
			if not want.has(k) or not got.has(k):
				return "%s.%s: %s != %s" % [path, k, JSON.stringify(want.get(k, "<missing>")), JSON.stringify(got.get(k, "<missing>"))]
			var d := _diff(want[k], got[k], "%s.%s" % [path, k])
			if d != "":
				return d
		return ""
	if want is Array and got is Array:
		if want.size() != got.size():
			return "%s: %d items != %d items" % [path, want.size(), got.size()]
		for i in want.size():
			var d := _diff(want[i], got[i], "%s[%d]" % [path, i])
			if d != "":
				return d
		return ""
	# WHY strict types: the recordings hold only whole numbers, read as ints,
	# so an engine that starts returning 3.0 for 3 fails here.
	var same: bool = typeof(want) == typeof(got) and want == got
	return "" if same else "%s: %s != %s" % [path, JSON.stringify(want), JSON.stringify(got)]


## Compares, and records a failure for this recording; true when equal.
func _check(where: String, want: Variant, got: Variant) -> bool:
	checks += 1
	var d := _diff(want, got, where)
	if d == "":
		return true
	_fail(where.get_slice(".", 0), d)
	return false


static func summarize(state: Dictionary) -> Dictionary:
	var seats := []
	for s in state["seats"]:
		seats.append([s["bronze"], s["gold"], s["autoMoves"], s["hand"].size(), s["portfolio"].size()])
	var market := []
	for m in state["market"]:
		market.append(m["coins"])
	return {"active": state["active"], "phase": state["phase"], "turn": state["turn"], "seq": state["seq"],
		"tookCompany": state["tookCompany"], "deadline": state["deadline"], "supply": state["supply"].size(),
		"seats": seats, "market": market, "tokens": state["tokens"].duplicate()}


func _replay_game(file: String) -> void:
	var g = _load(file)
	if g == null:
		return
	var name: String = g["spec"]["name"]
	var spec: Dictionary = g["spec"]
	var state := Rules.create_game(g["seats"], spec["seed"], {"stepSeconds": spec["stepSeconds"]}, spec["clockStart"])
	if not _check(name + ".start", g["start"], state):
		return
	var policy_by_id := {}
	for i in g["seats"].size():
		policy_by_id[g["seats"][i]["id"]] = spec["policies"][i]
	var bot_rng := RulesRng.new(spec["botSeed"])
	var steps: Array = g["steps"]
	for s in steps:
		var at := "%s.steps[%d]" % [name, int(s["n"]) - 1]
		var seat: int = state["active"]
		var view := RulesView.player_view(state, seat)
		var ok := _check(at + ".seat", s["seat"], seat)
		ok = ok and _check(at + ".legal", s["legal"], view["legal"])
		ok = ok and _check(at + ".drawCost", s["drawCost"], view["drawCost"])
		if ok and s.has("view"):
			ok = _check(at + ".view", s["view"], view)
		var draws := [0]
		var bot := RulesBot.bot_action(state, func() -> float:
			draws[0] += 1
			return bot_rng.next())
		ok = ok and _check(at + ".bot", s["bot"], bot)
		ok = ok and _check(at + ".botDraws", s["botDraws"], draws[0])
		var auto := RulesAuto.auto_action(state, 0.0)
		ok = ok and _check(at + ".auto", s["auto"], auto)
		# The move each policy makes (shared/golden/README.md, seat policies).
		var policy: String = policy_by_id[state["seats"][seat]["id"]]
		var own_turn := floori(float(state["turn"] - 1) / state["seats"].size())
		var times_out := policy == "timeout" or (policy == "flaky" and own_turn % FLAKY_CYCLE < FLAKY_TIMEOUTS)
		var action: Dictionary = auto if (policy == "auto" or times_out) else bot
		ok = ok and _check(at + ".action", s["action"], action)
		ok = ok and _check(at + ".auto_move", s["auto_move"], times_out)
		if not ok:
			return
		var before := var_to_str(state) if s.has("state") else ""
		# WHY float card ids: the offline host gets actions back from JSON
		# (as floats), and the engine must accept them as the server does.
		var sent := action.duplicate()
		if sent.has("cardId"):
			sent["cardId"] = float(sent["cardId"])
		var result := Rules.apply_action(state, seat, sent, s["now"], times_out)
		if before != "" and var_to_str(state) != before:
			_fail(name, "%s: apply_action changed its input state" % at)
			return
		if result.has("error"):
			_fail(name, "%s: %s" % [at, result["error"]])
			return
		state = result["state"]
		ok = _check(at + ".events", s["events"], result["events"])
		ok = ok and _check(at + ".after", s["after"], summarize(state))
		if ok and s.has("state"):
			ok = _check(at + ".state", s["state"], state)
			ok = ok and _check(at + ".spectator", s["spectator"], RulesView.player_view(state, null))
			var seat_views := []
			for i in state["seats"].size():
				seat_views.append(RulesView.player_view(state, i))
			ok = ok and _check(at + ".seatViews", s.get("seatViews"), seat_views)
		var should_checkpoint: bool = int(s["n"]) % CHECKPOINT == 0 or state["phase"] == "ended"
		ok = ok and _check(at + " has a checkpoint", should_checkpoint, s.has("state"))
		if not ok:
			return
	if state["phase"] != "ended":
		_fail(name, "the recording ends before the game does")
		return
	var end_views := []
	for i in state["seats"].size():
		end_views.append(RulesView.player_view(state, i))
	end_views.append(RulesView.player_view(state, null))
	_check(name + ".endViews", g["endViews"], end_views)


func _replay_dividends(file: String) -> void:
	var cases = _load(file)
	if cases == null:
		return
	for i in cases.size():
		var c: Dictionary = cases[i]
		var seats := []
		for s in c["seats"]:
			seats.append({"hand": [], "portfolio": s["portfolio"], "bronze": s["bronze"], "gold": s["gold"]})
		var state := {"seats": seats, "tokens": [null, null, null, null, null, null]}
		var result := Rules.compute_dividends(state)
		var after := []
		for s in seats:
			after.append({"bronze": s["bronze"], "gold": s["gold"]})
		if not _check("dividends[%d].result" % i, c["result"], result):
			return
		if not _check("dividends[%d].after" % i, c["after"], after):
			return


func _replay_bot_cases(file: String) -> void:
	var cases = _load(file)
	if cases == null:
		return
	for i in cases.size():
		var c: Dictionary = cases[i]
		var at := "botCases[%d]" % i
		var state: Dictionary = c["state"]
		var view := RulesView.player_view(state, state["active"])
		var rng := RulesRng.new(c["rngSeed"])
		var draws := [0]
		var bot := RulesBot.bot_action_from_view(view, func() -> float:
			draws[0] += 1
			return rng.next())
		var ok := _check(at + ".legal", c["legal"], view["legal"])
		ok = ok and _check(at + ".drawCost", c["drawCost"], view["drawCost"])
		ok = ok and _check(at + ".bot", c["bot"], bot)
		ok = ok and _check(at + ".botDraws", c["botDraws"], draws[0])
		ok = ok and _check(at + ".auto", c["auto"], RulesAuto.auto_action(state, 0.0))
		if not ok:
			return
