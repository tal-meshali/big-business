extends SceneTree
## Run with godot --headless --path client --script res://tests/native_bottom.gd.
## Exercise the actual lobby and table without requiring UIKit.

var items: Array = []
var pending := -1
var failures := 0


func present(_id: int, _frame: Rect2, _dock: bool, buttons: Array) -> bool:
	_check(_dock, "Only the dock is Apple's; the other buttons are the game's own")
	items = buttons
	pending = -1
	return true


func dismiss(_id: int) -> void:
	items = []
	pending = -1


func take_press(_id: int) -> int:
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
	pending = 4
	await _settle()
	_check(lobby._more_sheet.visible and items.is_empty(), "More must open and cover the dock")
	# Dismiss during the opening tween. The native rows must stay hidden until exit.
	SheetMotion.close(lobby._more_sheet)
	_check(items.is_empty(), "Closing sheet must still cover the dock")
	await create_timer(0.6).timeout
	_check(not lobby._more_sheet.visible and items.size() == 4, "Interrupted sheet must restore the dock")
	lobby._quests_tab.badge = "3"
	await _settle()
	_check(items.size() >= 2 and items[1].badge == "3", "Quest count must reach UIKit")
	lobby.queue_free()
	await _settle()
	_check(items.is_empty(), "Leaving the lobby must dismiss its dock")

	var table = load("res://scenes/table.tscn").instantiate()
	root.add_child(table)
	table._keep_button.visible = true
	await _settle()
	_check(items.is_empty(), "The table's actions are the game's own buttons")
	table.queue_free()
	await _settle()
	Engine.unregister_singleton("BBBottomControls")
	print("Native bottom control failures: ", failures)
	quit(1 if failures else 0)
