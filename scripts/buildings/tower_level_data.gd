class_name TowerLevelData
extends BuildingLevelData
## A tower level (watchtowers and wall towers alike: data/building_levels/tower.tres):
## levels only add range for the stationed unit. The tower keeps fighting
## while it is upgraded.

## Tiles added to the tower's own range (TowerData.range).
@export var range_bonus := 0.0
