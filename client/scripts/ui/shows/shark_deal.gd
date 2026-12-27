extends IdeaShow
## Swimming with sharks: the majority surfaces on the biggest one.


func _init() -> void:
	words = {"intro": ["BUSINESS", "SHARKS"], "passed": "BIG BITE!", "tied": "NOBODY BITES!"}
	sounds = ["whoosh", "splash"]
	wipe = "wave"
	wipe_color = Color("#155E85")
	plaque = "THE BIG FISH"


func _place() -> void:
	sky([Color("#35A7DB"), Color("#B5E8F5")], -40.0, at(0, 0.5).y)
	cloud(at(0.15, 0.15), u(0.07))
	cloud(at(0.88, 0.05), u(0.06))
	sky([Color("#1F8AB5"), Color("#0D4A6E")], at(0, 0.42).y)


func _item() -> void:
	# As a still it is either down or up.
	var up := back(clampf((since + 0.15) / 0.45, 0.0, 1.0)) if who >= 0 and (since > 0.0 or not still) else 0.0
	var sea := at(0, 0.5).y
	# Fins circle before it comes up.
	if up <= 0.0:
		for i in 2:
			var x := 0.5 + sin(now * 2.2 + i * PI) * 0.34
			var p := at(x, 0.5 + 0.02 * i)
			var way := 1.0 if cos(now * 2.2 + i * PI) > 0.0 else -1.0
			pg([p + Vector2(-u(0.07) * way, hh(0.02)), p + Vector2(u(0.015) * way, -hh(0.09)), p + Vector2(u(0.05) * way, hh(0.02))], Color("#6D7F94"), 2.5)
	if who < 0 and since > 0.0:
		lg(at(0.5, 0.42) + Vector2(0, sin(now * 3.0) * 6.0 * s), u(0.09))
	elif up <= 0.0:
		lg(at(0.5, 0.35) + Vector2(0, sin(now * 3.0) * 6.0 * s), u(0.09))
	if up > 0.0:
		var p := at(0.5, 0.54) + Vector2(0, (1.0 - up) * hh(0.5) + sin(now * 2.6) * 6.0 * s)
		boss(p - Vector2(u(0.03), hh(0.235)), hh(0.25), true, false)
		var grey := Color("#7C90A6")
		pg([p + Vector2(-u(0.36), -hh(0.02)), p + Vector2(-u(0.5), -hh(0.22)), p + Vector2(-u(0.26), -hh(0.12))], grey, 2.5)
		pg([p + Vector2(-u(0.42), hh(0.05)), p + Vector2(-u(0.24), -hh(0.18)), p + Vector2(0, -hh(0.245)), p + Vector2(u(0.25), -hh(0.2)), p + Vector2(u(0.45), -hh(0.08)), p + Vector2(u(0.4), hh(0.0)), p + Vector2(u(0.3), hh(0.08)), p + Vector2(-u(0.2), hh(0.1))], grey, 3.0)
		pg([p + Vector2(u(0.44), -hh(0.075)), p + Vector2(u(0.17), -hh(0.03)), p + Vector2(u(0.12), hh(0.04)), p + Vector2(u(0.3), hh(0.075))], Color("#8E1F3B"), 2.5)
		for i in 5:
			var a := p + Vector2(u(0.41 - i * 0.052), -hh(0.068 - i * 0.008))
			pg([a, a - Vector2(u(0.045), -hh(0.007)), a + Vector2(-u(0.02), hh(0.035))], Color.WHITE, 1.2)
			var b := p + Vector2(u(0.3 - i * 0.038), hh(0.07 - i * 0.008))
			pg([b, b - Vector2(u(0.034), hh(0.007)), b + Vector2(-u(0.012), -hh(0.03))], Color.WHITE, 1.2)
		ci(p + Vector2(u(0.23), -hh(0.12)), u(0.03), Color.WHITE)
		g.draw_circle(p + Vector2(u(0.238), -hh(0.118)), u(0.014), UiTheme.OUTLINE)
		g.draw_line(p + Vector2(u(0.18), -hh(0.15)), p + Vector2(u(0.27), -hh(0.135)), UiTheme.OUTLINE, 4.0 * s, true)
		lg(p + Vector2(-u(0.05), -hh(0.08)), u(0.07))
		if up > 0.8:
			_tags.append([who, p - Vector2(u(0.03), hh(0.225)), u(0.35)])
	else:
		_boss_foot = at(0.5, 0.35)
	for i in 23:
		g.draw_circle(Vector2(u(i / 22.0), sea + hh(0.045) + sin(now * 3.0 + i * 1.3) * 5.0 * s), u(0.04), Color("#1F8AB5"), true, -1.0, true)
	sky([Color("#1F8AB5"), Color("#0D4A6E")], sea + hh(0.045))
	for i in 12:
		var q := at(fposmod(i * 0.29 + sin(now + i) * 0.02, 1.0), 0.6 + (i % 5) * 0.09)
		g.draw_line(q, q + Vector2(u(0.07), 0), Color(1, 1, 1, 0.28), 3.0 * s, true)
	if kind == "passed":
		spray(at(0.5, 0.52), [Color.WHITE, Color("#BFEFFF"), Color("#7FD0EE")], 46, 1.1)
	# The others on their raft.
	_raft()
	team(0.98)


func _draw_intro(t: float) -> void:
	now = t
	_raft()
	super(t)


func _raft() -> void:
	var tilt := sin(now * 2.0) * 0.012
	var raft := at(0.5, 0.98)
	for i in 9:
		bx(Rect2(u(0.03 + i * 0.105), raft.y - hh(0.02) + (i - 4) * tilt * u(0.1), u(0.1), hh(0.055)), WOOD_LIGHT if i % 2 else WOOD_DARK, 7.0, 2.0)


func _land(k: int, _total: int) -> Vector2:
	return at(0.3 - (k / 5) * 0.065, 0.38) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	_ellipse(Vector2(size.x / 2.0, desk + 150.0 * s), Vector2(u(0.56), 156.0 * s), UiTheme.OUTLINE)
	_ellipse(Vector2(size.x / 2.0, desk + 150.0 * s), Vector2(u(0.55), 152.0 * s), Color("#7C90A6"))
	for x in [0.16, 0.84]:
		ci(Vector2(u(x), desk + 74.0 * s), u(0.035), Color.WHITE)
		g.draw_circle(Vector2(u(x), desk + 76.0 * s), u(0.017), UiTheme.OUTLINE)
	_draw_plaque(desk + 6.0 * s, plaque)
