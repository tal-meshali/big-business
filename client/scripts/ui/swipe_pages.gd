class_name SwipePages
extends Container
## Pages side by side, one on screen at a time: they follow a sideways drag
## and glide to the page the finger was heading for. For sheets that show
## their content in pages instead of one long scroll; pair it with a
## `TabStrip` through `moved` and `turned`.
##
## Each child is a page and gets the whole box. One spring drives every
## move, so a page can be caught on its way and keeps the finger's speed.
## With reduced motion a page is in place at once; it still follows the
## finger, because the player is the one moving it.

## Every step of the way, in pages (1.4 is between the second and third).
signal moved(at: float)
## A page was picked, by finger or by `go`. The way there may still be ahead.
signal turned(index: int)

## Critically damped spring speed (1/s): there in about 0.3 s.
const SPEED := 20.0
## Finger travel (dp) before a press becomes a drag.
const SLOP_DP := 8.0
## A drag past this share of a page turns it; so does a flick (dp per s).
const TURN_AT := 0.35
const FLICK_DP := 350.0
## How much the first and last page give when pulled past their place.
const GIVE := 0.2
## Pages with more of the way than this ahead are caught by a touch at once,
## as a moving list is: the touch presses nothing that is only passing by.
const PASSING := 0.1

enum Drag { NONE, WAITING, MOVING }

## The sheet (a `SheetMotion` root) the pages are on. A finger pulling that
## sheet, or one on another sheet above it, turns no page.
var sheet: Control
## Px between two pages, so a page leaves past the sheet's own margins.
var gap := 0.0
var current := 0
## Where the pages stand, in pages, and their speed (pages per s).
var _at := 0.0
var _speed := 0.0
var _drag := Drag.NONE
var _from := Vector2.ZERO
var _grabbed_at := 0.0
var _last_x := 0.0
var _last_us := 0


func _init() -> void:
	set_process(false)


func page_count() -> int:
	return get_child_count()


## Turns to page `i`.
func go(i: int, animate := true) -> void:
	i = clampi(i, 0, maxi(0, page_count() - 1))
	var other := i != current
	current = i
	_drag = Drag.NONE
	if animate and is_visible_in_tree() and not UiTheme.reduce_motion():
		set_process(true)
	else:
		_rest()
	if other:
		turned.emit(i)


## Puts the pages between two of them, for a tab pill held by a finger; `go`
## lets them settle.
func hold(at: float) -> void:
	_drag = Drag.NONE
	_speed = 0.0
	set_process(false)
	_move_to(at)


func _rest() -> void:
	_speed = 0.0
	set_process(false)
	_move_to(float(current))


func _move_to(at: float) -> void:
	_at = at
	_place()
	moved.emit(at)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_place()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_drag = Drag.NONE
		_rest()


## WHY pages out of sight are hidden: they must not be reached by keyboard
## or read out by a screen reader.
func _place() -> void:
	var dir := -1.0 if is_layout_rtl() else 1.0
	for i in page_count():
		var page: Control = get_child(i)
		page.visible = absf(i - _at) < 0.999
		if page.visible:
			fit_child_in_rect(page, Rect2(Vector2(roundf((i - _at) * dir * _step()), 0), size))


func _step() -> float:
	return maxf(1.0, size.x + gap)


func _process(delta: float) -> void:
	if _drag == Drag.MOVING:
		return
	# Critically damped spring, solved exactly so a slow frame cannot overshoot.
	var x := _at - current
	var pull := _speed + SPEED * x
	var fade := exp(-SPEED * delta)
	_speed = (_speed - SPEED * pull * delta) * fade
	x = (x + pull * delta) * fade
	if absf(x) * _step() < 0.5 and absf(_speed) * _step() < 20.0:
		_rest()
	else:
		_move_to(current + x)


## WHY _input: buttons under the finger take the touch, so the pages watch
## it on the way in and only consume it once it is a drag.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var ours := get_global_rect().has_point(event.position) and (sheet == null or SheetMotion.is_top(sheet))
			_drag = Drag.WAITING if ours else Drag.NONE
			_from = event.position
			if ours and absf(_at - current) > PASSING:
				_grab(event.position)
				get_viewport().set_input_as_handled()
		elif _drag != Drag.NONE:
			_release(event.canceled)
	elif event is InputEventMouseMotion and _drag != Drag.NONE:
		_track(event.position)
	elif event is InputEventScreenDrag and _drag == Drag.MOVING:
		get_viewport().set_input_as_handled()


func _track(at: Vector2) -> void:
	if _drag == Drag.WAITING:
		var d := at - _from
		if sheet != null and SheetMotion.took_touch(sheet):
			_drag = Drag.NONE
			return
		if d.length() < UiTheme.dp(SLOP_DP):
			return
		# The same signal a scrolling list sends: a pressed button lets go.
		# WHY whichever way it went: a finger that moves up to scroll must not
		# buy what it started on.
		propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		if absf(d.x) <= absf(d.y):
			_drag = Drag.NONE
			return
		# WHY from here: the slop is not added, so the page does not jump.
		_grab(at)
	var dir := 1.0 if is_layout_rtl() else -1.0
	var to := _grabbed_at + (at.x - _from.x) * dir / _step()
	var last := page_count() - 1.0
	var inside := clampf(to, 0.0, last)
	_move_to(inside + (to - inside) * GIVE)
	var now := Time.get_ticks_usec()
	var dt := (now - _last_us) / 1000000.0
	if dt > 0.002:
		_speed = lerpf(_speed, (at.x - _last_x) * dir / _step() / dt, 0.6)
		_last_x = at.x
		_last_us = now
	get_viewport().set_input_as_handled()


func _grab(at: Vector2) -> void:
	_from = at
	_drag = Drag.MOVING
	_grabbed_at = _at
	_speed = 0.0
	_last_x = at.x
	_last_us = Time.get_ticks_usec()


func _release(canceled: bool) -> void:
	var moving := _drag == Drag.MOVING
	_drag = Drag.NONE
	if not moving:
		return
	# A finger that stopped before lifting has no speed left.
	if Time.get_ticks_usec() - _last_us > 80000:
		_speed = 0.0
	var to := current
	var flick := UiTheme.dp(FLICK_DP) / _step()
	var gliding := absf(current - _grabbed_at) > 0.01
	if canceled or (gliding and absf(_at - _grabbed_at) * _step() < UiTheme.dp(SLOP_DP)):
		# Only touched on its way: it goes on.
		_speed = 0.0
	elif absf(_speed) > flick:
		# The next page the way the finger went, from where it let go.
		to = ceili(_at) if _speed > 0.0 else floori(_at)
		if gliding and signf(current - _grabbed_at) == signf(_speed):
			# A second flick before the first page has arrived turns another.
			to = current + int(signf(_speed))
	elif gliding:
		# Caught between two pages: the nearer one.
		to = roundi(_at)
	elif absf(_at - current) > TURN_AT:
		to = current + int(signf(_at - current))
	to = clampi(to, 0, page_count() - 1)
	if _at < 0.0 or _at > page_count() - 1.0:
		# Past its place it moved at a part of the finger's speed.
		_speed *= GIVE
	if to != current:
		Sfx.tick()
	go(to)
