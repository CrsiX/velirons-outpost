extends RefCounted
## The map model's layers (MapData.levels, grounds, plants, ...) checked for
## mapgen_bot (generated maps) and map_format_bot (map files): `model_problems`
## asks MapModelChecks, the one home of the model's rules
## (docs/map-model-design.md §2, §15.1), and splits off the rules the bots only
## report for now (REPORTED_RULES); `conversion_problems` checks what LegacyMap
## promises beyond the model (variants within their kind, no named variant
## painted but a forest floor on an old forest tile), so MapModelChecks doesn't
## take them for model rules.

## The model rules the bots print instead of asserting: object placement,
## until the generator places objects by ObjectPlacement (it still places them
## by zones, so some of its objects stand on grounds their kind doesn't list);
## the new generator and v9 files must pass it (docs/TODO-map-model-plan.md,
## step 2b).
const REPORTED_RULES: Array[StringName] = [MapModelChecks.OBJECT_PLACE]
## The names of layers_of's layers, in its order.
const LAYER_NAMES: Array[String] = [
	"levels", "grounds", "ground_variants", "plants", "plant_stages", "plant_variants", "fluids",
	"fluid_depths", "structures", "structure_variants", "roads", "decorations", "decoration_variants", "fords",
	"bridge_grounds",
]
## How many tiles of each kind of old tree or decoration refresh_problems
## changes.
const REFRESHED_PER_KIND := 3


## Every layer of `m`, in a fixed order (to compare two conversions).
static func layers_of(m: MapData) -> Array[PackedByteArray]:
	return [
		m.levels, m.grounds, m.ground_variants, m.plants, m.plant_stages, m.plant_variants, m.fluids,
		m.fluid_depths, m.structures, m.structure_variants, m.roads, m.decorations, m.decoration_variants,
		m.fords, m.bridge_grounds,
	]


## The model rules `m` breaks, one line per rule ("rule: how many, first at
## [x, y]: the first problem's text"): [asserted, reported], the second for the
## rules of REPORTED_RULES.
static func model_problems(m: MapData) -> Array[Array]:
	var asserted: Array[String] = []
	var reported: Array[String] = []
	var summary := MapModelChecks.summary(MapModelChecks.problems(m))
	for rule in summary:
		var line := "%s: %d, first: %s" % [rule, summary[rule]["count"], summary[rule]["first"]["text"]]
		if rule in REPORTED_RULES:
			reported.append(line)
		else:
			asserted.append(line)
	return [asserted, reported]


## What `m`'s layers break of LegacyMap's own promises: every variant within
## its kind's (a higher one would wrap round, §2, but LegacyMap never writes
## one), no named plant variant, and no named ground variant but a forest floor
## on an old forest tile. Each problem once, with its first tile. Assumes
## MapModelChecks found no `KIND` or `LAYERS` problem.
static func conversion_problems(m: MapData) -> Array[String]:
	var first := {}
	var e := MapData.EMPTY
	for k in m.size * m.size:
		var problems: Array[String] = []
		var ground := GroundData.at(m.grounds[k])
		if m.ground_variants[k] >= ground.variants():
			problems.append("a ground variant past its kind's")
		var names := ground.variant_names
		var forest := m.terrain[k] == MapData.Terrain.FOREST
		if not names.is_empty() and m.ground_variants[k] < names.size():
			if names[m.ground_variants[k]] != "" and not forest:
				problems.append("a named ground variant off an old forest tile")
		if m.plants[k] != e:
			var plant := PlantData.at(m.plants[k])
			if m.plant_variants[k] >= plant.variants():
				problems.append("a plant variant past its kind's")
			elif not plant.variant_names.is_empty() and plant.variant_names[m.plant_variants[k]] != "":
				problems.append("a named plant variant")
		if m.structures[k] != e and m.structure_variants[k] >= StructureData.at(m.structures[k]).variants():
			problems.append("a structure variant past its kind's")
		if m.decorations[k] != e and m.decoration_variants[k] >= DecorationData.at(m.decorations[k]).variants():
			problems.append("a decoration variant past its kind's")
		for p in problems:
			if not first.has(p):
				first[p] = Vector2i(k % m.size, k / m.size)
	var out: Array[String] = []
	for p: String in first:
		out.append("%s (first at %s)" % [p, str(first[p])])
	return out


