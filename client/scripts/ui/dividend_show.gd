class_name DividendShow
extends Control
## Dividend day as a bowling alley's overhead cartoon. Each company is a
## bowling ball, the players who owe it a dividend are the pins, and the
## player with the majority pops up to catch their coins. The scorecard on top
## keeps what every company paid.
##
##   strike   somebody pays: the ball knocks the pins, coins fly out of them
##   gutter   no majority: the ball rolls into the gutter, the pins laugh
##   alone    a majority nobody else holds: there are no pins to knock
##   broke    the others who hold it have no capital left: the pins turn out
##            empty pockets, and the ball goes by
##   finale   the winner on a heap of gold
##
## Everything on the stage is drawn from the shot and its clock (`_shot`,
## `_t`), so a shot can be cut short or shown at any moment. A tap goes to the next
## shot, Skip ends the show. With reduced motion each shot is one or two
## still pictures.

signal finished

## Seconds from a shot's start to the ball reaching the pins. The first ball
## winds up for longer, so the idea lands once.
const HIT_FIRST := 1.3
const HIT_NEXT := 0.88
## Seconds a strike runs on after the hit.
const AFTER_STRIKE := 1.55
const AFTER_STRIKE_AGAIN := 1.35
const AFTER_GUTTER := 1.35
## After the first gutter or empty lane the joke is known: they run on for less.
const AFTER_AGAIN := 0.95
const INTRO_SECONDS := 1.1
const FINALE_SECONDS := 2.8
## The roll itself, at the end of the wind-up.
const ROLL_SECONDS := 0.42
## The shutter between two shots, down and up.
const SHUT_SECONDS := 0.2
const OPEN_SECONDS := 0.24
## How long of SHUT_SECONDS it stays closed.
const HOLD_SECONDS := 0.04
const COIN_FLIGHT := 0.55
## A tap this soon after a shot began is the tail of the last one.
const TAP_GUARD := 0.2
## A frame counts for at most this long (the app was in the background).
const MAX_STEP := 0.1

const LANE_LIGHT := Color("#F3C98B")
const LANE_DARK := Color("#D79A55")
const GUTTER := Color("#1B1245")
const NEON_PINK := Color("#FF5FA8")
const NEON_BLUE := Color("#4FD8FF")
const PIN_SHADE := Color("#D9D2EE")
const GLOVE := Color.WHITE

## Half the pin's outline, base to crown: [height, half width], both as
## parts of the pin's height. A bigger head than a real pin, for the face.
const PROFILE := [[0.0, 0.10], [0.03, 0.135], [0.14, 0.19], [0.28, 0.22], [0.42, 0.195], [0.54, 0.135], [0.62, 0.115], [0.7, 0.14], [0.8, 0.17], [0.9, 0.15], [0.97, 0.085], [1.0, 0.0]]

enum Mood { CALM, SCARED, DIZZY, HAPPY, SHRUG }

## Design points to px.
var s := 1.85
## The top safe-area inset, px.
var inset_top := 0.0
var inset_bottom := 0.0
var sfx: Sfx
## Still pictures instead of motion. Set before `play`.
var still := false

var _seats: Array = []
var _my_seat := -1
var _colors: Dictionary = {}
var _shots: Array[Dictionary] = []
var _shot := -1
var _t := 0.0
var _over := false
var _room: Control
var _stage: Control
var _word: Control
var _shutter: Control
var _card: Control
## What the scorecard last showed, so it is drawn only when that changes.
var _card_state := Vector2i(-2, 0)
## Texts cut and sized to their room, and plates, kept from frame to frame.
var _fits: Dictionary = {}
var _boxes: Dictionary = {}
var _skip: Button
static var _pin_shape := PackedVector2Array()
static var _pin_body: ArrayMesh
static var _pin_shadow: ArrayMesh


## `result` is the server's DividendResult and `seats` the final view's
## seats (their portfolios hold every share). `colors` maps a seat to its
## avatar colour at the table.
func setup(result: Dictionary, seats: Array, my_seat: int, colors: Dictionary) -> void:
	_seats = seats
	_my_seat = my_seat
	_colors = colors
	_shots = _plan(result)


## What was paid, from what was owed. The server pays out of each player's
## bronze only and drops the rest, but its `payments` list the whole debt.
## This repeats its rule (game.ts computeDividends: a coin to each creditor
## in seat order, round and round) from `bronze`, the seats' capital before
## the dividends. Returns the `companies` list, or the one in `result` when
## the outcome does not match the server's scores.
static func settled(result: Dictionary, bronze: Array) -> Array:
	var owed_list: Array = result.get("companies", [])
	var out := owed_list.duplicate(true)
	var n := bronze.size()
	var received := []
	received.resize(n)
	received.fill(0)
	for from in n:
		var debts := []
		for div in out:
			for p in div.get("payments", []):
				if int(p.get("from", -1)) == from:
					debts.append(p)
					p["owed"] = int(p.get("coins", 0))
					p["coins"] = 0
		var budget := int(bronze[from])
		var paying := true
		while budget > 0 and paying:
			paying = false
			for to in n:
				for p in debts:
					if budget > 0 and int(p["to"]) == to and p["coins"] < p["owed"]:
						p["coins"] += 1
						budget -= 1
						received[to] += 1
						paying = true
						break
	for sc in result.get("scores", []):
		var seat := int(sc.get("seat", -1))
		if seat < 0 or seat >= n or int(sc.get("gold", 0)) != received[seat]:
			return owed_list
	return out


