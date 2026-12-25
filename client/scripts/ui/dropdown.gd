class_name Dropdown
extends Button
## Picks one word from a list. Closed it is a raised key like the other
## buttons, with an arrow on a dark disc. A tap presses it in and the list
## comes out of it: rows on a night panel, the picked one a gold key. A tap
## on a row picks it; a tap elsewhere, or Android's back, closes the list.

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
		get_theme_stylebox(state).content_margin_right = UiTheme.dp(40)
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
	return _layer != null


func close_list() -> void:
	button_pressed = false


func _exit_tree() -> void:
	_drop_list()


func _draw() -> void:
	var box := get_theme_stylebox("normal") as GlossBox
	var lip := box.lip if box != null else 0.0
	var r := float(UiTheme.dp(11))
	var at := Vector2(size.x - UiTheme.dp(12) - r, (size.y - lip) / 2.0)
	draw_circle(at, r, UiTheme.NIGHT, true, -1.0, true)
	draw_set_transform(at, _turn * PI)
	var w := r * 0.42
	draw_polyline(PackedVector2Array([Vector2(-w, -w * 0.45), Vector2(0, w * 0.55), Vector2(w, -w * 0.45)]),
			UiTheme.GOLD if not disabled else UiTheme.DISABLED, maxf(2.0, r * 0.2), true)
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

	_panel = PanelContainer.new()
	_panel.theme = UiTheme.get_theme()
	_panel.add_theme_stylebox_override("panel", UiTheme.get_theme().get_stylebox("panel", "PopupMenu"))
	away.add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	TouchScroll.watch(_scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", UiTheme.dp(2))
	_scroll.add_child(rows)
	for i in options.size():
		rows.add_child(_row(i))

	var row_h := UiTheme.dp(44) + UiTheme.dp(2)
	var edge := _panel.get_theme_stylebox("panel").get_minimum_size().y
	var tall := minf(options.size(), ROWS) * row_h + edge
	var key := get_global_rect()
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
	_panel.modulate.a = 0.0
	_panel_tween = _panel.create_tween().set_parallel()
	_panel_tween.tween_property(_panel, "modulate:a", 1.0, OPEN * 0.6)
	if not ReducedMotion.is_on():
		_panel.scale = Vector2(0.97, 0.88)
		_panel_tween.tween_property(_panel, "scale", Vector2.ONE, OPEN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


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
		close_list())
	return b


## Takes no more taps at once; the list fades behind the finger.
func _close() -> void:
	_flip(0.0)
	if SheetMotion.over == self:
		SheetMotion.over = null
	if _layer == null:
		return
	var layer := _layer
	var panel := _panel
	_layer = null
	_panel = null
	if _panel_tween != null:
		_panel_tween.kill()
	(panel.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.propagate_call("set_mouse_filter", [Control.MOUSE_FILTER_IGNORE])
	if not is_visible_in_tree():
		layer.queue_free()
		return
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 0.0, CLOSE)
	tw.tween_callback(layer.queue_free)


func _drop_list() -> void:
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
