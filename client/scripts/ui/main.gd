extends Control
## Start screen, "after-hours trading floor" (2026-11), fitted to one phone
## screen: a royal purple room with turning gold rays; a HUD with your
## avatar and level, name, XP, streak, season standings and the daily gift;
## the little table with the six shares fanned over it (it shrinks to the
## room left) under the gold logo; the breathing PLAY button, bots, the
## tutorial and private rooms; and a dock along the bottom edge for
## friends, quests and card backs, the shop, clubs and More (rules, your
## account, the server address). A tap on the avatar or the name opens the
## profile (ProfilePanel); a new player is asked for a name first
## (NamePrompt). Typing happens in sheets or fields that the lobby lifts
## above the on-screen keyboard.

var _host_edit: LineEdit
var _name_label: Label
## The avatar, name and XP bar: one button that opens the profile.
var _identity: Control
var _profile_button: Button
var _profile_panel: ProfilePanel
var _avatar_panel: AvatarPanel
var _name_prompt: NamePrompt
## Speed of the lobby settling after the keyboard left, px per second.
var _lift_speed := 0.0
var _code_edit: LineEdit
var _join_button: Button
var _join_hint: Label
var _joining := false
var _join_error := ""
# Matches ROOM_CODE_RE in server/src/match/input.ts.
const ROOM_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
var _status: Label
var _offline_note: Label
var _bots_button: Button
var _bots_hint: Label
var _lobby_label: Label
var _buttons: Array[Button] = []
var _ready_button: Button
## In a lobby: stop waiting and fill the empty seats with bots.
var _start_now_button: Button
var _copy_button: Button
var _room_code := ""
var _room_label: Label
var _join_row: HBoxContainer
var _room_row: HBoxContainer
var _profile_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
## The player's avatar in the HUD, in its frame.
var _avatar: AvatarView
var _daily_button: IconTile
var _board_button: IconTile
var _streak_label: Label
var _quests_tab: IconTile
var _board_label: Label
var _board_rows: VBoxContainer
var _board_scroll: ScrollContainer
var _board_mine: VBoxContainer
var _season_sheet: Control
var _board_body: Control
var _friends_panel: FriendsPanel
var _quests_button: Button
var _quests_panel: QuestsPanel
var _shop_button: Button
var _shop_panel: ShopPanel
var _clubs_panel: ClubsPanel
## Play now and the other ways in; swapped for `_room_box` while waiting.
var _play_box: VBoxContainer
## A room or quick-play lobby: its code, who is in, ready, start now, leave.
var _room_box: VBoxContainer
var _join_sheet: Control
## Vs bots: pick 2, 3 or 4 bots; a tap on a size starts that game.
var _bots_sheet: Control
var _bot_buttons: Array[Button] = []
var _friends_sheet: Control
var _more_sheet: Control
var _feedback_sheet: Control
var _feedback_panel: FeedbackPanel
## Notch / Dynamic Island (x) and home indicator (y), canvas units.
var _insets := Vector2.ZERO
## Games on the profile; -1 until the profile has loaded.
var _games_played := -1
## True while the HUD shows the saved profile, before this session's answer.
var _showing_saved := false
var _level := 1
## The name in the settings file when the lobby loaded and nobody was
## signed in yet: what the player typed into an earlier build's name field.
var _saved_name := ""
## The account the server has said is named, so the lobby does not wait
## for that answer again after every game.
static var _named_user := ""
var _press_tween: Tween
## The little table on top; its `color` is the picked felt.
var _felt: StartFan
var _room: LobbyBackdrop
var _account_label: Label
var _link_row: HBoxContainer
var _link_apple_button: Button
var _link_google_button: Button
var _connected := false
var _online_actions_ready := false
var _in_lobby := false
## Set when a link attempt signed in to the provider's existing account.
var _account_switched := false
## Design points to px.
var _s := 1.85
## A keyboard height in canvas units for tests and screenshots, which have
## no on-screen keyboard; below 0 the phone's own is used.
var keyboard_override := -1.0
## Metadata on the panels _sheet() makes, so the keyboard lift can find them.
const LOBBY_SHEET := &"lobby_sheet"
## The lobby's line while the connection is down and Net keeps trying.
const OFFLINE_TEXT := "Could not reach the server. Trying again…"
const OFFLINE_NOTE := "Offline: bot games are practice, no XP or quests."
const BOTS_HINT := "Tap a table size to start. More bots, fewer turns for you."
const BOTS_HINT_OFFLINE := "Practice game: no XP or quests. More bots, fewer turns for you."


func _ready() -> void:
	if not Net.is_connected_to_server():
		_saved_name = Net.display_name
	_build()
	# The last profile seen, at once; the server's answer replaces it.
	var saved := Net.cached_profile()
	_showing_saved = not saved.is_empty()
	_apply_profile(saved, true)
	# Back from a game while the server is still out of reach.
	_sync_offline()
	Net.connected.connect(_on_connected)
	Net.connection_failed.connect(_on_failed)
	Net.lobby_updated.connect(_on_lobby)
	Net.view_updated.connect(_on_first_view, CONNECT_ONE_SHOT)
	Net.server_error.connect(_on_server_error)
	Net.account_switched.connect(_on_account_switched)
	Net.remote_config_updated.connect(_apply_remote_config)
	Net.offline_changed.connect(_on_offline_changed)
	# Back online: the note goes and Bots waits for the account, as before.
	Net.connected.connect(_sync_offline)
	# WHY: a Connect press while offline says "Connecting to…"; the next
	# attempt that fails puts the offline line back.
	Net.reconnecting.connect(func(_a: int) -> void:
		if Net.offline:
			_on_offline_changed(true))
	if Net.is_reconnecting():
		# WHY: back from a table that was still reconnecting; a second
		# connection would race it. Its connected signal reaches this lobby
		# when it is through.
		_status.text = OFFLINE_TEXT if Net.offline else "Reconnecting…"
	elif not Net.is_connected_to_server():
		_on_connect_pressed.call_deferred()
	else:
		# Back from a game on a live socket: no connected signal will come,
		# so load the profile and quests (advanced by that game) now.
		_on_connected.call_deferred()
	_refresh_account_row.call_deferred()


func _px(dp: float) -> int:
	return int(round(dp * _s))


