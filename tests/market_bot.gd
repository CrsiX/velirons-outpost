extends "res://tests/bot_base.gd"
## Headless test of the marketplace, the trader and trade caravans
## (docs/market-design.md): placing (a road, one per village), buying from the
## guild's stock, the market dialog (its tiles and badges, buying and selling
## from the details, K, the armoury's Sell..., closing when the market stops
## working), selling through the trader and a caravan to the map edge
## (gold on arrival, minus the guild tax), the departure rule, turning back, a
## thief robbing a caravan and its salvage carried back, a destroyed guild
## caravan (finder's fee), the guild's restocking, the save, selling an item
## and a relic to the guild, carts home to a torn-down market, and in a
## two-village game the co-op order book and items sold to another player at
## an asking price (the countdown, the guild after it, a price that waits,
## taking one back). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/market_bot.tscn
## Exits 0 when every check passes.

const SEED := 4242

var v: Village
var m: Market


func _run() -> void:
	_test_config()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEED
	game.disable_fog = true
	add_child(game)
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	_bench_hero(true)
	v = game.player_village
	game.economy.add("gold", 3000)
	game.economy.add("materials", 2000)
	game.economy.add("food", 2000)
	Engine.time_scale = 8.0
	_test_placing()
	if m == null:
		finish()
		return
	await _test_trader()
	_test_buying()
	await _test_dialog()
	await _test_selling()
	await _test_departure_rule()
	await _test_turn_back()
	await _test_robbery()
	await _test_destroyed()
	await _test_restock()
	await _test_camouflage()
	_test_save()
	await _test_item_sales()
	await _test_home_to_nothing()
	game.queue_free()
	await frames(3)
	await _test_order_book()
	finish()


func _test_config() -> void:
	var mk := MarketData.instance()
	var ok := mk.level_count() == 3 and mk.hp.size() == mk.level_count()
	for i in range(1, mk.level_count() + 1):
		var l := mk.level(i)
		ok = ok and l.stock > 0 and l.caravans > 0 and l.tax >= 0.0
		if i > 1:
			ok = ok and l.stock > mk.level(i - 1).stock and l.tax < mk.level(i - 1).tax and not l.cost.is_zero() and l.work_time > 0.0
	check(ok, "market levels: more stock and lower tax each level, an upgrade cost and time, HP for each")
	check(mk.good_ids() == ["food", "materials"] and mk.lot > 0, "the market trades food and building material, in that order")
	for good in ["food", "materials"]:
		var buy_each := float(mk.good_of(good).gold) / float(mk.good_of(good).amount)
		var sell_each := float(mk.good_of(good).sell_gold) / float(mk.lot)
		check(sell_each < buy_each, "%s sells for less than it costs to buy (%.2f < %.2f gold each)" % [good, sell_each, buy_each])
		var res := Economy.res_of(good)
		var emergency_each := float(Config.EMERGENCY_TRADE_GOLD[res]) / float(Config.EMERGENCY_TRADE_AMOUNT[res])
		check(emergency_each > buy_each, "%s: emergency trading costs more than the marketplace (%.2f > %.2f gold each)" % [good, emergency_each, buy_each])
	# Every resource has its id and its Cost field, which Cost.amount reads.
	var c := Cost.make(1, 2, 3)
	var res_ok := Economy.RESOURCES.size() == Economy.Res.size()
	for name: String in Economy.Res.keys():
		var r: Economy.Res = Economy.Res[name]
		res_ok = res_ok and Economy.id(r) == name.to_lower() and Economy.res_of(Economy.id(r)) == r and c.amount(r) == int(c.get(Economy.id(r)))
	for p: Dictionary in c.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			res_ok = res_ok and Economy.RESOURCES.has(str(p["name"]))
	check(res_ok, "every resource has its id (Economy.RESOURCES) and its Cost field, and Cost.amount reads it")
	# The cost texts: a Cost leaves out its zeros, a dictionary shows every id it holds; both in Economy.RESOURCES order.
	var priced := Cost.make(60, 0, 30)
	check(priced.text() == "60 gold, 30 materials" and priced.icons() == "60 {gold}  30 {materials}"
		and Cost.dict_text({"materials": 30, "gold": 60}) == priced.text() and Cost.dict_icons({"materials": 0}) == "0 {materials}",
		"cost texts: %s / %s" % [priced.text(), priced.icons()])
	# Cost.from_dict is to_dict's inverse (saves, the economy): zeros and unknown keys drop out.
	var amounts := {"gold": 60, "materials": 30}
	var messy := {"gold": 60, "food": 0, "materials": 30, "mana": 5}
	check(Cost.from_dict(amounts).to_dict() == amounts and Cost.from_dict(messy).to_dict() == amounts and Cost.from_dict({}).is_zero(),
		"Cost.from_dict / to_dict round trip: %s" % str(Cost.from_dict(messy).to_dict()))
	# An unknown resource id is refused, not taken for another one (one engine error each time, meant).
	var eco := Economy.new()
	eco.setup(Cost.make(1000))
	check(Economy.res_of("mana") == -1 and not eco.emergency_buy("mana", 1) and not eco.emergency_buy("gold", 1)
		and eco.amount("gold") == 1000.0, "no resource \"mana\", and no emergency trading for it or for gold")
	# What a cost takes comes back by the same amounts; only the resources in it are reported.
	var seen: Array[Array] = []
	eco.spent.connect(func(res: String, amount: float, what: String) -> void: seen.append([res, amount, what]))
	eco.refund_cost(Cost.make(5, 0, 7), "trade")
	check(eco.amount("gold") == 1005.0 and eco.amount("food") == 0.0 and eco.amount("materials") == 7.0
		and seen == [["gold", -5.0, "trade"], ["materials", -7.0, "trade"]], "a refund: %s" % str(seen))
	eco.free()
	check(CivilianData.find(&"trader").works_at == "market" and CivilianData.find(&"trader").max_count == 1, "the trader works at the market, one per village")
	for art in ["market", "market_2", "market_3", "unit_trader", "unit_trade_cart", "unit_trade_cart_c0", "salvage"]:
		check(ResourceLoader.exists("res://art/%s.svg" % art), "art: %s" % art)


