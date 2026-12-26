extends IdeaShow
## Stocks: a bull market. The majority charges down the street on a bull.


func _init() -> void:
	words = {"intro": ["BULL", "RUN"], "passed": "BULL MARKET!", "tied": "BULL'S ASLEEP!"}
	sounds = ["whoosh", "boom"]
	wipe = "slabs"
	wipe_color = Color("#C2583F")
	plaque = "TAMED THE MARKET"
	lift = 0.12


func _place() -> void:
	sky([Color("#4FA3E0"), Color("#A6DCF5"), Color("#FFE8C2")])
	cloud(at(0.2, -0.02), u(0.08))
	cloud(at(0.85, 0.08), u(0.06))
	for i in 5:
		var tall: float = [0.62, 0.45, 0.3, 0.48, 0.66][i]
		bx(Rect2(u(i * 0.2), at(0, 0.8 - tall).y, u(0.2), hh(tall)), [Color("#E8C9A0"), Color("#D9A68A"), Color("#B9C7D9"), Color("#E0B48C"), Color("#CBB8DB")][i], 2.0)
		for r in 6:
			for c in 3:
				if r * 0.085 + 0.05 < tall - 0.05:
					g.draw_rect(Rect2(u(i * 0.2 + 0.03 + c * 0.052), at(0, 0.8 - tall + 0.03 + r * 0.085).y, u(0.034), hh(0.045)), Color("#5D7F9E"))
	ground(at(0, 0.8).y, Color("#8D8FA3"))
	for i in 6:
		g.draw_rect(Rect2(u(i * 0.2), at(0, 1.02).y, u(0.11), 6.0 * s), Color.WHITE)


func _item() -> void:
	var run := out(ramp(0.1, hit)) if who >= 0 else 0.0
	var x := lerpf(-0.35, 0.36, run) + 0.05 * sin(clampf(since, 0.0, 2.0) * 2.0)
	var gallop := absf(sin(now * 13.0)) * 12.0 * s if since < 0.0 and who >= 0 and not still else 0.0
	var p := at(x if who >= 0 else 0.3, 0.86) - Vector2(0, gallop)
	_bull(p, u(0.29), who < 0)
	if who >= 0:
		boss(p - Vector2(u(0.05), u(0.34)), hh(0.25), false, false)
		if since < 0.0 and not still:
			for i in 5:
				g.draw_circle(at(x - 0.3 - i * 0.05, 0.85) - Vector2(0, fposmod(now * 3.0 + i * 0.3, 1.0) * 30.0 * s), (12.0 - i) * s, Color(1, 1, 1, 0.5))
	burst(at(0.66, 0.68), u(0.42))
	# The others are tossed up and come down on their feet.
	for i in n:
		var toss := 0.0
		if since > 0.0 and kind == "passed" and not still:
			toss = maxf(0.0, sin(clampf((since - i * 0.05) / 0.75, 0.0, 1.0) * PI)) * hh(0.18)
		var spot := at(col(i, n, 0.48 if who < 0 else 0.58, 0.94 if who < 0 else 0.74), 1.0) - Vector2(0, toss)
		holder(i, spot, size_for(n, 0.9) * 0.95)
	if who >= 0:
		_tags.append([who, p - Vector2(u(0.05), u(0.33)), u(0.3)])


func _bull(p: Vector2, r: float, asleep: bool) -> void:
	var c := Color("#8E4A36")
	for i in 4:
		var leg := p + Vector2((i - 1.5) * r * 0.45, -r * 0.35)
		var kick := sin(now * 13.0 + i * 1.6) * r * 0.22 if since < 0.0 and not asleep else 0.0
		ln(leg, leg + Vector2(kick, r * 0.42), c.darkened(0.2), 13.0)
	tf(p - Vector2(0, r * 0.7), -0.06)
	_ellipse(Vector2.ZERO, Vector2(r * 1.03, r * 0.6), UiTheme.OUTLINE)
	_ellipse(Vector2.ZERO, Vector2(r, r * 0.57), c)
	_ellipse(Vector2(r * 0.45, -r * 0.12), Vector2(r * 0.5, r * 0.45), c.lightened(0.08))
	un()
	ln(p + Vector2(-r * 0.95, -r * 0.8), p + Vector2(-r * 1.25, -r * (1.1 + 0.2 * sin(now * 9.0))), c, 5.0)
	var head := p + Vector2(r * 0.98, -r * (0.85 if not asleep else 0.5))
	for x in [-1.0, 1.0]:
		ln(head + Vector2(x * r * 0.25, -r * 0.2), head + Vector2(x * r * 0.5, -r * 0.35), UiTheme.CREAM, 9.0)
		ln(head + Vector2(x * r * 0.5, -r * 0.35), head + Vector2(x * r * 0.48, -r * 0.6), UiTheme.CREAM, 7.0)
	ci(head, r * 0.35, c.lightened(0.08), 2.5)
	_ellipse(head + Vector2(0, r * 0.2), Vector2(r * 0.3, r * 0.19), UiTheme.OUTLINE)
	_ellipse(head + Vector2(0, r * 0.2), Vector2(r * 0.27, r * 0.165), Color("#F5C3A8"))
	for x in [-1.0, 1.0]:
		g.draw_circle(head + Vector2(x * r * 0.1, r * 0.18), r * 0.035, UiTheme.OUTLINE)
		if asleep:
			g.draw_arc(head + Vector2(x * r * 0.13, -r * 0.08), r * 0.07, 0.1, PI - 0.1, 10, UiTheme.OUTLINE, 2.5 * s, true)
		else:
			g.draw_circle(head + Vector2(x * r * 0.13, -r * 0.08), r * 0.06, UiTheme.OUTLINE, true, -1.0, true)
			g.draw_line(head + Vector2(x * r * 0.24, -r * 0.22), head + Vector2(x * r * 0.05, -r * 0.14), UiTheme.OUTLINE, 3.5 * s, true)
	g.draw_arc(head + Vector2(0, r * 0.3), r * 0.08, 0, TAU, 16, UiTheme.GOLD, 3.5 * s, true)
	if asleep:
		for i in 3:
			tx("Z", head + Vector2((0.4 + i * 0.22) * r, -(0.4 + i * 0.3 + 0.08 * sin(now * 3.0 + i)) * r), 14 + i * 5, Color.WHITE)


func _land(k: int, _total: int) -> Vector2:
	return at(0.13 + (k / 5) * 0.07, 0.6) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	_ellipse(Vector2(size.x / 2.0, desk + 150.0 * s), Vector2(u(0.52), 156.0 * s), UiTheme.OUTLINE)
	_ellipse(Vector2(size.x / 2.0, desk + 150.0 * s), Vector2(u(0.51), 152.0 * s), Color("#8E4A36"))
	_draw_plaque(desk + 6.0 * s, plaque)
