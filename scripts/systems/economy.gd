class_name Economy
extends Node
## The three resources (Res). The economy names a resource by its id ("gold",
## Economy.id), as do saves, commands and the statistics. A cost from a table
## moved to data/ is a Cost (can_afford_cost, spend_cost); the other tables'
## costs are still dictionaries ({"gold": 40, "food": 10, ...}).

signal changed
## Income with a source ("kills", "farms", ...; see add), for the statistics.
signal earned(res: String, amount: float, source: String)
## Spending with a purpose ("buildings", "units", ...; negative: a refund).
signal spent(res: String, amount: float, what: String)

## The resources. A new one is a value here, its id in RESOURCES, a field of
## Cost (its `amount` match too); market_bot checks that they agree.
enum Res { GOLD, FOOD, MATERIALS }

## Every resource's id, in the order of Res.
const RESOURCES: Array[String] = ["gold", "food", "materials"]

var _amounts := {"gold": 0.0, "food": 0.0, "materials": 0.0}


## The resource's id (GOLD is "gold"): the economy's name for it.
static func id(res: Res) -> String:
	return RESOURCES[res]


## The resource whose id is `res_id` ("gold" is GOLD).
static func res_of(res_id: String) -> Res:
	var i := RESOURCES.find(res_id)
	assert(i >= 0, "no resource %s" % res_id)
	return i as Res


## Starts with `start` of each resource.
func setup(start: Cost) -> void:
	for i in RESOURCES.size():
		_amounts[RESOURCES[i]] = float(start.amount(i as Res))
	changed.emit()


func amount(res: String) -> float:
	return _amounts[res]


func can_afford(cost: Dictionary) -> bool:
	for res in cost:
		if _amounts[res] + 0.0001 < cost[res]:
			return false
	return true


## `what` it is spent on ("buildings", "upgrades", "units", "villagers",
## "trade", "caravans") is counted by the statistics.
func spend(cost: Dictionary, what: String = "") -> bool:
	if not can_afford(cost):
		return false
	for res in cost:
		_amounts[res] -= cost[res]
		if what != "":
			spent.emit(res, float(cost[res]), what)
	changed.emit()
	return true


## can_afford for a Cost.
func can_afford_cost(cost: Cost) -> bool:
	for i in RESOURCES.size():
		if _amounts[RESOURCES[i]] + 0.0001 < cost.amount(i as Res):
			return false
	return true


## spend for a Cost (the statistics count only the resources it takes).
func spend_cost(cost: Cost, what: String = "") -> bool:
	if not can_afford_cost(cost):
		return false
	for i in RESOURCES.size():
		var value := cost.amount(i as Res)
		if value == 0:
			continue
		_amounts[RESOURCES[i]] -= value
		if what != "":
			spent.emit(RESOURCES[i], float(value), what)
	changed.emit()
	return true


## Gives back what `spend(cost, what)` took (the statistics count it off again).
func refund(cost: Dictionary, what: String = "") -> void:
	for res in cost:
		_amounts[res] += cost[res]
		if what != "":
			spent.emit(res, -float(cost[res]), what)
	changed.emit()


## Co-op client: the amounts as the host has them.
func set_amounts(d: Dictionary) -> void:
	for res in RESOURCES:
		_amounts[res] = float(d.get(res, _amounts[res]))
	changed.emit()


## `source` of income ("kills", "corpses", "mines", "treasure", "call",
## "caravans", "farms", "foresters", "trade", "teardown") is counted by the
## statistics; without one (losses, debug) it isn't.
func add(res: String, value: float, source: String = "") -> void:
	_amounts[res] += value
	if source != "" and value > 0.0:
		earned.emit(res, value, source)
	changed.emit()


## Removes up to `value` food; returns true if the storage ran dry.
func consume_food(value: float) -> bool:
	var before := int(_amounts["food"])
	_amounts["food"] = maxf(_amounts["food"] - value, 0.0)
	if int(_amounts["food"]) != before:
		changed.emit()
	return _amounts["food"] <= 0.0


## Emergency trading: gold -> `good` (food or materials), `bundles` of
## Config.EMERGENCY_TRADE_AMOUNT for Config.EMERGENCY_TRADE_GOLD at a time.
func emergency_buy(good: String, bundles: int) -> bool:
	var res := res_of(good)
	if not spend({"gold": Config.EMERGENCY_TRADE_GOLD[res] * bundles}, "trade"):
		return false
	add(good, Config.EMERGENCY_TRADE_AMOUNT[res] * bundles, "trade")
	return true
