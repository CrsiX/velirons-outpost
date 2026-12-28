class_name LegacyMap
extends MapData
## A map in the old fields (terrain, zones, props, decor, crossings, beaches,
## volcanoes, village_layout, the villages' home_spawns, water_spawns,
## village_links) with their queries (get_terrain, is_road, zone,
## terrain_passable, ...), and their conversion into the map model's layers
## (levels, grounds, plants, ...) and lists (spawns, the villages' buildings,
## ids; docs/map-model-design.md §15.2): the one place that knows both models.
## The generator makes one (MapGenerator), a map file of format 1-8 is read
## into one and format 8 written from one (MapJson), and the map editor, its
## checks and tidy-up (MapChecks, MapTidy) and the map tools work on one,
## filling its layers again after every edit and undo (fill). A game never
## holds one: it plays a plain MapData (to_map, for_game). It goes with the old
## fields, in the last step of docs/TODO-map-model-plan.md.
##
## The conversion: every tile goes to level 0, mountains to +2. A zone gives
## the ground (ZONE_GROUNDS) and on its open land maybe a low plant
## (ZONE_LOW_PLANTS: the meadow); a beach is sand, but in a zone whose beaches
## keep its ground (BEACH_KEEPS_GROUND: the swamp's stay mud). Trees keep their
## species and their look (their art's variant), grown; dead trees, and the
## charred stumps of old woods (an old forest tile), become dead trees of the
## zone's species (ZONE_DEAD_SPECIES); a tree on a ground its species can't
## stand on (a beach, old steppe) is dropped and the ground kept. Old forest
## tiles of a zone with a forest floor take that floor's named variant. Deep
## and shallow water become fresh water; lava is shallow on its rim (a lava
## tile with a non-lava tile on one of its four sides) and deep inside; a
## crossing is road over its fluid (MapData.derive_crossings then says ford or
## bridge). Old decorations become decorations or low
## plants (cacti, reeds); a city's houses on mountain tiles become house
## structures on level 0; a volcano the volcano structure over its 3x3. A
## structure on a ground it can't stand on gets the first ground it lists
## (a volcano's cinder). Not stored: peaks (a mountain's look comes from its
## ground), charred looks (the ground chars, GroundData.chars).
##
## Variants the old map didn't say (a ground's, the meadow's) are painted in
## patches from noise seeded by the map's seed, so a map always converts the
## same; only plain variants (named "") are painted, among those drawn with the
## zone's own ground arts where there are such. Linear in the map's tiles.

enum Terrain { GRASS, ROAD, FOREST, DESERT, MOUNTAIN, WATER, SHALLOW, LAVA }

