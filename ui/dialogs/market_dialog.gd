class_name MarketDialog
extends PanelContainer
## The marketplace's dialog (docs/market-design.md §11, docs/ui-design.md §7.1):
## the market's state in one line, then everything that can be traded as round
## tiles on three shelves (what the guild sells, what we sell, what the other
## players sell; the last only in co-op), and the selected tile's details with
## every action there is for it. A tile has at most two badges: the amount or
## the time left at the bottom, the price at the top (red: we pay, green: we
## get gold). Opened by the market's panel, the K key and the armoury's Sell
## button (`Hud.open_market`); it closes when the market stops working.
## Beside the details in landscape, over them in portrait. Keys: arrows move
## between tiles, Enter presses the details' first button (Esc closes it
## through the HUD's popups).

## A tile's side (its badges stick out past it).
const TILE := 76.0
const TILE_ICON := 52.0
const BADGE_FONT := 14
## The shelves' row label's width, and the room the tiles get at most (landscape).
const LABEL_W := 120.0
const TILES_W := 640.0
const DETAILS_W := 340.0
## The details' height at least beside the shelves (landscape), so the dialog
## keeps still while you click through the tiles.
const DETAILS_H := 330.0
## The dialog's width in portrait at most.
const PORTRAIT_W := 560.0
const CLOSE_SIDE := 40.0
const SCREEN_MARGIN := 24.0
## How often the badges, the state line and the details follow the game (real seconds).
const TICK := 0.25
## Price badges: what we pay, what we get.
const PAY := Color("8c1c2b")
const GET := Color("2f6b2a")
## Shelves, in order: their labels.
const SHELVES := ["The guild sells", "You sell", "Other players"]

var hud: Hud
## The market shown (the player's), and the key of the selected tile ("": none).
var market: Market
var selected := ""
## The tiles shown: key -> Button.
var tiles: Dictionary = {}
## The asking price being set for the selected item (co-op), and for which key.
var price := 0
var price_for := ""

var _title: Label
var _upgrade: Button
var _status: RichTextLabel
var _body: BoxContainer
var _grid: VBoxContainer
var _details: VBoxContainer
## The details' parts that follow the game: "name", "sub", "desc", "note",
## "reason" (labels), "price" (the asking price's label, or null), "buttons".
var _d := {}
var _order: Array[String] = []  # (the tiles' keys in reading order, for the arrows)
var _rows := {}  # key -> shelf index
var _shown := ""  # what the tiles were built from
var _details_shown := ""  # what the details were built from
var _tick := 0.0


func setup(p_hud: Hud) -> void:
	hud = p_hud
	name = "MarketDialog"
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme_type_variation = &"OpaquePanel"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	_title = _text("", 22, UiTheme.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_upgrade = Button.new()
	_upgrade.name = "Upgrade"
	_upgrade.focus_mode = Control.FOCUS_NONE
	_upgrade.custom_minimum_size = Vector2(0, CLOSE_SIDE)
	_upgrade.add_theme_font_size_override("font_size", 16)
	_upgrade.pressed.connect(func() -> void:
		if is_instance_valid(market):
			_command("upgrade_tower", {"building": market.nid}))
	head.add_child(_upgrade)
	var close_button := Button.new()
	close_button.name = "Close"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(CLOSE_SIDE, CLOSE_SIDE)
	close_button.tooltip_text = "Close"
	close_button.add_child(_rect(Art.tex("icon_no"), CLOSE_SIDE * 0.22))
	close_button.pressed.connect(close)
	head.add_child(close_button)
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.035), Color("3a2e23"), 1, 8, 6))
	v.add_child(strip)
	_status = _rich("", 15)
	_status.name = "Status"
	strip.add_child(_status)
	v.add_child(UpgradeDialog._rule(false, 0.0, 2))
	_body = HBoxContainer.new()
	v.add_child(_body)
	_grid = VBoxContainer.new()
	_grid.name = "Shelves"
	_grid.add_theme_constant_override("separation", 22)
	_details = VBoxContainer.new()
	_details.name = "Details"
	_details.add_theme_constant_override("separation", 8)
	_body.add_child(_grid)
	_body.add_child(_details)
	visible = false
	Layout.changed.connect(func(_p: bool) -> void: refit())


## Why the player's village can't open its market now, or "".
static func open_error(v: Village) -> String:
	var m := v.market()
	if m == null:
		return "No marketplace yet"
	if not m.complete:
		return "The marketplace isn't built yet"
	if m.devastated:
		return "The marketplace is devastated"
	if not m.working():
		return "The marketplace is closed"
	return ""


## Opens it on the player's market; `key` selects a tile ("own:<item>": one
## to sell). A refusal shows as a toast.
func open(key := "") -> void:
	var v := hud.game.player_village
	var why := open_error(v)
	if why != "":
		hud.toast(why, UiTheme.BAD)
		return
	market = v.market()
	if key != "":
		selected = key
	visible = true
	hud.move_to_top(self)
	_shown = ""
	_details_shown = ""
	refresh()


