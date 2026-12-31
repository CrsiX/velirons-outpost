class_name MapModelChecks
extends RefCounted
## The map model's rules (docs/map-model-design.md §2, §3.4, §4.2, §5, §5.1,
## §12.3, §14, §15.1) checked on a MapData: its layers (MapData.levels, grounds,
## plants, ...), its villages' buildings, its objects and its spawns. `problems`
## lists every break and fixes nothing. A map that breaks one is refused when it
## loads (§15.1: model rules are format errors); the generator and the editor
## only make maps that pass. Gameplay problems (a spawn that can't reach its
## village, a missing town hall) are not model rules: MapChecks has them.
##
## Rules tied to one kind come from the kind's data (GroundData.only_under_fluid
## for coral, GroundData.no_fluid for ice, GroundData.buildable,
## DecorationData.on_fluid for the water lilies, forms_squares for the large
## stump, PlantData.giant_sizes, StructureData.footprint, the objects'
## ObjectPlacement, TreasureData.holds_item); no rule names a kind's id.
## Linear in the map's tiles (plus its buildings and objects): it runs on every
## generated map and, once the editor checks live, after every edit.
##
## An object's `near` clause (§14.1) holds where a tile beside its footprint
## (outside it) is of that kind: in the 8-neighbourhood, `mountain_foot` a
## mountain (+2), `chasm_rim` a chasm (-2), `lava` a fluid that burns
## (FluidData.burns), `water` fresh water (ObjectPlacement.WATER_FLUID), `sea`
## salt water (ObjectPlacement.SEA_FLUID), `woods` a standing tree (any stage
## but PlantData.OPEN_STAGES and FELLED_STAGES); in the 4-neighbourhood (a cliff
## lies between tiles sharing a side, §1), `cliff_foot` a tile at least two
## levels above the footprint tile beside it (a mountain beside a plain or lower
## tile counts). "Any water" is a clause of both `water` and `sea`. Object
## placement (OBJECT_PLACE) is reported, not refused, until the generator places
## objects by ObjectPlacement (docs/TODO-map-model-plan.md, step 2b).
##
## Not checked here: whether an object is reachable (§14.1; a gameplay check);
## the generator's own rules about the world's shape (§15.1: water lilies never
## on a river, rivers never run uphill, a lake is level, the rare-feature
## counts).

## A layer is not as long as the map has tiles (nothing else is checked then).
const LAYERS := &"layers"
## A value that is no kind (an index past its table, a level outside -2..+2, a
## road value other than 0 or 1, a tree stage the plant can't have, a slice
## past the villages), or a depth or variant set where its layer has no kind.
const KIND := &"kind"
## More than one of plant, fluid and structure on a tile (§2).
const EXCLUSIVE := &"exclusive"
## A plant on a ground it doesn't list (§5).
const PLANT_GROUND := &"plant_ground"
## A decoration on a ground it doesn't list (§5.1).
const DECORATION_GROUND := &"decoration_ground"
## A structure on a ground it doesn't list (§4.2).
const STRUCTURE_GROUND := &"structure_ground"
## A structure on a level it doesn't list (§4.2).
const STRUCTURE_LEVEL := &"structure_level"
## A ground that lies only under one fluid at one depth (coral) elsewhere (§4).
const GROUND_FLUID := &"ground_fluid"
## A fluid on a ground that is never a fluid's bed (ice, §12.3).
const FLUID_BED := &"fluid_bed"
## A fluid on a mountain (+2) or a chasm (-2) (§2, §6).
const FLUID_LEVEL := &"fluid_level"
## A plant or decoration on a mountain or a chasm, or a road on a mountain
## (§2; a road on a chasm is a chasm bridge, checked as one).
const HIGH_OR_CHASM := &"high_or_chasm"
## Two road tiles sharing a side across a cliff (levels more than one apart),
## not along a chasm bridge (§2, §3.3).
const ROAD_CLIFF := &"road_cliff"
## A road on a structure that blocks or has several tiles (§2, §4.2).
const ROAD_STRUCTURE := &"road_structure"
## A decoration on a road, a structure or a tree (§2).
const DECORATION_PLACE := &"decoration_place"
## A decoration on a fluid, unless its kind lies on fluid; one that does
## (the water lilies) off a shallow fluid that isn't hot (§5.1).
const DECORATION_FLUID := &"decoration_fluid"
## Giant tiles (gigantic or felled_gigantic) of one species touching on a side
## that aren't one full n×n square of a size the species may have, of one stage,
## on one level (§5).
const GIANT_SQUARE := &"giant_square"
## Tiles of a decoration that forms squares (the large stump) touching on a
## side that aren't one full n×n square of a giant size (§5.1).
const STUMP_SQUARE := &"stump_square"
## Tiles of a structure of several tiles touching on a side that aren't
## exactly one piece as its footprint is written: incomplete, turned, or two
## pieces touching (§4.2).
const STRUCTURE_PIECE := &"structure_piece"
## A structure piece of several tiles on more than one level (§4.2).
const STRUCTURE_ONE_LEVEL := &"structure_one_level"
## A structure piece of several tiles with more than one variant (§4.2).
const STRUCTURE_VARIANT := &"structure_variant"
## A chasm bridge (road on a chasm) that isn't straight and one tile wide, lies
## beside another, or is joined from the side (§3.4).
const BRIDGE_SHAPE := &"bridge_shape"
## A chasm bridge longer than Config.CHASM_BRIDGE_MAX_SPAN (§3.4).
const BRIDGE_SPAN := &"bridge_span"
## A chasm bridge whose ends aren't road tiles on its line, on one walkable
## level and one ground (§3.4).
const BRIDGE_ENDS := &"bridge_ends"
## A spawn of no kind, or on a tile its kind doesn't fit: a land spawn off a
## road tile at the map's edge, a water spawn off a deep tile of any fluid
## (§15.1).
const SPAWN := &"spawn"
## A chasm spawn off a lowland road tile beside a chasm, or one touching more
## than one chasm (a group of chasm tiles joined by their sides; §15.1).
## Beside and touching mean sharing a side.
const SPAWN_CHASM := &"spawn_chasm"
## Two of the villages' buildings and the map objects with one id (§15.1:
## they share one id space).
const ID := &"id"
## A village's building or a map object partly or wholly off the map (§2: a
## piece's tiles complete).
const FOOTPRINT := &"footprint"
## Two of the villages' buildings and map objects on one tile (§2: pieces fit
## together).
const OVERLAP := &"overlap"
## A plant, fluid, structure or decoration under a village's building, or
## road under one that isn't a gate (§15.1).
const UNDER_PIECE := &"under_piece"
## A village's building on a mountain or a chasm (§15.1: nothing but ground
## and structures there).
const PIECE_LEVEL := &"piece_level"
## A village's building on a ground that isn't buildable (GroundData.buildable).
const PIECE_GROUND := &"piece_ground"
## A plant, fluid, structure, decoration or road under a map object (§15.1).
const UNDER_OBJECT := &"under_object"
## A map object on a mountain or a chasm where its kind's placement doesn't
## list the level (§15.1; a mine stands on its mountain tile, §14.4).
const OBJECT_LEVEL := &"object_level"
## A map object off its kind's placement (§14.1): a ground it doesn't list or
## that isn't buildable where it must be, a walkable level it doesn't list, a
## `near` clause that doesn't hold, or a kind with no placement. Reported, not
## refused, for now (the class doc).
const OBJECT_PLACE := &"object_place"
## A treasure that holds an item (TreasureData.holds_item) below its min_tier,
## or with a reward other than one ordinary item of its slot (§14.2).
const ITEM_TREASURE := &"item_treasure"
## The rules a map file is not refused on yet, only reported (MapJson.read_v9
## and the bots): object placement, until the generator places objects by
## ObjectPlacement (docs/TODO-map-model-plan.md, decision 2b).
const REPORTED_ONLY: Array[StringName] = [OBJECT_PLACE]

