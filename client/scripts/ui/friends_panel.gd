class_name FriendsPanel
extends PanelContainer
## Lobby friends panel: friends with an online dot, add by name, remove,
## invite to the current private room, incoming invites with a Join
## button, a daily gift of XP to each friend (and collecting
## theirs), and Watch for a friend who is in a game. Self-contained: it talks to Net itself. main.gd only sets
## `room_code` and handles `join_requested`.

signal join_requested(code: String)
## Gifts turned into XP: the lobby reloads the profile.
signal gifts_collected
## Joined a friend's game as a watcher; the table opens with the first view.
signal watch_started

## Minimum touch target on a phone.
const TOUCH := 48
## Nakama friend states.
const STATE_FRIENDS := 0
const STATE_REQUEST_SENT := 1
const STATE_REQUEST_RECEIVED := 2

## Code of the private room the lobby is in ("" outside one). Invite
## buttons show only while it is set.
var room_code: String = "":
	set(value):
		room_code = value
		_render_friends()

var _friends: Array = []
## From gift_state / friends_playing; refreshed with the list.
var _gifts: Dictionary = {}
var _playing: Array = []
var _gift_row: HBoxContainer
var _gift_label: Label
var _collect_button: Button
var _list: VBoxContainer
var _invites: VBoxContainer
var _name_edit: LineEdit
var _add_button: Button
var _status: Label
## The menu behind a friend row's "•••", and the row it was opened from.
var _row_menu: PopupMenu
var _menu_user := ""
var _menu_button: Button


func _ready() -> void:
	_build()
	Net.invite_received.connect(show_invite)
	visibility_changed.connect(_on_visibility_changed)
	for inv in Net.take_pending_invites():
		show_invite(String(inv.get("fromName", "A friend")), String(inv.get("code", "")))


