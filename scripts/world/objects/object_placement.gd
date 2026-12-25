class_name ObjectPlacement
extends Resource
## Where a map object kind may stand (docs/map-model-design.md §14.1): the
## grounds and levels it may stand on and what it must be near. Every object
## kind has one: a treasure kind, a lair theme and an unlock site kind in their
## data (`placement`); the mine, the ruined watchtower and the monster camp,
## which are one kind each, in data/object_placements/<kind>.tres named by
## their map object kind (`mine`, `ruin`, `camp`; MapJson.OBJECT_KINDS). Map
## types follow from their grounds: nothing is listed per map type. Values in
## data/: the numbers of every table are in data/, single tunable values in
## config.gd. Never written at runtime.
##
## Not used by the generator yet: it still places objects by zones
## (TreasureData.zones, Config.LAIRS) until it follows docs/map-model-design.md
## §14.1; the map file's load checks (§15) will check objects against it.

## What an object may be near (§14.1), the values of `near`'s clauses: the foot
## of a mountain (+2), the foot of a cliff (a mesa's too), fresh water, the sea
## (salt water), a chasm's rim, lava, woods. "Any water" is a clause of both
## WATER and SEA. How each is read from a map's layers: MapModelChecks.
const MOUNTAIN_FOOT := &"mountain_foot"
const CLIFF_FOOT := &"cliff_foot"
const WATER := &"water"
const SEA := &"sea"
const CHASM_RIM := &"chasm_rim"
const LAVA := &"lava"
const WOODS := &"woods"
const NEARS: Array[StringName] = [MOUNTAIN_FOOT, CLIFF_FOOT, WATER, SEA, CHASM_RIM, LAVA, WOODS]
## The fluid (an id in data/fluids/) WATER means: fresh water.
const WATER_FLUID := &"water"
## The fluid SEA means: salt water.
const SEA_FLUID := &"salt_water"

static var _table: DataTable

## The grounds it may stand on (ids in data/grounds/); empty: any ground.
@export var grounds: Array[StringName] = []
## Only on a buildable ground (GroundData.buildable), of `grounds` if any.
@export var buildable_only := false
## The levels it may stand on (-2 chasm, -1 lowland, 0 plain, +1 upland, +2
## mountain; §1); by default any walkable level.
@export var levels: Array[int] = [-1, 0, 1]
## What it must be near: every clause holds (AND), and a clause holds when it
## is near any one of its values (OR), each one of NEARS. Empty: no condition.
## [["cliff_foot", "mountain_foot"], ["sea"]]: at a cliff's or a mountain's
## foot, and near the sea.
@export var near: Array[PackedStringArray] = []


## The table of the placements of the kinds without a table of their own
## (data/object_placements/: the mine, the ruined watchtower `ruin`, the camp).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/object_placements")
	return _table


## Kind `id`'s placement ("mine"), null if there is none in the table.
static func find(id: StringName) -> ObjectPlacement:
	return table().find(id) as ObjectPlacement


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every id in the table, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## Whether it may stand on ground `ground`; false for an unknown ground.
func stands_on(ground: StringName) -> bool:
	var g := GroundData.find(ground)
	if g == null:
		return false
	if buildable_only and not g.buildable:
		return false
	return grounds.is_empty() or ground in grounds


## Whether it may stand on level `level` (-2 to +2).
func allows_level(level: int) -> bool:
	return level in levels