func _test_placing() -> void:
	check(game.allows_building("market") and game.available("trader"), "a free game has the market and the trader")
	var far := Vector2i(-1, -1)
	for y in range(2, game.map.size - 2):
		for x in range(2, game.map.size - 2):
			var t := Vector2i(x, y)
			if v.construction.placement_error("market", t) == "A marketplace must touch a road":
				far = t
				break
		if far != Vector2i(-1, -1):
			break
	check(far != Vector2i(-1, -1), "a market away from the roads is refused")
	var t := find_spot("market", v.center)
	check(t != Vector2i(-1, -1), "a spot by a road for the market (%s)" % str(t))
	if t == Vector2i(-1, -1):
		return
	var r := game.command("place_building", {"kind": "market", "tile": t})
	check(r["ok"], "placed (%s)" % r.get("error", ""))
	m = v.market()
	var t2 := find_spot("farm", v.center)
	check(v.construction.placement_error("market", t2) == "The village has a marketplace already" or t2 == Vector2i(-1, -1), "one per village: a second one is refused (%s)" % v.construction.placement_error("market", t2))
	m.finish()
	v.construction.queue.erase(m)
	check(m.working() and is_equal_approx(m.stock("food"), floorf(m.capacity() * MarketData.instance().start_stock)), "finished, the guild's stock starts at %d each" % int(m.stock("food")))


func _test_trader() -> void:
	var r := game.command("recruit_villager", {"role": "trader"})
	check(r["ok"], "a trader is recruited (%s)" % r.get("error", ""))
	check(not game.command("recruit_villager", {"role": "trader"})["ok"], "only one trader per village (%s)" % v.population.recruit_error("trader"))
	check(m.worker is Trader, "the trader goes to work at the market")
	check(await wait_until(func() -> bool: return m.is_open(), 30.0), "he walks there and tends it")
	var bright := m.sprite.modulate
	v.population.unassign_worker(m)
	var dim := m.sprite.modulate
	v.population.assign_worker(m)
	check(bright == Color.WHITE and dim.v < 1.0 and m.sprite.modulate == Color.WHITE,
			"the market is dimmed while no trader works there (%s, %s)" % [bright, dim])
	m.sprite.modulate = Color.DIM_GRAY
	await frames(2)
	check(m.sprite.modulate == Color.DIM_GRAY, "a tint on it is not taken for the trader being away")
	m.refresh()
	check(await wait_until(func() -> bool: return m.is_open(), 60.0), "assigned again, he tends it again")
	# His time at the market finds a relic for sale (docs/market-design.md §8).
	m.relic_offer.clear()
	m.stationed = 0.0
	check(await wait_until(func() -> bool: return m.stationed > 0.5, 10.0), "his time at the market counts towards a relic (%.1f s)" % m.stationed)
	m.stationed = MarketData.instance().relic_after - 0.5
	check(await wait_until(func() -> bool: return not m.relic_offer.is_empty(), 10.0) and m.stationed < 1.0, "every %s s of his time he brings a relic for sale (%s)" % [str(MarketData.instance().relic_after), str(m.relic_offer)])
	var first: String = m.relic_offer[0] if not m.relic_offer.is_empty() else ""
	m.relic_offer.assign(["peace_ribbon"])  # (marks the old one: a new one replaces it)
	m.stationed = MarketData.instance().relic_after - 0.5
	check(await wait_until(func() -> bool: return m.stationed < 1.0, 10.0) and m.relic_offer.size() == 1 and m.relic_offer[0] != "peace_ribbon", "not bought in time: the next one replaces it (first %s, now %s)" % [first, str(m.relic_offer)])
	m.relic_offer.clear()


func _test_buying() -> void:
	var gold := v.economy.amount("gold")
	var food := v.economy.amount("food")
	var stock := m.stock("food")
	var lot := MarketData.instance().good_of("food")
	var r := game.command("market_buy", {"building": m.nid, "good": "food"})
	check(r["ok"] and is_equal_approx(v.economy.amount("gold"), gold - lot.gold) and is_equal_approx(v.economy.amount("food"), food + lot.amount), "buying a lot of food: gold for food, at once")
	check(is_equal_approx(m.stock("food"), stock - lot.amount), "it comes out of the guild's stock")
	m.add_stock("materials", -m.stock("materials"))
	check(not game.command("market_buy", {"building": m.nid, "good": "materials"})["ok"], "sold out: refused (%s)" % m.buy_error("materials"))
	m.add_stock("materials", m.capacity() / 2.0)