## Per old zone: the ground its tiles become.
const ZONE_GROUNDS: Dictionary[StringName, StringName] = {
	&"meadow": &"grassland", &"oak": &"grassland", &"pine": &"grassland", &"heath": &"heath",
	&"steppe": &"sand", &"swamp": &"mud", &"ash": &"ash", &"city": &"cobbles",
}
## Per old zone: the low plant on its open land, where it grows on the ground
## (the meadow's look moved from its ground to the meadow plant).
const ZONE_LOW_PLANTS: Dictionary[StringName, StringName] = {&"meadow": &"meadow"}
## Per old zone: the species its dead trees become (a pine forest's are of its
## own species).
const ZONE_DEAD_SPECIES: Dictionary[StringName, StringName] = {
	&"meadow": &"oak", &"oak": &"oak", &"city": &"oak", &"pine": &"pine", &"heath": &"pine",
	&"ash": &"pine", &"steppe": &"desert_ironwood", &"swamp": &"willow",
}
## Old zones whose beaches keep the zone's ground instead of sand: a swamp by
## the water stays mud (its walking speed with it).
const BEACH_KEEPS_GROUND: Array[StringName] = [&"swamp"]
## Old tree arts: grown trees of a species, the art giving the variant.
const TREE_ARTS: Dictionary[String, StringName] = {
	"tree_oak": &"oak", "tree_oak_1": &"oak", "tree_oak_2": &"oak",
	"tree_pine_0": &"pine", "tree_pine_1": &"pine", "tree_pine_2": &"pine",
}
## Old dead tree arts (ZONE_DEAD_SPECIES says the species).
const DEAD_TREE_ARTS: Array[String] = ["tree_dead", "tree_dead_1"]
## The old charred stump: on an old forest tile (the ash land's woods) a dead
## tree of the zone's species (ZONE_DEAD_SPECIES; it blocks and is chopped, as
## the stumps were; drawn charred on ash), elsewhere a stump (DECORATION_ARTS).
const CHARRED_STUMP_ART := "stump_charred"
## Old arts (props or decor) that become decorations (a charred stump off old
## woods among them).
const DECORATION_ARTS: Dictionary[String, StringName] = {
	"boulder": &"boulder", "boulder_1": &"boulder", "lava_rock": &"lava_rock",
	"city_rubble": &"rubble", "stump_charred": &"stump", "well_dry": &"dry_well",
}
## Old decor arts that become low plants.
const LOW_PLANT_ARTS: Dictionary[String, StringName] = {"cactus": &"cactus", "reeds": &"reeds"}
## Old props on mountain tiles that become structures on level 0 (a city's
## houses).
const STRUCTURE_ARTS: Dictionary[String, StringName] = {
	"house_0": &"house", "house_1": &"house", "house_2": &"house", "house_3": &"house",
	"house_ruin_0": &"ruined_house", "house_ruin_1": &"ruined_house", "house_ruin_2": &"ruined_house",
}
## The old volcano prop on its centre tile (the volcano comes from
## `volcanoes`); with the peaks (GenRelief.PEAK_ARTS) the old props that
## leave nothing in the layers.
const VOLCANO_ART := "volcano"
## The structure an old volcano becomes.
const VOLCANO := &"volcano"
## The fluid old water becomes, and old lava.
const WATER := &"water"
const LAVA := &"lava"
## The ground an old beach becomes, and the ground art it was drawn with.
const BEACH_GROUND := &"sand"
const BEACH_ART := "tile_sand"
## The depths (FluidData.DEPTHS) and tree stages (PlantData.STAGES) it writes.
const SHALLOW := &"shallow"
const DEEP := &"deep"
const GROWN := &"grown"
const DEAD := &"dead"

## Terrain per tile (Terrain).
var terrain: PackedByteArray
## Zone per tile (ZoneData index: the zone's place in order).
var zones: PackedByteArray
## Tall terrain props (trees on forest, peaks on mountains): tile -> art name.
var props: Dictionary = {}
## Small walkable props (reeds, boulders, cacti): tile -> art. Cleared by buildings.
var decor: Dictionary = {}
## Road tiles over water or lava: tile -> [art ("bridge_<style>_x" / "_y" or
## "tile_ford"), the terrain under it (WATER, SHALLOW or LAVA)].
var crossings: Dictionary = {}
## Land tiles by the sea, drawn as sand.
var beaches: Dictionary = {}
## Centre tiles of volcanoes (each covers 3x3 mountain tiles).
var volcanoes: Array[Vector2i] = []
## Planned village pieces: [{kind, tile (Building.footprint's anchor), flip,
## material, owner (village id)}], the input for the villages' `buildings`.
## Each village (`villages`) also has "home_spawns": Array[Vector2i] (edge road
## tiles its own wave comes from), the input for the land spawns.
var village_layout: Array[Dictionary] = []
## Deep-water tiles where water monsters come from (docs/aquatic-design.md §9):
## the input for the water spawns.
var water_spawns: Array[Vector2i] = []
## Pairs of village ids joined by a road (co-op maps).
var village_links: Array[Vector2i] = []


## The map pack_old() packed, its layers not filled (fill), or null (with an
## error) when the bytes are broken.
static func unpack_old(bytes: PackedByteArray) -> LegacyMap:
	var d := MapData.unpack(bytes)
	if d.is_empty():
		return null
	var m := LegacyMap.new(int(d["size"]))
	m.unpack_lists(d)
	m.terrain = d["terrain"]
	m.props = d["props"]
	m.village_links.assign(d["village_links"])
	m.village_layout.assign(d["village_layout"])
	m.zones = d["zones"]
	m.decor = d["decor"]
	m.crossings = d["crossings"]
	m.beaches = d["beaches"]
	m.volcanoes.assign(d["volcanoes"])
	m.slice_of = d["slice_of"]
	m.water_spawns.assign(d["water_spawns"])
	return m


func _init(p_size: int) -> void:
	super(p_size)
	terrain = filled_layer(Terrain.GRASS)
	zones = filled_layer(0)


