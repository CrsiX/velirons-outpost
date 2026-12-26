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
]
## How many tiles of each kind of old tree or decoration refresh_problems
## changes.
const REFRESHED_PER_KIND := 3


## Every layer of `m`, in a fixed order (to compare two conversions).
static func layers_of(m: MapData) -> Array[PackedByteArray]:
	return [
		m.levels, m.grounds, m.ground_variants, m.plants, m.plant_stages, m.plant_variants, m.fluids,
		m.fluid_depths, m.structures, m.structure_variants, m.roads, m.decorations, m.decoration_variants,
		m.fords,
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


## Road over fluid on `t`.
static func _crossing(m: MapData, t: Vector2i) -> bool:
	return m.road_at(t) and m.fluid_at(t) != null