## The market dialog (docs/market-design.md §11): the panel leads to it, the
## tiles carry their amount and price, every action is in the details.
func _test_dialog() -> void:
	var hud: Hud = game.hud
	var d := hud.market_dialog
	var labels: Array = (m.info()["actions"] as Array).map(func(a: Dictionary) -> String: return str(a["label"]))
	check(labels.has("Open the market...") and not labels.any(func(l: String) -> bool: return l.begins_with("Buy") or l.begins_with("Sell")), "the panel leads to the dialog and trades nothing itself: %s" % str(labels))
	hud.toggle_market()
	await frames(2)
	check(d.visible and d.tiles.has("buy:food") and d.tiles.has("pile:materials"), "K opens the dialog: the guild's goods and our pile as tiles")
	var tile: MarketTile = d.tiles.get("buy:food")
	var lot := MarketData.instance().good_of("food")
	if tile != null:
		var price_text := tile.price_label.text
		var amount_text := tile.amount_label.text
		check(price_text == str(lot.gold) and amount_text == str(int(m.stock("food"))), "the guild's food: its price (%s) on top, its stock (%s) below" % [price_text, amount_text])
	d.select("buy:food")
	var food := v.economy.amount("food")
	var gold := v.economy.amount("gold")
	d.press_button()
	check(is_equal_approx(v.economy.amount("food"), food + lot.amount) and is_equal_approx(v.economy.amount("gold"), gold - lot.gold), "its details' button buys a lot at once")
	hud.toggle_keys_help(true)
	var arrow_pans := await key_pans(KEY_RIGHT)
	check(not arrow_pans and d.selected == "buy:food", "with F1's keys over it an arrow key neither moves the view nor the selection (%s, %s)" % [arrow_pans, d.selected])
	hud.toggle_keys_help(false)
	var id := ItemDrops.pool(game)[1]
	v.armoury.add(id)
	hud.toggle_market()
	check(not d.visible, "K again closes it")
	hud.open_market("own:" + id)  # (the armoury's Sell...)
	await frames(2)
	check(d.visible and d.selected == "own:" + id and d.tiles.has("own:" + id), "the armoury's Sell... opens it on that item")
	var own: MarketTile = d.tiles.get("own:" + id)
	if own != null:
		var sb := own.price_badge.get_theme_stylebox("panel") as StyleBoxFlat
		var green := (ThemeDB.get_project_theme().get_stylebox("panel", "PriceBadgeGet") as StyleBoxFlat).bg_color
		check(own.price_label.text == str(m.guild_price(id)) and sb.bg_color == green, "an item to sell: what the guild pays, on green")
	check(hud.armoury_dialog.sell_error(id) == "", "the armoury can sell it (a working market, a trader)")
	v.armoury.take(id)
	d.refresh()
	check(not d.tiles.has("own:" + id), "gone from the armoury: its tile is gone")
	# A full armoury: the Config.MARKET_DIALOG_ITEMS with the most copies, the newest
	# first among equals; the rest behind "...", which opens the armoury.
	var pool := ItemDrops.pool(game)
	var many: Array[String] = []
	many.assign(pool.slice(1, 7))
	for x in many:
		v.armoury.add(x)
	v.armoury.add(many[0])  # (two of the oldest)
	d.select("buy:food")
	var shown := d.tiles.keys().filter(func(k: String) -> bool: return k.begins_with("own:"))
	var n := Config.MARKET_DIALOG_ITEMS
	var want: Array = ["own:" + many[0], "own:" + many[5], "own:" + many[4]].slice(0, n)
	check(shown.size() == n and want.all(func(k: String) -> bool: return shown.has(k)), "the most copies first, then the newest: %s" % str(shown))
	check(
			d.tiles.has("more") and d.tiles["more"].amount_label.text == "+%d" % (many.size() - n),
			"the rest behind \"...\", how many on its badge",
	)
	d.select("own:" + many[1])
	check(d.tiles.has("own:" + many[1]), "a selected item is always shown (the armoury's Sell...)")
	d.tiles["more"].pressed.emit()
	check(hud.armoury_dialog.visible and PopupStack.top() == hud.armoury_dialog, "\"...\" opens the armoury over the dialog")
	await _check_armoury_rows(hud.armoury_dialog)
	hud.armoury_dialog.close()
	for x in many:
		while v.armoury.take(x):
			pass
	d.refresh()
	check(not d.tiles.has("more"), "a few items again: no \"...\"")
	m.devastated = true
	d.refresh()
	check(not d.visible and MarketDialog.open_error(v) != "" and hud.armoury_dialog.sell_error(id) != "", "a devastated market closes it and can't be opened (%s)" % MarketDialog.open_error(v))
	m.devastated = false
	hud.toggle_market()
	check(d.visible, "working again: it opens")
	d.close()