const NO_TILE := Vector2i(-1, -1)
const EMPTY := MapData.EMPTY
## Level bytes (a level plus MapData.LEVEL_OFFSET).
const CHASM := MapData.LEVEL_OFFSET - 2
const MOUNTAIN := MapData.LEVEL_OFFSET + 2
## The neighbours a near clause looks at (§14.1: the 8-neighbourhood; the
## first four share a side, as a cliff's tiles do).
const AROUND: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
]

static var _tables: _Tables = null


## Every rule of the model `m` breaks: [{"rule": one of the rule constants,
## "tile": Vector2i (the tile, or a piece's first tile in row order; NO_TILE
## for none), "text": what is wrong}], in a fixed order; empty when `m` keeps
## them all.
static func problems(m: MapData) -> Array[Dictionary]:
	if _tables == null:
		_tables = _Tables.new()
	var run := _Run.new(m, _tables)
	run.check()
	return run.out


## The rules of `found` (problems()), each once: rule -> {"count": how many,
## "first": its first problem}.
static func summary(found: Array[Dictionary]) -> Dictionary[StringName, Dictionary]:
	var out: Dictionary[StringName, Dictionary] = {}
	for p in found:
		var rule: StringName = p["rule"]
		if out.has(rule):
			out[rule]["count"] += 1
		else:
			out[rule] = {"count": 1, "first": p}
	return out


## The near values (ObjectPlacement.NEARS) that hold around footprint `foot`
## on `m` (the class doc says how each is read): value -> true. `valid`, if
## given, marks the tiles whose values are all valid kinds (the others are
## skipped); without it every tile must be.
static func near_values(m: MapData, foot: Array[Vector2i], valid := PackedByteArray()) -> Dictionary[StringName, bool]:
	if _tables == null:
		_tables = _Tables.new()
	var near: Dictionary[StringName, bool] = {}
	var levels := m.levels
	var fluids := m.fluids
	var plants := m.plants
	var stages := m.plant_stages
	for tile in foot:
		if not m.in_bounds(tile):
			continue
		var own := m.level_at(tile)
		for i in AROUND.size():
			var nb := tile + AROUND[i]
			if not m.in_bounds(nb) or foot.has(nb):
				continue
			var k := m.index(nb)
			if not valid.is_empty() and valid[k] == 0:
				continue
			var fluid := fluids[k]
			if levels[k] == MOUNTAIN:
				near[ObjectPlacement.MOUNTAIN_FOOT] = true
			# The first four of AROUND share a side with the tile.
			if i < 4 and levels[k] - MapData.LEVEL_OFFSET - own >= 2:
				near[ObjectPlacement.CLIFF_FOOT] = true
			if levels[k] == CHASM:
				near[ObjectPlacement.CHASM_RIM] = true
			if fluid != EMPTY and _tables.fluid_burns[fluid] == 1:
				near[ObjectPlacement.LAVA] = true
			if fluid != EMPTY and fluid == _tables.water_fluid:
				near[ObjectPlacement.WATER] = true
			if fluid != EMPTY and fluid == _tables.sea_fluid:
				near[ObjectPlacement.SEA] = true
			if plants[k] != EMPTY and stages[k] != EMPTY and _tables.standing_stage[stages[k]] == 1:
				near[ObjectPlacement.WOODS] = true
	return near


