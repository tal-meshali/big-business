extends IdeaShow
## Business on the golf course: the company is the ball.


func _init() -> void:
	words = {"intro": ["THE GOLF", "DEAL"], "passed": "HOLE IN ONE!", "tied": "IN THE SAND!"}
	sounds = ["whoosh", "place"]
	wipe = "slabs"
	wipe_color = Color("#3F9E4F")
	plaque = "COURSE CHAMPION"


func _place() -> void:
	sky([Color("#58B4E8"), Color("#BDE9F7")])
	cloud(at(0.7, 0.05), u(0.07))
	cloud(at(0.1, 0.12), u(0.05))
	hills(at(0, 0.3).y, hh(0.06), Color("#7DC27F"), 1.0)
	for i in 7:
		var p := at(0.04 + i * 0.16, 0.3 - 0.02 * (i % 3))
		ln(p, p + Vector2(0, hh(0.05)), WOOD_EDGE, 6.0, 0.0)
		g.draw_circle(p, u(0.06), Color("#3E8E5A"), true, -1.0, true)
	hills(at(0, 0.4).y, hh(0.03), Color("#5DB562"), 3.0)
	_ellipse(at(0.74, 0.6), Vector2(u(0.36), hh(0.13)), Color("#8BDB7C"))
	_ellipse(at(0.24, 0.76), Vector2(u(0.18), hh(0.035)), Color("#F2DDA0"))


func _item() -> void:
	var hole := at(0.78, 0.6)
	_ellipse(hole, Vector2(u(0.055), hh(0.013)), Color("#1B2B1E"))
	ln(hole, hole - Vector2(0, hh(0.36)), Color.WHITE, 4.0)
	var wave := sin(now * 6.0) * 6.0 * s
	pg([hole - Vector2(0, hh(0.36)), hole + Vector2(u(0.18), -hh(0.32) + wave), hole - Vector2(0, hh(0.27))], Companies.color_of(company))
	var tee := at(0.4, 0.62)
	var swing := ramp(hit - 0.62, hit - 0.5)
	var wind := out(ramp(VOTE_AT, hit - 0.65))
	var foot := at(0.22, 0.63)
	var h := hh(0.34)
	if who >= 0:
		var hand := foot + Vector2(u(0.12), -hh(0.14))
		var a := lerpf(0.9, -2.4, wind) if swing <= 0.0 else lerpf(-2.4, -0.4, swing)
		var tip := hand + Vector2.from_angle(a) * hh(0.17)
		ln(hand, tip, Color("#DDE6EE"), 4.0)
		ci(tip, 9.0 * s, Color("#8D93A8"))
		boss(foot, h, true, true, {"grip": reach(foot, h, hand)})
	# The ball: up, down on the green, and in.
	var r := u(0.055)
	if who >= 0:
		var f := ramp(hit - 0.5, hit)
		if since < 0.0:
			var p := tee.lerp(hole, f) - Vector2(0, sin(f * PI) * hh(0.42) + r * 0.6)
			for i in 6:
				var g2 := f - i * 0.05
				if f > 0.0 and g2 > 0.0:
					g.draw_circle(tee.lerp(hole, g2) - Vector2(0, sin(g2 * PI) * hh(0.42) + r * 0.6), r * (0.5 - i * 0.06), Color(1, 1, 1, 0.5))
			tf(p, f * 9.0)
			lg(Vector2.ZERO, r)
			un()
		else:
			burst(hole, u(0.35))
			spray(hole, [UiTheme.GOLD, UiTheme.CREAM, Companies.color_of(company)], 26, 0.8)
	else:
		var f := ramp(hit - 0.5, hit)
		var sand := at(0.27, 0.75)
		tf(tee.lerp(sand, f) - Vector2(0, sin(f * PI) * hh(0.2) + r * 0.4), f * 9.0)
		lg(Vector2.ZERO, r)
		un()
		if since > 0.0:
			smoke(sand, u(0.05), since, Color("#F2DDA0"))
	team()


func _land(k: int, _total: int) -> Vector2:
	return at(0.42 + (k / 5) * 0.07, 0.63) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	_ellipse(Vector2(size.x / 2.0, desk + 190.0 * s), Vector2(u(0.72), 196.0 * s), UiTheme.OUTLINE)
	_ellipse(Vector2(size.x / 2.0, desk + 190.0 * s), Vector2(u(0.71), 192.0 * s), Color("#6CCB6E"))
	_draw_plaque(desk + 4.0 * s, plaque)