## The armoury dialog's rows are named by section: the worn item and a copy of
## it in the armoury don't collide; a relic's row shows its description as a
## sentence.
func _check_armoury_rows(ad: ArmouryDialog) -> void:
	var h := v.hero
	var slot := ItemData.Slot.WEAPON
	var weapon := &""
	for k in ItemData.ids():
		if ItemData.find(k).slot == slot and ItemData.ordinary(k):
			weapon = k
			break
	var had := h.equipped
	h.wear({slot: weapon})
	var added := v.armoury.add(weapon)
	ad.open(slot)
	await frames(1)
	var w := ad.list.get_node_or_null("Worn_" + String(weapon)) as ArmouryRow
	var a := ad.list.get_node_or_null("Item_" + String(weapon)) as ArmouryRow
	check(weapon != &"" and added and w != null and a != null and w != a, "the armoury's rows by section: Worn_%s and Item_%s side by side" % [weapon, weapon])
	if added:
		v.armoury.take(weapon)
	h.wear(had)
	v.relics.append("grave_salt")
	ad.open(ArmouryDialog.RELICS_TAB)
	await frames(1)
	var r := ad.list.get_node_or_null("Relic_grave_salt") as ArmouryRow
	var t := r.desc_label.text if r != null else ""
	check(t != "" and t.substr(0, 1) == t.substr(0, 1).to_upper() and t.substr(0, 1) != t.substr(0, 1).to_lower() and t.ends_with("."), "a relic's row: Relic_grave_salt, its description as a sentence (%s)" % t)
	v.relics.erase("grave_salt")


func _test_selling() -> void:
	var lot := MarketData.instance().lot
	var food := v.economy.amount("food")
	var r := game.command("market_sell", {"building": m.nid, "good": "food", "amount": lot})
	check(r["ok"] and is_equal_approx(v.economy.amount("food"), food - lot) and int(m.pile["food"]) + m.packed_total() >= lot - 1, "put up for sale: it leaves the village's stock at once")
	game.command("market_sell", {"building": m.nid, "good": "food", "amount": lot})
	var back := game.command("market_take_back", {"building": m.nid, "good": "food", "amount": 5})
	check(back["ok"] and int(back["amount"]) == 5, "some taken back from the pile")
	check(not game.command("market_sell", {"building": m.nid, "good": "food", "amount": int(m.capacity()) + 1})["ok"], "the pile holds at most the level's stock")
	var gold := v.economy.amount("gold")
	check(await wait_until(func() -> bool: return not m.caravans_out().is_empty(), 60.0), "the trader packs it and a trade caravan leaves")
	if m.caravans_out().is_empty():
		return
	var tc := m.caravans_out()[0]
	var cargo := tc.cargo.duplicate()
	var value := Market.edge_value(cargo)
	var expect := floori(value * (1.0 - m.tax()))
	check(
			tc.trip == TradeCaravan.Trip.OUTGOING and tc.is_in_group(Groups.VILLAGERS),
			"to the map edge; enemies can hit it like a villager")
	check(not AquaBehavior.people(game).has(tc), "water monsters (and other hunters) don't hunt it")
	check(is_equal_approx(v.economy.amount("gold"), gold), "no gold before the goods arrive")
	check(await wait_until(func() -> bool: return tc.returning, 120.0), "it reaches the edge")
	check(is_equal_approx(v.economy.amount("gold"), gold + expect) and expect > 0, "paid on arrival: %d gold for %s (tax %d%%)" % [expect, Market._goods_text(cargo), roundi(m.tax() * 100.0)])
	check(await wait_until(when_gone(tc, func(x: TradeCaravan) -> bool: return x.dead), 120.0), "and drives home empty")


## Spawns a `kind` on the road by `at` (a tile on the caravan's way).
func _foe(kind: String, at: Vector2) -> Enemy:
	var e := game.waves.spawn_at(kind, Vector2i(at.round()), v, 1)
	e.set_grid_pos(at)
	e.path = PackedVector2Array([at])
	e.path_index = 1
	e.speed = 0.0
	return e


func _test_departure_rule() -> void:
	m.pile["food"] = 0
	m.pile["materials"] = 0
	m.packed["food"] = 30
	var pathing := game.world.pathing
	var edge := m.edge_tile()
	pathing.set_solid(edge, true)
	check(m.edge_tile() != edge, "the nearest edge tile blocked: the market no longer picks it")
	pathing.set_solid(edge, false)
	check(m.edge_tile() == edge, "open again: it does at once")
	var way := pathing.find_path(m.work_tile(), edge)
	var e := _foe("goblin", way[way.size() / 2])
	game.fog.update_surveillance()
	check(not m.route_clear(way), "a visible enemy on the way: the route isn't clear")
	await wait(4.0)
	check(m.caravans_out().is_empty(), "so the load waits at the market")
	kill(e)
	await frames(3)
	check(await wait_until(func() -> bool: return not m.caravans_out().is_empty(), 10.0), "it's gone: the caravan sets off")
	var tc := m.caravans_out()[0]
	await require_until(when_gone(tc, func(x: TradeCaravan) -> bool: return x.dead), 200.0)


