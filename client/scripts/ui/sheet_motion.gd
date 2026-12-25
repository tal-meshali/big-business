class_name SheetMotion
extends Node
## Moves a pop-up like a system sheet: it slides up from the bottom edge,
## follows a finger that pulls it down, and slides back down when closed.
## The dimmed room behind fades with the sheet's position.
##
## One spring drives opening, closing and letting go, so a sheet can be
## caught in the middle of any of them and keeps the finger's speed.
## A pull that starts on a list scrolls the list first: the sheet only moves
## when the list is already at its top. Text fields, sliders and controls
## marked TouchScroll.KEEP keep their own drags.
##
## With reduced motion on, opening and closing are a short fade; the sheet
## still follows the finger, because the player is the one moving it.

const META := &"sheet_motion"
## Spring speeds (1/s), critically damped: about 0.35 s in, 0.25 s out.
const OPEN_SPEED := 18.0
const CLOSE_SPEED := 24.0
## Fade with reduced motion, seconds.
const FADE := 0.12
## Finger travel (dp) before a press becomes a pull.
const SLOP_DP := 6.0
## A pull past this share of the way closes; so does a flick (dp per s).
const CLOSE_AT := 0.35
const FLICK_DP := 550.0
## How much a sheet gives when pulled up past its place.
const GIVE := 0.12

enum Pull { NONE, WAITING, MOVING }

## Open sheets, the top one last.
static var _open: Array[SheetMotion] = []
## Tests and screenshots: sheets are in place at once.
static var instant := false

var _root: Control
var _surface: Control
## The visible card: what a pull may start on, and what must leave the screen.
var _card: Control
var _shade: CanvasItem
## Called after the player pulls the sheet away or uses Android's back.
var _dismissed: Callable
## An edit inside the sheet: `editing` says one is open, and `end_edit`
## leaves it. Meanwhile the sheet cannot be pulled away, so the edit is not
## lost by a slip, and Android's back ends the edit first.
var editing := Callable()
var end_edit := Callable()
## False while the sheet must be answered (the first name).
var can_dismiss := true
## A page this sheet covers whole: hidden while covered, shown while it moves.
var behind: Control

## Px the surface sits below its place, and its speed.
var _shift := 0.0
var _speed := 0.0
var _closing := false
var _settled := true
## Frames to wait before moving, while the new sheet gets its size.
var _fresh := 0
var _done: Callable
## While the sheet is being moved, its `resized` says nothing new.
var _moving := false
## The surface's last height, to keep its top edge still when it grows.
var _tall := 0.0
## The finger closed it, so the finger may catch it again. A button's close
## has been acted on already (a name saved, a room joined) and must finish.
var _pulled_away := false
## A page that fills the screen: it dims the room showing above it.
var _page := false
var _pull := Pull.NONE
## This touch has moved the sheet, so it is nothing else (a page swipe).
var _took_touch := false
var _from := Vector2.ZERO
var _grabbed_at := 0.0
var _last_y := 0.0
var _last_us := 0


## `root` is the overlay whose `visible` opens it. `surface` is what moves.
## `shade` dims what is behind (the root itself when it is a separate node).
## `card` is the visible panel when `surface` is only its positioner.
static func attach(root: Control, surface: Control, dismissed := Callable(), shade: CanvasItem = null, card: Control = null) -> SheetMotion:
	var m := SheetMotion.new()
	m._root = root
	m._surface = surface
	m._card = card if card != null else surface
	m._shade = shade if shade != null else (root if root != surface else null)
	m._dismissed = dismissed
	root.set_meta(META, m)
	root.add_child(m, false, Node.INTERNAL_MODE_BACK)
	root.visibility_changed.connect(m._on_visibility)
	surface.resized.connect(m._refresh)
	if surface.get_parent() is Container:
		# A container puts its children back in place on every layout.
		surface.get_parent().sort_children.connect(func() -> void:
			var keep := m._shift
			m._shift = 0.0
			m._move_to(keep))
	m._on_visibility()
	return m


