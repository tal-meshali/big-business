class_name Coach
extends Control
## The tutorial's coach: one short line at a time, in a bubble that points
## at what it is about. The game it talks over is already under way
## (TutorialDeal), so the first lines only show what is on the table and go
## on with a tap; the rest name the next move, and go when it is made.
## WHY a line and not a card of text (Tal, 2027-01-02): new players found
## the ten explaining cards of the first tutorial long and uninviting.
##
## On the learner's first COACHED_TURNS turns only the coached move can be
## made (`restriction`); the last turn is theirs.

signal step_shown(step_id: String)

const COACHED_TURNS := 2
## The moves the coach asks for (TutorialDeal): take the Robotics share and
## keep it, then draw and sell the Foods share.
const KEEP_COMPANY := 3
const SELL_COMPANY := 1
const TAP_TEXT := "Tap to go on"
## Nothing answers a tap this soon after a line showed: it may be the
## second half of a double tap on the one before.
const TAP_GUARD_MS := 250
## How far the bubble fades while a share is carried past it.
const CARRIED_ALPHA := 0.25

## Lines to tap through before the first move.
const TOUR := [
	{"id": "lead", "spot": "portfolio", "text": "You have the most Motors shares"},
	{"id": "token", "spot": "tokens", "text": "So you hold its regulator token:\nat the end, other owners pay you"},
]
const TAKE_COINS := {"id": "take_market", "spot": "market_coins", "text": "Take this share, coins and all"}
const KEEP := {"id": "keep", "spot": "portfolio", "text": "Drag it here to keep it"}
const DRAW := {"id": "draw", "spot": "supply", "text": "Now draw a share"}
const SELL := {"id": "sell", "spot": "market", "text": "Sell your Foods share here"}
const LAST_TAKE := {"id": "last_take", "spot": "", "text": "Last turn! Draw or take a share"}
const LAST_PLAY := {"id": "last_play", "spot": "", "text": "Keep what you lead, sell the rest"}
## When the rules refuse to sell any share of a company you do not lead: the
## last turn's Market share cannot go straight back.
const LAST_KEEP := {"id": "last_play", "spot": "", "text": "Keep a share of what you lead"}

## Returns the screen rect of a spot (the table's coach_spot); an empty one
## means there is nothing to point at.
var spot_provider: Callable
var seen: Dictionary = {}
var _s := 1.85
var _spot := Rect2()
var _bubble: PanelContainer
var _text: Label
var _tap: Label
var _step: Dictionary = {}
var _toured := 0
var _shown_at := 0
## The turn number of the learner's first turn; -1 before it.
var _first_turn := -1
## Bubble under its spot (the arrow points up) or over it.
var _under := true
## Whether the bubble has an arrow to its spot.
var _pointed := true
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_s = UiTheme.layout_scale(get_viewport_rect().size)
	_bubble = PanelContainer.new()
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := UiTheme.card_box(UiTheme.GOLD, 16 * _s, 4 * _s)
	face.content_margin_left = 16 * _s
	face.content_margin_right = 16 * _s
	face.content_margin_top = 10 * _s
	face.content_margin_bottom = 10 * _s
	_bubble.add_theme_stylebox_override("panel", face)
	add_child(_bubble)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", roundi(2 * _s))
	_bubble.add_child(lines)
	_text = UiTheme.label("", roundi(18 * _s), UiTheme.OUTLINE, true)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_text)
	_tap = UiTheme.label(TAP_TEXT, roundi(UiTheme.TYPE_LABEL * _s), UiTheme.OUTLINE)
	_tap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_tap)
	_bubble.draw.connect(_draw_arrow)
	_hide()


## The way out works through the tour.
func _has_point(point: Vector2) -> bool:
	return not (spot_provider.is_valid() and spot_provider.call("leave").has_point(global_position + point))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		if Time.get_ticks_msec() - _shown_at >= TAP_GUARD_MS:
			go_on()


## The next line of the tour, or the first move after the last one.
func go_on() -> void:
	if not is_touring():
		return
	_toured += 1
	_show(TOUR[_toured] if _toured < TOUR.size() else TAKE_COINS)


## True while a line waits for a tap, and the table takes none.
func is_touring() -> bool:
	return visible and _toured < TOUR.size()


## Lets a carried share be seen on its way past the bubble.
func set_carrying(on: bool) -> void:
	_bubble.self_modulate.a = CARRIED_ALPHA if on else 1.0
	_text.modulate.a = CARRIED_ALPHA if on else 1.0


## Which of my turns this view is (1 for the first), or 0 when it is not
## my turn.
func my_turn(view: Dictionary) -> int:
	if view.get("you") == null or view.get("phase") == "ended" or int(view.get("active", -1)) != int(view["you"]):
		return 0
	var turn := int(view.get("turn", 1))
	if _first_turn < 0:
		_first_turn = turn
	return floori(float(turn - _first_turn) / maxi(1, view.get("seats", []).size())) + 1


