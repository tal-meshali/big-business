class_name CompanyFan
extends Control
## Three made-up companies' shares in a fan: what Founder lets a player
## make, shown before they pay. `fit` gives it the height its page has to
## spare; it stays away when that is too little to read.

const SAMPLES := [
	{"name": "Moon Bakery", "color": "pink", "logo": "heart", "picture": null},
	{"name": "Rocket Mail", "color": "teal", "logo": "rocket", "picture": null},
	{"name": "Castle Inc", "color": "navy", "logo": "crown", "picture": null},
]
const TILT := 0.2
## Card height in dp, at most and at least.
const MOST := 165.0
const LEAST := 70.0
## The fan is this much taller than its middle card.
const ROOM := 1.12

var _cards: Array[CardView] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The middle one last, on top.
	for i in [0, 2, 1]:
		var card := CardView.new()
		card.setup(-1, i, 0, true)
		card.preview_look = SAMPLES[i]
		card.accessibility_name = "Sample company: %s" % SAMPLES[i]["name"]
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.focus_mode = Control.FOCUS_NONE
		card.pivot_offset = Vector2(CardView.W / 2.0, CardView.H)
		card.rotation = (i - 1) * TILT
		add_child(card)
		_cards.append(card)
	resized.connect(_place)


func fit(spare: float) -> void:
	var tall := minf(spare / ROOM, UiTheme.dp(MOST))
	visible = tall >= UiTheme.dp(LEAST)
	custom_minimum_size.y = maxf(0.0, floorf(tall * ROOM))


func _place() -> void:
	var tall := size.y / ROOM
	var k := tall / CardView.H
	var foot := size.y
	for card in _cards:
		var side := signf(card.rotation)
		card.scale = Vector2.ONE * k
		card.position = Vector2(size.x / 2.0 + side * tall * 0.46, foot - (tall * 0.03 if side != 0.0 else tall * 0.04)) - card.pivot_offset
