extends IdeaShow
## Payday in the mail room: coins shoot up glass tubes to the majority.


func _init() -> void:
	words = {"intro": ["PAYDAY", "POST"], "passed": "SPECIAL DELIVERY!", "tied": "RETURN TO SENDER!"}
	sounds = ["whoosh", "clank"]
	wipe = "shutter"
	wipe_color = Color("#D9A441")
	plaque = "FIRST CLASS"
	keep_coins = true


func _place() -> void:
	sky([Color("#F2C879"), Color("#E8A95B")])
	# Pigeonholes full of letters.
	for r in 5:
		for c in 7:
			var p := Rect2(u(0.02 + c * 0.139), at(0, -0.02).y + r * hh(0.105), u(0.128), hh(0.095))
			bx(p, Color("#7A4A2A"), 3.0, 1.5)
			if (r * 3 + c * 5) % 4 > 0:
				bx(Rect2(p.position + p.size * Vector2(0.12, 0.42), p.size * Vector2(0.76, 0.5)), [Color.WHITE, Color("#BFE3F0"), Color("#FFD1DC")][(r + c) % 3], 1.0, 1.2)
	ground(at(0, 0.88).y, Color("#6E8FA8"))


func _item() -> void:
	bx(Rect2(u(0.14), at(0, 0.36).y, u(0.72), hh(0.16)), Color("#3A7CA5"), 6.0, 2.5)
	boss(at(0.5, 0.4), hh(0.34), false, false)
	bx(Rect2(u(0.1), at(0, 0.35).y, u(0.8), hh(0.045)), WOOD_LIGHT, 5.0, 2.5)
	tx("PAYROLL", at(0.5, 0.455), 19, Color.WHITE)
	for i in n:
		var pts := _tube(i)
		for layer in 2:
			var line := PackedVector2Array(pts)
			g.draw_polyline(line, UiTheme.OUTLINE if layer == 0 else Color("#D8F2F7"), (30.0 if layer == 0 else 25.0) * s, false)
		g.draw_polyline(PackedVector2Array(pts), Color(0.45, 0.75, 0.85, 0.6), 13.0 * s)
		var mouth: Vector2 = pts[0]
		bx(Rect2(mouth.x - 20.0 * s, mouth.y - 8.0 * s, 40.0 * s, 16.0 * s), UiTheme.GOLD, 4.0)
		if since > 0.0 and kind == "passed":
			smoke(mouth, u(0.05), since)
	if who >= 0:
		_tags.append([who, at(0.5, 0.36), u(0.4)])
	team()


func _tube(i: int) -> Array:
	var x := col(i, n)
	var left := i < n / 2.0 - 0.1 or (n == 1)
	var edge := (0.05 + 0.055 * i) if left else (0.95 - 0.055 * (n - 1 - i))
	return [at(x, 0.7), at(x, 0.6), at(edge, 0.6), at(edge, 0.29), at(0.2 if left else 0.8, 0.29), at(0.2 if left else 0.8, 0.33)]


func _way(i: int) -> Array:
	return _tube(i)


func _land(k: int, _total: int) -> Vector2:
	var side := -1.0 if (k / 5) % 2 == 0 else 1.0
	return at(0.5 + side * (0.2 + 0.06 * (k / 10)), 0.345) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.05), desk, u(0.9), size.y), Color("#FFFDF4"), 4.0, 3.0)
	pg([Vector2(u(0.05), desk), Vector2(u(0.95), desk), Vector2(u(0.5), desk + 110.0 * s)], Color("#E9E2F5"), 3.0)
	_draw_plaque(desk, plaque)
