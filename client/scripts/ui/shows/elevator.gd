extends IdeaShow
## The race to the top floor: each lift goes up a floor per share.


func _init() -> void:
	words = {"intro": ["GOING", "UP"], "passed": "TOP FLOOR!", "tied": "STUCK LIFTS!"}
	sounds = ["whoosh", "turn"]
	wipe = "doors"
	plaque = "PENTHOUSE OWNER"


func _place() -> void:
	sky([Color("#F7D9C4"), Color("#EAB8A0")])
	for i in 5:
		var y := at(0, 0.02 + i * 0.2).y
		g.draw_rect(Rect2(-20, y, size.x + 40, hh(0.2)), [Color("#FFE7A8"), Color("#CDE7F0"), Color("#F6CBD8"), Color("#D5E8C8"), Color("#E3D6F2")][i])
		g.draw_rect(Rect2(-20, y + hh(0.183), size.x + 40, hh(0.017)), Color("#8A6F80"))
		# A bit of office on every floor.
		bx(Rect2(u(0.01), y + hh(0.1), u(0.09), hh(0.083)), WOOD_LIGHT, 3.0, 1.5)
		bx(Rect2(u(0.025), y + hh(0.045), u(0.06), hh(0.05)), Color("#33406B"), 3.0, 1.5)
		ci(Vector2(u(0.95), y + hh(0.09)), u(0.032), Color("#5FAE6B"), 1.5)
		bx(Rect2(u(0.93), y + hh(0.13), u(0.04), hh(0.053)), Color("#D9765A"), 2.0, 1.5)
	ground(at(0, 1.02).y, Color("#6B5B73"))


func _item() -> void:
	var all := []
	for i in n:
		all.append([i, sh["side"][i]["votes"]])
	if who >= 0:
		all.insert(n / 2, [-1, sh["votes"]])
	var many := all.size()
	var w := minf(0.24, 0.76 / maxi(many, 1))
	var tall := hh(0.185)
	for j in many:
		var i: int = all[j][0]
		var x := col(j, many, 0.5, 0.78)
		var shaft := Rect2(u(x - w * 0.42), at(0, 0.02).y, u(w * 0.84), hh(1.0))
		bx(shaft, Color(0.16, 0.13, 0.25, 0.85), 3.0, 2.5)
		for k in 5:
			tx(str(5 - k), Vector2(shaft.get_center().x, at(0, 0.11 + k * 0.2).y), 22, Color(1, 1, 1, 0.16))
		var floors: float = 2.9 * float(all[j][1]) / maxf(sh["most"], 3.0)
		var up := floors * smoothstep(0.0, 1.0, ramp(VOTE_AT + 0.1, hit - 0.1))
		if i < 0 and since > 0.0:
			up += (4.0 - floors) * out(clampf(since / 0.35, 0.0, 1.0))
		var foot := Vector2(u(x), at(0, 1.0 - up * 0.2).y)
		g.draw_line(Vector2(u(x), shaft.position.y), foot - Vector2(0, tall), Color("#DDE6EE"), 3.0 * s)
		var cab := Rect2(u(x - w * 0.38), foot.y - tall, u(w * 0.76), tall)
		bx(cab, Color("#FFF3C4") if i >= 0 or since < 0.0 else UiTheme.GOLD, 5.0, 2.5)
		var h := minf(tall * 0.8, u(w) * 1.02)
		if i < 0:
			burst(foot - Vector2(0, tall * 0.5), u(0.35))
			boss(foot - Vector2(0, 5.0 * s), h, true, false, {"side": 1.0})
			_tags.append([who, foot - Vector2(0, 3.0 * s), u(w * 0.9)])
		else:
			holder(i, foot - Vector2(0, 5.0 * s), h, true, false)
			_tags.append([sh["side"][i]["seat"], foot - Vector2(0, 3.0 * s), u(w * 0.9)])
	lg(at(0.05, -0.05), u(0.04))
	lg(at(0.95, -0.05), u(0.04))


func _land(k: int, _total: int) -> Vector2:
	return _boss_foot + Vector2(-_boss_h * 0.4 - (k / 6) * 20.0 * s, -(k % 6) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.08), desk, u(0.84), size.y), Color("#C9B3DE"), 8.0, 3.0)
	bx(Rect2(u(0.02), desk - 4.0 * s, u(0.96), 18.0 * s), UiTheme.GOLD, 6.0, 2.5)
	_draw_plaque(desk, plaque)
