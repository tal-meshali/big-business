class_name DockSlide
extends Control
## The finger on the lobby's bottom tabs, where the system has no bar of its
## own to lend (Android; iPhones use Apple's, see native_bottom.gd). A
## Material-style pill marks the tab under the finger and slides along with
## it from tab to tab, with the phone's own light tick at each. Nothing opens
## until the finger lifts, and lifting it away from the bar cancels.
##
## It sits under the tabs and takes their touches; the tabs stay buttons, so
## screen readers and tests press them as before.

## Material's active indicator, dp.
const PILL := Vector2(60, 34)
## How far above the bar a finger still counts as on it, dp.
const REACH := 28.0

var s := 1.85
var _tabs: HBoxContainer
## The tab under the finger, or -1.
var _on: IconTile
var _held := false
var _x := 0.0
var _show := 0.0
var _tween: Tween
var _face := StyleBoxFlat.new()


## Adds the slide under `tabs`, in the bar that holds them.
static func attach(tabs: HBoxContainer, p_s: float) -> DockSlide:
	var d := DockSlide.new()
	d.s = p_s
	d._tabs = tabs
	d._face.bg_color = UiTheme.VIOLET
	d._face.set_corner_radius_all(int(PILL.y * p_s / 2.0))
	tabs.get_parent().add_child(d)
	tabs.get_parent().move_child(d, tabs.get_index())
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t: IconTile in tabs.get_children():
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_held = true
			_on = null
			_follow(event.position, false)
		elif _held:
			_held = false
			var picked := _on
			_fade(0.0)
			_light(null)
			if picked != null and not picked.disabled and not event.canceled:
				picked.pressed.emit()
		accept_event()
	elif event is InputEventMouseMotion and _held:
		_follow(event.position, true)
		accept_event()


func _follow(at: Vector2, sliding: bool) -> void:
	var on_bar := at.y > -REACH * s and at.y < size.y + REACH * s
	var tab := _tab_at(at.x) if on_bar else null
	if tab != _on:
		if sliding and tab != null and _on != null:
			Sfx.tick()
		_fade(1.0 if tab != null else 0.0)
		_light(tab)
	if tab == null:
		return
	# A press lands on its tab; from there the pill is under the finger.
	var ends := _ends()
	_x = clampf(at.x, ends.x, ends.y) if sliding else _center(tab)
	queue_redraw()


## Middle of the first and last tab.
func _ends() -> Vector2:
	var xs := _shown().map(_center)
	return Vector2(xs.min(), xs.max())


func _shown() -> Array:
	return _tabs.get_children().filter(func(t: Control) -> bool: return t.visible)


func _center(tab: Control) -> float:
	return tab.get_global_rect().get_center().x - global_position.x


func _tab_at(x: float) -> IconTile:
	var best: IconTile = null
	for t: IconTile in _shown():
		if best == null or absf(_center(t) - x) < absf(_center(best) - x):
			best = t
	return best


func _light(tab: IconTile) -> void:
	_on = tab
	for t: IconTile in _tabs.get_children():
		t.lit = t == tab


func _fade(to: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float) -> void:
		_show = v
		queue_redraw(), _show, to, 0.12 if to > 0.0 else 0.2)


func _draw() -> void:
	if _show <= 0.0:
		return
	var box := PILL * s
	# It widens out of its middle, as Material's indicator does.
	if not UiTheme.reduce_motion():
		box.x *= lerpf(0.6, 1.0, _show)
	_face.bg_color.a = _show
	var icon: Vector2 = (_shown()[0] as IconTile).icon_center()
	draw_style_box(_face, Rect2(Vector2(_x, icon.y) - box / 2.0, box))
