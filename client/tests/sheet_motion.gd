extends SceneTree
## The pop-ups' slide and pull (sheet_motion.gd), the Android dock's slide
## (dock_slide.gd) and the tab strip's pill, driven with real touches:
##   godot --headless --path client --script res://tests/sheet_motion.gd

var _failures := 0
var _lobby: Control


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		push_error(what)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _button(at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.canceled = canceled
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _move(from: Vector2, to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - from
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


## A finger from `from` to `to` in `seconds`. `rest` holds it still at the
## end, so the lift is not a flick.
func _drag(from: Vector2, to: Vector2, seconds := 0.2, rest := true, lift := true) -> void:
	_button(from, true)
	var steps := 12
	var last := from
	for i in steps:
		var next := from.lerp(to, float(i + 1) / steps)
		_move(last, next)
		last = next
		await _wait(seconds / steps)
	if rest:
		await _wait(0.12)
	if lift:
		_button(to, false)
		await process_frame


## Answers for the system's setting, whatever this computer has.
func _reduce(on: bool) -> void:
	UiTheme._reduce = on
	UiTheme._reduce_checked_ms = Time.get_ticks_msec() + 1000000


func _open(root_sheet: Control) -> SheetMotion:
	SheetMotion.open(root_sheet)
	await _wait(0.7)
	return SheetMotion.of(root_sheet)


func _run() -> void:
	root.size = Vector2i(720, 1560)
	Sfx.load_settings()
	_reduce(false)
	_lobby = load("res://scenes/main.tscn").instantiate()
	_lobby.keyboard_override = 0.0
	root.add_child(_lobby)
	await _wait(0.2)
	await _slides()
	await _pulls()
	await _lists()
	await _guards()
	await _android_back()
	await _reduced()
	await _dock()
	await _strip()
	_lobby.queue_free()
	await process_frame
	print("SHEET MOTION FAILED: %d" % _failures if _failures > 0 else "Sheet motion test OK")
	quit(1 if _failures > 0 else 0)


## Up from the bottom edge, down again, and caught in between.
func _slides() -> void:
	var sheet: Control = _lobby._more_sheet
	SheetMotion.open(sheet)
	var m := SheetMotion.of(sheet)
	var tall := sheet.get_viewport_rect().size.y
	await process_frame
	await process_frame
	_check(m._card.get_global_rect().position.y > tall - 200, "a sheet starts at the bottom edge, was at %s" % m._card.get_global_rect())
	var highest := INF
	var last := INF
	for i in 25:
		await _wait(0.02)
		_check(m._shift <= last + 0.5, "an opening sheet only goes up")
		last = m._shift
		highest = minf(highest, m._shift)
	await _wait(0.3)
	_check(absf(m._shift) < 0.01 and highest > -1.0, "a sheet lands without passing its place")
	var place := m._card.get_global_rect()
	SheetMotion.close(sheet)
	_check(sheet.visible, "a closing sheet stays until it has left")
	await _wait(0.06)
	_check(m._shift > 0.0, "a sheet closes downwards")
	SheetMotion.open(sheet)
	await _wait(0.7)
	_check(sheet.visible and m._card.get_global_rect().is_equal_approx(place), "a sheet opened again on its way out returns")
	SheetMotion.close(sheet)
	await _wait(0.6)
	_check(not sheet.visible and m._shift == 0.0, "a closed sheet is hidden, and rests in its place")


func _pulls() -> void:
	var sheet: Control = _lobby._more_sheet
	var m := await _open(sheet)
	var top := m._card.get_global_rect().position + Vector2(m._card.size.x / 2.0, UiTheme.dp(16))
	# Under the finger, one to one.
	await _drag(top, top + Vector2(0, 100), 0.2, true, false)
	_check(absf(m._shift - 100.0) <= UiTheme.dp(8) + 12.0 and m._shift > 60.0, "the sheet follows the finger, moved %s of 100" % m._shift)
	_button(top + Vector2(0, 100), false)
	await _wait(0.6)
	_check(sheet.visible and absf(m._shift) < 0.5, "a short pull goes back")
	# Up: it gives a little, and no more.
	await _drag(top, top - Vector2(0, 200), 0.2, true, false)
	_check(m._shift <= 0.0 and m._shift > -40.0, "a sheet does not follow a pull upwards (%s)" % m._shift)
	_button(top - Vector2(0, 200), false)
	await _wait(0.5)
	# Down 30, then well past the top: rubber band.
	_button(top, true)
	_move(top, top + Vector2(0, 40))
	_move(top + Vector2(0, 40), top - Vector2(0, 160))
	_check(m._shift < 0.0 and m._shift > -40.0, "past its place the sheet gives a little (%s)" % m._shift)
	await _wait(0.1)
	_button(top - Vector2(0, 160), false)
	await _wait(0.6)
	_check(sheet.visible and absf(m._shift) < 0.5, "and returns")
	# A flick closes however short.
	await _drag(top, top + Vector2(0, 130), 0.06, false)
	await _wait(0.6)
	_check(not sheet.visible, "a flick down closes")
	# A long, slow pull closes too, and the lobby works again.
	m = await _open(sheet)
	await _drag(top, top + Vector2(0, m._travel() * 0.6))
	await _wait(0.6)
	_check(not sheet.visible, "a long pull closes")
	# A system gesture that takes the touch must not close the sheet.
	m = await _open(sheet)
	await _drag(top, top + Vector2(0, m._travel() * 0.6), 0.2, true, false)
	_button(top + Vector2(0, m._travel() * 0.6), false, true)
	await _wait(0.6)
	_check(sheet.visible, "a cancelled touch leaves the sheet open")
	# Starting on a button pulls the sheet and does not press the button.
	var row: Button = sheet.find_children("*", "Button", true, false)[0]
	var pressed := [0]
	row.pressed.connect(func() -> void: pressed[0] += 1)
	var at := row.get_global_rect().get_center()
	await _drag(at, at + Vector2(0, 70))
	await _wait(0.5)
	_check(pressed[0] == 0 and sheet.visible, "a pull from a button does not press it")
	_check(not _lobby._feedback_sheet.visible, "and opens nothing")
	SheetMotion.close(sheet)
	await _wait(0.6)


## A list keeps its own scrolling until it is back at its top.
func _lists() -> void:
	var rows := []
	for i in 10:
		rows.append({"rank": i + 1, "name": "P%d" % i, "score": 10, "wins": 1, "userId": "u%d" % i})
	var sheet: Control = _lobby._season_sheet
	SheetMotion.open(sheet)
	_lobby._show_board_rows(rows, "")
	await _wait(0.7)
	var m := SheetMotion.of(sheet)
	var scroll: ScrollContainer = _lobby._board_scroll
	var at := scroll.get_global_rect().get_center()
	scroll.custom_minimum_size.y = 300
	await process_frame
	scroll.scroll_vertical = 60
	at = scroll.get_global_rect().get_center()
	_check(scroll.scroll_vertical > 0, "the test's list scrolls")
	await _drag(at, at + Vector2(0, 90), 0.2, true, false)
	_check(m._shift == 0.0, "a scrolled list keeps the drag")
	_button(at + Vector2(0, 90), false)
	await _wait(0.1)
	scroll.scroll_vertical = 0
	await _drag(at, at + Vector2(0, 90), 0.2, true, false)
	_check(m._shift > 50.0, "at its top the list hands the drag to the sheet")
	_button(at + Vector2(0, 90), false)
	await _wait(0.6)
	SheetMotion.close(sheet)
	await _wait(0.6)


## What must not slip away: the first name, an open edit, the sheet below.
func _guards() -> void:
	var prompt = _lobby._name_prompt
	prompt.open("", true)
	await _wait(0.7)
	var m := SheetMotion.of(prompt)
	var at: Vector2 = prompt._title.get_global_rect().get_center()
	await _drag(at, at + Vector2(0, 500), 0.1, false)
	await _wait(0.4)
	_check(prompt.visible and m._shift == 0.0, "the first name cannot be pulled away")
	prompt._close()
	await _wait(0.6)
	prompt.open("Tal", false)
	await _wait(0.7)
	at = prompt._title.get_global_rect().get_center()
	await _drag(at, at + Vector2(0, 500), 0.1, false)
	await _wait(0.6)
	_check(not prompt.visible and not prompt.is_open(), "a change of name can be")
	var shop = _lobby._shop_panel
	await _open(shop)
	await _open(shop.stats_panel)
	at = shop.stats_panel.get_global_rect().position + Vector2(300, 40)
	await _drag(at, at + Vector2(0, 300), 0.08, false)
	await _wait(0.7)
	_check(shop.visible and not shop.stats_panel.visible, "only the top sheet is pulled away")
	SheetMotion.close(shop)
	await _wait(0.6)
	_check(not shop.visible, "the shop closes")


func _android_back() -> void:
	var sheet: Control = _lobby._more_sheet
	await _open(sheet)
	_check(not quit_on_go_back, "back does not leave the game while a sheet is up")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _wait(0.6)
	_check(not sheet.visible and quit_on_go_back, "back closes the sheet, and leaves the game after")


func _reduced() -> void:
	_reduce(true)
	var sheet: Control = _lobby._more_sheet
	SheetMotion.open(sheet)
	var m := SheetMotion.of(sheet)
	await process_frame
	await process_frame
	_check(m._shift == 0.0, "with reduced motion the sheet does not slide")
	await _wait(0.4)
	_check(is_equal_approx(sheet.modulate.a, 1.0), "it fades in")
	SheetMotion.close(sheet)
	await _wait(0.05)
	_check(m._shift == 0.0, "and out")
	await _wait(0.3)
	_check(not sheet.visible, "to hidden")
	_reduce(false)


func _dock() -> void:
	var dock: DockSlide = _lobby.find_children("*", "DockSlide", true, false)[0]
	var tabs := dock._shown()
	var opened: Array[String] = []
	for t: IconTile in tabs:
		t.disabled = false
		for c in t.pressed.get_connections():
			t.pressed.disconnect(c["callable"])
		t.pressed.connect(func() -> void: opened.append(t.caption))
	var first: Vector2 = tabs[0].get_global_rect().get_center()
	var end: Vector2 = tabs[-1].get_global_rect().get_center()
	await _drag(first, end, 0.3, true, false)
	_check(opened.is_empty(), "nothing opens while the finger is down")
	_check(tabs[-1].lit and not tabs[0].lit, "the tab under the finger is lit")
	_button(end, false)
	_check(opened == [tabs[-1].caption], "lifting opens the tab under the finger, got %s" % [opened])
	opened.clear()
	await _drag(first, first - Vector2(0, 300))
	_check(opened.is_empty(), "lifting off the bar opens nothing")
	await _drag(first, first, 0.05, false)
	_check(opened == [tabs[0].caption], "a tap opens its tab, got %s" % [opened])


func _strip() -> void:
	var quests = _lobby._quests_panel
	await _open(quests)
	var strip: TabStrip = quests.find_children("*", "TabStrip", true, false)[0]
	var a := strip.get_global_transform() * strip.tab_rect(0).get_center()
	var b := strip.get_global_transform() * strip.tab_rect(1).get_center()
	await _drag(a, b, 0.2, true, false)
	_check(strip.current == 0 and strip._pill_at > 0.7, "the pill follows the finger; the page waits")
	_button(b, false)
	await _wait(0.4)
	_check(strip.current == 1 and is_equal_approx(strip._pill_at, 1.0), "lifting picks the nearest tab")
	SheetMotion.close(quests)
	await _wait(0.6)
