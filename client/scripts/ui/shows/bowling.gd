extends IdeaShow
## A bowling alley: the company is the ball, the majority bowls, and everyone
## who owes them is a pin.

const LANE_LIGHT := Color("#F3C98B")
const LANE_DARK := Color("#D79A55")
const NEON_PINK := Color("#FF5FA8")
const NEON_BLUE := Color("#4FD8FF")
const PIN_SHADE := Color("#D9D2EE")
const ROLL_SECONDS := 0.42
## Half the pin's outline, base to neck: [height, half width] in parts of the
## player's height. Their own head goes on top.
const PROFILE := [[0.0, 0.11], [0.03, 0.145], [0.14, 0.2], [0.27, 0.225], [0.4, 0.195], [0.5, 0.14], [0.58, 0.115], [0.64, 0.12], [0.66, 0.0]]

static var _outline := PackedVector2Array()
static var _body: ArrayMesh
static var _shade: ArrayMesh


func _init() -> void:
	words = {"intro": ["BUSINESS", "BOWLING"], "passed": "STRIKE!", "tied": "GUTTER BALL!"}
	sounds = ["whoosh", "clank"]
	wipe = "shutter"
	wipe_color = UiTheme.ROYAL
	plaque = "RULES THE LANE"


func _word_lines(shot: Dictionary) -> Array:
	return ["SPARE!"] if shot["kind"] == "passed" and shot["side"].size() == 1 else super(shot)


## A spot on the lane: `x` from -1 (left edge) to 1, `z` from 0 (the bowler)
## to 1 (the pins).
func _lane(x: float, z: float) -> Vector2:
	var k := _depth(z)
	return Vector2(size.x * (0.5 + x * 0.62 * k), lerpf(at(0, 0.36).y, at(0, 1.02).y, (k - 0.5) / 0.5))


## How large a thing at `z` is drawn.
func _depth(z: float) -> float:
	return 1.0 / (1.0 + z)


