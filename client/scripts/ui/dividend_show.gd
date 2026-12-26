class_name DividendShow
extends Control
## Dividend day as a shareholder meeting. Each company is an item on the
## agenda: its holders sit at the boardroom table and hold up how many shares
## they have, the one with the majority sits at the head and bangs the gavel,
## and the others' coins slide up the table to them. The agenda on top keeps
## what every company paid.
##
##   passed   somebody pays: MOTION PASSED!, coins slide to the head
##   tied     no majority: the head of the table stays empty, ADJOURNED!
##   alone    a majority nobody else holds: the other chairs are empty
##   broke    the others who hold it have no capital left to pay
##   finale   the winner becomes the chair of the board
##
## Everything on the stage is drawn from the shot and its clock (`_shot`,
## `_t`), so a shot can be cut short or shown at any moment. A tap goes to the next
## shot, Skip ends the show. With reduced motion each shot is one or two
## still pictures.

signal finished

## Seconds from a shot's start to the gavel's bang. The first vote takes
## longer, so the idea lands once.
const HIT_FIRST := 1.6
const HIT_NEXT := 1.1
## Seconds a paid dividend stays after its last coin has landed.
const AFTER_COINS := 0.85
## Seconds the others run on after the bang, and once their word is known.
const AFTER_NOTHING := 1.7
const AFTER_AGAIN := 1.35
const INTRO_SECONDS := 1.2
const FINALE_SECONDS := 2.8
## The hands go up one after another from here.
const VOTE_AT := 0.32
const VOTE_STEP := 0.05
## The gavel goes up, then comes down.
const RAISE_SECONDS := 0.3
const SWING_SECONDS := 0.1
## The doors between two shots, shut and open.
const SHUT_SECONDS := 0.2
const OPEN_SECONDS := 0.24
## How long of SHUT_SECONDS they stay closed.
const HOLD_SECONDS := 0.04
## The bang and its word come first, then the coins.
const COIN_WAIT := 0.22
const COIN_FLIGHT := 0.55
## A tap this soon after a shot began is the tail of the last one.
const TAP_GUARD := 0.2
const CROWNED := 0.8
## A frame counts for at most this long (the app was in the background).
const MAX_STEP := 0.1

const WOOD_LIGHT := Color("#E9B777")
const WOOD_DARK := Color("#C4813F")
const WOOD_EDGE := Color("#8A5226")
const DUSK := Color("#FF9E7A")
const LEATHER := Color("#B9503F")
const SCREEN := Color("#241A5C")

## Half the suit's outline, seat to neck: [height, half width], both as
## parts of the player's height.
const SUIT := [[0.0, 0.25], [0.2, 0.25], [0.36, 0.235], [0.46, 0.19], [0.52, 0.1], [0.54, 0.0]]

enum Mood { CALM, WORRIED, GLUM, HAPPY, SHRUG }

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
## The company's screen, cut off at the agenda it comes down from.
var _wall: Control
var _stage: Control
## The layer the players are being drawn on: the stage, or the agenda.
var g: Control
var _word: Control
var _doors: Control
var _card: Control
## What the agenda last showed, so it is drawn only when that changes.
var _card_state := Vector2i(-2, 0)
## Texts cut and sized to their room, and plates, kept from frame to frame.
var _fits: Dictionary = {}
var _boxes: Dictionary = {}
var _skip: Button
static var _suit_shape := PackedVector2Array()
static var _suit_body: ArrayMesh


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
		# `side` holds everyone along the table: all holders but the majority.
		var shot := {"company": company, "hit": hit, "total": 0, "winner": -1, "side": []}
		var majority = div.get("majority")
		if majority == null:
			shot["kind"] = "tied"
			for i in _seats.size():
				if _shares(i, company) > 0:
					shot["side"].append({"seat": i, "coins": 0, "votes": _shares(i, company)})
		else:
			shot["winner"] = int(majority)
			for p in div.get("payments", []):
				var n := int(p.get("coins", 0))
				var from := int(p.get("from", 0))
				shot["side"].append({"seat": from, "coins": n, "votes": _shares(from, company)})
				shot["total"] += n
			if shot["total"] > 0:
				shot["kind"] = "passed"
			else:
				shot["kind"] = "alone" if shot["side"].is_empty() else "broke"
		shot["votes"] = _shares(shot["winner"], company)
		var most: int = shot["votes"]
		for p in shot["side"]:
			most = maxi(most, p["votes"])
		shot["most"] = most
		if shot["total"] > 0:
			shot["coins"] = _coin_order(shot["side"])
			shot["seconds"] = hit + _landing(shot["total"] - 1, shot["total"]) + AFTER_COINS
		else:
			var word: String = _word_lines(shot)[0]
			shot["seconds"] = hit + (AFTER_AGAIN if told.has(word) else AFTER_NOTHING)
			told[word] = true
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


## How many shares of `company` the player in `seat` ended with.
func _shares(seat: int, company: int) -> int:
	if seat < 0 or seat >= _seats.size():
		return 0
	return _seats[seat].get("portfolio", []).filter(func(c: Dictionary) -> bool: return int(c.get("company", -1)) == company).size()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	# WHY its own node: the room does not change, so it is drawn once.
	_room = Control.new()
	_wall = Control.new()
	_wall.clip_contents = true
	_stage = Control.new()
	_doors = Control.new()
	_card = Control.new()
	# In this order: the doors close over the word, never the agenda.
	for layer in [_room, _wall, _stage, _doors, _card]:
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
	_room.draw.connect(_draw_room)
	_wall.draw.connect(_draw_screen)
	_stage.draw.connect(_draw_stage)
	_doors.draw.connect(_draw_doors)
	_card.draw.connect(_draw_agenda)
	_skip = UiTheme.button("Skip", _px(UiTheme.TYPE_LABEL), _px(36), "ghost")
	_skip.custom_minimum_size = Vector2(_px(72), maxf(48.0, _px(36)))
	_skip.pressed.connect(end)
	add_child(_skip)
	resized.connect(_place_skip)
	_place_skip()
	set_process(false)


func _place_skip() -> void:
	_wall.offset_top = _card_bottom()
	_drawn = Vector2.ZERO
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
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# The winner is crowned before a tap can end the show.
		if _t > (CROWNED if _shots[_shot]["kind"] == "finale" else TAP_GUARD):
			_hurry()


## A tap closes the doors on this shot at once; one more does not wait for them.
func _hurry() -> void:
	var close := float(_shots[_shot]["seconds"]) - SHUT_SECONDS
	if still and _t < float(_shots[_shot]["hit"]):
		# On to the picture that says what happened.
		_t = float(_shots[_shot]["hit"])
		_pose()
	elif still or _t >= close or _shot == _shots.size() - 1:
		next_shot()
	else:
		_t = close
		_pose()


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
				if cue[1] == "gavel":
					Sfx.buzz(35)
		if _t >= float(shot["seconds"]):
			next_shot()
	_pose()


## Shot and moment last drawn, so that a still picture is drawn only once.
var _drawn := Vector2.ZERO


## Redraws the shot as it is at `_t`.
func _pose() -> void:
	_shake()
	_pose_word()
	var now := Vector2(_shot, _pose_time())
	if still and now == _drawn:
		return
	_drawn = now
	_wall.queue_redraw()
	_stage.queue_redraw()
	_doors.queue_redraw()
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
		"passed":
			return [[VOTE_AT, "deal", 0.0], [hit, "gavel", 0.0], [hit + _landing(0, shot["total"]), "gold", 0.0]]
		"alone", "broke":
			return [[VOTE_AT, "deal", 0.0], [hit, "gavel", 0.0]]
		"tied":
			return [[VOTE_AT, "deal", 0.0], [hit, "place", 0.0]]
	return [[0.15, "fanfare", 0.0]]


