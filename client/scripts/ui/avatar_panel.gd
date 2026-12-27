class_name AvatarPanel
extends Control
## The wardrobe: a full-screen page in the lobby's purple room. The avatar
## stands on a podium; on the paper sheet under it, one tab per slot with its
## colours and pieces, each drawn on the player's own avatar. A tap on a piece
## they have puts it on and saves by itself. A tap on any other tries it on,
## with its price or its level at the foot; leaving the tab or the page takes
## it off again.
##
## The look on the page is the truth until the server has it: a change that could
## not be saved stays on, also over closing and opening the page, and is sent
## again once the server answers.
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
## Waits before a save that failed is sent again: the first, the second, every
## later one.
const RETRY_AFTER := [2.0, 5.0, 15.0]
const OPENING := "Opening your wardrobe…"
const REFUSALS := {
	"offline": "You are offline. Connect to change your avatar.",
	"price changed": "The price has just changed. Look again.",
	"not enough coins": "You do not have enough coins.",
	"locked piece": "One of those pieces is not yours any more.",
	"RPC function not found": "The game server is older than this app. Your avatar can be changed once it is updated.",
}
## What the colours are called, for tooltips and screen readers.
const COLOR_NAMES := {
	"skin": ["Porcelain", "Light", "Warm beige", "Tan", "Bronze", "Brown", "Dark brown", "Deep brown"],
	"hairColor": ["Black", "Dark brown", "Light brown", "Blond", "Ginger", "Silver", "Blue", "Pink"],
	"cloth": ["Blue", "Red", "Green", "Amber", "Purple", "Pink", "Teal", "Cream", "Grey", "Charcoal"],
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
## Colours picked for it, which are not on the player's own clothes yet.
var _tint: Dictionary = {}
## The look before "Surprise me" ({}: nothing to undo).
var _before: Dictionary = {}
## Whose look and pieces these are.
var _owner := ""
var _tabs: Dictionary = {}
var _tab_scroll: ScrollContainer
var _swatches: HBoxContainer
## The colour the swatches set, and which one is on.
var _swatch_key := ""
var _swatch_on := 0
var _grid: GridContainer
var _scroll: ScrollContainer
var _more: Control
var _note: Label
var _action: Button
var _close_button: Button
var _coins: Button
var _shuffle: Button
var _undo: Button
var _retry: Button
var _save_timer: Timer
## _work is talking to the server.
var _busy := false
## The pieces and the look have to be asked for.
var _stale := false
## The purchase waiting or on its way: {it, tint, was}, {} for none.
var _order: Dictionary = {}
## Failed saves in a row, and whether the next one waits for a connection.
var _fails := 0
var _held := false
## A purchase whose end is not known; the next look at what is owned tells.
var _unsure: Dictionary = {}
## What went wrong last, at the foot until the next tap ("": nothing), and the
## piece it is about ("": all of them).
var _notice := ""
var _notice_for := ""
## Why the look is not saved yet. Gives way to anything else at the foot.
var _save_note := ""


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
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	Net.coins_changed.connect(func(_c: int) -> void: _show_coins())
	Net.connected.connect(_on_online)
	Net.reconnected.connect(_on_online)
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
	row.add_theme_constant_override("separation", _px(8))
	_shuffle = UiTheme.button("Surprise me", _px(UiTheme.TYPE_BODY), _px(48))
	_shuffle.tooltip_text = "Dress in random pieces you have"
	_shuffle.pressed.connect(_on_shuffle)
	row.add_child(_shuffle)
	_undo = UiTheme.button("Undo", _px(UiTheme.TYPE_BODY), _px(48), "ghost")
	_undo.tooltip_text = "Back to what you wore before"
	_undo.visible = false
	_undo.pressed.connect(_on_undo)
	row.add_child(_undo)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	_coins = Button.new()
	_coins.custom_minimum_size = Vector2(_px(84), _px(48))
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
	_tab_scroll.custom_minimum_size.y = _px(48)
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
	var pane := MarginContainer.new()
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pane.add_child(_scroll)
	stack.add_child(pane)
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
	_more = Control.new()
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.draw.connect(_draw_more)
	pane.add_child(_more)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _more.queue_redraw())
	_scroll.get_v_scroll_bar().changed.connect(_more.queue_redraw)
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
	b.custom_minimum_size = Vector2(_px(48), _px(48))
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
	_own()
	# A change the server does not have yet stays on.
	if not _busy and _look == _saved:
		_look = Net.my_look()
		_saved = _look
	_forget_undo()
	stage.look = _look
	stage.tier = Net.swag
	_show_coins()
	SheetMotion.open(self)
	show_slot("kind")
	_load()


