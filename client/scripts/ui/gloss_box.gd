@tool
class_name GlossBox
extends StyleBox
## Satin face with a fine inset keyline and a short bevel.
var face := Color("#5039AB"):
	set(v):
		face = v
		_dirty = true
		emit_changed()
var outline := Color("#1A1238"):
	set(v):
		outline = v
		_dirty = true
		emit_changed()
var radius := 14.0:
	set(v):
		radius = v
		_dirty = true
		emit_changed()
## Height of the dark lip under the face, px.
var lip := 6.0:
	set(v):
		lip = v
		_dirty = true
		emit_changed()
var border := 3.0:
	set(v):
		border = v
		_dirty = true
		emit_changed()
var pressed := false:
	set(v):
		pressed = v
		_dirty = true
		emit_changed()
## Show the inset keyline (off for flat tiles).
var shine := true

var _dirty := true
var _layers: Array[StyleBoxFlat] = []


static func make(face_color: Color, r: float, lip_px: float, border_px: float, is_pressed := false) -> GlossBox:
	var g := GlossBox.new()
	g.face = face_color
	g.radius = r
	g.lip = lip_px
	g.border = border_px
	g.pressed = is_pressed
	return g


func _build() -> void:
	_layers.clear()
	var r := int(round(radius))
	# 0: outline and lip, one dark rounded block.
	var shell := StyleBoxFlat.new()
	shell.bg_color = outline
	shell.set_corner_radius_all(r)
	shell.anti_aliasing = true
	_layers.append(shell)
	# 1: the lip's own colour, a darker face peeking under the face.
	var lip_box := StyleBoxFlat.new()
	lip_box.bg_color = face.darkened(0.32)
	lip_box.set_corner_radius_all(maxi(0, r - int(border)))
	lip_box.anti_aliasing = true
	_layers.append(lip_box)
	var surface := StyleBoxFlat.new()
	surface.bg_color = face
	surface.set_corner_radius_all(maxi(0, r - int(border)))
	if shine:
		surface.border_color = face.lightened(0.23)
		surface.set_border_width_all(maxi(1, roundi(border * 0.6)))
	_layers.append(surface)
	_dirty = false


func _draw(ci: RID, rect: Rect2) -> void:
	if _dirty or _layers.is_empty():
		_build()
	var b := border
	var sink := lip - 1.0 if pressed else 0.0
	# The whole block: outline plus lip.
	_layers[0].draw(ci, rect)
	var inner := rect.grow_individual(-b, -b, -b, -b)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return
	_layers[1].draw(ci, inner)
	# The face sits on the lip; pressed, it sinks most of the way down.
	var face_rect := Rect2(inner.position + Vector2(0, sink), Vector2(inner.size.x, inner.size.y - lip))
	if face_rect.size.y <= 2:
		return
	_layers[2].draw(ci, face_rect)


## Content sits on the face: margins grow by the outline, and the lip below.
func _get_minimum_size() -> Vector2:
	return Vector2(radius * 2.0 + border * 2.0, radius * 2.0 + border * 2.0 + lip)