func close() -> void:
	visible = false
	_shown = ""
	_details_shown = ""


## K: open or close.
func toggle() -> void:
	if visible:
		close()
	else:
		open()


func select(key: String) -> void:
	selected = key
	refresh()


## Sized and centred again (the screen changed).
func refit() -> void:
	if visible:
		_shown = ""
		_details_shown = ""
		refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_tick -= delta / maxf(Engine.time_scale, 0.001)  # (real time)
	if _tick <= 0.0:
		_tick = TICK
		refresh()


## Follows the market: the tiles are built again only when which ones there
## are changed (so nothing moves under a finger), the badges, the state line
## and the details' words and buttons every time.
func refresh() -> void:
	if not visible:
		return
	if not is_instance_valid(market) or open_error(hud.game.player_village) != "" or hud.game.player_village.market() != market:
		close()
		return
	var list := entries()
	_order.clear()
	_rows.clear()
	for e in list:
		_order.append(str(e["key"]))
		_rows[str(e["key"])] = int(e["row"])
	_order.erase("more")  # (a button to the armoury: never selected)
	if not _order.has(selected):
		selected = _order[0] if not _order.is_empty() else ""
	if selected.begins_with("own:") and price_for != selected:
		price_for = selected  # (a new item to sell: its asking price starts at the guild's)
		price = market.guild_price(selected.get_slice(":", 1))
	var parts: Array[String] = [selected, str(Layout.portrait), str(hud.ui_size())]
	for e in list:
		parts.append("%s@%d" % [e["key"], int(e["row"])])
	var state := "|".join(parts)
	var spec := details(selected)
	var dstate := "%s|%s|%d|%s" % [state, spec.get("price", false), (spec["buttons"] as Array).size(), spec.get("art", "")]
	if state != _shown:
		_shown = state
		_details_shown = ""
		_build(list)
	for e in list:
		_update_tile(e)
	_update_head()
	if dstate != _details_shown:
		_details_shown = dstate
		_build_details(spec)
	_update_details(spec)


# --- what is shown -----------------------------------------------------------------------------

## The tiles, in reading order: {"key", "row" (shelf), "art", "amount" (the
## bottom badge's text, "" none), "price" (-1: none), "get" (green: we get the
## gold), "dim", "group" (a thin line between groups of a shelf)}.
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m := market
	var items := hud.game.items_enabled()
	# The guild's goods, equipment on offer and the trader's relic.
	for good: String in Config.MARKET["buy"]:
		var lot: Dictionary = Config.MARKET["buy"][good]
		out.append({"key": "buy:" + good, "row": 0, "group": 0, "art": _good_art(good), "amount": str(int(m.stock(good))),
			"price": int(lot["gold"]), "get": false, "dim": m.source(good) == null})
	if items:
		for i in m.item_offer.size():
			var id := m.item_offer[i]
			out.append({"key": "offer:%d:%s" % [i, id], "row": 0, "group": 1, "art": Config.item_icon(id), "amount": "", "price": Market.offer_price(id), "get": false, "dim": false})
		var left := _minutes(maxf(0.0, float(Config.MARKET["relic_after"]) - m.stationed))
		if not m.relic_offer.is_empty():
			var r := m.relic_offer[0]
			out.append({"key": "relic:" + r, "row": 0, "group": 2, "art": Config.relic_icon(r), "amount": left, "price": Market.offer_price(r), "get": false, "dim": false})
		else:
			out.append({"key": "next_relic", "row": 0, "group": 2, "art": "", "amount": left if m.worker != null else "", "price": -1, "get": false, "dim": true})
	# Ours: the for-sale pile, the armoury and the relics, what is on sale.
	var tax := m.tax()
	for good: String in m.pile:
		out.append({"key": "pile:" + good, "row": 1, "group": 0, "art": _good_art(good), "amount": str(int(m.pile[good])),
			"price": floori(float(Config.MARKET["sell"][good]) * (1.0 - tax)), "get": true, "dim": int(m.pile[good]) <= 0})
	var v := hud.game.player_village
	var own := shown_own(v, selected.get_slice(":", 1) if selected.begins_with("own:") else "")
	for id: String in own["shown"]:
		var n := copies(v, id)
		out.append({"key": "own:" + id, "row": 1, "group": 1, "art": _art(id), "amount": "x%d" % n if n > 1 else "", "price": m.guild_price(id), "get": true, "dim": false})
	if not (own["hidden"] as Array).is_empty():
		out.append({"key": "more", "row": 1, "group": 1, "art": "", "amount": "+%d" % (own["hidden"] as Array).size(), "price": -1, "get": true, "dim": false})
	for s in m.sales:
		var price_now := int(s["gold"]) if int(s["buyer"]) >= 0 else (m.guild_price(str(s["id"])) if bool(s["guild"]) else int(s["price"]))
		out.append({"key": "sale:%d" % int(s["u"]), "row": 1, "group": 2, "art": _art(str(s["id"])), "amount": _sale_badge(s), "price": price_now, "get": true, "dim": not Market.sale_open(s)})
	# The other players' items (co-op).
	if hud.game.villages.size() > 1:
		for o in Market.offers_for(hud.game.player_village):
			var it: Dictionary = o["s"]
			out.append({"key": "theirs:%d:%d" % [int(o["m"]), int(it["u"])], "row": 2, "group": 0, "art": _art(str(it["id"])),
				"amount": "%d s" % ceili(float(it["wait"])) if float(it["wait"]) >= 0.0 else "", "price": int(it["price"]), "get": false, "dim": false})
	return out


