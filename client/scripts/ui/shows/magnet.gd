extends IdeaShow
## An irresistible offer: a giant magnet pulls the coins out of pockets.


func _init() -> void:
	words = {"intro": ["SHARE", "MAGNET"], "passed": "IRRESISTIBLE!", "tied": "NO ATTRACTION!"}
	sounds = ["clank", "spark"]
	wipe = "shutter"
	wipe_color = Color("#3B2F73")
	plaque = "MOST ATTRACTIVE"


func _place() -> void:
	sky([Color("#241C52"), Color("#4A3A9C"), Color("#6B57C9")])
	for r in 12:
		for c in 6:
			g.draw_circle(at(c * 0.2, -0.3 + r * 0.12), 4.0 * s, Color(1, 1, 1, 0.08))
	for x in [0.04, 0.96]:
		ln(at(x, -0.6), at(x, 1.3), Color("#8D86C9"), 16.0)
	# What the magnet hangs from.
	bx(Rect2(-20, at(0, -0.06).y, size.x + 40, hh(0.035)), Color("#8D86C9"), 0.0, 2.5)
	ground(at(0, 0.92).y, Color("#2B2358"))


func _item() -> void:
	var on := since > 0.0 and kind == "passed"
	bx(Rect2(u(-0.02), at(0, 0.34).y, u(0.46), hh(0.035)), Color("#B9B3E6"), 3.0)
	var press := at(0.355, 0.235 + 0.012 * ramp(hit - 0.15, hit))
	boss(at(0.22, 0.34), hh(0.3), true, true, {"grip": reach(at(0.22, 0.34), hh(0.3), press)})
	if who >= 0:
		bx(Rect2(u(0.31), at(0, 0.25).y, u(0.09), hh(0.09)), Color("#F2A71B"), 4.0)
		ci(at(0.355, 0.295), 7.0 * s, Color("#6BF08E") if on else Color("#E3263A"))
	# The magnet on its chain.
	var m := at(0.68, 0.1) + Vector2(sin(now * 1.8) * 6.0 * s, sin(now * 60.0) * 2.0 * s if on and not still else 0.0)
	ln(at(0.68, -0.03), m, Color("#8D93A8"), 5.0)
	var r := u(0.19)
	var arch := []
	for i in 17:
		arch.append(m + Vector2(0, r) + Vector2.from_angle(PI + PI * i / 16.0) * r)
	var legs := hh(0.17)
	arch.append(m + Vector2(r, r + legs))
	arch.append(m + Vector2(r * 0.42, r + legs))
	for i in 17:
		arch.append(m + Vector2(0, r) + Vector2.from_angle(-PI * i / 16.0) * r * 0.42)
	arch.append(m + Vector2(-r * 0.42, r + legs))
	arch.append(m + Vector2(-r, r + legs))
	pg(arch, Color("#E3263A"), 3.0)
	for x in [-1.0, 1.0]:
		bx(Rect2(m.x + (x * 0.71 - 0.29) * r, m.y + r + legs * 0.62, r * 0.58, legs * 0.4), Color("#DDE6EE"), 2.0, 2.5)
	lg(m + Vector2(0, r * 0.32), r * 0.3)
	var foot := m + Vector2(0, r + legs)
	if on:
		for i in 5:
			var k := fposmod(now * 1.4 + i * 0.2, 1.0)
			g.draw_arc(foot + Vector2(0, hh(0.3) * (1.0 - k)), u(0.12 + 0.24 * (1.0 - k)), PI * 0.2, PI * 0.8, 20, Color("#8FE8FF", k * 0.9), 5.0 * s, true)
		for x in [-1.0, 1.0]:
			var a := foot + Vector2(x * r * 0.7, 0)
			var bolt := PackedVector2Array([a])
			for i in 4:
				bolt.append(a + Vector2(sin(now * 47.0 + i * 2.0 + x) * u(0.03), hh(0.035) * (i + 1)))
			g.draw_polyline(bolt, UiTheme.GOLD_PALE, 4.0 * s, true)
	# Lifted off their feet a little.
	for i in n:
		var pull := hh(0.05) * out(clampf(since / 0.25, 0.0, 1.0)) * (1.0 - smoothstep(1.2, 1.6, since)) if on else 0.0
		holder(i, at(col(i, n, 0.48, 0.92), 1.0) - Vector2(0, pull), size_for(n, 0.92))


func _land(k: int, _total: int) -> Vector2:
	var x := -1.0 if k % 2 == 0 else 1.0
	return at(0.68, 0.1) + Vector2(x * u(0.135) + ((k / 2) % 3 - 1) * 17.0 * s, u(0.19) + hh(0.17) + (9 + (k / 6) * 9) * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.06), desk, u(0.88), size.y), Color("#E3263A"), 30.0, 3.0)
	for x in [0.06, 0.74]:
		bx(Rect2(u(x), desk + 90.0 * s, u(0.2), size.y), Color("#DDE6EE"), 3.0, 3.0)
	_draw_plaque(desk, plaque)
