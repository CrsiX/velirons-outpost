class_name Commands
extends Node
## Every player action goes through here as a command: a type plus plain
## arguments (numbers, strings, Vector2i; buildings and military units by
## their id, see Game.register). A command is checked first (does the village
## own what it names? is the action allowed right now?) and then applied
## through that village's systems. The result says whether it worked:
## {"ok": true, ...} or {"ok": false, "error": "why"}. A command that makes a
## building, a unit, a villager or a caravan gives its id (Game.entity) as "id".
##
## Single player applies commands at once. In co-op a client sends the
## same dictionaries to the host, which applies them for the client's village
## (docs/multiplayer-design.md §8.3), so nothing in `args` may be an object.

## Emitted after every command, applied or refused (then `args` may hold anything).
signal applied(village: Village, type: String, args: Dictionary, result: Dictionary)

## What kind of order a command is, so a rule can lock whole kinds at once
## and allow-list the rest (scenario 7's trust): a new command declares its
## category, and a new category is refused by such a rule until it lists it.
## BUILD puts up something new; WORK gives the villagers labour (mending,
## rebuilding, upgrading, tearing down, restoring, recruiting, retiring,
## assigning or unassigning them); CALL_OFF stops building work; ARMY orders
## soldiers, posts and towers' aim; TRADE buys, sells and sends goods;
## RESEARCH is the town hall's; HERO orders the hero; GAME is the waves, speed
## and debug.
enum Category { BUILD, WORK, CALL_OFF, ARMY, TRADE, RESEARCH, HERO, GAME }

## Every command type and its Category.
const CATEGORIES: Dictionary[String, Category] = {
	"place_building": Category.BUILD,
	"cancel_site": Category.CALL_OFF,
	"tear_down": Category.WORK,
	"stop_tear_down": Category.CALL_OFF,
	"rebuild_hut": Category.WORK,
	"rebuild_all_huts": Category.WORK,
	"upgrade_tower": Category.WORK,
	"repair": Category.WORK,
	"repair_all": Category.WORK,
	"research": Category.RESEARCH,
	"cancel_research": Category.RESEARCH,
	"set_targeting": Category.ARMY,
	"recruit_villager": Category.WORK,
	"retire_villager": Category.WORK,
	"assign_worker": Category.WORK,
	"unassign_worker": Category.WORK,
	"recruit_unit": Category.ARMY,
	"upgrade_unit": Category.ARMY,
	"station_unit": Category.ARMY,
	"withdraw_unit": Category.ARMY,
	"move_unit": Category.ARMY,
	"swap_units": Category.ARMY,
	"emergency_buy": Category.TRADE,
	"trade": Category.TRADE,
	"market_buy": Category.TRADE,
	"market_buy_item": Category.TRADE,
	"market_sell": Category.TRADE,
	"market_take_back": Category.TRADE,
	"market_sell_item": Category.TRADE,
	"market_take_back_item": Category.TRADE,
	"market_buy_sale": Category.TRADE,
	"post_demand": Category.TRADE,
	"hero_mode": Category.HERO,
	"hero_level_up": Category.HERO,
	"equip": Category.HERO,
	"unequip": Category.HERO,
	"call_wave": Category.GAME,
	"set_speed": Category.GAME,
	"send_caravan": Category.TRADE,
	"send_unit": Category.ARMY,
	"hero_support": Category.HERO,
	"attack_camp": Category.HERO,
	"restore_ruin": Category.WORK,
	"assign_miner": Category.WORK,
	"unassign_miner": Category.WORK,
	"debug": Category.GAME,
}