func _test_turn_back() -> void:
	m.packed["food"] = 30
	check(await wait_until(func() -> bool: return not m.caravans_out().is_empty(), 10.0), "another load sets off")
	var tc := m.caravans_out()[0]
	await wait(1.0)
	var ahead := tc.path[mini(tc.path_index + 6, tc.path.size() - 1)]
	var e := _foe("goblin", ahead)
	game.fog.update_surveillance()
	check(await wait_until(func() -> bool: return tc.returning, 5.0), "an enemy on the road ahead: it turns back")
	var full := MarketData.instance().caravan_load
	m.packed["food"] = full - 10  # (the trader packed another load meanwhile; the enemy keeps it in)
	var pile := int(m.pile["food"])
	check(await wait_until(when_gone(tc, func(x: TradeCaravan) -> bool: return x.dead), 60.0) and m.packed_total() == full and int(m.pile["food"]) == pile + 20,
		"home again: its goods top the load up to one full load (%d / %d packed), the rest back on the pile (+%d)" % [m.packed_total(), full, int(m.pile["food"]) - pile])
	m.packed["food"] = 0
	m.pile["food"] = 0
	kill(e)
	await frames(3)


func _test_robbery() -> void:
	m.packed["materials"] = 40
	check(await wait_until(func() -> bool: return not m.caravans_out().is_empty(), 10.0), "a load of material sets off")
	var tc := m.caravans_out()[0]
	await wait(1.0)
	var at := tc.grid_pos + (tc.path[mini(tc.path_index + 1, tc.path.size() - 1)] - tc.grid_pos).normalized() * 1.5
	var thief := _foe("thief", at)
	thief.speed = thief.base_speed
	var way := tc.path.slice(tc.path_index)  # (its road: towards the cart, so it never "reaches a gate")
	way.reverse()
	way.append(Vector2(m.work_tile()))
	way[0] = at
	thief.follow(way)
	tc.returning = false
	tc._look = 999.0  # (the cart drives on regardless, so the thief gets it)
	var robbed := func() -> bool: return (thief.behavior as ThiefBehavior).loot_cargo != null or thief.dead
	check(await wait_until(robbed, 20.0), "a thief in reach robs the caravan")
	check(tc.cargo.is_empty() and tc.returning and not tc.dead, "the empty cart drives home unharmed")
	var haul := (thief.behavior as ThiefBehavior).loot_cargo
	check(haul != null and int(haul.goods.get("materials", 0)) == 40, "the thief carries the whole cargo")
	kill(thief)
	await frames(3)
	var sack := _salvage()
	check(sack != null, "killed, the thief leaves the cargo as salvage")
	if sack == null:
		return
	check(sack.art() == "salvage" and sack.reward()["salvage"]["merchants"] == false, "salvage of our own goods")
	var pile := int(m.pile["materials"])
	_bench_hero(false)
	game.command("hero_mode", {"mode": Hero.Mode.GATHER})
	var xp := game.hero.xp
	# A new order on the way back: the salvage lies there again, as it was, for her to fetch.
	var cargo: Dictionary = sack.reward()["salvage"].duplicate(true)
	var gj: GatherJob = game.hero.jobs[Hero.Mode.GATHER]
	check(await wait_until(func() -> bool: return gj.loot.has("salvage"), 120.0), "the hero gathering picks it up")
	game.command("hero_mode", {"mode": Hero.Mode.PROTECT})
	var again := _salvage()
	check(
			again != null and again.reward() == {"salvage": cargo},
			"a new mode on the way: she leaves the salvage there, whole")
	game.command("hero_mode", {"mode": Hero.Mode.GATHER})
	await require_until(func() -> bool: return gj.loot.has("salvage"), 120.0)
	# No corpse (the thief's) to fetch on the way.
	game.corpses.clear_wave(99)
	await end_camp_order(order_camp())
	check(gj.state == GatherJob.State.TO_MARKET, "after a camp order she goes on to the market with it")
	check(await wait_until(func() -> bool: return int(m.pile["materials"]) >= pile + 40, 120.0), "the hero gathering carries it back: onto the for-sale pile")
	check(game.hero.xp >= xp + HeroData.instance().xp_salvage, "and earns XP for it")
	game.command("hero_mode", {"mode": Hero.Mode.PROTECT})
	_bench_hero(true)
	m.pile["materials"] = 0
	await require_until(func() -> bool: return m.caravans_out().is_empty(), 120.0)


func _salvage() -> Treasure:
	for o in game.world.map_objects:
		if o is Treasure and (o as Treasure).reward().has("salvage") and not (o as Treasure).looted:
			return o
	return null


func _test_destroyed() -> void:
	m.restock_timer = 0.0
	m.add_stock("food", -m.stock("food"))
	check(await wait_until(func() -> bool: return m.incoming() != null, 5.0), "the stock has room: the guild sends a caravan")
	var tc := m.incoming()
	if tc == null:
		return
	check(tc.trip == TradeCaravan.Trip.INCOMING and TradeCaravan.art_for(tc.trip, v) == "unit_trade_cart", "a neutral guild cart from the edge")
	await wait(1.0)
	var cargo := int(tc.cargo.get("food", 0))
	tc.take_damage(1e6, null, Damage.Category.MELEE)
	await frames(3)
	var sack := _salvage()
	check(sack != null and bool(sack.reward()["salvage"]["merchants"]), "destroyed, it leaves the guild's goods as salvage")
	if sack == null:
		return
	var gold := v.economy.amount("gold")
	var stock := m.stock("food")
	var r := game.command("recruit_villager", {"role": "gatherer"})
	check(r["ok"], "a gatherer is recruited")
	check(await wait_until(func() -> bool: return m.stock("food") >= stock + cargo - 0.5, 150.0), "a gatherer carries it to the market: into the guild's stock")
	var fee := floori(cargo * float(MarketData.instance().good_of("food").gold) / float(MarketData.instance().good_of("food").amount) * MarketData.instance().finder_fee)
	check(fee > 0 and v.economy.amount("gold") >= gold + fee - 0.5, "for a finder's fee (%d gold)" % fee)


