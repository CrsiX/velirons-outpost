extends RefCounted
## Small hand-built maps for MapModelChecks (mapgen_bot): each breaks one rule
## of the map model once (docs/map-model-design.md §2, §3.4, §4.2, §5, §5.1,
## §12.3, §14, §15.1) and must give exactly that rule; one map holding a bit of
## everything the rules allow must give none. The kinds are picked from the
## tables by what the rule is about (a low plant that doesn't grow on the base
## ground, a structure of several tiles that isn't square...), never by copying
## a kind's values here.

const SIZE := 12
## The passing map's size: room for everything the rules allow.
const PASSING_SIZE := 16
## The ground every case map starts with (an id the map format names).
const BASE := &"grassland"
## Where most cases break their rule.
const SPOT := Vector2i(3, 3)


## Every case: [passed (bool), what it checks].
static func run() -> Array[Array]:
	var out: Array[Array] = []
	_layers_and_kinds(out)
	_tile_rules(out)
	_decorations(out)
	_squares(out)
	_structure_pieces(out)
	_bridges(out)
	_spawns_and_footprints(out)
	_pieces(out)
	_objects(out)
	_near(out)
	_passing(out)
	return out


# --- the cases --------------------------------------------------------------------------------

static func _layers_and_kinds(out: Array[Array]) -> void:
	var m := _blank()
	var short := PackedByteArray()
	short.resize(SIZE)
	m.levels = short
	_expect(out, m, MapModelChecks.LAYERS, "a layer shorter than the map")

	var e := MapData.EMPTY
	var low := _low_plant(true)
	var tree := _tree_without_giants()
	var gigantic := PlantData.stage_index(PlantData.GIANT_STAGES[0])
	var grown := PlantData.stage_index(&"grown")
	# Each: what, then the [layer, value] pairs written on SPOT.
	var kinds: Array[Array] = [
		["a level outside -2..+2", [[&"levels", MapData.LEVEL_OFFSET * 2 + 1]]],
		["a ground index past the table", [[&"grounds", GroundData.count()]]],
		["a plant index past the table", [[&"plants", PlantData.count()]]],
		["a tree stage without a plant", [[&"plant_stages", grown]]],
		["a plant variant without a plant", [[&"plant_variants", 1]]],
		["a giant stage on a species without giants", [[&"plants", tree], [&"plant_stages", gigantic]]],
		["a tree stage past the stages", [[&"plants", tree], [&"plant_stages", PlantData.STAGES.size()]]],
		["a tree without a stage", [[&"plants", tree], [&"plant_stages", e]]],
		["a low plant with a stage", [[&"plants", low], [&"plant_stages", grown]]],
		["a fluid index past the table", [[&"fluids", FluidData.count()]]],
		["a depth past the depths", [[&"fluids", 0], [&"fluid_depths", FluidData.DEPTHS.size()]]],
		["a fluid depth without a fluid", [[&"fluid_depths", 1]]],
		["a structure index past the table", [[&"structures", StructureData.count()]]],
		["a structure variant without a structure", [[&"structure_variants", 1]]],
		["a decoration index past the table", [[&"decorations", DecorationData.count()]]],
		["a decoration variant without a decoration", [[&"decoration_variants", 1]]],
		["a road value other than 0 or 1", [[&"roads", 2]]],
		["a slice past the villages", [[&"slice_of", 1]]],
	]
	for case in kinds:
		m = _blank()
		for pair: Array in case[1]:
			_put(m, pair[0], SPOT, pair[1])
		_expect(out, m, MapModelChecks.KIND, case[0])

	m = _blank()
	_put(m, &"plants", SPOT, low)
	_put(m, &"fluids", SPOT, 0)
	_expect(out, m, MapModelChecks.EXCLUSIVE, "a plant and a fluid on one tile")


