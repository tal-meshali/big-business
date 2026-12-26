extends IdeaShow
## A contract on the desk, and the majority riding a giant stamp down on it.


func _init() -> void:
	words = {"intro": ["HOSTILE", "TAKEOVER"], "passed": "ACQUIRED!", "tied": "DEAL IS OFF!"}
	sounds = ["whoosh", "stamp"]
	wipe = "slabs"
	wipe_color = Color("#B98B5E")
	plaque = "SIGNED AND SEALED"


func _place() -> void:
	sky([Color("#A66A3B"), Color("#8A5230")])
	for i in 7:
		g.draw_line(Vector2(-20, size.y * (0.16 + i * 0.14)), Vector2(size.x + 20, size.y * (0.14 + i * 0.145)), Color("#7A4526"), 3.0 * s)
	bx(Rect2(u(0.02), at(0, -0.24).y, u(0.3), u(0.36)), Color("#E9C46A"), 6.0)
	ci(at(0.9, -0.12), u(0.11), Color.WHITE)
	ci(at(0.9, -0.12), u(0.08), Color("#6B4226"))


func _item() -> void:
	var paper := Rect2(u(0.08), at(0, 0.16).y, u(0.84), hh(0.62))
	tf(paper.get_center(), -0.03)
	var q := Rect2(-paper.size / 2.0, paper.size)
	g.draw_rect(Rect2(q.position + Vector2(8, 10) * s, q.size), Color(0, 0, 0, 0.25))
	bx(q, Color("#FFFDF4"), 3.0)
	tx("CONTRACT", Vector2(-u(0.255), q.position.y + hh(0.05)), 19, UiTheme.OUTLINE, 0.28)
	for i in 9:
		g.draw_line(Vector2(-q.size.x * 0.42, q.position.y + hh(0.11 + i * 0.05)), Vector2(q.size.x * (0.42 if i % 4 < 3 else 0.1), q.position.y + hh(0.11 + i * 0.05)), Color("#CFC7E8"), 4.0 * s)
	un()
	lg(at(0.79, 0.24), u(0.065))
	var down := pow(ramp(hit - 0.13, hit), 2.0) if kind == "passed" else 0.0
	var spot := at(0.5, 0.58)
	if since >= 0.0 and kind == "passed":
		burst(spot, u(0.6), Color("#FF5A5A"))
		tf(at(0.5, 0.66), -0.1)
		g.draw_rect(Rect2(-u(0.33), -hh(0.055), u(0.66), hh(0.11)), Color("#D6263A"), false, 6.0 * s)
		tx("ACQUIRED", Vector2.ZERO, 31, Color("#D6263A"), 0.6)
		un()
	# Up again a little, so that the print shows.
	var up := out(clampf((since - 0.12) / 0.35, 0.0, 1.0)) if since > 0.0 and kind == "passed" else 0.0
	var y := lerpf(at(0, 0.38).y + sin(now * 3.0) * 6.0 * s, spot.y, down) - up * hh(0.13)
	if who >= 0:
		var b := Vector2(size.x * 0.5, y)
		bx(Rect2(b.x - u(0.29), b.y - hh(0.03), u(0.58), hh(0.055)), Color("#D6263A"), 4.0, 2.5)
		bx(Rect2(b.x - u(0.31), b.y - hh(0.09), u(0.62), hh(0.065)), WOOD_LIGHT, 8.0, 2.5)
		var h := hh(0.29)
		boss(b - Vector2(0, hh(0.085)), h, true, false)
		_tags.append([who, b - Vector2(0, hh(0.082)), u(0.5)])
	team()


func _land(k: int, _total: int) -> Vector2:
	var side := -1.0 if (k / 5) % 2 == 0 else 1.0
	return at(0.5 + side * (0.23 + 0.05 * (k / 10)), 0.36) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.12), desk, u(0.76), 60.0 * s + 40.0 * s), WOOD_LIGHT, 14.0, 3.0)
	bx(Rect2(u(0.04), desk + 88.0 * s, u(0.92), size.y), Color("#D6263A"), 6.0, 3.0)
	_draw_plaque(desk, plaque)