## The items and relics of `v` the dialog shows to sell: {"shown": the
## MARKET "dialog_items" with the most copies (the newest first among equals;
## `keep`, if held, always among them), "hidden": the rest, behind the "..."
## tile that opens the armoury}.
static func shown_own(v: Village, keep := "") -> Dictionary:
	v.armoury.note_arrivals()  # (a co-op client's lists arrive without a change signal)
	var all := sellable(v)
	all.sort_custom(func(a: String, b: String) -> bool:
		var ca := copies(v, a)
		var cb := copies(v, b)
		return ca > cb if ca != cb else v.armoury.arrival(a) > v.armoury.arrival(b))
	var n := int(Config.MARKET["dialog_items"])
	var shown: Array[String] = []
	shown.assign(all.slice(0, n))
	if keep != "" and all.has(keep) and not shown.has(keep) and n > 0:
		shown[n - 1] = keep
	var hidden: Array[String] = []
	for id in all:
		if not shown.has(id):
			hidden.append(id)
	return {"shown": shown, "hidden": hidden}


## How many of item or relic `id` `v` holds (the armoury's items, or its relics).
static func copies(v: Village, id: String) -> int:
	return v.relics.count(id) if Relics.is_relic(id) else v.armoury.items.count(id)


## The items in `v`'s armoury and its relics, each once, in the order they came.
static func sellable(v: Village) -> Array[String]:
	var out: Array[String] = []
	if v.game.items_enabled():
		for id in v.armoury.items:
			if not out.has(id):
				out.append(id)
	for id in v.relics:
		if not out.has(id):
			out.append(id)
	return out


## A sale's bottom badge: its countdown, "waits" (for a player), "sold".
func _sale_badge(s: Dictionary) -> String:
	if not Market.sale_open(s):
		return "sold"
	if float(s["wait"]) >= 0.0:
		return "%d s" % ceili(float(s["wait"]))
	return "waits"


