extends SceneTree
## Dividend day's cut scene and the standings after it: every kind of shot,
## taps and Skip, results with nothing to show, and the way through the
## real table. No server needed.
## Run: godot --headless --path client --script res://tests/dividend_show.gd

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
	await _tap_checks()
	await _table_checks()
	print("DIVIDEND SHOW OK" if _failures == 0 else "DIVIDEND SHOW FAILED: %d" % _failures)
	quit(0 if _failures == 0 else 1)


## One paying company, one without a majority, one held by a single player.
func _mixed() -> Dictionary:
	return {"companies": [
		{"company": 0, "majority": 1.0, "payments": [{"from": 0.0, "to": 1.0, "coins": 2.0}, {"from": 2.0, "to": 1.0, "coins": 12.0}]},
		{"company": 1, "majority": null, "payments": []},
		{"company": 2, "majority": 0.0, "payments": []}],
		"scores": [{"seat": 0.0, "score": 14.0, "rank": 1.0}, {"seat": 1.0, "score": 14.0, "rank": 1.0}, {"seat": 2.0, "score": 3.0, "rank": 3.0}]}


func _open(result: Dictionary, seats := 3) -> DividendShow:
	var show := DividendShow.new()
	show.setup(result, Fixture.ended(seats)["seats"], 0, {})
	root.add_child(show)
	await process_frame
	return show


func _plan_checks() -> void:
	var show := await _open(_mixed())
	var kinds := show._shots.map(func(x: Dictionary) -> String: return x["kind"])
	_check(kinds == ["intro", "strike", "gutter", "alone", "finale"], "the shots follow the result, got %s" % [kinds])
	_check(show._shots[1]["total"] == 14, "a strike counts every coin owed")
	_check(show._shots[4]["winners"] == [0, 1], "a tie has every first place on the heap")
	# Every shot draws at any moment, in motion and as stills.
	for still in [false, true]:
		show.still = still
		for i in show._shots.size():
			show._start_shot(i)
			for k in 12:
				show._t = float(show._shots[i]["seconds"]) * k / 11.0
				show._pose_word()
				show._stage.queue_redraw()
				await process_frame
	show.queue_free()
	for empty in [{}, {"companies": [], "scores": []}]:
		var nothing := await _open(empty)
		var done := [false]
		nothing.finished.connect(func() -> void: done[0] = true)
		nothing.play()
		_check(done[0], "a result with nothing to show ends at once")
		nothing.queue_free()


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
	for i in 5:
		show._t = 0.5
		show._gui_input(tap)
	_check(ends[0] == 1, "a tap in every shot ends the show once, got %d" % ends[0])
	show.next_shot()
	show._skip.pressed.emit()
	_check(ends[0] == 1, "nothing ends the show twice")
	show.queue_free()
	await process_frame


func _table_checks() -> void:
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	table._on_view(Fixture.playing(5))
	await process_frame
	var last := Fixture.ended(5)
	table._on_events(1, [{"type": "hands_revealed"}, {"type": "game_ended", "result": last["result"]}])
	table._on_view(last)
	_check(table._me_view.data["bronze"] == 7 and table._me_view.data["gold"] == 0, "the capital stays as it was while the shares are revealed")
	while table._show == null:
		await process_frame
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
	table.queue_free()
	await process_frame