## Lookups over the kind tables, built once (data is never written at
## runtime): per kind index, a byte per ground index (1: allowed), and so on.
class _Tables:
	var plant_grounds: Array[PackedByteArray] = []
	var plant_stages: Array[PackedByteArray] = []
	## Per plant, 1 for a tree species.
	var plant_tree := PackedByteArray()
	var decoration_grounds: Array[PackedByteArray] = []
	## Per decoration, 1 where it forms squares.
	var decoration_squares := PackedByteArray()
	var structure_grounds: Array[PackedByteArray] = []
	## Per structure, a byte per level byte (level + MapData.LEVEL_OFFSET).
	var structure_levels: Array[PackedByteArray] = []
	## Per structure, 1 for one of several tiles.
	var structure_landmark := PackedByteArray()
	## Per ground, the fluid index it lies only under (-1: none) and its depth.
	var ground_fluid := PackedInt32Array()
	var ground_depth := PackedInt32Array()
	## Per ground, 1 where no fluid may lie, and 1 where buildable.
	var ground_no_fluid := PackedByteArray()
	var ground_buildable := PackedByteArray()
	## Per fluid, 1 where it burns.
	var fluid_burns := PackedByteArray()
	## The fluid indices the near values `water` and `sea` mean (-1: none).
	var water_fluid := FluidData.index_of(ObjectPlacement.WATER_FLUID)
	var sea_fluid := FluidData.index_of(ObjectPlacement.SEA_FLUID)
	## Per tree stage index, 1 for a standing tree (near `woods`).
	var standing_stage := PackedByteArray()
	## Per tree stage index, 1 for a giant stage.
	var giant_stage := PackedByteArray()
	## Every giant size some species has (a large stump's sizes).
	var giant_sizes: Array[int] = []

	static func _ground_bytes(ids: Array[StringName]) -> PackedByteArray:
		var out := PackedByteArray()
		out.resize(GroundData.count())
		for id in ids:
			var i := GroundData.index_of(id)
			if i >= 0:
				out[i] = 1
		return out

	func _init() -> void:
		for i in PlantData.count():
			var plant := PlantData.at(i)
			plant_grounds.append(_ground_bytes(plant.grounds))
			plant_tree.append(1 if plant.is_tree else 0)
			var stages := PackedByteArray()
			stages.resize(PlantData.STAGES.size())
			for s in PlantData.STAGES.size():
				stages[s] = 1 if plant.allows_stage(s) else 0
			plant_stages.append(stages)
			for n in plant.giant_sizes:
				if not giant_sizes.has(n):
					giant_sizes.append(n)
		for i in DecorationData.count():
			var decoration := DecorationData.at(i)
			var grounds: Array[StringName] = []
			for id in GroundData.ids():
				if decoration.lies_on(id):
					grounds.append(id)
			decoration_grounds.append(_ground_bytes(grounds))
			decoration_squares.append(1 if decoration.forms_squares else 0)
		for i in StructureData.count():
			var structure := StructureData.at(i)
			structure_grounds.append(_ground_bytes(structure.grounds))
			structure_landmark.append(1 if structure.is_landmark() else 0)
			var levels := PackedByteArray()
			levels.resize(MOUNTAIN + 1)
			for level in structure.levels:
				if absi(level) <= MapData.LEVEL_OFFSET:
					levels[level + MapData.LEVEL_OFFSET] = 1
			structure_levels.append(levels)
		for i in GroundData.count():
			var ground := GroundData.at(i)
			var fluid := FluidData.index_of(ground.only_under_fluid) if ground.only_under_fluid != &"" else -1
			ground_fluid.append(fluid)
			ground_depth.append(FluidData.DEPTHS.find(ground.only_under_depth))
			ground_no_fluid.append(1 if ground.no_fluid else 0)
			ground_buildable.append(1 if ground.buildable else 0)
		for i in FluidData.count():
			fluid_burns.append(1 if FluidData.at(i).burns else 0)
		giant_stage.resize(PlantData.STAGES.size())
		standing_stage.resize(PlantData.STAGES.size())
		for s in PlantData.STAGES.size():
			var stage := PlantData.STAGES[s]
			giant_stage[s] = 1 if stage in PlantData.GIANT_STAGES else 0
			var lying := stage in PlantData.OPEN_STAGES or stage in PlantData.FELLED_STAGES
			standing_stage[s] = 0 if lying else 1


