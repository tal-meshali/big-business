class_name AvatarFrames
extends RefCounted
## The frames an avatar can wear round its portrait, drawn as swag for the
## whole table to see (server/src/match/avatar.ts sells them or unlocks them
## by level). "frame_plain" is the ring of the player's role (Swag.draw_disc);
## every other frame takes the ring's place, and the role keeps its medal.
##
## A frame stays inside `r`, so the turn timer can run round it.

## [band, shade, highlight], as Swag's rings.
const METAL := {
	"frame_copper": [Color("#E38A54"), Color("#A9552A"), Color("#FFD2AE")],
	"frame_pinstripe": [Color("#34407C"), Color("#1D2450"), Color("#7E8CD0")],
	"frame_candy": [Color("#FFFFFF"), Color("#D9C8DE"), Color("#FFFFFF")],
	"frame_silver": [Color("#D3DBEC"), Color("#8C97B5"), Color("#FFFFFF")],
	"frame_laurel": [Color("#2F8F5B"), Color("#1B6440"), Color("#7ED9A2")],
	"frame_diamond": [Color("#8EDCF7"), Color("#4A9CD6"), Color("#F2FDFF")],
}


## The disc with its frame; returns the radius left for the portrait. The
## arguments are those of Swag.draw_disc.
static func draw(ci: CanvasItem, c: Vector2, r: float, u: float, fill: Color, frame: String, tier: String, plain_ring := Color.WHITE, dim := false) -> float:
	if not METAL.has(frame):
		return Swag.draw_disc(ci, c, r, u, fill, tier, plain_ring, dim)
	var cols: Array = METAL[frame]
	# Thinner at the table: a frame must not cost the face its size.
	var width := maxf(2.4 * u, r * (0.14 if r < 20.0 * u else 0.2))
	var outer := r - 1.1 * u
	var mid := outer - width * 0.5
	ci.draw_circle(c, r, UiTheme.OUTLINE, true, -1.0, true)
	ci.draw_circle(c, outer, _tone(cols[1], dim), true, -1.0, true)
	ci.draw_circle(c + Vector2(0, -0.35 * u), outer - 0.5 * u, _tone(cols[0], dim), true, -1.0, true)
	match frame:
		"frame_pinstripe":
			for i in 28:
				var a := TAU * i / 28.0
				ci.draw_line(c + Vector2.from_angle(a) * (outer - width), c + Vector2.from_angle(a) * (outer - 0.6 * u), _tone(Color("#C9D3FF"), dim), maxf(1.0, r * 0.03), true)
		"frame_candy":
			var n := 10
			for i in n:
				var a := TAU * i / n
				var stripe := PackedVector2Array()
				# Slanted: the inner edge runs ahead of the outer one.
				for k in 4:
					stripe.append(c + Vector2.from_angle(a + TAU / n * 0.5 * k / 3.0) * outer)
				for k in range(3, -1, -1):
					stripe.append(c + Vector2.from_angle(a + 0.22 + TAU / n * 0.5 * k / 3.0) * (outer - width))
				ci.draw_colored_polygon(stripe, _tone(Color("#F0445E"), dim))
		"frame_laurel":
			_laurel(ci, c, mid, width, dim)
		"frame_silver":
			for i in 8:
				var p := c + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * mid
				ci.draw_circle(p, width * 0.24, _tone(cols[1], dim), true, -1.0, true)
				ci.draw_circle(p - Vector2.ONE * width * 0.05, width * 0.16, _tone(cols[2], dim), true, -1.0, true)
	if frame != "frame_candy" and frame != "frame_laurel":
		ci.draw_arc(c, mid + width * 0.05, PI * 1.12, PI * 1.62, 16, _tone(cols[2], dim), maxf(1.0, width * 0.3), true)
	if frame == "frame_diamond":
		_gems(ci, c, mid, width, u, dim)
	var inner := outer - width
	var line := maxf(1.0, 1.1 * u)
	ci.draw_circle(c, inner, UiTheme.OUTLINE, true, -1.0, true)
	ci.draw_circle(c, inner - line, fill, true, -1.0, true)
	return inner - line


## Gold leaves climbing both sides, open at the top.
static func _laurel(ci: CanvasItem, c: Vector2, mid: float, width: float, dim: bool) -> void:
	var gold := _tone(UiTheme.GOLD, dim)
	for side: float in [-1.0, 1.0]:
		for i in 7:
			var a := PI / 2.0 - side * (0.2 + i * 0.4)
			var p := c + Vector2.from_angle(a) * mid
			var along := Vector2.from_angle(a - side * PI / 2.0)
			var across := Vector2.from_angle(a)
			for lean: float in [-1.0, 1.0]:
				var tip := p + along * width * 0.55 + across * lean * width * 0.4
				var foot := p - along * width * 0.35
				var bend := (tip - foot).orthogonal() * 0.26
				var belly := (foot + tip) / 2.0
				ci.draw_colored_polygon(PackedVector2Array([foot, belly + bend, tip, belly - bend]), gold)


## Six cut stones round the ring.
static func _gems(ci: CanvasItem, c: Vector2, mid: float, width: float, u: float, dim: bool) -> void:
	var k := width * 0.62
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		var out := Vector2.from_angle(a)
		var side := out.orthogonal()
		var p := c + out * (mid - 0.2 * u)
		var pts := PackedVector2Array([p + out * k * 0.75, p + side * k, p - out * k * 0.75, p - side * k])
		ci.draw_colored_polygon(pts, _tone(Color.WHITE, dim))
		ci.draw_colored_polygon(PackedVector2Array([pts[1], pts[2], pts[3]]), _tone(Color("#B9ECFF"), dim))
		pts.append(pts[0])
		ci.draw_polyline(pts, UiTheme.OUTLINE, maxf(1.0, 0.8 * u), true)


static func _tone(col: Color, dim: bool) -> Color:
	return col.lerp(Color.GRAY, 0.6) if dim else col
