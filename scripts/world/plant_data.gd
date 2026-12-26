class_name PlantData
extends Resource
## One plant kind (docs/map-model-design.md §5 Plants and every map type's plant
## section): a tree species, which a tile holds with one of the tree stages
## (STAGES), or a low plant (meadow, scrub, cactus, ...), which has no stage. A
## plant stands only on its listed grounds. The id ("wild_apple") is what map
## files and code name. Values in data/plants/<id>.tres: the numbers of every
## table are in data/, single tunable values in config.gd. Never written at
## runtime.
##
## Moving reads it (MapData.is_passable, walk_factor); the rest of the map
## still works through zones (ZoneData) and its props until the layered map
## model is built (docs/TODO-map-model-plan.md).
## A species has one chop time (`chop_time`; §2: a variant never changes
## behaviour). Today's per-art Config.TREE_CHOP_TIME goes once the map reads
## PlantData (a later step), so this table is then the one source.
##
## How its arts are drawn: a tree's are sprites standing on the tile; a low
## plant's are tile overlays on the ground (`drawn_as_tile`) or sprites.

## The tree stages, in the doc's order, as map files write them. Code passes a
## stage as its index here, the way a packed plant layer holds it.
const STAGES: Array[StringName] = [
	&"sapling", &"young", &"grown", &"ancient", &"gigantic", &"felled_gigantic", &"dead", &"felled",
]
## The stages of a giant covering a square of tiles: only for a species with
## `giant_sizes`.
const GIANT_STAGES: Array[StringName] = [&"gigantic", &"felled_gigantic"]
## The stages that don't block the way (a sapling can be built over); every
## other stage blocks.
const OPEN_STAGES: Array[StringName] = [&"sapling"]
## The stages of a tree that lies felled (a fallen trunk, not a standing tree).
const FELLED_STAGES: Array[StringName] = [&"felled_gigantic", &"felled"]
## The tree stages drawn charred on a ground that chars (§5 "Burnt"): a dead
## or a felled tree.
const CHARRED_STAGES: Array[StringName] = [&"dead", &"felled"]
## The tree groups: a wood is of one group (§11.4, §13.5).
const GROUPS: Array[StringName] = [&"needle", &"leaf"]

static var _table: DataTable
static var _by_index: Array[PlantData] = []
static var _keys: Array[String] = []

## What the player calls it ("Wild apple").
@export var display_name := ""
## A tree species (with a stage), not a low plant.
@export var is_tree := false
## A tree's group, one of GROUPS, by look; &"" for the palms.
@export var group: StringName = &""
## The grounds it may stand on (ids in data/grounds/).
@export var grounds: Array[StringName] = []
## The sizes n of the n×n square it may cover as a giant (§5); empty: no giants.
@export var giant_sizes: Array[int] = []
## A tree's art of each variant at each of its stages, keyed by stage. The
## grown stage's list gives the number of variants; a stage with fewer arts
## wraps round. Giant stages only with `giant_sizes`. Its lists are
## PackedStringArray, not Array[String] like `arts`, because a typed
## dictionary's values can't be a typed array.
@export var stage_arts: Dictionary[StringName, PackedStringArray] = {}
## The tree stages whose arts are stand-ins: the nearest existing art,
## borrowed until the species has art of its own at that stage.
@export var stand_in_stages: Array[StringName] = []
## Seconds of chopping a grown tree of the species takes (today's
## Config.TREE_CHOP_TIME); its wood follows from it, as today
## (Config.FORESTER_MATERIAL_PER_TRIP per Config.FORESTER_CHOP_SESSION). Other
## stages scale it by Config.TREE_STAGE_WOOD.
@export var chop_time := 0.0
## A low plant's art of each variant, in variant order: its length is the
## number of variants.
@export var arts: Array[String] = []
## A low plant's arts are tile overlays drawn on the ground, as a ground's
## are (meadow, heath); otherwise sprites standing on the tile (cactus, reeds).
## Always false for a tree, whose arts are sprites.
@export var drawn_as_tile := false
## A low plant's arts are stand-ins: the nearest existing art, borrowed until
## the kind has art of its own.
@export var arts_stand_in := false
## The name of each named variant, by variant index; empty when it has none
## (the flower field's colours, §13.5). Otherwise as long as its variants.
@export var variant_names: Array[String] = []
## A tree's charred look at each of CHARRED_STAGES, keyed by stage, drawn
## instead of `stage_arts` on a ground that chars (GroundData.chars; §5
## "Burnt"): wrapping round as `stage_arts` do. Needed only by a species that
## may stand on such a ground; empty otherwise and for a low plant.
@export var charred_arts: Dictionary[StringName, PackedStringArray] = {}
## Its charred arts are stand-ins: the nearest existing art, borrowed until the
## species has charred art of its own.
@export var charred_arts_stand_in := false
## A low plant's walking speed factor (trees block the way).
@export var walk := 1.0
## Its place in lists and its index in a map's plant layer.
@export var order := 0


