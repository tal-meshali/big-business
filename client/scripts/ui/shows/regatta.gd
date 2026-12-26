extends IdeaShow
## A yacht race: the more shares, the further ahead at the line.


func _init() -> void:
	words = {"intro": ["YACHT", "RACE"], "passed": "PLAIN SAILING!", "tied": "NO WIND TODAY!"}
	sounds = ["whoosh", "splash"]
	wipe = "wave"
	wipe_color = Color("#2A9DC4")
	plaque = "FIRST ASHORE"


func _place() -> void:
	sky([Color("#FF9E6B"), Color("#FFD59E"), Color("#FFF1D6")], -40.0, at(0, 0.24).y)
	ci(at(0.2, 0.12), u(0.12), Color("#FFFBE8"), 0.0)
	hills(at(0, 0.2).y, hh(0.05), Color("#C98BA6"), 1.5)
	sky([Color("#3FB5D6"), Color("#1E7FA8")], at(0, 0.22).y)


func _item() -> void:
	for i in 30:
		var p := at(fposmod(i * 0.37 - now * 0.12, 1.1) - 0.05, 0.27 + i * 0.027)
		g.draw_line(p, p + Vector2(u(0.05), 0), Color(1, 1, 1, 0.35), 3.0 * s, true)
	# The line: two buoys and a chequered rope.
	for i in 16:
		var p := at(0.88, 0.25 + i * 0.05)
		g.draw_rect(Rect2(p, Vector2(u(0.018), hh(0.025))), Color.WHITE)
		g.draw_rect(Rect2(p + Vector2(u(0.018), hh(0.025)), Vector2(u(0.018), hh(0.025))), Color.WHITE)
	ci(at(0.9, 0.24), u(0.035), Color("#E3263A"))
	var all := []
	for i in n:
		all.append([i, sh["side"][i]["votes"], sh["side"][i]["seat"]])
	if who >= 0:
		all.insert(mini(1, n), [-1, sh["votes"], who])
	var many := all.size()
	var lane := minf(0.27, 0.8 / maxi(many, 1))
	for j in many:
		var i: int = all[j][0]
		var go := smoothstep(0.0, 1.0, ramp(0.1, hit))
		var x: float = lerpf(0.05, 0.14 + 0.5 * float(all[j][1]) / maxf(sh["most"], 3.0), go)
		if i < 0:
			x += 0.1 * out(clampf(since / 0.5, 0.0, 1.0))
		elif who < 0 and since > 0.0:
			x -= 0.0
		var y := 0.99 - (many - 1 - j) * lane
		var bob := sin(now * 2.6 + j * 1.4)
		_boat(at(x, y) + Vector2(0, bob * 5.0 * s), hh(lane) * 1.02, i, all[j][2], bob * 0.04)


func _boat(p: Vector2, tall: float, i: int, seat: int, lean: float) -> void:
	var c := Companies.color_of(company) if i < 0 else _suit_color(seat)
	var calm := who < 0 and since > 0.0
	var mast := p + Vector2(tall * 0.32, -tall * 0.2)
	var tip := mast + Vector2(lean * tall, -tall * 0.95)
	ln(mast, tip, WOOD_EDGE, 4.0)
	var belly := tall * (0.1 if calm else 0.5)
	pg([tip, tip + Vector2(belly * 0.7, tall * 0.35), mast + Vector2(belly, -tall * 0.12), mast + Vector2(3.0, -tall * 0.12)], c if i < 0 else Color.WHITE, 2.5)
	if i < 0:
		lg(mast + Vector2(belly * 0.42, -tall * 0.38), tall * 0.13)
	var foot := p + Vector2(-tall * 0.08, -tall * 0.12)
	var h := tall * 0.86
	if i < 0:
		boss(foot, h, false, false)
	else:
		holder(i, foot, h, false, false, {"side": -1.0})
	pg([p + Vector2(-tall * 0.62, -tall * 0.24), p + Vector2(tall * 0.92, -tall * 0.24), p + Vector2(tall * 0.62, tall * 0.03), p + Vector2(-tall * 0.42, tall * 0.03)], c, 2.5)
	for k in 6:
		g.draw_circle(p + Vector2((k - 2.3) * tall * 0.24, tall * 0.05 + sin(now * 5.0 + k) * 2.0 * s), tall * 0.09, Color(1, 1, 1, 0.75), true, -1.0, true)
	if i < 0 and since > 0.0:
		spray(p + Vector2(tall * 0.8, 0), [Color.WHITE, Color("#BFEFFF")], 20, 0.6)
	_tags.append([seat, p + Vector2(tall * 0.02, -tall * 0.2), tall * 1.2])


func _land(k: int, _total: int) -> Vector2:
	return _boss_foot + Vector2(-_boss_h * 0.48 - (k / 5) * 20.0 * s, -_boss_h * 0.12 - (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	pg([Vector2(u(0.02), desk), Vector2(u(0.98), desk), Vector2(u(0.8), size.y + 40), Vector2(u(0.2), size.y + 40)], Color.WHITE, 3.0)
	bx(Rect2(u(0.0), desk - 6.0 * s, u(1.0), 18.0 * s), Color("#C98B4B"), 6.0, 2.5)
	_draw_plaque(desk, plaque)