static func _tile_rules(out: Array[Array]) -> void:
	var m := _blank()
	_put(m, &"plants", SPOT, _low_plant(false))
	_expect(out, m, MapModelChecks.PLANT_GROUND, "a low plant on a ground it doesn't list")

	m = _blank()
	var s := _structure(func(d: StructureData) -> bool: return not d.is_landmark() and not d.stands_on(BASE))
	_put(m, &"structures", SPOT, s)
	_expect(out, m, MapModelChecks.STRUCTURE_GROUND, "a structure on a ground it doesn't list")

	m = _blank()
	s = _structure(func(d: StructureData) -> bool: return not d.is_landmark() and d.levels.size() < 5)
	var level := 0
	for l in range(-2, 3):
		if not StructureData.at(s).allows_level(l):
			level = l
	_single(m, s, SPOT)
	_put_level(m, SPOT, level)
	_expect(out, m, MapModelChecks.STRUCTURE_LEVEL, "a structure on a level it doesn't list")

	m = _blank()
	_put_ground(m, SPOT, _under_ground())
	_expect(out, m, MapModelChecks.GROUND_FLUID, "a ground that lies only under a fluid (coral) on dry land")

	m = _blank()
	_put_ground(m, SPOT, _no_fluid_ground())
	_put(m, &"fluids", SPOT, 0)
	_expect(out, m, MapModelChecks.FLUID_BED, "a fluid on a ground that is never a fluid's bed (ice)")

	for at: int in [2, -2]:
		m = _blank()
		_put(m, &"fluids", SPOT, 0)
		_put_level(m, SPOT, at)
		_expect(out, m, MapModelChecks.FLUID_LEVEL, "a fluid on level %d" % at)

	m = _blank()
	_put(m, &"plants", SPOT, _low_plant(true))
	_put_level(m, SPOT, -2)
	_expect(out, m, MapModelChecks.HIGH_OR_CHASM, "a plant on a chasm")

	m = _blank()
	_put(m, &"roads", SPOT, 1)
	_put_level(m, SPOT, 2)
	_expect(out, m, MapModelChecks.HIGH_OR_CHASM, "a road on a mountain")

	m = _blank()
	_put(m, &"roads", SPOT, 1)
	_put(m, &"roads", SPOT + Vector2i.RIGHT, 1)
	_put_level(m, SPOT, -1)
	_put_level(m, SPOT + Vector2i.RIGHT, 1)
	_expect(out, m, MapModelChecks.ROAD_CLIFF, "two road tiles side by side across a cliff")

	m = _blank()
	_single(m, _structure(func(d: StructureData) -> bool: return not d.is_landmark() and d.blocks), SPOT)
	_put(m, &"roads", SPOT, 1)
	_expect(out, m, MapModelChecks.ROAD_STRUCTURE, "a road on a blocking structure")

	m = _blank()
	var walkable := _structure(func(d: StructureData) -> bool: return d.is_landmark() and not d.levels.has(2))
	_landmark(m, walkable, Vector2i(2, 2), StructureData.at(walkable).footprint)
	_put(m, &"roads", Vector2i(2, 2), 1)
	_expect(out, m, MapModelChecks.ROAD_STRUCTURE, "a road on a structure of several tiles")


static func _decorations(out: Array[Array]) -> void:
	var m := _blank()
	_put(m, &"decorations", SPOT, _decoration(false))
	_expect(out, m, MapModelChecks.DECORATION_GROUND, "a decoration on a ground it doesn't list")

	m = _blank()
	_put(m, &"decorations", SPOT, _decoration(true))
	_put(m, &"roads", SPOT, 1)
	_expect(out, m, MapModelChecks.DECORATION_PLACE, "a decoration on a road")

	m = _blank()
	var tree := _tree_without_giants()
	_put(m, &"plants", SPOT, tree)
	_put(m, &"plant_stages", SPOT, PlantData.stage_index(&"grown"))
	var decoration := _decoration_on(PlantData.at(tree).grounds[0])
	_put_ground(m, SPOT, PlantData.at(tree).grounds[0])
	_put(m, &"decorations", SPOT, decoration)
	_expect(out, m, MapModelChecks.DECORATION_PLACE, "a decoration on a tree")

	m = _blank()
	var s := _structure(func(d: StructureData) -> bool: return not d.is_landmark())
	_single(m, s, SPOT)
	_put(m, &"decorations", SPOT, _decoration_on(StructureData.at(s).grounds[0]))
	_expect(out, m, MapModelChecks.DECORATION_PLACE, "a decoration on a structure")

	m = _blank()
	_put(m, &"decorations", SPOT, _decoration(true))
	_put(m, &"fluids", SPOT, _fluid(false))
	_expect(out, m, MapModelChecks.DECORATION_FLUID, "a decoration that doesn't lie on fluid on a fluid")

	m = _blank()
	var lilies := _fluid_decoration()
	_put(m, &"decorations", SPOT, lilies)
	_put_ground(m, SPOT, _ground_of(DecorationData.at(lilies)))
	_put(m, &"fluids", SPOT, _fluid(true))
	_expect(out, m, MapModelChecks.DECORATION_FLUID, "a decoration lying on fluid (lilies) on a hot fluid")

	m = _blank()
	_put(m, &"decorations", SPOT, lilies)
	_put_ground(m, SPOT, _ground_of(DecorationData.at(lilies)))
	_expect(out, m, MapModelChecks.DECORATION_FLUID, "a decoration lying on fluid (lilies) on dry land")


static func _squares(out: Array[Array]) -> void:
	var species := _giant_species()
	var plant := PlantData.at(species)
	var gigantic := PlantData.stage_index(PlantData.GIANT_STAGES[0])
	var felled := PlantData.stage_index(PlantData.GIANT_STAGES[1])
	var n: int = plant.giant_sizes[0]
	var m := _blank()
	_giant(m, species, gigantic, SPOT, 1)
	_expect(out, m, MapModelChecks.GIANT_SQUARE, "a gigantic tree of one tile")

	m = _blank()
	_giant(m, species, gigantic, SPOT, n)
	_put_level(m, SPOT, 1)
	_expect(out, m, MapModelChecks.GIANT_SQUARE, "a giant on two levels")

	m = _blank()
	_giant(m, species, gigantic, SPOT, n)
	_giant(m, species, gigantic, SPOT + Vector2i(n, 0), n)
	_expect(out, m, MapModelChecks.GIANT_SQUARE, "two giants of one species touching on a side")

	m = _blank()
	_giant(m, species, gigantic, SPOT, n)
	_giant(m, species, felled, SPOT + Vector2i(n, 0), n)
	_expect(out, m, MapModelChecks.GIANT_SQUARE, "a gigantic and a felled giant of one species touching on a side")

	m = _blank()
	_giant(m, species, gigantic, SPOT, n)
	_put(m, &"plant_stages", SPOT, felled)
	_expect(out, m, MapModelChecks.GIANT_SQUARE, "one giant square of two giant stages")

	m = _blank()
	var stump := _square_decoration()
	_put(m, &"decorations", SPOT, stump)
	_put_ground(m, SPOT, _ground_of(DecorationData.at(stump)))
	_expect(out, m, MapModelChecks.STUMP_SQUARE, "a large stump of one tile")


