class_name HandDrag
extends Node
## Dragging a share from your hand to your Portfolio or the Market. The card
## leaves the hand, shrinks a little so the felt shows round it, and rides
## just above the finger. The zones it may go to light up; the one it is over
## turns gold, the shares there make room, and a pale copy of the card lies
## where it will land. Letting go there plays it; anywhere else puts it back.
##
## The card stays a child of the hand (see watch): a control that changes
## parent loses the finger.

## Size of the carried card, as a card scale on the felt (hand 0.9,
## Market 0.5).
const CARRIED_CARD := 0.62
## The carried card's centre above the finger, dp, so you see the card.
const ABOVE_FINGER := 30.0
const PICK_UP_TIME := 0.14
const RETURN_TIME := 0.22
const MAKE_ROOM_TIME := 0.18
const SETTLE_TIME := 0.14
## Finger travel before any zone can take the card, dp. WHY: the hand stands
## right under the Portfolio, and a slip of the finger must not play a share.
const MIN_TRAVEL := 30.0
## Room round a zone that still counts as over it, dp, and how much further
## a card must go to leave the zone it is in, so it never flickers.
const REACH := 8.0
const STICK := 8.0
## The Market also takes cards held over the Supply, up to here, dp.
const MARKET_ABOVE := 70.0
const PORTFOLIO := "portfolio"
const MARKET := "market"

## The card under the finger, or null.
var card: CardView
## The card let go over a zone and sent to the server, until it answers.
var dropped: CardView
## Zone the card is over and may be played to ("" for none).
var zone := ""
## Zone the card is over but may not go to (a company you just took).
var refusing := ""
# WHY untyped: naming the table's class here would load it in a circle.
var _table
var _dropped_zone := ""
var _finger := Vector2.ZERO
var _from := Vector2.ZERO
## The card as it was picked up: its centre from the finger, scale and tilt.
var _start_offset := Vector2.ZERO
var _start_scale := 1.0
var _start_tilt := 0.0
## 0 as the card leaves the hand, 1 once it rides above the finger.
var _picked := 0.0
var _pick_tween: Tween
var _landing: CardView


func _init(table) -> void:
	_table = table


func watch(cv: CardView) -> void:
	cv.drag_started.connect(_on_started)
	cv.drag_moved.connect(_on_moved)
	cv.drag_ended.connect(_on_ended)


## Whether your share `card_id` already lies where the server now plays it.
func settled(card_id: int, to_market: bool) -> bool:
	return dropped != null and dropped.card_id == card_id and (_dropped_zone == MARKET) == to_market


## A new render replaced everything on the felt and in the hand. `keep` is
## the card still under the finger, or null.
func reset(keep: CardView) -> void:
	card = keep
	dropped = null
	zone = ""
	refusing = ""
	_table._board.hot = ""
	_drop_landing()


## The hand is about to change by itself (the server played a share).
func stop() -> void:
	var was := card
	reset(null)
	if was != null:
		was.dragging = false
		was.z_index = 0


## Puts the prompt and the zones back after a render under a carried card.
func refresh() -> void:
	for cv: CardView in _table._hand_cards:
		cv.highlight = false
	_table._board.glow = _allowed_zones()
	_place()
	_say()


## Glides `cv` to its place as card i of `count` in the hand.
func send_back(cv: CardView, i: int, count: int) -> void:
	cv.z_index = 2
	var slot: Dictionary = _table._hand_slot(i, count)
	cv.return_to(slot["pos"], slot["rot"], _table._hand_scale, _time(RETURN_TIME))


func _on_started(cv: CardView, at: Vector2) -> void:
	if card != null or dropped != null:
		cv.dragging = false
		return
	# A choice made by tapping gives way to the drag.
	_table._on_cancel_pressed()
	cv._stop_tweens()
	card = cv
	_from = at
	_finger = at
	_start_offset = _table._center_of(cv) - at
	_start_scale = cv.scale.x
	_start_tilt = cv.rotation
	cv.z_index = 2
	_picked = 0.0
	if _pick_tween != null:
		_pick_tween.kill()
	_pick_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_pick_tween.tween_method(func(t: float) -> void:
		_picked = t
		_place(), 0.0, 1.0, _time(PICK_UP_TIME))
	Sfx.tick()
	refresh()


