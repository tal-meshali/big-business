class_name ShopPanel
extends PanelContainer
## The shop (decision D34). Real money buys two things: coin stacks and
## Founder, both through the App Store's or Google Play's own payment sheet
## (`Purchases`). Coins buy looks: card backs and table felts here, avatar
## pieces in the wardrobe. Fed by `Net.store_catalog()` through
## `apply_catalog`; what the player owns and how many coins they have always
## comes back from the server. Three pages to swipe between, none of which
## scrolls: Coins, Founder (with Restore purchases, which both stores require
## where something lasting is sold) and Looks. Founder's companies, Designer
## and the stats open their own panels over this one; the Plus row shows only
## while Remote Config offers it.

signal closed
## Emitted after a skin is put on, once `Cosmetics` already reflects it.
signal cosmetic_changed(slot: String, id: String)

const FOUNDER_PERKS := [
	"Your own companies: names, colours, logos",
	"Your own card art",
	"Every card back and table in the shop",
	"A crown and gold ring on your avatar",
]
## How long "Buy?" waits for the second tap that spends coins.
const CONFIRM_SECONDS := 3.0
## A second tap sooner than this is the same nervous finger, not a yes.
const CONFIRM_GUARD_MSEC := 400
## Room before a price for the coin drawn there.
const COIN_GAP := "      "
const RESTORE := "Restore purchases"
const OFFLINE := "Connect to see the shop."
const SOON := "Buying opens soon. Coins you earn work today."
const NO_ANSWER := "The store did not answer. Close the shop and open it again in a moment."

## One entry per skin: {id, slot, coins, button, label, row}.
var rows: Array[Dictionary] = []
var packs: Array[CoinPackTile] = []
var owned: Array = []
## Localised price strings by product id, from the store plugin.
var prices: Dictionary = {}
## The Founder and Plus rows from the catalog ({} when not offered).
var founder: Dictionary = {}
var plus: Dictionary = {}
var designer_panel: DesignerPanel
var founder_panel: FounderPanel
var stats_panel: StatsPanel
var sfx: Sfx
var _balance: CoinBalance
var _tabs: TabStrip
var _pages: SwipePages
var _coins_page: VBoxContainer
var _founder_page: VBoxContainer
var _looks_page: VBoxContainer
var _earn: Label
var _fan: CompanyFan
var _grid: GridContainer
var _debt: Label
var _list: VBoxContainer
var _status: Label
var _restore_button: Button
var _founder_box: PanelContainer
var _founder_line: Label
var _founder_perks: VBoxContainer
var _founder_buy: Button
var _founder_button: Button
var _designer_button: Button
var _plus_box: VBoxContainer
var _plus_label: Label
var _plus_button: Button
var _deed_panel: Control
## Prices are on their way: tiles say so instead of "not available".
var _asking := false
## The skin whose button asks "Buy?" ("" for none).
var _confirming := ""
var _asked_at := 0
## Counts first taps, so an older question's timer cannot close a newer one.
var _ask_no := 0
var _configured := false
## A payment sheet or a restore is open; nothing else may start.
var _busy := false


func _init() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var deed := UiTheme.panel(preload("res://scripts/ui/dealer_hand.gd").VIOLET, "Shop", true)
	deed["panel"].size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(deed["panel"])
	_deed_panel = deed["panel"]
	_balance = CoinBalance.new()
	_balance.size_flags_horizontal = Control.SIZE_SHRINK_END
	_balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	deed["band"].add_child(_balance)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.dp(8))
	deed["body"].add_child(column)

	_tabs = TabStrip.new()
	# Gold is for real money here, so the pill is not.
	_tabs.pill_color = UiTheme.CREAM
	column.add_child(_tabs)
	_pages = SwipePages.new()
	_pages.sheet = self
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# A page leaves over the sheet's edge, not at the margin.
	deed["body"].clip_contents = true
	_pages.gap = UiTheme.dp(28)
	column.add_child(_pages)
	_coins_page = _build_coins()
	_founder_page = _build_founder_page()
	_looks_page = _build_looks()
	_tabs.tab_selected.connect(func(i: int) -> void: _pages.go(i))
	_tabs.slid.connect(_pages.hold)
	_tabs.dropped.connect(func(i: int) -> void: _pages.go(i))
	_pages.moved.connect(func(at: float) -> void: _tabs.follow(at, _pages.current))
	_pages.turned.connect(_on_turned)
	_pages.resized.connect(_fit_tiles)
	_pages.resized.connect(_fit_fan)
	_refresh_tabs()

	_status = UiTheme.body(OFFLINE, UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.OUTLINE)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)
	var close := _button("Close", "ghost")
	close.pressed.connect(func() -> void:
		SheetMotion.close(self, closed.emit))
	column.add_child(close)

	designer_panel = DesignerPanel.new()
	designer_panel.visible = false
	_stack(designer_panel, designer_panel.is_editing, designer_panel.close_editor)
	founder_panel = FounderPanel.new()
	founder_panel.visible = false
	_stack(founder_panel, founder_panel.is_cropping, founder_panel.close_crop)
	# Bought or restored in there: this page must not go on offering it.
	founder_panel.closed.connect(_on_page_closed)
	designer_panel.closed.connect(_on_page_closed)
	stats_panel = StatsPanel.new()
	stats_panel.visible = false
	_stack(stats_panel)
	stats_panel.closed.connect(_on_page_closed)