## Starts over when somebody else is signed in than last time.
func _own() -> void:
	if _owner == Net.user_id and not _look.is_empty():
		return
	_owner = Net.user_id
	_items = []
	_level = 1
	_look = Net.my_look()
	_saved = _look
	_trying = {}
	_tint = {}
	_order = {}
	_unsure = {}
	_notice = ""
	_save_note = ""
	_fails = 0
	_forget_undo()
	stage.look = _look


func close() -> void:
	if not visible:
		return
	_leave()
	SheetMotion.close(self)


## The page is on its way out: save, and drop what was only tried on.
func _leave() -> void:
	_drop_trial()
	_save()


## The server can be reached again: send what it has not got.
func _on_online() -> void:
	if visible:
		_own()
		_fill()
		_load()
	elif _owner == Net.user_id:
		_save()


# ---------------------------------------------------------------------------
# Talking to the server
# ---------------------------------------------------------------------------

## Asks for the pieces, the prices and the level, after what is still unsent.
func _load() -> void:
	_own()
	_stale = true
	_retry.visible = false
	_tell(OPENING if _items.is_empty() else "")
	_save()


## Sends the look when it is not what the server has.
func _save() -> void:
	_save_timer.stop()
	_held = false
	_work()


## Everything the page wants from the server, one request at a time: every
## answer carries the look and the coins, so two crossing each other would show
## old ones. Unsent clothes go first, then a purchase, then a fresh look.
func _work() -> void:
	if _busy:
		return
	_busy = true
	# Never one account's clothes on another.
	while _owner == Net.user_id:
		if _look != _saved and not _held and _save_timer.is_stopped():
			await _send_look()
		elif not _order.is_empty():
			await _send_order()
		elif _stale:
			await _ask_state()
		else:
			break
	_busy = false


func _send_look() -> void:
	var who := _owner
	var sending := _look
	var data := await AvatarApi.wear(sending)
	if who != _owner:
		return
	if not data.has("error"):
		_mark_saved(sending)
		return
	match data["error"]:
		"locked piece":
			# Back to what the server lets them wear, but for what was changed
			# since this was sent.
			var newer := {}
			for key in _look:
				if _look[key] != sending.get(key):
					newer[key] = _look[key]
			_look = Net.my_look()
			_saved = _look
			_tell(REFUSALS["locked piece"])
			await _ask_state()
			if who == _owner:
				_look = _look.merged(newer, true)
				stage.look = _worn()
				_fill()
		"offline":
			_held = true
			_save_note = "You are offline. This is saved when you are back."
		_:
			# It may have arrived all the same: whatever is on goes again.
			_saved = {}
			_save_timer.start(RETRY_AFTER[mini(_fails, RETRY_AFTER.size() - 1)])
			_fails += 1
			_save_note = "Your avatar is not saved yet. Trying again…"
	_show_foot()


func _mark_saved(what: Dictionary) -> void:
	_saved = what
	_fails = 0
	_save_note = ""
	_show_foot()


func _send_order() -> void:
	var who := _owner
	var it: Dictionary = _order["it"]
	var data := await AvatarApi.buy(it["id"], int(it["price"]))
	if who != _owner:
		return
	if not data.has("error"):
		_put_on(_order)
		_order = {}
		apply(data)
		return
	if data["error"] == "offline":
		_order = {}
		_tell(REFUSALS["offline"], it["id"])
		return
	# WHY the state: an answer lost on the way back says nothing about the
	# coins. What is owned now does.
	_unsure = _order.merged({"why": REFUSALS.get(data["error"], "")})
	await _ask_state()
	if who == _owner:
		_order = {}
		_show_foot()


