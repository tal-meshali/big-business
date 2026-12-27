extends IdeaShow
## Stocks: to the moon. The majority sits in the rocket's window.


func _init() -> void:
	words = {"intro": ["TO THE", "MOON"], "passed": "LIFT-OFF!", "tied": "LAUNCH SCRUBBED!"}
	sounds = ["tick", "boom"]
	wipe = "clouds"
	wipe_color = Color("#F2F0FF")
	plaque = "OVER THE MOON"
	keep_coins = false


func _place() -> void:
	sky([Color("#0C0B2E"), Color("#2A1E6B"), Color("#6B3FA0"), Color("#F08A7B")])
	stars(70, size.y * 0.6)
	ci(at(0.83, 0.05), u(0.1), Color("#F5EBC8"), 0.0)
	for q in [[0.8, 0.03, 0.02], [0.87, 0.07, 0.028], [0.83, 0.09, 0.014]]:
		g.draw_circle(at(q[0], q[1]), u(q[2]), Color("#DCCFA0"))
	hills(at(0, 0.88).y, hh(0.05), Color("#3A2A66"))
	ground(at(0, 0.92).y, Color("#5C4A8A"))
	for i in 7:
		var y := at(0, 0.3 + i * 0.09).y
		g.draw_line(Vector2(u(0.06), y), Vector2(u(0.2), y + hh(0.09)), Color("#D64550"), 4.0 * s)
		g.draw_line(Vector2(u(0.2), y), Vector2(u(0.06), y + hh(0.09)), Color("#D64550"), 4.0 * s)
	for x in [0.06, 0.2]:
		g.draw_line(at(x, 0.28), at(x, 0.93), Color("#E86A6A"), 6.0 * s)


func _item() -> void:
	var fly := pow(clampf(since / 1.5, 0.0, 1.0), 1.7) if kind == "passed" else 0.0
	var tremble := sin(now * 70.0) * 3.0 * s if (ramp(hit - 0.4, hit) > 0.0 and kind == "passed" and not still) else 0.0
	var p := at(0.5, 0.82 - 0.36 * fly) + Vector2(tremble, 0)
	if kind == "passed" and since > -0.3:
		var flame := hh(0.06 + 0.12 * clampf(since * 3.0, 0.0, 1.0)) * (0.85 + 0.15 * sin(now * 45.0))
		pg([p + Vector2(-u(0.07), 0), p + Vector2(u(0.07), 0), p + Vector2(0, flame * 1.6)], Color("#FF8A2B"), 0.0)
		pg([p + Vector2(-u(0.04), 0), p + Vector2(u(0.04), 0), p + Vector2(0, flame)], Color("#FFE27A"), 0.0)
	if since > 0.0 and kind == "passed":
		for i in 12:
			var k := clampf(since / 1.2, 0.0, 1.0)
			g.draw_circle(at(0.5 + (i - 5.5) * 0.09 * (0.4 + k), 0.9 - 0.02 * (i % 3)), u(0.05 + 0.05 * k * (1 + i % 2)), Color(1, 1, 1, 0.9 - 0.5 * k), true, -1.0, true)
	elif since > 0.0:
		smoke(at(0.5, 0.86), u(0.09), since, Color(0.6, 0.6, 0.65, 0.9))
	var c := Companies.color_of(company)
	var w := u(0.125)
	var tall := hh(0.56)
	for x in [-1.0, 1.0]:
		pg([p + Vector2(x * w * 0.8, -tall * 0.36), p + Vector2(x * w * 1.75, -tall * 0.02), p + Vector2(x * w * 1.6, tall * 0.05), p + Vector2(x * w * 0.7, -tall * 0.05)], c)
	var hull := []
	for i in 9:
		var a := i / 8.0
		hull.append(p + Vector2(w * (0.7 + 0.42 * sin(PI * minf(1.0, a * 1.0 + 0.12))) * (1.0 - pow(a, 5.0)), -tall * a))
	var left := hull.duplicate()
	left.reverse()
	for q in left.slice(1):
		hull.append(Vector2(p.x * 2.0 - q.x, q.y))
	pg(hull, Color("#F4F1FF"), 3.0)
	pg([p + Vector2(-w * 0.66, -tall * 0.82), p + Vector2(w * 0.66, -tall * 0.82), p + Vector2(0, -tall * 1.02)], c, 3.0)
	bx(Rect2(p.x - w * 0.55, p.y - 4.0 * s, w * 1.1, 14.0 * s), Color("#7A7699"), 3.0)
	lg(p - Vector2(0, tall * 0.2), w * 0.55)
	var eye := p - Vector2(0, tall * 0.56)
	ci(eye, w * 0.98, UiTheme.GOLD, 3.0)
	ci(eye, w * 0.84, Color("#8FD8FF"), 2.0)
	if who >= 0:
		_head_icon(eye + Vector2(0, w * 0.08), w * 0.74, who, boss_mood(), _base)
		un()
		_tags.append([who, p - Vector2(0, tall * 0.4), u(0.32)])
		if _vote_up(now, n) > 0.0:
			var card := Rect2(eye + Vector2(w * 1.15, -hh(0.055)), Vector2(u(0.09), hh(0.11)))
			bx(card, UiTheme.GOLD if since >= 0.0 else UiTheme.CREAM, 4.0)
			g.draw_rect(Rect2(card.position + Vector2(4, 4), Vector2(card.size.x - 8, hh(0.022))), c)
			tx(str(sh["votes"]), card.get_center() + Vector2(0, 5.0 * s), 24, UiTheme.OUTLINE)
	_boss_foot = eye
	if since < 0.0 and now > hit - 0.75:
		tx(str(clampi(ceili((hit - now) / 0.25), 1, 3)), at(0.82, 0.4), 60, UiTheme.GOLD)
	# Watching from both sides of the pad.
	for i in n:
		holder(i, at(_beside(i), 1.0), minf(u(_apart()) * 1.2, minf(size_for(maxi(n, 4)), hh(0.24))))


func _beside(i: int) -> float:
	if n == 1:
		return 0.2
	var left := (n + 1) / 2
	return 0.11 + i * _apart() if i < left else 0.87 - (n - 1 - i) * _apart()


func _apart() -> float:
	return 0.2 if n <= 4 else 0.13


func _land(_k: int, _total: int) -> Vector2:
	return _boss_foot


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	ci(Vector2(size.x / 2.0, desk + u(0.75)), u(0.76), Color("#F5EBC8"), 3.0)
	for q in [[0.22, 0.17, 0.05], [0.8, 0.2, 0.06], [0.68, 0.36, 0.04], [0.3, 0.34, 0.035]]:
		_ellipse(Vector2(u(q[0]), desk + u(q[1])), Vector2(u(q[2]), u(q[2] * 0.6)), Color("#D6C894"))
	_draw_plaque(desk, plaque)
