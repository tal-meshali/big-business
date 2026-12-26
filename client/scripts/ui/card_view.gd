class_name CardView
extends Button
## A share card drawn like a title deed: off-white face, black border, a
## solid colour band with the share count and company, the company's art
## in a tinted window, and the share count in words at the foot.
## Drawn in code so no art assets are needed yet. Portrait 5:7. The back
## follows the card back selected in Cosmetics. In a private room with a
## custom deck (CardArt), its pictures fill the art window and the back.
## Press and hold for HOLD_SECONDS to look at a card closely: that emits
## card_held (and card_released on letting go) instead of card_pressed.
## A `draggable` card follows the finger once it travels past HOLD_SLOP; the
## table moves it (HandDrag), this only reports the finger.

signal card_pressed(card_id: int)
signal card_held(card: CardView)
signal card_released(card: CardView)
## The finger that came down at `from` picks this card up, moves it, and lets
## go, at `at` on screen (canvas coordinates). `dropped` is false when the
## drag was cut off (a call, another app) rather than let go.
signal drag_started(card: CardView, from: Vector2, at: Vector2)
signal drag_moved(card: CardView, at: Vector2)
signal drag_ended(card: CardView, at: Vector2, dropped: bool)

const W := 120.0
const H := 168.0
## Press-and-hold time before a card counts as held rather than tapped.
const HOLD_SECONDS := 0.35
## Finger travel (card px) that turns a hold into a scroll or drag.
const HOLD_SLOP := 14.0
## How far a selected card rises out of the hand.
const LIFT := 18.0
const RADIUS := 11
const INSET := 6.0
const BAND_H := 42.0
const FOOT_H := 14.0

var card_id: int = -1
var company: int = 0
var coins: int = 0
## Radius of the coin badge on a Market share, in card units.
const COIN_BADGE_R := 22.0
## How far the coin badge swells after a coin lands (0 = at rest).
var _badge_pop := 0.0:
	set(value):
		_badge_pop = value
		queue_redraw()
var _badge_tween: Tween
var face_up: bool = true
var selectable: bool = true:
	set(value):
		selectable = value
		disabled = not value
		queue_redraw()
## Draws the orange "tap me" ring (the table sets it on cards you may use).
var highlight: bool = false:
	set(value):
		highlight = value
		queue_redraw()
## Hatched: a Market share your own regulator token keeps you from taking.
var blocked: bool = false:
	set(value):
		blocked = value
		queue_redraw()
var selected: bool = false:
	set(value):
		if selected == value:
			return
		selected = value
		# WHY: a new lift must replace one still running; two tweens on
		# position:y finish in either order and can strand the card.
		if _lift_tween != null:
			_lift_tween.kill()
			_lift_tween = null
		# A card still gliding back into the hand is put there first.
		if _slide_tween != null and _slide_tween.is_running():
			_slide_tween.custom_step(1.0)
		# A card on its way out of the hand keeps where it is.
		if not _leaving:
			_lift_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			_lift_tween.tween_property(self, "position:y", _rest_y - (LIFT if value else 0.0), 0.18)
		# Drawn above its neighbours in the fan while selected.
		z_index = 1 if value else 0
		queue_redraw()
## True from the moment a press becomes a hold until it is let go.
var held: bool = false
## May be picked up and dragged (hand cards you can play now).
var draggable: bool = false
## True while the finger carries the card.
var dragging: bool = false
## The drag began from a close-up, so its press was not a tap.
var drag_from_hold: bool = false
var _rest_y: float = 0.0
var _lift_tween: Tween
## Set once the card has been played and is flying off the hand.
var _leaving: bool = false
## Moves the card to a new resting place in the hand (see slide_to).
var _slide_tween: Tween
var _press_down: bool = false
## Where the finger came down, in canvas coordinates. WHY not on the card:
## a card can glide home under a still finger, which must not count as a drag.
var _press_at := Vector2.ZERO
## Bumped on every press and release so a stale hold timer does nothing.
var _press_serial: int = 0
var _swallow_press: bool = false
## False for a card drawn inside another control's own edge and shadow
## (the investor card's back).
var shadow: bool = true
## Designer preview: pictures shown instead of the room's (null: use the room's).
var preview_back: Texture2D
## Draws this card back instead of the one in use (the shop's pictures).
var back_id := ""
var preview_art: Texture2D
## Founder screen preview: draws this company look instead of the room's
## ({name, color: palette id, logo, picture: Texture2D or null}); {} for none.
var preview_look: Dictionary = {}:
	set(value):
		preview_look = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(W, H)
	flat = true
	focus_mode = Control.FOCUS_NONE
	pressed.connect(_on_pressed)


