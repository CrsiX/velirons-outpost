class_name StructureData
extends Resource
## One structure kind (docs/map-model-design.md §4.2 Structures and every map
## type's structures section): a fixed piece of scenery a map puts on one tile
## or a block of tiles, from a city's house to a volcano. It has no HP and does
## nothing; it is neither a building nor a map object. Structures and landmarks
## are one kind of thing: a **landmark** is only a structure of several tiles
## (`is_landmark`). A structure stands only on its listed grounds and levels.
## The id ("ruined_watermill") is what map files and code name. Values in
## data/structures/<id>.tres: the numbers of every table are in data/, single
## tunable values in config.gd. Never written at runtime.
##
## Moving and building read it (MapData.is_passable: `blocks`;
## MapData.buildable_at: any structure); the map still draws a
## city's houses and its volcanoes from zones and MapData.volcanoes until the
## layered map model is built (docs/TODO-map-model-plan.md).
##
## A kind of several tiles fills its whole footprint in a map's structure
## layer; its tiles stand on one level and carry one variant, and two pieces of
## the same such kind never touch on a side (§4.2). It is drawn as one piece:
## each of its arts covers the whole footprint.

static var _table: DataTable
static var _by_index: Array[StructureData] = []
static var _keys: Array[String] = []

## What the player calls it ("Ruined watermill").
@export var display_name := ""
## Its size in tiles: x columns by y rows, anchored at its top-left tile
## (§15.1).
@export var footprint := Vector2i.ONE
## The grounds it may stand on (ids in data/grounds/), every tile of it.
@export var grounds: Array[StringName] = []
## The levels it may stand on (-2 chasm, -1 lowland, 0 plain, +1 upland, +2
## mountain; §1); by default any walkable level.
@export var levels: Array[int] = [-1, 0, 1]
## It blocks the way (§4.2: structures do unless their kind says otherwise).
@export var blocks := true
## Its art of each variant, in variant order: its length is the number of
## variants (a higher variant number wraps round, §2).
@export var arts: Array[String] = []
## Its arts are stand-ins: the nearest existing art, borrowed until the kind
## has art of its own.
@export var arts_stand_in := false
## Its charred look, drawn instead of `arts` on a ground that chars
## (GroundData.chars): its art of each variant, wrapping round as `arts` do;
## set for each kind §4.2 draws charred (the ruined house), empty for the rest.
@export var charred_arts: Array[String] = []
## Its charred arts are stand-ins, as `arts_stand_in`.
@export var charred_arts_stand_in := false
## Its place in lists and its index in a map's structure layer.
@export var order := 0


## The table of every structure kind (data/structures/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/structures")
		for id in _table.ids():
			_keys.append(String(id))
			_by_index.append(_table.find(id) as StructureData)
	return _table


## Structure `id`'s data, null if there is no such structure.
static func find(id: StringName) -> StructureData:
	return table().find(id) as StructureData


## Whether there is a structure `id`.
static func exists(id: StringName) -> bool:
	return table().has(id)


## Every structure's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## How many structure kinds there are.
static func count() -> int:
	table()
	return _keys.size()


## The id of the structure at index `i` of a map's structure layer.
static func id_at(i: int) -> String:
	table()
	return _keys[i]


## The data of the structure at index `i` of a map's structure layer.
static func at(i: int) -> StructureData:
	table()
	return _by_index[i]


## Structure `id`'s index in a map's structure layer, -1 if there is no such
## structure.
static func index_of(id: String) -> int:
	table()
	return _keys.find(id)


## A kind of several tiles (a landmark, §4.2), not of one tile.
func is_landmark() -> bool:
	return footprint != Vector2i.ONE


## Whether it may stand on ground `ground`.
func stands_on(ground: StringName) -> bool:
	return ground in grounds


## Whether it may stand on level `level` (-2 to +2).
func allows_level(level: int) -> bool:
	return level in levels


## How many variants it has.
func variants() -> int:
	return arts.size()


## The art of variant `v` (wrapping round).
func art(v: int) -> String:
	return arts[posmod(v, arts.size())]


## The charred art of variant `v` (wrapping round), drawn on a ground that
## chars (GroundData.chars); only for a kind with `charred_arts`.
func charred_art(v: int) -> String:
	return charred_arts[posmod(v, charred_arts.size())]
