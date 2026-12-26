class_name AvatarPanel
extends Control
## The wardrobe: a full-screen page in the lobby's purple room. The avatar
## stands on a podium; on the paper sheet under it, one tab per slot with its
## colours and pieces, each drawn on the player's own avatar. A tap on a piece
## they have puts it on and saves by itself. A tap on any other tries it on,
## with its price or its level at the foot; leaving the tab or the page takes
## it off again.
##
## Prices, levels and what is owned come from the server (AvatarApi); `apply`
## takes that answer, so tests and screenshots need none.

## The coin counter's plus was pressed, or there are too few coins.
signal coins_wanted

## Tabs, in the order one dresses. "hair" is for people only.
const TABS := [["kind", "Character"], ["hair", "Hair"], ["top", "Top"], ["pants", "Pants"], ["shoes", "Shoes"], ["hat", "Hat"], ["glasses", "Glasses"], ["item", "In hand"], ["frame", "Frame"]]
const COLOR_OF := {"kind": "skin", "hair": "hairColor", "top": "topColor", "pants": "pantsColor", "shoes": "shoesColor"}
## Pieces with colours of their own.
const UNDYED := ["top_robe", "pants_gold", "shoes_gold"]
const COLUMNS := 4
## Quiet time after the last change before it is saved.
const SAVE_AFTER := 0.6
const REFUSALS := {
	"offline": "You are offline. Connect to change your avatar.",
	"price changed": "The price has just changed. Look again.",
	"not enough coins": "You do not have enough coins.",
	"locked piece": "One of those pieces is not yours any more.",
}

## Design points to px; notch (x) and home indicator (y) in px. Set both
## before the panel enters the tree.
var s := 1.85
var insets := Vector2.ZERO
## True where the shop sells coins: shows the ways there.
var sells_coins := false

var stage: AvatarStage
var tiles: Array[AvatarTile] = []
var _look: Dictionary = {}
var _saved: Dictionary = {}
var _items: Array = []
var _level := 1
var _slot := "kind"
## The piece being tried on without having it ({}: none).
var _trying: Dictionary = {}
var _tabs: Dictionary = {}
var _tab_scroll: ScrollContainer
var _swatches: HBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _note: Label
var _action: Button
var _close_button: Button
var _coins: Button
var _shuffle: Button
var _retry: Button
var _save_timer: Timer
## A request is on its way; one at a time, as each rewrites the same row.
var _busy := false
var _serial := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var room := LobbyBackdrop.new()
	room.center = Vector2(0.5, 0.24)
	add_child(room)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_top = maxf(_px(14), insets.x + _px(6))
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	column.add_child(_build_top())
	stage = AvatarStage.new()
	stage.s = s
	stage.custom_minimum_size.y = _px(210)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 0.5
	column.add_child(stage)
	column.add_child(_build_sheet())

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_AFTER
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	Net.coins_changed.connect(func(_c: int) -> void: _show_coins())
	SheetMotion.attach(self, self, _leave).dim_above()
	var grabber := Control.new()
	grabber.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	grabber.offset_top = insets.x
	grabber.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.add_grabber(grabber)
	add_child(grabber)
	_show_coins()


func _px(dp: float) -> int:
	return int(round(dp * s))


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

func _build_top() -> Control:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", _px(16))
	pad.add_theme_constant_override("margin_right", _px(16))
	pad.add_theme_constant_override("margin_top", _px(8))
	var row := HBoxContainer.new()
	pad.add_child(row)
	_shuffle = UiTheme.button("Surprise me", _px(UiTheme.TYPE_BODY), _px(44))
	_shuffle.tooltip_text = "Dress in random pieces you have"
	_shuffle.pressed.connect(_on_shuffle)
	row.add_child(_shuffle)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	_coins = Button.new()
	_coins.custom_minimum_size = Vector2(_px(84), _px(44))
	_coins.flat = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		_coins.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_coins.draw.connect(_draw_coins)
	_coins.pressed.connect(func() -> void: coins_wanted.emit())
	row.add_child(_coins)
	return pad


