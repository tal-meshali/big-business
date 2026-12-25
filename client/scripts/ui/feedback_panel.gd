class_name FeedbackPanel
extends VBoxContainer
## More > Send feedback: the body of a lobby sheet where a player tells the
## team about a bug, an idea or anything else (FeedbackApi). A strip picks
## the kind, one field takes the words, and a switch adds device details,
## shown word for word under it, so the player knows what goes with the
## message. Sent, the form gives way to a thank-you. A draft that was not
## sent stays for the next time the sheet opens.

## The sheet should close (Close, or Done after sending).
signal closed

## Design points to px; set before adding to the tree.
var s := 1.85

## Tab labels, the field's prompt for each, in FeedbackApi.CATEGORIES order.
const KINDS := [
	{"label": "Bug", "icon": "", "prompt": "What happened? What were you doing just before?"},
	{"label": "Idea", "icon": "", "prompt": "What would make the game better?"},
	{"label": "Other", "icon": "", "prompt": "What would you like to tell us?"},
]
## The neutral age answers, as the Designer panel asks them.
const AGE_ANSWERS := [["Under 13", "under13"], ["13 to 15", "13to15"], ["16 or older", "16plus"]]
const AGE_FAILED := "Couldn't save your answer. Try again in a moment."
## The thank-you, by what the team can do with the message.
const THANKS_EMAIL := "Your message reached the team. We'll answer by email as soon as we can."
const THANKS_NO_EMAIL := "Your message reached the team. Leave an email next time if you'd like an answer."
const THANKS_KID := "Your message reached the team. Thank you for helping make the game better!"
const THANKS_DROPPED := "Your message reached the team. You told us you're under 13, so we didn't keep your name or email."
## The counter shows from here on, so it only speaks when it matters.
const COUNT_FROM := 800

var _form: VBoxContainer
var _intro: Label
var _thanks: VBoxContainer
var _kinds: TabStrip
var _edit: TextEdit
var _count: Label
var _details_switch: CheckButton
var _details_line: Label
var _note: Label
var _name_edit: LineEdit
var _email_edit: LineEdit
var _thanks_line: Label
var _details_box: VBoxContainer
var _age_box: VBoxContainer
var _age_buttons: Array[Button] = []
var _kid_line: Label
var _contact_box: VBoxContainer
## The saved age answer: "under13", "13to15", "16plus", or "" when the
## player has not answered (the sheet then asks).
var age_bracket := ""
var _send: Button
var _actions: HBoxContainer
var _busy := false
## True once the player flips the switch: from then on their choice
## stands, whatever kind they pick.
var _details_chosen := false


## With the keyboard up the sheet gives up room: the intro and the device
## details (set before typing) go, and the message field gets shorter, so the
## title, the field and Send all fit above the keyboard. The lobby sets it.
var compact := false:
	set(v):
		if compact == v:
			return
		compact = v
		if _intro != null:
			_intro.visible = not v
			_details_box.visible = not v
			_age_box.visible = not v and age_bracket.is_empty()
			_edit.custom_minimum_size.y = _px(72 if v else 108)

func _px(dp: float) -> int:
	return int(round(dp * s))


func _ready() -> void:
	add_theme_constant_override("separation", _px(12))
	_build_form()
	_build_thanks()
	_pick_kind(0)


