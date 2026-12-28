class_name MapData
extends RefCounted
## Pure tile data: terrain, zones, fog, and which building occupies which tile.
## Terrain says what a tile does (buildable, road...); the zone (ZoneData
## index) how it looks and what grows there. Beside them, the map model's
## layers (level, ground, plants, fluid, structure, road, decoration;
## docs/map-model-design.md §2), derived from them by LegacyMap. The game reads
## the layers (moving, building, trees, roads, a farm's soil; buildable_at,
## has_tree, ...; the map is drawn from them, MapLooks). Its spawns and
## villages' buildings come from `spawns` and the villages' `buildings` lists.
## The generator, the map editor and the map tools work on the old fields
## (get_terrain, is_road, zone, terrain_*, home_spawns, village_layout...); the
## editor's views draw the layers, which it fills again after every edit.

enum Terrain { GRASS, ROAD, FOREST, DESERT, MOUNTAIN, WATER, SHALLOW, LAVA }

## The version of to_bytes()'s layout, its "format". Bytes without one are
## version 1. Raise it with every change of the layout.
const PACKED_FORMAT := 2
## The parts of a packed map that may be missing: they are then empty.
const PACKED_OPTIONAL: Array[String] = ["meta", "water_spawns"]
## The steps to the 4 tiles around one, in neighbors4()'s order. Searches over
## many tiles loop over these: neighbors4() makes a new array at every call.
## The order decides ties, so another one gives other maps and other routes.
const NEIGHBORS_4: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
## The steps to the 8 tiles around one: the 4 straight ones, then the diagonal
## ones. The order decides ties here too.
const NEIGHBORS_8: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
]
## A kind layer's value on a tile that holds no such kind (no plant, no
## fluid...). Every other value is the kind's index in its table (its `order`).
const EMPTY := 255
## The level layer holds a tile's level plus this, so -2..+2 fit in a byte.
const LEVEL_OFFSET := 2
## A spawn's kind (`spawns`; §15.1), as the map format names it.
const SPAWN_LAND := "land"
const SPAWN_WATER := "water"
const SPAWN_CHASM := "chasm"

var size: int
var terrain: PackedByteArray
## Fog: 1 = explored (terrain known). "watched" = currently under surveillance.
var explored: PackedByteArray
var watched: PackedByteArray
## Vector2i -> Building (multi-tile buildings are registered on every tile).
var buildings: Dictionary = {}
## The first village's walls (single player: the only one; see `villages`).
var village_rect: Rect2i
## Gates of every played village.
var gates: Array[Vector2i] = []
## One entry per village, the played ones first (`played`): {"center":
## Vector2i, "rect": Rect2i, "gates": Array[Vector2i], "slice": int,
## "home_spawns": Array[Vector2i] (edge road tiles its own wave comes from;
## LegacyMap's input for `spawns`), "buildings": [{"id", "kind", "position"
## (the footprint's top-left tile), "flip", "material" (only for a kind the
## map places, BuildingData.placed_by_map), "upgrade", "hp", "construction"}]
## (§15.1; LegacyMap makes them from `village_layout`)}.
var villages: Array[Dictionary] = []
## Pairs of village ids joined by a road (co-op maps).
var village_links: Array[Vector2i] = []
## Planned village pieces: [{kind, tile (Building.footprint's anchor), flip,
## material, owner (village id)}], LegacyMap's input for the villages'
## `buildings`.
var village_layout: Array[Dictionary] = []
## Tall terrain props (trees on forest, peaks on mountains): tile -> art name.
var props: Dictionary = {}
## Zone per tile (ZoneData index: the zone's place in order).
var zones: PackedByteArray
## Small walkable props (reeds, boulders, cacti): tile -> art. Cleared by buildings.
var decor: Dictionary = {}
## Road tiles over water or lava: tile -> [art ("bridge_<style>_x" / "_y" or
## "tile_ford"), the terrain under it (WATER, SHALLOW or LAVA)].
var crossings: Dictionary = {}
## Land tiles by the sea, drawn as sand.
var beaches: Dictionary = {}
## Centre tiles of volcanoes (each covers 3x3 mountain tiles).
var volcanoes: Array[Vector2i] = []
## Which player's slice each tile is in (docs/world-design.md §3.1).
var slice_of: PackedByteArray
## Per slice: {"center": Vector2 (its tiles' centre of mass)}.
var slices: Array[Dictionary] = []
## Special objects (treasures, camps, unlock sites, ruins, lairs, mines):
## [{id, kind, position (the footprint's top-left tile), size, slice, ...}],
## spawned by World. Ids are shared with the villages' buildings (§15.1;
## LegacyMap gives them).
var objects: Array[Dictionary] = []
var map_type := "temperate"
var seed_value := 0
## A map from a file (docs/map-editor-design.md): {"name", "author",
## "description", "origin": {"generator_seed", "edited", "game_version"}}.
## Empty for a generated map.
var meta: Dictionary = {}
## How many villages are played: `villages`' first ones (for_game puts them
## first, in player order; every village of a map made otherwise). A village
## at this index or past it is abandoned (is_abandoned): built as ownerless
## ruins (docs/map-editor-design.md §8.2), its spawns send nothing.
var played := 0
## Deep-water tiles where water monsters come from (docs/aquatic-design.md §9):
## LegacyMap's input for `spawns`.
var water_spawns: Array[Vector2i] = []
## The map's spawns (§15.1): [{"kind": SPAWN_LAND, SPAWN_WATER or SPAWN_CHASM,
## "position": Vector2i}], in row order of position. A land or chasm spawn
## belongs to the village of its slice, a water spawn to none. LegacyMap makes
## them from `villages`' home_spawns and `water_spawns`.
var spawns: Array[Dictionary] = []

