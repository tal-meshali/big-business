class_name AvatarArt
extends RefCounted
## Draws an avatar (AvatarLook) with draw_* calls, so one look serves a 26 px
## seat, the wardrobe and the cut scenes. Three ways in:
##
##   figure   the whole character, base at the feet or the lap, in a mood
##   bust     head and shoulders inside a circle, ears and hats popping out
##   head     the head alone
##
## A figure is described in parts of its own height: x to the right, y up is
## negative, the lap at 0, the chin near -0.5 and the crown at -0.9. Legs, when
## asked for, reach below 0.
## WHY not a scaled transform: Godot feathers an edge by a px of the shape's
## own units, which scaled up turns the whole figure to a blur. Points are
## scaled instead.

enum Mood { CALM, WORRIED, GLUM, HAPPY, SHRUG }

const SKIN := [Color("#FFE0C7"), Color("#F6CBA3"), Color("#EDB98A"), Color("#D69C6B"), Color("#B97A4B"), Color("#94583A"), Color("#6E3F28"), Color("#4F2D1E")]
const HAIR := [Color("#2E2230"), Color("#5E3A26"), Color("#96602F"), Color("#F0BE55"), Color("#D65F2E"), Color("#AEB3C2"), Color("#5B7BF2"), Color("#F07AB0")]
const CLOTH := [Color("#3F6BE8"), Color("#E8485A"), Color("#2FA86A"), Color("#F5A93B"), Color("#8E5BE8"), Color("#F07AAE"), Color("#28AFC4"), Color("#FBF4E4"), Color("#70789A"), Color("#383350")]
const FUR := {
	"cat": Color("#F4B65F"), "fox": Color("#F28C3A"), "bear": Color("#A66A3C"), "rabbit": Color("#F6F1FB"),
	"owl": Color("#8FA3D1"), "frog": Color("#6CC04F"), "bull": Color("#C2583F"), "penguin": Color("#33406B"),
	"lion": Color("#F7BE55"), "giraffe": Color("#F9CF6B"), "elephant": Color("#9FAAC8"), "dinosaur": Color("#4FBF8B"),
}
const INK := UiTheme.OUTLINE
const CREAM := Color("#FFF3DC")
const PINK := Color("#FF9DAE")
const GOLD := UiTheme.GOLD
const STEEL := Color("#C9D3E6")

## Half the body's outline, lap to neck: [height, half width].
const BODY := [[0.0, 0.25], [0.2, 0.25], [0.36, 0.235], [0.46, 0.19], [0.52, 0.1], [0.54, 0.0]]
## How far a giraffe carries its head above everyone else's.
const NECK := 0.17
## Tops of the hats, heads and hair, for framing a bust.
const HAT_TOP := {"hat_none": 0.0, "hat_cap": 0.96, "hat_beanie": 1.03, "hat_party": 1.2, "hat_bowler": 0.98, "hat_hard": 0.98, "hat_chef": 1.12, "hat_cowboy": 1.03, "hat_headphones": 0.95, "hat_top": 1.16, "hat_viking": 1.05, "hat_halo": 1.07}
const KIND_TOP := {"fox": 1.02, "cat": 1.0, "rabbit": 1.15, "owl": 0.98, "bull": 1.0, "frog": 0.95, "bear": 0.94, "giraffe": 1.0, "lion": 0.97, "dinosaur": 0.99}
const LEGS := 0.27

## Most shapes kept as a mesh; past it they are drawn without one.
const MESHES := 4000

## Shape to its mesh, and the shapes drawn once so far (_fill).
static var _meshes: Dictionary = {}
static var _seen: Dictionary = {}
static var _body := PackedVector2Array()
static var _pen: AvatarArt

var _g: CanvasItem
var _base := Transform2D.IDENTITY
## Px per unit.
var _k := 1.0
## Ink line, in units.
var _l := 0.02
## Moves the head and all it wears (the giraffe's neck).
var _up := 0.0
var _grey := false
## The circle a bust is cut to, in units.
var _cut := false
var _cc := Vector2.ZERO
var _cr := 1.0


static func _get_pen(ci: CanvasItem, base: Transform2D, k: float, line_px: float) -> AvatarArt:
	if _pen == null:
		_pen = AvatarArt.new()
	_pen._g = ci
	_pen._base = base
	_pen._k = k
	_pen._l = maxf(0.02, line_px / k)
	_pen._up = 0.0
	_pen._grey = false
	_pen._cut = false
	return _pen


# ---------------------------------------------------------------------------
# Ways in
# ---------------------------------------------------------------------------

## The whole character: lap at `foot`, `h` px from there to the crown.
## `base` is the transform already set on `ci`. `opts`:
##   "legs"   their length in parts of `h` (0: seated, none)
##   "votes", "up", "side"   an empty hand held up on that side (the caller
##            draws what it holds at vote_hand())
##   "grip"   where the right hand holds on to something
##   "item"   false to leave the held item out
static func figure(ci: CanvasItem, foot: Vector2, h: float, look: Dictionary, mood: Mood, t: float, opts := {}, base := Transform2D.IDENTITY, line_px := 2.0) -> void:
	var p := _get_pen(ci, base * Transform2D(0.0, foot), h, line_px)
	ci.draw_set_transform_matrix(p._base)
	var legs := float(opts.get("legs", 0.0))
	p._behind(look)
	if legs > 0.0:
		p._legs(look, legs)
	p._torso(look)
	p._arms(look, mood, t, opts)
	p._head(look, mood, t)
	p._item(look, mood, t, opts)
	ci.draw_set_transform_matrix(base)


## Head and shoulders in the circle at `c`; ears, hair and hats rise a little
## over its top. The caller draws the disc under it, and the disc's rim again
## over its lower half: lines and shapes are cut there without feathering.
static func bust(ci: CanvasItem, c: Vector2, r: float, look: Dictionary, grey := false, line_px := 1.5) -> void:
	var crown := top_of(look)
	# The circle spans from the chest to just under the crown.
	var foot := -0.4 if look.get("kind") == "giraffe" else -0.37
	var span := maxf(0.62, crown + foot - 0.05)
	# Wide ears and brims need the width too.
	if look.get("kind") == "elephant":
		span = maxf(span, 0.78)
	elif look.get("kind") == "lion" or look.get("hat") == "hat_cowboy":
		span = maxf(span, 0.7)
	var rr := span / 2.0
	var mid := Vector2(0, foot - rr)
	var k := r / rr
	var p := _get_pen(ci, Transform2D(0.0, c - mid * k), k, line_px)
	p._grey = grey
	p._cut = true
	p._cc = mid
	p._cr = rr * 1.01
	ci.draw_set_transform_matrix(p._base)
	p._behind(look)
	p._torso(look)
	p._head(look, Mood.CALM, 0.0)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## The head alone, its face `r` px round, at `at`.
static func head(ci: CanvasItem, at: Vector2, r: float, look: Dictionary, mood := Mood.CALM, base := Transform2D.IDENTITY) -> void:
	var k := r / 0.24
	var p := _get_pen(ci, base * Transform2D(0.0, at + Vector2(0, 0.735 * k)), k, 0.03 * k)
	ci.draw_set_transform_matrix(p._base)
	# Alone, a head needs no neck to stand on.
	p._no_neck = true
	p._behind(look)
	p._head(look, mood, 0.0)
	p._no_neck = false
	ci.draw_set_transform_matrix(base)

var _no_neck := false


## How high the look reaches, in parts of its height (a bare head: 0.9).
static func top_of(look: Dictionary) -> float:
	var kind := String(look.get("kind", ""))
	var top := maxf(0.9, float(KIND_TOP.get(kind, 0.9)))
	if kind == "person":
		top = {"hair_spiky": 1.0, "hair_bun": 1.06, "hair_curly": 1.0, "hair_none": 0.9}.get(look.get("hair"), 0.94)
		if look.get("hat") != "hat_none":
			top = 0.94
	var hat := float(HAT_TOP.get(look.get("hat"), 0.0))
	if hat > 0.0:
		top = maxf(top, hat + (0.09 if kind == "frog" else 0.0))
	return top + (NECK if kind == "giraffe" else 0.0)


## Where a crown sits once the hat is off.
static func brow_of(look: Dictionary) -> float:
	match look.get("kind"):
		"giraffe":
			return 0.9 + NECK
		"frog":
			return 0.94
	return 0.9


## The hand with the vote, from the lap to beside the head.
static func vote_hand(opts: Dictionary) -> Vector2:
	var side: float = opts.get("side", 1.0)
	return Vector2(side * 0.3, -0.15).lerp(Vector2(side * 0.4, -0.52), float(opts.get("up", 0.0)))


## A bare hand, or the glove of the space suit.
static func hand_of(look: Dictionary) -> Color:
	return Color("#F1F4FB") if look.get("top") == "top_space" else skin_of(look)


static func skin_of(look: Dictionary) -> Color:
	if look.get("kind") == "person":
		return SKIN[int(look.get("skin", 0))]
	return FUR.get(look.get("kind"), SKIN[0])


## The colour a player's clothes give them at a glance.
static func cloth_of(look: Dictionary) -> Color:
	match look.get("top"):
		"top_space":
			return Color("#F1F4FB")
		"top_robe":
			return Color("#B3203F")
	return CLOTH[int(look.get("topColor", 0))]


# ---------------------------------------------------------------------------
# Body and clothes
# ---------------------------------------------------------------------------

static func _body_shape() -> PackedVector2Array:
	if _body.is_empty():
		var right := PackedVector2Array()
		var n := BODY.size()
		var at := func(j: int) -> Vector2:
			var q: Array = BODY[clampi(j, 0, n - 1)]
			return Vector2(q[1], -q[0])
		for i in n - 1:
			for j in 4:
				right.append(at.call(i).cubic_interpolate(at.call(i + 1), at.call(i - 1), at.call(i + 2), j / 4.0))
		right.append(at.call(n - 1))
		_body = right.duplicate()
		for i in range(right.size() - 2, -1, -1):
			_body.append(right[i] * Vector2(-1, 1))
	return _body


