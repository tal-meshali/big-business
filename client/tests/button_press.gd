extends SceneTree
## Run with godot --headless --path client --script res://tests/button_press.gd.
## Raised buttons go down on touch, come back up, and never move the control.

var failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.global_position = at
	e.pressed = down
	root.push_input(e, true)


func _depth(b: BaseButton) -> float:
	return b.get_meta(ButtonPress.META)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	UiTheme._reduce = false
	UiTheme._reduce_checked_ms = Time.get_ticks_msec() + 3600000
	var host := Control.new()
	host.theme = UiTheme.get_theme()
	host.size = Vector2(600, 600)
	root.add_child(host)
	for kind in ["", "primary", "ghost", "big", "green", "danger"]:
		var b := UiTheme.button("Go", 24, 80, kind)
		b.position = Vector2(100, 100)
		b.size = Vector2(200, 90)
		host.add_child(b)
		var presses := []
		b.pressed.connect(func() -> void: presses.append(1))
		await process_frame
		await process_frame
		_check(ButtonPress.travel(b) >= 8.0, "%s should have depth, got %s" % [kind, ButtonPress.travel(b)])
		var rect := b.get_global_rect()
		_touch(rect.get_center(), true)
		await create_timer(0.12).timeout
		_check(_depth(b) == 1.0, "%s should be down while held, got %s" % [kind, _depth(b)])
		_check(b.get_global_rect() == rect, "the press must not move the control")
		_touch(rect.get_center(), false)
		await create_timer(0.35).timeout
		_check(is_zero_approx(_depth(b)), "%s should come back up, got %s" % [kind, _depth(b)])
		_check(presses.size() == 1, "one press, got %d" % presses.size())
		b.free()

	var pick := UiTheme.button("Pick", 24, 80)
	pick.toggle_mode = true
	host.add_child(pick)
	await process_frame
	pick.set_pressed_no_signal(true)
	await create_timer(0.1).timeout
	_check(is_equal_approx(_depth(pick), 0.6), "a picked button stays down, got %s" % _depth(pick))
	pick.set_pressed_no_signal(false)
	await create_timer(0.1).timeout
	_check(is_zero_approx(_depth(pick)), "and rises when another is picked, got %s" % _depth(pick))
	pick.free()

	UiTheme._reduce = true
	var calm := UiTheme.button("Calm", 24, 80)
	calm.position = Vector2(100, 100)
	calm.size = Vector2(200, 90)
	host.add_child(calm)
	await process_frame
	_touch(Vector2(200, 145), true)
	_check(_depth(calm) == 1.0, "reduced motion: down at once")
	_touch(Vector2(200, 145), false)
	_check(_depth(calm) == 0.0, "reduced motion: up at once")
	host.free()
	print("BUTTON PRESS ", "FAILED: %d" % failures if failures else "OK")
	quit(1 if failures else 0)
