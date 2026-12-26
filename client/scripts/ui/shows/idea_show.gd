class_name IdeaShow
extends DividendShow
## Common ground for the other dividend day scenes: the same shots, agenda,
## votes, coins, taps and Skip as the shareholder meeting, in another world.
## A scene draws its world in `_place` (once) and its story in `_item`; the
## rest has a default. Everything is placed by `at`: 0 to 1 across the
## screen, and 0 to 1 from under the big word to above the line at the foot.

## The big word per kind of shot; "intro" has two lines.
var words := {}
## Sounds as the wind-up starts and at the hit.
var sounds := ["", "gavel"]
## How one shot gives way to the next, and its colour.
var wipe := "doors"
var wipe_color := UiTheme.ROYAL
var plaque := "WINNER"
## How high coins fly, in parts of the scene's height.
var lift := 0.22
## Whether coins that have arrived stay in sight.
var keep_coins := true

## The shot being drawn: its kind, seconds since the hit and in all, second
## of the hit, players at the side, majority, company.
var kind := ""
var since := 0.0
var now := 0.0
var hit := 0.0
var n := 0
var who := -1
var company := 0
var sh := {}
## How much of a standing player's height is over the hips, about.
const UPPER := 0.88

var _tags := []
var _feet := {}
var _boss_foot := Vector2.ZERO
var _boss_h := 0.0


func _place() -> void:
	pass


func _item() -> void:
	pass


func _draw_room() -> void:
	g = _room
	_place()
	# Dusk behind the agenda, whatever the scene's sky.
	var night := Color(UiTheme.NIGHT, 0.75)
	g.draw_polygon(PackedVector2Array([Vector2(-40, -40), Vector2(size.x + 40, -40), Vector2(size.x + 40, _card_bottom()), Vector2(-40, _card_bottom())]), PackedColorArray([night, night, Color(night, 0.0), Color(night, 0.0)]))


func _draw_item(shot: Dictionary, t: float) -> void:
	_read(shot, t)
	_item()
	for tag in _tags:
		_name_tag(tag[0], tag[1], tag[2])
	_draw_line(shot, t)


func _read(shot: Dictionary, t: float) -> void:
	sh = shot
	now = t
	hit = shot["hit"]
	kind = shot["kind"]
	since = t - hit
	n = shot.get("side", []).size()
	who = shot.get("winner", -1)
	company = shot.get("company", 0)
	_tags = []
	_feet = {}


func _draw_intro(t: float) -> void:
	_read(_shots[_shot], t)
	var many := _seats.size()
	for i in many:
		var foot := at(col(i, many), 1.0)
		var rise := (1.0 - _back_out(clampf((t - i * 0.05) / 0.3, 0.0, 1.0))) * hh(0.5)
		stand(i, foot + Vector2(0, rise - absf(sin(t * 7.0 + i * 0.9)) * 6.0 * s), size_for(many), Mood.HAPPY, t + i)
		_tags.append([i, foot, u(0.94 / many)])
	for tag in _tags:
		_name_tag(tag[0], tag[1], tag[2])


## Only coins on the move shake the scene.
func _bangs(shot: Dictionary) -> bool:
	return shot["kind"] == "passed"


func _word_lines(shot: Dictionary) -> Array:
	var w = words.get(String(shot["kind"]))
	if w == null or (shot["kind"] == "tied" and shot["side"].is_empty()):
		return super(shot)
	return w if w is Array else [w]


func _cues(shot: Dictionary) -> Array:
	var list := super(shot)
	if shot.has("company"):
		list[1] = [shot["hit"], sounds[1] if shot["kind"] == "passed" else "place", 0.0]
		if sounds[0] != "":
			list.append([shot["hit"] - 0.4, sounds[0], -3.0])
	return list


# ---------------------------------------------------------------------------
# Where things go
# ---------------------------------------------------------------------------

func _screen_box() -> Rect2:
	return Rect2(size.x * 0.06, _card_bottom() + 14.0 * s, size.x * 0.88, 172.0 * s)


