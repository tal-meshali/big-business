class_name LookPicture
extends Control
## A small picture of a look for sale: the card back as the table draws it,
## or a round table in the felt with its rim.

const SIZE_DP := Vector2(44, 56)

var _table := ""


func _init(slot: String, id: String, big := 1.0) -> void:
	custom_minimum_size = SIZE_DP * big * UiTheme.dp_scale()
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if slot == "table":
		_table = id
		return
	var card := CardView.new()
	card.back_id = id
	card.face_up = false
	card.shadow = false
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.focus_mode = Control.FOCUS_NONE
	card.accessibility_name = Cosmetics.name_of(id)
	var fit := minf(custom_minimum_size.x / CardView.W, custom_minimum_size.y / CardView.H)
	card.scale = Vector2(fit, fit)
	card.position = (custom_minimum_size - Vector2(CardView.W, CardView.H) * fit) / 2.0
	add_child(card)


func _draw() -> void:
	if _table.is_empty():
		return
	var u := UiTheme.dp_scale()
	var mid := size / 2.0
	var r := size.x / 2.0 - 1.0 * u
	var rim: Color = Cosmetics.table_entry(_table)["edge"]
	draw_circle(mid + Vector2(0, 2.5 * u), r, rim.darkened(0.42), true, -1.0, true)
	draw_circle(mid, r, UiTheme.OUTLINE, true, -1.0, true)
	draw_circle(mid, r - 1.4 * u, rim, true, -1.0, true)
	draw_circle(mid, r - 6.0 * u, Cosmetics.table_entry(_table)["bg"], true, -1.0, true)