func _ready() -> void:
	# WHY by path: tests compile CardView before autoloads exist.
	var net := get_node_or_null("/root/Net")
	if net != null:
		net.custom_deck_changed.connect(queue_redraw)


func _on_pressed() -> void:
	if _swallow_press:
		_swallow_press = false
		return
	card_pressed.emit(card_id)


## Tells a tap from a press-and-hold. Runs for disabled cards too, so any
## card on the table can be looked at, not only the ones you may play.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press_serial += 1
		if event.pressed:
			_press_down = true
			_press_at = get_global_transform() * event.position
			_swallow_press = false
			var serial := _press_serial
			get_tree().create_timer(HOLD_SECONDS).timeout.connect(func() -> void:
				if serial == _press_serial and _press_down:
					_begin_hold())
		else:
			_press_down = false
			if held:
				held = false
				card_released.emit(self)
			if dragging:
				_end_drag(get_global_transform() * event.position, not event.canceled)
	elif event is InputEventMouseMotion and _press_down:
		var at: Vector2 = get_global_transform() * event.position
		if dragging:
			drag_moved.emit(self, at)
		elif at.distance_to(_press_at) > HOLD_SLOP * get_global_transform().get_scale().x:
			_press_serial += 1
			if draggable:
				_begin_drag(at)


func _notification(what: int) -> void:
	# The phone may not tell of the lift once another app is in front.
	if dragging and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_press_down = false
		_end_drag(Vector2.ZERO, false)


func _begin_drag(at: Vector2) -> void:
	_stop_tweens()
	drag_from_hold = held
	# A close-up gives way to the drag.
	if held:
		held = false
		card_released.emit(self)
	# The lift that ends a drag must not also tap the card.
	_swallow_press = true
	dragging = true
	drag_started.emit(self, _press_at, at)


func _end_drag(at: Vector2, dropped: bool) -> void:
	dragging = false
	drag_ended.emit(self, at, dropped)


func _stop_tweens() -> void:
	for tw in [_lift_tween, _slide_tween]:
		if tw != null:
			tw.kill()
	_lift_tween = null
	_slide_tween = null


func _begin_hold() -> void:
	held = true
	# The release that ends a hold must not also select or take the card.
	_swallow_press = true
	card_held.emit(self)


func setup(p_card_id: int, p_company: int, p_coins: int = 0, p_face_up: bool = true) -> void:
	card_id = p_card_id
	company = p_company
	coins = p_coins
	face_up = p_face_up
	queue_redraw()


## Remember the resting y so the selection lift can return to it.
func set_rest_position(pos: Vector2) -> void:
	position = pos
	_rest_y = pos.y


## Glides the card to a new resting place, tilt and scale, as when the hand
## closes up after a card is played. It can no longer be tapped.
func slide_to(pos: Vector2, rot: float, p_scale: float, seconds: float) -> void:
	_rest_y = pos.y
	selected = false
	# WHY: the setter starts a lift tween on position:y; the slide owns
	# the position now, and two tweens on it can strand the card.
	if _lift_tween != null:
		_lift_tween.kill()
		_lift_tween = null
	selectable = false
	draggable = false
	highlight = false
	if _slide_tween != null:
		_slide_tween.kill()
	_slide_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_slide_tween.tween_property(self, "position", pos, seconds)
	_slide_tween.tween_property(self, "rotation", rot, seconds)
	_slide_tween.tween_property(self, "scale", Vector2.ONE * p_scale, seconds)


## Glides a card that was carried or dropped back to its place in the hand.
## It can be tapped or picked up again on the way. A selected card stops
## at its lifted place.
func return_to(pos: Vector2, rot: float, p_scale: float, seconds: float) -> void:
	_stop_tweens()
	_rest_y = pos.y
	# WHY a slight overshoot: the card was let go, so it lands with a little
	# weight; nothing else about the hand moves.
	_slide_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var lift := Vector2(0, LIFT) if selected else Vector2.ZERO
	_slide_tween.tween_property(self, "position", pos - lift, seconds).set_trans(Tween.TRANS_BACK)
	_slide_tween.tween_property(self, "rotation", rot, seconds)
	_slide_tween.tween_property(self, "scale", Vector2.ONE * p_scale, seconds)
	# Over its neighbours until it is back among them.
	_slide_tween.chain().tween_callback(func() -> void: z_index = 1 if selected else 0)


