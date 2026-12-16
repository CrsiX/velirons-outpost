class_name BlockChances
extends Resource
## The chance a hit is blocked whole, by damage category (Damage.Category): 0
## for never, 1 for always (a piece of the hero's equipment, ItemData.block). A
## file stores only the categories it blocks, so a new category touches no
## data file. One field per category, named by its id (Damage.id); library_bot
## checks that `chance` covers every field.

@export var melee := 0.0
@export var projectile := 0.0
@export var magical := 0.0
@export var fire := 0.0
@export var holy := 0.0
@export var poison := 0.0
@export var pure := 0.0
@export var death := 0.0


## The chance a hit of `category` is blocked.
func chance(category: Damage.Category) -> float:
	match category:
		Damage.Category.MELEE:
			return melee
		Damage.Category.PROJECTILE:
			return projectile
		Damage.Category.MAGICAL:
			return magical
		Damage.Category.FIRE:
			return fire
		Damage.Category.HOLY:
			return holy
		Damage.Category.POISON:
			return poison
		Damage.Category.PURE:
			return pure
		Damage.Category.DEATH:
			return death
	assert(false, "BlockChances.chance: category %d has no field" % category)
	return 0.0