func _ready() -> void:
	sfx = Sfx.new()
	add_child(sfx)
	_balance.show_coins(Net.coins)
	Net.coins_changed.connect(func(coins: int) -> void:
		_balance.show_coins(coins, true)
		_refresh_rows())
	# Opened with no connection: fills in once there is one.
	Net.connected.connect(func() -> void:
		if visible and not _busy:
			_load())
	Net.purchases_arrived.connect(_on_purchases_arrived)


# ---- Building -----------------------------------------------------------------

func _page(separation := 10.0) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", UiTheme.dp(separation))
	return page


func _build_coins() -> VBoxContainer:
	var page := _page()
	_debt = UiTheme.body("A refund took back coins that were already spent. Coins you earn fill the gap first.", UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.RED_INK)
	_debt.visible = false
	_debt.minimum_size_changed.connect(_fit_tiles)
	page.add_child(_debt)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", UiTheme.dp(10))
	_grid.add_theme_constant_override("v_separation", UiTheme.dp(10))
	page.add_child(_grid)
	_earn = _soft("You also earn coins in every game. They never expire.")
	_earn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(_earn)
	return page


## The stacks grow into a tall phone's room, up to where they look empty.
func _fit_tiles() -> void:
	if packs.is_empty():
		return
	var lines := ceili(packs.size() / 2.0)
	var gap := float(UiTheme.dp(10))
	var taken := _earn.get_combined_minimum_size().y + gap * lines
	if _debt.visible:
		taken += _debt.get_combined_minimum_size().y + gap
	var tall := clampf((_pages.size.y - taken) / lines, UiTheme.dp(CoinPackTile.HEIGHT_DP), UiTheme.dp(CoinPackTile.TALLEST_DP))
	for tile in packs:
		tile.custom_minimum_size.y = floorf(tall)


## Founder, Plus while it is offered, and the way back to what was paid for.
func _build_founder_page() -> VBoxContainer:
	var page := _page()
	_fan = CompanyFan.new()
	page.add_child(_fan)
	_build_founder(page)
	_build_plus(page)
	for part: Control in [_founder_box, _plus_box]:
		part.minimum_size_changed.connect(_fit_fan)
		part.visibility_changed.connect(_fit_fan)
	# WHY here and quiet: both stores want it wherever something is sold that
	# a new phone must get back. Coins are not such a thing, so the other
	# pages do without (it moves to Looks only while this page is away).
	_restore_button = _button("Bought it before?  " + RESTORE, "ghost")
	var flat := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		_restore_button.add_theme_stylebox_override(state, flat)
	for state in ["font_color", "font_hover_color"]:
		_restore_button.add_theme_color_override(state, UiTheme.INK_SOFT)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		_restore_button.add_theme_color_override(state, UiTheme.OUTLINE)
	_restore_button.pressed.connect(_on_restore)
	_restore_button.draw.connect(_underline_restore)
	page.add_child(_restore_button)
	_refresh_founder()
	return page


