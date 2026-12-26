extends IdeaShow
## Sunken assets: the chest on the sea bed opens for the majority.


func _init() -> void:
	words = {"intro": ["SUNKEN", "ASSETS"], "passed": "TREASURE!", "tied": "EMPTY CHEST!"}
	sounds = ["whoosh", "spark"]
	wipe = "wave"
	wipe_color = Color("#0F5E7A")
	plaque = "DEEPEST POCKETS"


func _place() -> void:
	sky([Color("#3EC1D3"), Color("#1787A8"), Color("#0B3F66")])
	for i in 5:
		g.draw_colored_polygon(PackedVector2Array([at(0.1 + i * 0.2, -0.6), at(0.18 + i * 0.2, -0.6), at(0.05 + i * 0.24, 0.8), at(-0.12 + i * 0.24, 0.8)]), Color(1, 1, 1, 0.06))
	hills(at(0, 0.86).y, hh(0.05), Color("#2A7F8F"), 1.0)
	hills(at(0, 0.94).y, hh(0.02), Color("#E9CF94"), 2.0)
	for q in [[0.05, 0.93, "#FF7A9A"], [0.95, 0.9, "#FF9F5A"], [0.13, 0.96, "#C77DFF"]]:
		var p := at(q[0], q[1])
		for i in 3:
			ln(p, p + Vector2((i - 1) * u(0.045), -hh(0.11 - 0.03 * absf(i - 1))), Color(q[2]), 10.0)