## The details of tile `key`: {"art", "name", "sub", "desc", "note" (muted),
## "price" (the asking price's row shows), "buttons": [{"text", "disabled",
## "why", "style" ("primary", "good" or ""), "action"}]}.
func details(key: String) -> Dictionary:
	var m := market
	var v := hud.game.player_village
	var d := {"art": "", "name": "", "sub": "", "desc": "", "note": "", "price": false, "buttons": []}
	var buttons: Array = d["buttons"]
	var kind := key.get_slice(":", 0)
	var arg := key.get_slice(":", 1)
	match kind:
		"buy":
			var lot: Dictionary = Config.MARKET["buy"][arg]
			var n := int(lot["amount"])
			var from := m.source(arg)
			d["art"] = _good_art(arg)
			d["name"] = _good_title(arg)
			d["sub"] = "The guild's stock: %d of %d" % [int(m.stock(arg)), int(m.capacity())]
			if from != null and from != m:
				d["desc"] = "Bought from %s's pile, %d at a time: their trader packs it and a trade caravan brings it. You pay now." % [from.village.village_name, n]
			else:
				d["desc"] = "Bought at once from the guild's stock, %d at a time. The guild's caravans refill it." % n
			var err := m.buy_error(arg)
			buttons.append({"text": "Buy %s  (%s)" % [Config.cost_icons({arg: n}), Config.cost_icons({"gold": lot["gold"]})], "disabled": err != "", "why": err, "style": "primary",
				"action": func() -> void: _command("market_buy", {"building": m.nid, "good": arg})})
			if hud.game.villages.size() > 1:
				var ask := n * int(Config.MARKET["demand_lots"])
				buttons.append({"text": "Ask the others for %s" % Config.cost_icons({arg: ask}), "disabled": false, "why": "", "style": "",
					"action": func() -> void: _command("post_demand", {"good": arg, "amount": ask})})
		"pile":
			var lot_n := int(Config.MARKET["lot"])
			var gold := floori(float(Config.MARKET["sell"][arg]) * (1.0 - m.tax()))
			d["art"] = _good_art(arg)
			d["name"] = "%s for sale" % _good_title(arg)
			d["sub"] = "Your pile: %d  ·  packed: %d  ·  the pile holds %d" % [int(m.pile[arg]), int(m.packed[arg]), int(m.capacity())]
			d["desc"] = "Your trader packs the pile into loads; a trade caravan takes them to the map edge, and the guild pays on arrival, minus its tax (%d%%)." % roundi(m.tax() * 100.0)
			if not m.orders.is_empty():
				d["note"] = "Other players' orders to pack first: %d" % m.ordered()
			elif m.worker == null:
				d["note"] = "No trader: nothing you put up for sale leaves. Recruit one in the Village tab."
			var err := m.sell_error(arg, lot_n)
			buttons.append({"text": "Sell %s  (+%s)" % [Config.cost_icons({arg: lot_n}), Config.cost_icons({"gold": gold})], "disabled": err != "", "why": err, "style": "good",
				"action": func() -> void: _command("market_sell", {"building": m.nid, "good": arg, "amount": lot_n})})
			var back := mini(lot_n, int(m.pile[arg]))
			buttons.append({"text": "Take back %s" % Config.cost_icons({arg: maxi(back, lot_n)}), "disabled": m.take_back_error(arg, lot_n) != "", "why": "", "style": "",
				"action": func() -> void: _command("market_take_back", {"building": m.nid, "good": arg, "amount": lot_n})})
		"offer":
			var id := key.get_slice(":", 2)
			_item_text(d, id)
			d["sub"] += "  ·  on offer"
			d["note"] = "The guild's next caravan brings a new offer."
			var err := m.item_buy_error(id)
			buttons.append({"text": "Buy  (%s)" % Config.cost_icons({"gold": Market.offer_price(id)}), "disabled": err != "", "why": err, "style": "primary",
				"action": func() -> void: _command("market_buy_item", {"building": m.nid, "item": id})})
		"relic":
			_item_text(d, arg)
			d["note"] = "On offer for %s more of the trader's time here%s." % [_minutes(maxf(0.0, float(Config.MARKET["relic_after"]) - m.stationed)), "" if m.is_open() else " (he is away: it waits)"]
			if Relics.has_relic(v, arg):
				d["note"] += " You have one: a second does nothing more."
			var err := m.item_buy_error(arg)
			buttons.append({"text": "Buy  (%s)" % Config.cost_icons({"gold": Market.offer_price(arg)}), "disabled": err != "", "why": err, "style": "primary",
				"action": func() -> void: _command("market_buy_item", {"building": m.nid, "item": arg})})
		"next_relic":
			d["art"] = "icon_lock"
			d["name"] = "The next relic"
			if m.worker == null:
				d["desc"] = "A trader tending the market brings a new relic for sale every %s of his time." % _minutes(float(Config.MARKET["relic_after"]))
			else:
				d["desc"] = "Your trader brings one in %s more of his time here%s." % [_minutes(maxf(0.0, float(Config.MARKET["relic_after"]) - m.stationed)), "" if m.is_open() else " (he is away: it waits)"]
		"own":
			_item_text(d, arg)
			d["sub"] += "  ·  in your armoury" if not Relics.is_relic(arg) else ""
			var guild := m.guild_price(arg)
			if m.others_can_buy():
				var at := price if price_for == key else guild
				d["price"] = true
				if at <= guild:
					d["note"] = "The guild pays %d. At %d gold the other players have %d s to buy it; then the guild buys it for %d." % [guild, at, roundi(float(Config.MARKET["edge_delay"])), guild]
				else:
					d["note"] = "The guild pays %d. At %d gold it waits for another player to buy it; you can take it back until then." % [guild, at]
				var err := m.sell_item_error(arg, at)
				buttons.append({"text": "Sell for %s" % Config.cost_icons({"gold": at}), "disabled": err != "", "why": err, "style": "good",
					"action": func() -> void: _command("market_sell_item", {"building": m.nid, "item": arg, "price": at})})
			else:
				d["note"] = "The guild buys it at once; your trader packs it and the gold comes when the caravan reaches the map edge."
				var err := m.sell_item_error(arg, -1)
				buttons.append({"text": "Sell to the guild for %s" % Config.cost_icons({"gold": guild}), "disabled": err != "", "why": err, "style": "good",
					"action": func() -> void: _command("market_sell_item", {"building": m.nid, "item": arg, "price": -1})})
		"sale":
			var s := m.sale(int(arg))
			if s.is_empty():
				return d
			var id := str(s["id"])
			_item_text(d, id)
			if int(s["buyer"]) >= 0:
				d["sub"] = "Sold to %s for %d gold" % [hud.game.villages[int(s["buyer"])].village_name, int(s["gold"])]
				d["note"] = "Your trader packs it for its buyer."
			elif bool(s["guild"]):
				d["sub"] = "Sold to the guild for %d gold" % m.guild_price(id)
				d["note"] = "Your trader packs it for the map edge; the gold comes on arrival."
			elif float(s["wait"]) >= 0.0:
				d["sub"] = "On sale at %d gold" % int(s["price"])
				d["note"] = "The guild buys it in %d s unless a player does%s." % [ceili(float(s["wait"])), "" if m.is_open() else " (the trader is away: it waits)"]
			else:
				d["sub"] = "On sale at %d gold" % int(s["price"])
				d["note"] = "It waits for a player to buy it."
			if Market.sale_open(s):
				var u := int(s["u"])
				var err := m.take_back_item_error(u)
				buttons.append({"text": "Take back", "disabled": err != "", "why": err, "style": "",
					"action": func() -> void: _command("market_take_back_item", {"building": m.nid, "sale": u})})
		"theirs":
			var seller := int(arg)
			var u := int(key.get_slice(":", 2))
			for o in Market.offers_for(v):
				if int(o["m"]) != seller or int(o["s"]["u"]) != u:
					continue
				var it: Dictionary = o["s"]
				var id := str(it["id"])
				_item_text(d, id)
				d["sub"] = "From %s  ·  %s" % [hud.game.villages[int(o["v"])].village_name, d["sub"]]
				if float(it["wait"]) >= 0.0:
					d["note"] = "The guild takes it in %d s." % ceili(float(it["wait"]))
				if Relics.is_relic(id) and Relics.has_relic(v, id):
					d["note"] += " A duplicate: you have one, it does nothing more."
				var err := m.buy_sale_error(seller, u)
				buttons.append({"text": "Buy  (%s)" % Config.cost_icons({"gold": int(it["price"])}), "disabled": err != "", "why": err, "style": "primary",
					"action": func() -> void: _command("market_buy_sale", {"building": m.nid, "seller": seller, "sale": u})})
	return d


