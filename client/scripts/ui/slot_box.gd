class_name SlotBox
extends StyleBox
## A text box: a slot cut into a raised frame, the counterpart of a raised key
## (GlossBox). The frame stands on a darker side like a key's, the slot is
## dark and shaded from above. While it is typed in, the frame turns gold and
## gives off light, and the slot is lit. `light` fades between the two.

## Meta on a field: how lit it is, 0 to 1. Without it, focus decides.
const LIGHT := &"slot_light"
const _TWEEN := &"slot_tween"
const ON := 0.14
const OFF := 0.22

const FRAME := Color("#8772F6")
const FRAME_ON := Color("#FFC83D")
const WELL := Color("#170F3D")
const WELL_ON := Color("#231858")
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


## A slot round a longer text, which scrolls inside it.
static func frame_for(edit: TextEdit) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", make(8.0))
	frame.add_child(edit)
	attach(edit, frame)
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
	# The far wall of the slot is in shade, the near one catches the light.
	var slot := hole.grow(-LINE)
	var well := WELL.lerp(WELL_ON, lit)
	_well.bg_color = well.darkened(0.45)
	_well.draw(ci, slot)
	_well.bg_color = well.lightened(0.16)
	_well.draw(ci, slot.grow_side(SIDE_TOP, -5.0))
	_well.bg_color = well
	_well.draw(ci, slot.grow_individual(0, -5.0, 0, -LINE))


func _get_minimum_size() -> Vector2:
	return Vector2(RADIUS * 2.0, (RIM + LINE) * 2.0 + LIP)
