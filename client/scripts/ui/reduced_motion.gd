class_name ReducedMotion
extends RefCounted
## True when the player asked the system for less motion. Animations then
## drop movement and scale but keep fades and colour changes.
## Its own small file, so what UiTheme builds on can ask too.

static var _on := false
static var _checked_ms := -1


## WHY cached for a couple of seconds: seats redraw every frame, and on a
## phone the query goes through the platform each time.
static func is_on() -> bool:
	var now := Time.get_ticks_msec()
	if _checked_ms < 0 or now - _checked_ms > 2000:
		# WHY == 1: it returns -1 when the platform cannot tell.
		_on = DisplayServer.accessibility_should_reduce_animation() == 1
		_checked_ms = now
	return _on