func _plan(result: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hit := HIT_FIRST
	var told := {}
	for div in result.get("companies", []):
		var company := int(div.get("company", 0))
		var shot := {"company": company, "hit": hit, "total": 0, "winner": -1, "pins": []}
		var majority = div.get("majority")
		if majority == null:
			shot["kind"] = "gutter"
			shot["pins"] = _holders(company)
		else:
			shot["winner"] = int(majority)
			for p in div.get("payments", []):
				var n := int(p.get("coins", 0))
				shot["pins"].append({"seat": int(p.get("from", 0)), "coins": n})
				shot["total"] += n
			if shot["total"] > 0:
				shot["kind"] = "strike"
				# Only those who pay are knocked down.
				shot["pins"] = shot["pins"].filter(func(p: Dictionary) -> bool: return p["coins"] > 0)
			else:
				shot["kind"] = "alone" if shot["pins"].is_empty() else "broke"
		var kind: String = shot["kind"]
		shot["seconds"] = hit + (
			(AFTER_STRIKE_AGAIN if told.has(kind) else AFTER_STRIKE) if kind == "strike"
			else (AFTER_AGAIN if told.has(kind) else AFTER_GUTTER))
		told[kind] = true
		out.append(shot)
		hit = HIT_NEXT
	if not out.is_empty():
		out.push_front({"kind": "intro", "seconds": INTRO_SECONDS, "hit": 0.0})
	var best: Array[int] = []
	var score := 0
	for sc in result.get("scores", []):
		if int(sc.get("rank", 0)) == 1:
			best.append(int(sc.get("seat", 0)))
			score = int(sc.get("score", 0))
	if not best.is_empty() and not out.is_empty():
		out.append({"kind": "finale", "seconds": FINALE_SECONDS, "hit": 0.0, "winners": best, "score": score})
	return out


## Every seat with a share of `company`, as pins that owe nothing.
func _holders(company: int) -> Array:
	var out := []
	for i in _seats.size():
		for c in _seats[i].get("portfolio", []):
			if int(c.get("company", -1)) == company:
				out.append({"seat": i, "coins": 0})
				break
	return out


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	# WHY its own node: the room does not change, so it is drawn once.
	_room = Control.new()
	_stage = Control.new()
	_shutter = Control.new()
	_card = Control.new()
	# In this order: the shutter comes down over the word, never the scorecard.
	for layer in [_room, _stage, _shutter, _card]:
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
	_room.draw.connect(_draw_room)
	_stage.draw.connect(_draw_stage)
	_shutter.draw.connect(_draw_shutter)
	_card.draw.connect(_draw_scorecard)
	_skip = UiTheme.button("Skip", _px(UiTheme.TYPE_LABEL), _px(36), "ghost")
	_skip.custom_minimum_size = Vector2(_px(72), maxf(48.0, _px(36)))
	_skip.pressed.connect(end)
	add_child(_skip)
	resized.connect(_place_skip)
	_place_skip()
	set_process(false)


func _place_skip() -> void:
	_skip.size = _skip.custom_minimum_size
	_skip.position = Vector2(size.x - _skip.size.x - _px(12), _top())


## Runs the show; `finished` follows, at once when there is nothing to show.
func play() -> void:
	if _shots.is_empty():
		end()
		return
	_start_shot(0)
	set_process(true)


## Cuts to the next shot, or ends the show after the last one.
func next_shot() -> void:
	if _over:
		return
	if _shot + 1 < _shots.size():
		_start_shot(_shot + 1)
	else:
		end()


## Ends the show where it stands. The picture stays until the node is freed.
func end() -> void:
	if _over:
		return
	_over = true
	_skip.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _t > TAP_GUARD:
		next_shot()


func _start_shot(i: int) -> void:
	_shot = i
	_t = 0.0
	_set_word()
	_pose()


func _process(delta: float) -> void:
	var before := _t
	_t += minf(delta, MAX_STEP)
	var shot := _shots[_shot]
	if not _over:
		for cue in _cues(shot):
			if float(cue[0]) > before and float(cue[0]) <= _t:
				if sfx != null:
					sfx.play(cue[1], cue[2])
				if cue[1] == "crash":
					Sfx.buzz(35)
		if _t >= float(shot["seconds"]):
			next_shot()
	_pose()


## Redraws the shot as it is at `_t`.
func _pose() -> void:
	_pose_word()
	_stage.queue_redraw()
	_shutter.queue_redraw()
	var state := Vector2i(_shot, 1 if _paid_out(_shot) else 0)
	if state != _card_state:
		_card_state = state
		_card.queue_redraw()


## A shot's sounds: [second, name, dB].
func _cues(shot: Dictionary) -> Array:
	var hit: float = shot["hit"]
	match String(shot["kind"]):
		"intro":
			return [[0.1, "turn", 0.0]]
		"strike":
			return [[hit - ROLL_SECONDS, "roll", 0.0], [hit, "crash", 0.0], [hit + 0.45, "gold", 0.0]]
		"gutter", "alone", "broke":
			return [[hit - ROLL_SECONDS, "roll", 0.0], [hit, "place", 0.0]]
	return [[0.15, "fanfare", 0.0]]


# ---------------------------------------------------------------------------
# Words
# ---------------------------------------------------------------------------

func _px(dp: float) -> int:
	return int(round(dp * s))


func _top() -> float:
	return maxf(_px(8), inset_top + _px(2))


## Foot of the scorecard: the stage's own top.
func _card_bottom() -> float:
	return _top() + maxf(48.0, _px(36)) + _px(8 + 50)


func _name(seat: int, max_chars := 0) -> String:
	if seat == _my_seat:
		return "You"
	if seat < 0 or seat >= _seats.size() or String(_seats[seat].get("name", "")).strip_edges().is_empty():
		return "?"
	return SeatView.short_name(_seats[seat], max_chars)


func _word_lines(shot: Dictionary) -> Array:
	match String(shot["kind"]):
		"intro":
			return ["DIVIDEND", "DAY"]
		"strike":
			return ["STRIKE!" if shot["pins"].size() > 1 else "SPARE!"]
		"gutter":
			return ["GUTTER BALL"]
		"alone":
			return ["NO PINS!"]
		"broke":
			return ["NO COINS!"]
	var winners: Array = shot["winners"]
	if winners.size() > 1:
		return ["IT'S A TIE!"]
	return ["YOU WIN!"] if winners[0] == _my_seat else [_name(winners[0], 12).to_upper(), "WINS!"]


## The shot's big word, in the logo's gold like "YOUR TURN" at the table.
func _set_word() -> void:
	if _word != null:
		_word.queue_free()
	_word = Control.new()
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo := LogoTitle.new()
	logo.lines = _word_lines(_shots[_shot])
	logo.sizes = [1.0, 1.0].slice(0, logo.lines.size())
	logo.tilt = 0.0
	# As large as the screen's width allows.
	var wide := 0.0
	for line in logo.lines:
		wide = maxf(wide, UiTheme.display_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0)
	logo.px = minf(_px(58), size.x * 0.88 / maxf(wide + 0.4, 1.0))
	if _shots[_shot]["kind"] == "intro":
		# Two lines between the scorecard and the pins' heads.
		logo.px = minf(logo.px, (_horizon() - _pin_h(1) * 1.05 - _card_bottom()) / 2.6)
	_word.add_child(logo)
	add_child(_word)
	move_child(_word, _shutter.get_index())
	logo.size = logo.get_combined_minimum_size()
	_word.size = logo.size
	_word.pivot_offset = logo.size / 2.0


func _pose_word() -> void:
	var shot := _shots[_shot]
	var t := _pose_time()
	var at := size * Vector2(0.5, 0.5)
	var begin: float = shot["hit"] + 0.04
	var stay := 0.85
	match String(shot["kind"]):
		"intro":
			at.y = lerpf(_card_bottom(), _horizon() - _pin_h(1), 0.45)
			begin = 0.12
			stay = 10.0
		"finale":
			at.y = lerpf(_card_bottom(), size.y * 0.5, 0.42)
			begin = 0.3
			stay = 10.0
		"gutter", "alone", "broke":
			stay = 10.0
	if still:
		stay = 10.0
	if stay > 1.0 and float(shot["hit"]) > 0.0:
		# The pins stay standing: clear of the names under them.
		at.y = size.y * 0.565
	var k := clampf((t - begin) / 0.24, 0.0, 1.0)
	var gone := clampf((t - begin - stay) / 0.16, 0.0, 1.0)
	_word.visible = k > 0.0 and gone < 1.0
	_word.position = at - _word.size / 2.0
	_word.rotation = deg_to_rad(LogoTitle.TILT_DEG)
	_word.scale = Vector2.ONE * (lerpf(1.9, 1.0, _back_out(k)) + 0.15 * gone)
	_word.modulate.a = minf(1.0, k * 2.5) * (1.0 - gone)


# ---------------------------------------------------------------------------
# The stage
# ---------------------------------------------------------------------------

## The clock the pictures are drawn for. With reduced motion a shot is the
## moment before the hit, then the moment after everything has landed.
func _pose_time() -> float:
	if not still:
		return _t
	var shot := _shots[_shot]
	var hit: float = shot["hit"]
	if hit <= 0.0:
		return 0.9
	return hit - ROLL_SECONDS - 0.02 if _t < hit else hit + 1.05


func _horizon() -> float:
	return size.y * 0.46


## A spot on the lane: `x` from -1 (left edge) to 1, `z` from 0 (at the
## player's feet) to 1 (the pins).
func _lane(x: float, z: float) -> Vector2:
	var k := _depth(z)
	return Vector2(size.x * (0.5 + x * 0.62 * k), lerpf(_horizon(), size.y * 0.9, (k - 0.5) / 0.5))


## How large a thing at `z` is drawn.
func _depth(z: float) -> float:
	return 1.0 / (1.0 + z)


func _draw_room() -> void:
	var c := _room
	var w := size.x
	var h := size.y
	var y := _horizon()
	# Painted past the screen's edges, which the shake would otherwise uncover.
	var m := 20.0 * s
	c.draw_polygon(PackedVector2Array([Vector2(-m, -m), Vector2(w + m, -m), Vector2(w + m, y), Vector2(-m, y)]), PackedColorArray([UiTheme.NIGHT, UiTheme.NIGHT, UiTheme.ROYAL_GLOW, UiTheme.ROYAL_GLOW]))
	# Stars on the back wall, as on a glow-in-the-dark alley.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 46:
		var p := Vector2(rng.randf() * w, rng.randf() * y)
		var r := rng.randf_range(0.8, 2.2) * s
		var col: Color = [UiTheme.GOLD_PALE, NEON_PINK, NEON_BLUE][i % 3]
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 2), p + Vector2(r * 0.5, 0), p + Vector2(0, r * 2), p + Vector2(-r * 0.5, 0)]), Color(col, 0.6))
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 2, 0), p + Vector2(0, -r * 0.5), p + Vector2(r * 2, 0), p + Vector2(0, r * 0.5)]), Color(col, 0.6))
	# The floor either side, then the lane between its gutters.
	c.draw_polygon(PackedVector2Array([Vector2(-m, y), Vector2(w + m, y), Vector2(w + m, h + m), Vector2(-m, h + m)]), PackedColorArray([UiTheme.ROYAL, UiTheme.ROYAL, UiTheme.NIGHT, UiTheme.NIGHT]))
	var strip := func(x0: float, x1: float, far: Color, near: Color) -> void:
		c.draw_polygon(PackedVector2Array([_lane(x0, 1), _lane(x1, 1), _lane(x1, -0.2), _lane(x0, -0.2)]), PackedColorArray([far, far, near, near]))
	strip.call(-1.24, 1.24, GUTTER, UiTheme.OUTLINE)
	strip.call(-1.0, 1.0, LANE_DARK, LANE_LIGHT)
	for i in 10:
		if i % 2 == 0:
			strip.call(-1.0 + i * 0.2, -0.8 + i * 0.2, Color(LANE_DARK, 0.35), Color(LANE_DARK, 0.3))
	# The aiming arrows.
	for i in 5:
		var x := (i - 2) * 0.32
		var z := 0.36 + absf(i - 2) * -0.05
		c.draw_colored_polygon(PackedVector2Array([_lane(x, z + 0.09), _lane(x + 0.06, z), _lane(x - 0.06, z)]), Color(UiTheme.OUTLINE, 0.55))
	for side in [-1.0, 1.0]:
		var tube: Color = NEON_PINK if side < 0 else NEON_BLUE
		for pass_i in 3:
			var wide: float = [9.0, 5.0, 2.0][pass_i] * s
			var col: Color = [Color(tube, 0.18), Color(tube, 0.4), tube.lightened(0.55)][pass_i]
			c.draw_line(_lane(side * 1.3, 1), _lane(side * 1.3, -0.2), col, wide, true)
	# The lit mouth behind the pins, light enough for their ink arms.
	var left := _lane(-1.24, 1).x
	var right := _lane(1.24, 1).x
	var tall := _pin_h(1) * 1.12
	c.draw_polygon(PackedVector2Array([Vector2(left, y - tall), Vector2(right, y - tall), Vector2(right, y), Vector2(left, y)]), PackedColorArray([UiTheme.ROYAL, UiTheme.ROYAL, UiTheme.VIOLET, UiTheme.VIOLET]))
	var frame := UiTheme.ink_box(UiTheme.OUTLINE, int(8 * s), 0)
	c.draw_style_box(frame, Rect2(left - 7.0 * s, y - tall - 9.0 * s, right - left + 14.0 * s, 10.0 * s))
	for x in [left - 7.0 * s, right]:
		c.draw_rect(Rect2(x, y - tall, 7.0 * s, tall), UiTheme.OUTLINE)


