extends IdeaShow
## The stock exchange: the majority rings the opening bell on the balcony.


func _init() -> void:
	words = {"intro": ["OPENING", "BELL"], "passed": "DING DING DING!", "tied": "MARKET CLOSED!"}
	sounds = ["", "bell"]
	wipe = "curtain"
	wipe_color = Color("#2B4FA8")
	plaque = "RANG THE BELL"


func _place() -> void:
	sky([Color("#14235C"), Color("#2F55B8"), Color("#5F8FE0")])
	for i in 5:
		var x := i / 4.0
		bx(Rect2(u(x) - u(0.055), at(0, -0.3).y, u(0.11), hh(1.2)), Color("#EFE6D2"), 3.0)
		for k in 3:
			g.draw_line(Vector2(u(x) + (k - 1) * u(0.028), at(0, -0.3).y), Vector2(u(x) + (k - 1) * u(0.028), at(0, 0.9).y), Color("#C9BB9C"), 3.0 * s)
	ground(at(0, 0.9).y, Color("#8A5B3A"))
	for i in 9:
		g.draw_line(at(0.5 + (i - 4) * 0.12, 0.9), at(0.5 + (i - 4) * 0.3, 1.3), Color("#6E4529"), 2.0 * s)


func _item() -> void:
	var top := at(0.5, 0.43)
	var foot := at(0.33, 0.45)
	var h := hh(0.33)
	var swing := sin(since * 15.0) * 0.55 * exp(-since * 1.3) if since > 0.0 and kind == "passed" and not still else 0.0
	var hang := at(0.7, 0.0)
	var pull := out(ramp(hit - 0.35, hit)) * 14.0 * s
	boss(foot, h, false, true, {"grip": reach(foot, h, at(0.53, 0.27) + Vector2(0, pull), false)})
	# The bell on its beam, its cord in the hand of the majority.
	box_at(hang + Vector2(0, -u(0.01)), 0.42, 0.035, WOOD_DARK)
	tf(hang, swing)
	var b := u(0.13)
	pg([Vector2(-b * 0.35, b * 0.25), Vector2(b * 0.35, b * 0.25), Vector2(b * 0.55, b * 0.7), Vector2(b * 0.65, b * 1.35), Vector2(b, b * 1.75), Vector2(-b, b * 1.75), Vector2(-b * 0.65, b * 1.35), Vector2(-b * 0.55, b * 0.7)], UiTheme.GOLD, 3.0)
	pg([Vector2(-b * 0.3, b * 0.5), Vector2(-b * 0.12, b * 0.5), Vector2(-b * 0.25, b * 1.45), Vector2(-b * 0.5, b * 1.45)], UiTheme.GOLD_PALE, 0.0)
	ci(Vector2(-swing * b, b * 1.9), b * 0.22, WOOD_EDGE)
	un()
	ln(hang + Vector2(-b * 0.3, b * 0.4), at(0.53, 0.27) + Vector2(0, pull), Color("#D64550"), 3.0)
	for i in 3:
		if since > 0.0 and since < 1.2 and kind == "passed":
			var k := fposmod(since * 1.6 + i / 3.0, 1.0)
			g.draw_arc(hang + Vector2(0, b), b * (1.2 + k * 1.5), -0.5, 0.9, 16, Color(UiTheme.GOLD_PALE, 1.0 - k), 5.0 * s, true)
			g.draw_arc(hang + Vector2(0, b), b * (1.2 + k * 1.5), PI - 0.9, PI + 0.5, 16, Color(UiTheme.GOLD_PALE, 1.0 - k), 5.0 * s, true)
	bx(Rect2(u(0.06), top.y, u(0.88), hh(0.17)), Color("#EFE6D2"), 5.0, 3.0)
	bx(Rect2(u(0.03), top.y - 7.0 * s, u(0.94), 15.0 * s), UiTheme.GOLD, 4.0)
	bx(Rect2(u(0.13), top.y + hh(0.06), u(0.74), hh(0.085)), Color("#10182E"), 4.0)
	# The board has the outcome only once the bell has rung.
	var board := Companies.name_of(company)
	if since >= 0.0:
		board += "  +%d" % sh["total"] if kind == "passed" else "  0"
	tx(board, at(0.5, 0.532), 15, UiTheme.CREAM if since < 0.0 else (Color("#6BF08E") if kind == "passed" else Color("#FF7A7A")), 0.7)
	team()
	if kind == "passed":
		spray(at(0.5, 0.35), [UiTheme.CREAM, UiTheme.GOLD, Color("#FF7A9A"), Color("#7AE0FF")], 34, 1.1)


func _land(k: int, _total: int) -> Vector2:
	return at(0.5 + (k / 5) * 0.075, 0.415) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.04), desk, u(0.92), size.y), Color("#EFE6D2"), 5.0, 3.0)
	bx(Rect2(u(0.0), desk - 8.0 * s, u(1.0), 17.0 * s), UiTheme.GOLD, 4.0)
	_draw_plaque(desk, plaque)