## Turns a hand card into a card in flight: no lift, no rings, no taps.
## The table then moves it to where it was played.
func leave_hand() -> void:
	_leaving = true
	_stop_tweens()
	draggable = false
	dragging = false
	selected = false
	highlight = false
	selectable = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_press_down = false
	_press_serial += 1
	if held:
		held = false
		card_released.emit(self)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if highlight or selected:
		# Orange ring outside the card: you can tap this one now.
		var ring := StyleBoxFlat.new()
		ring.set_corner_radius_all(RADIUS + 5)
		ring.bg_color = UiTheme.RING
		var grow := 7.0 if selected else 5.5
		draw_style_box(ring, rect.grow(grow))
	var outer := StyleBoxFlat.new()
	outer.set_corner_radius_all(RADIUS)
	outer.bg_color = Companies.CARD_FACE
	outer.border_color = Companies.INK
	outer.set_border_width_all(2)
	outer.anti_aliasing = true
	if shadow and not highlight and not selected:
		outer.shadow_color = Color(0.06, 0.16, 0.09, 0.28)
		outer.shadow_size = 6
		outer.shadow_offset = Vector2(0, 5)
	draw_style_box(outer, rect)

	if not face_up:
		_draw_back()
		return

	var look := _look()
	var color: Color = look["color"]
	var text_on_band: Color = look["text"]
	var comp := Companies.get_company(company)
	var display := UiTheme.display_font()
	var text := UiTheme.ui_font()

	# The left index stays legible when another share covers most of the card.
	var band := Rect2(INSET, INSET, size.x - INSET * 2, BAND_H)
	var band_box := StyleBoxFlat.new()
	band_box.bg_color = color if text_on_band != Color.WHITE else color.darkened(0.16)
	band_box.set_corner_radius_all(6)
	draw_style_box(band_box, band)
	var count := str(comp["shares"])
	var split := band.position.x + (43.0 if count.length() > 1 else 32.0)
	var mid_y := band.get_center().y
	_draw_centered_text(count, Vector2((INSET + split) / 2, mid_y), 23 if count.length() > 1 else 26, text_on_band, display)
	draw_line(Vector2(split, mid_y - 12), Vector2(split, mid_y + 12), Color(text_on_band, 0.45), 1.0)
	var short := String(look["short"]).to_upper()
	var mid := Vector2((split + band.end.x) / 2, mid_y)
	_draw_fit_text(short, mid, 14, band.end.x - split - 7, text_on_band, display)

	var art := _art_rect()
	var full := String(look["name"])
	_draw_fit_text(full, Vector2(size.x / 2, band.end.y + 12), 12, band.size.x - 2, Companies.INK, text)
	var custom := preview_art if preview_art != null else CardArt.company_texture(company)
	if custom != null:
		draw_texture_rect(custom, art.grow(-1), false)
		draw_rect(art, Companies.INK, false, 1.0)
	else:
		_draw_seal(art, look, color)
	var foot := Vector2(size.x / 2, size.y - INSET - FOOT_H / 2)
	_draw_centered_text("%d shares issued" % int(comp["shares"]), foot, 10, Companies.INK, text)
	for side in [-1.0, 1.0]:
		draw_line(foot + Vector2(side * 43, 0), foot + Vector2(side * 53, 0), color, 2.0)
	if coins > 0:
		_draw_coin_badge(coins, _coin_spot_local())
	if blocked:
		_draw_blocked_stripes(rect)


