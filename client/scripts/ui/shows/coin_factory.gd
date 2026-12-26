extends IdeaShow
## A factory: copper goes in on the belt, the press comes down, gold comes out.


func _init() -> void:
	words = {"intro": ["COIN", "FACTORY"], "passed": "FRESHLY MINTED!", "tied": "MACHINE STOPPED!"}
	sounds = ["clank", "clank"]
	wipe = "shutter"
	wipe_color = Color("#5B7083")
	plaque = "FACTORY OWNER"


func _place() -> void:
	sky([Color("#33475B"), Color("#6C8AA3")])
	for r in 14:
		for c in 7:
			g.draw_rect(Rect2(u(c * 0.16 - 0.08 * (r % 2)), r * hh(0.09), u(0.155), hh(0.082)), Color(1, 1, 1, 0.035))
	for i in 3:
		bx(Rect2(u(0.06 + i * 0.32), at(0, -0.12).y, u(0.24), hh(0.13)), Color("#4F6B84"), 3.0)
		g.draw_line(Vector2(u(0.18 + i * 0.32), at(0, -0.12).y), Vector2(u(0.18 + i * 0.32), at(0, 0.01).y), UiTheme.OUTLINE, 3.0 * s)
	ground(at(0, 0.9).y, Color("#3E4C5E"))
	for i in 12:
		if i % 2 == 0:
			pg([at(i / 12.0, 0.9), at((i + 1) / 12.0, 0.9), at((i + 0.5) / 12.0, 0.925), at((i - 0.5) / 12.0, 0.925)], UiTheme.GOLD, 0.0)


func _item() -> void:
	var works := kind == "passed" or since < 0.0
	var roll := now * 3.0 if works else hit * 3.0
	# Upstairs, the owner.
	bx(Rect2(u(0.52), at(0, 0.32).y, u(0.48), hh(0.035)), Color("#C98B4B"), 3.0)
	for x in [0.56, 0.96]:
		ln(at(x, 0.34), at(x, 0.9), Color("#7B8FA3"), 7.0)
	boss(at(0.73, 0.32), hh(0.3))
	# Gears behind the machine.
	gear(at(0.1, 0.14), u(0.13), roll, UiTheme.COPPER_RIM.lightened(0.3))
	gear(at(0.3, 0.075), u(0.09), -roll * 1.4 + 0.1, Color("#9FB3C6"))
	# The belt.
	var y := at(0, 0.62).y
	bx(Rect2(u(-0.02), y, u(1.04), hh(0.055)), Color("#2A3140"), 14.0, 2.5)
	for i in 9:
		wheel(Vector2(u(0.03 + i * 0.118), y + hh(0.0275)), hh(0.02), roll * 2.0, Color("#9FB3C6"))
	for i in 12:
		var x := fposmod(i / 12.0 + roll * 0.06, 1.0)
		g.draw_rect(Rect2(u(x), y - 3.0 * s, u(0.02), 5.0 * s), Color("#55617A"))
	# The press, with the company on it.
	var slam := 0.0
	if kind == "passed":
		slam = pow(ramp(hit - 0.1, hit), 2.0) if since < 0.0 else absf(cos(since * 7.5))
		# It stops at the top of its third stroke.
		if since > PI * 3.5 / 7.5:
			slam = 0.0
	var head := at(0.38, 0.33) + Vector2(0, hh(0.17) * slam)
	bx(Rect2(u(0.2), at(0, 0.2).y, u(0.36), hh(0.1)), Companies.color_of(company), 6.0, 2.5)
	ln(at(0.24, 0.28), at(0.24, 0.62), Color("#9FB3C6"), 9.0)
	ln(at(0.52, 0.28), at(0.52, 0.62), Color("#9FB3C6"), 9.0)
	ln(at(0.38, 0.28), head, Color("#DDE6EE"), 18.0)
	bx(Rect2(head.x - u(0.12), head.y, u(0.24), hh(0.08)), Color("#7B8FA3"), 5.0, 2.5)
	lg(at(0.38, 0.25), hh(0.043))
	for i in 3:
		ci(at(0.23 + i * 0.022, 0.215), 4.0 * s, [Color("#6BF08E"), UiTheme.GOLD, Color("#FF6B6B")][i] if (i < 2) == works else Color("#3A4658"), 1.0)
	if since > 0.0 and kind == "passed":
		burst(at(0.38, 0.6), u(0.3))
		smoke(at(0.38, 0.6), u(0.07), fposmod(since, 0.42) + 0.1)
	elif since > 0.0:
		smoke(at(0.38, 0.22), u(0.07), since, Color(0.25, 0.25, 0.3, 0.8))
	team()


func _way(i: int) -> Array:
	return [_feet[i], at(minf(col(i, n), 0.16), 0.6), at(0.38, 0.6), at(0.9, 0.6), at(0.93, 0.31)]


func _land(k: int, _total: int) -> Vector2:
	return at(0.92 - (k / 5) * 0.07, 0.315) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, t: float) -> void:
	gear(Vector2(u(0.12), desk + 40.0 * s), u(0.16), t, Color("#9FB3C6"))
	gear(Vector2(u(0.88), desk + 40.0 * s), u(0.16), -t, UiTheme.COPPER_RIM.lightened(0.3))
	bx(Rect2(u(0.14), desk, u(0.72), size.y), Color("#7B8FA3"), 6.0, 3.0)
	_draw_plaque(desk, plaque)
