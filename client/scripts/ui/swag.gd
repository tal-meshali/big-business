class_name Swag
extends RefCounted
## Swag: the prestige mark a player wears on their avatar, for everyone to
## see (docs/design/engagement-plan.md). Founder gets a gold ring and a
## crown medal, Designer a blue ring and a paint brush medal; Founder
## outranks Designer. The server decides the tier (server/src/match/swag.ts)
## and sends it on table seats, in get_profile and in the account metadata
## that the friends list carries.
##
## Everything is drawn with draw_* calls so one look serves every avatar,
## from a 32 px friend row to the profile card.

const FOUNDER := "founder"
const DESIGNER := "designer"

## Ring colours: [band, shade, highlight]. WHY three: one flat colour reads
## as a plain outline; a darker lower band and a light top arc read as metal
## or enamel, in the glossy look of the coins.
const GOLD_RING := [Color("#FFC83D"), Color("#E08A00"), Color("#FFF0A0")]
const BLUE_RING := [Color("#3D8BFF"), Color("#1E56C7"), Color("#A9D0FF")]


## The tier in an account's metadata JSON (Nakama ApiUser.metadata), "" for none.
static func from_metadata(meta: String) -> String:
	if meta.is_empty():
		return ""
	var parsed = JSON.parse_string(meta)
	if typeof(parsed) != TYPE_DICTIONARY:
		return ""
	return normalize(String(parsed.get("swag", "")))


## Only the tiers this client can draw; anything else shows no swag.
static func normalize(tier: String) -> String:
	return tier if tier == FOUNDER or tier == DESIGNER else ""


static func ring_colors(tier: String) -> Array:
	return GOLD_RING if tier == FOUNDER else BLUE_RING


## What the tier says, for tooltips and screen readers.
static func title(tier: String) -> String:
	match tier:
		FOUNDER:
			return "Founder"
		DESIGNER:
			return "Designer"
	return ""


## The avatar disc: ink edge at `r`, then the tier's ring (or a plain white
## ring without swag), then `fill`. Returns the fill's radius, where the
## caller draws the initial. `u` is design points to px; `dim` greys the
## whole thing for a disconnected seat.
static func draw_disc(ci: CanvasItem, c: Vector2, r: float, u: float, fill: Color, tier: String, plain_ring := Color.WHITE, dim := false) -> float:
	ci.draw_circle(c, r, UiTheme.OUTLINE, true, -1.0, true)
	if tier.is_empty():
		ci.draw_circle(c, r - 1.3 * u, plain_ring, true, -1.0, true)
		var inner := r - 2.6 * u
		ci.draw_circle(c, inner, fill, true, -1.0, true)
		return inner
	var cols := ring_colors(tier)
	var band: Color = cols[0]
	var shade: Color = cols[1]
	var shine: Color = cols[2]
	if dim:
		band = band.lerp(Color.GRAY, 0.6)
		shade = shade.lerp(Color.GRAY, 0.6)
		shine = shine.lerp(Color.GRAY, 0.6)
	# WHY wider than the plain ring: at 28 px it must read as a colour, not
	# a hairline; the fill gives up about one point for it.
	var outer := r - 1.1 * u
	var width := maxf(2.4 * u, r * 0.17)
	ci.draw_circle(c, outer, shade, true, -1.0, true)
	# The band sits a little high in the shade, so the lower edge looks deeper.
	ci.draw_circle(c + Vector2(0, -0.35 * u), outer - 0.5 * u, band, true, -1.0, true)
	var mid := outer - width * 0.45
	ci.draw_arc(c, mid, PI * 1.12, PI * 1.62, 16, shine, maxf(1.0, width * 0.32), true)
	var inner2 := outer - width
	# WHY a full ink line inside the band: the local player's own fill is a
	# pale gold, and without it a gold ring melts into it.
	var line := maxf(1.0, 1.2 * u)
	ci.draw_circle(c, inner2, UiTheme.OUTLINE, true, -1.0, true)
	ci.draw_circle(c, inner2 - line, fill, true, -1.0, true)
	return inner2 - line