## Engraved lines around the company seal echo a printed share certificate.
## Keep the original art bounds for uploaded designs and coin animations.
func _draw_seal(art: Rect2, look: Dictionary, color: Color) -> void:
	var field := StyleBoxFlat.new()
	field.bg_color = color.lerp(Companies.CARD_FACE, 0.85)
	field.set_corner_radius_all(6)
	draw_style_box(field, art)
	var center := art.get_center()
	var radius := art.size.y * 0.43
	if coins > 0:
		center.y -= art.size.y * 0.12
		radius *= 0.76
	for i in 48:
		var ray := Vector2.from_angle(i * TAU / 48.0)
		var limit := (art.size.x * 0.5 - 5) / maxf(absf(ray.x), 0.01)
		var vertical := art.end.y - center.y if ray.y > 0 else center.y - art.position.y
		limit = minf(limit, (vertical - 5) / maxf(absf(ray.y), 0.01))
		draw_line(center + ray * radius, center + ray * limit, Color(color, 0.2), 0.8, true)
	draw_circle(center, radius, Companies.CARD_FACE, true, -1, true)
	draw_circle(center, radius, color, false, 1.6, true)
	draw_circle(center, radius - 3, Color(color, 0.45), false, 0.9, true)
	_draw_logo(look, center, radius * 1.66, color)


func _draw_back() -> void:
	var inner := Rect2(INSET, INSET, size.x - INSET * 2, size.y - INSET * 2)
	var custom := preview_back if preview_back != null else CardArt.back_texture()
	if custom != null and back_id.is_empty():
		draw_texture_rect(custom, inner, false)
		draw_rect(inner, Companies.INK, false, 1.5)
		return
	match back_id if not back_id.is_empty() else Cosmetics.shown_card_back():
		"back_midnight":
			_draw_back_midnight(inner)
		"back_sunrise":
			_draw_back_sunrise(inner)
		"back_pinstripe":
			_draw_back_pinstripe(inner)
		"back_gilded":
			_draw_back_gilded(inner)
		"back_blueprint":
			_draw_back_blueprint(inner)
		"back_ticker":
			_draw_back_ticker(inner)
		_:
			_draw_back_classic(inner)


## Six colour stripes, one per company, ink rules, then the monogram.
func _draw_back_classic(inner: Rect2) -> void:
	var gap := 3.0
	var cell := (inner.size.x - gap * 5) / 6.0
	for row_y in [inner.position.y + 2, inner.end.y - 14]:
		for i in 6:
			var r := Rect2(inner.position.x + i * (cell + gap), row_y, cell, 12)
			draw_rect(r, Companies.color_of(i), true)
			draw_rect(r, Companies.INK, false, 1.2)
	draw_line(Vector2(inner.position.x + 12, inner.position.y + 26), Vector2(inner.end.x - 12, inner.position.y + 26), Companies.INK, 2.4)
	draw_line(Vector2(inner.position.x + 12, inner.end.y - 26), Vector2(inner.end.x - 12, inner.end.y - 26), Companies.INK, 2.4)
	_draw_monogram(Companies.INK)


## Dark ink face with a light monogram and a thin double border.
func _draw_back_midnight(inner: Rect2) -> void:
	var entry := Cosmetics.card_back_entry("back_midnight")
	var face: Color = entry["accent"]
	var light: Color = entry["ink"]
	draw_rect(inner, face, true)
	draw_rect(inner, light, false, 1.5)
	draw_rect(inner.grow(-5), Color(light, 0.5), false, 1.0)
	# Four small stars in the corners.
	for corner in [inner.position + Vector2(12, 12), Vector2(inner.end.x - 12, inner.position.y + 12), Vector2(inner.position.x + 12, inner.end.y - 12), inner.end - Vector2(12, 12)]:
		draw_circle(corner, 2.0, light)
	_draw_monogram(light)


## Warm horizontal bands from yellow through orange to red, monogram in ink.
func _draw_back_sunrise(inner: Rect2) -> void:
	var bands := 7
	var band_h := inner.size.y / bands
	var top := Cosmetics.card_back_entry("back_sunrise")["accent"] as Color
	var bottom := Companies.color_of(5)
	for i in bands:
		var t := float(i) / float(bands - 1)
		draw_rect(Rect2(inner.position.x, inner.position.y + i * band_h, inner.size.x, band_h + 0.5), top.lerp(bottom, t), true)
	draw_rect(inner, Companies.INK, false, 1.5)
	# A paler plate so the monogram stays readable on the orange middle.
	var plate := Rect2(inner.position.x + 14, size.y / 2.0 - 30, inner.size.x - 28, 60)
	draw_rect(plate, Color(Companies.CARD_FACE, 0.85), true)
	draw_rect(plate, Companies.INK, false, 1.0)
	_draw_monogram(Companies.INK)