func _draw_stage() -> void:
	if _shot < 0:
		return
	var shot := _shots[_shot]
	var t := _pose_time()
	var kind := String(shot["kind"])
	var since := t - float(shot["hit"])
	if kind == "strike" and since > 0.0 and not still:
		var fade := maxf(0.0, 1.0 - since / 0.35)
		_shake(Vector2(sin(since * 95.0), cos(since * 78.0)) * 9.0 * s * fade * fade)
	else:
		_shake(Vector2.ZERO)
	match kind:
		"intro":
			_draw_intro(t)
		"finale":
			_draw_finale(shot, t)
		_:
			_draw_frame(shot, t)


func _shake(by: Vector2) -> void:
	_room.position = by
	_base = Transform2D(0.0, by)
	_stage.draw_set_transform_matrix(_base)


## What everything on the stage is drawn relative to (the shake).
var _base := Transform2D.IDENTITY


func _draw_intro(t: float) -> void:
	var everyone := []
	for i in _seats.size():
		everyone.append({"seat": i, "coins": 0})
	for i in everyone.size():
		var spot := _pin_spot(i, everyone.size())
		var hop := absf(sin(t * 7.0 + i * 0.9)) * _px(9)
		var rise := (1.0 - _back_out(clampf((t - i * 0.04) / 0.3, 0.0, 1.0))) * _px(60)
		_pin(spot + Vector2(0, rise - hop), _pin_h(everyone.size()), 0.0, everyone[i]["seat"], Mood.HAPPY, t + i)
		_name_tag(everyone[i]["seat"], spot, everyone.size())


