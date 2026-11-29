## Supply-draw coins fly only onto the Market shares that took one: never a
## share whose regulator token the drawing seat holds, always one blocked
## only for the viewer. Covers the server's `paid` list and the fallback
## for an older server without it.
## Run: godot --headless --path client --script res://tests/coin_targets.gd
extends SceneTree
const SPY := "res://tests/coin_spy_table.gd"
var fails := 0
var shot_dir := ""

func _init() -> void:
	_run.call_deferred()

func _view() -> Dictionary:
	var seats := []
	for i in 5:
		seats.append({"id": str(i), "name": "P%d" % i, "isBot": false, "connected": true, "handCount": 3,
			"portfolio": [], "bronze": 10, "gold": 0, "tokens": []})
	seats[0]["hand"] = [{"id": 1, "company": 0}, {"id": 2, "company": 3}]
	return {"you": 0, "seats": seats,
		"market": [{"card": {"id": 20, "company": 1}, "coins": 2}, {"card": {"id": 21, "company": 5}, "coins": 0}, {"card": {"id": 22, "company": 2}, "coins": 3}],
		"supplyCount": 14, "removedCount": 5, "active": 1, "phase": "take", "turn": 11,
		"tookCompany": null, "tokens": [2, null, 1, null, 3, 0], "seq": 20, "deadline": 0,
		"drawCost": null, "legal": [], "result": null}

# Plays `events` from view v0 to v1 and returns the market card ids the coins went to.
func _play(name: String, v0: Dictionary, events: Array, v1: Dictionary, shot := false) -> Array:
	var table = load("res://scenes/table.tscn").instantiate()
	table.set_script(load(SPY))
	root.add_child(table)
	await process_frame
	table._on_view(v0)
	for i in 10:
		await process_frame
	table.recording = true
	table._on_events(21, events)
	table._on_view(v1)
	if shot:
		# mid-flight of the coin throw
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		print("shot err=", img.save_png(shot_dir + "/" + name + ".png"))
	var t := 0
	while table._animating and t < 600:
		await process_frame
		t += 1
	for i in 10:
		await process_frame
	await create_timer(0.6).timeout
	# Ground truth: the coin badges of the Market cards after the final render.
	var centers := {}
	for cv in table._market_row.get_children():
		if cv is CardView and cv.visible:
			centers[cv.card_id] = cv.coin_spot()
	var supply: Vector2 = table._center_of(table._supply_pile)
	var hits := []
	for c in table.coin_log:
		var best = null
		var bd := 1e9
		for id in centers:
			var dd: float = c["to"].distance_to(centers[id])
			if dd < bd:
				bd = dd
				best = id
		if bd > 6.0:
			hits.append("?%s(d=%.1f,supply_d=%.1f)" % [str(c["to"]), bd, c["to"].distance_to(supply)])
		else:
			hits.append(best)
	table.queue_free()
	await process_frame
	return hits

func _check(name: String, got: Array, want: Array) -> void:
	var g := got.duplicate(); g.sort()
	var w := want.duplicate(); w.sort()
	var ok := str(g) == str(w)
	if not ok:
		fails += 1
	print("%s %s  coins->%s  want %s" % ["PASS" if ok else "FAIL", name, str(got), str(want)])

