extends IdeaShow
## The ribbon is cut in front of the company's new shop.


func _init() -> void:
	words = {"intro": ["RIBBON", "CUTTING"], "passed": "GRAND OPENING!", "tied": "OPENING DELAYED!"}
	sounds = ["tick", "clank"]
	wipe = "doors"
	plaque = "OPEN FOR BUSINESS"


func _place() -> void:
	sky([Color("#8FD3F4"), Color("#E8F8FF")])
	cloud(at(0.12, -0.06), u(0.06))
	ground(at(0, 0.66).y, Color("#D7CBB9"))
	for i in 6:
		g.draw_line(at(0.5 + (i - 2.5) * 0.2, 0.66), at(0.5 + (i - 2.5) * 0.42, 1.3), Color("#BBAE9A"), 3.0 * s)
	bx(Rect2(u(0.04), at(0, 0.0).y, u(0.92), hh(0.66)), Color("#F6E3C5"), 6.0, 3.0)


func _item() -> void:
	var c := Companies.color_of(company)
	# The shop front, lit once it is open.
	var lit := since > 0.0 and who >= 0
	bx(Rect2(u(0.07), at(0, 0.02).y, u(0.86), hh(0.1)), c, 6.0, 2.5)
	lg(at(0.18, 0.07), hh(0.038))
	tx(Companies.name_of(company).to_upper(), at(0.55, 0.07), 19, Companies.band_text_color(company), 0.6)
	for i in 8:
		var p := Rect2(u(0.07 + i * 0.1075), at(0, 0.13).y, u(0.1075), hh(0.07))
		bx(p, c if i % 2 == 0 else Color.WHITE, 10.0, 2.0)
	for x in [0.1, 0.68]:
		bx(Rect2(u(x), at(0, 0.23).y, u(0.22), hh(0.33)), Color("#FFF1B8") if lit else Color("#7FA8C4"), 4.0, 2.5)
		for i in 3:
			ci(at(x + 0.05 + i * 0.06, 0.5), u(0.025), [Color("#FF8FB0"), UiTheme.GOLD, Color("#8FD8FF")][i], 1.5)
	bx(Rect2(u(0.36), at(0, 0.23).y, u(0.28), hh(0.43)), Color("#FFF1B8") if lit else Color("#5B7F9C"), 4.0, 2.5)
	g.draw_line(at(0.5, 0.235), at(0.5, 0.655), UiTheme.OUTLINE, 3.0 * s)
	bx(Rect2(u(0.71), at(0, 0.3).y, u(0.16), hh(0.055)), Color("#4DB566") if lit else Color("#E3263A"), 3.0)
	tx("OPEN" if lit else "CLOSED", at(0.79, 0.327), 12, Color.WHITE)
	# Balloons, let go at the cut.
	for i in 8:
		var side := -1.0 if i % 2 == 0 else 1.0
		var go := pow(clampf((since - i * 0.06) / 1.7, 0.0, 1.0), 1.4) if lit else 0.0
		var p := at(0.5 + side * (0.4 + 0.05 * ((i / 2) % 2)), 0.36 + 0.06 * (i / 2) - 1.3 * go) + Vector2(sin(now * 2.5 + i) * 6.0 * s, 0)
		g.draw_line(p, p + Vector2(0, hh(0.1)), Color(1, 1, 1, 0.8), 2.0 * s)
		ci(p, u(0.045), [Color("#FF5D73"), UiTheme.GOLD, Color("#4FA3E0"), Color("#6CC04F")][i / 2 % 4])
		g.draw_circle(p + Vector2(-u(0.014), -u(0.016)), u(0.01), Color(1, 1, 1, 0.8))
	# The ribbon falls apart from the scissors.
	var y := at(0, 0.6).y
	var fall := clampf(since / 0.45, 0.0, 1.0) if lit else 0.0
	for side in [-1.0, 1.0]:
		var pole := at(0.5 + side * 0.46, 0.7)
		ln(pole, Vector2(pole.x, y - hh(0.03)), UiTheme.GOLD, 7.0)
		var end := Vector2(u(0.5), y).lerp(Vector2(pole.x - side * u(0.05), y + hh(0.1)), out(fall))
		var bend := (Vector2(pole.x, y) + end) / 2.0 + Vector2(0, hh(0.05) * fall)
		var pts := PackedVector2Array()
		for i in 9:
			var k := i / 8.0
			pts.append(Vector2(pole.x, y).lerp(bend, k).lerp(bend.lerp(end, k), k))
		g.draw_polyline(pts, UiTheme.OUTLINE, 22.0 * s, true)
		g.draw_polyline(pts, Color("#E3263A"), 17.0 * s, true)
		ci(Vector2(pole.x, y), u(0.035), Color("#E3263A"))
	if who >= 0:
		var foot := at(0.33, 0.72)
		var h := hh(0.38)
		var hand := foot + Vector2(h * 0.38, -h * 0.32)
		boss(foot, h, true, true, {"grip": reach(foot, h, hand)})
		var gape := 0.5 * out(ramp(VOTE_AT, hit - 0.15)) * (1.0 - pow(ramp(hit - 0.12, hit), 2.0)) + 0.04
		var mid := hand + Vector2(u(0.1), -hh(0.01))
		for side in [-1.0, 1.0]:
			tf(mid, gape * side)
			pg([Vector2(-u(0.02), u(0.012) * side), Vector2(u(0.22), u(0.003) * side), Vector2(u(0.17), -u(0.026) * side), Vector2(-u(0.02), -u(0.014) * side)], Color("#DDE6EE"), 2.5)
			g.draw_arc(Vector2(-u(0.085), u(0.028) * side), u(0.036), 0, TAU, 20, UiTheme.OUTLINE, 13.0 * s, true)
			g.draw_arc(Vector2(-u(0.085), u(0.028) * side), u(0.036), 0, TAU, 20, UiTheme.GOLD, 8.0 * s, true)
			un()
		ci(mid, 6.0 * s, UiTheme.GOLD)
		spray(at(0.52, 0.6), [Color("#FF5D73"), UiTheme.GOLD, Color("#4FA3E0"), Color.WHITE], 36, 1.0)
	team()


func _land(k: int, _total: int) -> Vector2:
	return at(0.62 + (k / 5) * 0.07, 0.72) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.04), desk + 26.0 * s, u(0.92), size.y), Color("#F6E3C5"), 4.0, 3.0)
	for i in 8:
		bx(Rect2(u(0.02 + i * 0.12), desk, u(0.12), 40.0 * s), Color("#E3263A") if i % 2 == 0 else Color.WHITE, 10.0, 2.5)
	_draw_plaque(desk + 22.0 * s, plaque)