## One company's shot.
func _draw_frame(shot: Dictionary, t: float) -> void:
	var kind := String(shot["kind"])
	var hit: float = shot["hit"]
	var since := t - hit
	var pins: Array = shot["pins"]
	_draw_sign(shot["company"], t)
	if kind == "strike" and since >= 0.0:
		_draw_burst(since)
	# The biggest payer takes the camera.
	var star := -1
	if pins.size() > 1:
		star = 0
		for i in pins.size():
			if int(pins[i]["coins"]) > int(pins[star]["coins"]):
				star = i
	var ph := _pin_h(pins.size())
	var fear := clampf((t - 0.35) / maxf(hit - 0.35, 0.1), 0.0, 1.0)
	var behind := kind == "strike" and since >= 0.0
	if behind:
		_draw_ball(shot, t)
	for i in pins.size():
		var seat: int = pins[i]["seat"]
		var spot := _pin_spot(i, pins.size())
		if kind == "strike" and since >= 0.0:
			if still:
				_pin(spot, ph, 0.12 * (1.0 if i % 2 == 0 else -1.0), seat, Mood.DIZZY, 0.0)
				_name_tag(seat, spot, pins.size())
			elif i != star:
				_draw_flying(spot, ph, seat, i, pins.size(), since)
			continue
		if kind == "broke" and since >= 0.0:
			_pin(spot, ph, 0.0, seat, Mood.SHRUG, t + i)
		elif kind == "gutter" and since >= 0.0:
			_pin(spot - Vector2(0, absf(sin(since * 9.0 + i)) * _px(16)), ph, 0.0, seat, Mood.HAPPY, t + i)
		else:
			var tremble := sin(t * 60.0 + i * 2.0) * fear * 1.6 * s
			_pin(spot + Vector2(tremble, 0), ph, 0.0, seat, Mood.SCARED if fear > 0.05 else Mood.CALM, t + i)
		_name_tag(seat, spot, pins.size())
		var owes: int = pins[i]["coins"]
		if owes > 0:
			var ch := 15.0 * s
			var w := CapitalChip.width(owes, "", ch)
			CapitalChip.draw(_stage, spot + Vector2(-w / 2.0 + 2.0 * s, -ph - 12.0 * s), owes, "", ch, false, 0.0, UiTheme.NIGHT)
			_stage.draw_set_transform_matrix(_base)
	if not behind:
		_draw_ball(shot, t)
	if since < 0.0:
		return
	match kind:
		"strike":
			_draw_collector(shot["winner"], since)
			if star >= 0:
				_draw_splat(_pin_spot(star, pins.size()), ph, pins[star]["seat"], since)
			_draw_coins(shot, since)
		"gutter":
			_draw_plate("No majority, no dividend" if not pins.is_empty() else "Nobody holds it, no dividend", clampf(since / 0.2, 0.0, 1.0))
		"broke":
			_draw_plate("They have no capital left to pay", clampf(since / 0.2, 0.0, 1.0))
		"alone":
			var up := _back_out(clampf((since - 0.1) / 0.3, 0.0, 1.0))
			var bh := size.y * 0.24
			_pin(Vector2(size.x / 2.0, _plate_top() + bh * (1.1 - up * 1.02)), bh, 0.0, shot["winner"], Mood.SHRUG, t)
			var who: int = shot["winner"]
			_draw_plate("Only you hold it, so nobody pays" if who == _my_seat else "Only %s holds it, so nobody pays" % _name(who, 10), clampf(since / 0.2, 0.0, 1.0))


## The company's name over the pins, on the board that hides the machine.
func _draw_sign(company: int, t: float) -> void:
	var drop := 1.0 - _back_out(clampf((t - 0.05) / 0.28, 0.0, 1.0))
	var h := 52.0 * s
	var y := lerpf(_card_bottom() + 14.0 * s, _horizon() - _pin_h(1) * 1.12 - 30.0 * s - h, 0.6)
	# Out from behind the scorecard, never above it.
	y = lerpf(y, _card_bottom() - h, clampf(drop, -1.0, 1.0))
	var name_text := Companies.name_of(company)
	var font := UiTheme.display_font()
	var px := _px(21)
	var logo := 34.0 * s
	var room := size.x - 40.0 * s
	var fit := _fit_text(font, name_text, px, room - logo - 40.0 * s)
	name_text = fit[0]
	px = fit[1]
	var tw: float = fit[2]
	var w := tw + logo + 40.0 * s
	var box := Rect2((size.x - w) / 2.0, y, w, h)
	for x in [box.position.x + 24.0 * s, box.end.x - 24.0 * s]:
		_stage.draw_line(Vector2(x, _card_bottom() - 10.0 * s), Vector2(x, y + 4.0 * s), UiTheme.OUTLINE, 3.0 * s)
	var board := _box(Companies.color_of(company), 14.0, 2.0, 4.0)
	_stage.draw_style_box(board, box)
	var mid := y + h / 2.0 - 1.0 * s
	_stage.draw_circle(Vector2(box.position.x + 14.0 * s + logo / 2.0, mid), logo * 0.56, Companies.CARD_FACE, true, -1.0, true)
	_logo(_stage, company, Vector2(box.position.x + 14.0 * s + logo / 2.0, mid), logo * 0.8)
	_stage.draw_string(font, Vector2(box.position.x + 24.0 * s + logo, mid + px * 0.36), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Companies.band_text_color(company))


func _logo(on: CanvasItem, company: int, at: Vector2, box: float) -> void:
	var pic := Companies.picture_of(company)
	if pic != null:
		CompanyLogos.draw_picture(on, pic, at, box)
	else:
		CompanyLogos.draw(on, Companies.logo_of(company), at, box, Companies.color_of(company))


## Pin height for a row of `n`, px.
func _pin_h(n: int) -> float:
	return minf(size.y * 0.135, _pin_gap(n) * 1.9)


func _pin_gap(n: int) -> float:
	return minf(size.x * 0.2, size.x * 0.84 / maxi(n, 1))


## Where the base of pin `i` of `n` stands; the middle ones stand nearer.
func _pin_spot(i: int, n: int) -> Vector2:
	var off := i - (n - 1) / 2.0
	return Vector2(size.x / 2.0 + off * _pin_gap(n), _horizon() + (16.0 - absf(off) * 5.0) * s)