func _after_draw(v0: Dictionary, drawer: int, extra_market := []) -> Dictionary:
	var v1 := v0.duplicate(true)
	v1["market"].append_array(extra_market)
	v1["active"] = drawer
	v1["phase"] = "play"
	v1["supplyCount"] = 13
	return v1

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	shot_dir = args[0] if args.size() > 0 else ""
	root.get_window().size = Vector2i(720, 1280)
	await process_frame
	var v0 := _view()
	# tokens: co0->seat2, co2->seat1, co4->seat3, co5->seat0 (viewer)
	# market: 20(co1) 21(co5) 22(co2)

	# (a) seat 1 draws; holds co2 token -> no coin to 22
	var ev := [{"type": "took_supply", "seat": 1, "cost": 2, "paid": [20.0, 21.0]}]
	_check("a  seat1 draws, paid given", await _play("a_paid", v0, ev, _after_draw(v0, 1), shot_dir != ""), [20, 21])
	ev = [{"type": "took_supply", "seat": 1, "cost": 2}]
	_check("a  seat1 draws, fallback", await _play("a_fb", v0, ev, _after_draw(v0, 1)), [20, 21])
	# (a') viewer draws; holds co5 -> no coin to 21
	var v0b := v0.duplicate(true); v0b["active"] = 0
	ev = [{"type": "took_supply", "seat": 0, "cost": 2, "paid": [20, 22]}]
	_check("a' viewer draws, paid given", await _play("a2", v0b, ev, _after_draw(v0b, 0)), [20, 22])
	ev = [{"type": "took_supply", "seat": 0, "cost": 2}]
	_check("a' viewer draws, fallback", await _play("a2fb", v0b, ev, _after_draw(v0b, 0)), [20, 22])
	# (b) viewer holds co5, seat 3 draws (holds co4, not in market) -> coin to all 3 incl 21
	ev = [{"type": "took_supply", "seat": 3, "cost": 3, "paid": [20, 21, 22]}]
	_check("b  other seat draws, paid given", await _play("b", v0, ev, _after_draw(v0, 3)), [20, 21, 22])
	ev = [{"type": "took_supply", "seat": 3, "cost": 3}]
	_check("b  other seat draws, fallback", await _play("bfb", v0, ev, _after_draw(v0, 3)), [20, 21, 22])
	# (c) seat 4 sells 30 (co3) to market, then seat 1 draws
	var sold := [{"card": {"id": 30, "company": 3}, "coins": 1}]
	ev = [{"type": "played", "seat": 4, "card": {"id": 30, "company": 3}, "to": "market"},
		{"type": "took_supply", "seat": 1, "cost": 3, "paid": [20, 21, 30]}]
	_check("c  sold then draw, paid given", await _play("c", v0, ev, _after_draw(v0, 1, sold)), [20, 21, 30])
	ev = [{"type": "played", "seat": 4, "card": {"id": 30, "company": 3}, "to": "market"},
		{"type": "took_supply", "seat": 1, "cost": 3}]
	_check("c  sold then draw, fallback", await _play("cfb", v0, ev, _after_draw(v0, 1, sold)), [20, 21, 30])
	# (c2) sold share of co2 (token held by drawer seat1), fallback -> excluded
	var sold2 := [{"card": {"id": 31, "company": 2}, "coins": 0}]
	ev = [{"type": "played", "seat": 4, "card": {"id": 31, "company": 2}, "to": "market"},
		{"type": "took_supply", "seat": 1, "cost": 2}]
	_check("c2 sold blocked share then draw, fallback", await _play("c2", v0, ev, _after_draw(v0, 1, sold2)), [20, 21])
	# (d) token for co1 moves to seat 1 earlier in batch, then seat 1 draws (fallback) -> skip 20 and 22
	ev = [{"type": "token_moved", "company": 1, "from": null, "to": 1},
		{"type": "took_supply", "seat": 1, "cost": 1}]
	var v1d := _after_draw(v0, 1); v1d["tokens"][1] = 1
	_check("d  token_moved then draw, fallback", await _play("d", v0, ev, v1d), [21])
	# (d2) token for co2 moves away from seat 1 to seat 0 -> seat1 now pays 22, viewer-blocked doesn't matter
	ev = [{"type": "token_moved", "company": 2, "from": 1, "to": 0},
		{"type": "took_supply", "seat": 1, "cost": 3}]
	var v1d2 := _after_draw(v0, 1); v1d2["tokens"][2] = 0
	_check("d2 token moved away then draw, fallback", await _play("d2", v0, ev, v1d2), [20, 21, 22])
	await _no_overcount(v0)
	print("COIN TEST ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit(fails)


## Two draws queued while the first still animates: the second batch plays on
## a render of the newest view, whose badges already hold both coins. The
## count shown must go 2, 3, 4 and never past the view's count.
func _no_overcount(v0: Dictionary) -> void:
	var table = load("res://scenes/table.tscn").instantiate()
	table.set_script(load(SPY))
	root.add_child(table)
	await process_frame
	table._on_view(v0)
	for i in 10:
		await process_frame
	var v1 := _after_draw(v0, 1)
	v1["market"][0]["coins"] = 3
	table._on_events(21, [{"type": "took_supply", "seat": 1, "cost": 2, "paid": [20, 21]}])
	table._on_view(v1)
	var v2 := v1.duplicate(true)
	v2["market"][0]["coins"] = 4
	v2["active"] = 2
	v2["phase"] = "play"
	await process_frame
	table._on_events(22, [{"type": "took_supply", "seat": 2, "cost": 2, "paid": [20, 21]}])
	table._on_view(v2)
	var most := 0
	var t := 0
	while t < 400:
		for cv in table._market_row.get_children():
			if cv is CardView and cv.visible and cv.card_id == 20:
				most = maxi(most, cv.coins)
		if not table._animating and t > 20:
			break
		await process_frame
		t += 1
	_check("no overcount across queued draws", [most], [4])
	table.queue_free()
	await process_frame
