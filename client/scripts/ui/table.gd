extends Control
## The game table (portrait). Renders a PlayerView from the server, animates
## the events that precede each view, and sends intents.
##
## Layout, after the "3D table" design (sizes in design points, see
## UiTheme.layout_scale):
##   top bar      row hugging the screen's top edge: logo, timer pill,
##                Leave / Forfeit
##   plates       opponents around the far side of the felt
##   felt         tilted table (TableBoard): Supply, the Market, your Portfolio,
##                and each opponent's hand and kept shares
##   hand         your 3-4 cards standing at the near edge of the felt; tap
##                one and choose, or drag it to where it goes (HandDrag)
##   bottom bar   you (capital, holdings), emotes, rules, prompt and buttons
##
## Where the words go: the top bar holds no words (whose turn it is shows on
## the gold plate and the timer pill's gold rim; a lost connection dims the
## table under a Reconnecting panel); sentences go where there is room for them,
## the prompt in the bottom bar (what to do, what the others just did) or
## a notice under the top bar (anything that happened once: an error, a
## mute, a forfeit).
##
## Overlays: the get-ready countdown before the first turn, a forfeit
## confirmation, dividend day, the wait for the next game, reconnecting, and the close-up of a held card.

const FLY_TIME := 0.35
## Under the standings when there is no earnings report to show.
const AWAY_TEXT := "You were away, so a bot finished this game for you. It paid no XP."
const PRACTICE_TEXT := "Practice game: no XP or quests."
const TUTORIAL_TEXT := "The shares in your hand counted too. Leaders were paid in gold, worth 3 a coin."
const COIN_TIME := 0.3
## Height of the bottom bar's buttons (before _px).
const BUTTON_H := 50
## The last hands go down on the table one card after another (seconds
## between two of a hand), and lie open this long before the cut scene.
const REVEAL_STEP := 0.05
const REVEAL_TIME := 0.4
## With this few shares left in the Supply the cut scene is made ready.
const SHOW_READY_AT := 3
## The standings' way up from the bottom edge after the cut scene.
const RISE_TIME := 0.42
## Their buttons take no press this long, so a tap meant for the cut scene
## does not leave the standings unread.
const RESULT_ARM_MS := 450
## How long your hand takes to close up after you play a card.
const CLOSE_UP_TIME := 0.22
## Tilt of the hand cards per step from the middle, in degrees.
const HAND_TILT_DEG := 7.0
## Seconds left on your own step when the table starts to glow and tick.
const URGENT_SECONDS := 5
## How many of your turns show the hint under "YOUR TURN".
const HINTED_TURNS := 3
## A get-ready end time that moves by less than this (ms) is view latency.
const READY_JITTER_MS := 300
## Longest name shown on the get-ready card.
const READY_NAME_MAX := 18
## Size of a held card's close-up, relative to an unscaled card.
const PEEK_SCALE := 2.2
## Card scales on the felt, as in the design (1 = a 100 dp wide card).
const MARKET_CARD := 0.5
const SUPPLY_CARD := TableBoard.SUPPLY_CARD
const PORTFOLIO_CARD := 0.36
const HAND_CARD := 0.9
## Opponent plates for 1..6 opponents, clockwise from your left:
## [anchor ("L" left edge, "R" right edge, "C" centre), x dp, y dp, width dp].
const PLATE_SLOTS := [
	[["C", 0, 92, 170]],
	[["L", 8, 110, 170], ["R", 8, 110, 170]],
	[["L", 8, 166, 118], ["C", 0, 92, 170], ["R", 8, 166, 118]],
	[["L", 8, 176, 118], ["C", -65, 92, 118], ["C", 65, 92, 118], ["R", 8, 176, 118]],
	[["L", 8, 252, 118], ["L", 8, 166, 118], ["C", 0, 92, 118], ["R", 8, 166, 118], ["R", 8, 252, 118]],
	[["L", 8, 252, 118], ["L", 8, 166, 118], ["C", -65, 92, 118], ["C", 65, 92, 118], ["R", 8, 166, 118], ["R", 8, 252, 118]],
]
const PLATE_H := 66.0
## Shares in one Market row before a second row starts.
const MARKET_PER_ROW := 5
## The top bar's row (dp from the top on phones without a notch, and its
## height), and the room under the row.
const TOP_BAR_Y := 8.0
const TOP_BAR_H := 48.0
const TOP_BAR_PAD := 4.0
## Room from the screen's side for the top bar beside a cut-out, dp (the
## phone's rounded corners), and its least scale there.
const CUTOUT_EDGE := 20.0
const CUTOUT_MIN_SCALE := 0.75
## Room between the top bar's row and the highest seat plate, dp.
const PLATE_GAP := 6.0
## Least room between two plates that stand above one another, dp, when
## the plates close up under the top bar.
const PLATE_MIN_GAP := 6.0
## The plates close up towards the felt by at most this much (their
## distance from the felt's centre times this).
const PLATE_KY_FLOOR := 0.85
## Plates this low (design y) stand beside the Market and never close up,
## or they would cover its outer shares.
const PLATE_FIXED_Y := 250.0
## Width of a narrow plate (no "capital" word), dp.
const PLATE_W_NARROW := 118

var view: Dictionary = {}
var _my_seat: int = -1
## Set by Play again: the next view starts a game, not a capital change.
var _reset_capital_on_view := false
## Play again, step by step: NONE while a game (or its result) is up,
## JOINING while the next game is asked for, LOBBY once seated in it and
## waiting for its first view.
enum NextGame { NONE, JOINING, LOBBY }
var _next_game := NextGame.NONE
## The wait's panel holds back this long for a bot game, which is usually up
## sooner, so the panel does not flash by.
const BOTS_WAIT_PAUSE := 0.9
## With no next game after this long, the wait offers Leave.
const WAIT_LEAVE_AFTER := 3.0
## The next game is against bots: it starts at once, with nobody to wait for.
var _next_is_bots := false
var _wait_overlay: ColorRect
var _wait_panel: Control
var _wait_title: Label
var _wait_label: Label
var _wait_buttons: Control
var _wait_start: Button
var _wait_leave: Button
## The latest lobby message of the next game; it can come before the join's answer.
var _next_lobby: Dictionary = {}
var _wait_tween: Tween
var _step_seconds: float = 30.0
## Design points to px for this screen.
var _s: float = 1.85
var _hand_scale: float = 1.5

# Widgets
var _room: TextureRect
var _board: TableBoard
var _timer_label: Label
var _timer_pill: PanelContainer
var _timer_tween: Tween
var _was_urgent := false
var _turns_announced := 0
## One-off messages, shown under the top bar for a moment.
var _notice: PanelContainer
var _notice_holder: CenterContainer
var _notice_label: Label
var _notice_tween: Tween
var _seats_layer: Control
var _seat_views: Array[SeatView] = []
var _me_view: SeatView
var _market_row: Control
var _portfolio_layer: Control
var _supply_pile: CardView
var _supply_tag: Control
var _hand_layer: Control
var _hand_cards: Array[CardView] = []
var _drag: HandDrag
var _bar: PanelContainer
var _draw_button: Button
var _prompt: Label
var _keep_button: Button
var _sell_button: Button
var _cancel_button: Button
var _fx_layer: Control
var _result_panel: PanelContainer
var _result_backdrop: ColorRect
var _result_rows: VBoxContainer
var _result_label: Label
var _result_away: Label
var _result_again: Button
var _result_leave: Button
var _result_continue: Button
## Dividend day's cut scene while it plays.
var _show: DividendShow
## What each company paid in the game that ended (DividendShow.settled): the
## server's own list holds the whole debts, and it may send it again.
var _paid_companies: Array = []
## Time.get_ticks_msec() from which the standings' buttons answer.
var _result_armed_at := 0
## What the game paid you, shown after the standings (see EarningsReport).
var _earnings_report: EarningsReport
var _report_open := false
## True from a tap on Play again or Leave until the match is left, so a
## second tap cannot start a second game.
var _leaving := false

var _selected_card: int = -1
var _pending_events: Array = []
var _animating: bool = false
var _last_view: Dictionary = {}
var coach: Coach = null
var _emote_button: Button
var _emote_bar: PanelContainer
var _emote_bubbles: Dictionary = {}
var _seat_menu: PopupMenu
var _seat_menu_target: int = -1
var _reconnect_overlay: ColorRect
var _reconnect_label: Label
var _reconnect_leave: Button
var _reconnect_title: Label
var _reconnect_text := ""
var _reconnect_dead := false
var sfx: Sfx
## Tutorial: the coached move for this view ({} = anything legal).
var _restriction: Dictionary = {}
var _glow: Panel
var _last_tick := -1
var _announced_turn := -1
var _leave_button: Button
## The top bar (brand; timer and Leave); lifted over the get-ready shade.
var _top_bar: Control
var _top_left: HBoxContainer
var _top_right: HBoxContainer
## The camera cut-out at the top (UiTheme.top_cutout), canvas units.
var _cutout := Rect2()
var _beside_cutout := false
var _bar_foot := 0.0
var _top_bar_home := 0
var _was_mine := false
## How far the plates close up towards the felt on a short screen (1 = as
## designed); set by _layout.
var _plate_ky := 1.0
## The plate slots in use, as _layout fitted them for this screen.
var _slots: Array = []
var _forfeit_overlay: ColorRect
var _ready_overlay: ColorRect
var _ready_seats: Label
var _ready_first: Label
var _ready_burst: CountdownBurst
var _ready_center: CenterContainer
## Ticks (ms) when the get-ready countdown ends; 0 when play has begun.
var _ready_ends_msec: int = 0
var _ready_tween: Tween
var _peek_layer: Control
var _peek: CardView = null
## The Market's share ids, in order, as the animation reaches each event.
var _market_ids: Array = []
## Regulator token holders as last drawn, kept current through the events
## being played (see `_paid_market_ids`).
var _shown_tokens: Array = []
## Companies of shares sold to the Market in the batch being played, by card
## id (they have no card view until the next render).
var _sold_companies: Dictionary = {}
## What the other players did last, shown in the prompt while you wait.
var _action_note := ""
## Where each opponent's kept shares lie on the felt (dp), by seat.
var _portfolio_spots: Dictionary = {}
## Notch / Dynamic Island (x) and home indicator (y) insets, canvas units.
var _insets := Vector2.ZERO


func _ready() -> void:
	_build_layout()
	if Net.tutorial_mode:
		enable_coach()
	Net.view_updated.connect(_on_view)
	Net.lobby_updated.connect(_on_next_lobby)
	Net.events_received.connect(_on_events)
	Net.server_error.connect(_on_error)
	Net.connection_failed.connect(_on_connection_failed)
	Net.emote_shown.connect(_on_emote_shown)
	Net.reconnecting.connect(_on_reconnecting)
	Net.reconnected.connect(_on_reconnected)
	Net.player_forfeited.connect(_on_player_forfeited)
	Net.custom_deck_changed.connect(_on_room_look)
	Net.earnings_received.connect(func(_e: Dictionary) -> void: _sync_result_buttons())
	get_viewport().size_changed.connect(_on_resized)
	# The lobby opened this scene on the game's first view; render it now.
	if not Net.last_view.is_empty():
		_on_view(Net.last_view)


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

## A Plus host's felt arrives with the room's look (OP_DECK): repaint.
func _on_room_look() -> void:
	if _board == null:
		return
	_board.felt_color = Cosmetics.table_bg_color()
	_board.edge_color = Cosmetics.table_edge_color()
	UiTheme.paint_room(_room, Cosmetics.table_bg_color(), Vector2(0.5, 0.42))


func _px(dp: float) -> int:
	return int(round(dp * _s))


func _build_layout() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	_s = UiTheme.layout_scale(get_viewport_rect().size)
	_insets = UiTheme.safe_insets(self)
	_hand_scale = HAND_CARD * _s * 100.0 / CardView.W
	_room = UiTheme.room_background(Cosmetics.table_bg_color(), Vector2(0.5, 0.42))
	add_child(_room)

	# The felt and everything lying on it.
	_board = TableBoard.new()
	_board.s = _s
	_board.felt_color = Cosmetics.table_bg_color()
	_board.edge_color = Cosmetics.table_edge_color()
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_board)
	_portfolio_layer = Control.new()
	_portfolio_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_portfolio_layer)
	# While the Market wraps, the Portfolio's name is a tab on the zone's
	# bottom line; a node above your shares draws it so they cannot hide it.
	var portfolio_tag := Control.new()
	portfolio_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portfolio_tag.draw.connect(func() -> void: _board.draw_portfolio_tag(portfolio_tag))
	_board.draw.connect(portfolio_tag.queue_redraw)
	_board.add_child(portfolio_tag)
	_supply_pile = CardView.new()
	_supply_pile.setup(-1, 0, 0, false)
	_supply_pile.selectable = false
	_supply_pile.pivot_offset = Vector2(CardView.W, CardView.H) / 2.0
	_supply_pile.card_pressed.connect(func(_id: int) -> void: _on_draw_pressed())
	_board.add_child(_supply_pile)
	# The count rides on the pile, so a node above the pile draws it.
	_supply_tag = Control.new()
	_supply_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_supply_tag.draw.connect(func() -> void: _board.draw_supply_count(_supply_tag))
	_board.add_child(_supply_tag)
	_market_row = Control.new()
	_market_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_market_row)

	# Opponent plates.
	_seats_layer = Control.new()
	_seats_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seats_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_seats_layer)

	_build_top_bar()
	_build_bottom_bar()

	# Hand fan, standing at the near edge of the felt above the bar.
	_hand_layer = Control.new()
	_hand_layer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hand_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hand_layer)

	_drag = HandDrag.new(self)
	add_child(_drag)

	# Urgency glow: a pulsing red rim while your own step runs out.
	_glow = Panel.new()
	var glow_style := StyleBoxFlat.new()
	glow_style.draw_center = false
	glow_style.border_color = Companies.ALERT
	glow_style.set_border_width_all(12)
	_glow.add_theme_stylebox_override("panel", glow_style)
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.visible = false
	add_child(_glow)
	sfx = Sfx.new()
	add_child(sfx)

	# Effects overlay (flying cards and coins).
	_fx_layer = Control.new()
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx_layer)
	_build_social_layer()
	_build_result_panel()
	_build_get_ready()
	_build_forfeit_confirm()
	_build_notice()

	# Close-up of a held card, above everything else.
	_peek_layer = Control.new()
	_peek_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_peek_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_peek_layer)
	_layout()


## Top of the top bar's row, px, when it sits under the safe area: right at
## the safe area's edge on a phone with a notch or Dynamic Island, TOP_BAR_Y
## below the screen's edge elsewhere. Beside a cut-out, see _place_top_bar.
func _top_bar_y() -> float:
	return maxf(float(_px(TOP_BAR_Y)), _insets.x)


## Foot of the top bar, px: everything else on the table starts here.
func _top_bar_bottom() -> float:
	return _bar_foot


## Puts the logo and the timer and Forfeit beside the camera cut-out (the
## Dynamic Island, a notch, a punch hole) when they fit there at
## CUTOUT_MIN_SCALE or more, in the strip the safe area leaves above the
## table; otherwise in a row under the safe area. Sets _bar_foot.
## WHY: that strip was empty, and the row under it pushed the seats down
## (Tal's call, 2026-11-27).
func _place_top_bar() -> void:
	var width := get_viewport_rect().size.x
	var row_h := float(_px(TOP_BAR_H))
	var lw := _top_left.get_combined_minimum_size().x
	# WHY the widest the right side gets (timer shown, "Forfeit"), not its
	# width now: the side must not jump between the two places mid-game.
	var rw := _timer_pill.get_combined_minimum_size().x + _top_right.get_theme_constant("separation") + _leave_button.custom_minimum_size.x
	var margin := float(_px(16))
	var y := _top_bar_y()
	var f := 1.0
	_beside_cutout = false
	if _cutout.has_area():
		var edge := float(_px(CUTOUT_EDGE))
		var gap := float(_px(8))
		var fit := minf(1.0, minf((_cutout.position.x - gap - edge) / maxf(lw, 1.0), (width - edge - _cutout.end.x - gap) / maxf(rw, 1.0)))
		if fit >= CUTOUT_MIN_SCALE:
			_beside_cutout = true
			f = fit
			margin = edge
			y = maxf(0.0, _cutout.get_center().y - row_h * f / 2.0)
	_top_left.size = Vector2(lw, row_h)
	_top_right.size = Vector2(rw, row_h)
	for group: Control in [_top_left, _top_right]:
		group.scale = Vector2.ONE * f
		group.position.y = y
	_top_left.position.x = margin
	_top_right.position.x = width - margin - rw * f
	_bar_foot = maxf(y + row_h * f, _insets.x if _beside_cutout else 0.0) + _px(TOP_BAR_PAD)


