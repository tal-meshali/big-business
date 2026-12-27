extends IdeaShow
## The money tree: a good shake, and the harvest falls in one basket.


func _init() -> void:
	words = {"intro": ["MONEY", "TREE"], "passed": "HARVEST TIME!", "tied": "NOT RIPE YET!"}
	sounds = ["deal", "spark"]
	wipe = "clouds"
	wipe_color = Color("#7CCB7F")
	plaque = "GREENEST THUMB"


func _place() -> void:
	sky([Color("#7FD1F0"), Color("#E3F7E8")])
	ci(at(0.12, 0.0), u(0.09), Color("#FFE27A"), 0.0)
	hills(at(0, 0.55).y, hh(0.05), Color("#A8DDA0"), 1.0)
	hills(at(0, 0.61).y, hh(0.02), Color("#79C47C"), 2.4)
	for i in 14:
		var p := at(fposmod(i * 0.37, 1.0), 0.76 + (i % 5) * 0.06)
		g.draw_circle(p, 4.5 * s, [Color("#FF8FB0"), Color.WHITE, UiTheme.GOLD][i % 3], true, -1.0, true)


func _item() -> void:
	var shake_by := sin(since * 38.0) * ring(0.7) * 9.0 * s if kind == "passed" else 0.0
	var root := at(0.6, 0.67)
	var crown := at(0.6, 0.2) + Vector2(shake_by, 0)
	pg([root + Vector2(-u(0.1), 0), root + Vector2(-u(0.045), -hh(0.12)), crown + Vector2(-u(0.05), 0), crown + Vector2(u(0.05), 0), root + Vector2(u(0.045), -hh(0.12)), root + Vector2(u(0.1), 0)], Color("#8A5A34"), 3.0)
	var leaves := [[0.0, -0.09, 0.17], [-0.19, 0.0, 0.14], [0.19, 0.0, 0.14], [-0.09, 0.08, 0.13], [0.1, 0.08, 0.13]]
	for q in leaves:
		ci(crown + Vector2(u(q[0]), u(q[1])), u(q[2]), Color("#3E9E57"), 5.0)
	for q in leaves:
		g.draw_circle(crown + Vector2(u(q[0]), u(q[1])), u(q[2]) - 2.0 * s, Color("#4DB566"), true, -1.0, true)
		g.draw_circle(crown + Vector2(u(q[0] - 0.02), u(q[1] - 0.03)), u(q[2] * 0.6), Color("#6BCB7C"), true, -1.0, true)
	lg(crown, u(0.1))
	for i in 15:
		var a := i * 2.4
		var p := crown + Vector2(cos(a) * u(0.12 + 0.012 * i), sin(a) * u(0.09 + 0.008 * i))
		if since > 0.0 and kind == "passed":
			var f := clampf((since - i * 0.035) / 0.7, 0.0, 1.0)
			p = p.lerp(Vector2(at(0.24 + 0.03 * (i % 4), 0).x if i % 3 == 0 else p.x, at(0, 0.66).y), f * f)
			if f >= 1.0:
				continue
		CapitalChip.coin(g, p, u(0.024), i % 2 == 0 or since < 0.0)
	if who >= 0:
		var foot := at(0.24, 0.67)
		var h := hh(0.33)
		var shaking := reach(foot, h, Vector2(root.x - u(0.07) + shake_by * 0.3, at(0, 0.5).y))
		boss(foot, h, true, true, {"grip": shaking.lerp(reach(foot, h, foot + Vector2(h * 0.4, -h * 0.75)), smoothstep(0.6, 0.85, since))})
		var b := at(0.42, 0.67)
		for i in 5:
			CapitalChip.coin(g, b + Vector2((i - 2) * u(0.03), -hh(0.075) + absf(i - 2) * 4.0 * s), u(0.026), true)
		pg([b + Vector2(-u(0.09), -hh(0.07)), b + Vector2(u(0.09), -hh(0.07)), b + Vector2(u(0.065), 0), b + Vector2(-u(0.065), 0)], Color("#D9A066"), 2.5)
		for i in 2:
			g.draw_line(b + Vector2(-u(0.078), -hh(0.045 - i * 0.022)), b + Vector2(u(0.078), -hh(0.045 - i * 0.022)), Color("#A97842"), 3.0 * s)
	if since > 0.0 and kind != "passed":
		for i in 6:
			var f := fposmod(since * 0.5 + i * 0.17, 1.0)
			tf(crown + Vector2(u(0.3 * sin(i * 2.1 + f * 3.0)), hh(0.5 * f)), f * 6.0 + i)
			_ellipse(Vector2.ZERO, Vector2(u(0.022), u(0.011)), Color("#6BCB7C"))
			un()
	team()


func _way(i: int) -> Array:
	return [_feet[i], at(0.62, 0.15), at(0.42, 0.55)]


func _land(k: int, _total: int) -> Vector2:
	return at(0.42 + ((k % 5) - 2) * 0.03, 0.595 - 0.012 * (k / 5))


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for i in 11:
		CapitalChip.coin(g, Vector2(u(0.12 + i * 0.076), desk - 2.0 * s - (i % 2) * 9.0 * s), 17.0 * s, true)
	pg([Vector2(u(0.04), desk), Vector2(u(0.96), desk), Vector2(u(0.86), size.y + 40), Vector2(u(0.14), size.y + 40)], Color("#D9A066"), 3.0)
	for i in 4:
		g.draw_line(Vector2(u(0.09), desk + (22 + i * 32) * s), Vector2(u(0.91), desk + (22 + i * 32) * s), Color("#A97842"), 5.0 * s)
	_draw_plaque(desk, plaque)