## The arguments each command takes and their types, checked before anything
## else looks at them (args_error), as a co-op client may send anything. An
## argument may be missing: the handler then names nothing and refuses. A
## number (TYPE_INT) may come as a finite float, an id (TYPE_STRING) as a
## StringName; nothing takes a list or a dictionary.
const ARGS: Dictionary[String, Dictionary] = {
	"place_building": {"kind": TYPE_STRING, "tile": TYPE_VECTOR2I},
	"cancel_site": {"building": TYPE_INT},
	"tear_down": {"building": TYPE_INT},
	"stop_tear_down": {"building": TYPE_INT},
	"rebuild_hut": {"building": TYPE_INT},
	"rebuild_all_huts": {},
	"upgrade_tower": {"building": TYPE_INT},
	"repair": {"building": TYPE_INT},
	"repair_all": {},
	"research": {"id": TYPE_STRING},
	"cancel_research": {},
	"set_targeting": {"building": TYPE_INT, "mode": TYPE_STRING},
	"recruit_villager": {"role": TYPE_STRING},
	"retire_villager": {"civilian": TYPE_INT},
	"assign_worker": {"building": TYPE_INT},
	"unassign_worker": {"building": TYPE_INT},
	"recruit_unit": {"kind": TYPE_STRING},
	"upgrade_unit": {"unit": TYPE_INT, "to": TYPE_STRING},
	"station_unit": {"unit": TYPE_INT, "post": TYPE_INT},
	"withdraw_unit": {"unit": TYPE_INT},
	"move_unit": {"unit": TYPE_INT, "post": TYPE_INT},
	"swap_units": {"unit": TYPE_INT, "other": TYPE_INT},
	"emergency_buy": {"good": TYPE_STRING, "bundles": TYPE_INT},
	"trade": {"building": TYPE_INT, "good": TYPE_STRING},
	"market_buy": {"building": TYPE_INT, "good": TYPE_STRING},
	"market_buy_item": {"building": TYPE_INT, "item": TYPE_STRING},
	"market_sell": {"building": TYPE_INT, "good": TYPE_STRING, "amount": TYPE_INT},
	"market_take_back": {"building": TYPE_INT, "good": TYPE_STRING, "amount": TYPE_INT},
	"market_sell_item": {"building": TYPE_INT, "item": TYPE_STRING, "price": TYPE_INT},
	"market_take_back_item": {"building": TYPE_INT, "sale": TYPE_INT},
	"market_buy_sale": {"building": TYPE_INT, "seller": TYPE_INT, "sale": TYPE_INT},
	"post_demand": {"good": TYPE_STRING, "amount": TYPE_INT},
	"hero_mode": {"mode": TYPE_INT},
	"hero_level_up": {},
	"equip": {"item": TYPE_STRING},
	"unequip": {"slot": TYPE_INT},
	"call_wave": {},
	"set_speed": {"index": TYPE_INT},
	# The amounts: one for each of Economy.RESOURCES.
	"send_caravan": {"target": TYPE_INT, "gold": TYPE_INT, "food": TYPE_INT, "materials": TYPE_INT},
	"send_unit": {"unit": TYPE_INT, "target": TYPE_INT},
	"hero_support": {"target": TYPE_INT},
	"attack_camp": {"camp": TYPE_INT},
	"restore_ruin": {"ruin": TYPE_INT},
	"assign_miner": {"mine": TYPE_INT},
	"unassign_miner": {"mine": TYPE_INT},
	"debug": {"what": TYPE_STRING, "kind": TYPE_STRING},
}

const CARAVAN_SCRIPT := preload("res://scripts/units/caravan.gd")

var game: Game
## The method that carries out each command type, "_" + type: it takes the
## village and the arguments and gives the result. Named here as methods, not
## as strings, so a misspelt or removed method is a parse error. Read-only.
var handlers: Dictionary[String, Callable] = {
	"place_building": _place_building,
	"cancel_site": _cancel_site,
	"tear_down": _tear_down,
	"stop_tear_down": _stop_tear_down,
	"rebuild_hut": _rebuild_hut,
	"rebuild_all_huts": _rebuild_all_huts,
	"upgrade_tower": _upgrade_tower,
	"repair": _repair,
	"repair_all": _repair_all,
	"research": _research,
	"cancel_research": _cancel_research,
	"set_targeting": _set_targeting,
	"recruit_villager": _recruit_villager,
	"retire_villager": _retire_villager,
	"assign_worker": _assign_worker,
	"unassign_worker": _unassign_worker,
	"recruit_unit": _recruit_unit,
	"upgrade_unit": _upgrade_unit,
	"station_unit": _station_unit,
	"withdraw_unit": _withdraw_unit,
	"move_unit": _move_unit,
	"swap_units": _swap_units,
	"emergency_buy": _emergency_buy,
	"trade": _trade,
	"market_buy": _market_buy,
	"market_buy_item": _market_buy_item,
	"market_sell": _market_sell,
	"market_take_back": _market_take_back,
	"market_sell_item": _market_sell_item,
	"market_take_back_item": _market_take_back_item,
	"market_buy_sale": _market_buy_sale,
	"post_demand": _post_demand,
	"hero_mode": _hero_mode,
	"hero_level_up": _hero_level_up,
	"equip": _equip,
	"unequip": _unequip,
	"call_wave": _call_wave,
	"set_speed": _set_speed,
	"send_caravan": _send_caravan,
	"send_unit": _send_unit,
	"hero_support": _hero_support,
	"attack_camp": _attack_camp,
	"restore_ruin": _restore_ruin,
	"assign_miner": _assign_miner,
	"unassign_miner": _unassign_miner,
	"debug": _debug,
}


