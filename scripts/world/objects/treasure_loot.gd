class_name TreasureLoot
extends Resource
## One part of a treasure kind's reward (TreasureData.loot): what it pays and
## how much, rolled from x to y when the generator places the treasure. A
## treasure's loot is an array of these, since the order of the parts is the
## order the generator rolls them in (the map of a seed depends on it).

## What it pays: a resource, hero XP, or healing (every unit healed; its
## amount is not scaled by the treasure's tier).
enum Kind { GOLD, FOOD, MATERIALS, HERO_XP, HEAL_UNITS }

## Each kind's key in a placed treasure's reward (Treasure.pay; saves and map
## files keep it), in the order of Kind.
const KEYS: Array[String] = ["gold", "food", "materials", "hero_xp", "heal_units"]

@export var kind := Kind.GOLD
## From x to y (before the tier's scale).
@export var amount := Vector2i.ZERO


## Its key in a reward ("gold", "hero_xp", ...).
func key() -> String:
	return KEYS[kind]