## `_unsure` against what the server says is owned.
func _settle(items: Array) -> void:
	var order := _unsure
	var id: String = order["it"]["id"]
	_unsure = {}
	_order = {}
	if items.any(func(x: Dictionary) -> bool: return x["id"] == id and bool(x.get("owned", false))):
		_put_on(order)
		_tell("")
	else:
		_tell(order["why"] if order["why"] != "" else "That did not go through. Nothing was paid.", id)


## The piece just bought, unless something else was put there meanwhile.
func _put_on(order: Dictionary) -> void:
	var it: Dictionary = order["it"]
	if _look[it["slot"]] == order["was"]:
		var tint: Dictionary = _tint if _trying.get("id", "") == it["id"] else order["tint"]
		_look = _look.merged(tint, true).merged({it["slot"]: it["id"]}, true)
	if _trying.get("id", "") == it["id"]:
		_trying = {}
		_tint = {}
	_save_timer.stop()
	_forget_undo()
	stage.change(_worn())
	stage.cheer()
	_leave_hair()


func _ask_state() -> void:
	var who := _owner
	_stale = false
	var data := await AvatarApi.state()
	if who != _owner:
		return
	if data.has("error"):
		_retry.visible = true
		if not _unsure.is_empty():
			var why: String = _unsure["why"]
			_tell(why if why != "" else "The answer did not come through. If the coins were taken, %s is yours." % _unsure["it"]["name"])
		elif _notice in ["", OPENING]:
			_tell(REFUSALS.get(data["error"], "The wardrobe did not open. Try again in a moment."))
		_show_foot()
		return
	# What was changed while waiting stays on.
	if _look == _saved:
		_look = Net.my_look()
	_saved = Net.my_look()
	if _look == _saved:
		_mark_saved(_saved)
	if _notice == OPENING:
		_notice = ""
	if not _unsure.is_empty():
		_settle(data.get("items", []))
	apply(data)


## The server's answer: {level, items}. The coins are in Net.
func apply(data: Dictionary) -> void:
	_stale = false
	_level = int(data.get("level", 1))
	_retry.visible = false
	_items = data.get("items", []).filter(func(it: Dictionary) -> bool:
		# A piece from a newer server, which this build cannot draw.
		return AvatarLook.PIECES.get(it.get("slot"), []).has(it.get("id")))
	# The piece on trial as it is now: its price may have changed, or it is
	# theirs already.
	if not _trying.is_empty():
		var now := _piece(_trying["id"])
		if now.is_empty() or bool(now.get("owned", false)):
			_drop_trial()
		else:
			_trying = now
	stage.look = _worn()
	_fill()


## The row of piece `id`, or {}.
func _piece(id: String) -> Dictionary:
	for it: Dictionary in _items:
		if it["id"] == id:
			return it
	return {}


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
	# The new tiles take the keyboard's place over from the old.
	var focused := ""
	for t in tiles:
		if t.has_focus():
			focused = t.piece["id"]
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
		if it["id"] == focused:
			tile.grab_focus()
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
	return _look.merged(_tint, true).merged({_trying["slot"]: _trying["id"]}, true)


## Everything that follows from the look: marks, colours, the foot.
func _refresh() -> void:
	var shown := _worn()
	for t in tiles:
		t.worn = _look.get(_slot) == t.piece["id"]
		t.tried = _trying.get("id", "") == t.piece["id"]
		var on := shown.merged({_slot: t.piece["id"]}, true)
		# Hair is judged without the hat over it.
		if _slot == "hair":
			on["hat"] = "hat_none"
		t.look = on
	_fill_swatches(shown)
	_shuffle.disabled = _items.is_empty()
	_show_foot()


