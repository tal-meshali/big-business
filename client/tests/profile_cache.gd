extends SceneTree
## The lobby shows the last profile saved on the phone straight away, with
## no server answer: level, XP, streak and swag. Another account's saved
## profile never shows, and an account switch forgets it.
## Run: godot --headless --path client --script res://tests/profile_cache.gd

var _net: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0, true, false, true).timeout.connect(_fail.bind("timed out"))
	_net = root.get_node("Net")
	var saved_address: String = _net.server_address()
	# Nothing listens on port 9: no answer will come.
	_net.set_server_address("127.0.0.1:9")
	var profile := {
		"progress": {"level": 7, "xp": Leveling.span(7).x + 50, "streak": 5, "gamesPlayed": 40, "wins": 12},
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
	if _net.swag != "founder" or not main._avatar_ring.visible:
		return _fail("the saved swag should be on the avatar")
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
	_net.forget_profile()
	if not _net.cached_profile().is_empty() or FileAccess.file_exists(_net.PROFILE_CACHE_PATH):
		return _fail("forget_profile should delete it")
	_net.set_server_address(saved_address)
	_net.save_settings()
	print("PROFILE CACHE OK")
	quit(0)


func _fail(why: String) -> void:
	print("PROFILE CACHE FAILED: ", why)
	quit(1)
