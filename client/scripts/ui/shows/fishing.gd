extends IdeaShow
## A quiet lake, and one big catch.


func _init() -> void:
	words = {"intro": ["GONE", "FISHING"], "passed": "BIG CATCH!", "tied": "NOTHING BITES!"}
	sounds = ["place", "splash"]
	wipe = "wave"
	wipe_color = Color("#3E9C8F")
	plaque = "CATCH OF THE DAY"


func _place() -> void:
	sky([Color("#F7A072"), Color("#FBD3A2"), Color("#FDF0D5")], -40.0, at(0, 0.36).y)
	ci(at(0.7, 0.2), u(0.1), Color("#FFF8DF"), 0.0)
	hills(at(0, 0.28).y, hh(0.07), Color("#6C9A8B"), 0.6)
	for i in 12:
		var p := at(i * 0.095, 0.33)
		pg([p + Vector2(-u(0.05), 0), p - Vector2(0, hh(0.1 + 0.03 * (i % 3))), p + Vector2(u(0.05), 0)], Color("#3F6F63"), 0.0)
	sky([Color("#5BB5A6"), Color("#24696B")], at(0, 0.33).y)


func _item() -> void:
	for i in 16:
		var q := at(fposmod(i * 0.31 + sin(now * 0.8 + i) * 0.015, 1.0), 0.38 + (i % 8) * 0.08)
		g.draw_line(q, q + Vector2(u(0.06), 0), Color(1, 1, 1, 0.3), 3.0 * s, true)
	# The pier.
	for x in [0.08, 0.36]:
		ln(at(x, 0.5), at(x, 0.68), WOOD_EDGE, 13.0)
	bx(Rect2(-20, at(0, 0.48).y, u(0.46) + 20, hh(0.04)), WOOD_LIGHT, 4.0, 2.5)
	var foot := at(0.23, 0.48)
	var h := hh(0.33)
	var hand := foot + Vector2(h * 0.4, -h * 0.42)
	var spot := at(0.76, 0.58)
	var pull := out(clampf(since / 0.35, 0.0, 1.0)) if since > 0.0 and who >= 0 else 0.0
	var bend := ramp(hit - 0.4, hit)
	var tip := hand + Vector2(u(0.3), -hh(0.22)) + Vector2(-u(0.06) * pull, hh(0.1) * bend * (1.0 - pull))
	var fish := spot.lerp(at(0.68, 0.3), pull) + Vector2(sin(now * 14.0) * 5.0 * s * pull, 0)
	if who >= 0:
		g.draw_line(tip, fish - Vector2(0, u(0.08) * pull), Color.WHITE, 2.0 * s, true)
		var rod := PackedVector2Array()
		for i in 9:
			var k := i / 8.0
			rod.append(hand.lerp(hand + Vector2(u(0.16), -hh(0.18)), k).lerp((hand + Vector2(u(0.16), -hh(0.18))).lerp(tip, k), k))
		g.draw_polyline(rod, UiTheme.OUTLINE, 8.0 * s, true)
		g.draw_polyline(rod, WOOD_LIGHT, 4.5 * s, true)
		boss(foot, h, true, true, {"grip": reach(foot, h, hand)})
	if pull > 0.0:
		var c := Companies.color_of(company)
		var wag := sin(now * 16.0) * 0.25
		tf(fish, -0.9 + wag * 0.4)
		pg([Vector2(-u(0.13), 0), Vector2(-u(0.24), -u(0.1) - wag * 30.0), Vector2(-u(0.2), 0), Vector2(-u(0.24), u(0.1) - wag * 30.0)], c.darkened(0.2), 2.5)
		_ellipse(Vector2.ZERO, Vector2(u(0.165), u(0.105)), UiTheme.OUTLINE)
		_ellipse(Vector2.ZERO, Vector2(u(0.158), u(0.098)), c)
		_ellipse(Vector2(0, u(0.045)), Vector2(u(0.12), u(0.045)), c.lightened(0.35))
		ci(Vector2(u(0.1), -u(0.025)), u(0.022), Color.WHITE)
		g.draw_circle(Vector2(u(0.105), -u(0.025)), u(0.011), UiTheme.OUTLINE)
		lg(Vector2(-u(0.01), 0), u(0.06))
		un()
		spray(spot, [Color.WHITE, Color("#BFF5EC")], 34, 0.8)
	else:
		var dip := hh(0.03) * absf(sin(now * 9.0)) * bend
		if who < 0 and since > 0.0:
			lg(spot + Vector2(0, -hh(0.03) + sin(now * 2.0) * 5.0 * s), u(0.07))
		else:
			ci(spot + Vector2(0, dip), 10.0 * s, Color("#E3263A"))
			g.draw_rect(Rect2(spot + Vector2(-10.0 * s, dip), Vector2(20, 10) * s), Color.WHITE)
		for i in 3:
			var k := fposmod(now * 0.9 + i / 3.0, 1.0)
			_ring(spot + Vector2(0, 6.0 * s), u(0.04 + 0.12 * k), Color(1, 1, 1, 0.6 * (1.0 - k)))
	# The others in a rowing boat.
	var bob := sin(now * 2.2) * 4.0 * s
	for i in n:
		holder(i, at(col(i, n, 0.48, 0.84), 0.93) + Vector2(0, bob), size_for(n, 0.84), false, false)
		_tags.append([sh["side"][i]["seat"], at(col(i, n, 0.48, 0.84), 0.945) + Vector2(0, bob), u(0.84 / maxi(n, 1))])
	pg([at(-0.01, 0.89) + Vector2(0, bob), at(1.01, 0.89) + Vector2(0, bob), at(0.9, 1.02) + Vector2(0, bob), at(0.1, 1.02) + Vector2(0, bob)], Color("#C9703F"), 3.0)


func _ring(p: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		pts.append(p + Vector2.from_angle(TAU * i / 24.0) * Vector2(r, r * 0.3))
	g.draw_polyline(pts, c, 3.0 * s, true)


func _land(k: int, _total: int) -> Vector2:
	return at(0.36 + (k / 5) * 0.06, 0.475) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for i in 5:
		bx(Rect2(u(-0.02), desk + i * 46.0 * s, u(1.04), 46.0 * s), WOOD_LIGHT if i % 2 == 0 else WOOD_DARK, 4.0, 2.5)
	_draw_plaque(desk, plaque)