# The map model's layers (docs/map-model-design.md §2, §15.1), one byte per
# tile in index() order, beside the old fields above. LegacyMap fills them from
# the old fields wherever a map is made (generator, map file, packed map), so
# they are derived, never saved or sent: the old fields stay the game's source
# of truth, and the game reads the layers from them (see the class doc). A kind
# layer holds the kind's index in its table, or EMPTY; a variant or depth layer
# means something only where its kind is set and is 0 elsewhere, and a tree
# stage is EMPTY for a low plant and where there is no plant. A tile's slice is
# `slice_of`. Read them through the queries below (level_at, ground_at, ...).
# The game's changes to the old fields write them too (a felled tree, a
# building clearing a decoration: LegacyMap.refresh_tile); the map editor
# paints the old fields and fills the layers again from them after every edit
# and undo (LegacyMap.fill), until it paints the layers
# (docs/TODO-map-model-plan.md 5a).
## Each tile's level plus LEVEL_OFFSET.
var levels: PackedByteArray
## Each tile's ground (GroundData index; never EMPTY) and its variant.
var grounds: PackedByteArray
var ground_variants: PackedByteArray
## Each tile's plant (PlantData index), its tree stage (index in
## PlantData.STAGES; EMPTY for a low plant) and its variant.
var plants: PackedByteArray
var plant_stages: PackedByteArray
var plant_variants: PackedByteArray
## Each tile's fluid (FluidData index) and its depth (index in FluidData.DEPTHS).
var fluids: PackedByteArray
var fluid_depths: PackedByteArray
## Each tile's structure (StructureData index; a structure of several tiles
## fills its whole footprint) and its variant.
var structures: PackedByteArray
var structure_variants: PackedByteArray
## 1 on a road tile.
var roads: PackedByteArray
## Each tile's decoration (DecorationData index) and its variant.
var decorations: PackedByteArray
var decoration_variants: PackedByteArray
## Derived from the road, fluid and ground layers (derive_crossings): 1 on a
## road tile over fluid that is a ford, 0 elsewhere (a bridge, no crossing).
var fords: PackedByteArray
## Derived with `fords`: on a bridge tile, the ground (GroundData index) whose
## bridge look (GroundData.bridge_style) the whole bridge has, that of its ends
## (§2, §3.4); EMPTY elsewhere.
var bridge_grounds: PackedByteArray


func _init(p_size: int) -> void:
	size = p_size
	clear_layers()
	terrain.resize(size * size)
	terrain.fill(Terrain.GRASS)
	explored.resize(size * size)
	explored.fill(0)
	watched.resize(size * size)
	watched.fill(0)
	zones.resize(size * size)
	zones.fill(0)
	slice_of.resize(size * size)
	slice_of.fill(0)


func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < size and t.y < size


func index(t: Vector2i) -> int:
	return t.y * size + t.x


func get_terrain(t: Vector2i) -> int:
	return terrain[index(t)]


func set_terrain(t: Vector2i, v: int) -> void:
	terrain[index(t)] = v


func is_road(t: Vector2i) -> bool:
	return in_bounds(t) and terrain[index(t)] == Terrain.ROAD


func is_forest(t: Vector2i) -> bool:
	return in_bounds(t) and terrain[index(t)] == Terrain.FOREST


func is_mountain(t: Vector2i) -> bool:
	return in_bounds(t) and terrain[index(t)] == Terrain.MOUNTAIN


