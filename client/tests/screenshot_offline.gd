extends SceneTree
## Screenshots of offline play with no server: the lobby, the Vs bots
## sheet, and the standings of an offline game with the practice note. Needs a display (use xvfb-run on Linux):
##   xvfb-run -a godot --rendering-driver opengl3 --path client --script res://tests/screenshot_offline.gd -- out_dir
## Output: offline_lobby.png, offline_bots.png, offline_result.png at 720x1560 (a 19.5:9 phone).

var _net: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := "screenshots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_window().size = Vector2i(720, 1560)
	_net = root.get_node("Net")
	# A new install opens on the welcome screen, which would cover the lobby.
	_net.welcomed = true
	_net.set_server_address("127.0.0.1:9")
	change_scene_to_file("res://scenes/main.tscn")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Main" and _net.unreachable and not current_scene._bots_button.disabled, 30.0)
	var lobby: Control = current_scene
	await _settle()
	await _save(out_dir + "/offline_lobby.png")
	lobby._open_bots_sheet()
	await create_timer(0.6).timeout
	await _save(out_dir + "/offline_bots.png")
	_net.local_overrides = {"speed": 10.0}
	lobby._on_play_bots(3)
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Table" and not current_scene.view.is_empty(), 10.0)
	var table: Control = current_scene
	# Plays the player's turns to the end; the table itself is the online one.
	var acted := -1
	var end := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < end:
		await process_frame
		var v: Dictionary = _net.last_view
		if v.get("phase") == "ended":
			break
		if int(v.get("active", -1)) != int(v.get("you", -2)) or int(v.get("seq", 0)) == acted or v.get("legal", []).is_empty():
			continue
		acted = int(v["seq"])
		_net.send_action(v["legal"][acted % v["legal"].size()])
	await _until(func() -> bool: return table._result_backdrop.visible, 60.0)
	await create_timer(1.0).timeout
	await _save(out_dir + "/offline_result.png")
	quit(0)


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _settle() -> void:
	for i in 6:
		await process_frame


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("saved ", path, " (", img.get_width(), "x", img.get_height(), ") err=", err)