## The company's sign, which comes down on two cords.
func _draw_screen() -> void:
	if _shot < 0 or not _shots[_shot].has("company"):
		return
	var which: int = _shots[_shot]["company"]
	var up := pow(1.0 - clampf((_pose_time() - 0.05) / 0.28, 0.0, 1.0), 3.0)
	var h := 54.0 * s
	var y := lerpf(14.0 * s, -h - 6.0 * s, up)
	_wall.draw_set_transform(_base.origin)
	var font := UiTheme.display_font()
	var fit := _fit_text(font, Companies.name_of(which), _px(23), size.x * 0.68)
	var w := float(fit[2]) + 82.0 * s
	var box := Rect2((size.x - w) / 2.0, y, w, h)
	for x in [box.position.x + 24.0 * s, box.end.x - 24.0 * s]:
		_wall.draw_line(Vector2(x, -10.0 * s), Vector2(x, y + 4.0 * s), UiTheme.OUTLINE, 3.0 * s)
	_wall.draw_style_box(_box(Companies.color_of(which), 14.0, 2.5, 4.0), box)
	var mid := y + h / 2.0 - 2.0 * s
	_wall.draw_circle(Vector2(box.position.x + 32.0 * s, mid), 20.0 * s, Companies.CARD_FACE, true, -1.0, true)
	_logo(_wall, which, Vector2(box.position.x + 32.0 * s, mid), 29.0 * s)
	_wall.draw_string(font, Vector2(box.position.x + 62.0 * s, mid + int(fit[1]) * 0.36), fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fit[1], Companies.band_text_color(which))


func at(x: float, y: float) -> Vector2:
	var top := _card_bottom() + 176.0 * s
	return Vector2(size.x * x, lerpf(top, _plate_top() - 30.0 * s, y))


## A height in parts of the scene's.
func hh(v: float) -> float:
	return at(0, v).y - at(0, 0).y


## A length in parts of the screen's width.
func u(v: float) -> float:
	return size.x * v


## Player `i` of `many` side by side.
func col(i: int, many: int, middle := 0.5, span := 0.94) -> float:
	return middle + (i - (many - 1) / 2.0) * minf(0.34, span / maxi(many, 1))


func size_for(many: int, span := 0.94) -> float:
	return minf(hh(0.27), u(minf(0.34, span / maxi(many, 1))) * 1.12)


## 0 to 1 between two moments of the shot; `out` slows down, `back` swings
## past its end.
func ramp(from: float, to: float) -> float:
	return clampf((now - from) / (to - from), 0.0, 1.0)


func out(k: float) -> float:
	return 1.0 - pow(1.0 - k, 3.0)


func back(k: float) -> float:
	return _back_out(k) if k > 0.0 else 0.0


## 1 at the hit and quickly gone.
func ring(seconds := 0.4) -> float:
	return clampf(1.0 - since / seconds, 0.0, 1.0) if since >= 0.0 else 0.0


# ---------------------------------------------------------------------------
# Players
# ---------------------------------------------------------------------------

## A player on their feet.
func stand(seat: int, foot: Vector2, h: float, mood: Mood, t: float, opts := {}) -> void:
	opts["seated"] = false
	opts["legs"] = AvatarArt.LEGS
	_person(foot - Vector2(0, AvatarArt.LEGS * h * UPPER), h * UPPER, seat, mood, t, opts)


func side_mood(i: int) -> Mood:
	if since >= 0.0:
		return Mood.GLUM if kind == "passed" and sh["side"][i]["coins"] > 0 else Mood.SHRUG
	return Mood.WORRIED if who >= 0 and now > VOTE_AT + 0.3 else Mood.CALM


func boss_mood() -> Mood:
	if since < 0.0:
		return Mood.CALM
	return Mood.HAPPY if kind == "passed" else Mood.SHRUG


## Player `i` at the side with their vote. `legs` false hides them behind
## something; `named` false leaves the name to the scene.
func holder(i: int, foot: Vector2, h: float, legs := true, named := true, opts := {}) -> void:
	var p: Dictionary = sh["side"][i]
	var jump := sin(clampf(since / 0.28, 0.0, 1.0) * PI) * 16.0 * s if who >= 0 and since > 0.0 and not still else 0.0
	opts.merge({"votes": p["votes"], "company": company, "up": _vote_up(now, i), "side": 1.0})
	var spot := foot - Vector2(0, jump)
	if legs:
		stand(p["seat"], spot, h, side_mood(i), now + i, opts)
	else:
		opts["seated"] = false
		_person(spot, h, p["seat"], side_mood(i), now + i, opts)
	_feet[i] = foot - Vector2(0, h * 0.45)
	if named:
		_tags.append([p["seat"], foot, h * 1.15])


