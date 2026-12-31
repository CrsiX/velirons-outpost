class_name StatsSample
extends RefCounted
## One sample of one village: the series of the statistics screen's Timeline
## (docs/statistics-design.md §3), one property per series, named by
## `keys()` in this order; `Stats` stores each as a PackedFloat32Array.

## The property names, in their order; filled by the first keys().
static var _keys: Array[String] = []

var gold := 0.0
var food := 0.0
var materials := 0.0
var villagers := 0
var huts := 0
var units := 0
## The army's units' HP summed up, and their max HP.
var units_hp := 0.0
var units_max_hp := 0.0
## Finished buildings outside the village's starting rect, huts and static pieces left out.
var buildings := 0
## Tiles the village has explored.
var explored := 0
## The hero's XP, 0 without a hero.
var hero_xp := 0.0
## The hero's level + 1, so 0 means no hero.
var hero_level := 0
## The hero's HP, 0 while she is down or without a hero.
var hero_hp := 0.0
var wave := 0
## Enemies on their way to this village (wild ones left out).
var enemies := 0
## Corpses lying where this village has explored.
var corpses := 0


## The series' keys: the property names, in their order.
static func keys() -> Array[String]:
	if _keys.is_empty():
		for p: Dictionary in (StatsSample as Script).get_script_property_list():
			if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_keys.append(p["name"])
	return _keys
