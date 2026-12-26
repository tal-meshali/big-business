class_name CutScenes
extends RefCounted
## The scenes that can play on dividend day (picked by Tal, 2026-12-27). They
## take turns: all of them come by, in a new order each round, before one
## repeats. Every phone keeps its own turn.

const MEETING := "meeting"
const SCENES := [MEETING, "bowling", "opening_bell", "chart_race", "bull_run", "rocket", "art_auction", "takeover",
	"shark_deal", "coin_factory", "gold_mine", "gusher", "magnet", "breaking_news", "bank_vault", "balloons", "money_tree"]
const SETTINGS_PATH := "user://cut_scenes.cfg"

## Always this scene (tests and recordings).
static var only := ""


## The scene for the game that just ended.
static func take_next() -> DividendShow:
	return open(only if only != "" else _draw())


static func open(id: String) -> DividendShow:
	if id == MEETING:
		return DividendShow.new()
	return load("res://scripts/ui/shows/%s.gd" % id).new()


static func _draw() -> String:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var last := str(cfg.get_value("scenes", "last", ""))
	var saved: Variant = cfg.get_value("scenes", "left", [])
	# A newer version of the app may have dropped a scene.
	var left: Array = saved.filter(func(id: Variant) -> bool: return id in SCENES) if saved is Array else []
	if left.is_empty():
		left = SCENES.duplicate()
		left.shuffle()
		if left[-1] == last:
			left.push_front(left.pop_back())
	var id: String = left.pop_back()
	cfg.set_value("scenes", "left", left)
	cfg.set_value("scenes", "last", id)
	cfg.save(SETTINGS_PATH)
	return id