## A deep copy of the old fields and lists, its layers filled from them.
func copy() -> LegacyMap:
	var out := unpack_old(pack_old())
	out.fill()
	return out


## A plain MapData of the map model as it is (its layers as last filled): what
## a game plays.
func to_map() -> MapData:
	return MapData.from_bytes(to_bytes())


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


## Old-field version of is_passable: forest, mountains, deep water and lava
## block.
func terrain_passable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var v := terrain[index(t)]
	return v != Terrain.FOREST and v != Terrain.MOUNTAIN and v != Terrain.WATER and v != Terrain.LAVA


## Old-field version of is_water: deep or shallow water, not a crossing.
func terrain_water(t: Vector2i) -> bool:
	return in_bounds(t) and (terrain[index(t)] == Terrain.WATER or terrain[index(t)] == Terrain.SHALLOW)


## Old-field version of is_deep: deep water, not a crossing.
func terrain_deep(t: Vector2i) -> bool:
	return in_bounds(t) and terrain[index(t)] == Terrain.WATER


## Old-field version of is_deep_water: deep water, or a bridge over deep water.
func terrain_deep_water(t: Vector2i) -> bool:
	if terrain_deep(t):
		return true
	return crossings.has(t) and int(crossings[t][1]) == Terrain.WATER and str(crossings[t][0]).begins_with("bridge_")


## The map's bodies of deep water by the old fields (Pathing.label_water's,
## by terrain_deep_water and terrain_deep).
func label_water() -> Dictionary:
	return Pathing.label_water_by(self, terrain_deep_water, terrain_deep)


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
		push_error("LegacyMap.set_zone: no zone \"%s\", meadow instead" % z)
		i = ZoneData.index_of("meadow")
	zones[index(t)] = i


func count_terrain(v: int) -> int:
	return terrain.count(v)


## The pieces (walls, gates, wall towers, huts, the town hall) of village `i`:
## [{kind, tile, flip, material}].
func village_pieces(i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in village_layout:
		if int(p.get("owner", 0)) == i:
			var material: String = p.get("material", "stone")
			out.append({"kind": p["kind"], "tile": p["tile"], "flip": p["flip"], "material": material})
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
	gather_played()


## Fills the layers from the old fields (every layer, from scratch), and the
## lists (fill_lists).
func fill() -> void:
	_Conversion.new(self).run()
	fill_lists()


## Fills the spawns, the villages' buildings and the ids of the buildings and
## objects from the old fields (§15.2): every village's home spawns become
## land spawns and `water_spawns` water spawns, each tile once, in row order;
## a village's pieces (`village_layout`) its buildings, finished, unhurt, at
## upgrade 1, at their top-left tile, with their material where their kind
## has one (BuildingData.placed_by_map). The objects' ids are their index plus
## one (as format 8 files number them), the buildings' the ones after, village
## by village.
func fill_lists() -> void:
	var out: Array[Dictionary] = []
	var seen := {}
	var lists: Array = []
	for v in villages:
		lists.append([MapData.SPAWN_LAND, v.get("home_spawns", [])])
	lists.append([MapData.SPAWN_WATER, water_spawns])
	for entry: Array in lists:
		for t: Vector2i in entry[1]:
			var key := [entry[0], t]
			if not seen.has(key):
				seen[key] = true
				out.append({"kind": entry[0], "position": t})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return MapData.row_order(a["position"], b["position"]))
	spawns = out
	for i in objects.size():
		objects[i]["id"] = i + 1
	var next := objects.size() + 1
	for i in villages.size():
		var built: Array[Dictionary] = []
		for p in village_pieces(i):
			var side := MapData.piece_size(p["kind"])
			var b := {
				"id": next, "kind": p["kind"], "position": MapData.top_left_of(p["tile"], side), "flip": p["flip"],
				"upgrade": 1, "hp": 1.0, "construction": 1.0,
			}
			if BuildingData.placed_by_map(StringName(str(p["kind"]))):
				b["material"] = p["material"]
			built.append(b)
			next += 1
		villages[i]["buildings"] = built


## The old fields as bytes (MapData.pack), with the lists and values beside
## the layers (MapData.packed_lists): what the map editor's undo keeps. Not the
## layers (fill makes them).
func pack_old() -> PackedByteArray:
	var d := packed_lists()
	d.merge({
		"size": size, "terrain": terrain, "props": props, "village_links": village_links,
		"village_layout": village_layout, "zones": zones, "decor": decor, "crossings": crossings,
		"volcanoes": volcanoes, "beaches": beaches, "slice_of": slice_of, "water_spawns": water_spawns,
	})
	return MapData.pack(d)


