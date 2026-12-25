extends SceneTree
## Run with godot --headless --path client --script res://tests/native_bottom.gd.
## Exercise the actual lobby and table without requiring UIKit.

var items: Array = []
var pending := -1
var failures := 0


var rooms: Array = []
var room_id := -1


func supports_rows() -> bool:
	return true


func present(_id: int, _frame: Rect2, _dock: bool, buttons: Array) -> bool:
	if not _dock and buttons[0].title == "Create room":
		rooms = buttons
		room_id = _id
		return true
	items = buttons
	pending = -1
	return true


func dismiss(_id: int) -> void:
	if room_id == _id:
		rooms = []
		room_id = -1
		return
	items = []
	pending = -1


func take_press(_id: int) -> int:
	if _id == room_id:
		return -1
	var press := pending
	pending = -1
	return press


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _settle() -> void:
	for i in 5:
		await process_frame


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.register_singleton("BBBottomControls", self)
	var lobby = load("res://scenes/main.tscn").instantiate()
	root.add_child(lobby)
	lobby._shop_button.visible = false
	await _settle()
	_check(items.size() == 4, "Hidden shop must not take a dock slot")
	_check(rooms.size() == 2, "Room controls should coexist with the dock")
	pending = 4
	await _settle()
	_check(lobby._more_sheet.visible and rooms.is_empty() and items.is_empty(), "More must open and cover the dock")
	# Dismiss during the opening tween. The native rows must stay hidden until exit.
	preload("res://scripts/ui/lobby_motion.gd").close(lobby._more_sheet)
	_check(items.is_empty() and rooms.is_empty(), "Closing sheet must still cover both rows")
	await create_timer(0.3).timeout
	_check(not lobby._more_sheet.visible and rooms.size() == 2, "Interrupted sheet must restore the room buttons")
	lobby._quests_tab.badge = "3"
	await _settle()
	_check(items.size() >= 2 and items[1].badge == "3", "Quest count must reach UIKit")
	lobby.queue_free()
	await _settle()
	_check(items.is_empty(), "Leaving the lobby must dismiss its dock")

	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	table._keep_button.visible = true
	table._sell_button.visible = true
	table._sell_button.disabled = true
	table._cancel_button.visible = true
	await _settle()
	_check(items.size() == 3 and items[0].primary and not items[1].enabled, "Action states must match Godot")
	var taps := []
	table._sell_button.pressed.connect(func() -> void: taps.append(2))
	pending = 2
	await _settle()
	_check(taps.is_empty(), "A disabled sell must reject a stale touch")
	table._forfeit_overlay.visible = true
	await _settle()
	_check(items.is_empty(), "Forfeit confirmation must cover the actions")
	table.queue_free()
	await _settle()
	Engine.unregister_singleton("BBBottomControls")
	print("Native bottom control failures: ", failures)
	quit(1 if failures else 0)
