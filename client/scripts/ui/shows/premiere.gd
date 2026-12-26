extends IdeaShow
## Opening night: the company is on the marquee, the majority on the carpet.


func _init() -> void:
	words = {"intro": ["MOVIE", "PREMIERE"], "passed": "BLOCKBUSTER!", "tied": "BOX OFFICE FLOP!"}
	sounds = ["whoosh", "spark"]
	wipe = "curtain"
	wipe_color = Color("#B3122E")
	plaque = "BEST INVESTOR"


func _place() -> void:
	sky([Color("#0B0B2B"), Color("#26205E"), Color("#5A2E7D")])
	stars(50, at(0, 0.3).y, 21)
	city(at(0, 0.5).y, hh(0.35), Color("#1B1747"), Color("#FFD97A"), 11)
	bx(Rect2(u(0.06), at(0, 0.02).y, u(0.88), hh(0.6)), Color("#8E2447"), 6.0, 3.0)
	for x in [0.17, 0.83]:
		bx(Rect2(u(x - 0.06), at(0, 0.36).y, u(0.12), hh(0.2)), Color("#F3E3C2"), 3.0)
		bx(Rect2(u(x - 0.045), at(0, 0.375).y, u(0.09), hh(0.17)), Color("#3E68D8"), 2.0)
	bx(Rect2(u(0.33), at(0, 0.32).y, u(0.34), hh(0.3)), Color("#2B1030"), 4.0, 2.5)
	ground(at(0, 0.62).y, Color("#3A3560"))
	pg([at(0.36, 0.6), at(0.64, 0.6), at(1.0, 1.3), at(0.0, 1.3)], Color("#D6263A"), 2.5)


func _item() -> void:
	for x in [-1.0, 1.0]:
		var a: float = -PI / 2.0 + x * (0.35 + 0.3 * sin(now * 1.5 + x))
		var p := at(0.5 + float(x) * 0.52, 0.62)
		var d := Vector2.from_angle(a)
		var side := d.orthogonal()
		g.draw_colored_polygon(PackedVector2Array([p - side * u(0.02), p + side * u(0.02), p + d * hh(1.2) + side * u(0.16), p + d * hh(1.2) - side * u(0.16)]), Color(1, 0.97, 0.75, 0.2))
	# The marquee and its running bulbs.
	var m := Rect2(u(0.1), at(0, 0.07).y, u(0.8), hh(0.2))
	bx(m, UiTheme.GOLD, 8.0, 3.0)
	bx(m.grow(-14.0 * s), Color("#FFFDF4"), 4.0, 2.0)
	for i in 34:
		var k := i / 34.0
		var q: Vector2
		var around := (m.size.x + m.size.y) * 2.0 * k
		if around < m.size.x:
			q = m.position + Vector2(around, 0)
		elif around < m.size.x + m.size.y:
			q = m.position + Vector2(m.size.x, around - m.size.x)
		elif around < m.size.x * 2.0 + m.size.y:
			q = m.end - Vector2(around - m.size.x - m.size.y, 0)
		else:
			q = m.position + Vector2(0, (m.size.x + m.size.y) * 2.0 - around)
		var lit := (i + int(now * 8.0)) % 3 == 0
		g.draw_circle(q + (m.get_center() - q).normalized() * 7.0 * s, 4.5 * s, Color.WHITE if lit and not (who < 0 and since > 0.0) else Color("#B07A1C"), true, -1.0, true)
	lg(m.position + Vector2(m.size.y * 0.55, m.size.y * 0.5), m.size.y * 0.3)
	tx(Companies.name_of(company).to_upper(), m.get_center() + Vector2(m.size.y * 0.25, -hh(0.028)), 17, UiTheme.OUTLINE, 0.5)
	tx("SOLD OUT" if since > 0.0 and who >= 0 else ("CANCELLED" if since > 0.0 else "TONIGHT ONLY"), m.get_center() + Vector2(m.size.y * 0.25, hh(0.032)), 15, Color("#D6263A"), 0.5)
	# Down the carpet, growing on the way.
	var come := out(ramp(0.15, hit - 0.1))
	var strut := absf(sin(now * 9.0)) * 7.0 * s * (1.0 - come)
	boss(at(0.5, lerpf(0.62, 0.72, come)) - Vector2(0, strut), hh(lerpf(0.2, 0.35, come)))
	for x in [0.06, 0.3, 0.7, 0.94]:
		var p := at(x, 0.75)
		ln(p, p - Vector2(0, hh(0.08)), UiTheme.GOLD, 5.0)
		ci(p - Vector2(0, hh(0.085)), 7.0 * s, UiTheme.GOLD)
	for q in [[0.06, 0.3], [0.7, 0.94]]:
		var rope := PackedVector2Array()
		for i in 9:
			rope.append(at(lerpf(q[0], q[1], i / 8.0), 0.68 + 0.035 * sin(PI * i / 8.0)))
		g.draw_polyline(rope, UiTheme.OUTLINE, 10.0 * s, true)
		g.draw_polyline(rope, Color("#8E1F3B"), 6.5 * s, true)
	team()
	# Flashes.
	if since > 0.0 and since < 1.4 and who >= 0 and not still:
		for i in 7:
			var k := fposmod(since * 3.1 + i * 0.37, 1.0)
			if k < 0.22:
				var p := at(float(i * 43 % 100) / 100.0, 0.72 + 0.03 * (i % 4))
				for j in 4:
					var d := Vector2.from_angle(PI * j / 4.0) * u(0.1) * (1.0 - k * 3.0)
					g.draw_line(p - d, p + d, Color.WHITE, 5.0 * s, true)
				g.draw_circle(p, u(0.035), Color.WHITE, true, -1.0, true)


func _land(k: int, _total: int) -> Vector2:
	return at(0.68 + (k / 5) * 0.07, 0.72) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for i in 3:
		var w := 1.04 - (2 - i) * 0.2
		bx(Rect2(u(0.5 - w / 2.0), desk + i * 62.0 * s, u(w), size.y), Color("#D6263A").darkened(0.12 * i), 4.0, 3.0)
	_draw_plaque(desk - 12.0 * s, plaque)
