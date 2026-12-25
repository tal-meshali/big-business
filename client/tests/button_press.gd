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


func _slide(from: Vector2, to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = to
	e.global_position = to
	e.relative = to - from
	root.push_input(e, true)


func _depth(b: BaseButton) -> float:
	return b.get_meta(GlossBox.DEPTH)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	ReducedMotion._on = false
	ReducedMotion._checked_ms = Time.get_ticks_msec() + 3600000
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

	var b := UiTheme.button("Hold", 24, 80)
	b.position = Vector2(100, 100)
	b.size = Vector2(200, 90)
	host.add_child(b)
	await process_frame
	var fired := []
	b.pressed.connect(func() -> void:
		fired.append(1)
		b.disabled = true)
	_touch(Vector2(200, 145), true)
	await create_timer(0.12).timeout
	_slide(Vector2(200, 145), Vector2(200, 500))
	await create_timer(0.35).timeout
	_check(is_zero_approx(_depth(b)), "sliding off lets the key up, got %s" % _depth(b))
	_slide(Vector2(200, 500), Vector2(200, 145))
	await create_timer(0.12).timeout
	_check(_depth(b) == 1.0, "and sliding back presses it again, got %s" % _depth(b))
	b.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
	await create_timer(0.35).timeout
	_check(is_zero_approx(_depth(b)), "a scroll lets the key up, got %s" % _depth(b))
	_touch(Vector2(200, 145), false)
	_check(fired.is_empty(), "a scrolled press is not a tap")
	await create_timer(0.3).timeout
	_touch(Vector2(200, 145), true)
	await create_timer(0.1).timeout
	_touch(Vector2(200, 145), false)
	await process_frame
	await process_frame
	_check(fired.size() == 1 and not b.has_meta(ButtonPress._TWEEN), "a button that turns itself off lies still")
	b.disabled = false
	await create_timer(0.35).timeout
	_check(is_zero_approx(_depth(b)), "and rises when it can be used again, got %s" % _depth(b))
	b.free()

	var pick := UiTheme.button("Pick", 24, 80)
	pick.toggle_mode = true
	host.add_child(pick)
	await process_frame
	pick.set_pressed_no_signal(true)
	await create_timer(0.35).timeout
	_check(is_equal_approx(_depth(pick), 0.6), "a picked button stays down, got %s" % _depth(pick))
	pick.set_pressed_no_signal(false)
	await create_timer(0.35).timeout
	_check(is_zero_approx(_depth(pick)), "and rises when another is picked, got %s" % _depth(pick))
	pick.free()

	ReducedMotion._on = true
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
