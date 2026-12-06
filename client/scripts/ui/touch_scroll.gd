class_name TouchScroll
## Lets a finger drag that starts on a button, a share or a plate inside a
## scrolling sheet scroll the sheet.
##
## WHY: Buttons, panels and plain Controls stop the mouse by default, so on
## a phone a drag that began on one of them never reached the
## ScrollContainer and the sheet "sometimes" would not scroll. With PASS
## the control still gets its tap; the ScrollContainer takes over (and
## cancels the tap) once the finger moves.
##
## Text fields, sliders, nested scrolls and controls marked with KEEP
## (their own drag, such as the crop box) keep the touch.

## Meta key: set it on a control that handles its own drags.
const KEEP := &"touch_scroll_keep"


## How far (px) a finger may wander before a press becomes a scroll.
## WHY: with the default 0, a tap that moved a single pixel scrolled the
## sheet and the tap was lost; a real finger nearly always moves a little.
const DEADZONE := 12


## Applies to everything under `scroll` now and to what is added later.
static func watch(scroll: ScrollContainer) -> void:
	scroll.scroll_deadzone = DEADZONE
	if scroll.is_inside_tree():
		_start(scroll)
	scroll.tree_entered.connect(func() -> void: _start(scroll))


static func _start(scroll: ScrollContainer) -> void:
	_pass_tree(scroll, scroll)
	var tree := scroll.get_tree()
	var on_added := func(n: Node) -> void:
		if n is Control and scroll.is_ancestor_of(n):
			_pass(n, scroll)
	if not tree.node_added.is_connected(on_added):
		tree.node_added.connect(on_added)
	scroll.tree_exiting.connect(func() -> void:
		if tree.node_added.is_connected(on_added):
			tree.node_added.disconnect(on_added), CONNECT_ONE_SHOT)


static func _pass_tree(n: Node, scroll: ScrollContainer) -> void:
	for c in n.get_children():
		if c is Control:
			_pass(c, scroll)
		if not (c is ScrollContainer):
			_pass_tree(c, scroll)


static func _pass(c: Control, scroll: ScrollContainer) -> void:
	if c.mouse_filter != Control.MOUSE_FILTER_STOP or keeps_touch(c, scroll):
		return
	c.mouse_filter = Control.MOUSE_FILTER_PASS


## True when `c` (or a control between it and `scroll`) handles drags itself.
static func keeps_touch(c: Control, scroll: ScrollContainer) -> bool:
	var n: Node = c
	while n != null and n != scroll:
		if n is LineEdit or n is TextEdit or n is Range or n is ScrollContainer or n.has_meta(KEEP):
			return true
		n = n.get_parent()
	return false
