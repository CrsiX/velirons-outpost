class_name TowerData
extends BuildingData
## A tower kind (the watchtower, a Watchtower; the wall tower, a plain Tower). Towers own the
## range; units own damage and speed.

## The stationed unit's range in tiles at level 1 (each level adds its
## TowerLevelData.range_bonus).
@export var base_range := 0.0


## The range at level `lv` (1-based), before the village's own factor.
func range_at(lv: int) -> float:
	return base_range + (at_level(lv) as TowerLevelData).range_bonus