func _fill_swatches(shown: Dictionary) -> void:
	var key: String = COLOR_OF.get(_slot, "")
	if (key == "skin" and shown.get("kind") != "person") or UNDYED.has(shown.get(_slot)) or _items.is_empty():
		key = ""
	_swatches.get_parent().visible = key != ""
	_swatch_on = int(shown.get(key, 0))
	var titles: Array = COLOR_NAMES.get(key, COLOR_NAMES["cloth"])
	# WHY kept while the key is: a rebuilt button would lose the focus.
	if key != _swatch_key:
		_swatch_key = key
		for c in _swatches.get_children():
			_swatches.remove_child(c)
			c.queue_free()
		if key != "":
			_build_swatches({"skin": AvatarArt.SKIN, "hairColor": AvatarArt.HAIR}.get(key, AvatarArt.CLOTH))
	for i in _swatches.get_child_count():
		var b: Button = _swatches.get_child(i)
		b.tooltip_text = titles[i]
		b.accessibility_name = titles[i] + (", selected" if i == _swatch_on else "")
		b.queue_redraw()


func _build_swatches(colors: Array) -> void:
	for i in colors.size():
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, _px(48))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.draw.connect(_draw_swatch.bind(b, colors[i], i))
		b.pressed.connect(func() -> void: _on_swatch(i))
		_swatches.add_child(b)


func _draw_swatch(b: Button, color: Color, i: int) -> void:
	var c := b.size / 2.0
	var r := minf(b.size.x / 2.0 - 2.0 * s, 15.0 * s)
	if b.has_focus():
		b.draw_arc(c, r + 1.0 * s, 0.0, TAU, 40, UiTheme.VIOLET, 2.0 * s, true)
	if i == _swatch_on:
		b.draw_circle(c, r, UiTheme.OUTLINE, true, -1.0, true)
		b.draw_circle(c, r - 1.5 * s, UiTheme.GOLD, true, -1.0, true)
	b.draw_circle(c, r - 3.5 * s, UiTheme.OUTLINE, true, -1.0, true)
	b.draw_circle(c, r - 4.9 * s, color, true, -1.0, true)


## While pieces go on below the edge: the paper fades over them, with an arrow.
func _draw_more() -> void:
	var bar := _scroll.get_v_scroll_bar()
	if bar.value + bar.page >= bar.max_value - 2.0 * s:
		return
	var w := _scroll.size.x
	var y := _scroll.size.y
	var up := y - 16.0 * s
	var clear := Color(UiTheme.CREAM, 0.0)
	_more.draw_polygon(PackedVector2Array([Vector2(0, up), Vector2(w, up), Vector2(w, y), Vector2(0, y)]), PackedColorArray([clear, clear, UiTheme.CREAM, UiTheme.CREAM]))
	# In the gap under the pieces.
	var c := Vector2(w / 2.0, y + 1.0 * s)
	_more.draw_circle(c, 8.0 * s, UiTheme.VIOLET, true, -1.0, true)
	_more.draw_polyline(PackedVector2Array([c + Vector2(-4, -1.8) * s, c + Vector2(0, 2.4) * s, c + Vector2(4, -1.8) * s]), Color.WHITE, 2.0 * s, true)


## The line and the button at the foot.
func _show_foot() -> void:
	_close_button.text = "Done" if _trying.is_empty() else "Close"
	_action.visible = false
	if _trying.is_empty():
		var about := String(_piece(_notice_for).get("name", ""))
		if _notice.is_empty():
			_say(_save_note)
		else:
			_say(_notice if about.is_empty() else "%s: %s" % [about, _notice])
		return
	var title := String(_trying["name"])
	var need := int(_trying.get("level", 0))
	var price := int(_trying.get("price", 0))
	var line := ""
	_action.disabled = not _order.is_empty()
	if need > 0:
		line = "%s comes free at level %d. You are level %d." % [title, need, _level]
	elif Net.coins >= price:
		# With the pieces out of reach there is nothing to buy: Try again is.
		_action.visible = not _retry.visible
		_action.text = "Buying…" if _order.get("it", {}).get("id", "") == _trying["id"] else "Buy for %s coins" % CoinPackTile.grouped(price)
		line = "%s: %s of your %s coins" % [title, CoinPackTile.grouped(price), CoinPackTile.grouped(Net.coins)]
	elif sells_coins:
		_action.visible = true
		_action.text = "Get coins"
		line = "%s costs %s coins. You need %s more." % [title, CoinPackTile.grouped(price), CoinPackTile.grouped(price - Net.coins)]
	else:
		line = "%s costs %s coins. You need %s more, and every game pays some." % [title, CoinPackTile.grouped(price), CoinPackTile.grouped(price - Net.coins)]
	_say(_notice if not _notice.is_empty() and _notice_for in ["", _trying["id"]] else line)