const Hand := preload("res://scripts/ui/dealer_hand.gd")


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	_s = UiTheme.layout_scale(get_viewport_rect().size)
	_room = LobbyBackdrop.new()
	add_child(_room)

	_insets = UiTheme.safe_insets(self)
	var dock_h := _px(74) + int(_insets.y)

	# WHY: the layout is sized to fit a phone screen; the scroll only
	# matters on very short screens (and the keyboard lift handles typing).
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_bottom = -dock_h
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margins.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margins.add_theme_constant_override("margin_left", _px(16))
	margins.add_theme_constant_override("margin_right", _px(16))
	margins.add_theme_constant_override("margin_top", maxi(_px(14), int(_insets.x) + _px(4)))
	margins.add_theme_constant_override("margin_bottom", _px(10))
	scroll.add_child(margins)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(8))
	margins.add_child(box)

	box.add_child(_hud())

	_felt = StartFan.new()
	_felt.s = _s
	_felt.fit = true
	_felt.color = Cosmetics.table_bg_color()
	_felt.edge_color = Cosmetics.table_edge_color()
	box.add_child(_felt)
	box.add_child(_logo())

	_status = UiTheme.label("Not connected", _px(UiTheme.TYPE_LABEL), UiTheme.LILAC)
	_status.add_theme_font_override("font", UiTheme.body_font())
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.max_lines_visible = 2
	box.add_child(_status)
	# Said once while there is no server: what still works, and that it is
	# practice (D31). Hidden online.
	_offline_note = UiTheme.body(OFFLINE_NOTE, _px(UiTheme.TYPE_LABEL), UiTheme.LILAC)
	_offline_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offline_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offline_note.visible = false
	box.add_child(_offline_note)

	_play_box = VBoxContainer.new()
	_play_box.add_theme_constant_override("separation", _px(10))
	box.add_child(_play_box)
	var hand := _row(_play_box)
	var play := UiTheme.button("PLAY", _px(22), _px(48), "ghost")
	play.tooltip_text = "Play now: join an online game"
	play.pressed.connect(_on_quick_play)
	play.disabled = true
	_buttons.append(play)
	Hand.decorate(play, 0, _s)
	var lead := _breathing(play)
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.size_flags_stretch_ratio = 1.15
	hand.add_child(lead)
	var bots := _add_button(hand, "Bots", _open_bots_sheet)
	_bots_button = bots
	var rules := _add_button(hand, "Learn", _on_how_to_play, true)
	Hand.decorate(bots, 1, _s)
	Hand.decorate(rules, 2, _s)
	# A container resets direct children's transforms during layout.
	for pair in [[play, -3.0], [rules, 3.0]]:
		var card: Button = pair[0]
		var angle: float = pair[1]
		card.resized.connect(func() -> void: card.pivot_offset = card.size / 2)
		card.rotation_degrees = angle
		card.get_parent().sort_children.connect(func() -> void: card.rotation_degrees = angle)
	var rooms := _row(_play_box)
	_add_button(rooms, "Create room", _on_create_room)
	_add_button(rooms, "Join with code", _open_join_sheet)

	_build_room_box(box)
	_room_box.visibility_changed.connect(func() -> void:
		if _room_box.is_visible_in_tree():
			_room_box.modulate.a = 0.0
			_room_box.create_tween().tween_property(_room_box, "modulate:a", 1.0, 0.16))
	_build_dock(dock_h)
	_build_join_sheet()
	_build_bots_sheet()
	_build_friends_sheet()
	_build_more_sheet()
	_build_feedback_sheet()
	_build_season_sheet()

	# Full-height sheets over the dimmed lobby.
	_quests_panel = QuestsPanel.new()
	_quests_panel.cosmetic_changed.connect(_on_cosmetic_changed)
	# A quest collected by hand pays XP: the HUD's level and bar follow.
	_quests_panel.progress_changed.connect(func(p: Dictionary) -> void:
		_apply_progress(p, not _daily_button.disabled)
		_refresh_quest_badge())
	_full_sheet(_quests_panel, _quests_panel.closed.emit)

	_shop_panel = ShopPanel.new()
	_shop_panel.cosmetic_changed.connect(_on_cosmetic_changed)
	# Purchases change what the quests picker may offer; reload the profile.
	_shop_panel.closed.connect(func() -> void:
		if Net.is_connected_to_server():
			_refresh_profile())
	_full_sheet(_shop_panel, _shop_panel.closed.emit)

	_clubs_panel = ClubsPanel.new()
	_full_sheet(_clubs_panel, _clubs_panel.closed.emit)

	_profile_panel = ProfilePanel.new()
	_profile_panel.s = _s
	_profile_panel.insets = _insets
	_profile_panel.navigate.connect(_on_profile_navigate)
	_profile_panel.unnamed = not Net.named
	# WHY "" while unnamed: the random name is not theirs to edit.
	_profile_panel.rename_requested.connect(func() -> void: _name_prompt.open(Net.display_name if Net.named else "", false, _level))
	_profile_panel.link_requested.connect(func(provider_name: String) -> void:
		if provider_name == "apple":
			_on_link_apple()
		else:
			_on_link_google())
	add_child(_profile_panel)
	_avatar_panel = AvatarPanel.new()
	_avatar_panel.s = _s
	_avatar_panel.insets = _insets
	_avatar_panel.sells_coins = RemoteConfig.shop_enabled
	_avatar_panel.coins_wanted.connect(func() -> void:
		_avatar_panel.close()
		_on_open_shop())
	add_child(_avatar_panel)
	Net.look_changed.connect(_apply_swag)

	_name_prompt = NamePrompt.new()
	_name_prompt.s = _s
	_name_prompt.bottom_inset = _insets.y
	_name_prompt.saved.connect(_on_name_saved)
	add_child(_name_prompt)


## The gold wordmark and the red ribbon under it, tilted together.
func _logo() -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo := LogoTitle.new()
	logo.px = _px(40)
	logo.tilt = 0.0
	var tag := _tagline()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", _px(2))
	column.add_child(logo)
	column.add_child(tag)
	holder.add_child(column)
	holder.custom_minimum_size = Vector2(0, _px(40) * 1.95 + _px(26))
	holder.resized.connect(func() -> void:
		column.size = Vector2(holder.size.x, column.get_combined_minimum_size().y)
		column.position = Vector2(0, (holder.size.y - column.size.y) / 2.0)
		column.pivot_offset = column.size / 2.0)
	column.rotation = deg_to_rad(LogoTitle.TILT_DEG)
	return holder


## The red ribbon under the logo.
func _tagline() -> Control:
	var center := CenterContainer.new()
	var tag := UiTheme.label("CORNER THE MARKET", _px(11), Color.WHITE, true)
	var spaced := FontVariation.new()
	spaced.base_font = UiTheme.display_font()
	spaced.spacing_glyph = _px(1.5)
	tag.add_theme_font_override("font", spaced)
	tag.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	tag.add_theme_constant_override("outline_size", _px(3))
	var pill := UiTheme.card_box(UiTheme.BADGE, 12 * _s, 2 * _s)
	pill.border_color = UiTheme.OUTLINE
	pill.content_margin_left = 14 * _s
	pill.content_margin_right = 14 * _s
	pill.content_margin_top = 3 * _s
	pill.content_margin_bottom = 3 * _s
	tag.add_theme_stylebox_override("normal", pill)
	tag.tooltip_text = "Collect shares. Corner the market. Cash in on dividend day."
	center.add_child(tag)
	return center