## Half the body's width at height `y` (negative is up).
static func _half(y: float) -> float:
	var best := 0.25
	for p in _body_shape():
		if p.x >= 0.0 and p.y >= y:
			best = p.x
	return best


## What lies behind the body: hoods, long hair, a mane.
func _behind(look: Dictionary) -> void:
	if look["kind"] == "giraffe":
		_up = -NECK
	if look["top"] == "top_hoodie" and not _no_neck:
		var up := _up
		_up = 0.0
		_inked_oval(Vector2(0, -0.52), Vector2(0.19, 0.1), CLOTH[look["topColor"]].darkened(0.2))
		_up = up
	if look["kind"] == "person":
		_hair_back(look)
	elif look["kind"] == "lion":
		_mane()


func _torso(look: Dictionary) -> void:
	var up := _up
	_up = 0.0
	var tint := cloth_of(look)
	var dark := tint.darkened(0.22)
	var light := tint.lightened(0.35)
	var skin := skin_of(look)
	var white := Color.WHITE
	if look["kind"] == "giraffe" and not _no_neck:
		_neck(skin)
	var shape := _body_shape()
	_poly(shape, tint)
	var neck_v := [Vector2(-0.105, -0.51), Vector2(0.105, -0.51)]
	match String(look["top"]):
		"top_suit", "top_tuxedo":
			var tux: bool = look["top"] == "top_tuxedo"
			_poly(PackedVector2Array(neck_v + [Vector2(0, -0.27)]), white)
			for x: float in [-1.0, 1.0]:
				var lapel := PackedVector2Array([Vector2(x * 0.115, -0.505), Vector2(x * 0.165, -0.42), Vector2(x * 0.125, -0.4), Vector2(x * 0.14, -0.375), Vector2(0, -0.24), Vector2(0, -0.28)])
				_poly(lapel, INK.lightened(0.12) if tux else dark, true)
				_line(PackedVector2Array([Vector2(x * 0.115, -0.505), Vector2(0, -0.27)]), INK, _l)
			if tux:
				for x: float in [-1.0, 1.0]:
					_inked(PackedVector2Array([Vector2(0, -0.475), Vector2(x * 0.075, -0.515), Vector2(x * 0.075, -0.43)]), UiTheme.BADGE, 0.8)
				_dot(Vector2(0, -0.473), 0.018, INK)
				_dot(Vector2(0, -0.39), 0.011, INK)
				_dot(Vector2(0, -0.34), 0.011, INK)
			else:
				_poly(PackedVector2Array([Vector2(-0.03, -0.5), Vector2(0.03, -0.5), Vector2(0.036, -0.37), Vector2(0, -0.31), Vector2(-0.036, -0.37)]), UiTheme.BADGE if look["topColor"] != 1 else GOLD, true)
			_line(PackedVector2Array([Vector2(0, -0.26), Vector2(0, 0.0)]), INK, _l * 0.8)
			_dot(Vector2(0.03, -0.18), 0.014, INK)
			_dot(Vector2(0.03, -0.1), 0.014, INK)
			# A pocket square.
			_poly(PackedVector2Array([Vector2(0.12, -0.29), Vector2(0.15, -0.33), Vector2(0.18, -0.29)]), white if not tux else UiTheme.BADGE, true)
		"top_tee":
			_collar(skin, 0.085, -0.455)
			# The house mark on the chest: three bars going up.
			for i in 3:
				var hh := 0.05 + i * 0.03
				_poly(_rect(-0.075 + i * 0.055, -0.2 - hh, 0.04, hh), CREAM if look["topColor"] != 7 else CLOTH[0], true)
		"top_shirt":
			_poly(PackedVector2Array([Vector2(-0.06, -0.52), Vector2(0.06, -0.52), Vector2(0, -0.44)]), skin)
			for x: float in [-1.0, 1.0]:
				_inked(PackedVector2Array([Vector2(x * 0.05, -0.535), Vector2(x * 0.125, -0.5), Vector2(x * 0.09, -0.4), Vector2(0, -0.45)]), light)
			_line(PackedVector2Array([Vector2(0, -0.44), Vector2(0, 0)]), INK, _l * 0.8)
			for i in 4:
				_dot(Vector2(0.026, -0.37 + i * 0.095), 0.012, INK)
			_line(PackedVector2Array([Vector2(0.09, -0.3), Vector2(0.17, -0.3), Vector2(0.17, -0.22), Vector2(0.13, -0.2), Vector2(0.09, -0.22), Vector2(0.09, -0.3)]), dark, _l * 0.9)
		"top_blouse":
			_collar(skin, 0.075, -0.465)
			for x: float in [-1.0, 1.0]:
				# A round collar and a long bow.
				_inked_oval(Vector2(x * 0.078, -0.475), Vector2(0.072, 0.04), CREAM)
				_inked(PackedVector2Array([Vector2(0, -0.42), Vector2(x * 0.095, -0.47), Vector2(x * 0.1, -0.375)]), light)
				_inked(PackedVector2Array([Vector2(0, -0.42), Vector2(x * 0.055, -0.27), Vector2(x * 0.015, -0.28)]), light, 0.8)
				_line(PackedVector2Array([Vector2(x * 0.12, -0.3), Vector2(x * 0.14, 0.0)]), dark, _l * 0.8)
			_dot(Vector2(0, -0.42), 0.026 + _l * 0.4, INK)
			_dot(Vector2(0, -0.42), 0.022, light)
		"top_stripes":
			var pale := CREAM if look["topColor"] != 7 else CLOTH[0]
			for y: float in [-0.4, -0.29, -0.18, -0.07]:
				_poly(_band(y, y + 0.05), pale)
			_collar(skin, 0.085, -0.455)
		"top_hoodie":
			_inked(_arc(Vector2(0, -0.1), Vector2(0.15, 0.085), PI, TAU), dark)
			_collar(skin, 0.06, -0.47)
			for x: float in [-1.0, 1.0]:
				_line(PackedVector2Array([Vector2(x * 0.06, -0.48), Vector2(x * 0.055, -0.33)]), white, _l * 1.4)
				_dot(Vector2(x * 0.055, -0.32), 0.014, white)
		"top_vest":
			# A white shirt under it, sleeves and all.
			_poly(shape, white)
			for x: float in [-1.0, 1.0]:
				_inked(PackedVector2Array([Vector2(x * 0.12, -0.49), Vector2(x * 0.17, -0.44), Vector2(x * 0.2, -0.2), Vector2(x * 0.215, 0.0), Vector2(0, 0.0), Vector2(0, -0.22)]), tint)
			_poly(PackedVector2Array([Vector2(-0.03, -0.5), Vector2(0.03, -0.5), Vector2(0.034, -0.34), Vector2(0, -0.25), Vector2(-0.034, -0.34)]), GOLD, true)
			for i in 3:
				_dot(Vector2(0.03, -0.17 + i * 0.065), 0.013, GOLD)
			_line(PackedVector2Array([Vector2(0.05, -0.09), Vector2(0.1, -0.06), Vector2(0.15, -0.1)]), GOLD, _l * 0.9)
		"top_hawaii":
			for f: Array in [[-0.16, -0.36], [0.17, -0.31], [-0.08, -0.2], [0.1, -0.13], [-0.19, -0.1], [0.2, -0.03], [0.0, -0.03]]:
				var at := Vector2(f[0], f[1])
				for i in 5:
					_dot(at + Vector2.from_angle(TAU * i / 5.0 + f[0] * 9.0) * 0.026, 0.021, CREAM if look["topColor"] != 7 else CLOTH[5])
				_dot(at, 0.016, GOLD)
			_poly(PackedVector2Array([Vector2(-0.08, -0.52), Vector2(0.08, -0.52), Vector2(0, -0.36)]), skin)
			for x: float in [-1.0, 1.0]:
				_inked(PackedVector2Array([Vector2(x * 0.06, -0.535), Vector2(x * 0.14, -0.49), Vector2(x * 0.12, -0.39), Vector2(0, -0.36)]), light)
			_line(PackedVector2Array([Vector2(0, -0.36), Vector2(0, 0)]), INK, _l * 0.8)
		"top_space":
			_inked(PackedVector2Array([Vector2(-0.12, -0.3), Vector2(0.12, -0.3), Vector2(0.12, -0.14), Vector2(-0.12, -0.14)]), STEEL)
			_dot(Vector2(-0.07, -0.25), 0.024, UiTheme.BADGE)
			_dot(Vector2(0.0, -0.25), 0.024, GOLD)
			_dot(Vector2(0.07, -0.25), 0.024, UiTheme.MINT)
			_poly(_rect(-0.09, -0.2, 0.18, 0.03), INK)
			for x: float in [-1.0, 1.0]:
				_line(PackedVector2Array([Vector2(x * 0.2, -0.37), Vector2(x * 0.19, 0)]), CLOTH[look["topColor"]], 0.035)
			_inked_oval(Vector2(0, -0.505), Vector2(0.17, 0.048), CLOTH[look["topColor"]])
		"top_robe":
			_line(PackedVector2Array([Vector2(0, -0.4), Vector2(0, 0)]), CREAM, 0.1)
			for i in 4:
				_line(PackedVector2Array([Vector2(-0.02 + 0.04 * (i % 2), -0.3 + i * 0.08), Vector2(-0.02 + 0.04 * (i % 2), -0.275 + i * 0.08)]), INK, _l * 1.1)
			_inked(PackedVector2Array([Vector2(-0.12, -0.525), Vector2(0.12, -0.525), Vector2(0.225, -0.4), Vector2(0.12, -0.34), Vector2(0, -0.31), Vector2(-0.12, -0.34), Vector2(-0.225, -0.4)]), CREAM)
			for f: Array in [[-0.15, -0.42], [-0.06, -0.37], [0.06, -0.37], [0.15, -0.42]]:
				_line(PackedVector2Array([Vector2(f[0], f[1]), Vector2(f[0], f[1] + 0.03)]), INK, _l * 1.1)
			_dot(Vector2(0, -0.42), 0.04 + _l * 0.5, INK)
			_dot(Vector2(0, -0.42), 0.036, GOLD)
			_dot(Vector2(0, -0.42), 0.018, UiTheme.BADGE)
	_outline(shape)
	_up = up