## Everyone at the side in one row.
func team(y := 1.0, middle := 0.48, span := 0.92) -> void:
	for i in n:
		holder(i, at(col(i, n, middle, span), y), size_for(n, span))


## The majority, when there is one.
func boss(foot: Vector2, h: float, legs := true, named := true, opts := {}) -> void:
	_boss_foot = foot
	_boss_h = h
	if who < 0:
		return
	opts.merge({"votes": sh["votes"], "company": company, "up": _vote_up(now, n), "lit": since >= 0.0, "side": -1.0})
	var bob := absf(sin(since * 8.0)) * 6.0 * s if kind == "passed" and since > 0.3 and not still else 0.0
	if legs:
		stand(who, foot - Vector2(0, bob), h, boss_mood(), now, opts)
	else:
		opts["seated"] = false
		_person(foot - Vector2(0, bob), h, who, boss_mood(), now, opts)
	if named:
		_tags.append([who, foot, h * 1.3])


## Everyone in one row, the majority in the middle and a little larger.
func lineup(y := 1.0, middle := 0.48, span := 0.92) -> void:
	var many := n + (1 if who >= 0 else 0)
	var h := size_for(many, span)
	for i in n:
		holder(i, at(col(i + (1 if who >= 0 and i >= n / 2 else 0), many, middle, span), y), h)
	if who >= 0:
		boss(at(col(n / 2, many, middle, span), y), h * 1.15, true, true, {"side": 1.0})


## For "grip": the hand of someone `h` high at `foot` on the point `p`.
func reach(foot: Vector2, h: float, p: Vector2, legs := true) -> Vector2:
	return (p - foot) / (h * UPPER) - Vector2(0, -AvatarArt.LEGS) if legs else (p - foot) / h


# ---------------------------------------------------------------------------
# Coins
# ---------------------------------------------------------------------------

## The points a coin of payer `i` goes by on its way.
func _way(i: int) -> Array:
	return [_feet.get(i, at(0.5, 1.0))]


## Where coin `k` of `total` ends: in stacks by the majority's feet.
func _land(k: int, total: int) -> Vector2:
	var stacks := (total + STACK - 1) / STACK
	return _boss_foot + Vector2(_boss_h * 0.5 + (k / STACK) * 24.0 * s if stacks > 0 else 0.0, -4.0 * s - (k % STACK) * 5.0 * s)


func _draw_coins(shot: Dictionary, after: float) -> void:
	var total: int = shot["total"]
	var from: Array[int] = shot["coins"]
	var landed := 0
	for k in from.size():
		var f := (after - _leaving(k, total)) / COIN_FLIGHT
		var home := _land(k, total)
		if f >= 1.0:
			landed += 1
			if keep_coins:
				_flat_coin(home, 12.0 * s, true)
		elif f > 0.0 and not still:
			var pts := _way(from[k])
			pts.append(home)
			var p: Vector2
			if pts.size() == 2:
				var a: Vector2 = pts[0]
				p = a.lerp(home, f) - Vector2(0, sin(f * PI) * hh(lift))
			else:
				p = along(pts, smoothstep(0.0, 1.0, f))
			g.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(maxf(absf(cos(f * PI * 4.0)), 0.15), 1.0), 0.0, p))
			CapitalChip.coin(g, Vector2.ZERO, 12.0 * s, f > 0.45)
			g.draw_set_transform_matrix(_base)
	var last := _landing(landed - 1, total) if landed > 0 else 0.0
	var pop := clampf(1.0 - (after - last) / 0.15, 0.0, 1.0) if landed > 0 and not still else 0.0
	if landed == 0:
		_draw_plate("You have the majority" if who == _my_seat else "%s has the majority" % _name(who, 12), 1.0)
	else:
		_draw_plate("You collect" if who == _my_seat else "%s collects" % _name(who, 12), 1.0, landed, pop)