## The sample shares take what the page has to spare.
func _fit_fan() -> void:
	var spare := _pages.size.y
	for part: Control in [_founder_box, _plus_box, _restore_button]:
		if part.visible:
			spare -= part.get_combined_minimum_size().y + UiTheme.dp(10)
	_fan.fit(spare if RemoteConfig.companies_enabled else 0.0)


## Marks the words that do something, on a button without a face.
func _underline_restore() -> void:
	var b := _restore_button
	var font := b.get_theme_font("font")
	var px := b.get_theme_font_size("font_size")
	var all := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var link := font.get_string_size(RESTORE, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var right := (b.size.x + all) / 2.0
	var y := b.size.y / 2.0 + px * 0.5
	b.draw_line(Vector2(right - link, y), Vector2(right, y), UiTheme.INK_SOFT, maxf(1.0, UiTheme.dp_scale()))


func _build_looks() -> VBoxContainer:
	var page := _page()
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", UiTheme.dp(6))
	page.add_child(_list)
	var note := _soft("They only change the look, never the game.")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(note)
	return page


## The tabs follow what is on offer: Founder's leaves when Remote Config
## switches Founder off (and is called Plus if only that is left).
func _refresh_tabs() -> void:
	var middle := ""
	if RemoteConfig.companies_enabled:
		middle = "Founder"
	elif not plus.is_empty():
		middle = "Plus"
	var tabs := [{"label": "Coins", "icon": "coins"}, {"label": "Looks", "icon": "cards"}]
	var shown: Array[Control] = [_coins_page, _looks_page]
	if not middle.is_empty():
		tabs.insert(1, {"label": middle, "icon": "crown" if middle == "Founder" else "star"})
		shown.insert(1, _founder_page)
	if _tabs.tabs == tabs:
		return
	_restore_button.reparent(_looks_page if middle.is_empty() else _founder_page, false)
	var on: Control = _pages.get_child(_pages.current) if _pages.page_count() > 0 else null
	for page in [_coins_page, _founder_page, _looks_page]:
		if page.get_parent() == _pages and not shown.has(page):
			_pages.remove_child(page)
	for i in shown.size():
		if shown[i].get_parent() == null:
			_pages.add_child(shown[i])
		_pages.move_child(shown[i], i)
	_tabs.setup(tabs, UiTheme.dp_scale())
	_pages.go(maxi(0, shown.find(on)), false)


## A question asked on the page before does not wait on the next.
func _on_turned(_index: int) -> void:
	if not _confirming.is_empty():
		_confirming = ""
		_status.text = ""
		_refresh_rows()


func show_coins() -> void:
	_pages.go(_coins_page.get_index())


## Founder: the gold plate, what it brings, and the store's price.
func _build_founder(page: Control) -> void:
	_founder_box = UiTheme.well(true)
	page.add_child(_founder_box)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", UiTheme.dp(8))
	_founder_box.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.dp(10))
	stack.add_child(top)
	top.add_child(FounderMedal.new())
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(names)
	names.add_child(UiTheme.label("Founder", UiTheme.dp(UiTheme.TYPE_TITLE), UiTheme.OUTLINE, true))
	_founder_line = UiTheme.body("", UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.AMBER_INK)
	names.add_child(_founder_line)
	_founder_perks = VBoxContainer.new()
	_founder_perks.add_theme_constant_override("separation", UiTheme.dp(3))
	stack.add_child(_founder_perks)
	for perk in FOUNDER_PERKS:
		_founder_perks.add_child(PerkLine.new(perk))
	_founder_buy = _button("Get Founder", "primary")
	_founder_buy.pressed.connect(_on_buy_founder)
	_pale_when_off(_founder_buy)
	stack.add_child(_founder_buy)
	var doors := HBoxContainer.new()
	doors.add_theme_constant_override("separation", UiTheme.dp(8))
	stack.add_child(doors)
	_founder_button = _button("See how it looks")
	_founder_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_founder_button.pressed.connect(_on_open_founder)
	doors.add_child(_founder_button)
	_designer_button = _button("Your card art")
	_designer_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_designer_button.pressed.connect(_on_open_designer)
	doors.add_child(_designer_button)


