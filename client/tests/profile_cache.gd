extends SceneTree
## The lobby shows the last profile saved on the phone straight away, with
## no server answer: level, XP, streak and swag. Another account's saved
## profile never shows, and an account switch forgets it.
## Run: godot --headless --path client --script res://tests/profile_cache.gd

var _net: Node
var _saved_address := ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0, true, false, true).timeout.connect(_fail.bind("timed out"))
	_net = root.get_node("Net")
	# A new install opens on the welcome screen, which would cover the lobby.
	_net.welcomed = true
	_saved_address = _net.server_address()
	# Nothing listens on port 9: no answer will come.
	_net.set_server_address("127.0.0.1:9")
	var profile := {
		"progress": {"level": 7, "xp": Leveling.span(7).x + 50, "streak": 5, "gamesPlayed": 40, "wins": 12, "coins": 345, "look": {"kind": "giraffe"}},
		"dailyAvailable": true,
		"swag": "founder",
		"equipped": {},
	}
	var f := FileAccess.open(_net.PROFILE_CACHE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"user": "user-a", "profile": profile}))
	f.close()

	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	# Same frame as it opens: nothing has been asked of a server yet.
	if main._profile_label.text != "Level 7":
		return _fail("the saved level should show at once, got '%s'" % main._profile_label.text)
	if main._streak_label.text != "5":
		return _fail("the saved streak should show at once, got '%s'" % main._streak_label.text)
	if int(main._xp_bar.value) != Leveling.span(7).x + 50:
		return _fail("the saved XP should fill the bar, got %s" % main._xp_bar.value)
	if _net.swag != "founder" or main._avatar.tier != "founder":
		return _fail("the saved swag should be on the avatar")
	if _net.coins != 345 or main._avatar.look.get("kind") != "giraffe":
		return _fail("the saved coins and look should show, got %s %s" % [_net.coins, main._avatar.look.get("kind")])
	if not main._daily_button.disabled:
		return _fail("a saved daily gift may be stale: it waits for the server")
	main.queue_free()
	await process_frame

	# Signed in as someone else: the saved profile is not theirs.
	_net.user_id = "user-b"
	if not _net.cached_profile().is_empty():
		return _fail("another account's saved profile must not show")
	_net.user_id = "user-a"
	if _net.cached_profile().is_empty():
		return _fail("the account's own saved profile should load")

	# An equip keeps the file up to date; reading it changes nothing.
	_net._patch_profile("equipped", {"table": "table_navy"}, "user-a")
	Cosmetics.set_slot("table", "table_burgundy")
	if _net._read_profile()["equipped"].get("table") != "table_navy" or Cosmetics.table != "table_burgundy":
		return _fail("patching should save, and a plain read should not apply it")
	# Coins and look keep the file up to date, the rest of progress stays.
	_net.set_coins(500)
	if int(_net._read_profile()["progress"].get("coins", 0)) != 500 or int(_net._read_profile()["progress"].get("level", 0)) != 7:
		return _fail("new coins should be saved without losing the level")
	_net._patch_profile("progress", {"level": 9}, "user-b")
	if int(_net._read_profile()["progress"].get("level", 0)) != 7:
		return _fail("an answer for another account must not patch this one's file")

	# A damaged file: wrong types are dropped, numbers kept in range.
	var bad := FileAccess.open(_net.PROFILE_CACHE_PATH, FileAccess.WRITE)
	bad.store_string(JSON.stringify({"user": "user-a", "profile": {
		"progress": {"level": -3, "xp": [1], "streak": "x", "coins": "lots", "look": 4}, "swag": 5, "equipped": [1, 2], "tableLook": {"owner": 3, "art": "x", "companies": [7]}}}))
	bad.close()
	var cleaned: Dictionary = _net.cached_profile()
	if cleaned.get("progress") != {"level": 1} or cleaned.get("swag") != "" or cleaned.get("equipped") != {} or cleaned.get("tableLook") != {"companies": [7.0]}:
		return _fail("a damaged file should come back cleaned, got %s" % [cleaned])
	var main2: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main2)
	if main2._profile_label.text != "Level 1":
		return _fail("the lobby should open on a damaged file")
	main2.queue_free()
	await process_frame

	# Signed in to another account: the lobby drops the saved one's look.
	_net._save_profile({"progress": {"level": 7}, "swag": "founder", "equipped": {"table": "table_navy"}}, "user-a")
	_net.user_id = ""
	var main3: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main3)
	if main3._profile_label.text != "Level 7" or not main3._showing_saved:
		return _fail("the saved profile should show before the sign-in")
	_net.user_id = "user-b"
	_net._drop_other_account_profile()
	if _net.coins != 0 or FileAccess.file_exists(_net.PROFILE_CACHE_PATH):
		return _fail("another account's coins and file should go, got %s" % _net.coins)
	main3._drop_other_saved()
	if main3._profile_label.text != "Level 1" or _net.swag != "" or Cosmetics.table != Cosmetics.DEFAULT_TABLE:
		return _fail("another account's level, swag and table should go, got %s %s %s" % [main3._profile_label.text, _net.swag, Cosmetics.table])
	main3.queue_free()
	await process_frame
	_net.user_id = "user-a"

	_net.forget_profile()
	if not _net.cached_profile().is_empty() or FileAccess.file_exists(_net.PROFILE_CACHE_PATH):
		return _fail("forget_profile should delete it")
	_restore()
	print("PROFILE CACHE OK")
	quit(0)


func _fail(why: String) -> void:
	print("PROFILE CACHE FAILED: ", why)
	_restore()
	quit(1)


## A developer's own settings and saved profile are not left changed.
func _restore() -> void:
	if _saved_address.is_empty():
		return
	_net.set_server_address(_saved_address)
	_net.save_settings()
	_net.forget_profile()