func setup(p_game: Game) -> void:
	game = p_game


## Checks and applies one command for `village`.
func submit(village: Village, type: String, args: Dictionary = {}) -> Dictionary:
	var err := _submit_error(type, args)
	var result: Dictionary = fail(err) if err != "" else handlers[type].call(village, args)
	applied.emit(village, type, args, result)
	return result


## Why no village may give this command now, before its handler looks at it, or "".
func _submit_error(type: String, args: Dictionary) -> String:
	if not CATEGORIES.has(type):
		return "Unknown command '%s'" % type
	var err := args_error(type, args)
	if err != "":
		return err
	if game.game_over and type != "set_speed":
		return "The game is over"
	if game.scenario:
		err = game.scenario.command_error(type, args)
		if err != "":
			return err
	var fixed := _fixed_unit(type, args)
	if fixed != null:
		return "The %s takes no orders" % fixed.display_name().to_lower()
	return ""


## The Category of a known command `type` (Commands.CATEGORIES).
static func category(type: String) -> Category:
	return CATEGORIES[type]


## Why `args` can't be a known command `type`'s (ARGS), or "": one of the
## wrong type, or one it doesn't take.
static func args_error(type: String, args: Dictionary) -> String:
	var takes: Dictionary = ARGS.get(type, {})
	for key: Variant in args:
		if not takes.has(key) or not _fits(args[key], takes[key]):
			return "Can't read that order's %s" % str(key)
	return ""


static func _fits(value: Variant, type: Variant.Type) -> bool:
	match type:
		TYPE_INT:
			return value is int or (value is float and is_finite(value))
		TYPE_STRING:
			return value is String or value is StringName
	return typeof(value) == type


## A unit that takes no orders (MilitaryUnit.fixed: a grove's druid) that
## a unit command of `type` names, or null.
func _fixed_unit(type: String, args: Dictionary) -> MilitaryUnit:
	if not type in ["upgrade_unit", "station_unit", "withdraw_unit", "move_unit", "swap_units", "send_unit"]:
		return null
	for key in ["unit", "other"]:
		var u := game.entity(int(args.get(key, 0))) as MilitaryUnit
		if u != null and u.fixed():
			return u
	return null


static func ok(extra: Dictionary = {}) -> Dictionary:
	var r := {"ok": true}
	r.merge(extra)
	return r


static func fail(error: String) -> Dictionary:
	return {"ok": false, "error": error}


# --- argument lookup: entities by id, and they must belong to the village ---------

func _building(village: Village, args: Dictionary, key: String = "building") -> Building:
	var b := game.entity(int(args.get(key, 0))) as Building
	return b if b != null and b.village == village else null


func _unit(village: Village, args: Dictionary, key: String = "unit") -> MilitaryUnit:
	var u := game.entity(int(args.get(key, 0))) as MilitaryUnit
	return u if u != null and u.village == village else null


# --- map objects (docs/world-design.md §9) ---------------------------------------------

func _attack_camp(v: Village, a: Dictionary) -> Dictionary:
	var camp := game.entity(int(a.get("camp", 0))) as MonsterCamp
	if camp == null or not camp.attackable():
		return fail("There's nothing to attack there")
	if not camp.is_found_by(v):
		return fail("You haven't found that camp")
	if v.hero.dead:
		return fail("The hero is down")
	v.hero.attack_camp(camp)
	return ok()


func _restore_ruin(v: Village, a: Dictionary) -> Dictionary:
	var ruin := game.entity(int(a.get("ruin", 0))) as RuinedTower
	if ruin == null or ruin.village != v:
		return fail("That isn't your ruin")
	var cost := RuinedTower.restore_cost(ruin.building())
	if not v.economy.can_afford_cost(cost):
		return fail("Not enough building material")
	var site := v.construction.restore_ruin(ruin, cost)
	return ok({"id": site.nid}) if site else fail("Can't restore it now")


