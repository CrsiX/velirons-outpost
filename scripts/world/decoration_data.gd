class_name DecorationData
extends Resource
## One decoration kind (docs/map-model-design.md §5.1 Decorations and every map
## type's decorations): a small, non-living, walkable thing on a tile (a
## boulder, bones). Only a look: it blocks neither walking nor building, and a
## building clears it. A decoration lies only on its grounds (`lies_on`) and
## never on a road, a structure, a tree or a fluid, except a kind that lies on
## fluid (`on_fluid`, the water lilies); it may share a tile with a low plant
## (§2). The id ("fallen_branches") is what map files ("decor") and code name.
## Values in data/decorations/<id>.tres: the numbers of every table are in
## data/, single tunable values in config.gd. Never written at runtime.
##
## Not used by the map yet: the map still works through zones (ZoneData) and
## its props until the layered map model is built (docs/TODO-map-model-plan.md).

static var _table: DataTable
static var _by_index: Array[DecorationData] = []
static var _keys: Array[String] = []
## Every ground some tree species may stand on (`tree_grounds`), set when first
## asked for.
static var _tree_grounds: Dictionary[StringName, bool] = {}
static var _tree_grounds_built := false

## What the player calls it ("Fallen branches").
@export var display_name := ""
## The grounds it may lie on (ids in data/grounds/), besides those `any_ground`
## and `tree_grounds` give; empty when one of them says it all.
@export var grounds: Array[StringName] = []
## It may lie on every ground (the boulder).
@export var any_ground := false
## It may lie on every ground some tree species may stand on (PlantData): the
## stumps, which are what a used-up tree leaves (§5.1).
@export var tree_grounds := false
## It lies on a fluid, not on dry land: only on shallow fluid that isn't hot
## (FluidData.hot; the water lilies). Its grounds are then the fluid's bed.
## Every other kind never lies on a fluid (§2).
@export var on_fluid := false
## Its tiles that touch on a side form one piece, a full n×n square with n one
## of the giant sizes a tree species has (PlantData.giant_sizes): the large
## stump a giant leaves (§5.1).
@export var forms_squares := false
## Its art of each variant, in variant order: its length is the number of
## variants (a higher variant number wraps round, §2).
@export var arts: Array[String] = []
## Its arts are stand-ins: the nearest existing art, borrowed until the kind
## has art of its own.
@export var arts_stand_in := false
## Its charred look, drawn instead of `arts` on a ground that chars
## (GroundData.chars): its art of each variant, wrapping round as `arts` do;
## set for each kind §5.1 draws charred (the stumps), empty for the rest.
@export var charred_arts: Array[String] = []
## Its charred arts are stand-ins, as `arts_stand_in`.
@export var charred_arts_stand_in := false
## Its place in lists and its index in a map's decoration layer.
@export var order := 0


## The table of every decoration kind (data/decorations/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/decorations")
		for id in _table.ids():
			_keys.append(String(id))
			_by_index.append(_table.find(id) as DecorationData)
	return _table


## Decoration `id`'s data, null if there is no such decoration.
static func find(id: StringName) -> DecorationData:
	return table().find(id) as DecorationData


## Whether there is a decoration `id`.
static func exists(id: StringName) -> bool:
	return table().has(id)


## Every decoration's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## How many decoration kinds there are.
static func count() -> int:
	table()
	return _keys.size()


## The id of the decoration at index `i` of a map's decoration layer.
static func id_at(i: int) -> String:
	table()
	return _keys[i]


## The data of the decoration at index `i` of a map's decoration layer.
static func at(i: int) -> DecorationData:
	table()
	return _by_index[i]


## Decoration `id`'s index in a map's decoration layer, -1 if there is no such
## decoration.
static func index_of(id: String) -> int:
	table()
	return _keys.find(id)


## Every ground some tree species may stand on, built from PlantData once.
static func _trees_grounds() -> Dictionary[StringName, bool]:
	if not _tree_grounds_built:
		_tree_grounds_built = true
		for id in PlantData.ids():
			var plant := PlantData.find(id)
			if plant.is_tree:
				for g in plant.grounds:
					_tree_grounds[g] = true
	return _tree_grounds


## Whether it may lie on ground `ground` (for a kind `on_fluid`, the bed of
## the fluid it lies on).
func lies_on(ground: StringName) -> bool:
	if any_ground or ground in grounds:
		return true
	return tree_grounds and _trees_grounds().has(ground)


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
