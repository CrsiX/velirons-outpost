class_name MarketDialog
extends Dialog
## The marketplace's dialog (docs/market-design.md §11, docs/ui-design.md §7.1):
## the market's state in one line under the title and its Upgrade button, then
## everything that can be traded as round tiles (MarketTile) on three shelves
## (MarketShelf: what the guild sells, what we sell, what the other players
## sell; the last only in co-op), and the selected tile's details
## (MarketDetails) with every action there is for it. A tile has at most two
## badges: the amount or the time left at the bottom, the price at the top
## (red: we pay, green: we get gold). Opened by the market's panel, the K key
## and the armoury's Sell button (`Hud.open_market`); it closes when the
## market stops working. Beside the details in landscape, over them in
## portrait. Keys: arrows move between tiles, Enter presses the details' first
## button (Esc closes it, the popup stack's). It follows its village's market
## and resources itself.

## A command was refused, or the market can't be opened (the Hud shows a toast).
signal failed(error: String)
## Something was traded (the rest of the HUD may show new amounts).
signal acted
## "..." was pressed: the armoury, on `slot` ("relics": its Relics tab).
signal armoury_requested(slot: int)

const ShelfScene := preload("res://ui/dialogs/market_shelf.tscn")
## Shelves, in order: their labels.
const SHELVES := ["The guild sells", "You sell", "Other players"]

## The dialog's width at most, in landscape and in portrait.
@export var landscape_width := 1140.0
@export var portrait_width := 560.0
## The details' width beside the shelves (landscape), and their height at
## least there, so the dialog keeps still while you click through the tiles.
@export var details_width := 340.0
@export var details_height := 330.0

## The market shown (the player's), and the key of the selected tile ("": none).
var market: Market
var selected := ""
## The tiles shown: key -> MarketTile.
var tiles: Dictionary = {}
## The asking price being set for the selected item (co-op), and for which key.
var price := 0
var price_for := ""

var _game: Game
var _village: Village
var _order: Array[String] = []  # (the tiles' keys in reading order, for the arrows)
var _rows := {}  # key -> shelf index
var _shown := ""  # what the shelves were built from
var _details_shown := ""  # the details' shape last fitted
var _details_w := 0.0
## Real seconds until the badges, the state line and the details next follow the game.
var _tick := 0.0
## The tile whose one-of-a-kind command waits for its answer (its buttons are
## off), or "".
var _waiting_on := ""

@onready var upgrade_button: RichButton = %Upgrade
## The market's state in one line (wrapped on a narrow screen).
@onready var status: RichTextLabel = %Status
## The shelves beside the details (landscape) or over them (portrait).
@onready var columns: OrientationBox = %Columns
@onready var shelves: VBoxContainer = %Shelves
@onready var details_box: MarketDetails = %Details


func _ready() -> void:
	super()
	for c in shelves.get_children():
		shelves.remove_child(c)
		c.free()  # (the scene's sample)
	upgrade_button.pressed.connect(func() -> void:
		if is_instance_valid(market):
			_command("upgrade_tower", {"building": market.nid}))
	details_box.action_pressed.connect(_press)
	details_box.price_stepped.connect(func(by: int) -> void:
		price = maxi(price + by, 0)
		refresh())
	details_box.guild_price_pressed.connect(func() -> void:
		price = market.guild_price(selected.get_slice(":", 1))
		refresh())
	Layout.changed.connect(func(_p: bool) -> void: refit())


func bind(game: Game) -> void:
	_game = game


## Trades from `v`'s market (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		_village.economy.changed.disconnect(refresh)
	_village = v
	v.economy.changed.connect(refresh)
	close()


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
## to sell). A refusal is `failed`.
func open(key := "") -> void:
	var why := open_error(_village)
	if why != "":
		failed.emit(why)
		return
	market = _village.market()
	if key != "":
		selected = key
	_shown = ""
	open_dialog()


func close() -> void:
	_shown = ""
	_details_shown = ""
	super()


## K: open or close.
func toggle() -> void:
	if visible:
		close()
	else:
		open()


func select(key: String) -> void:
	selected = key
	refresh()