func _name_tag(seat: int, spot: Vector2, n: int) -> void:
	var font := UiTheme.ui_font()
	var px := _px(UiTheme.TYPE_LABEL if n < 5 else UiTheme.TYPE_CAPTION)
	var fit := _fit_text(font, _name(seat), px, _pin_gap(n) - 12.0 * s, px)
	var text: String = fit[0]
	var w: float = fit[2]
	var pill := Rect2(spot.x - w / 2.0 - 5.0 * s, spot.y + 5.0 * s, w + 10.0 * s, px * 1.35)
	_stage.draw_style_box(_box(UiTheme.PLATE_ON if seat == _my_seat else UiTheme.CREAM, pill.size.y / 2.0 / s, 1.2), pill)
	_stage.draw_string(font, Vector2(spot.x - w / 2.0, pill.get_center().y + px * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)


# ---------------------------------------------------------------------------
# The ball
# ---------------------------------------------------------------------------

func _draw_ball(shot: Dictionary, t: float) -> void:
	var hit: float = shot["hit"]
	var kind := String(shot["kind"])
	var r := size.x * 0.17
	var start := hit - ROLL_SECONDS
	var x := 0.0
	var z := 0.0
	var turn := PI
	var squash := Vector2.ONE
	var lift := 0.0
	if t < start:
		# Hops up from below, looks at you, and leans back before the throw.
		var up := _back_out(clampf((t - 0.08) / 0.3, 0.0, 1.0))
		lift = -(1.0 - up) * size.y * 0.35
		var wind := 0.0 if still else clampf((t - (start - 0.28)) / 0.28, 0.0, 1.0)
		z = -0.12 * sin(wind * PI / 2.0)
		squash = Vector2(1.0 + 0.1 * wind, 1.0 - 0.1 * wind)
		turn = PI + (0.0 if wind <= 0.0 else -0.35 * wind)
	else:
		var k := (t - start) / ROLL_SECONDS
		z = lerpf(-0.12, 1.0, k * (0.6 + 0.4 * k)) if k < 1.0 else 1.0
		turn = PI - 0.35 + (t - start) * 21.0
		if kind == "gutter" or kind == "broke":
			x = -1.12 * smoothstep(0.25, 0.7, k)
			lift = -r * 0.5 * smoothstep(0.55, 0.75, k)
		if k >= 1.0:
			# Through the pins and into the dark.
			var out := (t - hit) / 0.22
			if out >= 1.0:
				return
			_stage.draw_set_transform_matrix(_base)
			_ball(_lane(x, 1.0) - Vector2(0, r * _depth(1.0) * 0.9 + lift * 0.5), r * _depth(1.0) * (1.0 - 0.5 * out), turn, shot["company"], Vector2.ONE, 1.0 - out)
			return
	var d := _depth(z)
	var at := _lane(x, z) - Vector2(0, r * d + lift * d)
	if lift > -r:
		_ellipse(_lane(x, z), Vector2(r * d * 1.0, r * d * 0.22), Color(0, 0, 0, 0.3))
	_ball(at, r * d, turn, shot["company"], squash, 1.0)


## A bowling ball in the company's colour. The finger holes are its face; the
## company's logo is on the other side, and they take turns as it rolls.
func _ball(at: Vector2, r: float, turn: float, company: int, squash: Vector2, alpha: float) -> void:
	var col := Companies.color_of(company)
	_stage.draw_set_transform_matrix(_base * Transform2D(0.0, squash, 0.0, at + Vector2(0, r * (1.0 - squash.y))))
	_stage.draw_circle(Vector2.ZERO, r, Color(UiTheme.OUTLINE, alpha), true, -1.0, true)
	var face := r - maxf(2.0, 2.4 * s * r / (size.x * 0.17))
	_stage.draw_circle(Vector2.ZERO, face, Color(col.darkened(0.28), alpha), true, -1.0, true)
	_stage.draw_circle(Vector2(-r * 0.07, -r * 0.09), face * 0.88, Color(col, alpha), true, -1.0, true)
	for side in 2:
		var a := turn + PI * side
		var front := -cos(a)
		if front <= 0.12:
			continue
		var centre := Vector2(0, sin(a) * r * 0.62)
		var flat := Vector2(1.0, front)
		_stage.draw_set_transform_matrix(_base * Transform2D(0.0, squash * flat, 0.0, at + Vector2(0, r * (1.0 - squash.y)) + centre))
		if side == 0:
			_ball_face(r, alpha)
		else:
			_stage.draw_circle(Vector2.ZERO, r * 0.5, Color(Companies.CARD_FACE, alpha), true, -1.0, true)
			_logo(_stage, company, Vector2.ZERO, r * 0.74)
	_stage.draw_set_transform_matrix(_base * Transform2D(-0.6, Vector2(1.0, 0.55), 0.0, at + Vector2(-r * 0.42, -r * 0.55)))
	_stage.draw_circle(Vector2.ZERO, r * 0.2, Color(1, 1, 1, 0.75 * alpha), true, -1.0, true)
	_stage.draw_set_transform_matrix(_base)


func _ball_face(r: float, alpha: float) -> void:
	var ink := Color(UiTheme.OUTLINE, alpha)
	for x in [-1.0, 1.0]:
		var eye := Vector2(x * r * 0.27, -r * 0.12)
		_stage.draw_circle(eye, r * 0.23, ink, true, -1.0, true)
		_stage.draw_circle(eye, r * 0.19, Color(1, 1, 1, alpha), true, -1.0, true)
		_stage.draw_circle(eye + Vector2(-x * r * 0.04, r * 0.03), r * 0.1, ink, true, -1.0, true)
		# Determined brows.
		_stage.draw_line(eye + Vector2(x * r * 0.24, -r * 0.34), eye + Vector2(-x * r * 0.17, -r * 0.18), ink, r * 0.09, true)
	_stage.draw_arc(Vector2(0, r * 0.14), r * 0.26, 0.15 * PI, 0.85 * PI, 16, ink, r * 0.08, true)


# ---------------------------------------------------------------------------
# After the hit
# ---------------------------------------------------------------------------

func _draw_burst(since: float) -> void:
	var c := Vector2(size.x / 2.0, _horizon() - _pin_h(1) * 0.4)
	var k := clampf(since / 0.3, 0.0, 1.0)
	if k >= 1.0:
		return
	var r := size.x * lerpf(0.2, 0.62, 1.0 - pow(1.0 - k, 3.0))
	for ring in 2:
		var pts := PackedVector2Array()
		var rr := r * (1.0 if ring == 0 else 0.66)
		for i in 28:
			var a := TAU * i / 28.0 + ring * 0.1
			pts.append(c + Vector2.from_angle(a) * rr * (1.0 if i % 2 == 0 else 0.66))
		_stage.draw_colored_polygon(pts, Color(UiTheme.GOLD if ring == 0 else UiTheme.GOLD_PALE, 1.0 - k * k))


## A knocked pin tumbles up and off the stage.
func _draw_flying(spot: Vector2, ph: float, seat: int, i: int, n: int, since: float) -> void:
	var off := i - (n - 1) / 2.0
	var side := signf(off) if absf(off) > 0.1 else (1.0 if i % 2 == 0 else -1.0)
	var v := Vector2(off * 0.32 + side * 0.22, -0.95 - 0.12 * (i % 3)) * Vector2(size.x, size.y)
	var p := spot + v * since + Vector2(0, 1.35 * size.y * since * since)
	if p.y - ph > size.y or still:
		return
	_pin(p, ph * (1.0 + since * 0.5), side * since * 13.0, seat, Mood.DIZZY, since * 3.0)


## One pin flies at the camera, sticks to the glass and slides off.
func _draw_splat(spot: Vector2, ph: float, seat: int, since: float) -> void:
	if still:
		return
	var side := -1.0 if spot.x < size.x / 2.0 else 1.0
	var glass := Vector2(size.x * (0.5 + side * 0.31), size.y * 0.72)
	var big := size.y * 0.33
	var k := clampf(since / 0.34, 0.0, 1.0)
	var slide := maxf(0.0, since - 0.54)
	var p := spot.lerp(glass, k) - Vector2(0, sin(k * PI) * size.y * 0.12)
	p.y += slide * slide * size.y * 2.2
	if p.y - big > size.y:
		return
	var h := lerpf(ph, big, k * k)
	var flat := 0.0
	if k >= 1.0:
		var land := since - 0.34
		flat = 0.22 * exp(-land * 9.0) * cos(land * 30.0) + 0.06
		var hub := glass - Vector2(0, big * 0.5)
		for i in 9:
			var a := TAU * i / 9.0 + 0.3
			var reach := big * (0.5 + 0.16 * (i % 3))
			var bend := hub + Vector2.from_angle(a + 0.12) * reach * 0.6
			var crack := Color(1, 1, 1, 0.75 * clampf(1.0 - slide / 0.25, 0.0, 1.0))
			_stage.draw_polyline(PackedVector2Array([hub, bend, hub + Vector2.from_angle(a) * reach]), crack, 1.6 * s, true)
	_pin(p, h, side * (1.0 - k) * 9.0 + side * 0.22, seat, Mood.DIZZY, 0.4, Vector2(1.0 + flat, 1.0 - flat))


func _draw_collector(who: int, since: float) -> void:
	var up := _back_out(clampf((since - 0.12) / 0.3, 0.0, 1.0))
	var bh := size.y * 0.25
	var foot := Vector2(size.x / 2.0, _plate_top() + bh * (1.1 - up * 1.02))
	foot.y -= absf(sin(since * 8.0)) * 7.0 * s * up
	_pin(foot, bh, sin(since * 8.0) * 0.06, who, Mood.HAPPY, since * 2.0)


## Every coin owed flies from its pin to the collector's plate, turning gold
## on the way; the plate counts them as they land.
func _draw_coins(shot: Dictionary, since: float) -> void:
	var who: int = shot["winner"]
	var pins: Array = shot["pins"]
	var total: int = shot["total"]
	var from: Array[int] = []
	var most := 0
	for p in pins:
		most = maxi(most, int(p["coins"]))
	for round_i in most:
		for i in pins.size():
			if round_i < int(pins[i]["coins"]):
				from.append(i)
	var landed := 0
	var last_land := 0.0
	var flying: Array[Vector2] = []
	for k in from.size():
		# All in the air within half a second, however many there are.
		var begin := 0.03 + 0.5 * k / maxf(total, 6.0)
		var f := (since - begin) / COIN_FLIGHT
		if f >= 1.0:
			landed += 1
			last_land = begin + COIN_FLIGHT
		elif f > 0.0:
			flying.append(Vector2(k, f))
	var pop := clampf(1.0 - (since - last_land) / 0.15, 0.0, 1.0) if landed > 0 and not still else 0.0
	var at := _draw_plate("You collect" if who == _my_seat else "%s collects" % _name(who, 12), clampf((since - 0.08) / 0.2, 0.0, 1.0), landed, pop)
	if still:
		return
	for coin in flying:
		var k := int(coin.x)
		var f := coin.y
		var a := _pin_spot(from[k], pins.size()) - Vector2(0, _pin_h(pins.size()) * 0.5)
		var out := (float((k + 1) * 37 % 100) / 100.0 - 0.5) * size.x * 0.75
		var mid := Vector2(size.x / 2.0 + out, minf(a.y, at.y) - size.y * 0.24)
		var u := 1.0 - f
		var p := a * u * u + mid * 2.0 * u * f + at * f * f
		var spin := cos(f * PI * 5.0)
		_stage.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(maxf(absf(spin), 0.12), 1.0), 0.0, p))
		CapitalChip.coin(_stage, Vector2.ZERO, 11.0 * s * (1.0 + 0.5 * sin(f * PI)), f > 0.4)
	_stage.draw_set_transform_matrix(_base)


