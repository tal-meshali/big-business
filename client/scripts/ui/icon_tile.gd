class_name IconTile
extends Button
## The HUD's gift and trophy: a tappable tile with a drawn icon (GameIcons)
## and an optional red badge. With a caption it is a tab of the lobby's dock
## instead: a cheerful picture (icons/dock) over its name, on no tile.
## `wiggle` shakes it every few seconds to ask for a tap, like a reward waiting in a mobile game.

const WIGGLE_EVERY := 3.2

var icon_kind := "more"
var caption := ""
var face := UiTheme.VIOLET
## "" hides the badge; otherwise a count or "!".
var badge := "":
	set(v):
		badge = v
		queue_redraw()
var wiggle := false
## The finger is on this tab (DockSlide): its caption turns violet.
var lit := false:
	set(v):
		if lit != v:
			lit = v
			queue_redraw()
## Design point size (px per dp).
var s := 1.85
var _t := 0.0
var _tile_up: GlossBox
var _art: Texture2D
## The tab's picture jumps when it is picked: 0 at rest, 1 at the top.
var _hop := 0.0
var _hop_tween: Tween


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	text = ""
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _ready() -> void:
	_tile_up = GlossBox.make(face, 11 * s, 6 * s, 1.5 * s)
	tooltip_text = caption
	accessibility_name = caption
	if caption.is_empty():
		ButtonPress.attach(self)
	else:
		_art = load("res://icons/dock/%s.svg" % icon_kind)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## A small jump for joy as the tab opens. With reduced motion it stays put.
func hop() -> void:
	if UiTheme.reduce_motion():
		return
	if _hop_tween != null:
		_hop_tween.kill()
	_hop_tween = create_tween()
	_hop_tween.tween_method(_set_hop, _hop, 1.0, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_method(_set_hop, 1.0, 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_hop(v: float) -> void:
	_hop = v
	queue_redraw()


## What ButtonPress moves. The dock's tabs have no tile to press in.
func raised_box() -> StyleBox:
	return _tile_up


func _tile_rect() -> Rect2:
	var cap_h := 13.0 * s if not caption.is_empty() else 0.0
	var side := minf(size.x - 6.0 * s, size.y - cap_h - 2.0 * s)
	return Rect2(Vector2((size.x - side) / 2.0, 0), Vector2(side, side))


func icon_center() -> Vector2:
	return _tile_rect().get_center() - Vector2(0, 3.0 * s if caption.is_empty() else 1.75 * s)


func _process(delta: float) -> void:
	if not wiggle or UiTheme.reduce_motion():
		if rotation != 0.0:
			rotation = 0.0
		return
	_t += delta
	var p := fposmod(_t, WIGGLE_EVERY)
	pivot_offset = size / 2.0
	rotation = sin(p * 28.0) * 0.16 * maxf(0.0, 1.0 - p / 0.55) if p < 0.55 else 0.0


func _draw() -> void:
	var r := _tile_rect()
	modulate = Color(1, 1, 1, 0.55) if disabled else Color.WHITE
	if caption.is_empty():
		_tile_up.sunk = disabled
		draw_style_box(_tile_up, r)
		var face_c := icon_center()
		if disabled:
			face_c.y += _tile_up.travel()
		GameIcons.draw(self, icon_kind, face_c, r.size.x * 0.27)
	else:
		# It stretches on the way up and squashes as it lands.
		var side := 37.0 * s
		var box := Vector2(side * (1.0 - _hop * 0.05), side * (1.0 + _hop * 0.1))
		var foot := Vector2(size.x / 2.0, r.get_center().y + side / 2.0 - _hop * 5.0 * s)
		draw_texture_rect(_art, Rect2(foot - Vector2(box.x / 2.0, box.y), box), false)
		var font := UiTheme.ui_font()
		var sz := int(11.5 * s)
		var w := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		draw_string(font, Vector2((size.x - w) / 2.0, r.end.y + 11.0 * s), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, UiTheme.SCORE if lit else UiTheme.OUTLINE)
	if not badge.is_empty():
		# On a tab it stays clear of the glass's rim.
		var at := Vector2(2, 3) if caption.is_empty() else Vector2(5, 7)
		GameIcons.badge(self, Vector2(r.end.x - at.x * s, r.position.y + at.y * s), 8.5 * s, badge, UiTheme.display_font())