static func _structure_pieces(out: Array[Array]) -> void:
	var square := _structure(func(d: StructureData) -> bool: return d.is_landmark() and d.footprint.x == d.footprint.y)
	var foot := StructureData.at(square).footprint
	var m := _blank()
	_landmark(m, square, Vector2i(2, 2), foot)
	_put(m, &"structures", Vector2i(2, 2), MapData.EMPTY)
	_expect(out, m, MapModelChecks.STRUCTURE_PIECE, "a structure of several tiles missing a tile")

	m = _blank()
	_landmark(m, square, Vector2i(1, 1), foot)
	_landmark(m, square, Vector2i(1 + foot.x, 1), foot)
	_expect(out, m, MapModelChecks.STRUCTURE_PIECE, "two pieces of one structure kind touching on a side")

	var long := _structure(func(d: StructureData) -> bool: return d.footprint.x != d.footprint.y)
	m = _blank()
	var turned := Vector2i(StructureData.at(long).footprint.y, StructureData.at(long).footprint.x)
	_landmark(m, long, Vector2i(2, 2), turned)
	_expect(out, m, MapModelChecks.STRUCTURE_PIECE, "a non-square structure turned")

	var two_levels := _structure(func(d: StructureData) -> bool: return d.is_landmark() and d.levels.size() > 1)
	m = _blank()
	var data := StructureData.at(two_levels)
	_landmark(m, two_levels, Vector2i(2, 2), data.footprint)
	_put_level(m, Vector2i(2, 2), data.levels[1])
	_expect(out, m, MapModelChecks.STRUCTURE_ONE_LEVEL, "a structure of several tiles on two levels")

	m = _blank()
	_landmark(m, square, Vector2i(2, 2), foot)
	_put(m, &"structure_variants", Vector2i(2, 2), 1)
	_expect(out, m, MapModelChecks.STRUCTURE_VARIANT, "a structure of several tiles of two variants")


static func _bridges(out: Array[Array]) -> void:
	var m := _blank()
	_bridge(m, Vector2i(2, 3), Vector2i.RIGHT, 1)
	_bridge(m, Vector2i(2, 4), Vector2i.RIGHT, 1)
	_expect(out, m, MapModelChecks.BRIDGE_SHAPE, "two chasm bridges side by side")

	m = _blank()
	_bridge(m, Vector2i(2, 3), Vector2i.RIGHT, 1)
	_put(m, &"roads", Vector2i(3, 4), 1)
	_expect(out, m, MapModelChecks.BRIDGE_SHAPE, "a road joining a chasm bridge from the side")

	m = _blank()
	_bridge(m, Vector2i(1, 3), Vector2i.RIGHT, Config.CHASM_BRIDGE_MAX_SPAN + 1)
	_expect(out, m, MapModelChecks.BRIDGE_SPAN, "a chasm bridge longer than the longest span")

	m = _blank()
	_bridge(m, Vector2i(3, 1), Vector2i.DOWN, Config.CHASM_BRIDGE_MAX_SPAN + 1)
	_expect(out, m, MapModelChecks.BRIDGE_SPAN, "a chasm bridge along y longer than the longest span")

	m = _blank()
	_bridge(m, Vector2i(2, 3), Vector2i.RIGHT, 1)
	_put_level(m, Vector2i(4, 3), 1)
	_expect(out, m, MapModelChecks.BRIDGE_ENDS, "a chasm bridge whose ends are on two levels")

	m = _blank()
	_bridge(m, Vector2i(2, 3), Vector2i.RIGHT, 1)
	_put_ground(m, Vector2i(4, 3), _other_ground())
	_expect(out, m, MapModelChecks.BRIDGE_ENDS, "a chasm bridge whose ends are of two grounds")

	m = _blank()
	_bridge(m, Vector2i(2, 3), Vector2i.RIGHT, 1)
	_put(m, &"roads", Vector2i(4, 3), 0)
	_expect(out, m, MapModelChecks.BRIDGE_ENDS, "a chasm bridge missing an end")