## Built for the screen again (the screen or the UI size changed).
func refit() -> void:
	if visible:
		_shown = ""
		refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_tick -= delta / maxf(Engine.time_scale, 0.001)  # (real time)
	if _tick <= 0.0:
		_tick = Config.UI_REFRESH
		refresh()


## Follows the market: the shelves are built again only when which tiles there
## are changed (so nothing moves under a finger), the badges, the selection,
## the state line and the details every time.
func refresh() -> void:
	if not visible or _village == null:
		return
	if not is_instance_valid(market) or open_error(_village) != "" or _village.market() != market:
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
	var parts: Array[String] = [str(Layout.portrait), str(get_parent_area_size())]
	for e in list:
		parts.append("%s@%d" % [e["key"], int(e["row"])])
	var state := "|".join(parts)
	if state != _shown:
		_shown = state
		_details_shown = ""
		_build(list)
	for e in list:
		var t: MarketTile = tiles.get(str(e["key"]))
		if t == null:
			continue
		t.set_data(e)
		t.set_selected(t.key == selected)
		if t.tooltip_text == "":
			t.tooltip_text = str(details(t.key)["name"])
	_update_head()
	var spec := details(selected)
	details_box.set_data(spec, price, _details_w)
	var dstate := "%s|%s|%s|%d|%s" % [selected, spec["name"], spec.get("price", false), (spec["buttons"] as Array).size(), spec.get("art", "")]
	if dstate != _details_shown:
		_details_shown = dstate
		_fit.call_deferred()  # (the details' size changed: sized and centred again)


# --- what is shown -----------------------------------------------------------------------------

## The tiles, in reading order: {"key", "row" (shelf), "art", "amount" (the
## bottom badge's text, "" none), "price" (-1: none), "get" (green: we get the
## gold), "dim", "group" (a thin line between groups of a shelf)}.
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m := market
	var items := _game.items_enabled()
	# The guild's goods, equipment on offer and the trader's relic.
	for lot in MarketData.instance().goods:
		var good := Economy.id(lot.good)
		out.append({"key": "buy:" + good, "row": 0, "group": 0, "art": _good_art(good), "amount": str(int(m.stock(good))),
			"price": lot.gold, "get": false, "dim": m.source(good) == null})
	if items:
		for i in m.item_offer.size():
			var id := m.item_offer[i]
			out.append({"key": "offer:%d:%s" % [i, id], "row": 0, "group": 1, "art": Config.item_icon(id), "amount": "", "price": Market.offer_price(id), "get": false, "dim": false})
		var left := _minutes(maxf(0.0, MarketData.instance().relic_after - m.stationed))
		if not m.relic_offer.is_empty():
			var r := m.relic_offer[0]
			out.append({"key": "relic:" + String(r), "row": 0, "group": 2, "art": Config.relic_icon(r), "amount": left, "price": Market.offer_price(r), "get": false, "dim": false})
		else:
			out.append({"key": "next_relic", "row": 0, "group": 2, "art": "", "amount": left if m.worker != null else "", "price": -1, "get": false, "dim": true})
	# Ours: the for-sale pile, the armoury and the relics, what is on sale.
	var tax := m.tax()
	for good: String in m.pile:
		out.append({"key": "pile:" + good, "row": 1, "group": 0, "art": _good_art(good), "amount": str(int(m.pile[good])),
			"price": floori(float(MarketData.instance().good_of(good).sell_gold) * (1.0 - tax)), "get": true, "dim": int(m.pile[good]) <= 0})
	var v := _village
	var own := shown_own(v, StringName(selected.get_slice(":", 1)) if selected.begins_with("own:") else &"")
	for id: StringName in own["shown"]:
		var n := copies(v, id)
		out.append({"key": "own:" + String(id), "row": 1, "group": 1, "art": _art(id), "amount": "x%d" % n if n > 1 else "", "price": m.guild_price(id), "get": true, "dim": false})
	if not (own["hidden"] as Array).is_empty():
		out.append({"key": "more", "row": 1, "group": 1, "art": "", "amount": "+%d" % (own["hidden"] as Array).size(), "price": -1, "get": true, "dim": false})
	for s in m.sales:
		var price_now := int(s["gold"]) if int(s["buyer"]) >= 0 else (m.guild_price(str(s["id"])) if bool(s["guild"]) else int(s["price"]))
		out.append({"key": "sale:%d" % int(s["u"]), "row": 1, "group": 2, "art": _art(str(s["id"])), "amount": _sale_badge(s), "price": price_now, "get": true, "dim": not Market.sale_open(s)})
	# The other players' items (co-op).
	if _game.villages.size() > 1:
		for o in Market.offers_for(_village):
			var it: Dictionary = o["s"]
			out.append({"key": "theirs:%d:%d" % [int(o["m"]), int(it["u"])], "row": 2, "group": 0, "art": _art(str(it["id"])),
				"amount": "%d s" % ceili(float(it["wait"])) if float(it["wait"]) >= 0.0 else "", "price": int(it["price"]), "get": false, "dim": false})
	return out