## Bare skin at the neck with a ribbed edge, for tops without a collar.
func _collar(skin: Color, wide: float, low: float) -> void:
	var v := _arc(Vector2(0, -0.525), Vector2(wide, absf(low + 0.525)), 0.0, PI)
	_poly(v, skin)
	_line(v, INK, _l * 0.9)


func _neck(skin: Color) -> void:
	var n := PackedVector2Array([Vector2(-0.085, -0.45), Vector2(0.085, -0.45), Vector2(0.075, -0.75), Vector2(-0.075, -0.75)])
	_inked(n, skin)
	for f: Array in [[-0.04, -0.6, 0.026], [0.04, -0.55, 0.024], [0.035, -0.65, 0.02]]:
		_oval(Vector2(f[0], f[1]), Vector2(f[2], f[2] * 1.2), Color("#C5813A"))


## The body between two heights, as a stripe.
func _band(y0: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-_half(y0), y0), Vector2(_half(y0), y0), Vector2(_half(y1), y1), Vector2(-_half(y1), y1)])


func _legs(look: Dictionary, L: float) -> void:
	var up := _up
	_up = 0.0
	var skin := skin_of(look)
	var tint: Color = CLOTH[look["pantsColor"]]
	var style := String(look["pants"])
	if style == "pants_gold":
		tint = Color("#F2B632")
	var foot := L - 0.035
	for x: float in [-1.0, 1.0]:
		var hip := Vector2(x * 0.115, -0.06)
		var ankle := Vector2(x * 0.115, foot)
		if style == "pants_shorts" or style == "pants_skirt":
			_line(PackedVector2Array([hip, ankle]), INK, 0.085 + _l * 1.5)
			_line(PackedVector2Array([hip, ankle]), skin, 0.085)
			if style == "pants_shorts":
				_inked(PackedVector2Array([Vector2(x * 0.01, -0.05), Vector2(x * 0.235, -0.05), Vector2(x * 0.225, L * 0.5), Vector2(x * 0.025, L * 0.5)]), tint)
				_line(PackedVector2Array([Vector2(x * 0.225, L * 0.4), Vector2(x * 0.025, L * 0.4)]), tint.darkened(0.25), _l)
			continue
		var wide := 0.085 if style != "pants_joggers" else 0.08
		var leg := PackedVector2Array([Vector2(x * 0.005, -0.05), Vector2(x * 0.235, -0.05), Vector2(x * (0.115 + wide), foot), Vector2(x * (0.115 - wide), foot)])
		_poly(leg, tint)
		match style:
			"pants_pinstripe":
				for i in 4:
					var a := lerpf(0.03, 0.205, i / 3.0)
					var b := lerpf(0.115 - wide * 0.75, 0.115 + wide * 0.75, i / 3.0)
					_line(PackedVector2Array([Vector2(x * a, 0.0), Vector2(x * b, foot)]), CREAM if look["pantsColor"] != 7 else INK, _l * 0.6)
			"pants_plaid":
				for i in 3:
					var y := lerpf(0.02, foot, (i + 0.5) / 3.0)
					_line(PackedVector2Array([Vector2(x * 0.03, y), Vector2(x * 0.2, y)]), tint.darkened(0.35), 0.022)
					_line(PackedVector2Array([Vector2(x * 0.03, y + 0.024), Vector2(x * 0.2, y + 0.024)]), GOLD, _l * 0.5)
				_line(PackedVector2Array([Vector2(x * 0.09, 0), Vector2(x * 0.09, foot)]), tint.darkened(0.35), 0.022)
				_line(PackedVector2Array([Vector2(x * 0.15, 0), Vector2(x * 0.145, foot)]), tint.lightened(0.45), _l * 0.7)
			"pants_joggers":
				_line(PackedVector2Array([Vector2(x * 0.215, -0.03), Vector2(x * 0.178, foot - 0.03)]), CREAM if look["pantsColor"] != 7 else CLOTH[1], 0.026)
			"pants_gold":
				_line(PackedVector2Array([Vector2(x * 0.07, 0.03), Vector2(x * 0.075, foot - 0.03)]), UiTheme.GOLD_PALE, 0.024)
			_:
				_line(PackedVector2Array([Vector2(x * 0.115, 0.02), Vector2(x * 0.115, foot)]), tint.darkened(0.2), _l * 0.7)
		_outline(leg)
		if style == "pants_joggers":
			_inked(_rect(x * 0.115 - 0.065, foot - 0.035, 0.13, 0.03), tint.darkened(0.25))
	if style == "pants_skirt":
		var hem := L * 0.58
		var skirt := PackedVector2Array([Vector2(-0.22, -0.05), Vector2(0.22, -0.05), Vector2(0.29, hem), Vector2(0.15, hem + 0.02), Vector2(0, hem), Vector2(-0.15, hem + 0.02), Vector2(-0.29, hem)])
		_poly(skirt, tint)
		for x: float in [-0.5, 0.0, 0.5]:
			_line(PackedVector2Array([Vector2(x * 0.3, 0.0), Vector2(x * 0.42, hem)]), tint.darkened(0.25), _l * 0.8)
		_outline(skirt)
	for x: float in [-1.0, 1.0]:
		_shoe(look, x, L, skin)
	_up = up


## One shoe with its sole at `L`, toe outwards.
func _shoe(look: Dictionary, x: float, L: float, skin: Color) -> void:
	var tint: Color = CLOTH[look["shoesColor"]]
	var c := Vector2(x * 0.135, L - 0.04)
	var toe := PackedVector2Array()
	for p: Vector2 in [Vector2(-0.075, 0.04), Vector2(-0.08, -0.03), Vector2(-0.05, -0.055), Vector2(0.015, -0.05), Vector2(0.05, -0.025), Vector2(0.09, -0.005), Vector2(0.105, 0.02), Vector2(0.1, 0.04)]:
		toe.append(c + Vector2(p.x * x, p.y))
	match String(look["shoes"]):
		"shoes_sneakers", "shoes_gold":
			var gold: bool = look["shoes"] == "shoes_gold"
			_inked(toe, Color("#F2B632") if gold else tint)
			_inked(_rect(minf(c.x - x * 0.078, c.x + x * 0.105), c.y + 0.02, 0.183, 0.026), Color.WHITE)
			for i in 2:
				_line(PackedVector2Array([c + Vector2(x * (0.005 + i * 0.03), -0.045 + i * 0.018), c + Vector2(x * (0.03 + i * 0.03), -0.015 + i * 0.012)]), Color.WHITE if not gold else INK, _l * 0.8)
			if gold:
				_spark(c + Vector2(-x * 0.03, -0.015), 0.035)
		"shoes_loafers":
			_inked(toe, tint.darkened(0.15))
			_line(PackedVector2Array([c + Vector2(-x * 0.075, 0.035), c + Vector2(x * 0.1, 0.035)]), INK, _l * 1.6)
			_line(PackedVector2Array([c + Vector2(x * 0.0, -0.045), c + Vector2(x * 0.045, -0.005)]), GOLD, _l * 1.3)
		"shoes_flipflops":
			_inked_oval(c + Vector2(x * 0.015, 0.005), Vector2(0.085, 0.035), skin)
			_inked(_rect(minf(c.x - x * 0.085, c.x + x * 0.11), c.y + 0.022, 0.195, 0.022), tint)
			_line(PackedVector2Array([c + Vector2(-x * 0.03, 0.02), c + Vector2(x * 0.03, -0.028), c + Vector2(x * 0.065, 0.02)]), tint, _l * 1.8)
		"shoes_boots":
			_inked(PackedVector2Array([c + Vector2(-x * 0.08, 0.04), c + Vector2(-x * 0.085, -0.12), c + Vector2(x * 0.055, -0.12), c + Vector2(x * 0.05, -0.035), c + Vector2(x * 0.095, -0.01), c + Vector2(x * 0.105, 0.04)]), tint)
			_inked(_rect(c.x - 0.085 - (0.0 if x < 0 else 0.01), c.y - 0.135, 0.165, 0.035), tint.lightened(0.3))
			_line(PackedVector2Array([c + Vector2(-x * 0.078, 0.035), c + Vector2(x * 0.105, 0.035)]), INK, _l * 1.8)
		"shoes_heels":
			_inked(PackedVector2Array([c + Vector2(-x * 0.07, -0.05), c + Vector2(-x * 0.03, -0.045), c + Vector2(x * 0.03, 0.0), c + Vector2(x * 0.1, 0.015), c + Vector2(x * 0.105, 0.04), c + Vector2(x * 0.02, 0.04), c + Vector2(-x * 0.045, 0.0), c + Vector2(-x * 0.055, 0.042), c + Vector2(-x * 0.072, 0.042)]), tint)
		"shoes_bunny":
			for i in 2:
				_inked_oval(c + Vector2(x * (0.0 + i * 0.045), -0.065), Vector2(0.018, 0.045), Color("#FBF7FF"))
			_inked_oval(c + Vector2(x * 0.015, 0.0), Vector2(0.095, 0.045), Color("#FBF7FF"))
			_dot(c + Vector2(x * 0.03, -0.01), 0.01, INK)
			_dot(c + Vector2(x * 0.07, -0.008), 0.01, INK)
			_dot(c + Vector2(x * 0.053, 0.008), 0.012, PINK)
		"shoes_skates":
			for i in 2:
				var w := c + Vector2(x * (-0.045 + i * 0.11), 0.035)
				_dot(w, 0.028 + _l * 0.6, INK)
				_dot(w, 0.024, GOLD)
			var lift := PackedVector2Array()
			for p in toe:
				lift.append(p + Vector2(0, -0.03))
			_inked(lift, tint)
			_inked(_rect(c.x - 0.05 - x * 0.03, c.y - 0.13, 0.1, 0.06), tint)
			_line(PackedVector2Array([c + Vector2(-x * 0.08, 0.005), c + Vector2(x * 0.1, 0.005)]), Color.WHITE, _l * 1.8)


