extends SceneTree
## Headless smoke test: instantiate both scenes and render a fake view.
## Run: godot --headless --path client --script res://tests/smoke.gd


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var table_scene: PackedScene = load("res://scenes/table.tscn")
	if main_scene == null or table_scene == null:
		push_error("scenes failed to load")
		quit(1)
		return

	var table = table_scene.instantiate()
	root.add_child(table)
	await process_frame
	var fake_view := {
		"you": 0,
		"seats": [
			{"id": "a", "name": "You", "isBot": false, "connected": true, "handCount": 3,
			 "hand": [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}],
			 "portfolio": [{"id": 9, "company": 5}], "bronze": 9, "gold": 0, "tokens": [5.0]},
			{"id": "b", "name": "Broker Bo", "isBot": true, "connected": false, "handCount": 3,
			 "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "c", "name": "Analyst Avi", "isBot": true, "connected": false, "handCount": 3,
			 "portfolio": [{"id": 7, "company": 2}], "bronze": 11, "gold": 0, "tokens": [2.0]},
		],
		"market": [{"card": {"id": 20, "company": 1}, "coins": 2}, {"card": {"id": 21, "company": 5}, "coins": 0}],
		"supplyCount": 20, "removedCount": 5, "active": 0, "phase": "take", "turn": 4,
		"tookCompany": null, "tokens": [null, null, 2, null, null, 0], "seq": 6, "deadline": 0,
		"drawCost": 1,
		"legal": [{"type": "take_supply"}, {"type": "take_market", "cardId": 20}],
		"result": null,
	}
	table._on_view(fake_view)
	await process_frame
	if table._market_row.get_child_count() != 2:
		push_error("expected 2 market cards, got %d" % table._market_row.get_child_count())
		failures += 1
	if table._hand_cards.size() != 3:
		push_error("expected 3 hand cards, got %d" % table._hand_cards.size())
		failures += 1
	if table._seat_views.filter(func(sv): return sv.visible).size() != 3:
		push_error("expected 3 visible seat views")
		failures += 1
	# Opponents' kept shares lie on the felt, with a regulator chip on the
	# company whose token the holder has (Avi: one share of 2, token 2).
	var pfs: Array = table._board.portfolios
	if pfs.size() != 2 or not pfs.any(func(pf): return pf["stacks"] == [[2, 1, true]]):
		push_error("expected each opponent's shares on the felt with Avi's chip on company 2, got %s" % [pfs])
		failures += 1
	if table._draw_button.disabled:
		push_error("draw button should be enabled on my take step")
		failures += 1
	# A view that arrives while Draw is held must not lose the tap.
	var held := []
	var on_hidden := func() -> void: held.append("hidden")
	table._draw_button.hidden.connect(on_hidden)
	table._on_view(fake_view.duplicate(true))
	table._draw_button.hidden.disconnect(on_hidden)
	if not held.is_empty() or not table._draw_button.visible:
		push_error("a repeated view should leave the Draw button alone")
		failures += 1
	var market_cards: Array = table._market_row.get_children()
	if market_cards.size() == 2 and (market_cards[0].disabled or not market_cards[1].disabled):
		push_error("market selectability wrong: token-held company 5 must be disabled")
		failures += 1

	# Play step: only non-taken company may go to the market.
	fake_view["phase"] = "play"
	fake_view["tookCompany"] = 5
	fake_view["drawCost"] = null
	fake_view["legal"] = [
		{"type": "play_portfolio", "cardId": 1}, {"type": "play_portfolio", "cardId": 2}, {"type": "play_portfolio", "cardId": 3},
		{"type": "play_market", "cardId": 1}, {"type": "play_market", "cardId": 2},
	]
	table._on_view(fake_view)
	await process_frame
	if table._keep_button.visible:
		push_error("keep/sell buttons must stay hidden until a card is selected")
		failures += 1
	table._on_hand_card_pressed(3)  # company 5, the company just taken
	await process_frame
	if not table._keep_button.visible or table._keep_button.disabled:
		push_error("keep must be offered for the selected card")
		failures += 1
	if not table._sell_button.disabled:
		push_error("card of the company just taken must not be sellable to the market")
		failures += 1
	table._on_hand_card_pressed(1)
	await process_frame
	if table._sell_button.disabled:
		push_error("a different company must be sellable")
		failures += 1

	# Dividend day renders the result panel.
	fake_view["phase"] = "ended"
	fake_view["legal"] = []
	fake_view["result"] = {
		"companies": [{"company": 5, "majority": 0, "payments": [{"from": 1, "to": 0, "coins": 2}]}, {"company": 2, "majority": null, "payments": []}],
		"scores": [{"seat": 0, "bronze": 9, "gold": 2, "score": 15, "rank": 1}, {"seat": 1, "bronze": 8, "gold": 0, "score": 8, "rank": 3}, {"seat": 2, "bronze": 11, "gold": 0, "score": 11, "rank": 2}],
	}
	table._on_view(fake_view)
	await process_frame
	if not table._result_backdrop.visible or not table._result_label.text.contains("you collect 2"):
		push_error("result panel should show the dividend breakdown")
		failures += 1

	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame

	failures += await _coach_checks()
	failures += await _social_checks()
	failures += await _touch_checks()
	failures += await _help_checks()
	failures += await _feedback_checks()
	failures += await _forced_turn_checks()
	failures += await _hand_fit_checks()
	failures += await _get_ready_checks()
	failures += await _forfeit_checks()
	failures += await _earnings_checks()
	failures += await _peek_checks()
	failures += await _draw_landing_checks()
	failures += await _play_leaves_hand_checks()
	failures += await _market_take_checks()
	failures += await _friends_checks()
	failures += _swag_checks()
	failures += await _quests_checks()
	failures += await _account_checks()
	failures += await _send_feedback_checks()
	failures += await _shop_checks()
	failures += await _designer_checks()
	failures += await _plus_checks()
	failures += await _club_checks()
	failures += await _watch_checks()
	failures += await _profile_checks()
	failures += await _name_step_checks()

	if failures == 0:
		print("SMOKE OK")
	else:
		print("SMOKE FAILED: %d" % failures)
	quit(failures)