## Camouflaged carts (docs/advancements-design.md): enemies but a thief don't
## notice our own carts; the guild's still count; accidental harm still hits.
func _test_camouflage() -> void:
	await require_until(func() -> bool: return m.caravans_out().is_empty(), 120.0)
	v.research.done.append("camouflaged_carts")
	var way := game.world.pathing.find_path(m.work_tile(), m.edge_tile())
	var gob := _foe("goblin", way[way.size() / 2])
	game.fog.update_surveillance()
	check(m.route_clear(way) and not m.route_clear(way, true), "a goblin on the way: our cart may set off, the guild's waits")
	var thief := _foe("thief", way[way.size() / 3])
	game.fog.update_surveillance()
	check(not m.route_clear(way), "a thief on the way still holds it")
	kill(thief)
	await frames(3)
	var tc: TradeCaravan = m._send(TradeCaravan.Trip.OUTGOING, {"food": 9}, m.edge_tile())
	check(tc.noticed_by("thief") and not tc.noticed_by("goblin"), "only a thief notices it")
	await wait(0.5)
	game.fog.update_surveillance()
	check(await wait_until(func() -> bool: return tc.dead or tc.grid_pos.distance_to(gob.grid_pos) > 4.0 and tc.path_index > way.size() / 2, 60.0) and not tc.dead,
		"it drives past the goblin")
	check(not tc.returning and is_equal_approx(tc.hp, tc.max_hp), "without turning back, and the goblin never goes for it (%.1f / %.1f hp)" % [tc.hp, tc.max_hp])
	var champ := _foe("legion_champion", tc.grid_pos)
	EnemyBehavior.cleave(champ, gob)
	gob.set_grid_pos(tc.grid_pos)
	EnemyBehavior.cleave(champ, gob)
	check(tc.hp < tc.max_hp, "a cleave beside it still hits it (%.1f / %.1f hp)" % [tc.hp, tc.max_hp])
	kill(champ)
	kill(gob)
	v.research.done.erase("camouflaged_carts")
	await frames(3)
	await require_until(when_gone(tc, func(x: TradeCaravan) -> bool: return x.dead), 200.0)


func _test_restock() -> void:
	m.restock_timer = 0.0
	m.add_stock("materials", -m.stock("materials"))
	var before := m.stock("materials")
	check(await wait_until(func() -> bool: return m.incoming() != null, 5.0), "a guild caravan is sent")
	check(await wait_until(func() -> bool: return m.stock("materials") > before, 200.0), "it arrives and refills the stock (%d material)" % int(m.stock("materials")))
	check(m.incoming() == null or m.incoming().dead, "and is gone")


func _test_save() -> void:
	m.pile["food"] = 17
	m.orders.append({"buyer": 0, "good": "food", "amount": 20, "gold": 24, "packed": 3.0})
	m.packed["food"] = 12
	var tc: TradeCaravan = m._send(TradeCaravan.Trip.OUTGOING, {"food": 9}, m.edge_tile())
	var body := SaveGame.capture(game)
	var saved: Array = body["buildings"].filter(func(d: Dictionary) -> bool: return d["n"] == m.nid)
	var mk: Dictionary = saved[0].get("mk", {}) if saved.size() == 1 else {}
	check(int(mk.get("pile", {}).get("food", 0)) == 17 and (mk.get("ord", []) as Array).size() == 1 and int(mk.get("pk", {}).get("food", 0)) == 12, "a save holds the market's pile, load and orders")
	var trade: Array = body["trade"]
	check(trade.any(func(d: Dictionary) -> bool: return int(d["n"]) == tc.nid and int(d["cargo"]["food"]) == 9), "and its trade caravans on the road")
	var civs: Array = body["civilians"]
	check(civs.any(func(d: Dictionary) -> bool: return d["r"] == "trader" and int(d.get("mkt", 0)) == m.nid), "and where the trader works")
	m.orders.clear()


