class_name StallLevelData
extends BuildingLevelData
## A stage of the merchant's trade stall (Stall; data/building_levels/stall.tres):
## peddler, stall, guild market. A scenario sets the stage; it is never upgraded.

## What the stall is called at this stage ("Peddler's Stall").
@export var display_name := ""
## Goods it holds at most (a lot sold takes its amount of goods).
@export var stock := 0
## Goods per minute while the merchant tends it.
@export var refill := 0.0
## What gold buys, one lot per good, in the order the stall shows them.
@export var lots: Array[StallLot] = []


## The lot of `good` (a resource id), null if the stall doesn't sell it.
func lot(good: String) -> StallLot:
	for l in lots:
		if Economy.id(l.good) == good:
			return l
	return null