## Sleeves end at the elbow for some tops; the rest is skin or fur.
func _arms(look: Dictionary, mood: Mood, t: float, opts: Dictionary) -> void:
	var up := _up
	_up = 0.0
	var tint := cloth_of(look)
	var skin := skin_of(look)
	var short: bool = look["top"] == "top_tee" or look["top"] == "top_hawaii"
	if look["top"] == "top_vest":
		tint = Color.WHITE
	for x: float in [-1.0, 1.0]:
		var j := _arm(look, x, mood, t, opts)
		var shoulder := Vector2(x * 0.19, -0.4)
		var arm := PackedVector2Array()
		for i in 9:
			var k := i / 8.0
			arm.append(shoulder.lerp(j[0], k).lerp(j[0].lerp(j[1], k), k))
		_line(arm, INK, 0.085 + _l * 1.4)
		_line(arm, skin if short else tint.darkened(0.1), 0.085)
		if short:
			_line(arm.slice(0, 5), INK, 0.1 + _l * 1.4)
			_line(arm.slice(0, 5), tint.darkened(0.1), 0.1)
		elif look["top"] == "top_robe":
			_line(arm.slice(6, 8), CREAM, 0.095)
		_dot(j[1], 0.055 + _l * 0.7, INK)
		_dot(j[1], 0.055, hand_of(look))
	_up = up


## The side of the held item: across from the vote.
static func _item_side(opts: Dictionary) -> float:
	return -float(opts.get("side", 1.0)) if int(opts.get("votes", 0)) > 0 else -1.0


static func _holds(look: Dictionary, mood: Mood, opts: Dictionary) -> bool:
	return look["item"] != "item_none" and bool(opts.get("item", true)) and mood != Mood.WORRIED and mood != Mood.SHRUG \
		and not (opts.has("grip") and _item_side(opts) > 0.0)


## [elbow, hand] of the arm on side `x`.
func _arm(look: Dictionary, x: float, mood: Mood, t: float, opts: Dictionary) -> Array[Vector2]:
	if int(opts.get("votes", 0)) > 0 and float(opts.get("up", 0.0)) > 0.0 and x == float(opts.get("side", 1.0)):
		return [Vector2(x * 0.38, -0.26), vote_hand(opts)]
	if opts.has("grip") and x > 0.0:
		var hand: Vector2 = opts["grip"]
		return [Vector2(lerpf(0.19, hand.x, 0.6), -0.22), hand]
	if _holds(look, mood, opts) and x == _item_side(opts):
		if mood == Mood.HAPPY:
			return [Vector2(x * 0.38, -0.36), Vector2(x * 0.37, -0.56 + absf(sin(t * 5.5)) * 0.04)]
		return [Vector2(x * 0.35, -0.16), Vector2(x * 0.31, -0.27)]
	match mood:
		Mood.HAPPY:
			var wave := sin(t * 11.0 + x) * 0.05
			return [Vector2(x * 0.38, -0.42), Vector2(x * (0.36 + wave), -0.72 + absf(wave))]
		Mood.WORRIED:
			return [Vector2(x * 0.36, -0.36), Vector2(x * 0.2, -0.56)]
		Mood.SHRUG:
			return [Vector2(x * 0.3, -0.2), Vector2(x * 0.37, -0.36)]
	if float(opts.get("legs", 0.0)) > 0.0:
		return [Vector2(x * 0.32, -0.24), Vector2(x * 0.29, -0.06)]
	return [Vector2(x * 0.33, -0.2), Vector2(x * 0.22, -0.06)]


# ---------------------------------------------------------------------------
# Heads
# ---------------------------------------------------------------------------

func _head(look: Dictionary, mood: Mood, t: float) -> void:
	var kind := String(look["kind"])
	var skin := skin_of(look)
	# A frog's eyes sit on top of its head: any hat goes on behind them.
	if kind == "frog":
		_up -= 0.07
		_hat(String(look["hat"]))
		_up += 0.07
	_ears(kind, skin)
	_dot(Vector2(0, -0.7), 0.2 + _l * 0.6, INK)
	_dot(Vector2(0, -0.7), 0.2 - _l * 0.4, skin)
	_muzzle(kind, skin)
	_face(mood, t, -0.87 if kind == "frog" else -0.735, kind)
	_nose(kind, skin)
	if kind == "person":
		_hair_front(look)
	_glasses(String(look["glasses"]), -0.87 if kind == "frog" else -0.735, 0.105 if kind == "frog" else 0.078)
	if kind != "frog":
		_hat(String(look["hat"]))


func _ears(kind: String, fur: Color) -> void:
	for x: float in [-1.0, 1.0]:
		match kind:
			"person":
				_inked_oval(Vector2(x * 0.2, -0.69), Vector2(0.035, 0.045), fur)
			"fox", "owl", "cat":
				var tip := Vector2(x * (0.2 if kind != "cat" else 0.175), {"fox": -1.03, "owl": -0.98, "cat": -1.0}[kind])
				_inked(PackedVector2Array([Vector2(x * 0.045, -0.87), tip, Vector2(x * 0.205, -0.74)]), fur)
				if kind != "owl":
					_poly(PackedVector2Array([Vector2(x * 0.1, -0.88), tip.lerp(Vector2(x * 0.14, -0.84), 0.28), Vector2(x * 0.18, -0.82)]), INK if kind == "fox" else PINK, true)
			"bear", "lion":
				_dot(Vector2(x * 0.15, -0.86), 0.075 + _l * 0.6, INK)
				_dot(Vector2(x * 0.15, -0.86), 0.075 - _l * 0.4, fur)
				_dot(Vector2(x * 0.15, -0.86), 0.038, Color("#E8C79C") if kind == "bear" else Color("#C9742B"))
			"rabbit":
				_inked_oval(Vector2(x * 0.085, -0.98), Vector2(0.06, 0.17), fur)
				_oval(Vector2(x * 0.085, -0.97), Vector2(0.024, 0.11), PINK)
			"frog":
				_dot(Vector2(x * 0.105, -0.865), 0.075 + _l * 0.6, INK)
			"bull":
				var horn := PackedVector2Array([Vector2(x * 0.15, -0.8), Vector2(x * 0.27, -0.84), Vector2(x * 0.3, -0.99)])
				_line(horn, INK, 0.062 + _l * 1.6)
				_dot(horn[2], 0.031 + _l * 0.8, INK)
				_line(horn, CREAM, 0.062)
				_dot(horn[2], 0.031, CREAM)
			"giraffe":
				var knob := Vector2(x * 0.075, -0.965)
				_line(PackedVector2Array([Vector2(x * 0.065, -0.86), knob]), INK, 0.035 + _l * 1.6)
				_line(PackedVector2Array([Vector2(x * 0.065, -0.86), knob]), fur, 0.035)
				_dot(knob, 0.035 + _l * 0.6, INK)
				_dot(knob, 0.035 - _l * 0.3, Color("#8A5226"))
				_inked(PackedVector2Array([Vector2(x * 0.16, -0.84), Vector2(x * 0.24, -0.9), Vector2(x * 0.31, -0.86), Vector2(x * 0.26, -0.8), Vector2(x * 0.18, -0.77)]), fur)
			"elephant":
				_inked_oval(Vector2(x * 0.225, -0.72), Vector2(0.13, 0.165), fur)
				_oval(Vector2(x * 0.235, -0.71), Vector2(0.08, 0.11), PINK.lerp(fur, 0.35))
	if kind == "dinosaur":
		# The crest: plates from ear to ear.
		for i in 5:
			var a := -PI / 2.0 + (i - 2) * 0.48
			var d := Vector2.from_angle(a)
			var n := d.orthogonal()
			var root := Vector2(0, -0.7) + d * 0.17
			_inked(PackedVector2Array([root + n * 0.06, root + d * (0.115 if i == 2 else 0.1), root - n * 0.06]), Color("#F59A3B"))


func _mane() -> void:
	for i in 14:
		var c := Vector2(0, -0.69) + Vector2.from_angle(TAU * i / 14.0) * 0.19
		_dot(c, 0.082 + _l * 0.8, INK)
	for i in 14:
		_dot(Vector2(0, -0.69) + Vector2.from_angle(TAU * i / 14.0) * 0.19, 0.082 - _l * 0.2, Color("#C9742B") if i % 2 == 0 else Color("#DB8636"))


func _muzzle(kind: String, fur: Color) -> void:
	match kind:
		"person":
			for x: float in [-1.0, 1.0]:
				_oval(Vector2(x * 0.125, -0.645), Vector2(0.032, 0.02), Color(fur.lerp(Color("#F2545B"), 0.32)))
		"cat":
			for x: float in [-1.0, 1.0]:
				_oval(Vector2(x * 0.045, -0.615), Vector2(0.065, 0.055), CREAM)
				for i in 2:
					_line(PackedVector2Array([Vector2(x * 0.12, -0.635 + i * 0.035), Vector2(x * 0.225, -0.65 + i * 0.055)]), INK, _l * 0.6)
			for x: float in [-0.05, 0.0, 0.05]:
				_line(PackedVector2Array([Vector2(x, -0.88), Vector2(x * 0.9, -0.82)]), Color("#C97A2B"), 0.022)
		"fox":
			for x: float in [-1.0, 1.0]:
				_oval(Vector2(x * 0.065, -0.605), Vector2(0.085, 0.075), CREAM)
		"bear":
			_oval(Vector2(0, -0.61), Vector2(0.105, 0.085), Color("#E8C79C"))
		"owl":
			for x: float in [-1.0, 1.0]:
				_dot(Vector2(x * 0.08, -0.735), 0.085, CREAM)
		"frog":
			for x: float in [-1.0, 1.0]:
				_dot(Vector2(x * 0.105, -0.865), 0.075 - _l * 0.4, fur)
				_dot(Vector2(x * 0.105, -0.865), 0.05, Color.WHITE)
			_oval(Vector2(0, -0.6), Vector2(0.13, 0.075), Color("#C9EDB0"))
		"bull":
			_oval(Vector2(0, -0.605), Vector2(0.13, 0.085), Color("#F5C3A8"))
		"penguin":
			for x: float in [-1.0, 1.0]:
				_dot(Vector2(x * 0.075, -0.715), 0.095, Color.WHITE)
			_oval(Vector2(0, -0.61), Vector2(0.12, 0.09), Color.WHITE)
		"lion":
			for x: float in [-1.0, 1.0]:
				_oval(Vector2(x * 0.045, -0.61), Vector2(0.07, 0.062), CREAM)
		"giraffe":
			for f: Array in [[-0.13, -0.8, 0.03], [0.14, -0.77, 0.026], [0.03, -0.85, 0.026], [-0.155, -0.68, 0.02]]:
				_oval(Vector2(f[0], f[1]), Vector2(f[2], f[2] * 0.85), Color("#C5813A"))
			_oval(Vector2(0, -0.6), Vector2(0.135, 0.09), CREAM)
		"dinosaur":
			_oval(Vector2(0, -0.605), Vector2(0.145, 0.085), Color("#A8E8C4"))
			for x: float in [-0.13, 0.12]:
				_dot(Vector2(x, -0.82), 0.02, Color("#2F9168"))