func _plate_top() -> float:
	return size.y - inset_bottom - 74.0 * s


## The line at the foot of the stage, with a gold count when `count` is set.
## Returns the count's coin.
func _draw_plate(text: String, show: float, count := -1, pop := 0.0) -> Vector2:
	var h := 48.0 * s
	var y := _plate_top() + (1.0 - _back_out(show)) * 90.0 * s
	var font := UiTheme.ui_font()
	var px := _px(UiTheme.TYPE_HEADING)
	var ch := 22.0 * s
	var cw := CapitalChip.width(count, "", ch) + 12.0 * s if count >= 0 else 0.0
	var room := size.x - 60.0 * s - cw
	var fit := _fit_text(font, text, px, room)
	text = fit[0]
	px = fit[1]
	var tw: float = fit[2]
	var w := tw + cw + 36.0 * s
	var box := Rect2((size.x - w) / 2.0, y, w, h)
	var plate := _box(UiTheme.CREAM, 16.0, 2.0, 4.0)
	_stage.draw_style_box(plate, box)
	var mid := y + h / 2.0 - 1.0 * s
	# WHY left to right: a Hebrew name in front would turn the sentence round.
	_stage.draw_string(font, Vector2(box.position.x + 18.0 * s, mid + px * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE, TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_LTR)
	if count < 0:
		return Vector2.ZERO
	var at := Vector2(box.position.x + 30.0 * s + tw, mid)
	CapitalChip.draw(_stage, at, count, "", ch, true, pop, UiTheme.CREAM)
	_stage.draw_set_transform_matrix(_base)
	return at + Vector2(ch * CapitalChip.COIN_R, 0)


# ---------------------------------------------------------------------------
# The finale
# ---------------------------------------------------------------------------

func _draw_finale(shot: Dictionary, t: float) -> void:
	var winners: Array = shot["winners"]
	var c := Vector2(size.x / 2.0, size.y * 0.56)
	_stage.draw_rect(Rect2(Vector2.ZERO, size).grow(20), Color(UiTheme.NIGHT, 0.45 * clampf(t / 0.2, 0.0, 1.0)))
	LobbyBackdrop.draw_rays(_stage, c, size.length() * 0.7, 0.0 if still else t * 0.35, 14, 0.5)
	_draw_mirror_ball(t)
	# The others clap from the sides.
	var rest: Array[int] = []
	for i in _seats.size():
		if not winners.has(i):
			rest.append(i)
	var small := size.y * 0.15
	for i in rest.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var row := i / 2
		var p := Vector2(size.x * (0.5 + side * (0.4 - 0.05 * (row % 2))), size.y * (0.6 + 0.115 * row))
		p.y -= absf(sin(t * 6.0 + i)) * 8.0 * s
		_pin(p, small, 0.0, rest[i], Mood.HAPPY, t + i * 0.7)
	# Coins rain behind the winner, so none crosses the face.
	if not still:
		for i in 16:
			var life := fposmod(t * (0.55 + 0.03 * (i % 5)) + i * 0.137, 1.0)
			if t < life * 0.8:
				continue
			var p := Vector2(size.x * float(i * 53 % 100) / 100.0, lerpf(-0.05, 1.05, life) * size.y)
			_stage.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(maxf(0.15, absf(cos(t * 7.0 + i))), 1.0), 0.0, p))
			CapitalChip.coin(_stage, Vector2.ZERO, (6.0 + i % 3) * s, true)
		_stage.draw_set_transform_matrix(_base)
	# The heap of gold, back to front.
	var rise := _back_out(clampf(t / 0.35, 0.0, 1.0))
	var base := _plate_top() + 16.0 * s + (1.0 - rise) * size.y * 0.4
	var wide := size.x * 0.32
	var n := winners.size()
	var big := size.y * (0.31 if n == 1 else (0.25 if n == 2 else 0.2))
	for i in n:
		var x := (i - (n - 1) / 2.0) * minf(big * 0.62, size.x * 0.8 / n)
		var hop := absf(sin(t * 6.5 + i)) * 12.0 * s
		var foot := Vector2(size.x / 2.0 + x, base - 58.0 * s - hop)
		_pin(foot, big, sin(t * 6.5 + i) * 0.05, winners[i], Mood.HAPPY, t * 1.6 + i)
		var land := clampf((t - 0.45) / 0.25, 0.0, 1.0)
		if land > 0.0:
			_crown(foot - Vector2(0, big * 0.955 + (1.0 - land * land) * size.y * 0.07), big * 0.28)
	for row in 4:
		var many := 6 + row * 2
		for i in many:
			var x := (float(i) / (many - 1) - 0.5) * 2.0 * wide * (0.55 + 0.15 * row)
			var y := base - 62.0 * s + row * 17.0 * s + x * x / (wide * wide) * 20.0 * s
			CapitalChip.coin(_stage, Vector2(size.x / 2.0 + x, y), 12.5 * s, true)
	var line := "%d capital each" % int(shot["score"]) if n > 1 else "%d capital" % int(shot["score"])
	_draw_plate(line, clampf((t - 0.4) / 0.25, 0.0, 1.0))


func _draw_mirror_ball(t: float) -> void:
	var r := 30.0 * s
	var y := _card_bottom() + 6.0 * s - (1.0 - _back_out(clampf(t / 0.4, 0.0, 1.0))) * 120.0 * s
	var c := Vector2(size.x / 2.0, y + r)
	_stage.draw_line(Vector2(c.x, 0), c, UiTheme.OUTLINE, 3.0 * s)
	_stage.draw_circle(c, r + 2.0 * s, UiTheme.OUTLINE, true, -1.0, true)
	_stage.draw_circle(c, r, UiTheme.LILAC, true, -1.0, true)
	for j in range(-3, 4):
		var yy := j * r * 0.27
		var half := sqrt(maxf(0.0, r * r - yy * yy)) * 0.94
		for i in 7:
			var a := (float(i) + fposmod(t * 1.6, 1.0)) / 7.0 * PI
			var x := -cos(a) * half
			var w := maxf(1.0, sin(a) * r * 0.27)
			var col: Color = [Color.WHITE, NEON_PINK, NEON_BLUE, UiTheme.GOLD_PALE, UiTheme.LILAC][absi(i * 3 + j + int(t * 1.6) * 2) % 5]
			_stage.draw_rect(Rect2(c + Vector2(x - w / 2.0, yy - r * 0.1), Vector2(w, r * 0.2)), Color(col, 0.9))