## Highest place for the notice pill, px: just under the top bar.
func _notice_top() -> float:
	return _top_bar_bottom() + _px(4)


## The plate slots for the opponents in the current view.
func _current_slots() -> Array:
	var n: int = (view.get("seats", []) as Array).size() - 1 if not view.is_empty() else 1
	return PLATE_SLOTS[clampi(n, 1, PLATE_SLOTS.size()) - 1]


## The design y (dp, felt centre at 400) of the highest plate in `slots`.
static func _highest_slot_y(slots: Array) -> float:
	var y := INF
	for slot in slots:
		y = minf(y, float(slot[2]))
	return y


## `slots` with every wide plate in the middle made as narrow as the others.
static func _narrowed(slots: Array) -> Array:
	var out := []
	for slot in slots:
		var copy: Array = slot.duplicate()
		if String(copy[0]) == "C" and int(copy[3]) > PLATE_W_NARROW and slots.size() > 1:
			copy[3] = PLATE_W_NARROW
		out.append(copy)
	return out


## Left edge (px) of a plate in `slot` on a screen `screen_w` px wide.
func _slot_x(slot: Array, screen_w: float) -> float:
	var w: float = float(slot[3]) * _s
	var x: float = float(slot[1]) * _s
	match String(slot[0]):
		"R":
			x = screen_w - x - w
		"C":
			x = screen_w / 2.0 + x - w / 2.0
	return x


## How far the plates in `slots` may close up towards the felt (1 = as
## designed): plates that stand above one another keep PLATE_MIN_GAP
## between them, including above a plate that stays put (PLATE_FIXED_Y).
func _plate_ky_min(slots: Array, screen_w: float) -> float:
	var ky := PLATE_KY_FLOOR
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			var a: Array = slots[i]
			var b: Array = slots[j]
			var ax := _slot_x(a, screen_w)
			var bx := _slot_x(b, screen_w)
			if ax + float(a[3]) * _s <= bx or bx + float(b[3]) * _s <= ax:
				continue
			var ya := float(a[2])
			var yb := float(b[2])
			if ya > yb:
				var t := ya
				ya = yb
				yb = t
			if ya == yb or ya >= PLATE_FIXED_Y:
				continue
			# a (higher) closes up; b too unless it stands beside the Market.
			var room := PLATE_H + PLATE_MIN_GAP
			if yb >= PLATE_FIXED_Y:
				ky = maxf(ky, (room + 400.0 - yb) / (400.0 - ya))
			else:
				ky = maxf(ky, room / (yb - ya))
	return minf(ky, 1.0)


## A plate's top (px) below the felt's centre for `slot`, as closed up by
## _plate_ky. Plates as low as the Market stay where they are designed.
func _plate_dy(slot: Array) -> float:
	var y := float(slot[2])
	return (y - 400.0) * _s * (1.0 if y >= PLATE_FIXED_Y else _plate_ky)


## The top bar, on the room's own background with no words (Tal's call,
## 2026-11-27): the logo on the left, the step timer and Leave (Forfeit in a
## live game) on the right, beside the camera cut-out where they fit
## (_place_top_bar). Whose turn it is shows on the gold plate.
func _build_top_bar() -> void:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_top_bar = holder
	_top_bar_home = holder.get_index()
	# WHY two groups and not one row: beside a cut-out each side scales on
	# its own, and a container would put the scale back to 1.
	_top_left = HBoxContainer.new()
	_top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_top_left)
	_top_right = HBoxContainer.new()
	_top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right.add_theme_constant_override("separation", _px(8))
	_top_right.alignment = BoxContainer.ALIGNMENT_END
	holder.add_child(_top_right)
	var top := _top_right
	var brand := LogoTitle.new()
	brand.px = _px(17)
	brand.tilt = 0.0
	brand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_left.add_child(brand)
	# The step timer in a cream pill, like the plates round the table; it
	# turns red and ticks while your own step runs out.
	_timer_pill = PanelContainer.new()
	var pill := UiTheme.ink_box(UiTheme.CREAM, _px(15), maxi(2, _px(1.5)))
	pill.content_margin_left = _px(9)
	pill.content_margin_right = _px(9)
	pill.content_margin_top = _px(3)
	pill.content_margin_bottom = _px(4)
	_timer_pill.add_theme_stylebox_override("panel", pill)
	_timer_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_timer_pill.visible = false
	_timer_pill.resized.connect(func() -> void: _timer_pill.pivot_offset = _timer_pill.size / 2.0)
	top.add_child(_timer_pill)
	_timer_label = UiTheme.label("", _px(15), UiTheme.OUTLINE, true)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# WHY: wide enough for two digits, so the pill does not twitch at 9s.
	_timer_label.custom_minimum_size.x = UiTheme.display_font().get_string_size("00s", HORIZONTAL_ALIGNMENT_LEFT, -1, _px(15)).x
	_timer_pill.add_child(_timer_label)
	_leave_button = UiTheme.button("Leave", _px(13), _px(44), "ghost")
	_leave_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_leave_button.pressed.connect(_on_leave_pressed)
	top.add_child(_leave_button)
	# Leave is as wide as Forfeit, so the right side keeps its width.
	_leave_button.text = "Forfeit"
	var forfeit_w := _leave_button.get_combined_minimum_size().x
	_leave_button.text = "Leave"
	_leave_button.custom_minimum_size.x = forfeit_w
	_cutout = UiTheme.top_cutout(self)
	_place_top_bar()
	# WHY: the timer shows and Leave turns into Forfeit after the build, and
	# the right side must stay clear of the cut-out as it widens.
	_top_right.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)


