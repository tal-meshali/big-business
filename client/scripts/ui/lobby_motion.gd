extends RefCounted
## Animate the surface independently of its shade and keyboard offsets.
const MOTION := &"lobby_motion"
const SURFACE := &"lobby_surface"


static func attach(root: Control, surface: Control) -> void:
	root.set_meta(SURFACE, surface)
	root.visibility_changed.connect(func() -> void:
		if root.is_visible_in_tree():
			_move(root, true)
		else:
			_stop(root)
			root.modulate.a = 1.0
			surface.scale = Vector2.ONE)


static func _stop(root: Control) -> void:
	if root.has_meta(MOTION):
		var tween: Tween = root.get_meta(MOTION)
		tween.kill()
		root.remove_meta(MOTION)


static func close(root: Control, done := Callable()) -> void:
	if not root.has_meta(SURFACE):
		root.hide()
		if done.is_valid():
			done.call()
		return
	_move(root, false, done)


static func _move(root: Control, opening: bool, done := Callable()) -> void:
	_stop(root)
	var surface: Control = root.get_meta(SURFACE)
	var reduced := UiTheme.reduce_motion()
	var duration := 0.1 if reduced else (0.24 if opening else 0.16)
	if opening:
		root.modulate.a = 0.0
		if not reduced:
			surface.scale = Vector2.ONE * 0.91
	var tw := root.create_tween().set_parallel()
	root.set_meta(MOTION, tw)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if opening else Tween.EASE_IN)
	tw.tween_property(root, "modulate:a", 1.0 if opening else 0.0, duration)
	if not reduced:
		tw.tween_method(func(value: float) -> void:
			surface.pivot_offset = surface.size * Vector2(0.5, 1.0)
			surface.scale = Vector2.ONE * value,
			surface.scale.x, 1.0 if opening else 0.91, duration)
	tw.finished.connect(func() -> void:
		root.remove_meta(MOTION)
		if not opening:
			root.hide()
			if done.is_valid():
				done.call())
