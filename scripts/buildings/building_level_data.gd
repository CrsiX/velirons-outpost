class_name BuildingLevelData
extends Resource
## One upgrade level of a building kind (BuildingLevels): what upgrading to it
## costs and a builder's time for it (level 1: nothing). Walls, gates, wall
## towers, watchtowers and the town hall scale both by their material's factor
## (BuildingData.material_scaled). Subclasses add what a level gives
## (TowerLevelData, BarracksLevelData, StallLevelData).

@export var cost: Cost = Cost.new()
## A builder's seconds for the upgrade.
@export var work_time := 0.0
