extends IdeaShow
## Hot-air balloons: more shares, more lift. One rises above the clouds.


func _init() -> void:
	words = {"intro": ["RISING", "VALUE"], "passed": "SKY HIGH!", "tied": "NO WIND!"}
	sounds = ["whoosh", "steam"]
	wipe = "clouds"
	wipe_color = Color("#FFFFFF")
	plaque = "ABOVE THEM ALL"
	keep_coins = false


func _place() -> void:
	sky([Color("#5AA9E6"), Color("#A8DCF5"), Color("#FFE5D4")])
	for q in [[0.15, 0.05, 0.08], [0.85, 0.2, 0.07], [0.3, 0.42, 0.06], [0.75, 0.6, 0.08]]:
		cloud(at(q[0], q[1]), u(q[2]), Color(1, 1, 1, 0.75))
	hills(at(0, 0.92).y, hh(0.05), Color("#8CC98E"))
	hills(at(0, 1.02).y, hh(0.04), Color("#5FAE6B"), 2.0)


func _item() -> void:
	var all := []
	for i in n:
		all.append([i, sh["side"][i]["votes"], sh["side"][i]["seat"]])
	if who >= 0:
		all.insert(n / 2, [-1, sh["votes"], who])
	var many := all.size()
	var w := minf(0.32, 0.98 / maxi(many, 1))
	for pass_i in 2:
		for j in many:
			var i: int = all[j][0]
			if (i < 0) != (pass_i == 1):
				continue
			var r := u(w * 0.47) if i >= 0 else u(w * 0.53)
			var ph := minf(u(w) * 1.15, hh(0.2))
			var up: float = 0.38 * float(all[j][1]) / maxf(sh["most"], 3.0) * smoothstep(0.0, 1.0, ramp(VOTE_AT, hit - 0.1))
			if i < 0 and since > 0.0:
				up += 0.08 * back(clampf(since / 0.5, 0.0, 1.0))
			elif since > 0.0 and who >= 0:
				up -= 0.05 * out(clampf(since / 0.5, 0.0, 1.0))
			var sway := Vector2(sin(now * 1.7 + j) * 5.0, cos(now * 1.3 + j) * 5.0) * s
			var foot := at(0.5 + (j - (many - 1) / 2.0) * w, 0.98 - up) + sway
			var top := foot - Vector2(0, ph * 0.9 + r * 1.15)
			var c := _suit_color(all[j][2]) if i >= 0 else Companies.color_of(company)
			for x in [-1.0, 1.0]:
				g.draw_line(foot + Vector2(x * r * 0.5, -ph * 0.2), top + Vector2(x * r * 0.75, r * 0.6), UiTheme.OUTLINE, 2.5 * s)
			ci(top, r, c, 2.5)
			pg([top + Vector2(-r * 0.78, r * 0.6), top + Vector2(r * 0.78, r * 0.6), top + Vector2(r * 0.3, r * 1.15), top + Vector2(-r * 0.3, r * 1.15)], c)
			for k in 2:
				_ellipse(top, Vector2(r * (0.66 - k * 0.4), r * 0.96), c.lightened(0.28) if k == 0 else c)
			if i < 0:
				lg(top, r * 0.5)
			if since > 0.0 and i < 0 and kind == "passed":
				pg([foot + Vector2(-r * 0.12, -ph * 0.98), foot + Vector2(r * 0.12, -ph * 0.98), foot + Vector2(0, -ph * (1.15 + 0.05 * sin(now * 40.0)))], Color("#FFB02E"), 0.0)
			if i < 0:
				boss(foot, ph, false, false, {"side": 1.0})
			else:
				holder(i, foot, ph, false, false)
			bx(Rect2(foot.x - r * 0.62, foot.y - ph * 0.26, r * 1.24, ph * 0.4), Color("#C98B4B"), 5.0, 2.5)
			_tags.append([all[j][2], foot - Vector2(0, ph * 0.18), u(w)])


func _land(_k: int, _total: int) -> Vector2:
	return _boss_foot - Vector2(0, _boss_h * 0.25)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.12), desk, u(0.76), size.y), Color("#C98B4B"), 10.0, 3.0)
	for r in 5:
		for c in 8:
			g.draw_line(Vector2(u(0.15 + c * 0.09), desk + (30 + r * 30) * s), Vector2(u(0.21 + c * 0.09), desk + (30 + r * 30) * s), Color("#9C6530"), 5.0 * s)
	bx(Rect2(u(0.08), desk - 6.0 * s, u(0.84), 20.0 * s), WOOD_EDGE, 8.0, 2.5)
	_draw_plaque(desk, plaque)
