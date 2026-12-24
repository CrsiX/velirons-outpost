class_name VultureData
extends EnemyData
## Vultures (docs/enemies-design.md §10.11; Waves._vulture_packs, VulturePack,
## VultureBehavior): packs for the corpses left lying. At a wave's start,
## after its mix, from from_wave (a scenario may set its own:
## Scenario.vultures_from_wave): one pack per per_corpses edible corpses
## lying nearest the village (rounded down), at most max_packs, each of
## birds.x..birds.y birds bird_gap s apart. They leave never_eats corpse kinds
## alone (and sinking ones). A meal takes eat_time s (landed); after it the
## corpse is gone with vanish_chance. Each meal adds grow x its starting max HP
## (and as much HP) and damage, for at most max_meals meals, and makes it
## look meal_size of its size bigger. No corpse left:
## the pack searches search_time s, spreading out search_spread tiles, then
## leaves; leaving, a bird is gone after hidden_time s out of every village's
## sight (or that long at the edge). It fights back at one of ours in the
## field until that one is `chase` tiles from the pack's corpse; hurt by a
## tower it flees out of its range (+ flee_margin; building_reach for any other
## building) and comes back flee_time s after the last hit. Flying somewhere,
## it plans its way by the sky again every replan s; searching, the pack looks
## for a corpse every pack_scan s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var from_wave := 0
@export var per_corpses := 0
@export var max_packs := 0
@export var birds := Vector2i.ZERO
@export var bird_gap := 0.0
@export var never_eats: Array[StringName] = []
@export var eat_time := 0.0
@export var vanish_chance := 0.0
@export var grow := 0.0
@export var max_meals := 0
@export var meal_size := 0.0
@export var search_time := 0.0
@export var search_spread := 0.0
@export var hidden_time := 0.0
@export var chase := 0.0
@export var flee_time := 0.0
@export var flee_margin := 0.0
@export var building_reach := 0.0
@export var replan := 0.0
@export var pack_scan := 0.0