## The coached move on the learner's first turns, or {} for free play.
## "take" is "supply" or "market_coins", "play" is "portfolio" or "market",
## "company" the only one it may be done with, "hint" the line in the prompt.
func restriction(view: Dictionary) -> Dictionary:
	var turn := my_turn(view)
	if turn < 1 or turn > COACHED_TURNS:
		return {}
	var out: Dictionary
	if view.get("phase") == "take":
		out = {"take": "market_coins", "company": KEEP_COMPANY, "hint": "Shares in the Market are free to take."} if turn == 1 \
				else {"take": "supply", "hint": "Drawing puts a coin on each Market share, but not on companies you lead."}
	else:
		out = {"play": "portfolio", "company": KEEP_COMPANY, "hint": "Your Portfolio decides who leads a company."} if turn == 1 \
				else {"play": "market", "company": SELL_COMPANY, "hint": "You don't lead Foods, so holding it costs you at the end."}
	# WHY: a coached move the rules refuse would leave nothing to do.
	return out if _can(view, out) else {}


static func _can(view: Dictionary, move: Dictionary) -> bool:
	var ids := {}
	for slot in view.get("market", []):
		ids[int(slot["card"]["id"])] = int(slot["card"]["company"])
	for card in view["seats"][int(view["you"])].get("hand", []):
		ids[int(card["id"])] = int(card["company"])
	var type: String = {"supply": "take_supply", "market_coins": "take_market", "portfolio": "play_portfolio", "market": "play_market"}[move.get("take", move.get("play"))]
	for a in view.get("legal", []):
		if a.get("type") == type and (not move.has("company") or ids.get(int(a.get("cardId", -1)), -1) == int(move["company"])):
			return true
	return false


## Whether a hand share of a company you do not lead may be sold now.
static func can_sell_spare(view: Dictionary) -> bool:
	var me: Dictionary = view["seats"][int(view["you"])]
	var led := Companies.tokens_of(me)
	var spare: Array = me.get("hand", []).filter(func(c: Dictionary) -> bool: return not led.has(int(c["company"]))).map(func(c: Dictionary) -> int: return int(c["id"]))
	return view.get("legal", []).any(func(a: Dictionary) -> bool: return a.get("type") == "play_market" and int(a.get("cardId", -1)) in spare)


## Called by the table with every view, after its events have played.
func on_view(view: Dictionary) -> void:
	var turn := my_turn(view)
	if turn == 0:
		# A line about what a bot just did stays until the next move.
		if view.get("phase") == "ended" or not _step.get("passing", false):
			_hide()
		return
	var take: bool = view.get("phase") == "take"
	match turn:
		1:
			if not take:
				_show(KEEP)
			else:
				_show(TOUR[_toured] if _toured < TOUR.size() else TAKE_COINS)
		2:
			_show(DRAW if take else SELL)
		_:
			_show(LAST_TAKE if take else LAST_PLAY if can_sell_spare(view) else LAST_KEEP)


## Called by the table with each event batch, before it plays.
func on_events(events: Array, view: Dictionary) -> void:
	_hide()
	var me := int(view.get("you", -1)) if view.get("you") != null else -1
	var seats: Array = view.get("seats", [])
	for e in events:
		var seat := int(e.get("seat", -1))
		if String(e.get("type", "")) == "token_moved" and int(e.get("to", -1)) == me:
			_pass_by("new_lead", "portfolio", "Now you lead %s too!" % Companies.short_name_of(int(e.get("company", 0))))
		elif String(e.get("type", "")) == "took_supply" and seat != me and int(e.get("cost", 0)) > 0 and seat < seats.size():
			_pass_by("bot_paid", "market", "%s pays the Market to draw" % SeatView.short_name(seats[seat], 12))


## A line about something that just happened: shown once, with no tap.
func _pass_by(id: String, spot: String, text: String) -> void:
	if not seen.has(id):
		_show({"id": id, "spot": spot, "text": text, "passing": true})


func _hide() -> void:
	_step = {}
	visible = false