## Says what happened, at the foot until the next tap; `about` is the piece it
## belongs to, so it never stands under another.
func _tell(what: String, about := "") -> void:
	_notice = what
	_notice_for = about
	_show_foot()


func _say(text: String) -> void:
	_note.text = text
	_note.get_parent().visible = not text.is_empty()


# ---------------------------------------------------------------------------
# Taps
# ---------------------------------------------------------------------------

func _on_tile(it: Dictionary) -> void:
	_notice = ""
	if bool(it.get("owned", false)):
		_trying = {}
		_tint = {}
		_change({it["slot"]: it["id"]})
		return
	if _trying.get("id", "") != it["id"]:
		_tint = {}
	_trying = it
	stage.change(_worn())
	_refresh()
	# The line at the foot takes room: the piece it is about stays in sight.
	await get_tree().process_frame
	for t in tiles:
		if t.tried:
			_scroll.ensure_control_visible(t)


## A colour for the piece on trial waits with it; any other is worn at once.
func _on_swatch(i: int) -> void:
	_notice = ""
	if _trying.is_empty():
		_change({_swatch_key: i})
		return
	_tint = {_swatch_key: i}
	stage.change(_worn())
	_refresh()


## Puts `part` on and saves it soon.
func _change(part: Dictionary) -> void:
	_forget_undo()
	_look = _look.merged(part, true)
	stage.change(_worn())
	_tabs["hair"].visible = _look.get("kind") == "person"
	_refresh()
	_save_timer.start(SAVE_AFTER)


func _drop_trial() -> void:
	if _trying.is_empty():
		return
	_trying = {}
	_tint = {}
	stage.look = _look
	_refresh()


func _on_shuffle() -> void:
	var before := _look if _before.is_empty() else _before
	var part := {}
	for slot in AvatarLook.SLOTS:
		var have := _items.filter(func(it: Dictionary) -> bool: return it["slot"] == slot and bool(it.get("owned", false)))
		if not have.is_empty() and slot != "frame":
			part[slot] = have.pick_random()["id"]
	for key in AvatarLook.COLORS:
		part[key] = randi() % int(AvatarLook.COLORS[key])
	if _items.is_empty():
		return
	_dress(part)
	_before = before
	_undo.visible = true


func _on_undo() -> void:
	_dress(_before)


## A whole outfit at once.
func _dress(part: Dictionary) -> void:
	_trying = {}
	_tint = {}
	_notice = ""
	_change(part)
	_leave_hair()


## An animal has no hair tab to stay on.
func _leave_hair() -> void:
	if _slot == "hair" and _look["kind"] != "person":
		show_slot("kind")


func _forget_undo() -> void:
	_before = {}
	_undo.visible = false


func _on_action() -> void:
	if _trying.is_empty() or not _order.is_empty():
		return
	if Net.coins < int(_trying["price"]):
		coins_wanted.emit()
		return
	_notice = ""
	_order = {"it": _trying, "tint": _tint, "was": _look[_trying["slot"]]}
	_show_foot()
	_work()


# ---------------------------------------------------------------------------
# The coin counter
# ---------------------------------------------------------------------------

func _show_coins() -> void:
	_coins.disabled = not sells_coins
	_coins.focus_mode = Control.FOCUS_ALL if sells_coins else Control.FOCUS_NONE
	_coins.tooltip_text = "%s coins" % CoinPackTile.grouped(Net.coins)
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
	if _coins.has_focus():
		var ring := UiTheme.ink_box(Color.TRANSPARENT, box.size.y / 2.0 + 3.0 * s, 2.0 * s)
		ring.border_color = UiTheme.GOLD_PALE
		_coins.draw_style_box(ring, box.grow(3.0 * s))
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