## Coach: steps fire once each, in the right situations, and skip disables it.
func _coach_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	table.enable_coach()
	await process_frame
	var shown: Array = []
	table.coach.step_shown.connect(func(id: String) -> void: shown.append(id))

	var v := {
		"you": 0,
		"seats": [
			{"id": "a", "name": "You", "isBot": false, "connected": true, "handCount": 3,
			 "hand": [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}],
			 "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "b", "name": "Broker Bo", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "c", "name": "Analyst Avi", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 31, "removedCount": 5, "active": 0, "phase": "take", "turn": 1,
		"tookCompany": null, "tokens": [null, null, null, null, null, null], "seq": 0, "deadline": 0,
		"drawCost": 0, "legal": [{"type": "take_supply"}], "result": null,
	}
	table._on_view(v)
	await process_frame
	if shown != ["welcome"]:
		push_error("coach should open with welcome, got %s" % [shown])
		failures += 1
	if not table.coach.visible:
		push_error("coach card should be visible")
		failures += 1
	table.coach._on_got_it()
	await process_frame
	if shown != ["welcome", "first_take"]:
		push_error("first_take should follow welcome on an empty market, got %s" % [shown])
		failures += 1
	table.coach._on_got_it()

	# Play step.
	v["phase"] = "play"
	v["tookCompany"] = 5
	v["drawCost"] = null
	v["legal"] = [{"type": "play_portfolio", "cardId": 1}, {"type": "play_market", "cardId": 1}]
	table._on_view(v)
	await process_frame
	if shown.back() != "first_play":
		push_error("first_play should fire on the first play step, got %s" % [shown])
		failures += 1
	table.coach._on_got_it()

	# A bot pays coins onto the market, and a token moves. Steps queue and show one at a time.
	table._on_events(2, [{"type": "took_supply", "seat": 1, "cost": 1}, {"type": "token_moved", "company": 2, "from": null, "to": 1}])
	await process_frame
	if not table.coach.seen.has("bot_paid") or not table.coach.seen.has("token_first"):
		push_error("bot_paid and token_first should fire from events, seen %s" % [table.coach.seen.keys()])
		failures += 1
	if shown.back() != "bot_paid" or not table.coach._body.text.contains("Broker Bo"):
		push_error("bot_paid should show first and name the bot")
		failures += 1
	table.coach._on_got_it()
	await process_frame
	if shown.back() != "token_first" or not table.coach._body.text.contains("Tidewater Freight"):
		push_error("token_first should follow and name the company, got %s" % [shown])
		failures += 1
	table.coach._on_got_it()

	# My take step with coins in the market and a token of mine blocking a share.
	v["phase"] = "take"
	v["active"] = 0
	v["market"] = [{"card": {"id": 20, "company": 1}, "coins": 2}, {"card": {"id": 21, "company": 5}, "coins": 0}]
	# Floats, as JSON delivers them from the server.
	v["seats"][0]["tokens"] = [5.0]
	v["supplyCount"] = 2
	v["legal"] = [{"type": "take_supply"}, {"type": "take_market", "cardId": 20}]
	table._on_view(v)
	# Queued events animate before the view renders; wait for that to finish.
	for i in 120:
		await process_frame
		if not table._animating and not table._pending_events.size():
			break
	await process_frame
	var held := {"portfolio": [{"id": 30, "company": 5}], "tokens": [5.0]}
	if not table._stacks_of(held).has([5, 1, true]):
		push_error("a float token from JSON should mark its stack: %s" % [table._stacks_of(held)])
		failures += 1
	for id in ["endgame_near", "token_blocks", "take_with_coins"]:
		if not table.coach.seen.has(id):
			push_error("%s should fire, seen %s" % [id, table.coach.seen.keys()])
			failures += 1
	while table.coach.visible:
		table.coach._on_got_it()
		await process_frame
	# Same view again must not re-fire anything.
	var count_before := shown.size()
	table._on_view(v)
	await process_frame
	if shown.size() != count_before or table.coach.visible:
		push_error("steps must fire only once")
		failures += 1

	# Skip disables everything, including dividend day.
	table.coach._on_skip()
	v["phase"] = "ended"
	v["legal"] = []
	v["result"] = {"companies": [], "scores": []}
	table._on_view(v)
	await process_frame
	if shown.has("dividend") or table.coach.visible:
		push_error("skip should silence the coach")
		failures += 1
	table.queue_free()
	return failures


## Emotes render as bubbles unless the sender is muted; the profile card applies progress.
func _social_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := {
		"you": 0,
		"seats": [
			{"id": "me", "name": "You", "isBot": false, "connected": true, "handCount": 3, "hand": [], "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "u-bo", "name": "Bo", "isBot": false, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:0", "name": "Analyst Avi", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 20, "removedCount": 5, "active": 1, "phase": "take", "turn": 2,
		"tookCompany": null, "tokens": [null, null, null, null, null, null], "seq": 3, "deadline": 0, "drawCost": null, "legal": [], "result": null,
	}
	table._on_view(v)
	await process_frame
	var before: int = table._fx_layer.get_child_count()
	table._on_emote_shown(1, "wave")
	await process_frame
	if table._fx_layer.get_child_count() != before + 1:
		push_error("an emote should add a bubble")
		failures += 1
	if table._emote_bar.visible:
		push_error("emote bar starts hidden")
		failures += 1
	table._toggle_emote_bar()
	if not table._emote_bar.visible or table._emote_bar.find_children("*", "Button", true, false).size() != Protocol.EMOTES.size():
		push_error("emote bar should list every preset")
		failures += 1
	table._toggle_emote_bar()
	var net: Node = root.get_node("Net")
	net.mute_player("u-bo", true)
	var count: int = table._fx_layer.get_child_count()
	table._on_emote_shown(1, "laugh")
	await process_frame
	if table._fx_layer.get_child_count() != count:
		push_error("muted players must not show bubbles")
		failures += 1
	net.mute_player("u-bo", false)
	table._on_emote_shown(2, "nonsense")
	await process_frame
	if table._fx_layer.get_child_count() != count:
		push_error("unknown emote ids are ignored")
		failures += 1
	table.queue_free()

	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._apply_progress({"xp": 120, "level": 2, "gamesPlayed": 3, "wins": 1, "streak": 4}, true)
	if not main._profile_label.text.contains("Level 2") or main._daily_button.disabled:
		push_error("profile card should show level and enable the daily bonus")
		failures += 1
	if main._xp_bar.min_value != 50 or main._xp_bar.max_value != 200 or main._xp_bar.value != 120:
		push_error("xp bar bounds wrong: %s %s %s" % [main._xp_bar.min_value, main._xp_bar.max_value, main._xp_bar.value])
		failures += 1
	main.queue_free()
	return failures


## Every button is at least 48 px in both directions (phone touch target),
## a tap on the seat's timer arc opens the seat menu, mutes survive a
## restart, and blocked players stay hidden.
func _touch_checks() -> int:
	var failures := 0
	# Headless windows default to 64x64; input outside the window is dropped.
	root.size = Vector2i(720, 1280)
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := {
		"you": 0,
		"seats": [
			{"id": "me", "name": "You", "isBot": false, "connected": true, "handCount": 3,
			 "hand": [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}], "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "u-bo", "name": "Bo", "isBot": false, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 2, "tokens": []},
			{"id": "u-cy", "name": "Cy", "isBot": false, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 20, "removedCount": 5, "active": 1, "phase": "take", "turn": 2,
		"tookCompany": null, "tokens": [null, null, null, null, null, null], "seq": 3,
		"deadline": Time.get_unix_time_from_system() * 1000.0 + 20000.0, "drawCost": null, "legal": [], "result": null,
	}
	table._on_view(v)
	table._toggle_emote_bar()
	await process_frame
	await process_frame
	failures += _check_button_sizes(table, "table")
	table._toggle_emote_bar()

	# Tap the left edge of the timer arc around Bo's avatar (radius 29 px).
	var bo_view = null
	for sv in table._seat_views:
		if sv.visible and sv.seat_index == 1:
			bo_view = sv
	if bo_view == null:
		push_error("Bo's seat view should be visible")
		return failures + 1
	var at: Vector2 = bo_view.get_global_transform_with_canvas() * Vector2(34 - 29, SeatView.H / 2.0)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		root.push_input(ev)
		await process_frame
	if table._seat_menu_target != 1:
		push_error("a tap on the timer arc should open the seat menu for seat 1, got %d" % table._seat_menu_target)
		failures += 1
	var menu: PopupMenu = table._seat_menu
	if menu.get_item_text(0) != "Bo" or menu.get_item_text(1) != "16 capital" or not menu.is_item_disabled(0) or not menu.is_item_disabled(1):
		push_error("The seat menu should identify Bo and count both coin types in its non-action heading")
		failures += 1
	table._seat_menu.hide()

	# Mutes are saved and reloaded; blocks hide emotes and lock the menu.
	var net: Node = root.get_node("Net")
	net.mute_player("u-cy", true)
	net.muted.clear()
	net._load_settings()
	if not net.is_muted("u-cy"):
		push_error("a mute should survive a restart")
		failures += 1
	net.mute_player("u-cy", false)
	net.blocked["u-bo"] = true
	var count: int = table._fx_layer.get_child_count()
	table._on_emote_shown(1, "wave")
	await process_frame
	if table._fx_layer.get_child_count() != count:
		push_error("blocked players must not show bubbles")
		failures += 1
	table._on_seat_pressed(1, Vector2(100, 100))
	var block_index: int = table._seat_menu.get_item_index(2)
	if not table._seat_menu.is_item_disabled(block_index) or table._seat_menu.get_item_text(block_index) != "Blocked":
		push_error("the seat menu should show a blocked player as Blocked")
		failures += 1
	table._seat_menu.hide()
	net.blocked.erase("u-bo")
	table.queue_free()

	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	failures += _check_button_sizes(main, "lobby")
	main.queue_free()
	return failures


func _check_button_sizes(scene: Node, where: String) -> int:
	var failures := 0
	for b in scene.find_children("*", "Button", true, false):
		if b is CardView or not b.is_visible_in_tree():
			continue
		if b.size.x < 48 or b.size.y < 48:
			push_error("%s button '%s' is %s, under the 48 px touch target" % [where, b.text, b.size])
			failures += 1
	return failures


## A press at `from`, a drag of `dx` px and a release, as the help sheet sees them.
func _swipe(help: HelpScreen, from: Vector2, dx: float) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from
	help._input(down)
	for k in [0.25, 0.5, 1.0]:
		var move := InputEventMouseMotion.new()
		move.position = from + Vector2(dx * k, 0)
		help._input(move)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = from + Vector2(dx, 0)
	help._input(up)


## Server field parsing, and the rules / help overlay from the lobby and table.
func _help_checks() -> int:
	var failures := 0
	var cases := {
		"127.0.0.1": ["http", "127.0.0.1", 7350],
		" 192.168.1.20:7351 ": ["http", "192.168.1.20", 7351],
		"https://play.example.com": ["https", "play.example.com", 443],
		"HTTPS://play.example.com:8443/": ["https", "play.example.com", 8443],
		"http://10.0.0.5": ["http", "10.0.0.5", 80],
		"": ["http", "127.0.0.1", 7350],
	}
	var net: Node = root.get_node("Net")
	for text in cases:
		var a: Dictionary = net.parse_address(text)
		var want: Array = cases[text]
		if [a["scheme"], a["host"], a["port"]] != want:
			push_error("parse_address(%s) = %s, want %s" % [text, a, want])
			failures += 1
	var saved := [net.scheme, net.host, net.port]
	for text in ["127.0.0.1", "https://play.example.com", "http://10.0.0.5:8080"]:
		net.set_server_address(text)
		if net.server_address() != text:
			push_error("server_address should round-trip %s, got %s" % [text, net.server_address()])
			failures += 1
	net.scheme = saved[0]
	net.host = saved[1]
	net.port = saved[2]

	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._on_help()
	await process_frame
	await process_frame
	var helps: Array = main.find_children("*", "HelpScreen", true, false)
	if helps.size() != 1:
		push_error("Rules and help should open one help screen, got %d" % helps.size())
		return failures + 1
	var help: HelpScreen = helps[0]
	await process_frame
	if help.tab_count() != help.pages.size() or help.tabs.tab_count() != help.tab_count():
		push_error("help should have one page per tab")
		failures += 1
	if help.current != 0 or not help.pages[0].visible:
		push_error("help opens on its first page")
		failures += 1
	# Every rule, on some page, with every page fitting a 720x1280 phone.
	var text := ""
	for i in help.tab_count():
		help.select_tab(i, false)
		await process_frame
		await process_frame
		if help.pages.filter(func(p: Control) -> bool: return p.visible).size() != 1 or not help.pages[i].visible:
			push_error("help tab %d should show exactly its own page" % i)
			failures += 1
		var page: ScrollContainer = help.pages[i]
		var content: Control = page.get_child(0)
		if content.size.y > page.size.y + 1.0:
			push_error("help page %s scrolls on a 720x1280 phone (%.0f > %.0f)" % [HelpScreen.PAGES[i]["tab"], content.size.y, page.size.y])
			failures += 1
		if not help._next_button.visible or (help._next_button.text == "Done") != (i == help.tab_count() - 1):
			push_error("the footer keeps Next, reading Done only on the last page (page %d: %s)" % [i, help._next_button.text])
			failures += 1
		failures += _check_button_sizes(help, "help page %d" % i)
	for l in help.find_children("*", "Label", true, false):
		text += l.text + "\n"
	for r in help.find_children("*", "RichTextLabel", true, false):
		text += r.get_parsed_text() + "\n"
	for page in HelpScreen.PAGES:
		for section in page["sections"] + page.get("after", []):
			if section.has("title") and not text.contains(section["title"]):
				push_error("help is missing section %s" % section["title"])
				failures += 1
			if not text.contains(String(section["body"]).replace("**", "")):
				push_error("help is missing the text of %s" % section.get("title", page["title"]))
				failures += 1
	if text.contains("**"):
		push_error("help shows raw ** markup")
		failures += 1
	var shown: Array = []
	for card in help.pages[HelpScreen.Tab.GOAL].find_children("*", "CardView", true, false):
		shown.append(card.company)
	shown.sort()
	if shown != [0, 1, 2, 3, 4, 5]:
		push_error("the Goal page should show one share of each company, got %s" % [shown])
		failures += 1
	if help._email_button.visible == AppInfo.SUPPORT_EMAIL.is_empty() or help._privacy_button.visible == AppInfo.PRIVACY_URL.is_empty():
		push_error("contact buttons should show exactly when AppInfo is filled in")
		failures += 1
	# Next walks forward; a sideways swipe on the page turns it either way.
	help.select_tab(0, false)
	help._next_button.pressed.emit()
	if help.current != 1 or help.tabs.current != 1:
		push_error("Next should go to the second page, at %d" % help.current)
		failures += 1
	# Swipes: [start, travel, page it should land on]. A drag on the tabs
	# never turns the page, and the last page does not turn past itself.
	var mid := help._page_holder.get_global_rect().get_center()
	var on_tabs := help.tabs.get_global_rect().get_center()
	for step in [[mid, -200.0, 2], [mid, 200.0, 1], [mid, 30.0, 1], [on_tabs, -200.0, 1]]:
		_swipe(help, step[0], step[1])
		if help.current != step[2]:
			push_error("a %+.0f px swipe should land on page %d, at %d" % [step[1], step[2], help.current])
			failures += 1
	# A second drag while the first page turn is still sliding: only the
	# page under the finger is on screen.
	help.select_tab(0, false)
	_swipe(help, mid, -200.0)
	var again := InputEventMouseButton.new()
	again.button_index = MOUSE_BUTTON_LEFT
	again.pressed = true
	again.position = mid
	help._input(again)
	var pull := InputEventMouseMotion.new()
	pull.position = mid + Vector2(-60, 0)
	help._input(pull)
	if help.pages.filter(func(p: Control) -> bool: return p.visible).size() != 1:
		push_error("a drag during a page slide should leave only the current page showing")
		failures += 1
	var let_go := InputEventMouseButton.new()
	let_go.button_index = MOUSE_BUTTON_LEFT
	let_go.pressed = false
	let_go.position = mid + Vector2(-60, 0)
	help._input(let_go)
	help.select_tab(help.tab_count() - 1, false)
	_swipe(help, mid, -200.0)
	await create_timer(HelpScreen.SLIDE + 0.05).timeout
	if help.current != help.tab_count() - 1 or absf(help.pages[help.current].offset_left) > 1.0:
		push_error("swiping past the last page should stay there and spring back")
		failures += 1
	# A real tap on a tab, through the strip's own input.
	for want in [3, 0]:
		var at := help.tabs.tab_rect(want).get_center()
		for pressed in [true, false]:
			var tap := InputEventMouseButton.new()
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.pressed = pressed
			tap.position = at
			help.tabs._gui_input(tap)
		if help.current != want or not help.pages[want].visible:
			push_error("tapping tab %d should show its page, at %d" % [want, help.current])
			failures += 1
	# A tap that lets go below the strip picks nothing, like a button.
	var before_tap := help.current
	var tab_at := help.tabs.tab_rect(5).get_center()
	for pressed in [true, false]:
		var off := InputEventMouseButton.new()
		off.button_index = MOUSE_BUTTON_LEFT
		off.pressed = pressed
		off.position = tab_at if pressed else tab_at + Vector2(0, 400)
		help.tabs._gui_input(off)
	if help.current != before_tap:
		push_error("letting go off the tab strip should not pick a tab")
		failures += 1
	# A swipe that starts on the Sound switch turns the page and leaves Sound alone.
	help.select_tab(HelpScreen.Tab.SETTINGS, false)
	await process_frame
	await process_frame
	var sound_was: bool = Sfx.sound_on
	var on_switch := help._sound_button.get_global_rect()
	var from := on_switch.position + Vector2(8, on_switch.size.y / 2.0)
	var events: Array[InputEvent] = []
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from
	events.append(press)
	for k in [0.3, 0.6, 1.0]:
		var drag := InputEventMouseMotion.new()
		drag.position = from + Vector2(110 * k, 0)
		events.append(drag)
	var lift := InputEventMouseButton.new()
	lift.button_index = MOUSE_BUTTON_LEFT
	lift.pressed = false
	lift.position = from + Vector2(110, 0)
	events.append(lift)
	for e in events:
		root.push_input(e)
		await process_frame
	if Sfx.sound_on != sound_was or help.current != HelpScreen.Tab.SCORING:
		push_error("a swipe from the Sound switch should turn the page without toggling it (sound %s, page %d)" % [Sfx.sound_on, help.current])
		failures += 1
	Sfx.sound_on = sound_was
	Sfx.save_settings()
	# The settings page's switches flip and save.
	var sound_before: bool = Sfx.sound_on
	help._sound_button.pressed.emit()
	if Sfx.sound_on == sound_before or help._sound_button.text != ("On" if Sfx.sound_on else "Off"):
		push_error("the sound switch should flip and show its state")
		failures += 1
	help._sound_button.pressed.emit()
	help.close_help()
	await create_timer(0.6).timeout
	if main.find_children("*", "HelpScreen", true, false).size() != 0:
		push_error("Close should remove the help screen")
		failures += 1
	# The table's "?" opens the rules on the turn page.
	var at_table := Control.new()
	root.add_child(at_table)
	var opened := HelpScreen.open_over(at_table, HelpScreen.Tab.TURN)
	await process_frame
	if opened.current != HelpScreen.Tab.TURN or not opened.pages[HelpScreen.Tab.TURN].visible:
		push_error("open_over should start on the asked tab")
		failures += 1
	at_table.queue_free()
	main.queue_free()
	return failures


## Sounds exist, the turn chime plays once per turn, the rim glows and ticks
## only on your own step under five seconds, events make sounds, and the
## help screen toggles sound.
func _feedback_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	for sound_name in Sfx.NAMES:
		# The cut scenes' sounds are made when first asked for.
		Sfx.prepare(sound_name)
		var entry = Sfx._streams.get(sound_name, [])
		var takes: Array = entry if entry is Array else [entry]
		if takes.is_empty() or takes.any(func(st): return not st is AudioStreamWAV or st.data.size() < 200):
			push_error("sound %s should be synthesised" % sound_name)
			failures += 1
	# Card sounds come in takes, and the same take never plays twice running.
	for sound_name in ["deal", "place", "coin"]:
		var last: AudioStream = null
		var seen := {}
		for k in 30:
			var st: AudioStream = table.sfx._take(sound_name)
			if st == last:
				push_error("%s played the same take twice in a row" % sound_name)
				failures += 1
				break
			last = st
			seen[st] = true
		if seen.size() < 3:
			push_error("%s should rotate through all its takes, saw %d" % [sound_name, seen.size()])
			failures += 1
	var now := Time.get_unix_time_from_system() * 1000.0
	var v := {
		"you": 0,
		"seats": [
			{"id": "me", "name": "You", "isBot": false, "connected": true, "handCount": 3,
			 "hand": [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}], "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:0", "name": "Ivy", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:1", "name": "Avi", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [{"card": {"id": 20, "company": 1}, "coins": 0}], "supplyCount": 20, "removedCount": 5, "active": 0, "phase": "take", "turn": 4,
		"tookCompany": null, "tokens": [null, null, null, null, null, null], "seq": 9,
		"deadline": now + 20000.0, "drawCost": 1, "legal": [{"type": "take_supply"}, {"type": "take_market", "cardId": 20}], "result": null,
	}
	table._on_view(v)
	await process_frame
	if table.sfx.history.count("turn") != 1:
		push_error("your turn should chime once, history %s" % [table.sfx.history])
		failures += 1
	table._on_view(v.duplicate(true))
	await process_frame
	if table.sfx.history.count("turn") != 1:
		push_error("the same turn must not chime twice")
		failures += 1
	if table._glow.visible:
		push_error("no glow with 20 seconds left")
		failures += 1
	v["deadline"] = Time.get_unix_time_from_system() * 1000.0 + 3500.0
	table._on_view(v.duplicate(true))
	await process_frame
	await process_frame
	if not table._glow.visible or not table.sfx.history.has("tick"):
		push_error("under five seconds on my step the rim should glow and tick")
		failures += 1
	v["active"] = 1
	v["legal"] = []
	table._on_view(v.duplicate(true))
	await process_frame
	await process_frame
	if table._glow.visible:
		push_error("no glow on someone else's step")
		failures += 1

	# A bot draws (paying a coin) and plays to its portfolio.
	table.sfx.history.clear()
	table._on_events(10, [
		{"type": "took_supply", "seat": 1, "cost": 1},
		{"type": "step", "seat": 1, "phase": "play", "turn": 4},
		{"type": "played", "seat": 1, "card": {"id": 30, "company": 2}, "to": "portfolio"},
	])
	v["seq"] = 11
	table._on_view(v.duplicate(true))
	for i in 180:
		await process_frame
		if not table._animating:
			break
	for sound_name in ["coin", "deal", "place"]:
		if not table.sfx.history.has(sound_name):
			push_error("events should play %s, history %s" % [sound_name, table.sfx.history])
			failures += 1
	table.queue_free()

	var holder := Control.new()
	root.add_child(holder)
	var help := HelpScreen.open_over(holder)
	await process_frame
	var was: bool = Sfx.sound_on
	help._on_toggle_sound()
	if Sfx.sound_on == was or help._sound_button.text != ("Off" if was else "On"):
		push_error("the sound toggle should flip and relabel")
		failures += 1
	help._on_toggle_sound()
	help.close_help()
	holder.queue_free()

	# With no session the resume check must do nothing.
	root.get_node("Net").check_connection()
	return failures


## Tutorial v2: the learner's first two turns only allow the coached move.
func _forced_turn_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	table.enable_coach()
	table.coach.seen = {"welcome": true, "first_take": true, "first_play": true, "take_with_coins": true, "bot_paid": true, "endgame_near": true}
	await process_frame
	var hand := [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}, {"id": 4, "company": 5}]
	var v := {
		"you": 0,
		"seats": [
			{"id": "me", "name": "You", "isBot": false, "connected": true, "handCount": 4, "hand": hand, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:0", "name": "Ivy", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:1", "name": "Avi", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 30, "removedCount": 5, "active": 0, "phase": "play", "turn": 1,
		"tookCompany": 5, "tokens": [null, null, null, null, null, null], "seq": 1, "deadline": 0, "drawCost": null,
		"legal": [
			{"type": "play_portfolio", "cardId": 1}, {"type": "play_portfolio", "cardId": 2}, {"type": "play_portfolio", "cardId": 3}, {"type": "play_portfolio", "cardId": 4},
			{"type": "play_market", "cardId": 1}, {"type": "play_market", "cardId": 2},
		],
		"result": null,
	}
	# Turn 1, play: keep only.
	table._on_view(v)
	await process_frame
	table._on_hand_card_pressed(1)
	await process_frame
	if table._keep_button.disabled or not table._sell_button.disabled:
		push_error("turn 1 should allow Keep and not Sell")
		failures += 1
	if not table._prompt.text.begins_with("Tutorial: keep"):
		push_error("turn 1 prompt should carry the coach hint, got %s" % table._prompt.text)
		failures += 1

	# Turn 2 (turn 4 of a 3-seat game), take: only the Market share with coins.
	v["turn"] = 4
	v["phase"] = "take"
	v["tookCompany"] = null
	v["drawCost"] = 2
	v["market"] = [{"card": {"id": 20, "company": 1}, "coins": 2}, {"card": {"id": 21, "company": 2}, "coins": 0}]
	v["legal"] = [{"type": "take_supply"}, {"type": "take_market", "cardId": 20}, {"type": "take_market", "cardId": 21}]
	v["seats"][0]["hand"] = hand.slice(0, 3)
	table._on_view(v.duplicate(true))
	await process_frame
	var market: Array = table._market_row.get_children()
	if not table._draw_button.disabled or market[0].disabled or not market[1].disabled:
		push_error("turn 2 take should allow only the Market share with coins")
		failures += 1

	# Turn 2, play: sell only, and only cards that may be sold.
	v["phase"] = "play"
	v["tookCompany"] = 1
	v["drawCost"] = null
	v["seats"][0]["hand"] = hand.slice(0, 3) + [{"id": 20, "company": 1}]
	v["legal"] = [
		{"type": "play_portfolio", "cardId": 1}, {"type": "play_portfolio", "cardId": 2}, {"type": "play_portfolio", "cardId": 3}, {"type": "play_portfolio", "cardId": 20},
		{"type": "play_market", "cardId": 1}, {"type": "play_market", "cardId": 2}, {"type": "play_market", "cardId": 3},
	]
	table._on_view(v.duplicate(true))
	await process_frame
	if not table.coach.seen.has("first_sell"):
		push_error("turn 2 play should explain selling")
		failures += 1
	while table.coach.visible:
		table.coach._on_got_it()
	table._on_hand_card_pressed(20)
	if table._selected_card == 20:
		push_error("the company just taken cannot be selected when selling is forced")
		failures += 1
	table._on_hand_card_pressed(2)
	await process_frame
	if not table._keep_button.disabled or table._sell_button.disabled:
		push_error("turn 2 play should allow Sell and not Keep")
		failures += 1

	# Turn 3: free play again.
	v["turn"] = 7
	table._on_view(v.duplicate(true))
	await process_frame
	table._on_hand_card_pressed(2)
	await process_frame
	if table._keep_button.disabled or table._sell_button.disabled or table._prompt.text.begins_with("Tutorial"):
		push_error("from turn 3 every legal move is allowed")
		failures += 1

	# Skipping the tutorial lifts a restriction at once.
	v["turn"] = 1
	table._on_view(v.duplicate(true))
	await process_frame
	table.coach._on_skip()
	await process_frame
	table._on_hand_card_pressed(2)
	await process_frame
	if table._sell_button.disabled:
		push_error("skip should lift the turn 1 restriction")
		failures += 1
	if Coach.my_turn_index({"you": 1, "active": 1, "turn": 5, "phase": "take", "seats": [{}, {}, {}]}) != 2:
		push_error("seat 1's second turn in a 3-seat game is turn 5")
		failures += 1
	table.queue_free()
	return failures


## A 4-card hand (the play step) stays on screen, tilt and scale included.
func _hand_fit_checks() -> int:
	var failures := 0
	root.size = Vector2i(720, 1280)
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var hand := []
	for i in 4:
		hand.append({"id": i + 1, "company": i})
	var v := {
		"you": 0,
		"seats": [
			{"id": "me", "name": "You", "isBot": false, "connected": true, "handCount": 4, "hand": hand, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:0", "name": "Ivy", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "bot:1", "name": "Avi", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 20, "removedCount": 5, "active": 0, "phase": "play", "turn": 7,
		"tookCompany": 3, "tokens": [null, null, null, null, null, null], "seq": 5, "deadline": 0, "drawCost": null, "legal": [], "result": null,
	}
	table._on_view(v)
	await process_frame
	await process_frame
	var width: float = table.get_viewport_rect().size.x
	for cv in table._hand_cards:
		var xf: Transform2D = cv.get_global_transform()
		for corner in [Vector2.ZERO, Vector2(CardView.W, 0), Vector2(0, CardView.H), Vector2(CardView.W, CardView.H)]:
			var x: float = (xf * corner).x
			if x < 0.0 or x > width:
				push_error("hand card %d corner at x=%.0f is off screen (width %.0f)" % [cv.card_id, x, width])
				failures += 1
				break
	table.queue_free()
	return failures


func _live_view() -> Dictionary:
	return {
		"you": 1,
		"seats": [
			{"id": "bot:0", "name": "Ivy", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "me", "name": "You", "isBot": false, "connected": true, "handCount": 3,
			 "hand": [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}], "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "u-bo", "name": "Bo", "isBot": false, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 31, "removedCount": 5, "active": 0, "phase": "take", "turn": 1,
		"tookCompany": null, "tokens": [null, null, null, null, null, null], "seq": 0,
		"deadline": Time.get_unix_time_from_system() * 1000.0 + 34000.0, "drawCost": null, "legal": [], "result": null,
		"startsInMs": 1500,
	}


## The get-ready countdown: shown from the first view, lists the turn order,
## hides the step timer, holds the turn chime, and ends when play begins.
## The table also renders the view the lobby received before it opened.
func _get_ready_checks() -> int:
	var failures := 0
	var net: Node = root.get_node("Net")
	var v := _live_view()
	net.last_view = v
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	net.last_view = {}
	if table.view.is_empty() or table._hand_cards.size() != 3:
		push_error("the table should render the view the lobby already received")
		failures += 1
	if not table._ready_overlay.visible or table._ready_burst.text != "2":
		push_error("get-ready should count down from the first view, got visible=%s count=%s" % [table._ready_overlay.visible, table._ready_burst.text])
		failures += 1
	# The shade covers the whole screen (notch and home indicator too), and
	# the top bar sits above it so Forfeit stays tappable.
	if table._ready_overlay.get_global_rect() != table.get_viewport_rect():
		push_error("the get-ready shade should cover the whole screen, got %s" % [table._ready_overlay.get_global_rect()])
		failures += 1
	if table._top_bar.get_index() != table._ready_overlay.get_index() + 1:
		push_error("the top bar should sit just above the get-ready shade")
		failures += 1
	if not table._ready_seats.text.begins_with("1.  Ivy  • bot\n2.  You") or table._ready_first.text != "Ivy goes first":
		push_error("get-ready should list the turn order, got %s / %s" % [table._ready_seats.text, table._ready_first.text])
		failures += 1
	if table._timer_label.text != "":
		push_error("the step timer should stay hidden during the countdown")
		failures += 1
	# Nothing on the shade but the shade itself takes taps, so that it can
	# let them through during GO!.
	for c in table._ready_overlay.find_children("*", "Control", true, false):
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			push_error("%s on the get-ready shade should ignore the mouse" % c)
			failures += 1
			break
	# A view whose countdown end moved by a few ms (latency) keeps the end.
	var ends: int = table._ready_ends_msec
	var jitter := v.duplicate(true)
	jitter["startsInMs"] = int(v["startsInMs"]) - 120
	await create_timer(0.05).timeout
	table._on_view(jitter)
	if table._ready_ends_msec != ends:
		push_error("latency jitter should not move the countdown's end")
		failures += 1
	# Reconnecting shows above the shade (a reconnect with no match is the
	# lobby's quiet one, which the table leaves alone).
	var net_match: String = net.match_id
	net.match_id = "m"
	table._on_reconnecting(1)
	if table._reconnect_overlay.get_index() < table._ready_overlay.get_index():
		push_error("Reconnecting should show above the get-ready shade")
		failures += 1
	# A rejoin hides it; a game that could not be rejoined keeps the table
	# dimmed with Back to lobby in gold.
	table._on_reconnected()
	if table._reconnect_overlay.visible:
		push_error("a rejoin should hide the Reconnecting panel")
		failures += 1
	net.match_id = ""
	table._on_reconnected()
	if not table._reconnect_overlay.visible or table._reconnect_title.text != "Connection lost" or table._reconnect_leave.theme_type_variation != "PrimaryButton":
		push_error("a game that cannot be rejoined should say so, with Back to lobby in gold")
		failures += 1
	net.match_id = net_match
	table._reconnect_overlay.visible = false
	# My turn comes first in this deal: no chime until the countdown ends.
	v["active"] = 1
	table._on_view(v.duplicate(true))
	await process_frame
	if table._ready_first.text != "You go first!" or table.sfx.history.has("turn"):
		push_error("you go first, and the chime waits for the countdown")
		failures += 1
	v["startsInMs"] = 0
	v["legal"] = [{"type": "take_supply"}]
	v["drawCost"] = 0
	table._on_view(v.duplicate(true))
	# While GO! holds and fades, play has begun: taps pass through the shade
	# and YOUR TURN waits for it to clear.
	if table._ready_burst.text != "GO!":
		push_error("the countdown should end with GO! when play begins, got %s" % table._ready_burst.text)
		failures += 1
	if table._ready_overlay.mouse_filter != Control.MOUSE_FILTER_IGNORE or table.sfx.history.has("turn"):
		push_error("after GO! the shade should let taps through, and the chime should wait for it to clear")
		failures += 1
	for i in 40:
		await create_timer(0.05).timeout
		if not table._ready_overlay.visible:
			break
	if table._ready_overlay.visible or table._ready_burst.text != "" or table._ready_ends_msec != 0:
		push_error("the countdown should clear once play begins")
		failures += 1
	if table._top_bar.get_index() != table._top_bar_home:
		push_error("the top bar should go back under the table's overlays after the countdown")
		failures += 1
	if table._ready_burst.get_child_count() != 0 and not table._ready_burst.get_children().all(func(c: Node) -> bool: return c.is_queued_for_deletion()):
		push_error("the countdown numerals should be freed once the shade is gone")
		failures += 1
	if table.sfx.history.count("turn") != 1:
		push_error("the turn chime should play once the countdown ends, history %s" % [table.sfx.history])
		failures += 1
	# A countdown that runs out locally before the server's view also ends.
	v["startsInMs"] = 200
	table._on_view(v.duplicate(true))
	for i in 40:
		await create_timer(0.05).timeout
		if not table._ready_overlay.visible:
			break
	if table._ready_overlay.visible:
		push_error("the countdown should end on its own when time is up")
		failures += 1
	# A game that ends during the countdown goes to dividend day without GO!.
	v["startsInMs"] = 1200
	table._on_view(v.duplicate(true))
	var ended := v.duplicate(true)
	ended["startsInMs"] = 0
	ended["phase"] = "ended"
	table._on_view(ended)
	if table._ready_burst.text == "GO!":
		push_error("no GO! when the game ended during the countdown")
		failures += 1
	# WHY here: this table got its first view before its first layout (the
	# lobby path), when the prompt had no width and wrapped every word.
	for i in 3:
		await process_frame
	if table._prompt.custom_minimum_size.y > maxf(table._px(38), table._prompt_height(2)) + 1.0:
		push_error("the prompt should keep its two-line height when the table opens on a view, got %s px" % table._prompt.custom_minimum_size.y)
		failures += 1
	table.queue_free()
	return failures


## Forfeit: offered only in a live game you sit in, behind a confirmation;
## other players' forfeits show over their seat.
func _forfeit_checks() -> int:
	var failures := 0
	var net: Node = root.get_node("Net")
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := _live_view()
	v["startsInMs"] = 0
	table._on_view(v.duplicate(true))
	await process_frame
	if table._leave_button.text != "Forfeit":
		push_error("a live game should offer Forfeit, got %s" % table._leave_button.text)
		failures += 1
	table._on_leave_pressed()
	if not table._forfeit_overlay.visible:
		push_error("Forfeit should ask for confirmation first")
		failures += 1
	await process_frame
	failures += _check_button_sizes(table._forfeit_overlay, "forfeit dialog")
	var keep_playing: Button = null
	for b in table._forfeit_overlay.find_children("*", "Button", true, false):
		if b.text == "Keep playing":
			keep_playing = b
	keep_playing.pressed.emit()
	await create_timer(0.6).timeout
	if table._forfeit_overlay.visible:
		push_error("Keep playing should close the confirmation")
		failures += 1
	var bubbles: int = table._fx_layer.get_child_count()
	table._on_player_forfeited(2)
	await process_frame
	if table._fx_layer.get_child_count() != bubbles + 1 or not table._notice.visible or not table._notice_label.text.begins_with("Bo forfeited"):
		push_error("another player's forfeit should show over their seat and in the notice, notice %s" % table._notice_label.text)
		failures += 1
	net.tutorial_mode = true
	table._on_view(v.duplicate(true))
	if table._leave_button.text != "Leave":
		push_error("the tutorial offers Leave, not Forfeit")
		failures += 1
	net.tutorial_mode = false
	v["phase"] = "ended"
	v["result"] = {"companies": [], "scores": []}
	table._on_view(v.duplicate(true))
	if table._leave_button.text != "Leave":
		push_error("after dividend day the button is Leave")
		failures += 1
	table.queue_free()
	return failures


## The server's receipt for a won five-seat game that levels the player up.
func _receipt() -> Dictionary:
	return {
		"rank": 1, "seats": 5, "capital": 21, "rate": 2.0, "botsOnly": false,
		"lines": [{"kind": "capital", "xp": 42}, {"kind": "finish", "xp": 20}, {"kind": "quest", "xp": 45, "text": "Win a game"}],
		"xp": 107, "xpBefore": 740, "xpAfter": 847, "levelBefore": 4, "levelAfter": 5, "seasonPoints": 12,
		"quests": [
			{"id": "d_play_3", "text": "Play 3 games", "progress": 2, "target": 3, "xp": 30, "weekly": false},
			{"id": "w_win_3", "text": "Win 3 games this week", "progress": 2, "target": 3, "xp": 160, "weekly": true},
		],
		"unlocked": ["table_navy"], "coins": 51, "coinsAfter": 1216, "pieces": ["shoes_gold", "frame_silver", "hat_from_the_future"],
	}


## After Dividend day the standings lead on to the earnings report.
func _earnings_checks() -> int:
	var failures := 0
	var report_script = load("res://scripts/ui/earnings_report.gd")
	if report_script.grouped(999) != "999" or report_script.grouped(1250) != "1,250" or report_script.grouped(1234567) != "1,234,567":
		push_error("grouped() should set thousands apart with commas")
		failures += 1
	var places := [1, 2, 3, 4, 11, 12, 13, 21, 22].map(func(n: int) -> String: return report_script.ordinal(n))
	if places != ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd"]:
		push_error("ordinal() wrong: %s" % [places])
		failures += 1
	if Leveling.span(5) != Vector2i(800, 1250):
		push_error("level maths should match the server (level 5 starts at 800 XP, level 6 at 1,250)")
		failures += 1

	var net: Node = root.get_node("Net")
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := _live_view()
	v["startsInMs"] = 0
	v["phase"] = "ended"
	v["legal"] = []
	v["result"] = {"companies": [], "scores": [{"seat": 0, "bronze": 9, "gold": 4, "score": 21, "rank": 1}]}
	table._on_view(v.duplicate(true))
	await process_frame
	if table._result_continue.visible or not table._result_again.visible or not table._result_leave.visible:
		push_error("without a receipt the standings keep Play again and Leave")
		failures += 1
	table._on_result_continue()
	if table._earnings_report.visible:
		push_error("Continue does nothing without a receipt")
		failures += 1
	# Play again from the standings closes a report that never opened.
	table._earnings_report.modulate.a = 0.5
	table._close_report()
	if table._earnings_report.visible or not table._result_panel.visible or table._earnings_report.modulate.a != 1.0 or table._report_open:
		push_error("closing a report that never opened leaves the standings as they were")
		failures += 1
	# The receipt arrives after the standings are up: the buttons follow it.
	net.last_earnings = _receipt()
	net.earnings_received.emit(net.last_earnings)
	if not table._result_continue.visible or table._result_again.visible or not table._result_leave.visible:
		push_error("with a receipt the standings offer Continue, and Leave stays one tap away")
		failures += 1
	net.tutorial_mode = true
	table._sync_result_buttons()
	if table._result_continue.visible:
		push_error("the tutorial has no earnings report")
		failures += 1
	net.tutorial_mode = false
	table._sync_result_buttons()
	await process_frame
	failures += _check_button_sizes(table._result_panel, "dividend day with Continue")

	table._earnings_report.animate = false
	table._result_continue.pressed.emit()
	for i in 4:
		await process_frame
	var report = table._earnings_report
	if not report.visible or table._result_panel.visible or not table._result_backdrop.visible:
		push_error("Continue swaps the standings for the earnings report")
		failures += 1
	var texts := _texts(report)
	for want in ["Earnings report", "You won the game", "21 capital, 5 players", "21 capital × 2 XP", "+42", "Finished the game", "Quest: Win a game", "+107 XP", "Level 5", "403 XP to level 6", "Coins", "+51", "1,216 in all", "2 new for your avatar", "Season points", "+12", "New look: Navy felt", "Choose it in Quests, on the Looks tab.", "Play 3 games", "2 of 3  ·  +30 XP", "Play again", "Leave"]:
		if not texts.has(want):
			push_error("the earnings report should say '%s', got %s" % [want, texts])
			failures += 1
	if texts.has("Win 3 games this week"):
		push_error("the report shows one open quest, the first the server lists")
		failures += 1
	if report._level_chip.modulate.a != 1.0 or report._level_box.border_color != UiTheme.GOLD:
		push_error("a level-up ends on the bright plate with its LEVEL UP chip")
		failures += 1
	if report._level_count.text != "847 / 1,250" or report._bar.min_value != 800 or report._bar.max_value != 1250 or report._bar.value != 847:
		push_error("the level bar shows the XP after the game, got %s at %s" % [report._level_count.text, report._bar.value])
		failures += 1
	failures += _check_button_sizes(report, "earnings report")
	var screen: Vector2 = root.get_visible_rect().size
	var box: Rect2 = report.get_global_rect()
	if box.position.x < 0 or box.position.y < 0 or box.end.x > screen.x or box.end.y > screen.y:
		push_error("the earnings report must fit the screen, got %s in %s" % [box, screen])
		failures += 1
	# The server resends the ended view (a rejoin, a resize): the report stays.
	table._on_view(v.duplicate(true))
	await process_frame
	if not report.visible or table._result_panel.visible:
		push_error("a repeated ended view must not close the earnings report")
		failures += 1

	# The fill: from the XP before the game, through the level-up, to the end.
	report.animate = true
	report.show_report(_receipt())
	if report._total.text != "+0 XP" or report._level_title.text != "Level 4" or report._level_count.text != "740 / 800" or report._level_sub.text != "60 XP to level 5" or report._bar.value != 740:
		push_error("the fill starts from the level before the game, got %s, %s, %s, %s" % [report._total.text, report._level_title.text, report._level_count.text, report._level_sub.text])
		failures += 1
	if report._level_chip.modulate.a != 0.0 or report._level_box.border_color == UiTheme.GOLD:
		push_error("the level-up dressing waits for the bar to cross over")
		failures += 1
	# A tap on the sheet skips to the end.
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = report.get_global_rect().get_center()
	report._input(tap)
	if report._total.text != "+107 XP" or report._level_title.text != "Level 5" or report._level_sub.text != "403 XP to level 6" or report._level_chip.modulate.a != 1.0 or report._tween != null:
		push_error("a tap lands the report on its final numbers, got %s, %s" % [report._total.text, report._level_title.text])
		failures += 1
	# Two levels in one game end in the last one.
	var leap := _receipt()
	leap.merge({"xp": 250, "xpBefore": 0, "xpAfter": 250, "levelBefore": 1, "levelAfter": 3, "unlocked": ["table_navy", "back_sunrise"]}, true)
	report.animate = false
	report.show_report(leap)
	texts = _texts(report)
	if report._level_title.text != "Level 3" or report._level_count.text != "250 / 450" or not texts.has("New looks: Navy felt, Sunrise") or not texts.has("Choose one in Quests, on the Looks tab."):
		push_error("a two-level game with two looks reads Level 3 and names both, got %s" % [texts])
		failures += 1

	# A lost game against bots: half pay, said plainly, no level-up dressing.
	var quiet := _receipt()
	quiet.merge({"rank": 3, "seats": 4, "capital": 9, "rate": 1.0, "botsOnly": true, "xp": 19, "xpBefore": 500, "xpAfter": 519, "levelBefore": 4, "levelAfter": 4, "seasonPoints": 0, "unlocked": [],
		"lines": [{"kind": "capital", "xp": 9}, {"kind": "finish", "xp": 10}]}, true)
	report.animate = false
	report.show_report(quiet)
	await process_frame
	texts = _texts(report)
	for want in ["You finished 3rd", "9 capital, 4 players", "9 capital × 1 XP", "+19 XP", "Level 4", "281 XP to level 5", "Games with other people pay double.", "Play 3 games"]:
		if not texts.has(want):
			push_error("a bots-only receipt should say '%s', got %s" % [want, texts])
			failures += 1
	if report._level_chip.modulate.a != 0.0 or texts.has("Season points"):
		push_error("no level-up chip and no season row when the game gave neither")
		failures += 1
	# A rate that is not a whole number (or none at all) drops the "× n".
	for odd in [1.5, 0.0]:
		quiet["rate"] = odd
		report.show_report(quiet)
		if not _texts(report).has("9 capital"):
			push_error("a rate of %s shows the capital without a multiplier, got %s" % [odd, _texts(report)])
			failures += 1
	# Four finished quests fold into one line.
	var busy := _receipt()
	busy["lines"] = [{"kind": "capital", "xp": 42}, {"kind": "finish", "xp": 20}]
	for i in 4:
		busy["lines"].append({"kind": "quest", "xp": 30, "text": "Quest %d" % i})
	report.show_report(busy)
	if not _texts(report).has("4 quests completed") or not _texts(report).has("+120"):
		push_error("more than two finished quests fold into one line, got %s" % [_texts(report)])
		failures += 1

	# A sheet of its own, centred like the table's, to watch it move.
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var solo = report_script.new()
	solo.setup()
	solo.custom_minimum_size.x = 600
	center.add_child(solo)
	var presses := [0]
	solo.play_again.connect(func() -> void: presses[0] += 1)
	solo.leave.connect(func() -> void: presses[0] += 1)
	solo.show_report(_receipt())
	# A second tap meant for Continue lands on Play again: it must not count.
	solo._again.pressed.emit()
	solo._leave.pressed.emit()
	if presses[0] != 0:
		push_error("the report's buttons take no press in its first moments")
		failures += 1
	await process_frame
	await process_frame
	# The container sorts as the sheet appears; the settle must survive it.
	if solo._enter_tween != null and solo._enter_tween.is_running() and solo.scale.x >= 1.0:
		push_error("the sheet should arrive a little small and settle, got scale %s" % solo.scale)
		failures += 1
	# The level-up lands as the bar crosses over, not at the end of the fill.
	var waited := 0
	while solo._level_chip.modulate.a == 0.0 and solo._tween != null and waited < 600:
		await process_frame
		waited += 1
	if solo._level_title.text != "Level 5" or solo._level_sub.text != "403 XP to level 6" or solo._level_chip.modulate.a <= 0.0 or solo._pop_tween == null:
		push_error("at the crossover the plate reads Level 5 with its chip coming in, got %s, %s, chip %s" % [solo._level_title.text, solo._level_sub.text, solo._level_chip.modulate.a])
		failures += 1
	solo.finish_motion()
	if solo._level_badge.pop != 1.0 or solo._level_box.border_color != UiTheme.GOLD or solo._level_chip.modulate.a != 1.0 or solo.scale != Vector2.ONE:
		push_error("skipping mid level-up lands the badge, the plate and the chip")
		failures += 1
	solo._armed_at = 0
	solo._again.pressed.emit()
	if presses[0] != 1:
		push_error("once armed, Play again answers")
		failures += 1
	center.queue_free()

	# A seat a bot had to finish: the standings say why there is no report.
	if table._result_away.visible:
		push_error("the away note is for a seat a bot finished only")
		failures += 1
	var idle := v.duplicate(true)
	idle["seats"][table._my_seat]["isBot"] = true
	net.last_earnings = {}
	table._on_view(idle)
	await process_frame
	if not table._result_away.visible or table._result_continue.visible or not table._result_again.visible:
		push_error("a seat a bot finished gets the away note and Play again, no Continue")
		failures += 1
	table._on_view(v.duplicate(true))
	await process_frame

	# The next game starts from the standings again.
	v["phase"] = "take"
	v["result"] = null
	table._on_view(v.duplicate(true))
	await process_frame
	if report.visible or not table._result_panel.visible or table._result_backdrop.visible:
		push_error("a new game hides the report and resets the standings")
		failures += 1
	net.last_earnings = {}
	table.queue_free()
	return failures


func _mouse(at: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	ev.global_position = at
	root.push_input(ev)


## Press and hold shows a close-up above everything without selecting the
## card; a tap still selects; Cancel returns the card to its place.
func _peek_checks() -> int:
	var failures := 0
	root.size = Vector2i(720, 1280)
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := _live_view()
	v["startsInMs"] = 0
	v["active"] = 1
	v["phase"] = "play"
	v["tookCompany"] = 5
	v["seats"][1]["hand"] = [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}, {"id": 4, "company": 5}]
	v["market"] = [{"card": {"id": 20, "company": 1}, "coins": 2}]
	v["legal"] = [{"type": "play_portfolio", "cardId": 1}, {"type": "play_portfolio", "cardId": 2}, {"type": "play_portfolio", "cardId": 3}, {"type": "play_portfolio", "cardId": 4}, {"type": "play_market", "cardId": 1}, {"type": "play_market", "cardId": 2}]
	table._on_view(v.duplicate(true))
	await process_frame
	await process_frame
	var card: CardView = table._hand_cards[3]
	var at: Vector2 = card.get_global_transform() * Vector2(CardView.W / 2.0, CardView.H * 0.6)
	_mouse(at, true)
	await create_timer(CardView.HOLD_SECONDS + 0.15).timeout
	if table._peek == null or table._peek.card_id != 4 or table._peek.scale.x < table.PEEK_SCALE * 0.84:
		push_error("holding a hand card should show its close-up")
		failures += 1
	elif table._peek.get_global_rect().position.y > card.get_global_rect().position.y:
		push_error("the close-up should sit above the held card")
		failures += 1
	_mouse(at, false)
	await process_frame
	if table._peek != null:
		push_error("letting go should close the close-up")
		failures += 1
	if table._selected_card != -1:
		push_error("a hold must not select the card")
		failures += 1
	_mouse(at, true)
	await process_frame
	_mouse(at, false)
	await process_frame
	if table._selected_card != 4 or card.z_index != 1:
		push_error("a tap should select the card and lift it above the others")
		failures += 1
	table._on_cancel_pressed()
	await create_timer(0.3).timeout
	if card.z_index != 0 or absf(card.position.y - card._rest_y) > 0.5:
		push_error("Cancel should return the card to its place, y %s rest %s" % [card.position.y, card._rest_y])
		failures += 1
	# Quick toggles must not strand a card above its rest.
	for i in 5:
		table._on_hand_card_pressed(2)
	await create_timer(0.3).timeout
	var two: CardView = table._hand_cards[1]
	if absf(two.position.y - (two._rest_y - CardView.LIFT)) > 0.5:
		push_error("after an odd number of taps the card should rest lifted, y %s" % two.position.y)
		failures += 1
	# Market cards can be looked at even when they cannot be taken.
	var market: CardView = table._market_row.get_child(0)
	var mat: Vector2 = market.get_global_transform() * Vector2(CardView.W / 2.0, CardView.H / 2.0)
	_mouse(mat, true)
	await create_timer(CardView.HOLD_SECONDS + 0.15).timeout
	if table._peek == null or table._peek.coins != 2:
		push_error("holding a Market card should show it with its coins")
		failures += 1
	_mouse(mat, false)
	await process_frame
	table.queue_free()
	return failures


## A share you draw flies face up into the slot it takes in your new hand.
func _draw_landing_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := _live_view()
	v["startsInMs"] = 0
	v["active"] = 1
	v["turn"] = 2
	v["drawCost"] = 0
	v["legal"] = [{"type": "take_supply"}]
	table._on_view(v.duplicate(true))
	await process_frame
	table._on_events(1, [{"type": "took_supply", "seat": 1, "cost": 0}])
	v["phase"] = "play"
	v["tookCompany"] = 4
	v["drawCost"] = null
	v["seats"][1]["hand"] = [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}, {"id": 9, "company": 4}]
	v["legal"] = [{"type": "play_portfolio", "cardId": 9}]
	table._on_view(v.duplicate(true))
	await process_frame
	var want: Dictionary = table._hand_slot(3, 4)
	var slot: Dictionary = table._new_hand_slot()
	if slot.get("pos") != want["pos"] or int(slot.get("company", -1)) != 4:
		push_error("the drawn share should land in slot 4 of 4, got %s" % [slot])
		failures += 1
	var ghost: CardView = null
	for c in table._fx_layer.get_children():
		if c is CardView:
			ghost = c
	if ghost == null or not ghost.face_up or ghost.company != 4:
		push_error("your own draw should fly face up")
		failures += 1
	var landed := Vector2.ZERO
	for i in 200:
		if ghost != null and is_instance_valid(ghost):
			landed = table._center_of(ghost)
		await process_frame
		if not table._animating:
			break
	if table._hand_cards.size() != 4 or table._hand_cards[3].card_id != 9 or table._hand_cards[3].position != want["pos"]:
		push_error("the new hand should show the drawn share in the slot it landed in")
		failures += 1
	elif landed.distance_to(table._center_of(table._hand_cards[3])) > 1.5:
		push_error("the drawn share should land on its slot, off by %s" % [table._center_of(table._hand_cards[3]) - landed])
		failures += 1
	table.queue_free()
	return failures


## Taking a share from the Market: it leaves the row as it flies (no copy
## left behind) and the shares beside it close up before the render.
func _market_take_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := _live_view()
	v["startsInMs"] = 0
	v["active"] = 1
	v["turn"] = 2
	v["market"] = [{"card": {"id": 40, "company": 0}, "coins": 0}, {"card": {"id": 41, "company": 2}, "coins": 1}, {"card": {"id": 42, "company": 4}, "coins": 0}]
	v["legal"] = [{"type": "take_market", "cardId": 41}]
	table._on_view(v.duplicate(true))
	await process_frame
	table._on_events(3, [{"type": "took_market", "seat": 1, "card": {"id": 41, "company": 2}, "coins": 1}])
	v["phase"] = "play"
	v["tookCompany"] = 2
	v["market"] = [{"card": {"id": 40, "company": 0}, "coins": 0}, {"card": {"id": 42, "company": 4}, "coins": 0}]
	v["seats"][1]["hand"].append({"id": 41, "company": 2})
	v["legal"] = []
	table._on_view(v.duplicate(true))
	for c in table._market_row.get_children():
		if c is CardView and c.card_id == 41 and c.visible:
			push_error("the taken share should leave the Market as it flies")
			failures += 1
	var held_at := {}
	for i in 200:
		for c in table._market_row.get_children():
			if c is CardView and c.visible and not c.is_queued_for_deletion():
				held_at[c.card_id] = table._center_of(c)
		await process_frame
		if not table._animating:
			break
	await process_frame
	var ids := []
	for c in table._market_row.get_children():
		if c is CardView and not c.is_queued_for_deletion():
			ids.append(c.card_id)
			if held_at.has(c.card_id) and held_at[c.card_id].distance_to(table._center_of(c)) > 1.5:
				push_error("Market share %d should close up before the render, moved %s" % [c.card_id, table._center_of(c) - held_at[c.card_id]])
				failures += 1
	if ids != [40, 42]:
		push_error("the Market after the take should be 40, 42, got %s" % [ids])
		failures += 1
	# Two takes arriving together: during the first flight the row makes
	# room only for that take, not for the newest view's Market yet.
	v["market"] = [{"card": {"id": 40, "company": 0}, "coins": 0}, {"card": {"id": 42, "company": 4}, "coins": 0}, {"card": {"id": 43, "company": 1}, "coins": 0}, {"card": {"id": 44, "company": 3}, "coins": 0}]
	v["active"] = 2
	v["phase"] = "take"
	table._on_view(v.duplicate(true))
	await process_frame
	table._on_events(4, [{"type": "took_market", "seat": 2, "card": {"id": 42, "company": 4}, "coins": 0}, {"type": "took_market", "seat": 0, "card": {"id": 44, "company": 3}, "coins": 0}])
	v["market"] = [{"card": {"id": 40, "company": 0}, "coins": 0}, {"card": {"id": 43, "company": 1}, "coins": 0}]
	table._on_view(v.duplicate(true))
	if table._market_ids != [40, 43, 44]:
		push_error("during the first take the Market should be 40, 43, 44, got %s" % [table._market_ids])
		failures += 1
	table.queue_free()
	await process_frame
	return failures


## Playing a card: the card itself leaves your hand the moment the play
## animates (no copy left behind), without a jump, the hand closes up
## behind it, the Keep / Sell choice goes away, the bar and felt hold
## still, and the hand drawn after matches. Also when the server plays a
## card for you (timeout) while you had another one selected.
func _play_leaves_hand_checks() -> int:
	var failures := 0
	failures += await _play_once(2, 2, "market")
	failures += await _play_once(1, 3, "portfolio")
	# The bar (and so the felt and hand above it) keeps one height whether
	# the prompt takes one line or two.
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	table._prompt.text = "Bo is thinking…"
	for i in 3:
		await process_frame
	var one_line: float = table._bar.size.y
	table._prompt.text = "Cogwheel Robotics: keep it in your Portfolio or sell it to the Market? Tap Keep or Sell."
	for i in 3:
		await process_frame
	if table._prompt.get_line_count() < 2 or absf(table._bar.size.y - one_line) > 0.5:
		push_error("the bar should be as tall with one prompt line as with two (%s vs %s)" % [one_line, table._bar.size.y])
		failures += 1
	# A longer prompt (a tutorial hint) may raise the bar, but it then stays.
	table._prompt.text = "Tutorial: keep a share this time. Tap a card, then Keep.\nCogwheel Robotics: keep it in your Portfolio or sell it to the Market? Tap Keep or Sell."
	for i in 3:
		await process_frame
	var tall: float = table._bar.size.y
	table._prompt.text = "Bo is thinking…"
	for i in 3:
		await process_frame
	if absf(table._bar.size.y - tall) > 0.5:
		push_error("the bar should not shrink back after a long prompt (%s vs %s)" % [tall, table._bar.size.y])
		failures += 1
	table.queue_free()
	await process_frame
	return failures


func _play_once(select_id: int, play_id: int, to: String) -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var hand := [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}, {"id": 9, "company": 4}]
	var v := _live_view()
	v["startsInMs"] = 0
	v["active"] = 1
	v["turn"] = 2
	v["phase"] = "play"
	v["tookCompany"] = 4
	v["seats"][1]["hand"] = hand.duplicate(true)
	v["seats"][1]["portfolio"] = [{"id": 30, "company": 1}, {"id": 31, "company": 2}]
	v["market"] = [{"card": {"id": 40, "company": 0}, "coins": 1}]
	v["legal"] = [{"type": "play_portfolio", "cardId": 1}, {"type": "play_portfolio", "cardId": 2}, {"type": "play_portfolio", "cardId": 3}, {"type": "play_market", "cardId": 2}]
	table._on_view(v.duplicate(true))
	await process_frame
	table._on_hand_card_pressed(select_id)
	for i in 15:
		await process_frame
	if not table._sell_button.visible:
		push_error("selecting a card should offer Keep / Sell")
		failures += 1
	var center_before := Vector2.ZERO
	for cv in table._hand_cards:
		if cv.card_id == play_id:
			center_before = table._center_of(cv)
	var hand_y: float = table._hand_layer.global_position.y
	var played: Dictionary = {}
	for c in hand:
		if c["id"] == play_id:
			played = c
	table._on_events(3, [{"type": "played", "seat": 1, "card": played, "to": to}])
	v["phase"] = "take"
	v["active"] = 2
	v["turn"] = 3
	v["tookCompany"] = null
	v["seats"][1]["hand"] = hand.filter(func(c: Dictionary) -> bool: return c["id"] != play_id)
	if to == "portfolio":
		v["seats"][1]["portfolio"].append(played)
	else:
		v["market"] = [{"card": {"id": 40, "company": 0}, "coins": 1}, {"card": played, "coins": 0}]
	v["legal"] = []
	table._on_view(v.duplicate(true))
	# WHY no frame wait: everything checked here is set before the flight's
	# first await, and a slow frame could otherwise finish the flight.
	var want: Array = v["seats"][1]["hand"].map(func(c: Dictionary) -> int: return c["id"])
	var ids: Array = table._hand_cards.map(func(cv: CardView) -> int: return cv.card_id)
	if not table._animating or ids != want:
		push_error("the played card should leave the hand as it flies, hand shows %s" % [ids])
		failures += 1
	for cv in table._hand_layer.get_children():
		if cv is CardView and cv.card_id == play_id and not cv.is_queued_for_deletion():
			push_error("the played card should not stay in the hand layer")
			failures += 1
	var flying: Array = table._fx_layer.get_children().filter(func(c: Node) -> bool: return c is CardView)
	if flying.size() != 1 or flying[0].card_id != play_id or flying[0].selected or flying[0].mouse_filter != Control.MOUSE_FILTER_IGNORE:
		push_error("the played card itself should fly, unselected and untappable")
		failures += 1
	elif table._center_of(flying[0]).distance_to(center_before) > 0.5:
		push_error("the played card should start its flight where it sat, moved %s" % [table._center_of(flying[0]) - center_before])
		failures += 1
	if table._keep_button.visible or table._sell_button.visible or table._cancel_button.visible:
		push_error("Keep / Sell should go away once the card is played")
		failures += 1
	if table._hand_cards.any(func(cv: CardView) -> bool: return cv.selectable or cv.selected):
		push_error("the cards left in hand should not be selected or tappable during the flight")
		failures += 1
	var landed := Vector2.ZERO
	var card_in_flight: CardView = flying[0] if flying.size() == 1 else null
	await process_frame
	if table._animating and absf(table._hand_layer.global_position.y - hand_y) > 0.5:
		push_error("the hand should not shift while the played card flies")
		failures += 1
	# A resize mid-flight must not draw the played share on the table while
	# it is still in the air.
	table._on_resized()
	await process_frame
	if table._animating:
		for layer in [table._portfolio_layer, table._market_row]:
			for c in layer.get_children():
				if c is CardView and c.card_id == play_id and not c.is_queued_for_deletion():
					push_error("a resize mid-flight should not show the played share twice")
					failures += 1
	# Where your other Portfolio shares are on the last frame before the
	# render, by card id, to check the render does not move them.
	var held_at := {}
	for i in 200:
		if card_in_flight != null and is_instance_valid(card_in_flight) and not card_in_flight.is_queued_for_deletion():
			landed = table._center_of(card_in_flight)
		for c in table._portfolio_layer.get_children() + table._market_row.get_children():
			if c is CardView and c.visible and not c.is_queued_for_deletion():
				held_at[c.card_id] = table._center_of(c)
		await process_frame
		if not table._animating:
			break
	await process_frame
	for c in table._portfolio_layer.get_children() + table._market_row.get_children():
		if c is CardView and c.card_id != play_id and held_at.has(c.card_id) and held_at[c.card_id].distance_to(table._center_of(c)) > 1.5:
			push_error("share %d on the felt should already be in place when the render lands, moved %s" % [c.card_id, table._center_of(c) - held_at[c.card_id]])
			failures += 1
	if to == "market":
		var sold: CardView = null
		for c in table._market_row.get_children():
			if c is CardView and c.card_id == play_id:
				sold = c
		if sold == null or landed.distance_to(table._center_of(sold)) > 1.5:
			push_error("a sold share should land on its own Market slot")
			failures += 1
	if to == "portfolio":
		var kept: CardView = null
		for c in table._portfolio_layer.get_children():
			if c is CardView and c.card_id == play_id:
				kept = c
		if kept == null or landed.distance_to(table._center_of(kept)) > 6.0:
			push_error("a kept share should land on its own spot in the Portfolio, off by %s" % [table._center_of(kept) - landed if kept != null else "(not drawn)"])
			failures += 1
	ids = table._hand_cards.map(func(cv: CardView) -> int: return cv.card_id)
	if ids != want:
		push_error("the hand after the play should be %s, got %s" % [want, ids])
		failures += 1
	await process_frame
	if absf(table._hand_layer.global_position.y - hand_y) > 0.5:
		push_error("the hand should not shift after the card lands either")
		failures += 1
	for i in table._hand_cards.size():
		var slot: Dictionary = table._hand_slot(i, ids.size())
		if table._hand_cards[i].position != slot["pos"]:
			push_error("hand card %d should rest in slot %d of %d" % [i, i, ids.size()])
			failures += 1
	await process_frame
	if table._fx_layer.get_children().any(func(c: Node) -> bool: return c is CardView):
		push_error("no card should be left in flight")
		failures += 1
	table.queue_free()
	await process_frame
	return failures


## Swag: the tier from a friend's account metadata (Nakama hands it over as
## a JSON string); anything the client cannot draw counts as none.
func _swag_checks() -> int:
	var failures := 0
	var cases := {"": "", "not json": "", "[1]": "", "{\"swag\":\"king\"}": "", "{\"named\":true}": "",
		"{\"named\":true,\"swag\":\"founder\"}": "founder", "{\"swag\":\"designer\"}": "designer"}
	for meta in cases:
		if Swag.from_metadata(meta) != cases[meta]:
			push_error("Swag.from_metadata(%s) should be '%s'" % [meta, cases[meta]])
			failures += 1
	return failures


## Friends panel: rows render with the right buttons, the Invite button
## follows the room code, an invite row shows and its Join fires the signal.
func _friends_checks() -> int:
	var failures := 0
	# WHY: loaded by path, not by class_name: the panel uses the Net autoload,
	# which does not exist yet when this test script is compiled.
	var panel = load("res://scripts/ui/friends_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.set_friends([
		{"userId": "u-bo", "name": "Bo", "online": true, "state": 0, "swag": "founder"},
		{"userId": "u-ada", "name": "Ada", "online": false, "state": 2},
		{"userId": "u-cal", "name": "Cal", "online": false, "state": 1},
	])
	await process_frame
	# Each friend row sits in a well: the row itself is the well's child.
	if panel._list.get_child_count() != 3:
		push_error("expected 3 friend rows, got %d" % panel._list.get_child_count())
		failures += 1
		panel.queue_free()
		return failures
	var bo_row: HBoxContainer = panel._list.get_child(0).get_child(0)
	var bo_avatar = bo_row.get_child(0)
	if not bo_avatar is AvatarView or not bo_avatar.online or bo_avatar.tier != "founder" or bo_avatar.look != AvatarLook.starter("u-bo"):
		push_error("a friend's avatar shows presence, look and swag")
		failures += 1
	if panel._list.get_child(1).get_child(0).get_child(0).tier != "":
		push_error("a friend without swag shows a plain avatar")
		failures += 1
	if bo_row.get_child(1).text != "Bo":
		push_error("friend row should show the name")
		failures += 1
	var invite: Button = bo_row.get_child(2)
	if invite.text != "Invite" or invite.visible:
		push_error("Invite must be hidden outside a private room")
		failures += 1
	if panel._list.get_child(1).get_child(0).get_child(2).text != "Accept":
		push_error("a received request should offer Accept")
		failures += 1
	if panel._list.get_child(2).get_child(0).get_child(2).text != "Pending":
		push_error("a sent request should read Pending")
		failures += 1
	if bo_row.get_child(bo_row.get_child_count() - 1).text != "•••" or bo_row.get_child(3).text != "Gift" or panel._row_menu.get_item_text(panel._row_menu.get_item_index(0)) != "Remove friend":
		push_error("a friend row has Gift, then the menu with Remove friend")
		failures += 1
	if panel._list.get_child(1).get_child(0).get_child(3).text != "Remove":
		push_error("a request row has no Gift")
		failures += 1
	var bo_id := String(panel._friends[0].get("userId", ""))
	# The menu remembers the friend, not the row: rebuilding the list while
	# it is open frees the row, and Remove friend must still know whom.
	bo_row.get_child(bo_row.get_child_count() - 1).pressed.emit()
	if panel._row_menu.get_item_text(0) != "Bo" or not panel._row_menu.is_item_disabled(0):
		push_error("The friend menu should identify Bo in a non-action heading")
		failures += 1
	var menu_button = panel._menu_button
	panel.set_friends(panel._friends)
	if panel._menu_user != bo_id or is_instance_valid(menu_button):
		push_error("the row menu should outlive its row and remember the friend")
		failures += 1
	panel._row_menu.hide()
	bo_row = panel._list.get_child(0).get_child(0)
	panel.set_extras({"waiting": 2, "names": ["Cara", "Dev"], "claimLeft": 5, "sentToday": [bo_id], "sendLeft": 9, "xp": 15}, [bo_id])
	await process_frame
	bo_row = panel._list.get_child(0).get_child(0)
	if bo_row.get_child(3).text != "Watch" or bo_row.get_child(4).text != "Sent" or not bo_row.get_child(4).disabled:
		push_error("a friend in a game offers Watch; a gift sent today reads Sent")
		failures += 1
	if not panel._gift_row.visible or panel._gift_label.text != "2 gifts from Cara, Dev (+15 XP each)" or panel._collect_button.custom_minimum_size.y < 48:
		push_error("waiting gifts show with Collect, got '%s'" % panel._gift_label.text)
		failures += 1
	panel.set_extras({}, [])

	panel.room_code = "ABC234"
	await process_frame
	invite = panel._list.get_child(0).get_child(0).get_child(2)
	if not invite.visible:
		push_error("Invite should show once the lobby is in a private room")
		failures += 1
	if not panel._list.get_child(0).get_child(0).get_child(0).online or panel._list.get_child(1).get_child(0).get_child(0).online:
		push_error("online dots wrong after re-render")
		failures += 1
	for b in [invite, panel._list.get_child(0).get_child(0).get_child(3), panel._add_button, panel._name_edit]:
		if b.custom_minimum_size.y < 48:
			push_error("%s is under the 48 px touch target" % b.get_class())
			failures += 1

	var joined: Array = []
	panel.join_requested.connect(func(code: String) -> void: joined.append(code))
	panel.visible = false
	panel.show_invite("Cara", "XYZ789")
	await process_frame
	if not panel.visible:
		push_error("an invite should open the panel")
		failures += 1
	if panel._invites.get_child_count() != 1:
		push_error("expected 1 invite row, got %d" % panel._invites.get_child_count())
		failures += 1
	else:
		var row: HBoxContainer = panel._invites.get_child(0)
		if not row.get_child(0).text.contains("Cara invited you to room XYZ789"):
			push_error("invite text wrong: %s" % row.get_child(0).text)
			failures += 1
		var join: Button = row.get_child(1)
		if join.text != "Join" or join.custom_minimum_size.y < 48:
			push_error("invite row needs a 48 px Join button")
			failures += 1
		join.pressed.emit()
		await process_frame
		if joined != ["XYZ789"]:
			push_error("Join should request the invite's code, got %s" % [joined])
			failures += 1
		if panel._invites.get_child_count() != 0:
			push_error("a used invite should disappear")
			failures += 1
	# A live invite reaches the listening panel once and is not queued for
	# the next lobby visit; a queued one is offered once by the next panel.
	var net: Node = root.get_node("Net")
	var live = NakamaAPI.ApiNotification.create(NakamaAPI, {"id": "smoke-inv-1", "code": Protocol.INVITE_CODE, "content": JSON.stringify({"fromName": "Dee", "code": "QRS456", "fromUserId": "u-dee"})})
	net._on_notification(live)
	await process_frame
	if panel._invites.get_child_count() != 1 or not panel._invites.get_child(0).get_child(0).text.contains("Dee invited you to room QRS456"):
		push_error("a live invite should show in the listening panel")
		failures += 1
	if not net.pending_invites.is_empty():
		push_error("an invite shown live must not stay queued for the next lobby")
		failures += 1
	net.pending_invites.append({"fromName": "Eve", "code": "TUV123"})
	var later = load("res://scripts/ui/friends_panel.gd").new()
	root.add_child(later)
	await process_frame
	if later._invites.get_child_count() != 1 or not net.pending_invites.is_empty():
		push_error("a queued invite should be shown once by the next panel")
		failures += 1
	later.queue_free()

	# Empty list shows a hint instead of nothing.
	panel.set_friends([])
	if panel._list.get_child_count() != 1 or not (panel._list.get_child(0) is Label):
		push_error("empty friends list should show a hint")
		failures += 1
	panel.queue_free()
	return failures


## Quests panel: rows from a fake profile, claim state, the cosmetic picker
## and the card back / felt selections that CardView and the tables read.
func _quests_checks() -> int:
	var failures := 0
	Cosmetics.reset()
	# Loaded by path: naming the class here would compile the panel (and its
	# Net calls) before the autoloads exist in a --script run.
	var panel = load("res://scripts/ui/quests_panel.gd").new()
	root.add_child(panel)
	await process_frame
	var profile := {
		"trackXp": 480,
		"unlocked": ["back_classic", "table_green", "back_midnight"],
		"equipped": {"cardBack": "back_classic", "table": "table_green"},
		"track": [
			{"xp": 360, "cosmeticId": "back_midnight"}, {"xp": 840, "cosmeticId": "table_navy"},
			{"xp": 1440, "cosmeticId": "back_sunrise"}, {"xp": 2400, "cosmeticId": "table_burgundy"},
			{"xp": 3600, "cosmeticId": "back_pinstripe"},
		],
		"quests": {
			"daily": [
				{"id": "d_play_3", "text": "Play 3 games", "target": 3, "xp": 30, "progress": 3, "claimable": true, "claimed": false},
				{"id": "d_win_1", "text": "Win a game", "target": 1, "xp": 45, "progress": 0, "claimable": false, "claimed": false},
				{"id": "d_people", "text": "Play a game with other people", "target": 1, "xp": 30, "progress": 1, "claimable": false, "claimed": true},
			],
			"weekly": [
				{"id": "w_win_3", "text": "Win 3 games this week", "target": 3, "xp": 160, "progress": 1, "claimable": false, "claimed": false},
				{"id": "w_coins_25", "text": "Collect 25 coins from Market shares", "target": 25, "xp": 120, "progress": 25, "claimable": true, "claimed": false},
			],
		},
	}
	panel.apply_profile(profile)
	await process_frame
	if panel.rows.size() != 5 or panel._daily_box.get_child_count() != 3 or panel._weekly_box.get_child_count() != 2:
		push_error("quests panel should list 3 daily and 2 weekly rows, got %d" % panel.rows.size())
		failures += 1
	if not panel.quests_page.visible or panel.looks_page.visible:
		push_error("quests open on the Quests tab")
		failures += 1
	panel.select_tab(1)
	if panel.quests_page.visible or not panel.looks_page.visible:
		push_error("the Looks tab shows the card backs and felts instead of the quests")
		failures += 1
	if panel.find_children("*", "ScrollContainer", true, false).any(func(sc: Node) -> bool: return sc.is_ancestor_of(panel._status)):
		push_error("the quests status line should stay outside the scrolling pages")
		failures += 1
	if panel._status.text != panel.HINTS[1]:
		push_error("the Looks tab shows its own hint, got %s" % panel._status.text)
		failures += 1
	panel._status.text = "Unlocked: Midnight"
	panel._status_is_hint = false
	panel.select_tab(0)
	if panel._status.text != "Unlocked: Midnight":
		push_error("a message on the status line should survive a tab switch")
		failures += 1
	panel.select_tab(1)
	panel.visible = false
	panel.visible = true
	if not panel.quests_page.visible or panel.tabs._pill_at != 0.0:
		push_error("reopening Quests starts on the Quests tab, pill already there")
		failures += 1
	panel.select_tab(0)
	var by_id := {}
	for r in panel.rows:
		by_id[r["id"]] = r
	if not by_id["d_play_3"]["button"].visible or by_id["d_play_3"]["button"].disabled or by_id["d_play_3"]["button"].text != "Collect" or by_id["d_play_3"]["done"].visible:
		push_error("a completed quest must offer Collect")
		failures += 1
	if by_id["d_win_1"]["button"].visible or by_id["d_win_1"]["done"].visible:
		push_error("an unfinished quest shows no button and no tick")
		failures += 1
	if by_id["d_people"]["button"].visible or not by_id["d_people"]["done"].visible:
		push_error("a collected quest shows the Collected tick, not a button")
		failures += 1
	# The word stays on one line: the row is no taller than its neighbours.
	if by_id["d_people"]["done"].get_combined_minimum_size().y > UiTheme.dp(44):
		push_error("Collected should sit on one line, the tick's row is %s tall" % by_id["d_people"]["done"].get_combined_minimum_size().y)
		failures += 1
	if by_id["w_coins_25"]["bar"].value != 25 or by_id["w_coins_25"]["bar"].max_value != 25:
		push_error("progress bar should mirror progress / target")
		failures += 1
	if not panel._track_label.text.contains("Navy felt") or not panel._track_label.text.contains("840") or by_id["d_win_1"]["count"].text != "0 of 1  ·  +45 XP":
		push_error("track summary should name the next unlock, got %s" % panel._track_label.text)
		failures += 1
	if panel._track_bar.min_value != 360 or panel._track_bar.max_value != 840 or panel._track_bar.value != 480:
		push_error("track bar bounds wrong: %s %s %s" % [panel._track_bar.min_value, panel._track_bar.max_value, panel._track_bar.value])
		failures += 1

	# A claim flips the row and can unlock the next step.
	panel._apply_claim("d_play_3", 840, ["back_classic", "table_green", "back_midnight", "table_navy"])
	if by_id["d_play_3"]["button"].visible or not by_id["d_play_3"]["done"].visible:
		push_error("a collected row should flip to the Collected tick")
		failures += 1
	if panel.track_xp != 840 or panel._table_buttons["table_navy"].disabled:
		push_error("a collect should update the track XP and enable the new unlock")
		failures += 1

	# Picker: locked items disabled, unlocked ones enabled, current one pressed.
	if panel._back_buttons["back_midnight"].disabled or not panel._back_buttons["back_sunrise"].disabled or not panel._back_buttons["back_pinstripe"].disabled:
		push_error("card back picker should enable only unlocked backs")
		failures += 1
	if not panel._back_buttons["back_sunrise"].text.contains("1,440 XP"):
		push_error("locked items show their unlock threshold, got %s" % panel._back_buttons["back_sunrise"].text)
		failures += 1
	if not panel._back_buttons["back_classic"].button_pressed:
		push_error("the equipped back should show as pressed")
		failures += 1
	if not panel._table_buttons["table_burgundy"].disabled:
		push_error("locked felt must be disabled")
		failures += 1

	# Picking applies to Cosmetics at once (the server call fails offline and is ignored).
	var changes: Array = []
	panel.cosmetic_changed.connect(func(slot: String, id: String) -> void: changes.append([slot, id]))
	panel._on_pick("cardBack", "back_midnight")
	if Cosmetics.card_back != "back_midnight" or not panel._back_buttons["back_midnight"].button_pressed or panel._back_buttons["back_classic"].button_pressed:
		push_error("picking an unlocked back should apply it and move the pressed state")
		failures += 1
	if changes != [["cardBack", "back_midnight"]]:
		push_error("cosmetic_changed should fire once with the pick, got %s" % [changes])
		failures += 1
	panel._on_pick("cardBack", "back_pinstripe")
	if Cosmetics.card_back == "back_pinstripe":
		push_error("a locked back must not be applied")
		failures += 1
	var green := Cosmetics.table_bg_color()
	panel._on_pick("table", "table_navy")
	if Cosmetics.table != "table_navy" or Cosmetics.table_bg_color() == green:
		push_error("picking an unlocked felt should change the table colour")
		failures += 1

	# The card back drives CardView's back; the table reads the felt.
	var card := CardView.new()
	root.add_child(card)
	card.setup(1, 0, 0, false)
	await process_frame
	if card.face_up or Cosmetics.card_back_entry()["id"] != "back_midnight":
		push_error("face-down card should draw the selected back (%s)" % Cosmetics.card_back)
		failures += 1
	card.queue_free()
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var felt: Color = table._board.felt_color
	if felt != Cosmetics.table_bg_color() or felt == green:
		push_error("table background should use the picked felt")
		failures += 1
	table.queue_free()

	# get_profile applies the server's equipped set; unknown ids are ignored.
	Cosmetics.apply_equipped({"cardBack": "back_sunrise", "table": "nonsense"})
	if Cosmetics.card_back != "back_sunrise" or Cosmetics.table != "table_navy":
		push_error("apply_equipped should take valid ids only")
		failures += 1

	# The lobby toggles the overlay and recolours its felt.
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if main._quests_panel.visible:
		push_error("quests overlay starts hidden")
		failures += 1
	main._on_toggle_quests()
	if not main._quests_panel.visible:
		push_error("quests button should open the overlay")
		failures += 1
	main._quests_panel.apply_profile(profile)
	if main._quests_panel.rows.size() != 5:
		push_error("lobby panel should take the profile")
		failures += 1
	main._on_cosmetic_changed("table", Cosmetics.table)
	if main._felt.color != Cosmetics.table_bg_color():
		push_error("lobby felt should follow the picked table")
		failures += 1
	main.queue_free()
	panel.queue_free()
	Cosmetics.reset()
	return failures


## Account linking: no token provider on Linux, so the lobby shows the guest
## label and hides both link buttons; the pure helpers behave.
## Send feedback: the form's rules, the device details it may send, the
## offline answer, and the More sheet's way in.
func _send_feedback_checks() -> int:
	var failures := 0
	var api = load("res://scripts/net/feedback_api.gd")
	if api.problem("  ok ") == "" or api.problem("Cards froze") != "":
		push_error("feedback needs at least 3 characters after trimming")
		failures += 1
	var details: Dictionary = api.device_details()
	for key in details.keys():
		if not ["app", "os", "model", "screen"].has(key):
			push_error("device details must not carry %s" % key)
			failures += 1
	if not api.describe(details).begins_with("Big Business "):
		push_error("device details line should start with the app name and version")
		failures += 1
	# Offline: nothing is sent and the draft is kept.
	if await api.send("bug", "Cards froze", true) != api.OFFLINE:
		push_error("sending offline should answer the offline sentence")
		failures += 1

	var panel = load("res://scripts/ui/feedback_panel.gd").new()
	panel.s = 1.0
	root.add_child(panel)
	await process_frame
	if panel.category() != "bug" or not panel._details_switch.button_pressed or not panel._send.disabled:
		push_error("feedback opens on Bug, details on, Send off until there is text")
		failures += 1
	panel._kinds._pick(1)
	if panel.category() != "idea" or panel._details_switch.button_pressed:
		push_error("an idea should not add device details by default")
		failures += 1
	panel._details_switch.button_pressed = true
	panel._kinds._pick(2)
	if not panel._details_switch.button_pressed:
		push_error("the player's own details choice should stand across kinds")
		failures += 1
	panel._edit.text = "x".repeat(1200)
	panel._on_text_changed()
	if panel._edit.text.length() != 1000 or panel._count.text != "1000 / 1000":
		push_error("feedback should stop at 1000 characters and show the count")
		failures += 1
	# A paste past the limit loses the pasted tail, never the player's own words after the caret.
	panel._edit.text = "x".repeat(990) + "END"
	panel._set_caret_index(990)
	panel._edit.insert_text_at_caret("y".repeat(50))
	panel._on_text_changed()
	if panel._edit.text.length() != 1000 or not panel._edit.text.ends_with("END"):
		push_error("a paste past the limit should keep the text after the caret")
		failures += 1
	if api.email_problem("") != "" or api.email_problem(" dana@example.com ") != "" or api.email_problem("dana at example") == "" or api.email_problem("dana@example") == "":
		push_error("email is optional, and a typed one must look like an address")
		failures += 1
	for bad in ["da na@x.com", "dana" + String.chr(0xa0) + "@x.com", "dana@x", "dana@.com", "a@b@c.com", "dana" + String.chr(0x202e) + "@x.com"]:
		if api.email_problem(bad) == "":
			push_error("email %s should be refused, as the server does" % bad)
			failures += 1
	if api.email_problem("Dana.Q@Example.co.uk") != "":
		push_error("an ordinary email should pass")
		failures += 1
	if await api.send("idea", "Dark mode please", false, "Dana", "dana@") != api.BAD_EMAIL:
		push_error("a bad email should be caught before sending")
		failures += 1
	if api.problem(String.chr(0x200b).repeat(5)) == "":
		push_error("invisible characters alone are not feedback")
		failures += 1
	panel._edit.text = "The market froze after I sold"
	panel._on_text_changed()
	if panel._send.disabled or panel._count.text != "":
		push_error("Send should be on with text, and the count quiet below the limit")
		failures += 1
	await panel._on_send()
	if not panel._note.visible or panel._note.text != api.OFFLINE or panel._edit.text.is_empty() or panel._thanks.visible:
		push_error("a failed send should say why and keep the draft")
		failures += 1
	# Name and email only once the app knows the player is 13 or older.
	panel.reset_view()
	await process_frame
	if not panel._age_box.visible or panel._contact_box.visible:
		push_error("with no age answer the sheet should ask the age, not show name and email")
		failures += 1
	panel.age_bracket = "under13"
	panel._show_age()
	if panel._contact_box.visible or not panel._kid_line.visible or panel._age_box.visible:
		push_error("a player under 13 should get the kind line, never name and email")
		failures += 1
	panel.age_bracket = "16plus"
	panel._show_age()
	if not panel._contact_box.visible or panel._kid_line.visible:
		push_error("a player 13 or older should see name and email")
		failures += 1
	panel.queue_free()

	var main = root.get_children().filter(func(n: Node) -> bool: return n.has_method("_open_feedback_sheet"))
	if main.is_empty():
		push_error("the lobby should offer Send feedback")
		failures += 1
	else:
		main[0]._open_feedback_sheet()
		if not main[0]._feedback_sheet.visible:
			push_error("Send feedback should open its sheet")
			failures += 1
		main[0]._feedback_panel.closed.emit()
		await create_timer(0.5).timeout
		if main[0]._feedback_sheet.visible:
			push_error("Close should hide the feedback sheet")
			failures += 1
	return failures


func _account_checks() -> int:
	var failures := 0
	var avail: Dictionary = SocialTokens.available()
	if avail.get("apple", true) or avail.get("google", true):
		push_error("SocialTokens.available() should be all false on %s, got %s" % [OS.get_name(), avail])
		failures += 1
	if SocialTokens.is_mobile():
		push_error("SocialTokens.is_mobile() should be false in the headless test")
		failures += 1
	if SocialTokens.request_apple() != "" or SocialTokens.request_google() != "":
		push_error("SocialTokens.request_* must return \"\" without a plugin")
		failures += 1

	var net: Node = root.get_node("Net")
	if net.describe_account_links({}) != "Guest account (device)":
		push_error("describe_account_links({}) should be the guest label")
		failures += 1
	if net.describe_account_links({"apple": false, "google": false, "device": true}) != "Guest account (device)":
		push_error("device-only links should be the guest label")
		failures += 1
	if net.describe_account_links({"apple": true, "google": false}) != "Signed in with Apple":
		push_error("apple-only links should say Signed in with Apple")
		failures += 1
	if net.describe_account_links({"apple": true, "google": true}) != "Signed in with Apple and Google":
		push_error("both links should list both providers")
		failures += 1
	# Offline: linking with an empty token or no session fails cleanly, and
	# the RPC wrapper returns {} instead of touching a null client.
	if await net.link_apple("") or await net.link_google("") or await net.unlink_apple() or await net.unlink_google():
		push_error("link/unlink must fail without a token or session")
		failures += 1
	if not (await net.get_account_links()).is_empty():
		push_error("get_account_links should be {} while offline")
		failures += 1
	# Provider persistence round-trip through user://net.cfg.
	var previous_provider: String = net.provider
	net.provider = "apple"
	net.save_settings()
	var cfg := ConfigFile.new()
	if cfg.load(net.SETTINGS_PATH) != OK or cfg.get_value("player", "provider", "") != "apple":
		push_error("provider should be saved under [player] provider")
		failures += 1
	net.provider = previous_provider
	net.save_settings()

	# WHY: loaded by path, not by class_name: the lobby uses the Net autoload,
	# which the class-name scan would otherwise pull into the graph as a cycle.
	var lobby = load("res://scripts/ui/main.gd").new()
	root.add_child(lobby)
	await process_frame
	await process_frame
	if lobby._account_label.text != "Guest account (device)":
		push_error("account row should show the guest label offline, got %s" % lobby._account_label.text)
		failures += 1
	if lobby._link_apple_button.visible or lobby._link_google_button.visible:
		push_error("link buttons must be hidden without a token provider")
		failures += 1
	lobby.queue_free()
	return failures


## Shop: rows from a fake catalog with prices in coins, coin stacks and
## Founder off without the store plugin (payments: tests/shop_flow.gd),
## Use / In use for owned skins, Restore purchases beside Founder, paid
## skins labelled in the quests picker, and Remote Config hiding the shop.
func _shop_checks() -> int:
	var failures := 0
	Cosmetics.reset()
	RemoteConfig.reset()
	if not Cosmetics.is_paid("back_gilded") or Cosmetics.is_paid("back_midnight") or not Cosmetics.is_table("table_walnut"):
		push_error("paid skins should be in the catalog and flagged paid")
		failures += 1
	var catalog := {
		"configured": true,
		"coins": 120,
		"owned": ["table_walnut"],
		"packs": [
			{"productId": "bb_coins_pocket", "name": "Pocket money", "coins": 500},
			{"productId": "bb_coins_stack", "name": "Coin stack", "coins": 1500},
		],
		"skins": [
			{"id": "back_gilded", "slot": "cardBack", "name": "Gilded", "coins": 400, "owned": false},
			{"id": "back_blueprint", "slot": "cardBack", "name": "Blueprint", "coins": 300, "owned": false},
			{"id": "table_walnut", "slot": "table", "name": "Walnut", "coins": 350, "owned": true},
		],
		"unlocks": [{"id": "founder", "name": "Founder", "productId": "bb_founder", "owned": false}],
	}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if not main._shop_button.visible or main._shop_panel.visible:
		push_error("shop button shows by default; the overlay starts hidden")
		failures += 1
	var shop = main._shop_panel
	shop.visible = true
	shop.apply_catalog(catalog)
	await process_frame
	if shop.rows.size() != 3:
		push_error("shop should list 3 skins, got %d" % shop.rows.size())
		failures += 1
	var gilded: Button = shop._row_by_id("back_gilded")["button"]
	var walnut: Button = shop._row_by_id("table_walnut")["button"]
	if gilded.text.strip_edges() != "400" or gilded.disabled:
		push_error("a skin shows its price in coins (got '%s', disabled %s)" % [gilded.text, gilded.disabled])
		failures += 1
	if shop.packs.size() != 2 or not shop.packs.all(func(t): return t.disabled) or not shop._founder_buy.visible or not shop._founder_buy.disabled:
		push_error("without the store plugin stacks and Founder are shown but cannot be bought")
		failures += 1
	if walnut.text != "Use" or walnut.disabled:
		push_error("an owned skin offers Use (got '%s')" % walnut.text)
		failures += 1
	if not shop._restore_button.visible or shop._restore_button.disabled:
		push_error("Restore purchases must be offered where Founder is sold")
		failures += 1
	# Using an owned skin applies at once (the server call fails offline and keeps it).
	await shop._use(shop._row_by_id("table_walnut"))
	if Cosmetics.table != "table_walnut" or walnut.text != "In use" or not walnut.disabled:
		push_error("Use should put the felt on and read In use (table %s, '%s')" % [Cosmetics.table, walnut.text])
		failures += 1
	main._on_cosmetic_changed("table", Cosmetics.table)
	if main._felt.color != Cosmetics.swatch_color("table_walnut"):
		push_error("the lobby felt should follow a shop felt")
		failures += 1
	failures += _check_button_sizes(shop, "shop")
	# A server answer without the skin turns Use back into its price.
	shop.apply_owned([])
	if walnut.text.strip_edges() != "350":
		push_error("a skin no longer owned should be offered for sale again")
		failures += 1
	# The quests picker labels paid skins instead of showing a points cost.
	var quests = main._quests_panel
	quests.apply_profile({"trackXp": 0, "unlocked": ["back_classic", "table_green"], "track": [], "equipped": {}})
	var picker_text := ""
	for b in quests.find_children("*", "Button", true, false):
		if String(b.text).begins_with("Gilded"):
			picker_text = b.text
			if not b.disabled:
				push_error("an unowned paid skin must be disabled in the picker")
				failures += 1
	if picker_text != "Gilded · shop":
		push_error("paid skin picker label should say shop, got '%s'" % picker_text)
		failures += 1
	# Remote Config hides the shop; tutorial auto-routing is read from it too.
	RemoteConfig.apply({"shopEnabled": false, "tutorialAutoRoute": true, "pushEnabled": "junk"})
	main._apply_remote_config()
	if main._shop_button.visible or main._shop_panel.visible:
		push_error("shopEnabled false should hide the shop")
		failures += 1
	if not RemoteConfig.tutorial_auto_route or not RemoteConfig.push_enabled:
		push_error("RemoteConfig.apply should take typed values and ignore junk")
		failures += 1
	if PushTokens.request_token() != "" or Purchases.available() or PushTokens.platform() != "":
		push_error("store and push plugins are absent on the desktop")
		failures += 1
	main.queue_free()
	RemoteConfig.reset()
	Cosmetics.reset()
	return failures


## Designer: framing and rendering pictures to the templates, the room deck
## on cards, and the panel showing the step that is missing.
func _designer_checks() -> int:
	var failures := 0
	var back_rect := CardArt.crop_rect(Vector2i(1000, 1000), "back", 1.0, Vector2(0.5, 0.5))
	if back_rect.size != Vector2i(714, 1000) or back_rect.position != Vector2i(143, 0):
		push_error("back crop should be the largest 5:7 box, centred (got %s)" % back_rect)
		failures += 1
	var win_rect := CardArt.crop_rect(Vector2i(1000, 1000), "c0", 2.0, Vector2(1.0, 0.0))
	if win_rect.size != Vector2i(500, 352) or win_rect.end.x != 1000 or win_rect.position.y != 0:
		push_error("a zoomed window crop should stay inside the picture (got %s)" % win_rect)
		failures += 1
	var picture := Image.create(900, 600, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.2, 0.5, 0.8))
	picture.fill_rect(Rect2i(300, 200, 300, 200), Color(0.9, 0.7, 0.1))
	for part in ["back", "c4"]:
		var img := CardArt.render(picture, part, 1.5, Vector2(0.4, 0.5))
		var bytes := CardArt.encode(img)
		if img.get_size() != CardArt.template_size(part) or img.get_format() != Image.FORMAT_RGB8:
			push_error("%s should render at its template size without alpha" % part)
			failures += 1
		if bytes.is_empty() or bytes.size() > CardArt.MAX_BYTES or CardArt.webp_size(bytes) != CardArt.template_size(part):
			push_error("%s should encode as a lossy WebP the server accepts (%d bytes, %s)" % [part, bytes.size(), CardArt.webp_size(bytes)])
			failures += 1

	# A room deck puts its pictures on the cards; the setting hides them.
	var hash := "f".repeat(64)
	var webp := CardArt.encode(CardArt.render(picture, "back"))
	if not CardArt.add_art(hash, Marshalls.raw_to_base64(webp)) or CardArt.texture(hash) == null:
		push_error("fetched art should be cached by hash")
		failures += 1
	CardArt.set_room_deck({"owner": "u1", "back": hash, "art": [null, null, hash, null, null, null]})
	if CardArt.back_texture() == null or CardArt.company_texture(2) == null or CardArt.company_texture(0) != null:
		push_error("the room deck should give the back and company 2 a picture, others none")
		failures += 1
	if CardArt.deck_hashes() != [hash] or CardArt.deck_owner() != "u1":
		push_error("deck hashes should be listed once and found in the cache")
		failures += 1
	var card := CardView.new()
	card.size = Vector2(CardView.W, CardView.H)
	root.add_child(card)
	card.setup(1, 2, 0, true)
	await process_frame
	card.setup(1, 2, 0, false)
	await process_frame
	card.queue_free()
	CardArt.show_custom = false
	if CardArt.back_texture() != null:
		push_error("turning custom decks off should show the standard back")
		failures += 1
	CardArt.own_look = true
	if CardArt.back_texture() == null:
		push_error("the player's own deck should show with other players' custom decks off")
		failures += 1
	CardArt.own_look = false
	CardArt.show_custom = true
	CardArt.clear_room_deck()
	if CardArt.back_texture() != null:
		push_error("leaving the room clears its deck")
		failures += 1
	DirAccess.remove_absolute("%s/%s.webp" % [CardArt.CACHE_DIR, hash])

	if load("res://scripts/net/designer_api.gd").clean_error("Error: Designer is not unlocked at reject (index.js:866:13(3))") != "Designer is not unlocked":
		push_error("server refusals should read as their message only")
		failures += 1

	# Loaded by path: these scripts use the Net autoload, which a --script run
	# only has once the tree is up.
	var panel = load("res://scripts/ui/designer_panel.gd").new()
	panel.size = Vector2(672, 1100)
	root.add_child(panel)
	await process_frame
	panel.apply_state({"enabled": true, "owned": false, "slots": 0, "blocker": "not_owned", "decks": [], "active": -1})
	if not panel._unlock_box.visible or panel._deck_box.visible or panel._age_box.visible:
		push_error("without the unlock the panel offers it and nothing else")
		failures += 1
	panel.apply_state({"enabled": true, "owned": true, "slots": 3, "blocker": "age_unknown", "decks": [], "active": -1})
	if not panel._age_box.visible or panel._unlock_box.visible or panel._deck_box.visible:
		push_error("with the unlock and no age the panel asks the age")
		failures += 1
	panel.apply_state({"enabled": true, "owned": true, "slots": 3, "blocker": "too_young", "decks": [], "active": -1})
	if not panel._blocked_label.visible or panel._deck_box.visible:
		push_error("too young to upload: say so, no decks")
		failures += 1
	var empty_deck := {"back": null, "backStatus": null, "art": [null, null, null, null, null, null], "artStatus": [null, null, null, null, null, null]}
	var deck0 := {"back": hash, "backStatus": "pending", "art": [null, null, null, null, null, null], "artStatus": [null, null, null, null, null, null]}
	panel.apply_state({"enabled": true, "owned": true, "slots": 3, "blocker": "", "decks": [deck0, empty_deck, empty_deck], "active": 0})
	await process_frame
	if not panel._deck_box.visible or panel._parts_list.get_child_count() != 7 or not panel._use_toggle.button_pressed:
		push_error("an unlocked adult sees 7 part rows for the active deck")
		failures += 1
	var first_row := _texts(panel._parts_list.get_child(0))
	if not first_row.has("Card back") or not first_row.has("Waiting for review"):
		push_error("the back row should show its review status, got '%s'" % [first_row])
		failures += 1
	failures += _check_button_sizes(panel, "designer")
	panel.open_editor(picture, "c1")
	await process_frame
	if not panel._editor.visible or panel._deck_box.visible or panel._preview.preview_art == null:
		push_error("picking a picture opens the framing editor with a live preview")
		failures += 1
	if panel.rendered().get_size() != CardArt.WINDOW_SIZE:
		push_error("the editor renders at the art-window template")
		failures += 1
	panel.close_editor()
	if panel._editor.visible or not panel._deck_box.visible or panel._preview.preview_art != null:
		push_error("cancel returns to the deck")
		failures += 1
	panel.queue_free()

	var shop = load("res://scripts/ui/shop_panel.gd").new()
	root.add_child(shop)
	await process_frame
	if shop._designer_button.visible:
		push_error("Designer comes with Founder; it has no door of its own before")
		failures += 1
	shop.apply_owned(["designer"])
	if not shop._designer_button.visible:
		push_error("who owns Designer can open it from the shop")
		failures += 1
	await shop._on_open_designer()
	await create_timer(0.6).timeout
	if not shop.designer_panel.visible or shop._deed_panel.visible:
		push_error("Designer opens over the shop")
		failures += 1
	if shop.designer_panel._status.text != "Connect to use Designer.":
		push_error("offline the Designer panel says to connect, got '%s'" % shop.designer_panel._status.text)
		failures += 1
	shop.queue_free()
	RemoteConfig.apply({"designerEnabled": false})
	if RemoteConfig.designer_enabled:
		push_error("Remote Config can switch Designer off")
		failures += 1
	RemoteConfig.reset()
	return failures


## Plus: the subscription row, host skins on the table, the Plus skin, the
## stats text and the larger Designer.
func _plus_checks() -> int:
	var failures := 0
	Cosmetics.reset()
	RemoteConfig.reset()
	if not Cosmetics.is_plus("back_ticker") or not Cosmetics.is_plus("table_slate") or Cosmetics.is_paid("back_ticker"):
		push_error("Plus skins are flagged plus, not paid")
		failures += 1
	Cosmetics.set_room_skins("back_ticker", "table_walnut")
	if Cosmetics.shown_card_back() != "back_ticker" or Cosmetics.table_bg_color() != Cosmetics.swatch_color("table_walnut") or Cosmetics.card_back != "back_classic":
		push_error("a Plus host's skins show on the table without changing your own")
		failures += 1
	var card := CardView.new()
	card.size = Vector2(CardView.W, CardView.H)
	root.add_child(card)
	card.setup(1, 0, 0, false)
	await process_frame
	card.queue_free()
	Cosmetics.set_room_skins("", "")
	if Cosmetics.shown_card_back() != "back_classic" or Cosmetics.shown_table() != "table_green":
		push_error("leaving the room restores your own skins")
		failures += 1

	var stats_script = load("res://scripts/ui/stats_panel.gd")
	var full_stats := {"plus": true, "games": 4, "wins": 1, "winRate": 25, "averageScore": 12.5, "bestScore": 20, "podiums": 3, "peopleGames": 2,
		"majorities": [0, 2, 0, 0, 1, 0], "recent": [{"rank": 2}, {"rank": 1}]}
	var locked_facts: Array = stats_script.facts({"plus": false, "games": 4, "wins": 1})
	if locked_facts != [["Games", "4"], ["Wins", "1"]] or not stats_script.note({"plus": false, "games": 4, "wins": 1}).contains("Plus shows"):
		push_error("without Plus the stats show games and wins and what Plus adds, got %s" % str(locked_facts))
		failures += 1
	var full_facts: Array = stats_script.facts(full_stats)
	if not full_facts.has(["Win rate", "25%"]) or not full_facts.has(["Recent places", "2 · 1"]) or not stats_script.note(full_stats).is_empty():
		push_error("Plus stats should list the breakdown, got %s" % str(full_facts))
		failures += 1
	var stats_panel = stats_script.new()
	root.add_child(stats_panel)
	await process_frame
	stats_panel.apply(full_stats)
	await process_frame
	var stats_texts := _texts(stats_panel)
	if not stats_texts.has("Win rate") or not stats_texts.has("25%") or not stats_texts.has("Majorities won") or not stats_texts.has("Foods"):
		push_error("the stats panel should show the figures and the majorities, got %s" % str(stats_texts))
		failures += 1
	stats_panel.queue_free()

	# Season standings: your own record sent twice shows once, lit; past the
	# top ten it is pinned under the list.
	var board_lobby = load("res://scripts/ui/main.gd").new()
	root.add_child(board_lobby)
	await process_frame
	board_lobby._show_board_rows([
		{"rank": 1, "name": "Maya", "score": 9, "wins": 2, "userId": "a"},
		{"rank": 2, "name": "Tal", "score": 7, "wins": 1, "userId": "me"},
		{"rank": 2, "name": "Tal", "score": 7, "wins": 1, "userId": "me", "mine": true}], "me")
	if _ranks(board_lobby._board_rows) != [1, 2] or board_lobby._board_mine.visible or not _texts(board_lobby._board_rows).has("1 win · you"):
		push_error("your record inside the top ten shows once and lit, got %s" % str(_ranks(board_lobby._board_rows)))
		failures += 1
	var long_board := []
	for i in 10:
		long_board.append({"rank": i + 1, "name": "P%d" % i, "score": 50 - i, "wins": 3, "userId": "u%d" % i})
	long_board.append({"rank": 57, "name": "Tal", "score": 1, "wins": 0, "userId": "me", "mine": true})
	board_lobby._show_board_rows(long_board, "me")
	await process_frame
	if _ranks(board_lobby._board_rows).size() != 10 or _ranks(board_lobby._board_mine) != [57] or not board_lobby._board_mine.visible:
		push_error("a place past the top ten is pinned under the list")
		failures += 1
	if board_lobby._short_count(9999) != "9999" or board_lobby._short_count(12345) != "12.3k" or board_lobby._short_count(20000) != "20k":
		push_error("XP figures from 10,000 on are rounded to thousands")
		failures += 1
	board_lobby.queue_free()

	# A wrapped Market keeps one pitch: the second row lies a full row lower.
	var table_script = load("res://scripts/ui/table.gd")
	if not is_equal_approx(table_script._market_pos(0, 5).y, table_script._market_pos(0, 6).y) or not is_equal_approx(table_script._market_pos(5, 6).y - table_script._market_pos(0, 6).y, 72.0):
		push_error("Market rows keep their pitch when the Market wraps")
		failures += 1
	if SeatView.short_name({"name": "Maximilian-Alexander"}, 9) != "Maximili…" or SeatView.short_name({"name": "Broker Bo", "isBot": true}) != "Bo":
		push_error("short_name cuts long names and keeps a bot's last word")
		failures += 1

	var shop = load("res://scripts/ui/shop_panel.gd").new()
	root.add_child(shop)
	await process_frame
	var catalog := {"configured": true, "owned": [], "skins": [], "unlocks": [
		{"id": "designer", "name": "Designer", "productId": "bb_designer", "owned": false},
		{"id": "plus", "name": "Plus", "productId": "bb_plus_monthly", "owned": false}]}
	shop.apply_catalog(catalog)
	if shop._plus_box.visible:
		push_error("Plus stays hidden while Remote Config does not offer it")
		failures += 1
	RemoteConfig.apply({"plusEnabled": true})
	shop.apply_catalog(catalog)
	await process_frame
	if not shop._plus_box.visible or shop._plus_button.text != "Subscribe" or not shop._plus_button.disabled:
		push_error("offered Plus shows Subscribe, disabled without the store plugin")
		failures += 1
	failures += _check_button_sizes(shop, "shop with Plus")
	RemoteConfig.reset()
	catalog["owned"] = ["plus"]
	catalog["unlocks"][1]["owned"] = true
	shop.apply_catalog(catalog)
	if not shop._plus_box.visible or shop._plus_button.text != "Plus active":
		push_error("a member always sees Plus as active")
		failures += 1
	shop.queue_free()

	var panel = load("res://scripts/ui/designer_panel.gd").new()
	panel.size = Vector2(672, 1100)
	root.add_child(panel)
	await process_frame
	var empty := {"back": null, "backStatus": null, "art": [null, null, null, null, null, null], "artStatus": [null, null, null, null, null, null]}
	var decks := []
	for i in 10:
		decks.append(empty)
	panel.apply_state({"enabled": true, "owned": true, "plus": true, "publicDeck": true, "slots": 10, "blocker": "", "decks": decks, "active": 0})
	await process_frame
	var shown: int = panel._slot_buttons.filter(func(b): return b.visible).size()
	if shown != 10 or not panel._public_toggle.visible or not panel._public_toggle.button_pressed:
		push_error("Plus shows ten decks and the quick play switch (got %d decks)" % shown)
		failures += 1
	failures += _check_button_sizes(panel, "designer with Plus")
	panel.apply_state({"enabled": true, "owned": true, "plus": false, "slots": 3, "blocker": "", "decks": [empty, empty, empty], "active": -1})
	if panel._public_toggle.visible:
		push_error("the quick play switch is Plus only")
		failures += 1
	panel.queue_free()
	Cosmetics.reset()
	return failures


func _club_checks() -> int:
	var failures := 0
	var api = load("res://scripts/net/clubs_api.gd")
	var panel_script = load("res://scripts/ui/clubs_panel.gd")
	var panel = panel_script.new()
	panel.size = Vector2(672, 1100)
	root.add_child(panel)
	panel.apply_state({"club": null, "league": [], "max": 30}, {"clubs": [{"id": "c1", "name": "Bold Ventures 7", "count": 3, "max": 30}]})
	await process_frame
	var texts := _texts(panel)
	if not texts.has("Start club") or not texts.has("Join") or not texts.has("Bold Ventures 7") or not texts.has("3 of 30 members"):
		push_error("without a club the panel offers start and join, got %s" % [texts])
		failures += 1
	failures += _small_buttons(panel, "clubs (no club)")
	var none := {"club": null, "league": [], "max": 30}
	if not panel._create.disabled or panel._name_note.text != api.NAME_NOTE or panel._name_edit.max_length != api.NAME_MAX:
		push_error("a club needs a name before it can start")
		failures += 1
	var field: LineEdit = panel._name_edit
	field.grab_focus()
	field.text = " Wolf  Pack "
	field.caret_column = 3
	field.text_changed.emit(field.text)
	panel._note_name("Pick a different name.")
	panel.apply_state(none, {"clubs": []})
	if panel._name_edit != field or field.text != " Wolf  Pack " or not field.has_focus() or field.caret_column != 3 or panel._create.disabled \
			or panel._name_note.text != "Pick a different name." or _texts(panel).has("Join") or panel._content.get_child(0) != panel._form:
		push_error("fresh data must leave the field being typed in, and what is wrong with it, alone")
		failures += 1
	await panel._on_create()
	if not panel._name_note.text in [api.OFFLINE, api.FAILED] or panel._create.disabled or panel._create.text != "Start club" or field.text != " Wolf  Pack " or not field.editable:
		push_error("a club that cannot start says why under the name and keeps it, got %s" % panel._name_note.text)
		failures += 1
	field.release_focus()
	panel.visible = false
	panel._refuse("That name is taken. Try another.")
	var hidden_focus := field.has_focus()
	panel.visible = true
	panel._refuse("That name is taken. Try another.")
	if hidden_focus or not field.has_focus():
		push_error("a refused club name takes the keyboard only while the sheet is open")
		failures += 1
	field.text = " W "
	field.text_changed.emit(field.text)
	if not panel._create.disabled or panel._name_note.text != api.NAME_NOTE:
		push_error("typing brings the note back, and one letter is no name")
		failures += 1
	panel.apply_state({"club": {"id": "c1", "name": "Bold Ventures 7", "role": "owner", "rank": 2, "score": 40,
		"members": [{"userId": "u2", "name": "bob", "role": "member", "week": 25}, {"userId": "u1", "name": "alice", "role": "owner", "week": 15}]},
		"league": [{"id": "c9", "name": "Grand Guild 3", "score": 60, "rank": 1}, {"id": "c1", "name": "Bold Ventures 7", "score": 40, "rank": 2}], "max": 30})
	await process_frame
	if is_instance_valid(panel._form):
		push_error("in a club there is no start form")
		failures += 1
	texts = _texts(panel)
	if not texts.has("40 points this week, place 2 in the league. 2 of 30 members.") or not texts.has("Remove") or not texts.has("Bold Ventures 7") or not texts.has("40") or not texts.has("Your club") or _ranks(panel) != [1, 2] or not texts.has("Leave club"):
		push_error("in a club the panel shows members, points and the league, got %s" % [texts])
		failures += 1
	failures += _small_buttons(panel, "clubs (member)")
	if panel_script._may_remove("admin", "admin") or not panel_script._may_remove("owner", "admin"):
		push_error("club remove rules should match the server")
		failures += 1
	panel.queue_free()
	return failures


## The places shown by the standings rows under a node, top to bottom.
func _ranks(node: Node) -> Array:
	var out := []
	for c in node.find_children("*", "PanelContainer", true, false):
		if c.has_meta("rank"):
			out.append(int(c.get_meta("rank")))
	return out


## Every label and button text under a node.
func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for c in node.find_children("*", "", true, false):
		if c is Label or c is Button:
			out.append(String(c.text))
	return out


## Visible buttons shorter than the 48 px touch target.
func _small_buttons(node: Node, what: String) -> int:
	var bad := 0
	for c in node.find_children("*", "BaseButton", true, false):
		if c.is_visible_in_tree() and c.size.y < 48:
			push_error("%s: button '%s' is %d px tall" % [what, String(c.get("text")), int(c.size.y)])
			bad += 1
	return bad


## A watcher's view (no seat): the table shows every seat as an opponent,
## no hand and no move buttons.
func _watch_checks() -> int:
	var failures := 0
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	var v := {
		"you": null,
		"seats": [
			{"id": "a", "name": "Ana", "isBot": false, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
			{"id": "b", "name": "Broker Bo", "isBot": true, "connected": true, "handCount": 3, "portfolio": [], "bronze": 10, "gold": 0, "tokens": []},
		],
		"market": [], "supplyCount": 31, "removedCount": 5, "active": 0, "phase": "take", "turn": 1,
		"tookCompany": null, "tokens": [null, null, null, null, null, null], "seq": 0, "deadline": 0,
		"drawCost": null, "legal": [], "result": null,
	}
	table._on_view(v)
	await process_frame
	if table._me_view.visible:
		push_error("a watcher has no seat of their own")
		failures += 1
	for b in table.find_children("*", "Button", true, false):
		if b is CardView and b.is_visible_in_tree() and b.face_up and b.selectable:
			push_error("a watcher must have no playable cards")
			failures += 1
			break
	if not String(table._prompt.text).begins_with("Watching."):
		push_error("a watcher's prompt says they are watching, got '%s'" % table._prompt.text)
		failures += 1
	table.queue_free()
	return failures


## Profile: the level maths and number formats, the screen opening from the
## HUD avatar, each `apply_*` filling its rows, the Plus panel's three
## states, the card turning over, and rows that lead to other screens.
func _profile_checks() -> int:
	var failures := 0
	if Leveling.span(1) != Vector2i(0, 50) or Leveling.span(3) != Vector2i(200, 450) or Leveling.span(0) != Vector2i(0, 50):
		push_error("Leveling.span must match the server's 50 * (level - 1)^2")
		failures += 1
	var panel_script = load("res://scripts/ui/profile_panel.gd")
	if panel_script.thousands(1234567) != "1,234,567" or panel_script.thousands(999) != "999" or panel_script.thousands(-1000) != "-1,000":
		push_error("thousands() groups digits in threes")
		failures += 1
	if panel_script.compact(950) != "950" or panel_script.compact(1250) != "1.2k" or panel_script.compact(12999) != "12k" or panel_script.compact(3400000) != "3.4m":
		push_error("compact() shortens counts for a chip")
		failures += 1
	if panel_script.ordinal(1) != "1st" or panel_script.ordinal(2) != "2nd" or panel_script.ordinal(3) != "3rd" or panel_script.ordinal(11) != "11th" or panel_script.ordinal(23) != "23rd":
		push_error("ordinal() must handle the teens")
		failures += 1
	if panel_script._number(26.0) != "26" or panel_script._number(12.5) != "12.5" or panel_script._number(12345.6) != "12,345.6" or panel_script._number(9.96) != "10":
		push_error("_number() shows one decimal only when there is one, with thousands grouped")
		failures += 1

	var net: Node = root.get_node("Net")
	var previous_name: String = net.display_name
	var previous_named: bool = net.named
	net.display_name = "Tal"
	net.named = true
	RemoteConfig.reset()
	Cosmetics.reset()
	var lobby = load("res://scripts/ui/main.gd").new()
	root.add_child(lobby)
	lobby.size = Vector2(720, 1560)
	await process_frame
	await process_frame
	lobby._set_online_buttons(true)
	for code in ["ABC", "ABC01I", "ABCO23", "ABC2345", "abc-234"]:
		lobby._code_edit.text = code
		lobby._code_edit.text_changed.emit(code)
		if lobby._join_button.disabled != (code != "abc-234"):
			push_error("Unexpected Join availability for " + code)
			failures += 1
	lobby._joining = true
	lobby._sync_join()
	if not lobby._join_button.disabled or lobby._code_edit.editable:
		push_error("A pending join must prevent edits and duplicate submissions")
		failures += 1
	lobby._on_server_error(net.UNREACHABLE_TEXT)
	lobby._joining = false
	lobby._sync_join()
	if lobby._join_hint.text != net.UNREACHABLE_TEXT or lobby._join_button.disabled:
		push_error("An unreachable server should offer a retry with the same code")
		failures += 1
	lobby._joining = true
	lobby._on_server_error("join failed: room full")
	lobby._joining = false
	lobby._sync_join()
	if not lobby._join_hint.text.contains("full"):
		push_error("A full room should explain why the player cannot join")
		failures += 1
	lobby._code_edit.text_changed.emit("ABC234")
	if lobby._join_hint.text.contains("full"):
		push_error("Editing a room code should clear the prior error")
		failures += 1
	lobby._set_online_buttons(false)
	if lobby._code_edit.text != "ABC234" or not lobby._join_button.disabled:
		push_error("A formatted room code should normalize and stay disabled offline")
		failures += 1
	var profile = lobby._profile_panel
	if profile.visible or lobby._name_label.text != "Tal":
		push_error("the lobby starts with the profile closed and the name on the HUD")
		failures += 1
	if lobby._profile_button.size.x < 48 or lobby._profile_button.size.y < 48:
		push_error("the HUD avatar and name must be a full touch target, got %s" % lobby._profile_button.size)
		failures += 1
	lobby._profile_button.pressed.emit()
	await process_frame
	await process_frame
	if not profile.visible or profile.card.player_name != "Tal" or not profile.card.face_up:
		push_error("a tap on the HUD avatar opens the profile on the card's face")
		failures += 1
	# Offline: nothing is known yet, and the name cannot be changed.
	if profile._rows["games"].value != profile.UNKNOWN or not profile._rename_button.disabled or not profile._account_label.text.begins_with("Not connected"):
		push_error("an offline profile shows dashes, says so and disables Change name")
		failures += 1

	lobby._apply_progress({"level": 7, "xp": 2000, "gamesPlayed": 1234, "wins": 56, "bestRank": 1, "streak": 1}, false)
	await process_frame
	if profile.card.level != 7 or profile._xp_label.text != "2,000 / 2,450 XP":
		push_error("the profile shows the level and XP the lobby holds, got level %d and '%s'" % [profile.card.level, profile._xp_label.text])
		failures += 1
	if profile._xp_bar.min_value != 1800 or profile._xp_bar.max_value != 2450:
		push_error("the XP bar spans the current level")
		failures += 1
	if profile._rows["games"].value != "1,234" or profile._rows["wins"].value != "56" or profile._rows["best"].value != "1st place" or profile._rows["streak"].value != "1 day":
		push_error("the record rows show the progress, got %s" % [[profile._rows["games"].value, profile._rows["best"].value, profile._rows["streak"].value]])
		failures += 1
	profile.apply_progress({"level": 1, "xp": 0, "gamesPlayed": 0, "wins": 0, "bestRank": 0, "streak": 0})
	if profile._rows["best"].value != "No games yet" or profile._rows["streak"].value != "0 days":
		push_error("a new player's record reads 'No games yet'")
		failures += 1

	profile.apply_season([{"rank": 1, "score": 900, "userId": "someone"}, {"rank": 1204, "score": 310, "mine": true}])
	if profile._rows["season"].value != "#1,204 · 310 pts":
		push_error("the season row shows the player's own rank and points, got '%s'" % profile._rows["season"].value)
		failures += 1
	profile.apply_season([])
	if profile._rows["season"].value != "No season games yet":
		push_error("the season row says so when the player is not on the board")
		failures += 1
	profile.apply_club({"club": {"name": "Golden Brokers"}})
	if profile._rows["club"].value != "Golden Brokers" or profile.card.tagline != "Golden Brokers":
		push_error("the club is on its row and on the card")
		failures += 1
	profile.apply_club({"club": null})
	if profile._rows["club"].value != "None yet" or profile.card.tagline != "Independent investor":
		push_error("without a club the card reads 'Independent investor'")
		failures += 1
	if not profile._rows["look"].value.contains(Cosmetics.name_of(Cosmetics.card_back)):
		push_error("the look row names the equipped card back")
		failures += 1

	# Plus: hidden while not on offer, a line about it when it is, the
	# breakdown for a member.
	profile.apply_stats({"plus": false, "games": 4, "wins": 1})
	if profile._plus_panel.visible:
		push_error("the Plus panel stays hidden while Remote Config does not offer Plus")
		failures += 1
	RemoteConfig.apply({"plusEnabled": true})
	profile.apply_stats({"plus": false, "games": 4, "wins": 1})
	if not profile._plus_panel.visible or not profile._plus_teaser.visible or profile._plus_rows.visible:
		push_error("offered Plus shows its line and the See Plus button")
		failures += 1
	# The line leads to the shop, so it goes when the shop is switched off.
	RemoteConfig.apply({"plusEnabled": true, "shopEnabled": false})
	profile.apply_stats({"plus": false, "games": 4, "wins": 1})
	if profile._plus_panel.visible:
		push_error("the Plus line must not lead to a shop that is switched off")
		failures += 1
	RemoteConfig.reset()
	profile.apply_stats({"plus": true, "games": 4, "wins": 1, "winRate": 25, "averageScore": 12.5, "bestScore": 20, "podiums": 3, "peopleGames": 2,
		"majorities": [0, 2, 0, 0, 1, 0], "recent": [{"rank": 2}, {"rank": 1}]})
	await process_frame
	if not profile._plus_rows.visible or profile._plus_teaser.visible or profile._rows["win_rate"].value != "25%" or profile._rows["average"].value != "12.5":
		push_error("a member sees the breakdown, got '%s' '%s'" % [profile._rows["win_rate"].value, profile._rows["average"].value])
		failures += 1
	if profile._majority_counts != [0, 2, 0, 0, 1, 0] or profile._recent_ranks != [2, 1]:
		push_error("majorities and recent finishes are read from get_stats")
		failures += 1

	# Worst case: nothing may push a row wider than its panel.
	profile.apply_club({"club": {"name": "The Extraordinarily Long Named Investors Club"}})
	profile.apply_season([{"rank": 1234567, "score": 98765432, "mine": true}])
	await process_frame
	await process_frame
	for key in ["club", "season", "look", "games"]:
		var row = profile._rows[key]
		if row.size.x > profile._content.size.x + 1 or row._value.size.x < 8:
			push_error("the %s row must fit its panel and keep its value visible (row %s, value %s)" % [key, row.size, row._value.size])
			failures += 1
	if profile._content.size.x > profile.size.x - 16:
		push_error("the profile must not grow wider than the screen (%s in %s, lobby %s)" % [profile._content.size, profile.size, lobby.size])
		failures += 1
	for b in profile.find_children("*", "Button", true, false):
		if b is CardView or not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if b.size.x < 48 or b.size.y < 48:
			push_error("profile button '%s' is %s, under the 48 px touch target" % [b.text, b.size])
			failures += 1

	# The card turns over to the equipped back and comes back on reopen.
	profile.card.pressed.emit()
	await create_timer(0.5).timeout
	if profile.card.face_up or not profile.card._back_view.visible:
		push_error("a tap turns the investor card over to the card back")
		failures += 1
	profile.close()
	await create_timer(0.3).timeout
	if profile.visible:
		push_error("Close hides the profile")
		failures += 1
	lobby._open_profile()
	await process_frame
	if not profile.card.face_up:
		push_error("the profile opens on the card's face every time")
		failures += 1

	# Rows that belong to other screens close the profile and open them.
	var went: Array[String] = []
	profile.navigate.connect(func(to: String) -> void: went.append(to))
	profile._rows["club"].pressed.emit()
	await create_timer(0.3).timeout
	if went != ["clubs"] or profile.visible:
		push_error("the Club row closes the profile and opens the clubs, got %s" % [went])
		failures += 1

	# Closed on its way in and opened again: the profile turns round and
	# still ends in its place.
	profile.open()
	await create_timer(0.1).timeout
	profile.close()
	await create_timer(0.05).timeout
	profile.open()
	await create_timer(0.7).timeout
	var landed: Vector2 = (profile._hero.size - profile.card.size) / 2.0 - Vector2(0, lobby._px(3))
	if not profile.visible or absf(profile.position.y) > 0.5 or profile.card.position.distance_to(landed) > 1.0:
		push_error("a reopened profile lands in place (at %s, card %s, expected %s)" % [profile.position, profile.card.position, landed])
		failures += 1
	profile.close()
	await create_timer(0.4).timeout

	# A name a moderator locked: no answer ({}) changes nothing.
	profile.apply_account({"device": true, "username": "Tal", "named": true, "nameLocked": true})
	profile.apply_account({})
	var locked: bool = profile._name_locked and profile._rename_button.disabled
	profile.apply_account({"device": true, "username": "Tal", "named": true})
	if not locked or profile._name_locked:
		push_error("the profile follows the account's name lock")
		failures += 1

	# An account that has not picked a name shows a stand-in, never the
	# random string the server made, and has nothing to copy.
	net.display_name = "NmnqzZdeZg"
	lobby._set_named(false)
	lobby._open_profile()
	await process_frame
	if lobby._name_label.text != "New investor" or profile.card.player_name != "" or not profile._copy_button.disabled:
		push_error("an unnamed account shows 'New investor' on the HUD and no name on the card, got '%s' and '%s'" % [lobby._name_label.text, profile.card.player_name])
		failures += 1
	lobby._set_named(true)
	if lobby._name_label.text != "NmnqzZdeZg" or profile.card.player_name != "NmnqzZdeZg":
		push_error("a named account shows its name")
		failures += 1
	lobby.queue_free()
	net.display_name = previous_name
	net.named = previous_named
	net.save_settings()
	RemoteConfig.reset()
	return failures


## The name step: the typed-name rules the client checks, first launch
## (asked only when the server says the account is unnamed, no way out but
## a name unless saving fails for an outage) and renaming from the profile.
func _name_step_checks() -> int:
	var failures := 0
	# WHY by path: NamesApi uses the Net autoload, which is not there yet when
	# this script is compiled.
	var names = load("res://scripts/net/names_api.gd")
	if names.clean("  Tal \t  M  ") != "Tal M" or names.clean("   ") != "":
		push_error("names.clean trims and collapses blanks, got '%s'" % names.clean("  Tal \t  M  "))
		failures += 1
	if names.problem("a") != names.TOO_SHORT or names.problem(" a ") != names.TOO_SHORT or names.problem("Bo") != "" or names.problem("Tal") != "":
		push_error("names.problem refuses under two characters only")
		failures += 1
	var say := func(said: String) -> String: return names.sentence(said, names.OFFLINE, names.BUSY, names.FAILED)
	if say.call("Not connected") != names.OFFLINE or say.call("too many requests") != names.BUSY \
			or say.call("That name is taken. Try another.") != "That name is taken. Try another." or say.call("internal error at line 3") != names.FAILED:
		push_error("names.sentence keeps the server's sentences and replaces the rest")
		failures += 1
	# The server's sentences must survive the cut that drops the stack trace.
	var api = load("res://scripts/net/designer_api.gd")
	for sentence in ["Too short. Use 2 to 16 characters.", "Too long. Use 2 to 16 characters.", "Use letters from one alphabet.", "Use a single space, - or _ between words only.", "Use letters, and no more than 6 numbers.", "A moderator set this name. It cannot be changed."]:
		if say.call(api.clean_error("Error: %s at reject (index.js:868:13(3))" % sentence)) != sentence:
			push_error("the refusal '%s' should reach the player whole" % sentence)
			failures += 1
	if api.clean_error("Error: Look at this at reject (index.js:1:1(1))") != "Look at this":
		push_error("clean_error cuts at the stack trace, not inside the sentence")
		failures += 1

	var net: Node = root.get_node("Net")
	# WHY: with a server listening, the saves below would rename a real account.
	if net.is_connected_to_server():
		push_error("the smoke test needs no server on 127.0.0.1:7350")
		return failures + 1
	var short_answer: String = await names.save("a")
	var offline_answer: String = await names.save("Tal")
	if short_answer != names.TOO_SHORT or offline_answer != names.OFFLINE:
		push_error("saving fails cleanly when too short or offline, got '%s' and '%s'" % [short_answer, offline_answer])
		failures += 1

	var previous_name: String = net.display_name
	var previous_named: bool = net.named
	net.display_name = "xQzRandomName"
	# What a new install holds, and what "Not now" leaves for the next lobby.
	net.named = false
	var lobby = load("res://scripts/ui/main.gd").new()
	root.add_child(lobby)
	lobby.size = Vector2(720, 1560)
	await process_frame
	await process_frame
	var prompt = lobby._name_prompt
	if prompt.is_open() or prompt.visible:
		push_error("the name step is not shown before the server says the account is new")
		failures += 1
	if lobby._name_label.text != "New investor" or lobby._connected_text() != "Connected":
		push_error("a lobby built before the account's answer shows a stand-in, got '%s'" % lobby._name_label.text)
		failures += 1
	# A server from before set_name sends no `named`; a named account sends true.
	lobby._ask_name_if_new({"username": "xQzRandomName"})
	lobby._ask_name_if_new({"username": "Tal", "named": true})
	if not net.named:
		push_error("the account's answer is kept for the next lobby")
		failures += 1
	lobby._ask_name_if_new({})
	if prompt.is_open() or not net.named:
		push_error("only an account marked unnamed is asked for a name, and no answer changes nothing")
		failures += 1
	lobby._ask_name_if_new({"username": "xQzRandomName", "named": false})
	await process_frame
	await process_frame
	if not prompt.is_open() or not prompt.visible or not prompt.required or prompt._cancel.visible or prompt._title.text != "Pick a name":
		push_error("a new account gets the name step with no Cancel")
		failures += 1
	if lobby._name_label.text != "New investor":
		push_error("the HUD shows a stand-in, not the random name, got '%s'" % lobby._name_label.text)
		failures += 1
	if prompt._edit.text != "" or not prompt._save.disabled or prompt._note.text != names.RULES:
		push_error("the random name is not offered back, an empty field cannot be saved and the rules are shown (field '%s', note '%s')" % [prompt._edit.text, prompt._note.text])
		failures += 1
	# Tab and the arrow keys stay on the sheet, away from the lobby behind it.
	if prompt._edit.find_next_valid_focus() != prompt._save or prompt._save.find_next_valid_focus() != prompt._edit \
			or prompt._save.find_valid_focus_neighbor(SIDE_BOTTOM) != prompt._edit or prompt._edit.find_prev_valid_focus() != prompt._save:
		push_error("focus must go round the name step's own controls")
		failures += 1
	# No way round a required step: a tap outside the sheet does nothing.
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.button_index = MOUSE_BUTTON_LEFT
	# A tap: down, then up.
	outside.pressed = true
	prompt.gui_input.emit(outside)
	outside.pressed = false
	prompt.gui_input.emit(outside)
	if not prompt.is_open():
		push_error("a tap outside must not close the required name step")
		failures += 1
	# The tap put the keyboard away; Tab or Enter must come back to the
	# field, not reach the lobby's buttons behind the sheet.
	for key in [KEY_TAB, KEY_ENTER]:
		if key == KEY_ENTER:
			lobby._buttons[0].grab_focus()
		else:
			prompt._edit.release_focus()
		var press := InputEventKey.new()
		press.keycode = key
		press.physical_keycode = key
		press.pressed = true
		Input.parse_input_event(press)
		await process_frame
		await process_frame
		if root.gui_get_focus_owner() != prompt._edit or lobby._in_lobby or not prompt.is_open():
			push_error("a focus key pressed outside the name step returns to its field (key %s, focus %s)" % [key, root.gui_get_focus_owner()])
			failures += 1
	prompt._edit.text = "T"
	prompt._edit.text_changed.emit("T")
	if not prompt._save.disabled or prompt._card.player_name != "T":
		push_error("one character is shown on the card but cannot be saved")
		failures += 1
	prompt._edit.text = "  Tal  "
	prompt._edit.text_changed.emit("  Tal  ")
	if prompt._save.disabled or prompt._card.player_name != "Tal":
		push_error("a name can be saved, and the card shows it cleaned")
		failures += 1
	# The card keeps the logo's tilt (a container would have reset it).
	await process_frame
	if absf(prompt._card.rotation - deg_to_rad(LogoTitle.TILT_DEG)) > 0.001 or prompt._card.size.y < 100:
		push_error("the name step's card is tilted and large enough to read (rotation %s, size %s)" % [prompt._card.rotation, prompt._card.size])
		failures += 1
	failures += _check_button_sizes(prompt, "name step")
	# A refusal about the name keeps the player on the step.
	prompt._show_error("That name is taken. Try another.")
	if prompt._note.text != "That name is taken. Try another." or prompt._cancel.visible:
		push_error("a taken name is said under the field, with still no way round the step")
		failures += 1
	prompt._edit.text_changed.emit("Tal M")
	if prompt._note.text != names.RULES:
		push_error("typing replaces the error with the rules")
		failures += 1
	# Two refusals in a row leave the field where it was.
	await create_timer(0.4).timeout
	var field_x: float = prompt._edit.position.x
	prompt._show_error("Pick a different name.")
	await create_timer(0.07).timeout
	prompt._show_error("Pick a different name.")
	await create_timer(0.4).timeout
	if absf(prompt._edit.position.x - field_x) > 0.5:
		push_error("a second shake must not leave the field shifted (at %s, was %s)" % [prompt._edit.position.x, field_x])
		failures += 1
	# Offline: saving fails, and only then the step can be put off.
	prompt._edit.text = "Tal"
	prompt._edit.text_changed.emit("Tal")
	await prompt._on_save()
	if not prompt.is_open() or prompt._note.text != names.OFFLINE or not prompt._cancel.visible or prompt._cancel.text != "Not now" or prompt._save.text != "Let's play":
		push_error("an outage at first launch offers 'Not now', got '%s'" % prompt._note.text)
		failures += 1
	failures += _check_button_sizes(prompt, "name step with Not now")
	var events: Array[String] = []
	prompt.cancelled.connect(func() -> void: events.append("cancelled"))
	prompt.saved.connect(func(n: String) -> void: events.append("saved " + n))
	prompt._cancel.pressed.emit()
	await create_timer(0.3).timeout
	if prompt.is_open() or prompt.visible or events != ["cancelled"]:
		push_error("'Not now' closes the name step")
		failures += 1
	# Still unnamed after "Not now": the profile's Change name starts empty,
	# never from the random name, and a lobby built later shows the stand-in.
	if net.named or lobby._name_label.text != "New investor":
		push_error("'Not now' leaves the account unnamed")
		failures += 1
	lobby._open_profile()
	await process_frame
	lobby._profile_panel.rename_requested.emit()
	await process_frame
	if not prompt.is_open() or prompt.required or not prompt._cancel.visible or prompt._title.text != "Pick a name" or prompt._edit.text != "" or not prompt._save.disabled:
		push_error("an unnamed player's Change name starts empty with Cancel, got '%s' / '%s'" % [prompt._title.text, prompt._edit.text])
		failures += 1
	prompt._cancel.pressed.emit()
	await create_timer(0.2).timeout

	# With the keyboard up the card gives up height and stays on screen.
	# WHY the resize: the lobby measures the keyboard against the screen.
	var screen: Vector2 = lobby.get_viewport_rect().size
	lobby.size = screen
	lobby._ask_name_if_new({"username": "xQzRandomName", "named": false})
	await create_timer(0.5).timeout
	var tall: float = prompt._card.size.y
	var keys: float = roundf(screen.y * 0.45)
	lobby.keyboard_override = keys
	await create_timer(0.3).timeout
	var card_top: float = prompt._card.get_global_rect().position.y
	var buttons_bottom: float = prompt._actions.get_global_rect().end.y
	if lobby.position.y >= 0.0 or prompt._card.size.y >= tall or card_top < 0.0 or buttons_bottom > screen.y - keys + 1.0:
		push_error("with the keyboard up the name step's card shrinks and stays in view (screen %s, lobby y %s, card %s -> %s, top %s, buttons end %s)" % [screen, lobby.position.y, tall, prompt._card.size.y, card_top, buttons_bottom])
		failures += 1
	lobby.keyboard_override = -1.0
	await create_timer(0.5).timeout
	if absf(prompt._card.size.y - tall) > 1.0 or absf(lobby.position.y) > 0.5:
		push_error("the name step returns to its size when the keyboard goes down")
		failures += 1
	lobby.size = Vector2(720, 1560)
	prompt._show_error(names.OFFLINE)
	prompt._cancel.pressed.emit()
	await create_timer(0.2).timeout
	lobby._profile_panel.close()

	# Renaming from the profile: Cancel is there, and the same name saves nothing.
	net.display_name = "Tal"
	lobby._set_named(true)
	lobby._open_profile()
	await process_frame
	lobby._profile_panel.rename_requested.emit()
	await process_frame
	if not prompt.is_open() or prompt.required or not prompt._cancel.visible or prompt._cancel.text != "Cancel" or prompt._title.text != "Change your name" or prompt._edit.text != "Tal":
		push_error("Change name opens the step with the current name and Cancel")
		failures += 1
	events.clear()
	await prompt._on_save()
	if prompt.is_open() or events != ["cancelled"]:
		push_error("saving the name the player already has changes nothing, got %s" % [events])
		failures += 1
	# A tap outside the sheet cancels a change of name, unless a new name
	# was typed: then it only puts the keyboard away.
	lobby._profile_panel.rename_requested.emit()
	await process_frame
	events.clear()
	prompt._edit.text = "Tal M"
	prompt._edit.text_changed.emit("Tal M")
	# A tap: down, then up.
	outside.pressed = true
	prompt.gui_input.emit(outside)
	outside.pressed = false
	prompt.gui_input.emit(outside)
	if not prompt.is_open() or events != []:
		push_error("a tap outside keeps a typed name, got %s" % [events])
		failures += 1
	prompt._edit.text = "Tal"
	prompt._edit.text_changed.emit("Tal")
	# A tap: down, then up.
	outside.pressed = true
	prompt.gui_input.emit(outside)
	outside.pressed = false
	prompt.gui_input.emit(outside)
	if prompt.is_open() or events != ["cancelled"]:
		push_error("a tap outside cancels a change of name, got %s" % [events])
		failures += 1
	# A name saved in an earlier build's field is offered at first launch.
	lobby._profile_panel.close()
	lobby._saved_name = "Dana"
	lobby._ask_name_if_new({"username": "xQzRandomName", "named": false})
	if not prompt.is_open() or prompt._edit.text != "Dana" or prompt._save.disabled:
		push_error("a name typed in an earlier build is offered back at first launch")
		failures += 1
	lobby.queue_free()
	net.display_name = previous_name
	net.named = previous_named
	# Leave the settings file as it was found.
	net.save_settings()
	return failures