## For a page as large as the screen, which has no room round it for a shade:
## the room it uncovers on its way is dimmed instead.
func dim_above() -> void:
	_page = true
	_root.draw.connect(func() -> void:
		if _shift > 0.0:
			var tall := _shift + UiTheme.dp(14)
			var dim := Color(UiTheme.NIGHT, 0.72 * clampf(1.0 - _shift / _travel(), 0.0, 1.0))
			_root.draw_rect(Rect2(0, -tall, _root.size.x, tall), dim))


static func of(root: Control) -> SheetMotion:
	return root.get_meta(META) if root.has_meta(META) else null


## Shows the sheet, also while it is still on its way out.
static func open(root: Control) -> void:
	var m := of(root)
	if m != null and root.visible and m._closing:
		m._start(false)
	root.visible = true


## Slides the sheet away, then hides it and calls `done`.
static func close(root: Control, done := Callable()) -> void:
	var m := of(root)
	if m == null or not root.is_visible_in_tree():
		root.visible = false
		if done.is_valid():
			done.call()
		return
	if m._closing:
		return
	m._done = done
	m._pulled_away = false
	m._start(true)
	if instant:
		m._arrive()


static func is_closing(root: Control) -> bool:
	var m := of(root)
	return m != null and m._closing


## True inside a step of the sheet. A page as large as the screen changes
## size on the way through one, which is nothing to lay out again for.
static func is_stepping(root: Control) -> bool:
	var m := of(root)
	return m != null and m._moving


## True when the finger now down, or just lifted, has pulled the sheet.
static func took_touch(root: Control) -> bool:
	var m := of(root)
	return m != null and m._took_touch


## How far below its place the sheet holding `c` is right now, in px.
static func shift_of(c: Control) -> float:
	var n: Node = c
	while n != null:
		if n.has_meta(META):
			return n.get_meta(META)._shift
		n = n.get_parent()
	return 0.0


func _exit_tree() -> void:
	_leave_stack()


func _on_visibility() -> void:
	if _root.is_visible_in_tree():
		if _open.has(self):
			return
		if not _open.is_empty() and _open.back()._pull != Pull.NONE:
			# It is covered now and will not see the finger lift.
			_open.back()._let_go()
		_open.append(self)
		get_tree().quit_on_go_back = false
		_speed = 0.0
		if instant:
			_start(false)
			_arrive()
			return
		if UiTheme.reduce_motion():
			_root.modulate.a = 0.0
		else:
			_move_to(_travel())
		_fresh = 2
		_start(false)
	else:
		_rest()


## Back in place and at rest, for a sheet that was hidden or has arrived.
func _rest() -> void:
	_leave_stack()
	_closing = false
	_settled = true
	_pull = Pull.NONE
	_speed = 0.0
	_move_to(0.0)
	_root.modulate.a = 1.0
	_uncover()
	set_process(false)


func _leave_stack() -> void:
	if _open.has(self):
		_open.erase(self)
		if is_inside_tree():
			# WHY: on Android, back closes the sheet instead of the app.
			get_tree().quit_on_go_back = _open.is_empty()


func _uncover() -> void:
	if behind != null:
		behind.visible = true


func _start(closing: bool) -> void:
	_closing = closing
	_settled = false
	_pull = Pull.NONE
	_uncover()
	if closing:
		# The keyboard goes down with the sheet.
		var focus := _root.get_viewport().gui_get_focus_owner()
		if focus != null and _root.is_ancestor_of(focus):
			focus.release_focus()
	set_process(true)


## Px from the sheet's place to fully below the screen, with its shadow.
func _travel() -> float:
	var top := _card.get_global_rect().position.y - _shift
	return maxf(1.0, _root.get_viewport_rect().size.y - top + UiTheme.dp(14))