## Thin vertical lines in the company blue, monogram on a white plate.
func _draw_back_pinstripe(inner: Rect2) -> void:
	var stripe := Cosmetics.card_back_entry("back_pinstripe")["accent"] as Color
	var x := inner.position.x + 4.0
	while x < inner.end.x - 2.0:
		draw_line(Vector2(x, inner.position.y + 2), Vector2(x, inner.end.y - 2), stripe, 1.0)
		x += 6.0
	draw_rect(inner, Companies.INK, false, 1.5)
	var plate := Rect2(inner.position.x + 14, size.y / 2.0 - 30, inner.size.x - 28, 60)
	draw_rect(plate, Companies.CARD_FACE, true)
	draw_rect(plate, Companies.INK, false, 1.0)
	_draw_monogram(Companies.INK)


## Shop skin: deep green face, gold double frame and gold monogram.
## Placeholder drawing until the commissioned art (TODO-local F).
func _draw_back_gilded(inner: Rect2) -> void:
	var entry := Cosmetics.card_back_entry("back_gilded")
	var gold: Color = entry["ink"]
	draw_rect(inner, entry["accent"], true)
	draw_rect(inner, gold, false, 2.5)
	draw_rect(inner.grow(-6), gold, false, 1.0)
	for corner in [inner.position + Vector2(10, 10), Vector2(inner.end.x - 10, inner.position.y + 10), Vector2(inner.position.x + 10, inner.end.y - 10), inner.end - Vector2(10, 10)]:
		draw_colored_polygon(PackedVector2Array([corner + Vector2(0, -4), corner + Vector2(4, 0), corner + Vector2(0, 4), corner + Vector2(-4, 0)]), gold)
	_draw_monogram(gold)


## Shop skin: drafting-blue face with a light grid, like a company's floor plan.
func _draw_back_blueprint(inner: Rect2) -> void:
	var entry := Cosmetics.card_back_entry("back_blueprint")
	var line: Color = entry["ink"]
	draw_rect(inner, entry["accent"], true)
	var x := inner.position.x + 8.0
	while x < inner.end.x - 2.0:
		draw_line(Vector2(x, inner.position.y + 2), Vector2(x, inner.end.y - 2), Color(line, 0.25), 1.0)
		x += 10.0
	var y := inner.position.y + 8.0
	while y < inner.end.y - 2.0:
		draw_line(Vector2(inner.position.x + 2, y), Vector2(inner.end.x - 2, y), Color(line, 0.25), 1.0)
		y += 10.0
	draw_rect(inner, line, false, 1.5)
	_draw_monogram(line)


## Plus skin: a dark trading screen with a rising green price line.
## Placeholder drawing until the commissioned art (TODO-local F).
func _draw_back_ticker(inner: Rect2) -> void:
	var entry := Cosmetics.card_back_entry("back_ticker")
	var green: Color = entry["ink"]
	draw_rect(inner, entry["accent"], true)
	var pts := PackedVector2Array()
	var steps := 9
	for i in steps + 1:
		var t := float(i) / steps
		var wobble := 10.0 * sin(i * 2.1)
		pts.append(Vector2(inner.position.x + 6 + t * (inner.size.x - 12), inner.end.y - 24 - t * (inner.size.y * 0.45) + wobble))
	draw_polyline(pts, Color(green, 0.55), 2.0, true)
	draw_rect(inner, green, false, 1.5)
	_draw_monogram(green)


func _draw_monogram(color: Color) -> void:
	var display := UiTheme.display_font()
	_draw_centered_text("BIG", Vector2(size.x / 2.0, size.y / 2.0 - 11), 21, color, display)
	_draw_centered_text("BUSINESS", Vector2(size.x / 2.0, size.y / 2.0 + 11), 16, color, display)


## What this card shows for its company: the Founder preview, else the
## room's company (custom or standard).
func _look() -> Dictionary:
	if not preview_look.is_empty():
		var cid := String(preview_look.get("color", "yellow"))
		var n := String(preview_look.get("name", ""))
		return {
			"name": n, "short": Companies.short_of_name(n, company),
			"color": Companies.PALETTE.get(cid, Companies.GOLD), "text": Companies.text_on(cid),
			"logo": String(preview_look.get("logo", "sun")), "picture": preview_look.get("picture"),
		}
	var comp := Companies.get_company(company)
	return {
		"name": String(comp["name"]), "short": String(comp["short"]),
		"color": comp["color"], "text": Companies.band_text_color(company),
		"logo": Companies.logo_of(company), "picture": Companies.picture_of(company),
	}