func _build_form() -> void:
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", _px(10))
	add_child(_form)
	_intro = UiTheme.body("Anything you want to tell us, please feel free, and we will answer as soon as we can 😊", _px(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form.add_child(_intro)

	_kinds = TabStrip.new()
	_kinds.pill_color = UiTheme.CREAM
	_kinds.setup(KINDS, s)
	_kinds.tab_selected.connect(_pick_kind)
	_form.add_child(_kinds)

	_edit = TextEdit.new()
	_edit.custom_minimum_size = Vector2(0, _px(108))
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.add_theme_font_size_override("font_size", _px(UiTheme.TYPE_BODY))
	_edit.add_theme_font_override("font", UiTheme.body_font())
	_edit.text_changed.connect(_on_text_changed)
	_form.add_child(SlotBox.frame_for(_edit))

	# The count, only near the limit, right under the field.
	_count = UiTheme.body("", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.visible = false
	_form.add_child(_count)

	# Name and email, both optional: how the team answers. Only for players
	# 13 or older (D4, COPPA): until the app knows the age it asks the same
	# neutral question as Designer, and a younger player gets one kind line
	# instead of the fields.
	_age_box = VBoxContainer.new()
	_age_box.add_theme_constant_override("separation", _px(6))
	_age_box.visible = false
	_form.add_child(_age_box)
	var ask := UiTheme.body("Want an answer by email? First, how old are you?", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_age_box.add_child(ask)
	var ages := HBoxContainer.new()
	ages.add_theme_constant_override("separation", _px(8))
	_age_box.add_child(ages)
	for answer in AGE_ANSWERS:
		# Quiet cream buttons: an answer, not the sheet's main action.
		var b := UiTheme.button(answer[0], _px(UiTheme.TYPE_LABEL), _px(44), "ghost")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_age_buttons.append(b)
		b.pressed.connect(_on_age.bind(answer[1]))
		ages.add_child(b)

	_kid_line = UiTheme.body("We don't ask kids under 13 for a name or email. If you'd like an answer, ask a grown-up to write to us.", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	_kid_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kid_line.visible = false
	_form.add_child(_kid_line)

	_contact_box = VBoxContainer.new()
	_contact_box.add_theme_constant_override("separation", _px(10))
	_contact_box.visible = false
	_form.add_child(_contact_box)
	# Placeholders say what each field is, so they need no labels above them.
	_name_edit = _field("Your name (optional)", FeedbackApi.NAME_MAX, LineEdit.KEYBOARD_TYPE_DEFAULT)
	_email_edit = _field("Email, so we can answer (optional)", FeedbackApi.EMAIL_MAX, LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS)
	_email_edit.text_changed.connect(func(_t: String) -> void: _note.visible = false)
	# The keyboard's Next / Done key: name moves on to email, email sends.
	_name_edit.text_submitted.connect(func(_t: String) -> void: _email_edit.grab_focus())
	_email_edit.text_submitted.connect(func(_t: String) -> void:
		if not _send.disabled:
			_on_send())
	# WHY body, not caption: captions are spaced capitals for section names,
	# too hard to read as a sentence.
	var privacy := UiTheme.body("We use your email only to answer you.", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contact_box.add_child(privacy)
	var keep_out := UiTheme.body("Please keep phone numbers and addresses out of the message.", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	keep_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form.add_child(keep_out)

	var details := VBoxContainer.new()
	_details_box = details
	details.add_theme_constant_override("separation", _px(2))
	_form.add_child(details)
	_details_switch = CheckButton.new()
	_details_switch.text = "Add device details"
	_details_switch.custom_minimum_size = Vector2(0, _px(44))
	_details_switch.add_theme_font_size_override("font_size", _px(UiTheme.TYPE_LABEL))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_details_switch.add_theme_color_override(key, UiTheme.OUTLINE)
	_details_switch.toggled.connect(func(_on: bool) -> void:
		_details_chosen = true
		_show_details())
	details.add_child(_details_switch)
	_details_line = UiTheme.body(FeedbackApi.describe(FeedbackApi.device_details()), _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	_details_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_details_line)

	_note = UiTheme.body("", _px(UiTheme.TYPE_LABEL), Companies.ALERT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	_form.add_child(_note)

	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", _px(10))
	_form.add_child(_actions)
	var close := UiTheme.button("Close", _px(14), _px(48), "ghost")
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(func() -> void: closed.emit())
	_actions.add_child(close)
	_send = UiTheme.button("Send", _px(14), _px(48), "primary")
	_send.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_send.pressed.connect(_on_send)
	_actions.add_child(_send)
	# The lobby keeps the buttons above the on-screen keyboard with the field.
	for field in [_edit, _name_edit, _email_edit]:
		field.set_meta(NamePrompt.KEEP_IN_VIEW, _actions)
	_refresh_send()


func _field(hint: String, max_length: int, keyboard: LineEdit.VirtualKeyboardType) -> LineEdit:
	var f := LineEdit.new()
	SlotBox.attach(f)
	f.placeholder_text = hint
	f.max_length = max_length
	f.virtual_keyboard_type = keyboard
	f.custom_minimum_size = Vector2(0, _px(44))
	f.add_theme_font_size_override("font_size", _px(UiTheme.TYPE_BODY))
	f.add_theme_font_override("font", UiTheme.body_font())
	_contact_box.add_child(f)
	return f


func _build_thanks() -> void:
	_thanks = VBoxContainer.new()
	_thanks.add_theme_constant_override("separation", _px(10))
	_thanks.visible = false
	add_child(_thanks)
	_thanks.add_child(UiTheme.label("Thank you!", _px(UiTheme.TYPE_TITLE), UiTheme.OUTLINE, true))
	_thanks_line = UiTheme.body("", _px(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	_thanks_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_thanks.add_child(_thanks_line)
	var done := UiTheme.button("Done", _px(14), _px(48), "primary")
	done.pressed.connect(func() -> void: closed.emit())
	_thanks.add_child(done)


## Back to the form (after a thank-you), keeping any unsent draft.
func reset_view() -> void:
	_thanks.visible = false
	_form.visible = true
	_note.visible = false
	_load_age()


## Asks the server for the saved age answer on every open, so a new
## account or a younger answer given in Designer is never missed; the last
## answer stands only while offline.
func _load_age() -> void:
	_show_age()
	if not Net.is_connected_to_server():
		return
	var asked_with := age_bracket
	var state: Dictionary = await DesignerApi.state()
	# WHY the check: the player may have answered while this was in flight.
	if not state.is_empty() and age_bracket == asked_with:
		age_bracket = String(state.get("ageBracket", ""))
	_show_age()


## Shows the age question, the kind line or the contact fields.
func _show_age() -> void:
	_age_box.visible = age_bracket.is_empty() and not compact
	_kid_line.visible = age_bracket == "under13"
	_contact_box.visible = not age_bracket.is_empty() and age_bracket != "under13"
	if not _contact_box.visible:
		_name_edit.text = ""
		_email_edit.text = ""


func _on_age(bracket: String) -> void:
	if not Net.is_connected_to_server():
		_note.text = FeedbackApi.OFFLINE
		_note.visible = true
		return
	for b in _age_buttons:
		b.disabled = true
	var res: Dictionary = await DesignerApi.set_age(bracket)
	if res.is_empty():
		# The server keeps the first answer and refuses an older one later:
		# take what it has saved instead of asking again.
		var state: Dictionary = await DesignerApi.state()
		age_bracket = String(state.get("ageBracket", ""))
		if age_bracket.is_empty():
			_note.text = AGE_FAILED
			_note.visible = true
	else:
		age_bracket = String(res.get("ageBracket", bracket))
	for b in _age_buttons:
		b.disabled = false
	_show_age()


func category() -> String:
	return FeedbackApi.CATEGORIES[_kinds.current]


func _pick_kind(i: int) -> void:
	_kinds.select(i, is_inside_tree())
	_edit.placeholder_text = KINDS[i]["prompt"]
	# Details help with a bug; for an idea they are noise. The player's own
	# choice wins once they have made one.
	if not _details_chosen:
		_details_switch.set_pressed_no_signal(FeedbackApi.CATEGORIES[i] == "bug")
	_show_details()


func _show_details() -> void:
	_details_line.modulate.a = 1.0 if _details_switch.button_pressed else 0.7


func _on_text_changed() -> void:
	var over := _edit.text.length() - FeedbackApi.MAX_LENGTH
	if over > 0:
		# WHY cut just before the caret: that is what was just typed or
		# pasted; cutting the end would drop the player's own later words.
		var at := _caret_index()
		var cut_from := maxi(0, at - over)
		_edit.text = _edit.text.left(cut_from) + _edit.text.substr(at)
		_edit.text = _edit.text.left(FeedbackApi.MAX_LENGTH)
		_set_caret_index(cut_from)
	var n := _edit.text.length()
	_count.text = "%d / %d" % [n, FeedbackApi.MAX_LENGTH] if n >= COUNT_FROM else ""
	_count.visible = n >= COUNT_FROM
	_note.visible = false
	_refresh_send()


## The caret as an index into the whole text.
func _caret_index() -> int:
	var at := 0
	for line in _edit.get_caret_line():
		at += _edit.get_line(line).length() + 1
	return at + _edit.get_caret_column()


func _set_caret_index(at: int) -> void:
	var line := 0
	while line < _edit.get_line_count() - 1 and at > _edit.get_line(line).length():
		at -= _edit.get_line(line).length() + 1
		line += 1
	_edit.set_caret_line(line)
	_edit.set_caret_column(at)


func _refresh_send() -> void:
	_send.disabled = _busy or not FeedbackApi.problem(_edit.text).is_empty()


func _on_send() -> void:
	if _busy:
		return
	_busy = true
	_send.text = "Sending…"
	_refresh_send()
	var with_email := not _email_edit.text.strip_edges().is_empty()
	var problem: String = await FeedbackApi.send(category(), _edit.text, _details_switch.button_pressed, _name_edit.text, _email_edit.text)
	_busy = false
	_send.text = "Send"
	_refresh_send()
	if not problem.is_empty():
		_note.text = problem
		_note.visible = true
		return
	_edit.text = ""
	_count.text = ""
	_count.visible = false
	_details_chosen = false
	_pick_kind(0)
	_refresh_send()
	_thanks_line.text = THANKS_DROPPED if FeedbackApi.contact_dropped else (THANKS_KID if age_bracket == "under13" else (THANKS_EMAIL if with_email else THANKS_NO_EMAIL))
	_form.visible = false
	_thanks.visible = true
	# A short fade so the swap reads as one sheet changing, not a jump.
	if not UiTheme.reduce_motion():
		_thanks.modulate.a = 0.0
		create_tween().tween_property(_thanks, "modulate:a", 1.0, 0.15)
