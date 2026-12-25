class_name DockSlide
extends Control
## The finger on the lobby's bottom tabs. A piece of glass lands on the tab
## that is touched and runs along the bar with the finger: tabs blur as it
## passes over them and come out clear and larger where it stops, with the
## phone's own light tick at each. Nothing opens until the finger lifts, and
## lifting it away from the bar cancels.
##
## It sits under the tabs and takes their touches; the tabs stay buttons, so
## screen readers and tests press them as before.

const LENS := preload("res://scripts/ui/dock_lens.gdshader")
## The glass, dp: a little wider than a tab, and taller than the bar's row.
const GLASS := Vector2(76, 70)
const CORNER := 22.0
## Room round it for its shadow, dp.
const PAD := 14.0
## How far above the bar a finger still counts as on it, dp.
const REACH := 28.0
## The glass trails the finger like something with weight: a spring, per s².
const PULL := 900.0
const DRAG := 48.0
## Tabs a second at which a passing tab is fully blurred.
const FAST := 5.0
## How much nearer the next tab must be before it takes over, dp. WHY: a
## finger resting between two tabs is never quite still.
const STICK := 6.0

var s := 1.85
var _tabs: HBoxContainer
## The tab under the finger, or null.
var _on: IconTile
var _held := false
var _from := Vector2.ZERO
## Where the glass goes, and where it is.
var _to := 0.0
var _x := 0.0
var _speed := 0.0
var _show := 0.0
var _tween: Tween
var _lens: ColorRect
var _glass: ShaderMaterial


## Adds the slide under `tabs`, in the bar that holds them, and its glass
## over them.
static func attach(tabs: HBoxContainer, p_s: float) -> DockSlide:
	var d := DockSlide.new()
	d.s = p_s
	d._tabs = tabs
	var bar := tabs.get_parent()
	bar.add_child(d)
	bar.move_child(d, tabs.get_index())
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t: IconTile in tabs.get_children():
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# WHY a holder: the bar is a container and would stretch the glass.
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(over)
	d._glass = ShaderMaterial.new()
	d._glass.shader = LENS
	d._glass.set_shader_parameter("corner", CORNER * p_s)
	d._glass.set_shader_parameter("rim", UiTheme.VIOLET)
	d._lens = ColorRect.new()
	d._lens.material = d._glass
	d._lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(d._lens)
	d._warm()
	d.set_process(false)
	d.visibility_changed.connect(d._drop)
	return d


## Draws the glass once, unseen, as the bar first shows. WHY: the phone builds
## a shader at its first draw, and the first touch had no glass while it did.
func _warm() -> void:
	_glass.set_shader_parameter("shown", 0.0)
	_lens.size = Vector2.ONE * 8.0
	_lens.draw.connect(func() -> void:
		get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_held = true
			_on = null
			_from = event.position
			_follow(event.position, false)
		elif _held:
			# A fast flick can lift far from its last movement.
			if event.position != _from:
				_follow(event.position, true)
			_held = false
			var picked := _on
			_fade(0.0)
			_light(null)
			if picked != null and picked.visible and not picked.disabled and not event.canceled and not SheetMotion.any_up():
				# It lets go of the glass on the tab it opens.
				_to = _center(picked)
				picked.hop()
				picked.pressed.emit()
		accept_event()
	elif event is InputEventMouseMotion and _held:
		_follow(event.position, true)
		accept_event()


## The bar's edges take the finger too, not only the row of tabs.
func _has_point(at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(8.0 * s).has_point(at)


func _notification(what: int) -> void:
	# The phone may not tell of the lift once another app is in front.
	if _held and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_let_go()


## The glass goes and the lift will open nothing.
func _let_go() -> void:
	_held = false
	_light(null)
	_fade(0.0)


## The bar went away under the finger.
func _drop() -> void:
	if is_visible_in_tree():
		return
	_held = false
	_light(null)
	if _tween != null:
		_tween.kill()
	_show = 0.0
	_place()


func _follow(at: Vector2, sliding: bool) -> void:
	var on_bar := at.y > -REACH * s and at.y < size.y + REACH * s
	var tab := _tab_at(at.x) if on_bar else null
	if sliding and tab != null and _on != null and absf(_center(_on) - at.x) - absf(_center(tab) - at.x) < STICK * s:
		tab = _on
	if tab != _on:
		if sliding and tab != null and _on != null:
			Sfx.tick()
		if (tab == null) != (_on == null):
			_fade(1.0 if tab != null else 0.0)
		_light(tab)
	if tab == null:
		return
	# A press lands on its tab; from there the glass is under the finger.
	var ends := _ends()
	_to = clampf(at.x, ends.x, ends.y) if sliding else _center(tab)
	if not sliding:
		_x = _to
		_speed = 0.0
	set_process(true)
	_place()


func _process(delta: float) -> void:
	if _held and SheetMotion.any_up():
		# Something opened by itself: the bar is covered.
		_let_go()
	if UiTheme.reduce_motion():
		_x = _to
		_speed = 0.0
	else:
		# Short steps: a dropped frame must not make the spring overshoot.
		var left := minf(delta, 0.1)
		while left > 0.0:
			var step := minf(left, 1.0 / 120.0)
			_speed += ((_to - _x) * PULL - _speed * DRAG) * step
			_x += _speed * step
			left -= step
	_place()
	if not _held and _show <= 0.0:
		set_process(false)


func _place() -> void:
	_lens.visible = _show > 0.0
	if not _lens.visible:
		return
	var glass := GLASS * s
	var tab := _tab_at(_x)
	var pitch := maxf(1.0, tab.size.x)
	var rush := absf(_speed) / pitch / FAST
	if not UiTheme.reduce_motion():
		# It stretches along its way and keeps its volume.
		var stretch := minf(rush, 1.0) * 0.14
		glass *= Vector2(1.0 + stretch, 1.0 - stretch * 0.6) * lerpf(0.86, 1.0, _show)
	# Clear when it rests on a tab, frosted between two or on the run.
	var off := absf(_x - _center(tab)) / (pitch * 0.5)
	_glass.set_shader_parameter("blur", clampf(maxf(smoothstep(0.12, 0.8, off), rush), 0.0, 1.0))
	_glass.set_shader_parameter("glass", glass)
	_glass.set_shader_parameter("shown", _show)
	var quad := glass + Vector2.ONE * PAD * 2.0 * s
	_glass.set_shader_parameter("quad", quad)
	_lens.size = quad
	_lens.position = Vector2(_x, tab.get_global_rect().get_center().y - global_position.y) - quad / 2.0


## Middle of the first and last tab.
func _ends() -> Vector2:
	var xs := _shown().map(_center)
	return Vector2(xs.min(), xs.max())


func _shown() -> Array:
	return _tabs.get_children().filter(func(t: Control) -> bool: return t.visible)


func _center(tab: Control) -> float:
	return tab.get_global_rect().get_center().x - global_position.x


func _tab_at(x: float) -> IconTile:
	var best: IconTile = null
	for t: IconTile in _shown():
		if best == null or absf(_center(t) - x) < absf(_center(best) - x):
			best = t
	return best


func _light(tab: IconTile) -> void:
	_on = tab
	for t: IconTile in _tabs.get_children():
		t.lit = t == tab


func _fade(to: float) -> void:
	if _tween != null:
		_tween.kill()
	set_process(true)
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float) -> void: _show = v, _show, to, 0.14 if to > 0.0 else 0.2)