## The items and relics of `v` the dialog shows to sell: {"shown": the
## Config.MARKET_DIALOG_ITEMS with the most copies (the newest first among equals;
## `keep`, if held, always among them), "hidden": the rest, behind the "..."
## tile that opens the armoury}.
static func shown_own(v: Village, keep := &"") -> Dictionary:
	v.armoury.note_arrivals()  # (a co-op client's lists arrive without a change signal)
	var all := sellable(v)
	all.sort_custom(func(a: StringName, b: StringName) -> bool:
		var ca := copies(v, a)
		var cb := copies(v, b)
		return ca > cb if ca != cb else v.armoury.arrival(a) > v.armoury.arrival(b))
	var n := Config.MARKET_DIALOG_ITEMS
	var shown: Array[StringName] = []
	shown.assign(all.slice(0, n))
	if keep != &"" and all.has(keep) and not shown.has(keep) and n > 0:
		shown[n - 1] = keep
	var hidden: Array[StringName] = []
	for id in all:
		if not shown.has(id):
			hidden.append(id)
	return {"shown": shown, "hidden": hidden}


## How many of item or relic `id` `v` holds (the armoury's items, or its relics).
static func copies(v: Village, id: StringName) -> int:
	return v.relics.count(id) if Relics.is_relic(id) else v.armoury.items.count(id)


