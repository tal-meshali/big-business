extends IdeaShow
## The evening news announces who took over; the payers watch from the couch.


func _init() -> void:
	words = {"intro": ["BREAKING", "NEWS"], "passed": "HEADLINE NEWS!", "tied": "NO NEWS TODAY!"}
	sounds = ["turn", "stamp"]
	wipe = "slabs"
	wipe_color = Color("#C8202F")
	plaque = "PERSON OF THE YEAR"


func _place() -> void:
	sky([Color("#2C6E6A"), Color("#4FA094")])
	for i in 9:
		g.draw_rect(Rect2(u(i * 0.125), 0, u(0.055), size.y), Color(1, 1, 1, 0.06))
	ground(at(0, 0.86).y, Color("#B9764A"))
	_ellipse(at(0.5, 1.02), Vector2(u(0.5), hh(0.1)), Color("#F0D9B5"))
	# The set on its stand.
	bx(Rect2(u(0.2), at(0, 0.6).y, u(0.6), hh(0.1)), WOOD_DARK, 4.0, 2.5)
	bx(Rect2(u(0.03), at(0, -0.02).y, u(0.94), hh(0.62)), Color("#2B2540"), 18.0, 3.0)


func _item() -> void:
	var tv := Rect2(u(0.065), at(0, 0.02).y, u(0.87), hh(0.54))
	bx(tv, Color("#1F3F9E"), 10.0, 2.0)
	# The studio.
	for i in 6:
		g.draw_line(Vector2(tv.position.x + tv.size.x * i / 5.0, tv.position.y + 4.0), Vector2(tv.position.x + tv.size.x * i / 5.0, tv.end.y - 4.0), Color(1, 1, 1, 0.07), 2.0 * s)
	ci(at(0.74, 0.19), u(0.155), Color("#3E68D8"))
	lg(at(0.74, 0.19), u(0.13 + 0.012 * sin(now * 6.0)))
	var foot := at(0.33, 0.43)
	burst(at(0.33, 0.28), u(0.42))
	boss(foot, hh(0.33), false, false)
	bx(Rect2(tv.position.x + u(0.03), at(0, 0.4).y, u(0.55), hh(0.08)), Color("#DDE6FF"), 6.0, 2.0)
	if who >= 0:
		_tags.append([who, at(0.33, 0.415), u(0.5)])
	# The banner slides in with the headline.
	var slide := out(ramp(VOTE_AT, VOTE_AT + 0.25))
	var y := at(0, 0.475).y
	var w := (tv.size.x - 8.0 * s) * slide
	if w > 20.0:
		g.draw_rect(Rect2(tv.position.x + 4.0 * s, y, w, hh(0.075)), Color("#D91E36") if since < 0.0 else UiTheme.GOLD)
		if slide > 0.95:
			var said := "WHO OWNS IT?" if since < 0.0 else ("NOBODY IN CHARGE" if who < 0 else ("YOU TAKE CHARGE" if who == _my_seat else "%s TAKES CHARGE" % _name(who, 12).to_upper()))
			tx(said, Vector2(tv.get_center().x, y + hh(0.038)), 17, Color.WHITE if since < 0.0 else UiTheme.OUTLINE, 0.8)
	if fposmod(now, 0.8) < 0.5:
		ci(tv.position + Vector2(22, 22) * s, 6.0 * s, Color("#FF3B4E"))
	tx("LIVE", tv.position + Vector2(54, 22) * s, 12, Color.WHITE)
	# The glass's shine.
	g.draw_colored_polygon(PackedVector2Array([tv.position + Vector2(tv.size.x * 0.05, 5), tv.position + Vector2(tv.size.x * 0.2, 5), tv.position + Vector2(tv.size.x * 0.06, tv.size.y * 0.5), tv.position + Vector2(5, tv.size.y * 0.5)]), Color(1, 1, 1, 0.09))
	# The couch.
	bx(Rect2(u(0.04), at(0, 0.8).y, u(0.92), hh(0.2)), Color("#8E3B6B"), 16.0, 2.5)
	team(0.98, 0.5, 0.82)
	bx(Rect2(u(0.01), at(0, 0.86).y, u(0.07), hh(0.17)), Color("#A9487F"), 10.0, 2.5)
	bx(Rect2(u(0.92), at(0, 0.86).y, u(0.07), hh(0.17)), Color("#A9487F"), 10.0, 2.5)


func _land(k: int, _total: int) -> Vector2:
	return at(0.5 + (k / 5) * 0.07, 0.405) - Vector2(0, (k % 5) * 5.0 * s)


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	bx(Rect2(u(0.02), desk, u(0.96), size.y), Color("#1F3F9E"), 10.0, 3.0)
	bx(Rect2(u(0.0), desk - 6.0 * s, u(1.0), 18.0 * s), Color("#DDE6FF"), 6.0, 2.5)
	_draw_plaque(desk, plaque)
