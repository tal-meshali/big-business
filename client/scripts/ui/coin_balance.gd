class_name CoinBalance
extends Control
## How many coins the player has, as a coin and a number on a pale pill.
## When it changes the number counts to its new value and swells once.

const COUNT_SECONDS := 0.6

var _shown := 0.0
var _target := 0
var _pop := 0.0
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()


## Shows `coins`; `animate` counts there from the number on screen.
func show_coins(coins: int, animate := false) -> void:
	_target = coins
	tooltip_text = "%s coins" % CoinPackTile.grouped(coins)
	if _tween != null:
		_tween.kill()
	if not animate or UiTheme.reduce_motion() or not is_visible_in_tree():
		_pop = 0.0
		_set_shown(coins)
		return
	_tween = create_tween()
	_tween.tween_method(_set_shown, _shown, float(coins), COUNT_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.parallel().tween_property(self, "_pop", 1.0, 0.12).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_pop", 0.0, 0.22).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_method(func(_v: float) -> void: queue_redraw(), 0.0, 1.0, 0.22)


func _set_shown(v: float) -> void:
	_shown = v
	_fit()
	queue_redraw()


## WHY the wider of the two numbers: the pill must not jitter while counting.
func _fit() -> void:
	var u := UiTheme.dp_scale()
	var font := UiTheme.display_font()
	var px := int(14.0 * u)
	var w := maxf(font.get_string_size(CoinPackTile.grouped(_target), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, font.get_string_size(CoinPackTile.grouped(int(_shown)), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	custom_minimum_size = Vector2(w + 40.0 * u, 28.0 * u)


func _draw() -> void:
	var u := UiTheme.dp_scale()
	draw_style_box(UiTheme.ink_box(UiTheme.CREAM, size.y / 2.0, maxf(2.0, 1.2 * u)), Rect2(Vector2.ZERO, size))
	var mid := size.y / 2.0
	CapitalChip.coin(self, Vector2(mid + 1.0 * u, mid - 0.8 * u), 8.5 * u * (1.0 + 0.12 * _pop), true)
	var font := UiTheme.display_font()
	var words := CoinPackTile.grouped(int(round(_shown)))
	var px := int(14.0 * u * (1.0 + 0.14 * _pop))
	draw_string(font, Vector2(28.0 * u, mid + 5.0 * u), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.RED_INK if _shown < 0.0 else UiTheme.OUTLINE.lerp(UiTheme.AMBER_INK, _pop))
