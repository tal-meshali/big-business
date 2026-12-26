extends IdeaShow
## The port: the crane lowers the company's container on the majority's ship.


func _init() -> void:
	words = {"intro": ["CARGO", "KINGS"], "passed": "SHIP IT!", "tied": "STUCK IN PORT!"}
	sounds = ["clank", "boom"]
	wipe = "wave"
	wipe_color = Color("#1F78A8")
	plaque = "FLEET OWNER"


func _place() -> void:
	sky([Color("#3FA7D6"), Color("#9FE0F2"), Color("#FFF1CF")], -40.0, at(0, 0.6).y)
	cloud(at(0.18, 0.12), u(0.06))
	cloud(at(0.7, 0.02), u(0.08))
	ground(at(0, 0.5).y, Color("#2B8FBF"))
	ground(at(0, 0.86).y, Color("#A7A9B8"))
	for i in 10:
		pg([at(i * 0.1, 0.86), at(i * 0.1 + 0.05, 0.86), at(i * 0.1 + 0.02, 0.885), at(i * 0.1 - 0.03, 0.885)], UiTheme.GOLD, 0.0)


func _item() -> void:
	var c := Companies.color_of(company)
	var down := out(ramp(hit - 0.55, hit - 0.05)) if who >= 0 else 0.35 * ramp(hit - 0.55, hit)
	# The ship.
	var dip := sin(clampf(since / 0.6, 0.0, 1.0) * PI) * 14.0 * s if who >= 0 and since > 0.0 else 0.0
	var sail := pow(clampf((since - 1.2) / 1.6, 0.0, 1.0), 2.0) * u(0.12) if kind == "passed" else 0.0
	var ship := at(0.45, 0.6) + Vector2(-sail, dip + sin(now * 2.2) * 4.0 * s)
	boss(ship + Vector2(-u(0.27), hh(0.0)), hh(0.27), false, false)
	bx(Rect2(ship.x + u(0.27), ship.y - hh(0.15), u(0.17), hh(0.16)), Color.WHITE, 4.0)
	bx(Rect2(ship.x + u(0.31), ship.y - hh(0.23), u(0.08), hh(0.08)), c, 3.0)
	for i in 2:
		ci(Vector2(ship.x + u(0.315 + i * 0.08), ship.y - hh(0.1)), 8.0 * s, Color("#8FD8FF"))
	for i in 3:
		bx(Rect2(ship.x - u(0.12) + i * u(0.125), ship.y - hh(0.05), u(0.12), hh(0.055)), [Color("#E9C46A"), Color("#E76F51"), Color("#2A9D8F")][i], 2.0)
	pg([ship + Vector2(-u(0.44), 0), ship + Vector2(u(0.48), 0), ship + Vector2(u(0.38), hh(0.14)), ship + Vector2(-u(0.34), hh(0.14))], Color("#C23B3B"), 3.0)
	pg([ship + Vector2(-u(0.376), hh(0.09)), ship + Vector2(u(0.416), hh(0.09)), ship + Vector2(u(0.38), hh(0.14)), ship + Vector2(-u(0.34), hh(0.14))], Color("#3A2B4F"), 0.0)
	if who >= 0:
		_tags.append([who, ship + Vector2(-u(0.25), hh(0.025)), u(0.3)])
	for i in 24:
		g.draw_circle(Vector2(u(i / 23.0), at(0, 0.75).y + sin(now * 3.0 + i * 1.3) * 5.0 * s), u(0.034), Color("#2B8FBF"), true, -1.0, true)
	g.draw_rect(Rect2(-40, at(0, 0.75).y, size.x + 80, hh(0.11)), Color("#2B8FBF"))
	for i in 7:
		g.draw_line(at(i * 0.16 + 0.02 * sin(now + i), 0.79 + 0.02 * (i % 3)), at(i * 0.16 + 0.07 + 0.02 * sin(now + i), 0.79 + 0.02 * (i % 3)), Color(1, 1, 1, 0.5), 3.0 * s, true)
	# The crane and its load.
	ln(at(-0.05, 0.02), at(1.05, 0.02), Color("#F2A71B"), 13.0)
	for i in 12:
		g.draw_line(at(i * 0.09, 0.008), at(i * 0.09 + 0.045, 0.032), UiTheme.OUTLINE, 2.5 * s)
	var x := ship.x + u(0.065) if since > 0.0 and who >= 0 else at(lerpf(0.95, 0.515, out(ramp(0.1, hit - 0.5))), 0).x
	bx(Rect2(x - u(0.05), at(0, 0.0).y, u(0.1), hh(0.045)), Color("#3A4658"), 3.0)
	var load := Vector2(x, lerpf(at(0, 0.2).y, ship.y - hh(0.05), down))
	var free := since > 0.35 and who >= 0
	ln(Vector2(x, at(0, 0.04).y), Vector2(x, at(0, 0.12).y if free else load.y - hh(0.12)), Color("#3A4658"), 3.0)
	bx(Rect2(load.x - u(0.185), load.y - hh(0.115), u(0.37), hh(0.115)), c, 3.0, 3.0)
	for i in 9:
		g.draw_line(Vector2(load.x - u(0.16) + i * u(0.04), load.y - hh(0.1)), Vector2(load.x - u(0.16) + i * u(0.04), load.y - hh(0.015)), c.darkened(0.25), 3.0 * s)
	lg(load - Vector2(0, hh(0.058)), hh(0.047))
	if since > 0.0 and who >= 0:
		spray(ship + Vector2(0, hh(0.13)), [Color.WHITE, Color("#BFEFFF")], 26, 0.7)
	team()


func _land(k: int, _total: int) -> Vector2:
	return at(0.35 - (k / 5) * 0.06, 0.595) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	pg([Vector2(-20, desk - 20.0 * s), Vector2(u(0.12), desk), Vector2(u(0.88), desk), Vector2(size.x + 20, desk - 20.0 * s), Vector2(u(0.62), maxf(size.y, desk) + 60), Vector2(u(0.38), maxf(size.y, desk) + 60)], Color("#C23B3B"), 3.0)
	_draw_plaque(desk, plaque)