func _item() -> void:
	for i in 18:
		var k := fposmod(now * 0.16 + i * 0.23, 1.0)
		g.draw_arc(at(fposmod(i * 0.29, 1.0) + 0.012 * sin(now * 3.0 + i), 1.05 - k * 1.3), (3.0 + i % 4 * 2.0) * s, 0, TAU, 12, Color(1, 1, 1, 0.5), 2.0 * s, true)
	# The majority's submarine.
	if who >= 0:
		var come := out(ramp(0.05, hit - 0.2))
		var p := at(lerpf(-0.5, 0.33, come), 0.2) + Vector2(0, sin(now * 2.0) * 8.0 * s)
		var c := Companies.color_of(company)
		var w := u(0.3)
		var h := hh(0.155)
		bx(Rect2(p.x - w * 0.2, p.y - h * 1.35, w * 0.45, h * 0.6), c, 6.0, 2.5)
		ln(p + Vector2(w * 0.1, -h * 1.3), p + Vector2(w * 0.1, -h * 1.75), c, 8.0)
		ln(p + Vector2(w * 0.1, -h * 1.75), p + Vector2(w * 0.28, -h * 1.75), c, 8.0)
		ln(p + Vector2(-w * 1.02, 0), p + Vector2(-w * 1.12, 0), Color("#8D93A8"), 8.0)
		var spin := sin(now * 24.0) * h * 0.6
		ln(p + Vector2(-w * 1.12, -spin), p + Vector2(-w * 1.12, spin), UiTheme.GOLD, 7.0)
		_ellipse(p, Vector2(w, h) + Vector2.ONE * 3.0 * s, UiTheme.OUTLINE)
		_ellipse(p, Vector2(w, h), c)
		_ellipse(p + Vector2(-w * 0.1, h * 0.45), Vector2(w * 0.75, h * 0.3), c.darkened(0.15))
		var eye := p + Vector2(w * 0.35, -h * 0.02)
		ci(eye, h * 0.82, UiTheme.GOLD, 3.0)
		ci(eye, h * 0.68, Color("#BFF0FF"), 2.0)
		_head_icon(eye + Vector2(0, h * 0.08), h * 0.6, who, boss_mood())
		un()
		_tags.append([who, p + Vector2(w * 0.35, h * 0.62), u(0.35)])
		lg(p + Vector2(-w * 0.5, 0), h * 0.42)
		if _vote_up(now, n) > 0.0:
			var card := Rect2(p + Vector2(w * 0.92, -h * 0.8), Vector2(u(0.095), hh(0.115)))
			bx(card, UiTheme.GOLD if since >= 0.0 else UiTheme.CREAM, 4.0)
			g.draw_rect(Rect2(card.position + Vector2(4, 4), Vector2(card.size.x - 8, hh(0.022))), c)
			tx(str(sh["votes"]), card.get_center() + Vector2(0, 5.0 * s), 24, UiTheme.OUTLINE)
	# The chest.
	var b := at(0.66, 0.68)
	var w2 := u(0.2)
	var open := back(clampf(since / 0.35, 0.0, 1.0)) if since > 0.0 else sin(now * 40.0) * 0.03 * ramp(hit - 0.4, hit)
	if since > 0.0 and who >= 0:
		LobbyBackdrop.draw_rays(g, b - Vector2(0, hh(0.09)), u(0.42), now * 0.4, 12, 0.6)
		burst(b - Vector2(0, hh(0.1)), u(0.4))
	tf(b + Vector2(-w2, -hh(0.085)), -0.95 * open)
	var lid := [Vector2(0, 0)]
	for i in 9:
		lid.append(Vector2(w2, 0) + Vector2.from_angle(PI + PI * i / 8.0) * Vector2(w2, hh(0.08)))
	pg(lid, WOOD_DARK, 3.0)
	g.draw_rect(Rect2(w2 * 0.85, -hh(0.078), w2 * 0.3, hh(0.075)), UiTheme.GOLD)
	un()
	if since > 0.0 and who >= 0:
		for i in 9:
			CapitalChip.coin(g, b + Vector2((i - 4) * w2 * 0.21, -hh(0.095) - (4 - absf(i - 4)) * 4.0 * s), u(0.032), true)
	bx(Rect2(b.x - w2, b.y - hh(0.09), w2 * 2.0, hh(0.13)), WOOD_LIGHT, 4.0, 3.0)
	for x in [-0.85, 0.62]:
		g.draw_rect(Rect2(b.x + w2 * x, b.y - hh(0.086), w2 * 0.22, hh(0.122)), UiTheme.GOLD)
	bx(Rect2(b.x - u(0.028), b.y - hh(0.06), u(0.056), hh(0.05)), UiTheme.GOLD, 3.0)
	team(0.99)
	for i in n:
		# A diver's glass round every head.
		var f: Vector2 = _feet[i]
		var h := size_for(n, 0.92)
		var jump := sin(clampf(since / 0.28, 0.0, 1.0) * PI) * 16.0 * s if who >= 0 and since > 0.0 and not still else 0.0
		var c := f + Vector2(0, -h * 0.4 - jump)
		g.draw_circle(c, h * 0.3, Color(0.8, 0.97, 1.0, 0.2), true, -1.0, true)
		g.draw_arc(c, h * 0.3, 0, TAU, 32, Color(1, 1, 1, 0.8), 3.0 * s, true)
		g.draw_arc(c, h * 0.24, PI * 1.1, PI * 1.4, 10, Color(1, 1, 1, 0.9), 4.0 * s, true)


func _land(k: int, _total: int) -> Vector2:
	return at(0.66 + ((k % 5) - 2) * 0.05, 0.575 - 0.014 * (k / 5))


func _draw_desk(desk: float, _n: int, _t: float) -> void:
	for i in 11:
		CapitalChip.coin(g, Vector2(u(0.1 + i * 0.08), desk - 2.0 * s - (i % 2) * 9.0 * s), 17.0 * s, true)
	bx(Rect2(u(0.03), desk, u(0.94), size.y), WOOD_LIGHT, 5.0, 3.0)
	for x in [0.08, 0.84]:
		g.draw_rect(Rect2(u(x), desk + 3.0 * s, u(0.08), size.y), UiTheme.GOLD)
	_draw_plaque(desk, plaque)