func _build_plus(page: Control) -> void:
	_plus_box = VBoxContainer.new()
	_plus_box.add_theme_constant_override("separation", UiTheme.dp(6))
	_plus_box.visible = false
	page.add_child(_plus_box)
	_plus_label = UiTheme.body("", UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.OUTLINE)
	_plus_box.add_child(_plus_label)
	var plus_row := HBoxContainer.new()
	plus_row.add_theme_constant_override("separation", UiTheme.dp(8))
	_plus_box.add_child(plus_row)
	_plus_button = _button("", "primary")
	_plus_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plus_button.pressed.connect(_on_plus)
	_pale_when_off(_plus_button)
	plus_row.add_child(_plus_button)
	var stats_button := _button("Your stats")
	stats_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_button.pressed.connect(_on_open_stats)
	plus_row.add_child(stats_button)


## A panel opened from the shop slides up over it, as a sheet of its own.
func _stack(panel: Control, editing := Callable(), end_edit := Callable()) -> void:
	add_child(panel)
	var motion := SheetMotion.attach(panel, panel, panel.closed.emit)
	motion.behind = _deed_panel
	motion.editing = editing
	motion.end_edit = end_edit


func _button(text: String, kind := "") -> Button:
	return UiTheme.button(text, UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.dp(44), kind)


## A key for real money lies down pale when off, like the coin stacks.
func _pale_when_off(b: Button) -> void:
	var off := GlossBox.make(UiTheme.PLATE, UiTheme.dp(12), UiTheme.dp(5), 2)
	off.sunk = true
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_color_override("font_disabled_color", UiTheme.INK_SOFT)


func _soft(text: String) -> Label:
	return UiTheme.body(text, UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)


# ---- State --------------------------------------------------------------------

## Shows the panel and loads the catalog and prices.
func open() -> void:
	SheetMotion.open(self)
	_refresh_founder()
	_refresh_tabs()
	_pages.go(0, false)
	if not _busy:
		_status.text = ""
	await _load()


## Catalog, prices, and what was paid for since the last look.
func _load() -> void:
	await refresh()
	# WHY every visit: a payment that finished while the app was shut (or a
	# parent said yes to hours later) shows up here at the latest (coins with thanks,
	# Founder as owned).
	if _can_sell() and not _busy:
		var res: Dictionary = await Net.sync_purchases()
		if not res.is_empty():
			apply_owned(res.get("owned", []))
	_tell_news()


## Thanks for what arrived, when the player is looking at this page: not
## under another one, and not while a payment is still being worked on.
## True when there was something. What nobody could read yet stays in Net.
func _tell_news() -> bool:
	if not visible or _busy or founder_panel.visible or designer_panel.visible or stats_panel.visible:
		return false
	var news: Dictionary = Net.take_purchase_news()
	if news.is_empty():
		return false
	sfx.play("gold" if news.has("coins") else "fanfare")
	_status.text = StoreWords.thanks(news)
	return true


## Something paid for landed with this page perhaps open.
func _on_purchases_arrived() -> void:
	if visible and not _busy:
		await refresh()
		_tell_news()


## Back from a page over this one: what was bought there shows here.
func _on_page_closed() -> void:
	await refresh()
	_tell_news()


func _on_open_designer() -> void:
	await designer_panel.open()


func _on_open_founder() -> void:
	await founder_panel.open()


func _on_open_stats() -> void:
	await stats_panel.open()


## True when the server knows the store and this phone has it.
func _can_sell() -> bool:
	return _configured and Purchases.available()


func refresh() -> void:
	var data: Dictionary = await Net.store_catalog()
	if data.is_empty():
		_status.text = OFFLINE
		return
	_asking = Purchases.available() and data.get("configured", false)
	apply_catalog(data)
	if not _can_sell():
		return
	var ids := PackedStringArray()
	for tile in packs:
		ids.append(tile.product_id)
	for unlock in [founder, plus]:
		if not unlock.is_empty():
			ids.append(String(unlock.get("productId", "")))
	apply_prices(await Purchases.prices(ids))