## The cream bar at the bottom: you, then the prompt in ink, then the move
## buttons. WHY cream: the table keeps its light seats and bar; the night
## look is for sheets and panels (docs/design/theme.md).
func _build_bottom_bar() -> void:
	_bar = PanelContainer.new()
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.CREAM
	style.border_color = UiTheme.OUTLINE
	style.border_width_top = _px(2)
	style.corner_radius_top_left = _px(20)
	style.corner_radius_top_right = _px(20)
	style.anti_aliasing = true
	style.content_margin_left = _px(14)
	style.content_margin_right = _px(14)
	style.content_margin_top = _px(8)
	style.content_margin_bottom = _px(14) + _insets.y
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = _px(14)
	_bar.add_theme_stylebox_override("panel", style)
	add_child(_bar)
	_bar.resized.connect(_layout)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", _px(6))
	_bar.add_child(column)

	var me_row := HBoxContainer.new()
	me_row.add_theme_constant_override("separation", _px(6))
	column.add_child(me_row)
	_me_view = SeatView.new()
	_me_view.s = _s
	_me_view.strip = true
	# WHY: the strip draws its capital ink or cream to suit the bar.
	_me_view.bar_color = style.bg_color
	_me_view.avatar_color = AvatarView.BACKS[0]
	_me_view.custom_minimum_size = Vector2(0, _px(36))
	_me_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_me_view.visible = false
	me_row.add_child(_me_view)
	_seat_views.append(_me_view)
	_emote_button = UiTheme.button("😊", _px(16), _px(36), "ghost")
	_emote_button.tooltip_text = "Emotes"
	_emote_button.custom_minimum_size.x = maxf(48, _px(40))
	_emote_button.pressed.connect(_toggle_emote_bar)
	me_row.add_child(_emote_button)
	var help := UiTheme.button("?", _px(16), _px(36), "ghost")
	help.tooltip_text = "Rules"
	help.custom_minimum_size.x = maxf(48, _px(40))
	help.add_theme_font_override("font", UiTheme.display_font())
	# Mid-game, the rules open on the turn page.
	help.pressed.connect(func() -> void: HelpScreen.open_over(self, HelpScreen.Tab.TURN))
	me_row.add_child(help)

	_prompt = UiTheme.body("", _px(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	# WHY two lines and a full button height: the felt and hand sit on top
	# of this bar, so a bar that grew and shrank with the prompt's lines or
	# with the buttons shown would shift the table between turns and right
	# after a card lands.
	column.add_child(_prompt)
	_prompt.custom_minimum_size = Vector2(0, maxf(_px(38), _prompt_height(2)))
	_prompt.resized.connect(_hold_prompt_height)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", _px(8))
	buttons.custom_minimum_size = Vector2(0, _px(BUTTON_H))
	column.add_child(buttons)
	_draw_button = _make_button(buttons, "Draw from supply", _on_draw_pressed, "primary")
	_keep_button = _make_button(buttons, "Keep", _on_keep_pressed, "primary")
	_sell_button = _make_button(buttons, "Sell to Market", _on_sell_pressed)
	_cancel_button = _make_button(buttons, "Cancel", _on_cancel_pressed, "ghost")
	_cancel_button.size_flags_horizontal = Control.SIZE_FILL


## Dividend day: a gold-banded panel with the standings and each payout.
func _build_result_panel() -> void:
	_result_backdrop = ColorRect.new()
	_result_backdrop.color = Color(UiTheme.NIGHT, 0.72)
	_result_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_backdrop.visible = false
	add_child(_result_backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_backdrop.add_child(center)
	var deed := UiTheme.panel(UiTheme.GOLD, "Dividend day")
	_result_panel = deed["panel"]
	_result_panel.custom_minimum_size = Vector2(minf(get_viewport_rect().size.x, 720.0) - _px(32), 0)
	center.add_child(_result_panel)
	var result_box := VBoxContainer.new()
	result_box.add_theme_constant_override("separation", _px(12))
	deed["body"].add_child(result_box)
	_result_rows = VBoxContainer.new()
	_result_rows.add_theme_constant_override("separation", _px(6))
	result_box.add_child(_result_rows)
	# Who collected what, company by company, in the quieter second voice.
	_result_label = UiTheme.body("", _px(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	result_box.add_child(_result_label)
	# Why there is no earnings report: said once, plainly (see _render_result).
	_result_away = UiTheme.body(AWAY_TEXT, _px(UiTheme.TYPE_LABEL), UiTheme.OUTLINE)
	_result_away.visible = false
	result_box.add_child(_result_away)
	var result_buttons := HBoxContainer.new()
	result_buttons.add_theme_constant_override("separation", _px(8))
	result_box.add_child(result_buttons)
	# With a receipt to show, the gold button leads on to the earnings
	# report, which has its own Play again; otherwise (a watcher, a seat a bot finished) Play again is here. Leave is always
	# one tap away.
	_result_continue = _make_button(result_buttons, "Continue", _when_armed(_on_result_continue), "primary")
	_result_again = _make_button(result_buttons, "Play again", _when_armed(_on_play_again), "primary")
	_result_again.visible = true
	_result_leave = _make_button(result_buttons, "Leave", _when_armed(_on_leave), "ghost")
	_result_leave.visible = true
	_result_leave.size_flags_horizontal = Control.SIZE_FILL
	# The same width as the standings, so the sheet's edge holds at the swap.
	_earnings_report = EarningsReport.new()
	_earnings_report.setup()
	_earnings_report.custom_minimum_size = Vector2(_result_panel.custom_minimum_size.x, 0)
	_earnings_report.visible = false
	_earnings_report.play_again.connect(_on_play_again)
	_earnings_report.leave.connect(_on_leave)
	center.add_child(_earnings_report)
	_build_wait_panel()


## What stands on the table between Play again and the next game's first view.
## WHY: a quick play waits up to 20 seconds for players, and the finished
## game's table alone looked frozen.
func _build_wait_panel() -> void:
	_wait_overlay = ColorRect.new()
	# The result's own shade, so the swap from it does not flicker.
	_wait_overlay.color = _result_backdrop.color
	_wait_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wait_overlay.visible = false
	add_child(_wait_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wait_overlay.add_child(center)
	var deed := UiTheme.panel(UiTheme.VIOLET, "Next game")
	_wait_panel = deed["panel"]
	_wait_panel.custom_minimum_size = Vector2(minf(get_viewport_rect().size.x - _px(48), _px(300)), 0)
	_wait_title = deed["title"]
	center.add_child(_wait_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(14))
	deed["body"].add_child(box)
	_wait_label = UiTheme.body("", _px(UiTheme.TYPE_BODY))
	_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_wait_label)
	_wait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wait_buttons = HBoxContainer.new()
	_wait_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_wait_buttons.add_theme_constant_override("separation", _px(8))
	box.add_child(_wait_buttons)
	_wait_start = _make_button(_wait_buttons, "Start with bots", _on_wait_start, "primary")
	_wait_leave = _make_button(_wait_buttons, "Leave", _on_wait_leave, "ghost")
	_wait_leave.visible = true
	_wait_leave.size_flags_horizontal = Control.SIZE_FILL


func _show_wait() -> void:
	_next_game = NextGame.JOINING
	_next_lobby = {}
	_wait_title.text = "Next game" if _next_is_bots else "Finding players"
	_wait_label.text = "Starting a game against %d bots…" % Net.bot_count if _next_is_bots else "Finding a game…"
	# The wait for players has its full size from the start, so the buttons
	# do not move once they answer (_on_seated).
	_wait_label.custom_minimum_size.y = 0.0 if _next_is_bots else _prompt_height(3)
	_wait_buttons.visible = not _next_is_bots
	_wait_start.visible = not _next_is_bots
	_wait_start.disabled = true
	_wait_leave.disabled = true
	if _wait_tween != null:
		_wait_tween.kill()
	_wait_panel.visible = true
	_wait_overlay.visible = true
	_wait_overlay.modulate.a = 1.0
	_wait_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var pause := BOTS_WAIT_PAUSE if _next_is_bots else 0.0
	_wait_panel.modulate.a = 0.0
	_wait_tween = create_tween()
	_wait_tween.tween_interval(pause)
	_wait_tween.tween_property(_wait_panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_wait_tween.tween_interval(WAIT_LEAVE_AFTER - pause)
	_wait_tween.tween_callback(func() -> void:
		_wait_buttons.visible = true
		_wait_leave.disabled = false)


## Seated in the next game's lobby: a wait for players can now be cut short.
func _on_seated() -> void:
	_next_game = NextGame.LOBBY
	if _next_is_bots:
		return
	_wait_start.disabled = false
	_wait_leave.disabled = false
	if not _next_lobby.is_empty():
		_on_next_lobby(_next_lobby)


## The next game is here: its get-ready shade fades in as this one goes.
func _end_wait() -> void:
	if _next_game == NextGame.NONE:
		return
	_next_game = NextGame.NONE
	_wait_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_start.disabled = true
	_wait_leave.disabled = true
	_wait_tween.kill()
	_wait_tween = create_tween()
	_wait_tween.tween_property(_wait_overlay, "modulate:a", 0.0, 0.18)
	_wait_tween.tween_callback(func() -> void: _wait_overlay.visible = false)


## The lobby of the next game counts down here as it does on the home screen.
func _on_next_lobby(lobby: Dictionary) -> void:
	_next_lobby = lobby
	if _next_game != NextGame.LOBBY or _next_is_bots:
		return
	var text := "%d of %d players" % [lobby.get("seats", []).size(), int(lobby.get("maxSeats", 0))]
	var starts := float(lobby.get("startsAt", 0))
	if starts > 0:
		var secs := maxi(0, int((starts - Time.get_unix_time_from_system() * 1000.0) / 1000.0))
		text += "\nStarting in %ds.\nEmpty seats become bots." % secs
	_wait_label.text = text


func _on_wait_start() -> void:
	_wait_start.disabled = true
	Net.send_start_now()


func _on_wait_leave() -> void:
	_wait_leave.disabled = true
	_wait_start.disabled = true
	if _next_game == NextGame.LOBBY:
		# On a connection that went silent the leave would wait half a
		# minute for its answer; this ping drops it after 3 seconds.
		Net._beat(3.0)
		_on_leave()
	elif _next_game == NextGame.JOINING:
		# WHY not awaited: the connection may be the very thing that hangs.
		# Net drops the join on its way (play_again).
		Net.leave_match()
		get_tree().change_scene_to_file("res://scenes/main.tscn")


## True when the server sent a receipt for the game that just ended.
func _has_earnings() -> bool:
	return not Net.last_earnings.is_empty() and not Net.tutorial_mode and _my_seat >= 0


func _sync_result_buttons() -> void:
	if _result_continue == null:
		return
	var onward := _has_earnings()
	# The tutorial leads on home, where the name step waits for a new player.
	_result_continue.visible = onward or Net.tutorial_mode
	_result_again.visible = not _result_continue.visible
	_result_leave.visible = not Net.tutorial_mode


func _when_armed(action: Callable) -> Callable:
	return func() -> void:
		if Time.get_ticks_msec() >= _result_armed_at:
			action.call()


## Standings to earnings report: the sheet swaps in over a night shade.
func _on_result_continue() -> void:
	if Net.tutorial_mode:
		_on_leave()
		return
	if not _has_earnings() or _report_open:
		return
	_report_open = true
	_result_panel.visible = false
	_earnings_report.show_report(Net.last_earnings)


## Back to the standings for the next game's Dividend day.
func _close_report() -> void:
	_report_open = false
	if _earnings_report != null:
		_earnings_report.finish_motion()
		_earnings_report.visible = false
	_result_panel.visible = true


func _on_resized() -> void:
	_layout()
	if not view.is_empty():
		_render()


## Places the felt, the plates and the hand for the current screen size.
## The felt's centre sits midway between the top bar and the bottom bar,
## as on the design artboard, unless the plates need it lower to clear the
## top bar.
func _layout() -> void:
	if _board == null or _bar == null:
		return
	var screen := get_viewport_rect().size
	if screen.x < 200:
		screen = Vector2(720, 1280)
	_place_top_bar()
	var top := _top_bar_bottom()
	var bar_top := screen.y - maxf(_bar.size.y, _bar.get_combined_minimum_size().y)
	var origin_y := (top + bar_top) / 2.0 + 18.0 * _s
	# The highest plate stands clear under the top bar's row.
	# WHY: safe-area insets (the notch or Dynamic Island) and the tall bar
	# both take height from the artboard, and centring the felt between them
	# pushed the top plates up under the logo, the turn and Forfeit. The
	# plates first close up towards the felt (never onto each other), and
	# only what is still missing moves the felt down, so your Portfolio
	# keeps as much room above your hand as it can.
	var slots := _current_slots()
	var reach := (400.0 - _highest_slot_y(slots)) * _s
	var clear_y := _top_bar_bottom() + _px(PLATE_GAP)
	_plate_ky = 1.0
	_slots = slots
	var short := clear_y - (origin_y - reach)
	if short > 0.0:
		# A wide plate in the middle that would run into the plates beside
		# it as they close up turns narrow (it loses only the word "capital").
		var narrow := _narrowed(slots)
		if _plate_ky_min(narrow, screen.x) < _plate_ky_min(slots, screen.x):
			_slots = narrow
		_plate_ky = maxf(_plate_ky_min(_slots, screen.x), 1.0 - short / reach)
		origin_y = maxf(origin_y, clear_y + reach * _plate_ky)
	_board.origin = Vector2(screen.x / 2.0, origin_y)
	_board.queue_redraw()
	var hand_h := CardView.H * _hand_scale + 40.0 * _s
	_hand_layer.offset_bottom = bar_top - screen.y
	_hand_layer.offset_top = _hand_layer.offset_bottom - hand_h
	_emote_bar.offset_bottom = bar_top - screen.y - _px(6)
	# The notice stands in the strip between the top bar and the highest
	# seat plate, which grows with the screen's height: centred in it, and
	# never higher than just under the top bar. Where that strip has no room
	# for two lines (notched phones, many players, a tall prompt) it stands
	# over the felt just above your hand instead.
	# WHY not on the top bar's row or the plates: the row holds the camera
	# or is too narrow beside the timer, and the plates' names must stay in
	# sight (a long notice wraps to two lines).
	var strip_top := _notice_top()
	var plate_top := _board.origin.y - reach * _plate_ky
	var two_lines := _px(UiTheme.TYPE_LABEL * 1.35 * 2 + 7)
	if plate_top - strip_top >= two_lines:
		_notice_holder.offset_top = maxf(_notice_top(), (strip_top + plate_top - two_lines) / 2.0)
	else:
		_notice_holder.offset_top = screen.y + _hand_layer.offset_top - two_lines - _px(6)
	# The get-ready content centres between the top bar and the bottom bar.
	if _ready_center != null:
		_ready_center.offset_top = _top_bar_bottom()
		_ready_center.offset_bottom = bar_top - screen.y
	_place_supply()


## The countdown before the first turn: a gold 3-2-1 over rays, who starts,
## then the seat order on a cream card. The shade covers the whole screen,
## home indicator included; the top bar is lifted above it while it
## shows so Forfeit stays in reach.
func _build_get_ready() -> void:
	_ready_overlay = ColorRect.new()
	_ready_overlay.color = Color(UiTheme.NIGHT, 0.82)
	_ready_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ready_overlay.visible = false
	add_child(_ready_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = _top_bar_bottom()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ready_overlay.add_child(center)
	_ready_center = center
	# Everything on the shade ignores the mouse (labels already do): during
	# GO! the shade lets taps through, and a PASS container would eat them.
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", _px(8))
	center.add_child(column)
	_ready_burst = CountdownBurst.new()
	_ready_burst.px = _px(110)
	column.add_child(_ready_burst)
	_ready_first = UiTheme.label("", _px(22), Color.WHITE, true)
	_ready_first.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ready_first.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	_ready_first.add_theme_constant_override("outline_size", _px(4))
	column.add_child(_ready_first)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.CREAM
	style.border_color = UiTheme.OUTLINE
	style.set_border_width_all(_px(2))
	style.border_width_bottom = _px(5)
	style.set_corner_radius_all(_px(16))
	style.content_margin_left = _px(18)
	style.content_margin_right = _px(18)
	style.content_margin_top = _px(12)
	style.content_margin_bottom = _px(14)
	style.anti_aliasing = true
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(_px(280), 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", _px(6))
	card.add_child(box)
	var order_title := UiTheme.label("TURN ORDER", _px(11), UiTheme.INK_SOFT, true)
	box.add_child(order_title)
	_ready_seats = UiTheme.label("", _px(16), UiTheme.OUTLINE)
	_ready_seats.add_theme_constant_override("line_spacing", _px(2))
	box.add_child(_ready_seats)
	var tip := UiTheme.label("Collect shares, hold the most of a company, and cash in on dividend day.", _px(12), UiTheme.INK_SOFT)
	tip.add_theme_font_override("font", UiTheme.body_font())
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(_px(244), 0)
	box.add_child(tip)


func _build_forfeit_confirm() -> void:
	_forfeit_overlay = ColorRect.new()
	_forfeit_overlay.color = Color(UiTheme.NIGHT, 0.72)
	_forfeit_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_forfeit_overlay.visible = false
	add_child(_forfeit_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_forfeit_overlay.add_child(center)
	var deed := UiTheme.panel(UiTheme.BADGE, "Forfeit this game?")
	deed["panel"].custom_minimum_size = Vector2(minf(get_viewport_rect().size.x - _px(48), _px(300)), 0)
	center.add_child(deed["panel"])
	SheetMotion.attach(_forfeit_overlay, center, Callable(), null, deed["panel"])
	UiTheme.add_grabber(deed["band"])
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(14))
	deed["body"].add_child(box)
	box.add_child(UiTheme.body("A bot plays your seat for the rest of the game and you can't come back to it. It counts as a game played, with no XP.", _px(UiTheme.TYPE_BODY)))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", _px(8))
	box.add_child(buttons)
	_make_button(buttons, "Forfeit", _on_forfeit_confirmed, "danger").visible = true
	_make_button(buttons, "Keep playing", func() -> void: SheetMotion.close(_forfeit_overlay), "primary").visible = true


## The pill for one-off messages, centred in the gap between the top bar
## and the far plates. WHY small: any taller and it covers the names on
## those plates, often the very player the message is about.
func _build_notice() -> void:
	var holder := CenterContainer.new()
	_notice_holder = holder
	holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	holder.offset_top = _notice_top()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_notice = PanelContainer.new()
	_notice.theme = UiTheme.paper_theme()
	var toast := UiTheme.ink_box(UiTheme.CREAM, _px(14), maxi(2, _px(1.5)))
	toast.content_margin_left = _px(14)
	toast.content_margin_right = _px(14)
	toast.content_margin_top = _px(3)
	toast.content_margin_bottom = _px(4)
	toast.shadow_color = Color(0, 0, 0, 0.35)
	toast.shadow_size = _px(6)
	toast.shadow_offset = Vector2(0, _px(3))
	_notice.add_theme_stylebox_override("panel", toast)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.visible = false
	_notice_label = UiTheme.body("", _px(UiTheme.TYPE_LABEL))
	_notice_label.add_theme_constant_override("line_spacing", 0)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Two lines at most: a third would cover the names on the far plates.
	_notice_label.max_lines_visible = 2
	_notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.add_child(_notice_label)
	holder.add_child(_notice)
	_notice.resized.connect(func() -> void: _notice.pivot_offset = _notice.size / 2.0)


## Says something that happened once (an error, a mute, a forfeit) in a
## pill under the top bar, then lets it fade. A new notice takes over the
## pill where it stands instead of queueing behind the old one.
func _show_notice(text: String) -> void:
	if text.is_empty():
		return
	_notice_label.text = text.substr(0, 1).to_upper() + text.substr(1)
	var px := _px(UiTheme.TYPE_LABEL)
	var room := get_viewport_rect().size.x - _px(32 + 28)
	var wide := UiTheme.body_font().get_string_size(_notice_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# WHY: a wrapping label in a centring container shrinks to one word
	# unless it is told its width.
	_notice_label.custom_minimum_size.x = minf(ceilf(wide) + 2.0, room)
	if _notice_tween != null:
		_notice_tween.kill()
	var fresh := not _notice.visible
	if fresh:
		_notice.modulate.a = 0.0
	_notice.visible = true
	_notice_tween = create_tween()
	_notice_tween.tween_property(_notice, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if fresh:
		# WHY from(): the centring container puts the scale back to 1 when
		# it sorts, so a scale set before the tween would be lost.
		_notice_tween.parallel().tween_property(_notice, "scale", Vector2.ONE, 0.16).from(Vector2.ONE * 0.96).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_notice_tween.tween_interval(2.2 + 0.03 * text.length())
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.12)
	_notice_tween.tween_callback(func() -> void: _notice.visible = false)


func _build_social_layer() -> void:
	# Emote bar: a night strip above the bottom bar, with the six pictures
	# in one row and the phrases in two rows of four under them.
	# WHY two grids: fourteen buttons in one row of seven ran off the screen.
	_emote_bar = PanelContainer.new()
	_emote_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_emote_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_emote_bar.offset_left = _px(10)
	_emote_bar.offset_right = -_px(10)
	_emote_bar.visible = false
	var bar_style := UiTheme.ink_box(UiTheme.CREAM, _px(14), maxi(2, _px(1.5)))
	bar_style.border_width_bottom = maxi(2, _px(1.5)) + _px(3)
	bar_style.set_content_margin_all(_px(8))
	bar_style.content_margin_bottom = _px(11)
	bar_style.shadow_color = Color(0, 0, 0, 0.35)
	bar_style.shadow_size = _px(6)
	bar_style.shadow_offset = Vector2(0, _px(3))
	_emote_bar.add_theme_stylebox_override("panel", bar_style)
	add_child(_emote_bar)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", _px(6))
	_emote_bar.add_child(rows)
	var pictures := GridContainer.new()
	pictures.columns = Protocol.EMOJI_COUNT
	var phrases := GridContainer.new()
	phrases.columns = 4
	for grid in [pictures, phrases]:
		grid.add_theme_constant_override("h_separation", _px(6))
		grid.add_theme_constant_override("v_separation", _px(6))
		rows.add_child(grid)
	for e in Protocol.EMOTES:
		var picture := Protocol.is_emoji(e["id"])
		# Emoji read at a glance only when larger than the phrase text.
		var b := UiTheme.button(e["text"], _px(16) if picture else _px(UiTheme.TYPE_LABEL), _px(44), "ghost" if picture else "")
		# WHY no clip_text: with it the four columns were equal and "Good
		# move" lost its last letter on tall screens. Unclipped, each column
		# is as wide as its longest phrase.
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = e["id"]
		b.pressed.connect(func() -> void:
			Net.send_emote(id)
			_emote_bar.visible = false)
		(pictures if picture else phrases).add_child(b)

	# Seat menu: mute, report, block. Opened by tapping an opponent's seat.
	# Its look and touch-sized rows come from the theme (PopupMenu).
	_seat_menu = PopupMenu.new()
	_seat_menu.transparent_bg = true
	# Seat plates abbreviate names at crowded tables. Read-only headings
	# show the full identity and balance without adding a tappable action.
	_seat_menu.theme = Theme.new()
	_seat_menu.theme.set_color("font_disabled_color", "PopupMenu", UiTheme.INK_SOFT)
	_seat_menu.add_item("", 3)
	_seat_menu.set_item_disabled(0, true)
	_seat_menu.set_item_auto_translate_mode(0, Node.AUTO_TRANSLATE_MODE_DISABLED)
	_seat_menu.add_item("", 4)
	_seat_menu.set_item_disabled(1, true)
	_seat_menu.add_item("Mute", 0)
	_seat_menu.add_item("Report", 1)
	_seat_menu.add_item("Block", 2)
	_seat_menu.id_pressed.connect(_on_seat_menu)
	add_child(_seat_menu)

	# Reconnect overlay.
	_reconnect_overlay = ColorRect.new()
	_reconnect_overlay.color = Color(UiTheme.NIGHT, 0.72)
	_reconnect_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reconnect_overlay.visible = false
	add_child(_reconnect_overlay)
	var rc := CenterContainer.new()
	rc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reconnect_overlay.add_child(rc)
	var deed := UiTheme.panel(UiTheme.VIOLET, "Reconnecting")
	deed["panel"].custom_minimum_size = Vector2(minf(get_viewport_rect().size.x - _px(48), _px(280)), 0)
	_reconnect_label = UiTheme.body("", _px(UiTheme.TYPE_BODY))
	_reconnect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reconnect_title = deed["title"]
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", _px(12))
	deed["body"].add_child(stack)
	stack.add_child(_reconnect_label)
	# WHY a way out: in a game the reconnect does not give up on its own.
	_reconnect_leave = UiTheme.button("Back to lobby", _px(15), _px(44), "ghost")
	_reconnect_leave.pressed.connect(_on_reconnect_leave)
	stack.add_child(_reconnect_leave)
	rc.add_child(deed["panel"])


func _toggle_emote_bar() -> void:
	_emote_bar.visible = not _emote_bar.visible


func _on_emote_shown(seat: int, emote: String) -> void:
	var seats: Array = view.get("seats", [])
	if seat < 0 or seat >= seats.size():
		return
	if Net.is_muted(String(seats[seat].get("id", ""))):
		return
	var text := Protocol.emote_text(emote)
	if text.is_empty():
		return
	_show_bubble(seat, text, _px(18) if Protocol.is_emoji(emote) else 0)


## A speech bubble over a seat: cream paper with the ink outline, so it
## reads as the seat's own voice. `font_size` 0 is the label size.
func _show_bubble(seat: int, text: String, font_size: int = 0) -> void:
	var old = _emote_bubbles.get(seat)
	if old != null and is_instance_valid(old):
		old.queue_free()
	var bubble := PanelContainer.new()
	var style := UiTheme.ink_box(UiTheme.CREAM, _px(10), maxi(2, _px(1.5)))
	style.border_width_bottom = maxi(2, _px(1.5)) + _px(2)
	style.content_margin_left = _px(9)
	style.content_margin_right = _px(9)
	style.content_margin_top = _px(4)
	style.content_margin_bottom = _px(5)
	bubble.add_theme_stylebox_override("panel", style)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := UiTheme.label(text, font_size if font_size > 0 else _px(UiTheme.TYPE_LABEL), UiTheme.OUTLINE)
	bubble.add_child(label)
	_fx_layer.add_child(bubble)
	# Up and to the right of the avatar, pulled back in at the screen edge.
	var sz := bubble.get_combined_minimum_size()
	var at := _seat_anchor(seat) + Vector2(_px(12), -_px(16) - sz.y)
	at.x = clampf(at.x, _px(6), get_viewport_rect().size.x - sz.x - _px(6))
	at.y = maxf(at.y, _top_bar_bottom() + _px(4))
	bubble.global_position = at
	# It grows out of the corner nearest the avatar it speaks for.
	bubble.pivot_offset = Vector2(clampf(_seat_anchor(seat).x - at.x, 0.0, sz.x), sz.y)
	bubble.modulate.a = 0.0
	bubble.scale = Vector2.ONE * 0.9
	_emote_bubbles[seat] = bubble
	# WHY the bubble's own tween: it stops when a newer bubble frees this one.
	var tw := bubble.create_tween()
	tw.tween_property(bubble, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bubble, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(bubble, "modulate:a", 0.0, 0.2)
	tw.tween_callback(bubble.queue_free)


func _on_seat_pressed(seat_idx: int, at: Vector2) -> void:
	if seat_idx == _my_seat:
		return
	var seats: Array = view.get("seats", [])
	if seat_idx >= seats.size() or seats[seat_idx].get("isBot", false):
		return
	_seat_menu_target = seat_idx
	var uid := String(seats[seat_idx].get("id", ""))
	var blocked: bool = Net.is_blocked(uid)
	var bronze := int(seats[seat_idx].get("bronze", 0))
	var gold := int(seats[seat_idx].get("gold", 0))
	_seat_menu.set_item_text(0, _seat_name(seat_idx))
	_seat_menu.set_item_text(1, "%d capital" % (bronze + 3 * gold))
	var mute_idx := _seat_menu.get_item_index(0)
	var block_idx := _seat_menu.get_item_index(2)
	_seat_menu.set_item_text(mute_idx, "Unmute" if Net.muted.has(uid) else "Mute")
	_seat_menu.set_item_disabled(mute_idx, blocked)
	_seat_menu.set_item_text(block_idx, "Blocked" if blocked else "Block")
	_seat_menu.set_item_disabled(block_idx, blocked)
	_seat_menu.reset_size()
	# Popup adds the shadow to the window size. Clamp the final bounds
	# before the first frame, including for seats near the right edge.
	_seat_menu.popup()
	var room := get_viewport_rect().size - Vector2(_seat_menu.size) - Vector2.ONE * _px(8)
	_seat_menu.position = Vector2i(at.clamp(Vector2.ONE * _px(8), room.max(Vector2.ONE * _px(8))))


func _on_seat_menu(id: int) -> void:
	var seats: Array = view.get("seats", [])
	if _seat_menu_target < 0 or _seat_menu_target >= seats.size():
		return
	var uid := String(seats[_seat_menu_target].get("id", ""))
	var who := String(seats[_seat_menu_target].get("name", "player"))
	match id:
		0:
			Net.mute_player(uid, not Net.muted.has(uid))
			_show_notice("%s %s" % [who, "muted" if Net.muted.has(uid) else "unmuted"])
		1:
			var ok: bool = await Net.report_player(uid, "behaviour")
			if not is_inside_tree():
				return
			_show_notice("Report sent. Thank you." if ok else "The report did not go through. Try again.")
		2:
			await Net.block_player(uid)
			if not is_inside_tree():
				return
			_show_notice("%s blocked" % who)


## The table dims under the Reconnecting panel while Net keeps trying; in
## a game it tries until the network is back (Net._try_reconnect).
## On the results the standings stay in view: there is no game to rejoin.
func _on_reconnecting(_attempt: int) -> void:
	# The lobby's background retries go on during an offline game; they
	# have nothing to do with its moves.
	if Net.is_local_game():
		return
	# A play sent into the dropped connection may never have arrived.
	_drag.give_up()
	# WHY the match check: a reconnect with no match to rejoin is the
	# lobby's quiet one (tests open a table on views made up offline).
	if _is_over() or Net.match_id.is_empty():
		return
	_show_reconnect("Connection lost. Reconnecting", false)


## The game is over and the player is not seated in the next one yet, so a
## dropped connection has nothing to rejoin.
func _is_over() -> bool:
	return view.get("phase") == "ended" and _next_game != NextGame.LOBBY


func _on_reconnected() -> void:
	# An offline game never had a connection to lose (Net.is_local_game).
	if Net.is_local_game():
		return
	# A "Start with bots" sent into the dropped connection never arrived.
	if _next_game == NextGame.LOBBY:
		_wait_start.disabled = false
	if Net.match_id.is_empty() and not _is_over():
		_show_reconnect("Could not rejoin this game.", true)
	else:
		_reconnect_overlay.visible = false
		_wait_panel.visible = true


func _on_connection_failed(_reason: String) -> void:
	# WHY: a failure while a reconnect runs is that reconnect's business;
	# in a game it keeps trying until the network is back.
	if Net.is_reconnecting() or _is_over() or Net.is_local_game():
		return
	_show_reconnect("Could not reach the server.", true)


## Shows the dimmed Reconnecting panel with `text`; `dead` when it will not
## come back, which turns the way out into the main button.
func _show_reconnect(text: String, dead: bool) -> void:
	# Above the get-ready shade and any panel that opened after it.
	move_child(_reconnect_overlay, -1)
	_reconnect_overlay.visible = true
	# Not two panels on top of each other while waiting for the next game.
	_wait_panel.visible = false
	_reconnect_text = text
	_reconnect_dead = dead
	_reconnect_label.text = text if dead else text + "..."
	_reconnect_title.text = "Connection lost" if dead else "Reconnecting"
	# While it still tries, the way out is a small quiet button; once it
	# cannot come back, it is the gold main action. Leaving a live game
	# goes through the forfeit question, as from the top bar.
	_reconnect_leave.text = "Leave game" if _can_forfeit() and not dead else "Back to lobby"
	_reconnect_leave.theme_type_variation = "PrimaryButton" if dead else "GhostButton"
	_reconnect_leave.size_flags_horizontal = Control.SIZE_FILL if dead else Control.SIZE_SHRINK_CENTER
	_reconnect_leave.add_theme_font_size_override("font_size", _px(15) if dead else _px(13))


## The dots after "Reconnecting" step while it tries, so a long wait does
## not look frozen.
func _step_reconnect_dots() -> void:
	if not _reconnect_overlay.visible or _reconnect_dead:
		return
	var n := int(Time.get_ticks_msec() / 500) % 4
	var text := _reconnect_text + ".".repeat(n)
	if _reconnect_label.text != text:
		_reconnect_label.text = text


func _on_reconnect_leave() -> void:
	if _can_forfeit() and not _reconnect_dead:
		move_child(_forfeit_overlay, -1)
		SheetMotion.open(_forfeit_overlay)
	else:
		_on_leave()


## A move or dialog button, hidden until a step shows it.
func _make_button(parent: Control, text: String, handler: Callable, kind := "") -> Button:
	var b := UiTheme.button(text, _px(15), _px(BUTTON_H), kind)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(handler)
	b.visible = false
	parent.add_child(b)
	return b


## Attach the tutorial coach overlay (idempotent).
func enable_coach() -> void:
	if coach != null:
		return
	coach = Coach.new()
	coach.spot_provider = coach_spot
	add_child(coach)
	# Under the standings and everything else that opens over the table.
	move_child(coach, _result_backdrop.get_index())


## Screen area the coach points at for a step: "supply", "market",
## "market_coins" (the share with the most coins), "portfolio", "tokens"
## (the counts on your own plate) or "leave" (an empty rect for none).
func coach_spot(key: String) -> Rect2:
	match key:
		"supply":
			return _board.zone_rect(TableBoard.ZONE_SUPPLY).grow(10 * _s)
		"market":
			return _board.zone_rect(TableBoard.ZONE_MARKET).grow(8 * _s)
		"portfolio":
			var r := _board.zone_rect(TableBoard.ZONE_PORTFOLIO).grow(4 * _s)
			# On tall phones the hand stands over the near edge.
			var half := r.get_center().y
			for cv in _hand_cards:
				r.end.y = minf(r.end.y, maxf(_shown_rect(cv).position.y, half))
			return r
		"tokens":
			return _me_view.pips_rect().grow(4 * _s)
		"leave":
			return _leave_button.get_global_rect()
		"market_coins":
			var richest: CardView = null
			for cv in _market_row.get_children():
				if cv is CardView and (richest == null or cv.coins > richest.coins):
					richest = cv
			return _shown_rect(richest).grow(5 * _s) if richest != null else Rect2()
	return Rect2()


## The screen rect round a card, its tilt and scale included.
func _shown_rect(cv: CardView) -> Rect2:
	return cv.get_global_transform() * Rect2(Vector2.ZERO, Vector2(CardView.W, CardView.H))


# ---------------------------------------------------------------------------
# Input handlers
# ---------------------------------------------------------------------------

func _on_draw_pressed() -> void:
	if not _allowed("take_supply"):
		return
	Net.send_action(Protocol.take_supply())
	_set_buttons_enabled(false)


func _on_market_card_pressed(card_id: int) -> void:
	if not _is_my_turn() or view.get("phase") != "take" or not _allowed("take_market", card_id):
		return
	Net.send_action(Protocol.take_market(card_id))
	_set_buttons_enabled(false)


func _on_hand_card_pressed(card_id: int) -> void:
	if not _is_my_turn() or view.get("phase") != "play" or not _card_playable(card_id):
		return
	# A card already dropped on the table waits for the server.
	if _drag.dropped != null:
		return
	_selected_card = -1 if _selected_card == card_id else card_id
	for cv in _hand_cards:
		cv.selected = cv.card_id == _selected_card
	_update_prompt()


func _on_keep_pressed() -> void:
	if _selected_card >= 0 and _allowed("play_portfolio", _selected_card):
		_play_card(_selected_card, false)


func _on_sell_pressed() -> void:
	if _selected_card >= 0 and _allowed("play_market", _selected_card):
		_play_card(_selected_card, true)


func _play_card(card_id: int, to_market: bool) -> void:
	Net.send_action(Protocol.play_market(card_id) if to_market else Protocol.play_portfolio(card_id))
	_set_buttons_enabled(false)


func _on_cancel_pressed() -> void:
	_selected_card = -1
	for cv in _hand_cards:
		cv.selected = false
	_update_prompt()


func _on_leave() -> void:
	if _leaving:
		return
	_leaving = true
	if Net.tutorial_mode:
		Net.tutorial_won = _won()
	await Net.leave_match()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _won() -> bool:
	if view.get("result") == null:
		return false
	return view["result"].get("scores", []).any(func(sc: Dictionary) -> bool:
		return int(sc.get("seat", -1)) == _my_seat and int(sc.get("rank", 0)) == 1)


## True while you hold a seat in a real game that is not over yet.
## Offline nothing is counted and nobody plays on, so Leave just leaves.
func _can_forfeit() -> bool:
	return not Net.tutorial_mode and not Net.is_local_game() and _my_seat >= 0 and not view.is_empty() and view.get("phase") != "ended"


func _on_leave_pressed() -> void:
	if _can_forfeit():
		SheetMotion.open(_forfeit_overlay)
	else:
		_on_leave()


func _on_forfeit_confirmed() -> void:
	_forfeit_overlay.visible = false
	if _leaving:
		return
	_leaving = true
	await Net.forfeit()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_player_forfeited(seat: int) -> void:
	var seats: Array = view.get("seats", [])
	if seat < 0 or seat >= seats.size() or seat == _my_seat:
		return
	_show_bubble(seat, "Forfeited")
	_show_notice("%s forfeited. A bot plays their seat." % SeatView.short_name(seats[seat], 12))


func _on_play_again() -> void:
	if _leaving:
		return
	_leaving = true
	_next_is_bots = Net.bots_game
	_result_backdrop.visible = false
	_show_wait()
	_turns_announced = 0
	# A new game starts with the usual two-line prompt again.
	_prompt.custom_minimum_size.y = maxf(_px(38), _prompt_height(2))
	_close_report()
	# The new game's capital is not a change to pop. WHY on the next view
	# too: a re-render of the old view meanwhile (a resize) would remember
	# the old counts again.
	_reset_capital_on_view = true
	for sv in _seat_views:
		sv.reset_capital()
	var ok: bool = await Net.play_again()
	_leaving = false
	if not ok:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	# Its first view may be here already.
	if _next_game == NextGame.JOINING:
		_on_seated()


func _set_buttons_enabled(enabled: bool) -> void:
	for b in [_draw_button, _keep_button, _sell_button, _cancel_button]:
		b.disabled = not enabled
	# One move at a time: no card can be picked up once a move is sent.
	for cv in _hand_cards:
		cv.draggable = enabled and cv.selectable


# ---------------------------------------------------------------------------
# Server messages
# ---------------------------------------------------------------------------

func _on_error(message: String) -> void:
	# Nothing to act on while dividend day plays, and it would cover the scene.
	if _animating and view.get("phase") == "ended":
		return
	_show_notice(message)
	_set_buttons_enabled(true)
	# The move was refused: the card you dropped goes back to your hand.
	if _drag.dropped != null:
		_drag.give_up()
		_render()


func _on_events(_seq: int, events: Array) -> void:
	_pending_events.append_array(events)
	if coach != null:
		coach.on_events(events, view)


func _on_view(v: Dictionary) -> void:
	# A last view of the finished game does not start the next one.
	if v.get("phase") != "ended":
		_end_wait()
		_paid_companies = []
	if _reset_capital_on_view:
		_reset_capital_on_view = false
		for sv in _seat_views:
			sv.reset_capital()
	# WHY not on a second last view (somebody left, or a reconnect): the one
	# before the end still has the capital the dividends are paid from.
	if v.get("phase") != "ended" or view.get("phase") != "ended":
		_last_view = view
	view = v
	_my_seat = int(v.get("you", -1)) if v.get("you") != null else -1
	if v.get("phase") != "ended" and int(v.get("supplyCount", SHOW_READY_AT + 1)) <= SHOW_READY_AT:
		CutScenes.prepare_next()
	_update_get_ready(int(v.get("startsInMs", 0)))
	if not _last_view.is_empty() and not _pending_events.is_empty():
		_play_events_then_render()
	else:
		_pending_events.clear()
		_render()


func _process(_delta: float) -> void:
	_step_reconnect_dots()
	if coach != null:
		coach.set_carrying(_drag.card != null)
	if _ready_ends_msec > 0:
		_update_countdown()
	if view.is_empty():
		return
	var deadline := float(view.get("deadline", 0))
	# WHY the reconnect check: the deadline is stale while the connection is
	# down, and its red pulse and ticks would play under the panel.
	if deadline <= 0 or view.get("phase") == "ended" or _ready_overlay.visible or _reconnect_overlay.visible:
		_timer_label.text = ""
		_timer_pill.visible = false
		_glow.visible = false
		return
	var remaining := int(ceil((deadline - Time.get_unix_time_from_system() * 1000.0) / 1000.0))
	_timer_label.text = "%ds" % maxi(remaining, 0)
	_timer_pill.visible = true
	_update_urgency(remaining)


## Shows the countdown while the server holds the first turn back
## (startsInMs > 0), and ends it once play begins.
func _update_get_ready(starts_in_ms: int) -> void:
	if starts_in_ms > 0 and view.get("phase") != "ended":
		var fading_out := _ready_overlay.visible and _ready_ends_msec == 0
		# A late view from before GO! (its few ms left are latency): GO! stands.
		if fading_out and starts_in_ms <= READY_JITTER_MS:
			return
		var ends := Time.get_ticks_msec() + starts_in_ms
		# WHY: views arrive with a little latency jitter; a later view that
		# moves the end by a few ms must not step the number back.
		if _ready_ends_msec == 0 or absi(ends - _ready_ends_msec) > READY_JITTER_MS:
			_ready_ends_msec = ends
		_fill_get_ready()
		if not _ready_overlay.visible:
			# Fade the shade in; the first number slams in with it.
			if _ready_tween != null:
				_ready_tween.kill()
			_ready_burst.reset()
			_ready_overlay.modulate.a = 0.0
			_ready_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
			_ready_overlay.visible = true
			_ready_tween = create_tween()
			_ready_tween.tween_property(_ready_overlay, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		elif fading_out:
			_ready_tween.kill()
			_ready_overlay.modulate.a = 1.0
			_ready_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		_lift_top_bar(true)
		_update_countdown()
	elif _ready_ends_msec > 0:
		_end_get_ready()


func _fill_get_ready() -> void:
	var seats: Array = view.get("seats", [])
	if seats.is_empty():
		return
	var first := int(view.get("active", 0))
	var lines := PackedStringArray()
	for k in seats.size():
		var i := (first + k) % seats.size()
		var seat: Dictionary = seats[i]
		var who := "You" if i == _my_seat else _short_name(String(seat.get("name", "?")))
		lines.append("%d.  %s%s" % [k + 1, who, "  • bot" if seat.get("isBot", false) else ""])
	_ready_seats.text = "\n".join(lines)
	_ready_first.text = "You go first!" if first == _my_seat else "%s goes first" % _short_name(String(seats[first].get("name", "?")))


## Names longer than READY_NAME_MAX end in an ellipsis on the get-ready card.
## WHY: player names are capped in the client, bot and server names are not.
func _short_name(n: String) -> String:
	return n if n.length() <= READY_NAME_MAX else n.left(READY_NAME_MAX - 1).strip_edges() + "…"


func _update_countdown() -> void:
	var left := _ready_ends_msec - Time.get_ticks_msec()
	if left > 0:
		if _ready_burst.show_value(str(ceili(left / 1000.0))):
			sfx.play("tick", -4.0)
			Sfx.buzz(15)
	else:
		_end_get_ready()


func _end_get_ready() -> void:
	_ready_ends_msec = 0
	if _ready_tween != null:
		_ready_tween.kill()
	# Play has begun: let taps through while GO! holds and fades.
	_ready_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ready_tween = create_tween()
	if view.get("phase") == "ended":
		# The game ended during the countdown: no GO! before dividend day.
		_ready_tween.tween_property(_ready_overlay, "modulate:a", 0.0, 0.15)
	else:
		_ready_burst.show_value("GO!")
		_ready_tween.tween_interval(0.45)
		_ready_tween.tween_property(_ready_overlay, "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_ready_tween.tween_callback(func() -> void:
		_ready_overlay.visible = false
		_ready_overlay.modulate.a = 1.0
		_ready_burst.reset()
		_lift_top_bar(false)
		# The turn chime and YOUR TURN waited for the countdown to clear.
		_announce_turn(String(view.get("phase", ""))))


## Puts the top bar just above the get-ready shade (lift) or back in its
## place under the felt's overlays (dividend day, flying cards, emotes).
## WHY: the shade covers the full screen, but Forfeit must stay tappable.
func _lift_top_bar(lift: bool) -> void:
	if lift:
		if _top_bar.get_index() < _ready_overlay.get_index():
			move_child(_top_bar, _ready_overlay.get_index())
	elif _top_bar.get_index() != _top_bar_home:
		move_child(_top_bar, _top_bar_home)


## Under URGENT_SECONDS on your own step: pulse the rim and tick each second.
func _update_urgency(remaining: int) -> void:
	var urgent := _is_my_turn() and remaining > 0 and remaining <= URGENT_SECONDS
	_glow.visible = urgent
	# The pill goes red with white digits for the last seconds.
	# WHY only on a change: this runs every frame, and each set makes the
	# pill and its label lay out and draw again.
	if urgent != _was_urgent:
		_was_urgent = urgent
		var pill: StyleBoxFlat = _timer_pill.get_theme_stylebox("panel")
		pill.bg_color = UiTheme.BADGE if urgent else UiTheme.CREAM
		_timer_label.add_theme_color_override("font_color", Color.WHITE if urgent else UiTheme.OUTLINE)
	# On your own turn the pill wears a gold rim: with no turn words in the
	# top bar, this is its sign that the move is yours.
	var mine := _is_my_turn()
	if mine != _was_mine:
		_was_mine = mine
		var rim: StyleBoxFlat = _timer_pill.get_theme_stylebox("panel")
		rim.border_color = UiTheme.GOLD if mine else UiTheme.OUTLINE
		rim.set_border_width_all(maxi(3, _px(2.5)) if mine else maxi(2, _px(1.5)))
	if not urgent:
		_last_tick = -1
		return
	_glow.modulate.a = 0.45 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.5)
	if remaining != _last_tick:
		_last_tick = remaining
		sfx.play("tick", -4.0)
		# Each second lands with a small pop, in time with the tick.
		if _timer_tween != null:
			_timer_tween.kill()
		_timer_pill.scale = Vector2.ONE * 1.18
		_timer_tween = create_tween()
		_timer_tween.tween_property(_timer_pill, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if remaining <= 2:
			Sfx.buzz(20)


func _is_my_turn() -> bool:
	return _my_seat >= 0 and int(view.get("active", -1)) == _my_seat and view.get("phase") != "ended"


func _legal(type: String, card_id: int = -1) -> bool:
	for a in view.get("legal", []):
		if a.get("type") != type:
			continue
		if card_id < 0 or int(a.get("cardId", -1)) == card_id:
			return true
	return false


## Legal, and the coached move while the tutorial restricts the first turns.
func _allowed(type: String, card_id: int = -1) -> bool:
	if not _legal(type, card_id):
		return false
	if card_id >= 0 and _restriction.has("company") and _company_in_play(card_id) != int(_restriction["company"]):
		return false
	var take := String(_restriction.get("take", ""))
	var play := String(_restriction.get("play", ""))
	match type:
		"take_supply":
			return take != "market_coins"
		"take_market":
			if take == "supply":
				return false
			if take == "market_coins":
				for slot in view.get("market", []):
					if int(slot["card"]["id"]) == card_id:
						return int(slot.get("coins", 0)) > 0
				return false
		"play_portfolio":
			return play != "market"
		"play_market":
			return play != "portfolio"
	return true


## The company of a share in the Market or in your hand; -1 for any other.
func _company_in_play(card_id: int) -> int:
	var cards: Array = view.get("market", []).map(func(slot: Dictionary) -> Dictionary: return slot["card"])
	if _my_seat >= 0:
		cards += view["seats"][_my_seat].get("hand", [])
	for card in cards:
		if int(card["id"]) == card_id:
			return int(card["company"])
	return -1


## A hand card may be selected if the move the tutorial wants is possible with it.
func _card_playable(card_id: int) -> bool:
	match String(_restriction.get("play", "")):
		"market":
			return _allowed("play_market", card_id)
		"portfolio":
			return _allowed("play_portfolio", card_id)
	return _legal("play_portfolio", card_id)


# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------

func _render() -> void:
	# WHY: a render mid-animation (a resize, the coach closing, a view with
	# no events) would draw the new table under the cards still in flight,
	# so a played share shows twice. The animation renders when it ends.
	if view.is_empty() or _animating:
		return
	var phase := String(view.get("phase", ""))
	var seats: Array = view.get("seats", [])
	var active := int(view.get("active", 0))
	_selected_card = -1
	_restriction = coach.restriction(view) if coach != null else {}
	_hide_peek()
	_leave_button.text = "Forfeit" if _can_forfeit() else "Leave"
	# Red only while the button costs you the game; a plain Leave is quiet.
	_leave_button.theme_type_variation = "DangerButton" if _can_forfeit() else "GhostButton"
	if not _can_forfeit():
		_forfeit_overlay.visible = false

	_layout()
	_render_seats(seats, active, phase)
	_render_market(phase)
	_render_portfolio(seats)
	_render_hand(seats, phase)
	_update_prompt()
	_render_result(seats)
	_announce_turn(phase)
	if coach != null:
		coach.on_view(view)


## A chime and a buzz once when your turn starts.
func _announce_turn(phase: String) -> void:
	# Wait for the get-ready countdown, GO! included, to clear the screen.
	if _ready_ends_msec > 0 or _ready_overlay.visible:
		return
	var turn := int(view.get("turn", 0))
	if phase == "take" and _is_my_turn() and turn != _announced_turn:
		_announced_turn = turn
		sfx.play("turn")
		Sfx.buzz(40)
		# WHY only the first turns: after that the hint repeats the prompt
		# and only covers the Market for longer.
		_turns_announced += 1
		# The coach says what to do, where the banner would land.
		if coach != null:
			return
		_slam_banner("YOUR TURN", _turn_hint() if _turns_announced <= HINTED_TURNS else "")


## The few words under "YOUR TURN": what the take step offers right now.
func _turn_hint() -> String:
	if view.get("market", []).is_empty():
		return "Draw from the supply"
	if view.get("drawCost") == null:
		return "Take a share from the Market"
	return "Draw or take from the Market"


## A gold "YOUR TURN" that slams onto the felt, wobbles, holds and fades,
## as mobile games mark the moment it is your move, with `hint` in an ink
## pill under it (what you can do, in a few words).
func _slam_banner(text: String, hint := "") -> void:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo := LogoTitle.new()
	logo.lines = [text]
	logo.sizes = [1.0]
	logo.px = _px(44)
	logo.tilt = 0.0
	holder.add_child(logo)
	_fx_layer.add_child(holder)
	var sz := logo.get_combined_minimum_size()
	logo.size = sz
	if not hint.is_empty():
		var tag := UiTheme.label(hint, _px(UiTheme.TYPE_LABEL), UiTheme.TEXT)
		var pill := UiTheme.ink_box(UiTheme.OUTLINE, _px(13), 0)
		pill.content_margin_left = _px(12)
		pill.content_margin_right = _px(12)
		pill.content_margin_top = _px(3)
		pill.content_margin_bottom = _px(4)
		tag.add_theme_stylebox_override("normal", pill)
		holder.add_child(tag)
		var tag_size := tag.get_combined_minimum_size()
		tag.size = tag_size
		tag.position = Vector2((sz.x - tag_size.x) / 2.0, sz.y + _px(2))
		sz.y += _px(2) + tag_size.y
	holder.size = sz
	holder.pivot_offset = sz / 2.0
	var vp := get_viewport_rect().size
	holder.position = Vector2((vp.x - sz.x) / 2.0, vp.y * 0.4 - sz.y / 2.0)
	holder.rotation = deg_to_rad(LogoTitle.TILT_DEG)
	holder.scale = Vector2.ONE * 2.6
	holder.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel()
	tw.tween_property(holder, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 1.0, 0.12)
	tw.chain().tween_property(holder, "rotation", deg_to_rad(LogoTitle.TILT_DEG + 2.0), 0.08)
	tw.chain().tween_property(holder, "rotation", deg_to_rad(LogoTitle.TILT_DEG), 0.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(0.8)
	tw.chain().tween_property(holder, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(holder, "scale", Vector2.ONE * 0.85, 0.3).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(holder.queue_free)


## Opponents in turn order from your left, on plates around the far side of
## the felt, with their face-down hands and kept shares on the felt in front
## of them; you in the bottom bar.
func _render_seats(seats: Array, active: int, phase: String) -> void:
	var order: Array[int] = []
	var n := seats.size()
	var start := _my_seat if _my_seat >= 0 else 0
	for k in range(1, n):
		order.append((start + k) % n)
	var plates: Array[SeatView] = []
	for sv in _seat_views:
		if sv != _me_view:
			plates.append(sv)
	while plates.size() < order.size():
		var sv := SeatView.new()
		sv.s = _s
		sv.seat_pressed.connect(_on_seat_pressed)
		_seats_layer.add_child(sv)
		_seat_views.append(sv)
		plates.append(sv)
	for sv in plates:
		sv.visible = false
	var screen := get_viewport_rect().size
	if screen.x < 200:
		screen = Vector2(720, 1280)
	var slots: Array = _slots if _slots.size() == order.size() else PLATE_SLOTS[clampi(order.size(), 1, PLATE_SLOTS.size()) - 1]
	var spots := TableBoard.hand_spots(order.size())
	var hands := []
	var portfolios := []
	_portfolio_spots.clear()
	for i in mini(order.size(), slots.size()):
		var seat_idx := order[i]
		var slot: Array = slots[i]
		var sv := plates[i]
		var w: float = float(slot[3]) * _s
		var x := _slot_x(slot, screen.x)
		sv.custom_minimum_size = Vector2(w, PLATE_H * _s)
		sv.size = sv.custom_minimum_size
		sv.position = Vector2(x, _board.origin.y + _plate_dy(slot))
		sv.wide = int(slot[3]) >= 170
		sv.avatar_color = AvatarView.BACKS[(i + 1) % AvatarView.BACKS.size()]
		sv.visible = true
		sv.update(seat_idx, seats[seat_idx], seat_idx == active and phase != "ended", false, float(view.get("deadline", 0)), _step_seconds)
		if phase != "ended":
			hands.append({"at": spots[i]["at"], "angle": spots[i]["angle"], "count": int(seats[seat_idx].get("handCount", 0))})
		var spot := TableBoard.portfolio_spot(spots[i]["at"])
		_portfolio_spots[seat_idx] = spot
		portfolios.append({"at": spot, "cell": TableBoard.portfolio_cell(order.size()), "cols": TableBoard.portfolio_cols(i, order.size()), "stacks": _stacks_of(seats[seat_idx])})
	_board.hands = hands
	_board.portfolios = portfolios
	_me_view.visible = _my_seat >= 0 and _my_seat < n
	if _me_view.visible:
		_me_view.update(_my_seat, seats[_my_seat], _my_seat == active and phase != "ended", true, float(view.get("deadline", 0)), _step_seconds)


## A seat's kept shares as [company, count, holds token] per company held.
static func _stacks_of(seat: Dictionary) -> Array:
	var counts := [0, 0, 0, 0, 0, 0]
	for card in seat.get("portfolio", []):
		counts[int(card.get("company", 0))] += 1
	var tokens := Companies.tokens_of(seat)
	var out := []
	for company in 6:
		if counts[company] > 0:
			out.append([company, counts[company], tokens.has(company)])
	return out


## Your Portfolio as stacks, one per company you hold, in company order:
## [[company, [card ids]], ...].
static func _portfolio_groups(seat: Dictionary) -> Array:
	var groups := []
	for company in 6:
		var ids := []
		for card in seat.get("portfolio", []):
			if int(card.get("company", -1)) == company:
				ids.append(int(card.get("id", -1)))
		if not ids.is_empty():
			groups.append([company, ids])
	return groups


## Share j of stack gi of `count` stacks in your Portfolio (dp from the
## felt's centre).
static func _portfolio_pos(gi: int, count: int, j: int) -> Vector2:
	return Vector2((gi - (count - 1) / 2.0) * 46.0, 92.0 + j * 10.0)


## Glides the shares on the Market to their slots for the row as it now
## stands (`_market_ids`, in order), as when a share joins or leaves it, so
## the render after the flight draws them where they already are.
func _slide_market(ids: Array = _market_ids, seconds := FLY_TIME) -> void:
	for cv in _market_row.get_children():
		if not cv is CardView:
			continue
		var k := ids.find(cv.card_id)
		if k < 0:
			continue
		var p := _market_pos(k, ids.size())
		_glide(cv, _board.project(p) - cv.pivot_offset, _felt_scale(p, MARKET_CARD), seconds)


## Moves a thing lying on the felt to `pos` at scale `k`, in place of any
## move it is still making.
func _glide(node: Control, pos: Vector2, k: float, seconds: float) -> void:
	var before = node.get_meta("glide") if node.has_meta("glide") else null
	if before is Tween:
		before.kill()
	if seconds <= 0.0:
		node.position = pos
		node.scale = Vector2(k, k)
		return
	var tw := node.create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(node, "position", pos, seconds)
	tw.tween_property(node, "scale", Vector2(k, k), seconds)
	node.set_meta("glide", tw)


## Glides the shares (and token chips) already in your Portfolio to where
## the current view puts them, as when a new stack makes room in the row,
## so the render after the flight draws them where they already are.
func _slide_portfolio(seconds := FLY_TIME) -> void:
	var seats: Array = view.get("seats", [])
	if _my_seat < 0 or _my_seat >= seats.size():
		return
	_slide_stacks(_portfolio_groups(seats[_my_seat]), seconds)


## Glides your Portfolio to where `groups` (see _portfolio_groups) puts it.
func _slide_stacks(groups: Array, seconds: float) -> void:
	for child in _portfolio_layer.get_children():
		var p := Vector2.INF
		if child is CardView:
			for gi in groups.size():
				var j: int = groups[gi][1].find(child.card_id)
				if j >= 0:
					p = _portfolio_pos(gi, groups.size(), j)
		elif child.has_meta("company"):
			for gi in groups.size():
				if groups[gi][0] == child.get_meta("company"):
					p = _portfolio_pos(gi, groups.size(), groups[gi][1].size() - 1) + Vector2(16.0, -22.0)
		if p == Vector2.INF:
			continue
		var to_pos: Vector2 = _board.project(p)
		if child is CardView:
			_glide(child, to_pos - child.pivot_offset, _felt_scale(p, PORTFOLIO_CARD), seconds)
		else:
			_glide(child, to_pos, 1.0, seconds)


## Where share `card_id` sits in your Portfolio in the current view
## (dp from the felt's centre), or the Portfolio's centre if it is not there.
func _portfolio_spot(card_id: int) -> Vector2:
	var seats: Array = view.get("seats", [])
	if _my_seat >= 0 and _my_seat < seats.size():
		var groups := _portfolio_groups(seats[_my_seat])
		for gi in groups.size():
			var j: int = groups[gi][1].find(card_id)
			if j >= 0:
				return _portfolio_pos(gi, groups.size(), j)
	return TableBoard.zone_center(TableBoard.ZONE_PORTFOLIO)


## Where Market share `k` of `m` lies: rows of five, or two even rows
## squeezed together as the Market grows (dp from the felt's centre).
## WHY one pitch for both cases: a tighter second row hid half of each
## coin on the first, and coins are what you read before taking a share.
static func _market_pos(k: int, m: int) -> Vector2:
	var per := maxi(MARKET_PER_ROW, ceili(m / 2.0))
	var row := k / per
	var in_row := mini(per, m) if row == 0 else m - per
	var col := k % per
	var spacing := minf(54.0, 264.0 / per)
	return Vector2((col - (in_row - 1) / 2.0) * spacing, -52.0 + row * 72.0)


## Lays a card on the felt at `p` (dp from the centre), `card` = its design
## scale before perspective.
func _place_on_felt(cv: CardView, p: Vector2, card: float, tilt_deg: float = 0.0) -> void:
	var k := card * _board.depth(p) * _s * 100.0 / CardView.W
	cv.pivot_offset = Vector2(CardView.W, CardView.H) / 2.0
	cv.scale = Vector2(k, k)
	cv.rotation = deg_to_rad(tilt_deg)
	cv.position = _board.project(p) - cv.pivot_offset


func _place_supply() -> void:
	if _supply_pile != null and _board != null:
		_place_on_felt(_supply_pile, TableBoard.SUPPLY_AT, SUPPLY_CARD, -1.0)
		_supply_tag.queue_redraw()


func _render_market(phase: String) -> void:
	for child in _market_row.get_children():
		_market_row.remove_child(child)
		child.queue_free()
	var market: Array = view.get("market", [])
	var tokens: Array = view.get("tokens", [])
	_shown_tokens = tokens.duplicate()
	_board.market_wraps = market.size() > MARKET_PER_ROW
	for k in market.size():
		var slot: Dictionary = market[k]
		var card: Dictionary = slot.get("card", {})
		var company := int(card.get("company", 0))
		var cv := CardView.new()
		cv.setup(int(card.get("id", -1)), company, int(slot.get("coins", 0)))
		cv.selectable = _is_my_turn() and phase == "take" and _allowed("take_market", cv.card_id)
		cv.highlight = cv.selectable
		cv.blocked = _my_seat >= 0 and company < tokens.size() and tokens[company] != null and int(tokens[company]) == _my_seat
		cv.card_pressed.connect(_on_market_card_pressed)
		cv.card_held.connect(_on_card_held)
		cv.card_released.connect(_on_card_released)
		_market_row.add_child(cv)
		_place_on_felt(cv, _market_pos(k, market.size()), MARKET_CARD, ((cv.card_id * 5) % 3 - 1) * 1.5)
	var supply := int(view.get("supplyCount", 0))
	_board.supply_count = supply
	_supply_pile.visible = supply > 0
	_supply_pile.selectable = _is_my_turn() and phase == "take" and _allowed("take_supply")
	_supply_pile.highlight = _supply_pile.selectable
	_place_supply()


## Your kept shares, face up on the felt in one small stack per company,
## with a regulator chip on each company whose token you hold.
func _render_portfolio(seats: Array) -> void:
	for child in _portfolio_layer.get_children():
		_portfolio_layer.remove_child(child)
		child.queue_free()
	if _my_seat < 0 or _my_seat >= seats.size():
		return
	var groups := _portfolio_groups(seats[_my_seat])
	for gi in groups.size():
		var company: int = groups[gi][0]
		var ids: Array = groups[gi][1]
		for j in ids.size():
			var cv := CardView.new()
			cv.setup(ids[j], company)
			cv.selectable = false
			cv.card_held.connect(_on_card_held)
			cv.card_released.connect(_on_card_released)
			_portfolio_layer.add_child(cv)
			_place_on_felt(cv, _portfolio_pos(gi, groups.size(), j), PORTFOLIO_CARD)
		if Companies.tokens_of(seats[_my_seat]).has(company):
			# On the top-right corner of the nearest share in the stack.
			var p := _portfolio_pos(gi, groups.size(), ids.size() - 1) + Vector2(16.0, -22.0)
			var chip := Control.new()
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.position = _board.project(p)
			var r := 11.0 * _board.depth(p) * _s
			chip.draw.connect(func() -> void: TableBoard.draw_chip(chip, Vector2.ZERO, r, company))
			chip.set_meta("company", company)
			_portfolio_layer.add_child(chip)


func _render_hand(seats: Array, phase: String) -> void:
	# WHY: a view can arrive while you carry a card (a player drops out, the
	# screen turns); the card stays under your finger as long as you may
	# still play it.
	var carried := _drag.card
	if carried != null and not (_is_my_turn() and phase == "play" and _card_playable(carried.card_id)):
		carried = null
	# A dropped card waits on the table for the server's answer, whatever
	# else is drawn meanwhile; if it was not played it goes back to the hand.
	var waiting := _drag.dropped if _drag.is_waiting() else null
	var refused := -1
	var refused_at := Transform2D()
	if _drag.dropped != null and waiting == null:
		refused = _drag.dropped.card_id
		refused_at = Transform2D(_drag.dropped.rotation, _drag.dropped.scale, 0.0, _drag.dropped.position)
	for cv in _hand_cards:
		if cv == carried or cv == waiting:
			continue
		_hand_layer.remove_child(cv)
		cv.queue_free()
	_hand_cards.clear()
	_drag.reset(carried, waiting)
	if _my_seat < 0 or _my_seat >= seats.size():
		return
	var me: Dictionary = seats[_my_seat]
	var hand: Array = me.get("hand", [])
	var count := hand.size()
	if count == 0:
		return
	for i in count:
		var card: Dictionary = hand[i]
		var kept := carried if carried != null else waiting
		if kept != null and int(card.get("id", -1)) == kept.card_id:
			_hand_layer.move_child(kept, i)
			_hand_cards.append(kept)
			continue
		var cv := CardView.new()
		cv.setup(int(card.get("id", -1)), int(card.get("company", 0)))
		cv.scale = Vector2(_hand_scale, _hand_scale)
		cv.pivot_offset = Vector2(CardView.W / 2.0, CardView.H)
		var slot := _hand_slot(i, count)
		cv.rotation = slot["rot"]
		cv.set_rest_position(slot["pos"])
		cv.selectable = _is_my_turn() and phase == "play" and _card_playable(cv.card_id)
		cv.highlight = cv.selectable
		cv.card_pressed.connect(_on_hand_card_pressed)
		cv.card_held.connect(_on_card_held)
		cv.card_released.connect(_on_card_released)
		_drag.watch(cv)
		_hand_layer.add_child(cv)
		_hand_cards.append(cv)
		if cv.card_id == refused:
			cv.rotation = refused_at.get_rotation()
			cv.scale = refused_at.get_scale()
			cv.position = refused_at.origin
			_drag.send_back(cv, i, count)


## Resting place of hand card i of count: "pos" is its top-left in the hand
## layer (it scales and tilts about its bottom centre), "rot" its tilt.
func _hand_slot(i: int, count: int) -> Dictionary:
	var layer_w := _hand_layer.size.x if _hand_layer.size.x > 0 else 720.0
	var layer_h := _hand_layer.size.y if _hand_layer.size.y > 0 else CardView.H * _hand_scale + 40.0 * _s
	var card_w := CardView.W * _hand_scale
	var card_h := CardView.H * _hand_scale
	# WHY: cards scale and tilt about their bottom centre, so the outermost
	# top corner reaches card_w / 2 * cos + card_h * sin past the centre;
	# keep that on screen for a 4-card hand on every phone.
	var tilt_max := deg_to_rad(HAND_TILT_DEG * (count - 1) / 2.0)
	var reach := card_w / 2.0 * cos(tilt_max) + card_h * sin(tilt_max)
	var spacing := 62.0 * _s
	if count > 1:
		spacing = minf(spacing, (layer_w - 2.0 * (8.0 * _s + reach)) / (count - 1))
	var off := i - (count - 1) / 2.0
	var bottom := layer_h - 10.0 * _s + off * off * 4.0 * _s
	return {
		"pos": Vector2(layer_w / 2.0 + off * spacing - CardView.W / 2.0, bottom - CardView.H),
		"rot": deg_to_rad(off * HAND_TILT_DEG),
	}


## Press and hold any card to see it up close, above everything else.
func _on_card_held(cv: CardView) -> void:
	_hide_peek()
	var big := CardView.new()
	big.setup(cv.card_id, cv.company, cv.coins, cv.face_up)
	big.selectable = false
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.size = Vector2(CardView.W, CardView.H)
	big.pivot_offset = big.size / 2.0
	_peek_layer.add_child(big)
	var half := big.size * PEEK_SCALE / 2.0
	var held_center: Vector2 = cv.get_global_transform() * (big.size / 2.0)
	var held_half_h := CardView.H * cv.scale.y / 2.0
	var screen := get_viewport_rect().size
	# Above the held card when it fits, so the finger does not cover it.
	var center := Vector2(held_center.x, held_center.y - held_half_h - half.y - 16.0)
	center.x = clampf(center.x, half.x + 16.0, screen.x - half.x - 16.0)
	center.y = clampf(center.y, half.y + 80.0, screen.y - half.y - 16.0)
	big.position = center - big.size / 2.0
	big.scale = Vector2.ONE * PEEK_SCALE * 0.85
	var tw := big.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(big, "scale", Vector2.ONE * PEEK_SCALE, 0.14)
	_peek = big
	Sfx.buzz(15)


func _on_card_released(_cv: CardView) -> void:
	_hide_peek()


func _hide_peek() -> void:
	if _peek != null and is_instance_valid(_peek):
		_peek.queue_free()
	_peek = null


func _update_prompt() -> void:
	var phase := String(view.get("phase", ""))
	var mine := _is_my_turn()
	# WHY set once, not hidden and shown again: hiding a button drops the
	# finger on it, so a view arriving during a press would lose the tap.
	var choosing := mine and phase != "take" and phase != "ended" and _selected_card >= 0
	_draw_button.visible = mine and phase == "take"
	_keep_button.visible = choosing
	_sell_button.visible = choosing
	_cancel_button.visible = choosing
	_set_buttons_enabled(true)
	_board.glow = {}
	if _drag.card != null or _drag.dropped != null:
		_drag.refresh()
		return
	if phase == "ended":
		_prompt.text = "The supply is empty. Dividends are paid."
		return
	if not mine:
		if not _action_note.is_empty():
			_prompt.text = _action_note
		else:
			var seats: Array = view.get("seats", [])
			var active := int(view.get("active", 0))
			var who := String(seats[active].get("name", "?")) if active < seats.size() else "?"
			_prompt.text = "%s is %s…" % [who, "choosing a share" if phase == "take" else "choosing which share to play"]
		# A friend watching has no seat (Net.watch_friend).
		if _my_seat < 0:
			_prompt.text = "Watching. " + _prompt.text
		return
	if phase == "take":
		var cost = view.get("drawCost")
		var market_empty: bool = view.get("market", []).is_empty()
		var free := cost != null and int(cost) == 0
		_draw_button.text = "Draw for free" if free else ("Draw for %d capital" % int(cost) if cost != null else "Draw from supply")
		if _restriction.get("take", "") == "market_coins":
			_prompt.text = _restriction["hint"]
		elif not _legal("take_supply"):
			_prompt.text = "Not enough capital to draw. Tap a Market share to take it and its coins."
		elif _restriction.has("hint"):
			_prompt.text = _restriction["hint"]
		elif market_empty:
			_prompt.text = "The Market is empty. Tap the supply to draw for free."
		elif free:
			_prompt.text = "Draw for free or tap a Market share to take it and its coins."
		else:
			_prompt.text = "Pay the Market to draw, or tap a Market share to take it and its coins."
		_draw_button.disabled = not _allowed("take_supply")
		if not _draw_button.disabled:
			_board.glow = {"supply": true}
		return
	# Play step.
	if _selected_card < 0:
		var coached := String(_restriction.get("hint", ""))
		_prompt.text = coached if coached != "" else "Drag a share to your Portfolio or the Market, or tap it."
		return
	var company := -1
	for cv in _hand_cards:
		if cv.card_id == _selected_card:
			company = cv.company
	if _restriction.get("play", "") != "":
		_prompt.text = _restriction["hint"]
	elif not _legal("play_market", _selected_card):
		_prompt.text = "You took %s from the Market. Keep it or pick another share." % Companies.name_of(company)
	else:
		_prompt.text = "Keep %s in your Portfolio or sell it to the Market?" % Companies.name_of(company)
	_keep_button.disabled = not _allowed("play_portfolio", _selected_card)
	_sell_button.disabled = not _allowed("play_market", _selected_card)
	var glow := {}
	if not _keep_button.disabled:
		glow["portfolio"] = true
	if not _sell_button.disabled:
		glow["market"] = true
	_board.glow = glow


func _render_result(seats: Array) -> void:
	var result = view.get("result")
	# Not over the wait for the next game (a resize renders the old view).
	_result_backdrop.visible = result != null and _next_game == NextGame.NONE
	if result == null:
		if _report_open:
			_close_report()
		return
	_sync_result_buttons()
	# A seat left to time out is finished by a bot and paid nothing (the
	# server's awards.ts); the standings say so in place of the report.
	var mine: Dictionary = seats[_my_seat] if _my_seat >= 0 and _my_seat < seats.size() else {}
	# Offline the note says why there is no report at all (D31).
	if Net.tutorial_mode:
		_result_away.text = TUTORIAL_TEXT
		_result_away.visible = true
	elif Net.is_local_game():
		_result_away.text = PRACTICE_TEXT
		_result_away.visible = true
	else:
		_result_away.text = AWAY_TEXT
		_result_away.visible = bool(mine.get("isBot", false))
	for child in _result_rows.get_children():
		_result_rows.remove_child(child)
		child.queue_free()
	var scores: Array = result.get("scores", []).duplicate()
	scores.sort_custom(func(a, b) -> bool: return int(a.get("rank", 1)) < int(b.get("rank", 1)))
	for sc in scores:
		var seat_idx := int(sc.get("seat", 0))
		var seat: Dictionary = seats[seat_idx] if seat_idx < seats.size() else {}
		var who := "You" if seat_idx == _my_seat else String(seat.get("name", "?"))
		var rank := int(sc.get("rank", 1))
		_result_rows.add_child(UiTheme.standing_row(rank, who, "%d bronze + %d gold" % [int(sc.get("bronze", 0)), int(sc.get("gold", 0))], str(int(sc.get("score", 0))), seat_idx == _my_seat))
	var lines := PackedStringArray()
	for div in (_paid_companies if not _paid_companies.is_empty() else result.get("companies", [])):
		var company := int(div.get("company", 0))
		var majority = div.get("majority")
		if majority == null:
			lines.append("%s: no majority, no dividend" % Companies.name_of(company))
		else:
			var paid := 0
			for p in div.get("payments", []):
				paid += int(p.get("coins", 0))
			var you := int(majority) == _my_seat
			lines.append("%s: %s %d" % [Companies.name_of(company), "you collect" if you else "%s collects" % seats[int(majority)].get("name", "?"), paid])
	_result_label.text = "\n".join(lines)


# ---------------------------------------------------------------------------
# Animations: play the events between the previous and the current view,
# then render the new view. Positions come from the previous layout.
# ---------------------------------------------------------------------------

func _seat_anchor(seat_idx: int) -> Vector2:
	for sv in _seat_views:
		if sv.visible and sv.seat_index == seat_idx:
			return sv.avatar_center()
	return get_viewport_rect().size / 2.0


## The coin on a seat's capital chip, where coins leave and land.
func _capital_anchor(seat_idx: int) -> Vector2:
	for sv in _seat_views:
		if sv.visible and sv.seat_index == seat_idx:
			return sv.capital_center()
	return get_viewport_rect().size / 2.0


func _center_of(cv: CardView) -> Vector2:
	return cv.get_global_transform() * (Vector2(CardView.W, CardView.H) / 2.0)


## The Market shares a supply draw put a coin on, by card id. The server
## lists them (`paid`); an older server does not, so fall back to every
## share in the row except those of companies whose regulator token the
## drawing seat held, which take no coin.
func _paid_market_ids(e: Dictionary, seat: int) -> Array:
	var paid = e.get("paid")
	if paid is Array:
		return paid
	var ids: Array = []
	for id in _market_ids:
		var company := _market_company(int(id))
		var holder = _shown_tokens[company] if company >= 0 and company < _shown_tokens.size() else null
		if holder == null or int(holder) != seat:
			ids.append(id)
	return ids


func _market_company(card_id: int) -> int:
	for cv in _market_row.get_children():
		if cv is CardView and cv.card_id == card_id:
			return cv.company
	if _sold_companies.has(card_id):
		return int(_sold_companies[card_id])
	for slot in view.get("market", []):
		var card: Dictionary = slot.get("card", {})
		if int(card.get("id", -1)) == card_id:
			return int(card.get("company", -1))
	return -1


## The Market share's card view on the felt, or null when it has none yet.
func _market_view(card_id: int) -> CardView:
	for cv in _market_row.get_children():
		if cv is CardView and cv.visible and cv.card_id == card_id:
			return cv
	return null


## The coin badge of a Market share that may have no card view yet (sold
## earlier in this batch): its slot on the felt plus the badge's offset.
func _market_slot_coin_spot(card_id: int) -> Vector2:
	var k := _market_ids.find(card_id)
	if k < 0:
		return Vector2.INF
	var p := _market_pos(k, _market_ids.size())
	var k_px := _felt_scale(p, MARKET_CARD)
	return _board.get_global_transform() * _board.project(p) + CardView.coin_offset() * k_px


func _market_card_anchor(card_id: int) -> Vector2:
	for cv in _market_row.get_children():
		if cv is CardView and cv.card_id == card_id:
			return _center_of(cv)
	return _center_of(_supply_pile)


func _hand_anchor(card_id: int) -> Vector2:
	for cv in _hand_cards:
		if cv.card_id == card_id:
			return _center_of(cv)
	return _hand_layer.global_position + _hand_layer.size / 2.0


## Scale of a card on the felt at `p`, as `_place_on_felt` would set it.
func _felt_scale(p: Vector2, card: float) -> float:
	return card * _board.depth(p) * _s * 100.0 / CardView.W


func _seat_name(seat: int) -> String:
	var seats: Array = view.get("seats", [])
	return String(seats[seat].get("name", "Someone")) if seat >= 0 and seat < seats.size() else "Someone"


func _play_events_then_render() -> void:
	if _animating:
		return
	_animating = true
	var events := _pending_events.duplicate()
	# WHY not the view's Market: `view` is already the newest one, which may
	# be several actions ahead; follow the row event by event instead (the
	# server appends sold shares and takes shares out where they are).
	_market_ids.clear()
	_sold_companies.clear()
	for cv in _market_row.get_children():
		if cv is CardView and cv.visible:
			_market_ids.append(cv.card_id)
	_pending_events.clear()
	var supply_c := _center_of(_supply_pile)
	var supply_k := _felt_scale(TableBoard.SUPPLY_AT, SUPPLY_CARD)
	var small_k := 0.2 * _s * 100.0 / CardView.W
	var last_hands: Array = []
	for e in events:
		var seat := int(e.get("seat", 0))
		var mine := seat == _my_seat
		match String(e.get("type", "")):
			"took_supply":
				var cost := int(e.get("cost", 0))
				if cost > 0:
					sfx.play("coin")
					var d := 0.0
					for id in _paid_market_ids(e, seat):
						var share := _market_view(int(id))
						if share != null:
							_throw_coin_onto(_capital_anchor(seat), share, d)
						else:
							var at := _market_slot_coin_spot(int(id))
							if at == Vector2.INF:
								continue
							_coin_flight(_capital_anchor(seat), at, d)
						d = minf(d + 0.04, 0.12)
					await get_tree().create_timer(COIN_TIME + d).timeout
				_action_note = "" if mine else "%s draws from the supply%s." % [_seat_name(seat), " and pays %d capital onto the Market" % cost if cost > 0 else ""]
				sfx.play("deal")
				if mine:
					await _fly_to_hand(supply_c, supply_k)
				else:
					await _fly_card(supply_c, _seat_anchor(seat), 0, false, supply_k, small_k)
			"took_market":
				var card: Dictionary = e.get("card", {})
				var coins := int(e.get("coins", 0))
				var company := int(card.get("company", 0))
				sfx.play("coin" if coins > 0 else "deal")
				var from := _market_card_anchor(int(card.get("id", -1)))
				# The coins peel off the share's coin badge, the mirror of how
				# they landed there.
				var coins_from := from
				# The share leaves the Market as it flies, and the rest close up.
				for cv in _market_row.get_children():
					if cv is CardView and cv.card_id == int(card.get("id", -1)):
						if cv.coins > 0:
							coins_from = cv.coin_spot()
						cv.visible = false
				_market_ids.erase(int(card.get("id", -1)))
				_slide_market()
				_action_note = "" if mine else "%s takes a %s share from the Market%s." % [_seat_name(seat), Companies.name_of(company), " with %d capital on it" % coins if coins > 0 else ""]
				for i in mini(coins, 8):
					# WHY deferred: the share's flying ghost is added this frame;
					# coins added after it peel off above it, not from beneath.
					_coin_flight.call_deferred(coins_from, _capital_anchor(seat), i * 0.07)
				var market_k := _felt_scale(_market_pos(0, 1), MARKET_CARD)
				if mine:
					await _fly_to_hand(from, market_k)
				else:
					await _fly_card(from, _seat_anchor(seat), company, true, market_k, small_k)
				# WHY: the count ticks on the next render; let the last coin
				# land on the coin first.
				if coins > 1:
					var last := COIN_TIME + (mini(coins, 8) - 1) * 0.07
					if last > FLY_TIME:
						await get_tree().create_timer(last - FLY_TIME).timeout
			"played":
				var card: Dictionary = e.get("card", {})
				var company := int(card.get("company", 0))
				var to_market: bool = e.get("to") != "portfolio"
				var from := _hand_anchor(int(card.get("id", -1))) if mine else _seat_anchor(seat)
				var from_k := _hand_scale if mine else small_k
				var to := _seat_anchor(seat)
				var to_k := small_k
				# A card you dropped already lies where it goes: it only settles.
				var settled: bool = mine and _drag.settled(int(card.get("id", -1)), to_market)
				var slide_time := HandDrag.SETTLE_TIME if settled else FLY_TIME
				if to_market:
					# WHY its own slot in the view: the card lands where the
					# render draws it, and the shares already there make room.
					_market_ids.append(int(card.get("id", -1)))
					_sold_companies[int(card.get("id", -1))] = company
					var p := _market_pos(_market_ids.size() - 1, _market_ids.size())
					to = _board.get_global_transform() * _board.project(p)
					to_k = _felt_scale(p, MARKET_CARD)
					_slide_market(_market_ids, slide_time)
				elif mine:
					# WHY its own spot, not the zone's centre: the card then
					# lands where the next render draws it, with no jump.
					var p := _portfolio_spot(int(card.get("id", -1)))
					to = _board.get_global_transform() * _board.project(p)
					to_k = _felt_scale(p, PORTFOLIO_CARD)
					_slide_portfolio(slide_time)
				elif _portfolio_spots.has(seat):
					var p: Vector2 = _portfolio_spots[seat]
					to = _board.get_global_transform() * _board.project(p)
					to_k = _felt_scale(p, 0.2)
				if not mine:
					_action_note = "%s %s %s%s." % [_seat_name(seat), "sells" if to_market else "keeps", Companies.name_of(company), " to the Market" if to_market else ""]
					await _fly_card(from, to, company, true, from_k, to_k)
				else:
					_end_play_choice("You %s %s%s." % ["sell" if to_market else "keep", Companies.name_of(company), " to the Market" if to_market else ""])
					var played := _take_from_hand(int(card.get("id", -1)), settled)
					if played != null:
						await _fly_view(played, to, to_k, slide_time, 0.0 if settled else 40.0 * _s)
					else:
						await _fly_card(from, to, company, true, from_k, to_k)
				# A dropped card was heard and felt as it left the finger.
				if not settled:
					sfx.play("place")
					if mine:
						Sfx.buzz(25)
			"token_moved":
				var moved := int(e.get("company", 0))
				if moved >= 0 and moved < _shown_tokens.size():
					_shown_tokens[moved] = int(e.get("to", 0))
				# WHY: not awaited, so the stamp lands while play carries on
				# instead of holding up the next view.
				_stamp_token(int(e.get("to", 0)), int(e.get("company", 0)))
			"hands_revealed":
				last_hands = e.get("hands", [])
			"game_ended":
				await _play_dividends(e.get("result", {}), last_hands)
	_animating = false
	var ending := _pending_events.any(func(e: Dictionary) -> bool: return e.get("type") == "game_ended")
	if ending and view.get("phase") == "ended":
		# WHY not the newest view: the game ended while this played, and the
		# standings would come up over the last hands and the cut scene.
		var last := view
		view = _last_view
		_render()
		view = last
	else:
		_render()
	_raise_result()
	# WHY not the end without its view: the events come first, and dividend
	# day is laid out from the last view. `_on_view` starts it.
	if not _pending_events.is_empty() and (not ending or view.get("phase") == "ended"):
		_play_events_then_render()


## A regulator token changing hands: a gold seal stamps down on the new
## holder's seat, with the company named in a bubble.
func _stamp_token(seat: int, company: int) -> void:
	var seal := Label.new()
	seal.text = "R"
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.add_theme_font_override("font", UiTheme.display_font())
	seal.add_theme_font_size_override("font_size", _px(22))
	seal.add_theme_color_override("font_color", Companies.INK)
	var style := StyleBoxFlat.new()
	style.bg_color = Companies.GOLD
	style.border_color = Companies.color_of(company)
	style.set_border_width_all(_px(4))
	style.set_corner_radius_all(_px(40))
	seal.add_theme_stylebox_override("normal", style)
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.size = Vector2(_px(44), _px(44))
	seal.pivot_offset = seal.size / 2.0
	_fx_layer.add_child(seal)
	seal.global_position = _seat_anchor(seat) - seal.size / 2.0
	seal.scale = Vector2.ONE * 2.2
	seal.modulate.a = 0.0
	_show_bubble(seat, "%s token" % Companies.short_name_of(company))
	sfx.play("place")
	var tw := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(seal, "scale", Vector2.ONE, 0.22)
	tw.parallel().tween_property(seal, "modulate:a", 1.0, 0.12)
	tw.tween_interval(0.45)
	tw.tween_property(seal, "modulate:a", 0.0, 0.25)
	await tw.finished
	seal.queue_free()


func _target_for_seat(seat: int) -> Vector2:
	if seat == _my_seat:
		return _hand_layer.global_position + _hand_layer.size / 2.0
	return _seat_anchor(seat)


## Where a share you just took will sit: the slot of the card in the new
## view's hand that the hand on screen does not show yet ({} if none).
func _new_hand_slot() -> Dictionary:
	var seats: Array = view.get("seats", [])
	if _my_seat < 0 or _my_seat >= seats.size():
		return {}
	var hand: Array = seats[_my_seat].get("hand", [])
	var shown := {}
	for cv in _hand_cards:
		shown[cv.card_id] = true
	for i in hand.size():
		if not shown.has(int(hand[i].get("id", -1))):
			var slot := _hand_slot(i, hand.size())
			slot["company"] = int(hand[i].get("company", 0))
			return slot
	return {}


## A share you took hops face up from `from` (its centre, at scale
## `from_k`) into its own slot in your hand, so the hand drawn next shows
## it exactly where it landed.
func _fly_to_hand(from: Vector2, from_k: float) -> void:
	var slot := _new_hand_slot()
	if slot.is_empty():
		await _fly_card(from, _target_for_seat(_my_seat), 0, false, from_k, _hand_scale)
		return
	var ghost := CardView.new()
	ghost.setup(-1, int(slot["company"]), 0, true)
	ghost.selectable = false
	ghost.pivot_offset = Vector2(CardView.W / 2.0, CardView.H)
	_fx_layer.add_child(ghost)
	ghost.scale = Vector2(from_k, from_k)
	# WHY position: see _fly_view. The pivot is the bottom centre, so the
	# card's centre sits half a (scaled) card above position + pivot.
	var start := _fx_point(from) - ghost.pivot_offset + Vector2(0, CardView.H / 2.0 * from_k)
	var end: Vector2 = _fx_point(_hand_layer.global_position) + slot["pos"]
	ghost.position = start
	var tw := create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(t: float) -> void:
		ghost.position = start.lerp(end, t) + Vector2(0, -sin(t * PI) * 60.0 * _s), 0.0, 1.0, FLY_TIME)
	tw.tween_property(ghost, "scale", Vector2(_hand_scale, _hand_scale), FLY_TIME)
	tw.tween_property(ghost, "rotation", float(slot["rot"]), FLY_TIME)
	await tw.finished
	ghost.queue_free()


## A card hops from centre `from` to centre `to`, growing or shrinking
## from scale `from_k` to `to_k` on the way.
func _fly_card(from: Vector2, to: Vector2, company: int, face_up: bool, from_k: float = 1.0, to_k: float = 1.0) -> void:
	var ghost := CardView.new()
	ghost.setup(-1, company, 0, face_up)
	ghost.selectable = false
	ghost.pivot_offset = Vector2(CardView.W, CardView.H) / 2.0
	_fx_layer.add_child(ghost)
	ghost.scale = Vector2(from_k, from_k)
	ghost.position = _fx_point(from) - ghost.pivot_offset
	await _fly_view(ghost, to, to_k)


## Hops `card` (already in the effects layer, pivot at its centre) to
## centre `to` on screen, scaling to `to_k` and levelling out, then frees it.
func _fly_view(card: CardView, to: Vector2, to_k: float, seconds := FLY_TIME, hop := 40.0 * _s) -> void:
	# WHY position, not global_position: on a scaled or tilted Control the
	# global_position getter is the transformed corner, not what the setter
	# takes, so mixing them makes the card jump. With the pivot at the
	# centre, position + pivot is the centre whatever the scale and tilt.
	var a := card.position
	var b := _fx_point(to) - card.pivot_offset
	var tw := create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(t: float) -> void:
		card.position = a.lerp(b, t) + Vector2(0, -sin(t * PI) * hop), 0.0, 1.0, seconds)
	tw.tween_property(card, "scale", Vector2(to_k, to_k), seconds)
	tw.tween_property(card, "rotation", 0.0, seconds)
	await tw.finished
	card.queue_free()


## Lifts the card you just played out of your hand so it can fly to the
## table as itself, and closes the hand up behind it. Returns the card,
## now in the effects layer with its pivot at its centre (null if it is
## not in the hand on screen). `settled`: you dropped it, and it already
## lies where it was played.
func _take_from_hand(card_id: int, settled := false) -> CardView:
	var played: CardView = null
	for cv in _hand_cards:
		if cv.card_id == card_id:
			played = cv
	if played == null:
		return null
	_hand_cards.erase(played)
	# The turn can run out while you carry a card, this one or another.
	_drag.stop(settled)
	played.leave_hand()
	# WHY: re-pivot about the centre without moving it on screen, so the
	# flight can level it out and shrink it into place like a ghost card.
	var center := _center_of(played)
	played.reparent(_fx_layer, false)
	played.pivot_offset = Vector2(CardView.W, CardView.H) / 2.0
	played.position = _fx_point(center) - played.pivot_offset
	var count := _hand_cards.size()
	for i in count:
		var slot := _hand_slot(i, count)
		_hand_cards[i].slide_to(slot["pos"], slot["rot"], _hand_scale, CLOSE_UP_TIME)
	return played


## Height of `lines` lines of prompt text, with the gaps between them and
## a little headroom for names drawn from the taller fallback font
## (Hebrew, Arabic, CJK).
func _prompt_height(lines: int) -> float:
	var line_h := UiTheme.body_font().get_height(_px(14))
	return lines * line_h + (lines - 1) * _prompt.get_theme_constant("line_spacing") + _px(4)


## The prompt only ever grows within a game (Play again resets it): a prompt longer than any so
## far raises the bar once and it stays, so the felt and hand above it do
## not move back and forth as the prompt changes.
func _hold_prompt_height() -> void:
	# WHY: before the first layout the label has next to no width and wraps
	# every word onto its own line; holding that height would fill the
	# screen with the bar (the table opens on the lobby's view that early).
	if _prompt.size.x < maxf(_bar.size.x * 0.5, _px(160)):
		return
	# WHY lines, not size.y: when the label first gets its width it still
	# reports the height it measured while narrow.
	var h := _prompt_height(clampi(_prompt.get_line_count(), 1, 4))
	if h > _prompt.custom_minimum_size.y:
		_prompt.custom_minimum_size.y = h


## Screen point `p` in the effects layer's own coordinates.
func _fx_point(p: Vector2) -> Vector2:
	return _fx_layer.get_global_transform().affine_inverse() * p


## The play is made: the Keep / Sell choice and the zone glow go, and
## `note` says what you did until the next player acts.
func _end_play_choice(note: String) -> void:
	_selected_card = -1
	for b in [_keep_button, _sell_button, _cancel_button]:
		b.visible = false
	_board.glow = {}
	_prompt.text = note
	_action_note = note


## A coin paid onto a Market share lands on its coin badge, and the share
## counts it the moment it lands.
func _throw_coin_onto(from: Vector2, share: CardView, delay: float = 0.0) -> void:
	var cap := -1
	for slot in view.get("market", []):
		var card: Dictionary = slot.get("card", {})
		if int(card.get("id", -1)) == share.card_id:
			cap = int(slot.get("coins", 0))
	_coin_flight(from, share.coin_spot(), delay, share.coin_spot_radius(), func() -> void:
		if is_instance_valid(share):
			share.add_coin(cap))


## A bronze coin thrown at a spot on the felt (or off it, to a seat). WHY a
## curve bent over the target and ease-out: the coin heads for its own spot
## from the start and drops onto it from above, instead of swooping across
## the shares beside it, and it settles rather than vanishing at full speed
## (quad, not cubic: a cubic tail parks the coin on the badge before it counts).
## `land_r`: the on-screen radius of what it lands on, to match its size.
func _coin_flight(from: Vector2, to: Vector2, delay: float = 0.0, land_r: float = 0.0, on_land: Callable = Callable()) -> void:
	var coin := Control.new()
	var r := 9.0 * _s
	coin.draw.connect(func() -> void: CapitalChip.coin(coin, Vector2(r, r), r, false))
	coin.size = Vector2(r, r) * 2.0
	coin.pivot_offset = Vector2(r, r)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin.visible = delay <= 0.0
	_fx_layer.add_child(coin)
	var a := from - Vector2(r, r)
	var b := to - Vector2(r, r)
	coin.global_position = a
	var lift := minf(40.0 * _s, a.distance_to(b) * 0.25)
	var c := Vector2(b.x, minf(a.y, b.y) - lift)
	var grow := land_r / r if land_r > 0.0 else 1.0
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: coin.visible = true)
	tw.tween_method(func(t: float) -> void:
		var u := 1.0 - t
		coin.global_position = a * u * u + c * 2.0 * u * t + b * t * t
		coin.scale = Vector2.ONE * lerpf(1.0, grow, t), 0.0, 1.0, COIN_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void:
		if on_land.is_valid():
			on_land.call()
		coin.queue_free())


## Dividend day: everyone's last shares (`hands`, by seat) go down on the table, then the
## cut scene whose turn it is (CutScenes) pays each company out. The standings come
## up over its last picture (_raise_result).
func _play_dividends(result: Dictionary, hands: Array) -> void:
	var seats: Array = view.get("seats", [])
	# The game is over: no question about forfeiting it, and the button leaves.
	_forfeit_overlay.visible = false
	_leave_button.text = "Leave"
	_leave_button.theme_type_variation = "GhostButton"
	_emote_bar.visible = false
	_notice.visible = false
	var before: Array = _last_view.get("seats", []).map(func(seat: Dictionary) -> int: return int(seat.get("bronze", 0)))
	_paid_companies = DividendShow.settled(result, before)
	result = result.duplicate()
	result["companies"] = _paid_companies
	await _reveal_shares(seats, hands)
	await get_tree().create_timer(REVEAL_TIME).timeout
	# Somebody reading the rules sees the show when they are done.
	while get_children().any(func(c: Node) -> bool: return c is HelpScreen and c.visible):
		await get_tree().process_frame
	_show = CutScenes.take_next()
	_show.s = _s
	_show.inset_top = _insets.x
	_show.inset_bottom = _insets.y
	_show.sfx = sfx
	_show.still = UiTheme.reduce_motion()
	_show.setup(result, seats, _my_seat)
	add_child(_show)
	# Over the table, under the result and everything that may open over it.
	move_child(_show, _result_backdrop.get_index())
	_show.modulate.a = 0.0
	# The show covers the whole table, so the table need not be drawn under it.
	var under: Array[Control] = [_room, _board, _seats_layer, _hand_layer, _bar, _top_bar]
	var fade := create_tween()
	fade.tween_property(_show, "modulate:a", 1.0, 0.18)
	fade.tween_callback(func() -> void:
		for part in under:
			part.visible = false)
	# WHY deferred: with nothing to show it finishes at once, before the await.
	_show.play.call_deferred()
	await _show.finished
	fade.kill()
	for part in under:
		part.visible = true


## The hands go down beside the kept shares, and the Market as it ended. WHY not _render: the capital must
## still read as before the dividends, and the standings wait for the show.
func _reveal_shares(seats: Array, hands: Array) -> void:
	var before: Array = _last_view.get("seats", [])
	var shown := seats.duplicate(true)
	for i in mini(shown.size(), before.size()):
		for kind in ["bronze", "gold"]:
			shown[i][kind] = before[i].get(kind, 0)
	_prompt.text = "The last shares are out. Time to pay the dividends."
	# The last play may have been a sale.
	_render_market("ended")
	if not UiTheme.reduce_motion():
		await _lay_hands_down(shown, hands)
	_render_seats(shown, -1, "ended")
	_render_portfolio(shown)
	_render_hand(shown, "ended")
	sfx.play("place")


## Flies every hand to where the render after it draws its shares: yours to
## your Portfolio, the others' turning face up on the way to theirs.
func _lay_hands_down(seats: Array, hands: Array) -> void:
	# The table without the hands. WHY drawn first: a share kept with the last
	# play belongs to it already.
	var kept := seats.duplicate(true)
	for i in mini(kept.size(), hands.size()):
		var ids: Array = hands[i].map(func(c: Dictionary) -> int: return int(c.get("id", -1)))
		kept[i]["portfolio"] = kept[i].get("portfolio", []).filter(func(c: Dictionary) -> bool: return not int(c.get("id", -1)) in ids)
	var backs: Array = _board.hands
	_render_seats(kept, -1, "ended")
	_render_portfolio(kept)
	# The stacks already there make room for the ones to come, and each counts
	# a share as it lands.
	var order := _portfolio_spots.keys()
	for i in order.size():
		var pf: Dictionary = _board.portfolios[i]
		pf["from"] = pf["stacks"]
		pf["stacks"] = _stacks_of(seats[order[i]])
		for stack in pf["stacks"]:
			stack[1] = 0
			for old in pf["from"]:
				if old[0] == stack[0]:
					stack[1] = old[1]
	_board.settle = 0.0
	var flying: Array[CardView] = []
	var tw := create_tween().set_parallel()
	tw.tween_property(_board, "settle", 1.0, FLY_TIME).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	if _my_seat >= 0 and _my_seat < seats.size():
		for cv: CardView in _hand_cards.duplicate():
			var p := _portfolio_spot(cv.card_id)
			var card := _take_from_hand(cv.card_id)
			_lay_down(tw, card, _fx_point(_board.get_global_transform() * _board.project(p)), _felt_scale(p, PORTFOLIO_CARD), flying.size() * REVEAL_STEP)
			flying.append(card)
		_slide_stacks(_portfolio_groups(seats[_my_seat]), FLY_TIME)
	# The plates, the hands and the Portfolios on the felt go in one order.
	for i in mini(order.size(), backs.size()):
		var seat: int = order[i]
		var hand: Array = hands[seat] if seat < hands.size() else []
		var pf: Dictionary = _board.portfolios[i]
		var stacks: Array = pf["stacks"]
		for j in hand.size():
			var company := int(hand[j].get("company", 0))
			var off := j - (hand.size() - 1) / 2.0
			var card := CardView.new()
			card.setup(-1, company, 0, false)
			card.selectable = false
			card.pivot_offset = Vector2(CardView.W, CardView.H) / 2.0
			# WHY on the board: the hands lie half under the seat plates.
			_board.add_child(card)
			card.scale = Vector2(1.0, TableBoard.HAND_LEAN) * _felt_scale(backs[i]["at"], TableBoard.HAND_CARD)
			card.rotation = deg_to_rad(backs[i]["angle"] + off * TableBoard.HAND_FAN_DEG)
			card.position = _board.hand_card_spot(backs[i]["at"], backs[i]["angle"], off) - card.pivot_offset
			var at := stacks.find_custom(func(x: Array) -> bool: return x[0] == company)
			var p := TableBoard.stack_spot(pf["at"], at, stacks.size(), pf["cell"], pf["cols"])
			# The back the hands have on the table, until the card has turned.
			var back := Control.new()
			back.position = card.pivot_offset
			back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var k: float = card.scale.x
			back.draw.connect(func() -> void: TableBoard.draw_back(back, CardView.W / 100.0, 1.0 / k, _s / k))
			card.add_child(back)
			_lay_down(tw, card, _board.project(p), _felt_scale(p, 0.2 * float(pf["cell"])), j * REVEAL_STEP, back)
			tw.tween_callback(func() -> void:
				card.visible = false
				if at >= 0:
					stacks[at][1] += 1
				_board.queue_redraw()).set_delay(j * REVEAL_STEP + FLY_TIME)
			flying.append(card)
	if not flying.is_empty():
		sfx.play("deal")
	await tw.finished
	for card in flying:
		card.queue_free()


## Adds to `tw` the flight of `card` (pivot at its centre) to centre `to` in
## the layer it is in; it stays there. `back` covers a card that starts face
## down, and is gone once it has turned face up on the way.
func _lay_down(tw: Tween, card: CardView, to: Vector2, to_k: float, delay: float, back: Control = null) -> void:
	var a := card.position
	var b := to - card.pivot_offset
	var k := card.scale
	var tilt := card.rotation
	tw.tween_method(func(t: float) -> void:
		card.position = a.lerp(b, t) + Vector2(0, -sin(t * PI) * 24.0 * _s)
		card.rotation = lerp_angle(tilt, 0.0, t)
		card.scale = k.lerp(Vector2(to_k, to_k), t)
		if back != null:
			card.scale.x *= maxf(absf(cos(t * PI)), 0.02)
			if t >= 0.5 and back.visible:
				back.visible = false
				card.face_up = true
				card.queue_redraw(), 0.0, 1.0, FLY_TIME).set_delay(delay).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)


## The standings slide up from the bottom edge as the cut scene fades.
func _raise_result() -> void:
	var show := _show
	_show = null
	if show == null:
		return
	if not _result_backdrop.visible:
		show.queue_free()
		return
	_result_armed_at = Time.get_ticks_msec() + RESULT_ARM_MS
	var center: Control = _result_panel.get_parent()
	var shade := _result_backdrop.color
	_result_backdrop.color = Color(shade, 0.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(_result_backdrop, "color", shade, RISE_TIME)
	tw.tween_property(show, "modulate:a", 0.0, RISE_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if UiTheme.reduce_motion():
		center.modulate.a = 0.0
		tw.tween_property(center, "modulate:a", 1.0, 0.18)
	else:
		var down := get_viewport_rect().size.y
		var place := func(y: float) -> void:
			center.offset_top = y
			center.offset_bottom = y
		# WHY now: a tween's first step comes a frame later, and the standings
		# would flash in their place until then.
		place.call(down)
		tw.tween_method(place, down, 0.0, RISE_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.chain().tween_callback(show.queue_free)