func _on_moved(cv: CardView, at: Vector2) -> void:
	if cv != card:
		return
	_finger = at
	_place()


## Plays the card to the zone that is lit under it, or puts it back.
## WHY no flick towards a zone: a share played by mistake cannot be taken
## back, so only what the table shows as the landing spot is played.
func _on_ended(cv: CardView, let_go: bool) -> void:
	if cv != card:
		return
	var to := zone
	card = null
	if _pick_tween != null:
		_pick_tween.kill()
	if not let_go or to == "":
		_set_zone("", "")
		_put_back(cv)
		return
	_drop_onto(cv, to)


func _put_back(cv: CardView) -> void:
	send_back(cv, _table._hand_cards.find(cv), _table._hand_cards.size())
	for other: CardView in _table._hand_cards:
		other.highlight = other.selectable
	_table._update_prompt()


## The card settles into its place at once and the hand closes up; the
## server's answer then finds everything where it belongs.
func _drop_onto(cv: CardView, to: String) -> void:
	dropped = cv
	_dropped_zone = to
	var spot := _landing_spot(cv, to)
	_drop_landing()
	_table._board.hot = ""
	_table._board.glow = {}
	zone = ""
	var k: float = _table._felt_scale(spot["at"], spot["card"])
	var center: Vector2 = _table._board.get_global_transform() * _table._board.project(spot["at"])
	cv.slide_to(_position_for(cv, center, k, 0.0), 0.0, k, _time(SETTLE_TIME))
	var rest: Array = _table._hand_cards.filter(func(o: CardView) -> bool: return o != cv)
	for i in rest.size():
		var slot: Dictionary = _table._hand_slot(i, rest.size())
		rest[i].slide_to(slot["pos"], slot["rot"], _table._hand_scale, _time(_table.CLOSE_UP_TIME))
	var who := Companies.name_of(cv.company)
	_table._prompt.text = "Selling %s to the Market…" % who if to == MARKET else "Keeping %s in your Portfolio…" % who
	_table._play_card(cv.card_id, to == MARKET)


# ---------------------------------------------------------------------------
# While carried
# ---------------------------------------------------------------------------

## Puts the card at the finger and lights the zone it is over.
func _place() -> void:
	if card == null:
		return
	var k := lerpf(_start_scale, CARRIED_CARD * _table._s * 100.0 / CardView.W, _picked)
	var tilt := lerpf(_start_tilt, 0.0, _picked)
	var center := _finger + _start_offset.lerp(Vector2(0, -ABOVE_FINGER * _table._s), _picked)
	card.scale = Vector2.ONE * k
	card.rotation = tilt
	card.position = _position_for(card, center, k, tilt)
	var over := _zone_at(_finger + Vector2(0, -ABOVE_FINGER * _table._s))
	if over != "" and not _allowed_zones().has(over):
		_set_zone("", over)
	else:
		_set_zone(over, "")


## `position` that puts the card's centre at `center` on screen: hand cards
## scale and tilt about their bottom centre.
func _position_for(cv: CardView, center: Vector2, k: float, tilt: float) -> Vector2:
	var at: Vector2 = _table._hand_layer.get_global_transform().affine_inverse() * center
	var half := Vector2(CardView.W, CardView.H) / 2.0
	return at - cv.pivot_offset - ((half - cv.pivot_offset) * k).rotated(tilt)


func _allowed_zones() -> Dictionary:
	var out := {}
	if card != null:
		if _table._allowed("play_portfolio", card.card_id):
			out[PORTFOLIO] = true
		if _table._allowed("play_market", card.card_id):
			out[MARKET] = true
	return out


func _zone_at(at: Vector2) -> String:
	var s: float = _table._s
	if _finger.distance_to(_from) < MIN_TRAVEL * s:
		return ""
	var current := zone if zone != "" else refusing
	# The zone it is in first, a little larger; the others as drawn.
	for z: String in ([current] if current != "" else []) + [PORTFOLIO, MARKET]:
		if _reach(z).grow(STICK * s if z == current else 0.0).has_point(at):
			return z
	return ""


