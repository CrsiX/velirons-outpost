class_name Damage
extends RefCounted
## Damage categories (docs/enemies-design.md, damage categories): every hit is
## exactly one. A category's library text is its DamageCategoryData
## (data/damage_categories/<id>.tres); what each thing takes of it is a
## Resistances. Who deals it: ATTACKS "category" (towers' and the hero's
## weapons), SUMMONS "category", HERO "category", ENEMIES "attack_category"
## (melee if not given).
## The hero's sword, earth elementals and soldiers' strikes are melee;
## fireballs (and their splash) and fire elementals are fire (a wrathwood takes
## x2, water monsters x0.5). PURE (a raised enemy's drain, a flame burning
## itself up, drowning) is never scaled. POISON comes as a dose over time
## (POISON, Poison): every tick is a poison hit.
## A new category is a value here, a field of Resistances (its `factor` match
## too) and a data file; library_bot checks that they agree.

enum Category { MELEE, PROJECTILE, MAGICAL, FIRE, HOLY, POISON, PURE }


## The category's id: its data file's name and its Resistances field
## (MELEE is &"melee").
static func id(category: Category) -> StringName:
	var key: String = Category.keys()[category]
	return StringName(key.to_lower())


## Bridge for the tables that still name a category as a string (ATTACKS,
## SUMMONS, HERO, ENEMIES, ITEMS): the category named `category` ("melee").
## Deleted once no table does (docs/data-refactor-plan.md, step 24).
static func legacy(category: String) -> Category:
	var c: int = Category.get(category.to_upper(), -1)
	assert(c >= 0, "no damage category %s" % category)
	return c as Category
