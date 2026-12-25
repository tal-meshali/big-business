@tool
class_name GlossBox
extends StyleBox
## A raised key: a rounded face lit from above, standing on a darker side of
## its own colour, with a soft shadow on what is under it. ButtonPress moves
## the button down onto its base; the side and the shadow get shorter with it.
## Meta on a button: how far down it is drawn, 0 (up) to 1 (on its base).
const DEPTH := &"press_depth"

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
## Light on the face as on glass, for keys that hold a value (Dropdown).
var glass := false
## Always down on its base: a button that is off.
var sunk := false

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
	var inner_r := maxi(0, r - int(border))
	# 0: the outline round face and side, with the shadow it casts.
	var shell := _flat(outline, r)
	_layers.append(shell)
	# 1: the side, 2: the light edge, 3: the face.
	_layers.append(_flat(face.darkened(0.38), inner_r))
	_layers.append(_flat(face.lightened(0.45), inner_r))
	_layers.append(_flat(face, inner_r))
	_dirty = false


static func _flat(color: Color, r: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(r)
	box.anti_aliasing = true
	return box


## Px the face goes down when pressed. A sliver of the side stays in view.
func travel() -> float:
	return maxf(0.0, lip * 0.75)


func _draw(ci: RID, rect: Rect2) -> void:
	if _dirty or _layers.is_empty():
		_build()
	var item := get_current_item_drawn()
	var down := 0.0
	if sunk or item == null or not item.has_meta(GlossBox.DEPTH):
		# Nothing moves this one: it is drawn where it stands.
		if sunk or pressed:
			down = 1.0
			rect = rect.grow_side(SIDE_TOP, -travel())
	else:
		# The item itself has moved down, so only the base comes up to meet it.
		down = item.get_meta(GlossBox.DEPTH)
		rect.size.y -= travel() * down
	var side := lip - travel() * down
	var shell: StyleBoxFlat = _layers[0]
	if lip > 0.0:
		shell.shadow_color = Color(0, 0, 0, 0.3 if not sunk else 0.0)
		# Mostly below: a list cuts off what reaches past its sides.
		shell.shadow_size = maxi(1, int(side * 0.35))
		shell.shadow_offset = Vector2(0, side * 0.6)
	shell.draw(ci, rect)
	var inner := rect.grow(-border)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return
	_layers[1].draw(ci, inner)
	var top := inner.grow_side(SIDE_BOTTOM, -side)
	if top.size.y <= 2:
		return
	if sunk or lip <= 0.0:
		_layers[3].draw(ci, top)
		return
	_layers[2].draw(ci, top)
	var rim := maxf(1.0, border * 0.8)
	var body := top.grow_side(SIDE_TOP, -rim)
	_layers[3].draw(ci, body)
	_shade(ci, body.grow(-1.0))
	if glass:
		reflect(ci, body.grow(-1.0), maxf(2.0, radius - border - 1.0), 0.15, down)


## The rounded shade: lighter at the top, a little darker at the foot.
func _shade(ci: RID, r: Rect2) -> void:
	if r.size.x < 4.0 or r.size.y < 4.0:
		return
	var c := minf(maxf(0.0, radius - border - 1.0), minf(r.size.x, r.size.y) / 2.0)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	# Less on dark faces: their white label needs the contrast.
	var light := face.lightened(0.2 if face.get_luminance() > 0.4 else 0.13)
	var dark := face.darkened(0.08)
	var corners := [r.position + Vector2(c, c), Vector2(r.end.x - c, r.position.y + c), r.end - Vector2(c, c), Vector2(r.position.x + c, r.end.y - c)]
	for q in 4:
		for i in 7:
			var p: Vector2 = corners[q] + Vector2.LEFT.rotated((q + i / 6.0) * PI / 2.0) * c
			points.append(p)
			colors.append(light.lerp(dark, (p.y - r.position.y) / r.size.y))
	# A fan: the outline is convex, and corners may meet on a small button.
	var fan := PackedInt32Array()
	for i in range(1, points.size() - 1):
		fan.append_array([0, i, i + 1])
	RenderingServer.canvas_item_add_triangle_array(ci, fan, points, colors)


## Room the box itself needs. A button adds this to its label's height, so
## the corners' height is left out: every button is taller than those.
func _get_minimum_size() -> Vector2:
	return Vector2(radius * 2.0 + border * 2.0, border * 2.0 + lip)


## Light on glass: a bright upper half with a curved edge, and two slanted
## streaks near the end, which move a little when the light changes (`at`).
static func reflect(ci: RID, r: Rect2, corner: float, strength: float, at := 0.0) -> void:
	if r.size.x < corner * 4.0 or r.size.y < corner * 2.0:
		return
	# A tall box (feedback) is lit along its top, not halfway down.
	var tall := minf(r.size.y, 90.0)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var bright := Color(1, 1, 1, strength)
	for i in 7:
		points.append(r.position + Vector2(corner, corner) + Vector2.LEFT.rotated(PI / 2.0 * i / 6.0) * corner)
	for i in 7:
		points.append(Vector2(r.end.x - corner, r.position.y + corner) + Vector2.UP.rotated(PI / 2.0 * i / 6.0) * corner)
	for i in 14:
		colors.append(bright)
	for i in 13:
		var k := i / 12.0
		points.append(Vector2(lerpf(r.end.x, r.position.x, k), r.position.y + tall * (0.36 + 0.2 * k * k)))
		colors.append(Color(1, 1, 1, strength * 0.35))
	RenderingServer.canvas_item_add_polygon(ci, points, colors)
	var lean := tall * 0.45
	var x := lerpf(r.end.x - tall * 1.75, r.end.x - tall * 1.35, at)
	for streak: Array in [[0.0, tall * 0.3], [tall * 0.42, tall * 0.1]]:
		var left: float = x + streak[0]
		var wide: float = streak[1]
		if left - lean < r.position.x + corner:
			continue
		var foot := r.position.y + tall
		RenderingServer.canvas_item_add_polygon(ci,
			PackedVector2Array([Vector2(left + lean * 0.5, r.position.y), Vector2(left + wide + lean * 0.5, r.position.y), Vector2(left + wide - lean * 0.5, foot), Vector2(left - lean * 0.5, foot)]),
			PackedColorArray([Color(1, 1, 1, strength * 0.7), Color(1, 1, 1, strength * 0.7), Color(1, 1, 1, strength * 0.1), Color(1, 1, 1, strength * 0.1)]))