func _nose(kind: String, fur: Color) -> void:
	match kind:
		"person":
			_bow(Vector2(0, -0.672), 0.018, PI * 0.1, PI * 0.9, fur.darkened(0.35), _l * 0.9)
		"fox", "bear":
			_oval(Vector2(0, -0.665), Vector2(0.034, 0.024), INK)
		"cat", "rabbit":
			_oval(Vector2(0, -0.662), Vector2(0.024, 0.017), PINK if kind == "rabbit" else Color("#E8607A"))
		"lion":
			_poly(PackedVector2Array([Vector2(-0.038, -0.685), Vector2(0.038, -0.685), Vector2(0, -0.645)]), Color("#8A3B2A"), true)
		"owl", "penguin":
			_inked(PackedVector2Array([Vector2(-0.042, -0.69), Vector2(0.042, -0.69), Vector2(0, -0.635)]), Color("#FFA51F"), 0.6)
		"bull", "giraffe", "dinosaur":
			for x: float in [-1.0, 1.0]:
				_oval(Vector2(x * 0.045, -0.655), Vector2(0.015, 0.012), INK)
		"elephant":
			for x: float in [-1.0, 1.0]:
				_inked(PackedVector2Array([Vector2(x * 0.06, -0.6), Vector2(x * 0.1, -0.61), Vector2(x * 0.105, -0.525)]), Color.WHITE, 0.8)
			var trunk := PackedVector2Array()
			for p: Vector2 in [Vector2(0, -0.69), Vector2(0, -0.62), Vector2(-0.005, -0.54), Vector2(0.005, -0.47), Vector2(0.045, -0.435), Vector2(0.09, -0.45)]:
				trunk.append(p)
			_line(trunk, INK, 0.085 + _l * 1.6)
			_dot(trunk[-1], 0.0425 + _l * 0.8, INK)
			_dot(trunk[0], 0.05, fur)
			_line(trunk, fur, 0.085)
			_dot(trunk[-1], 0.0425, fur)
			for y: float in [-0.6, -0.55, -0.5]:
				_line(PackedVector2Array([Vector2(-0.03, y), Vector2(0.02, y + 0.005)]), fur.darkened(0.25), _l * 0.7)


func _face(mood: Mood, t: float, eyes: float, kind: String) -> void:
	for x: float in [-1.0, 1.0]:
		var eye := Vector2(x * (0.105 if eyes < -0.8 else 0.078), eyes)
		if mood == Mood.HAPPY:
			_bow(eye + Vector2(0, 0.015), 0.038, PI * 1.05, PI * 1.95, INK, _l * 1.3)
			continue
		var wide := 0.034 if mood == Mood.WORRIED else 0.029
		_dot(eye, wide, INK)
		_dot(eye + Vector2(0.01, -0.011), 0.01, Color.WHITE)
		if mood != Mood.CALM:
			# Brows up in the middle.
			_line(PackedVector2Array([eye + Vector2(x * 0.045, -0.05), eye + Vector2(-x * 0.03, -0.075)]), INK, _l)
	# Behind a trunk only a wide mouth shows.
	var k := 1.7 if kind == "elephant" else 1.0
	var mouth := Vector2(0, -0.595)
	match mood:
		Mood.HAPPY:
			_inked(_arc(mouth - Vector2(0, 0.025), Vector2(0.075 * k, 0.062), 0.0, PI), Color("#8E1F3B"), 0.8)
		Mood.WORRIED:
			_dot(mouth, 0.028 + 0.005 * sin(t * 30.0), INK)
		Mood.GLUM:
			_line(_arc(mouth + Vector2(0, 0.035), Vector2(0.05 * k, 0.05), PI * 1.15, PI * 1.85), INK, _l)
		Mood.SHRUG:
			_line(PackedVector2Array([mouth + Vector2(-0.045 * k, 0), mouth + Vector2(0.045 * k, -0.014)]), INK, _l)
		_:
			_line(_arc(mouth - Vector2(0, 0.03), Vector2(0.05 * k, 0.05), PI * 0.15, PI * 0.85), INK, _l)


# ---------------------------------------------------------------------------
# Hair
# ---------------------------------------------------------------------------

func _hair_back(look: Dictionary) -> void:
	var c: Color = HAIR[look["hairColor"]]
	var bare: bool = look["hat"] == "hat_none" or look["hat"] == "hat_halo"
	match String(look["hair"]):
		"hair_long":
			_inked(PackedVector2Array([Vector2(-0.2, -0.82), Vector2(0.2, -0.82), Vector2(0.25, -0.6), Vector2(0.25, -0.38), Vector2(0.16, -0.35), Vector2(-0.16, -0.35), Vector2(-0.25, -0.38), Vector2(-0.25, -0.6)]), c)
		"hair_bob":
			_inked(PackedVector2Array([Vector2(-0.2, -0.82), Vector2(0.2, -0.82), Vector2(0.255, -0.66), Vector2(0.25, -0.53), Vector2(0.17, -0.5), Vector2(-0.17, -0.5), Vector2(-0.25, -0.53), Vector2(-0.255, -0.66)]), c)
		"hair_ponytail":
			_inked(PackedVector2Array([Vector2(0.1, -0.86), Vector2(0.24, -0.88), Vector2(0.32, -0.78), Vector2(0.33, -0.62), Vector2(0.28, -0.5), Vector2(0.25, -0.62), Vector2(0.18, -0.72)]), c)
		"hair_bun":
			if bare:
				_dot(Vector2(0, -0.96), 0.085 + _l * 0.7, INK)
				_dot(Vector2(0, -0.96), 0.085 - _l * 0.3, c)
				_bow(Vector2(0, -0.955), 0.045, PI * 0.9, PI * 1.8, c.lightened(0.25), _l * 0.9)
		"hair_curly":
			for pass_i in 2:
				for i in 11:
					var a := PI * 0.93 + PI * 1.14 * i / 10.0
					var at := Vector2(0, -0.72) + Vector2.from_angle(a) * 0.205
					_dot(at, 0.075 + (_l * 0.8 if pass_i == 0 else -_l * 0.2), INK if pass_i == 0 else c)
		"hair_scarf":
			_inked(PackedVector2Array([Vector2(-0.2, -0.8), Vector2(0.2, -0.8), Vector2(0.245, -0.65), Vector2(0.22, -0.5), Vector2(0.24, -0.4), Vector2(-0.24, -0.4), Vector2(-0.22, -0.5), Vector2(-0.245, -0.65)]), c)


func _hair_front(look: Dictionary) -> void:
	var c: Color = HAIR[look["hairColor"]]
	var shine := c.lightened(0.22)
	var bare: bool = look["hat"] == "hat_none" or look["hat"] == "hat_halo"
	var style := String(look["hair"])
	if style == "hair_spiky" and not bare:
		style = "hair_short"
	match style:
		"hair_short":
			_cap_of_hair(c, [Vector2(0.185, -0.745), Vector2(0.15, -0.8), Vector2(0.06, -0.825), Vector2(-0.06, -0.79), Vector2(-0.13, -0.805), Vector2(-0.185, -0.745)])
			_bow(Vector2(0, -0.72), 0.17, PI * 1.55, PI * 1.75, shine, _l * 1.4)
		"hair_bob", "hair_long":
			_cap_of_hair(c, [Vector2(0.2, -0.64), Vector2(0.165, -0.74), Vector2(0.13, -0.79), Vector2(-0.13, -0.79), Vector2(-0.165, -0.74), Vector2(-0.2, -0.64)])
			if style == "hair_bob":
				# A straight fringe.
				for x: float in [-0.06, 0.0, 0.06]:
					_line(PackedVector2Array([Vector2(x, -0.8), Vector2(x * 1.05, -0.845)]), c.darkened(0.25), _l * 0.8)
			else:
				_line(PackedVector2Array([Vector2(0.03, -0.9), Vector2(0.01, -0.8)]), c.darkened(0.3), _l * 0.8)
			_bow(Vector2(0, -0.72), 0.17, PI * 1.15, PI * 1.35, shine, _l * 1.4)
		"hair_curly":
			for pass_i in 2:
				for i in 5:
					var at := Vector2(-0.13 + i * 0.065, -0.845 - (0.02 if i % 2 == 0 else 0.0))
					_dot(at, 0.05 + (_l * 0.7 if pass_i == 0 else -_l * 0.2), INK if pass_i == 0 else c)
			_dot(Vector2(-0.06, -0.89), 0.018, shine)
			# The curls join the ones behind.
			for i in 5:
				_dot(Vector2(-0.12 + i * 0.06, -0.885), 0.045, c)
		"hair_bun", "hair_ponytail":
			_cap_of_hair(c, [Vector2(0.19, -0.735), Vector2(0.13, -0.8), Vector2(0.0, -0.835), Vector2(-0.13, -0.8), Vector2(-0.19, -0.735)])
			_bow(Vector2(0, -0.72), 0.17, PI * 1.2, PI * 1.4, shine, _l * 1.4)
			if style == "hair_ponytail":
				_inked_oval(Vector2(0.175, -0.845), Vector2(0.028, 0.034), UiTheme.BADGE)
		"hair_spiky":
			_inked(PackedVector2Array([Vector2(-0.2, -0.735), Vector2(-0.245, -0.87), Vector2(-0.15, -0.86), Vector2(-0.14, -0.98), Vector2(-0.045, -0.9), Vector2(0.02, -1.01), Vector2(0.075, -0.9), Vector2(0.17, -0.97), Vector2(0.155, -0.86), Vector2(0.245, -0.86), Vector2(0.2, -0.735), Vector2(0.13, -0.79), Vector2(0.07, -0.76), Vector2(0.02, -0.81), Vector2(-0.05, -0.765), Vector2(-0.11, -0.8)]), c)
		"hair_scarf":
			# The scarf frames the face and folds under the chin.
			var ring := PackedVector2Array()
			var inner := PackedVector2Array()
			for i in 25:
				var a := TAU * i / 24.0
				ring.append(Vector2(0, -0.7) + Vector2.from_angle(a) * Vector2(0.235, 0.235))
				inner.append(Vector2(0, -0.68) + Vector2.from_angle(a) * Vector2(0.158, 0.158))
			for i in 24:
				_poly(PackedVector2Array([ring[i], ring[i + 1], inner[i + 1], inner[i]]), c)
			_line(ring, INK, _l)
			_line(inner, INK, _l * 0.9)
			_line(PackedVector2Array([Vector2(-0.12, -0.51), Vector2(0.02, -0.45), Vector2(0.17, -0.47)]), c.darkened(0.28), _l)


