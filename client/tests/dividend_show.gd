extends SceneTree
## Dividend day's cut scenes and the standings after it: every kind of shot,
## taps and Skip, results with nothing to show, and the way through the
## real table. No server needed.
## Run: godot --headless --path client --script res://tests/dividend_show.gd

const Rare := preload("res://tests/screenshot_ideas.gd")
const Fixture := preload("res://tests/screenshot_dividends.gd")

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
	create_timer(90.0).timeout.connect(func() -> void:
		print("DIVIDEND SHOW FAILED: timed out")
		quit(1))
	root.get_window().size = Vector2i(720, 1280)
	await process_frame
	await _plan_checks()
	await _run_checks()
	_settle_checks()
	await _tap_checks()
	await _scene_checks()
	_turn_checks()
	_prepare_checks()
	await _table_checks()
	await _late_checks(false)
	await _late_checks(true)
	print("DIVIDEND SHOW OK" if _failures == 0 else "DIVIDEND SHOW FAILED: %d" % _failures)
	quit(0 if _failures == 0 else 1)


## One paying company, one without a majority, one held by a single player.
func _mixed() -> Dictionary:
	return {"companies": [
		{"company": 0, "majority": 1.0, "payments": [{"from": 0.0, "to": 1.0, "coins": 2.0}, {"from": 2.0, "to": 1.0, "coins": 3.0}]},
		{"company": 1, "majority": null, "payments": []},
		{"company": 2, "majority": 0.0, "payments": []},
		{"company": 3, "majority": 0.0, "payments": [{"from": 2.0, "to": 0.0, "coins": 0.0}]}],
		"scores": [{"seat": 0.0, "score": 14.0, "rank": 1.0}, {"seat": 1.0, "score": 14.0, "rank": 1.0}, {"seat": 2.0, "score": 3.0, "rank": 3.0}]}


func _open(result: Dictionary, seats := 3) -> DividendShow:
	var show := DividendShow.new()
	show.setup(result, Fixture.ended(seats)["seats"], 0)
	root.add_child(show)
	await process_frame
	return show


func _plan_checks() -> void:
	var show := await _open(_mixed())
	var kinds := show._shots.map(func(x: Dictionary) -> String: return x["kind"])
	_check(kinds == ["intro", "passed", "tied", "alone", "broke", "finale"], "the shots follow the result, got %s" % [kinds])
	_check(show._shots[1]["total"] == 5, "a passed motion counts every coin paid")
	var solar: Dictionary = Fixture.ended(5)
	var real := await _open(solar["result"], 5)
	for shot in real._shots.filter(func(x: Dictionary) -> bool: return x["kind"] == "passed"):
		_check(shot["side"].all(func(p: Dictionary) -> bool: return p["votes"] == p["coins"] and p["votes"] < real._shares(shot["winner"], shot["company"])), "everyone holds up their shares, the head the most")
	real.queue_free()
	_check(show._shots[5]["winners"] == [0, 1], "a tie has every first place behind the desk")
	# Every shot draws at any moment, in motion and as stills.
	for still in [false, true]:
		show.still = still
		for i in show._shots.size():
			show._start_shot(i)
			for k in 12:
				show._t = float(show._shots[i]["seconds"]) * k / 11.0
				show._pose()
				await process_frame
			if still and show._shots[i]["kind"] != "intro":
				_check(show._word.visible and show._word.modulate.a == 1.0, "a still says what happened (%s)" % show._shots[i]["kind"])
	show.queue_free()
	for empty in [{}, {"companies": [], "scores": []}]:
		var nothing := await _open(empty)
		var done := [false]
		nothing.finished.connect(func() -> void: done[0] = true)
		nothing.play()
		_check(done[0], "a result with nothing to show ends at once")
		nothing.queue_free()


## Left alone, the show runs through every shot with its sounds and ends.
func _run_checks() -> void:
	var show := await _open(_mixed())
	show.sfx = Sfx.new()
	root.add_child(show.sfx)
	var ends := [0]
	show.finished.connect(func() -> void: ends[0] += 1)
	show.play()
	show.set_process(false)
	var order := []
	var steps := 0
	while ends[0] == 0 and steps < 2000:
		if order.is_empty() or order[-1] != show._shots[show._shot]["kind"]:
			order.append(show._shots[show._shot]["kind"])
		show._process(1.0 / 60.0)
		steps += 1
	_check(order == ["intro", "passed", "tied", "alone", "broke", "finale"], "the show runs by itself, got %s" % [order])
	_check(ends[0] == 1, "the show ends by itself")
	var heard: Array = show.sfx.history
	_check(heard == ["turn", "deal", "gavel", "gold", "deal", "place", "deal", "gavel", "deal", "gavel", "fanfare"], "the sounds follow the shots, got %s" % [heard])
	show.sfx.queue_free()
	show.queue_free()
	await process_frame