## The items in `v`'s armoury and its relics, each once, in the order they came.
static func sellable(v: Village) -> Array[StringName]:
	var out: Array[StringName] = []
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
	var v := _village
	var d := {"art": "", "name": "", "sub": "", "desc": "", "note": "", "price": false, "buttons": []}
	var buttons: Array = d["buttons"]
	var kind := key.get_slice(":", 0)
	var arg := key.get_slice(":", 1)
	match kind:
		"buy":
			var lot := MarketData.instance().good_of(arg)
			var n := lot.amount
			var from := m.source(arg)
			d["art"] = _good_art(arg)
			d["name"] = _good_title(arg)
			d["sub"] = "The guild's stock: %d of %d" % [int(m.stock(arg)), int(m.capacity())]
			if from != null and from != m:
				d["desc"] = "Bought from %s's pile, %d at a time: their trader packs it and a trade caravan brings it. You pay now." % [from.village.village_name, n]
			else:
				d["desc"] = "Bought at once from the guild's stock, %d at a time. The guild's caravans refill it." % n
			var err := m.buy_error(arg)
			buttons.append({"text": "Buy %s  (%s)" % [Cost.dict_icons({arg: n}), Cost.dict_icons({"gold": lot.gold})], "disabled": err != "", "why": err, "style": "primary",
				"action": func() -> void: _command("market_buy", {"building": m.nid, "good": arg})})
			if _game.villages.size() > 1:
				var ask := n * MarketData.instance().demand_lots
				buttons.append({"text": "Ask the others for %s" % Cost.dict_icons({arg: ask}), "disabled": false, "why": "", "style": "",
					"action": func() -> void: _command("post_demand", {"good": arg, "amount": ask})})
		"pile":
			var lot_n := MarketData.instance().lot
			var gold := floori(float(MarketData.instance().good_of(arg).sell_gold) * (1.0 - m.tax()))
			d["art"] = _good_art(arg)
			d["name"] = "%s for sale" % _good_title(arg)
			d["sub"] = "Your pile: %d  ·  packed: %d  ·  the pile holds %d" % [int(m.pile[arg]), int(m.packed[arg]), int(m.capacity())]
			d["desc"] = "Your trader packs the pile into loads; a trade caravan takes them to the map edge, and the guild pays on arrival, minus its tax (%d%%)." % roundi(m.tax() * 100.0)
			if not m.orders.is_empty():
				d["note"] = "Other players' orders to pack first: %d" % m.ordered()
			elif m.worker == null:
				d["note"] = "No trader: nothing you put up for sale leaves. Recruit one in the Village tab."
			var err := m.sell_error(arg, lot_n)
			buttons.append({"text": "Sell %s  (+%s)" % [Cost.dict_icons({arg: lot_n}), Cost.dict_icons({"gold": gold})], "disabled": err != "", "why": err, "style": "good",
				"action": func() -> void: _command("market_sell", {"building": m.nid, "good": arg, "amount": lot_n})})
			var back := mini(lot_n, int(m.pile[arg]))
			buttons.append({"text": "Take back %s" % Cost.dict_icons({arg: maxi(back, lot_n)}), "disabled": m.take_back_error(arg, lot_n) != "", "why": "", "style": "",
				"action": func() -> void: _command("market_take_back", {"building": m.nid, "good": arg, "amount": lot_n})})
		"offer":
			var id := key.get_slice(":", 2)
			_item_text(d, id)
			d["sub"] += "  ·  on offer"
			d["note"] = "The guild's next caravan brings a new offer."
			var err := m.item_buy_error(id)
			buttons.append({"text": "Buy  (%s)" % Cost.dict_icons({"gold": Market.offer_price(id)}), "disabled": err != "", "why": err, "style": "primary",
				"action": func() -> void: _command("market_buy_item", {"building": m.nid, "item": id}, true)})
		"relic":
			_item_text(d, arg)
			d["note"] = "On offer for %s more of the trader's time here%s." % [_minutes(maxf(0.0, MarketData.instance().relic_after - m.stationed)), "" if m.is_open() else " (he is away: it waits)"]
			if Relics.has_relic(v, arg):
				d["note"] += " You have one: a second does nothing more."
			var err := m.item_buy_error(arg)
			buttons.append({"text": "Buy  (%s)" % Cost.dict_icons({"gold": Market.offer_price(arg)}), "disabled": err != "", "why": err, "style": "primary",
				"action": func() -> void: _command("market_buy_item", {"building": m.nid, "item": arg}, true)})
		"next_relic":
			d["art"] = "icon_lock"
			d["name"] = "The next relic"
			if m.worker == null:
				d["desc"] = "A trader tending the market brings a new relic for sale every %s of his time." % _minutes(MarketData.instance().relic_after)
			else:
				d["desc"] = "Your trader brings one in %s more of his time here%s." % [_minutes(maxf(0.0, MarketData.instance().relic_after - m.stationed)), "" if m.is_open() else " (he is away: it waits)"]
		"own":
			_item_text(d, arg)
			d["sub"] += "  ·  in your armoury" if not Relics.is_relic(arg) else ""
			var guild := m.guild_price(arg)
			if m.others_can_buy():
				var at := price if price_for == key else guild
				d["price"] = true
				if at <= guild:
					d["note"] = "The guild pays %d. At %d gold the other players have %d s to buy it; then the guild buys it for %d." % [guild, at, roundi(MarketData.instance().edge_delay), guild]
				else:
					d["note"] = "The guild pays %d. At %d gold it waits for another player to buy it; you can take it back until then." % [guild, at]
				var err := m.sell_item_error(arg, at)
				buttons.append({"text": "Sell for %s" % Cost.dict_icons({"gold": at}), "disabled": err != "", "why": err, "style": "good",
					"action": func() -> void: _command("market_sell_item", {"building": m.nid, "item": arg, "price": at}, true)})
			else:
				d["note"] = "The guild buys it at once; your trader packs it and the gold comes when the caravan reaches the map edge."
				var err := m.sell_item_error(arg, -1)
				buttons.append({"text": "Sell to the guild for %s" % Cost.dict_icons({"gold": guild}), "disabled": err != "", "why": err, "style": "good",
					"action": func() -> void: _command("market_sell_item", {"building": m.nid, "item": arg, "price": -1}, true)})
		"sale":
			var s := m.sale(int(arg))
			if s.is_empty():
				return d
			var id := str(s["id"])
			_item_text(d, id)
			if int(s["buyer"]) >= 0:
				d["sub"] = "Sold to %s for %d gold" % [_game.villages[int(s["buyer"])].village_name, int(s["gold"])]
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
					"action": func() -> void: _command("market_take_back_item", {"building": m.nid, "sale": u}, true)})
		"theirs":
			var seller := int(arg)
			var u := int(key.get_slice(":", 2))
			for o in Market.offers_for(v):
				if int(o["m"]) != seller or int(o["s"]["u"]) != u:
					continue
				var it: Dictionary = o["s"]
				var id := str(it["id"])
				_item_text(d, id)
				d["sub"] = "From %s  ·  %s" % [_game.villages[int(o["v"])].village_name, d["sub"]]
				if float(it["wait"]) >= 0.0:
					d["note"] = "The guild takes it in %d s." % ceili(float(it["wait"]))
				if Relics.is_relic(id) and Relics.has_relic(v, id):
					d["note"] += " A duplicate: you have one, it does nothing more."
				var err := m.buy_sale_error(seller, u)
				buttons.append({"text": "Buy  (%s)" % Cost.dict_icons({"gold": int(it["price"])}), "disabled": err != "", "why": err, "style": "primary",
					"action": func() -> void: _command("market_buy_sale", {"building": m.nid, "seller": seller, "sale": u}, true)})
	if key == _waiting_on:
		for b: Dictionary in buttons:
			b["disabled"] = true
	return d