func _build() -> void:
	# The night panel supplies the look; this container only positions it.
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var deed := UiTheme.panel(preload("res://scripts/ui/dealer_hand.gd").VIOLET, "Friends", true)
	add_child(deed["panel"])
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.dp(8))
	deed["body"].add_child(box)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", UiTheme.dp(8))
	box.add_child(add_row)
	_name_edit = LineEdit.new()
	SlotBox.attach(_name_edit)
	_name_edit.placeholder_text = "Friend's player name"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(0, maxi(TOUCH, UiTheme.dp(44)))
	_name_edit.add_theme_font_size_override("font_size", UiTheme.dp(UiTheme.TYPE_BODY))
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_submitted.connect(func(_text: String) -> void: _on_add_pressed())
	add_row.add_child(_name_edit)
	_add_button = _button("Add")
	_add_button.custom_minimum_size.x = UiTheme.dp(72)
	_add_button.pressed.connect(_on_add_pressed)
	add_row.add_child(_add_button)

	_status = UiTheme.body("", UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	box.add_child(_status)

	_gift_row = HBoxContainer.new()
	_gift_row.add_theme_constant_override("separation", UiTheme.dp(8))
	_gift_row.visible = false
	box.add_child(_gift_row)
	_gift_label = UiTheme.body("", UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.OUTLINE)
	_gift_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gift_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gift_row.add_child(_gift_label)
	# Mint is the reward colour: collecting gifts pays XP.
	_collect_button = _button("Collect", "green")
	_collect_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_collect_button.pressed.connect(_on_collect_pressed)
	_gift_row.add_child(_collect_button)

	_invites = VBoxContainer.new()
	_invites.add_theme_constant_override("separation", UiTheme.dp(6))
	box.add_child(_invites)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", UiTheme.dp(6))
	box.add_child(_list)

	_row_menu = PopupMenu.new()
	_row_menu.transparent_bg = true
	# A read-only heading keeps the full name visible before removal.
	_row_menu.theme = Theme.new()
	_row_menu.theme.set_color("font_disabled_color", "PopupMenu", UiTheme.INK_SOFT)
	_row_menu.add_item("", 1)
	_row_menu.set_item_disabled(0, true)
	_row_menu.set_item_auto_translate_mode(0, Node.AUTO_TRANSLATE_MODE_DISABLED)
	_row_menu.add_item("Remove friend", 0)
	# WHY the user id and not the row: the list is rebuilt whenever fresh
	# data lands, which frees the row the menu was opened from.
	_row_menu.id_pressed.connect(func(id: int) -> void:
		if id == 0 and not _menu_user.is_empty():
			_on_remove_pressed(_menu_user, _menu_button))
	add_child(_row_menu)
	_render_friends()


## A row button: touch-sized, in the display face at the row's text size.
func _button(text: String, kind := "") -> Button:
	var b := UiTheme.button(text, UiTheme.dp(UiTheme.TYPE_LABEL), maxi(TOUCH, UiTheme.dp(44)), kind)
	b.custom_minimum_size.x = UiTheme.dp(52)
	return b


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		refresh()


## Reloads the friends list from the server (no-op while offline).
func refresh() -> void:
	if not Net.is_connected_to_server():
		_status.text = "Connect to see your friends."
		return
	set_friends(await Net.list_friends())
	set_extras(await SocialApi.gift_state(), await SocialApi.friends_playing())


## Gift and watch state for the rows: gift_state and friends_playing.
func set_extras(gifts: Dictionary, playing: Array) -> void:
	_gifts = gifts
	_playing = playing
	var waiting := int(gifts.get("waiting", 0))
	if _gift_row != null:
		_gift_row.visible = waiting > 0
		var names: Array = gifts.get("names", [])
		var from := ", ".join(PackedStringArray(names)) if not names.is_empty() else "friends"
		_gift_label.text = "%d %s from %s (+%d XP each)" % [waiting, "gift" if waiting == 1 else "gifts", from, int(gifts.get("xp", 0))]
		_collect_button.disabled = int(gifts.get("claimLeft", 0)) <= 0
		if _collect_button.disabled:
			_gift_label.text += ". Collect more tomorrow."
	_render_friends()


## Renders friend rows ({userId, name, online, state, swag, look}); used by refresh()
## and by the smoke test.
func set_friends(rows: Array) -> void:
	_friends = rows
	_render_friends()


func _render_friends() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.free()
	if _friends.is_empty():
		_list.add_child(UiTheme.body("No friends yet. Add one by their player name.", UiTheme.dp(UiTheme.TYPE_BODY), UiTheme.INK_SOFT))
		return
	for f in _friends:
		var well := UiTheme.well()
		well.add_child(_friend_row(f))
		_list.add_child(well)


## Row layout: avatar (presence dot and swag), name, state button (Invite / Accept / Pending), then
## for a friend Watch, Gift and "•••" (a menu with Remove friend), and for
## a request Remove.
## Each row sits in a well. Gold is kept for what waits on you: Accept
## here, Join on an invite.
func _friend_row(f: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.dp(6))
	row.custom_minimum_size = Vector2(0, TOUCH)
	var user_id := String(f.get("userId", ""))
	var state := int(f.get("state", STATE_FRIENDS))

	# The avatar carries the presence dot and the friend's swag.
	var who := String(f.get("name", "?"))
	var avatar := AvatarView.new()
	var look := AvatarLook.normalize(f.get("look"))
	avatar.look = look if not look.is_empty() else AvatarLook.starter(user_id)
	avatar.fill = AvatarView.color_for(user_id)
	avatar.tier = String(f.get("swag", ""))
	avatar.presence = true
	avatar.online = bool(f.get("online", false))
	row.add_child(avatar)

	var name_label := UiTheme.label(who, UiTheme.dp(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)

	var action: Button
	match state:
		STATE_REQUEST_SENT:
			action = _button("Pending")
			action.disabled = true
		STATE_REQUEST_RECEIVED:
			# Gold: the one thing this row is waiting on you for.
			action = _button("Accept", "primary")
			action.pressed.connect(_on_accept_pressed.bind(user_id, action))
		_:
			action = _button("Invite")
			# WHY: an invite needs a room to point at; public lobbies have no code.
			action.visible = not room_code.is_empty()
			action.pressed.connect(_on_invite_pressed.bind(user_id, action))
	row.add_child(action)

	if state == STATE_FRIENDS:
		if _playing.has(user_id):
			var watch := _button("Watch")
			watch.pressed.connect(_on_watch_pressed.bind(user_id, watch))
			row.add_child(watch)
		var sent: bool = Array(_gifts.get("sentToday", [])).has(user_id)
		var gift := _button("Sent" if sent else "Gift")
		gift.disabled = sent or int(_gifts.get("sendLeft", 1)) <= 0
		gift.pressed.connect(_on_gift_pressed.bind(user_id, gift))
		row.add_child(gift)

	if state == STATE_FRIENDS:
		# WHY a menu: removing a friend is rare and cannot be undone, and as
		# a fourth button it left a long name room for four letters.
		var more := _button("•••", "ghost")
		more.accessibility_name = "More actions for %s" % name_label.text
		more.pressed.connect(_on_more_pressed.bind(user_id, more, name_label.text))
		row.add_child(more)
	else:
		var remove := _button("Remove")
		remove.pressed.connect(_on_remove_pressed.bind(user_id, remove))
		row.add_child(remove)
	return row


## Opens the row menu under its "•••", or above it near the screen's foot.
func _on_more_pressed(user_id: String, button: Button, player_name: String) -> void:
	_menu_user = user_id
	_menu_button = button
	_row_menu.set_item_text(0, player_name)
	_row_menu.reset_size()
	# A shrinking popup may still report the previous name's width.
	var menu := Vector2(_row_menu.get_contents_minimum_size())
	var at := button.global_position + Vector2(button.size.x - menu.x, button.size.y)
	if at.y + menu.y > get_viewport_rect().size.y:
		at.y = button.global_position.y - menu.y
	_row_menu.position = Vector2i(at)
	_row_menu.popup()


## Shows "X invited you to room CODE" with Join and dismiss buttons.
func show_invite(from_name: String, code: String) -> void:
	if code.is_empty() or _invites == null:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.dp(6))
	var text := UiTheme.body("%s invited you to room %s" % [from_name, code], UiTheme.dp(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var join := _button("Join", "primary")
	join.pressed.connect(func() -> void:
		_drop_invite(row)
		join_requested.emit(code))
	row.add_child(join)
	var dismiss := _button("✕", "ghost")
	dismiss.pressed.connect(func() -> void: _drop_invite(row))
	row.add_child(dismiss)
	_invites.add_child(row)
	visible = true


func _drop_invite(row: Control) -> void:
	if row.get_parent() == _invites:
		_invites.remove_child(row)
	row.queue_free()


func _on_add_pressed() -> void:
	var username := _name_edit.text.strip_edges()
	if username.is_empty():
		return
	_add_button.disabled = true
	_status.text = "Adding %s…" % username
	var ok: bool = await Net.add_friend_by_name(username)
	_add_button.disabled = false
	if ok:
		_name_edit.text = ""
		_status.text = "Request sent to %s. You're friends once they add you back." % username
		refresh()
	else:
		_status.text = "No player named %s." % username


func _on_accept_pressed(user_id: String, button: Button) -> void:
	button.disabled = true
	var ok: bool = await Net.add_friend(user_id)
	if ok:
		refresh()
	elif is_instance_valid(button):
		button.disabled = false


func _on_remove_pressed(user_id: String, button: Button) -> void:
	if is_instance_valid(button):
		button.disabled = true
	var ok: bool = await Net.remove_friend(user_id)
	if ok:
		refresh()
	elif is_instance_valid(button):
		button.disabled = false


func _on_invite_pressed(user_id: String, button: Button) -> void:
	button.disabled = true
	var ok: bool = await Net.invite_friend(user_id, room_code)
	# The list may have been re-rendered while the request was in flight.
	if not is_instance_valid(button):
		return
	button.text = "Sent" if ok else "Invite"
	button.disabled = ok


func _on_gift_pressed(user_id: String, button: Button) -> void:
	button.disabled = true
	var ok: bool = await SocialApi.send_gift(user_id)
	if ok:
		_status.text = "Gift sent. They get %d XP." % int(_gifts.get("xp", 15))
		set_extras(await SocialApi.gift_state(), _playing)
	else:
		_status.text = SocialApi.last_error
		if is_instance_valid(button):
			button.disabled = false


func _on_collect_pressed() -> void:
	_collect_button.disabled = true
	var res: Dictionary = await SocialApi.claim_gifts()
	if res.is_empty():
		_status.text = SocialApi.last_error
	else:
		_status.text = "Collected %d XP from friends." % int(res.get("xp", 0))
		gifts_collected.emit()
	set_extras(await SocialApi.gift_state(), _playing)


func _on_watch_pressed(user_id: String, button: Button) -> void:
	button.disabled = true
	if not await Net.watch_friend(user_id):
		_status.text = "That game can't be watched right now."
		if is_instance_valid(button):
			button.disabled = false
		return
	watch_started.emit()
