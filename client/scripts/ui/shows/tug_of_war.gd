extends IdeaShow
## A tug of war for the company, with mud in the middle.


func _init() -> void:
	words = {"intro": ["TUG OF", "SHARES"], "passed": "PULLED IT OFF!", "tied": "ROPE SNAPPED!"}
	sounds = ["whoosh", "splash"]
	wipe = "slabs"
	wipe_color = Color("#6DB97A")
	plaque = "STRONGEST HAND"


func _place() -> void:
	sky([Color("#69BDE8"), Color("#D8F3F7")])
	cloud(at(0.24, 0.05), u(0.07))
	cloud(at(0.82, 0.16), u(0.06))
	hills(at(0, 0.4).y, hh(0.07), Color("#9BD39B"), 1.0)
	hills(at(0, 0.5).y, hh(0.03), Color("#79C47C"), 2.0)
	for i in 9:
		var p0 := at(i * 0.125, 0.36)
		var p1 := at((i + 1) * 0.125, 0.36)
		pg([p0, p1, (p0 + p1) / 2.0 + Vector2(0, hh(0.05))], [Color("#E3463C"), UiTheme.GOLD, Color("#4FA3E0")][i % 3], 1.5)
	_ellipse(at(0.5, 0.82), Vector2(u(0.17), hh(0.05)), Color("#7A5230"))
	_ellipse(at(0.5, 0.815), Vector2(u(0.14), hh(0.036)), Color("#96683F"))


func _item() -> void:
	var tug := sin(now * 7.0) * 0.02 * ramp(0.4, 0.8) if since < 0.0 else 0.0
	var won := out(clampf(since / 0.4, 0.0, 1.0)) if since > 0.0 and who >= 0 else 0.0
	var shift := u(tug - 0.13 * won)
	var y := at(0, 0.67).y
	var h := hh(0.36)
	var foot := at(0.31, 0.81) + Vector2(shift * 0.6, 0)
	var snapped := who < 0 and since > 0.0
	var w := minf(0.17, 0.46 / maxi(n, 1))
	# The rope behind the hands, and the flag with the company in the middle.
	if who >= 0:
		var pts := PackedVector2Array([Vector2(foot.x - u(0.05), y), Vector2(u(1.0) + shift, y)])
		g.draw_polyline(pts, UiTheme.OUTLINE, 12.0 * s)
		g.draw_polyline(pts, Color("#E9C98B"), 8.0 * s)
	var flag := at(0.52, 0.67) + Vector2(shift, 0)
	if snapped:
		for q in [[0.02, 0.36], [0.64, 0.98]]:
			var dip := hh(0.12) * out(clampf(since / 0.4, 0.0, 1.0))
			ln(Vector2(u(q[0]), y), Vector2(u((q[0] + q[1]) / 2.0), y + dip * 0.4), Color("#E9C98B"), 8.0)
			ln(Vector2(u((q[0] + q[1]) / 2.0), y + dip * 0.4), Vector2(u(q[1]), y + dip), Color("#E9C98B"), 8.0)
		flag.y += hh(0.12) * out(clampf(since / 0.4, 0.0, 1.0))
	elif who < 0:
		ln(Vector2(0, y), Vector2(size.x, y), Color("#E9C98B"), 8.0)
	lg(flag, u(0.07))
	if who >= 0:
		boss(foot, h, true, true, {"grip": reach(foot, h, Vector2(foot.x + h * 0.36, y)), "side": -1.0})
	for i in n:
		var spot: Vector2
		var hh2 := minf(hh(0.27), u(w) * 1.3)
		if who >= 0:
			spot = at(0.65 + i * w + (0.12 if n == 1 else 0.0), 0.81)
			var slide := out(clampf((since - 0.02 * i) / 0.4, 0.0, 1.0)) if since > 0.0 else 0.0
			spot += Vector2(shift * 0.6 - u(0.06) * slide, hh(0.03) * slide)
		else:
			spot = at(0.14 + i * 0.72 / maxi(n - 1, 1), 0.81) + Vector2(u(tug), 0)
			if absf(spot.x - u(0.5)) < u(0.12):
				spot.y += hh(0.15)
			hh2 = minf(hh(0.27), u(0.24))
		if i % 2 == 1 and who >= 0 and n > 2:
			spot.y += hh(0.16)
			hh2 *= 1.0
		holder(i, spot, hh2)
	if who >= 0:
		spray(at(0.5, 0.82), [Color("#7A5230"), Color("#96683F")], 30, 0.8)


func _land(k: int, _total: int) -> Vector2:
	return at(0.1 + (k / 5) * 0.07, 0.94) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for i in 3:
		var w := 0.94 - i * 0.2
		bx(Rect2(u(0.5 - w / 2.0), desk + (2 - i) * 62.0 * s, u(w), size.y), [Color("#C98B4B"), Color("#D9A066"), Color("#E9B777")][i], 5.0, 3.0)
	_draw_plaque(desk - 10.0 * s, plaque)
