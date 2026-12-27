extends IdeaShow
## The bank: the wheel turns, and the vault opens for the majority.


func _init() -> void:
	words = {"intro": ["OPEN THE", "VAULT"], "passed": "VAULT OPEN!", "tied": "WRONG CODE!"}
	sounds = ["clank", "boom"]
	wipe = "iris"
	wipe_color = Color("#39465C")
	plaque = "HOLDS THE KEY"


func _place() -> void:
	sky([Color("#2F3B52"), Color("#56678A")])
	for r in 8:
		for c in 4:
			var p := Rect2(u(c * 0.25 + 0.01), r * hh(0.17), u(0.23), hh(0.16))
			g.draw_rect(p, Color(1, 1, 1, 0.05))
			for q in [Vector2(0.06, 0.08), Vector2(0.94, 0.08), Vector2(0.06, 0.92), Vector2(0.94, 0.92)]:
				g.draw_circle(p.position + p.size * q, 3.0 * s, Color(1, 1, 1, 0.14))
	ground(at(0, 0.64).y, Color("#B9A27E"))
	for i in 7:
		g.draw_line(at(0.5 + (i - 3) * 0.16, 0.64), at(0.5 + (i - 3) * 0.36, 1.3), Color("#9C8562"), 2.5 * s)


func _middle() -> Vector2:
	return at(0.5, 0.33)


func _round() -> float:
	return minf(u(0.37), hh(0.31))


func _item() -> void:
	var c := _middle()
	var r := _round()
	var open := out(clampf(since / 0.4, 0.0, 1.0)) if since > 0.0 and kind == "passed" else 0.0
	ci(c, r * 1.12, Color("#8D9BB3"), 3.0)
	for i in 16:
		ci(c + Vector2.from_angle(TAU * i / 16.0) * r * 1.05, 4.5 * s, Color("#DDE6EE"), 1.2)
	ci(c, r, Color("#241A14"), 3.0)
	if open > 0.0:
		g.draw_circle(c, r * 0.97, Color("#FFD35C"))
		g.draw_circle(c, r * 0.7, Color("#FFF0B0"))
		LobbyBackdrop.draw_rays(g, c, r * 0.95, now * 0.4, 12, 0.7)
		for row in 3:
			for i in 9 - row:
				CapitalChip.coin(g, c + Vector2((i - (8 - row) / 2.0) * r * 0.165, r * (0.78 - row * 0.12)), r * 0.09, true)
	# The door swings to the left on its hinge.
	var flat := maxf(1.0 - open * 1.25, -0.25)
	var hinge := c - Vector2(r, 0)
	tf(hinge, 0.0, Vector2(flat if absf(flat) > 0.04 else 0.04, 1.0))
	var d := Vector2(r, 0)
	ci(d, r * 0.97, Color("#A9B7CC") if flat > 0.0 else Color("#6D7B92"), 3.0)
	if flat > 0.0:
		ci(d, r * 0.78, Color("#C6D2E2"), 2.0)
		for i in 8:
			ci(d + Vector2.from_angle(TAU * i / 8.0) * r * 0.87, 6.0 * s, Color("#6D7B92"), 1.5)
		var turn := smoothstep(0.0, 1.0, ramp(VOTE_AT, hit - 0.05)) * (5.0 if kind == "passed" else 1.2) + (sin(since * 30.0) * ring(0.4) * 0.15 if kind != "passed" else 0.0)
		for i in 5:
			var a := Vector2.from_angle(turn + TAU * i / 5.0)
			g.draw_line(d, d + a * r * 0.6, UiTheme.OUTLINE, 13.0 * s, true)
			g.draw_line(d, d + a * r * 0.6, UiTheme.GOLD, 8.0 * s, true)
			ci(d + a * r * 0.6, 9.0 * s, UiTheme.GOLD)
		lg(d, r * 0.3)
	un()
	if who >= 0:
		# From beside the door onto the gold in one leap.
		var leap := smoothstep(0.08, 0.42, since) if kind == "passed" else 0.0
		boss(at(0.13, 0.67).lerp(c + Vector2(0, r * 0.82), leap) - Vector2(0, sin(leap * PI) * hh(0.1)), lerpf(hh(0.26), r * 1.35, leap), true, true, {"side": 1.0})
	if kind != "passed" and since > 0.0 and not still and fposmod(since, 0.4) < 0.2:
		g.draw_rect(Rect2(-40, -40, size.x + 80, size.y + 80), Color(1, 0.1, 0.1, 0.12))
	team()


## On the gold, left and right of the majority.
func _land(k: int, _total: int) -> Vector2:
	var side := 1.0 if (k / 5) % 2 == 0 else -1.0
	return _middle() + Vector2(side * (0.66 - 0.17 * (k / 10)), 0.57) * _round() - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for r in 4:
		for c in 7:
			bx(Rect2(u(0.03 + c * 0.136 - 0.03 * (r % 2)), desk + r * 42.0 * s, u(0.13), 40.0 * s), UiTheme.GOLD if (r + c) % 2 else UiTheme.GOLD_PALE, 4.0, 2.5)
	_draw_plaque(desk, plaque)
