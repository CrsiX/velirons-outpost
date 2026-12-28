class_name TradeCaravan
extends Unit
## A trade caravan (docs/market-design.md §5): an open cart with crates and
## sacks. Not the co-op help caravan (Caravan), which nothing can stop. Trips:
##   OUTGOING: our goods from the market to the map edge; the edge pays gold
##     minus the market's tax on arrival, then it drives home empty;
##   ORDER: our goods to another player who bought them (the order book); the
##     buyer gets the goods and we get the gold they paid, no tax; home empty;
##   INCOMING: the guild's goods from the edge into the market's buying
##     stock (a neutral cart, nobody's: it watches nothing).
## An outgoing or order cart carries goods or one item or relic (`item`,
## docs/market-design.md §8.1), never both.
## On the road it is a villager to enemies (group "villagers", is_exposed):
## hit when in reach, never hunted, never poisoned. It never flees, but turns
## back when an enemy its village sees blocks the road ahead. Under
## Camouflaged carts most enemies don't notice it at all (`noticed_by`). A thief robs it
## (`rob`): the cargo goes with the thief, the empty cart home. Destroyed, it
## leaves its cargo as salvage (`drop_salvage`).

enum Trip { OUTGOING, ORDER, INCOMING }

var market: Market = null
## Whose cart it is (the market's village); an incoming one belongs to the guild.
var village: Village = null
var trip := Trip.OUTGOING
## Goods on board: {good: amount}.
var cargo: Dictionary = {}
## An item or relic on board instead of goods ("": none), and its asking
## price (-1: sold to the guild), so salvage puts it on sale as it was.
var item := &""
var item_price := -1
## ORDER: who bought it, and the gold they paid (the seller's on arrival).
var buyer: Village = null
var escrow := 0
## Where it is going (the edge or the buyer's market) and where it came from.
var dest := Vector2i.ZERO
var origin := Vector2i.ZERO
## On its way back (home empty, or turned back with its cargo).
var returning := false
var hp := 1.0
var max_hp := 1.0
var uid := 0
var _look := 0.0
## Who hit it last (debug log: a line when the attacker changes).
var _last_hit_by := 0


func setup(p_game: Game, p_market: Market, p_trip: Trip, p_cargo: Dictionary, to: Vector2i) -> void:
	init_cart(p_game, p_market, p_trip, p_cargo)
	uid = game.next_id("trade caravan")
	nid = game.register(self)
	if trip == Trip.INCOMING:
		origin = to
		dest = market.work_tile()
	else:
		origin = market.work_tile()
		dest = to
	set_grid_pos(Vector2(origin))
	follow(game.world.pathing.find_path(origin, dest))
	_debug("sets off (%s) from %s to %s with %s: %d waypoints, %.0f hp" % [trip_name(), str(origin), str(dest), _cargo_text(), path.size(), hp])


## What every cart has: a new one, a loaded one (SaveGame) and a co-op
## client's look-alike (Replicator, `p_market` null) alike.
func init_cart(p_game: Game, p_market: Market, p_trip: Trip, p_cargo: Dictionary, p_village: Village = null) -> void:
	game = p_game
	market = p_market
	village = market.village if market else p_village
	trip = p_trip
	cargo = p_cargo.duplicate()
	max_hp = MarketData.instance().caravan_hp
	hp = max_hp
	speed = MarketData.instance().caravan_speed
	_init_sprite(art_for(trip, village))
	add_to_group(Groups.TRADE_CARAVANS)
	# Enemies in reach hit it: is_exposed, take_damage.
	add_to_group(Groups.VILLAGERS)
	if trip != Trip.INCOMING:
		add_to_group(Groups.OBSERVERS)


