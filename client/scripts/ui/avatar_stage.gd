class_name AvatarStage
extends Control
## The avatar on its podium in the wardrobe, on its feet from hat to shoes,
## and beside it the portrait others see at the table. A tap makes it cheer.

const CHEER_SECONDS := 1.3

var s := 1.85
var look: Dictionary = {}:
	set(v):
		look = v
		queue_redraw()
## The role's medal on the portrait.
var tier := "":
	set(v):
		tier = v
		queue_redraw()
## The portrait leads while a frame is being picked.
var portrait_first := false:
	set(v):
		portrait_first = v
		queue_redraw()
## Squash of the figure, 1 at rest.
var _squash := 1.0
var _cheer := 0.0
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = "Your avatar"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed \
			and Rect2(Vector2.ZERO, size).has_point(event.position):
		cheer()


func cheer() -> void:
	_cheer = CHEER_SECONDS
	queue_redraw()


## A short squash as a piece goes on.
func change(to: Dictionary) -> void:
	look = to
	if UiTheme.reduce_motion():
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v: float) -> void:
		_squash = v
		queue_redraw(), 0.94, 1.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _cheer > 0.0:
		_cheer = maxf(0.0, _cheer - delta)
		queue_redraw()


func _draw() -> void:
	if look.is_empty():
		return
	var mid := Vector2(size.x / 2.0, size.y - 26.0 * s)
	_podium(mid)
	var mood := AvatarArt.Mood.HAPPY if _cheer > 0.0 else AvatarArt.Mood.CALM
	var t := 0.0 if UiTheme.reduce_motion() else CHEER_SECONDS - _cheer
	if portrait_first:
		var r := minf(size.x * 0.3, (size.y - 40.0 * s) * 0.45)
		AvatarView.portrait(self, Vector2(mid.x, size.y - r - 20.0 * s), r, r / 18.0, look, AvatarView.BACKS[0], tier)
		return
	# The same size whatever is worn, unless it would not fit.
	var tall := maxf(1.2, AvatarArt.top_of(look)) + AvatarArt.LEGS
	var h := (mid.y - 6.0 * s) / tall
	var hop := absf(sin(t * 7.0)) * 8.0 * s if _cheer > 0.0 and t > 0.0 else 0.0
	var foot := mid - Vector2(0, hop)
	var bend := Transform2D(0.0, Vector2(2.0 - _squash, _squash), 0.0, foot)
	draw_set_transform_matrix(bend)
	AvatarArt.figure(self, Vector2(0, -AvatarArt.LEGS * h), h, look, mood, t, {"legs": AvatarArt.LEGS}, bend, 2.0 * s)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var font := UiTheme.ui_font()
	var px := int(UiTheme.TYPE_CAPTION * s)
	var text := "At the table"
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var r := 30.0 * s
	var c := Vector2(size.x - maxf(r, w / 2.0) - 16.0 * s, size.y - r - 30.0 * s)
	AvatarView.portrait(self, c, r, 1.6 * s, look, AvatarView.BACKS[0], tier)
	draw_string(font, Vector2(c.x - w / 2.0, c.y + r + 15.0 * s), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.TEXT)


## A felt podium with a gold rim, as the table in the lobby.
func _podium(at: Vector2) -> void:
	var wide := minf(size.x * 0.26, 110.0 * s)
	for part: Array in [[10.0, 3.0, UiTheme.OUTLINE], [8.0, 0.0, UiTheme.GOLD_DEEP], [0.0, 3.0, UiTheme.OUTLINE], [0.0, 0.0, UiTheme.GOLD], [0.0, -5.0, UiTheme.GOLD_PALE]]:
		var grow: float = part[1] * s
		_ellipse(at + Vector2(0, part[0] * s), Vector2(wide + grow, wide * 0.17 + grow), part[2])


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 48:
		pts.append(c + Vector2.from_angle(TAU * i / 48.0) * r)
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, col, 1.0, true)