## What `m`'s moving queries break (docs/map-model-design.md §2, §6), each
## problem once with its first tile: walkable exactly where the old terrain is
## (MapData.terrain_passable, while both models exist); every crossing (road
## over fluid) walkable, a ford only where it may be one (shallow, a firm bed,
## a fluid that doesn't burn) at its fluid's shallow walk, a bridge at full
## speed, and a crossing's tiles that share a side alike (one run is a ford or a
## bridge all the way); other road at full speed; no ford off a crossing.
static func movement_problems(m: MapData) -> Array[String]:
	var first := {}
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			for p in _tile_movement_problems(m, t):
				if not first.has(p):
					first[p] = t
	var out: Array[String] = []
	for p: String in first:
		out.append("%s (first at %s)" % [p, str(first[p])])
	return out


## Where LegacyMap.refresh_tile writes other layers than fill() makes from the
## same old fields: on a copy of `m`, a few trees of every zone and old art
## felled as World.remove_tree does (the tile grass, its prop gone) and a few
## decorations of every art cleared as World.clear_decor does, each tile then
## refreshed, compared with the copy's old fields converted again. The names
## of the layers that differ (empty: none).
static func refresh_problems(m: MapData) -> Array[String]:
	var changed := m.copy()
	var per_kind := {}
	var trees: Array[Vector2i] = []
	for t: Vector2i in m.props:
		var key := "%s %s" % [m.zone(t), m.props[t]]
		if m.get_terrain(t) == MapData.Terrain.FOREST and int(per_kind.get(key, 0)) < REFRESHED_PER_KIND:
			per_kind[key] = int(per_kind.get(key, 0)) + 1
			trees.append(t)
	var decor: Array[Vector2i] = []
	var land := [MapData.Terrain.GRASS, MapData.Terrain.DESERT, MapData.Terrain.FOREST]
	for t: Vector2i in m.decor:
		var key := "decor %s" % m.decor[t]
		var open := m.get_terrain(t) in land and m.structure_at(t) == null
		if open and int(per_kind.get(key, 0)) < REFRESHED_PER_KIND:
			per_kind[key] = int(per_kind.get(key, 0)) + 1
			decor.append(t)
	for t in trees:
		changed.props.erase(t)
		changed.set_terrain(t, MapData.Terrain.GRASS)
		LegacyMap.refresh_tile(changed, t)
	for t in decor:
		changed.decor.erase(t)
		LegacyMap.refresh_tile(changed, t)
	var got := layers_of(changed)
	var want := layers_of(changed.copy())
	var out: Array[String] = []
	for i in got.size():
		if got[i] != want[i]:
			out.append(LAYER_NAMES[i])
	return out


## Where the game's tile queries on the layers answer otherwise than the old
## fields did, each problem once with its first tile (empty: none), while both
## models exist: a building's tile (MapData.buildable_at) exactly on old open
## land (grass or desert terrain), a tree (has_tree) exactly on an old forest
## tile with its prop, road, crossings and shallow water as the old terrain
## says, and a wrathwood's chance and look by the tree's art (plant_art_at) as
## by its old prop.
static func query_problems(m: MapData) -> Array[String]:
	var chances := Wrathwoods.data().wake_chance
	var first := {}
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			var v := m.get_terrain(t)
			var problems: Array[String] = []
			var open := v == MapData.Terrain.GRASS or v == MapData.Terrain.DESERT
			if m.buildable_at(t) != open:
				problems.append("buildable where the old terrain isn't open land, or the other way round")
			if m.has_tree(t) != (m.is_forest(t) and m.props.has(t)):
				problems.append("a tree where the old map has no forest tree, or the other way round")
			if m.road_at(t) != m.is_road(t):
				problems.append("road where the old terrain has none, or the other way round")
			if m.is_crossing(t) != m.crossings.has(t):
				problems.append("a crossing where the old map has none, or the other way round")
			if m.is_shallow_water(t) != (v == MapData.Terrain.SHALLOW):
				problems.append("shallow water where the old terrain has none, or the other way round")
			var old_art := str(m.props.get(t, ""))
			var old_chance: float = chances.get(old_art, 0.0)
			if m.has_tree(t) and not is_equal_approx(chances.get(m.plant_art_at(t), 0.0), old_chance):
				problems.append("a tree's wrathwood chance not as by its old prop")
			# A tree that may wake shows its own art while waking: the same as before.
			if m.has_tree(t) and old_chance > 0.0 and m.plant_art_at(t) != old_art:
				problems.append("a tree that may wake drawn otherwise than its old prop")
			for p in problems:
				if not first.has(p):
					first[p] = t
	var out: Array[String] = []
	for p: String in first:
		out.append("%s (first at %s)" % [p, str(first[p])])
	return out