static func _spawns_and_footprints(out: Array[Array]) -> void:
	var m := _blank()
	m.spawns = [_spawn(MapData.SPAWN_LAND, Vector2i(0, 5))]
	_expect(out, m, MapModelChecks.SPAWN, "a land spawn off a road")

	m = _blank()
	_put(m, &"roads", Vector2i(5, 5), 1)
	m.spawns = [_spawn(MapData.SPAWN_LAND, Vector2i(5, 5))]
	_expect(out, m, MapModelChecks.SPAWN, "a land spawn on a road off the map's edge")

	m = _blank()
	m.spawns = [_spawn(MapData.SPAWN_WATER, Vector2i(5, 5))]
	_expect(out, m, MapModelChecks.SPAWN, "a water spawn off a deep fluid")

	m = _blank()
	_put(m, &"roads", Vector2i(0, 5), 1)
	m.spawns = [_spawn("flying", Vector2i(0, 5))]
	_expect(out, m, MapModelChecks.SPAWN, "a spawn of no kind")

	m = _blank()
	_put(m, &"roads", SPOT, 1)
	_put_level(m, SPOT + Vector2i.DOWN, -2)
	m.spawns = [_spawn(MapData.SPAWN_CHASM, SPOT)]
	_expect(out, m, MapModelChecks.SPAWN_CHASM, "a chasm spawn on a plain road tile beside a chasm")

	m = _blank()
	_put(m, &"roads", SPOT, 1)
	_put_level(m, SPOT, -1)
	_put_level(m, SPOT + Vector2i.LEFT, -2)
	_put_level(m, SPOT + Vector2i.RIGHT, -2)
	m.spawns = [_spawn(MapData.SPAWN_CHASM, SPOT)]
	_expect(out, m, MapModelChecks.SPAWN_CHASM, "a chasm spawn touching two chasms")

	m = _blank()
	var camp := {"id": 1, "kind": String(MapJson.CAMP), "position": SPOT + Vector2i.RIGHT, "size": 1}
	m.villages = [_village([_hut(SPOT, 1)])]
	m.objects = [camp]
	_expect(out, m, MapModelChecks.ID, "a hut and a camp with one id")

	m = _blank()
	m.objects = [_lair(m, Vector2i(SIZE - 1, 4))]
	_expect(out, m, MapModelChecks.FOOTPRINT, "a 2x2 lair partly off the map")

	m = _blank()
	m.villages = [_village([_hut(Vector2i(-1, 4))])]
	_expect(out, m, MapModelChecks.FOOTPRINT, "a hut off the map")

	m = _blank()
	m.villages = [_village([_hut(SPOT, 1)])]
	m.objects = [{"id": 2, "kind": String(MapJson.CAMP), "position": SPOT, "size": 1}]
	_expect(out, m, MapModelChecks.OVERLAP, "a hut and a camp on one tile")


static func _pieces(out: Array[Array]) -> void:
	var m := _blank()
	m.villages = [_village([_hut(SPOT)])]
	_put(m, &"plants", SPOT, _low_plant(true))
	_expect(out, m, MapModelChecks.UNDER_PIECE, "a plant under a hut")

	m = _blank()
	m.villages = [_village([_hut(SPOT)])]
	_put(m, &"roads", SPOT, 1)
	_expect(out, m, MapModelChecks.UNDER_PIECE, "a road under a hut")

	m = _blank()
	m.villages = [_village([_hut(SPOT)])]
	_put_level(m, SPOT, 2)
	_expect(out, m, MapModelChecks.PIECE_LEVEL, "a hut on a mountain")

	m = _blank()
	m.villages = [_village([_hut(SPOT)])]
	_put_ground(m, SPOT, _unbuildable_ground())
	_expect(out, m, MapModelChecks.PIECE_GROUND, "an abandoned village's hut on an unbuildable ground")


static func _objects(out: Array[Array]) -> void:
	var camp := ObjectPlacement.find(MapJson.CAMP)
	var m := _blank()
	m.objects = [{"id": 1, "kind": String(MapJson.CAMP), "position": SPOT, "size": 1}]
	_put(m, &"roads", SPOT, 1)
	_put_level(m, SPOT, camp.levels[0])
	_expect(out, m, MapModelChecks.UNDER_OBJECT, "a camp on a road")

	m = _blank()
	m.objects = [{"id": 1, "kind": String(MapJson.CAMP), "position": SPOT, "size": 1}]
	_put_level(m, SPOT, 2 if not camp.allows_level(2) else -2)
	_expect(out, m, MapModelChecks.OBJECT_LEVEL, "a camp on a level off the walkable ones")

	var picky := _treasure_kind(func(d: TreasureData) -> bool:
		return d.placement != null and not d.placement.stands_on(BASE) and d.placement.near.is_empty())
	m = _blank()
	var o := _treasure(m, picky, SPOT, picky.min_tier, {})
	_put_ground(m, SPOT, BASE)
	m.objects = [o]
	_expect(out, m, MapModelChecks.OBJECT_PLACE, "a treasure on a ground its kind doesn't list")

	# The kind the passing map puts beside a tree, here with none.
	var by_woods := _woods_treasure()
	m = _blank()
	m.objects = [_treasure(m, by_woods, SPOT, by_woods.min_tier, {})]
	_expect(out, m, MapModelChecks.OBJECT_PLACE, "a treasure near woods with no tree beside it")

	var unplaced := _treasure_kind(func(d: TreasureData) -> bool: return d.placement == null)
	m = _blank()
	m.objects = [{"kind": String(MapJson.TREASURE), "treasure": _id_of(unplaced), "position": SPOT, "size": 1, "tier": 1}]
	_expect(out, m, MapModelChecks.OBJECT_PLACE, "a treasure of a kind with no placement")

	var item := _treasure_kind(func(d: TreasureData) -> bool: return d.holds_item)
	m = _blank()
	m.objects = [_treasure(m, item, SPOT, item.min_tier - 1, {})]
	_expect(out, m, MapModelChecks.ITEM_TREASURE, "an item-giving treasure below its min_tier")

	m = _blank()
	m.objects = [_treasure(m, item, SPOT, item.min_tier, {"gold": 5})]
	_expect(out, m, MapModelChecks.ITEM_TREASURE, "an item-giving treasure with a gold reward")

	m = _blank()
	var other_slot := _item(func(d: ItemData, id: StringName) -> bool:
		return ItemData.ordinary(id) and d.slot != item.item_slot)
	m.objects = [_treasure(m, item, SPOT, item.min_tier, {MapJson.EQUIPMENT_REWARD: String(other_slot)})]
	_expect(out, m, MapModelChecks.ITEM_TREASURE, "an item-giving treasure holding an item of another slot")

	m = _blank()
	var plain := String(ItemData.default_id(item.item_slot))
	m.objects = [_treasure(m, item, SPOT, item.min_tier, {MapJson.EQUIPMENT_REWARD: plain})]
	_expect(out, m, MapModelChecks.ITEM_TREASURE, "an item-giving treasure holding its slot's default")