## One check of one map: its layers read into locals once (a member packed
## array read through another object costs a call each time).
class _Run:
	var out: Array[Dictionary] = []
	var m: MapData
	var tables: _Tables
	var side: int
	var levels: PackedByteArray
	var grounds: PackedByteArray
	var plants: PackedByteArray
	var plant_stages: PackedByteArray
	var fluids: PackedByteArray
	var fluid_depths: PackedByteArray
	var structures: PackedByteArray
	var structure_variants: PackedByteArray
	var roads: PackedByteArray
	var decorations: PackedByteArray
	## 1 on a tile whose values are all valid kinds (the other rules read only those).
	var valid: PackedByteArray
	## The tiles of giants, of square-forming decorations and of structures of
	## several tiles (index order), gathered by the tile pass for the pieces.
	var giant_tiles := PackedInt32Array()
	var stump_tiles := PackedInt32Array()
	var landmark_tiles := PackedInt32Array()
	var deep := FluidData.DEPTHS.find(&"deep")

	func _init(p_map: MapData, p_tables: _Tables) -> void:
		m = p_map
		tables = p_tables
		side = m.size

	func check() -> void:
		var all: Array[PackedByteArray] = [
			m.levels, m.grounds, m.ground_variants, m.plants, m.plant_stages, m.plant_variants, m.fluids,
			m.fluid_depths, m.structures, m.structure_variants, m.roads, m.decorations, m.decoration_variants,
			m.slice_of,
		]
		for layer in all:
			if layer.size() != side * side:
				_add(LAYERS, NO_TILE, "A layer of %d tiles on a %dx%d map" % [layer.size(), side, side])
				return
		levels = m.levels
		grounds = m.grounds
		plants = m.plants
		plant_stages = m.plant_stages
		fluids = m.fluids
		fluid_depths = m.fluid_depths
		structures = m.structures
		structure_variants = m.structure_variants
		roads = m.roads
		decorations = m.decorations
		valid = m.filled_layer(0)
		_kinds()
		_tiles()
		_road_cliffs()
		_bridges()
		_giants()
		_stumps()
		_structure_pieces()
		_spawns()
		_ids()
		_footprints()
		_pieces()
		_objects()

	func _add(rule: StringName, tile: Vector2i, text: String) -> void:
		out.append({"rule": rule, "tile": tile, "text": text})

	## Adds a problem on tile index `k`, its position after `text`.
	func _add_at(rule: StringName, k: int, text: String) -> void:
		var tile := Vector2i(k % side, k / side)
		_add(rule, tile, "%s at [%d, %d]" % [text, tile.x, tile.y])

	## Every value is a kind (or a level, a stage, a depth, a road value, a
	## slice) that exists, and depths and variants are 0 where their layer has
	## no kind; `valid` marks the tiles where all holds.
	func _kinds() -> void:
		var slices := maxi(1, m.villages.size())
		var slice_of := m.slice_of
		var plant_variants := m.plant_variants
		var decoration_variants := m.decoration_variants
		var plant_count := PlantData.count()
		var stage_count := PlantData.STAGES.size()
		var ground_count := GroundData.count()
		var fluid_count := FluidData.count()
		var depth_count := FluidData.DEPTHS.size()
		var structure_count := StructureData.count()
		var decoration_count := DecorationData.count()
		for k in side * side:
			var bad := ""
			var plant := plants[k]
			var stage := plant_stages[k]
			var fluid := fluids[k]
			var structure := structures[k]
			var decoration := decorations[k]
			if levels[k] > MOUNTAIN:
				bad = "A level outside -2..+2"
			elif grounds[k] >= ground_count:
				bad = "A ground that isn't one"
			elif plant != EMPTY and plant >= plant_count:
				bad = "A plant that isn't one"
			elif plant == EMPTY and (stage != EMPTY or plant_variants[k] != 0):
				bad = "A tree stage or plant variant without a plant"
			elif plant != EMPTY and stage != EMPTY and (stage >= stage_count or tables.plant_stages[plant][stage] == 0):
				bad = "A tree stage the plant can't have"
			elif plant != EMPTY and stage == EMPTY and tables.plant_tree[plant] == 1:
				bad = "A tree without a stage"
			elif fluid != EMPTY and (fluid >= fluid_count or fluid_depths[k] >= depth_count):
				bad = "A fluid or depth that isn't one"
			elif fluid == EMPTY and fluid_depths[k] != 0:
				bad = "A fluid depth without a fluid"
			elif structure != EMPTY and structure >= structure_count:
				bad = "A structure that isn't one"
			elif structure == EMPTY and structure_variants[k] != 0:
				bad = "A structure variant without a structure"
			elif decoration != EMPTY and decoration >= decoration_count:
				bad = "A decoration that isn't one"
			elif decoration == EMPTY and decoration_variants[k] != 0:
				bad = "A decoration variant without a decoration"
			elif roads[k] > 1:
				bad = "A road value other than yes or no"
			elif slice_of[k] >= slices:
				bad = "A slice past the villages"
			if bad == "":
				valid[k] = 1
			else:
				_add_at(KIND, k, bad)

	## The rules of one tile on its own; gathers the tiles of pieces.
	func _tiles() -> void:
		for k in side * side:
			if valid[k] == 0:
				continue
			var level := levels[k]
			var ground := grounds[k]
			var plant := plants[k]
			var fluid := fluids[k]
			var structure := structures[k]
			var decoration := decorations[k]
			var road := roads[k] == 1
			var has_plant := plant != EMPTY
			var has_fluid := fluid != EMPTY
			var has_structure := structure != EMPTY
			var has_decoration := decoration != EMPTY
			if int(has_plant) + int(has_fluid) + int(has_structure) > 1:
				_add_at(EXCLUSIVE, k, "More than one of plant, fluid and structure")
			if has_plant:
				if tables.plant_grounds[plant][ground] == 0:
					_add_at(PLANT_GROUND, k, "%s on %s" % [PlantData.id_at(plant), GroundData.id_at(ground)])
				if plant_stages[k] != EMPTY and tables.giant_stage[plant_stages[k]] == 1:
					giant_tiles.append(k)
			if has_decoration:
				if tables.decoration_grounds[decoration][ground] == 0:
					var on := GroundData.id_at(ground)
					_add_at(DECORATION_GROUND, k, "%s on %s" % [DecorationData.id_at(decoration), on])
				if tables.decoration_squares[decoration] == 1:
					stump_tiles.append(k)
			if has_structure:
				if tables.structure_grounds[structure][ground] == 0:
					var on := GroundData.id_at(ground)
					_add_at(STRUCTURE_GROUND, k, "%s on %s" % [StructureData.id_at(structure), on])
				if tables.structure_levels[structure][level] == 0:
					_add_at(STRUCTURE_LEVEL, k, "%s on level %d" % [
						StructureData.id_at(structure), level - MapData.LEVEL_OFFSET])
				if tables.structure_landmark[structure] == 1:
					landmark_tiles.append(k)
			var under := tables.ground_fluid[ground]
			if under >= 0 and (fluid != under or fluid_depths[k] != tables.ground_depth[ground]):
				var need := "%s %s" % [GroundData.at(ground).only_under_depth, FluidData.id_at(under)]
				_add_at(GROUND_FLUID, k, "%s not under %s" % [GroundData.id_at(ground), need])
			if has_fluid and tables.ground_no_fluid[ground] == 1:
				_add_at(FLUID_BED, k, "%s on %s, which is never a fluid's bed" % [
					FluidData.id_at(fluid), GroundData.id_at(ground)])
			var high_or_chasm := level == MOUNTAIN or level == CHASM
			if has_fluid and high_or_chasm:
				_add_at(FLUID_LEVEL, k, "A fluid on a mountain or a chasm")
			if (high_or_chasm and (has_plant or has_decoration)) or (road and level == MOUNTAIN):
				_add_at(HIGH_OR_CHASM, k, "A plant, decoration or road on a mountain or a chasm")
			if road and has_structure:
				if StructureData.at(structure).blocks or tables.structure_landmark[structure] == 1:
					var id := StructureData.id_at(structure)
					_add_at(ROAD_STRUCTURE, k, "A road on %s, which blocks or has several tiles" % id)
			if not has_decoration:
				continue
			var tree := has_plant and tables.plant_tree[plant] == 1
			if road or has_structure or tree:
				_add_at(DECORATION_PLACE, k, "%s on a road, a structure or a tree" % DecorationData.id_at(decoration))
			var d := DecorationData.at(decoration)
			if has_fluid and not d.on_fluid:
				_add_at(DECORATION_FLUID, k, "%s on a fluid" % DecorationData.id_at(decoration))
			elif d.on_fluid and (not has_fluid or fluid_depths[k] == deep or FluidData.at(fluid).hot):
				_add_at(DECORATION_FLUID, k, "%s off a shallow fluid that isn't hot" % DecorationData.id_at(decoration))

	## No two road tiles sharing a side across a cliff; a chasm tile's road is a
	## bridge, checked by _bridges.
	func _road_cliffs() -> void:
		var last := side * side
		for k in last:
			if roads[k] != 1 or levels[k] == CHASM or valid[k] == 0:
				continue
			if k % side < side - 1:
				_road_cliff(k, k + 1)
			if k + side < last:
				_road_cliff(k, k + side)

	func _road_cliff(k: int, nb: int) -> void:
		if roads[nb] != 1 or levels[nb] == CHASM or valid[nb] == 0:
			return
		if absi(levels[k] - levels[nb]) > 1:
			_add_at(ROAD_CLIFF, k, "Road across a cliff")

	## Chasm bridges (§3.4): every chasm tile with road. A bridge tile has road
	## neighbours on one axis only (else BRIDGE_SHAPE); its run along the axis
	## with more of them is checked once, from its first tile: its span and its
	## ends.
	func _bridges() -> void:
		for k in side * side:
			if roads[k] != 1 or levels[k] != CHASM or valid[k] == 0:
				continue
			var tile := Vector2i(k % side, k / side)
			var along_x := int(m.road_at(tile + Vector2i.LEFT)) + int(m.road_at(tile + Vector2i.RIGHT))
			var along_y := int(m.road_at(tile + Vector2i.UP)) + int(m.road_at(tile + Vector2i.DOWN))
			if along_x > 0 and along_y > 0:
				_add_at(BRIDGE_SHAPE, k, "A chasm bridge that isn't straight and one tile wide, or another beside it")
			if along_x == 0 and along_y == 0:
				_add_at(BRIDGE_ENDS, k, "A chasm bridge without road at its ends")
				continue
			var step := Vector2i.RIGHT if along_x >= along_y else Vector2i.DOWN
			if _bridge_tile(tile - step):
				continue
			var length := 0
			while _bridge_tile(tile + step * length):
				length += 1
			if length > Config.CHASM_BRIDGE_MAX_SPAN:
				var most := Config.CHASM_BRIDGE_MAX_SPAN
				_add_at(BRIDGE_SPAN, k, "A chasm bridge %d tiles long, more than %d" % [length, most])
			var a := tile - step
			var b := tile + step * length
			var ends_ok := (
				m.road_at(a) and m.road_at(b) and valid[m.index(a)] == 1 and valid[m.index(b)] == 1
				and absi(m.level_at(a)) <= 1 and m.level_at(a) == m.level_at(b)
				and grounds[m.index(a)] == grounds[m.index(b)]
			)
			if not ends_ok:
				_add_at(BRIDGE_ENDS, k, "A chasm bridge whose ends aren't road on one walkable level and ground")

	func _bridge_tile(tile: Vector2i) -> bool:
		return m.road_at(tile) and m.levels[m.index(tile)] == CHASM

	## Giants: each species' giant tiles touching on a side, whatever their
	## giant stage, form one full n×n square of one of its giant sizes, of one
	## stage, on one level (§5).
	func _giants() -> void:
		for piece in _pieces_of(giant_tiles, plants):
			var first: int = piece["first"]
			var plant := PlantData.at(plants[first])
			var width: int = piece["width"]
			var what := "A giant %s" % PlantData.id_at(plants[first])
			if not piece["square"] or width < 2 or not plant.giant_sizes.has(width):
				_add_at(GIANT_SQUARE, first, what + " that isn't one full square of a size its species may have")
			elif piece["stages"] > 1:
				_add_at(GIANT_SQUARE, first, what + " of two giant stages touching")
			elif piece["levels"] > 1:
				_add_at(GIANT_SQUARE, first, what + " on more than one level")

	## Decorations that form squares (the large stump): one full n×n square of
	## a size some species' giants may have (§5.1).
	func _stumps() -> void:
		for piece in _pieces_of(stump_tiles, decorations):
			var first: int = piece["first"]
			var width: int = piece["width"]
			if not piece["square"] or width < 2 or not tables.giant_sizes.has(width):
				_add_at(STUMP_SQUARE, first, "A %s that isn't one full square of a giant's size" % (
					DecorationData.id_at(decorations[first])))

	## Structures of several tiles: each piece exactly its footprint as written
	## (never turned), on one level, of one variant; pieces of one kind never
	## touch on a side (§4.2).
	func _structure_pieces() -> void:
		for piece in _pieces_of(landmark_tiles, structures):
			var first: int = piece["first"]
			var s := StructureData.at(structures[first])
			var what := "A %s" % StructureData.id_at(structures[first])
			var box: Vector2i = piece["box"]
			var full: bool = piece["full"]
			if not full or box != s.footprint:
				var turned := full and box == Vector2i(s.footprint.y, s.footprint.x)
				var why := "turned" if turned else "incomplete, or touching another of its kind"
				_add_at(STRUCTURE_PIECE, first, "%s %s (%dx%d)" % [what, why, s.footprint.x, s.footprint.y])
				continue
			if piece["levels"] > 1:
				_add_at(STRUCTURE_ONE_LEVEL, first, what + " on more than one level")
			if piece["variants"] > 1:
				_add_at(STRUCTURE_VARIANT, first, what + " of more than one variant")

	## The pieces among `tiles` (in index order): tiles joined on a side with
	## the same value in `key`. Each {"first" (its first tile's index, row
	## order), "box" (its bounding box's size), "full" (it fills its box),
	## "square" (a full square box), "width", and how many "levels", tree
	## "stages" and structure "variants" its tiles have}. Each tile is visited
	## once.
	func _pieces_of(tiles: PackedInt32Array, key: PackedByteArray) -> Array[Dictionary]:
		var found: Array[Dictionary] = []
		if tiles.is_empty():
			return found
		# 1: one of `tiles` not yet visited.
		var open := m.filled_layer(0)
		for k in tiles:
			open[k] = 1
		for k in tiles:
			if open[k] == 0:
				continue
			open[k] = 0
			var queue := PackedInt32Array([k])
			var head := 0
			var lo := Vector2i(k % side, k / side)
			var hi := lo
			var level_set := {}
			var stage_set := {}
			var variant_set := {}
			var value := key[k]
			while head < queue.size():
				var c := queue[head]
				head += 1
				var x := c % side
				var y := c / side
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
				level_set[levels[c]] = true
				stage_set[plant_stages[c]] = true
				variant_set[structure_variants[c]] = true
				if x > 0 and open[c - 1] == 1 and key[c - 1] == value:
					open[c - 1] = 0
					queue.append(c - 1)
				if x < side - 1 and open[c + 1] == 1 and key[c + 1] == value:
					open[c + 1] = 0
					queue.append(c + 1)
				if y > 0 and open[c - side] == 1 and key[c - side] == value:
					open[c - side] = 0
					queue.append(c - side)
				if y < side - 1 and open[c + side] == 1 and key[c + side] == value:
					open[c + side] = 0
					queue.append(c + side)
			var box := hi - lo + Vector2i.ONE
			var full := queue.size() == box.x * box.y
			found.append({
				"first": k, "box": box, "full": full, "square": full and box.x == box.y,
				"width": box.x, "levels": level_set.size(), "stages": stage_set.size(),
				"variants": variant_set.size(),
			})
		return found

	## Spawn tiles (§15.1): a land spawn on a road tile at the map's edge, a
	## water spawn on a deep tile of any fluid, a chasm spawn on a lowland road
	## tile beside exactly one chasm.
	func _spawns() -> void:
		var chasms := PackedInt32Array()
		for sp in m.spawns:
			var tile: Vector2i = sp["position"]
			var kind := str(sp["kind"])
			var at := tile if m.in_bounds(tile) else NO_TILE
			var where := "%s spawn [%d, %d]" % [kind.capitalize(), tile.x, tile.y]
			match kind:
				MapData.SPAWN_LAND:
					if not m.in_bounds(tile) or not m.is_edge(tile) or not m.road_at(tile):
						_add(SPAWN, at, where + " isn't a road tile at the map's edge")
				MapData.SPAWN_WATER:
					if m.fluid_depth_at(tile) != deep:
						_add(SPAWN, at, where + " isn't on a deep fluid")
				MapData.SPAWN_CHASM:
					if chasms.is_empty():
						chasms = _chasm_groups()
					_chasm_spawn(tile, where, chasms)
				_:
					_add(SPAWN, at, "A spawn of a kind that isn't one (\"%s\") at [%d, %d]" % [kind, tile.x, tile.y])

	func _chasm_spawn(tile: Vector2i, where: String, chasms: PackedInt32Array) -> void:
		if not m.in_bounds(tile) or not m.road_at(tile) or m.level_at(tile) != -1:
			_add(SPAWN_CHASM, tile if m.in_bounds(tile) else NO_TILE, where + " isn't on a lowland road tile")
			return
		var touched := {}
		for nb in MapData.neighbors4(tile):
			if m.in_bounds(nb) and chasms[m.index(nb)] >= 0:
				touched[chasms[m.index(nb)]] = true
		if touched.size() != 1:
			_add(SPAWN_CHASM, tile, where + " touches %d chasms, not one" % touched.size())

	## Per tile, its chasm's number (chasm tiles joined by their sides), -1
	## off a chasm.
	func _chasm_groups() -> PackedInt32Array:
		var out := PackedInt32Array()
		out.resize(side * side)
		out.fill(-1)
		var groups := 0
		for k in side * side:
			if levels[k] != CHASM or out[k] >= 0:
				continue
			out[k] = groups
			var queue := PackedInt32Array([k])
			var head := 0
			while head < queue.size():
				var c := queue[head]
				head += 1
				var x := c % side
				for nb: int in [c - 1 if x > 0 else -1, c + 1 if x < side - 1 else -1, c - side, c + side]:
					if nb >= 0 and nb < side * side and levels[nb] == CHASM and out[nb] < 0:
						out[nb] = groups
						queue.append(nb)
			groups += 1
		return out

	## No id twice among the villages' buildings and the map objects (§15.1).
	func _ids() -> void:
		var seen := {}
		var things: Array[Dictionary] = m.all_buildings()
		things.append_array(m.objects)
		for thing in things:
			var id := int(thing.get("id", 0))
			var tile: Vector2i = thing["position"]
			if seen.has(id):
				_add(ID, tile if m.in_bounds(tile) else NO_TILE, "A %s at [%d, %d] with id %d, which %s has too" % [
					str(thing["kind"]).replace("_", " "), tile.x, tile.y, id, seen[id]])
			else:
				seen[id] = "a %s" % str(thing["kind"]).replace("_", " ")

	## Every village's building and map object on the map and on tiles of its
	## own.
	func _footprints() -> void:
		var taken := {}
		for b in m.all_buildings():
			var at: Vector2i = b["position"]
			_footprint("A %s at [%d, %d]" % [str(b["kind"]).replace("_", " "), at.x, at.y],
				at, MapData.building_footprint(b), taken)
		for o in m.objects:
			var at: Vector2i = o["position"]
			_footprint("A %s at [%d, %d]" % [str(o["kind"]), at.x, at.y], at, MapData.object_footprint(o), taken)

	func _footprint(what: String, at: Vector2i, tiles: Array[Vector2i], taken: Dictionary) -> void:
		var off := false
		for tile in tiles:
			if not m.in_bounds(tile):
				off = true
				continue
			if taken.has(tile):
				_add(OVERLAP, tile, "%s on the same tile as %s" % [what, taken[tile]])
			else:
				taken[tile] = what.to_lower()
		if off:
			_add(FOOTPRINT, at if m.in_bounds(at) else NO_TILE, what + " lies partly off the map")

	## Under the villages' buildings: level and ground only, road only under a
	## gate, a buildable ground, never a mountain or a chasm (§15.1).
	func _pieces() -> void:
		for b in m.all_buildings():
			var kind := str(b["kind"])
			for tile in MapData.building_footprint(b):
				if not m.in_bounds(tile) or valid[m.index(tile)] == 0:
					continue
				var k := m.index(tile)
				var covers := plants[k] != EMPTY or fluids[k] != EMPTY or structures[k] != EMPTY
				if covers or decorations[k] != EMPTY or (roads[k] == 1 and kind != BuildingData.GATE):
					_add_at(UNDER_PIECE, k, "More than level and ground (road only under a gate) under a " + kind)
				if levels[k] == MOUNTAIN or levels[k] == CHASM:
					_add_at(PIECE_LEVEL, k, "A %s on a mountain or a chasm" % kind)
				if tables.ground_buildable[grounds[k]] == 0:
					_add_at(PIECE_GROUND, k, "A %s on %s, which isn't buildable" % [kind, GroundData.id_at(grounds[k])])

	## Under the map objects: level and ground only, never a mountain or a
	## chasm unless their placement lists it; on their placement (reported); and
	## item-giving treasures only at their min_tier, with only their item (§14).
	func _objects() -> void:
		for o in m.objects:
			var anchor: Vector2i = o["position"]
			var kind := str(o["kind"])
			var what := "A %s at [%d, %d]" % [kind, anchor.x, anchor.y]
			var placement := _placement(o)
			if placement == null:
				_add(OBJECT_PLACE, anchor, what + " of a kind with no placement")
			var foot := MapData.object_footprint(o)
			var place_ok := true
			for tile in foot:
				if not m.in_bounds(tile) or valid[m.index(tile)] == 0:
					continue
				var k := m.index(tile)
				var covers := plants[k] != EMPTY or fluids[k] != EMPTY or structures[k] != EMPTY
				if covers or decorations[k] != EMPTY or roads[k] == 1:
					_add_at(UNDER_OBJECT, k, "More than level and ground under a " + kind)
				var level := levels[k] - MapData.LEVEL_OFFSET
				var allowed := placement != null and placement.allows_level(level)
				if (levels[k] == MOUNTAIN or levels[k] == CHASM) and not allowed:
					_add_at(OBJECT_LEVEL, k, "A %s on a mountain or a chasm" % kind)
				elif placement != null and place_ok:
					var ground := StringName(GroundData.id_at(grounds[k]))
					if not allowed or not placement.stands_on(ground):
						place_ok = false
						_add_at(OBJECT_PLACE, k, "A %s on %s, level %d, which its kind doesn't list" % [
							kind, ground, level])
			if placement != null and place_ok:
				var missing := _near_missing(placement, foot)
				if missing != "":
					_add(OBJECT_PLACE, anchor, "%s not near %s" % [what, missing])
			if kind == MapJson.TREASURE:
				_item_treasure(o, what)

	## The placement of object `o`'s kind (ObjectPlacement): a treasure's, a
	## lair theme's (by its art) or an unlock site's own, else its map object
	## kind's (data/object_placements/); null if none.
	func _placement(o: Dictionary) -> ObjectPlacement:
		var kind := str(o["kind"])
		if kind == MapJson.TREASURE:
			var treasure := TreasureData.find(StringName(str(o.get("treasure", ""))))
			return treasure.placement if treasure else null
		if kind == MapJson.LAIR:
			var theme := LairThemeData.find(StringName(str(o.get("art", "")).trim_suffix("_big")))
			return theme.placement if theme else null
		if kind == MapJson.UNLOCK:
			var site := UnlockSiteData.find(StringName(str(o.get("site", ""))))
			return site.placement if site else null
		return ObjectPlacement.find(StringName(kind)) if ObjectPlacement.exists(StringName(kind)) else null

	## The first of `placement`'s near clauses that doesn't hold around `foot`
	## (its values joined by " or "), "" when all hold.
	func _near_missing(placement: ObjectPlacement, foot: Array[Vector2i]) -> String:
		if placement.near.is_empty():
			return ""
		var near := MapModelChecks.near_values(m, foot, valid)
		for clause in placement.near:
			var holds := false
			for value in clause:
				holds = holds or near.has(StringName(value))
			if not holds:
				return " or ".join(clause)
		return ""

	func _item_treasure(o: Dictionary, what: String) -> void:
		var d := TreasureData.find(StringName(str(o.get("treasure", ""))))
		if d == null or not d.holds_item:
			return
		var anchor: Vector2i = o["position"]
		if int(o.get("tier", 1)) < d.min_tier:
			_add(ITEM_TREASURE, anchor, "%s below tier %d" % [what, d.min_tier])
		var reward: Dictionary = o.get("reward", {})
		for key: String in reward:
			if key != MapJson.EQUIPMENT_REWARD:
				_add(ITEM_TREASURE, anchor, "%s with a %s reward: it holds only its item" % [what, key])
				return
		if reward.has(MapJson.EQUIPMENT_REWARD):
			var id := StringName(str(reward[MapJson.EQUIPMENT_REWARD]))
			if not ItemData.ordinary(id) or ItemData.find(id).slot != d.item_slot:
				_add(ITEM_TREASURE, anchor, "%s holding %s, not an ordinary item of its slot" % [what, id])
