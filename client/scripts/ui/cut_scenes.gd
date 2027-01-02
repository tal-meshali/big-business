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
## The scene being made ready, and the task doing it (-1: none).
static var _ready_id := ""
static var _task := -1
## The sounds it made, for the main thread to take over once it is done.
static var _made := {}


## The scene for the game that just ended.
static func take_next() -> DividendShow:
	var id := only if only != "" else _draw()
	_finish_task()
	_ready_id = ""
	return open(id)


## Loads the next scene and makes its sounds away from the main thread, so
## that the table does not stand still for them when the game ends.
static func prepare_next() -> void:
	var id := only if only != "" else _peek()
	if id == _ready_id:
		return
	_finish_task()
	_ready_id = id
	_task = WorkerThreadPool.add_task(_prepare.bind(id), false, "Cut scene")


static func _prepare(id: String) -> void:
	var script := _script(id)
	# The app is closing.
	if script == null:
		return
	var show: DividendShow = script.new()
	if show is IdeaShow:
		for sound in show.sounds:
			if not Sfx.has(sound):
				_made[sound] = Sfx.make(sound)
	show.free()


static func _finish_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for sound in _made:
			Sfx.add(sound, _made[sound])
		_made.clear()


static func open(id: String) -> DividendShow:
	return _script(id).new()


static func _script(id: String) -> GDScript:
	return DividendShow if id == MEETING else load("res://scripts/ui/shows/%s.gd" % id)


## The scene whose turn it is.
static func _peek() -> String:
	if not _read:
		_read = true
		var cfg := ConfigFile.new()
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
	return _left[-1]


static func _draw() -> String:
	_last = _peek()
	_left.pop_back()
	var cfg := ConfigFile.new()
	cfg.set_value("scenes", "left", _left)
	cfg.set_value("scenes", "last", _last)
	cfg.save(SETTINGS_PATH)
	return _last
