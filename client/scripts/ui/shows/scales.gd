extends IdeaShow
## The great scales: the biggest holding tips the beam, and coins slide down.


func _init() -> void:
	words = {"intro": ["WEIGH", "IN"], "passed": "HEAVYWEIGHT!", "tied": "BALANCED!"}
	sounds = ["whoosh", "clank"]
	wipe = "slabs"
	wipe_color = Color("#8A6BBE")
	plaque = "CARRIES THE WEIGHT"


func _place() -> void:
	sky([Color("#6C4BA8"), Color("#B58BDB"), Color("#F3C9DD")])
	for i in 6:
		g.draw_circle(at(0.5, 0.3), u(0.8 - i * 0.11), Color(1, 1, 1, 0.045))
	for x in [0.06, 0.94]:
		bx(Rect2(u(x - 0.05), at(0, -0.1).y, u(0.1), hh(1.0)), Color("#EFE6F7"), 4.0, 2.5)
		bx(Rect2(u(x - 0.075), at(0, -0.12).y, u(0.15), hh(0.04)), UiTheme.GOLD, 4.0)
	ground(at(0, 0.9).y, Color("#6A4C93"))


func _item() -> void:
	var pivot := at(0.5, 0.16)
	var a := sin(now * 2.4) * 0.05
	if since > 0.0:
		a = (-0.27 * _back_out(clampf(since / 0.5, 0.0, 1.0))) if who >= 0 else sin(since * 6.0) * 0.06 * exp(-since * 2.0)
	ln(pivot, at(0.5, 0.93), UiTheme.GOLD, 15.0)
	bx(Rect2(u(0.33), at(0, 0.9).y, u(0.34), hh(0.05)), UiTheme.GOLD, 8.0, 2.5)
	var arm := Vector2.from_angle(a) * u(0.265)
	var left := pivot - arm
	var right := pivot + arm
	ln(left, right, UiTheme.GOLD, 12.0)
	lg(pivot, u(0.085))
	# Majority on the left, the rest on the right.
	var drop := hh(0.42)
	for q in [[left, 0.19], [right, 0.19]]:
		var p: Vector2 = q[0] + Vector2(0, drop)
		var w := u(q[1])
		for x in [-1.0, 1.0]:
			g.draw_line(q[0], p + Vector2(x * w, 0), UiTheme.OUTLINE, 3.0 * s, true)
	var pan := left + Vector2(0, drop)
	boss(pan, hh(0.33), true, false, {"side": 1.0})
	var other := right + Vector2(0, drop)
	var back_row := mini(n, 3) if n > 3 else 0
	for i in n:
		var row := 0 if i < back_row else 1
		var in_row := back_row if row == 0 else n - back_row
		var j := i if row == 0 else i - back_row
		var h := minf(hh(0.2), u(0.42 / maxi(in_row, 1)) * 1.05)
		var foot := other + Vector2((j - (in_row - 1) / 2.0) * u(minf(0.18, 0.42 / maxi(in_row, 1))) - u(0.025), -h * 1.0 if row == 0 else 0.0)
		holder(i, foot, h, true, false)
		_tags.append([sh["side"][i]["seat"], foot + Vector2(0, 0.0 if row == 0 else 6.0 * s), u(0.22)])
	for p in [pan, other]:
		var bowl := [p + Vector2(-u(0.205), 0)]
		for i in 13:
			bowl.append(p + Vector2.from_angle(PI - PI * i / 12.0) * Vector2(u(0.205), hh(0.07)))
		pg(bowl, UiTheme.GOLD, 3.0)
	if who >= 0:
		_tags.append([who, pan + Vector2(0, 8.0 * s), u(0.36)])
	if since > 0.0 and since < 0.4 and who >= 0:
		smoke(pan + Vector2(0, hh(0.08)), u(0.07), since * 2.0)


func _way(i: int) -> Array:
	var arm := Vector2.from_angle(-0.27) * u(0.265)
	return [_feet[i], at(0.5, 0.16) + arm - Vector2(0, 10.0 * s), at(0.5, 0.16) - arm - Vector2(0, 10.0 * s)]


func _land(k: int, _total: int) -> Vector2:
	return _boss_foot + Vector2(-u(0.15) - (k / 5) * 18.0 * s, -4.0 * s - (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	var bowl := [Vector2(u(0.04), desk)]
	for i in 17:
		bowl.append(Vector2(size.x / 2.0, desk) + Vector2.from_angle(PI - PI * i / 16.0) * Vector2(u(0.46), 150.0 * s))
	bx(Rect2(u(0.42), desk + 130.0 * s, u(0.16), size.y), WOOD_LIGHT, 3.0, 3.0)
	pg(bowl, UiTheme.GOLD_PALE, 3.0)
	_draw_plaque(desk, plaque)