## The table of every plant kind (data/plants/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/plants")
		for id in _table.ids():
			_keys.append(String(id))
			_by_index.append(_table.find(id) as PlantData)
	return _table


## Plant `id`'s data, null if there is no such plant.
static func find(id: StringName) -> PlantData:
	return table().find(id) as PlantData


## Whether there is a plant `id`.
static func exists(id: StringName) -> bool:
	return table().has(id)


## Every plant's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## How many plant kinds there are.
static func count() -> int:
	table()
	return _keys.size()


## The id of the plant at index `i` of a map's plant layer.
static func id_at(i: int) -> String:
	table()
	return _keys[i]


## The data of the plant at index `i` of a map's plant layer.
static func at(i: int) -> PlantData:
	table()
	return _by_index[i]


## Plant `id`'s index in a map's plant layer, -1 if there is no such plant.
static func index_of(id: String) -> int:
	table()
	return _keys.find(id)


## Tree stage `stage`'s index in STAGES, -1 if there is no such stage.
static func stage_index(stage: StringName) -> int:
	return STAGES.find(stage)


## Whether it may stand on ground `ground`.
func grows_on(ground: StringName) -> bool:
	return ground in grounds


## Whether a tile of it blocks the way at stage index `stage` (see STAGES; a
## low plant passes 0 and never blocks).
func blocks(stage: int) -> bool:
	if not is_tree:
		return false
	_check_stage(stage)
	return STAGES[stage] not in OPEN_STAGES


## Whether the species may be at stage index `stage` (giant stages only with
## `giant_sizes`). A low plant has no stage.
func allows_stage(stage: int) -> bool:
	if not is_tree:
		return false
	_check_stage(stage)
	return STAGES[stage] not in GIANT_STAGES or not giant_sizes.is_empty()


## How many variants it has.
func variants() -> int:
	if is_tree:
		return stage_arts.get(&"grown", PackedStringArray()).size()
	return arts.size()


## Its plain variants (named "", or all when none is named): the only ones
## painted from noise or picked when a tile is repainted; a named variant (a
## flower field's colour) is painted only on purpose (§2).
func plain_variants() -> PackedInt32Array:
	var out := PackedInt32Array()
	for v in variants():
		if variant_names.is_empty() or variant_names[v] == "":
			out.append(v)
	return out


## The art of variant `v` (wrapping round), at stage index `stage` for a tree,
## which must be a stage it may have (`allows_stage`). A low plant has no stage
## and ignores it (pass 0).
func art(v: int, stage: int) -> String:
	if not is_tree:
		return arts[posmod(v, arts.size())]
	assert(allows_stage(stage), "tree stage %s is not allowed here" % STAGES[stage])
	var list: PackedStringArray = stage_arts[STAGES[stage]]
	return list[posmod(v, list.size())]


## A tree's charred art of variant `v` (wrapping round) at stage index `stage`,
## which must be one of CHARRED_STAGES that it has `charred_arts` for: drawn on
## a ground that chars (GroundData.chars).
func charred_art(v: int, stage: int) -> String:
	_check_stage(stage)
	assert(charred_arts.has(STAGES[stage]), "no charred arts at tree stage %s" % STAGES[stage])
	var list: PackedStringArray = charred_arts[STAGES[stage]]
	return list[posmod(v, list.size())]


## Seconds of chopping one tile of the tree takes at stage index `stage`; its
## wood follows from it (see `chop_time`). 0 for a low plant.
func stage_chop_time(stage: int) -> float:
	if not is_tree:
		return 0.0
	_check_stage(stage)
	return chop_time * Config.TREE_STAGE_WOOD[STAGES[stage]]


func _check_stage(stage: int) -> void:
	assert(stage >= 0 and stage < STAGES.size(), "tree stage index %d is not one of STAGES" % stage)
