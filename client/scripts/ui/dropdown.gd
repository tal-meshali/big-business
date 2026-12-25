class_name Dropdown
extends Button
## Picks one word from a list. Closed it is a raised key like the other
## buttons, with an arrow on a cream disc. A tap presses it in and the list
## comes out of it: rows on a cream panel, the picked one a gold key. A tap
## on a row picks it; a tap elsewhere, or Android's back, closes the list.
##
## On an iPhone (iOS 17.4 and later) the key opens Apple's own menu instead,
## in the system's look (ios/photo_picker/src/pick_menu.mm).

signal item_selected(index: int)

## Rows in view before the list scrolls. The half shows there are more.
const ROWS := 5.5
const OPEN := 0.16
const CLOSE := 0.1

var options: Array[String] = []
var selected := -1

var _layer: CanvasLayer
var _panel: PanelContainer
var _scroll: ScrollContainer
var _turn := 0.0
var _tween: Tween
var _panel_tween: Tween
## After a pick the screen takes no taps for this long: the second tap of a
## double tap would press what the list covered, "Start club" among them.
const PICK_GUARD := 0.3
var _picked := false
## Apple's menu is open.
var _native := false


func _init(words: Array[String] = []) -> void:
	options = words
	toggle_mode = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	clip_text = true
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	# On the lift, so a drag that starts here scrolls or pulls instead.
	action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	custom_minimum_size = Vector2(0, UiTheme.dp(48))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_font_override("font", UiTheme.ui_font())
	add_theme_font_size_override("font_size", UiTheme.dp(UiTheme.TYPE_BODY))
	UiTheme.raise(self, Color("#5039AB"), 16, 12)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		# Room for the arrow.
		var box := get_theme_stylebox(state) as GlossBox
		box.content_margin_right = UiTheme.dp(40)
		box.glass = state != "disabled"
	ButtonPress.attach(self)
	toggled.connect(func(on: bool) -> void:
		if on:
			_open()
		else:
			_close())
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			close_list())
	if not options.is_empty():
		select(0)


func select(index: int) -> void:
	selected = index
	text = options[index]


func is_open() -> bool:
	return _layer != null or _native


func close_list() -> void:
	button_pressed = false


func _exit_tree() -> void:
	_drop_list()


func _draw() -> void:
	var box := get_theme_stylebox("normal") as GlossBox
	var lip := box.lip if box != null else 0.0
	var r := float(UiTheme.dp(11))
	var at := Vector2(size.x - UiTheme.dp(12) - r, (size.y - lip) / 2.0)
	draw_circle(at, r, UiTheme.CREAM, true, -1.0, true)
	draw_set_transform(at, _turn * PI)
	var w := r * 0.42
	draw_polyline(PackedVector2Array([Vector2(-w, -w * 0.45), Vector2(0, w * 0.55), Vector2(w, -w * 0.45)]),
			UiTheme.SCORE if not disabled else UiTheme.DISABLED, maxf(2.0, r * 0.2), true)
	draw_set_transform(Vector2.ZERO)