func _build_sheet() -> Control:
	var sheet := PanelContainer.new()
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var paper := UiTheme.ink_box(UiTheme.CREAM, 22 * s, maxf(2.0, 1.5 * s))
	paper.corner_radius_bottom_left = 0
	paper.corner_radius_bottom_right = 0
	paper.border_width_bottom = 0
	paper.border_width_left = 0
	paper.border_width_right = 0
	paper.content_margin_top = _px(12)
	paper.content_margin_bottom = _px(12) + insets.y
	sheet.add_theme_stylebox_override("panel", paper)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", _px(8))
	sheet.add_child(stack)

	_tab_scroll = ScrollContainer.new()
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_tab_scroll.custom_minimum_size.y = _px(44)
	stack.add_child(_tab_scroll)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", _px(16))
	pad.add_theme_constant_override("margin_right", _px(16))
	_tab_scroll.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(6))
	pad.add_child(row)
	for t: Array in TABS:
		var b := _tab(t[1])
		b.pressed.connect(show_slot.bind(t[0]))
		row.add_child(b)
		_tabs[t[0]] = b
	TouchScroll.watch(_tab_scroll)

	_swatches = HBoxContainer.new()
	_swatches.add_theme_constant_override("separation", 0)
	stack.add_child(_inset(_swatches))

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = _px(150)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	stack.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", _px(8))
	_grid.add_theme_constant_override("v_separation", _px(8))
	var holder := _inset(_grid)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Room for the focus ring of the first row.
	holder.add_theme_constant_override("margin_top", _px(3))
	_scroll.add_child(holder)
	_scroll.resized.connect(_size_tiles)
	TouchScroll.watch(_scroll)

	_note = UiTheme.body("", _px(UiTheme.TYPE_BODY))
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_inset(_note))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", _px(8))
	stack.add_child(_inset(foot))
	_close_button = UiTheme.button("Done", _px(UiTheme.TYPE_BODY), _px(48), "ghost")
	_close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_button.pressed.connect(close)
	foot.add_child(_close_button)
	_retry = UiTheme.button("Try again", _px(UiTheme.TYPE_BODY), _px(48))
	_retry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry.visible = false
	_retry.pressed.connect(_load)
	foot.add_child(_retry)
	_action = UiTheme.button("", _px(UiTheme.TYPE_HEADING), _px(48), "primary")
	_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action.size_flags_stretch_ratio = 2.0
	_action.visible = false
	_action.pressed.connect(_on_action)
	foot.add_child(_action)
	return sheet


func _inset(c: Control) -> MarginContainer:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", _px(16))
	pad.add_theme_constant_override("margin_right", _px(16))
	pad.add_child(c)
	return pad