## Feeds a `store_catalog` result (see Net.store_catalog).
func apply_catalog(data: Dictionary) -> void:
	_configured = data.get("configured", false)
	owned = data.get("owned", [])
	_balance.show_coins(int(data.get("coins", Net.coins)))
	_apply_packs(data.get("packs", []))
	for r in rows:
		r["row"].queue_free()
	rows.clear()
	var skins: Array = data.get("skins", [])
	# Few looks get large pictures. WHY no scrolling: seven fit a small
	# phone; with more, card backs and tables each get their own page.
	var big := 2.1 if skins.size() <= 3 else (1.5 if skins.size() == 4 else 1.0)
	for skin in skins:
		_add_row(skin, big)
	founder = _unlock(data, "founder")
	plus = _unlock(data, "plus") if RemoteConfig.plus_enabled or owned.has("plus") else {}
	if not _configured:
		_status.text = SOON
	elif not Purchases.available():
		_status.text = StoreWords.no_store()
	elif _status.text in [OFFLINE, SOON, NO_ANSWER, StoreWords.no_store()]:
		# Only those: a thank-you may stand there.
		_status.text = ""
	_refresh_all()


static func _unlock(data: Dictionary, id: String) -> Dictionary:
	for u in data.get("unlocks", []):
		if u is Dictionary and u.get("id") == id:
			return u
	return {}


## The tiles stay when the packs did, so a refresh never lifts a finger.
func _apply_packs(list: Array) -> void:
	var same := list.size() == packs.size()
	for i in mini(list.size(), packs.size()):
		same = same and packs[i].product_id == String(list[i].get("productId", "")) and packs[i].coins == int(list[i].get("coins", 0))
	if same:
		return
	for tile in packs:
		tile.queue_free()
	packs.clear()
	for i in list.size():
		var tile := CoinPackTile.new()
		tile.setup(list[i], i)
		tile.pressed.connect(_on_buy_pack.bind(tile))
		_grid.add_child(tile)
		packs.append(tile)
	_fit_tiles()


## Store prices by product id. WHY no fallback price: a product the store
## does not know cannot be bought, and a guessed price would be a lie.
func apply_prices(found: Dictionary) -> void:
	_asking = false
	prices = found
	if found.is_empty() and _can_sell():
		_status.text = NO_ANSWER
	_refresh_all()


func _refresh_all() -> void:
	for tile in packs:
		tile.price = String(prices.get(tile.product_id, ""))
		tile.disabled = _busy or tile.price.is_empty()
		if _asking:
			tile.note = "…"
		elif _can_sell():
			tile.note = "Not available"
		else:
			tile.note = "In the app" if _configured and not OS.has_feature("mobile") else "Soon"
	_refresh_founder()
	_refresh_plus()
	_refresh_tabs()
	_refresh_rows()


func _refresh_founder() -> void:
	var yours := owned.has("founder")
	_founder_box.visible = RemoteConfig.companies_enabled
	# Nothing left to bring back once all of it is here.
	_restore_button.visible = not yours or not plus.is_empty()
	_fit_fan()
	_founder_line.text = "Yours for good." if yours else "Pay once, keep it for good."
	_founder_perks.visible = not yours
	_founder_buy.visible = not yours
	var price := String(prices.get(String(founder.get("productId", "")), ""))
	# A price like "IDR 1,249,000.00" needs the room of the first word.
	_founder_buy.text = "%s  %s" % ["Get Founder" if price.length() < 10 else "Founder", price] if not price.is_empty() else "Get Founder"
	_founder_buy.disabled = _busy or price.is_empty()
	_founder_button.text = "Your companies" if yours else "See how it looks"
	# Designer is sold as part of Founder; who has it alone keeps its door.
	_designer_button.visible = RemoteConfig.designer_enabled and (yours or owned.has("designer"))


## The Plus row: Subscribe, or active.
func _refresh_plus() -> void:
	_plus_box.visible = not plus.is_empty()
	if plus.is_empty():
		return
	var price := String(prices.get(String(plus.get("productId", "")), ""))
	if owned.has("plus"):
		_plus_label.text = "Plus is active: ten Designer decks, your deck in quick play, a new skin each month, your stats, and your skins on the whole table in rooms you host. Manage it in your App Store or Google Play account."
		_plus_button.text = "Plus active"
		_plus_button.disabled = true
	else:
		_plus_label.text = "Plus%s: ten Designer decks, your deck in quick play, a new skin each month, full stats, and your skins on the whole table in rooms you host." % ((" (%s a month)" % price) if not price.is_empty() else "")
		_plus_button.text = "Subscribe"
		_plus_button.disabled = _busy or price.is_empty()


