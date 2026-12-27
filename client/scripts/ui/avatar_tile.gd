class_name AvatarTile
extends Button
## One piece in the wardrobe, drawn on the player's own avatar and framed on
## the part of the body it is worn on. Under it: its name when it is theirs,
## its price in coins, or the level that brings it.

## What a tile frames per slot, in parts of the figure's height: the middle
## (x, y) and how much of it is seen.
const VIEWS := {
	"kind": [0.0, -0.76, 0.8], "hair": [0.0, -0.76, 0.68], "hat": [0.0, -0.84, 0.82], "glasses": [0.0, -0.72, 0.5],
	"top": [0.0, -0.27, 0.64], "pants": [0.0, 0.03, 0.56], "shoes": [0.0, 0.15, 0.44], "item": [-0.27, -0.4, 0.86],
}
const FOOT_DP := 22.0

var s := 1.85
var slot := ""
## The avatar with this piece on.
var look: Dictionary = {}:
	set(v):
		if v == look:
			return
		look = v
		if _art != null:
			_art.queue_redraw()
var piece: Dictionary = {}
## Worn right now.
var worn := false:
	set(v):
		worn = v
		_retitle()
		queue_redraw()
		if _art != null:
			_art.queue_redraw()
## Being tried on, not owned.
var tried := false:
	set(v):
		tried = v
		queue_redraw()
var _art: Control


static func make(p_piece: Dictionary, p_s: float) -> AvatarTile:
	var t := AvatarTile.new()
	t.s = p_s
	t.piece = p_piece
	t.slot = String(p_piece["slot"])
	t.flat = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	t._retitle()
	t._art = Control.new()
	t._art.clip_contents = true
	t._art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t._art.draw.connect(t._draw_art)
	t.add_child(t._art)
	t.resized.connect(t._place)
	for sig: Signal in [t.button_down, t.button_up, t.focus_entered, t.focus_exited]:
		sig.connect(t._repose)
	return t


func owned() -> bool:
	return bool(piece.get("owned", false))


func _retitle() -> void:
	tooltip_text = describe()
	accessibility_name = tooltip_text


## "Top hat, 140 coins", for tooltips and screen readers.
func describe() -> String:
	var title := String(piece.get("name", ""))
	if worn:
		return title + ", wearing"
	if owned():
		return title
	if int(piece.get("level", 0)) > 0:
		return "%s, unlocks at level %d" % [title, int(piece["level"])]
	return "%s, %d coins" % [title, int(piece.get("price", 0))]


func _place() -> void:
	var pad := 4.0 * s
	_art.position = Vector2(pad, pad)
	_art.size = Vector2(size.x - pad * 2.0, size.y - _foot() - pad)
	_art.queue_redraw()


## Room for the line under the picture; a tile with nothing to say has none.
func _foot() -> float:
	return 4.0 * s if owned() and not piece.has("name") else FOOT_DP * s


## Down with the finger, like every raised button.
func _repose() -> void:
	_art.position.y = 4.0 * s + _sunk()
	queue_redraw()


func _sunk() -> float:
	return 2.0 * s if button_pressed or is_pressed() else 0.0


func _draw() -> void:
	var box := Rect2(Vector2(0, _sunk()), size - Vector2(0, 2.0 * s))
	var fill := UiTheme.PLATE_ON if worn else Color.WHITE
	var plate := UiTheme.ink_box(fill, 12.0 * s, maxf(2.0, 1.2 * s))
	plate.border_color = UiTheme.OUTLINE if worn else UiTheme.PLATE_EDGE
	if tried:
		plate.set_border_width_all(int(2.4 * s))
		plate.border_color = UiTheme.VIOLET
	plate.border_width_bottom += 0 if _sunk() > 0.0 else int(2.0 * s)
	draw_style_box(plate, box)
	if has_focus():
		var ring := UiTheme.ink_box(Color.TRANSPARENT, 14.0 * s, 2.0 * s)
		ring.border_color = UiTheme.VIOLET
		draw_style_box(ring, box.grow(2.0 * s))
	var font := UiTheme.ui_font()
	var px := int(UiTheme.TYPE_CAPTION * s)
	var mid := Vector2(size.x / 2.0, box.end.y - _foot() / 2.0 - 1.0 * s)
	var room := size.x - 8.0 * s
	if owned():
		if not piece.has("name"):
			return
		var text := SeatView._fit(font, String(piece.get("name", "")), px, room)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(font, mid + Vector2(-w / 2.0, px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)
	else:
		_draw_tag(font, px, mid)


## A coin and the price, or a lock and the level.
func _draw_tag(font: Font, px: int, mid: Vector2) -> void:
	var by_level := int(piece.get("level", 0)) > 0
	var text := "Level %d" % int(piece["level"]) if by_level else str(int(piece.get("price", 0)))
	if not by_level:
		font = UiTheme.display_font()
		px = int(UiTheme.TYPE_LABEL * s)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var icon := 7.0 * s
	var left := mid.x - (w + icon * 2.0 + 4.0 * s) / 2.0
	var at := Vector2(left + icon, mid.y)
	if by_level:
		lock(self, at, icon)
	else:
		CapitalChip.coin(self, at, icon, true, false)
	draw_string(font, Vector2(left + icon * 2.0 + 4.0 * s, mid.y + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)


## A closed padlock, `k` px to its edge.
static func lock(ci: CanvasItem, c: Vector2, k: float) -> void:
	ci.draw_arc(c + Vector2(0, -k * 0.2), k * 0.45, PI, TAU, 12, UiTheme.INK_SOFT, k * 0.28, true)
	ci.draw_style_box(UiTheme.ink_box(UiTheme.INK_SOFT, k * 0.25, 0), Rect2(c.x - k * 0.75, c.y - k * 0.2, k * 1.5, k * 1.1))


func _draw_art() -> void:
	if not look.is_empty():
		_draw_piece()
	if worn:
		var c := Vector2(_art.size.x - 9.0 * s, 9.0 * s)
		_art.draw_circle(c, 8.0 * s, UiTheme.OUTLINE, true, -1.0, true)
		_art.draw_circle(c, 6.8 * s, UiTheme.GREEN_INK, true, -1.0, true)
		var tick := PackedVector2Array([c + Vector2(-3.2, 0.2) * s, c + Vector2(-0.8, 2.6) * s, c + Vector2(3.4, -2.4) * s])
		_art.draw_polyline(tick, Color.WHITE, 1.8 * s, true)


func _draw_piece() -> void:
	var box := _art.size
	if slot == "frame":
		var r := minf(box.x, box.y) * 0.44
		AvatarView.portrait(_art, Vector2(box.x / 2.0, box.y - r - 1.0 * s), r, 1.4 * s, look, AvatarView.BACKS[0], "")
		return
	var view: Array = VIEWS[slot]
	var mid := Vector2(view[0], view[1])
	if look.get("kind") == "giraffe" and slot in ["kind", "hair", "hat", "glasses"]:
		mid.y -= AvatarArt.NECK
	var k := box.y / float(view[2])
	AvatarArt.figure(_art, box / 2.0 - mid * k, k, look, AvatarArt.Mood.CALM, 0.0, {"legs": AvatarArt.LEGS, "item": slot == "item"}, Transform2D.IDENTITY, 1.2 * s)
