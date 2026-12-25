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


## Every layer of `m`, in a fixed order (to compare two conversions).
static func layers_of(m: MapData) -> Array[PackedByteArray]:
	return [
		m.levels, m.grounds, m.ground_variants, m.plants, m.plant_stages, m.plant_variants, m.fluids,
		m.fluid_depths, m.structures, m.structure_variants, m.roads, m.decorations, m.decoration_variants,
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