func _crown(at: Vector2, w: float) -> void:
	var pts := PackedVector2Array()
	for p in [[-0.5, 0.0], [-0.58, -0.55], [-0.26, -0.28], [0.0, -0.72], [0.26, -0.28], [0.58, -0.55], [0.5, 0.0]]:
		pts.append(at + Vector2(p[0], p[1]) * w)
	_stage.draw_colored_polygon(pts, UiTheme.GOLD)
	pts.append(pts[0])
	_stage.draw_polyline(pts, UiTheme.OUTLINE, maxf(2.0, w * 0.06), true)
	for i in [1, 3, 5]:
		_stage.draw_circle(pts[i], w * 0.09, UiTheme.BADGE, true, -1.0, true)


# ---------------------------------------------------------------------------
# Pins
# ---------------------------------------------------------------------------

## The pin's outline, 1 high, base at the origin, y up is negative. Also
## builds the filled body and its shaded side.
static func _shape() -> PackedVector2Array:
	if _pin_shape.is_empty():
		var right := PackedVector2Array()
		var n := PROFILE.size()
		var at := func(j: int) -> Vector2:
			var q: Array = PROFILE[clampi(j, 0, n - 1)]
			return Vector2(q[1], -q[0])
		for i in n - 1:
			for k in 5:
				right.append(at.call(i).cubic_interpolate(at.call(i + 1), at.call(i - 1), at.call(i + 2), k / 5.0))
		right.append(Vector2(0, -1))
		var body := right.duplicate()
		var shadow := right.duplicate()
		for i in range(right.size() - 2, -1, -1):
			body.append(right[i] * Vector2(-1, 1))
			shadow.append(Vector2(right[i].x * 0.62, right[i].y))
		_pin_body = _mesh(body)
		_pin_shadow = _mesh(shadow)
		_pin_shape = body
		_pin_shape.append(body[0])
	return _pin_shape


