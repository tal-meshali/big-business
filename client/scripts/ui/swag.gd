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
	# WHY JSON.new(): parse_string logs an error on bad input; metadata is
	# the server's, but a bad row must stay quiet and show no swag.
	var json := JSON.new()
	if json.parse(meta) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return ""
	return normalize(String(json.data.get("swag", "")))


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
## an enamel disc in the ring's colour. Nothing for no tier. `dim` greys
## every colour in it, as draw_disc does for an away seat. `reach` is how
## far out its centre sits and `scale` its radius, both as parts of `r`:
## seats pull it in (SEAT_REACH, SEAT_SCALE) to stay inside the timer.
static func draw_medal(ci: CanvasItem, c: Vector2, r: float, u: float, tier: String, dim := false, reach := 0.9, scale := 0.48) -> void:
	if tier.is_empty():
		return
	var cols := ring_colors(tier)
	var m := maxf(r * scale, 6.5 * u)
	var at := c + Vector2.from_angle(-PI / 4.0) * r * reach
	var edge := maxf(1.0, 1.1 * u)
	var ink := UiTheme.OUTLINE
	# A drop of ink below, like the coins, so the medal sits on the avatar.
	ci.draw_circle(at + Vector2(0, edge), m, ink, true, -1.0, true)
	ci.draw_circle(at, m, ink, true, -1.0, true)
	ci.draw_circle(at, m - edge, _tone(cols[1], dim), true, -1.0, true)
	ci.draw_circle(at + Vector2(0, -0.3 * edge), m - edge * 1.4, _tone(cols[0], dim), true, -1.0, true)
	var k := (m - edge) * 0.8
	# WHY a size switch: small, the crown's jewels read as eyes and the
	# brush's band and ink outline swallow its gold head; only the
	# profile-sized medal (the investor card) gets those details.
	var small := k < 7.5 * u
	if tier == FOUNDER:
		_draw_crown(ci, at + Vector2(0, 0.08 * k), k, small, dim)
	else:
		_draw_brush(ci, at, k, edge, small, dim)


## Where seats put the medal: closer in and a little smaller, so the turn
## timer around the avatar (r + 1.3 to r + 5.7 points) covers at most its
## rim, never the crown or brush.
const SEAT_REACH := 0.75
const SEAT_SCALE := 0.42


static func _tone(col: Color, dim: bool) -> Color:
	return col.lerp(Color.GRAY, 0.6) if dim else col


## A three-point crown in solid ink. WHY ink, not cream: on the gold medal
## a pale crown all but vanished at the seat size; the dark silhouette
## reads at a glance. Large medals add cream jewels on the tips.
static func _draw_crown(ci: CanvasItem, at: Vector2, k: float, small: bool, dim: bool) -> void:
	var tips := PackedVector2Array([Vector2(-0.78, -0.5), Vector2(0.0, -0.74), Vector2(0.78, -0.5)])
	var pts := _place(PackedVector2Array([
		Vector2(-0.64, 0.5), Vector2(0.64, 0.5), tips[2], Vector2(0.34, 0.04),
		tips[1], Vector2(-0.34, 0.04), tips[0],
	]), at, k, 0.0)
	ci.draw_colored_polygon(pts, UiTheme.OUTLINE)
	# WHY a thin outline in the same ink: polygons are not anti-aliased, and
	# the line smooths the stair-steps on the large card.
	_smooth_edge(ci, pts, UiTheme.OUTLINE, maxf(1.0, k * 0.06))
	if small:
		return
	for tip in tips:
		ci.draw_circle(at + tip * k, k * 0.13, _tone(UiTheme.CREAM, dim), true, -1.0, true)


## A paint brush laid corner to corner: a thin ink handle, a metal band,
## and a fat gold head curving to a point. WHY this shape: a head much wider
## than the handle is what tells a brush from a pencil or a pen.
static func _draw_brush(ci: CanvasItem, at: Vector2, k: float, edge: float, small: bool, dim: bool) -> void:
	var tilt := PI / 4.0
	var top := at + Vector2(0, -0.95).rotated(tilt) * k
	var low := at + Vector2(0, -0.02).rotated(tilt) * k
	ci.draw_line(top, low, UiTheme.OUTLINE, maxf(1.5, 0.22 * k), true)
	ci.draw_circle(top, maxf(0.75, 0.11 * k), UiTheme.OUTLINE, true, -1.0, true)
	if not small:
		var band := _place(PackedVector2Array([Vector2(-0.2, -0.1), Vector2(0.2, -0.1), Vector2(0.22, 0.12), Vector2(-0.22, 0.12)]), at, k, tilt)
		_outlined(ci, band, _tone(Color("#C9D3E6"), dim), edge * 0.8)
	var head := _place(PackedVector2Array([
		Vector2(-0.24, 0.12), Vector2(0.24, 0.12), Vector2(0.34, 0.3), Vector2(0.36, 0.46),
		Vector2(0.28, 0.66), Vector2(0.16, 0.84), Vector2(0.08, 1.0), Vector2(-0.06, 0.86),
		Vector2(-0.24, 0.66), Vector2(-0.36, 0.44), Vector2(-0.34, 0.28),
	]), at, k, tilt)
	var gold := _tone(UiTheme.GOLD, dim)
	if small:
		# Gold on the blue enamel needs no ink line; at this size it would
		# leave a dark nib with a speck of gold.
		ci.draw_colored_polygon(head, gold)
		_smooth_edge(ci, head, gold, 0.8)
	else:
		_outlined(ci, head, gold, edge)


## An anti-aliased line around a closed polygon.
static func _smooth_edge(ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, col, width, true)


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