## A player with less capital than debts pays what they have, as on the server.
func _settle_checks() -> void:
	var owed := {"companies": [
		{"company": 0, "majority": 1, "payments": [{"from": 0, "to": 1, "coins": 3}, {"from": 2, "to": 1, "coins": 1}]},
		{"company": 1, "majority": 2, "payments": [{"from": 0, "to": 2, "coins": 2}]}],
		"scores": [{"seat": 0, "gold": 0}, {"seat": 1, "gold": 3}, {"seat": 2, "gold": 1}]}
	var paid := DividendShow.settled(owed, [3, 9, 9])
	_check(paid[0]["payments"][0]["coins"] == 2 and paid[1]["payments"][0]["coins"] == 1 and paid[0]["payments"][1]["coins"] == 1, "a short payer's coins go round the creditors, got %s" % [paid])
	_check(owed["companies"][0]["payments"][0]["coins"] == 3, "the server's result is left as it was")
	_check(DividendShow.settled(owed, [9, 9, 9]) == owed["companies"], "an outcome that is not the server's is not used")


## Every scene in the turn draws every kind of shot, with few and many players.
func _scene_checks() -> void:
	for id in CutScenes.SCENES:
		for last in [{"result": _mixed(), "seats": Fixture.ended(3)["seats"]}, Rare.crowd()]:
			var show := CutScenes.open(id)
			_check(show != null, "%s opens" % id)
			show.setup(last["result"], last["seats"], 0)
			root.add_child(show)
			await process_frame
			for still in [false, true]:
				show.still = still
				for i in show._shots.size():
					show._start_shot(i)
					_check(show._cues(show._shots[i]).all(func(cue: Array) -> bool: return cue[1] in Sfx.NAMES), "%s has its sounds" % id)
					for k in 2 if still else 6:
						show._t = float(show._shots[i]["seconds"]) * (k + 0.5) / (2.0 if still else 6.0)
						show._pose()
						await process_frame
					if still and show._shots[i].has("company"):
						_shot_checks(show, show._shots[i], id)
			await _way_through(show, id)
	_check(CutScenes.SCENES.size() == 17, "all the picked scenes are in the turn")


## After the still of a shot's outcome: its word shows, and in the drawn
## scenes every payer stands and every coin lands on the screen.
func _shot_checks(show: DividendShow, shot: Dictionary, id: String) -> void:
	_check(show._word.visible and show._word.modulate.a == 1.0, "%s says what happened (%s)" % [id, shot["kind"]])
	var scene := show as IdeaShow
	if scene == null:
		return
	_check(scene._feet.size() == shot["side"].size(), "%s has everyone at the side (%s)" % [id, shot["kind"]])
	var stage := Rect2(0, scene._card_bottom(), scene.size.x, scene._plate_top() - scene._card_bottom())
	for i in scene._feet:
		_check(stage.has_point(scene._feet[i]), "%s has player %d on the screen" % [id, i])
	for k in int(shot["total"]):
		_check(stage.has_point(scene._land(k, shot["total"])), "%s has coin %d land on the screen" % [id, k])
		for i in scene._feet:
			_check(scene._land(k, shot["total"]).distance_to(scene._feet[i]) > 30.0, "%s does not pay a payer" % id)


## Two taps a shot lead to the end, once; Skip after that does nothing.
func _way_through(show: DividendShow, id: String) -> void:
	show.still = false
	var ends := [0]
	show.finished.connect(func() -> void: ends[0] += 1)
	show.play()
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	for i in show._shots.size():
		_check(show._shot == i and ends[0] == 0, "%s goes on with a tap" % id)
		show._t = 1.0
		show._gui_input(tap)
		if i + 1 < show._shots.size():
			show._gui_input(tap)
	show._skip.pressed.emit()
	_check(ends[0] == 1, "%s ends once" % id)
	show.queue_free()
	await process_frame


## All scenes come by before one repeats, also over a restart of the app.
func _turn_checks() -> void:
	var before := FileAccess.get_file_as_bytes(CutScenes.SETTINGS_PATH)
	DirAccess.remove_absolute(CutScenes.SETTINGS_PATH)
	CutScenes._read = false
	var last := ""
	for lap in 5:
		var seen := {}
		for i in CutScenes.SCENES.size():
			# As if the app had been closed after every other game.
			CutScenes._read = i % 2 == 1
			var id := CutScenes._draw()
			_check(id != last, "no scene plays twice in a row")
			last = id
			seen[id] = true
		_check(seen.size() == CutScenes.SCENES.size(), "every scene has its turn")
	for i in 200:
		CutScenes._left = []
		CutScenes._last = "rocket"
		_check(CutScenes._draw() != "rocket", "a new round does not open with the last scene")
	for left in [["gone", "rocket"], "nonsense", ["gone"]]:
		var cfg := ConfigFile.new()
		cfg.set_value("scenes", "left", left)
		cfg.save(CutScenes.SETTINGS_PATH)
		CutScenes._read = false
		_check(CutScenes._draw() in CutScenes.SCENES, "a scene that is gone is passed over")
	DirAccess.remove_absolute(CutScenes.SETTINGS_PATH)
	if not before.is_empty():
		FileAccess.open(CutScenes.SETTINGS_PATH, FileAccess.WRITE).store_buffer(before)
	CutScenes._read = false


