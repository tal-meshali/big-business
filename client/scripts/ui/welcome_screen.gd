class_name WelcomeScreen
extends Control
## What a first launch opens on: the game's name, one sentence about it and
## one button, which deals the tutorial at once.
## WHY before anything else (Tal, 2027-01-02): players found the app's start
## long and uninviting; it used to ask for a name and show every menu before
## the game. The name step comes after the first game.

signal play
signal skip

const PITCH := "Collect shares. Lead a company.\nGet paid by everyone else."

## Design points to px, and the notch (x) and home indicator (y) in px.
var s := 1.85
var insets := Vector2.ZERO
var _play: Button
var _skip: Button
var _done := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Opaque: the lobby connects behind it.
	var night := ColorRect.new()
	night.color = UiTheme.NIGHT
	night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(night)
	add_child(LobbyBackdrop.new())

	var margins := MarginContainer.new()
	margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", _px(24))
	margins.add_theme_constant_override("margin_right", _px(24))
	margins.add_theme_constant_override("margin_top", int(insets.x) + _px(40))
	margins.add_theme_constant_override("margin_bottom", int(insets.y) + _px(16))
	add_child(margins)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", _px(16))
	margins.add_child(column)

	# WHY a plain Control: a container would undo the logo's tilt.
	var stage := Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A share of the spare height goes over the logo, the rest to the cards.
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 0.5
	column.add_child(stage)
	var logo := LogoTitle.new()
	logo.px = _px(56)
	stage.add_child(logo)
	stage.custom_minimum_size = Vector2(0, logo.custom_minimum_size.y + _px(12))
	stage.resized.connect(func() -> void:
		logo.size = Vector2(stage.size.x, logo.custom_minimum_size.y)
		logo.position = Vector2(0, stage.size.y - logo.size.y)
		logo.pivot_offset = logo.size / 2.0)

	var fan := StartFan.new()
	fan.s = s
	fan.fit = true
	column.add_child(fan)

	var pitch := UiTheme.label(PITCH, _px(18), UiTheme.CREAM)
	pitch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Clear of the felt's shadow.
	var clear := MarginContainer.new()
	clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear.add_theme_constant_override("margin_top", _px(12))
	clear.add_child(pitch)
	column.add_child(clear)

	_play = UiTheme.button("Deal me in", _px(26), _px(76), "big")
	_play.pressed.connect(_choose.bind(play))
	column.add_child(_play)

	_skip = Button.new()
	_skip.text = "I already know how to play"
	_skip.flat = true
	_skip.custom_minimum_size = Vector2(0, _px(44))
	_skip.add_theme_font_size_override("font_size", _px(15))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		_skip.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		_skip.add_theme_color_override(state, UiTheme.LILAC)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		_skip.add_theme_color_override(state, UiTheme.CREAM)
	_skip.pressed.connect(_choose.bind(skip))
	column.add_child(_skip)
	_play.focus_neighbor_bottom = _play.get_path_to(_skip)
	_skip.focus_neighbor_top = _skip.get_path_to(_play)


func _px(dp: float) -> int:
	return int(round(dp * s))


## One answer only: a second tap while the table opens does nothing.
func _choose(answer: Signal) -> void:
	if _done:
		return
	_done = true
	answer.emit()


## Fades away over the lobby, and frees itself.
func leave() -> void:
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.disabled = true
	_skip.disabled = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.2).set_ease(Tween.EASE_OUT)
	tw.tween_callback(queue_free)
