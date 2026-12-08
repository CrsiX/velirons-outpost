class_name WarehouseData
extends BuildingData
## The guild's warehouse (Warehouse; docs/scenarios-design.md §7.7): prebuilt
## by a scenario, never placed by the player. Enemies breaking in go for it as
## for a hut and plunder it.

## HP an enemy that gets to it takes (it is gone then, as after burning a hut).
@export var raid_damage := 0.0