## The medal on the avatar's upper right: the crown or the paint brush on
## an enamel disc in the ring's colour. Nothing for no tier.
static func draw_medal(ci: CanvasItem, c: Vector2, r: float, u: float, tier: String, dim := false) -> void:
	if tier.is_empty():
		return
	var cols := ring_colors(tier)
	var m := maxf(r * 0.48, 6.5 * u)
	var at := c + Vector2.from_angle(-PI / 4.0) * r * 0.9
	var edge := maxf(1.0, 1.1 * u)
	var fill: Color = cols[0] if not dim else Color(cols[0]).lerp(Color.GRAY, 0.6)
	# A drop of ink below, like the coins, so the medal sits on the avatar.
	ci.draw_circle(at + Vector2(0, edge), m, UiTheme.OUTLINE, true, -1.0, true)
	ci.draw_circle(at, m, UiTheme.OUTLINE, true, -1.0, true)
	ci.draw_circle(at, m - edge, cols[1], true, -1.0, true)
	ci.draw_circle(at + Vector2(0, -0.3 * edge), m - edge * 1.4, fill, true, -1.0, true)
	var k := (m - edge) * 0.78
	if tier == FOUNDER:
		_draw_crown(ci, at + Vector2(0, 0.06 * k), k, edge)
	else:
		_draw_brush(ci, at, k, edge, cols[0])


## A three-point crown in solid ink with cream jewels on its tips.
## WHY ink, not cream: on the gold medal a pale crown all but vanished at
## the seat size; the dark silhouette reads at a glance.
static func _draw_crown(ci: CanvasItem, at: Vector2, k: float, edge: float) -> void:
	var pts := PackedVector2Array([
		Vector2(-0.66, 0.46), Vector2(0.66, 0.46), Vector2(0.74, -0.34), Vector2(0.34, 0.02),
		Vector2(0.0, -0.56), Vector2(-0.34, 0.02), Vector2(-0.74, -0.34),
	])
	var shape := _place(pts, at, k, 0.0)
	_outlined(ci, shape, UiTheme.OUTLINE, edge)
	# A gold line across the crown's foot, so it reads as a crown, not a fork.
	var y := at.y + 0.3 * k
	ci.draw_line(Vector2(at.x - 0.5 * k, y), Vector2(at.x + 0.5 * k, y), UiTheme.GOLD, maxf(1.0, k * 0.12), true)
	for tip in [Vector2(-0.74, -0.34), Vector2(0.0, -0.56), Vector2(0.74, -0.34)]:
		var p: Vector2 = at + tip * k
		ci.draw_circle(p, k * 0.17 + edge * 0.5, UiTheme.OUTLINE, true, -1.0, true)
		ci.draw_circle(p, k * 0.17, UiTheme.CREAM, true, -1.0, true)


## A paint brush laid corner to corner: cream handle, metal ferrule, and a
## bristle tip dipped in gold paint.
static func _draw_brush(ci: CanvasItem, at: Vector2, k: float, edge: float, _enamel: Color) -> void:
	var tilt := PI / 4.0
	var handle := _place(PackedVector2Array([Vector2(-0.12, -0.98), Vector2(0.12, -0.98), Vector2(0.15, -0.06), Vector2(-0.15, -0.06)]), at, k, tilt)
	_outlined(ci, handle, UiTheme.CREAM, edge)
	var ferrule := _place(PackedVector2Array([Vector2(-0.2, -0.1), Vector2(0.2, -0.1), Vector2(0.2, 0.18), Vector2(-0.2, 0.18)]), at, k, tilt)
	_outlined(ci, ferrule, Color("#C9D3E6"), edge)
	var bristles := _place(PackedVector2Array([
		Vector2(-0.2, 0.18), Vector2(0.2, 0.18), Vector2(0.24, 0.42), Vector2(0.1, 0.74),
		Vector2(0.0, 0.98), Vector2(-0.1, 0.74), Vector2(-0.24, 0.42),
	]), at, k, tilt)
	_outlined(ci, bristles, UiTheme.CREAM, edge)
	# The paint on the tip: the lower half of the bristles, in gold.
	var paint := _place(PackedVector2Array([
		Vector2(-0.22, 0.5), Vector2(0.22, 0.5), Vector2(0.1, 0.74), Vector2(0.0, 0.94), Vector2(-0.1, 0.74),
	]), at, k, tilt)
	ci.draw_colored_polygon(paint, UiTheme.GOLD)


## `pts` in unit space, scaled by `k`, turned by `angle`, moved to `at`.
static func _place(pts: PackedVector2Array, at: Vector2, k: float, angle: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(at + p.rotated(angle) * k)
	return out


## A filled polygon with an ink outline of width `edge`.
static func _outlined(ci: CanvasItem, pts: PackedVector2Array, fill: Color, edge: float) -> void:
	ci.draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, UiTheme.OUTLINE, edge, true)