## Hair over the top of the skull down to `edge` (right to left).
func _cap_of_hair(c: Color, edge: Array) -> void:
	var pts := PackedVector2Array()
	var from := (Vector2(edge[-1]) - Vector2(0, -0.7)).angle()
	var to := (Vector2(edge[0]) - Vector2(0, -0.7)).angle()
	if from > 0.0:
		from -= TAU
	for i in 15:
		pts.append(Vector2(0, -0.7) + Vector2.from_angle(lerpf(from, to, i / 14.0)) * 0.225)
	for p in edge:
		pts.append(p)
	_inked(pts, c)


# ---------------------------------------------------------------------------
# Glasses and hats
# ---------------------------------------------------------------------------

func _glasses(style: String, y: float, x_eye: float) -> void:
	var r := 0.062 if x_eye < 0.1 else 0.07
	var gap := x_eye - r
	# At a seat's size the ink line would fill the lenses.
	var rim := minf(_l * 1.3, r * 0.42)
	match style:
		"glasses_round", "glasses_square", "glasses_3d", "glasses_shades":
			var bridge := maxf(gap, 0.012)
			_line(PackedVector2Array([Vector2(-bridge - 0.008, y - 0.012), Vector2(bridge + 0.008, y - 0.012)]), INK, _l * 1.2)
			for x: float in [-1.0, 1.0]:
				var c := Vector2(x * maxf(x_eye, r + 0.012), y)
				_line(PackedVector2Array([c + Vector2(x * r, -0.01), Vector2(x * 0.195, y - 0.025)]), INK, _l * 1.2)
				match style:
					"glasses_round":
						_dot(c, r, Color(1, 1, 1, 0.2))
						_bow(c, r, 0.0, TAU, INK, rim)
						_bow(c, r * 0.62, PI * 1.1, PI * 1.45, Color.WHITE, _l * 0.8)
					"glasses_square":
						var box := _round_rect(c.x - r, c.y - r * 0.8, r * 2.0, r * 1.6, r * 0.3)
						_poly(box, Color(1, 1, 1, 0.2))
						box.append_array(box.slice(0, 2))
						_line(box, Color("#B3304A"), rim)
					"glasses_3d":
						_poly(_rect(c.x - r * 1.05, c.y - r * 0.85, r * 2.1, r * 1.7), Color.WHITE)
						_poly(_rect(c.x - r * 0.72, c.y - r * 0.52, r * 1.44, r * 1.04), Color("#FF4B5E") if x < 0 else Color("#3CC6F4"))
						_outline(_rect(c.x - r * 1.05, c.y - r * 0.85, r * 2.1, r * 1.7))
					"glasses_shades":
						var lens := _arc(c - Vector2(0, r * 0.7), Vector2(r * 1.12, r * 1.6), 0.0, PI)
						_inked(lens, Color("#2B2745"))
						_line(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.35), c + Vector2(-r * 0.2, r * 0.25)]), Color(1, 1, 1, 0.55), _l)
		"glasses_hearts":
			_line(PackedVector2Array([Vector2(-0.02, y), Vector2(0.02, y)]), INK, _l * 1.2)
			for x: float in [-1.0, 1.0]:
				var c := Vector2(x * maxf(x_eye, 0.08), y)
				var heart := PackedVector2Array()
				for i in 20:
					var a := TAU * i / 20.0
					heart.append(c + Vector2(pow(sin(a), 3.0) * 0.075, -(0.8125 * cos(a) - 0.3125 * cos(2.0 * a) - 0.125 * cos(3.0 * a) - 0.0625 * cos(4.0 * a)) * 0.078))
				_inked(heart, Color("#FF4F7B"))
				_dot(c + Vector2(-0.03, -0.028), 0.012, Color(1, 1, 1, 0.85))
				_line(PackedVector2Array([c + Vector2(x * 0.07, -0.02), Vector2(x * 0.195, y - 0.025)]), INK, _l)
		"glasses_monocle":
			var c := Vector2(maxf(x_eye, 0.075), y)
			_dot(c, r * 1.05, Color(1, 1, 1, 0.4))
			_bow(c, r * 1.05, 0.0, TAU, INK, _l * 2.4)
			_bow(c, r * 1.05, 0.0, TAU, GOLD, _l * 1.2)
			var chain := PackedVector2Array()
			for i in 9:
				var k := i / 8.0
				chain.append(Vector2(lerpf(c.x + r, 0.17, k) + sin(k * PI) * 0.05, lerpf(y + 0.02, -0.4, k)))
			_line(chain, INK, _l * 1.5)
			_line(chain, GOLD, _l * 0.8)
		"glasses_visor":
			var band := PackedVector2Array([Vector2(-0.205, y - 0.055), Vector2(0.205, y - 0.055), Vector2(0.2, y + 0.04), Vector2(0.05, y + 0.055), Vector2(0, y + 0.035), Vector2(-0.05, y + 0.055), Vector2(-0.2, y + 0.04)])
			_poly(band, Color("#33E0E8"))
			_poly(PackedVector2Array([band[0], Vector2(0.205, y - 0.055), Vector2(0.203, y - 0.02), Vector2(-0.203, y - 0.02)]), Color("#B04DF2"))
			_line(PackedVector2Array([Vector2(-0.12, y - 0.035), Vector2(-0.16, y + 0.025)]), Color(1, 1, 1, 0.8), _l * 1.5)
			_outline(band)


func _dome(c: Color, rx := 0.205, ry := 0.15, y := -0.8) -> void:
	_inked(_arc(Vector2(0, y), Vector2(rx, ry), PI, TAU), c)


