class_name ClubsPanel
extends PanelContainer
## Clubs: start a club (a typed name and a company crest), join an open one,
## and, once in a club, its members with their points this week and the
## weekly club league. Opened from the lobby.

signal closed

var _status: Label
var _content: VBoxContainer
## The start form; null or freed while in a club.
var _form: VBoxContainer
var _name_edit: LineEdit
var _name_note: Label
var _create: Button
var _creating := false
var _crest := 0
var _crest_buttons: Array[Button] = []


func _init() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var deed := UiTheme.panel(preload("res://scripts/ui/dealer_hand.gd").VIOLET, "Clubs", true)
	deed["panel"].size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(deed["panel"])
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.dp(8))
	deed["body"].add_child(column)
	# Loading and errors; hidden while there is nothing to say.
	_status = _label("", UiTheme.TYPE_LABEL, UiTheme.INK_SOFT)
	_status.visible = false
	column.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", UiTheme.dp(6))
	scroll.add_child(_content)
	TouchScroll.watch(scroll)
	var close := _button("Close", "ghost")
	close.pressed.connect(func() -> void:
		SheetMotion.close(self, closed.emit))
	column.add_child(close)


func _say(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


func open() -> void:
	SheetMotion.open(self)
	await refresh()


func refresh() -> void:
	_say("Loading…")
	var data: Dictionary = await ClubsApi.state()
	if data.is_empty():
		_say("Connect to see clubs." if ClubsApi.last_error.is_empty() else ClubsApi.last_error)
		return
	var listing: Dictionary = {}
	if not data.get("club") is Dictionary:
		listing = await ClubsApi.list()
	apply_state(data, listing)


## Builds the screen from club_state (and club_list when not in a club).
func apply_state(data: Dictionary, listing: Dictionary = {}) -> void:
	_say("")
	var club = data.get("club")
	for child in _content.get_children():
		if child == _form and not club is Dictionary:
			continue
		_content.remove_child(child)
		child.free()
	if club is Dictionary:
		_build_club(club, int(data.get("max", 30)))
	else:
		_build_start()
		_build_join(listing.get("clubs", []))
	_build_league(data.get("league", []), String(club.get("id", "")) if club is Dictionary else "")
	if club is Dictionary:
		# Last, quiet and narrow (so it is not mistaken for Close under it):
		# the one button here that takes something away. The first tap only
		# arms it.
		var leave := _button("Leave club", "ghost")
		leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		leave.pressed.connect(_on_leave.bind(leave))
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_top", UiTheme.dp(10))
		pad.add_child(leave)
		_content.add_child(pad)


func _build_club(club: Dictionary, max_members: int) -> void:
	var members: Array = club.get("members", [])
	var club_name := UiTheme.label(String(club.get("name", "")), UiTheme.dp(UiTheme.TYPE_TITLE), UiTheme.OUTLINE, true)
	club_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(club_name)
	var rank := int(club.get("rank", 0))
	var standing := "%d points this week" % int(club.get("score", 0))
	if rank > 0:
		standing += ", place %d in the league" % rank
	_content.add_child(_label("%s. %d of %d members." % [standing, members.size(), max_members], UiTheme.TYPE_LABEL, UiTheme.INK_SOFT))
	var role := String(club.get("role", "member"))
	for m in members:
		var row := UiTheme.well(String(m.get("userId", "")) == Net.user_id and not Net.user_id.is_empty())
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", UiTheme.dp(8))
		line.custom_minimum_size = Vector2(0, UiTheme.dp(32))
		row.add_child(line)
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(names)
		var name_label := UiTheme.label(String(m.get("name", "?")), UiTheme.dp(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		names.add_child(name_label)
		if String(m.get("role", "")) != "member":
			var role_label := _label(String(m.get("role", "")).capitalize(), UiTheme.TYPE_LABEL, UiTheme.INK_SOFT)
			role_label.autowrap_mode = TextServer.AUTOWRAP_OFF
			names.add_child(role_label)
		var week := UiTheme.label("%d pts" % int(m.get("week", 0)), UiTheme.dp(UiTheme.TYPE_HEADING), UiTheme.SCORE, true)
		week.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(week)
		if _may_remove(role, String(m.get("role", ""))) and String(m.get("userId", "")) != Net.user_id:
			var remove := _button("Remove")
			remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			remove.pressed.connect(_on_remove.bind(String(m.get("userId", ""))))
			line.add_child(remove)
		_content.add_child(row)


static func _may_remove(actor: String, target: String) -> bool:
	if actor == "owner":
		return target != "owner"
	return actor == "admin" and target == "member"


## The form is kept when fresh data rebuilds the rest, so a name being typed
## keeps its field, its keyboard and what was said about it.
func _build_start() -> void:
	if is_instance_valid(_form):
		return
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", UiTheme.dp(6))
	_content.add_child(_form)
	_form.add_child(_heading("Start a club"))
	_name_edit = LineEdit.new()
	SlotBox.attach(_name_edit)
	_name_edit.placeholder_text = "Club name"
	_name_edit.max_length = ClubsApi.NAME_MAX
	_name_edit.custom_minimum_size = Vector2(0, UiTheme.dp(48))
	_name_edit.add_theme_font_override("font", UiTheme.display_font())
	_name_edit.add_theme_font_size_override("font_size", UiTheme.dp(UiTheme.TYPE_HEADING))
	_name_edit.text_changed.connect(_on_typed)
	# Enter only puts the keyboard away: the crest comes next.
	_name_edit.text_submitted.connect(func(_t: String) -> void: _name_edit.release_focus())
	_form.add_child(_name_edit)
	# What to know about the name, or what is wrong with this one.
	_name_note = _label(ClubsApi.NAME_NOTE, UiTheme.TYPE_LABEL, UiTheme.INK_SOFT)
	_form.add_child(_name_note)
	_name_edit.set_meta(NamePrompt.KEEP_IN_VIEW, _name_note)
	# Air above it, or it reads as a second line about the name.
	var crest_pad := MarginContainer.new()
	crest_pad.add_theme_constant_override("margin_top", UiTheme.dp(6))
	crest_pad.add_child(_label("Pick a crest", UiTheme.TYPE_LABEL, UiTheme.INK_SOFT))
	_form.add_child(crest_pad)
	var crests := GridContainer.new()
	crests.columns = 3
	crests.add_theme_constant_override("h_separation", UiTheme.dp(6))
	crests.add_theme_constant_override("v_separation", UiTheme.dp(6))
	_crest_buttons.clear()
	for c in 6:
		var b := _button(Companies.short_name_of(c))
		# The company's colour beside its name: a crest is a company.
		b.icon = UiTheme.dot_icon(Companies.color_of(c), UiTheme.dp(14))
		b.add_theme_constant_override("h_separation", UiTheme.dp(5))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_crest.bind(c))
		_crest_buttons.append(b)
		crests.add_child(b)
	_form.add_child(crests)
	_on_crest(_crest)
	_create = _button("Start club", "primary")
	_create.pressed.connect(_on_create)
	_form.add_child(_create)
	_refresh_create()


func _build_join(clubs: Array) -> void:
	_content.add_child(_heading("Join a club"))
	if clubs.is_empty():
		_content.add_child(_label("No open clubs right now. Start one!", UiTheme.TYPE_BODY, UiTheme.INK_SOFT))
	for c in clubs:
		var row := UiTheme.well()
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", UiTheme.dp(8))
		row.add_child(line)
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(names)
		var name_label := UiTheme.label(String(c.get("name", "")), UiTheme.dp(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		names.add_child(name_label)
		var count := _label("%d of %d members" % [int(c.get("count", 0)), int(c.get("max", 30))], UiTheme.TYPE_LABEL, UiTheme.INK_SOFT)
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		names.add_child(count)
		var join := _button("Join")
		join.custom_minimum_size.x = UiTheme.dp(72)
		join.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		join.pressed.connect(_on_join.bind(String(c.get("id", ""))))
		line.add_child(join)
		_content.add_child(row)


func _build_league(league: Array, mine: String) -> void:
	_content.add_child(_heading("This week's league"))
	if league.is_empty():
		_content.add_child(_label("No club has points yet this week. Games with other people earn points for your club.", UiTheme.TYPE_BODY, UiTheme.INK_SOFT))
		return
	for r in league:
		var yours: bool = String(r.get("id", "")) == mine and not mine.is_empty()
		_content.add_child(UiTheme.standing_row(int(r.get("rank", 0)), String(r.get("name", "")), "Your club" if yours else "", str(int(r.get("score", 0))), yours))


## The crest in use is gold; the rest stay violet.
func _on_crest(c: int) -> void:
	_crest = c
	for i in _crest_buttons.size():
		_crest_buttons[i].set_pressed_no_signal(i == c)
		_crest_buttons[i].theme_type_variation = "PrimaryButton" if i == c else ""


func _on_typed(_text: String) -> void:
	_note_name("")
	_refresh_create()


## Under the name: what is wrong with it, or what to know when nothing is.
func _note_name(problem: String) -> void:
	_name_note.text = problem if not problem.is_empty() else ClubsApi.NAME_NOTE
	_name_note.add_theme_color_override("font_color", Companies.ALERT if not problem.is_empty() else UiTheme.INK_SOFT)


func _refresh_create() -> void:
	_create.text = "Starting..." if _creating else "Start club"
	_create.disabled = _creating or NamesApi.clean(_name_edit.text).length() < NamesApi.MIN_LENGTH
	_name_edit.editable = not _creating


func _on_create() -> void:
	if _creating:
		return
	_creating = true
	_refresh_create()
	var res := await ClubsApi.create(_name_edit.text, _crest)
	var problem := ""
	# Already in a club (an earlier answer was lost): show that club.
	if res.is_empty() and ClubsApi.last_error != ClubsApi.IN_A_CLUB:
		problem = ClubsApi.last_error
	else:
		await refresh()
	_creating = false
	# Gone once the club is on screen.
	if not is_instance_valid(_form):
		return
	_refresh_create()
	_refuse(problem)


## Says why the club did not start.
func _refuse(problem: String) -> void:
	_note_name(problem)
	# The answer may come after the sheet was closed, when the keyboard
	# belongs to whatever is open now.
	if not is_visible_in_tree() or SheetMotion.is_closing(self):
		return
	# Back to the field when the name is at fault; an outage needs only
	# another tap on the button.
	if not problem in ["", ClubsApi.OFFLINE, ClubsApi.BUSY, ClubsApi.FAILED]:
		_name_edit.grab_focus()
		SlotBox.shake(_name_edit, UiTheme.dp_scale())


func _on_join(club_id: String) -> void:
	if (await ClubsApi.join(club_id)).is_empty():
		_say(ClubsApi.last_error)
		return
	await refresh()


func _on_leave(button: Button) -> void:
	if not button.has_meta("armed"):
		button.set_meta("armed", true)
		button.text = "Tap again to leave the club"
		button.theme_type_variation = "DangerButton"
		return
	button.disabled = true
	if not await ClubsApi.leave():
		_say(ClubsApi.last_error)
		return
	await refresh()


func _on_remove(user_id: String) -> void:
	if not await ClubsApi.kick(user_id):
		_say(ClubsApi.last_error)
		return
	await refresh()


## A section name, with air above it to part it from the section before.
func _heading(text: String) -> Control:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", UiTheme.dp(6))
	pad.add_child(UiTheme.caption(text, UiTheme.dp(UiTheme.TYPE_CAPTION), UiTheme.INK_SOFT))
	return pad


func _label(text: String, size_dp: float, color: Color = UiTheme.OUTLINE) -> Label:
	return UiTheme.body(text, UiTheme.dp(size_dp), color)


func _button(text: String, kind := "") -> Button:
	return UiTheme.button(text, UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.dp(44), kind)
