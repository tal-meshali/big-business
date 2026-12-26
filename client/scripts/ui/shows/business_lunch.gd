extends IdeaShow
## A business lunch: up goes the lid, and the others get the bill.


func _init() -> void:
	words = {"intro": ["BUSINESS", "LUNCH"], "passed": "LUNCH IS SERVED!", "tied": "KITCHEN CLOSED!"}
	sounds = ["tick", "bell"]
	wipe = "curtain"
	wipe_color = Color("#1F6E5C")
	plaque = "TABLE FOR ONE"


func _place() -> void:
	sky([Color("#1F5E50"), Color("#2F8570")])
	for i in 4:
		bx(Rect2(u(0.03 + i * 0.25), at(0, -0.1).y, u(0.19), hh(0.2)), Color("#174A40"), 6.0, 2.0)
	for x in [0.12, 0.88]:
		ln(Vector2(u(x), 0), at(x, 0.02), UiTheme.OUTLINE, 2.0)
		g.draw_circle(at(x, 0.08), u(0.17), Color(1, 0.9, 0.5, 0.13))
		pg([at(x - 0.07, 0.06), at(x - 0.03, 0.015), at(x + 0.03, 0.015), at(x + 0.07, 0.06)], UiTheme.GOLD)
	for r in 6:
		for c in 9:
			g.draw_rect(Rect2(u(c * 0.125 - 0.02), at(0, 0.8).y + r * hh(0.07), u(0.125), hh(0.07)), Color("#F3EBDD") if (r + c) % 2 else Color("#2B2540"))


func _item() -> void:
	boss(at(0.5, 0.45), hh(0.36), false, false, {"side": -1.0})
	# The table with its cloth.
	_ellipse(at(0.5, 0.56), Vector2(u(0.47) + 3.0 * s, hh(0.13) + 3.0 * s), UiTheme.OUTLINE)
	pg([at(0.03, 0.56), at(0.97, 0.56), at(0.93, 0.76), at(0.8, 0.735), at(0.66, 0.775), at(0.5, 0.745), at(0.34, 0.775), at(0.2, 0.735), at(0.07, 0.76)], Color("#F1E9FA"), 2.5)
	_ellipse(at(0.5, 0.56), Vector2(u(0.47), hh(0.13)), Color.WHITE)
	for x in [0.16, 0.84]:
		var p := at(x, 0.55)
		_ellipse(p, Vector2(u(0.09), hh(0.03)), Color("#D9D2EE"))
		_ellipse(p, Vector2(u(0.065), hh(0.02)), Color.WHITE)
		ln(p + Vector2(u(0.11), -hh(0.02)), p + Vector2(u(0.115), hh(0.03)), Color("#A9B7CC"), 3.0, 0.8)
	var dish := at(0.5, 0.57)
	_ellipse(dish + Vector2(0, 5.0 * s), Vector2(u(0.225), hh(0.045)), UiTheme.OUTLINE)
	_ellipse(dish, Vector2(u(0.22), hh(0.042)), Color("#DDE6EE"))
	var open := back(clampf(since / 0.35, 0.0, 1.0)) if since > 0.0 else 0.0
	if since > 0.0:
		if who >= 0:
			burst(dish - Vector2(0, hh(0.05)), u(0.45))
			lg(dish - Vector2(0, hh(0.055)), u(0.095))
		else:
			ln(dish + Vector2(-u(0.05), -hh(0.01)), dish + Vector2(u(0.05), -hh(0.01)), Color("#F3EBDD"), 7.0)
			for x in [-1.0, 1.0]:
				for y in [-1.0, 1.0]:
					ci(dish + Vector2(x * u(0.055), -hh(0.01) + y * 5.0 * s), 6.0 * s, Color("#F3EBDD"), 1.5)
	# The silver lid.
	var rattle := sin(now * 50.0) * 2.0 * s * ramp(hit - 0.4, hit) if since < 0.0 else 0.0
	tf(dish + Vector2(u(0.36) * open + rattle, -hh(0.2) * sin(clampf(open, 0.0, 1.0) * PI * 0.62)), 0.7 * open)
	var dome := [Vector2(-u(0.2), 0)]
	for i in 17:
		dome.append(Vector2.from_angle(PI + PI * i / 16.0) * Vector2(u(0.2), hh(0.15)))
	pg(dome, Color("#C6D2E2"), 3.0)
	g.draw_arc(Vector2.ZERO, u(0.14), PI * 1.15, PI * 1.45, 12, Color.WHITE, 8.0 * s, true)
	ci(Vector2(0, -hh(0.16)), u(0.024), UiTheme.GOLD)
	un()
	if who >= 0:
		_tags.append([who, at(0.5, 0.435), u(0.4)])
	# The bill for everyone else.
	if since > 0.0 and kind == "passed":
		for i in n:
			var k := out(clampf((since - 0.05 - i * 0.04) / 0.3, 0.0, 1.0))
			var p := dish.lerp(at(col(i, n, 0.48, 0.92) - 0.07, 0.72), k)
			tf(p, -0.12)
			bx(Rect2(-u(0.045), -hh(0.05), u(0.09), hh(0.1)), Color("#FFFDF4"), 1.0, 1.8)
			tx("BILL", Vector2(0, -hh(0.028)), 11, Color("#D6263A"))
			for q in 2:
				g.draw_line(Vector2(-u(0.03), hh(0.0 + q * 0.02)), Vector2(u(0.03), hh(0.0 + q * 0.02)), Color("#B9B3CC"), 2.5 * s)
			un()
	team()


func _land(k: int, _total: int) -> Vector2:
	return at(0.24 + (k / 5) * 0.07, 0.575) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	_ellipse(Vector2(size.x / 2.0, desk + 34.0 * s), Vector2(u(0.5), 40.0 * s), UiTheme.OUTLINE)
	bx(Rect2(u(0.02), desk + 34.0 * s, u(0.96), size.y), Color("#F1E9FA"), 2.0, 3.0)
	_ellipse(Vector2(size.x / 2.0, desk + 34.0 * s), Vector2(u(0.49), 36.0 * s), Color.WHITE)
	_draw_plaque(desk + 6.0 * s, plaque)