## Fresh or salt water (no road on it): a lake, a river, the sea (§6: a hot
## spring, sulfur water, lava or tar is no water).
func is_water(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := index(t)
	return roads[k] == 0 and fluids[k] != EMPTY and FluidData.at(fluids[k]).is_water()


## Deep fluid that water monsters may be in, with no road over it: where they
## dive and come up.
func is_deep(t: Vector2i) -> bool:
	return is_deep_water(t) and roads[index(t)] == 0


## A bridge with water monsters' fluid under it (a road over fluid that isn't
## a ford, crossing_is_ford): they pass under it, staying under water there.
func is_bridge(t: Vector2i) -> bool:
	return road_at(t) and not crossing_is_ford(t) and is_wet(t)


## Deep fluid that water monsters may be in, a bridge over it too: what
## water-bound monsters swim through (under a bridge they stay under; is_deep
## is where they may come up).
func is_deep_water(t: Vector2i) -> bool:
	return is_wet(t) and fluid_depths[index(t)] == FluidData.DEEP


## Fluid that water monsters may be in at its depth (FluidData.has_monsters),
## under a bridge or a ford too: what an amphibian swims through.
func is_wet(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := index(t)
	return fluids[k] != EMPTY and FluidData.at(fluids[k]).has_monsters(fluid_depths[k])


## Standing in water for a siren's sake: in water monsters' fluid or on a ford
## through it (a bridge is land).
func in_water(t: Vector2i) -> bool:
	return is_wet(t) and not is_bridge(t)


## Whether ground units (civilians, soldiers) may walk `t`: not a mountain or
## a chasm (a chasm bridge's way is docs/TODO-map-model-plan.md 6a), no tree
## or structure that blocks, no fluid but one passable at its depth or with a
## road over it (a bridge or a ford).
func is_passable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := index(t)
	if absi(levels[k] - LEVEL_OFFSET) >= 2:
		return false
	if plants[k] != EMPTY and PlantData.at(plants[k]).blocks(plant_stages[k]):
		return false
	if structures[k] != EMPTY and StructureData.at(structures[k]).blocks:
		return false
	if fluids[k] != EMPTY and roads[k] == 0:
		return FluidData.at(fluids[k]).passable(fluid_depths[k])
	return true


## Walking speed factor on `t`: a ford at its fluid's shallow walk, a bridge
## or other road at full speed; off the road a passable shallow fluid's
## shallow walk, else the ground's walk times its low plant's.
func walk_factor(t: Vector2i) -> float:
	if not in_bounds(t):
		return 1.0
	var k := index(t)
	var fluid := fluid_at(t)
	if roads[k] == 1:
		return fluid.shallow_walk if fords[k] == 1 else 1.0
	if fluid and fluid_depths[k] == FluidData.SHALLOW and fluid.shallow_passable:
		return fluid.shallow_walk
	var w := GroundData.at(grounds[k]).walk
	if plants[k] != EMPTY and plant_stages[k] == EMPTY:
		w *= PlantData.at(plants[k]).walk
	return w


## A tree that blocks the way stands on `t` (any stage but a sapling):
## woods, for what moves through or over them (wrathwoods, flyers).
func has_blocking_tree(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := index(t)
	return plants[k] != EMPTY and PlantData.at(plants[k]).blocks(plant_stages[k])


## A tree of any stage stands on `t` (not a low plant): what foresters fell
## (World.is_tree). Any stage, unlike §14's woods (MapModelChecks).
func has_tree(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := index(t)
	return plants[k] != EMPTY and plant_stages[k] != EMPTY


## The art `t`'s plant is drawn with in its plain look (its variant at its
## stage); "" for no plant.
func plant_art_at(t: Vector2i) -> String:
	var plant := plant_at(t)
	if plant == null:
		return ""
	return plant.art(plant_variant_at(t), maxi(0, plant_stage_at(t)))


## A road over fluid: a bridge or a ford (crossing_is_ford says which).
func is_crossing(t: Vector2i) -> bool:
	return in_bounds(t) and roads[index(t)] == 1 and fluids[index(t)] != EMPTY


## Shallow water (fresh or salt, is_water) with no road over it.
func is_shallow_water(t: Vector2i) -> bool:
	return is_water(t) and fluid_depths[index(t)] == FluidData.SHALLOW


## Whether a building may stand on `t` as far as the tile itself goes: a
## walkable level (-1 to +1), buildable ground (GroundData.buildable), no road,
## no fluid, no structure, no tree that blocks (a sapling can be built over,
## §5). The rest (the village's walls, fog, other buildings, the soil a farm
## needs, a volcano's crater) is Construction.placement_error's.
## Kept in step with Construction._unbuildable_reason, which names the cause.
func buildable_at(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := index(t)
	if absi(levels[k] - LEVEL_OFFSET) >= 2 or roads[k] == 1 or fluids[k] != EMPTY or structures[k] != EMPTY:
		return false
	if plants[k] != EMPTY and PlantData.at(plants[k]).blocks(plant_stages[k]):
		return false
	return GroundData.at(grounds[k]).buildable


## A road tile over fluid that is a ford (§2): its road's unbroken run over
## fluid is all shallow, on a firm bed (GroundData.firm_bed), in fluid that
## doesn't burn; any other road over fluid is a bridge. From `fords`
## (derive_crossings).
func crossing_is_ford(t: Vector2i) -> bool:
	return in_bounds(t) and fords[index(t)] == 1


## The ground whose bridge look the bridge on `t` has (`bridge_grounds`);
## null where there is no bridge.
func bridge_ground_at(t: Vector2i) -> GroundData:
	if not in_bounds(t) or bridge_grounds[index(t)] == EMPTY:
		return null
	return GroundData.at(bridge_grounds[index(t)])


## Works out `fords` and `bridge_grounds` from the road, fluid and ground
## layers: each road run over fluid (road tiles over fluid joined on a side) at
## once, a ford only if every tile of it qualifies. A bridge takes the ground of
## its end (a road tile off the fluid beside the run) first in index order, its
## first tile's bed when it has no end on the map. Whoever changes those layers
## calls it again (LegacyMap.fill does).
func derive_crossings() -> void:
	var n := size
	var out := filled_layer(0)
	var looks := filled_layer(EMPTY)
	var seen := filled_layer(0)
	var run := PackedInt32Array()
	for start in n * n:
		if seen[start] == 1 or roads[start] == 0 or fluids[start] == EMPTY:
			continue
		run.resize(0)
		run.append(start)
		seen[start] = 1
		var ford := true
		var end := -1
		var head := 0
		while head < run.size():
			var k := run[head]
			head += 1
			ford = ford and _fordable(k)
			var x := k % n
			for nb: int in [k - 1 if x > 0 else -1, k + 1 if x < n - 1 else -1, k - n, k + n]:
				if nb < 0 or nb >= n * n or seen[nb] == 1 or roads[nb] == 0:
					continue
				if fluids[nb] == EMPTY:
					end = nb if end < 0 else mini(end, nb)
					continue
				seen[nb] = 1
				run.append(nb)
		var look := grounds[end if end >= 0 else start]
		for k in run:
			if ford:
				out[k] = 1
			else:
				looks[k] = look
	fords = out
	bridge_grounds = looks


## Old-field version of is_passable: forest, mountains, deep water and lava
## block. For the generator, the map editor and the map tools, which work on
## the old fields (their layers aren't made yet or aren't kept up to date) until
## docs/TODO-map-model-plan.md 2g and 5a.
func terrain_passable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var v := terrain[index(t)]
	return v != Terrain.FOREST and v != Terrain.MOUNTAIN and v != Terrain.WATER and v != Terrain.LAVA


## Old-field version of is_water (as terrain_passable): deep or shallow water,
## not a crossing.
func terrain_water(t: Vector2i) -> bool:
	return in_bounds(t) and (terrain[index(t)] == Terrain.WATER or terrain[index(t)] == Terrain.SHALLOW)


## Old-field version of is_deep (as terrain_passable): deep water, not a
## crossing.
func terrain_deep(t: Vector2i) -> bool:
	return in_bounds(t) and terrain[index(t)] == Terrain.WATER


## Old-field version of is_deep_water (as terrain_passable): deep water, or a
## bridge over deep water.
func terrain_deep_water(t: Vector2i) -> bool:
	if terrain_deep(t):
		return true
	return crossings.has(t) and int(crossings[t][1]) == Terrain.WATER and str(crossings[t][0]).begins_with("bridge_")


func zone(t: Vector2i) -> String:
	return ZoneData.id_at(zones[index(t)]) if in_bounds(t) else "meadow"


## The data of `t`'s zone (meadow's off the map).
func zone_data(t: Vector2i) -> ZoneData:
	return ZoneData.at(zones[index(t)]) if in_bounds(t) else ZoneData.find(&"meadow")


## Paints zone `z` on `t`. An unknown id is a caller's bug (map files are
## checked when read, MapJson): it pushes an error and paints meadow, so the
## layer never holds an index past the zone table.
func set_zone(t: Vector2i, z: String) -> void:
	var i := ZoneData.index_of(z)
	if i < 0:
		push_error("MapData.set_zone: no zone \"%s\", meadow instead" % z)
		i = ZoneData.index_of("meadow")
	zones[index(t)] = i


func count_terrain(v: int) -> int:
	return terrain.count(v)


func is_explored(t: Vector2i) -> bool:
	return in_bounds(t) and explored[index(t)] == 1


func is_watched(t: Vector2i) -> bool:
	return in_bounds(t) and watched[index(t)] == 1


func is_edge(t: Vector2i) -> bool:
	return t.x == 0 or t.y == 0 or t.x == size - 1 or t.y == size - 1


## Inside the walls of any played village (`played`).
func in_village(t: Vector2i) -> bool:
	return village_at(t) >= 0 or village_rect.has_point(t)


## Id of the played village whose walls contain `t`, or -1.
func village_at(t: Vector2i) -> int:
	for i in played:
		if (villages[i]["rect"] as Rect2i).has_point(t):
			return i
	return -1


## Whether village `i` is abandoned: nobody plays it (`played`).
func is_abandoned(i: int) -> bool:
	return i >= played


## The positions of the spawns of `kind` (SPAWN_LAND, ...), in row order.
func spawn_tiles(kind: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for sp in spawns:
		if sp["kind"] == kind:
			out.append(sp["position"])
	return out


## The land spawns waves come from, in row order: village `i`'s (those in its
## slice), or with `i` below 0 every played village's. An abandoned village's
## send nothing: none.
func land_spawns(i := -1) -> Array[Vector2i]:
	var slices := {}
	for k in played:
		if i < 0 or k == i:
			slices[int(villages[k].get("slice", 0))] = true
	var out: Array[Vector2i] = []
	out.assign(spawn_tiles(SPAWN_LAND).filter(func(t: Vector2i) -> bool: return slices.has(slice_at(t))))
	return out


## A new id for a building or an object of the map (§15.1: they share one id
## space): the highest in use plus one.
func next_map_id() -> int:
	var top := 0
	for o in objects:
		top = maxi(top, int(o.get("id", 0)))
	for b in all_buildings():
		top = maxi(top, int(b["id"]))
	return top + 1


## Every village's `buildings`, the abandoned villages' too.
func all_buildings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in villages:
		out.append_array(v.get("buildings", []))
	return out


func building_at(t: Vector2i) -> Node:
	return buildings.get(t)


## Every layer at its empty value: level 0, ground index 0 with variant 0,
## no plant, fluid, structure, road or decoration.
func clear_layers() -> void:
	levels = filled_layer(LEVEL_OFFSET)
	grounds = filled_layer(0)
	ground_variants = filled_layer(0)
	plants = filled_layer(EMPTY)
	plant_stages = filled_layer(EMPTY)
	plant_variants = filled_layer(0)
	fluids = filled_layer(EMPTY)
	fluid_depths = filled_layer(0)
	structures = filled_layer(EMPTY)
	structure_variants = filled_layer(0)
	roads = filled_layer(0)
	decorations = filled_layer(EMPTY)
	decoration_variants = filled_layer(0)
	fords = filled_layer(0)
	bridge_grounds = filled_layer(EMPTY)


## A new layer of the map's size with `value` on every tile.
func filled_layer(value: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size * size)
	out.fill(value)
	return out


## `t`'s level, -2 (chasm) to +2 (mountain); 0 off the map.
func level_at(t: Vector2i) -> int:
	return levels[index(t)] - LEVEL_OFFSET if in_bounds(t) else 0


## `t`'s ground; null off the map.
func ground_at(t: Vector2i) -> GroundData:
	return GroundData.at(grounds[index(t)]) if in_bounds(t) else null


func ground_variant_at(t: Vector2i) -> int:
	return ground_variants[index(t)] if in_bounds(t) else 0


## `t`'s plant (a tree species or a low plant); null for none or off the map.
func plant_at(t: Vector2i) -> PlantData:
	if not in_bounds(t) or plants[index(t)] == EMPTY:
		return null
	return PlantData.at(plants[index(t)])


## `t`'s tree stage (an index in PlantData.STAGES); -1 for a low plant, no
## plant or off the map.
func plant_stage_at(t: Vector2i) -> int:
	if not in_bounds(t) or plant_stages[index(t)] == EMPTY:
		return -1
	return plant_stages[index(t)]


func plant_variant_at(t: Vector2i) -> int:
	return plant_variants[index(t)] if in_bounds(t) else 0


## `t`'s fluid; null for none or off the map.
func fluid_at(t: Vector2i) -> FluidData:
	if not in_bounds(t) or fluids[index(t)] == EMPTY:
		return null
	return FluidData.at(fluids[index(t)])


## `t`'s fluid depth (an index in FluidData.DEPTHS); -1 for no fluid or off
## the map.
func fluid_depth_at(t: Vector2i) -> int:
	if not in_bounds(t) or fluids[index(t)] == EMPTY:
		return -1
	return fluid_depths[index(t)]


## `t`'s structure (one tile of it, for a structure of several tiles); null
## for none or off the map.
func structure_at(t: Vector2i) -> StructureData:
	if not in_bounds(t) or structures[index(t)] == EMPTY:
		return null
	return StructureData.at(structures[index(t)])


func structure_variant_at(t: Vector2i) -> int:
	return structure_variants[index(t)] if in_bounds(t) else 0


## Whether the road layer has road on `t` (a bridge or ford too: road over
## fluid).
func road_at(t: Vector2i) -> bool:
	return in_bounds(t) and roads[index(t)] == 1


## `t`'s decoration; null for none or off the map.
func decoration_at(t: Vector2i) -> DecorationData:
	if not in_bounds(t) or decorations[index(t)] == EMPTY:
		return null
	return DecorationData.at(decorations[index(t)])


func decoration_variant_at(t: Vector2i) -> int:
	return decoration_variants[index(t)] if in_bounds(t) else 0


## The slice (village id) `t` belongs to; 0 off the map.
func slice_at(t: Vector2i) -> int:
	return slice_of[index(t)] if in_bounds(t) else 0


## The whole map as bytes (the co-op host sends it to everyone; §5.6).
func to_bytes() -> PackedByteArray:
	var d := _packed_parts()
	d["format"] = PACKED_FORMAT
	if meta.is_empty():
		d.erase("meta")
	var raw := var_to_bytes(d)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(packed)
	return out


## The map packed by to_bytes(), or null (with an error) when the bytes are
## broken or of another PACKED_FORMAT. Its layers, spawns, buildings and ids
## are filled again by LegacyMap unless `fill_layers` is off (a caller that only checks the bytes, or the
## editor's undo, which fills them itself once the map's derived data is made
## again). Its unpacked size is read from the bytes (a save, the co-op host), so
## it is checked before anything that size is made: never above
## Config.SAVE_BODY_MAX, the most a whole save's body may hold.
static func from_bytes(bytes: PackedByteArray, fill_layers: bool = true) -> MapData:
	var raw_size := bytes.decode_u32(0) if bytes.size() > 4 else 0
	var raw := PackedByteArray()
	if 0 < raw_size and raw_size <= Config.SAVE_BODY_MAX:
		raw = bytes.slice(4).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	var v = bytes_to_var(raw) if raw.size() == raw_size and raw_size > 0 else null
	if not (v is Dictionary):
		push_error("A packed map is broken (%d bytes, claiming %d unpacked)" % [bytes.size(), raw_size])
		return null
	var d: Dictionary = v
	var fault := _packed_fault(d)
	if fault != "":
		push_error("A packed map is broken: %s" % fault)
		return null
	var m := MapData.new(d["size"])
	m.terrain = d["terrain"]
	m.props = d["props"]
	m.village_rect = d["village_rect"]
	m.gates.assign(d["gates"])
	m.villages.assign(d["villages"])
	m.village_links.assign(d["village_links"])
	m.village_layout.assign(d["village_layout"])
	m.zones = d["zones"]
	m.decor = d["decor"]
	m.crossings = d["crossings"]
	m.beaches = d["beaches"]
	m.volcanoes.assign(d["volcanoes"])
	m.slice_of = d["slice_of"]
	m.slices.assign(d["slices"])
	m.objects.assign(d["objects"])
	m.map_type = d["map_type"]
	m.seed_value = d["seed"]
	m.meta = d.get("meta", {})
	m.water_spawns.assign(d.get("water_spawns", []))
	m.played = d["played"]
	if fill_layers:
		LegacyMap.fill(m)
	return m


## A deep copy (through the packed form).
func copy() -> MapData:
	return MapData.from_bytes(to_bytes())


## The standard village (Config.VILLAGE_LAYOUT) around `center`: [{kind, tile,
## flip, material}], all of `material`, in row order. A piece bigger than a
## tile (the town hall) is one piece on its anchor, from its first letter.
static func standard_pieces(center: Vector2i, material := "stone") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := Config.VILLAGE_LAYOUT.size()
	var o := center - Vector2i(n / 2, n / 2)
	var covered := {}
	for row in n:
		for col in n:
			var kind: String = Config.VILLAGE_LAYOUT_KINDS.get(Config.VILLAGE_LAYOUT[row][col], "")
			var t := o + Vector2i(col, row)
			if kind == "" or covered.has(t):
				continue
			var side := piece_size(kind)
			# Its letters' top-left one comes first; Building.footprint is around the anchor.
			var anchor := anchor_of(t, side)
			for f in Building.footprint(anchor, side):
				covered[f] = true
			# One-tile pieces on the left/right edges run along the grid's y axis: mirrored.
			out.append({"kind": kind, "tile": anchor, "flip": side == 1 and (col == 0 or col == n - 1), "material": material})
	return out


## Side length of a village piece's square footprint (its data's size; 1
## for no building kind).
static func piece_size(kind: String) -> int:
	var d := BuildingData.find(StringName(kind))
	return d.size if d else 1


## Every tile piece `p` ({kind, tile}) covers.
static func piece_footprint(p: Dictionary) -> Array[Vector2i]:
	return Building.footprint(p["tile"], piece_size(p["kind"]))


## The tiles of the square `side` tiles wide whose top-left tile is
## `position` (a building's or an object's footprint, §15.1), row by row.
static func footprint(position: Vector2i, side: int) -> Array[Vector2i]:
	return rect_tiles(Rect2i(position, Vector2i.ONE * side))


## The game's anchor (Building.footprint's) of the square `side` tiles wide
## whose top-left tile is `position`: its centre tile, or for an even side the
## top-left one of its middle tiles.
static func anchor_of(position: Vector2i, side: int) -> Vector2i:
	return position + Vector2i.ONE * ((side - 1) / 2)


## The top-left tile of the square `side` tiles wide whose game anchor is
## `anchor` (the inverse of anchor_of).
static func top_left_of(anchor: Vector2i, side: int) -> Vector2i:
	return anchor - Vector2i.ONE * ((side - 1) / 2)


## The centre of map object `o`'s ({position, size}) footprint, in tiles:
## between tiles for an even size.
static func object_centre(o: Dictionary) -> Vector2:
	return Vector2(o["position"]) + Vector2.ONE * (int(o.get("size", 1)) - 1) / 2.0


## Every tile map object `o` ({position, size}) covers.
static func object_footprint(o: Dictionary) -> Array[Vector2i]:
	return footprint(o["position"], int(o.get("size", 1)))


## Every tile building `b` of a village's `buildings` ({kind, position})
## covers.
static func building_footprint(b: Dictionary) -> Array[Vector2i]:
	return footprint(b["position"], piece_size(b["kind"]))


## On a played village's path cross (inside its walls, in line with its
## centre), which is kept free: nothing is built there
## (docs/village-design.md §3.1).
func is_village_path(t: Vector2i) -> bool:
	for i in played:
		var v := villages[i]
		var r: Rect2i = v["rect"]
		var c: Vector2i = v["center"]
		if r.grow(-1).has_point(t) and (t.x == c.x or t.y == c.y):
			return true
	return false


## The pieces (walls, gates, wall towers, huts, the town hall) of village `i`: [{kind, tile, flip, material}].
func village_pieces(i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in village_layout:
		if int(p.get("owner", 0)) == i:
			out.append({"kind": p["kind"], "tile": p["tile"], "flip": p["flip"], "material": p.get("material", "stone")})
	return out


## Rebuilds what follows from the villages' pieces, centres and spawns (a map
## made or changed outside the generator): each village's rect (its pieces'
## bounding box), gates and slice, every village played (`played`), `gates`,
## `village_rect`, and the slices' centres. Home spawns and gates stay in row
## order, as the generator makes them.
func derive() -> void:
	for i in villages.size():
		var v := villages[i]
		var rect := Rect2i()
		var vg: Array[Vector2i] = []
		var first := true
		for p in village_pieces(i):
			var t: Vector2i = p["tile"]
			var pr := Rect2i(t, Vector2i.ONE * MapData.piece_size(p["kind"]))
			rect = pr if first else rect.merge(pr)
			first = false
			if p["kind"] == BuildingData.GATE:
				vg.append(t)
		vg.sort_custom(MapData.row_order)
		v["rect"] = rect
		v["gates"] = vg
		v["slice"] = int(slice_of[index(v["center"])]) if in_bounds(v["center"]) else 0
		var hs: Array[Vector2i] = []
		hs.assign(v.get("home_spawns", []))
		hs.sort_custom(MapData.row_order)
		v["home_spawns"] = hs
	played = villages.size()
	_gather_played()


## The slices' centres and tile counts from `slice_of` (as GenSlices makes them).
func derive_slices() -> void:
	var n := 1
	for i in slice_of.size():
		n = maxi(n, slice_of[i] + 1)
	n = maxi(n, villages.size())
	var sums: Array[Vector2] = []
	var counts: Array[int] = []
	for s in n:
		sums.append(Vector2.ZERO)
		counts.append(0)
	for idx in slice_of.size():
		var s := slice_of[idx]
		sums[s] += Vector2(idx % size, idx / size)
		counts[s] += 1
	var mid := Vector2(size - 1, size - 1) / 2.0
	slices.clear()
	for s in n:
		slices.append({"center": mid if n == 1 else sums[s] / maxf(counts[s], 1), "tiles": counts[s]})


## Tiles in row order (y, then x): the order of lists in map files.
static func row_order(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)


## The map for a game in which villages `chosen` (indices into `villages`, in
## player order) are played: a copy whose village i is chosen[i] and whose
## `played` counts them, the other villages after them (abandoned: built as
## ownerless ruins, their spawns send nothing), with the slices numbered to
## match (village i's slice is i). (docs/map-editor-design.md §8)
func for_game(chosen: Array) -> MapData:
	var m := copy()
	var order: Array[int] = []
	for k in chosen:
		order.append(int(k))
	for k in villages.size():
		if not order.has(k):
			order.append(k)
	# Slices: the villages' in that order, then the rest.
	var slice_map := {}
	for k in order:
		var s := int(villages[k].get("slice", 0))
		if not slice_map.has(s):
			slice_map[s] = slice_map.size()
	var all_slices: Array = []
	for i in slice_of.size():
		if not all_slices.has(slice_of[i]):
			all_slices.append(slice_of[i])
	all_slices.sort()
	for s in all_slices:
		if not slice_map.has(s):
			slice_map[s] = slice_map.size()
	for i in m.slice_of.size():
		m.slice_of[i] = slice_map[int(slice_of[i])]
	for o in m.objects:
		o["slice"] = slice_map.get(int(o.get("slice", 0)), 0)
	var new_villages: Array[Dictionary] = []
	var new_layout: Array[Dictionary] = []
	for n in order.size():
		new_villages.append(m.villages[order[n]])
		for p in village_pieces(order[n]):
			p["owner"] = n
			new_layout.append(p)
	m.villages = new_villages
	m.village_layout = new_layout
	var links: Array[Vector2i] = []
	for l in village_links:
		links.append(Vector2i(order.find(l.x), order.find(l.y)))
	m.village_links = links
	m.derive()
	m.played = chosen.size()
	m._gather_played()
	LegacyMap.fill_lists(m)
	return m


## `gates` and `village_rect` from the played villages (`played`), and the
## slices' centres.
func _gather_played() -> void:
	gates.clear()
	for i in played:
		gates.append_array(villages[i]["gates"])
	village_rect = villages[0]["rect"] if not villages.is_empty() else Rect2i()
	derive_slices()


## Every tile of the map, row by row.
func all_tiles() -> Array[Vector2i]:
	return rect_tiles(Rect2i(0, 0, size, size))


## Every tile of `r`, row by row.
static func rect_tiles(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


static func neighbors4(t: Vector2i) -> Array[Vector2i]:
	return [t + Vector2i.RIGHT, t + Vector2i.LEFT, t + Vector2i.DOWN, t + Vector2i.UP]


## What to_bytes() packs, by name.
func _packed_parts() -> Dictionary:
	return {
		"size": size, "terrain": terrain, "props": props, "village_rect": village_rect,
		"gates": gates, "villages": villages,
		"village_links": village_links, "village_layout": village_layout,
		"zones": zones, "decor": decor, "crossings": crossings, "volcanoes": volcanoes, "beaches": beaches,
		"slice_of": slice_of, "slices": slices, "objects": objects, "map_type": map_type, "seed": seed_value,
		"water_spawns": water_spawns, "meta": meta, "played": played,
	}


## Why from_bytes() can't read the unpacked `d`, or "". Every part must be like
## a blank map's of that size: the same type, a list of the same type of
## elements, and one byte per tile in the per-tile layers.
static func _packed_fault(d: Dictionary) -> String:
	var format: Variant = d.get("format", 1)
	if not (format is int and format == PACKED_FORMAT):
		return "its format is %s, not %d" % [var_to_str(format), PACKED_FORMAT]
	var side: Variant = d.get("size")
	if not (side is int and Config.MAP_SIZES.has(side)):
		return "its size is %s, not one of %s" % [var_to_str(side), str(Config.MAP_SIZES)]
	var blank := MapData.new(side)._packed_parts()
	for key: String in blank:
		if not d.has(key):
			if PACKED_OPTIONAL.has(key):
				continue
			return "it has no \"%s\"" % key
		var part: Variant = d[key]
		var want: Variant = blank[key]
		if typeof(part) != typeof(want) or (part is Array and not (part as Array).is_same_typed(want)):
			return "its \"%s\" is of the wrong type" % key
		if part is PackedByteArray and (part as PackedByteArray).size() != (want as PackedByteArray).size():
			return "its \"%s\" doesn't hold one byte per tile" % key
	return ""


## Whether tile index `k` (a road over fluid) may be part of a ford: shallow,
## on a firm bed, in a fluid that doesn't burn.
func _fordable(k: int) -> bool:
	var fluid := FluidData.at(fluids[k])
	return fluid_depths[k] == FluidData.SHALLOW and not fluid.burns and GroundData.at(grounds[k]).firm_bed
