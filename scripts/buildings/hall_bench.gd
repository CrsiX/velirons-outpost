class_name HallBench
extends BenchPost
## The town hall's bench (docs/village-design.md §3a): from level
## TownHallData bench_from one bench on the hall's front (bottom-right) tile,
## whose unit turns out with the range of a barracks at level
## bench_range_level. For the army it is a bench post of its own (every
## sortie, revive and aura rule of bench posts applies); otherwise it is part of
## the hall: no tiles of its own, no HP, never picked, no panel (the hall's
## shows it), never saved or sent to co-op clients by itself (TownHall carries
## its id and its bench).

## Where the sitter is drawn, from the bench tile's centre (grid): on the bench
## along the side wall in the hall's level-3 art (tools/art/buildings.py, HALL_BENCH,
## which counts from the 2x2's middle: half a tile less each way).
const BENCH_SPOT := Vector2(0.36, -0.2)

var hall: TownHall


func _build_visuals() -> void:
	var s := Sprite2D.new()
	s.show_behind_parent = true
	s.position = Iso.to_world(BENCH_SPOT) + Vector2(0, -4)
	s.visible = false
	add_child(s)
	_bench_sprites.append(s)
	UnitFx.add_hunger_mark(s, game, func() -> MilitaryUnit: return slots[0] if not slots.is_empty() else null)


func refresh() -> void:
	fit_slots()
	_refresh_benches(working())
	queue_redraw()


func display_name() -> String:
	return "%s Bench" % (hall.display_name() if hall != null else "Town Hall")


## Its tiles are the hall's: it registers none of its own on the map.
func tiles() -> Array[Vector2i]:
	return [] as Array[Vector2i]


## Its unit steps down onto the bench tile itself (the hall doesn't block it).
func work_tile() -> Vector2i:
	return tile


func capacity() -> int:
	return 1


func max_level() -> int:
	return 1


func activation_range() -> float:
	return HallBench.bench_range()


## A barracks' turn-out range at the hall's bench_range_level.
static func bench_range() -> float:
	return (BuildingData.find(&"barracks").at_level(TownHallData.instance().bench_range_level) as BarracksLevelData).turn_out_range


## Only while its hall has the bench and works.
func working() -> bool:
	return is_instance_valid(hall) and hall.has_bench() and hall.working()


## The hall takes the blows, never the bench.
func can_be_hurt() -> bool:
	return false


func sight_radius() -> float:
	return 0.0


## Never picked as a building (its sitter is, through unit_at).
func pick_sprites() -> Array[Sprite2D]:
	return [] as Array[Sprite2D]


func info() -> Dictionary:
	return hall.info() if is_instance_valid(hall) else super.info()