## The company's logo in the art window: its approved picture in a round
## frame, else its drawn logo (CompanyLogos).
func _draw_logo(look: Dictionary, center: Vector2, box: float, color: Color) -> void:
	var pic = look.get("picture")
	if pic is Texture2D:
		CompanyLogos.draw_picture(self, pic, center, box * 0.9)
	else:
		CompanyLogos.draw(self, String(look["logo"]), center, box, color)


func _draw_coin_badge(n: int, c: Vector2) -> void:
	# WHY scale the drawing, not the radius: the count's font size is a whole
	# number of pixels, so a growing radius would make the digit jitter.
	draw_set_transform(c, 0.0, Vector2.ONE * (1.0 + CapitalChip.COIN_POP * _badge_pop))
	CapitalChip.badge(self, Vector2.ZERO, COIN_BADGE_R, n)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _art_rect() -> Rect2:
	var name_y := INSET + BAND_H + 4
	return Rect2(INSET, name_y + 20, size.x - INSET * 2, size.y - name_y - 20 - FOOT_H - INSET)


func _coin_spot_local() -> Vector2:
	return size / 2.0 + coin_offset()


## Where the coin badge sits on screen (canvas coordinates), so a coin
## thrown at this share lands exactly on it.
func coin_spot() -> Vector2:
	return get_global_transform() * _coin_spot_local()


## The badge's radius on screen, for sizing a coin that lands on it.
func coin_spot_radius() -> float:
	return COIN_BADGE_R * get_global_transform().get_scale().x


## Where the coin badge sits relative to the card's centre, in card units
## (for a share that has no card view yet).
static func coin_offset() -> Vector2:
	var name_y := INSET + BAND_H + 4
	var art := Rect2(INSET, name_y + 20, W - INSET * 2, H - name_y - 20 - FOOT_H - INSET)
	return art.get_center() + Vector2(0, art.size.y * 0.16) - Vector2(W, H) / 2.0


## A coin landed: count it now and swell the badge, so the coin and the
## number read as one thing instead of the number appearing later. `cap` is
## the count the newest view gives this share: a render of that view may
## already include this coin, and the count must never run past it.
func add_coin(cap: int = -1) -> void:
	coins = coins + 1 if cap < 0 else mini(coins + 1, cap)
	queue_redraw()
	if UiTheme.reduce_motion():
		return
	if _badge_tween != null and _badge_tween.is_valid():
		_badge_tween.kill()
	# Same feel as the capital chips' tick (SeatView POP_UP / POP_DOWN).
	_badge_tween = create_tween()
	_badge_tween.tween_property(self, "_badge_pop", 1.0, 0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_badge_tween.tween_property(self, "_badge_pop", 0.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## A share you may not take (you hold its regulator token): diagonal hatching.
func _draw_blocked_stripes(rect: Rect2) -> void:
	var inner := rect.grow(-3)
	var x := inner.position.x - inner.size.y
	while x < inner.end.x:
		var a := Vector2(x, inner.end.y)
		var b := Vector2(x + inner.size.y, inner.position.y)
		var seg = Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]))
		for part in seg:
			draw_polyline(part, Color(Companies.INK, 0.28), 5.0)
		x += 16.0


## Centred text no wider than `max_w`: past the smallest size it is
## squeezed sideways, so a long typed company name never leaves the card.
func _draw_fit_text(text: String, at: Vector2, px: int, max_w: float, color: Color, font: Font) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if w <= max_w:
		_draw_centered_text(text, at, px, color, font)
		return
	var sx := max_w / w
	draw_set_transform(at, 0.0, Vector2(sx, 1.0))
	draw_string(font, Vector2(-w / 2.0, px / 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_centered_text(text: String, at: Vector2, px: int, color: Color, font: Font = null) -> void:
	if font == null:
		font = UiTheme.ui_font()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x
	draw_string(font, at + Vector2(-w / 2.0, px / 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