## Where it was going and where it is (a loaded game): on from here.
func resume_trip(pos: Vector2) -> void:
	set_grid_pos(pos)
	var to := dest
	if returning:
		to = market.work_tile() if trip != Trip.INCOMING and is_instance_valid(market) else origin
	var p := game.world.pathing.find_path(current_tile(), to)
	if not p.is_empty():
		p[0] = grid_pos
	follow(p)
	_debug("resumed after a load at %s (%s, %s), heading for %s with %s" % [str(current_tile()), trip_name(), "returning" if returning else "on its way", str(to), _cargo_text()])


## Its art: the owner's colour, or the guild's neutral cart.
static func art_for(p_trip: Trip, v: Village) -> String:
	return "unit_trade_cart" if p_trip == Trip.INCOMING or v == null else "unit_trade_cart_c%d" % v.color_slot()


func label() -> String:
	return "trade caravan %d" % uid


## "outgoing", "order" or "incoming" (debug log).
func trip_name() -> String:
	return str(Trip.keys()[trip]).to_lower()


func market_name() -> String:
	return market.label() if is_instance_valid(market) else "its market"


func display_name() -> String:
	return "Guild caravan" if trip == Trip.INCOMING else "Trade caravan"


## Does it carry anything (goods or an item)?
func loaded() -> bool:
	return not cargo.is_empty() or item != &""


# --- for enemies: a villager out on the road ------------------------------------------------

func is_exposed() -> bool:
	return not dead and is_inside_tree()


## Does an enemy of `kind` notice it (block its road, go for it)? A guild
## cart is nobody's: always. Accidental harm (cleave, splash) ignores this.
func noticed_by(kind: StringName) -> bool:
	return trip == Trip.INCOMING or village == null or village.caravans_noticed_by(kind)


func inside_walls() -> bool:
	return false


func take_damage(amount: float, source = null, category := Damage.Category.PURE) -> void:
	if dead or category == Damage.Category.POISON or game.is_client:
		return
	hp -= amount
	var by: int = source.get_instance_id() if is_instance_valid(source) else 0
	if by != _last_hit_by:
		_last_hit_by = by
		_debug("attacked by %s at %s (%.0f / %.0f hp)" % [game.who(source), str(current_tile()), maxf(hp, 0.0), max_hp])
	queue_redraw()
	flash(Config.HIT_FLASH_UNIT)
	if hp <= 0.0:
		_destroyed(source)


func _destroyed(source) -> void:
	hp = 0.0
	dead = true
	remove_from_group(Groups.VILLAGERS)
	remove_from_group(Groups.TRADE_CARAVANS)
	var what := _cargo_text()
	_debug("destroyed at %s (%s%s)" % [str(current_tile()), trip_name(), ", returning" if returning else ""])
	_log_owner(EventLog.Level.IMPORTANT, "%s destroyed by %s%s" % [label().capitalize(), game.who(source), (": %s left as salvage" % what) if what != "" else ""])
	if trip == Trip.ORDER and buyer != null and loaded():
		_lose_order("was lost on the road")
	drop_salvage(game, current_tile(), market, cargo, trip == Trip.INCOMING, item, item_price)
	cargo = {}
	item = &""
	float_text("Caravan lost", UiTheme.ALARM)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.5)
	tw.tween_callback(queue_free)


## A thief takes the whole cargo (and the buyer of an order gets their gold
## back); the empty cart drives home unharmed. Returns what the thief carries
## off, or null with nothing to take.
func rob(thief: Enemy) -> Haul:
	if dead or not loaded():
		return null
	var taken := Haul.new()
	taken.goods = cargo.duplicate()
	taken.market_id = market.nid if is_instance_valid(market) else 0
	taken.guild = trip == Trip.INCOMING
	taken.item = item
	taken.price = item_price
	_log_owner(EventLog.Level.IMPORTANT, "%s robbed %s of %s" % [thief.label().capitalize(), label(), _cargo_text()])
	_debug("robbed at %s by %s (%s%s)" % [str(current_tile()), thief.label(), trip_name(), ", returning" if returning else ""])
	if trip == Trip.ORDER and buyer != null:
		_lose_order("was stolen on the road")
	cargo = {}
	item = &""
	float_text("Robbed!", UiTheme.ALARM)
	_head_back()
	return taken