func _place() -> void:
	var y := _lane(0, 1).y
	sky([UiTheme.NIGHT, UiTheme.ROYAL_GLOW], -40.0, y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 46:
		var p := Vector2(rng.randf() * size.x, rng.randf() * y)
		var r := rng.randf_range(0.8, 2.2) * s
		var c := Color([UiTheme.GOLD_PALE, NEON_PINK, NEON_BLUE][i % 3], 0.6)
		pg([p + Vector2(0, -r * 2), p + Vector2(r * 0.5, 0), p + Vector2(0, r * 2), p + Vector2(-r * 0.5, 0)], c, 0.0)
		pg([p + Vector2(-r * 2, 0), p + Vector2(0, -r * 0.5), p + Vector2(r * 2, 0), p + Vector2(0, r * 0.5)], c, 0.0)
	sky([UiTheme.ROYAL, UiTheme.NIGHT], y)
	_strip(-1.24, 1.24, Color("#1B1245"), UiTheme.OUTLINE)
	_strip(-1.0, 1.0, LANE_DARK, LANE_LIGHT)
	for i in range(0, 10, 2):
		_strip(-1.0 + i * 0.2, -0.8 + i * 0.2, Color(LANE_DARK, 0.35), Color(LANE_DARK, 0.3))
	for i in 5:
		var x := (i - 2) * 0.32
		var z := 0.42 - absf(i - 2) * 0.05
		pg([_lane(x, z + 0.09), _lane(x + 0.06, z), _lane(x - 0.06, z)], Color(UiTheme.OUTLINE, 0.55), 0.0)
	for side: float in [-1.0, 1.0]:
		var tube := NEON_PINK if side < 0.0 else NEON_BLUE
		for i in 3:
			g.draw_line(_lane(side * 1.3, 1), _lane(side * 1.3, -0.35), [Color(tube, 0.18), Color(tube, 0.4), tube.lightened(0.55)][i], [9.0, 5.0, 2.0][i] * s, true)
	# The lit mouth behind the pins.
	var left := _lane(-1.24, 1).x
	var right := _lane(1.24, 1).x
	var tall := hh(0.34)
	g.draw_polygon(PackedVector2Array([Vector2(left, y - tall), Vector2(right, y - tall), Vector2(right, y), Vector2(left, y)]), PackedColorArray([UiTheme.ROYAL, UiTheme.ROYAL, UiTheme.VIOLET, UiTheme.VIOLET]))
	bx(Rect2(left - 7.0 * s, y - tall - 9.0 * s, right - left + 14.0 * s, 10.0 * s), UiTheme.OUTLINE, 4.0, 0.0)
	for x: float in [left - 7.0 * s, right]:
		g.draw_rect(Rect2(x, y - tall, 7.0 * s, tall), UiTheme.OUTLINE)


func _strip(x0: float, x1: float, far: Color, near: Color) -> void:
	g.draw_polygon(PackedVector2Array([_lane(x0, 1), _lane(x1, 1), _lane(x1, -0.4), _lane(x0, -0.4)]), PackedColorArray([far, far, near, near]))


func _item() -> void:
	var down := kind == "passed" and since >= 0.0
	if down:
		burst(_lane(0, 1) - Vector2(0, hh(0.1)), u(0.6))
		_ball()
	for i in n:
		_player_pin(i, down)
	if not down:
		_ball()
	if who < 0:
		return
	# The bowler, whose arm goes with the ball.
	var foot := at(0.26, 1.0)
	var h := hh(0.42)
	var back_swing := ramp(hit - ROLL_SECONDS - 0.3, hit - ROLL_SECONDS)
	var follow := out(ramp(hit - ROLL_SECONDS, hit - ROLL_SECONDS + 0.2))
	var opts := {}
	if since < 0.25:
		opts["grip"] = Vector2(0.4, -0.16).lerp(Vector2(0.34, 0.0), back_swing).lerp(Vector2(0.38, -0.55), follow)
	boss(foot, h, true, true, opts)


func _player_pin(i: int, down: bool) -> void:
	var p: Dictionary = sh["side"][i]
	var off := i - (n - 1) / 2.0
	var h := minf(hh(0.27), u(minf(0.24, 0.88 / maxi(n, 1))) * 1.25)
	var gap := minf(u(0.24), u(0.88) / maxi(n, 1))
	var foot := Vector2(u(0.48) + off * gap, _lane(0, 1).y + (18.0 - absf(off) * 4.0) * s)
	_feet[i] = foot - Vector2(0, h * 0.4)
	var mood := side_mood(i)
	var room := gap * 1.02
	if down and not still:
		var side := signf(off) if absf(off) > 0.1 else (1.0 if i % 2 == 0 else -1.0)
		var v := Vector2((off * 0.3 + side * 0.2) * size.x, -hh(1.25 + 0.14 * (i % 3)))
		# Up, over the lane and off the screen.
		var fly := foot + v * since + Vector2(0, hh(1.9) * since * since)
		if fly.y - h > size.y:
			return
		_pin(fly, h * (1.0 + since * 0.4), side * since * 11.0, p, Mood.WORRIED, i, false)
		if since < 0.3:
			_tags.append([p["seat"], fly + Vector2(0, h * 0.1), room])
		return
	var tilt := 0.0
	var by := Vector2.ZERO
	if down:
		# A still of a strike has them lying down.
		tilt = 1.3 if i % 2 == 0 else -1.3
		by.y = h * 0.3
	if since < 0.0 and who >= 0 and not still:
		by.x = sin(now * 60.0 + i * 2.0) * ramp(VOTE_AT + 0.3, hit) * 1.6 * s
	elif kind == "tied" and since > 0.0 and not still:
		by.y = -absf(sin(since * 9.0 + i)) * 12.0 * s
		mood = Mood.HAPPY
	_pin(foot + by, h, tilt, p, mood, i, true)
	_tags.append([p["seat"], foot, room])


## A player as a pin with their own head: base at `foot`, `h` px high.
func _pin(foot: Vector2, h: float, rot: float, p: Dictionary, mood: Mood, i: int, votes: bool) -> void:
	_shape()
	var look := _looks[p["seat"]]
	var tint := _suit_color(p["seat"])
	var m := _base * Transform2D(rot, foot - Vector2(0, h * 0.5)) * Transform2D(0.0, Vector2(0, h * 0.5))
	var grow := Transform2D(0.0, Vector2(h, h), 0.0, Vector2.ZERO)
	var line := maxf(0.02 * h, 1.6 * s)
	var opts := {"votes": p["votes"], "company": company, "up": _vote_up(now, i) if votes else 0.0, "side": 1.0}
	g.draw_set_transform_matrix(m)
	for x: float in [-1.0, 1.0]:
		var hand := Vector2(x * 0.27, -0.24)
		var elbow := Vector2(x * 0.32, -0.34)
		if x > 0.0 and opts["up"] > 0.0:
			hand = AvatarArt.vote_hand(opts)
		elif mood == Mood.WORRIED or mood == Mood.HAPPY:
			hand = Vector2(x * 0.36, -0.7 + 0.04 * sin(now * 11.0 + i))
			elbow = Vector2(x * 0.38, -0.44)
		var arm := PackedVector2Array()
		for k in 9:
			arm.append(Vector2(x * 0.14, -0.44).lerp(elbow, k / 8.0).lerp(elbow.lerp(hand, k / 8.0), k / 8.0) * h)
		g.draw_polyline(arm, UiTheme.OUTLINE, line * 1.8, true)
		g.draw_circle(hand * h, 0.055 * h + line * 0.7, UiTheme.OUTLINE, true, -1.0, true)
		g.draw_circle(hand * h, 0.055 * h, AvatarArt.hand_of(look), true, -1.0, true)
	g.draw_mesh(_body, null, grow, Companies.CARD_FACE)
	g.draw_mesh(_shade, null, grow, PIN_SHADE)
	# Two stripes in the colour they are known by.
	for y: float in [0.475, 0.405]:
		var wide := 0.148 if y > 0.44 else 0.19
		g.draw_line(Vector2(-wide, -y) * h, Vector2(wide, -y) * h, tint, 0.045 * h)
	g.draw_polyline(grow * _outline, UiTheme.OUTLINE, line, true)
	AvatarArt.head(g, Vector2(0, -0.76) * h, 0.2 * h, look, mood, m)
	if opts["up"] > 0.0:
		g.draw_set_transform_matrix(m)
		_draw_vote(h, p["seat"], opts)
	un()


static func _shape() -> void:
	if _body != null:
		return
	var right := PackedVector2Array()
	var last := PROFILE.size() - 1
	var spot := func(j: int) -> Vector2:
		var q: Array = PROFILE[clampi(j, 0, last)]
		return Vector2(q[1], -q[0])
	for i in last:
		for k in 5:
			right.append(spot.call(i).cubic_interpolate(spot.call(i + 1), spot.call(i - 1), spot.call(i + 2), k / 5.0))
	right.append(spot.call(last))
	var whole := right.duplicate()
	var shade := right.duplicate()
	for i in range(right.size() - 2, -1, -1):
		whole.append(right[i] * Vector2(-1, 1))
		shade.append(Vector2(right[i].x * 0.62, right[i].y))
	_body = _mesh(whole)
	_shade = _mesh(shade)
	_outline = whole
	_outline.append(whole[0])


func _ball() -> void:
	var r := u(0.135)
	var start := hit - ROLL_SECONDS
	var x := 0.3 if who >= 0 else 0.0
	var z := 0.0
	var turn := 0.0
	var hop := 0.0
	var k := (now - start) / ROLL_SECONDS
	if k < 0.0:
		var wind := ramp(start - 0.28, start)
		z = -0.12 * sin(wind * PI / 2.0)
		turn = -0.35 * wind
		hop = (1.0 - back(ramp(0.08, 0.38))) * -hh(0.5)
	else:
		z = lerpf(-0.12, 1.0, minf(k * (0.6 + 0.4 * k), 1.0))
		x *= 1.0 - smoothstep(0.0, 1.0, k)
		turn = -0.35 + (now - start) * 21.0
		if kind == "tied" or kind == "broke":
			x = lerpf(x, -1.12, smoothstep(0.25, 0.7, k))
			hop = -r * 0.5 * smoothstep(0.55, 0.75, k)
		if k >= 1.0:
			# Through the pins and into the dark.
			var gone := since / 0.22
			if gone >= 1.0:
				return
			_draw_ball(_lane(x, 1.0) - Vector2(0, r * 0.45 + hop * 0.5), r * 0.5 * (1.0 - 0.5 * gone), turn, 1.0 - gone)
			return
	var d := _depth(z)
	if hop > -r:
		_ellipse(_lane(x, z), Vector2(r * d, r * d * 0.22), Color(0, 0, 0, 0.3))
	_draw_ball(_lane(x, z) - Vector2(0, r * d + hop * d), r * d, turn, 1.0)


## The company's logo is on both sides of the ball, and comes round as it rolls.
func _draw_ball(p: Vector2, r: float, turn: float, alpha: float) -> void:
	var c := Companies.color_of(company)
	g.draw_circle(p, r, Color(UiTheme.OUTLINE, alpha), true, -1.0, true)
	var face := r - maxf(2.0, 2.4 * s * r / u(0.135))
	g.draw_circle(p, face, Color(c.darkened(0.28), alpha), true, -1.0, true)
	g.draw_circle(p - Vector2(r * 0.07, r * 0.09), face * 0.88, Color(c, alpha), true, -1.0, true)
	for side in 2:
		var a := turn + PI * side
		if cos(a) <= 0.12:
			continue
		tf(p + Vector2(0, sin(a) * r * 0.62), 0.0, Vector2(1.0, cos(a)))
		g.draw_circle(Vector2.ZERO, r * 0.52, Color(Companies.CARD_FACE, alpha), true, -1.0, true)
		if alpha >= 1.0:
			_logo(g, company, Vector2.ZERO, r * 0.76)
	tf(p + Vector2(-r * 0.45, -r * 0.62), -0.6, Vector2(1.0, 0.5))
	g.draw_circle(Vector2.ZERO, r * 0.17, Color(1, 1, 1, 0.75 * alpha), true, -1.0, true)
	un()


## A heap of gold.
func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for row in 9:
		var many := 7 + row
		for i in many:
			var x := float(i) / (many - 1) * 2.0 - 1.0
			CapitalChip.coin(g, Vector2(u(0.5 + x * (0.3 + 0.028 * row)), desk + (4.0 + row * 17.0 + x * x * 16.0) * s), 15.0 * s, true)
	_draw_plaque(desk + 8.0 * s, plaque)