## A scene made ready brings its sounds along.
func _prepare_checks() -> void:
	CutScenes.only = "opening_bell"
	Sfx._streams.erase("bell")
	CutScenes.prepare_next()
	CutScenes.prepare_next()
	var show := CutScenes.take_next()
	_check(show is IdeaShow and Sfx.has("bell"), "the scene and its sounds are ready before it plays")
	show.free()


## The game ends while the move before is still on its way. `split`: the last
## view comes only after that move is done, its events before.
func _late_checks(split: bool) -> void:
	CutScenes.only = CutScenes.MEETING
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	table._on_view(Fixture.playing(5))
	await process_frame
	table._on_events(1, [{"type": "took_supply", "seat": 1, "cost": 0}])
	table._on_view(Fixture.playing(5))
	await create_timer(0.1).timeout
	var last := Fixture.ended(5)
	table._on_events(2, [{"type": "hands_revealed", "hands": Fixture.last_hands(5)}, {"type": "game_ended", "result": last["result"]}])
	if split:
		await create_timer(0.6).timeout
		_check(not table._animating and table._show == null, "dividend day waits for the last view")
	table._on_view(last)
	var early := false
	var flew := false
	while table._show == null:
		early = early or table._result_backdrop.visible
		flew = flew or _cards_in(table._board) == 12 + 1
		await process_frame
	_check(table._show._seats[0]["portfolio"].size() == last["seats"][0]["portfolio"].size(), "the show has everybody's last shares")
	_check(flew, "the last hands fly down after the move before them")
	_check(not early and not table._result_backdrop.visible, "the standings do not come up before the cut scene")
	table._show.end.call_deferred()
	await create_timer(0.8).timeout
	_check(table._result_backdrop.visible, "the standings follow the show")
	table.queue_free()
	await process_frame


func _tap_checks() -> void:
	var show := await _open(_mixed())
	var ends := [0]
	show.finished.connect(func() -> void: ends[0] += 1)
	show.play()
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	show._gui_input(tap)
	_check(show._shot == 0, "a tap as a shot begins belongs to the last one")
	show._t = 0.5
	show._gui_input(tap)
	_check(show._shot == 0 and show._shots[0]["seconds"] - show._t <= DividendShow.SHUT_SECONDS, "a tap closes the doors at once")
	show._gui_input(tap)
	_check(show._shot == 1, "a second tap does not wait for the doors")
	for i in range(1, 5):
		show._t = 0.5
		show._gui_input(tap)
		show._gui_input(tap)
		_check(show._shot == i + 1, "two taps lead to the next company")
	show._t = 0.5
	show._gui_input(tap)
	_check(ends[0] == 0, "a tap does not end the show before the crown has landed")
	show._t = 1.0
	show._gui_input(tap)
	_check(ends[0] == 1, "a tap in every shot ends the show once, got %d" % ends[0])
	show.next_shot()
	show._skip.pressed.emit()
	_check(ends[0] == 1, "nothing ends the show twice")
	show.queue_free()
	await process_frame


## The Supply is one of the cards on the board.
func _cards_in(layer: Node) -> int:
	return layer.get_children().filter(func(c: Node) -> bool: return c is CardView).size()


