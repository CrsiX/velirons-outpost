class_name BuildingLevels
extends Resource
## The upgrade levels of one or more building kinds (BuildingData.level_table),
## level 1 first: data/building_levels/<name>.tres (tower: watchtowers and wall
## towers; barracks: barracks and the druids' grove; ...). Levels past
## Config.PIECE_BASE_MAX_LEVEL of walls, gates and towers need the
## Fortifications advancements (Village.max_piece_level). Never written at runtime.

## Level 1 first; the entries are BuildingLevelData or a subclass of it.
@export var levels: Array[BuildingLevelData] = []
