class_name GroundData
extends Resource
## One ground type (docs/map-model-design.md §4 Ground types, §3.1 Looks, §4.1
## Fertility and farms): what a tile is made of, under whatever plant, fluid,
## structure or road covers it. A fluid tile keeps its ground as its bed. The id
## ("river_soil") is what map files and code name. Values in
## data/grounds/<id>.tres: the numbers of every table are in data/, single
## tunable values in config.gd. Never written at runtime.
##
## Moving reads it (MapData.is_passable, walk_factor, fords), and the map is
## drawn from it (MapLooks: its arts, road, bridge and mountain looks, its plan
## colour); a farm's soil still comes from zones (ZoneData) until fertility
## (docs/TODO-map-model-plan.md 6e).

static var _table: DataTable
static var _mountain_rock: GroundData
static var _by_index: Array[GroundData] = []
static var _keys: Array[String] = []

## What the player calls it ("River soil").
@export var display_name := ""
## Its factor for farming, from 0 to 1 (§4.1).
@export var fertility := 0.0
## Buildings may stand on it. Every ground is walkable (the level decides); a
## few are walkable but not buildable.
@export var buildable := true
## Walking speed factor off the road.
@export var walk := 1.0
## A firm bed: shallow fluid over it (not lava) can be forded (§2).
@export var firm_bed := false
## The peaks a mountain on it is drawn with (sprites, one picked per tile);
## empty when it has no mountain art of its own: a mountain on it is then drawn
## as the mountain rock's (§3.1, mountain_rock).
@export var mountain_arts: Array[String] = []
## Its mountain arts are stand-ins: the nearest existing art, borrowed until it
## has mountain art of its own.
@export var mountain_arts_stand_in := false
## The mountain rock (exactly one ground, bare rock): drawn under every
## mountain's peaks, and its peaks stand in for a ground without mountain art
## of its own (§3.1, mountain_rock).
@export var under_mountains := false
## Slippery underfoot: units slide on it (only ice, §12.3). Not used yet.
@export var slippery := false
## On a slippery ground a unit that doesn't fly has momentum (§12.3): from
## standing it takes this many seconds to reach its full speed, ...
@export var slip_speed_up_time := 0.0
## ... and its drift (swinging wide round corners, not stopping at once) moves
## it at most this many tiles off its route: a small offset, so it never leaves
## its tile route.
@export var slip_drift := 0.0
## Forced movement (pushes, pulls, knock-backs) carries a unit this many times
## as far on a slippery ground, fighting or not; still never onto a chasm, a
## mountain or a fluid. The three slip values are left as they are (0, 0, 1)
## on a ground that isn't slippery.
@export var slip_push_factor := 1.0
## It lies only under this fluid (an id in data/fluids/), at
## `only_under_depth`: a reef (coral, §4) only under shallow salt water. &"":
## no such rule. A load check (MapModelChecks).
@export var only_under_fluid: StringName = &""
## The depth (one of FluidData.DEPTHS) of `only_under_fluid` it lies under.
@export var only_under_depth: StringName = &""
## Never a fluid's bed: no fluid lies on it (ice, §12.3: a frozen lake or
## river is ground, never fluid). A load check (MapModelChecks).
@export var no_fluid := false
## Chars what stands on it: a kind with a charred look (`charred_arts` of a
## structure, a decoration, a tree's dead and felled stages) is drawn charred on
## it (§4.2, §5, §5.1: ash).
@export var chars := false
## The tile art of each variant, in variant order: its length is the number of
## variants (a higher variant number wraps round, §2).
@export var arts: Array[String] = []
## The name of each named variant, by variant index ("" for the plain look);
## empty when it has no named variant (§4: gravel's shingle, bare rock's
## limestone, mossy rock and sandstone, cooled lava's obsidian; grassland's two
## forest floors, painted under woods; a forest floor's name ends in `_floor`).
## Otherwise the same length as `arts`.
@export var variant_names: Array[String] = []
## Some or all of its arts are stand-ins: the nearest existing art, borrowed
## until the kind (or a named variant of it) has art of its own.
@export var arts_stand_in := false
## Its arts have a soft rim that reaches over the neighbouring tiles (sand into
## grassland): drawn after the grounds without one, so the rim lies on them.
@export var soft_rim := false
## The art a road on it is drawn with (a sand track, a cobbled street); a road
## through a mountain pass is drawn as one (MapLooks).
@export var road_art := ""
## Look of a bridge whose ends stand on it ("stone": the bridge_stone_x / _y
## arts; the look only; MapData.bridge_grounds says which ground a bridge's
## ends give it).
@export var bridge_style := ""
## Its colour in the map's plan (the editor's 2D view, the tactical map, map
## previews; MapPlan).
@export var plan_color := Color.TRANSPARENT
## Its place in lists and its index in a map's ground layer.
@export var order := 0


## The table of every ground type (data/grounds/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/grounds")
		for id in _table.ids():
			_keys.append(String(id))
			_by_index.append(_table.find(id) as GroundData)
	return _table


## Ground `id`'s data, null if there is no such ground.
static func find(id: StringName) -> GroundData:
	return table().find(id) as GroundData


## Whether there is a ground `id`.
static func exists(id: StringName) -> bool:
	return table().has(id)


## Every ground's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## How many ground types there are.
static func count() -> int:
	table()
	return _keys.size()


## The id of the ground at index `i` of a map's ground layer.
static func id_at(i: int) -> String:
	table()
	return _keys[i]


## The data of the ground at index `i` of a map's ground layer.
static func at(i: int) -> GroundData:
	table()
	return _by_index[i]


## Ground `id`'s index in a map's ground layer, -1 if there is no such ground.
static func index_of(id: String) -> int:
	table()
	return _keys.find(id)


## The mountain rock (`under_mountains`).
static func mountain_rock() -> GroundData:
	if _mountain_rock == null:
		for id in ids():
			if find(id).under_mountains:
				_mountain_rock = find(id)
	return _mountain_rock


## A mountain on it has mountain art of its own (§3.1).
func has_mountain_art() -> bool:
	return not mountain_arts.is_empty()


## How many variants it has.
func variants() -> int:
	return arts.size()


## The tile art of variant `v` (wrapping round).
func art(v: int) -> String:
	return arts[posmod(v, arts.size())]


## Its plain variants (named "", or all when none is named): the only ones
## painted from noise or picked when a tile is repainted; a named variant (a
## forest floor, shingle) is painted only where it means something (§2).
func plain_variants() -> PackedInt32Array:
	var out := PackedInt32Array()
	for v in arts.size():
		if variant_names.is_empty() or variant_names[v] == "":
			out.append(v)
	return out