# ---------------------------------------------------------------------------
# Words
# ---------------------------------------------------------------------------

func _px(dp: float) -> int:
	return int(round(dp * s))


func _top() -> float:
	return maxf(_px(8), inset_top + _px(2))


## Foot of the agenda: the stage's own top.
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
		"passed":
			return ["MOTION PASSED!"]
		"tied":
			return ["ADJOURNED!"] if not shot["side"].is_empty() else ["NOBODY CAME!"]
		"alone":
			return ["NOBODY ELSE!"]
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
	logo.px = minf(_px(58), size.x * 0.8 / maxf(wide + 0.4, 1.0))
	if _shots[_shot]["kind"] == "intro":
		# Two lines between the agenda and the empty chair.
		logo.px = minf(logo.px, _screen_box().size.y / 2.5)
	elif _shots[_shot]["kind"] != "finale":
		logo.px = minf(logo.px, _screen_box().size.y * 0.36)
	_word.add_child(logo)
	if still:
		# No glint.
		logo.set_process.call_deferred(false)
	add_child(_word)
	move_child(_word, _doors.get_index())
	logo.size = logo.get_combined_minimum_size()
	_word.size = logo.size
	_word.pivot_offset = logo.size / 2.0


func _pose_word() -> void:
	var shot := _shots[_shot]
	var t := _pose_time()
	var screen := _screen_box()
	# Stamped on the screen, under the company's name.
	var at := Vector2(size.x / 2.0, lerpf(screen.position.y, screen.end.y, 0.7))
	var begin: float = shot["hit"] + 0.04
	match String(shot["kind"]):
		"intro":
			at.y = screen.get_center().y
			begin = 0.12
		"finale":
			at.y = lerpf(_card_bottom(), size.y * 0.5, 0.4)
			begin = 0.3
	var k := clampf((t - begin) / 0.24, 0.0, 1.0)
	_word.visible = k > 0.0
	_word.position = at - _word.size / 2.0 + _base.origin
	_word.rotation = deg_to_rad(LogoTitle.TILT_DEG)
	_word.scale = Vector2.ONE * lerpf(1.7, 1.0, _back_out(k))
	_word.modulate.a = minf(1.0, k * 2.5)


# ---------------------------------------------------------------------------
# The room
# ---------------------------------------------------------------------------

## The clock the pictures are drawn for. With reduced motion a shot is the
## moment before the bang, then the moment after everything has landed.
func _pose_time() -> float:
	if not still:
		return _t
	var hit: float = _shots[_shot]["hit"]
	if hit <= 0.0:
		return 0.9
	return hit - SWING_SECONDS - 0.02 if _t < hit else hit + 1.4


## The far edge of the table, where the majority sits.
func _far() -> float:
	return size.y * 0.52


func _near() -> float:
	return size.y * 0.93


## Half the table's width at screen height `y`.
func _half(y: float) -> float:
	return size.x * lerpf(0.2, 0.25, (y - _far()) / (_near() - _far()))


## The screen on the wall, between the agenda and the head of the table.
func _screen_box() -> Rect2:
	var top := _card_bottom() + 14.0 * s
	var foot := _head_foot().y - _head_h() * 1.08
	return Rect2(size.x * 0.06, top, size.x * 0.88, foot - top)


