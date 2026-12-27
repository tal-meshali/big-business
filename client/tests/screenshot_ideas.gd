extends SceneTree
## The other dividend day scenes (scripts/ui/shows), on a short game's end:
## one company pays, one is tied, one pays you, and you win. Needs a display:
##   godot --rendering-driver opengl3 --path client --script res://tests/screenshot_ideas.gd -- stills out_dir name [name ...]
##   godot ... -- rare out_dir height name [name ...]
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
	if args[0] == "rare":
		await _rare(args)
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


## The rarer moments with seven players in their tallest hats: a company held
## alone, one whose holders have no coins, one nobody holds, a full house and
## a shared first place. The third argument is the screen's height.
func _rare(args: PackedStringArray) -> void:
	root.get_window().size.y = int(args[2])
	root.size.y = int(args[2])
	for id in args.slice(3):
		var show := CutScenes.open(id)
		show.s = 1.85 if int(args[2]) > 1400 else 1.52
		var last := crowd()
		show.setup(last["result"], last["seats"], 0)
		root.add_child(show)
		await process_frame
		var at := [[0, 0.95], [1, 1.9], [2, 1.5], [3, 1.6], [4, 1.05], [4, 2.4], [5, 1.3]]
		for k in at.size():
			show._start_shot(at[k][0])
			show._t = at[k][1]
			show._pose()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var pic := root.get_viewport().get_texture().get_image()
			pic.resize(330, int(330.0 * int(args[2]) / 720.0), Image.INTERPOLATE_BILINEAR)
			pic.save_png("%s/%s_%d.png" % [args[1], id, k])
		show.queue_free()
		await process_frame
	print("IDEAS OK")
	quit(0)


static func crowd() -> Dictionary:
	var last := Fixture.ended(7)
	var seats: Array = last["seats"]
	var hats := ["hat_top", "hat_chef", "hat_viking", "hat_cowboy", "hat_party", "hat_halo", "hat_hard"]
	var kinds := ["giraffe", "elephant", "person", "dinosaur", "rabbit", "lion", "frog"]
	var held := [[0, 4, 4, 4, 4], [1, 1, 4, 4], [1, 4], [4, 1], [4, 4, 4], [4, 1], [4]]
	for i in 7:
		seats[i]["portfolio"] = held[i].map(func(c: int) -> Dictionary: return {"id": 0, "company": c})
		seats[i]["look"] = {"kind": kinds[i], "hat": hats[i], "top": "top_suit", "topColor": i, "item": "item_coffee"}
	var pay := func(coins: Array) -> Array:
		return coins.map(func(p: Array) -> Dictionary: return {"from": p[0], "to": p[1], "coins": p[2]})
	return {"seats": seats, "result": {"companies": [
		{"company": 0, "majority": 0, "payments": []},
		{"company": 1, "majority": 1, "payments": pay.call([[2, 1, 0], [3, 1, 0], [5, 1, 0]])},
		{"company": 2, "majority": null, "payments": []},
		{"company": 4, "majority": 0, "payments": pay.call([[1, 0, 2], [2, 0, 1], [3, 0, 1], [4, 0, 3], [5, 0, 1], [6, 0, 1]])}],
		"scores": [{"seat": 0, "score": 30, "rank": 1}, {"seat": 3, "score": 30, "rank": 1}, {"seat": 5, "score": 30, "rank": 1}]}}


func _open(id: String) -> DividendShow:
	var last := Fixture.ended(5)
	var result: Dictionary = last["result"]
	result["companies"] = [4, 1, 5].map(func(c: int) -> Dictionary: return result["companies"][c])
	var show: DividendShow = CutScenes.open(id)
	show.s = 1.85
	show.setup(result, last["seats"], 0)
	root.add_child(show)
	return show