## An item's or relic's art, name, kind and text into `d`.
func _item_text(d: Dictionary, id: String) -> void:
	d["art"] = _art(id)
	if Relics.is_relic(id):
		d["name"] = Relics.name_of(id)
		d["sub"] = "Relic  ·  " + ("village-wide" if Relics.reach(id) == "village" else "map-wide: for everyone")
		var t := Relics.desc_of(id)
		d["desc"] = t.substr(0, 1).to_upper() + t.substr(1) + "."
	else:
		var spec: Dictionary = Config.ITEMS[id]
		d["name"] = str(spec["name"])
		d["sub"] = str(Config.ITEM_SLOT_NAMES[spec["slot"]])
		d["desc"] = str(spec["desc"])


static func _art(id: String) -> String:
	return Config.relic_icon(id) if Relics.is_relic(id) else Config.item_icon(id)


static func _good_art(good: String) -> String:
	return "icon_food" if good == "food" else "icon_materials"


static func _good_title(good: String) -> String:
	return "Building material" if good == "materials" else good.capitalize()


## "4 min", "40 s".
static func _minutes(s: float) -> String:
	return "%d min" % ceili(s / 60.0) if s >= 60.0 else "%d s" % ceili(s)


# --- building ----------------------------------------------------------------------------------

func _build(list: Array[Dictionary]) -> void:
	var portrait := Layout.portrait
	var room := hud.ui_size() - Vector2(SCREEN_MARGIN, SCREEN_MARGIN) * 2.0
	var width := minf(PORTRAIT_W, room.x) if portrait else minf(room.x, LABEL_W + TILES_W + DETAILS_W + 40.0)
	if (_body is VBoxContainer) != portrait:
		var want: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
		var parent := _body.get_parent()
		var at := _body.get_index()
		for c in _body.get_children():
			_body.remove_child(c)
		parent.remove_child(_body)
		_body.queue_free()
		_body = want
		parent.add_child(_body)
		parent.move_child(_body, at)
		_body.add_child(_grid)
		_body.add_child(_details)
	_body.add_theme_constant_override("separation", 16)
	var tiles_w := width - 8.0 if portrait else width - DETAILS_W - 32.0
	_status.custom_minimum_size.x = width - 16.0
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	tiles.clear()
	for row in SHELVES.size():
		var shelf := list.filter(func(e: Dictionary) -> bool: return int(e["row"]) == row)
		if shelf.is_empty() and row == 2:
			continue
		var line: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
		line.add_theme_constant_override("separation", 6 if portrait else 10)
		_grid.add_child(line)
		var label := _text(SHELVES[row], 15, UiTheme.MUTED)
		label.custom_minimum_size = Vector2(0.0, 0.0) if portrait else Vector2(LABEL_W, TILE)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # (beside the first row of tiles)
		line.add_child(label)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 18)
		flow.add_theme_constant_override("v_separation", 26)
		flow.custom_minimum_size.x = tiles_w - (0.0 if portrait else LABEL_W + 10.0)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(flow)
		if shelf.is_empty():
			flow.add_child(_text("Nothing for sale from the other players.", 15, UiTheme.MUTED))
		var group := -1
		for e: Dictionary in shelf:
			if group >= 0 and int(e["group"]) != group:
				var sep := ColorRect.new()
				sep.color = Color("3a2e23")
				sep.custom_minimum_size = Vector2(2, TILE * 0.8)
				sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
				flow.add_child(sep)
			group = int(e["group"])
			var b := _tile(e)
			flow.add_child(b)
			tiles[str(e["key"])] = b
	var details_w := width - 8.0 if portrait else DETAILS_W
	_details.custom_minimum_size = Vector2(details_w, 0.0 if portrait else DETAILS_H)
	_fit.call_deferred()