func _draw_room() -> void:
	var c := _room
	var w := size.x
	var h := size.y
	# Painted past the screen's edges, which the shake would otherwise uncover.
	var m := 20.0 * s
	var floor_y := _far() - 14.0 * s
	# The city at dusk, through a wall of glass.
	c.draw_polygon(PackedVector2Array([Vector2(-m, -m), Vector2(w + m, -m), Vector2(w + m, floor_y), Vector2(-m, floor_y)]), PackedColorArray([UiTheme.VIOLET, UiTheme.VIOLET, DUSK, DUSK]))
	c.draw_polygon(PackedVector2Array([Vector2(-m, -m), Vector2(w + m, -m), Vector2(w + m, floor_y * 0.6), Vector2(-m, floor_y * 0.6)]), PackedColorArray([UiTheme.NIGHT, UiTheme.NIGHT, Color(UiTheme.NIGHT, 0.0), Color(UiTheme.NIGHT, 0.0)]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for row in 2:
		var x := -m
		var col: Color = [UiTheme.VIOLET.lerp(DUSK, 0.35), UiTheme.ROYAL][row]
		while x < w + m:
			var bw := rng.randf_range(30.0, 58.0) * s
			var bh := (floor_y - _card_bottom()) * rng.randf_range(0.45, 0.95) * (1.0 if row == 0 else 0.62)
			c.draw_rect(Rect2(x, floor_y - bh, bw - 2.0 * s, bh), col)
			if row == 1:
				var y := floor_y - bh + 8.0 * s
				while y < floor_y - 8.0 * s:
					for i in int((bw - 10.0 * s) / (9.0 * s)):
						if rng.randf() < 0.45:
							c.draw_rect(Rect2(x + (6.0 + i * 9.0) * s, y, 4.5 * s, 5.5 * s), Color(UiTheme.GOLD_PALE, 0.8))
					y += 11.0 * s
			x += bw
	for i in 5:
		var x := w * i / 4.0
		c.draw_rect(Rect2(x - 3.0 * s, -m, 6.0 * s, floor_y + m), UiTheme.OUTLINE)
	# The carpet.
	c.draw_polygon(PackedVector2Array([Vector2(-m, floor_y), Vector2(w + m, floor_y), Vector2(w + m, h + m), Vector2(-m, h + m)]), PackedColorArray([UiTheme.ROYAL_GLOW, UiTheme.ROYAL_GLOW, UiTheme.ROYAL, UiTheme.ROYAL]))
	c.draw_rect(Rect2(-m, floor_y - 9.0 * s, w + m * 2.0, 9.0 * s), UiTheme.OUTLINE)


func _draw_stage() -> void:
	if _shot < 0:
		return
	var shot := _shots[_shot]
	var t := _pose_time()
	g = _stage
	g.draw_set_transform_matrix(_base)
	match String(shot["kind"]):
		"intro":
			_draw_intro(t)
		"finale":
			_draw_finale(shot, t)
		_:
			_draw_item(shot, t)


## Whether somebody has the majority, and so the gavel.
func _bangs(shot: Dictionary) -> bool:
	return int(shot.get("winner", -1)) >= 0


## The bang shakes the room for a moment.
func _shake() -> void:
	var shot := _shots[_shot]
	var since := _pose_time() - float(shot["hit"])
	var by := Vector2.ZERO
	if _bangs(shot) and since > 0.0 and not still:
		var fade := maxf(0.0, 1.0 - since / 0.3)
		by = Vector2(sin(since * 95.0) * 0.4, cos(since * 78.0)) * 7.0 * s * fade * fade
	_room.position = by
	_base = Transform2D(0.0, by)


## What everything on the stage is drawn relative to (the shake).
var _base := Transform2D.IDENTITY


## Everybody takes a seat; the head of the table is still free.
func _draw_intro(t: float) -> void:
	_draw_chair(_head_foot(), _head_h(), true)
	_draw_table()
	var n := _seats.size()
	for i in n:
		var spot := _side_spot(i, n)
		var rise := (1.0 - _back_out(clampf((t - i * 0.05) / 0.3, 0.0, 1.0))) * 60.0 * s
		var hop := absf(sin(t * 7.0 + i * 0.9)) * 6.0 * s
		_draw_papers(i, spot, _side_h(n), 0.0)
		_person(spot + Vector2(0, rise - hop), _side_h(n), i, Mood.HAPPY, t + i)
	_draw_plate("Tap to go faster", clampf((t - 0.2) / 0.2, 0.0, 1.0))
	# On top of the next row's heads.
	for i in n:
		_name_tag(i, _side_spot(i, n), size.x * 0.26)


## One company's item on the agenda.
func _draw_item(shot: Dictionary, t: float) -> void:
	var kind := String(shot["kind"])
	var hit: float = shot["hit"]
	var since := t - hit
	var side: Array = shot["side"]
	var n := side.size()
	var who: int = shot["winner"]
	if since >= 0.0 and who >= 0 and not still:
		_draw_burst(since)
	var foot := _head_foot()
	var head_h := _head_h()
	if who >= 0:
		var mood := Mood.CALM
		if since >= 0.0:
			mood = Mood.HAPPY if kind == "passed" else Mood.SHRUG
		var bob := absf(sin(since * 8.0)) * 4.0 * s if kind == "passed" and since > 0.3 and not still else 0.0
		_person(foot - Vector2(0, bob), head_h, who, mood, t, {"votes": shot["votes"], "company": shot["company"], "up": _vote_up(t, n), "lit": since >= 0.0,
			"side": -1.0, "grip": (_grip() - foot + Vector2(0, bob)) / head_h, "tall": true})
	else:
		_draw_chair(foot, head_h, true)
	_draw_table()
	if who >= 0:
		# Their coins take the name's place, and the line below names them.
		if kind == "passed" and since >= 0.0:
			_draw_pile(shot, since)
		else:
			_name_tag(who, Vector2(foot.x, _block_foot() + 9.0 * s), _half(foot.y) * 1.9)
		_draw_gavel(t, hit)
	for i in n:
		var p: Dictionary = side[i]
		var spot := _side_spot(i, n)
		var mood := Mood.CALM
		if since >= 0.0:
			mood = Mood.GLUM if kind == "passed" and p["coins"] > 0 else Mood.SHRUG
		elif who >= 0 and t > VOTE_AT + 0.3:
			mood = Mood.WORRIED
		# The bang makes them jump.
		var jump := 0.0
		if who >= 0 and since > 0.0 and since < 0.26 and not still:
			jump = sin(since / 0.26 * PI) * 15.0 * s
		_draw_papers(i, spot, _side_h(n), jump)
		_person(spot - Vector2(0, jump), _side_h(n), p["seat"], mood, t + i, {"votes": p["votes"], "company": shot["company"], "up": _vote_up(t, i),
			"side": _inward(i)})
	# On top of the next row's heads.
	for i in n:
		_name_tag(side[i]["seat"], _side_spot(i, n), size.x * 0.26)
	_draw_line(shot, t)


## The line at the foot of an item, with the coins on their way.
func _draw_line(shot: Dictionary, t: float) -> void:
	var since := t - float(shot["hit"])
	var n: int = shot["side"].size()
	var most: int = shot["most"]
	var who: int = shot["winner"]
	var show := clampf((t - VOTE_AT) / 0.2, 0.0, 1.0)
	if since < 0.0:
		_draw_plate("Who holds the most shares?", show)
		return
	match String(shot["kind"]):
		"passed":
			_draw_coins(shot, since)
		"tied":
			if n == 0:
				_draw_plate("Nobody holds it, no dividend", show)
			elif most > 0:
				_draw_plate("Tied at %d share%s, no dividend" % [most, "" if most == 1 else "s"], show)
			else:
				_draw_plate("No majority, no dividend", show)
		"broke":
			_draw_plate("They have no capital left to pay", show)
		"alone":
			_draw_plate("Only you hold it, so nobody pays" if who == _my_seat else "Only %s holds it, so nobody pays" % _name(who, 10), show)


## A coffee and the minutes, on the table by side seat `i`. They jump too.
func _draw_papers(i: int, spot: Vector2, h: float, jump: float) -> void:
	var way := _inward(i)
	var y := spot.y - h * 0.08 - jump * 0.6
	var x := size.x / 2.0 - way * (_half(spot.y) - h * 0.17)
	var w := h * 0.12
	var lean := way * h * 0.02
	var sheet := PackedVector2Array([Vector2(x - w + lean, y - h * 0.1), Vector2(x + w + lean, y - h * 0.1), Vector2(x + w - lean, y + h * 0.1), Vector2(x - w - lean, y + h * 0.1)])
	_stage.draw_colored_polygon(sheet, Color.WHITE)
	sheet.append(sheet[0])
	_stage.draw_polyline(sheet, UiTheme.OUTLINE, 1.6 * s, true)
	for line in 3:
		var ly := y + h * (-0.055 + 0.05 * line)
		_stage.draw_line(Vector2(x - w * 0.65, ly), Vector2(x + w * (0.65 if line < 2 else 0.1), ly), UiTheme.LILAC, 1.6 * s)
	var cup := Vector2(x + way * h * 0.03, y - h * 0.22 - jump * 0.5)
	_ellipse(cup + Vector2(0, h * 0.035), Vector2(h * 0.068, h * 0.05), UiTheme.OUTLINE)
	_ellipse(cup, Vector2(h * 0.068, h * 0.046), UiTheme.OUTLINE)
	_ellipse(cup + Vector2(0, h * 0.025), Vector2(h * 0.055, h * 0.042), UiTheme.CREAM)
	_ellipse(cup, Vector2(h * 0.055, h * 0.034), UiTheme.CREAM)
	_ellipse(cup, Vector2(h * 0.042, h * 0.024), WOOD_EDGE)


## How far player `i` has raised their vote, 0 to 1 and a little past.
func _vote_up(t: float, i: int) -> float:
	if t < VOTE_AT + i * VOTE_STEP:
		return 0.0
	return _back_out(clampf((t - VOTE_AT - i * VOTE_STEP) / 0.24, 0.0, 1.0))


## The company on the screen that comes down for its item.
func _draw_screen() -> void:
	if _shot < 0 or not _shots[_shot].has("company"):
		return
	var company: int = _shots[_shot]["company"]
	var t := _pose_time()
	var box := _screen_box()
	var up := pow(1.0 - clampf((t - 0.05) / 0.28, 0.0, 1.0), 3.0)
	box.position.y = lerpf(box.position.y - _card_bottom(), -box.size.y - 6.0 * s, up)
	# Moved by the shake like everything else.
	_wall.draw_set_transform(_base.origin)
	for x in [box.position.x + 40.0 * s, box.end.x - 40.0 * s]:
		_wall.draw_line(Vector2(x, -10.0 * s), Vector2(x, box.position.y + 4.0 * s), UiTheme.OUTLINE, 3.0 * s)
	_wall.draw_style_box(_box(SCREEN, 12.0, 3.0, 3.0), box)
	var band := Rect2(box.position + Vector2(3.0, 3.0) * s, Vector2(box.size.x - 6.0 * s, box.size.y * 0.42))
	_wall.draw_style_box(_box(Companies.color_of(company), 9.0, 0.0), band)
	# A chart of the year, quieter once the word is stamped on it.
	var ink := 0.55 if t < float(_shots[_shot]["hit"]) else 0.15
	var chart := PackedVector2Array()
	for i in 7:
		chart.append(Vector2(lerpf(box.position.x + 18.0 * s, box.end.x - 18.0 * s, i / 6.0), lerpf(box.end.y - 14.0 * s, band.end.y + 12.0 * s, [0.05, 0.3, 0.2, 0.55, 0.4, 0.75, 1.0][i])))
	_wall.draw_polyline(chart, Color(Companies.color_of(company).lightened(0.25), ink), 4.0 * s, true)
	var font := UiTheme.display_font()
	var logo := minf(40.0 * s, band.size.y * 0.8)
	var fit := _fit_text(font, Companies.name_of(company), _px(24), band.size.x - logo - 40.0 * s)
	var px: int = fit[1]
	var left := band.get_center().x - (logo + 10.0 * s + float(fit[2])) / 2.0
	var mid := band.get_center().y
	_wall.draw_circle(Vector2(left + logo / 2.0, mid), logo * 0.54, Companies.CARD_FACE, true, -1.0, true)
	_logo(_wall, company, Vector2(left + logo / 2.0, mid), logo * 0.78)
	_wall.draw_string(font, Vector2(left + logo + 10.0 * s, mid + px * 0.36), fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Companies.band_text_color(company))


func _logo(on: CanvasItem, company: int, at: Vector2, box: float) -> void:
	var pic := Companies.picture_of(company)
	if pic != null:
		CompanyLogos.draw_picture(on, pic, at, box)
	else:
		CompanyLogos.draw(on, Companies.logo_of(company), at, box, Companies.color_of(company))


func _head_h() -> float:
	return size.y * 0.185


## The base of whoever sits at the head, behind the table's far edge.
func _head_foot() -> Vector2:
	return Vector2(size.x / 2.0, _far() + size.y * 0.028)


## Seats go left, right, left down the table; `n` people take half as many rows.
func _side_spot(i: int, n: int) -> Vector2:
	var rows := (n + 1) / 2
	var y := size.y * 0.76
	if rows > 1:
		var first: float = size.y * [0.67, 0.62, 0.605][mini(rows, 4) - 2]
		# The last names stay clear of the line below.
		var last := minf(size.y * [0.855, 0.875, 0.875][mini(rows, 4) - 2], _plate_top() - 28.0 * s)
		y = lerpf(first, last, float(i / 2) / (rows - 1))
	return Vector2(size.x / 2.0 - _inward(i) * (_half(y) + size.x * 0.115), y)


## Which way the table is from side seat `i`: 1 is right.
func _inward(i: int) -> float:
	return 1.0 if i % 2 == 0 else -1.0


func _side_h(n: int) -> float:
	var rows := (n + 1) / 2
	# Never so wide that a hand leaves the screen.
	return minf(size.x * 0.33, size.y * [0.185, 0.185, 0.15, 0.106, 0.076][mini(rows, 4)])


## A player's name on a plate of their colour; your own is gold.
func _name_tag(seat: int, spot: Vector2, room: float) -> void:
	var font := UiTheme.ui_font()
	var fit := _fit_text(font, _name(seat), _px(UiTheme.TYPE_HEADING), room - 14.0 * s)
	var px: int = fit[1]
	var w: float = fit[2]
	var pill := Rect2(spot.x - w / 2.0 - 7.0 * s, spot.y - 3.0 * s, w + 14.0 * s, px * 1.35)
	# Inside the screen's edge, whatever the name's length.
	pill.position.x = clampf(pill.position.x, 4.0 * s, size.x - 4.0 * s - pill.size.x)
	g.draw_style_box(_box(UiTheme.GOLD if seat == _my_seat else _suit_color(seat).lightened(0.35), 6.0, 2.0), pill)
	g.draw_string(font, Vector2(pill.position.x + 7.0 * s, pill.get_center().y + px * 0.35), fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)


## The long table, seen from its free end.
func _draw_table() -> void:
	var far := _far()
	var near := _near()
	var mid := size.x / 2.0
	var top := func(grow: float, down: float) -> PackedVector2Array:
		var a := _half(far) + grow
		var b := _half(near) + grow
		var r := 16.0 * s
		return PackedVector2Array([Vector2(mid - a + r, far - grow + down), Vector2(mid + a - r, far - grow + down), Vector2(mid + a, far + r * 0.6 + down),
			Vector2(mid + b, near - r + down), Vector2(mid + b - r, near + grow + down), Vector2(mid - b + r, near + grow + down), Vector2(mid - b, near - r + down), Vector2(mid - a, far + r * 0.6 + down)])
	_stage.draw_colored_polygon(top.call(9.0 * s, 16.0 * s), Color(0, 0, 0, 0.25))
	_stage.draw_colored_polygon(top.call(2.5 * s, 9.0 * s), UiTheme.OUTLINE)
	_stage.draw_colored_polygon(top.call(0.0, 7.0 * s), WOOD_EDGE)
	_stage.draw_colored_polygon(top.call(2.5 * s, 0.0), UiTheme.OUTLINE)
	var face: PackedVector2Array = top.call(0.0, 0.0)
	_stage.draw_polygon(face, PackedColorArray([WOOD_DARK, WOOD_DARK, WOOD_DARK, WOOD_LIGHT, WOOD_LIGHT, WOOD_LIGHT, WOOD_LIGHT, WOOD_DARK]))
	# A runner of leather down the middle, where the coins slide.
	var inset := func(y: float, part: float) -> float: return _half(y) * part
	_stage.draw_colored_polygon(PackedVector2Array([Vector2(mid - inset.call(far, 0.5), far + 12.0 * s), Vector2(mid + inset.call(far, 0.5), far + 12.0 * s),
		Vector2(mid + inset.call(near, 0.5), near - 12.0 * s), Vector2(mid - inset.call(near, 0.5), near - 12.0 * s)]), Color(WOOD_LIGHT.lightened(0.35), 0.45))


# ---------------------------------------------------------------------------
# The gavel
# ---------------------------------------------------------------------------

## The hand that holds the gavel, to the right of the head's shoulder.
func _grip() -> Vector2:
	return Vector2(size.x * 0.665, _far() - size.y * 0.012)


func _reach() -> float:
	return size.x * 0.155


## Where the gavel lands.
func _block() -> Vector2:
	return _grip() + Vector2.from_angle(deg_to_rad(REST_DEG)) * _reach()


## The front of the block on the table.
func _block_foot() -> float:
	return _block().y + _reach() * 0.45 + 9.0 * s


const REST_DEG := 168.0
const RAISED_DEG := 292.0


func _draw_gavel(t: float, hit: float) -> void:
	var block := _block() + Vector2(0, _reach() * 0.27)
	var bw := _reach() * 0.42
	_ellipse(block + Vector2(0, 7.0 * s), Vector2(bw + 2.0 * s, bw * 0.42 + 2.0 * s), UiTheme.OUTLINE)
	_ellipse(block, Vector2(bw + 2.0 * s, bw * 0.42 + 2.0 * s), UiTheme.OUTLINE)
	_ellipse(block + Vector2(0, 5.0 * s), Vector2(bw, bw * 0.42), WOOD_EDGE)
	_ellipse(block, Vector2(bw, bw * 0.42), WOOD_DARK)
	var deg := REST_DEG
	if t < hit:
		# Up it goes, a little further back, and down fast.
		var up := clampf((t - (hit - SWING_SECONDS - RAISE_SECONDS)) / (RAISE_SECONDS * 0.8), 0.0, 1.0)
		var down := clampf((t - (hit - SWING_SECONDS)) / SWING_SECONDS, 0.0, 1.0)
		deg = lerpf(REST_DEG, RAISED_DEG, _back_out(up)) if down <= 0.0 else lerpf(RAISED_DEG, REST_DEG, down * down)
	elif not still:
		# One small bounce off the block.
		var b := clampf((t - hit) / 0.2, 0.0, 1.0)
		deg += sin(b * PI) * 16.0
	var turn := deg_to_rad(deg)
	var r := _reach()
	_stage.draw_set_transform_matrix(_base * Transform2D(turn, _grip()))
	var ink := UiTheme.OUTLINE
	_stage.draw_line(Vector2(-r * 0.2, 0), Vector2(r, 0), ink, 13.0 * s)
	_stage.draw_line(Vector2(-r * 0.2 + 2.0 * s, 0), Vector2(r, 0), WOOD_LIGHT, 8.5 * s)
	var hw := r * 0.36
	var hh := r * 0.54
	_stage.draw_style_box(_box(WOOD_EDGE, 5.0, 2.2), Rect2(r - hw / 2.0, -hh / 2.0, hw, hh))
	for y in [-hh * 0.34, hh * 0.18]:
		_stage.draw_rect(Rect2(r - hw / 2.0 + 2.2 * s, y, hw - 4.4 * s, hh * 0.15), UiTheme.GOLD)
	_stage.draw_set_transform_matrix(_base)
	_stage.draw_circle(_grip(), 9.0 * s, ink, true, -1.0, true)
	_stage.draw_circle(_grip(), 7.0 * s, Color.WHITE, true, -1.0, true)


func _draw_burst(since: float) -> void:
	var c := _block()
	var k := clampf(since / 0.3, 0.0, 1.0)
	if k >= 1.0:
		return
	var r := size.x * lerpf(0.16, 0.5, 1.0 - pow(1.0 - k, 3.0))
	for ring in 2:
		var pts := PackedVector2Array()
		var rr := r * (1.0 if ring == 0 else 0.66)
		for i in 28:
			var a := TAU * i / 28.0 + ring * 0.1
			pts.append(c + Vector2.from_angle(a) * rr * (1.0 if i % 2 == 0 else 0.66))
		_stage.draw_colored_polygon(pts, Color(UiTheme.GOLD if ring == 0 else UiTheme.GOLD_PALE, 1.0 - k * k))


# ---------------------------------------------------------------------------
# The coins
# ---------------------------------------------------------------------------

## Coins that have arrived stand in stacks before the head of the table.
const STACK := 5


## The payer of every coin (its place in `side`), in the order they leave:
## one each, round and round.
static func _coin_order(side: Array) -> Array[int]:
	var from: Array[int] = []
	var most := 0
	for p in side:
		most = maxi(most, int(p["coins"]))
	for round_i in most:
		for i in side.size():
			if round_i < int(side[i]["coins"]):
				from.append(i)
	return from


## Seconds after the bang that coin `k` of `total` leaves: all are under way
## within half a second.
static func _leaving(k: int, total: int) -> float:
	return COIN_WAIT + 0.5 * k / maxf(total, 6.0)


static func _landing(k: int, total: int) -> float:
	return _leaving(k, total) + COIN_FLIGHT


func _stack_spot(k: int, total: int) -> Vector2:
	var stacks := (total + STACK - 1) / STACK
	var gap := minf(27.0 * s, _half(_far()) * 1.7 / maxi(stacks, 1))
	return Vector2(size.x / 2.0 + (k / STACK - (stacks - 1) / 2.0) * gap, _block_foot() + (18.0 + STACK * 5.0) * s - (k % STACK) * 5.0 * s)


func _draw_pile(shot: Dictionary, since: float) -> void:
	var total: int = shot["total"]
	for k in total:
		if since >= _landing(k, total):
			_flat_coin(_stack_spot(k, total), 13.0 * s, true)


## A coin lying on the table.
func _flat_coin(at: Vector2, r: float, gold: bool) -> void:
	_stage.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(1.0, 0.6), 0.0, at + Vector2(0, 2.5 * s)))
	_stage.draw_circle(Vector2.ZERO, r * 1.04, UiTheme.OUTLINE, true, -1.0, true)
	_stage.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(1.0, 0.6), 0.0, at))
	CapitalChip.coin(_stage, Vector2.ZERO, r, gold)
	_stage.draw_set_transform_matrix(_base)