## An item's or relic's art, name, kind and text into `d`.
func _item_text(d: Dictionary, id: StringName) -> void:
	d["art"] = _art(id)
	if Relics.is_relic(id):
		d["name"] = Relics.name_of(id)
		d["sub"] = "Relic  ·  " + ("village-wide" if Relics.reach(id) == RelicData.Reach.VILLAGE else "map-wide: for everyone")
		d["desc"] = Relics.sentence(id)
	else:
		var it := ItemData.find(id)
		d["name"] = it.display_name
		d["sub"] = Config.ITEM_SLOT_NAMES[it.slot]
		d["desc"] = it.description


static func _art(id: StringName) -> String:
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
	var space := room()
	var width := minf(portrait_width, space.x) if portrait else minf(space.x, landscape_width)
	var tiles_w := width - 8.0 if portrait else width - details_width - 32.0
	status.custom_minimum_size.x = width - 16.0
	for c in shelves.get_children():
		shelves.remove_child(c)
		c.queue_free()
	tiles.clear()
	for row in SHELVES.size():
		var shelf: Array[Dictionary] = []
		shelf.assign(list.filter(func(e: Dictionary) -> bool: return int(e["row"]) == row))
		if shelf.is_empty() and row == 2:
			continue
		var s: MarketShelf = ShelfScene.instantiate()
		shelves.add_child(s)
		s.arrange(portrait, tiles_w)
		s.set_data(SHELVES[row], shelf)
		s.tile_pressed.connect(_on_tile)
		tiles.merge(s.tiles)
	_details_w = width - 8.0 if portrait else details_width
	details_box.custom_minimum_size = Vector2(_details_w, 0.0 if portrait else details_height)
	_fit.call_deferred()


func _on_tile(key: String) -> void:
	if key == "more":
		open_armoury()
	else:
		select(key)