## The top bar, as in mobile games: your avatar with its level diamond,
## your name over the XP bar, the streak, season standings and the daily
## gift (it wiggles while a bonus waits).
func _hud() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(8))

	# Avatar, name and XP bar are one button: the way into the profile.
	_identity = MarginContainer.new()
	_identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_identity)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", _px(8))
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_identity.add_child(who)

	var avatar := Control.new()
	avatar.custom_minimum_size = Vector2(_px(48), _px(48))
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(avatar)
	_avatar = AvatarView.new()
	_avatar.fill = AvatarView.BACKS[0]
	_avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar.add_child(_avatar)
	_apply_swag()
	# The level diamond on the avatar's lower left; the medal has the right.
	var diamond := Control.new()
	diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diamond.custom_minimum_size = Vector2(_px(22), _px(22))
	diamond.size = diamond.custom_minimum_size
	diamond.position = Vector2(-_px(4), _px(29))
	diamond.draw.connect(func() -> void:
		var c := diamond.size / 2.0
		var k := diamond.size.x * 0.55
		var pts := PackedVector2Array([c + Vector2(0, -k), c + Vector2(k, 0), c + Vector2(0, k), c + Vector2(-k, 0)])
		diamond.draw_colored_polygon(pts, UiTheme.OUTLINE)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.8)
		diamond.draw_colored_polygon(inner, UiTheme.VIOLET)
		var lvl := _profile_label.text.trim_prefix("Level ") if _profile_label != null else "1"
		var f := UiTheme.display_font()
		var sz := _px(10)
		var w := f.get_string_size(lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		diamond.draw_string(f, c + Vector2(-w / 2.0, sz * 0.36), lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color.WHITE))
	avatar.add_child(diamond)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", _px(1))
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(col)
	_name_label = UiTheme.label("", _px(15), Color.WHITE, true)
	_name_label.custom_minimum_size = Vector2(0, _px(24))
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	_name_label.add_theme_constant_override("outline_size", _px(3))
	# A long name ends in an ellipsis instead of pushing the HUD apart.
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.clip_text = true
	col.add_child(_name_label)

	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", _px(6))
	col.add_child(xp_row)
	_profile_label = UiTheme.label("Level 1", _px(UiTheme.TYPE_CAPTION), UiTheme.GOLD, true)
	_profile_label.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	_profile_label.add_theme_constant_override("outline_size", _px(3))
	_profile_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_profile_label.draw.connect(func() -> void: diamond.queue_redraw())
	xp_row.add_child(_profile_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, _px(16))
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_xp_bar.show_percentage = false
	xp_row.add_child(_xp_bar)
	_xp_label = UiTheme.label("0 / 50", _px(UiTheme.TYPE_CAPTION), Color.WHITE, true)
	_xp_label.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	_xp_label.add_theme_constant_override("outline_size", _px(2.5))
	_xp_label.text_direction = Control.TEXT_DIRECTION_LTR
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_xp_bar.add_child(_xp_label)
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_profile_button = Button.new()
	_profile_button.flat = true
	_profile_button.focus_mode = Control.FOCUS_NONE
	_profile_button.tooltip_text = "Your profile"
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		_profile_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_profile_button.pressed.connect(_open_profile)
	_identity.add_child(_profile_button)
	# The whole cluster gives under the finger, not just the invisible button.
	_identity.resized.connect(func() -> void: _identity.pivot_offset = Vector2(_px(24), _identity.size.y / 2.0))
	_profile_button.button_down.connect(_press_identity.bind(Vector2(0.96, 0.96), 0.08, Tween.TRANS_CUBIC))
	_profile_button.button_up.connect(_press_identity.bind(Vector2.ONE, 0.18, Tween.TRANS_BACK))
	_show_name()

	# Streak: a flame and the day count in a dark pill.
	var streak := PanelContainer.new()
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(UiTheme.NIGHT, 0.6)
	pill.border_color = UiTheme.OUTLINE
	pill.set_border_width_all(_px(1.5))
	pill.set_corner_radius_all(_px(14))
	pill.content_margin_left = _px(4)
	pill.content_margin_right = _px(8)
	pill.anti_aliasing = true
	streak.add_theme_stylebox_override("panel", pill)
	streak.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	streak.tooltip_text = "Daily streak: play or claim your bonus every day"
	row.add_child(streak)
	var streak_row := HBoxContainer.new()
	streak_row.add_theme_constant_override("separation", _px(2))
	streak.add_child(streak_row)
	var flame := Control.new()
	flame.custom_minimum_size = Vector2(_px(20), _px(26))
	flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flame.draw.connect(func() -> void: GameIcons.draw(flame, "flame", flame.size / 2.0, flame.size.x * 0.55))
	streak_row.add_child(flame)
	_streak_label = UiTheme.label("0", _px(13), Color.WHITE, true)
	_streak_label.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	_streak_label.add_theme_constant_override("outline_size", _px(3))
	_streak_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	streak_row.add_child(_streak_label)

	_board_button = _tile("trophy", "", UiTheme.VIOLET, _px(46))
	_board_button.tooltip_text = "Season standings"
	_board_button.disabled = true
	_board_button.pressed.connect(_on_show_board)
	row.add_child(_board_button)
	_daily_button = _tile("gift", "", UiTheme.MINT, _px(46))
	_daily_button.tooltip_text = "Daily bonus"
	_daily_button.disabled = true
	_daily_button.pressed.connect(_on_claim_daily)
	row.add_child(_daily_button)
	return row


func _tile(kind: String, caption: String, face: Color, side: int) -> IconTile:
	var t := IconTile.new()
	t.icon_kind = kind
	t.caption = caption
	t.face = face
	t.s = _s
	t.custom_minimum_size = Vector2(side, side + (_px(13) if not caption.is_empty() else 0))
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


## Wraps the Play button so it can breathe (scale the wrapper, so the
## button's own press stays free), with a light sweep across it.
func _breathing(b: Button) -> Control:
	var wrap := MarginContainer.new()
	wrap.add_child(b)
	if UiTheme.reduce_motion():
		return wrap
	wrap.resized.connect(func() -> void: wrap.pivot_offset = wrap.size / 2.0)
	var tw := wrap.create_tween().set_loops()
	tw.tween_property(wrap, "scale", Vector2(1.012, 1.012), 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(wrap, "scale", Vector2.ONE, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var sweep := Control.new()
	sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sweep.clip_contents = true
	sweep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sweep.offset_left = _px(3)
	sweep.offset_right = -_px(3)
	sweep.offset_top = _px(3)
	sweep.offset_bottom = -_px(10)
	b.add_child(sweep)
	sweep.set_meta("k", 2.0)
	sweep.draw.connect(func() -> void:
		var k: float = sweep.get_meta("k")
		if b.disabled or k > 1.0:
			return
		var h := sweep.size.y
		var w := h * 0.35
		var x := -h + (sweep.size.x + h * 2.0) * k
		sweep.draw_colored_polygon(PackedVector2Array([Vector2(x, h), Vector2(x + h * 0.5, 0), Vector2(x + h * 0.5 + w, 0), Vector2(x + w, h)]), Color(1, 1, 1, 0.18)))
	# One pass in 0.9 s, then a rest, forever.
	var shine := wrap.create_tween().set_loops()
	shine.tween_method(func(k: float) -> void:
		sweep.set_meta("k", k)
		sweep.queue_redraw(), 0.0, 3.5, 3.2)
	return wrap


## While waiting in a room or a quick-play lobby, this replaces the play
## buttons: the code to share, who is in, ready, start now and leave.
func _build_room_box(box: VBoxContainer) -> void:
	_room_box = VBoxContainer.new()
	_room_box.add_theme_constant_override("separation", _px(8))
	_room_box.visible = false
	box.add_child(_room_box)
	_room_row = _row(_room_box)
	_room_row.visible = false
	_room_label = UiTheme.label("", _px(UiTheme.TYPE_HEADING), UiTheme.SCORE, true)
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_label.custom_minimum_size = Vector2(0, _px(44))
	# The code to share sits on a plate, in violet, so it reads over the rays.
	_room_label.add_theme_stylebox_override("normal", UiTheme.well_box())
	_room_row.add_child(_room_label)
	_copy_button = UiTheme.button("Copy", _px(14), _px(44))
	_copy_button.custom_minimum_size.x = _px(88)
	_copy_button.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_room_code)
		_copy_button.text = "Copied!")
	_room_row.add_child(_copy_button)

	_lobby_label = UiTheme.body("", _px(UiTheme.TYPE_BODY))
	_lobby_label.add_theme_stylebox_override("normal", UiTheme.well_box())
	_lobby_label.visible = false
	_room_box.add_child(_lobby_label)
	var buttons := _row(_room_box)
	_ready_button = UiTheme.button("I'm ready", _px(16), _px(48), "primary")
	_ready_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_button.visible = false
	_ready_button.pressed.connect(_on_ready_pressed)
	buttons.add_child(_ready_button)
	_start_now_button = UiTheme.button("Start with bots", _px(16), _px(48))
	_start_now_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_now_button.visible = false
	_start_now_button.pressed.connect(_on_start_now_pressed)
	buttons.add_child(_start_now_button)
	var leave := UiTheme.button("Leave", _px(14), _px(48), "ghost")
	leave.pressed.connect(_on_leave_room)
	buttons.add_child(leave)