## Every coin slides from its payer to the middle of the table and up it,
## turning gold on the way; the plate says why, then counts them as they arrive.
func _draw_coins(shot: Dictionary, since: float) -> void:
	var who: int = shot["winner"]
	var total: int = shot["total"]
	var n: int = shot["side"].size()
	var from: Array[int] = shot["coins"]
	var landed := 0
	var last_land := 0.0
	for k in from.size():
		var begin := _leaving(k, total)
		var f := (since - begin) / COIN_FLIGHT
		if f >= 1.0:
			landed += 1
			last_land = begin + COIN_FLIGHT
		elif f > 0.0 and not still:
			var spot := _side_spot(from[k], n)
			var a := Vector2(size.x / 2.0 - _inward(from[k]) * _half(spot.y) * 0.8, spot.y - _side_h(n) * 0.2)
			var b := _stack_spot(k, total)
			var mid := Vector2(size.x / 2.0, a.y)
			# Pushed off, then gliding to a stop.
			var g := 1.0 - (1.0 - f) * (1.0 - f)
			var u := 1.0 - g
			_flat_coin(a * u * u + mid * 2.0 * u * g + b * g * g, 13.0 * s, f > 0.4)
	var pop := clampf(1.0 - (since - last_land) / 0.15, 0.0, 1.0) if landed > 0 and not still else 0.0
	# First why, then how much.
	if landed == 0:
		_draw_plate("You have the majority" if who == _my_seat else "%s has the majority" % _name(who, 12), 1.0)
	else:
		_draw_plate("You collect" if who == _my_seat else "%s collects" % _name(who, 12), 1.0, landed, pop)