## Where the map's own lists (MapData.spawns, the villages' buildings;
## §15.1) disagree with the old fields LegacyMap makes them from: a village's
## land spawns (those in its slice) are its home spawns, the water spawns
## `water_spawns`, and every village piece is one building of the village, of
## its kind, on the same tiles.
static func list_problems(m: MapData) -> Array[String]:
	var out: Array[String] = []
	var water := m.spawn_tiles(MapData.SPAWN_WATER)
	if not _same_tiles(water, m.water_spawns):
		out.append("water spawns %s, not the old %s" % [str(water), str(m.water_spawns)])
	for i in m.villages.size():
		var v := m.villages[i]
		var slice := int(v.get("slice", 0))
		var land: Array[Vector2i] = []
		land.assign(m.spawn_tiles(MapData.SPAWN_LAND).filter(func(t: Vector2i) -> bool: return m.slice_at(t) == slice))
		var home: Array[Vector2i] = []
		home.assign(v.get("home_spawns", []))
		if not _same_tiles(land, home):
			out.append("village %d: land spawns in its slice %s, its home spawns %s" % [i, str(land), str(home)])
		var left: Array[Dictionary] = []
		left.assign(v.get("buildings", []))
		for p in m.village_pieces(i):
			var tiles := MapData.piece_footprint(p)
			var k := left.find_custom(func(b: Dictionary) -> bool:
				return b["kind"] == p["kind"] and MapData.building_footprint(b) == tiles)
			if k < 0:
				out.append("village %d: no building for its %s at %s" % [i, p["kind"], str(p["tile"])])
			else:
				left.remove_at(k)
		if not left.is_empty():
			out.append("village %d: %d buildings without a piece" % [i, left.size()])
	return out


## What `m`'s looks break (MapLooks; docs/map-model-design.md §2, §3.4), each
## problem once with its first tile: every art a tile is drawn with exists;
## a bridge (road over fluid that is no ford) has one look all along, the
## bridge style of the ground at one of its ends (a road tile off the fluid
## beside it), and nothing else has a bridge look.
static func look_problems(m: MapData) -> Array[String]:
	var first := {}
	var seen := {}
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			var problems: Array[String] = []
			var arts: Array[String] = []
			arts.assign(MapLooks.ground_arts(m, t))
			arts.append(MapLooks.fluid_art(m, t))
			arts.append(MapLooks.crossing_art(m, t))
			for look in MapLooks.sprites(m, t):
				arts.append(look.art)
			for art in arts:
				if art != "" and not ArtManifest.SPRITES.has(art):
					problems.append("drawn with an art that doesn't exist (%s)" % art)
			var bridge := _crossing(m, t) and not m.crossing_is_ford(t)
			if (m.bridge_ground_at(t) != null) != bridge:
				problems.append("a bridge look off a bridge, or a bridge without one")
			elif bridge and not seen.has(t):
				problems.append_array(_bridge_problems(m, t, seen))
			for p in problems:
				if not first.has(p):
					first[p] = t
	var out: Array[String] = []
	for p: String in first:
		out.append("%s (first at %s)" % [p, str(first[p])])
	return out


## MapData.buildable_at on a small hand-built map, by what each kind's data
## says: [passed (bool), what it checks]. The ground and kinds are picked by
## their fields, never by id.
static func buildable_cases() -> Array[Array]:
	var out: Array[Array] = []
	var m := MapData.new(4)
	var t := Vector2i(1, 1)
	var plain := GroundData.index_of(_ground_where(true))
	m.grounds = m.filled_layer(plain)
	out.append([m.buildable_at(t), "plain buildable ground: buildable"])
	out.append([not m.buildable_at(Vector2i(-1, 0)), "off the map: not buildable"])
	var unbuildable := _ground_where(false)
	if unbuildable != &"":
		_put_byte(m, &"grounds", t, GroundData.index_of(unbuildable))
		out.append([not m.buildable_at(t), "ground that isn't buildable (GroundData.buildable)"])
		_put_byte(m, &"grounds", t, plain)
	for level in [2, -2]:
		_put_byte(m, &"levels", t, level + MapData.LEVEL_OFFSET)
		out.append([not m.buildable_at(t), "level %d: not buildable" % level])
	_put_byte(m, &"levels", t, 1 + MapData.LEVEL_OFFSET)
	out.append([m.buildable_at(t), "upland: buildable"])
	_put_byte(m, &"levels", t, MapData.LEVEL_OFFSET)
	_put_byte(m, &"roads", t, 1)
	out.append([not m.buildable_at(t), "road: not buildable"])
	_put_byte(m, &"roads", t, 0)
	_put_byte(m, &"fluids", t, 0)
	out.append([not m.buildable_at(t), "fluid: not buildable"])
	_put_byte(m, &"fluids", t, MapData.EMPTY)
	_put_byte(m, &"structures", t, 0)
	out.append([not m.buildable_at(t), "a structure: not buildable"])
	_put_byte(m, &"structures", t, MapData.EMPTY)
	for i in PlantData.count():
		var plant := PlantData.at(i)
		_put_byte(m, &"plants", t, i)
		if not plant.is_tree:
			_put_byte(m, &"plant_stages", t, MapData.EMPTY)
			var low_ok := m.buildable_at(t) and not m.has_tree(t)
			out.append([low_ok, "low plant %s: buildable, no tree" % plant.display_name])
			continue
		for stage in PlantData.STAGES.size():
			if not plant.allows_stage(stage):
				continue
			_put_byte(m, &"plant_stages", t, stage)
			var open := PlantData.STAGES[stage] in PlantData.OPEN_STAGES
			var what := "%s %s" % [plant.display_name, PlantData.STAGES[stage]]
			out.append([m.has_tree(t), "%s: a tree" % what])
			out.append([m.buildable_at(t) == open, "%s: buildable only at a stage that doesn't block" % what])
	return out