## The dock along the bottom edge: friends, quests and card backs, the
## shop, clubs, and More (rules, account, server). Quests carry a red badge
## while a quest waits to be claimed.
func _build_dock(height: int) -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -height
	var style := StyleBoxFlat.new()
	# The same cream as the bar under the table, so the rooms are one game.
	style.bg_color = UiTheme.CREAM
	style.border_color = UiTheme.OUTLINE
	style.border_width_top = maxi(2, _px(1.5))
	style.corner_radius_top_left = _px(18)
	style.corner_radius_top_right = _px(18)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = _px(8)
	style.content_margin_left = _px(8)
	style.content_margin_right = _px(8)
	style.content_margin_top = _px(8)
	style.content_margin_bottom = _px(6) + _insets.y
	style.anti_aliasing = true
	bar.add_theme_stylebox_override("panel", style)
	add_child(bar)
	var dock := HBoxContainer.new()
	dock.add_theme_constant_override("separation", _px(4))
	bar.add_child(dock)
	var friends_button := _dock_button(dock, "friends", "Friends")
	friends_button.pressed.connect(func() -> void: SheetMotion.open(_friends_sheet))
	_quests_tab = _dock_button(dock, "quests", "Quests")
	_quests_tab.tooltip_text = "Quests & card backs"
	_quests_tab.pressed.connect(_on_toggle_quests)
	_shop_button = _dock_button(dock, "shop", "Shop")
	_shop_button.visible = RemoteConfig.shop_enabled
	_shop_button.pressed.connect(_on_open_shop)
	var clubs_button := _dock_button(dock, "clubs", "Clubs")
	clubs_button.pressed.connect(_on_open_clubs)
	var more := _dock_button(dock, "more", "More")
	more.pressed.connect(func() -> void: SheetMotion.open(_more_sheet))
	_quests_button = _quests_tab
	DockSlide.attach(dock, _s)


func _dock_button(parent: Control, kind: String, caption: String) -> IconTile:
	var b := _tile(kind, caption, UiTheme.VIOLET, _px(44))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b


## Red badge on Quests: how many quests are done but not yet claimed.
func _refresh_quest_badge() -> void:
	var n := 0
	for r in _quests_panel.rows:
		if r.get("claimable", false) and not r.get("claimed", false):
			n += 1
	_quests_tab.badge = str(n) if n > 0 else ""


## A cream panel rising from the bottom over a dimmed lobby; a tap outside
## closes it. Returns {"root": the overlay, "body": a VBox for content}.
func _sheet(title: String) -> Dictionary:
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.NIGHT, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			SheetMotion.close(shade))
	add_child(shade)
	var deed := UiTheme.panel(Hand.VIOLET, title, true)
	var sheet: PanelContainer = deed["panel"]
	# WHY it swallows taps: only a tap on the dimmed lobby closes the sheet.
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sheet.offset_left = _px(16)
	sheet.offset_right = -_px(16)
	sheet.offset_bottom = -_px(16) - _insets.y
	shade.add_child(sheet)
	SheetMotion.attach(shade, sheet)
	sheet.set_meta(LOBBY_SHEET, true)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", _px(12))
	deed["body"].add_child(body)
	return {"root": shade, "body": body}


## A panel that fills the screen between the safe insets, over a shade.
func _full_sheet(panel: Control, dismissed: Callable) -> void:
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.NIGHT, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	add_child(shade)
	panel.visible = false
	panel.visibility_changed.connect(func() -> void: shade.visible = panel.visible)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = _px(12)
	panel.offset_right = -_px(12)
	panel.offset_top = _insets.x + _px(12)
	panel.offset_bottom = -_insets.y - _px(12)
	# The shade leaves with its panel, so it counts as the same sheet.
	shade.set_meta(SheetMotion.META, SheetMotion.attach(panel, panel, dismissed, shade))


func _close_button(sheet: Control) -> Button:
	var close := UiTheme.button("Close", _px(14), _px(44))
	close.theme_type_variation = "GhostButton"
	close.pressed.connect(func() -> void: SheetMotion.close(sheet))
	return close