func _show(step: Dictionary) -> void:
	# The same line again is a resize or a second view: it only finds its
	# place again.
	var fresh: bool = not visible or _step.get("id") != step["id"]
	_step = step
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP if is_touring() else Control.MOUSE_FILTER_IGNORE
	if fresh and step["id"] == TAKE_COINS["id"]:
		# The second half of a double tap on the tour must not make the move
		# this line is about to explain.
		mouse_filter = Control.MOUSE_FILTER_STOP
		get_tree().create_timer(TAP_GUARD_MS / 1000.0).timeout.connect(func() -> void:
			if not is_touring():
				mouse_filter = Control.MOUSE_FILTER_IGNORE)
	_text.text = step["text"]
	_tap.visible = is_touring()
	set_carrying(false)
	_spot = spot_provider.call(step["spot"]) if step["spot"] != "" and spot_provider.is_valid() else Rect2()
	_place()
	queue_redraw()
	if not fresh:
		return
	_shown_at = Time.get_ticks_msec()
	seen[step["id"]] = true
	step_shown.emit(step["id"])
	if _tween != null:
		_tween.kill()
	_bubble.modulate.a = 0.0
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT)
	_tween.tween_property(_bubble, "modulate:a", 1.0, 0.15)
	_bubble.scale = Vector2.ONE
	if not UiTheme.reduce_motion():
		_bubble.scale = Vector2.ONE * 0.94
		_tween.tween_property(_bubble, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_CUBIC)


## The bubble stands clear of its spot: under one in the far half of the
## table, over one in the near half. A line about the Market, the supply or
## no one spot stands in the Market's empty near half.
## WHY there: over the hand it hid the Portfolio, which says who leads, and
## under the supply it hid the Market share a draw puts a coin on.
func _place() -> void:
	var room := get_viewport_rect().size
	var gap := 18.0 * _s
	var edge := 12.0 * _s
	_bubble.size = Vector2.ZERO
	_bubble.size = _bubble.get_combined_minimum_size()
	var box := _bubble.size
	var at := _spot
	var y := 0.0
	_pointed = String(_step["spot"]) not in ["", "supply"]
	if String(_step["spot"]) in ["", "market", "supply"]:
		at = spot_provider.call("market") if spot_provider.is_valid() else Rect2(room / 2.0, Vector2.ZERO)
		_under = true
		y = at.end.y - box.y - 6.0 * _s
	else:
		_under = at.get_center().y < room.y * 0.45
		y = at.end.y + gap if _under else at.position.y - gap - box.y
	_bubble.position = Vector2(clampf(at.get_center().x - box.x / 2.0, edge, room.x - box.x - edge), clampf(y, edge, room.y - box.y - edge))
	# It grows out of what it points at.
	_bubble.pivot_offset = Vector2(clampf(at.get_center().x - _bubble.position.x, 0.0, box.x), 0.0 if _under else box.y)
	_bubble.queue_redraw()


## The arrow on the bubble's edge, towards the middle of the spot.
func _draw_arrow() -> void:
	if not _pointed:
		return
	var half := 10.0 * _s
	var x := clampf(_spot.get_center().x - _bubble.position.x, half + 16 * _s, _bubble.size.x - half - 16 * _s)
	var line := 2.0 * _s
	var base := line if _under else _bubble.size.y - line
	var tip := Vector2(x, -12.0 * _s if _under else _bubble.size.y + 12.0 * _s)
	_bubble.draw_colored_polygon(PackedVector2Array([Vector2(x - half, base), Vector2(x + half, base), tip]), UiTheme.GOLD)
	_bubble.draw_polyline(PackedVector2Array([Vector2(x - half, base), tip, Vector2(x + half, base)]), UiTheme.OUTLINE, line, true)


## A gold ring round the spot; while touring, the rest of the table dims.
func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var r := _spot.intersection(full)
	if is_touring():
		var dim := Color(UiTheme.NIGHT, 0.6)
		# Leave stays lit: it is the one thing that still works.
		var out: Rect2 = spot_provider.call("leave") if spot_provider.is_valid() else Rect2()
		draw_rect(Rect2(0, 0, size.x, out.position.y), dim)
		draw_rect(Rect2(0, out.position.y, out.position.x, out.size.y), dim)
		draw_rect(Rect2(out.end.x, out.position.y, size.x - out.end.x, out.size.y), dim)
		draw_rect(Rect2(0, out.end.y, size.x, r.position.y - out.end.y), dim)
		draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), dim)
		draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), dim)
		draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), dim)
		_dim_corners(r, 14.0 * _s, dim)
	if r.size == Vector2.ZERO:
		return
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = UiTheme.GOLD
	ring.set_border_width_all(roundi(4 * _s))
	ring.set_corner_radius_all(roundi(14 * _s))
	ring.anti_aliasing = true
	draw_style_box(ring, r)


## Rounds the corners of the hole in the dimming, to match the ring.
func _dim_corners(r: Rect2, radius: float, dim: Color) -> void:
	for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var at := Vector2(r.position.x if dir.x > 0 else r.end.x, r.position.y if dir.y > 0 else r.end.y)
		var patch := PackedVector2Array([at])
		for i in 9:
			var a := PI / 2.0 * i / 8.0
			patch.append(at + dir * radius * (Vector2.ONE - Vector2(cos(a), sin(a))))
		draw_colored_polygon(patch, dim)