## A tile: a round button with the art, the selection's gold ring, and its two badges.
func _tile(e: Dictionary) -> Button:
	var key := str(e["key"])
	var b := Button.new()
	b.name = "Tile_" + key.replace(":", "_")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(TILE, TILE)
	var on := key == selected
	var empty := str(e["art"]) == ""
	var ring := UiTheme.GOLD if on else Color("4a3b2c")
	var bg := Color(0, 0, 0, 0) if empty else Color("2b231b")
	var normal := UiTheme.box(bg, ring, 3 if on else 2, int(TILE / 2.0), 0)
	normal.shadow_size = 0
	var hover := UiTheme.box(Color("3a2e23") if not empty else Color(1, 1, 1, 0.04), UiTheme.GOLD if on else Color("6b5a3a"), 3 if on else 2, int(TILE / 2.0), 0)
	hover.shadow_size = 0
	if empty:
		normal.draw_center = false
	for s: String in ["normal", "focus"]:
		b.add_theme_stylebox_override(s, normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	if not empty:
		var icon := _rect(Art.tex(str(e["art"])), (TILE - TILE_ICON) / 2.0)
		icon.name = "Icon"
		b.add_child(icon)
	elif key == "more":
		b.text = "..."
		b.add_theme_font_size_override("font_size", 24)
		b.tooltip_text = "More in the armoury"
	var amount := _badge(Color("15110d"), Color("5a4a30"))
	amount.name = "Amount"
	b.add_child(amount)
	var cost := _badge(PAY, Color("15110d"))
	cost.name = "Price"
	b.add_child(cost)
	if key == "more":
		b.pressed.connect(open_armoury)
	else:
		b.pressed.connect(func() -> void: select(key))
	return b


## The "..." tile: the armoury, on the slot of the first item not shown (its
## Relics tab if only relics are left), where they can be sold too.
func open_armoury() -> void:
	var v := hud.game.player_village
	var hidden: Array = shown_own(v, selected.get_slice(":", 1) if selected.begins_with("own:") else "")["hidden"]
	var tab := "relics"
	for id: String in hidden:
		if not Relics.is_relic(id):
			tab = str(Config.ITEMS[id]["slot"])
			break
	hud.open_armoury(tab)


func _badge(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.box(bg, border, 2, 9, 0)
	sb.shadow_size = 0
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", sb)
	var l := _text("", BADGE_FONT, UiTheme.TEXT)
	l.name = "Text"
	p.add_child(l)
	return p


## The badges' words and colours, the dimmed art.
func _update_tile(e: Dictionary) -> void:
	var b: Button = tiles.get(str(e["key"]))
	if b == null:
		return
	var amount := b.get_node("Amount") as PanelContainer
	var a := str(e["amount"])
	amount.visible = a != ""
	(amount.get_node("Text") as Label).text = a
	_snap(amount, Vector2(TILE + 6.0, TILE + 4.0), true)
	var cost := b.get_node("Price") as PanelContainer
	cost.visible = int(e["price"]) >= 0
	(cost.get_node("Text") as Label).text = str(int(e["price"]))
	var sb := cost.get_theme_stylebox("panel") as StyleBoxFlat
	sb.bg_color = GET if bool(e["get"]) else PAY
	_snap(cost, Vector2(TILE + 8.0, -8.0), false)
	var icon := b.get_node_or_null("Icon") as TextureRect
	if icon != null:
		icon.modulate = Color(1, 1, 1, 0.4) if bool(e["dim"]) else Color.WHITE
	if b.tooltip_text == "" and str(e["key"]) != "more":
		b.tooltip_text = str(details(str(e["key"]))["name"])


## A badge's right edge at `corner.x`, its bottom (`bottom`) or top at `corner.y`.
static func _snap(p: Control, corner: Vector2, bottom: bool) -> void:
	p.reset_size()
	var s := p.get_combined_minimum_size()
	p.position = Vector2(corner.x - s.x, corner.y - s.y if bottom else corner.y)


func _update_head() -> void:
	var m := market
	_title.text = "%s  ·  Level %d/%d" % [m.display_name(), m.level, m.max_level()]
	if m.upgrading:
		_upgrade.visible = true
		_upgrade.disabled = true
		_upgrade.text = "Upgrading: %d%%" % int(100.0 * m.work_fraction())
	elif m.level < m.max_level() and not m.repairing:
		_upgrade.visible = true
		_upgrade.disabled = not m.village.economy.can_afford(m.upgrade_cost())
		var label := "Upgrade  (%s)" % Config.cost_icons(m.upgrade_cost())
		if _upgrade.get_meta("label", "") != label:
			_upgrade.set_meta("label", label)
			hud.set_rich_text(_upgrade, label)
		var nxt := m.spec_level_at(m.level + 1)
		_upgrade.tooltip_text = "Level %d: stock %d, %d caravans on the road at once, a lower guild tax" % [m.level + 1, int(nxt["stock"]), int(nxt["caravans"]) + int(m.village.adv_bonus("caravans"))]
	else:
		_upgrade.visible = false
	var road := m.road_count()
	var inc := m.guild_coming()
	var trader := "[color=#%s]none: recruit one in the Village tab[/color]" % UiTheme.BAD.to_html(false)
	if m.worker != null:
		trader = "[color=#%s]at the stall[/color]" % UiTheme.GOOD.to_html(false) if m.is_open() else "away"
	var muted := UiTheme.MUTED.to_html(false)
	var parts: Array[String] = [
		"[color=#%s]Guild's stock[/color] %d %s %d %s [color=#%s]/ %d[/color]" % [muted, int(m.stored), _img("icon_food"), int(m.stock_materials), _img("icon_materials"), muted, int(m.capacity())],
		"[color=#%s]Next guild caravan[/color] %s" % [muted, "on its way" if inc else "%d s" % ceili(maxf(m.restock_timer, 0.0))],
		"[color=#%s]Caravans on the road[/color] %d / %d" % [muted, road, m.caravan_cap()],
		"[color=#%s]Guild tax[/color] %d%%" % [muted, roundi(m.tax() * 100.0)],
		"[color=#%s]Trader[/color] %s" % [muted, trader],
	]
	if m.has_rats():
		parts.append("[color=#%s]Rats eat the guild's food![/color]" % UiTheme.BAD.to_html(false))
	var text := "      ".join(parts)
	if _status.text != text:
		_status.text = text


func _img(art: String) -> String:
	return "[img=16x16]res://art/%s.svg[/img]" % art


func _build_details(spec: Dictionary) -> void:
	for c in _details.get_children():
		_details.remove_child(c)
		c.queue_free()
	_d = {"buttons": []}
	var w := _details.custom_minimum_size.x
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_details.add_child(head)
	if str(spec["art"]) != "":
		var icon := _rect(Art.tex(str(spec["art"])), 0.0)
		icon.custom_minimum_size = Vector2(56, 56)
		icon.set_anchors_preset(Control.PRESET_TOP_LEFT)
		head.add_child(icon)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	_d["name"] = _wrapped("", 21, UiTheme.GOLD, w - 66.0)
	(_d["name"] as Label).name = "Name"
	names.add_child(_d["name"])
	_d["sub"] = _wrapped("", 14, UiTheme.MUTED, w - 66.0)
	names.add_child(_d["sub"])
	_d["desc"] = _wrapped("", 16, UiTheme.TEXT, w)
	(_d["desc"] as Label).name = "Desc"
	_details.add_child(_d["desc"])
	_d["price"] = null
	if bool(spec["price"]):
		_details.add_child(UpgradeDialog._rule(false, 0.0, 2))
		_details.add_child(_text("Asking price", 15, UiTheme.MUTED))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_details.add_child(row)
		var coin := _rect(Art.tex("icon_gold"), 0.0)
		coin.custom_minimum_size = Vector2(24, 24)
		coin.set_anchors_preset(Control.PRESET_TOP_LEFT)
		coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(coin)
		var value := _text("", 20, UiTheme.TEXT)
		value.name = "Price"
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(value)
		_d["price"] = value
		for step: int in Config.MARKET["price_steps"]:
			row.add_child(_price_button("%+d" % step, func() -> void: price = maxi(price + step, 0)))
		var guild := _price_button("Guild's", func() -> void: price = market.guild_price(selected.get_slice(":", 1)))
		guild.tooltip_text = "What the guild pays"
		row.add_child(guild)
	_d["note"] = _wrapped("", 14, UiTheme.MUTED, w)
	(_d["note"] as Label).name = "Note"
	_details.add_child(_d["note"])
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.add_child(gap)
	_d["reason"] = _wrapped("", 14, UiTheme.BAD, w)
	(_d["reason"] as Label).name = "Reason"
	_details.add_child(_d["reason"])
	var i := 0
	for bs: Dictionary in spec["buttons"]:
		var b := Button.new()
		b.name = "Action" if i == 0 else "Action%d" % (i + 1)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(w, 48 if i == 0 else 42)
		b.add_theme_font_size_override("font_size", 17 if i == 0 else 15)
		match str(bs["style"]):
			"primary":
				UiTheme.style_primary(b)
			"good":
				UiTheme.style_good(b)
		var at := i
		b.pressed.connect(func() -> void: _press(at))
		_details.add_child(b)
		(_d["buttons"] as Array).append(b)
		i += 1
	_fit.call_deferred()


func _price_button(text: String, change: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.custom_minimum_size = Vector2(44, 40)
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(func() -> void:
		change.call()
		refresh())
	return b


## The details' words, the asking price and the buttons' labels and states.
func _update_details(spec: Dictionary) -> void:
	if _d.is_empty():
		return
	(_d["name"] as Label).text = str(spec["name"])
	(_d["sub"] as Label).text = str(spec["sub"])
	(_d["sub"] as Label).visible = str(spec["sub"]) != ""
	(_d["desc"] as Label).text = str(spec["desc"])
	(_d["note"] as Label).text = str(spec["note"]).strip_edges()
	(_d["note"] as Label).visible = str(spec["note"]) != ""
	if _d["price"] != null:
		(_d["price"] as Label).text = str(price)
	var why := ""
	var buttons: Array = _d["buttons"]
	var specs: Array = spec["buttons"]
	for i in mini(buttons.size(), specs.size()):
		var b: Button = buttons[i]
		var bs: Dictionary = specs[i]
		if b.get_meta("label", "") != str(bs["text"]):
			b.set_meta("label", str(bs["text"]))
			hud.set_rich_text(b, str(bs["text"]))
		b.disabled = bool(bs["disabled"])
		b.tooltip_text = str(bs["why"])
		if why == "" and bool(bs["disabled"]):
			why = str(bs["why"])
	(_d["reason"] as Label).text = why
	(_d["reason"] as Label).visible = why != ""


## Presses the details' button `i` (as built from details(selected) now).
func _press(i: int) -> void:
	var specs: Array = details(selected)["buttons"]
	if i < specs.size() and not bool((specs[i] as Dictionary)["disabled"]):
		((specs[i] as Dictionary)["action"] as Callable).call()


## Enter: the details' first button, as a click would.
func press_button() -> void:
	var buttons: Array = _d.get("buttons", [])
	if not buttons.is_empty() and not (buttons[0] as Button).disabled:
		_press(0)


func _command(type: String, args: Dictionary = {}) -> bool:
	var res := hud.game.command(type, args)
	if not res["ok"]:
		hud.toast(str(res["error"]), UiTheme.BAD)
		return false
	price_for = ""  # (a new asking price for whatever is selected next)
	refresh()
	hud.refresh_soon()
	return true


## The dialog at its content's size, centred, never more than the screen.
func _fit() -> void:
	if not visible:
		return
	reset_size()
	position = ((hud.ui_size() - size) / 2.0).max(Vector2(8, 8)).floor()


# --- keys --------------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or hud.top_popup() != self:
		return
	if event.is_action_pressed(&"ui_left", true):
		_step(-1)
	elif event.is_action_pressed(&"ui_right", true):
		_step(1)
	elif event.is_action_pressed(&"ui_up", true):
		_step_row(-1)
	elif event.is_action_pressed(&"ui_down", true):
		_step_row(1)
	elif event.is_action(&"confirm"):
		if not event.is_echo():
			press_button()
	else:
		return
	get_viewport().set_input_as_handled()


## Left and right: the tile before or after, in reading order.
func _step(by: int) -> void:
	var i := _order.find(selected)
	if i >= 0 and i + by >= 0 and i + by < _order.size():
		select(_order[i + by])


## Up and down: the shelf above or below, at about the same place in it.
func _step_row(by: int) -> void:
	if not _rows.has(selected):
		return
	var row := int(_rows[selected])
	var mine := _order.filter(func(k: String) -> bool: return int(_rows[k]) == row)
	var at := mine.find(selected)
	var r := row + by
	while r >= 0 and r < SHELVES.size():
		var there := _order.filter(func(k: String) -> bool: return int(_rows[k]) == r)
		if not there.is_empty():
			select(there[mini(at, there.size() - 1)])
			return
		r += by


# --- small builders ----------------------------------------------------------------------------

func _rect(tex: Texture2D, inset: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.offset_left = inset
	r.offset_top = inset
	r.offset_right = -inset
	r.offset_bottom = -inset
	return r


func _text(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _wrapped(text: String, size: int, color: Color, w: float) -> Label:
	var l := _text(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = w
	return l


func _rich(text: String, size: int) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.add_theme_font_size_override("normal_font_size", size)
	rt.add_theme_color_override("default_color", UiTheme.TEXT)
	rt.text = text
	return rt