## Single player: an item and a relic from the armoury sell to the guild (no
## asking price), each a load of its own, paid on arrival minus the guild tax.
func _test_item_sales() -> void:
	m.sales.clear()
	for good in m.pile:  # (the save test's goods: none of their gold in the way)
		m.pile[good] = 0
		m.packed[good] = 0
	await require_until(func() -> bool: return m.caravans_out().is_empty(), 200.0)
	var id := ItemDrops.pool(game)[0]
	v.armoury.add(id)
	check(not m.others_can_buy(), "alone on the map: nobody else could buy")
	var r := game.command("market_sell_item", {"building": m.nid, "item": id, "price": -1})
	check(r["ok"] and not v.armoury.has(id), "an item sold: it leaves the armoury at once (%s)" % r.get("error", ""))
	var it := m.sale(int(r.get("sale", 0)))
	check(not it.is_empty() and bool(it["guild"]) and int(it["price"]) == -1, "no asking price: the guild buys it at once")
	check(m.take_back_item_error(int(r.get("sale", 0))) != "", "sold to the guild: it can't be taken back")
	var expect := floori(floori(Market.guild_value(id)) * (1.0 - m.tax()))
	check(expect == m.guild_price(id) and expect < Market.offer_price(id), "the guild pays a share of its price, minus the guild tax (%d)" % expect)
	var gold := v.economy.amount("gold")
	var sold := game.stats.value(v.id, "trade.items_sold")
	var found := func() -> bool: return m.caravans_out().any(func(c: TradeCaravan) -> bool: return c.item == id)
	check(await wait_until(found, 60.0), "the trader packs it: a caravan leaves with it alone")
	var tcs := m.caravans_out().filter(func(c: TradeCaravan) -> bool: return c.item == id)
	if tcs.is_empty():
		return
	var tc: TradeCaravan = tcs[0]
	check(tc.cargo.is_empty() and tc.trip == TradeCaravan.Trip.OUTGOING, "a load of its own, to the map edge")
	check(await wait_until(func() -> bool: return tc.returning, 120.0), "it reaches the edge")
	check(is_equal_approx(v.economy.amount("gold"), gold + expect) and game.stats.value(v.id, "trade.items_sold") == sold + 1, "paid on arrival: +%d gold (got %+d), counted as an item sold (%d)" % [expect, roundi(v.economy.amount("gold") - gold), int(game.stats.value(v.id, "trade.items_sold") - sold)])
	# A relic: its effect stops the moment it leaves.
	v.relics.append("harvest")
	check(v.relic_bonus("food") > 0.0, "a relic works while the village has it")
	r = game.command("market_sell_item", {"building": m.nid, "item": "harvest", "price": -1})
	check(r["ok"] and not Relics.has_relic(v, "harvest") and v.relic_bonus("food") == 0.0, "a relic sold: its effect stops at once")
	check(not game.command("market_sell_item", {"building": m.nid, "item": "harvest", "price": -1})["ok"], "one the village doesn't hold can't be sold")
	await require_until(func() -> bool: return m.sales.is_empty() and m.caravans_out().is_empty(), 200.0)


## Carts that come home to a market torn down meanwhile lose nothing: goods
## back into the village, an item into the armoury, an order's gold to its buyer.
func _test_home_to_nothing() -> void:
	var id := ItemDrops.pool(game)[0]
	var goods: TradeCaravan = m._send(TradeCaravan.Trip.OUTGOING, {"food": 10}, m.edge_tile())
	var thing: TradeCaravan = m._send(TradeCaravan.Trip.OUTGOING, {}, m.edge_tile(), id)
	var order: TradeCaravan = m._send(TradeCaravan.Trip.ORDER, {"materials": 5}, m.edge_tile())
	order.buyer = v
	order.escrow = 30
	var food := v.economy.amount("food")
	var mats := v.economy.amount("materials")
	var gold := v.economy.amount("gold")
	var held := v.armoury.items.count(id)
	v.construction._torn_down(m)
	await frames(3)
	for tc in [goods, thing, order]:
		tc.returning = true
		tc._home()
	check(absf(v.economy.amount("food") - food - 10.0) < 2.0, "goods home to no market: back into the village (%+.1f food)" % (v.economy.amount("food") - food))
	check(v.armoury.items.count(id) == held + 1, "an item: back into the armoury")
	check(v.economy.amount("gold") >= gold + 30 - 0.5 and v.economy.amount("materials") >= mats + 5 - 0.5, "an order: the buyer's gold back, the goods to the seller")
	m = null


## The co-op order book: a purchase is filled from another player's pile
## first, by trade caravan, with no tax; the seller is paid on arrival.
func _test_order_book() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = 12
	game.test_villages = 2
	game.disable_fog = true
	add_child(game)
	await frames(5)
	Engine.time_scale = 8.0
	game.waves.countdown = 99999.0
	game.waves.hold = true
	_bench_hero(true)
	var a := game.villages[0]
	var b := game.villages[1]
	var ms: Array[Market] = []
	for vv in [a, b]:
		vv.economy.add("gold", 2000)
		vv.economy.add("materials", 2000)
		vv.economy.add("food", 2000)
		var t := _spot_for(vv)
		var mk: Market = vv.construction.place("market", t) as Market if t != Vector2i(-1, -1) else null
		if mk:
			mk.finish()
			vv.construction.queue.erase(mk)
		ms.append(mk)
	check(ms[0] != null and ms[1] != null, "both villages have a market")
	if ms[0] == null or ms[1] == null:
		return
	b.population.recruit("trader")
	await require_until(func() -> bool: return ms[1].is_open(), 30.0)
	ms[1].put_up("food", 60)  # (and a buys at once, before b's trader packs any of it for the edge)
	var lot := MarketData.instance().good_of("food")
	check(ms[0].source("food") == ms[1], "a's purchase is filled from b's pile first")
	var a_gold := a.economy.amount("gold")
	var a_food := a.economy.amount("food")
	var b_gold := b.economy.amount("gold")
	var r := game.commands.submit(a, "market_buy", {"building": ms[0].nid, "good": "food"})
	check(r["ok"] and is_equal_approx(a.economy.amount("gold"), a_gold - lot.gold) and is_equal_approx(a.economy.amount("food"), a_food), "a pays now; the food comes by caravan")
	check(ms[1].orders.size() == 1, "an order on b's book")
	check(await wait_until(func() -> bool: return a.economy.amount("food") >= a_food + lot.amount, 300.0), "b's trader packs it, the caravan reaches a")
	check(b.economy.amount("gold") >= b_gold + lot.gold - 0.5, "b is paid the full price: no tax between players")
	# Demands: a log line for everyone, at most one per player per MarketData.demand_cooldown.
	var ask := {"good": "food", "amount": lot.amount * MarketData.instance().demand_lots}
	var heard: Array[String] = []  # (b's log lines of a's asks; the log itself drops old lines)
	b.events.logged.connect(func(_l: int, t: String) -> void:
		if t.begins_with(a.village_name + " wants to buy"):
			heard.append(t))
	check(game.commands.submit(a, "post_demand", ask)["ok"] and heard.size() == 1, "a asks the others for food: a line in b's log")
	game.commands.submit(a, "post_demand", ask)
	check(heard.size() == 1, "asking again at once posts nothing")
	check(game.commands.submit(b, "post_demand", ask)["ok"], "the wait is each player's own: b can ask")
	game.clock += MarketData.instance().demand_cooldown + 0.1
	check(game.commands.submit(a, "post_demand", ask)["ok"], "after the cooldown a can ask again")
	await _test_coop_items(a, b, ms[0], ms[1])
	game.queue_free()
	await frames(3)


