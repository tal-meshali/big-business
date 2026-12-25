extends SceneTree
## Run with godot --headless --path client --script res://tests/native_bottom.gd.
## Exercise the actual lobby and table without requiring UIKit.

var items: Array = []
var pending := -1
var failures := 0
var refuse := false


func present(_id: int, _frame: Rect2, buttons: Array) -> bool:
	if refuse:
		return false
	items = buttons
	pending = -1
	return true


func hide(_id: int) -> void:
	dismiss(_id)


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


## Watches a sheet leave. The drawn tabs look different, so they must not show
## in between, and Apple's are back, in their place, as the sheet goes.
func _check_return(lobby: Control, sheet: Control, bar: Control, title: String) -> void:
	var flashed := false
	var gap := false
	var lifted := false
	for i in 90:
		await process_frame
		flashed = flashed or bar.modulate.a > 0.0
		gap = gap or (not sheet.visible and items.is_empty() and lobby.position.y > -0.5)
		lifted = lifted or (not items.is_empty() and lobby.position.y < -0.5)
	_check(not flashed, "%s: the drawn tabs must not flash" % title)
	_check(not gap, "%s: Apple's tabs must be back before the sheet is gone" % title)
	_check(not lifted, "%s: Apple's tabs must not return above their place" % title)
	_check(not sheet.visible and items.size() == 4, "%s must give the dock back" % title)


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
	var bar: Control = lobby._quests_tab.get_parent().get_parent()
	await _check_return(lobby, lobby._more_sheet, bar, "More")
	for sheet: Array in [[lobby._quests_panel, "Quests"], [lobby._more_sheet, "More"], [lobby._join_sheet, "Join"]]:
		SheetMotion.open(sheet[0])
		await create_timer(0.7).timeout
		_check(items.is_empty(), "%s must cover the dock" % sheet[1])
		if sheet[1] == "Join":
			lobby._code_edit.grab_focus()
			lobby.keyboard_override = 900.0
			await _settle()
			_check(lobby.position.y < -1.0, "The keyboard must lift the lobby")
			lobby.keyboard_override = 0.0
		SheetMotion.close(sheet[0])
		await _check_return(lobby, sheet[0], bar, sheet[1])
	lobby.keyboard_override = -1.0
	lobby._quests_tab.badge = "3"
	await _settle()
	_check(items.size() >= 2 and items[1].badge == "3", "Quest count must reach UIKit")
	refuse = true
	lobby._quests_tab.badge = "4"
	await create_timer(0.8).timeout
	_check(bar.modulate.a == 1.0, "Without Apple's tabs the drawn ones must show")
	refuse = false
	await _settle()
	_check(bar.modulate.a == 0.0 and items.size() == 4, "And make way again when they return")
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