func _move_to(shift: float) -> void:
	var by := shift - _shift
	_shift = shift
	if by != 0.0:
		_moving = true
		if _surface.get_parent() is Container:
			_surface.position.y += by
		else:
			# WHY offsets, not position: position would freeze the height the
			# sheet has now, and a new sheet's text has not wrapped yet.
			_surface.offset_top += by
			_surface.offset_bottom += by
		_moving = false
		_tall = _surface.size.y
		if _page:
			_root.queue_redraw()
	if _shade != null:
		_shade.self_modulate.a = clampf(1.0 - _shift / _travel(), 0.0, 1.0)


## A sheet still opening may change height once its content is laid out, or
## when an answer from the server fills it.
func _refresh() -> void:
	if _moving:
		return
	var grown := _surface.size.y - _tall
	_tall = _surface.size.y
	if _fresh > 0 and _shift > 0.0:
		_move_to(_travel())
	elif not _settled and not _closing and grown > 0.0 and _surface.anchor_top == 1.0 \
			and (_pull == Pull.MOVING or not UiTheme.reduce_motion()):
		# It stands on the bottom edge, so growing would throw its top up.
		_grabbed_at += grown
		_move_to(_shift + grown)
	elif _settled and grown > 0.0 and _surface.anchor_top == 1.0 and _open.has(self) \
			and not instant and not UiTheme.reduce_motion():
		# An answer that comes after it has landed: it rises to its new height.
		_move_to(grown)
		_settled = false
		set_process(true)


func _process(delta: float) -> void:
	if _settled or _pull == Pull.MOVING:
		return
	if _fresh > 0:
		_fresh -= 1
		_refresh()
		return
	var travel := _travel()
	var target := travel if _closing else 0.0
	if UiTheme.reduce_motion():
		_root.modulate.a = move_toward(_root.modulate.a, 0.0 if _closing else 1.0, delta / FADE)
		if not _closing:
			_move_to(0.0)
		if _root.modulate.a == (0.0 if _closing else 1.0):
			_arrive()
		return
	# Critically damped spring, solved exactly so a slow frame cannot overshoot.
	var k := CLOSE_SPEED if _closing else OPEN_SPEED
	var x := _shift - target
	var pull := _speed + k * x
	var fade := exp(-k * delta)
	_speed = (_speed - k * pull * delta) * fade
	var next := target + (x + pull * delta) * fade
	if not _closing and _shift > 0.0 and next < 0.0:
		# Flung upwards: it stops at its place.
		next = 0.0
		_speed = 0.0
	_move_to(next)
	if (_closing and _shift >= travel * 0.985) or (not _closing and absf(_shift) < 0.5 and absf(_speed) < 20.0):
		_arrive()


func _arrive() -> void:
	_settled = true
	_speed = 0.0
	set_process(false)
	if not _closing:
		_move_to(0.0)
		if behind != null:
			behind.visible = false
		return
	var done := _done
	_done = Callable()
	_root.visible = false
	# A root whose parent is hidden sends no signal of its own.
	_rest()
	if done.is_valid():
		done.call()


func _dismiss() -> void:
	close(_root, _dismissed)
	_pulled_away = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _open.is_empty() and _open.back() == self and not _closing:
		if editing.is_valid() and editing.call():
			end_edit.call()
		elif can_dismiss:
			_dismiss()


## WHY _input: buttons and lists under the finger take the touch, so the
## sheet watches it on the way in and only consumes it once it is a pull.
func _input(event: InputEvent) -> void:
	# Nothing on a leaving sheet may be tapped, also when it uncovers a new one.
	if _closing and _root.is_visible_in_tree() and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and _card.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
	if _open.is_empty() or _open.back() != self or not _root.is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position)
		elif _pull != Pull.NONE:
			_release(event.canceled)
	elif event is InputEventMouseMotion and _pull != Pull.NONE:
		_track(event.position)
	elif event is InputEventScreenDrag and _pull == Pull.MOVING:
		# The same finger's touch event, which lists also scroll by.
		get_viewport().set_input_as_handled()


