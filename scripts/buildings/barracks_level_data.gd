class_name BarracksLevelData
extends BuildingLevelData
## A barracks level (data/building_levels/barracks.tres; the druids' grove too).

## Its benches (unit slots).
@export var slots := 0
## How near (tiles from the yard's middle) enemies must come before everyone
## on the benches turns out.
@export var turn_out_range := 0.0
