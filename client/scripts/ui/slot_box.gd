class_name SlotBox
extends StyleBox
## A text box: a slot cut into a raised frame, the counterpart of a raised key
## (GlossBox). The frame stands on a darker side like a key's, the slot is
## pale glass, shaded from above, with the room's light on it. While it is typed in, the frame turns gold
## and gives off light, and the glass warms. `light` fades between the two.

## Meta on a field: how lit it is, 0 to 1. Without it, focus decides.
const LIGHT := &"slot_light"
const _TWEEN := &"slot_tween"
const _SHAKE := &"slot_shake"
const ON := 0.14
const OFF := 0.22

const FRAME := Color("#8772F6")
const FRAME_ON := Color("#FFC83D")
const PAPER := Color("#F0EAFF")
const PAPER_ON := Color("#FFF3CF")
## The slot's far wall, in shade.
const WALL := Color("#CFC5EE")
const WALL_ON := Color("#EBD594")
const INK := Color("#1A1238")

const RADIUS := 16
## Width of the frame round the slot, and of its side below.
const RIM := 6.0
const LIP := 6.0
const LINE := 2.0

## Not to be typed in now.
var off := false

var _shell := _flat(RADIUS)
var _side := _flat(RADIUS - 2)
var _edge := _flat(RADIUS - 2)
var _frame := _flat(RADIUS - 2)
var _hole := _flat(RADIUS - 6)
var _well := _flat(RADIUS - 8)


static func make(top := 4.0, is_off := false) -> SlotBox:
	var b := SlotBox.new()
	b.off = is_off
	b.content_margin_left = RIM + LINE * 2.0 + 12.0
	b.content_margin_right = b.content_margin_left
	b.content_margin_top = RIM + LINE + top
	b.content_margin_bottom = RIM + LINE + top + LIP
	return b


## Lets a field's light come and go instead of switching. `frame` is what
## draws the slot, when that is not the field itself.
static func attach(field: Control, frame: Control = null) -> void:
	var lit := frame if frame != null else field
	lit.set_meta(LIGHT, 0.0)
	field.focus_entered.connect(_fade.bind(lit, 1.0))
	field.focus_exited.connect(_fade.bind(lit, 0.0))


## Nudges a field sideways: what is in it was refused. `s` is px per dp.
static func shake(field: Control, s: float) -> void:
	# WHY the kept x: a second shake that starts during the first would
	# otherwise take a shifted field as its rest.
	var last: Array = field.get_meta(_SHAKE, [])
	var rest := field.position.x
	if not last.is_empty() and last[0].is_running():
		last[0].kill()
		rest = last[1]
	var tween := field.create_tween()
	for dx in [-6.0, 5.0, -3.0, 0.0]:
		tween.tween_property(field, "position:x", rest + dx * s, 0.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	field.set_meta(_SHAKE, [tween, rest])


## A slot round a longer text, which scrolls inside it.
static func frame_for(edit: TextEdit) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", make(8.0))
	frame.add_child(edit)
	attach(edit, frame)
	# The slot's edge is part of the box: a tap there types too. On the lift,
	# and not after a drag, which pulls the sheet.
	var down := [Vector2.INF]
	frame.gui_input.connect(func(e: InputEvent) -> void:
		if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
			return
		if e.pressed:
			down[0] = e.global_position
		elif down[0].distance_to(e.global_position) < 16.0:
			edit.grab_focus())
	return frame


static func _fade(field: Control, to: float) -> void:
	if field.has_meta(_TWEEN):
		(field.get_meta(_TWEEN) as Tween).kill()
		field.remove_meta(_TWEEN)
	if ReducedMotion.is_on() or not field.is_visible_in_tree():
		_light(to, field)
		return
	var tw := field.create_tween()
	field.set_meta(_TWEEN, tw)
	tw.tween_method(_light.bind(field), float(field.get_meta(LIGHT)), to, ON if to > 0.0 else OFF) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _light(v: float, field: Control) -> void:
	field.set_meta(LIGHT, v)
	field.queue_redraw()


static func _flat(r: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(r)
	box.anti_aliasing = true
	return box


func _draw(ci: RID, rect: Rect2) -> void:
	var lit := 0.0
	var item := get_current_item_drawn() as Control
	if item != null and not off:
		lit = item.get_meta(LIGHT) if item.has_meta(LIGHT) else float(item.has_focus())
	var frame := Color("#615C79") if off else FRAME.lerp(FRAME_ON, lit)
	_shell.bg_color = INK
	_shell.shadow_color = Color(0, 0, 0, 0.25).lerp(Color(FRAME_ON, 0.45), lit)
	_shell.shadow_size = int(lerpf(2.0, 10.0, lit))
	_shell.shadow_offset = Vector2(0, lerpf(3.0, 0.0, lit))
	_shell.draw(ci, rect)
	var inner := rect.grow(-LINE)
	_side.bg_color = frame.darkened(0.38)
	_side.draw(ci, inner)
	var top := inner.grow_side(SIDE_BOTTOM, -LIP)
	_edge.bg_color = frame.lightened(0.45)
	_edge.draw(ci, top)
	_frame.bg_color = frame
	_frame.draw(ci, top.grow_side(SIDE_TOP, -LINE))
	var hole := top.grow(-RIM)
	if hole.size.x < 20.0 or hole.size.y < 12.0:
		return
	_hole.bg_color = INK
	_hole.draw(ci, hole)
	# The far wall of the slot is in shade.
	var slot := hole.grow(-LINE)
	_well.bg_color = WALL.lerp(WALL_ON, lit)
	_well.draw(ci, slot)
	_well.bg_color = Color("#E9E5F3") if off else PAPER.lerp(PAPER_ON, lit)
	var glass := slot.grow_side(SIDE_TOP, -4.0)
	_well.draw(ci, glass)
	if not off:
		GlossBox.reflect(ci, glass.grow(-1.0), RADIUS - 9.0, 0.95, lit)


func _get_minimum_size() -> Vector2:
	return Vector2(RADIUS * 2.0, (RIM + LINE) * 2.0 + LIP)