## The point `k` of the way along `pts`.
static func along(pts: Array, k: float) -> Vector2:
	var length := 0.0
	for i in pts.size() - 1:
		length += pts[i].distance_to(pts[i + 1])
	var left := length * k
	for i in pts.size() - 1:
		var d: float = pts[i].distance_to(pts[i + 1])
		if left <= d and d > 0.0:
			return pts[i].lerp(pts[i + 1], left / d)
		left -= d
	return pts[-1]


# ---------------------------------------------------------------------------
# Drawing, with the ink edge everything in the game has
# ---------------------------------------------------------------------------

func bx(r: Rect2, c: Color, radius := 6.0, edge := 2.0) -> void:
	g.draw_style_box(_box(c, radius, edge), r)


## A box by its centre, `w` and `h` in parts of the screen's width.
func box_at(p: Vector2, w: float, h: float, c: Color, radius := 6.0, edge := 2.0) -> void:
	bx(Rect2(p - Vector2(u(w), u(h)) / 2.0, Vector2(u(w), u(h))), c, radius, edge)


func ci(p: Vector2, r: float, c: Color, edge := 2.0) -> void:
	if edge > 0.0:
		g.draw_circle(p, r + edge * s * 0.5, UiTheme.OUTLINE, true, -1.0, true)
	g.draw_circle(p, r - edge * s * 0.5, c, true, -1.0, true)


func pg(pts: Array, c: Color, edge := 2.0) -> void:
	var p := PackedVector2Array(pts)
	g.draw_colored_polygon(p, c)
	if edge > 0.0:
		p.append(p[0])
		g.draw_polyline(p, UiTheme.OUTLINE, edge * s, true)


func ln(a: Vector2, b: Vector2, c: Color, wide: float, edge := 1.6) -> void:
	if edge > 0.0:
		var d := (b - a).normalized() * edge * s
		g.draw_line(a - d, b + d, UiTheme.OUTLINE, (wide + edge * 2.0) * s, true)
	g.draw_line(a, b, c, wide * s, true)


func tx(text: String, p: Vector2, dp: float, c: Color, room := 2.0) -> void:
	var font := UiTheme.display_font()
	var fit := _fit_text(font, text, _px(dp), u(room))
	g.draw_string(font, p + Vector2(-float(fit[2]) / 2.0, int(fit[1]) * 0.36), fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fit[1], c)


func lg(p: Vector2, r: float, which := -1) -> void:
	var c := company if which < 0 else which
	ci(p, r, Companies.color_of(c))
	ci(p, r * 0.76, Companies.CARD_FACE, 0.0)
	_logo(g, c, p, r * 1.1)


func tf(p: Vector2, rot := 0.0, scale_by := Vector2.ONE) -> void:
	g.draw_set_transform_matrix(_base * Transform2D(rot, scale_by, 0.0, p))


func un() -> void:
	g.draw_set_transform_matrix(_base)


## Colours one under the other from `y0` to `y1`, blended.
func sky(cols: Array, y0 := -40.0, y1 := -1.0) -> void:
	var foot := y1 if y1 >= 0.0 else size.y + 40.0
	var step := (foot - y0) / maxi(cols.size() - 1, 1)
	for i in cols.size() - 1:
		var a := y0 + i * step
		g.draw_polygon(PackedVector2Array([Vector2(-40, a), Vector2(size.x + 40, a), Vector2(size.x + 40, a + step), Vector2(-40, a + step)]),
			PackedColorArray([cols[i], cols[i], cols[i + 1], cols[i + 1]]))


func ground(y: float, c: Color, edge := 3.0) -> void:
	g.draw_rect(Rect2(-40, y, size.x + 80, size.y - y + 80), c)
	if edge > 0.0:
		g.draw_line(Vector2(-40, y), Vector2(size.x + 40, y), UiTheme.OUTLINE, edge * s)


func hills(y: float, tall: float, c: Color, phase := 0.0) -> void:
	var pts := PackedVector2Array([Vector2(-40, size.y + 100.0 * s)])
	for i in 31:
		var x := -40.0 + (size.x + 80.0) * i / 30.0
		pts.append(Vector2(x, y - (sin(i * 0.42 + phase) * 0.6 + sin(i * 0.23 + phase * 2.0) * 0.4) * tall))
	pts.append(Vector2(size.x + 40, size.y + 100.0 * s))
	g.draw_colored_polygon(pts, c)


