class_name AvatarView
extends Control
## A player's portrait: their avatar from the shoulders up in its frame, with
## the medal of their role (Swag) on the lower right. As a control for the
## lobby HUD and the friends rows (there with a presence dot on the lower left, full when
## online, hollow when not); `portrait` draws the same thing on any canvas,
## for the seats and the investor card.

## Diameter in dp of a list row's portrait.
const SIZE := 38.0
## What lies behind an avatar, by seat order from the local player.
const BACKS := [Color("#FFD98A"), Color("#9ED9B5"), Color("#A9C5F5"), Color("#F5B8A0"), Color("#D9C2F0"), Color("#F7C6D9"), Color("#BFE3F0")]
const ONLINE := UiTheme.GREEN_INK
const OFFLINE := UiTheme.INK_SOFT

## An AvatarLook.
var look: Dictionary = {}:
	set(v):
		look = v
		queue_redraw()
var fill: Color = BACKS[1]:
	set(v):
		fill = v
		queue_redraw()
var tier := "":
	set(v):
		tier = Swag.normalize(v)
		tooltip_text = Swag.title(tier)
		queue_redraw()
## Whether to show the presence dot at all.
var presence := false:
	set(v):
		presence = v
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
	return BACKS[1 + absi(user_id.hash()) % (BACKS.size() - 1)]


## The framed portrait, `r` px round at `c`. `u` is design points to px;
## `dim` greys it for somebody who is away; `reach` and `scale` place the
## medal (Swag.draw_medal).
static func portrait(ci: CanvasItem, c: Vector2, r: float, u: float, who: Dictionary, back: Color, role: String, dim := false, reach := 0.92, scale := 0.42) -> void:
	if dim:
		back = back.lerp(Color.GRAY, 0.6)
	var frame := String(who.get("frame", ""))
	var plain := UiTheme.LILAC if dim else Color.WHITE
	var inner := AvatarFrames.draw(ci, c, r, u, back, frame, role, plain, dim)
	AvatarArt.bust(ci, c, inner, who, dim, maxf(1.0, 0.9 * u))
	# The rim again over the shoulders' cut edge: white in the plain ring, ink
	# in every other.
	var rim := maxf(1.0, 1.3 * u)
	var bare := role.is_empty() and not AvatarFrames.METAL.has(frame)
	ci.draw_arc(c, inner + rim * 0.5, -0.1, PI + 0.1, 32, plain if bare else UiTheme.OUTLINE, rim, true)
	Swag.draw_medal(ci, c, r, u, role, dim, reach, scale)


func _draw() -> void:
	if look.is_empty():
		return
	var u := UiTheme.dp_scale()
	# Ears and hats rise over the disc, so it sits low in its box.
	var r := minf(size.x, size.y) / 2.0 * 0.92
	var c := Vector2(size.x / 2.0, size.y - r - 1.0 * u)
	portrait(self, c, r, u, look, fill, tier)
	if not presence:
		return
	# Lower left, away from the medal.
	var dot := c + Vector2.from_angle(PI * 0.75) * r * 0.88
	var dr := maxf(4.0 * u, r * 0.26)
	# Full when online, hollow when not, so it does not hang on colour alone.
	draw_circle(dot, dr, UiTheme.OUTLINE, true, -1.0, true)
	draw_circle(dot, dr - 1.2 * u, ONLINE if online else OFFLINE, true, -1.0, true)
	if not online:
		draw_circle(dot, maxf(1.0, dr - 2.6 * u), UiTheme.CREAM, true, -1.0, true)
