extends SceneTree
## Run with godot --headless --path client --script res://tests/fields.gd.
## Text boxes light up while typed in, and a dropdown opens, picks and closes.
## With an output folder after `--` (needs a display) it also saves pictures.

var failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [args[0], name])


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	SheetMotion.instant = true
	root.get_window().size = Vector2i(720, 1560)
	root.size = Vector2i(720, 1560)
	# A new install opens on the welcome screen, which would cover the lobby.
	root.get_node("Net").welcomed = true
	var lobby = load("res://scenes/main.tscn").instantiate()
	root.add_child(lobby)
	await process_frame
	lobby._name_prompt.visible = false

	# A text box.
	lobby._join_sheet.visible = true
	await create_timer(0.1).timeout
	var edit: LineEdit = lobby._code_edit
	_check(edit.get_theme_stylebox("normal") is SlotBox, "A text box is a slot")
	var before := edit.get_global_rect()
	edit.grab_focus()
	await create_timer(0.3).timeout
	_check(is_equal_approx(edit.get_meta(SlotBox.LIGHT), 1.0), "Typing lights the frame")
	_check(edit.get_global_rect() == before, "Lighting up must not move the box")
	edit.release_focus()
	await create_timer(0.4).timeout
	_check(is_equal_approx(edit.get_meta(SlotBox.LIGHT), 0.0), "Leaving it puts the light out")
	lobby._join_sheet.visible = false
	# The edge of a longer box is part of it.
	var long := TextEdit.new()
	var slot := SlotBox.frame_for(long)
	slot.position = Vector2(100, 200)
	slot.size = Vector2(400, 200)
	lobby.add_child(slot)
	await create_timer(0.1).timeout
	await _tap(Vector2(112, 300))
	_check(long.has_focus(), "A tap on the edge types")
	slot.queue_free()

	# A dropdown.
	var clubs = lobby._clubs_panel
	clubs.visible = true
	clubs.apply_state({"club": null, "league": [], "max": 30}, {"clubs": []})
	await create_timer(0.3).timeout
	var drop := Dropdown.new(["Bold", "Bright", "Steady", "Swift", "Golden", "Silver", "Lucky", "Clever",
		"Brave", "Quiet", "Northern", "Southern", "Eastern", "Western", "Rising", "Grand"] as Array[String])
	clubs._content.add_child(drop)
	clubs._content.move_child(drop, 1)
	await create_timer(0.1).timeout
	var picks := []
	drop.item_selected.connect(func(i: int) -> void: picks.append(i))
	await _tap(drop.get_global_rect().get_center())
	await create_timer(0.4).timeout
	_check(drop.is_open(), "A tap opens the list")
	_check(SheetMotion.over == drop, "The sheet leaves touches to the list")
	await _shot("dropdown_open")
	var list: Rect2 = drop._panel.get_global_rect()
	_check(root.get_visible_rect().encloses(list), "The list fits the screen, got %s" % list)
	# Android's back closes the list and leaves the sheet.
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await create_timer(0.3).timeout
	_check(not drop.is_open() and clubs.visible, "Back closes the list only")
	# A row picks.
	await _tap(drop.get_global_rect().get_center())
	await create_timer(0.4).timeout
	var row: Button = drop._scroll.get_child(0).get_child(2)
	await _tap(row.get_global_rect().get_center())
	await create_timer(0.3).timeout
	_check(drop.selected == 2 and drop.text == drop.options[2], "A row picks its word")
	_check(picks == [2], "Picked once, got %s" % [picks])
	_check(not drop.is_open() and SheetMotion.over == null, "Picking closes the list")
	# The last word opens in view, and a tap elsewhere changes nothing.
	drop.select(drop.options.size() - 1)
	await _tap(drop.get_global_rect().get_center())
	await create_timer(0.4).timeout
	var last: Control = drop._scroll.get_child(0).get_child(drop.selected)
	_check(drop._panel.get_global_rect().encloses(last.get_global_rect()), "The picked word is in view")
	await _shot("dropdown_last")
	await _tap(Vector2(360, 1300))
	await create_timer(0.3).timeout
	_check(not drop.is_open() and drop.selected == drop.options.size() - 1 and clubs.visible, "A tap elsewhere closes it")
	# The second tap of a double tap on a word presses nothing behind it.
	var stray := []
	for b in clubs._content.find_children("*", "Button", true, false):
		b.pressed.connect(func() -> void: stray.append(b.text))
	drop.select(0)
	await _tap(drop.get_global_rect().get_center())
	await create_timer(0.3).timeout
	stray.clear()
	var fourth: Vector2 = drop._scroll.get_child(0).get_child(4).get_global_rect().get_center()
	await _tap(fourth)
	await create_timer(0.12).timeout
	await _tap(fourth)
	await create_timer(0.4).timeout
	_check(drop.selected == 4 and stray.is_empty(), "A double tap only picks, pressed %s" % [stray])
	_check(drop.get_child_count() == 0, "The list is gone after a pick")
	# A keyboard opens, moves and picks.
	await create_timer(0.1).timeout
	drop.grab_focus()
	await _key(KEY_ENTER)
	await create_timer(0.3).timeout
	_check(drop.is_open(), "Enter opens the list")
	await _key(KEY_DOWN)
	await _shot("dropdown_keys")
	await _key(KEY_ENTER)
	await create_timer(0.5).timeout
	_check(drop.selected == 5 and drop.has_focus() and not drop.is_open(), "Down and Enter pick the next word, got %d" % drop.selected)
	# Opened while the sheet still rises, the list stands where the key ends up.
	SheetMotion.close(clubs)
	await create_timer(0.3).timeout
	SheetMotion.instant = false
	SheetMotion.open(clubs)
	await create_timer(0.12).timeout
	_check(SheetMotion.shift_of(drop) > 1.0, "The sheet is still rising")
	drop.button_pressed = true
	await create_timer(1.2).timeout
	_check(absf(drop._panel.position.y - drop.get_global_rect().end.y - UiTheme.dp(4)) < 2.0, "The list stands at its key")
	drop.close_list()
	await create_timer(0.2).timeout
	SheetMotion.instant = true
	# Closing the sheet takes the list along.
	await _tap(drop.get_global_rect().get_center())
	await create_timer(0.3).timeout
	SheetMotion.close(clubs)
	await create_timer(0.3).timeout
	_check(not drop.is_open() and SheetMotion.over == null, "The list goes with its sheet")
	lobby.queue_free()
	await process_frame
	print("Field failures: ", failures)
	quit(1 if failures else 0)
