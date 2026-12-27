extends IdeaShow
## An auction house: the company is the painting, the majority the last bid.


func _init() -> void:
	words = {"intro": ["GRAND", "AUCTION"], "passed": "SOLD!", "tied": "NO DEAL!"}
	sounds = ["tick", "gavel"]
	wipe = "curtain"
	wipe_color = Color("#8E1F3B")
	plaque = "HIGHEST BIDDER"


func _place() -> void:
	sky([Color("#5A1230"), Color("#8E2447")])
	for i in 8:
		g.draw_rect(Rect2(u(i * 0.14), 0, u(0.05), at(0, 0.6).y), Color(1, 1, 1, 0.04))
	ground(at(0, 0.5).y, Color("#C98B4B"))
	ground(at(0, 0.62).y, Color("#6B1F2E"))


func _item() -> void:
	# The lamp on the painting.
	g.draw_colored_polygon(PackedVector2Array([at(0.44, -0.4), at(0.56, -0.4), at(0.92, 0.5), at(0.08, 0.5)]), Color(1, 0.95, 0.7, 0.16))
	for x in [-1.0, 1.0]:
		ln(at(0.5, 0.0), at(0.5 + x * 0.26, 0.56), WOOD_EDGE, 7.0)
	var shake_by := sin(since * 40.0) * ring(0.3) * 6.0 * s if kind == "passed" else 0.0
	var mid := at(0.5, 0.2) + Vector2(shake_by, 0)
	box_at(mid, 0.62, 0.5, UiTheme.GOLD, 6.0, 3.0)
	box_at(mid, 0.54, 0.42, Color("#8A5A12"), 3.0)
	box_at(mid, 0.51, 0.39, Companies.color_of(company).lightened(0.45), 2.0)
	lg(mid, u(0.15))
	if since >= 0.0 and kind == "passed":
		var k := out(clampf(since / 0.15, 0.0, 1.0))
		tf(mid + Vector2(u(0.17), u(0.14)), -0.2, Vector2.ONE * lerpf(2.0, 1.0, k))
		ci(Vector2.ZERO, u(0.1), Color("#E3263A"), 3.0)
		tx("SOLD", Vector2.ZERO, 17, Color.WHITE)
		un()
	# The desk whose hammer falls by itself.
	bx(Rect2(u(0.8), at(0, 0.4).y, u(0.18), hh(0.2)), WOOD_DARK, 4.0, 2.5)
	var up := back(ramp(hit - 0.4, hit - 0.12)) - pow(ramp(hit - 0.1, hit), 2.0) * 1.0
	tf(at(0.97, 0.375), lerpf(0.0, 1.0, up))
	ln(Vector2.ZERO, Vector2(-u(0.12), 0), WOOD_LIGHT, 7.0)
	bx(Rect2(-u(0.155), -u(0.045), u(0.06), u(0.09)), WOOD_EDGE, 4.0)
	un()
	lineup()


## On the stage, over the majority's head.
func _land(k: int, _total: int) -> Vector2:
	return Vector2(_boss_foot.x + ((k / 5) - 0.5) * u(0.07), at(0, 0.6).y - (k % 5) * 5.0 * s)
