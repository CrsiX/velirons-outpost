extends RefCounted
## The map model's layers (MapData.levels, grounds, plants, ...) checked tile by
## tile, for mapgen_bot (generated maps) and map_format_bot (map files):
## `layout_problems` are what every map's layers keep (sizes, valid indices,
## the exclusive layers); `conversion_problems` what LegacyMap promises beyond
## the model (no named variant painted but a forest floor on an old forest
## tile), so MapModel doesn't take them for model rules; `model_breaks` counts
## the model's tile rules (docs/map-model-design.md §2, §15.1) a map breaks.
## The full load checks come with MapModel; until then the bots assert the
## ground rules (GROUND_RULES) on generated maps and print the rest as a report.

## The rules of `model_breaks` that keep kinds on their grounds (and levels).
const GROUND_RULES: Array[String] = [
	"a plant off its grounds", "a decoration off its grounds", "a structure off its grounds or levels",
]


## Every layer of `m`, in a fixed order (to compare two conversions).
static func layers_of(m: MapData) -> Array[PackedByteArray]:
	return [
		m.levels, m.grounds, m.ground_variants, m.plants, m.plant_stages, m.plant_variants, m.fluids,
		m.fluid_depths, m.structures, m.structure_variants, m.roads, m.decorations, m.decoration_variants,
	]


## What `m`'s layers break of what every map's layers keep: each problem once,
## with its first tile; empty when none.
static func layout_problems(m: MapData) -> Array[String]:
	var out: Array[String] = []
	var n := m.size * m.size
	for layer in layers_of(m):
		if layer.size() != n:
			out.append("a layer of %d tiles, not %d" % [layer.size(), n])
			return out
	var first := {}
	for k in n:
		for p in _tile_layout(m, k):
			if not first.has(p):
				first[p] = Vector2i(k % m.size, k / m.size)
	for p: String in first:
		out.append("%s (first at %s)" % [p, str(first[p])])
	return out


## What tile `k` breaks of the layout rules.
static func _tile_layout(m: MapData, k: int) -> Array[String]:
	var out: Array[String] = []
	var e := MapData.EMPTY
	if m.levels[k] > MapData.LEVEL_OFFSET * 2:
		out.append("a level outside -2..+2")
	if m.grounds[k] >= GroundData.count():
		out.append("a ground index past the table")
		return out
	var ground := GroundData.at(m.grounds[k])
	if m.ground_variants[k] >= ground.variants():
		out.append("a ground variant past its kind's")
	var kinds := 0
	if m.plants[k] != e:
		kinds += 1
		if m.plants[k] >= PlantData.count():
			out.append("a plant index past the table")
		else:
			var plant := PlantData.at(m.plants[k])
			var stage := int(m.plant_stages[k])
			if plant.is_tree and (stage == e or stage >= PlantData.STAGES.size() or not plant.allows_stage(stage)):
				out.append("a tree without a stage it may have")
			if not plant.is_tree and stage != e:
				out.append("a low plant with a stage")
			if m.plant_variants[k] >= plant.variants():
				out.append("a plant variant past its kind's")
	elif m.plant_stages[k] != e:
		out.append("a stage without a plant")
	if m.fluids[k] != e:
		kinds += 1
		if m.fluids[k] >= FluidData.count() or m.fluid_depths[k] >= FluidData.DEPTHS.size():
			out.append("a fluid or depth index past its table")
	if m.structures[k] != e:
		kinds += 1
		if m.structures[k] >= StructureData.count():
			out.append("a structure index past the table")
		elif m.structure_variants[k] >= StructureData.at(m.structures[k]).variants():
			out.append("a structure variant past its kind's")
	if m.decorations[k] != e:
		if m.decorations[k] >= DecorationData.count():
			out.append("a decoration index past the table")
		elif m.decoration_variants[k] >= DecorationData.at(m.decorations[k]).variants():
			out.append("a decoration variant past its kind's")
	if kinds > 1:
		out.append("two of plant, fluid and structure on one tile")
	if m.roads[k] > 1:
		out.append("a road value other than 0 or 1")
	return out


## What `m`'s layers break of LegacyMap's own promises: no named plant
## variant, and no named ground variant but a forest floor on an old forest
## tile. Each problem once, with its first tile. Assumes `layout_problems` found
## nothing.
static func conversion_problems(m: MapData) -> Array[String]:
	var first := {}
	for k in m.size * m.size:
		var problem := ""
		var ground := GroundData.at(m.grounds[k])
		var names := ground.variant_names
		var forest := m.terrain[k] == MapData.Terrain.FOREST
		if not names.is_empty() and names[m.ground_variants[k]] != "" and not forest:
			problem = "a named ground variant off an old forest tile"
		if m.plants[k] != MapData.EMPTY:
			var plant := PlantData.at(m.plants[k])
			if not plant.variant_names.is_empty() and plant.variant_names[m.plant_variants[k]] != "":
				problem = "a named plant variant"
		if problem != "" and not first.has(problem):
			first[problem] = Vector2i(k % m.size, k / m.size)
	var out: Array[String] = []
	for p: String in first:
		out.append("%s (first at %s)" % [p, str(first[p])])
	return out


## The model's tile rules `m` breaks: rule -> [how many tiles, the first one].
## Assumes `layout_problems` found nothing.
static func model_breaks(m: MapData) -> Dictionary:
	var out := {}
	var covered := {}
	var pieces: Array[Dictionary] = m.village_layout.duplicate()
	for v in m.abandoned:
		pieces.append_array(v.get("pieces", []))
	for p in pieces:
		for t in MapData.piece_footprint(p):
			covered[t] = true
	for o in m.objects:
		for t in Building.footprint(o["tile"], int(o.get("size", 1))):
			covered[t] = true
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			for rule in _tile_breaks(m, t, covered.has(t)):
				if out.has(rule):
					out[rule][0] += 1
				else:
					out[rule] = [1, t]
	return out


static func _tile_breaks(m: MapData, t: Vector2i, covered: bool) -> Array[String]:
	var out: Array[String] = []
	var ground := StringName(GroundData.id_at(m.grounds[m.index(t)]))
	var level := m.level_at(t)
	var plant := m.plant_at(t)
	var fluid := m.fluid_at(t)
	var structure := m.structure_at(t)
	var decoration := m.decoration_at(t)
	var road := m.road_at(t)
	if plant != null and not plant.grows_on(ground):
		out.append(GROUND_RULES[0])
	if decoration != null and not decoration.lies_on(ground):
		out.append(GROUND_RULES[1])
	if structure != null and not (structure.stands_on(ground) and structure.allows_level(level)):
		out.append(GROUND_RULES[2])
	if fluid != null and level == 2:
		out.append("a fluid on +2")
	if absi(level) == 2 and (plant != null or decoration != null or road):
		out.append("a plant, decoration or road on +2 or -2")
	if road and structure != null and (structure.blocks or structure.is_landmark()):
		out.append("a road on a blocking or several-tile structure")
	if decoration != null and (road or structure != null or (plant != null and plant.is_tree)):
		out.append("a decoration on a road, structure or tree")
	if decoration != null and fluid != null and not decoration.on_fluid:
		out.append("a decoration on a fluid")
	if covered and (plant != null or fluid != null or structure != null or decoration != null):
		out.append("a plant, fluid, structure or decoration under a village piece or object")
	return out
