extends IdeaShow
## The desert: the drill hits, and it rains gold on the majority.


func _init() -> void:
	words = {"intro": ["LIQUID", "GOLD"], "passed": "GUSHER!", "tied": "DRY WELL!"}
	sounds = ["whoosh", "boom"]
	wipe = "slabs"
	wipe_color = Color("#E0A458")
	plaque = "TAPPED THE SOURCE"


func _place() -> void:
	sky([Color("#5B2A6B"), Color("#D95D5D"), Color("#FFB35C"), Color("#FFE3A3")], -40.0, at(0, 0.7).y)
	ci(at(0.5, 0.42), u(0.24), Color("#FFF0B8"), 0.0)
	hills(at(0, 0.62).y, hh(0.05), Color("#C9703F"), 1.0)
	for q in [[0.1, 0.2], [0.86, 0.16]]:
		pg([at(q[0] - 0.1, 0.66), at(q[0] - 0.07, 0.66 - q[1]), at(q[0] + 0.07, 0.66 - q[1]), at(q[0] + 0.1, 0.66)], Color("#A9522F"), 0.0)
	ground(at(0, 0.66).y, Color("#EDBB70"))
	hills(at(0, 0.8).y, hh(0.03), Color("#E3A855"), 3.0)
	var p := at(0.93, 0.78)
	ln(p, p - Vector2(0, hh(0.17)), Color("#3E8E5A"), 13.0)
	ln(p - Vector2(0, hh(0.07)), p - Vector2(u(0.07), hh(0.07)), Color("#3E8E5A"), 9.0)
	ln(p - Vector2(u(0.07), hh(0.07)), p - Vector2(u(0.07), hh(0.13)), Color("#3E8E5A"), 9.0)


func _item() -> void:
	var base := at(0.5, 0.72)
	var blow := out(clampf(since / 0.3, 0.0, 1.0)) if since > 0.0 and kind == "passed" else 0.0
	var top := base - Vector2(0, hh(0.73) * blow)
	if blow > 0.0:
		var w := u(0.045) * (1.0 + 0.15 * sin(now * 30.0))
		g.draw_rect(Rect2(base.x - w - 2.0 * s, top.y, (w + 2.0 * s) * 2.0, base.y - top.y), UiTheme.OUTLINE)
		g.draw_rect(Rect2(base.x - w, top.y, w * 2.0, base.y - top.y), UiTheme.GOLD)
		g.draw_rect(Rect2(base.x - w * 0.5, top.y, w * 0.5, base.y - top.y), UiTheme.GOLD_PALE)
		for i in 9:
			ci(top + Vector2((i - 4) * u(0.05), absf(i - 4) * u(0.022) + sin(now * 17.0 + i) * 5.0 * s), u(0.052), UiTheme.GOLD, 2.0)
		for i in 9:
			g.draw_circle(top + Vector2((i - 4) * u(0.05), absf(i - 4) * u(0.022) + sin(now * 17.0 + i) * 5.0 * s), u(0.046), UiTheme.GOLD)
		for i in 30:
			var k := fposmod(since * 1.1 + i * 0.137, 1.0)
			if since > k * 0.7 and not still:
				var side := (float(i * 41 % 100) / 100.0 - 0.5) * 2.0
				_ellipse(top + Vector2(side * u(0.5) * k, -hh(0.05) * sin(k * PI) + hh(0.75) * k * k), Vector2(4.0, 7.0) * s, UiTheme.GOLD)
	# The derrick.
	var peak := base - Vector2(0, hh(0.52))
	for x in [-1.0, 1.0]:
		ln(base + Vector2(x * u(0.17), 0), peak + Vector2(x * u(0.03), 0), WOOD_EDGE, 7.0)
	for i in 5:
		var a := 1.0 - i * 0.19
		var b := 1.0 - (i + 1) * 0.19
		var pa := base.lerp(peak, i / 5.0)
		var pb := base.lerp(peak, (i + 1) / 5.0)
		ln(pa + Vector2(-u(0.165) * a, 0), pb + Vector2(u(0.165) * b, 0), WOOD_DARK, 4.0)
		ln(pa + Vector2(u(0.165) * a, 0), pb + Vector2(-u(0.165) * b, 0), WOOD_DARK, 4.0)
	if blow <= 0.0:
		var drill := absf(sin(now * 11.0)) * hh(0.05)
		ln(peak + Vector2(0, drill), base + Vector2(0, drill * 0.3), Color("#8D93A8"), 8.0)
	lg(base - Vector2(0, hh(0.2)), u(0.085))
	bx(Rect2(base.x - u(0.2), base.y - 5.0 * s, u(0.4), hh(0.03)), WOOD_DARK, 3.0)
	if since > 0.0 and kind != "passed":
		smoke(base, u(0.06), since, Color(0.9, 0.75, 0.5, 0.9))
	boss(at(0.2, 0.67), hh(0.3))
	team()


func _way(i: int) -> Array:
	return [_feet[i], at(0.5, 0.7), at(0.5, 0.05), at(0.36, 0.0)]


func _land(k: int, _total: int) -> Vector2:
	return at([0.35, 0.29, 0.41, 0.06][mini(k / 5, 3)], 0.675) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for x in [0.02, 0.35, 0.68]:
		bx(Rect2(u(x), desk + 14.0 * s, u(0.3), size.y), UiTheme.GOLD if x == 0.35 else Color("#3A3550"), 10.0, 3.0)
	bx(Rect2(u(0.0), desk, u(1.0), 20.0 * s), Color("#8D93A8"), 6.0, 2.5)
	_draw_plaque(desk + 8.0 * s, plaque)