## `t`'s moving problems (movement_problems).
static func _tile_movement_problems(m: MapData, t: Vector2i) -> Array[String]:
	var out: Array[String] = []
	if m.is_passable(t) != m.terrain_passable(t):
		out.append("walkable where the old terrain isn't, or the other way round")
	var walk := m.walk_factor(t)
	if not _crossing(m, t):
		if m.crossing_is_ford(t):
			out.append("a ford off a crossing")
		if m.road_at(t) and not is_equal_approx(walk, 1.0):
			out.append("a road not at full speed")
		return out
	if not m.is_passable(t):
		out.append("a crossing that can't be walked")
	var fluid := m.fluid_at(t)
	var ford := m.crossing_is_ford(t)
	if ford:
		var may := m.fluid_depth_at(t) == FluidData.SHALLOW and m.ground_at(t).firm_bed and not fluid.burns
		if not may:
			out.append("a ford that may not be one (deep, a soft bed or burning)")
		if not is_equal_approx(walk, fluid.shallow_walk):
			out.append("a ford not at its fluid's shallow walk")
	elif not is_equal_approx(walk, 1.0):
		out.append("a bridge not at full speed")
	for nb in [t + Vector2i.RIGHT, t + Vector2i.DOWN]:
		if _crossing(m, nb) and m.crossing_is_ford(nb) != ford:
			out.append("a crossing half ford, half bridge")
	return out


## The bridge through `start`'s problems (look_problems); its tiles go into
## `seen`.
static func _bridge_problems(m: MapData, start: Vector2i, seen: Dictionary) -> Array[String]:
	var look := m.bridge_ground_at(start)
	var ends: Array[GroundData] = []
	var run: Array[Vector2i] = [start]
	seen[start] = true
	var out: Array[String] = []
	while not run.is_empty():
		var t: Vector2i = run.pop_back()
		if m.bridge_ground_at(t) != look:
			out.append("a bridge with two looks")
		for nb in MapData.neighbors4(t):
			if not m.road_at(nb) or seen.has(nb):
				continue
			if m.fluid_at(nb) == null:
				ends.append(m.ground_at(nb))
			else:
				seen[nb] = true
				run.append(nb)
	if not ends.is_empty() and look not in ends:
		out.append("a bridge not in the look of its ends' ground")
	return out


## Road over fluid on `t`.
static func _crossing(m: MapData, t: Vector2i) -> bool:
	return m.road_at(t) and m.fluid_at(t) != null


## Whether `a` and `b` hold the same tiles, each as often.
static func _same_tiles(a: Array[Vector2i], b: Array[Vector2i]) -> bool:
	var x := a.duplicate()
	var y := b.duplicate()
	x.sort_custom(MapData.row_order)
	y.sort_custom(MapData.row_order)
	return x == y


## A ground whose `buildable` is `buildable`; &"" if there is none.
static func _ground_where(buildable: bool) -> StringName:
	for id in GroundData.ids():
		if GroundData.find(id).buildable == buildable:
			return id
	return &""


static func _put_byte(m: MapData, layer: StringName, t: Vector2i, value: int) -> void:
	var a: PackedByteArray = m.get(layer)
	a[m.index(t)] = value
	m.set(layer, a)