## Join by code: a sheet, so the field sits low and the lobby lifts it
## above the keyboard.
func _build_join_sheet() -> void:
	var sheet := _sheet("Join a private room")
	_join_sheet = sheet["root"]
	var body: VBoxContainer = sheet["body"]
	_join_hint = UiTheme.body("", _px(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	body.add_child(_join_hint)
	_join_row = _row(body)
	_code_edit = LineEdit.new()
	SlotBox.attach(_code_edit)
	_code_edit.placeholder_text = "Room code"
	_code_edit.max_length = 16
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.custom_minimum_size = Vector2(0, _px(48))
	_code_edit.add_theme_font_override("font", UiTheme.display_font())
	_code_edit.add_theme_font_size_override("font_size", _px(18))
	_code_edit.add_theme_constant_override("minimum_character_width", 4)
	# WHY the address keyboard: codes are Latin letters and numbers, and the
	# default one opens in the phone's own language (Hebrew, say).
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	_code_edit.text_changed.connect(func(t: String) -> void:
		_join_error = ""
		var caret := _code_edit.caret_column
		var code := t.to_upper().replace(" ", "").replace("-", "")
		if code != t:
			_code_edit.text = code
			_code_edit.caret_column = t.left(caret).replace(" ", "").replace("-", "").length()
		_sync_join())
	_code_edit.text_submitted.connect(func(_t: String) -> void:
		if not _join_button.disabled:
			_on_join_room())
	_join_row.add_child(_code_edit)
	_join_button = UiTheme.button("Join", _px(14), _px(48), "primary")
	_join_button.custom_minimum_size.x = _px(88)
	_join_button.pressed.connect(_on_join_room)
	_join_row.add_child(_join_button)
	_sync_join()
	var close := _close_button(_join_sheet)
	body.add_child(close)
	_code_edit.set_meta(NamePrompt.KEEP_IN_VIEW, close)


func _sync_join() -> void:
	var code := _code_edit.text
	var message := "Enter the 6-character code your friend shared."
	var valid := code.length() == 6
	for ch in code:
		if not ROOM_CHARS.contains(ch):
			valid = false
			message = "Use letters except I and O, and numbers 2–9."
			break
	if code.length() > 6:
		message = "Room codes are only 6 characters long."
	_join_button.disabled = not valid or _joining or not _online_actions_ready
	_join_button.text = "Joining…" if _joining else "Join"
	_code_edit.editable = not _joining
	if not _join_error.is_empty():
		message = _join_error
	_join_hint.text = message if _online_actions_ready else "Reconnect to join a room."


func _open_join_sheet() -> void:
	_join_error = ""
	_sync_join()
	SheetMotion.open(_join_sheet)
	_code_edit.grab_focus()


## Vs bots: three table sizes side by side (D28). One tap picks the size
## and starts the game; the size played last time wears the gold.
func _build_bots_sheet() -> void:
	var sheet := _sheet("Play against bots")
	_bots_sheet = sheet["root"]
	var body: VBoxContainer = sheet["body"]
	_bots_hint = UiTheme.body(BOTS_HINT, _px(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	body.add_child(_bots_hint)
	var sizes := _row(body)
	_bot_buttons.clear()
	for n in range(Net.MIN_BOTS, Net.MAX_BOTS + 1):
		var option := VBoxContainer.new()
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.add_theme_constant_override("separation", _px(4))
		sizes.add_child(option)
		var b := UiTheme.button("%d bots" % n, _px(UiTheme.TYPE_HEADING), _px(56))
		b.pressed.connect(_on_play_bots.bind(n))
		b.set_meta("bots", n)
		option.add_child(b)
		# Touch has no tooltips, so the table size is spelled out underneath.
		var players := UiTheme.caption("%d players" % (n + 1), _px(UiTheme.TYPE_CAPTION), UiTheme.INK_SOFT)
		players.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		option.add_child(players)
		_bot_buttons.append(b)
		_buttons.append(b)
	body.add_child(_close_button(_bots_sheet))


func _open_bots_sheet() -> void:
	_bots_hint.text = BOTS_HINT_OFFLINE if _plays_offline() else BOTS_HINT
	for b in _bot_buttons:
		b.theme_type_variation = "PrimaryButton" if int(b.get_meta("bots")) == Net.bot_count else ""
	SheetMotion.open(_bots_sheet)


## Friends in a sheet that fills the screen between the safe insets.
func _build_friends_sheet() -> void:
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.NIGHT, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	add_child(shade)
	_friends_sheet = shade
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = _px(12)
	column.offset_right = -_px(12)
	column.offset_top = _insets.x + _px(12)
	column.offset_bottom = -_insets.y - _px(12)
	column.add_theme_constant_override("separation", _px(10))
	shade.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_friends_panel = FriendsPanel.new()
	_friends_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends_panel.join_requested.connect(func(code: String) -> void:
		SheetMotion.close(_friends_sheet)
		_on_invite_join(code))
	_friends_panel.gifts_collected.connect(_refresh_profile)
	# Watching left any lobby we were in; the table opens with the first view.
	_friends_panel.watch_started.connect(func() -> void:
		_in_lobby = false
		_room_code = ""
		_friends_panel.room_code = "")
	# A short list stands on the Close button, like the other sheets.
	var foot := VBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(_friends_panel)
	scroll.add_child(foot)
	TouchScroll.watch(scroll)
	var close := UiTheme.button("Close", _px(14), _px(48), "ghost")
	close.pressed.connect(func() -> void: SheetMotion.close(shade))
	column.add_child(close)
	# FriendsPanel shows and hides itself with the sheet.
	shade.visibility_changed.connect(func() -> void: _friends_panel.visible = shade.visible)
	_friends_panel.visible = false
	SheetMotion.attach(shade, column)


## A full-width navigation target with a trailing chevron.
func _menu_row(caption: String) -> Button:
	var row := UiTheme.button(caption, _px(14), _px(48))
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := GlossBox.make(Color("#5039AB").darkened(0.06 if "pressed" in state else 0.0), _px(9), _px(4), 2)
		face.content_margin_top = _px(4)
		face.content_margin_bottom = _px(8)
		face.content_margin_left = _px(12)
		face.content_margin_right = _px(32)
		row.add_theme_stylebox_override(state, face)
	row.draw.connect(func() -> void:
		var center := Vector2(row.size.x - _px(17), row.size.y / 2 - _px(2))
		var offset := Vector2(_px(2), _px(4))
		row.draw_polyline(PackedVector2Array([center - offset, center + Vector2(offset.x, 0),
			center + Vector2(-offset.x, offset.y)]), UiTheme.CREAM, _px(1.5), true))
	return row


## More: rules and help, feedback to the team, your account (guest or
## linked) and the server.
func _build_more_sheet() -> void:
	var sheet := _sheet("More")
	_more_sheet = sheet["root"]
	var body: VBoxContainer = sheet["body"]
	var rules := _menu_row("Rules and help")
	rules.pressed.connect(func() -> void:
		SheetMotion.close(_more_sheet)
		_on_help())
	body.add_child(rules)
	var feedback := _menu_row("Send feedback or report a bug")
	feedback.pressed.connect(func() -> void:
		SheetMotion.close(_more_sheet)
		_open_feedback_sheet())
	body.add_child(feedback)

	# Account row: guest or linked providers, with link buttons where a
	# token provider exists (iOS / Android with the plugin installed).
	var account_row := _row(body)
	var account := VBoxContainer.new()
	account.add_theme_constant_override("separation", _px(2))
	account.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	account_row.add_child(account)
	account.add_child(UiTheme.caption("Account", _px(UiTheme.TYPE_CAPTION), UiTheme.INK_SOFT))
	_account_label = UiTheme.body(Net.describe_account_links({}), _px(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	account.add_child(_account_label)
	# WHY a row of their own: next to the account line two link buttons left
	# it a few words per line and stretched to its height.
	_link_row = _row(body)
	_link_row.visible = false
	_link_apple_button = UiTheme.button("Link Apple", _px(13), _px(44))
	_link_apple_button.visible = false
	_link_apple_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_link_apple_button.pressed.connect(_on_link_apple)
	_link_row.add_child(_link_apple_button)
	_link_google_button = UiTheme.button("Link Google", _px(13), _px(44))
	_link_google_button.visible = false
	_link_google_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_link_google_button.pressed.connect(_on_link_google)
	_link_row.add_child(_link_google_button)

	var server := VBoxContainer.new()
	server.add_theme_constant_override("separation", _px(4))
	body.add_child(server)
	server.add_child(UiTheme.caption("Server", _px(UiTheme.TYPE_CAPTION), UiTheme.INK_SOFT))
	var server_row := _row(server)
	_host_edit = LineEdit.new()
	SlotBox.attach(_host_edit)
	_host_edit.placeholder_text = "127.0.0.1 or https://your.domain"
	_host_edit.text = Net.server_address()
	_host_edit.custom_minimum_size = Vector2(0, maxf(48, _px(44)))
	_host_edit.add_theme_font_size_override("font_size", _px(UiTheme.TYPE_LABEL))
	_host_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	_host_edit.text_submitted.connect(func(_t: String) -> void: _on_connect_pressed())
	server_row.add_child(_host_edit)
	var connect_button := UiTheme.button("Connect", _px(13), _px(44), "primary")
	connect_button.pressed.connect(_on_connect_pressed)
	server_row.add_child(connect_button)
	body.add_child(_close_button(_more_sheet))


## Feedback to the team (FeedbackPanel), from More.
func _build_feedback_sheet() -> void:
	var sheet := _sheet("Send feedback")
	_feedback_sheet = sheet["root"]
	_feedback_panel = FeedbackPanel.new()
	_feedback_panel.s = _s
	_feedback_panel.closed.connect(func() -> void: SheetMotion.close(_feedback_sheet))
	sheet["body"].add_child(_feedback_panel)


func _open_feedback_sheet() -> void:
	_feedback_panel.reset_view()
	SheetMotion.open(_feedback_sheet)


## Lifts the lobby so a focused text field stays above the on-screen
## keyboard (phones report its height; desktops report 0).
func _process(delta: float) -> void:
	var lift := 0.0
	var kb := _keyboard_height()
	# The name step sizes its card to the room the keyboard leaves.
	_name_prompt.keyboard_height = kb
	var focus := get_viewport().gui_get_focus_owner()
	if kb > 0 and (focus is LineEdit or focus is TextEdit) and is_ancestor_of(focus):
		var keyboard_top := get_viewport_rect().size.y - kb
		# A field may name a control under it that must stay in view with it
		# (the name step's error line and its Save button).
		var keep: Control = focus.get_meta(NamePrompt.KEEP_IN_VIEW, focus)
		# Measured where the sheet will stand, not where it is on its way up.
		var shift := SheetMotion.shift_of(focus)
		var field_bottom := keep.get_global_rect().end.y - shift - position.y + _px(12)
		lift = maxf(0.0, field_bottom - keyboard_top)
		# Never past the top: a sheet's title stays below the status bar.
		var sheet := _sheet_of(focus)
		if sheet != null:
			lift = minf(lift, maxf(0.0, sheet.get_global_rect().position.y - shift - position.y - _insets.x - _px(8)))
	_feedback_panel.compact = kb > 0 and focus != null and _feedback_panel.is_ancestor_of(focus)
	# WHY eased on the way down only: a sheet closed with the keyboard up
	# would drop by the keyboard's height in one frame.
	# The same spring as the sheet's, so it starts from rest.
	if position.y < -lift - 0.5 and not UiTheme.reduce_motion():
		var k := SheetMotion.CLOSE_SPEED
		var x := -position.y - lift
		var pull := _lift_speed + k * x
		_lift_speed = (_lift_speed - k * pull * delta) * exp(-k * delta)
		position.y = -lift - (x + pull * delta) * exp(-k * delta)
		return
	_lift_speed = 0.0
	if absf(position.y + lift) > 0.5 or (lift == 0.0 and position.y != 0.0):
		position.y = -lift


## The sheet made by _sheet() a control sits in, or null.
func _sheet_of(c: Control) -> Control:
	var n: Node = c
	while n != null and n != self:
		if n.has_meta(LOBBY_SHEET):
			return n as Control
		n = n.get_parent()
	return null


## Height of the on-screen keyboard in canvas units; 0 when it is down.
func _keyboard_height() -> float:
	if keyboard_override >= 0.0:
		return keyboard_override
	var window_h := get_window().size.y
	if window_h <= 0:
		return 0.0
	return DisplayServer.virtual_keyboard_get_height() * get_viewport_rect().size.y / float(window_h)


## Season standings in a sheet that rises from the bottom.
func _build_season_sheet() -> void:
	var sheet := _sheet("Season standings")
	_season_sheet = sheet["root"]
	var body: VBoxContainer = sheet["body"]
	# One line above the rows: "Loading…", the empty state, or the reset rule.
	_board_label = UiTheme.body("", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	body.add_child(_board_label)
	# WHY a scroll: ten places plus your own are taller than a phone.
	_board_scroll = ScrollContainer.new()
	_board_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_board_scroll)
	_board_rows = VBoxContainer.new()
	_board_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_rows.add_theme_constant_override("separation", _px(6))
	_board_scroll.add_child(_board_rows)
	TouchScroll.watch(_board_scroll)
	# Your own place when it is past the top ten: under the list, always
	# in view, never scrolled away.
	_board_mine = VBoxContainer.new()
	_board_mine.visible = false
	body.add_child(_board_mine)
	body.add_child(_close_button(_season_sheet))
	_board_body = body


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(8))
	parent.add_child(row)
	return row


func _add_button(parent: Control, text: String, handler: Callable, enabled := false) -> Button:
	var b := UiTheme.button(text, _px(15), _px(48), "ghost")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(handler)
	b.disabled = not enabled
	parent.add_child(b)
	if not enabled:
		_buttons.append(b)
	return b


## One tween at a time on the cluster: a quick tap must not leave the
## press and the release fighting over its scale.
func _press_identity(to: Vector2, seconds: float, curve: Tween.TransitionType) -> void:
	if _press_tween != null:
		_press_tween.kill()
	_press_tween = _identity.create_tween()
	_press_tween.tween_property(_identity, "scale", to, seconds).set_trans(curve).set_ease(Tween.EASE_OUT)


## The HUD name follows the account's name; an account that has not picked one
## shows a stand-in, not the random string.
func _show_name() -> void:
	var who := Net.display_name.strip_edges() if Net.named else ""
	_name_label.text = who if not who.is_empty() else "New investor"


func _open_profile() -> void:
	_quests_panel.visible = false
	_profile_panel.open()


## A row of the profile that belongs to another screen: close the profile
## and open that one.
func _on_profile_navigate(to: String) -> void:
	_profile_panel.close()
	match to:
		"season":
			_on_show_board()
		"clubs":
			_on_open_clubs()
		"look":
			SheetMotion.open(_quests_panel)
			_quests_panel.select_tab(1, false)
		"avatar":
			_avatar_panel.open()
		"plus":
			_on_open_shop()


## The name step saved a name; Net has already signed in again with it.
func _on_name_saved(_player_name: String) -> void:
	_set_named(true)
	if Net.is_connected_to_server():
		_status.text = _connected_text()


## Records whether the account has a name of its own and shows it (or the
## stand-in) on the HUD and the profile.
## WHY saved: the lobby is rebuilt after every game and must not show the
## random name while it waits for the account's answer, or offline.
func _set_named(named: bool) -> void:
	if Net.named != named:
		Net.named = named
		Net.save_settings()
	if named:
		_named_user = Net.user_id
	_profile_panel.unnamed = not named
	_show_name()


func _set_online_buttons(enabled: bool) -> void:
	_online_actions_ready = enabled
	for b in _buttons:
		b.disabled = not enabled
	_sync_join()
	_sync_offline()


## With no server, bot games and the tutorial run on the phone instead
## (Net.play_offline): their buttons stay on and the note says so.
func _sync_offline() -> void:
	var local := _plays_offline()
	if local != _offline_note.visible:
		_offline_note.visible = local
		if local:
			# A short fade, so the line arriving does not just pop in.
			_offline_note.modulate.a = 0.0
			_offline_note.create_tween().tween_property(_offline_note, "modulate:a", 1.0, 0.15).set_ease(Tween.EASE_OUT)
	_bots_button.disabled = not (local or _online_actions_ready)
	for b in _bot_buttons:
		b.disabled = _bots_button.disabled


## True when a game started now would be played on this phone.
func _plays_offline() -> bool:
	return not _online_actions_ready and Net.unreachable


func _on_ready_pressed() -> void:
	Net.send_ready()
	_ready_button.disabled = true


func _on_start_now_pressed() -> void:
	Net.send_start_now()
	_start_now_button.disabled = true
	_status.text = "Starting with bots…"


func _on_connect_pressed() -> void:
	Net.set_server_address(_host_edit.text)
	_host_edit.text = Net.server_address()
	Net.save_settings()
	_status.text = "Connecting to %s…" % Net.server_address()
	if Net.is_reconnecting():
		# WHY: a second sign-in would race the one in the background; that
		# one moves to the new address and tries now instead.
		Net.reconnect_now(true)
		return
	var ok := await Net.connect_preferred()
	if not ok and Net.last_refused:
		_status.text = Net.SIGN_IN_REFUSED_TEXT
	elif not ok:
		# WHY: a first sign-in that failed for want of a network (or a
		# server still waking up) keeps trying on its own, like a dropped
		# connection. A refusal keeps its reason on screen instead.
		_status.text = "Connecting to %s…" % Net.server_address()
		Net.keep_trying()


func _on_connected() -> void:
	_connected = true
	_board_button.disabled = false
	# The session has just said which name the account holds.
	_show_name()
	_drop_other_saved()
	_refresh_profile()
	# WHY the wait: a new player is asked for a name before they can start
	# a game, and the account answer says whether this one is new. An
	# account already known to be named (back from a game) does not wait.
	if _named_user == Net.user_id and not Net.user_id.is_empty():
		_set_named(true)
		_status.text = _connected_text()
		_set_online_buttons(true)
		_refresh_account_row()
		return
	_status.text = "Connected"
	await _refresh_account_row()
	if _connected:
		_status.text = _connected_text()
		_set_online_buttons(true)


## "Connected as Tal", or without the name while the account has only the
## random one the server made.
func _connected_text() -> String:
	return "Connected as %s" % Net.display_name if Net.named else "Connected"


## A saved profile of another account than the one that signed in (it is
## gone now) stops showing.
func _drop_other_saved() -> void:
	if _showing_saved and not Net.has_saved_profile():
		_show_blank_profile(false)
	_showing_saved = false


## Level 1, no streak, no swag and the default table and card back, until
## this account's own profile answers. `daily_known` greys the gift button.
func _show_blank_profile(daily_known: bool) -> void:
	_apply_progress({}, false, daily_known)
	Net.swag = ""
	_apply_swag()
	# Not Cosmetics.reset(): that would also drop a room's table.
	Cosmetics.apply_equipped({"cardBack": Cosmetics.DEFAULT_CARD_BACK, "table": Cosmetics.DEFAULT_TABLE})
	_on_cosmetic_changed("table", Cosmetics.table)


func _refresh_profile() -> void:
	var data: Dictionary = await Net.get_profile()
	_apply_profile(data, false)


## Shows a profile: the server's answer, or the saved one (`saved`), whose
## daily gift and quests may be out of date, so they wait for the server.
func _apply_profile(data: Dictionary, saved: bool) -> void:
	if data.is_empty():
		return
	_apply_progress(data.get("progress", {}), bool(data.get("dailyAvailable", false)), not saved)
	_apply_swag()
	_on_cosmetic_changed("table", Cosmetics.table)
	if saved:
		return
	_quests_panel.apply_profile(data)
	_refresh_quest_badge()


## Shows the account's avatar (Net.look) and swag (Net.swag), both from
## get_profile, on the HUD and the profile card.
func _apply_swag() -> void:
	var tier := Net.swag
	if _avatar != null:
		_avatar.tier = tier
		_avatar.look = Net.my_look()
	if _profile_panel != null and _profile_panel.card != null:
		_profile_panel.card.swag = tier
		_profile_panel.card.look = Net.my_look()


## `daily_known` false (a saved profile): the daily gift waits for the
## server, so the button stays as it is.
func _apply_progress(p: Dictionary, daily_available: bool, daily_known := true) -> void:
	# -1 (unknown) without a count: the tutorial auto-route waits for one.
	_games_played = int(p.get("gamesPlayed", -1))
	var level := int(p.get("level", 1))
	var xp := int(p.get("xp", 0))
	var floor_xp := Leveling.span(level).x
	var next_xp := Leveling.span(level).y
	_level = level
	_profile_panel.apply_progress(p)
	_profile_label.text = "Level %d" % level
	_profile_label.tooltip_text = "%d games, %d wins" % [int(p.get("gamesPlayed", 0)), int(p.get("wins", 0))]
	# From 10,000 on the figures are rounded ("12.3k / 20k") to stay inside
	# the bar; the tooltip keeps them whole.
	_xp_label.text = "%s / %s" % [_short_count(xp), _short_count(next_xp)]
	_xp_label.tooltip_text = "%d / %d XP to level %d" % [xp, next_xp, level + 1]
	_streak_label.text = str(int(p.get("streak", 0)))
	_xp_bar.min_value = floor_xp
	_xp_bar.max_value = next_xp
	_xp_bar.value = xp
	if not daily_known:
		return
	_daily_button.disabled = not daily_available
	_daily_button.wiggle = daily_available
	_daily_button.badge = "!" if daily_available else ""
	_daily_button.tooltip_text = "Claim your daily bonus" if daily_available else "Bonus claimed. Come back tomorrow"


func _on_claim_daily() -> void:
	_daily_button.disabled = true
	var res: Dictionary = await Net.claim_daily()
	if res.is_empty():
		_daily_button.disabled = false
		return
	if res.get("claimed", false):
		var coins := int(res.get("coinsAwarded", 0))
		_status.text = "+%d XP%s  (day %d streak)" % [int(res.get("xpAwarded", 0)), ", +%d coins" % coins if coins > 0 else "", int(res.get("progress", {}).get("streak", 1))]
		_float_xp(int(res.get("xpAwarded", 0)))
	_apply_progress(res.get("progress", {}), false)


## "+15 XP" rises off the daily bonus button and fades.
func _float_xp(amount: int) -> void:
	var tag := UiTheme.label("+%d XP" % amount, _px(15), Color.WHITE, true)
	tag.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	tag.add_theme_constant_override("outline_size", _px(3))
	var chip := UiTheme.card_box(UiTheme.MINT, 8 * _s, 0)
	chip.border_color = UiTheme.OUTLINE
	chip.content_margin_left = 6 * _s
	chip.content_margin_right = 6 * _s
	chip.content_margin_top = 3 * _s
	chip.content_margin_bottom = 3 * _s
	tag.add_theme_stylebox_override("normal", chip)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag)
	var r := _daily_button.get_global_rect()
	var start := Vector2(minf(r.get_center().x - tag.get_combined_minimum_size().x / 2.0, get_viewport_rect().size.x - tag.get_combined_minimum_size().x - _px(8)), r.end.y)
	tag.global_position = start
	var tw := create_tween().set_parallel()
	tw.tween_property(tag, "global_position:y", start.y + _px(60), 1.4).set_ease(Tween.EASE_OUT)
	tw.tween_property(tag, "modulate:a", 0.0, 1.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(tag.queue_free)


func _on_toggle_quests() -> void:
	if _quests_panel.visible and not SheetMotion.is_closing(_quests_panel):
		SheetMotion.close(_quests_panel)
	else:
		SheetMotion.open(_quests_panel)
	_refresh_quest_badge()


func _on_open_clubs() -> void:
	_quests_panel.visible = false
	_shop_panel.visible = false
	await _clubs_panel.open()


func _on_open_shop() -> void:
	_quests_panel.visible = false
	await _shop_panel.open()


## Remote Config arrived: the shop can be switched off without a release.
func _apply_remote_config() -> void:
	_shop_button.visible = RemoteConfig.shop_enabled
	_avatar_panel.sells_coins = RemoteConfig.shop_enabled
	if not RemoteConfig.shop_enabled:
		_shop_panel.visible = false


## The lobby felt (and the room around it) follows the picked felt at once.
func _on_cosmetic_changed(_slot: String, _id: String) -> void:
	_felt.color = Cosmetics.table_bg_color()
	_felt.edge_color = Cosmetics.table_edge_color()
	_profile_panel.apply_look()


func _on_show_board() -> void:
	SheetMotion.open(_season_sheet)
	_show_board_rows([], Net.user_id)
	_board_label.text = "Loading…"
	var rows: Array = await Net.season_leaderboard(10)
	_show_board_rows(rows, Net.user_id)


## Fills the season sheet: one row per place, yours lit up. The top ten
## scroll; a place of yours past the top ten stays under the list.
func _show_board_rows(rows: Array, my_id: String) -> void:
	# As tall as it can be from the start, like Quests and Shop, so it does
	# not jump when the places arrive. The rest is the band and the margins.
	_board_body.custom_minimum_size.y = get_viewport_rect().size.y - _insets.x - _insets.y - _px(110)
	for box in [_board_rows, _board_mine]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_board_mine.visible = false
	if rows.is_empty():
		_board_label.text = "No season games yet. Points come from games with other people, and the board resets every month."
		return
	_board_label.text = "Points from games with other people. Resets every month."
	# The server sends your own record again after the top ten; inside the
	# top ten that would show you twice.
	var seen := {}
	var own := {}
	for r in rows:
		if _board_is_mine(r, my_id):
			own[_board_key(r)] = true
	for r in rows:
		var rank := int(r.get("rank", 0))
		var key := _board_key(r)
		var mine: bool = own.has(key)
		if seen.has(key):
			continue
		seen[key] = true
		var wins := int(r.get("wins", 0))
		var detail := "%d %s%s" % [wins, "win" if wins == 1 else "wins", " · you" if mine else ""]
		var row := UiTheme.standing_row(rank, String(r.get("name", "?")), detail, str(int(r.get("score", 0))), mine)
		if mine and rank > 10:
			_board_mine.add_child(row)
			_board_mine.visible = true
		else:
			_board_rows.add_child(row)


## What makes two standings records the same player: the user id, or
## place and name where the server sent none.
static func _board_key(r: Dictionary) -> String:
	var uid := String(r.get("userId", ""))
	return uid if not uid.is_empty() else "rank %d %s" % [int(r.get("rank", 0)), r.get("name", "")]


static func _board_is_mine(r: Dictionary, my_id: String) -> bool:
	return bool(r.get("mine", false)) or (not my_id.is_empty() and String(r.get("userId", "")) == my_id)


static func _short_count(n: int) -> String:
	if n < 10000:
		return str(n)
	var k := n / 1000.0
	return ("%dk" % int(k)) if is_equal_approx(k, floorf(k)) or k >= 100.0 else ("%.1fk" % (floorf(k * 10.0) / 10.0))


## Account row: the label follows the server's view of the account; a link
## button shows only where SocialTokens can produce a token and that
## provider is not linked yet.
func _refresh_account_row() -> void:
	var links: Dictionary = {}
	if Net.is_connected_to_server():
		links = await Net.get_account_links()
	_account_label.text = Net.describe_account_links(links)
	var avail: Dictionary = SocialTokens.available()
	_link_apple_button.visible = bool(avail.get("apple", false)) and not links.get("apple", false)
	_link_google_button.visible = bool(avail.get("google", false)) and not links.get("google", false)
	_link_row.visible = _link_apple_button.visible or _link_google_button.visible
	_link_apple_button.disabled = not Net.is_connected_to_server()
	_link_google_button.disabled = not Net.is_connected_to_server()
	_profile_panel.apply_account(links)
	_ask_name_if_new(links)


## Takes the account's answer on whether the player has picked a name.
## First launch: it still has the random name the server made, so ask for
## one before anything else. `named` is missing from a server that predates
## set_name; then nobody is asked. {} (offline) changes nothing.
func _ask_name_if_new(links: Dictionary) -> void:
	if links.is_empty():
		return
	_set_named(links.get("named") != false)
	if Net.named or _name_prompt.is_open() or _in_lobby or not Net.match_id.is_empty():
		return
	# A name typed into an earlier build's name field is offered back; the
	# random one the settings file may hold instead is not.
	var saved := _saved_name if NamesApi.problem(_saved_name).is_empty() and _saved_name != String(links.get("username", "")) else ""
	_name_prompt.open(saved, true, _level)


func _on_link_apple() -> void:
	var token: String = SocialTokens.request_apple()
	if token.is_empty():
		_status.text = "Apple sign-in was cancelled."
		_profile_panel.say(_status.text)
		return
	_account_switched = false
	if await Net.link_apple(token) and not _account_switched:
		_status.text = "Apple linked. Your account now survives a reinstall."
	_refresh_account_row()


## Linking found the provider already tied to another account (ours before
## a reinstall), so Net signed in to it; show that account's progress.
func _on_account_switched(provider_name: String) -> void:
	_account_switched = true
	# Unsaved names and colours belong to the account that made them.
	_shop_panel.founder_panel.drafts.clear()
	_status.text = "Signed in to your existing %s account." % provider_name.capitalize()
	# The other account's level and swag go until this one's answer.
	_show_blank_profile(true)
	_refresh_profile()


func _on_link_google() -> void:
	var token: String = SocialTokens.request_google()
	if token.is_empty():
		_status.text = "Google sign-in was cancelled."
		_profile_panel.say(_status.text)
		return
	_account_switched = false
	if await Net.link_google(token) and not _account_switched:
		_status.text = "Google linked. Your account now survives a reinstall."
	_refresh_account_row()


func _on_failed(reason: String) -> void:
	_connected = false
	_status.text = reason
	_set_online_buttons(false)


## Quiet reconnects kept failing: say so, and hold the online buttons until
## the connection is back (the connected signal re-enables them).
func _on_offline_changed(is_offline: bool) -> void:
	if not is_offline:
		return
	_connected = false
	_status.text = OFFLINE_TEXT
	_set_online_buttons(false)


func _on_quick_play() -> void:
	# Remote Config can send a brand-new player to the tutorial first (TODO-local B2).
	if RemoteConfig.tutorial_auto_route and _games_played == 0:
		_status.text = "First game: let's start with the tutorial…"
		_in_lobby = await Net.start_tutorial()
		return
	_status.text = "Finding a game…"
	_in_lobby = await Net.quick_play()


func _on_play_bots(count: int) -> void:
	SheetMotion.close(_bots_sheet)
	# Leave a lobby we are waiting in first, as for an invite below.
	if not Net.match_id.is_empty():
		await Net.leave_match()
		_in_lobby = false
		_room_code = ""
		_friends_panel.room_code = ""
	if _plays_offline():
		_status.text = "Starting an offline game…"
		_in_lobby = await Net.play_offline(count)
		return
	_status.text = "Starting a game against bots…"
	_in_lobby = await Net.play_bots(count)


func _on_help() -> void:
	# One rules sheet at a time (one fading out does not count).
	if find_children("*", "HelpScreen", false, false).all(func(h: Node) -> bool: return h.is_closing()):
		HelpScreen.open_over(self)


# The guided match, on the server or (with none to reach) on the phone.
# While it is still connecting, the illustrated rules open at once instead.
func _on_how_to_play() -> void:
	if _online_actions_ready:
		_on_tutorial()
	elif _plays_offline():
		_status.text = "Starting the tutorial…"
		_in_lobby = await Net.start_offline_tutorial()
	else:
		_on_help()


func _on_tutorial() -> void:
	_status.text = "Starting the tutorial…"
	_in_lobby = await Net.start_tutorial()


func _on_create_room() -> void:
	_status.text = "Creating room…"
	var code: String = await Net.create_room()
	if code.is_empty():
		return
	_in_lobby = true
	_room_code = code
	_friends_panel.room_code = code
	# The code shows once, in the well below; this line says what to do with it.
	_status.text = "Share the code with a friend"
	_room_label.text = "Room code  %s" % code
	_copy_button.text = "Copy"
	_room_row.visible = true
	_ready_button.visible = true
	_show_room_box(true)


func _on_server_error(reason: String) -> void:
	var join_failure := reason in [Net.UNREACHABLE_TEXT, "room not found", "no match id"] or reason.begins_with("join failed:")
	if not _joining or not join_failure:
		_status.text = reason
		return
	if reason == Net.UNREACHABLE_TEXT:
		_join_error = reason
	elif reason.contains("room full"):
		_join_error = "This room is full. Ask your friend for another code."
	elif reason.contains("game already started"):
		_join_error = "The game has started. Ask for the next room code."
	elif reason == "room not found":
		_join_error = "Room not found. Check the code or ask for a new one."
	else:
		_join_error = "Couldn’t join the room. Try again in a moment."
	_status.text = _join_error


func _on_join_room() -> void:
	if _joining:
		return
	_join_error = ""
	_joining = true
	_sync_join()
	_status.text = "Joining…"
	_in_lobby = await Net.join_room(_code_edit.text)
	_joining = false
	if _in_lobby:
		_join_error = ""
	_sync_join()
	if not _in_lobby and _join_sheet.visible and _online_actions_ready and _join_error != Net.UNREACHABLE_TEXT:
		_code_edit.grab_focus()
		_code_edit.select_all()
	if _in_lobby:
		SheetMotion.close(_join_sheet)
		_ready_button.visible = true
		_show_room_box(true)


func _on_lobby(lobby: Dictionary) -> void:
	var lines := PackedStringArray()
	var seats: Array = lobby.get("seats", [])
	var is_private: bool = lobby.get("isPrivate", false)
	lines.append("%s room · %d of %d players" % ["Private" if is_private else "Public", seats.size(), int(lobby.get("maxSeats", 0))])
	for s in seats:
		lines.append("  %s%s" % [s.get("name", "?"), " · ready" if s.get("ready", false) else ""])
	var starts := float(lobby.get("startsAt", 0))
	if starts > 0:
		var secs := maxi(0, int((starts - Time.get_unix_time_from_system() * 1000.0) / 1000.0))
		lines.append("Starting in %ds. Empty seats become bots." % secs)
	elif is_private:
		lines.append("Starts when everyone is ready (2 or more players).")
	_lobby_label.text = "\n".join(lines)
	_lobby_label.visible = true
	_show_room_box(true)
	# Anyone may cut a public wait short; a private room waits for its host.
	_start_now_button.visible = not is_private or not _room_code.is_empty()


func _on_first_view(_view: Dictionary) -> void:
	get_tree().change_scene_to_file("res://scenes/table.tscn")


## Join the room a friend invited us to (Join button in the friends panel).
func _on_invite_join(code: String) -> void:
	# Leave the lobby we are waiting in first: a socket in two matches would
	# take the other lobby's game when it starts.
	if not Net.match_id.is_empty():
		await Net.leave_match()
		_in_lobby = false
		_room_code = ""
		_friends_panel.room_code = ""
	_code_edit.text = code
	await _on_join_room()
	if _in_lobby:
		_friends_panel.room_code = code


## Waiting in a room swaps the play buttons for the room's own.
func _show_room_box(waiting: bool) -> void:
	_play_box.visible = not waiting
	_room_box.visible = waiting


func _on_leave_room() -> void:
	if not Net.match_id.is_empty():
		await Net.leave_match()
	_in_lobby = false
	_room_code = ""
	_friends_panel.room_code = ""
	_room_row.visible = false
	_lobby_label.visible = false
	_ready_button.visible = false
	_ready_button.disabled = false
	_start_now_button.visible = false
	_start_now_button.disabled = false
	_status.text = _connected_text() if _connected else (OFFLINE_TEXT if Net.offline else "Not connected")
	_show_room_box(false)
