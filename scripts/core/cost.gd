class_name Cost
extends Resource
## An amount of each resource (Economy.Res): a price, a starting stock (the
## start of a game, Config.start_resources; a scenario's `resources`), ... One
## field per resource, named by its id (Economy.id); market_bot checks that
## `amount` covers every field. In a data file it is a resource built into
## the file, which stores only the amounts that aren't 0; in code it comes
## from Cost.make. A Cost is never changed once made: one from a data file is
## shared by everything that reads it.

@export var gold := 0
@export var food := 0
@export var materials := 0


## A cost of `p_gold` gold, `p_food` food and `p_materials` building material.
static func make(p_gold := 0, p_food := 0, p_materials := 0) -> Cost:
	var c := Cost.new()
	c.gold = p_gold
	c.food = p_food
	c.materials = p_materials
	return c


## Bridge for the tables that still hold a cost as a dictionary
## ({"gold": 40, "materials": 10}):
## the same as a Cost. Deleted once no table does (docs/data-refactor-plan.md,
## step 24).
static func from_dict(d: Dictionary) -> Cost:
	return Cost.make(int(d.get("gold", 0)), int(d.get("food", 0)), int(d.get("materials", 0)))


## This cost times `factor` (a discount), each amount that isn't 0 at
## least 1. A new Cost, or this one for a factor of 1.
func scaled(factor: float) -> Cost:
	if is_equal_approx(factor, 1.0):
		return self
	return Cost.make(_scaled(gold, factor), _scaled(food, factor), _scaled(materials, factor))


static func _scaled(v: int, factor: float) -> int:
	return maxi(1, roundi(float(v) * factor)) if v > 0 else v


## This cost times `share` (part of a price: a hut's rebuild, a ruin's
## restoring), each amount rounded up. A new Cost.
func share_up(share: float) -> Cost:
	return Cost.make(ceili(gold * share), ceili(food * share), ceili(materials * share))


## Nothing at all (a unit's upgrade at the top level).
func is_zero() -> bool:
	return gold == 0 and food == 0 and materials == 0


## As saves and records keep an amount paid: {"gold": 150, "materials": 30}
## (resource ids, the amounts that aren't 0).
func to_dict() -> Dictionary:
	var out := {}
	for i in Economy.RESOURCES.size():
		if amount(i as Economy.Res) != 0:
			out[Economy.RESOURCES[i]] = amount(i as Economy.Res)
	return out


## How much of `res` it is.
func amount(res: Economy.Res) -> int:
	match res:
		Economy.Res.GOLD:
			return gold
		Economy.Res.FOOD:
			return food
		Economy.Res.MATERIALS:
			return materials
	assert(false, "Cost.amount: resource %d has no field" % res)
	return 0


## For the log: "60 gold, 30 materials" (the amounts that aren't 0; as
## Config.cost_text).
func text() -> String:
	var parts: PackedStringArray = []
	for i in Economy.RESOURCES.size():
		if amount(i as Economy.Res) != 0:
			parts.append("%d %s" % [amount(i as Economy.Res), Economy.RESOURCES[i]])
	return ", ".join(parts)


## For the UI, with icon tokens: "60 {gold}  30 {materials}" (as
## Config.cost_icons).
func icons() -> String:
	var parts: PackedStringArray = []
	for i in Economy.RESOURCES.size():
		if amount(i as Economy.Res) != 0:
			parts.append("%d {%s}" % [amount(i as Economy.Res), Economy.RESOURCES[i]])
	return "  ".join(parts)