## WHY meshes: up to seven pins a frame, and drawing a polygon cuts it into
## triangles anew each time.
static func _mesh(outline: PackedVector2Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = outline
	arrays[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(outline)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A player as a bowling pin: base at `foot`, `h` px high, turned by `rot`
## about its middle. The stripes and the belly badge carry the player's
## colour and initial from the table.
func _pin(foot: Vector2, h: float, rot: float, seat: int, mood: Mood, t: float, stretch := Vector2.ONE) -> void:
	var mid := foot - Vector2(0, h * 0.5)
	var m := _base * Transform2D(rot, stretch, 0.0, mid) * Transform2D(0.0, Vector2(0, h * 0.5))
	_k = h
	_stage.draw_set_transform_matrix(m)
	var ink := UiTheme.OUTLINE
	var line := 0.022
	var tint: Color = _colors.get(seat, SeatView.AVATARS[0])
	_draw_arms(mood, t, line)
	var shape := _shape()
	var grow := Transform2D(0.0, Vector2(h, h), 0.0, Vector2.ZERO)
	_stage.draw_mesh(_pin_body, null, grow, Companies.CARD_FACE)
	_stage.draw_mesh(_pin_shadow, null, grow, PIN_SHADE)
	for y in [0.575, 0.635]:
		_seg(Vector2(-0.115, -y), Vector2(0.115, -y), tint.darkened(0.12), 0.034)
	_line(shape, ink, line)
	var belly := Vector2(0, -0.29)
	_dot(belly, 0.135, UiTheme.GOLD if seat == _my_seat else ink)
	_dot(belly, 0.112, tint)
	_draw_face(mood, t, line)
	_stage.draw_set_transform_matrix(m * Transform2D(0.0, belly * h))
	var font := UiTheme.display_font()
	var px := maxi(8, int(h * 0.15))
	var initial := _name(seat).substr(0, 1).to_upper()
	_stage.draw_string(font, Vector2(-_text_w(font, initial, px) / 2.0, px * 0.36), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
	_stage.draw_set_transform_matrix(_base)


## Rubber-hose arms with white gloves.
func _draw_arms(mood: Mood, t: float, line: float) -> void:
	for x in [-1.0, 1.0]:
		var shoulder := Vector2(x * 0.15, -0.47)
		var elbow: Vector2
		var hand: Vector2
		match mood:
			Mood.HAPPY:
				var wave := sin(t * 11.0 + x) * 0.05
				elbow = Vector2(x * 0.36, -0.52)
				hand = Vector2(x * (0.33 + wave), -0.82 + absf(wave))
			Mood.SCARED:
				elbow = Vector2(x * 0.34, -0.5)
				hand = Vector2(x * 0.19, -0.7)
			Mood.DIZZY:
				elbow = Vector2(x * 0.34, -0.6)
				hand = Vector2(x * 0.46, -0.78 if x > 0 else -0.42)
			Mood.SHRUG:
				elbow = Vector2(x * 0.3, -0.36)
				hand = Vector2(x * 0.42, -0.54)
			_:
				elbow = Vector2(x * 0.32, -0.4)
				hand = Vector2(x * 0.25, -0.26)
		var arm := PackedVector2Array()
		for i in 9:
			var k := i / 8.0
			arm.append(shoulder.lerp(elbow, k).lerp(elbow.lerp(hand, k), k))
		_line(arm, UiTheme.OUTLINE, line * 1.7)
		_dot(hand, 0.062, UiTheme.OUTLINE)
		_dot(hand, 0.043, GLOVE)


func _draw_face(mood: Mood, t: float, line: float) -> void:
	var ink := UiTheme.OUTLINE
	for x in [-1.0, 1.0]:
		var eye := Vector2(x * 0.07, -0.83)
		match mood:
			Mood.HAPPY:
				_bow(eye + Vector2(0, 0.015), 0.04, PI * 1.05, PI * 1.95, ink, line * 1.2)
			Mood.DIZZY:
				for d in [Vector2(1, 1), Vector2(1, -1)]:
					_seg(eye - d * 0.035, eye + d * 0.035, ink, line * 1.2)
			_:
				var r := 0.066 if mood == Mood.SCARED else 0.05
				_dot(eye, r + 0.014, ink)
				_dot(eye, r, Color.WHITE)
				_dot(eye + Vector2(0, 0.012), 0.02 if mood == Mood.SCARED else 0.026, ink)
	var mouth := Vector2(0, -0.735)
	match mood:
		Mood.HAPPY:
			var grin := PackedVector2Array()
			for i in 11:
				grin.append(mouth + Vector2.from_angle(PI * i / 10.0) * Vector2(0.065, 0.06) - Vector2(0, 0.02))
			_fill(grin, Color("#8E1F3B"))
			grin.append(grin[0])
			_line(grin, ink, line * 0.8)
		Mood.SCARED:
			_dot(mouth + Vector2(0, 0.005), 0.034 + 0.006 * sin(t * 30.0), ink)
		Mood.DIZZY:
			var wavy := PackedVector2Array()
			for i in 9:
				wavy.append(mouth + Vector2((i / 8.0 - 0.5) * 0.14, sin(i * 1.6) * 0.013))
			_line(wavy, ink, line)
		Mood.SHRUG:
			_seg(mouth + Vector2(-0.045, 0), mouth + Vector2(0.045, -0.012), ink, line)
		_:
			_bow(mouth - Vector2(0, 0.03), 0.045, PI * 0.15, PI * 0.85, ink, line)


## The pin's parts are given in parts of its height, `_k`, and drawn in px.
## WHY not a scaled transform: Godot feathers an edge by a px of the shape's
## own units, which scaled up turns the whole pin to a blur.
var _k := 1.0


func _scaled(pts: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(_k, _k), 0.0, Vector2.ZERO) * pts


func _fill(pts: PackedVector2Array, col: Color) -> void:
	_stage.draw_colored_polygon(_scaled(pts), col)


func _line(pts: PackedVector2Array, col: Color, wide: float) -> void:
	_stage.draw_polyline(_scaled(pts), col, wide * _k, true)


func _seg(a: Vector2, b: Vector2, col: Color, wide: float) -> void:
	_stage.draw_line(a * _k, b * _k, col, wide * _k, true)


func _dot(c: Vector2, r: float, col: Color) -> void:
	_stage.draw_circle(c * _k, r * _k, col, true, -1.0, true)


func _bow(c: Vector2, r: float, from: float, to: float, col: Color, wide: float) -> void:
	_stage.draw_arc(c * _k, r * _k, from, to, 12, col, wide * _k, true)


# ---------------------------------------------------------------------------
# Scorecard and shutter
# ---------------------------------------------------------------------------

## One box per company, like a bowling scorecard: its logo, then who
## collected and how much, or a dash.
func _draw_scorecard() -> void:
	var frames := _shots.filter(func(x: Dictionary) -> bool: return x.has("company"))
	if frames.is_empty():
		return
	var font := UiTheme.display_font()
	var title := "DIVIDEND DAY"
	var tpx := _px(17)
	_card.draw_string(font, Vector2(14.0 * s, _top() + maxf(48.0, 36.0 * s) / 2.0 + tpx * 0.36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx, UiTheme.GOLD)
	var gap := 4.0 * s
	var w := (size.x - 24.0 * s - gap * (frames.size() - 1)) / frames.size()
	var h := 50.0 * s
	var y := _card_bottom() - h
	for i in frames.size():
		var f: Dictionary = frames[i]
		var at := _shots.find(f)
		var now := at == _shot
		var done := at < _shot or (now and _paid_out(at))
		var company: int = f["company"]
		var box := Rect2(12.0 * s + i * (w + gap), y, w, h)
		if now:
			_card.draw_style_box(_box(UiTheme.GOLD, 11.0, 0.0), box.grow(3.0 * s))
		_card.draw_style_box(_box(UiTheme.CREAM, 9.0, 1.5), box)
		_logo(_card, company, Vector2(box.get_center().x, y + 15.0 * s), 20.0 * s)
		var mid := y + 37.0 * s
		var px := _px(UiTheme.TYPE_LABEL)
		if not done:
			continue
		if int(f["total"]) == 0:
			_card.draw_line(Vector2(box.get_center().x - 6.0 * s, mid), Vector2(box.get_center().x + 6.0 * s, mid), UiTheme.INK_SOFT, 2.5 * s)
			continue
		var who: int = f["winner"]
		var text := "+%d" % int(f["total"])
		var tw := _text_w(font, text, px)
		var r := 9.0 * s
		var x := box.get_center().x - (tw + r * 2.0 + 3.0 * s) / 2.0
		_card.draw_circle(Vector2(x + r, mid), r, UiTheme.OUTLINE, true, -1.0, true)
		_card.draw_circle(Vector2(x + r, mid), r - 1.3 * s, _colors.get(who, SeatView.AVATARS[0]), true, -1.0, true)
		var initial := _name(who).substr(0, 1).to_upper()
		var ipx := _px(UiTheme.TYPE_CAPTION)
		_card.draw_string(font, Vector2(x + r - _text_w(font, initial, ipx) / 2.0, mid + ipx * 0.36), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, ipx, UiTheme.OUTLINE)
		_card.draw_string(font, Vector2(x + r * 2.0 + 3.0 * s, mid + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)


## True once the coins of shot `i` are on the plate (or it is clear that
## none are coming).
func _paid_out(i: int) -> bool:
	var shot := _shots[i]
	return shot.has("company") and _pose_time() > float(shot["hit"]) + (0.95 if shot["kind"] == "strike" else 0.1)


## The pinsetter's bar drops over the lane between two shots and lifts again.
func _draw_shutter() -> void:
	# Not once the show is over: the last picture stays open.
	if still or _over or _shot < 0:
		return
	var k := 0.0
	if _shot > 0:
		var open := clampf(_t / OPEN_SECONDS, 0.0, 1.0)
		k = pow(1.0 - open, 3.0)
	if _shot < _shots.size() - 1:
		var left := float(_shots[_shot]["seconds"]) - _t
		var shut := clampf((SHUT_SECONDS - left) / (SHUT_SECONDS - HOLD_SECONDS), 0.0, 1.0)
		k = maxf(k, shut * shut)
	if k <= 0.0:
		return
	# It comes out from behind the scorecard.
	var top := _card_bottom() - 44.0 * s
	var foot := lerpf(_card_bottom() - 24.0 * s, size.y + 40.0 * s, k)
	_shutter.draw_rect(Rect2(-20, top, size.x + 40, foot - top), UiTheme.ROYAL)
	var tall := 34.0 * s
	var y := foot - tall
	while y > top:
		_shutter.draw_line(Vector2(-20, y), Vector2(size.x + 20, y), Color(UiTheme.NIGHT, 0.5), 3.0 * s)
		y -= tall
	_shutter.draw_rect(Rect2(-20, foot - 16.0 * s, size.x + 40, 16.0 * s), UiTheme.GOLD)
	_shutter.draw_line(Vector2(-20, foot), Vector2(size.x + 20, foot), UiTheme.OUTLINE, 4.0 * s)
	_shutter.draw_line(Vector2(-20, foot - 16.0 * s), Vector2(size.x + 20, foot - 16.0 * s), UiTheme.OUTLINE, 3.0 * s)


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

## `text` made to fit `room` px: smaller down to `least` px (the smallest size
## the game uses), then cut. Returns [text, px, width].
func _fit_text(font: Font, text: String, px: int, room: float, least := 0) -> Array:
	var key := [text, px, int(room), font]
	if not _fits.has(key):
		var floor_px := least if least > 0 else _px(UiTheme.TYPE_CAPTION)
		while px > floor_px and _text_w(font, text, px) > room:
			px -= 1
		var cut := SeatView._fit(font, text, px, room)
		_fits[key] = [cut, px, _text_w(font, cut, px)]
	return _fits[key]


## A plate with an ink edge, `lip` thicker at the foot; sizes in dp.
func _box(fill: Color, radius: float, edge: float, lip := 0.0) -> StyleBoxFlat:
	var key := [fill, radius, edge, lip]
	if not _boxes.has(key):
		var box := UiTheme.ink_box(fill, int(radius * s), maxf(1.5, edge * s) if edge > 0.0 else 0.0)
		box.border_width_bottom += int(lip * s)
		_boxes[key] = box
	return _boxes[key]


static func _text_w(font: Font, text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(c + Vector2.from_angle(TAU * i / 24.0) * r)
	_stage.draw_colored_polygon(pts, col)


## Out past 1 and back, like TRANS_BACK with EASE_OUT.
static func _back_out(k: float) -> float:
	var u := k - 1.0
	return 1.0 + 2.70158 * u * u * u + 1.70158 * u * u