func _flip(to: float) -> void:
	if _tween != null:
		_tween.kill()
	if ReducedMotion.is_on() or not is_inside_tree():
		_set_turn(to)
		return
	_tween = create_tween()
	_tween.tween_method(_set_turn, _turn, to, OPEN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_turn(v: float) -> void:
	_turn = v
	queue_redraw()


func _open() -> void:
	_drop_list()
	_flip(1.0)
	SheetMotion.over = self
	if _open_native():
		return
	# WHY a layer of its own: the sheet's list would cut it off.
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	var away := Control.new()
	# WHY: a list the key itself sits in would let taps through the panel.
	away.set_meta(TouchScroll.KEEP, true)
	away.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	away.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			close_list())
	_layer.add_child(away)
	# Asked before a row takes it: only keyboards and controllers see focus.
	var keyed := has_focus(true)

	_panel = PanelContainer.new()
	_panel.theme = UiTheme.get_theme()
	_panel.add_theme_stylebox_override("panel", UiTheme.get_theme().get_stylebox("panel", "PopupMenu"))
	away.add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	_scroll.follow_focus = true
	TouchScroll.watch(_scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", UiTheme.dp(2))
	_scroll.add_child(rows)
	for i in options.size():
		rows.add_child(_row(i))
	_hold_focus(rows)

	var row_h := UiTheme.dp(44) + UiTheme.dp(2)
	var edge := _panel.get_theme_stylebox("panel").get_minimum_size().y
	var tall := minf(options.size(), ROWS) * row_h + edge
	var key := _settled()
	var screen := get_viewport_rect().size
	var gap := UiTheme.dp(4)
	var insets := UiTheme.safe_insets(self)
	var below := screen.y - insets.y - gap - key.end.y - gap
	var above := key.position.y - insets.x - gap * 2.0
	var up := below < tall and above > below
	tall = minf(tall, above if up else below)
	_panel.size = Vector2(key.size.x, tall)
	_panel.position = Vector2(key.position.x, key.position.y - gap - tall if up else key.end.y + gap)
	_panel.pivot_offset = Vector2(key.size.x / 2.0, tall if up else 0.0)
	# The picked word in the middle, once the rows have their places.
	_scroll.get_v_scroll_bar().changed.connect(func() -> void:
		_scroll.scroll_vertical = int((selected + 0.5) * row_h - (tall - edge) / 2.0), CONNECT_ONE_SHOT)
	if keyed:
		(rows.get_child(selected) as Control).grab_focus()
	_panel.modulate.a = 0.0
	_panel_tween = _panel.create_tween().set_parallel()
	_panel_tween.tween_property(_panel, "modulate:a", 1.0, OPEN * 0.6)
	if not ReducedMotion.is_on():
		_panel.scale = Vector2(0.97, 0.88)
		_panel_tween.tween_property(_panel, "scale", Vector2.ONE, OPEN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Where the key stands once its sheet has finished rising.
func _settled() -> Rect2:
	var key := get_global_rect()
	key.position.y -= SheetMotion.shift_of(self)
	return key


## Arrows and Tab go round inside the open list, not to what is behind it.
func _hold_focus(rows: Control) -> void:
	var count := rows.get_child_count()
	for i in count:
		var row: Control = rows.get_child(i)
		var up := row.get_path_to(rows.get_child(posmod(i - 1, count)))
		var down := row.get_path_to(rows.get_child((i + 1) % count))
		row.focus_neighbor_top = up
		row.focus_previous = up
		row.focus_neighbor_bottom = down
		row.focus_next = down
		row.focus_neighbor_left = ^"."
		row.focus_neighbor_right = ^"."


## False where there is no system menu to open from here.
func _open_native() -> bool:
	if not Engine.has_singleton("BBBottomControls"):
		return false
	var bridge := Engine.get_singleton("BBBottomControls")
	if not bridge.has_method("show_menu"):
		return false
	var screen := get_viewport_rect().size
	var key := _settled()
	_native = bridge.call("show_menu", Rect2(key.position / screen, key.size / screen), PackedStringArray(options), selected)
	set_process(_native)
	return _native


## The menu answers once: a pick, or -2 when it closed without one.
func _process(_delta: float) -> void:
	if not _native:
		set_process(false)
		return
	var answer: int = Engine.get_singleton("BBBottomControls").call("take_menu")
	if answer == -1:
		return
	_native = false
	if answer >= 0 and answer < options.size() and answer != selected:
		select(answer)
		item_selected.emit(answer)
	close_list()


func _drop_native() -> void:
	if _native:
		_native = false
		Engine.get_singleton("BBBottomControls").call("close_menu")


func _row(index: int) -> Button:
	var b := Button.new()
	b.text = options[index]
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(0, UiTheme.dp(44))
	b.add_theme_font_override("font", UiTheme.ui_font())
	b.add_theme_font_size_override("font_size", UiTheme.dp(UiTheme.TYPE_BODY))
	if index == selected:
		b.theme_type_variation = "PrimaryButton"
		ButtonPress.attach(b)
	else:
		b.theme_type_variation = "DropdownRow"
	b.pressed.connect(func() -> void:
		Sfx.tick()
		if index != selected:
			select(index)
			item_selected.emit(index)
		_picked = true
		close_list())
	return b


## The list takes no more taps at once; it fades behind the finger.
func _close() -> void:
	_flip(0.0)
	if SheetMotion.over == self:
		SheetMotion.over = null
	_drop_native()
	if _layer == null:
		return
	var layer := _layer
	var panel := _panel
	var guard := _picked
	_picked = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and panel.is_ancestor_of(focused):
		grab_focus(not focused.has_focus(true))
	_layer = null
	_panel = null
	if _panel_tween != null:
		_panel_tween.kill()
	if not guard:
		(panel.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.propagate_call("set_mouse_filter", [Control.MOUSE_FILTER_IGNORE])
	if not is_visible_in_tree():
		layer.queue_free()
		return
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 0.0, CLOSE)
	if guard:
		tw.tween_interval(PICK_GUARD - CLOSE)
	tw.tween_callback(layer.queue_free)


func _drop_list() -> void:
	_drop_native()
	if SheetMotion.over == self:
		SheetMotion.over = null
	if _layer != null:
		_layer.queue_free()
		_layer = null
		_panel = null


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		close_list()
		get_viewport().set_input_as_handled()