func _plate_top() -> float:
	return size.y - inset_bottom - 74.0 * s


## The line at the foot of the stage, with a gold count when `count` is set.
func _draw_plate(text: String, show: float, count := -1, pop := 0.0) -> void:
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
		return
	var at := Vector2(box.position.x + 30.0 * s + tw, mid)
	CapitalChip.draw(_stage, at, count, "", ch, true, pop, UiTheme.CREAM)
	_stage.draw_set_transform_matrix(_base)


# ---------------------------------------------------------------------------
# The finale
# ---------------------------------------------------------------------------

## The winner behind the big desk, in the tall chair.
## How dark the room goes behind the winner.
var _dim := 0.55


func _draw_finale(shot: Dictionary, t: float) -> void:
	var winners: Array = shot["winners"]
	var n := winners.size()
	_stage.draw_rect(Rect2(Vector2.ZERO, size).grow(20), Color(UiTheme.NIGHT, _dim * clampf(t / 0.2, 0.0, 1.0)))
	LobbyBackdrop.draw_rays(_stage, Vector2(size.x / 2.0, size.y * 0.6), size.length() * 0.7, 0.0 if still else t * 0.35, 14, 0.5)
	# The others cheer from the sides, above the desk.
	var rest: Array[int] = []
	for i in _seats.size():
		if not winners.has(i):
			rest.append(i)
	var desk_y := _plate_top() - 92.0 * s
	var small := minf(size.x * 0.2, size.y * 0.105)
	var rows := (rest.size() + 1) / 2
	for i in rest.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var p := Vector2(size.x * (0.5 + side * 0.4), lerpf(size.y * 0.5, desk_y - 42.0 * s, float(i / 2) / maxi(rows - 1, 1)))
		p.y -= absf(sin(t * 6.0 + i)) * 8.0 * s
		_person(p, small, rest[i], Mood.HAPPY, t + i * 0.7, {"seated": false})
	# Ticker tape falls behind the winner, so none crosses the face.
	if not still:
		for i in 34:
			var life := fposmod(t * (0.42 + 0.03 * (i % 5)) + i * 0.137, 1.0)
			if t < life * 0.8:
				continue
			var p := Vector2(size.x * float(i * 53 % 100) / 100.0 + sin(t * 3.0 + i) * 10.0 * s, lerpf(-0.05, 1.05, life) * size.y)
			var col: Color = [UiTheme.GOLD, UiTheme.CREAM, Companies.color_of(i % 6)][i % 3]
			_stage.draw_set_transform_matrix(_base * Transform2D(t * 2.0 + i, Vector2(1.0, maxf(0.2, absf(cos(t * 6.0 + i)))), 0.0, p))
			_stage.draw_rect(Rect2(-7.0 * s, -3.0 * s, 14.0 * s, 6.0 * s), col)
		_stage.draw_set_transform_matrix(_base)
	var desk := desk_y + pow(1.0 - clampf(t / 0.35, 0.0, 1.0), 3.0) * size.y * 0.4
	var big := size.y * (0.31 if n == 1 else (0.22 if n == 2 else 0.16))
	for i in n:
		var x := (i - (n - 1) / 2.0) * minf(big * 0.75, size.x * 0.84 / n)
		var hop := absf(sin(t * 6.5 + i)) * 8.0 * s
		var foot := Vector2(size.x / 2.0 + x, desk + big * 0.08)
		_draw_seat(foot, big, t)
		_person(foot - Vector2(0, hop), big, winners[i], Mood.HAPPY, t * 1.6 + i, {"seated": false})
		var land := clampf((t - 0.45) / 0.25, 0.0, 1.0)
		if land > 0.0:
			# It lands with a small dip.
			var dip := sin(clampf((t - 0.7) / 0.16, 0.0, 1.0) * PI) * big * 0.035
			_crown(foot - Vector2(0, hop - dip + big * 0.9 + (1.0 - land * land) * size.y * 0.07), big * 0.27)
	_draw_desk(desk, n, t)
	if n > 1:
		for i in n:
			var apart := minf(big * 0.75, size.x * 0.84 / n)
			_name_tag(winners[i], Vector2(size.x / 2.0 + (i - (n - 1) / 2.0) * apart, desk + 2.0 * s), apart)
	_draw_plate("%d capital each" % int(shot["score"]) if n > 1 else "%d capital" % int(shot["score"]), clampf((t - 0.4) / 0.25, 0.0, 1.0))