## One map with what the rules allow: chasm bridges of the longest span along x
## and y, giants of one species corner to corner (one felled), a large stump, a
## structure of several tiles at the map's edge, a road on a one-tile structure
## that doesn't block, a row of blocking one-tile structures, lilies, coral
## under its fluid, a decoration in a low plant, a road slope, a land spawn, a
## chasm spawn, water spawns on deep water and deep lava, a 2x2 lair, a cave lair at a mountain's foot, a treasure near
## woods beside a tree, a mine on its mountain, a gate on road, an abandoned
## village's hut, an item treasure at its tier with its item.
static func _passing(out: Array[Array]) -> void:
	var m := _blank(PASSING_SIZE)
	var last := PASSING_SIZE - 1
	var span := Config.CHASM_BRIDGE_MAX_SPAN
	_bridge(m, Vector2i(0, 0), Vector2i.RIGHT, span)
	_bridge(m, Vector2i(last, 0), Vector2i.DOWN, span)
	var species := _giant_species()
	var n: int = PlantData.at(species).giant_sizes[0]
	_giant(m, species, PlantData.stage_index(PlantData.GIANT_STAGES[0]), Vector2i(0, 3), n)
	_giant(m, species, PlantData.stage_index(PlantData.GIANT_STAGES[1]), Vector2i(n, 3 + n), n)
	var stump := _square_decoration()
	for dy in n:
		for dx in n:
			var s := Vector2i(0, 9) + Vector2i(dx, dy)
			_put(m, &"decorations", s, stump)
			_put_ground(m, s, _ground_of(DecorationData.at(stump)))
	var landmark := _structure(func(d: StructureData) -> bool: return d.is_landmark())
	var foot := StructureData.at(landmark).footprint
	_landmark(m, landmark, Vector2i(PASSING_SIZE, PASSING_SIZE) - foot, foot)
	var stall := Vector2i(6, 8)
	_single(m, _structure(func(d: StructureData) -> bool: return not d.is_landmark() and not d.blocks), stall)
	_put(m, &"roads", stall, 1)
	var house := _structure(func(d: StructureData) -> bool: return not d.is_landmark() and d.blocks)
	for x in range(5, 8):
		_single(m, house, Vector2i(x, 10))
	var lilies := Vector2i(10, 1)
	_put(m, &"decorations", lilies, _fluid_decoration())
	_put_ground(m, lilies, _ground_of(DecorationData.at(_fluid_decoration())))
	_put(m, &"fluids", lilies, _fluid(false))
	var reef := Vector2i(10, 3)
	var coral := GroundData.find(_under_ground())
	_put_ground(m, reef, _under_ground())
	_put(m, &"fluids", reef, FluidData.index_of(coral.only_under_fluid))
	_put(m, &"fluid_depths", reef, FluidData.DEPTHS.find(coral.only_under_depth))
	var boulder := Vector2i(8, 8)
	_put(m, &"plants", boulder, _low_plant(true))
	_put(m, &"decorations", boulder, _decoration(true))
	_put(m, &"roads", Vector2i(3, 14), 1)
	_put(m, &"roads", Vector2i(4, 14), 1)
	_put_level(m, Vector2i(4, 14), 1)
	var deep := Vector2i(10, 5)
	_put(m, &"fluids", deep, _fluid(false))
	_put(m, &"fluid_depths", deep, FluidData.DEPTHS.find(&"deep"))
	var lava := Vector2i(10, 7)
	_put(m, &"fluids", lava, _burning_fluid())
	_put(m, &"fluid_depths", lava, FluidData.DEPTHS.find(&"deep"))
	var lowland := Vector2i(8, 1)
	_put(m, &"roads", lowland, 1)
	_put_level(m, lowland, -1)
	_put_level(m, lowland + Vector2i.DOWN, -2)
	_put_level(m, lowland + Vector2i.DOWN * 2, -2)
	m.spawns = [
		_spawn(MapData.SPAWN_LAND, Vector2i(0, 0)), _spawn(MapData.SPAWN_CHASM, lowland),
		_spawn(MapData.SPAWN_WATER, deep), _spawn(MapData.SPAWN_WATER, lava),
	]
	var mine := Vector2i(12, 9)
	_put_level(m, mine, ObjectPlacement.find(MapJson.MINE).levels[0])
	var gate := Vector2i(1, 12)
	_put(m, &"roads", gate, 1)
	var wall_gate := _hut(gate, 1)
	wall_gate["kind"] = String(BuildingData.GATE)
	m.villages = [_village([wall_gate]), _village([_hut(Vector2i(9, 12), 2)])]
	m.played = 1
	var item := _treasure_kind(func(d: TreasureData) -> bool: return d.holds_item)
	var weapon := _item(func(d: ItemData, id: StringName) -> bool:
		return ItemData.ordinary(id) and d.slot == item.item_slot)
	m.objects = [
		{"kind": String(MapJson.MINE), "position": mine, "size": 1, "front": mine + Vector2i.LEFT},
		_treasure(m, item, Vector2i(6, 12), item.min_tier, {MapJson.EQUIPMENT_REWARD: String(weapon)}),
		_lair(m, Vector2i(5, 4)),
		_cave(m, Vector2i(12, 6), Vector2i(13, 6)),
		_by_tree(m, Vector2i(3, 12), Vector2i(3, 13)),
	]
	for i in m.objects.size():
		m.objects[i]["id"] = i + 3
	var found := MapModelChecks.problems(m)
	out.append([found.is_empty(), "a map of what the rules allow breaks none (%s)" % _texts(found)])