func cloud(p: Vector2, r: float, c := Color.WHITE) -> void:
	for b in [[-1.0, 0.15, 0.62], [0.0, -0.2, 0.9], [1.0, 0.1, 0.7], [0.4, 0.3, 0.6], [-0.4, 0.3, 0.6]]:
		g.draw_circle(p + Vector2(b[0], b[1]) * r, b[2] * r, c, true, -1.0, true)


func stars(count: int, y1: float, rng_seed := 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in count:
		g.draw_circle(Vector2(rng.randf() * size.x, rng.randf() * y1), rng.randf_range(0.7, 2.0) * s, Color(1, 1, 1, rng.randf_range(0.4, 0.95)))


func city(y: float, tall: float, c: Color, lit: Color, rng_seed := 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var x := -20.0
	while x < size.x + 20.0:
		var w := rng.randf_range(30.0, 60.0) * s
		var h := tall * rng.randf_range(0.4, 1.0)
		g.draw_rect(Rect2(x, y - h, w - 2.0 * s, h), c)
		var wy := y - h + 8.0 * s
		while wy < y - 8.0 * s:
			for i in int((w - 10.0 * s) / (10.0 * s)):
				if rng.randf() < 0.45:
					g.draw_rect(Rect2(x + (6.0 + i * 10.0) * s, wy, 5.0 * s, 6.0 * s), lit)
			wy += 12.0 * s
		x += w


## A star-shaped flash that opens from `p` at the hit.
func burst(p: Vector2, r: float, c := UiTheme.GOLD, seconds := 0.35) -> void:
	var k := since / seconds
	if k < 0.0 or k >= 1.0 or still or kind != "passed":
		return
	for layer in 2:
		var pts := PackedVector2Array()
		for i in 28:
			var far := r * (0.3 + 0.7 * out(k)) * (1.0 if layer == 0 else 0.66) * (1.0 if i % 2 == 0 else 0.66)
			pts.append(p + Vector2.from_angle(TAU * i / 28.0 + layer * 0.1) * far)
		g.draw_colored_polygon(pts, Color(c if layer == 0 else c.lightened(0.5), 1.0 - k * k))


## Paper, coins or water thrown up from `p` at the hit, and falling.
func spray(p: Vector2, cols: Array, many := 24, power := 1.0, seconds := 1.4) -> void:
	if since < 0.0 or since > seconds or still:
		return
	for i in many:
		var a := -PI / 2.0 + (float(i * 37 % 100) / 100.0 - 0.5) * 2.2
		var v := Vector2.from_angle(a) * hh(0.55 + 0.5 * float(i * 61 % 100) / 100.0) * power
		var q := p + v * since + Vector2(0, hh(1.0) * since * since)
		tf(q, since * 6.0 + i, Vector2(1.0, maxf(0.25, absf(cos(since * 9.0 + i)))))
		g.draw_rect(Rect2(-5.0 * s, -3.5 * s, 10.0 * s, 7.0 * s), Color(cols[i % cols.size()], clampf((seconds - since) * 3.0, 0.0, 1.0)))
	un()


func smoke(p: Vector2, r: float, since_when: float, c := Color(1, 1, 1, 0.85)) -> void:
	for i in 7:
		var k := since_when - i * 0.05
		if k > 0.0 and k < 1.0:
			g.draw_circle(p + Vector2((i - 3) * r * 0.5 * (1.0 + k), -r * k * (1.0 + i % 3)), r * (0.35 + 0.5 * k), Color(c, c.a * (1.0 - k)), true, -1.0, true)


func gear(p: Vector2, r: float, turn: float, c: Color) -> void:
	var pts := []
	for i in 40:
		var far := r if i % 4 < 2 else r * 0.8
		pts.append(p + Vector2.from_angle(turn + TAU * i / 40.0) * far)
	pg(pts, c)
	ci(p, r * 0.32, c.darkened(0.4))


func wheel(p: Vector2, r: float, turn: float, c: Color) -> void:
	ci(p, r, UiTheme.OUTLINE)
	ci(p, r * 0.8, c, 0.0)
	for i in 3:
		var d := Vector2.from_angle(turn + PI * i / 3.0) * r * 0.75
		g.draw_line(p - d, p + d, UiTheme.OUTLINE, 2.5 * s)
	ci(p, r * 0.22, UiTheme.GOLD)


# ---------------------------------------------------------------------------
# The end, and the way from shot to shot
# ---------------------------------------------------------------------------

func _title(_n: int) -> String:
	return plaque


func _draw_plaque(desk: float, title: String) -> void:
	super(desk, title if _shots[_shot].get("winners", []).size() < 2 else "JOINT WINNERS")


func _draw_seat(_foot: Vector2, _h: float, _t: float) -> void:
	pass


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(size.x * 0.16, desk, size.x * 0.68, size.y), UiTheme.GOLD_PALE, 8.0, 2.5)
	bx(Rect2(size.x * 0.05, desk + 80.0 * s, size.x * 0.9, size.y), UiTheme.GOLD, 8.0, 2.5)
	_draw_plaque(desk - 14.0 * s, plaque)


func _draw_doors() -> void:
	if wipe == "doors":
		super()
		return
	var k := _shut()
	if k <= 0.0:
		return
	var on := _doors
	var top := _card_bottom() + 7.0 * s
	var c := wipe_color
	match wipe:
		"shutter":
			var foot := lerpf(top - 20.0 * s, size.y + 20.0 * s, k)
			on.draw_rect(Rect2(-20, top, size.x + 40, foot - top), c)
			var y := foot - 30.0 * s
			while y > top:
				on.draw_line(Vector2(-20, y), Vector2(size.x + 20, y), c.darkened(0.35), 3.0 * s)
				y -= 30.0 * s
			on.draw_rect(Rect2(-20, foot - 14.0 * s, size.x + 40, 14.0 * s), UiTheme.GOLD)
			on.draw_line(Vector2(-20, foot), Vector2(size.x + 20, foot), UiTheme.OUTLINE, 4.0 * s)
		"curtain":
			for side in 2:
				for i in 5:
					var w := size.x * 0.115
					var x := (i + 0.5) * w * k - w * 0.6 * (1.0 - k) * 2.0
					if side == 1:
						x = size.x - x
					on.draw_style_box(_box(c.darkened(0.12 * (i % 2)), 30.0, 2.0), Rect2(x - w * 0.6, top - 40.0 * s, w * 1.2, size.y - top + 80.0 * s))
			on.draw_rect(Rect2(-20, top - 44.0 * s, 1, 1), c)
		"iris":
			var far := size.length() * 0.62
			var hole := far * (1.0 - k)
			on.draw_arc(Vector2(size.x / 2.0, size.y * 0.6), (hole + far * 1.2) / 2.0, 0.0, TAU, 64, c, far * 1.2 - hole)
			on.draw_arc(Vector2(size.x / 2.0, size.y * 0.6), hole, 0.0, TAU, 64, UiTheme.OUTLINE, 5.0 * s)
		"slabs":
			for i in 5:
				var h := (size.y - top) / 5.0 + 2.0
				var from := -size.x - 60.0 if i % 2 == 0 else size.x + 60.0
				on.draw_style_box(_box(c.lightened(0.07 * (i % 2)), 0.0, 2.0), Rect2(lerpf(from, -20.0, k), top + i * h, size.x + 40.0, h + 4.0))
		"clouds":
			for i in 14:
				var side := -1.0 if i % 2 == 0 else 1.0
				var y := top + (size.y - top) * (i / 13.0)
				var r := size.x * 0.34
				var x := size.x / 2.0 + side * lerpf(size.x * 0.5 + r * 1.2, size.x * 0.24, k)
				on.draw_circle(Vector2(x, y), r, c if i % 4 < 2 else c.darkened(0.06), true, -1.0, true)
		"wave":
			var pts := PackedVector2Array([Vector2(-40, size.y + 100.0 * s)])
			var y := lerpf(size.y + 60.0 * s, top - 20.0 * s, k)
			for i in 25:
				pts.append(Vector2(-40.0 + (size.x + 80.0) * i / 24.0, y + sin(i * 1.05 + k * 4.0) * 16.0 * s))
			pts.append(Vector2(size.x + 40, size.y + 100.0 * s))
			on.draw_colored_polygon(pts, c)
			on.draw_polyline(pts.slice(1, -1), Color.WHITE, 6.0 * s, true)