## What the winner sits in.
func _draw_seat(foot: Vector2, h: float, _t: float) -> void:
	_draw_chair(foot, h, true)


func _title(n: int) -> String:
	return "CHAIR OF THE BOARD" if n == 1 else "CHAIRS OF THE BOARD"


## The desk in front of `n` winners, with its top at `desk`.
func _draw_desk(desk: float, n: int, _t: float) -> void:
	# The desk, with what they made stacked on both ends.
	var top := Rect2(size.x * 0.05, desk, size.x * 0.9, 26.0 * s)
	_stage.draw_style_box(_box(WOOD_DARK, 4.0, 2.5), Rect2(size.x * 0.09, desk + 10.0 * s, size.x * 0.82, size.y))
	_stage.draw_style_box(_box(WOOD_LIGHT, 8.0, 2.5, 3.0), top)
	for side in [-1.0, 1.0]:
		var stacks: Array = [7, 5, 3] if n < 3 else [3]
		for i in stacks.size():
			var x: float = size.x * 0.5 + side * (size.x * 0.4 - i * 25.0 * s)
			for k in stacks[i]:
				_flat_coin(Vector2(x, desk + 9.0 * s - k * 5.0 * s), 12.0 * s, true)
	_draw_plaque(desk, _title(n))


func _draw_plaque(desk: float, title: String) -> void:
	var font := UiTheme.display_font()
	var fit := _fit_text(font, title, _px(17), size.x * 0.66)
	var w := float(fit[2]) + 28.0 * s
	var sign_box := Rect2((size.x - w) / 2.0, desk + 34.0 * s, w, 34.0 * s)
	_stage.draw_style_box(_box(UiTheme.GOLD, 6.0, 2.0), sign_box)
	_stage.draw_string(font, Vector2(sign_box.position.x + 14.0 * s, sign_box.get_center().y + int(fit[1]) * 0.36), fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fit[1], UiTheme.OUTLINE)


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
# The players
# ---------------------------------------------------------------------------

## The suit's outline, 1 high, base at the origin. Also builds its fill.
static func _shape() -> PackedVector2Array:
	if _suit_shape.is_empty():
		var right := PackedVector2Array()
		var n := SUIT.size()
		var at := func(j: int) -> Vector2:
			var q: Array = SUIT[clampi(j, 0, n - 1)]
			return Vector2(q[1], -q[0])
		for i in n - 1:
			for k in 4:
				right.append(at.call(i).cubic_interpolate(at.call(i + 1), at.call(i - 1), at.call(i + 2), k / 4.0))
		right.append(at.call(n - 1))
		var body := right.duplicate()
		for i in range(right.size() - 2, -1, -1):
			body.append(right[i] * Vector2(-1, 1))
		_suit_body = _mesh(body)
		_suit_shape = body
		_suit_shape.append(body[0])
	return _suit_shape


