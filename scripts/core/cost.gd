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


## As text, for amounts kept by resource id (a cargo): "60 gold, 30 materials".
## Every resource the dictionary holds is shown, 0 too, in Economy.RESOURCES
## order.
static func dict_text(amounts: Dictionary) -> String:
	return ", ".join(_parts(amounts, "%d %s"))


## As icons, for amounts kept by resource id (see dict_text):
## "60 {gold}  30 {materials}".
static func dict_icons(amounts: Dictionary) -> String:
	return "  ".join(_parts(amounts, "%d {%s}"))


static func _parts(amounts: Dictionary, form: String) -> PackedStringArray:
	var parts: PackedStringArray = []
	for res in Economy.RESOURCES:
		if amounts.has(res):
			parts.append(form % [amounts[res], res])
	return parts


static func _scaled(v: int, factor: float) -> int:
	return maxi(1, roundi(float(v) * factor)) if v > 0 else v


## This cost times `factor` (a discount), each amount that isn't 0 at
## least 1. A new Cost, or this one for a factor of 1.
func scaled(factor: float) -> Cost:
	if is_equal_approx(factor, 1.0):
		return self
	return Cost.make(_scaled(gold, factor), _scaled(food, factor), _scaled(materials, factor))


## This cost times `share` (part of a price: a hut's rebuild, a ruin's
## restoring), each amount rounded up. A new Cost.
func share_up(share: float) -> Cost:
	return Cost.make(ceili(gold * share), ceili(food * share), ceili(materials * share))


## This cost times `share` (what a cancel gives back), each amount rounded
## down. A new Cost.
func share_down(share: float) -> Cost:
	return Cost.make(floori(gold * share), floori(food * share), floori(materials * share))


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


## The inverse of to_dict, for amounts kept by resource id (in saves and
## snapshots, a cargo, a good traded by its id); a missing resource is 0 and
## other keys are ignored. Not a bridge for tables: they hold Costs.
static func from_dict(amounts: Dictionary) -> Cost:
	return Cost.make(
			int(amounts.get(Economy.id(Economy.Res.GOLD), 0)),
			int(amounts.get(Economy.id(Economy.Res.FOOD), 0)),
			int(amounts.get(Economy.id(Economy.Res.MATERIALS), 0)),
	)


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


## For the log: "60 gold, 30 materials" (the amounts that aren't 0).
func text() -> String:
	return Cost.dict_text(to_dict())


## For the UI, with icon tokens: "60 {gold}  30 {materials}" (the amounts
## that aren't 0; a RichButton, or IconTokens.bbcode, draws the tokens as icons).
func icons() -> String:
	return Cost.dict_icons(to_dict())