## Each near value (ObjectPlacement.NEARS) is read from the layers: a map with
## only its feature beside a one-tile footprint gives exactly that value; a
## sapling, a felled tree and a cliff only corner to corner give none.
static func _near(out: Array[Array]) -> void:
	var at := Vector2i(5, 5)
	var side := at + Vector2i.RIGHT
	var corner := at + Vector2i.ONE
	var tree := _tree_without_giants()
	var grown := PlantData.stage_index(&"grown")
	# Per value, the [layer, tile, value] writes that make it hold.
	var makes: Dictionary[StringName, Array] = {
		ObjectPlacement.MOUNTAIN_FOOT: [[&"levels", corner, MapData.LEVEL_OFFSET + 2]],
		ObjectPlacement.CLIFF_FOOT: [
			[&"levels", at, MapData.LEVEL_OFFSET - 1], [&"levels", side, MapData.LEVEL_OFFSET + 1],
		],
		ObjectPlacement.CHASM_RIM: [[&"levels", corner, MapData.LEVEL_OFFSET - 2]],
		ObjectPlacement.LAVA: [[&"fluids", corner, _burning_fluid()]],
		ObjectPlacement.WATER: [[&"fluids", corner, FluidData.index_of(ObjectPlacement.WATER_FLUID)]],
		ObjectPlacement.SEA: [[&"fluids", corner, FluidData.index_of(ObjectPlacement.SEA_FLUID)]],
		ObjectPlacement.WOODS: [[&"plants", corner, tree], [&"plant_stages", corner, grown]],
	}
	for value in ObjectPlacement.NEARS:
		if not makes.has(value):
			out.append([false, "near %s: no case makes it hold" % value])
			continue
		var m := _blank()
		for write: Array in makes[value]:
			_put(m, write[0], write[1], write[2])
		var near := MapModelChecks.near_values(m, [at])
		out.append([near.keys() == [value], "near %s holds alone beside its feature (%s)" % [value, near.keys()]])
	var lying: Array[StringName] = PlantData.OPEN_STAGES.duplicate()
	lying.append_array(PlantData.FELLED_STAGES)
	for stage in lying:
		if not PlantData.at(tree).allows_stage(PlantData.stage_index(stage)):
			continue
		var m := _blank()
		_put(m, &"plants", corner, tree)
		_put(m, &"plant_stages", corner, PlantData.stage_index(stage))
		var near := MapModelChecks.near_values(m, [at])
		out.append([near.is_empty(), "a %s tree beside it isn't woods (%s)" % [stage, near.keys()]])
	var m := _blank()
	_put_level(m, at, -1)
	_put_level(m, corner, 1)
	var cliff := MapModelChecks.near_values(m, [at])
	out.append([cliff.is_empty(), "a cliff only corner to corner isn't a cliff's foot (%s)" % [cliff.keys()]])


# --- building the maps ------------------------------------------------------------------------

static func _expect(out: Array[Array], m: MapData, rule: StringName, what: String) -> void:
	var found := MapModelChecks.problems(m)
	var rules := {}
	for p in found:
		rules[p["rule"]] = true
	var ok := rules.size() == 1 and rules.has(rule)
	out.append([ok, "%s breaks exactly %s (%s)" % [what, rule, _texts(found)]])