## WHY a mesh: up to seven players a frame, and drawing a polygon cuts it into
## triangles anew each time.
static func _mesh(outline: PackedVector2Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = outline
	arrays[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(outline)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _draw_chair(foot: Vector2, h: float, tall := false) -> void:
	var high := 1.02 if tall else 0.8
	var wide := 0.62 if tall else 0.6
	var back := Rect2(foot.x - h * wide / 2.0, foot.y - h * high, h * wide, h * (high + 0.02))
	g.draw_style_box(_box(UiTheme.GOLD if tall else LEATHER.darkened(0.25), h * 0.14 / s, 2.0), back)
	g.draw_style_box(_box(LEATHER, h * 0.1 / s, 1.2), back.grow_individual(-h * 0.055, -h * 0.055, -h * 0.055, -h * 0.03))


## A player as an animal in a suit of their colour from the table: base at `foot`, `h` px high. `opts`: "votes" is how many shares of
## "company" to hold up, how far "up", "lit" for the most, on which "side"; "grip" is a hand held somewhere
## (in parts of `h`); "tall" for the head's chair, "seated" false for none.
func _person(foot: Vector2, h: float, seat: int, mood: Mood, t: float, opts := {}) -> void:
	if opts.get("seated", true):
		_draw_chair(foot, h, opts.get("tall", false))
	_k = h
	g.draw_set_transform_matrix(_base * Transform2D(0.0, foot))
	var ink := UiTheme.OUTLINE
	var line := maxf(0.02, 1.6 * s / h)
	var tint := _suit_color(seat)
	var font := UiTheme.display_font()
	var shape := _shape()
	g.draw_mesh(_suit_body, null, Transform2D(0.0, Vector2(h, h), 0.0, Vector2.ZERO), tint)
	# Shirt, lapels and tie.
	_part("shirt", [Vector2(-0.105, -0.51), Vector2(0.105, -0.51), Vector2(0, -0.29)], Color.WHITE)
	_part("tie", [Vector2(-0.03, -0.5), Vector2(0.03, -0.5), Vector2(0.036, -0.38), Vector2(0, -0.31), Vector2(-0.036, -0.38)], UiTheme.BADGE)
	for x in [-1.0, 1.0]:
		_seg(Vector2(x * 0.115, -0.5), Vector2(0, -0.28), ink, line)
	_line(shape, ink, line)
	_draw_arms(mood, t, line, tint, opts)
	_draw_head(seat, mood, t, line)
	var votes: int = opts.get("votes", 0)
	var up: float = opts.get("up", 0.0)
	if votes > 0 and up > 0.0:
		# Their shares: a share card with the count under the company's colour.
		var hand := _vote_hand(opts)
		var at := (hand + Vector2(0, -0.22)) * h
		var card := Rect2(at - Vector2(0.14, 0.2) * h, Vector2(0.28, 0.4) * h)
		g.draw_style_box(_box(UiTheme.GOLD if opts.get("lit", false) else Companies.CARD_FACE, 0.045 * h / s, 1.8), card)
		var edge := maxf(2.0, 1.8 * s)
		g.draw_rect(Rect2(card.position + Vector2(edge, edge + 0.02 * h), Vector2(card.size.x - edge * 2.0, 0.07 * h)), Companies.color_of(opts["company"]))
		var vpx := maxi(_px(UiTheme.TYPE_CAPTION), int(h * 0.2))
		var text := str(votes)
		g.draw_string(font, Vector2(at.x - _text_w(font, text, vpx) / 2.0, at.y + 0.025 * h + vpx * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, vpx, ink)
		_dot(hand, 0.058 + line * 0.7, ink)
		_dot(hand, 0.058, Color.WHITE)
	g.draw_set_transform_matrix(_base)


## The hand with the vote, from the lap to beside the head.
func _vote_hand(opts: Dictionary) -> Vector2:
	var side: float = opts.get("side", 1.0)
	return Vector2(side * 0.3, -0.15).lerp(Vector2(side * 0.4, -0.52), float(opts.get("up", 0.0)))


func _draw_arms(mood: Mood, t: float, line: float, tint: Color, opts: Dictionary) -> void:
	for x in [-1.0, 1.0]:
		var shoulder := Vector2(x * 0.19, -0.4)
		var elbow: Vector2
		var hand: Vector2
		if opts.get("votes", 0) > 0 and float(opts.get("up", 0.0)) > 0.0 and x == opts.get("side", 1.0):
			hand = _vote_hand(opts)
			elbow = Vector2(x * 0.38, -0.26)
		elif opts.has("grip") and x > 0.0:
			hand = opts["grip"]
			elbow = Vector2(lerpf(shoulder.x, hand.x, 0.6), -0.22)
		else:
			match mood:
				Mood.HAPPY:
					var wave := sin(t * 11.0 + x) * 0.05
					elbow = Vector2(x * 0.38, -0.42)
					hand = Vector2(x * (0.36 + wave), -0.72 + absf(wave))
				Mood.WORRIED:
					elbow = Vector2(x * 0.36, -0.36)
					hand = Vector2(x * 0.2, -0.56)
				Mood.SHRUG:
					elbow = Vector2(x * 0.3, -0.2)
					hand = Vector2(x * 0.37, -0.36)
				_:
					elbow = Vector2(x * 0.33, -0.2)
					hand = Vector2(x * 0.22, -0.06)
		var arm := PackedVector2Array()
		for i in 9:
			var k := i / 8.0
			arm.append(shoulder.lerp(elbow, k).lerp(elbow.lerp(hand, k), k))
		_line(arm, UiTheme.OUTLINE, 0.085 + line * 1.4)
		_line(arm, tint.darkened(0.12), 0.085)
		_dot(hand, 0.058 + line * 0.7, UiTheme.OUTLINE)
		_dot(hand, 0.058, Color.WHITE)


## A stronger shade of the player's colour at the table.
func _suit_color(seat: int) -> Color:
	var c: Color = _colors.get(seat, SeatView.AVATARS[posmod(seat, 7)])
	return Color.from_hsv(c.h, minf(1.0, c.s * 1.45 + 0.08), c.v * 0.94)


## Every seat has an animal of its own, so that nobody is mistaken for
## another: fox, bear, rabbit, owl, frog, bull, penguin.
enum Animal { FOX, BEAR, RABBIT, OWL, FROG, BULL, PENGUIN }
const FUR := [Color("#F28C3A"), Color("#A66A3C"), Color("#F6F1FB"), Color("#8FA3D1"), Color("#6CC04F"), Color("#C2583F"), Color("#33406B")]


func _draw_head(seat: int, mood: Mood, t: float, line: float) -> void:
	var ink := UiTheme.OUTLINE
	var kind := posmod(seat, 7)
	var fur: Color = FUR[kind]
	var cream := Color("#FFF3DC")
	var pink := Color("#FF9DAE")
	# Behind the head: ears and horns.
	for x: float in [-1.0, 1.0]:
		match kind:
			Animal.FOX, Animal.OWL:
				var tip := Vector2(x * 0.2, -1.03 if kind == Animal.FOX else -0.98)
				var ear := PackedVector2Array([Vector2(x * 0.045, -0.87), tip, Vector2(x * 0.205, -0.74)])
				_part("ear%d%d" % [kind, int(x)], ear, fur)
				ear.append(ear[0])
				_line(ear, ink, line)
				if kind == Animal.FOX:
					_part("in%d" % int(x), PackedVector2Array([Vector2(x * 0.1, -0.88), Vector2(x * 0.182, -0.98), Vector2(x * 0.18, -0.82)]), ink)
			Animal.BEAR:
				_dot(Vector2(x * 0.15, -0.86), 0.08 + line * 0.6, ink)
				_dot(Vector2(x * 0.15, -0.86), 0.08 - line * 0.4, fur)
				_dot(Vector2(x * 0.15, -0.86), 0.04, Color("#E8C79C"))
			Animal.RABBIT:
				_oval(Vector2(x * 0.085, -0.98), Vector2(0.06, 0.17), ink)
				_oval(Vector2(x * 0.085, -0.98), Vector2(0.06, 0.17) - Vector2.ONE * line, fur)
				_oval(Vector2(x * 0.085, -0.97), Vector2(0.024, 0.11), pink)
			Animal.FROG:
				_dot(Vector2(x * 0.105, -0.865), 0.075 + line * 0.6, ink)
			Animal.BULL:
				var horn := PackedVector2Array([Vector2(x * 0.15, -0.8), Vector2(x * 0.27, -0.84), Vector2(x * 0.3, -0.99)])
				_line(horn, ink, 0.062 + line * 1.6)
				_line(horn, cream, 0.062)
				_dot(horn[2], 0.031, cream)
	_dot(Vector2(0, -0.7), 0.2 + line * 0.6, ink)
	_dot(Vector2(0, -0.7), 0.2 - line * 0.4, fur)
	# The muzzle, light under every mouth.
	match kind:
		Animal.FOX:
			_oval(Vector2(-0.065, -0.605), Vector2(0.085, 0.075), cream)
			_oval(Vector2(0.065, -0.605), Vector2(0.085, 0.075), cream)
		Animal.BEAR:
			_oval(Vector2(0, -0.61), Vector2(0.105, 0.085), Color("#E8C79C"))
		Animal.OWL:
			for x: float in [-1.0, 1.0]:
				_dot(Vector2(x * 0.08, -0.735), 0.085, cream)
		Animal.FROG:
			for x: float in [-1.0, 1.0]:
				_dot(Vector2(x * 0.105, -0.865), 0.075 - line * 0.4, fur)
				_dot(Vector2(x * 0.105, -0.865), 0.05, Color.WHITE)
			_oval(Vector2(0, -0.6), Vector2(0.13, 0.075), Color("#C9EDB0"))
		Animal.BULL:
			_oval(Vector2(0, -0.605), Vector2(0.13, 0.085), Color("#F5C3A8"))
		Animal.PENGUIN:
			for x: float in [-1.0, 1.0]:
				_dot(Vector2(x * 0.075, -0.715), 0.095, Color.WHITE)
			_oval(Vector2(0, -0.61), Vector2(0.12, 0.09), Color.WHITE)
	_draw_face(mood, t, line, -0.87 if kind == Animal.FROG else -0.735)
	match kind:
		Animal.FOX, Animal.BEAR:
			_oval(Vector2(0, -0.665), Vector2(0.034, 0.024), ink)
		Animal.RABBIT:
			_oval(Vector2(0, -0.668), Vector2(0.024, 0.017), pink)
		Animal.OWL, Animal.PENGUIN:
			_part("beak", PackedVector2Array([Vector2(-0.042, -0.69), Vector2(0.042, -0.69), Vector2(0, -0.635)]), Color("#FFA51F"))
		Animal.BULL:
			for x: float in [-1.0, 1.0]:
				_oval(Vector2(x * 0.045, -0.655), Vector2(0.015, 0.012), ink)


func _oval(c: Vector2, r: Vector2, col: Color) -> void:
	_ellipse(c * _k, r * _k, col)


## A player's head alone, `r` px round, as the agenda shows who collected.
func _head_icon(at: Vector2, r: float, seat: int, mood := Mood.CALM) -> void:
	_k = r / 0.24
	g.draw_set_transform(at + Vector2(0, 0.735 * _k))
	_draw_head(seat, mood, _t, 0.03)
	g.draw_set_transform(Vector2.ZERO)


func _draw_face(mood: Mood, t: float, line: float, eyes: float) -> void:
	var ink := UiTheme.OUTLINE
	for x in [-1.0, 1.0]:
		var eye := Vector2(x * (0.105 if eyes < -0.8 else 0.078), eyes)
		match mood:
			Mood.HAPPY:
				_bow(eye + Vector2(0, 0.015), 0.038, PI * 1.05, PI * 1.95, ink, line * 1.3)
			_:
				var wide := 0.034 if mood == Mood.WORRIED else 0.028
				_dot(eye, wide, ink)
				_dot(eye + Vector2(0.01, -0.011), 0.01, Color.WHITE)
				if mood != Mood.CALM:
					# Brows up in the middle.
					_seg(eye + Vector2(x * 0.045, -0.05), eye + Vector2(-x * 0.03, -0.075), ink, line)
	var mouth := Vector2(0, -0.595)
	match mood:
		Mood.HAPPY:
			var grin := _arc(mouth - Vector2(0, 0.025), Vector2(0.075, 0.062), 0.0, PI)
			_part("grin", grin, Color("#8E1F3B"))
			grin.append(grin[0])
			_line(grin, ink, line * 0.8)
		Mood.WORRIED:
			_dot(mouth, 0.028 + 0.005 * sin(t * 30.0), ink)
		Mood.GLUM:
			_bow(mouth + Vector2(0, 0.035), 0.05, PI * 1.15, PI * 1.85, ink, line)
		Mood.SHRUG:
			_seg(mouth + Vector2(-0.045, 0), mouth + Vector2(0.045, -0.014), ink, line)
		_:
			_bow(mouth - Vector2(0, 0.03), 0.05, PI * 0.15, PI * 0.85, ink, line)


## A player's parts are given in parts of their height, `_k`, and drawn in px.
## WHY not a scaled transform: Godot feathers an edge by a px of the shape's
## own units, which scaled up turns the whole figure to a blur.
var _k := 1.0


func _scaled(pts: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(_k, _k), 0.0, Vector2.ZERO) * pts


static var _parts: Dictionary = {}


## A filled shape that never changes, kept as a mesh under `key`.
func _part(key: String, pts: PackedVector2Array, col: Color) -> void:
	if not _parts.has(key):
		_parts[key] = _mesh(pts)
	g.draw_mesh(_parts[key], null, Transform2D(0.0, Vector2(_k, _k), 0.0, Vector2.ZERO), col)


static func _arc(c: Vector2, r: Vector2, from: float, to: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 13:
		pts.append(c + Vector2.from_angle(lerpf(from, to, i / 12.0)) * r)
	return pts


func _line(pts: PackedVector2Array, col: Color, wide: float) -> void:
	g.draw_polyline(_scaled(pts), col, wide * _k, true)


func _seg(a: Vector2, b: Vector2, col: Color, wide: float) -> void:
	g.draw_line(a * _k, b * _k, col, wide * _k, true)


func _dot(c: Vector2, r: float, col: Color) -> void:
	g.draw_circle(c * _k, r * _k, col, true, -1.0, true)


func _bow(c: Vector2, r: float, from: float, to: float, col: Color, wide: float) -> void:
	g.draw_arc(c * _k, r * _k, from, to, 12, col, wide * _k, true)


# ---------------------------------------------------------------------------
# Agenda and doors
# ---------------------------------------------------------------------------

## One box per company, the items of the meeting: its logo, then who
## collected and how much, or a dash.
func _draw_agenda() -> void:
	var frames := _shots.filter(func(x: Dictionary) -> bool: return x.has("company"))
	if frames.is_empty():
		return
	g = _card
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
		var r := 11.0 * s
		var x := box.get_center().x - (tw + r * 2.0 + 3.0 * s) / 2.0
		_head_icon(Vector2(x + r, mid), r, who)
		_card.draw_string(font, Vector2(x + r * 2.0 + 3.0 * s, mid + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)


## True once the coins of shot `i` have landed (or it is clear that
## none are coming).
func _paid_out(i: int) -> bool:
	var shot := _shots[i]
	return shot.has("company") and _pose_time() > float(shot["hit"]) + (_landing(shot["total"] - 1, shot["total"]) if shot["kind"] == "passed" else 0.1)


## The boardroom's double doors close between two shots and open again.
func _draw_doors() -> void:
	var k := _shut()
	if k <= 0.0:
		return
	# Under the agenda, which stays in view.
	var top := _card_bottom() + 7.0 * s
	var w := size.x / 2.0
	var h := size.y + 20.0 * s - top
	for side in [-1.0, 1.0]:
		var x: float = lerpf(-w - 8.0 * s, 0.0, k) if side < 0 else lerpf(size.x + 8.0 * s, w, k)
		var door := Rect2(x, top, w, h)
		_doors.draw_style_box(_box(WOOD_EDGE, 0.0, 3.0), door)
		for part in [[0.04, 0.4], [0.47, 0.46]]:
			_doors.draw_style_box(_box(WOOD_DARK, 6.0, 2.0), Rect2(x + w * 0.12, top + h * part[0], w * 0.76, h * part[1]))
		var knob := Rect2((door.end.x - 24.0 * s) if side < 0 else (x + 14.0 * s), top + h * 0.38, 10.0 * s, h * 0.16)
		_doors.draw_style_box(_box(UiTheme.GOLD, 5.0, 2.0), knob)


## How far the way between two shots is closed, 0 to 1.
func _shut() -> float:
	# Not once the show is over: the last picture stays open.
	if still or _over or _shot < 0:
		return 0.0
	var k := 0.0
	if _shot > 0:
		var open := clampf(_t / OPEN_SECONDS, 0.0, 1.0)
		k = pow(1.0 - open, 3.0)
	if _shot < _shots.size() - 1:
		var left := float(_shots[_shot]["seconds"]) - _t
		var shut := clampf((SHUT_SECONDS - left) / (SHUT_SECONDS - HOLD_SECONDS), 0.0, 1.0)
		k = maxf(k, shut * shut)
	return k


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

## `text` made to fit `room` px: smaller down to the smallest size
## the game uses, then cut. Returns [text, px, width].
func _fit_text(font: Font, text: String, px: int, room: float) -> Array:
	var key := [text, px, int(room), font]
	if not _fits.has(key):
		var floor_px := _px(UiTheme.TYPE_CAPTION)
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
	if not _parts.has("round"):
		var pts := PackedVector2Array()
		for i in 32:
			pts.append(Vector2.from_angle(TAU * i / 32.0))
		_parts["round"] = _mesh(pts)
	g.draw_mesh(_parts["round"], null, Transform2D(0.0, r, 0.0, c), col)


## Out past 1 and back, like TRANS_BACK with EASE_OUT.
static func _back_out(k: float) -> float:
	var u := k - 1.0
	return 1.0 + 2.70158 * u * u * u + 1.70158 * u * u
