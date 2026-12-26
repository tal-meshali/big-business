## The Founder and Designer sheets on a phone:
## - a finger drag that starts on any share, swatch, logo, button or plate
##   reaches the sheet's scroll (only text fields, sliders and the crop
##   boxes keep the touch);
## - the company Name box can be emptied to the last letter;
## - switching company while typing lets go of the Name box (the phone
##   keyboard would keep the old name, and deletes would do nothing);
## - PicturePicker reads PNG, JPEG and WebP by their first bytes, also from
##   a path with no extension (Android's content:// addresses), and with two
##   pickers on the one iOS plugin only the one that asked gets the picture.
## Run: godot --headless --path client --script res://tests/picture_sheets.gd
extends SceneTree

var fails := 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _scroll_of(n: Node) -> ScrollContainer:
	while n != null and not (n is ScrollContainer):
		n = n.get_parent()
	return n


## Controls under `scroll` that would swallow a drag meant for it.
func _blockers(scroll: ScrollContainer, n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Control and c.mouse_filter == Control.MOUSE_FILTER_STOP and not TouchScroll.keeps_touch(c, scroll):
			out.append(str(c.get_class(), " ", c.name))
		_blockers(scroll, c, out)


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	root.push_input(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)
	await process_frame


func _run() -> void:
	root.get_window().size = Vector2i(720, 1280)
	await process_frame
	var fp = load("res://scripts/ui/founder_panel.gd").new()
	fp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(fp)
	fp.apply_state({"enabled": true, "owned": true, "companies": [null, null, null, null, null, null], "active": false, "uploadBlocker": ""})
	fp.select_company(0)
	await process_frame
	var sc := _scroll_of(fp._name_edit)
	var stops := []
	_blockers(sc, sc, stops)
	_check(stops.is_empty(), "Founder: nothing in the sheet swallows a drag %s" % [stops])
	_check(TouchScroll.keeps_touch(fp._name_edit, sc), "Founder: the Name box keeps its touch")
	_check(sc.scroll_deadzone >= 8, "Founder: a tap that wobbles a little stays a tap (deadzone %d)" % sc.scroll_deadzone)

	# Emptying the Name box with backspace, down to nothing.
	var edit: LineEdit = fp._name_edit
	edit.grab_focus()
	edit.caret_column = edit.text.length()
	for i in edit.text.length():
		await _key(KEY_BACKSPACE)
	_check(edit.text == "" and fp.draft["name"] == "", "Founder: the last letter of the name can be deleted")
	_check(fp._save_button.disabled, "Founder: an empty name cannot be saved")
	edit.grab_focus()
	fp.select_company(3)
	_check(not edit.has_focus() and edit.caret_column == edit.text.length(),
			"Founder: picking another share while typing lets go of the Name box")
	fp.queue_free()

	var dp = load("res://scripts/ui/designer_panel.gd").new()
	dp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dp)
	# The parts list is built from state after the sheet is in the tree.
	var empty_deck := {"back": null, "backStatus": null, "art": [null, null, null, null, null, null], "artStatus": [null, null, null, null, null, null]}
	dp.apply_state({"enabled": true, "owned": true, "slots": 3, "blocker": "", "decks": [empty_deck, empty_deck, empty_deck], "active": 0})
	await process_frame
	var dsc := _scroll_of(dp._preview)
	stops = []
	_blockers(dsc, dsc, stops)
	_check(stops.is_empty(), "Designer: nothing in the sheet swallows a drag %s" % [stops])
	_check(dp._parts_list.get_child_count() > 0, "Designer: the parts list was built (so the check above covers it)")
	dp.queue_free()

	# Pictures by their first bytes.
	var img := Image.create(8, 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.6, 0.4, 0.5))
	for kind in ["png", "jpg", "webp"]:
		var bytes: PackedByteArray = img.save_png_to_buffer() if kind == "png" else (img.save_jpg_to_buffer() if kind == "jpg" else img.save_webp_to_buffer())
		var got := PicturePicker.decode(bytes)
		_check(got != null and got.get_width() == 8 and got.get_height() == 6, "PicturePicker reads %s" % kind)
	_check(PicturePicker.decode("not a picture at all".to_utf8_buffer()) == null, "PicturePicker refuses other files")
	var path := OS.get_user_data_dir().path_join("picked_no_extension")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(img.save_png_to_buffer())
	f.close()
	var from_file := PicturePicker.load_image(path)
	_check(from_file != null and from_file.get_width() == 8, "PicturePicker reads a path with no extension")
	DirAccess.remove_absolute(path)

	await _two_pickers(img)

	print("PICTURE SHEETS " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)


## A stand-in for the iOS plugin: answers `pick` later, like Photos does.
class FakePlugin extends Object:
	signal picked(path: String)
	signal failed(reason: String)
	signal cancelled
	var asked := 0
	func pick(_max_side: int) -> void:
		asked += 1


func _two_pickers(img: Image) -> void:
	var fake := FakePlugin.new()
	Engine.register_singleton(PicturePicker.IOS_SINGLETON, fake)
	var a := PicturePicker.new()
	var b := PicturePicker.new()
	root.add_child(a)
	root.add_child(b)
	var got := {"a": 0, "b": 0}
	a.picked.connect(func(_i: Image) -> void: got["a"] += 1)
	b.picked.connect(func(_i: Image) -> void: got["b"] += 1)
	var path := OS.get_user_data_dir().path_join("ios_pick.png")
	img.save_png(path)
	# A asks and never hears back (a lost answer); then B asks.
	a.open("A")
	b.open("B")
	fake.picked.emit(path)
	_check(got["a"] == 0 and got["b"] == 1 and fake.asked == 2,
			"PicturePicker: only the sheet that asked gets the iOS picture %s" % [got])
	_check(not FileAccess.file_exists(path), "PicturePicker: the iOS copy is removed once read")
	Engine.unregister_singleton(PicturePicker.IOS_SINGLETON)
	a.queue_free()
	b.queue_free()
	fake.free()