## The buyer of this order won't get it: their gold back (and an item's
## reserved armoury slot free).
func _lose_order(how: String) -> void:
	if item != &"":
		Market.refund_item_order(buyer, escrow, item, "it %s" % how)
	elif escrow > 0:
		buyer.economy.refund_cost(Cost.make(escrow), "trade")
		buyer.events.info("Your order from %s %s: %d gold back" % [village.village_name, how, escrow])
	escrow = 0


## The cargo where `at` is (or the nearest free tile): a sack anyone of the
## market's village can carry back to it (GatherJob). Nothing for an empty
## cargo. `item`: an item or relic instead of goods, with its asking `price`.
static func drop_salvage(p_game: Game, at: Vector2i, p_market: Market, goods: Dictionary, guild: bool, p_item := &"", price := -1) -> void:
	if (goods.is_empty() and p_item == &"") or not is_instance_valid(p_market):
		return
	var s := {"goods": goods.duplicate(), "market": p_market.nid, "merchants": guild, "wave": p_game.waves.wave}
	if p_item != &"":
		s["item"] = String(p_item)
		s["price"] = price
	var t := _free_tile(p_game, at)
	if t == Vector2i(-1, -1):
		p_market.village.events.debug("salvage of %s at %s lost: no free tile near it" % [salvage_text(s), str(at)])
		return
	p_game.world.add_dropped_loot(t, {"salvage": s})
	p_market.village.events.debug("salvage of %s (%s) dropped at %s for %s, wave %d" % [salvage_text(s), "the guild's goods" if guild else "ours", str(t), p_market.label(), p_game.waves.wave])


## What salvage `s` holds, for the log: "40 food" or "the longsword".
static func salvage_text(s: Dictionary) -> String:
	return load_text(s.get("goods", {}), str(s.get("item", "")))


## A load for the log: "40 food" or "the longsword" (`p_item`, if it has one).
static func load_text(goods: Dictionary, p_item: StringName) -> String:
	if p_item != &"":
		return "the %s" % Market.item_name(p_item)
	return Market._goods_text(goods)


static func _free_tile(p_game: Game, at: Vector2i) -> Vector2i:
	for r in 4:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := at + Vector2i(dx, dy)
				if p_game.map.in_bounds(t) and p_game.map.buildings.get(t) == null and p_game.world.pathing.is_walkable(t):
					return t
	return Vector2i(-1, -1)


# --- the road --------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if game.is_client:
		net_follow(delta)
		return
	if dead:
		return
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		if not returning and loaded() and village != null:
			var to := mini(path_index + MarketData.instance().look_ahead, path.size())
			var at := first_block(game, village, path, path_index, to, trip == Trip.INCOMING)
			if at >= 0:
				_debug("enemy near waypoint %d %s (it is at %d of %d, at %s): turns back" % [at, str(Vector2i(path[at].round())), path_index, path.size(), str(current_tile())])
				_log_owner(EventLog.Level.INFO, "%s turns back: enemies on the road" % label().capitalize())
				float_text("Enemies ahead!", UiTheme.THREAT)
				_head_back()
	if step_path(delta):
		_arrive()


## Index of the first waypoint of `p` (from `from` up to `to`) that an enemy
## `v` can see is within MarketData.blocked_radius of, or -1. Camp guards and
## faded ghosts don't count, nor, for `v`'s own carts (not `guild`), enemies
## that don't notice them (Camouflaged carts).
static func first_block(p_game: Game, v: Village, p: PackedVector2Array, from: int, to: int, guild := false) -> int:
	var r := MarketData.instance().blocked_radius
	var foes: Array[Vector2] = []
	for node in p_game.get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or not e.scary() or e.behavior is CampBehavior:
			continue
		if v != null and not p_game.fog.is_watched_by(v.id, e.current_tile()):
			continue
		if v != null and not guild and not v.caravans_noticed_by(e.kind):
			continue
		foes.append(e.grid_pos)
	if foes.is_empty():
		return -1
	for i in range(from, mini(to, p.size())):
		for f in foes:
			if f.distance_to(p[i]) <= r:
				return i
	return -1


