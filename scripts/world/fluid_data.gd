class_name FluidData
extends Resource
## One fluid kind (docs/map-model-design.md §6 Fluids): water, lava and the
## like, lying on a tile's ground with one of two depths (DEPTHS). Fluids have
## no variant: their depth varies them. The id ("hot_spring") is what map files
## and code name. Values in data/fluids/<id>.tres: the numbers of every table
## are in data/, single tunable values in config.gd. Never written at runtime.
##
## Moving reads it (MapData.is_passable, walk_factor, the water queries), and
## the map is drawn from it (WaterLayer, MapPlan).

## The depths every fluid has, as map files write them. Code passes a depth
## as its index here (0 shallow, 1 deep), the way a packed fluid layer holds it.
const DEPTHS: Array[StringName] = [&"shallow", &"deep"]
## The two depths' indices in DEPTHS.
const SHALLOW := 0
const DEEP := 1

static var _table: DataTable
static var _by_index: Array[FluidData] = []
static var _keys: Array[String] = []

## What the player calls it ("Hot spring").
@export var display_name := ""
## Fresh water: the small farm bonus beside it, river soil along it (§4.1).
@export var fresh := false
## Salt water: the sea (§10). Fresh or salt is water (is_water).
@export var salt := false
## Hot: no water lilies on it; drawn with rising steam (§6).
@export var hot := false
## Burns a unit on it: fire damage each second, a share of its max HP (§6).
@export var burns := false
## The share of its max HP a unit on it takes as fire damage every second,
## where it burns (0 where it doesn't). Path planning never leads there, so only
## a unit pushed or knocked onto it pays this; small enough that it lives to
## step off. Not used yet.
@export var burn_share := 0.0
## Water monsters may be in it, at each depth.
@export var shallow_monsters := false
@export var deep_monsters := false
## Path planning may lead through it, at each depth (bridges and fords aside).
@export var shallow_passable := false
@export var deep_passable := false
## Walking speed factor in its shallow depth, where that is passable; also on
## a ford (MapData.crossing_is_ford), never on a bridge.
@export var shallow_walk := 1.0
## Its tile arts at each depth (several: picked by the tile, only a look).
@export var shallow_arts: Array[String] = []
@export var deep_arts: Array[String] = []
## Its arts are stand-ins: the nearest existing art, borrowed until the kind
## has art of its own.
@export var arts_stand_in := false
## Drawn glowing (lava's slow glow, lava_material) instead of with the water's
## shimmer (WaterLayer).
@export var glows := false
## Its colour in the map's plan at each depth (MapPlan).
@export var shallow_plan_color := Color.TRANSPARENT
@export var deep_plan_color := Color.TRANSPARENT
## Its place in lists and its index in a map's fluid layer.
@export var order := 0


## The table of every fluid kind (data/fluids/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/fluids")
		for id in _table.ids():
			_keys.append(String(id))
			_by_index.append(_table.find(id) as FluidData)
	return _table


## Fluid `id`'s data, null if there is no such fluid.
static func find(id: StringName) -> FluidData:
	return table().find(id) as FluidData


## Whether there is a fluid `id`.
static func exists(id: StringName) -> bool:
	return table().has(id)


## Every fluid's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## How many fluid kinds there are.
static func count() -> int:
	table()
	return _keys.size()


## The id of the fluid at index `i` of a map's fluid layer.
static func id_at(i: int) -> String:
	table()
	return _keys[i]


## The data of the fluid at index `i` of a map's fluid layer.
static func at(i: int) -> FluidData:
	table()
	return _by_index[i]


## Fluid `id`'s index in a map's fluid layer, -1 if there is no such fluid.
static func index_of(id: String) -> int:
	table()
	return _keys.find(id)


## Water: fresh or salt (§6: a hot spring, sulfur water, lava or tar is none).
func is_water() -> bool:
	return fresh or salt


## Path planning may lead through it at depth index `depth` (see DEPTHS).
func passable(depth: int) -> bool:
	_check_depth(depth)
	return shallow_passable if depth == SHALLOW else deep_passable


## Water monsters may be in it at depth index `depth` (see DEPTHS).
func has_monsters(depth: int) -> bool:
	_check_depth(depth)
	return shallow_monsters if depth == SHALLOW else deep_monsters


## Its tile arts at depth index `depth` (see DEPTHS).
func arts(depth: int) -> Array[String]:
	_check_depth(depth)
	return shallow_arts if depth == SHALLOW else deep_arts


## Its colour in the map's plan at depth index `depth` (see DEPTHS).
func plan_color(depth: int) -> Color:
	_check_depth(depth)
	return shallow_plan_color if depth == SHALLOW else deep_plan_color


func _check_depth(depth: int) -> void:
	assert(depth >= 0 and depth < DEPTHS.size(), "fluid depth index %d is not one of DEPTHS" % depth)