## Where on screen a card counts as over zone `z`.
func _reach(z: String) -> Rect2:
	var board: TableBoard = _table._board
	var s: float = _table._s
	var rect := board.get_global_transform() * board.zone_rect(TableBoard.ZONE_MARKET if z == MARKET else TableBoard.ZONE_PORTFOLIO)
	if z == MARKET:
		return rect.grow_individual(REACH * s, MARKET_ABOVE * s, REACH * s, 0.0)
	return rect.grow_individual(REACH * s, 0.0, REACH * s, REACH * s)


func _set_zone(to: String, no: String) -> void:
	if to == zone and no == refusing:
		return
	var left := zone
	zone = to
	refusing = no
	_table._board.hot = to
	_drop_landing()
	if left != "" and left != to:
		_make_room(left, false)
	if to != "":
		Sfx.tick()
		_make_room(to, true)
		_show_landing(to)
	_say()


## The shares in zone `z` part for the carried card, or close up again.
func _make_room(z: String, open: bool) -> void:
	var secs := _time(MAKE_ROOM_TIME)
	if z == MARKET:
		_table._slide_market(_market_with(card if open else null), secs)
	else:
		_table._slide_stacks(_stacks_with(card if open else null), secs)


func _market_with(extra: CardView) -> Array:
	var ids: Array = []
	for slot in _table.view.get("market", []):
		ids.append(int(slot["card"]["id"]))
	if extra != null:
		ids.append(extra.card_id)
	return ids


## Your Portfolio's stacks with the carried card added on top of its own.
func _stacks_with(extra: CardView) -> Array:
	var kept: Array = _table.view["seats"][_table._my_seat].get("portfolio", []).duplicate()
	if extra != null:
		kept.append({"id": extra.card_id, "company": extra.company})
	return _table._portfolio_groups({"portfolio": kept})


## Where `cv` would lie in zone `z`: "at" (dp from the felt's centre) and
## "card" (its design scale there).
func _landing_spot(cv: CardView, z: String) -> Dictionary:
	if z == MARKET:
		var n := _market_with(cv).size()
		return {"at": _table._market_pos(n - 1, n), "card": _table.MARKET_CARD}
	var groups := _stacks_with(cv)
	for gi in groups.size():
		var j: int = groups[gi][1].find(cv.card_id)
		if j >= 0:
			return {"at": _table._portfolio_pos(gi, groups.size(), j), "card": _table.PORTFOLIO_CARD}
	return {"at": TableBoard.zone_center(TableBoard.ZONE_PORTFOLIO), "card": _table.PORTFOLIO_CARD}


## A pale, ringed copy of the card where it will land.
func _show_landing(z: String) -> void:
	_landing = CardView.new()
	_landing.setup(card.card_id, card.company)
	_landing.selectable = false
	_landing.highlight = true
	_landing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_landing.modulate.a = 0.0
	_table._board.add_child(_landing)
	var spot := _landing_spot(card, z)
	_table._place_on_felt(_landing, spot["at"], spot["card"])
	_landing.create_tween().tween_property(_landing, "modulate:a", 0.7, 0.12)


func _drop_landing() -> void:
	if _landing != null:
		_landing.queue_free()
	_landing = null


## The prompt says what letting go would do.
func _say() -> void:
	if card == null:
		return
	var who := Companies.name_of(card.company)
	var zones := _allowed_zones()
	var hint := String(_table._restriction.get("hint", ""))
	var text := ""
	if zone == PORTFOLIO:
		text = "Let go to keep %s in your Portfolio." % who
	elif zone == MARKET:
		text = "Let go to sell %s to the Market." % who
	elif hint != "":
		text = hint
	elif refusing == MARKET:
		text = "You took %s from the Market, so you can't sell it back this turn." % who
	elif zones.has(MARKET) and zones.has(PORTFOLIO):
		text = "Drop %s on your Portfolio to keep it, or on the Market to sell it." % who
	else:
		text = "Drop %s on your Portfolio to keep it." % who
	_table._prompt.text = text


## No travel for players who asked for less motion; the drag itself stays,
## since the finger makes it.
func _time(seconds: float) -> float:
	return 0.0 if UiTheme.reduce_motion() else seconds
