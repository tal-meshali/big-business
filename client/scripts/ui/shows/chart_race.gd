extends IdeaShow
## Stocks: every holder rides their own line on the chart; one breaks out.


func _init() -> void:
	words = {"intro": ["CHART", "RACE"], "passed": "ALL-TIME HIGH!", "tied": "FLAT MARKET!"}
	sounds = ["whoosh", "spark"]
	wipe = "slabs"
	wipe_color = Color("#0E3B43")
	plaque = "TOP PERFORMER"


func _place() -> void:
	sky([Color("#0B2530"), Color("#0F4C5C")])
	for i in 11:
		g.draw_line(Vector2(0, at(0, -0.3).y + i * hh(0.13)), Vector2(size.x, at(0, -0.3).y + i * hh(0.13)), Color(0.5, 1, 0.9, 0.12), 1.5 * s)
		g.draw_line(Vector2(u(i * 0.1), 0), Vector2(u(i * 0.1), size.y), Color(0.5, 1, 0.9, 0.08), 1.5 * s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 14:
		var up := rng.randf() < 0.6
		var x := u(0.03 + i * 0.072)
		var y := at(0, rng.randf_range(0.3, 0.85)).y
		var c := Color("#2BD98A") if up else Color("#FF6B6B")
		var tall := hh(rng.randf_range(0.05, 0.16))
		g.draw_line(Vector2(x, y - tall), Vector2(x, y + tall), Color(c, 0.3), 2.0 * s)
		g.draw_rect(Rect2(x - u(0.018), y - tall * 0.6, u(0.036), tall * 1.2), Color(c, 0.3))


func _item() -> void:
	var all := []
	for i in n:
		all.append([i, sh["side"][i]["votes"], sh["side"][i]["seat"]])
	if who >= 0:
		all.append([-1, sh["votes"], who])
	var many := all.size()
	var h := minf(hh(0.21), u(1.15 / maxi(many, 1)))
	var tips := []
	# All the lines first, so that none crosses a player.
	for j in many:
		var i: int = all[j][0]
		var grow := out(ramp(VOTE_AT, hit - 0.1))
		var x := col(j, many, 0.47, 0.86)
		var y := lerpf(1.0, 0.98 - 0.5 * float(all[j][1]) / maxf(sh["most"], 3.0), grow)
		if i < 0:
			y -= 0.14 * back(clampf(since / 0.35, 0.0, 1.0))
		elif who >= 0 and since > 0.0:
			y += 0.05 * out(clampf(since / 0.3, 0.0, 1.0))
		var tip := at(x, y)
		var c := _suit_color(all[j][2])
		var pts := PackedVector2Array()
		for k in 9:
			var f := k / 8.0
			var wob := (sin(k * 2.4 + j * 1.7) * 0.035) * (1.0 - f)
			pts.append(at(lerpf(x - 0.42, x, f), lerpf(1.02, y, pow(f, 1.5)) + wob))
		g.draw_polyline(pts, UiTheme.OUTLINE, 11.0 * s, true)
		g.draw_polyline(pts, c.lightened(0.15), 7.0 * s, true)
		tips.append(tip)
	for j in many:
		var i: int = all[j][0]
		var tip: Vector2 = tips[j]
		if i < 0:
			if kind == "passed" and since > 0.0:
				burst(tip, u(0.42), Color("#6BF08E"))
				pg([tip + Vector2(u(0.09), hh(0.02)), tip + Vector2(u(0.155), hh(0.02)), tip + Vector2(u(0.122), -hh(0.05))], Color("#2BD98A"))
			boss(tip, h * 1.1)
		else:
			holder(i, tip, h)


func _land(k: int, _total: int) -> Vector2:
	return _boss_foot + Vector2(-_boss_h * 0.62 - (k / 5) * 24.0 * s, -(k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for i in 5:
		bx(Rect2(u(0.02 + i * 0.195), desk + absf(i - 2) * 34.0 * s, u(0.185), size.y), Color("#2BD98A") if i != 1 else Color("#FF6B6B"), 4.0, 2.5)
	_draw_plaque(desk, plaque)