static func _texts(found: Array[Dictionary]) -> String:
	var texts: Array[String] = []
	for p in found:
		texts.append("%s: %s" % [p["rule"], p["text"]])
	return "; ".join(texts) if not texts.is_empty() else "none"


## A map of BASE ground on level 0, nothing else.
static func _blank(size := SIZE) -> MapData:
	var m := MapData.new(size)
	m.grounds = m.filled_layer(GroundData.index_of(BASE))
	return m


static func _put(m: MapData, layer: StringName, t: Vector2i, value: int) -> void:
	var a: PackedByteArray = m.get(layer)
	a[m.index(t)] = value
	m.set(layer, a)


static func _put_level(m: MapData, t: Vector2i, level: int) -> void:
	_put(m, &"levels", t, level + MapData.LEVEL_OFFSET)


static func _put_ground(m: MapData, t: Vector2i, ground: StringName) -> void:
	_put(m, &"grounds", t, GroundData.index_of(ground))


## A giant of `species` at stage index `stage`, an n×n square from `corner`, on
## its species' first ground.
static func _giant(m: MapData, species: int, stage: int, corner: Vector2i, n: int) -> void:
	for dy in n:
		for dx in n:
			var t := corner + Vector2i(dx, dy)
			_put(m, &"plants", t, species)
			_put(m, &"plant_stages", t, stage)
			_put_ground(m, t, PlantData.at(species).grounds[0])


## One-tile structure `s` on `t`, on its first ground and level.
static func _single(m: MapData, s: int, t: Vector2i) -> void:
	_landmark(m, s, t, Vector2i.ONE)


## Structure `s` over `box` from `corner`, on its first ground and level.
static func _landmark(m: MapData, s: int, corner: Vector2i, box: Vector2i) -> void:
	var data := StructureData.at(s)
	for dy in box.y:
		for dx in box.x:
			var t := corner + Vector2i(dx, dy)
			_put(m, &"structures", t, s)
			_put_ground(m, t, data.grounds[0])
			_put_level(m, t, data.levels[0])


## A road from `start` along `step`: one end tile, `span` chasm tiles with
## road, the other end tile.
static func _bridge(m: MapData, start: Vector2i, step: Vector2i, span: int) -> void:
	for i in span + 2:
		var t := start + step * i
		_put(m, &"roads", t, 1)
		if i > 0 and i <= span:
			_put_level(m, t, -2)


## A finished hut at `t` with `id`, as a village's `buildings` list it.
static func _hut(t: Vector2i, id := 1) -> Dictionary:
	return {
		"id": id, "kind": String(BuildingData.HUT), "position": t, "flip": false, "material": "stone",
		"upgrade": 1, "hp": 1.0, "construction": 1.0,
	}


## A village of `buildings` (all MapModelChecks reads of it).
static func _village(buildings: Array[Dictionary]) -> Dictionary:
	return {"buildings": buildings}


static func _spawn(kind: String, t: Vector2i) -> Dictionary:
	return {"kind": kind, "position": t}


static func _treasure(m: MapData, d: TreasureData, t: Vector2i, tier: int, reward: Dictionary) -> Dictionary:
	if not d.placement.grounds.is_empty():
		_put_ground(m, t, d.placement.grounds[0])
	_put_level(m, t, d.placement.levels[0])
	var o := {"id": 1, "kind": String(MapJson.TREASURE), "treasure": _id_of(d), "position": t, "size": 1, "tier": tier}
	if not reward.is_empty():
		o["reward"] = reward
	return o


## A 2x2 lair (anchored at its top-left tile) of a theme without a near
## clause, on its theme's ground where the map has room.
static func _lair(m: MapData, t: Vector2i) -> Dictionary:
	var theme: StringName = &""
	for id in LairThemeData.ids():
		if LairThemeData.find(id).placement.near.is_empty():
			theme = id
			break
	var place := LairThemeData.find(theme).placement
	for tile in MapData.footprint(t, 2):
		if m.in_bounds(tile) and not place.grounds.is_empty():
			_put_ground(m, tile, place.grounds[0])
	var art := String(theme) + "_big"
	return {"id": 1, "kind": String(MapJson.LAIR), "art": art, "position": t, "size": 2, "front": t + Vector2i.UP}


## A cave lair on `t` (a theme near a mountain's foot), with a mountain on
## `mountain` beside it.
static func _cave(m: MapData, t: Vector2i, mountain: Vector2i) -> Dictionary:
	var theme: StringName = &""
	for id in LairThemeData.ids():
		var place := LairThemeData.find(id).placement
		if place.grounds.is_empty() and _clauses_all_have(place, ObjectPlacement.MOUNTAIN_FOOT):
			theme = id
			break
	_put_level(m, mountain, 2)
	return {"id": 1, "kind": String(MapJson.LAIR), "art": String(theme), "position": t, "size": 1, "front": t + Vector2i.LEFT}