func _assign_miner(v: Village, a: Dictionary) -> Dictionary:
	var mine := game.entity(int(a.get("mine", 0))) as Mine
	if mine == null:
		return fail("That isn't a mine")
	if not mine.is_found_by(v):
		return fail("You haven't found that mine")
	if not game.is_unlocked(CivilianData.MINER):
		return fail("Nobody knows how to work a mine yet")
	if not mine.is_free():
		return fail("That mine is taken")
	var idle := v.population.free_workers(CivilianData.MINER)
	if idle.is_empty():
		return fail("No idle miner")
	idle[0].assign(mine)
	return ok()


func _unassign_miner(v: Village, a: Dictionary) -> Dictionary:
	var mine := game.entity(int(a.get("mine", 0))) as Mine
	if mine == null or mine.is_free() or mine.worker.village != v:
		return fail("None of your miners works there")
	mine.worker.unassign()
	return ok()


# --- buildings -----------------------------------------------------------------------

func _place_building(v: Village, a: Dictionary) -> Dictionary:
	var kind := StringName(str(a.get("kind", "")))
	var data := BuildingData.find(kind)
	if data == null or not data.buyable or not game.allows_building(kind):
		return fail("Can't build that")
	var tile: Vector2i = a.get("tile", Vector2i(-1, -1))
	var err := v.construction.placement_error(kind, tile)
	if err != "":
		return fail(err)
	var b := v.construction.place(kind, tile)
	return ok({"id": b.nid}) if b else fail("Can't build here")


## Buys a lot of `good` at the merchant's stall (Stall.buy).
func _trade(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Stall):
		return fail("That isn't your stall")
	var good := str(a.get("good", ""))
	var err := (b as Stall).buy_error(good)
	if err != "":
		return fail(err)
	return ok({"amount": (b as Stall).buy(good)})