func _head_back() -> void:
	returning = true
	var home := origin
	if trip != Trip.INCOMING and is_instance_valid(market):
		home = market.work_tile()
	var p := game.world.pathing.find_path(current_tile(), home)
	if not p.is_empty():
		p[0] = grid_pos
	follow(p)
	_debug("heads back from %s to %s with %s (%d waypoints)" % [str(current_tile()), str(home), _cargo_text() if not cargo.is_empty() else "nothing", p.size()])


func _arrive() -> void:
	if returning:
		_home()
		return
	match trip:
		Trip.OUTGOING:
			var value := Market.edge_value(cargo) if item == &"" else floori(Market.guild_value(item))
			var rate := market.tax() if is_instance_valid(market) else MarketData.instance().level(1).tax
			var gold := floori(value * (1.0 - rate))
			village.economy.add("gold", gold, "trade")
			game.stats.count(village, "trade.sold")
			game.stats.count(village, "trade.tax", value - gold)
			if item != &"":
				game.stats.count(village, "trade.items_sold")
			if is_instance_valid(market):
				market.sold += 1
			village.events.info("Trade caravan sold %s to the guild: +%d gold (guild tax %d)" % [_cargo_text(), gold, value - gold])
			_debug("at the edge %s: %s worth %d gold, tax %d%%, paid %d" % [str(dest), _cargo_text(), value, roundi(rate * 100.0), gold])
			float_text("+%d {gold}" % gold, UiTheme.GOLD)
			village.sound("coin")
		Trip.ORDER:
			for good in cargo:
				buyer.economy.add(good, int(cargo[good]), "trade")
			if item != &"":
				buyer.armoury.release()
				Market._put_in(buyer, item)
				game.stats.count(village, "trade.items_sold")
			if escrow > 0:
				village.economy.add("gold", escrow, "trade")
			game.stats.count(village, "trade.sold")
			if is_instance_valid(market):
				market.sold += 1
			buyer.events.info("Trade caravan from %s arrived: +%s" % [village.village_name, _cargo_text()])
			village.events.info("Your trade caravan reached %s: +%d gold" % [buyer.village_name, escrow])
			_debug("delivered %s to %s at %s for %d gold" % [_cargo_text(), buyer.village_name, str(dest), escrow])
			float_text("+%d {gold}" % escrow, UiTheme.GOLD)
			escrow = 0
			buyer.sound("coin")
		Trip.INCOMING:
			if is_instance_valid(market) and market.working():
				for good in cargo:
					market.add_stock(good, float(cargo[good]))
				market.roll_items()  # (and new equipment on offer)
				_debug("brings %s to %s: stock now %d food, %d material" % [_cargo_text(), market.label(), int(market.stock("food")), int(market.stock("materials"))])
			else:
				_debug("reaches %s, which isn't working: %s lost" % [market_name(), _cargo_text()])
			_vanish()
			return
	cargo = {}
	item = &""
	_head_back()


