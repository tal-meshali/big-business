extends IdeaShow
## Each holder's tower grows a floor per share; the tallest one collects.


func _init() -> void:
	words = {"intro": ["OFFICE", "TOWERS"], "passed": "TALLEST TOWER!", "tied": "SAME HEIGHT!"}
	sounds = ["whoosh", "clank"]
	wipe = "slabs"
	wipe_color = Color("#3E5C76")
	plaque = "TOP OF THE CITY"
	lift = 0.16


func _place() -> void:
	sky([Color("#2A3C8F"), Color("#7C6BD6"), Color("#FF9F8A"), Color("#FFD79A")])
	ci(at(0.78, 0.18), u(0.11), Color("#FFF0C2"), 0.0)
	city(at(0, 0.98).y, hh(0.75), Color("#5B57A8"), Color("#8E86D8"), 5)
	ground(at(0, 0.98).y, Color("#3A3F5C"))
	for i in 7:
		g.draw_rect(Rect2(u(i * 0.17), at(0, 1.09).y, u(0.09), 5.0 * s), Color("#F5D76E"))


func _item() -> void:
	var all := []
	for i in n:
		all.append([i, sh["side"][i]["votes"], sh["side"][i]["seat"]])
	if who >= 0:
		all.insert(n / 2, [-1, sh["votes"], who])
	var many := all.size()
	var gap := minf(0.27, 0.96 / maxi(many, 1))
	var h := minf(hh(0.2), u(gap) * 1.12)
	for j in many:
		var i: int = all[j][0]
		var votes: int = all[j][1]
		var x := 0.5 + (j - (many - 1) / 2.0) * gap
		var tall: float = hh(0.62) * votes / maxf(sh["most"], 3.0) * back(ramp(VOTE_AT + j * 0.05, VOTE_AT + 0.5 + j * 0.05))
		if i < 0:
			tall += hh(0.06) * back(clampf(since / 0.3, 0.0, 1.0))
		var foot := at(x, 0.98) - Vector2(0, tall)
		var w := u(gap * 0.84)
		var c := _suit_color(all[j][2])
		bx(Rect2(foot.x - w / 2.0, foot.y, w, tall + 4.0 * s), c, 3.0, 2.5)
		var floors := maxi(1, votes) * 2
		for f in floors:
			for k in 3:
				var on := i < 0 and since > 0.0
				g.draw_rect(Rect2(foot.x - w * 0.36 + k * w * 0.27, foot.y + tall * (f + 0.25) / floors, w * 0.18, tall * 0.5 / floors), UiTheme.GOLD_PALE if on or (f + k + j) % 3 > 0 else c.darkened(0.4))
		bx(Rect2(foot.x - w * 0.56, foot.y - 4.0 * s, w * 1.12, 9.0 * s), c.lightened(0.3), 2.0)
		if i < 0:
			if since > 0.0:
				var pole := foot + Vector2(w * 0.4, 0)
				var up := back(clampf(since / 0.35, 0.0, 1.0)) * hh(0.24)
				ln(pole, pole - Vector2(0, up), Color.WHITE, 3.0)
				pg([pole - Vector2(0, up), pole + Vector2(w * 0.55, -up + hh(0.03) + sin(now * 9.0) * 4.0 * s), pole - Vector2(0, up - hh(0.06))], UiTheme.GOLD)
			burst(foot - Vector2(0, h * 0.4), u(0.4))
			boss(foot, h, true, false)
			_tags.append([who, foot + Vector2(0, 8.0 * s), w * 1.1])
		else:
			holder(i, foot, h, true, false)
			_tags.append([all[j][2], foot + Vector2(0, 8.0 * s), w * 1.1])


func _land(k: int, _total: int) -> Vector2:
	return _boss_foot + Vector2(-u(0.05) + (k / 6) * 22.0 * s, -3.0 * s - (k % 6) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.14), desk, u(0.72), size.y), Color("#4F7CAC"), 3.0, 3.0)
	for i in 12:
		g.draw_rect(Rect2(u(0.2 + (i % 4) * 0.165), desk + (84 + (i / 4) * 34) * s, u(0.1), 20.0 * s), UiTheme.GOLD_PALE)
	bx(Rect2(u(0.1), desk - 6.0 * s, u(0.8), 16.0 * s), Color("#A9C8E8"), 3.0)
	_draw_plaque(desk, plaque)
