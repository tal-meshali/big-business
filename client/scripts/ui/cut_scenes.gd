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

## The turn, read from the phone once per run of the app and kept here, so it
## goes on when the phone cannot save it.
static var _left := []
static var _last := ""
static var _read := false


## The scene for the game that just ended.
static func take_next() -> DividendShow:
	return open(only if only != "" else _draw())


static func open(id: String) -> DividendShow:
	if id == MEETING:
		return DividendShow.new()
	return load("res://scripts/ui/shows/%s.gd" % id).new()


static func _draw() -> String:
	var cfg := ConfigFile.new()
	if not _read:
		_read = true
		cfg.load(SETTINGS_PATH)
		_last = str(cfg.get_value("scenes", "last", ""))
		var saved: Variant = cfg.get_value("scenes", "left", [])
		# A newer version of the app may have dropped a scene.
		_left = saved.filter(func(id: Variant) -> bool: return id in SCENES) if saved is Array else []
	if _left.is_empty():
		_left = SCENES.duplicate()
		_left.shuffle()
		if _left[-1] == _last:
			_left.push_front(_left.pop_back())
	_last = _left.pop_back()
	cfg.set_value("scenes", "left", _left)
	cfg.set_value("scenes", "last", _last)
	cfg.save(SETTINGS_PATH)
	return _last
