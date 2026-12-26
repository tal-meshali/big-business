extends IdeaShow
## The payday express: the majority drives, the payers ride in the wagons.


func _init() -> void:
	words = {"intro": ["PAYDAY", "EXPRESS"], "passed": "FULL STEAM!", "tied": "NO DRIVER!"}
	sounds = ["whoosh", "steam"]
	wipe = "clouds"
	wipe_color = Color("#F4F4F8")
	plaque = "RUNS THE RAILS"


func _place() -> void:
	sky([Color("#6FC3E8"), Color("#D3F1F5")])
	ci(at(0.16, 0.06), u(0.09), Color("#FFE27A"), 0.0)
	cloud(at(0.75, 0.08), u(0.07))
	hills(at(0, 0.42).y, hh(0.12), Color("#9CCFA0"))
	hills(at(0, 0.52).y, hh(0.08), Color("#6DB97A"), 2.0)
	# The upper line on its viaduct, and the lower one.
	for q in [[0.5, 0.16], [0.95, 0.2]]:
		var y := at(0, q[0]).y
		bx(Rect2(-20, y, size.x + 40, hh(q[1])), Color("#C99E72"), 0.0, 2.5)
		for i in 5:
			var p := Vector2(u(0.1 + i * 0.2), y + hh(0.11))
			g.draw_circle(p, u(0.07), Color("#8A6242"))
			g.draw_rect(Rect2(p.x - u(0.07), p.y, u(0.14), hh(0.1)), Color("#8A6242"))
		g.draw_line(Vector2(-20, y), Vector2(size.x + 20, y), Color("#6B7485"), 7.0 * s)
	ground(at(0, 1.13).y, Color("#5AA868"))


func _item() -> void:
	var go := out(ramp(0.05, hit - 0.3))
	var speed := 1.0 - go
	var turn := now * 3.0 * (0.2 + speed) if since < 0.0 else hit + since * 9.0 * clampf(since - 0.9, 0.0, 1.0)
	var leave := pow(clampf((since - 1.3) / 1.2, 0.0, 1.0), 2.0) * u(0.14) if kind == "passed" else 0.0
	# The engine on the upper line.
	var e := at(lerpf(-0.7, 0.5, go), 0.485) + Vector2(leave, 0)
	var c := Companies.color_of(company)
	bx(Rect2(e.x - u(0.4), e.y - hh(0.34), u(0.32), hh(0.29)), c, 4.0, 3.0)
	bx(Rect2(e.x - u(0.365), e.y - hh(0.31), u(0.25), hh(0.17)), Color("#CFF2FF"), 4.0, 2.5)
	boss(e + Vector2(-u(0.24), -hh(0.115)), hh(0.24), false, false)
	bx(Rect2(e.x - u(0.41), e.y - hh(0.135), u(0.34), hh(0.1)), c, 4.0, 3.0)
	bx(Rect2(e.x - u(0.44), e.y - hh(0.365), u(0.4), hh(0.035)), UiTheme.GOLD, 4.0, 2.5)
	bx(Rect2(e.x - u(0.09), e.y - hh(0.2), u(0.42), hh(0.155)), c.darkened(0.15), 16.0, 3.0)
	for x in [0.03, 0.2]:
		g.draw_rect(Rect2(e.x + u(x), e.y - hh(0.198), u(0.02), hh(0.15)), UiTheme.GOLD)
	bx(Rect2(e.x + u(0.2), e.y - hh(0.31), u(0.075), hh(0.12)), Color("#3A3550"), 3.0, 2.5)
	bx(Rect2(e.x + u(0.18), e.y - hh(0.335), u(0.115), hh(0.03)), UiTheme.GOLD, 3.0)
	lg(e + Vector2(u(0.125), -hh(0.125)), hh(0.05))
	pg([e + Vector2(u(0.31), -hh(0.06)), e + Vector2(u(0.42), 0), e + Vector2(u(0.29), 0)], UiTheme.GOLD)
	for q in [[-0.31, 0.055], [-0.15, 0.055], [0.05, 0.04], [0.21, 0.04]]:
		wheel(e + Vector2(u(q[0]), -hh(q[1])), hh(q[1]), turn, Color("#E3463C"))
	if who >= 0:
		_tags.append([who, e + Vector2(-u(0.24), -hh(0.12)), u(0.32)])
		for i in 5:
			var k := fposmod(now * 0.9 + i * 0.2, 1.0)
			g.draw_circle(e + Vector2(u(0.235 - k * 0.25), -hh(0.35 + k * 0.17)), u(0.025 + 0.05 * k) * (1.0 + 0.6 * ring(0.8)), Color(1, 1, 1, 0.9 * (1.0 - k)), true, -1.0, true)
	# Everyone else in the wagons below.
	var many := maxi(n, 1)
	var w := minf(0.4, 0.96 / many)
	for i in n:
		var p := at(col(i, n, 0.5 + (1.0 - go) * 1.2, 0.96), 0.945)
		var bob := sin(now * 9.0 + i) * 2.0 * s * speed
		holder(i, p + Vector2(0, -hh(0.1) + bob), minf(size_for(n), hh(0.24)), false, false)
		bx(Rect2(p.x - u(w * 0.45), p.y - hh(0.135) + bob, u(w * 0.9), hh(0.1)), _suit_color(sh["side"][i]["seat"]), 4.0, 2.5)
		_tags.append([sh["side"][i]["seat"], p + Vector2(0, -hh(0.1)), u(w * 0.85)])
		if i > 0:
			ln(p + Vector2(-u(w * 0.55), -hh(0.05)), p + Vector2(-u(w * 0.44), -hh(0.05)), Color("#3A3550"), 5.0)
		for x in [-0.25, 0.25]:
			wheel(p + Vector2(u(w * x), -hh(0.03)), hh(0.03), turn, Color("#8D93A8"))


func _land(k: int, _total: int) -> Vector2:
	return at(0.52 - (k / 5) * 0.06, 0.285) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.06), desk, u(0.88), size.y), Color("#3E5C9E"), 40.0, 3.0)
	for x in [0.16, 0.84]:
		ci(Vector2(u(x), desk + 50.0 * s), u(0.06), Color("#FFF1B8"), 3.0)
	_draw_plaque(desk, plaque)