## One skin in a well: its picture, its name over what it is, and its price
## in coins or Use.
func _add_row(skin: Dictionary, big := 1.0) -> void:
	var id := String(skin.get("id", ""))
	var slot := String(skin.get("slot", ""))
	var row := UiTheme.well()
	_list.add_child(row)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", UiTheme.dp(10))
	row.add_child(line)
	line.add_child(LookPicture.new(slot, id, big))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(names)
	var label := UiTheme.label(Cosmetics.name_of(id), UiTheme.dp(UiTheme.TYPE_BODY), UiTheme.OUTLINE)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(label)
	var kind := UiTheme.body("Card back" if slot == "cardBack" else "Table felt", UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.INK_SOFT)
	kind.autowrap_mode = TextServer.AUTOWRAP_OFF
	names.add_child(kind)
	var button := _button("")
	button.custom_minimum_size.x = UiTheme.dp(96)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func() -> void: _on_action(id))
	button.draw.connect(_draw_price_coin.bind(button))
	line.add_child(button)
	rows.append({"id": id, "slot": slot, "coins": int(skin.get("coins", 0)), "button": button, "label": label, "row": row})


func _current(slot: String) -> String:
	return Cosmetics.card_back if slot == "cardBack" else Cosmetics.table


## Equipped skins read "In use", owned ones "Use", the rest their price in
## coins, then "Buy?" after a first tap.
func _refresh_rows() -> void:
	_debt.visible = Net.coins < 0
	for r in rows:
		var b: Button = r["button"]
		var id: String = r["id"]
		b.theme_type_variation = ""
		if owned.has(id):
			var in_use := _current(r["slot"]) == id
			b.text = "In use" if in_use else "Use"
			b.disabled = in_use
			continue
		b.disabled = _busy
		if _confirming == id:
			b.theme_type_variation = "PrimaryButton"
			b.text = "Buy?"
		else:
			b.text = COIN_GAP + CoinPackTile.grouped(r["coins"])


## The coin before a price. WHY drawn: a Button pins its icon to the edge,
## away from the number.
func _draw_price_coin(b: Button) -> void:
	if not b.text.begins_with(COIN_GAP):
		return
	var u := UiTheme.dp_scale()
	var w := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
	var box := b.get_theme_stylebox("normal")
	var mid := (box.get_margin(SIDE_TOP) + b.size.y - box.get_margin(SIDE_BOTTOM)) / 2.0
	CapitalChip.coin(b, Vector2((b.size.x - w) / 2.0 + 7.0 * u, mid), 8.0 * u, true)


func _row_by_id(id: String) -> Dictionary:
	for r in rows:
		if r["id"] == id:
			return r
	return {}


# ---- Buying -------------------------------------------------------------------

func _on_action(id: String) -> void:
	var r := _row_by_id(id)
	if r.is_empty():
		return
	if owned.has(id):
		await _use(r)
	elif Net.coins < int(r["coins"]):
		_confirming = ""
		_refresh_rows()
		_status.text = "%s more coins and %s is yours. Play a game or pick a stack." % [CoinPackTile.grouped(int(r["coins"]) - Net.coins), Cosmetics.name_of(id)]
		show_coins()
	elif _confirming != id:
		# WHY a second tap: coins may have cost money, and a finger that
		# only meant to swipe should not spend them.
		_confirming = id
		_asked_at = Time.get_ticks_msec()
		_ask_no += 1
		var ask := _ask_no
		var words := "Buy %s for %s coins? Tap again to pay." % [Cosmetics.name_of(id), CoinPackTile.grouped(int(r["coins"]))]
		_status.text = words
		_refresh_rows()
		await get_tree().create_timer(CONFIRM_SECONDS).timeout
		if _confirming == id and _ask_no == ask:
			_confirming = ""
			_refresh_rows()
			if _status.text == words:
				_status.text = ""
	elif Time.get_ticks_msec() - _asked_at >= CONFIRM_GUARD_MSEC:
		await _buy_skin(r)