## Back where it set off: a cart turned back unloads into the market again
## (an order goes back on the book; a load for the edge tops up the load
## being packed to one full load, the rest goes back on the for-sale pile,
## so no caravan ever leaves with more than MarketData.caravan_load; an item goes back
## on sale, sold as it was), then it is gone. A market torn down meanwhile:
## an order's gold back to its buyer, goods into the village, an item into
## the armoury (docs/market-design.md §5).
func _home() -> void:
	if trip == Trip.INCOMING:
		_debug("back at the map edge %s with %s: the guild comes again later" % [str(origin), _cargo_text()])
	elif not loaded():
		_debug("home at %s empty" % market_name())
	elif not is_instance_valid(market):
		_home_to_nothing()
	elif item != &"":
		var again := {"u": game.next_id("item sale"), "id": String(item), "price": item_price, "wait": -1.0, "guild": trip == Trip.OUTGOING,
			"buyer": buyer.id if trip == Trip.ORDER and buyer != null else -1, "gold": escrow, "packed": MarketData.instance().item_pack_time}
		market.sales.push_front(again)
		_debug("home at %s with %s: it waits to go again" % [market_name(), _cargo_text()])
	elif trip == Trip.ORDER and buyer != null:
		for good in cargo:
			market.orders.push_front({"buyer": buyer.id, "good": good, "amount": int(cargo[good]), "gold": escrow, "packed": float(cargo[good])})
		_debug("home at %s with %s: the order for %s is back on the book" % [market_name(), _cargo_text(), buyer.village_name])
	else:
		var to_load := {}
		var to_pile := {}
		for good in cargo:
			var n := mini(int(cargo[good]), maxi(MarketData.instance().caravan_load - market.packed_total(), 0))
			market.packed[good] = int(market.packed.get(good, 0)) + n
			market.pile[good] = int(market.pile.get(good, 0)) + int(cargo[good]) - n
			to_load[good] = n
			to_pile[good] = int(cargo[good]) - n
		_debug("home at %s: %s back into the load (now %d / %d), %s back on the pile" % [market_name(), Market._goods_text(to_load), market.packed_total(), MarketData.instance().caravan_load, Market._goods_text(to_pile)])
	cargo = {}
	item = &""
	_vanish()


## Home to a market that is gone: nothing is lost.
func _home_to_nothing() -> void:
	_debug("home with %s, but the market is gone: back to the village" % _cargo_text())
	if trip == Trip.ORDER and buyer != null:
		_lose_order("can't come: the seller's market is gone")
	if village == null:
		return
	village.economy.refund_cost(Cost.from_dict(cargo), "trade")
	if item != &"":
		Market._put_in(village, item)
	village.events.info("%s came home to no market: %s back to the village" % [label().capitalize(), _cargo_text()])


func _vanish() -> void:
	dead = true
	set_process(false)
	remove_from_group(Groups.VILLAGERS)
	remove_from_group(Groups.TRADE_CARAVANS)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.4)
	tw.tween_callback(queue_free)


## A debug line for the owner's log (an incoming cart's: the market's village;
## an order's: the buyer's too), named "trade caravan N" so a grep finds its trip.
func _debug(text: String) -> void:
	_log_owner(EventLog.Level.DEBUG, "%s: %s" % [label(), text])


func _log_owner(level: EventLog.Level, text: String) -> void:
	if village != null:
		village.events.add(level, text)
	if trip == Trip.ORDER and buyer != null:
		buyer.events.add(level, text)


func _cargo_text() -> String:
	return load_text(cargo, item)


func sight_radius() -> float:
	return 0.0 if dead or trip == Trip.INCOMING else Config.UNIT_SIGHT


func sight_center() -> Vector2:
	return grid_pos


func _draw() -> void:
	if dead or hp >= max_hp:
		return
	_draw_hp_bar(30.0, -44.0, 4.0, hp / max_hp, Color("3a2a10"), Color("8fd05a"))


## A robbed caravan's load, as the thief carries it (ThiefBehavior.loot_cargo).
class Haul:
	extends RefCounted
	## {good: amount}, like `cargo`.
	var goods: Dictionary = {}
	## The entity id of the market it came from or was bound for (0: that market is gone).
	var market_id := 0
	## The guild's goods, not a village's.
	var guild := false
	## An item or relic instead of goods, and its asking price (see `item_price`).
	var item := &""
	var price := -1

	## For the log, like salvage_text.
	func text() -> String:
		return TradeCaravan.load_text(goods, item)
