class_name SwagAvatar
extends Control
## A small player avatar for lists (the friends rows): the disc with the
## player's initial, their swag ring and medal (Swag.gd), and a presence
## dot on the lower left (full when online, hollow when not).

## Diameter in dp.
const SIZE := 34.0
const ONLINE := UiTheme.GREEN_INK
const OFFLINE := UiTheme.INK_SOFT

var initial := "?":
	set(v):
		initial = v
		queue_redraw()
var fill: Color = SeatView.AVATARS[1]:
	set(v):
		fill = v
		queue_redraw()
var tier := "":
	set(v):
		tier = Swag.normalize(v)
		tooltip_text = Swag.title(tier)
		queue_redraw()
var online := false:
	set(v):
		online = v
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(UiTheme.dp(SIZE), UiTheme.dp(SIZE))
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


## A stable avatar colour per player, so the same friend keeps theirs.
static func color_for(user_id: String) -> Color:
	var palette: Array = SeatView.AVATARS
	return palette[1 + absi(user_id.hash()) % (palette.size() - 1)]


func _draw() -> void:
	var u := UiTheme.dp_scale()
	var c := size / 2.0
	var r := minf(c.x, c.y) - 1.0 * u
	var inner := Swag.draw_disc(self, c, r, u, fill, tier)
	var font := UiTheme.display_font()
	var px := int(inner * 1.15)
	var w := font.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, c + Vector2(-w / 2.0, px * 0.36), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.OUTLINE)
	Swag.draw_medal(self, c, r, u, tier)
	# Presence: lower left, away from the medal.
	var dot := c + Vector2.from_angle(PI * 0.75) * r * 0.82
	var dr := maxf(4.0 * u, r * 0.26)
	# Full when online, hollow when not, so it does not hang on colour alone.
	draw_circle(dot, dr, UiTheme.OUTLINE, true, -1.0, true)
	draw_circle(dot, dr - 1.2 * u, ONLINE if online else OFFLINE, true, -1.0, true)
	if not online:
		draw_circle(dot, maxf(1.0, dr - 2.6 * u), UiTheme.CREAM, true, -1.0, true)
