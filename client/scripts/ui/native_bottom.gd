extends Node
## Mirror an existing Godot button row. Godot owns layout, visibility and
## game rules. UIKit only displays the current snapshot and returns taps.

const SYMBOLS := {
	"friends": "person.2.fill", "quests": "list.bullet.rectangle",
	"shop": "bag.fill", "clubs": "shield.fill", "more": "ellipsis",
}

var _bridge: Object
var _row: HBoxContainer
var _surface: Control
var _dock: bool
var _blocked: Callable
var _snapshot: Array = []
var _fade: Tween


static func attach(scene: Control, row: HBoxContainer, surface: Control, dock: bool, blocked: Callable) -> void:
	if not Engine.has_singleton("BBBottomControls"):
		return
	var mirror := new()
	mirror._bridge = Engine.get_singleton("BBBottomControls")
	mirror._row = row
	mirror._surface = surface
	# WHY: before iOS 26 Apple's bar has no glass of its own, so only the
	# drawn tabs make way for it and the game's bar stays behind them.
	if dock and mirror._bridge.has_method("has_glass") and not mirror._bridge.has_glass():
		mirror._surface = row
	mirror._dock = dock
	mirror._blocked = blocked
	scene.add_child(mirror)


func _exit_tree() -> void:
	_dismiss()


## Takes the native row away and shows Godot's own again. `covered` means a
## sheet is over it: the dock's drawn icons then stay hidden, because they
## would flash in for the moment before the sheet covers them.
func _dismiss(covered := false) -> void:
	if not _snapshot.is_empty():
		_bridge.dismiss(get_instance_id())
		_snapshot = []
		_show_drawn(not (covered and _dock))
	elif not covered and _surface.modulate.a < 1.0:
		_show_drawn(true)


func _show_drawn(on: bool) -> void:
	if _fade != null:
		_fade.kill()
	if on or not is_inside_tree():
		_surface.modulate.a = 1.0 if on else 0.0
		return
	# The native row fades in over it (bottom_controls.mm, fadeIn).
	_fade = create_tween()
	_fade.tween_property(_surface, "modulate:a", 0.0, 0.2)


func _process(_delta: float) -> void:
	if not _row.is_visible_in_tree() or _blocked.call():
		_dismiss(true)
		return
	var rect := _row.get_global_rect()
	var viewport := _row.get_viewport_rect().size
	if not rect.has_area() or viewport.x <= 0 or viewport.y <= 0:
		_dismiss()
		return
	# canvas_items + expand maps the entire viewport to the UIKit view.
	var frame := Rect2(rect.position / viewport, rect.size / viewport)
	var items := []
	for button: Button in _row.get_children():
		if not button.visible:
			continue
		var tile := button as IconTile
		items.append({
			"index": button.get_index(), "title": tile.caption if tile else button.text,
			"symbol": SYMBOLS.get(tile.icon_kind, "") if tile else "",
			"badge": tile.badge if tile else "", "enabled": not button.disabled,
			"primary": button.theme_type_variation == &"PrimaryButton",
			"x": button.position.x / rect.size.x, "width": button.size.x / rect.size.x,
		})
	if items.is_empty():
		_dismiss()
		return
	var state := [frame, viewport, items]
	if _snapshot != state:
		# The dock takes new badges in place. Other rows are replaced, which
		# drops any pending touch on the old state.
		if _bridge.present(get_instance_id(), frame, _dock, items):
			if _snapshot.is_empty():
				_show_drawn(false)
			_snapshot = state
		else:
			_dismiss()
		return
	var index: int = _bridge.take_press(get_instance_id())
	if index >= 0 and index < _row.get_child_count():
		var button := _row.get_child(index) as Button
		if button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
