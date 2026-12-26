extends SceneTree
## The other dividend day scenes (scripts/ui/shows), on a short game's end:
## one company pays, one is tied, one pays you, and you win. Needs a display:
##   godot --rendering-driver opengl3 --path client --script res://tests/screenshot_ideas.gd -- stills out_dir name [name ...]
##   godot ... --write-movie out.avi --fixed-fps 30 --script res://tests/screenshot_ideas.gd -- movie name

const Fixture := preload("res://tests/screenshot_dividends.gd")
const HEIGHT := 1560


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.get_window().size = Vector2i(720, HEIGHT)
	root.size = Vector2i(720, HEIGHT)
	await process_frame
	if args[0] == "movie":
		var show := _open(args[1])
		show.sfx = Sfx.new()
		root.add_child(show.sfx)
		await process_frame
		show.play()
		await show.finished
		quit(0)
		return
	for id in args.slice(2):
		var show := _open(id)
		await process_frame
		var at := [[0, 0.95], [1, 1.5], [1, 2.05], [2, 1.7], [3, 2.35], [4, 1.3]]
		for k in at.size():
			show._start_shot(at[k][0])
			show._t = at[k][1]
			show._pose()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var pic := root.get_viewport().get_texture().get_image()
			pic.resize(330, 715, Image.INTERPOLATE_BILINEAR)
			pic.save_png("%s/%s_%d.png" % [args[1], id, k])
		show.queue_free()
		await process_frame
	print("IDEAS OK")
	quit(0)


func _open(id: String) -> DividendShow:
	var last := Fixture.ended(5)
	var result: Dictionary = last["result"]
	result["companies"] = [4, 1, 5].map(func(c: int) -> Dictionary: return result["companies"][c])
	var show: DividendShow = load("res://scripts/ui/shows/%s.gd" % id).new()
	show.s = 1.85
	show.setup(result, last["seats"], 0, {})
	root.add_child(show)
	return show
