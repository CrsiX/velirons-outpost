class_name TownHallData
extends BuildingData
## The town hall (TownHall; docs/village-design.md §3a, §3b): one per village,
## placed by the map. It levels up like a tower (its level_table).

## From this level it holds a tower post with a watchtower's range at level
## post_range_level.
@export var post_from := 0
@export var post_range_level := 1
## From this level one barracks bench on its front tile (HallBench), turning
## out with the range of a barracks at level bench_range_level.
@export var bench_from := 0
@export var bench_range_level := 1
@export_group("Last stand")
## Seconds to repair it to full HP once devastated, per difficulty: the one
## value difficulty scales besides enemy strength and loot.
@export var last_stand_easy := 0.0
@export var last_stand_normal := 0.0
@export var last_stand_hard := 0.0
## The last stand times this for a co-op village that gets a villager again
## while its hall is devastated.
@export var retry_factor := 1.0


## The last stand's seconds on `difficulty`.
func last_stand(difficulty: Settings.Difficulty) -> float:
	match difficulty:
		Settings.Difficulty.EASY:
			return last_stand_easy
		Settings.Difficulty.HARD:
			return last_stand_hard
	return last_stand_normal


## The town hall's data (data/buildings/town_hall.tres).
static func instance() -> TownHallData:
	return find(&"town_hall") as TownHallData
