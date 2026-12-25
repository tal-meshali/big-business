class_name ButtonPress
extends RefCounted
## Makes a raised button (GlossBox) travel when it is pressed: the whole face,
## with its label, icon and art, goes down onto its base in 0.06 s and springs
## back when let go. The base stays where it is, so it reads as a real key.
##
## Only the drawing moves. The control keeps its place, so containers do not
## undo the press and a finger on the edge stays on the button.
## With reduced motion the face is down while held, without the travel.

## How far down a button is drawn, 0 (up) to 1 (on its base). GlossBox reads it.
const META := &"press_depth"
const _TWEEN := &"press_tween"
const _HELD := &"press_held"
const DOWN := 0.06
const UP := 0.2


static func attach(b: BaseButton) -> void:
	b.set_meta(META, 0.0)
	b.button_down.connect(_down.bind(b))
	b.button_up.connect(_up.bind(b))
	b.toggled.connect(func(_on: bool) -> void:
		_up(b))
	# A new size or place puts the control's own transform back.
	b.item_rect_changed.connect(b.queue_redraw)
	b.draw.connect(func() -> void:
		# WHY here: a Control resets its transform each time it redraws.
		var down := Transform2D(0.0, Vector2(0, travel(b) * b.get_meta(META)))
		RenderingServer.canvas_item_set_transform(b.get_canvas_item(), b.get_transform() * down)
		# Picked or let go from code, without a signal: only a redraw tells.
		if not b.has_meta(_TWEEN) and not b.has_meta(_HELD) and b.get_meta(META) != _rest(b):
			_place.call_deferred(_rest(b), b))
	b.hidden.connect(func() -> void:
		b.remove_meta(_HELD)
		_stop(b)
		_place(_rest(b), b))


## A picked toggle stays halfway down, like a key held in.
static func _rest(b: BaseButton) -> float:
	return 0.6 if b.toggle_mode and b.button_pressed else 0.0


static func _stop(b: BaseButton) -> void:
	if b.has_meta(_TWEEN):
		(b.get_meta(_TWEEN) as Tween).kill()
		b.remove_meta(_TWEEN)


static func _down(b: BaseButton) -> void:
	b.set_meta(_HELD, true)
	_stop(b)
	if UiTheme.reduce_motion() or not b.is_inside_tree():
		_place(1.0, b)
		return
	var tw := b.create_tween()
	b.set_meta(_TWEEN, tw)
	tw.tween_method(_place.bind(b), b.get_meta(META), 1.0, DOWN).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _up(b: BaseButton) -> void:
	b.remove_meta(_HELD)
	_stop(b)
	if UiTheme.reduce_motion() or not b.is_inside_tree():
		_place(_rest(b), b)
		return
	var tw := b.create_tween()
	b.set_meta(_TWEEN, tw)
	var at: float = b.get_meta(META)
	if at < 0.95 and not b.disabled and b.is_hovered():
		# WHY: a quick tap lifts before the face is down; it still gets a press.
		tw.tween_method(_place.bind(b), at, 1.0, DOWN * (1.0 - at))
		at = 1.0
	tw.tween_method(_place.bind(b), at, _rest(b), UP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.finished.connect(_stop.bind(b))


static func _place(depth: float, b: BaseButton) -> void:
	b.set_meta(META, depth)
	b.queue_redraw()


static func travel(b: BaseButton) -> float:
	var face: StyleBox = b.raised_box() if b.has_method("raised_box") else b.get_theme_stylebox("normal")
	return (face as GlossBox).travel() if face is GlossBox else 0.0