## A tab: a quiet lavender chip, filled violet when it is the open one.
func _tab(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(_px(48), _px(44))
	b.add_theme_font_override("font", UiTheme.ui_font())
	b.add_theme_font_size_override("font_size", _px(UiTheme.TYPE_BODY))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var on: bool = "pressed" in state
		var box := UiTheme.ink_box(UiTheme.VIOLET if on else UiTheme.PLATE, 14 * s, maxf(2.0, 1.2 * s))
		box.border_color = UiTheme.OUTLINE if on else UiTheme.PLATE_EDGE
		box.content_margin_left = _px(14)
		box.content_margin_right = _px(14)
		b.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(state, UiTheme.OUTLINE)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	return b


# ---------------------------------------------------------------------------
# Coming and going
# ---------------------------------------------------------------------------

func open() -> void:
	_look = Net.my_look()
	_saved = _look
	stage.look = _look
	stage.tier = Net.swag
	_level = 1
	SheetMotion.open(self)
	show_slot("kind")
	_load()


func close() -> void:
	if not visible:
		return
	_leave()
	SheetMotion.close(self)


## The page is on its way out: save, and drop what was only tried on.
func _leave() -> void:
	_serial += 1
	_drop_trial()
	_save_timer.stop()
	_save()


func _load() -> void:
	_serial += 1
	var mine := _serial
	_retry.visible = false
	if _items.is_empty():
		_say("Opening your wardrobe…")
	var data := await AvatarApi.state()
	if mine != _serial:
		return
	if data.is_empty():
		_say(_refusal("The wardrobe did not open. Try again in a moment."))
		_retry.visible = true
		return
	# What was changed while waiting stays on.
	if _look == _saved:
		_look = Net.my_look()
		_saved = _look
	apply(data)


## The server's answer: {level, items}. The coins are in Net.
func apply(data: Dictionary) -> void:
	_level = int(data.get("level", 1))
	_retry.visible = false
	_items = data.get("items", []).filter(func(it: Dictionary) -> bool:
		# A piece from a newer server, which this build cannot draw.
		return AvatarLook.PIECES.get(it.get("slot"), []).has(it.get("id")))
	stage.look = _worn()
	_fill()


# ---------------------------------------------------------------------------
# The sheet
# ---------------------------------------------------------------------------

func show_slot(slot: String) -> void:
	_drop_trial()
	_slot = slot
	stage.portrait_first = slot == "frame"
	stage.look = _look
	_fill()
	_scroll.scroll_vertical = 0
	_show_tab.call_deferred(_tabs[slot])


## Brings a tab into view with a piece of its neighbour, so the row reads as
## one that goes on.
func _show_tab(b: Button) -> void:
	var peek := _px(40)
	var from := int(b.position.x) + _px(16) - peek
	var to := from + int(b.size.x) + peek * 2 - int(_tab_scroll.size.x)
	_tab_scroll.scroll_horizontal = clampi(_tab_scroll.scroll_horizontal, to, maxi(from, to))


func _fill() -> void:
	_tabs["hair"].visible = _look.get("kind") == "person"
	for slot in _tabs:
		_tabs[slot].set_pressed_no_signal(slot == _slot)
	for t in tiles:
		_grid.remove_child(t)
		t.queue_free()
	tiles.clear()
	for it: Dictionary in _items:
		if it["slot"] != _slot:
			continue
		var tile := AvatarTile.make(it, s)
		tile.pressed.connect(_on_tile.bind(it))
		_grid.add_child(tile)
		tiles.append(tile)
	_size_tiles()
	_refresh()


func _size_tiles() -> void:
	var w := (_scroll.size.x - _px(32) - _px(8) * (COLUMNS - 1)) / COLUMNS
	for t in tiles:
		t.custom_minimum_size = Vector2(floorf(w), floorf(w + _px(16)))


## The look as shown: what is worn, with what is being tried on.
func _worn() -> Dictionary:
	if _trying.is_empty():
		return _look
	return _look.merged({_trying["slot"]: _trying["id"]}, true)


## Everything that follows from the look: marks, colours, the foot.
func _refresh() -> void:
	var shown := _worn()
	for t in tiles:
		t.worn = _look.get(_slot) == t.piece["id"] and _trying.is_empty()
		t.tried = _trying.get("id", "") == t.piece["id"]
		var on := shown.merged({_slot: t.piece["id"]}, true)
		# Hair is judged without the hat over it.
		if _slot == "hair":
			on["hat"] = "hat_none"
		t.look = on
	_fill_swatches(shown)
	_show_foot()


func _fill_swatches(shown: Dictionary) -> void:
	var key: String = COLOR_OF.get(_slot, "")
	if (key == "skin" and shown.get("kind") != "person") or UNDYED.has(shown.get(_slot)):
		key = ""
	for c in _swatches.get_children():
		_swatches.remove_child(c)
		c.queue_free()
	_swatches.get_parent().visible = key != ""
	if key == "":
		return
	var colors: Array = {"skin": AvatarArt.SKIN, "hairColor": AvatarArt.HAIR}.get(key, AvatarArt.CLOTH)
	for i in colors.size():
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, _px(44))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Colour %d of %d" % [i + 1, colors.size()]
		b.accessibility_name = b.tooltip_text
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.draw.connect(_draw_swatch.bind(b, colors[i], int(_look.get(key, 0)) == i))
		b.pressed.connect(func() -> void: _change({key: i}))
		_swatches.add_child(b)


func _draw_swatch(b: Button, color: Color, on: bool) -> void:
	var c := b.size / 2.0
	var r := minf(b.size.x / 2.0 - 2.0 * s, 15.0 * s)
	if on:
		b.draw_circle(c, r, UiTheme.OUTLINE, true, -1.0, true)
		b.draw_circle(c, r - 1.5 * s, UiTheme.GOLD, true, -1.0, true)
	elif b.has_focus():
		b.draw_circle(c, r, UiTheme.VIOLET, true, -1.0, true)
	b.draw_circle(c, r - 3.5 * s, UiTheme.OUTLINE, true, -1.0, true)
	b.draw_circle(c, r - 4.9 * s, color, true, -1.0, true)


## The line and the button at the foot.
func _show_foot() -> void:
	_action.visible = not _trying.is_empty()
	_close_button.text = "Done" if _trying.is_empty() else "Close"
	if _trying.is_empty():
		_say("")
		return
	var title := String(_trying["name"])
	var need := int(_trying.get("level", 0))
	var price := int(_trying.get("price", 0))
	_action.disabled = false
	if need > 0:
		_action.disabled = true
		_action.text = "Level %d" % need
		_say("%s comes free at level %d. You are level %d." % [title, need, _level])
	elif Net.coins >= price:
		_action.text = "Buy for %d coins" % price
		_say(title)
	elif sells_coins:
		_action.text = "Get coins"
		_say("%s costs %d coins. You need %d more." % [title, price, price - Net.coins])
	else:
		_action.disabled = true
		_action.text = "%d coins" % price
		_say("You need %d more coins. Every game pays some." % (price - Net.coins))


func _say(text: String) -> void:
	_note.text = text
	_note.get_parent().visible = not text.is_empty()