func _press(at: Vector2) -> void:
	_pull = Pull.NONE
	_took_touch = false
	if not _card.get_global_rect().has_point(at):
		return
	if _closing:
		# Caught at once, whichever way the finger goes next.
		if _pulled_away and can_dismiss:
			_from = at
			_grab(at)
		return
	if editing.is_valid() and editing.call():
		return
	if can_dismiss and not _keeps_touch(_surface, at):
		_pull = Pull.WAITING
		_from = at


func _track(at: Vector2) -> void:
	if _pull == Pull.WAITING:
		var d := at - _from
		if d.length() < UiTheme.dp(SLOP_DP):
			return
		if d.y <= 0.0 or d.y <= absf(d.x):
			_pull = Pull.NONE
			return
		# WHY from here: the slop is not added, so the sheet does not jump.
		_from = at
		_grab(at)
		# The same signal a scrolling list sends: a pressed button lets go.
		_surface.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
	var shift := _grabbed_at + at.y - _from.y
	_move_to(shift if shift >= 0.0 else shift * GIVE)
	var now := Time.get_ticks_usec()
	var dt := (now - _last_us) / 1000000.0
	if dt > 0.002:
		_speed = lerpf(_speed, (at.y - _last_y) / dt, 0.6)
		_last_y = at.y
		_last_us = now
	get_viewport().set_input_as_handled()


func _grab(at: Vector2) -> void:
	_took_touch = true
	_pull = Pull.MOVING
	_fresh = 0
	_uncover()
	_closing = false
	_settled = false
	_speed = 0.0
	_grabbed_at = _shift
	_last_y = at.y
	_last_us = Time.get_ticks_usec()
	_root.modulate.a = 1.0


## Back to its place, for a pull that something else ended.
func _let_go() -> void:
	var moving := _pull == Pull.MOVING
	_pull = Pull.NONE
	if moving:
		_speed = 0.0
		_start(false)


func _release(canceled: bool) -> void:
	var moving := _pull == Pull.MOVING
	_pull = Pull.NONE
	if not moving:
		return
	# A finger that stopped before lifting has no speed left.
	if Time.get_ticks_usec() - _last_us > 80000:
		_speed = 0.0
	var flick := UiTheme.dp(FLICK_DP)
	var away := _speed > flick or (_shift > _travel() * CLOSE_AT and _speed > -flick)
	if away and not canceled:
		_dismiss()
	else:
		if _shift < 0.0:
			# Past its place it moved at a part of the finger's speed.
			_speed *= GIVE
		_start(false)


## True when a control under `at` needs vertical drags itself: a list that
## is scrolled down, a text field, a slider, the crop box.
func _keeps_touch(n: Node, at: Vector2) -> bool:
	for c in n.get_children():
		if not (c is Control) or not c.visible or not c.get_global_rect().has_point(at):
			continue
		if c is LineEdit or c is TextEdit or c is Slider or c.has_meta(TouchScroll.KEEP):
			return true
		if c is ScrollContainer:
			var bar: VScrollBar = c.get_v_scroll_bar()
			if c.scroll_vertical > 0 or (bar.is_visible_in_tree() and bar.get_global_rect().has_point(at)):
				return true
		if _keeps_touch(c, at):
			return true
	return false


## The short bar at the top of a sheet that says it can be pulled. `band` is
## the title band; it needs about 12 dp free above its content. `shown` says
## whether the sheet can be pulled right now, when that changes.
static func add_grabber(band: Control, color := Color(1, 1, 1, 0.55), shown := Callable()) -> void:
	band.draw.connect(func() -> void:
		if shown.is_valid() and not shown.call():
			return
		var bar := StyleBoxFlat.new()
		bar.bg_color = color
		bar.set_corner_radius_all(UiTheme.dp(2))
		var wide := UiTheme.dp(36)
		band.draw_style_box(bar, Rect2((band.size.x - wide) / 2.0, UiTheme.dp(5), wide, UiTheme.dp(4))))