func _hat(style: String) -> void:
	match style:
		"hat_cap":
			_dome(Color("#E8485A"))
			_line(PackedVector2Array([Vector2(0, -0.945), Vector2(0, -0.82)]), Color("#B5293B"), _l * 0.8)
			_dot(Vector2(0, -0.955), 0.018, INK)
			_dot(Vector2(0, -0.875), 0.042, CREAM)
			_line(PackedVector2Array([Vector2(-0.018, -0.86), Vector2(0.0, -0.885), Vector2(0.02, -0.865)]), Color("#E8485A"), _l)
			_inked(PackedVector2Array([Vector2(-0.2, -0.81), Vector2(0.2, -0.81), Vector2(0.16, -0.775), Vector2(0.08, -0.758), Vector2(-0.08, -0.758), Vector2(-0.16, -0.775)]), Color("#B5293B"))
		"hat_beanie":
			_dome(Color("#28AFC4"), 0.215, 0.17)
			for x: float in [-0.1, 0.0, 0.1]:
				_line(PackedVector2Array([Vector2(x, -0.83), Vector2(x * 0.75, -0.93)]), Color("#1B8596"), _l)
			_inked(_round_rect(-0.22, -0.85, 0.44, 0.075, 0.03), Color("#7DDCE8"))
			_dot(Vector2(0, -0.985), 0.045 + _l * 0.6, INK)
			_dot(Vector2(0, -0.985), 0.045 - _l * 0.3, CREAM)
		"hat_party":
			var cone := PackedVector2Array([Vector2(-0.14, -0.84), Vector2(0, -1.16), Vector2(0.14, -0.84), Vector2(0, -0.815)])
			_poly(cone, Color("#8E5BE8"))
			for i in 3:
				var a := 0.18 + i * 0.27
				_poly(PackedVector2Array([Vector2(-0.14, -0.84).lerp(Vector2(0, -1.16), a), Vector2(0.14, -0.84).lerp(Vector2(0, -1.16), a + 0.1), Vector2(0.14, -0.84).lerp(Vector2(0, -1.16), a + 0.2), Vector2(-0.14, -0.84).lerp(Vector2(0, -1.16), a + 0.1)]), GOLD)
			_outline(cone)
			for i in 6:
				_dot(Vector2.from_angle(TAU * i / 6.0) * 0.028 + Vector2(0, -1.155), 0.024, UiTheme.BADGE)
		"hat_bowler":
			_inked_oval(Vector2(0, -0.805), Vector2(0.27, 0.038), Color("#4A4468"))
			_dome(Color("#4A4468"), 0.185, 0.165, -0.815)
			_poly(_rect(-0.183, -0.855, 0.366, 0.035), UiTheme.BADGE)
			_line(PackedVector2Array([Vector2(-0.1, -0.93), Vector2(-0.05, -0.955)]), Color("#8D86B5"), _l * 1.4)
			_outline(_arc(Vector2(0, -0.815), Vector2(0.185, 0.165), PI, TAU))
		"hat_hard":
			_dome(Color("#FFC21A"), 0.215, 0.165)
			_inked(_round_rect(-0.04, -0.98, 0.08, 0.15, 0.03), Color("#FFD95E"))
			_inked(_round_rect(-0.25, -0.825, 0.5, 0.045, 0.02), Color("#FFC21A"))
		"hat_chef":
			for pass_i in 2:
				for f: Array in [[-0.13, -0.97, 0.085], [0.13, -0.97, 0.085], [0.0, -1.02, 0.1]]:
					_dot(Vector2(f[0], f[1]), f[2] + (_l * 0.7 if pass_i == 0 else -_l * 0.3), INK if pass_i == 0 else Color.WHITE)
			_poly(_rect(-0.15, -0.95, 0.3, 0.1), Color.WHITE)
			for x: float in [-0.07, 0.0, 0.07]:
				_line(PackedVector2Array([Vector2(x, -0.94), Vector2(x, -0.88)]), Color("#C9D3E6"), _l)
			_inked(_round_rect(-0.18, -0.87, 0.36, 0.075, 0.015), Color("#F1F4FB"))
		"hat_cowboy":
			_inked(PackedVector2Array([Vector2(-0.15, -0.83), Vector2(-0.14, -0.97), Vector2(-0.08, -1.02), Vector2(0, -0.98), Vector2(0.08, -1.02), Vector2(0.14, -0.97), Vector2(0.15, -0.83)]), Color("#C98A4B"))
			_poly(_rect(-0.148, -0.875, 0.296, 0.035), Color("#7A3E1C"))
			_dot(Vector2(0, -0.858), 0.018, GOLD)
			_inked(PackedVector2Array([Vector2(-0.32, -0.88), Vector2(-0.2, -0.84), Vector2(0, -0.825), Vector2(0.2, -0.84), Vector2(0.32, -0.88), Vector2(0.27, -0.805), Vector2(0.12, -0.775), Vector2(-0.12, -0.775), Vector2(-0.27, -0.805)]), Color("#C98A4B"))
		"hat_headphones":
			_bow(Vector2(0, -0.72), 0.222, PI * 1.02, PI * 1.98, INK, 0.05 + _l)
			_bow(Vector2(0, -0.72), 0.222, PI * 1.02, PI * 1.98, Color("#F07AAE"), 0.05 - _l * 0.6)
			for x: float in [-1.0, 1.0]:
				_inked_oval(Vector2(x * 0.215, -0.7), Vector2(0.05, 0.08), Color("#F07AAE"))
				_oval(Vector2(x * 0.225, -0.7), Vector2(0.022, 0.045), CREAM)
		"hat_top":
			_inked(PackedVector2Array([Vector2(-0.145, -0.82), Vector2(-0.16, -1.14), Vector2(0.16, -1.14), Vector2(0.145, -0.82)]), Color("#3B3558"))
			_poly(PackedVector2Array([Vector2(-0.145, -0.9), Vector2(0.145, -0.9), Vector2(0.144, -0.84), Vector2(-0.144, -0.84)]), UiTheme.BADGE)
			_line(PackedVector2Array([Vector2(-0.105, -1.09), Vector2(-0.1, -0.95)]), Color("#7B73A8"), _l * 1.5)
			_outline(PackedVector2Array([Vector2(-0.145, -0.82), Vector2(-0.16, -1.14), Vector2(0.16, -1.14), Vector2(0.145, -0.82)]))
			_inked_oval(Vector2(0, -0.81), Vector2(0.255, 0.038), Color("#3B3558"))
		"hat_viking":
			for x: float in [-1.0, 1.0]:
				_inked(PackedVector2Array([Vector2(x * 0.16, -0.9), Vector2(x * 0.26, -0.93), Vector2(x * 0.29, -1.04), Vector2(x * 0.335, -0.93), Vector2(x * 0.29, -0.84), Vector2(x * 0.18, -0.82)]), CREAM)
			_dome(STEEL, 0.21, 0.17)
			_line(PackedVector2Array([Vector2(0, -0.96), Vector2(0, -0.82)]), Color("#8C9ABB"), 0.03)
			_inked(_round_rect(-0.22, -0.845, 0.44, 0.06, 0.02), GOLD)
			for x: float in [-0.14, 0.0, 0.14]:
				_dot(Vector2(x, -0.815), 0.014, INK)
		"hat_halo":
			var ring := _arc(Vector2(0, -1.01), Vector2(0.155, 0.045), 0.0, TAU)
			_line(ring, INK, 0.04 + _l * 1.3)
			_line(ring, GOLD, 0.04)
			_line(_arc(Vector2(0, -1.015), Vector2(0.15, 0.04), PI * 1.1, PI * 1.6), UiTheme.GOLD_PALE, 0.014)


# ---------------------------------------------------------------------------
# Held items
# ---------------------------------------------------------------------------

func _item(look: Dictionary, mood: Mood, t: float, opts: Dictionary) -> void:
	if not _holds(look, mood, opts):
		return
	_up = 0.0
	var x := _item_side(opts)
	var h: Vector2 = _arm(look, x, mood, t, opts)[1]
	var skin := skin_of(look)
	match String(look["item"]):
		"item_coffee":
			var c := h + Vector2(0, -0.06)
			_inked(PackedVector2Array([c + Vector2(-0.055, -0.07), c + Vector2(0.055, -0.07), c + Vector2(0.042, 0.075), c + Vector2(-0.042, 0.075)]), Color.WHITE)
			_poly(PackedVector2Array([c + Vector2(-0.05, -0.02), c + Vector2(0.05, -0.02), c + Vector2(0.045, 0.04), c + Vector2(-0.045, 0.04)]), Color("#C98A4B"), true)
			_inked(_round_rect(c.x - 0.065, c.y - 0.1, 0.13, 0.035, 0.012), Color("#7A3E1C"))
		"item_flower":
			_line(PackedVector2Array([h + Vector2(0, 0.07), h + Vector2(0, -0.17)]), INK, 0.018 + _l * 1.4)
			_line(PackedVector2Array([h + Vector2(0, 0.07), h + Vector2(0, -0.17)]), Color("#2FA86A"), 0.018)
			var c := h + Vector2(0, -0.2)
			for pass_i in 2:
				for i in 6:
					_dot(c + Vector2.from_angle(TAU * i / 6.0) * 0.05, 0.034 + (_l * 0.7 if pass_i == 0 else -_l * 0.2), INK if pass_i == 0 else Color("#FF6F91"))
			_dot(c, 0.032, GOLD)
		"item_newspaper":
			var c := h + Vector2(x * 0.02, -0.05)
			_inked(PackedVector2Array([c + Vector2(-0.1, -0.13), c + Vector2(0.1, -0.13), c + Vector2(0.1, 0.12), c + Vector2(-0.1, 0.12)]), CREAM)
			_poly(_rect(c.x - 0.075, c.y - 0.105, 0.15, 0.035), INK)
			_poly(_rect(c.x - 0.075, c.y - 0.05, 0.07, 0.07), Color("#B7AEE6"))
			for i in 4:
				var y := c.y - 0.045 + i * 0.022
				_line(PackedVector2Array([Vector2(c.x + 0.012, y), Vector2(c.x + 0.075, y)]), UiTheme.INK_SOFT, _l * 0.6)
			for i in 2:
				_line(PackedVector2Array([Vector2(c.x - 0.075, c.y + 0.045 + i * 0.025), Vector2(c.x + 0.075, c.y + 0.045 + i * 0.025)]), UiTheme.INK_SOFT, _l * 0.6)
			h = c + Vector2(-x * 0.02, 0.1)
		"item_balloon":
			var sway := sin(t * 1.8) * 0.02
			var c := h + Vector2(x * 0.03 + sway, -0.42)
			_line(PackedVector2Array([h, h.lerp(c, 0.5) + Vector2(x * 0.02, 0), c + Vector2(0, 0.12)]), INK, _l * 0.8)
			_inked(PackedVector2Array([c + Vector2(-0.022, 0.145), c + Vector2(0.022, 0.145), c + Vector2(0, 0.11)]), Color("#E8485A"))
			_inked_oval(c, Vector2(0.1, 0.12), Color("#E8485A"))
			_oval(c + Vector2(-0.038, -0.045), Vector2(0.018, 0.03), Color(1, 1, 1, 0.75))
		"item_briefcase":
			var c := h + Vector2(0, 0.105)
			_line(PackedVector2Array([c + Vector2(-0.04, -0.075), c + Vector2(-0.035, -0.11), c + Vector2(0.035, -0.11), c + Vector2(0.04, -0.075)]), INK, 0.028)
			_inked(_round_rect(c.x - 0.13, c.y - 0.075, 0.26, 0.17, 0.02), Color("#A8622D"))
			_line(PackedVector2Array([c + Vector2(-0.125, 0.0), c + Vector2(0.125, 0.0)]), Color("#7A3E1C"), _l * 1.3)
			for f: float in [-0.07, 0.07]:
				_inked(_rect(c.x + f - 0.016, c.y - 0.018, 0.032, 0.036), GOLD, 0.7)
		"item_magnifier":
			var c := h + Vector2(x * 0.03, -0.16)
			_line(PackedVector2Array([h + Vector2(-x * 0.01, 0.05), c + Vector2(-x * 0.01, 0.07)]), INK, 0.045 + _l)
			_line(PackedVector2Array([h + Vector2(-x * 0.01, 0.05), c + Vector2(-x * 0.01, 0.07)]), Color("#A8622D"), 0.045 - _l)
			_dot(c, 0.095 + _l * 0.5, INK)
			_dot(c, 0.09 - _l * 0.3, GOLD)
			_dot(c, 0.066 + _l * 0.4, INK)
			_dot(c, 0.066, Color("#D8F1FF"))
			_line(PackedVector2Array([c + Vector2(-0.035, 0.0), c + Vector2(0.005, -0.04)]), Color.WHITE, _l * 1.5)
		"item_umbrella":
			var top := h + Vector2(x * 0.02, -0.36)
			_line(PackedVector2Array([h + Vector2(0, 0.08), top]), INK, 0.03)
			var dome := _arc(top + Vector2(0, 0.08), Vector2(0.2, 0.14), PI, TAU)
			for i in 4:
				var a := 0.2 - i * 0.1
				dome.append(top + Vector2(a - 0.05, 0.055))
				dome.append(top + Vector2(a - 0.1, 0.08))
			_poly(dome, Color("#3F6BE8"))
			_poly(PackedVector2Array([top + Vector2(0, -0.06), top + Vector2(0.1, 0.08), top + Vector2(0.05, 0.055), top + Vector2(0, 0.08), top + Vector2(-0.05, 0.055), top + Vector2(-0.1, 0.08)]), GOLD)
			_outline(dome)
			_line(PackedVector2Array([top + Vector2(0, -0.06), top + Vector2(0, -0.085)]), INK, 0.02)
		"item_piggy":
			var c := h + Vector2(x * 0.02, -0.07)
			for f: float in [-0.055, 0.05]:
				_inked(_rect(c.x + f - 0.018, c.y + 0.05, 0.036, 0.05), PINK.darkened(0.1))
			_inked_oval(c, Vector2(0.115, 0.085), PINK)
			_inked(PackedVector2Array([c + Vector2(x * 0.03, -0.07), c + Vector2(x * 0.075, -0.12), c + Vector2(x * 0.085, -0.055)]), PINK)
			_inked_oval(c + Vector2(x * 0.11, 0.0), Vector2(0.025, 0.033), Color("#FFC3CE"))
			_dot(c + Vector2(x * 0.06, -0.022), 0.011, INK)
			_line(PackedVector2Array([c + Vector2(-0.03, -0.083), c + Vector2(0.02, -0.085)]), INK, _l * 1.4)
			_dot(c + Vector2(-0.005, -0.115), 0.034 + _l * 0.5, INK)
			_dot(c + Vector2(-0.005, -0.115), 0.032, GOLD)
			h = c + Vector2(-x * 0.04, 0.085)
		"item_moneybag":
			var c := h + Vector2(0, -0.06)
			_inked(PackedVector2Array([c + Vector2(-0.05, -0.1), c + Vector2(-0.065, -0.155), c + Vector2(0, -0.135), c + Vector2(0.065, -0.155), c + Vector2(0.05, -0.1)]), Color("#D9A566"))
			_inked(PackedVector2Array([c + Vector2(-0.045, -0.1), c + Vector2(0.045, -0.1), c + Vector2(0.115, 0.0), c + Vector2(0.12, 0.07), c + Vector2(0.08, 0.11), c + Vector2(-0.08, 0.11), c + Vector2(-0.12, 0.07), c + Vector2(-0.115, 0.0)]), Color("#D9A566"))
			_line(PackedVector2Array([c + Vector2(-0.05, -0.1), c + Vector2(0.05, -0.1)]), Color("#7A3E1C"), 0.022)
			_dot(c + Vector2(0, 0.02), 0.05 + _l * 0.5, INK)
			_dot(c + Vector2(0, 0.02), 0.048, GOLD)
			_bow(c + Vector2(0, 0.02), 0.03, 0.0, TAU, Color("#C77A00"), _l * 0.9)
			h = c + Vector2(-x * 0.03, 0.1)
		"item_trophy":
			var c := h + Vector2(0, -0.12)
			for f: float in [-1.0, 1.0]:
				_bow(c + Vector2(f * 0.08, -0.03), 0.04, 0.0, TAU, INK, 0.022 + _l * 1.3)
				_bow(c + Vector2(f * 0.08, -0.03), 0.04, 0.0, TAU, GOLD, 0.022)
			_inked(PackedVector2Array([c + Vector2(-0.085, -0.1), c + Vector2(0.085, -0.1), c + Vector2(0.075, -0.01), c + Vector2(0.03, 0.045), c + Vector2(0.02, 0.09), c + Vector2(-0.02, 0.09), c + Vector2(-0.03, 0.045), c + Vector2(-0.075, -0.01)]), GOLD)
			_line(PackedVector2Array([c + Vector2(-0.05, -0.075), c + Vector2(-0.045, -0.02)]), UiTheme.GOLD_PALE, 0.02)
			_inked(_rect(c.x - 0.055, c.y + 0.085, 0.11, 0.04), Color("#7A3E1C"))
	# Fingers over what they hold.
	_dot(h, 0.045 + _l * 0.7, INK)
	_dot(h, 0.045, Color("#F1F4FB") if look["top"] == "top_space" else skin)