func _buy_skin(r: Dictionary) -> void:
	var id: String = r["id"]
	_confirming = ""
	_set_busy(true)
	var res: Dictionary = await Net.buy_skin(id, int(r["coins"]))
	_set_busy(false)
	if not res.get("ok", false):
		# WHY look first: an answer that got lost may still have been a sale.
		var data: Dictionary = await Net.store_catalog()
		if data.is_empty():
			_status.text = "The server didn't answer. Open the shop again to see whether it's yours."
			return
		apply_catalog(data)
		if not owned.has(id):
			_status.text = "Not enough coins." if Net.coins < int(_row_by_id(id).get("coins", 0)) else "That didn't go through, and no coins were taken. Try again in a moment."
			return
	else:
		apply_owned(res.get("owned", []))
	sfx.play("gold")
	_status.text = "%s is yours." % Cosmetics.name_of(id)
	_tell_news()
	await _use(_row_by_id(id))


## Puts an owned skin on at once, then tells the server; a refusal reverts.
func _use(r: Dictionary) -> void:
	var slot: String = r["slot"]
	var id: String = r["id"]
	if not Cosmetics.set_slot(slot, id):
		return
	_refresh_rows()
	cosmetic_changed.emit(slot, id)
	var res: Dictionary = await Net.equip_cosmetic(slot, id)
	if not res.is_empty() and not res.get("ok", false):
		Cosmetics.apply_equipped(res.get("equipped", {}))
		_status.text = "That one is not on this account. Bought Founder before? Restore your purchases."
		_refresh_rows()
		cosmetic_changed.emit(slot, _current(slot))


func _set_busy(on: bool) -> void:
	_busy = on
	_refresh_all()


func _on_buy_pack(tile: CoinPackTile) -> void:
	tile.waiting = true
	await _pay(tile.product_id)
	if is_instance_valid(tile):
		tile.waiting = false


func _on_buy_founder() -> void:
	await _pay(String(founder.get("productId", "bb_founder")))


func _on_plus() -> void:
	await _pay(String(plus.get("productId", "bb_plus_monthly")))


## Opens the payment sheet for one product and says how it ended.
func _pay(product_id: String) -> void:
	if _busy:
		return
	_set_busy(true)
	_status.text = StoreWords.OPENING
	var result: Purchases.Result = await Net.buy(product_id)
	var words := StoreWords.ending(result)
	if result == Purchases.Result.BOUGHT:
		_status.text = StoreWords.PAID
		var res: Dictionary = await Net.sync_purchases()
		words = StoreWords.after_paying(res)
		if not res.is_empty():
			apply_owned(res.get("owned", []))
	_status.text = words
	_set_busy(false)
	_tell_news()


func _on_restore() -> void:
	if _busy:
		return
	_set_busy(true)
	_restore_button.disabled = true
	_status.text = StoreWords.RESTORING
	var before := owned.duplicate()
	var res: Dictionary = await Net.restore_purchases()
	if not res.is_empty():
		apply_owned(res.get("owned", []))
	_status.text = StoreWords.restored(res, owned.any(func(id: Variant) -> bool: return not before.has(id)))
	_restore_button.disabled = false
	_set_busy(false)
	_tell_news()


## Updates ownership from a server answer (a refund removes a skin here too).
func apply_owned(new_owned: Array) -> void:
	owned = new_owned
	_refresh_all()
	cosmetic_changed.emit("table", Cosmetics.table)


# ---- Small drawings -----------------------------------------------------------

## The Founder's mark as it shows on an avatar.
class FounderMedal extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(UiTheme.dp(46), UiTheme.dp(46))
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := size.x / 2.0
		var u := UiTheme.dp_scale()
		Swag.draw_medal(self, Vector2(r, r), r, u, Swag.FOUNDER, false, 0.0, 0.94)


## A line of what Founder brings, after a green tick.
class PerkLine extends HBoxContainer:
	func _init(text: String) -> void:
		add_theme_constant_override("separation", UiTheme.dp(8))
		var tick := Tick.new()
		add_child(tick)
		var words := UiTheme.body(text, UiTheme.dp(UiTheme.TYPE_LABEL), UiTheme.OUTLINE)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(words)


class Tick extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(UiTheme.dp(14), UiTheme.dp(18))
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var u := UiTheme.dp_scale()
		draw_polyline(PackedVector2Array([Vector2(1.5, 9.5) * u, Vector2(5.5, 13.5) * u, Vector2(12.5, 5.0) * u]), UiTheme.GREEN_INK, 2.6 * u, true)