## Buys a lot of `good` at the village's marketplace (Market.buy): from
## another player's pile first, else the guild's stock.
func _market_buy(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var good := str(a.get("good", ""))
	var err := (b as Market).buy_error(good)
	if err != "":
		return fail(err)
	return ok({"amount": (b as Market).buy(good)})


## Buys item `item` off the marketplace's equipment offer (Market.buy_item).
func _market_buy_item(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var id := StringName(str(a.get("item", "")))
	var err := (b as Market).item_buy_error(id)
	if err != "":
		return fail(err)
	(b as Market).buy_item(id)
	return ok()


## Puts `amount` of `good` up for sale at the marketplace (Market.put_up).
func _market_sell(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var good := str(a.get("good", ""))
	var amount := int(a.get("amount", 0))
	var err := (b as Market).sell_error(good, amount)
	if err != "":
		return fail(err)
	(b as Market).put_up(good, amount)
	return ok()


## Takes up to `amount` of `good` back from the for-sale pile.
func _market_take_back(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var good := str(a.get("good", ""))
	var amount := int(a.get("amount", 0))
	var err := (b as Market).take_back_error(good, amount)
	if err != "":
		return fail(err)
	return ok({"amount": (b as Market).take_back(good, amount)})


## Sells item or relic `item` from the armoury (Market.sell_item): at
## `price` in co-op (0 or more), to the guild (-1) where nobody else can buy.
func _market_sell_item(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var id := StringName(str(a.get("item", "")))
	var price := int(a.get("price", -1))
	var err := (b as Market).sell_item_error(id, price)
	if err != "":
		return fail(err)
	return ok({"sale": (b as Market).sell_item(id, price)})


## Takes item sale `sale` back into the armoury while nobody bought it.
func _market_take_back_item(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var err := (b as Market).take_back_item_error(int(a.get("sale", 0)))
	if err != "":
		return fail(err)
	(b as Market).take_back_item(int(a.get("sale", 0)))
	return ok()


## Buys another player's item sale `sale` at their market `seller` (an id),
## through our own marketplace `building` (Market.buy_sale).
func _market_buy_sale(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if not (b is Market):
		return fail("That isn't your marketplace")
	var seller := int(a.get("seller", 0))
	var err := (b as Market).buy_sale_error(seller, int(a.get("sale", 0)))
	if err != "":
		return fail(err)
	(b as Market).buy_sale(seller, int(a.get("sale", 0)))
	return ok()


## A demand ("wants to buy 100 food"): an Info line in every player's log
## (docs/market-design.md §7). Only in co-op.
func _post_demand(v: Village, a: Dictionary) -> Dictionary:
	var good := str(a.get("good", ""))
	var amount := int(a.get("amount", 0))
	if game.villages.size() < 2:
		return fail("Only with other villages")
	if MarketData.instance().good_of(good) == null or amount <= 0:
		return fail("Nothing like that to ask for")
	if game.clock - v.demand_at < MarketData.instance().demand_cooldown:
		return ok()  # (asked a moment ago: nothing more, and nothing shown)
	v.demand_at = game.clock
	for other in game.villages:
		other.events.info("%s wants to buy %d %s" % [v.village_name, amount, "building material" if good == "materials" else good])
	return ok()


func _cancel_site(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if b == null:
		return fail("Nothing to cancel")
	var err := v.construction.cancel_error(b)
	if err != "":
		return fail(err)
	v.construction.cancel(b)
	return ok()


func _tear_down(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if b == null or not b.can_tear_down():
		return fail("That can't be torn down")
	return ok() if v.construction.order_tear_down(b) else fail("Can't tear that down now")


func _stop_tear_down(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if b == null or not b.tearing_down:
		return fail("Nothing is being torn down there")
	v.construction.stop_tear_down(b)
	return ok()


func _rebuild_hut(v: Village, a: Dictionary) -> Dictionary:
	var h := _building(v, a) as Hut
	if h == null:
		return fail("That isn't your hut")
	var err := v.construction.rebuild_error(h)
	if err != "":
		return fail(err)
	v.construction.order_rebuild(h)
	return ok()


func _rebuild_all_huts(v: Village, _a: Dictionary) -> Dictionary:
	if v.construction.ruined_huts().is_empty():
		return fail("No destroyed huts")
	var n := v.construction.rebuild_all_huts()
	if n == 0:
		return fail("Not enough building material")
	return ok({"queued": n, "left": v.construction.ruined_huts().size()})


## Any building that levels up (Building.is_upgradable), not only towers. The
## refusals say why: the U key and the market dialog toast them (the info
## panels' Upgrade buttons are disabled while it can't be afforded and
## ignore the result).
func _upgrade_tower(v: Village, a: Dictionary) -> Dictionary:
	var t := _building(v, a)
	if t == null or not t.is_upgradable():
		return fail("That isn't your tower")
	if t.level >= t.max_level():
		return fail("Already at its highest level")
	if t.upgrading:
		return fail("Upgrade already ordered")
	if not t.can_upgrade():
		return fail("Can't upgrade that now")
	var cost: Cost = t.upgrade_cost()
	if not v.economy.can_afford_cost(cost):
		return fail("Not enough for the upgrade (%s)" % cost.text())
	return ok() if v.construction.order_upgrade(t) else fail("Can't upgrade that now")


func _repair(v: Village, a: Dictionary) -> Dictionary:
	var b := _building(v, a)
	if b == null:
		return fail("That isn't yours")
	if b is Hut:
		return fail("Huts are rebuilt, not repaired")
	if b is Warehouse:
		return fail("The warehouse can't be repaired")
	if not b.can_repair():
		return fail("Nothing to repair there now")
	if not v.economy.can_afford_cost(b.repair_cost()):
		return fail("Not enough building material")
	return ok() if v.construction.order_repair(b) else fail("Can't repair that now")


## Every damaged building and destroyed hut, the most urgent first, as far as
## the building material goes (Construction.repair_all).
func _repair_all(v: Village, _a: Dictionary) -> Dictionary:
	if v.construction.repair_jobs().is_empty():
		return fail("Nothing to repair")
	var done := v.construction.repair_all()
	if done.x == 0:
		return fail("Not enough building material")
	return ok({"queued": done.x, "left": done.y})


# --- advancements (docs/advancements-design.md) ----------------------------------------

## Starts researching advancement `id` at the town hall.
func _research(v: Village, a: Dictionary) -> Dictionary:
	var id := StringName(str(a.get("id", "")))
	var why := v.research.error(id)
	if why != "":
		return fail(why)
	return ok() if v.research.start(id) else fail("Can't research that now")


func _cancel_research(v: Village, _a: Dictionary) -> Dictionary:
	if v.research.current == "":
		return fail("Nothing is being researched")
	v.research.cancel()
	return ok()


## A tower's targeting switch (Manual targeting): `mode` one of Config.TARGETING_MANUAL.
func _set_targeting(v: Village, a: Dictionary) -> Dictionary:
	var t := _building(v, a) as Tower
	if t == null:
		return fail("That isn't your tower")
	if v.targeting() != "manual":
		return fail("Needs the Manual targeting advancement")
	var mode := str(a.get("mode", ""))
	if not Config.TARGETING_MANUAL.has(mode):
		return fail("No such targeting")
	t.targeting = mode
	v.events.debug("%s targets: %s" % [t.label(), Config.TARGETING_NAMES[mode]])
	return ok()


# --- villagers -------------------------------------------------------------------------

func _recruit_villager(v: Village, a: Dictionary) -> Dictionary:
	var role := StringName(str(a.get("role", "")))
	if not CivilianData.exists(role):
		return fail("Unknown villager")
	var err := v.population.recruit_error(role)
	if err != "":
		return fail(err)
	var civ := v.population.recruit(role)
	return ok({"id": civ.nid}) if civ else fail("Can't recruit now")


## {"civilian": nid}: the villager leaves for good and its hut is free again.
func _retire_villager(v: Village, a: Dictionary) -> Dictionary:
	var c := game.entity(int(a.get("civilian", 0))) as Civilian
	if c == null or c.village != v:
		return fail("That isn't your villager")
	var err := v.population.retire_error(c)
	if err != "":
		return fail(err)
	v.population.retire(c)
	return ok()


func _assign_worker(v: Village, a: Dictionary) -> Dictionary:
	var w := _building(v, a) as Workplace
	if w == null:
		return fail("That isn't your workplace")
	return ok() if v.population.assign_worker(w) else fail("Nobody free to work there")


func _unassign_worker(v: Village, a: Dictionary) -> Dictionary:
	var w := _building(v, a) as Workplace
	if w == null or w.worker == null:
		return fail("Nobody works there")
	v.population.unassign_worker(w)
	return ok()


# --- army ----------------------------------------------------------------------------

func _recruit_unit(v: Village, a: Dictionary) -> Dictionary:
	var kind := StringName(str(a.get("kind", "")))
	if not MilitaryData.exists(kind):
		return fail("Unknown unit")
	var err := v.army.recruit_error(kind)
	if err != "":
		return fail(err)
	return ok({"id": v.army.recruit(kind).nid})


func _upgrade_unit(v: Village, a: Dictionary) -> Dictionary:
	var u := _unit(v, a)
	if u == null:
		return fail("That isn't your unit")
	if u.state == MilitaryUnit.State.TRAVELLING:
		return fail("It's on its way to another village")
	var to := StringName(str(a.get("to", "")))
	if to != &"" and not MilitaryData.exists(to):
		return fail("It can't become that")
	var err := v.army.upgrade_error(u, to)
	if err != "":
		return fail(err)
	v.army.upgrade(u, to)
	return ok()


func _station_unit(v: Village, a: Dictionary) -> Dictionary:
	var u := _unit(v, a)
	var p := game.entity(int(a.get("post", 0))) as MilitaryPost
	if u == null:
		return fail("That isn't your unit")
	var err := v.army.station_error(u, p)
	if err != "":
		return fail(err)
	v.army.station(u, p)
	return ok()


func _withdraw_unit(v: Village, a: Dictionary) -> Dictionary:
	var u := _unit(v, a)
	if u == null:
		return fail("That isn't your unit")
	if u.state != MilitaryUnit.State.STATIONED and u.state != MilitaryUnit.State.MARCHING:
		return fail("It isn't on duty")
	v.army.unstation(u)
	return ok()


func _move_unit(v: Village, a: Dictionary) -> Dictionary:
	var u := _unit(v, a)
	var p := game.entity(int(a.get("post", 0))) as MilitaryPost
	if u == null:
		return fail("That isn't your unit")
	var err := v.army.transfer_error(u, p)
	if err != "":
		return fail(err)
	v.army.transfer(u, p)
	return ok()


func _swap_units(v: Village, a: Dictionary) -> Dictionary:
	var u := _unit(v, a)
	var o := _unit(v, a, "other")
	if u == null or o == null:
		return fail("That isn't your unit")
	var err := v.army.swap_error(u, o)
	if err != "":
		return fail(err)
	v.army.swap(u, o)
	return ok()


# --- other ---------------------------------------------------------------------------

## Emergency trading: {"good": "food" | "materials", "bundles"}.
func _emergency_buy(v: Village, a: Dictionary) -> Dictionary:
	var good := str(a.get("good", ""))
	var n := int(a.get("bundles", 0))
	if good != "food" and good != "materials":
		return fail("Pick food or building material")
	if n < 1 or n > Config.EMERGENCY_TRADE_MAX_BUNDLES:
		return fail("Pick how much to buy")
	if not v.economy.emergency_buy(good, n):
		return fail("Not enough gold")
	var res := Economy.res_of(good)
	v.events.debug("emergency trading: %d %s for %d gold" % [Config.EMERGENCY_TRADE_AMOUNT[res] * n, "food" if good == "food" else "building material", Config.EMERGENCY_TRADE_GOLD[res] * n])
	return ok()


func _hero_level_up(v: Village, _a: Dictionary) -> Dictionary:
	var h := v.hero
	if h.level >= HeroData.instance().max_level - 1:
		return fail("The hero is at her highest level")
	if not h.can_level_up():
		return fail("Not enough XP (%d / %d)" % [h.xp, h.level_up_cost()])
	h.level_up()
	return ok({"level": h.level})


func _hero_mode(v: Village, a: Dictionary) -> Dictionary:
	var m := int(a.get("mode", -1))
	if m < 0 or m >= Hero.Mode.size():
		return fail("Unknown hero mode")
	if m == Hero.Mode.SUPPORT:
		if game.villages.size() < 2:
			return fail("There's no other village to support")
		if v.hero.support_target == null or v.hero.support_target == v:
			v.hero.set_support_target(_nearest_other(v))
	v.hero.set_mode(m)
	return ok()


## The hero puts on `item` (an item id, data/items/) from the armoury; what she wore
## in its slot goes back there (docs/items-design.md §3).
func _equip(v: Village, a: Dictionary) -> Dictionary:
	var id := StringName(str(a.get("item", "")))
	if not ItemData.ordinary(id):
		return fail("Unknown item")
	var err := v.hero.swap_error()
	if err != "":
		return fail(err)
	if not v.armoury.has(id):
		return fail("The armoury has no %s" % ItemData.find(id).display_name.to_lower())
	v.hero.equip(id)
	return ok()


## The hero takes off what she wears in `slot`: it goes to the armoury, she is
## back to the slot's default.
func _unequip(v: Village, a: Dictionary) -> Dictionary:
	var slot := int(a.get("slot", -1))
	if not slot in ItemData.Slot.values():
		return fail("Unknown slot")
	if not v.hero.equipped.has(slot):
		return fail("Nothing to take off")
	var err := v.hero.swap_error()
	if err != "":
		return fail(err)
	if v.armoury.full():
		return fail("The armoury is full (%d)" % v.armoury.cap())
	v.hero.unequip(slot as ItemData.Slot)
	return ok()


## Co-op: which village the hero supports (in Support mode).
func _hero_support(v: Village, a: Dictionary) -> Dictionary:
	var t := _other_village(v, a)
	if t == null:
		return fail("Pick another village")
	v.hero.set_support_target(t)
	return ok()


# --- co-op help ------------------------------------------------------------------------

func _other_village(v: Village, a: Dictionary, key: String = "target") -> Village:
	var id := int(a.get(key, -1))
	if id < 0 or id >= game.villages.size() or game.villages[id] == v:
		return null
	return game.villages[id]


func _nearest_other(v: Village) -> Village:
	var best: Village = null
	for o in game.villages:
		if o != v and (best == null or (best.fallen and not o.fallen) or (o.fallen == best.fallen and Vector2(o.center).distance_to(Vector2(v.center)) < Vector2(best.center).distance_to(Vector2(v.center)))):
			best = o
	return best


## Resources by caravan: paid now, delivered minus the help tax on arrival.
func _send_caravan(v: Village, a: Dictionary) -> Dictionary:
	var t := _other_village(v, a)
	if t == null:
		return fail("Pick another village")
	var cargo := {}
	for res in Economy.RESOURCES:
		var n := int(a.get(res, 0))
		if n < 0:
			return fail("Amounts can't be negative")
		if n > 0:
			cargo[res] = n
	if cargo.is_empty():
		return fail("Pick something to send")
	var price := Cost.from_dict(cargo)
	if not v.economy.can_afford_cost(price):
		return fail("You don't have that much")
	if game.world.pathing.find_path(v.center, t.center).is_empty():
		return fail("No road to that village")
	v.economy.spend_cost(price, "caravans")
	game.stats.count(v, "caravans_sent")
	for res in cargo:
		game.stats.count(v, "caravan_sent." + res, cargo[res])
	var c: Caravan = CARAVAN_SCRIPT.new()
	c.setup(game, v, t, cargo, Relics.help_tax(game))
	c.nid = game.register(c)
	game.world.objects.add_child(c)
	v.events.debug("send %s to %s: %s" % [c.label(), t.village_name, Cost.dict_text(cargo)])
	return ok({"id": c.nid})


## A reserve unit walks to another village and joins it there.
func _send_unit(v: Village, a: Dictionary) -> Dictionary:
	var u := _unit(v, a)
	var t := _other_village(v, a)
	if u == null:
		return fail("That isn't your unit")
	var err := v.army.send_error(u, t)
	if err != "":
		return fail(err)
	v.army.send(u, t)
	return ok()


func _call_wave(v: Village, _a: Dictionary) -> Dictionary:
	var err := game.waves.call_error()
	if err != "":
		return fail(err)
	game.waves.call_next(v)
	return ok()


## Game speed (0 = paused): only the host may set it (co-op); single player
## is its own host.
func _set_speed(v: Village, a: Dictionary) -> Dictionary:
	if v != game.host_village():
		return fail("The host sets the speed")
	var i := int(a.get("index", -1))
	if i < 0 or i >= Game.SPEEDS.size():
		return fail("Unknown speed")
	game.apply_speed(i)
	return ok()


## Debug builds only (OS.is_debug_build: a debug export or the editor; the
## host's build decides), from the settings dialog's Debug page. `what`: "gold",
## "food", "materials" (+DEBUG_AMOUNT), "xp" (the hero), "reveal" (the whole
## map explored, the fog of war stays), "unlock" (every locked unit and role),
## "spawn" (an enemy of `kind` at the edge, outside the waves' rules), "item"
## (equipment `kind` into the armoury; no item sources exist yet).
const DEBUG_AMOUNT := 1000


func _debug(v: Village, a: Dictionary) -> Dictionary:
	if not OS.is_debug_build():
		return fail("Debugging is off (a release build)")
	var what := str(a.get("what", ""))
	match what:
		"gold", "food", "materials":
			v.economy.add(what, DEBUG_AMOUNT)
		"xp":
			if v.hero == null:
				return fail("No hero")
			v.hero.add_xp(DEBUG_AMOUNT)
		"reveal":
			var all: Array[Vector2i] = []
			for i in game.map.size * game.map.size:
				all.append(Vector2i(i % game.map.size, i / game.map.size))
			game.fog.explore_tiles(all, v.id)
		"unlock":
			for key in Game.locked_kinds():
				game.unlock(key, v)
		"item":
			var id := StringName(str(a.get("kind", "")))
			if not game.items_enabled():
				return fail("There is no equipment here")
			if not ItemData.ordinary(id):
				return fail("Unknown item '%s'" % id)
			if not v.armoury.add(id):
				return fail("The armoury is full (%d)" % v.armoury.cap())
		"spawn":
			var kind := StringName(str(a.get("kind", "")))
			if not EnemyData.exists(kind) or EnemyData.find(kind).behavior == ArmBehavior:
				return fail("Unknown enemy '%s'" % kind)
			if kind == Wrathwoods.KIND:
				if game.wrathwoods.debug_wake(v) == null:
					return fail("No tree in sight")
			elif game.waves.debug_spawn(kind, v) == null:
				return fail("No spawn point" if EnemyData.find(kind).habitat != EnemyData.Habitat.WATER else "No water it can live in")
		_:
			return fail("Unknown debug action '%s'" % what)
	v.events.debug("debug: %s %s" % [what, str(a.get("kind", ""))])
	return ok()