## The "..." tile: the armoury, on the slot of the first item not shown (its
## Relics tab if only relics are left), where they can be sold too.
func open_armoury() -> void:
	var hidden: Array = shown_own(_village, StringName(selected.get_slice(":", 1)) if selected.begins_with("own:") else &"")["hidden"]
	var tab := ArmouryDialog.RELICS_TAB
	for id: StringName in hidden:
		if not Relics.is_relic(id):
			tab = ItemData.find(id).slot
			break
	armoury_requested.emit(tab)


func _update_head() -> void:
	var m := market
	title.text = "%s  ·  Level %d/%d" % [m.display_name(), m.level, m.max_level()]
	var label := ""
	if m.upgrading:
		upgrade_button.visible = true
		upgrade_button.disabled = true
		label = "Upgrading: %d%%" % int(100.0 * m.work_fraction())
	elif m.level < m.max_level() and not m.repairing:
		upgrade_button.visible = true
		upgrade_button.disabled = not m.village.economy.can_afford_cost(m.upgrade_cost())
		label = "Upgrade  (%s)" % m.upgrade_cost().icons()
		var nxt := m.spec_level_at(m.level + 1)
		upgrade_button.tooltip_text = "Level %d: stock %d, %d caravans on the road at once, a lower guild tax" % [m.level + 1, nxt.stock, nxt.caravans + m.village.extra_caravans()]
	else:
		upgrade_button.visible = false
	if upgrade_button.visible and upgrade_button.rich_text != label:
		upgrade_button.rich_text = label
	var road := m.road_count()
	var inc := m.guild_coming()
	var trader := "[color=#%s]none: recruit one in the Village tab[/color]" % UiTheme.BAD.to_html(false)
	if m.worker != null:
		trader = "[color=#%s]at the stall[/color]" % UiTheme.GOOD.to_html(false) if m.is_open() else "away"
	var muted := UiTheme.MUTED.to_html(false)
	var fs := status.get_theme_font_size("normal_font_size")
	var parts: Array[String] = [
		"[color=#%s]Guild's stock[/color] %d %s %d %s [color=#%s]/ %d[/color]" % [muted, int(m.stored), IconTokens.img("{food}", fs), int(m.stock_materials), IconTokens.img("{materials}", fs), muted, int(m.capacity())],
		"[color=#%s]Next guild caravan[/color] %s" % [muted, "on its way" if inc else "%d s" % ceili(maxf(m.restock_timer, 0.0))],
		"[color=#%s]Caravans on the road[/color] %d / %d" % [muted, road, m.caravan_cap()],
		"[color=#%s]Guild tax[/color] %d%%" % [muted, roundi(m.tax() * 100.0)],
		"[color=#%s]Trader[/color] %s" % [muted, trader],
	]
	if m.has_rats():
		parts.append("[color=#%s]Rats eat the guild's food![/color]" % UiTheme.BAD.to_html(false))
	var text := "      ".join(parts)
	if status.text != text:
		status.text = text


## Presses the details' button `i` (as built from details(selected) now).
func _press(i: int) -> void:
	var specs: Array = details(selected)["buttons"]
	if i < specs.size() and not bool((specs[i] as Dictionary)["disabled"]):
		((specs[i] as Dictionary)["action"] as Callable).call()


## Enter: the details' first button, as a click would.
func press_button() -> void:
	var b := details_box.buttons[0]
	if b.visible and not b.disabled:
		_press(0)


## Runs a command; when it is answered (a co-op client waits for the host),
## a refusal is told, or the dialog refreshes. `one_of_a_kind`: it buys,
## sells or takes back a single item or relic, so the selected tile's buttons
## are off until the answer (a second press would only be refused).
func _command(type: String, args: Dictionary = {}, one_of_a_kind := false) -> void:
	var key := selected
	if one_of_a_kind:
		_waiting_on = key
		refresh()
	_game.command(type, args, func(res: Dictionary) -> void:
		if one_of_a_kind and _waiting_on == key:
			_waiting_on = ""
		if not res["ok"]:
			failed.emit(str(res["error"]))
			refresh()
			return
		# A new asking price for whatever is selected next.
		price_for = ""
		refresh()
		acted.emit())


# --- keys --------------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if PopupStack.top() != self:
		swallow_arrows(event)  # (a question or F1 over it: they still don't pan the map)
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
