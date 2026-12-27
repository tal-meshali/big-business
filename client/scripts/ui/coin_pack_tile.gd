class_name CoinPackTile
extends Button
## One coin stack in the shop: its picture, how many coins, its name and the
## store's price. The whole tile is one raised key, so a tap anywhere on it
## opens the payment sheet; the gold strip carries the price because gold
## marks what costs real money.

## The least it needs, and the most it can fill without looking empty.
const HEIGHT_DP := 146.0
const TALLEST_DP := 204.0

var product_id := ""
var coins := 0
var tier := 0
## The store's own price text; "" while unknown or not for sale.
var price := "":
	set(v):
		price = v
		_describe()
		queue_redraw()
## Says what stands in the strip when there is no price.
var note := "":
	set(v):
		note = v
		_describe()
		queue_redraw()
## The payment sheet for this pack is opening.
var waiting := false:
	set(v):
		waiting = v
		queue_redraw()
var _name := ""


func setup(pack: Dictionary, index: int) -> void:
	product_id = String(pack.get("productId", ""))
	coins = int(pack.get("coins", 0))
	_name = String(pack.get("name", ""))
	tier = index
	text = ""
	custom_minimum_size = Vector2(0, UiTheme.dp(HEIGHT_DP))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.raise(self, UiTheme.CREAM, UiTheme.dp(14), UiTheme.dp(6))
	# WHY the same colour when off: a grey tile would look broken; it lies
	# down, its strip pales, and the shop's status line says why.
	var off := GlossBox.make(UiTheme.CREAM, UiTheme.dp(14), UiTheme.dp(6), 2)
	off.sunk = true
	add_theme_stylebox_override("disabled", off)
	ButtonPress.attach(self)
	_describe()


func _describe() -> void:
	tooltip_text = "%s, %s coins, %s" % [_name, grouped(coins), price if not price.is_empty() else note]


## 12000 as "12,000".
static func grouped(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return ("-" if n < 0 else "") + digits + out


func _draw() -> void:
	var u := UiTheme.dp_scale()
	var mid := size.x / 2.0
	if disabled:
		draw_set_transform(Vector2(0, ButtonPress.travel(self)))
	# The key's side takes the last 6 dp.
	var floor_y := size.y - 6.0 * u
	# A taller tile shows the same things larger.
	var side := 9.0 * u
	u = minf(size.y / HEIGHT_DP, size.x / 112.0)
	var strip := Rect2(side, floor_y - side - 31.0 * u, size.x - side * 2.0, 31.0 * u)
	CoinPile.draw(self, tier, Vector2(mid, 58.0 * u), 46.0 * u)
	var amount := grouped(coins)
	_centred(UiTheme.display_font(), amount, mid, 80.0 * u, 20.0 * u, UiTheme.OUTLINE)
	_centred(UiTheme.body_font(), _name, mid, 95.0 * u, 12.0 * u, UiTheme.INK_SOFT)
	var for_sale := not price.is_empty() and not disabled
	draw_style_box(UiTheme.ink_box(UiTheme.GOLD if for_sale else UiTheme.PLATE, 9.0 * u, maxf(2.0, 1.2 * u)), strip)
	var words := "Opening…" if waiting else (price if not price.is_empty() else note)
	_centred(UiTheme.ui_font(), words, mid, strip.get_center().y + 5.0 * u, 14.0 * u, UiTheme.OUTLINE if for_sale or waiting else UiTheme.INK_SOFT, strip.size.x - 8.0 * u)


## One line centred on `x` with its baseline at `y`, shrunk to fit `room`.
func _centred(font: Font, words: String, x: float, y: float, px: float, color: Color, room := 0.0) -> void:
	var fit := room if room > 0.0 else size.x - 12.0 * UiTheme.dp_scale()
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
	if w > fit:
		px *= fit / w
		w = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
	draw_string(font, Vector2(x - w / 2.0, y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), color)