## A treasure near woods on `t`, with a grown tree on `tree` beside it.
static func _by_tree(m: MapData, t: Vector2i, tree: Vector2i) -> Dictionary:
	var d := _woods_treasure()
	var species := _tree_without_giants()
	_put(m, &"plants", tree, species)
	_put(m, &"plant_stages", tree, PlantData.stage_index(&"grown"))
	_put_ground(m, tree, PlantData.at(species).grounds[0])
	return _treasure(m, d, t, d.min_tier, {})


# --- picking kinds by what a rule is about ---------------------------------------------------------

## A low plant that grows on BASE (or doesn't).
static func _low_plant(grows: bool) -> int:
	for i in PlantData.count():
		var p := PlantData.at(i)
		if not p.is_tree and p.grows_on(BASE) == grows:
			return i
	push_error("no low plant that %s on %s" % ["grows" if grows else "doesn't grow", BASE])
	return 0


static func _tree_without_giants() -> int:
	for i in PlantData.count():
		if PlantData.at(i).is_tree and PlantData.at(i).giant_sizes.is_empty():
			return i
	push_error("no tree species without giants")
	return 0


## A plain decoration (not on fluid, not in squares) that lies on BASE (or doesn't).
static func _decoration(lies: bool) -> int:
	for i in DecorationData.count():
		var d := DecorationData.at(i)
		if not d.on_fluid and not d.forms_squares and d.lies_on(BASE) == lies:
			return i
	push_error("no plain decoration that %s on %s" % ["lies" if lies else "doesn't lie", BASE])
	return 0


## A plain decoration that lies on `ground`.
static func _decoration_on(ground: StringName) -> int:
	for i in DecorationData.count():
		var d := DecorationData.at(i)
		if not d.on_fluid and not d.forms_squares and d.lies_on(ground):
			return i
	push_error("no plain decoration on %s" % ground)
	return 0


static func _fluid_decoration() -> int:
	for i in DecorationData.count():
		if DecorationData.at(i).on_fluid:
			return i
	push_error("no decoration that lies on fluid")
	return 0


static func _square_decoration() -> int:
	for i in DecorationData.count():
		if DecorationData.at(i).forms_squares:
			return i
	push_error("no decoration that forms squares")
	return 0


## The first ground decoration `d` lies on.
static func _ground_of(d: DecorationData) -> StringName:
	for id in GroundData.ids():
		if d.lies_on(id):
			return id
	return BASE


static func _structure(fits: Callable) -> int:
	for i in StructureData.count():
		if fits.call(StructureData.at(i)):
			return i
	push_error("no structure kind fits the case")
	return 0


static func _giant_species() -> int:
	for i in PlantData.count():
		if not PlantData.at(i).giant_sizes.is_empty():
			return i
	push_error("no species with giants")
	return 0


## A fluid that is hot (or isn't).
static func _fluid(hot: bool) -> int:
	for i in FluidData.count():
		if FluidData.at(i).hot == hot:
			return i
	push_error("no fluid that is%s hot" % ("" if hot else "n't"))
	return 0


## A ground that lies only under one fluid (coral).
static func _under_ground() -> StringName:
	for id in GroundData.ids():
		if GroundData.find(id).only_under_fluid != &"":
			return id
	push_error("no ground that lies only under a fluid")
	return BASE


## A ground that is never a fluid's bed (ice).
static func _no_fluid_ground() -> StringName:
	for id in GroundData.ids():
		if GroundData.find(id).no_fluid:
			return id
	push_error("no ground that is never a fluid's bed")
	return BASE


## A ground that isn't buildable and has no rule of its own about fluids.
static func _unbuildable_ground() -> StringName:
	for id in GroundData.ids():
		var g := GroundData.find(id)
		if not g.buildable and g.only_under_fluid == &"":
			return id
	push_error("no unbuildable ground")
	return BASE


## A ground other than BASE without a rule of its own about fluids.
static func _other_ground() -> StringName:
	for id in GroundData.ids():
		if id != BASE and GroundData.find(id).only_under_fluid == &"":
			return id
	return BASE


static func _treasure_kind(fits: Callable) -> TreasureData:
	for id in TreasureData.ids():
		if fits.call(TreasureData.find(id)):
			return TreasureData.find(id)
	push_error("no treasure kind fits the case")
	return null


static func _item(fits: Callable) -> StringName:
	for id in ItemData.ids():
		if fits.call(ItemData.find(id), id):
			return id
	push_error("no item fits the case")
	return &""


## A treasure kind (not item-giving) whose every near clause holds beside a tree.
static func _woods_treasure() -> TreasureData:
	return _treasure_kind(func(d: TreasureData) -> bool:
		return (
			d.placement != null and not d.holds_item and not d.placement.near.is_empty()
			and _clauses_all_have(d.placement, ObjectPlacement.WOODS)
		))


static func _clauses_all_have(place: ObjectPlacement, value: StringName) -> bool:
	if place.near.is_empty():
		return false
	for clause in place.near:
		if not clause.has(String(value)):
			return false
	return true


static func _burning_fluid() -> int:
	for i in FluidData.count():
		if FluidData.at(i).burns:
			return i
	push_error("no fluid that burns")
	return 0


static func _id_of(d: TreasureData) -> String:
	for id in TreasureData.ids():
		if TreasureData.find(id) == d:
			return String(id)
	return ""
