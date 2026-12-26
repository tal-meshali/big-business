extends IdeaShow
## The merger magician: a wave of the wand, and the coins are in the hat.


func _init() -> void:
	words = {"intro": ["MERGER", "MAGIC"], "passed": "ABRACADABRA!", "tied": "TRICK FAILED!"}
	sounds = ["whoosh", "spark"]
	wipe = "curtain"
	wipe_color = Color("#5B2AA0")
	plaque = "THE GREAT INVESTOR"


func _place() -> void:
	sky([Color("#1A1040"), Color("#3B1F7A")])
	stars(46, at(0, 0.6).y, 12)
	for side in [-1.0, 1.0]:
		for i in 3:
			bx(Rect2(u(0.5 + side * (0.5 - i * 0.075)) - u(0.055), -20, u(0.11), at(0, 0.66).y + 20), Color("#A3214F") if i % 2 == 0 else Color("#8A1A42"), 20.0, 2.0)
	ground(at(0, 0.64).y, Color("#C98B4B"))
	ground(at(0, 0.74).y, Color("#2A174F"))
	for i in 9:
		var p := at(0.06 + i * 0.11, 0.74)
		g.draw_circle(p, u(0.05), Color(1, 0.85, 0.4, 0.18))
		ci(p, 9.0 * s, Color("#FFE9A8"))


func _item() -> void:
	g.draw_colored_polygon(PackedVector2Array([at(0.42, -0.5), at(0.58, -0.5), at(0.95, 0.66), at(0.05, 0.66)]), Color(1, 0.95, 0.8, 0.12))
	var hat := at(0.7, 0.5)
	bx(Rect2(hat.x - u(0.16), hat.y + hh(0.0), u(0.32), hh(0.16)), Color("#5B2AA0"), 4.0, 2.5)
	for i in 3:
		tf(Vector2(hat.x + (i - 1) * u(0.09), hat.y + hh(0.09)), 0.0)
		_star(u(0.03), UiTheme.GOLD)
		un()
	# The logo comes out of the hat, or a sad flower does.
	if since > 0.0:
		var up := back(clampf(since / 0.4, 0.0, 1.0))
		if who >= 0:
			burst(hat - Vector2(0, hh(0.18)), u(0.5), Color("#C77DFF"))
			LobbyBackdrop.draw_rays(g, hat - Vector2(0, hh(0.3)), u(0.3), now * 0.5, 10, 0.5)
			lg(hat - Vector2(0, hh(0.12 + 0.2 * up) + sin(now * 3.0) * 6.0 * s), u(0.115))
		else:
			var tip := hat - Vector2(0, hh(0.13 + 0.09 * up))
			ln(hat - Vector2(0, hh(0.1)), tip, Color("#4DB566"), 5.0)
			for i in 5:
				ci(tip + Vector2.from_angle(TAU * i / 5.0) * u(0.03), u(0.024), Color("#FF8FB0"), 1.5)
			ci(tip, u(0.02), UiTheme.GOLD, 1.5)
			smoke(hat - Vector2(0, hh(0.13)), u(0.06), since, Color(0.6, 0.55, 0.7, 0.8))
	bx(Rect2(hat.x - u(0.1), hat.y - hh(0.13), u(0.2), hh(0.13)), Color("#1B1430"), 3.0, 2.5)
	g.draw_rect(Rect2(hat.x - u(0.095), hat.y - hh(0.12), u(0.19), hh(0.03)), Color("#E3263A"))
	_ellipse(hat - Vector2(0, hh(0.13)), Vector2(u(0.155), hh(0.022)), UiTheme.OUTLINE)
	_ellipse(hat - Vector2(0, hh(0.133)), Vector2(u(0.145), hh(0.016)), Color("#352A57"))
	if who >= 0:
		var foot := at(0.27, 0.67)
		var h := hh(0.4)
		var hand := foot + Vector2(h * 0.4, -h * 0.5)
		var a := lerpf(-1.9, -0.25, pow(ramp(hit - 0.15, hit), 2.0)) + sin(now * 9.0) * 0.12 * (1.0 if since < 0.0 else 0.0)
		var tip := hand + Vector2.from_angle(a) * u(0.15)
		pg([foot + Vector2(-h * 0.2, -h * 0.55), foot + Vector2(h * 0.2, -h * 0.55), foot + Vector2(h * 0.42, -h * 0.02), foot + Vector2(-h * 0.42, -h * 0.02)], Color("#5B2AA0"), 2.5)
		boss(foot, h, true, true, {"grip": reach(foot, h, hand)})
		ln(hand, tip, Color("#1B1430"), 5.0)
		ci(tip, 5.0 * s, Color.WHITE, 1.0)
		for i in 9:
			var k := fposmod(now * 1.3 + i * 0.13, 1.0)
			tf(tip.lerp(hat - Vector2(0, hh(0.2)), k * ramp(hit - 0.2, hit + 0.1)) + Vector2.from_angle(i * 2.0 + now * 4.0) * u(0.05) * k, now * 3.0)
			_star(u(0.017) * (1.0 - k), [UiTheme.GOLD_PALE, Color("#FF9DE2"), Color("#8FE8FF")][i % 3])
			un()
	team()


func _star(r: float, c: Color) -> void:
	if r < 1.0:
		return
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(Vector2.from_angle(-PI / 2.0 + TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.45))
	g.draw_colored_polygon(pts, c)


func _land(k: int, _total: int) -> Vector2:
	return at(0.63 + (k % 5) * 0.035, 0.365 - 0.016 * (k / 5))


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.18), desk + 24.0 * s, u(0.64), size.y), Color("#1B1430"), 4.0, 3.0)
	g.draw_rect(Rect2(u(0.185), desk + 84.0 * s, u(0.63), 26.0 * s), Color("#E3263A"))
	bx(Rect2(u(0.02), desk, u(0.96), 30.0 * s), Color("#2B2048"), 14.0, 3.0)
	_draw_plaque(desk + 6.0 * s, plaque)