## The old props and decor arts that the conversion has no place for, each
## once: what a map file may hold besides what the generator makes. Peaks and
## the volcano prop are not among them: they are dropped on purpose.
func unconverted_arts() -> Array[String]:
	var out: Array[String] = []
	for t: Vector2i in props:
		var art: String = props[t]
		var dead := art in DEAD_TREE_ARTS
		var known := (
			TREE_ARTS.has(art) or DECORATION_ARTS.has(art) or STRUCTURE_ARTS.has(art)
			or art == VOLCANO_ART or art in GenRelief.PEAK_ARTS
			or (dead and ZONE_DEAD_SPECIES.has(StringName(zone(t))))
		)
		if not known and not out.has(art):
			out.append(art)
	for t: Vector2i in decor:
		var art: String = decor[t]
		if not DECORATION_ARTS.has(art) and not LOW_PLANT_ARTS.has(art) and not out.has(art):
			out.append(art)
	return out


## One conversion: the layers built in local arrays (a write into a member
## packed array of another object would copy it), stored at the end.
class _Conversion:
	var m: LegacyMap
	## The map's old terrain and zones (read tile by tile).
	var terrain: PackedByteArray
	var zones: PackedByteArray
	var levels: PackedByteArray
	var grounds: PackedByteArray
	var ground_variants: PackedByteArray
	var plants: PackedByteArray
	var plant_stages: PackedByteArray
	var plant_variants: PackedByteArray
	var fluids: PackedByteArray
	var fluid_depths: PackedByteArray
	var structures: PackedByteArray
	var structure_variants: PackedByteArray
	var roads: PackedByteArray
	var decorations: PackedByteArray
	var decoration_variants: PackedByteArray
	## Per tile, the patch noise (0-255) a ground's variant is picked by, and
	## the one a low plant's is (another part of the same noise).
	var ground_noise: PackedByteArray
	var plant_noise: PackedByteArray
	## Per zone index: its ground's index, the variants painted on it, the
	## forest floor variant (-1: none), the low plant and its variants painted,
	## and the dead species (MapData.EMPTY: none).
	var zone_ground := PackedInt32Array()
	var zone_variants: Array[PackedInt32Array] = []
	var zone_floor := PackedInt32Array()
	var zone_low := PackedInt32Array()
	var zone_low_variants: Array[PackedInt32Array] = []
	var zone_dead := PackedInt32Array()
	## Per zone index: its beaches keep its ground (BEACH_KEEPS_GROUND).
	var zone_keeps := PackedByteArray()
	## The beach's ground, the variants painted on it, the fluids old water and
	## lava become.
	var sand := GroundData.index_of(BEACH_GROUND)
	var beach_variants := _plain_drawn_as(GroundData.at(sand), [BEACH_ART])
	var water := FluidData.index_of(WATER)
	var lava := FluidData.index_of(LAVA)
	var shallow := FluidData.DEPTHS.find(SHALLOW)
	var deep := FluidData.DEPTHS.find(DEEP)
	var grown := PlantData.stage_index(GROWN)
	var dead := PlantData.stage_index(DEAD)

	## A variant of `variants` by a tile's noise `value` (0-255).
	static func _pick(variants: PackedInt32Array, value: int) -> int:
		if variants.is_empty():
			return 0
		return variants[value * variants.size() / 256]

	## `ground`'s plain variants drawn with one of `arts`; all its plain ones
	## when none is.
	static func _plain_drawn_as(ground: GroundData, arts: Array[String]) -> PackedInt32Array:
		var plain := ground.plain_variants()
		var out := PackedInt32Array()
		for v in plain:
			if ground.arts[v] in arts:
				out.append(v)
		return out if not out.is_empty() else plain

	## A plant's index, or MapData.EMPTY (with an error) for an unknown id.
	static func _plant_index(id: StringName) -> int:
		var i := PlantData.index_of(id)
		if i < 0:
			push_error("LegacyMap: no plant \"%s\"" % id)
			return MapData.EMPTY
		return i

	func _init(p_map: LegacyMap) -> void:
		m = p_map
		terrain = m.terrain
		zones = m.zones
		levels = m.filled_layer(MapData.LEVEL_OFFSET)
		grounds = m.filled_layer(0)
		ground_variants = m.filled_layer(0)
		plants = m.filled_layer(MapData.EMPTY)
		plant_stages = m.filled_layer(MapData.EMPTY)
		plant_variants = m.filled_layer(0)
		fluids = m.filled_layer(MapData.EMPTY)
		fluid_depths = m.filled_layer(0)
		structures = m.filled_layer(MapData.EMPTY)
		structure_variants = m.filled_layer(0)
		roads = m.filled_layer(0)
		decorations = m.filled_layer(MapData.EMPTY)
		decoration_variants = m.filled_layer(0)
		# Cell values: every patch one random value, so one variant.
		var noise := FastNoiseLite.new()
		noise.seed = m.seed_value
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		noise.frequency = Config.VARIANT_NOISE_FREQUENCY
		ground_noise = _noise_bytes(noise)
		noise.offset = Vector3(m.size, 0, 0)
		plant_noise = _noise_bytes(noise)
		for zi in ZoneData.count():
			_add_zone(zi)

	func run() -> void:
		_tiles()
		_crossings()
		_lava_rims()
		_props()
		_forest_floors()
		_decor()
		_drop_misplaced_trees()
		_volcanoes()
		_structure_grounds()
		_store()
		m.derive_crossings()

	func _store() -> void:
		m.levels = levels
		m.grounds = grounds
		m.ground_variants = ground_variants
		m.plants = plants
		m.plant_stages = plant_stages
		m.plant_variants = plant_variants
		m.fluids = fluids
		m.fluid_depths = fluid_depths
		m.structures = structures
		m.structure_variants = structure_variants
		m.roads = roads
		m.decorations = decorations
		m.decoration_variants = decoration_variants

	func _add_zone(zi: int) -> void:
		var id := StringName(ZoneData.id_at(zi))
		var zone := ZoneData.at(zi)
		var ground_id: StringName = ZONE_GROUNDS.get(id, &"")
		if not GroundData.exists(ground_id):
			push_error("LegacyMap: zone \"%s\" has no ground to become" % id)
			ground_id = GroundData.ids()[0]
		var ground := GroundData.find(ground_id)
		zone_ground.append(GroundData.index_of(ground_id))
		zone_variants.append(_plain_drawn_as(ground, zone.ground))
		var floor_variant := ground.arts.find(zone.forest_floor) if zone.forest_floor != "" else -1
		zone_floor.append(floor_variant)
		# Its low plant, only where it grows on the zone's ground.
		var low: StringName = ZONE_LOW_PLANTS.get(id, &"")
		var low_index := _plant_index(low) if low != &"" else MapData.EMPTY
		var plant := PlantData.at(low_index) if low_index != MapData.EMPTY else null
		var grows := plant != null and plant.grows_on(ground_id)
		zone_low.append(low_index if grows else MapData.EMPTY)
		zone_low_variants.append(plant.plain_variants() if grows else PackedInt32Array())
		var dead_id: StringName = ZONE_DEAD_SPECIES.get(id, &"")
		zone_dead.append(_plant_index(dead_id) if dead_id != &"" else MapData.EMPTY)
		zone_keeps.append(1 if id in BEACH_KEEPS_GROUND else 0)

	## Ground, level, road, fluid and the zone's low plant of every tile.
	func _tiles() -> void:
		var beach := m.filled_layer(0)
		for t: Vector2i in m.beaches:
			beach[m.index(t)] = 1
		var covered := _covered()
		var beach_low := _beach_low_plants()
		for k in m.size * m.size:
			_tile(k, beach[k] == 1, beach_low, covered[k] == 1)

	## Per zone, its low plant where it grows on the beach's sand.
	func _beach_low_plants() -> PackedInt32Array:
		var out := PackedInt32Array()
		for z in zone_low.size():
			var low := zone_low[z]
			var grows := low != MapData.EMPTY and PlantData.at(low).grows_on(BEACH_GROUND)
			out.append(low if grows else MapData.EMPTY)
		return out

	## Tile index `k`'s ground, level, road, fluid and its zone's low plant
	## (`beach`: an old beach; `covered`: under a village piece or an object).
	func _tile(k: int, beach: bool, beach_low: PackedInt32Array, covered: bool) -> void:
		var z := zones[k]
		var g := zone_ground[z]
		var variants := zone_variants[z]
		var low := zone_low[z]
		if beach and zone_keeps[z] == 0:
			g = sand
			variants = beach_variants
			low = beach_low[z]
		grounds[k] = g
		ground_variants[k] = _pick(variants, ground_noise[k])
		match terrain[k]:
			LegacyMap.Terrain.MOUNTAIN:
				levels[k] = MapData.LEVEL_OFFSET + 2
			LegacyMap.Terrain.ROAD:
				roads[k] = 1
			LegacyMap.Terrain.WATER:
				fluids[k] = water
				fluid_depths[k] = deep
			LegacyMap.Terrain.SHALLOW:
				fluids[k] = water
				fluid_depths[k] = shallow
			LegacyMap.Terrain.LAVA:
				fluids[k] = lava
				fluid_depths[k] = deep
			LegacyMap.Terrain.GRASS, LegacyMap.Terrain.DESERT:
				if low != MapData.EMPTY and not covered:
					plants[k] = low
					plant_variants[k] = _pick(zone_low_variants[z], plant_noise[k])

	## Road over fluid: the crossing's fluid under the road.
	func _crossings() -> void:
		for t: Vector2i in m.crossings:
			var k := m.index(t)
			match int(m.crossings[t][1]):
				LegacyMap.Terrain.WATER:
					fluids[k] = water
					fluid_depths[k] = deep
				LegacyMap.Terrain.SHALLOW:
					fluids[k] = water
					fluid_depths[k] = shallow
				LegacyMap.Terrain.LAVA:
					fluids[k] = lava
					fluid_depths[k] = deep

	## Lava's rim is shallow: a lava tile with a tile on one of its four sides
	## (on the map) that holds no lava. The rest stays deep.
	func _lava_rims() -> void:
		var n := m.size
		var rim := PackedInt32Array()
		for k in n * n:
			if fluids[k] != lava:
				continue
			var x := k % n
			var y := k / n
			var open := (
				(x > 0 and fluids[k - 1] != lava) or (x < n - 1 and fluids[k + 1] != lava)
				or (y > 0 and fluids[k - n] != lava) or (y < n - 1 and fluids[k + n] != lava)
			)
			if open:
				rim.append(k)
		for k in rim:
			fluid_depths[k] = shallow

	## Trees, stumps and a city's houses.
	func _props() -> void:
		for t: Vector2i in m.props:
			_prop(m.index(t), m.props[t])

	## The old prop `art` on tile index `k`.
	func _prop(k: int, art: String) -> void:
		var woods := terrain[k] == LegacyMap.Terrain.FOREST
		if TREE_ARTS.has(art):
			_set_tree(k, _plant_index(TREE_ARTS[art]), grown, art)
		elif art in DEAD_TREE_ARTS or (art == CHARRED_STUMP_ART and woods):
			_set_tree(k, zone_dead[zones[k]], dead, art)
		elif DECORATION_ARTS.has(art):
			_set_decoration(k, DECORATION_ARTS[art], art)
		elif STRUCTURE_ARTS.has(art):
			var id: StringName = STRUCTURE_ARTS[art]
			structures[k] = StructureData.index_of(id)
			structure_variants[k] = maxi(0, StructureData.find(id).arts.find(art))
			levels[k] = MapData.LEVEL_OFFSET

	## Old forest tiles of a zone with a forest floor take the floor's named
	## variant, where they have their zone's ground (as they were drawn).
	func _forest_floors() -> void:
		for k in m.size * m.size:
			_forest_floor(k)

	func _forest_floor(k: int) -> void:
		if terrain[k] != LegacyMap.Terrain.FOREST:
			return
		var z := zones[k]
		if zone_floor[z] >= 0 and grounds[k] == zone_ground[z]:
			ground_variants[k] = zone_floor[z]

	## Old decorations: decorations, or low plants (cacti, reeds).
	func _decor() -> void:
		for t: Vector2i in m.decor:
			_decor_at(m.index(t), m.decor[t])

	func _decor_at(k: int, art: String) -> void:
		if DECORATION_ARTS.has(art):
			_set_decoration(k, DECORATION_ARTS[art], art)
		elif LOW_PLANT_ARTS.has(art):
			var i := _plant_index(LOW_PLANT_ARTS[art])
			if i == MapData.EMPTY:
				return
			plants[k] = i
			plant_stages[k] = MapData.EMPTY
			plant_variants[k] = maxi(0, PlantData.at(i).arts.find(art))

	## A tree on a ground its species can't stand on (a beach, old steppe) goes;
	## the ground stays, in a plain variant.
	func _drop_misplaced_trees() -> void:
		for k in m.size * m.size:
			_drop_if_misplaced(k)

	func _drop_if_misplaced(k: int) -> void:
		if plant_stages[k] == MapData.EMPTY:
			return
		if PlantData.at(plants[k]).grows_on(StringName(GroundData.id_at(grounds[k]))):
			return
		var ground := GroundData.at(grounds[k])
		plants[k] = MapData.EMPTY
		plant_stages[k] = MapData.EMPTY
		plant_variants[k] = 0
		ground_variants[k] = _pick(ground.plain_variants(), ground_noise[k])

	## Each volcano: the volcano structure over its 3x3, on its level, with
	## nothing else of the exclusive layers.
	func _volcanoes() -> void:
		var volcano := StructureData.find(VOLCANO)
		var index := StructureData.index_of(VOLCANO)
		var anchor := Vector2i((volcano.footprint.x - 1) / 2, (volcano.footprint.y - 1) / 2)
		for centre: Vector2i in m.volcanoes:
			for dy in volcano.footprint.y:
				for dx in volcano.footprint.x:
					var t := centre - anchor + Vector2i(dx, dy)
					if not m.in_bounds(t):
						continue
					var k := m.index(t)
					structures[k] = index
					structure_variants[k] = 0
					levels[k] = MapData.LEVEL_OFFSET + volcano.levels[0]
					plants[k] = MapData.EMPTY
					plant_stages[k] = MapData.EMPTY
					plant_variants[k] = 0
					fluids[k] = MapData.EMPTY
					fluid_depths[k] = 0
					roads[k] = 0
					decorations[k] = MapData.EMPTY
					decoration_variants[k] = 0

	## A structure on a ground it can't stand on gets the first ground it lists.
	func _structure_grounds() -> void:
		var n := m.size
		for k in n * n:
			if structures[k] == MapData.EMPTY:
				continue
			var s := StructureData.at(structures[k])
			if s.stands_on(StringName(GroundData.id_at(grounds[k]))):
				continue
			var ground := GroundData.find(s.grounds[0])
			grounds[k] = GroundData.index_of(s.grounds[0])
			ground_variants[k] = _pick(ground.plain_variants(), ground_noise[k])

	## A tree of `species` (or none, for MapData.EMPTY) at `stage` on tile `k`,
	## its variant from the old `art`.
	func _set_tree(k: int, species: int, stage: int, art: String) -> void:
		if species == MapData.EMPTY:
			return
		plants[k] = species
		plant_stages[k] = stage
		var stage_arts := PlantData.at(species).stage_arts
		var arts: PackedStringArray = stage_arts.get(PlantData.STAGES[stage], PackedStringArray())
		plant_variants[k] = maxi(0, arts.find(art))

	func _set_decoration(k: int, id: StringName, art: String) -> void:
		decorations[k] = DecorationData.index_of(id)
		decoration_variants[k] = maxi(0, DecorationData.find(id).arts.find(art))

	## Tiles under village pieces (abandoned villages' too) and map objects:
	## 1 where nothing may grow.
	func _covered() -> PackedByteArray:
		var out := m.filled_layer(0)
		for footprint in _cover_footprints():
			for t in footprint:
				if m.in_bounds(t):
					out[m.index(t)] = 1
		return out

	## The footprint of every village piece (abandoned villages' too) and map
	## object. Not a dropped loot sack's: the game puts it among the objects in
	## play (World.add_dropped_loot), it is no part of the map (MapJson doesn't
	## write it either), so the layers under it stay as they were.
	func _cover_footprints() -> Array[Array]:
		var out: Array[Array] = []
		for p in m.village_layout:
			out.append(MapData.piece_footprint(p))
		for o in m.objects:
			if not o.get("sack", false):
				out.append(MapData.object_footprint(o))
		return out

	## The noise on every tile, in index order, as 0-255 (made at once by
	## the engine: much faster than tile by tile).
	func _noise_bytes(noise: FastNoiseLite) -> PackedByteArray:
		var image := noise.get_image(m.size, m.size, false, false, false)
		image.convert(Image.FORMAT_L8)
		return image.get_data()