func _refusal(otherwise: String) -> String:
	return REFUSALS.get(AvatarApi.last_error, otherwise)


# ---------------------------------------------------------------------------
# Taps
# ---------------------------------------------------------------------------

func _on_tile(it: Dictionary) -> void:
	if bool(it.get("owned", false)):
		_trying = {}
		_change({it["slot"]: it["id"]})
		return
	_trying = it
	stage.change(_worn())
	_refresh()
	# The line at the foot takes room: the piece it is about stays in sight.
	await get_tree().process_frame
	for t in tiles:
		if t.tried:
			_scroll.ensure_control_visible(t)


## Puts `part` on and saves it soon.
func _change(part: Dictionary) -> void:
	_look = _look.merged(part, true)
	stage.change(_worn())
	_tabs["hair"].visible = _look.get("kind") == "person"
	_refresh()
	_save_timer.start()


func _drop_trial() -> void:
	if _trying.is_empty():
		return
	_trying = {}
	stage.look = _look
	_refresh()


func _on_shuffle() -> void:
	var part := {}
	for slot in AvatarLook.SLOTS:
		var have := _items.filter(func(it: Dictionary) -> bool: return it["slot"] == slot and bool(it.get("owned", false)))
		if not have.is_empty() and slot != "frame":
			part[slot] = have.pick_random()["id"]
	for key in AvatarLook.COLORS:
		part[key] = randi() % int(AvatarLook.COLORS[key])
	if _items.is_empty():
		return
	_trying = {}
	_change(part)
	if _slot == "hair" and _look["kind"] != "person":
		show_slot("kind")


func _on_action() -> void:
	if _trying.is_empty() or _busy:
		return
	if Net.coins < int(_trying["price"]):
		coins_wanted.emit()
		return
	var it := _trying
	_action.disabled = true
	_action.text = "Buying…"
	_busy = true
	var data := await AvatarApi.buy(it["id"], int(it["price"]))
	_busy = false
	if data.is_empty():
		# The price or the coins may not be what they were.
		var why := _refusal("That did not go through. Nothing was paid.")
		await _load()
		_say(why)
		_save()
		return
	_look = _look.merged({it["slot"]: it["id"]}, true)
	_trying = {}
	apply(data)
	stage.change(_look)
	stage.cheer()
	_save()


## Sends the look when it is not what the server has.
func _save() -> void:
	if _busy or _look == _saved:
		return
	_busy = true
	while _look != _saved:
		var sending := _look
		var data := await AvatarApi.wear(sending)
		if data.is_empty():
			_say(_refusal("Your avatar was not saved. Try again in a moment."))
			if AvatarApi.last_error == "locked piece":
				_look = Net.my_look()
				_saved = _look
				stage.look = _worn()
				_refresh()
			break
		_saved = sending
	_busy = false


# ---------------------------------------------------------------------------
# The coin counter
# ---------------------------------------------------------------------------

func _show_coins() -> void:
	_coins.disabled = not sells_coins
	_coins.tooltip_text = "%d coins" % Net.coins
	_coins.accessibility_name = _coins.tooltip_text
	var font := UiTheme.display_font()
	var w := font.get_string_size(ProfilePanel.thousands(Net.coins), HORIZONTAL_ALIGNMENT_LEFT, -1, _px(UiTheme.TYPE_HEADING)).x
	_coins.custom_minimum_size.x = w + _px(48 if not sells_coins else 76)
	_coins.queue_redraw()
	if not _trying.is_empty():
		_show_foot()


func _draw_coins() -> void:
	var box := Rect2(0, 4.0 * s, _coins.size.x, _coins.size.y - 8.0 * s)
	_coins.draw_style_box(UiTheme.ink_box(UiTheme.CREAM, box.size.y / 2.0, maxf(2.0, 1.5 * s)), box)
	var r := 11.0 * s
	var c := Vector2(box.position.x + r + 6.0 * s, box.get_center().y)
	CapitalChip.coin(_coins, c, r, true)
	var px := _px(UiTheme.TYPE_HEADING)
	_coins.draw_string(UiTheme.display_font(), Vector2(c.x + r + 6.0 * s, c.y + px * 0.36), ProfilePanel.thousands(Net.coins), HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)
	if sells_coins:
		var p := Vector2(box.end.x - r - 5.0 * s, c.y)
		_coins.draw_circle(p, r, UiTheme.OUTLINE, true, -1.0, true)
		_coins.draw_circle(p, r - 1.3 * s, UiTheme.MINT, true, -1.0, true)
		for arm: Vector2 in [Vector2(5, 0), Vector2(0, 5)]:
			_coins.draw_line(p - arm * s, p + arm * s, UiTheme.OUTLINE, 2.6 * s)