## Co-op items (docs/market-design.md §8.1): b sells, a buys at the asking
## price within the countdown; nobody buys one: the guild does; a price above
## the guild's waits and can be taken back.
func _test_coop_items(a: Village, b: Village, ma: Market, mb: Market) -> void:
	var id := ItemDrops.pool(game)[0]
	b.armoury.add(id)
	b.armoury.add(id)
	check(mb.others_can_buy(), "another village has a market: an asking price")
	check(mb.sell_item_error(id, -5) != "", "no negative asking price (%s)" % mb.sell_item_error(id, -5))
	var guild := mb.guild_price(id)
	var r := game.commands.submit(b, "market_sell_item", {"building": mb.nid, "item": id, "price": guild})
	var u := int(r.get("sale", 0))
	var it := mb.sale(u)
	check(r["ok"] and not it.is_empty() and is_equal_approx(float(it["wait"]), MarketData.instance().edge_delay), "at the guild's price: a countdown for the others first")
	check(Market.offers_for(a).any(func(o: Dictionary) -> bool: return int(o["s"]["u"]) == u), "a sees it among the other players' items")
	var a_gold := a.economy.amount("gold")
	var b_gold := b.economy.amount("gold")
	var room := a.armoury.cap() - a.armoury.count()
	r = game.commands.submit(a, "market_buy_sale", {"building": ma.nid, "seller": mb.nid, "sale": u})
	check(r["ok"] and is_equal_approx(a.economy.amount("gold"), a_gold - guild) and a.armoury.reserved == 1 and a.armoury.cap() - a.armoury.count() == room - 1, "a buys it: the gold is held, a slot in a's armoury reserved (%s)" % r.get("error", ""))
	check(not game.commands.submit(a, "market_buy_sale", {"building": ma.nid, "seller": mb.nid, "sale": u})["ok"], "sold: nobody can buy it twice")
	check(await wait_until(func() -> bool: return a.armoury.has(id), 300.0), "b's trader packs it, a caravan brings it into a's armoury")
	check(a.armoury.reserved == 0 and b.economy.amount("gold") >= b_gold + guild - 0.5, "the slot is filled, b is paid on arrival")
	# Asking 0: nobody takes it, so the guild buys it after the countdown.
	r = game.commands.submit(b, "market_sell_item", {"building": mb.nid, "item": id, "price": 0})
	u = int(r.get("sale", 0))
	it = mb.sale(u)
	check(r["ok"] and float(it.get("wait", -1.0)) > 0.0, "asking 0 (a gift): the countdown runs")
	it["wait"] = 1.0
	check(await wait_until(func() -> bool: return bool(it["guild"]), 10.0), "nobody took it: the guild buys it, at its own price")
	await require_until(func() -> bool: return not mb.sales.has(it), 60.0)
	# Above the guild's price: it waits for a player; taken back.
	b.armoury.add(id)
	r = game.commands.submit(b, "market_sell_item", {"building": mb.nid, "item": id, "price": guild + 100})
	u = int(r.get("sale", 0))
	await wait(3.0)
	check(r["ok"] and Market.sale_open(mb.sale(u)) and float(mb.sale(u)["wait"]) < 0.0, "above the guild's price: it waits for a player")
	r = game.commands.submit(b, "market_take_back_item", {"building": mb.nid, "sale": u})
	check(r["ok"] and b.armoury.has(id) and mb.sale(u).is_empty(), "and it can be taken back into the armoury")


func _spot_for(vv: Village) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(vv.center))
			if d < best_d and d < 16.0 and vv.construction.placement_error("market", t) == "" and game.world.pathing.can_reach(vv.center, t):
				best_d = d
				best = t
	return best