func _spark(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(c + Vector2.from_angle(TAU * i / 8.0 - PI / 2.0) * (r if i % 2 == 0 else r * 0.35))
	_poly(pts, Color.WHITE, true)


# ---------------------------------------------------------------------------
# The pen: everything ends in one of these
# ---------------------------------------------------------------------------

static func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


static func _round_rect(x: float, y: float, w: float, h: float, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners := [Vector2(x + w - r, y + r), Vector2(x + w - r, y + h - r), Vector2(x + r, y + h - r), Vector2(x + r, y + r)]
	for i in 4:
		for j in 4:
			out.append(corners[i] + Vector2.from_angle(-PI / 2.0 + (i + j / 3.0) * PI / 2.0) * r)
	return out


static func _arc(c: Vector2, r: Vector2, from: float, to: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 24 if to - from > PI * 1.2 else 13
	for i in n:
		pts.append(c + Vector2.from_angle(lerpf(from, to, i / float(n - 1))) * r)
	return pts


func _tone(c: Color) -> Color:
	return c.lerp(Color(Color.GRAY, c.a), 0.55) if _grey else c


func _inked(pts: PackedVector2Array, col: Color, edge := 1.0) -> void:
	_poly(pts, col)
	_outline(pts, edge)


func _outline(pts: PackedVector2Array, edge := 1.0) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	# WHY one more point: an open polyline leaves a notch where it closes.
	closed.append(pts[1])
	_line(closed, INK, _l * edge)


func _inked_oval(c: Vector2, r: Vector2, col: Color) -> void:
	_oval(c, r + Vector2.ONE * _l * 0.5, INK)
	_oval(c, r - Vector2.ONE * _l * 0.5, col)


## `smooth` adds a feathered hairline, for shapes with no ink around them.
func _poly(pts: PackedVector2Array, col: Color, smooth := false) -> void:
	col = _tone(col)
	var moved := _lifted(pts)
	if _cut and not _inside(moved, 0.0):
		for part in Geometry2D.intersect_polygons(moved, _region()):
			_fill(part, col)
		return
	_fill(moved, col)
	if smooth:
		var closed := _scaled(moved)
		closed.append(closed[0])
		_g.draw_polyline(closed, col, 1.0, true)


func _line(pts: PackedVector2Array, col: Color, wide: float) -> void:
	col = _tone(col)
	var moved := _lifted(pts)
	if _cut and not _inside(moved, wide / 2.0):
		for part in Geometry2D.intersect_polyline_with_polygon(moved, _region()):
			_g.draw_polyline(_scaled(part), col, wide * _k, true)
		return
	_g.draw_polyline(_scaled(moved), col, wide * _k, true)


func _dot(c: Vector2, r: float, col: Color) -> void:
	c.y += _up
	if _cut and c.y + r > _cc.y and c.distance_to(_cc) + r > _cr:
		_poly(_arc(c - Vector2(0, _up), Vector2(r, r), 0.0, TAU).slice(0, 23), col)
		return
	_g.draw_circle(c * _k, r * _k, _tone(col), true, -1.0, true)


func _oval(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		pts.append(c + Vector2.from_angle(TAU * i / 32.0) * r)
	_poly(pts, col, true)


func _bow(c: Vector2, r: float, from: float, to: float, col: Color, wide: float) -> void:
	_g.draw_arc((c + Vector2(0, _up)) * _k, r * _k, from, to, 40 if to - from > PI else 14, _tone(col), wide * _k, true)


func _lifted(pts: PackedVector2Array) -> PackedVector2Array:
	return pts if _up == 0.0 else Transform2D(0.0, Vector2(0, _up)) * pts


func _scaled(pts: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(_k, _k), 0.0, Vector2.ZERO) * pts


## True when nothing of `pts` lies under the bust's circle.
func _inside(pts: PackedVector2Array, margin: float) -> bool:
	for p in pts:
		if p.y + margin > _cc.y and p.distance_to(_cc) + margin > _cr:
			return false
	return true


## Where a bust may draw: the circle's lower half and everything above it.
func _region() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(-2, -3), Vector2(2, -3), Vector2(2, _cc.y), Vector2(_cr, _cc.y)])
	for i in 41:
		pts.append(_cc + Vector2.from_angle(PI * i / 40.0) * _cr)
	pts.append(Vector2(-2, _cc.y))
	return pts


## WHY a mesh kept by shape: up to seven figures a frame, and drawing a
## polygon cuts it into triangles anew each time. Only a shape that comes back
## is kept: one that moves is new in every frame. A kept mesh is never freed,
## as a canvas item that is not redrawn goes on pointing at it.
func _fill(pts: PackedVector2Array, col: Color) -> void:
	var to := Transform2D(0.0, Vector2(_k, _k), 0.0, Vector2.ZERO)
	if _meshes.has(pts):
		_g.draw_mesh(_meshes[pts], null, to, col)
		return
	var tris := Geometry2D.triangulate_polygon(pts)
	if tris.is_empty():
		return
	if not _seen.has(pts) or _meshes.size() >= MESHES:
		if _seen.size() >= MESHES:
			_seen.clear()
		# A copy: the caller may go on to change its own.
		_seen[pts.duplicate()] = true
		RenderingServer.canvas_item_add_triangle_array(_g.get_canvas_item(), tris, to * pts, PackedColorArray([col]))
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_INDEX] = tris
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[pts.duplicate()] = mesh
	_seen.erase(pts)
	_g.draw_mesh(mesh, null, to, col)
