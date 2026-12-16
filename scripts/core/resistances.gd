class_name Resistances
extends Resource
## What something takes of a hit, by damage category (Damage.Category): a
## factor on the damage, 1 for in full, 0 for none. A file stores only the
## categories that differ, so a new category touches no data file.
## One field per category, named by its id (Damage.id); library_bot checks that
## `factor` covers every field.

@export var melee := 1.0
@export var projectile := 1.0
@export var magical := 1.0
@export var fire := 1.0
@export var holy := 1.0
@export var poison := 1.0
@export var pure := 1.0
@export var death := 1.0


## The factor on a hit of `category`.
func factor(category: Damage.Category) -> float:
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
	assert(false, "Resistances.factor: category %d has no field" % category)
	return 1.0