func _table_checks() -> void:
	CutScenes.only = CutScenes.MEETING
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	table._on_view(Fixture.playing(5))
	await process_frame
	var last := Fixture.ended(5)
	last["market"].append({"card": {"id": 21, "company": 3}, "coins": 0})
	table._on_events(1, [{"type": "hands_revealed", "hands": Fixture.last_hands(5)}, {"type": "game_ended", "result": last["result"]}])
	table._on_view(last)
	_check(table._me_view.data["bronze"] == 7 and table._me_view.data["gold"] == 0, "the capital stays as it was while the shares are revealed")
	_check(table._hand_cards.is_empty() and table._board.hands.is_empty() and _cards_in(table._fx_layer) == 3 and _cards_in(table._board) == 12 + 1, "every last share leaves its hand at once")
	_check(CutScenes._ready_id == CutScenes.MEETING, "the scene is made ready before the game ends")
	_check(table._market_row.get_child_count() == 2, "a share sold with the last play lies in the Market")
	_check(table._leave_button.text == "Leave" and not table._forfeit_overlay.visible, "a finished game cannot be forfeited")
	var began := Time.get_ticks_msec()
	while table._show == null:
		await process_frame
	# The limit is loose for a busy machine; the plan is not.
	_check(table.FLY_TIME + 2 * table.REVEAL_STEP + table.REVEAL_TIME < 1.0 and Time.get_ticks_msec() - began < 3000, "the cut scene comes within a second, took %d ms" % (Time.get_ticks_msec() - began))
	_check(table._board.portfolios.map(func(x: Dictionary) -> int: return x["stacks"].reduce(func(sum: int, st: Array) -> int: return sum + st[1], 0)) == [1, 2, 3, 4].map(func(i: int) -> int: return last["seats"][i]["portfolio"].size()) and _cards_in(table._portfolio_layer) == last["seats"][0]["portfolio"].size(), "the last shares are laid out before the show")
	_check(_cards_in(table._fx_layer) == 0 and _cards_in(table._board) == 1, "no share is left in the air")
	_check(not table._result_backdrop.visible, "the standings wait for the cut scene")
	# A view that comes again (a reconnect) and a resize leave the show alone.
	table._on_view(last)
	table._on_resized()
	_check(not table._result_backdrop.visible and table._show != null, "a repeated view does not cut the show short")
	await create_timer(0.3).timeout
	var show: DividendShow = table._show
	show._skip.pressed.emit()
	while not table._result_backdrop.visible:
		await process_frame
	var center: Control = table._result_panel.get_parent()
	_check(center.offset_top > 100.0, "the standings start below the screen")
	table._result_leave.pressed.emit()
	_check(not table._leaving, "a tap left over from the show does not leave the game")
	await create_timer(0.7).timeout
	_check(center.offset_top == 0.0 and center.offset_bottom == 0.0, "the standings come to rest in place")
	_check(not is_instance_valid(show), "the show is gone once the standings are up")
	_check(table._me_view.data["gold"] == last["seats"][0]["gold"], "the table shows the capital after the dividends")
	_check(is_equal_approx(table._result_backdrop.color.a, 0.72), "the shade behind the standings is back")
	_check(table._board.visible and table._bar.visible and table._seats_layer.visible, "the table is back under the standings")
	# The next game's dividend day on the same table.
	table._on_view(Fixture.playing(5))
	await process_frame
	_check(not table._result_backdrop.visible, "the next game takes the standings down")
	table._on_error("join failed")
	_check(table._notice.visible, "errors show again in the next game")
	last = Fixture.ended(5)
	# Maya was down to 1 coin and owes more; the server pays what is there.
	var poor := _short_payer(table, last)
	table._on_events(2, [{"type": "game_ended", "result": last["result"]}])
	table._on_view(last)
	table._on_view(last.duplicate(true))
	table._on_error("join failed")
	_check(not table._notice.visible, "no error covers dividend day")
	while table._show == null:
		await process_frame
	_check(table._show._shots.filter(func(x: Dictionary) -> bool: return x.has("company")).reduce(func(sum: int, x: Dictionary) -> int: return sum + x["total"], 0) == poor, "the show pays what was paid, also when the last view comes twice")
	table._show.end.call_deferred()
	await create_timer(0.8).timeout
	_check(table._result_backdrop.visible and is_equal_approx(table._result_backdrop.color.a, 0.72) and center.offset_top == 0.0, "a second dividend day ends the same way")
	table._on_view(last.duplicate(true))
	var said := 0
	for line in table._result_label.text.split("\n"):
		said += int(line.get_slice(" ", line.get_slice_count(" ") - 1))
	_check(said == poor, "the standings keep to what was paid, got %d of %d" % [said, poor])
	table.queue_free()
	await process_frame


## Leaves seat 2 with a single coin before the end, and settles `last` as the
## server would. Returns the coins paid in all.
func _short_payer(table, last: Dictionary) -> int:
	table.view["seats"][2]["bronze"] = 1
	var owes := 0
	var first := -1
	for div in last["result"]["companies"]:
		for p in div["payments"]:
			if p["from"] == 2:
				owes += p["coins"]
				if first < 0 or p["to"] < first:
					first = p["to"]
	_check(owes > 1, "the fixture has seat 2 owe more than it has")
	for div in last["result"]["companies"]:
		for p in div["payments"]:
			if p["from"] == 2:
				last["result"]["scores"][p["to"]]["gold"] -= p["coins"]
	last["result"]["scores"][first]["gold"] += 1
	return last["result"]["scores"].reduce(func(sum: int, sc: Dictionary) -> int: return sum + sc["gold"], 0)
