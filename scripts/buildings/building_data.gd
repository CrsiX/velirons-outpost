class_name BuildingData
extends Resource
## One building kind (Building; docs/village-design.md, docs/siege-design.md):
## what the player orders (watchtower, farm, barracks, ...), the campaign's own
## kinds (stall, warehouse, graveyard, grove, church) and the village's pieces
## the map places (gate, wall, wall tower, town hall). The id ("watchtower") is
## what saves, commands, the co-op messages, scenarios (`build`, `pieces_hp`,
## `piece_levels`) and map files name. Kinds with fields of their own are
## subclasses (TowerData, TownHallData, WarehouseData, MarketData). Its upgrade levels are
## a BuildingLevels file of their own in data/building_levels/, which kinds
## share (watchtowers and wall towers). Values in data/buildings/<id>.tres:
## the numbers of every table are in data/, single tunable values in
## config.gd (PIECE_BASE_MAX_LEVEL, REPAIR_SHARE, ...). Never written at runtime.
## Each kind names the script its building is made of (`script_class`), so
## adding a building is adding a file. Not the usual Godot style, which gives
## each kind a scene whose root carries its script: the buildings build their
## sprites in code, so one .tscn per kind is a later refactor
## (docs/data-refactor-plan.md, phase 6).

## Ids that code means as that one kind: the map's own rules (a village has a
## gate, huts and one town hall; the map's gates are its roads' ends), the
## tutorial's fixed camp tile and the tower whose range says which water is
## covered (Aqua).
const CAMP := &"camp"
const GATE := &"gate"
const HUT := &"hut"
const TOWN_HALL := &"town_hall"
const WATCHTOWER := &"watchtower"

## What the player calls it ("Watchtower").
@export var display_name := ""
## The line in the Build tab and the library.
@export_multiline var description := ""
## Its place in lists (the library; the pieces after the rest).
@export var order := 0
## Its place in the dock's Build tab, from 1; 0: not offered there (the
## village's pieces, the hut, the campaign's prebuilt kinds).
@export var dock_order := 0
## What it costs to build; for a village piece (never bought) the price repairs
## and tear-down shares count.
@export var cost: Cost = Cost.new()
## A builder's seconds to build it; for a piece the repair time from devastated.
@export var build_time := 0.0
## Its square footprint, in tiles.
@export var size := 1
## Its art name (the Build tab, the library, the placing preview); "<art>_ruin"
## is its ruin's (a devastated or ruined one, a ruin on the map).
@export var art := ""
## Its defence class (data/defense_classes/); "": by its material (the
## pieces whose material scales them; Building.defense).
@export var defense := &""
## Max HP per level (index = level - 1; a kind without levels has one entry;
## docs/siege-design.md §2). Upgrades add the difference to the current HP.
@export var hp: Array[float] = []
## Its upgrade levels (level 1 first), shared with other kinds; null: it has
## one level only.
@export var level_table: BuildingLevels = null
## A village piece (gate, wall, wall tower, town hall): placed by the map,
## never bought, so not a kind the Build tab or the place command takes.
@export var piece := false
## Its material's factor (data/piece_materials/) scales its HP, price,
## upgrade costs and build and upgrade times (docs/siege-design.md §2a).
@export var material_scaled := false
## Only in the campaign's scenarios that list it ("build"), never in a normal game.
@export var campaign := false
## A prebuilt one may stand inside the walls (the church).
@export var inside := false
## The script its building is made of (a Building subclass; gate.tres names
## gate.gd). One .tscn per kind, the data naming its scene, is the
## wanted form for later (see the header). build_bot checks every kind's.
@export var script_class: Script = null
## The player can order it: the place command takes it (not the hut, rebuilt
## only on its lot, nor the village's pieces); the Build tab offers those with a
## `dock_order`. A kind that is not buyable is placed by the map
## (`placed_by_map`).
@export var buyable := false
## A finished one can be torn down (Building.can_tear_down).
@export var can_tear_down := false
## Once finished and while standing it blocks its tiles (Building.is_solid):
## walls and towers. Not gates, huts or the town hall: villagers go through
## them. A builder and units then need a free, reachable tile next to it.
@export var solid := false
## A piece of the village's defence ring (glossary: Barrier; the gate, the
## wall, the wall tower): its building gets a BarrierPart (Building.barrier),
## which the siege, murder holes and feather boots go by.
@export var barrier := false
## Burnt down, it is rebuilt on its lot (Hut.rebuild_cost), never repaired:
## the hut.
@export var rebuilt := false
## It needs ground where things grow: not on desert, nor in a zone with
## `no_farms` (the farm).
@export var needs_soil := false
## Its free starting spot (Config.START_BUILDINGS) is by the forest's edge,
## with trees close by (the worker camp).
@export var by_forest := false
## How far a working one sees, in tiles, where that is its own and not the
## usual by its size (Building.sight_radius): the light stone (which also
## lights it up), an intact hut, the gate. The placing preview rings it. 0:
## the usual.
@export var sight := 0.0
## Its art follows the map's `flip` (mirrored on a village's left and right
## edges): the wall and the gate.
@export var flips := false
## Its colour in the map's top-down plan (MapPlan): the village's pieces and
## the hut. Magenta: none set, so it shows.
@export var plan_color := Color.MAGENTA

static var _table: DataTable


## Max HP at level `lv` (1-based; past the last entry: the last), before any material factor.
func hp_at(lv: int) -> float:
	if hp.is_empty():
		return 1.0
	return hp[clampi(lv - 1, 0, hp.size() - 1)]


## How many levels it has (1 without a level table).
func level_count() -> int:
	return level_table.levels.size() if level_table else 1


## Level `lv`'s entry (1-based; clamped to the levels there are): its upgrade
## cost and time, and what a subclass of BuildingLevelData adds; null without a
## level table.
func at_level(lv: int) -> BuildingLevelData:
	return level_table.levels[clampi(lv, 1, level_count()) - 1] if level_table else null


## A new building of this kind (not yet set up).
func new_building() -> Building:
	return script_class.new() as Building


## The table of every building kind (data/buildings/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/buildings")
	return _table


## Kind `id`'s data, null if there is no such kind.
static func find(id: StringName) -> BuildingData:
	return table().find(id) as BuildingData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every kind's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## Every kind but the village's pieces (what can be ordered, the hut
## rebuilt), in order.
static func buildings() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(ids().filter(func(id: StringName) -> bool: return not find(id).piece))
	return out


## The kinds the Build tab offers, in its order (dock_order).
static func dock_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(ids().filter(func(id: StringName) -> bool: return find(id).dock_order > 0))
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return find(a).dock_order < find(b).dock_order)
	return out


## Is `id` a kind that can be ordered or rebuilt (not a village piece)?
static func is_building(id: StringName) -> bool:
	var d := find(id)
	return d != null and not d.piece


## Is `id` a kind the map places (a village piece or a hut), not one the
## player orders? False for anything without data (the hall's bench).
static func placed_by_map(id: StringName) -> bool:
	var d := find(id)
	return d != null and not d.buyable
