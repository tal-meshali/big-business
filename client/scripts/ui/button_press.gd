class_name ButtonPress
extends RefCounted
## Makes a raised button (GlossBox) travel when it is pressed: the whole face,
## with its label, icon and art, goes down onto its base in 0.06 s and springs
## back when let go. The base stays where it is, so it reads as a real key.
##
## Only the drawing moves. The control keeps its place, so containers do not
## undo the press and a finger on the edge stays on the button. A finger that
## slides off, or that starts a scroll or a pull, lets the key up at once.
## With reduced motion the face is down while held, without the travel.

## How far down a button is drawn, 0 (up) to 1 (on its base). GlossBox reads it.
const META := &"press_depth"
const _TWEEN := &"press_tween"
const _HELD := &"press_held"
## Where the button is going, so a redraw can tell a change from no change.
const _AIM := &"press_aim"
const DOWN := 0.06
const UP := 0.2


static func attach(b: BaseButton) -> void:
	b.set_meta(META, 0.0)
	b.set_meta(_AIM, 0.0)
	b.button_down.connect(func() -> void:
		b.set_meta(_HELD, true)
		_go(b, 1.0))
	b.button_up.connect(func() -> void:
		var tapped: bool = b.get_meta(_AIM) == 1.0
		b.remove_meta(_HELD)
		_go(b, _rest(b), tapped))
	# A new size or place puts the control's own transform back.
	b.item_rect_changed.connect(b.queue_redraw)
	b.draw.connect(_on_draw.bind(b))
	b.hidden.connect(func() -> void:
		b.remove_meta(_HELD)
		_stop(b)
		b.set_meta(_AIM, _rest(b))
		_place(_rest(b), b))


static func _on_draw(b: BaseButton) -> void:
	if b.disabled:
		# It is drawn lying on its base (GlossBox.sunk), so nothing moves it.
		# From there it rises when it can be used again.
		_stop(b)
		b.remove_meta(_HELD)
		b.set_meta(META, 1.0)
		b.set_meta(_AIM, 1.0)
		return
	# WHY here: a Control resets its transform each time it redraws.
	var down := Transform2D(0.0, Vector2(0, travel(b) * b.get_meta(META)))
	RenderingServer.canvas_item_set_transform(b.get_canvas_item(), b.get_transform() * down)
	# Picked from code, switched on, or no longer under the finger: there is
	# no signal for those, only a redraw.
	var aim := 1.0 if _is_under_finger(b) else _rest(b)
	if aim != b.get_meta(_AIM):
		_go.call_deferred(b, aim)


static func _is_under_finger(b: BaseButton) -> bool:
	if not b.has_meta(_HELD):
		return false
	var mode := b.get_draw_mode()
	var pressed := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	# A picked toggle shows the opposite while it is held.
	return pressed != (b.toggle_mode and b.button_pressed)


## A picked toggle stays part-way down, like a key held in.
static func _rest(b: BaseButton) -> float:
	return 0.6 if b.toggle_mode and b.button_pressed else 0.0


static func _stop(b: BaseButton) -> void:
	if b.has_meta(_TWEEN):
		(b.get_meta(_TWEEN) as Tween).kill()
		b.remove_meta(_TWEEN)


## Moves the button to a depth. `tapped` finishes the way down first: a quick
## tap lifts before the face is down, and still gets its press.
static func _go(b: BaseButton, to: float, tapped := false) -> void:
	_stop(b)
	b.set_meta(_AIM, to)
	if b.disabled:
		b.queue_redraw()
		return
	if UiTheme.reduce_motion() or not b.is_inside_tree():
		_place(to, b)
		return
	var tw := b.create_tween()
	b.set_meta(_TWEEN, tw)
	var at: float = b.get_meta(META)
	if tapped and at < 0.95:
		tw.tween_method(_place.bind(b), at, 1.0, DOWN * (1.0 - at))
		at = 1.0
	if to == 1.0:
		tw.tween_method(_place.bind(b), at, to, DOWN).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_method(_place.bind(b), at, to, UP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.finished.connect(_stop.bind(b))


static func _place(depth: float, b: BaseButton) -> void:
	b.set_meta(META, depth)
	b.queue_redraw()


static func travel(b: BaseButton) -> float:
	var face: StyleBox = b.raised_box() if b.has_method("raised_box") else b.get_theme_stylebox("normal")
	return (face as GlossBox).travel() if face is GlossBox else 0.0
