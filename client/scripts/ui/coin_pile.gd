class_name CoinPile
extends RefCounted
## The pictures on the shop's coin stacks: a few loose coins, three stacks,
## an open briefcase and an open vault. Each holds clearly more than the one
## before, so the four tiles are told apart before a number is read.

## Coins per stack, left to right, for the piles that stand on the plate.
const POCKET := [1, 3, 2]
const STACKS := [4, 8, 6]


## Draws picture `tier` (0 to 3) standing on `base` (the middle of its foot),
## about `h` tall and at most 1.7 `h` wide.
static func draw(ci: CanvasItem, tier: int, base: Vector2, h: float) -> void:
	match tier:
		0:
			_stacks(ci, POCKET, base, h * 0.24, h * 0.1)
		1:
			_stacks(ci, STACKS, base, h * 0.24, h * 0.09)
		2:
			_briefcase(ci, base, h)
		_:
			_vault(ci, base, h)


## Side by side stacks; the middle one stands in front.
static func _stacks(ci: CanvasItem, counts: Array, base: Vector2, r: float, thick: float) -> void:
	_stack(ci, base + Vector2(-r * 1.75, -r * 0.3), counts[0], r, thick)
	_stack(ci, base + Vector2(r * 1.75, -r * 0.3), counts[2], r, thick)
	_stack(ci, base, counts[1], r, thick)


## `count` coins seen a little from above; `at` is the foot of the lowest.
static func _stack(ci: CanvasItem, at: Vector2, count: int, r: float, thick: float) -> void:
	var line := maxf(1.5, r * 0.09)
	for i in count:
		var c := at - Vector2(0, r * 0.38 + thick * i)
		_disc(ci, c + Vector2(0, line * 0.5), r + line, UiTheme.OUTLINE)
		_disc(ci, c, r, UiTheme.COIN_GOLD_DEEP)
		_disc(ci, c - Vector2(0, thick * 0.62), r, UiTheme.GOLD)
	var top := at - Vector2(0, r * 0.38 + thick * (count - 1) + thick * 0.62)
	_disc(ci, top, r * 0.72, UiTheme.COIN_GOLD_DEEP)
	_disc(ci, top + Vector2(0, line * 0.4), r * 0.66, UiTheme.GOLD.lerp(UiTheme.GOLD_PALE, 0.45))


static func _disc(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.38))
	ci.draw_colored_polygon(pts, color)
	pts.append(pts[0])
	ci.draw_polyline(pts, color, 1.0, true)


static func _box(ci: CanvasItem, rect: Rect2, color: Color, radius: float, line: float) -> void:
	var b := UiTheme.ink_box(color, radius, line)
	ci.draw_style_box(b, rect)


static func _briefcase(ci: CanvasItem, base: Vector2, h: float) -> void:
	var w := h * 1.4
	var line := maxf(2.0, h * 0.028)
	var leather := Color("#A65A2A")
	# The lid stands open behind, lined in violet.
	var lid := Rect2(base.x - w * 0.46, base.y - h * 0.98, w * 0.92, h * 0.56)
	_box(ci, lid, leather.darkened(0.15), h * 0.09, line)
	_box(ci, lid.grow(-h * 0.07), UiTheme.VIOLET, h * 0.05, line * 0.6)
	# Coins heaped over the rim.
	for c in [[-0.3, 0.5, 2], [0.31, 0.5, 2], [-0.12, 0.47, 3], [0.13, 0.46, 3]]:
		_stack(ci, base + Vector2(c[0] * w, -h * c[1] + h * 0.16), c[2], h * 0.17, h * 0.075)
	var body := Rect2(base.x - w * 0.5, base.y - h * 0.42, w, h * 0.42)
	_box(ci, body, leather, h * 0.09, line)
	ci.draw_rect(Rect2(body.position + Vector2(line, h * 0.1), Vector2(w - line * 2.0, line)), leather.darkened(0.3))
	for x in [-0.28, 0.28]:
		_box(ci, Rect2(base.x + x * w - h * 0.06, base.y - h * 0.38, h * 0.12, h * 0.15), UiTheme.GOLD, h * 0.02, line * 0.7)


static func _vault(ci: CanvasItem, base: Vector2, h: float) -> void:
	var line := maxf(2.0, h * 0.028)
	var steel := Color("#8C95B8")
	var side := h * 0.98
	var body := Rect2(base.x - side * 0.72, base.y - side, side, side)
	_box(ci, body, steel, h * 0.09, line)
	var hole := body.grow(-h * 0.1)
	_box(ci, hole, UiTheme.NIGHT, h * 0.04, line * 0.7)
	# Full to the top shelf.
	for c in [[0.2, 9], [0.8, 9], [0.5, 10]]:
		_stack(ci, Vector2(hole.position.x + hole.size.x * c[0], hole.end.y - line - (0.0 if c[0] == 0.5 else h * 0.03)), c[1], h * 0.125, h * 0.062)
	# The door, swung open to the right, with its wheel.
	var hinge := body.end.x - line
	var door := PackedVector2Array([
		Vector2(hinge, body.position.y + h * 0.03), Vector2(hinge + h * 0.42, body.position.y + h * 0.12),
		Vector2(hinge + h * 0.42, body.end.y + h * 0.02), Vector2(hinge, body.end.y - h * 0.03)])
	ci.draw_colored_polygon(door, steel.lightened(0.22))
	var edge := door.duplicate()
	edge.append(door[0])
	ci.draw_polyline(edge, UiTheme.OUTLINE, line, true)
	var wheel := Vector2(hinge + h * 0.21, base.y - side * 0.48)
	ci.draw_circle(wheel, h * 0.13, UiTheme.OUTLINE, true, -1.0, true)
	ci.draw_circle(wheel, h * 0.13 - line, UiTheme.GOLD, true, -1.0, true)
	ci.draw_circle(wheel, h * 0.05, UiTheme.OUTLINE, true, -1.0, true)
	for i in 3:
		var dir := Vector2.from_angle(TAU * i / 3.0 - PI / 2.0)
		ci.draw_line(wheel, wheel + dir * h * 0.17, UiTheme.OUTLINE, line, true)
