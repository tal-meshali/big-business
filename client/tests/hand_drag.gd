## Dragging a share from the hand (HandDrag): it follows the finger, the zone
## it is over lights up with a landing spot, letting go there plays it, and
## anywhere else puts it back. Taps and close-ups still work.
## Run: godot --headless --path client --fixed-fps 60 --script res://tests/hand_drag.gd
extends SceneTree
const SPY := "res://tests/drag_spy_table.gd"
var fails := 0
var table


func _init() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool, more = "") -> void:
	if not ok:
		fails += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", what, "" if ok else str(more)])


func _view(market := 3) -> Dictionary:
	var seats := []
	for i in 4:
		seats.append({"id": str(i), "name": "P%d" % i, "isBot": false, "connected": true, "handCount": 3,
			"portfolio": [], "bronze": 10, "gold": 0, "tokens": []})
	seats[0]["hand"] = [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}, {"id": 4, "company": 3}]
	seats[0]["portfolio"] = [{"id": 10, "company": 3}, {"id": 11, "company": 4}]
	var row := []
	for i in market:
		row.append({"card": {"id": 20 + i, "company": i % 6}, "coins": i % 3})
	# Card 3's company was just taken from the Market: it may only be kept.
	var legal := []
	for id in [1, 2, 3, 4]:
		legal.append({"type": "play_portfolio", "cardId": id})
		if id != 3:
			legal.append({"type": "play_market", "cardId": id})
	return {"you": 0, "seats": seats, "market": row, "supplyCount": 14, "removedCount": 5, "active": 0, "phase": "play",
		"turn": 11, "tookCompany": 5, "tokens": [null, null, null, null, null, null], "seq": 20, "deadline": 0,
		"drawCost": null, "legal": legal, "result": null}


func _open(v: Dictionary) -> void:
	if table != null:
		table.queue_free()
		await process_frame
	table = load("res://scenes/table.tscn").instantiate()
	table.set_script(load(SPY))
	root.add_child(table)
	await process_frame
	table._on_view(v)
	for i in 5:
		await process_frame


