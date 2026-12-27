extends IdeaShow
## Down the mine: the blast opens a seam of gold for the majority.


func _init() -> void:
	words = {"intro": ["GOLD", "MINE"], "passed": "STRUCK GOLD!", "tied": "JUST ROCKS!"}
	sounds = ["tick", "boom"]
	wipe = "iris"
	wipe_color = Color("#1C120E")
	plaque = "OWNS THE MINE"


func _place() -> void:
	sky([Color("#3B2417"), Color("#5E3A22"), Color("#3B2417")])
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 60:
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		_ellipse(p, Vector2(rng.randf_range(10, 34), rng.randf_range(7, 20)) * s, Color("#6F4629" if i % 2 else "#4A2C1A"))
	# Two galleries.
	for q in [[0.0, 0.42], [0.58, 0.46]]:
		bx(Rect2(-20, at(0, q[0]).y, size.x + 40, hh(q[1])), Color("#23150F"), 30.0, 3.0)
	for y in [0.42, 1.02]:
		g.draw_rect(Rect2(-20, at(0, y).y, size.x + 40, hh(0.02)), Color("#8A5A34"))
	for x in [0.03, 0.97]:
		ln(at(x, 0.0), at(x, 0.42), WOOD_DARK, 12.0)
		ln(at(x, 0.58), at(x, 1.02), WOOD_DARK, 12.0)
	ln(at(0.0, 0.01), at(1.0, 0.01), WOOD_DARK, 12.0)
	ln(at(0.0, 0.59), at(1.0, 0.59), WOOD_DARK, 12.0)
	for i in 9:
		pg([at(0.07 + i * 0.11, 0.42), at(0.1 + i * 0.11, 0.405), at(0.13 + i * 0.11, 0.42)], Color("#4A2C1A"), 0.0)


func _item() -> void:
	for x in [0.2, 0.8]:
		g.draw_circle(at(x, 0.66), u(0.16), Color(1, 0.8, 0.4, 0.12 + 0.02 * sin(now * 7.0)))
		ci(at(x, 0.64), 8.0 * s, Color("#FFE27A"))
	# The rock with the company in it.
	var rock := at(0.7, 0.23)
	var open := since > 0.0 and kind == "passed"
	burst(rock, u(0.6))
	if open:
		LobbyBackdrop.draw_rays(g, rock, u(0.42), now * 0.4, 10, 0.55)
		for i in 9:
			var a := TAU * i / 9.0
			var p := rock + Vector2(cos(a) * u(0.13), sin(a) * u(0.11))
			pg([p + Vector2(-u(0.05), u(0.03)), p + Vector2(-u(0.025), -u(0.045)), p + Vector2(u(0.03), -u(0.05)), p + Vector2(u(0.055), u(0.02))], UiTheme.GOLD if i % 2 else UiTheme.GOLD_PALE)
		lg(rock, u(0.11))
		spray(rock, [UiTheme.GOLD, Color("#8A7F78"), UiTheme.GOLD_PALE, Color("#6B625C")], 34)
	else:
		var shape := []
		for i in 11:
			var a := TAU * i / 11.0
			shape.append(rock + Vector2(cos(a), sin(a) * 0.95) * u(0.19 + 0.025 * (i % 3)))
		pg(shape, Color("#8A7F78"), 3.0)
		lg(rock, u(0.085))
		for q in [[-0.12, 0.09], [0.1, -0.11], [0.12, 0.08]]:
			ln(rock + Vector2(u(q[0]), u(q[1])), rock + Vector2(u(q[0] * 0.6), u(q[1] * 1.2)), Color("#6B625C"), 2.0, 0.0)
	if who >= 0:
		# The plunger that sets it off.
		var push := pow(ramp(hit - 0.15, hit), 2.0) * hh(0.05)
		var foot := at(0.22, 0.41)
		var top := at(0.42, 0.25) + Vector2(0, push)
		bx(Rect2(at(0.42, 0).x - u(0.055), at(0, 0.33).y, u(0.11), hh(0.085)), Color("#D6263A"), 3.0)
		ln(top, at(0.42, 0.33), Color("#DDE6EE"), 5.0)
		ln(top - Vector2(u(0.05), 0), top + Vector2(u(0.05), 0), WOOD_LIGHT, 7.0)
		if not open:
			g.draw_polyline(PackedVector2Array([at(0.47, 0.4), at(0.55, 0.41), at(0.6, 0.36)]), Color("#FFE27A"), 3.0 * s)
		boss(foot, hh(0.33), true, true, {"grip": reach(foot, hh(0.33), top)})
	team()


func _land(k: int, _total: int) -> Vector2:
	return at(0.62 + (k / 5) * 0.07, 0.41) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for x in [0.24, 0.76]:
		wheel(Vector2(u(x), desk + 150.0 * s), u(0.11), 0.4, Color("#8D93A8"))
	for i in 12:
		CapitalChip.coin(g, Vector2(u(0.12 + i * 0.07), desk - 3.0 * s - (i % 3) * 7.0 * s), 15.0 * s, true)
	pg([Vector2(u(0.04), desk), Vector2(u(0.96), desk), Vector2(u(0.84), desk + 145.0 * s), Vector2(u(0.16), desk + 145.0 * s)], Color("#7B8494"), 3.0)
	_draw_plaque(desk, plaque)
