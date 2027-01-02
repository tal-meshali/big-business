extends SceneTree
## Dividend day's cut scene. Saves stills of every shot, or plays the end of
## a game through the real table for a recording. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --path client --script res://tests/screenshot_dividends.gd -- out_dir [seats] [height] [still]
## (the movie takes its size from the project: 720x1280, or a git-ignored client/override.cfg)
##   xvfb-run -a godot --rendering-driver opengl3 --path client --write-movie out.avi --fixed-fps 60 --script res://tests/screenshot_dividends.gd -- movie [seats] [height]
## Under --write-movie the clock is the movie's, so the recording is smooth
## however slowly it renders.


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "screenshots"
	var seats := int(args[1]) if args.size() > 1 else 5
	var height := int(args[2]) if args.size() > 2 else 1560
	root.get_window().size = Vector2i(720, height)
	root.size = Vector2i(720, height)
	await process_frame
	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	table._on_view(playing(seats))
	for i in 20:
		await process_frame
	var last := ended(seats)
	if out == "movie":
		await create_timer(0.8).timeout
		table._on_events(1, [{"type": "hands_revealed", "hands": last_hands(seats)}, {"type": "game_ended", "result": last["result"]}])
		table._on_view(last)
		while not table._result_backdrop.visible:
			await process_frame
		await create_timer(2.0).timeout
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var show := DividendShow.new()
	show.s = table._s
	show.still = args.has("still")
	show.setup(last["result"], last["seats"], 0)
	root.add_child(show)
	await process_frame
	for i in show._shots.size():
		show._start_shot(i)
		var hit: float = show._shots[i]["hit"]
		var times := [0.6, 1.0] if hit == 0.0 else [0.45, hit - 0.15, hit + 0.12, hit + 0.42, hit + 0.75, hit + 1.2]
		for t in times:
			show._t = t
			show._pose()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%d_%s_%.2f.png" % [out, i, show._shots[i]["kind"], t])
	print("SCREENSHOTS OK")
	quit(0)


const NAMES := ["Tal", "Broker Bo", "Maya", "Analyst Avi", "Noa", "Maximiliana Longname", "CEO Cal"]


## A table one play before the end.
static func playing(n: int) -> Dictionary:
	var held := [[5, 5, 3, 3], [2, 2, 5], [0, 1, 3], [4, 4, 1, 2], [4, 5, 4], [0, 2], [5, 1]]
	var seats := []
	var id := 100
	for i in n:
		var kept := []
		for c in held[i]:
			kept.append({"id": id, "company": c})
			id += 1
		seats.append({"id": str(i), "name": NAMES[i], "isBot": i in [1, 3, 6], "connected": true, "handCount": 3,
			"portfolio": kept, "bronze": 7 + i, "gold": 0, "tokens": []})
	seats[0]["hand"] = [{"id": 1, "company": 0}, {"id": 2, "company": 3}, {"id": 3, "company": 5}]
	return {"you": 0, "seats": seats, "market": [{"card": {"id": 20, "company": 1}, "coins": 2}],
		"supplyCount": 0, "removedCount": 5, "active": 1, "phase": "play", "turn": 30, "tookCompany": null,
		"tokens": [null, null, 1, 0, 3, 0], "seq": 60, "deadline": 0, "drawCost": null, "legal": [], "result": null}


## The hands at the end, by seat, as the hands_revealed event has them. Yours
## is the one `playing` shows.
static func last_hands(n: int) -> Array:
	var companies := [[0, 3, 5], [2, 2, 4], [0, 0, 5], [4, 5, 5], [3, 3, 1], [5, 1, 2], [4, 4, 0]]
	var hands := []
	for i in n:
		var hand := []
		for k in 3:
			hand.append({"id": 1 + k if i == 0 else 200 + i * 3 + k, "company": companies[i][k]})
		hands.append(hand)
	return hands


## The same table with the hands down and paid out by the server's rules:
## the strict majority collects a coin per share from every other holder.
static func ended(n: int) -> Dictionary:
	var v := playing(n)
	var hands := last_hands(n)
	for i in n:
		v["seats"][i].erase("hand")
		v["seats"][i]["handCount"] = 0
		v["seats"][i]["portfolio"].append_array(hands[i])
	var companies := []
	for c in 6:
		var counts := []
		for seat in v["seats"]:
			counts.append(seat["portfolio"].filter(func(x: Dictionary) -> bool: return x["company"] == c).size())
		var most: int = counts.max()
		var majority = counts.find(most) if most > 0 and counts.count(most) == 1 else null
		var payments := []
		if majority != null:
			for i in n:
				if i != majority and counts[i] > 0:
					payments.append({"from": i, "to": majority, "coins": counts[i]})
					v["seats"][i]["bronze"] -= counts[i]
					v["seats"][majority]["gold"] += counts[i]
		companies.append({"company": c, "majority": majority, "payments": payments})
	var scores := []
	for i in n:
		var seat: Dictionary = v["seats"][i]
		scores.append({"seat": i, "bronze": seat["bronze"], "gold": seat["gold"], "score": seat["bronze"] + 3 * seat["gold"]})
	for sc in scores:
		sc["rank"] = 1 + scores.filter(func(o: Dictionary) -> bool: return o["score"] > sc["score"]).size()
	v.merge({"phase": "ended", "result": {"companies": companies, "scores": scores}}, true)
	return v
