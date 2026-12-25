extends Node
## Shows the lobby's dock as Apple's own tabs. The game's other buttons are
## its own raised ones (GlossBox), which UIKit has no match for. Godot owns
## layout, visibility and game rules. UIKit only displays the current
## snapshot and returns taps.
##
## The drawn tabs stay hidden for as long as Apple's can be had, also under a
## sheet: they look different, and would flash before Apple's come back.

const SYMBOLS := {
	"friends": "person.2.fill", "quests": "list.bullet.rectangle",
	"shop": "bag.fill", "clubs": "shield.fill", "more": "ellipsis",
}

var _bridge: Object
var _row: HBoxContainer
var _surface: Control
var _blocked: Callable
var _snapshot: Array = []
## Seconds that UIKit has refused the row (no window yet, or none at all).
var _refused := 0.0
## Then the drawn tabs take over, so there is always a dock.
const GIVE_UP := 0.5


static func attach(scene: Control, row: HBoxContainer, surface: Control, blocked: Callable) -> void:
	if not Engine.has_singleton("BBBottomControls"):
		return
	var mirror := new()
	mirror._bridge = Engine.get_singleton("BBBottomControls")
	mirror._row = row
	mirror._surface = surface
	# WHY: before iOS 26 Apple's bar has no glass of its own, so only the
	# drawn tabs make way for it and the game's bar stays behind them.
	if mirror._bridge.has_method("has_glass") and not mirror._bridge.has_glass():
		mirror._surface = row
	mirror._blocked = blocked
	mirror._surface.modulate.a = 0.0
	scene.add_child(mirror)


func _exit_tree() -> void:
	if not _snapshot.is_empty():
		_bridge.dismiss(get_instance_id())
	if is_instance_valid(_surface):
		_surface.modulate.a = 1.0


func _dismiss() -> void:
	if _snapshot.is_empty():
		return
	_bridge.dismiss(get_instance_id())
	_snapshot = []


func _process(delta: float) -> void:
	if not _row.is_visible_in_tree() or _blocked.call():
		_dismiss()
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
		})
	if items.is_empty():
		_dismiss()
		return
	var state := [frame, viewport, items]
	if _snapshot != state:
		# New badges are taken in place.
		if _bridge.present(get_instance_id(), frame, items):
			if _snapshot.is_empty() and _bridge.has_method("set_haptics"):
				_bridge.set_haptics(Sfx.vibration_on)
			_snapshot = state
			_refused = 0.0
			_surface.modulate.a = 0.0
		else:
			_dismiss()
			_refused += delta
			if _refused > GIVE_UP:
				_surface.modulate.a = 1.0
		return
	var index: int = _bridge.take_press(get_instance_id())
	if index >= 0 and index < _row.get_child_count():
		var button := _row.get_child(index) as Button
		if button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