func _mouse(at: Vector2, down: bool, canceled := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.canceled = canceled
	ev.position = at
	ev.global_position = at
	root.push_input(ev)


func _move(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(ev)


func _card(id: int) -> CardView:
	for cv in table._hand_cards:
		if cv.card_id == id:
			return cv
	return null


func _grip(id: int) -> Vector2:
	return _card(id).get_global_transform() * Vector2(CardView.W * 0.3, CardView.H * 0.5)


## Finger position that holds a card's centre over zone `z`.
func _over(z: String) -> Vector2:
	var zone := TableBoard.ZONE_MARKET if z == "market" else TableBoard.ZONE_PORTFOLIO
	return table._board.zone_rect(zone).get_center() + Vector2(0, HandDrag.ABOVE_FINGER * table._s)


## Presses card `id` and moves the finger to `to` in steps.
func _carry(id: int, to: Vector2) -> void:
	var from := _grip(id)
	_mouse(from, true)
	await process_frame
	await _go(from, to)


func _go(from: Vector2, to: Vector2) -> void:
	for i in 12:
		_move(from.lerp(to, (i + 1) / 12.0))
		await process_frame
	await create_timer(0.25).timeout


func _at_rest() -> bool:
	for i in table._hand_cards.size():
		var slot: Dictionary = table._hand_slot(i, table._hand_cards.size())
		var cv: CardView = table._hand_cards[i]
		if cv.position.distance_to(slot["pos"]) > 0.5 or absf(cv.scale.x - table._hand_scale) > 0.01 or cv.z_index != 0 or not cv.highlight:
			return false
	return true


func _run() -> void:
	root.get_window().size = Vector2i(720, 1280)
	await process_frame
	for z in ["portfolio", "market"]:
		await _open(_view())
		await _carry(2, _over(z))
		var card := _card(2)
		_check("%s: the card rides over the finger" % z, table._center_of(card).distance_to(_over(z) - Vector2(0, HandDrag.ABOVE_FINGER * table._s)) < 1.0, table._center_of(card))
		_check("%s: the zone lights up" % z, table._board.hot == z and table._board.glow.size() == 2, table._board.hot)
		_check("%s: a landing spot shows" % z, table._drag._landing != null and table._prompt.text.begins_with("Let go to"), table._prompt.text)
		var landing: Vector2 = table._center_of(table._drag._landing)
		_mouse(_over(z), false)
		_check("%s: letting go plays it" % z, table.plays == [[2, z]], table.plays)
		await create_timer(0.3).timeout
		_check("%s: it lies on the landing spot" % z, table._center_of(card).distance_to(landing) < 1.0, [table._center_of(card), landing])
		_check("%s: nothing else can be picked up" % z, table._hand_cards.all(func(c: CardView) -> bool: return not c.draggable))
		# The server answers: the card stays where it is.
		var v1 := _view()
		v1["seats"][0]["hand"].remove_at(1)
		v1["legal"] = []
		v1["active"] = 1
		v1["phase"] = "take"
		if z == "market":
			v1["market"].append({"card": {"id": 2, "company": 3}, "coins": 0})
		else:
			v1["seats"][0]["portfolio"].append({"id": 2, "company": 3})
		table._on_events(21, [{"type": "played", "seat": 0, "card": {"id": 2, "company": 3}, "to": z}])
		table._on_view(v1)
		var far := 0.0
		while table._animating:
			if is_instance_valid(card):
				far = maxf(far, table._center_of(card).distance_to(landing))
			await process_frame
		_check("%s: it does not jump as the server answers" % z, far < 2.0, far)
		var layer = table._market_row if z == "market" else table._portfolio_layer
		var found: Array = layer.get_children().filter(func(c) -> bool: return c is CardView and c.card_id == 2)
		_check("%s: the new table shows it there" % z, found.size() == 1 and table._center_of(found[0]).distance_to(landing) < 1.0 and table._drag.dropped == null)

	# Let go over nothing, and back at the hand.
	await _open(_view())
	var start := _grip(4)
	await _carry(4, _over("market"))
	await _go(_over("market"), start)
	_check("back at the hand no zone is lit", table._board.hot == "" and table._drag._landing == null)
	_mouse(start, false)
	await create_timer(0.35).timeout
	_check("letting go there puts it back", table.plays.is_empty() and _at_rest() and table._selected_card == -1, table.plays)
	var slots: Array = table._market_row.get_children().map(func(c: CardView) -> int: return c.card_id)
	_check("the Market closed up", table._center_of(table._market_row.get_child(0)).distance_to(table._board.project(table._market_pos(0, slots.size()))) < 1.0)

	# A slip of the finger from the card's top edge plays nothing.
	var top := _card(2).get_global_transform() * Vector2(CardView.W * 0.4, 8.0)
	_mouse(top, true)
	await _go(top, top + Vector2(0, -20.0 * table._s))
	_mouse(top + Vector2(0, -20.0 * table._s), false)
	_check("a short slip plays nothing", table.plays.is_empty(), table.plays)
	await create_timer(0.35).timeout

	# Nor does a sweep along the hand from the card's top edge.
	top = _card(2).get_global_transform() * Vector2(CardView.W * 0.4, 4.0)
	_mouse(top, true)
	await _go(top, top + Vector2(80.0 * table._s, 0))
	_check("a sideways sweep lights nothing", table._board.hot == "", table._board.hot)
	_mouse(top + Vector2(80.0 * table._s, 0), false)
	await create_timer(0.35).timeout
	_check("and plays nothing", table.plays.is_empty() and _at_rest(), table.plays)

	# A tap from an unsteady finger selects the share.
	var tap := _grip(2)
	_mouse(tap, true)
	await _go(tap, tap + Vector2(16.0 * table._s, 0))
	_mouse(tap + Vector2(16.0 * table._s, 0), false)
	await create_timer(0.35).timeout
	var tapped := _card(2)
	_check("a sloppy tap selects", table._selected_card == 2 and tapped.selected and table._keep_button.visible
		and absf(tapped.position.y - (tapped._rest_y - CardView.LIFT)) < 0.5 and absf(tapped.scale.x - table._hand_scale) < 0.01)
	table._on_cancel_pressed()
	await create_timer(0.35).timeout

	# The company just taken cannot be sold back.
	await _carry(3, _over("market"))
	_check("a barred Market stays dark and says why", table._board.hot == "" and table._prompt.text.contains("can't sell it back"), table._prompt.text)
	_mouse(_over("market"), false)
	await create_timer(0.35).timeout
	_check("a barred drop goes back", table.plays.is_empty() and _at_rest())

	# A view lands while the card is carried, then the drag is cut off.
	await _carry(1, _over("market"))
	var carried := _card(1)
	table._on_view(_view(6))
	await process_frame
	_check("a new view leaves the card under the finger", _card(1) == carried and carried.dragging and table._board.hot == "market" and table._drag._landing != null)
	_move(_over("portfolio"))
	_check("and it still follows", table._board.hot == "portfolio")
	_mouse(_over("portfolio"), false, true)
	await create_timer(0.35).timeout
	_check("a cut-off drag plays nothing", table.plays.is_empty() and _at_rest())

	# Hold for the close-up, then drag.
	var at := _grip(1)
	_mouse(at, true)
	await create_timer(CardView.HOLD_SECONDS + 0.1).timeout
	_check("a hold shows the close-up", table._peek != null)
	await _go(at, _over("portfolio"))
	_check("moving on from a hold drags", table._peek == null and table._board.hot == "portfolio")
	_mouse(_over("portfolio"), false)
	_check("and plays", table.plays == [[1, "portfolio"]], table.plays)
	# A view that says nothing about the play leaves it waiting.
	var waiting := _card(1)
	table._on_view(_view())
	await create_timer(0.35).timeout
	_check("another view leaves the dropped card waiting", table._drag.dropped == waiting and _card(1) == waiting and table._drag._landing.visible
		and table._hand_cards.all(func(c: CardView) -> bool: return not c.draggable) and table._prompt.text.begins_with("Keeping"), table._prompt.text)
	# The server refuses: the card goes back and can be used again.
	table._on_error("Not now")
	await create_timer(0.35).timeout
	_check("a refused card goes back to the hand", _at_rest() and _card(1).draggable and table._drag.dropped == null)

	# The connection goes in mid-drag, and right after a drop.
	table.plays.clear()
	await _carry(2, _over("market"))
	table._show_reconnect("Connection lost. Reconnecting", false)
	_mouse(_over("market"), false)
	_check("no drop while reconnecting", table.plays.is_empty() and table._drag.dropped == null)
	table._reconnect_overlay.visible = false
	await create_timer(0.35).timeout
	await _carry(2, _over("market"))
	_mouse(_over("market"), false)
	table._on_reconnecting(1)
	table._reconnect_overlay.visible = false
	table._on_view(_view())
	await create_timer(0.35).timeout
	_check("a drop lost with the connection comes back", _at_rest() and table._drag.dropped == null)

	# The turn runs out in mid-drag: the server plays another card.
	await _carry(1, _over("market"))
	var v2 := _view()
	v2["seats"][0]["hand"].remove_at(3)
	v2["seats"][0]["portfolio"].append({"id": 4, "company": 3})
	v2["legal"] = []
	v2["active"] = 1
	v2["phase"] = "take"
	table.plays.clear()
	table._on_events(22, [{"type": "played", "seat": 0, "card": {"id": 4, "company": 3}, "to": "portfolio"}])
	table._on_view(v2)
	await process_frame
	_mouse(_over("market"), false)
	while table._animating:
		await process_frame
	_check("time up in mid-drag plays nothing more", table.plays.is_empty() and table._drag.card == null and table._hand_cards.size() == 3 and table._board.hot == "")

	# Time runs out just after a drop: the server plays another card, or this
	# one to the other zone. The dropped card stays in sight throughout.
	for other in [true, false]:
		await _open(_view())
		await _carry(2, _over("market"))
		_mouse(_over("market"), false)
		await create_timer(0.3).timeout
		var kept := _view()
		var id := 4 if other else 2
		kept["seats"][0]["hand"].remove_at(3 if other else 1)
		kept["seats"][0]["portfolio"].append({"id": id, "company": 3})
		kept["legal"] = []
		kept["active"] = 1
		kept["phase"] = "take"
		var late := _card(2)
		table._on_events(22, [{"type": "played", "seat": 0, "card": {"id": id, "company": 3}, "to": "portfolio"}])
		table._on_view(kept)
		var seen := true
		while table._animating:
			seen = seen and is_instance_valid(late) and late.is_visible_in_tree() and table._drag._landing == null
			await process_frame
		_check("a late drop stays in sight, %s" % ("another card played" if other else "kept instead"), seen)

	# A finger resting on a card that glides home does not drag it.
	await _open(_view())
	await _carry(2, _over("market"))
	_mouse(_over("market"), false, true)
	await process_frame
	var still: Vector2 = table._center_of(_card(2))
	_mouse(still, true)
	for i in 14:
		_move(still + Vector2(1.5, 0))
		await process_frame
	_mouse(still + Vector2(1.5, 0), false)
	_check("a still finger on a card gliding home plays nothing", table.plays.is_empty(), table.plays)

	# Your token stays on top of the share you keep.
	var tok := _view()
	tok["tokens"][3] = 0
	tok["seats"][0]["tokens"] = [3]
	await _open(tok)
	await _carry(2, _over("portfolio"))
	var chips: Array = table._portfolio_layer.get_children().filter(func(c) -> bool: return c.has_meta("company"))
	_check("the landing copy lies under your token", chips.size() == 1 and table._drag._landing.get_index() < chips[0].get_index())
	_mouse(_over("portfolio"), false, true)
	await create_timer(0.35).timeout

	# A tap still selects.
	await _open(_view())
	_mouse(_grip(2), true)
	await process_frame
	_mouse(_grip(2), false)
	await process_frame
	_check("a tap still selects", table._selected_card == 2 and table._keep_button.visible)
	table._on_keep_pressed()
	_check("Keep still plays", table.plays == [[2, "portfolio"]], table.plays)

	# Not your turn: nothing to pick up.
	var v3 := _view()
	v3["active"] = 1
	v3["legal"] = []
	await _open(v3)
	await _carry(2, _over("market"))
	_check("no drag out of turn", table._drag.card == null and table._board.hot == "")
	_mouse(_over("market"), false)
	_check("and nothing is sent", table.plays.is_empty())
	print("DRAG TEST ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit(fails)
