extends RefCounted
## Map format 9's reader (MapJson.read_v9; docs/map-model-design.md §15.1)
## checked for map_format_bot: a map written and read back is the same map,
## JSON's freedoms and the optional keys are accepted, and every rule of the
## format is refused with its place; model rules through MapModelChecks, but
## object placement (only reported until the generator spec). Each function
## returns its failures, one line each (none: it holds).

const LayerRules := preload("res://tests/map_layer_rules.gd")
## A change in refusal_problems that leaves a key out.
const ERASE := &"<erase>"
## A case in refusal_problems whose change the format accepts (its map may
## still break a model rule).
const FORMAT_KEPT := &"<format kept>"


## `m` written (indented and minified) and read back: a plain MapData without
## errors that writes the same bytes, with `m`'s layers (fords and bridges
## derived), every village played with `m`'s rect, gates and slice, each
## object's slice and art (a lair's theme) those of `m`'s with its id, each camp guarding the
## treasure (by id) `m`'s guards and that treasure naming it as its guard.
static func round_trip_problems(m: MapData, what: String) -> Array[String]:
	var out: Array[String] = []
	var text := MapJson.write_v9(m)
	var flat := MapJson.write_v9(m, false)
	for form: String in ["indented", "minified"]:
		var r := MapJson.read_v9(text if form == "indented" else flat)
		var back: MapData = r["map"]
		if back == null:
			out.append("%s, %s: refused (%s)" % [what, form, _first_errors(r)])
			continue
		if back is LegacyMap:
			out.append("%s, %s: read into a LegacyMap" % [what, form])
		if MapJson.write_v9(back) != text or MapJson.write_v9(back, false) != flat:
			out.append("%s, %s: read and written again, other bytes" % [what, form])
		if LayerRules.layers_of(back) != LayerRules.layers_of(m):
			out.append("%s, %s: other layers (or crossings) than the map's" % [what, form])
		out.append_array(_derived_problems(m, back, "%s, %s" % [what, form]))
	return out


## `m` (a map with a bridge) with every bridge tile made a ford, its road
## over a shallow fluid that doesn't burn on a firm bed: that map keeps the
## model's rules and has fords, and reads back the same (fords derived).
static func ford_problems(m: MapData) -> Array[String]:
	var f := MapData.from_bytes(m.to_bytes())
	var bed := -1
	for i in GroundData.count():
		var g := GroundData.at(i)
		if bed < 0 and g.firm_bed and not g.no_fluid and g.only_under_fluid == &"":
			bed = i
	var calm := -1
	for i in FluidData.count():
		if calm < 0 and not FluidData.at(i).burns:
			calm = i
	if bed < 0 or calm < 0:
		return ["fords: no firm bed or no fluid that doesn't burn"]
	for k in f.bridge_grounds.size():
		if f.bridge_grounds[k] == MapData.EMPTY:
			continue
		f.grounds[k] = bed
		f.ground_variants[k] = 0
		if FluidData.at(f.fluids[k]).burns:
			f.fluids[k] = calm
		f.fluid_depths[k] = FluidData.SHALLOW
	f.derive_crossings()
	if not f.fords.has(1):
		return ["fords: the bridges made fords give none"]
	var broken := MapModelChecks.problems(f).filter(
			func(p: Dictionary) -> bool: return not p["rule"] in MapModelChecks.REPORTED_ONLY)
	if not broken.is_empty():
		return ["fords: the map with fords breaks the model (%s)" % str(broken[0]["text"])]
	return round_trip_problems(f, "the map with fords")


## Where what `back` derives from its villages and objects isn't `m`'s.
static func _derived_problems(m: MapData, back: MapData, what: String) -> Array[String]:
	var out: Array[String] = []
	if back.played != back.villages.size() or back.villages.size() != m.villages.size():
		out.append("%s: %d villages, %d played; the map has %d" % [
			what, back.villages.size(), back.played, m.villages.size()])
		return out
	for i in m.villages.size():
		for key: String in ["center", "rect", "gates", "slice"]:
			if back.villages[i][key] != m.villages[i][key]:
				out.append("%s: village %d's %s %s, the map's %s" % [
					what, i, key, back.villages[i][key], m.villages[i][key]])
	if back.village_rect != m.village_rect or back.gates != m.gates or back.slices != m.slices:
		out.append("%s: other played villages' gates, rect or slices than the map's" % what)
	if back.objects.size() != m.objects.size():
		out.append("%s: %d objects, the map has %d" % [what, back.objects.size(), m.objects.size()])
		return out
	var held_by_id := {}
	for o in m.objects:
		held_by_id[int(o["id"])] = o
	for i in back.objects.size():
		var o := back.objects[i]
		var held: Dictionary = held_by_id.get(int(o["id"]), {})
		var same := not held.is_empty() and int(o.get("slice", -1)) == int(held["slice"])
		if not same or [o.get("art"), o.get("theme")] != [held.get("art"), held.get("theme")]:
			out.append("%s: object %d's slice, art or theme isn't the map's" % [what, int(o["id"])])
			continue
		if str(o["kind"]) == MapJson.CAMP:
			var g := int(o["guards"])
			var h := int(held["guards"])
			var guarded := -1 if g < 0 else int(back.objects[g]["id"])
			var held_guarded := -1 if h < 0 else int(m.objects[h]["id"])
			if guarded != held_guarded or (g >= 0 and int(back.objects[g]["guard"]) != i):
				out.append("%s: camp %d guards id %d, the map's %d, or its treasure doesn't name it" % [
					what, int(o["id"]), guarded, held_guarded])
	return out


## `m` (two villages or more) in format 9 with its second village's id that
## of its first: refused, naming the place.
static func village_id_problems(m: MapData) -> Array[String]:
	var d: Dictionary = JSON.parse_string(MapJson.write_v9(m))
	d["villages"][1]["id"] = d["villages"][0]["id"]
	var r := MapJson.read_v9(JSON.stringify(d))
	var want := "villages[1].id: id %d is used twice" % int(d["villages"][0]["id"])
	if r["map"] != null or not (r["errors"] as Array).has(want):
		return ["a village id twice: not refused with \"%s\" (%s)" % [want, _first_errors(r)]]
	return []


## What `m`'s format 9 text, changed only in ways JSON or §15.1 allow, reads
## back as: the same map for a BOM, CRLF, minified, sorted keys, tabs, whole
## numbers as `2.0`, lists in another order and another character assignment;
## the defaults for the optional keys left out; a variant past its kind's
## count wrapped round; a camp guarding nothing (`"guards": null`).
static func tolerance_problems(m: MapData) -> Array[String]:
	var out: Array[String] = []
	var text := MapJson.write_v9(m)
	var d: Dictionary = JSON.parse_string(text)
	var reordered := d.duplicate(true)
	for list: String in ["objects", "spawns", "villages"]:
		(reordered[list] as Array).reverse()
	for v: Dictionary in reordered["villages"]:
		(v["buildings"] as Array).reverse()
	var same := {
		"a UTF-8 BOM": String.chr(0xFEFF) + text,
		"\\r\\n line ends": text.replace("\n", "\r\n"),
		"minified": JSON.stringify(d),
		"keys sorted": JSON.stringify(d, "  ", true),
		"tab-indented": JSON.stringify(d, "\t"),
		"whole numbers as floats": text.replace("\"version\": 9,", "\"version\": 9.0,").replace(
				"\"upgrade\": 1,", "\"upgrade\": 1.0,"),
		"lists in another order": JSON.stringify(reordered),
		"another character assignment": JSON.stringify(_reassigned(d)),
	}
	for what: String in same:
		var r := MapJson.read_v9(same[what])
		if r["map"] == null or MapJson.write_v9(r["map"]) != text:
			out.append("%s: not read as the same map (%s)" % [what, _first_errors(r)])
	out.append_array(_left_out_problems(d))
	out.append_array(_wrap_problems(m, d))
	out.append_array(_unguarded_problems(d))
	return out


## `d` with every mapped sub-layer's characters handed out from the end of
## MapJson.PALETTE_LETTERS instead of from its start.
static func _reassigned(d: Dictionary) -> Dictionary:
	var e := d.duplicate(true)
	var mapped: Array[Dictionary] = [e["layers"]["slices"]]
	for layer: String in MapJson.SUB_LAYERS:
		for sub: String in MapJson.SUB_LAYERS[layer]:
			mapped.append(e["layers"][layer][sub])
	var letters := MapJson.PALETTE_LETTERS
	for sub_layer in mapped:
		var mapping := {}
		var swap := {".": "."}
		for c: String in sub_layer["mapping"]:
			var to := letters[letters.length() - 1 - letters.find(c)]
			swap[c] = to
			mapping[to] = sub_layer["mapping"][c]
		var rows: Array = []
		for row: String in sub_layer["rows"]:
			var chars := PackedStringArray()
			for c in row:
				chars.append(swap[c])
			rows.append("".join(chars))
		sub_layer["mapping"] = mapping
		sub_layer["rows"] = rows
	return e


## The optional keys left out read as their defaults (§15.1): metadata's
## description and author "", origin a hand-made map's; the variant
## sub-layers 0; no structures, decorations, objects or spawns; a building's
## flip false, upgrade, hp and construction 1.
static func _left_out_problems(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var e := d.duplicate(true)
	for key: String in ["description", "author", "origin"]:
		e["metadata"].erase(key)
	for layer: String in MapJson.SUB_LAYERS:
		e["layers"][layer].erase(MapJson.VARIANT)
	e["layers"].erase("structure")
	e["layers"].erase("decor")
	e.erase("objects")
	e.erase("spawns")
	for v: Dictionary in e["villages"]:
		for b: Dictionary in v["buildings"]:
			for key: String in ["flip", "upgrade", "hp", "construction"]:
				b.erase(key)
	var r := MapJson.read_v9(JSON.stringify(e))
	var m: MapData = r["map"]
	if m == null:
		return ["optional keys left out: refused (%s)" % _first_errors(r)]
	var origin: Dictionary = m.meta["origin"]
	var meta_ok: bool = (
			m.meta["description"] == "" and m.meta["author"] == "" and m.seed_value == 0
			and origin["generator_seed"] == null and origin["edited"] == true and origin["game_version"] == ""
	)
	if not meta_ok:
		out.append("optional metadata left out: %s, not the defaults" % str(m.meta))
	var zero := m.filled_layer(0)
	var empty := m.filled_layer(MapData.EMPTY)
	var variants_ok := (
			m.ground_variants == zero and m.plant_variants == zero and m.structure_variants == zero
			and m.decoration_variants == zero
	)
	if not variants_ok:
		out.append("variant sub-layers left out: not 0 everywhere")
	if m.structures != empty or m.decorations != empty or not m.objects.is_empty() or not m.spawns.is_empty():
		out.append("structure, decor, objects and spawns left out: not empty")
	for b in m.all_buildings():
		if b["flip"] != false or b["upgrade"] != 1 or b["hp"] != 1.0 or b["construction"] != 1.0:
			out.append("a building's flip, upgrade, hp and construction left out: %s, not the defaults" % str(b))
			break
	return out


## Each ground variant raised by a multiple of every ground's number of
## variants reads back as the map's (it wraps round, §2).
static func _wrap_problems(m: MapData, d: Dictionary) -> Array[String]:
	var e := d.duplicate(true)
	var step := 1
	for i in GroundData.count():
		var count := maxi(1, GroundData.at(i).variants())
		var common := step
		while common % count != 0:
			common += step
		step = common
	var variants: Dictionary = e["layers"]["ground"]["variant"]
	var raised := {}
	for c: String in variants["mapping"]:
		raised[c] = int(variants["mapping"][c]) + step
	variants["mapping"] = raised
	var r := MapJson.read_v9(JSON.stringify(e))
	var back: MapData = r["map"]
	if back == null or back.ground_variants != m.ground_variants:
		return ["ground variants past their kind's count: not wrapped round to the map's (%s)" % _first_errors(r)]
	return []


## A camp whose `guards` is null guards nothing (-1 in memory), its treasure
## then has no guard, and it is written as null again.
static func _unguarded_problems(d: Dictionary) -> Array[String]:
	var e := d.duplicate(true)
	var camp := _first(e, MapJson.CAMP)
	if camp.is_empty():
		return ["the map has no camp"]
	camp["guards"] = null
	var r := MapJson.read_v9(JSON.stringify(e))
	var m: MapData = r["map"]
	if m == null:
		return ["a camp with \"guards\": null is refused (%s)" % _first_errors(r)]
	var out: Array[String] = []
	for o in m.objects:
		if int(o["id"]) == int(camp["id"]) and int(o["guards"]) != -1:
			out.append("a camp with \"guards\": null guards index %d, not -1" % int(o["guards"]))
	if JSON.parse_string(MapJson.write_v9(m)) != e:
		out.append("a camp guarding nothing isn't written back as \"guards\": null")
	return out


## Every format rule of §15.1 broken once in `m`'s text: refused, an error
## naming the place; model rules through MapModelChecks (by their rule, with
## the tile), and a map breaking only object placement read. Every object
## field is required (each left out of an object of each kind), and a camp,
## an unlock site or a mine is one tile wide.
static func refusal_problems(m: MapData) -> Array[String]:
	var text := MapJson.write_v9(m)
	var probe: Dictionary = JSON.parse_string(text)
	var n := m.size
	var unused := _unused_ground(m)
	var camp := (probe["objects"] as Array).find(_first(probe, MapJson.CAMP))
	var camp_id: Variant = probe["objects"][camp]["id"] if camp >= 0 else 0
	var ground := ["layers", "ground", "kind"]
	var building := ["villages", 0, "buildings", 0]
	var at := "villages[0].buildings[0]."
	var first: Dictionary = _building(probe)
	var first_at: Array = first["position"]
	var first_kind := str(first["kind"]).replace("_", " ")
	var road := _road_tile(probe)
	var object_at: Dictionary = probe["objects"][0]
	var inland := _inland_tile(probe)
	var guarded: Variant = probe["objects"][camp]["guards"] if camp >= 0 else null
	var guarded_id := 0 if guarded == null else int(guarded)
	var top := (probe["objects"] as Array).size()
	var odd_lair := unlisted_lair()
	var wide_ruin := ""
	for b in MapJson.RUIN_BUILDINGS:
		if BuildingData.find(StringName(b)).size > 1:
			wide_ruin = b
	# [what, the path of keys and indices changed, the new value (ERASE: left
	# out; a Callable: made from the old one), what the error says].
	var changes: Array = [
		["another format", ["format"], "other", "format: must be"],
		["format 8", ["version"], 8, "version: must be at least 9"],
		["a newer version", ["version"], 10, "version: 10 is newer than this game knows"],
		["a required key missing", ["villages"], ERASE, "villages: missing"],
		["layers not an object", ["layers"], 5, "layers: must be an object"],
		["an unknown top-level key", ["size"], n, "size: unknown key"],
		["an unknown metadata key", ["metadata", "seed"], 1, "metadata.seed: unknown key"],
		["an origin key missing", ["metadata", "origin", "edited"], ERASE, "metadata.origin.edited: missing"],
		["an unknown map type", ["metadata", "map_type"], "moon", "metadata.map_type: must be one of"],
		["a name too long", ["metadata", "name"], "x".repeat(MapJson.NAME_MAX + 1), "metadata.name: must be"],
		["an unknown layer", ["layers", "terrain"], {}, "layers.terrain: unknown key"],
		["a layer missing", ["layers", "plants"], ERASE, "layers.plants: missing"],
		["an unknown key in a fixed layer", ["layers", "road", "mapping"], {}, "layers.road.mapping: unknown key"],
		["an unknown sub-layer", ["layers", "fluid", "variant"], {}, "layers.fluid.variant: unknown key"],
		["a sub-layer missing", ["layers", "plants", "stage"], ERASE, "layers.plants.stage: missing"],
		["fewer than 10 rows", ["layers", "level", "rows"], _rows(9), "layers.level.rows: 9 rows, but a map is 10 to"],
		["more rows than the largest map", ["layers", "level", "rows"], _rows(Config.MAP_SIZES.max() + 1),
				"rows, but a map is 10 to"],
		["a level row too short", ["layers", "level", "rows", 3], ".".repeat(n - 1),
				"layers.level.rows row 3: has %d characters, needs %d" % [n - 1, n]],
		["a sub-layer of other rows", ground + ["rows"], _rows(n - 1),
				"layers.ground.kind.rows: must be a list of %d rows" % n],
		["a sub-layer row too long", ["layers", "decor", "kind", "rows", 2], ".".repeat(n + 1),
				"layers.decor.kind.rows row 2: must be text of %d characters" % n],
		["an unknown level code", ["layers", "level", "rows", 1], _char_at(0, "X"),
				"layers.level.rows row 1, column 0: unknown code \"X\""],
		["an unknown road code", ["layers", "road", "rows", 0], _char_at(4, "r"),
				"layers.road.rows row 0, column 4: unknown code \"r\""],
		["a mapping character outside a-zA-Z0-9", ground + ["mapping", "-"], unused,
				"layers.ground.kind.mapping: \"-\" is not a mapping character"],
		["a row character not in the mapping", ground + ["rows", 0], _char_at(0, "9"),
				"layers.ground.kind.rows row 0, column 0: \"9\" isn't in the mapping"],
		["an unused mapping entry", ground + ["mapping", "9"], unused,
				"layers.ground.kind.mapping.9: isn't used in the rows"],
		# "a" is the first tile's ground.
		["two characters for one value", ground + ["mapping", "z"], GroundData.id_at(m.grounds[0]),
				"layers.ground.kind.mapping.z: the same value as \"a\""],
		["an unknown kind", ground + ["mapping", "a"], "moon_dust",
				"layers.ground.kind.mapping.a: unknown value \"moon_dust\""],
		["an unknown stage", ["layers", "plants", "stage", "mapping", "a"], "huge",
				"layers.plants.stage.mapping.a: unknown value \"huge\""],
		["an unknown depth", ["layers", "fluid", "depth", "mapping", "a"], "middling",
				"layers.fluid.depth.mapping.a: unknown value \"middling\""],
		["a variant not whole", ["layers", "ground", "variant", "mapping", "a"], 0.5,
				"layers.ground.variant.mapping.a: must be a whole number"],
		["a negative variant", ["layers", "ground", "variant", "mapping", "a"], -1,
				"layers.ground.variant.mapping.a: must be 0 or more"],
		["a tile without ground", ground + ["rows", 0], _char_at(0, "."),
				"layers.ground.kind row 0, column 0: \".\", but every tile has a ground"],
		["a tile in no slice", ["layers", "slices", "rows", 0], _char_at(1, "."),
				"layers.slices row 0, column 1: \".\", but every tile is in a slice"],
		["a slice past the villages", ["layers", "slices", "mapping", "a"], maxi(1, m.villages.size()),
				"layers.slices.mapping.a: must be 0 to %d" % (maxi(1, m.villages.size()) - 1)],
		["a village id past 0..n-1", ["villages", 0, "id"], 5, "villages[0].id: ids must be 0 to"],
		["an unknown key in a village", ["villages", 0, "spawns"], [], "villages[0].spawns: unknown key"],
		["an unknown building kind", building + ["kind"], "castle", at + "kind: unknown building \"castle\""],
		["an unknown key in a building", building + ["tile"], [1, 1], at + "tile: unknown key"],
		["a building's material missing", building + ["material"], ERASE, at + "material: missing"],
		["an unknown material", building + ["material"], "marble", at + "material: must be one of"],
		["upgrade 0", building + ["upgrade"], 0, at + "upgrade: must be 1 to"],
		["an upgrade past the kind's levels", building + ["upgrade"], 99, at + "upgrade: must be 1 to"],
		["hp above 1", building + ["hp"], 1.5, at + "hp: must be a number from 0 to 1"],
		["construction below 0", building + ["construction"], -0.1, at + "construction: must be a number from 0 to 1"],
		["flip not true or false", building + ["flip"], 1, at + "flip: must be true or false"],
		["a building outside the map", building + ["position"], [n, 0],
				at + "position: [%d, 0] is outside the map" % n],
		["an object's tile key", ["objects", 0, "tile"], [0, 0], "objects[0].tile: unknown key"],
		["an unknown object kind", ["objects", 0, "kind"], "dragon", "objects[0].kind: must be one of"],
		["an object id 0", ["objects", 0, "id"], 0, "objects[0].id: must be 1 or more"],
		["a camp guarding an unknown id", ["objects", camp, "guards"], 9999,
				".guards: 9999 isn't the id of a treasure"],
		["a camp guarding itself", ["objects", camp, "guards"], camp_id,
				".guards: %d isn't the id of a treasure" % camp_id],
		["an unknown object field", ["objects", 0, "colour"], "red", "objects[0].colour: unknown key"],
		["a village centre off the map", ["villages", 0, "center"], [0, n],
				"villages[0].center: [0, %d] is outside the map" % n],
		["a land spawn off the map's edge", ["spawns"], [{"kind": "land", "position": [inland.x, inland.y]}],
				["map model (spawn): ", "spawn [%d, %d] isn't a road tile at the map's edge" % [inland.x, inland.y]]],
		["an unknown spawn kind", ["spawns", 0, "kind"], "air", "spawns[0].kind: must be one of"],
		["a spawn outside the map", ["spawns", 0, "position"], [0, n],
				"spawns[0].position: [0, %d] is outside the map" % n],
		["a building's id also an object's", building + ["id"], probe["objects"][0]["id"],
				["map model (id): ", "A %s at [%d, %d] with id %d" % [
					object_at["kind"], object_at["position"][0], object_at["position"][1], object_at["id"]]]],
	]
	# [what, the changed text from the parsed one, what the error says].
	var made: Array = [
		["not JSON", func(_d: Dictionary) -> Variant: return "{ not json", "not valid JSON"],
		["a list at the top", func(_d: Dictionary) -> Variant: return "[1]", "must hold a JSON object"],
		["format 8's version key", _with_old_version_key,
				"version: missing (\"format_version\" is format 1 to 8's key)"],
		["a variant where the kind has none", _sub_disagrees.bind("plants", "variant", false),
				"where layers.plants.species has none"],
		["no variant where the kind has one", _sub_disagrees.bind("plants", "variant", true),
				"\".\" where layers.plants.species has one"],
		["a depth where there is no fluid", _sub_disagrees.bind("fluid", "depth", false),
				"where layers.fluid.kind has none"],
		["a stage where there is no plant", _sub_disagrees.bind("plants", "stage", false),
				"layers.plants.stage row %s: a value where layers.plants.species has none" % _first_place(
					probe, "plants", false)],
		["two camps on one treasure", func(d: Dictionary) -> Variant: return _with_second_camp(d, camp, guarded),
				"objects (id 100000).guards: treasure %d is guarded by two camps" % guarded_id],
		["villages past the slots", _with_village_copy,
				"villages: %d villages, but a %dx%d map holds at most" % [m.villages.size() + 1, n, n]],
		["a material on a kind without", func(d: Dictionary) -> Variant: return _with_plain_building(d, n),
				"villages[0].buildings[%d].material: a" % (m.villages[0]["buildings"] as Array).size()],
		["two buildings on one tile", _with_twin_building,
				["map model (overlap): ", "A %s at [%d, %d] on the same tile" % [
					first_kind, first_at[0], first_at[1]]]],
		["a road on a mountain", _road_on_mountain, ["map model (high_or_chasm): ", "at [%d, %d]" % [road.x, road.y]]],
		["a ruin of a size no ruin has", _with_objects.bind([_ruin_of(MapJson.RUIN_BUILDINGS[0], 7)]),
				"objects[%d].size: 7, but a ruined %s is" % [top, MapJson.RUIN_BUILDINGS[0]]],
		["a ruin not as wide as its building", _with_objects.bind([_ruin_of(wide_ruin, 1)]),
				"objects[%d].size: 1, but a ruined %s is" % [top, wide_ruin]],
		["a lair of a size its theme doesn't list", _with_objects.bind([_lair_of(odd_lair[0], odd_lair[1])]),
				"objects[%d].size: %s" % [top, LairThemeData.find(odd_lair[0]).size_refusal(odd_lair[1])]],
		["an unknown lair theme", _with_objects.bind([_lair_of(&"dragon_nest", 1)]),
				"objects[%d].theme: unknown lair theme \"dragon_nest\"" % top],
	]
	var kinds := _one_of_each()
	for o in kinds:
		var kind := str(o["kind"])
		if not MapJson.ONE_TILE_KINDS.has(kind):
			continue
		var wide: Dictionary = o.duplicate(true)
		wide["size"] = 2
		made.append(["a %s 2 wide" % kind, _with_objects.bind([wide]),
				"objects[%d].size: 2, but a %s is 1 tile wide" % [top, kind]])
	for k in kinds.size():
		var kind := str(kinds[k]["kind"])
		for field: String in kinds[k]:
			if field == "kind":
				continue
			var without: Dictionary = kinds[k].duplicate(true)
			without.erase(field)
			made.append(["a %s without %s" % [kind, field], _with_objects.bind([without]),
					"objects[%d].%s: missing" % [top, field]])
	made.append(["the objects of every kind, whole", _with_objects.bind(kinds), FORMAT_KEPT])
	for c: Array in changes:
		var path: Array = c[1]
		var value: Variant = c[2]
		made.append([c[0], func(d: Dictionary) -> Variant: return _changed(d, path, value), c[3]])
	var out: Array[String] = []
	if camp < 0:
		out.append("the map has no camp")
	for c: Array in made:
		var d: Dictionary = JSON.parse_string(text)
		var changed: Variant = (c[1] as Callable).call(d)
		var src: String = changed if changed is String else JSON.stringify(changed)
		var r := MapJson.read_v9(src)
		var errors: Array = r["errors"]
		if c[2] is StringName and c[2] == FORMAT_KEPT:
			# Only a format error would refuse them before the model's rules.
			if errors.any(func(e: String) -> bool: return not e.begins_with("map model")):
				out.append("%s: refused before the map model (%s)" % [c[0], _first_errors(r)])
			continue
		var parts: Array = c[2] if c[2] is Array else [c[2]]
		var named := errors.any(func(e: String) -> bool: return parts.all(func(part: String) -> bool: return part in e))
		if r["map"] != null or not named:
			out.append("%s: not refused with %s (%s)" % [c[0], str(parts), _first_errors(r)])
	out.append_array(_placement_problems(text))
	out.append_array(missing_once_problems(m))
	return out


## `d` with the value at `path` (keys and indices) set to `value`, left out
## (ERASE), or made from the old one (a Callable).
static func _changed(d: Dictionary, path: Array, value: Variant) -> Dictionary:
	var at: Variant = d
	for i in path.size() - 1:
		at = at[path[i]]
	var last: Variant = path[-1]
	if value is StringName and value == ERASE:
		(at as Dictionary).erase(last)
	elif value is Callable:
		at[last] = (value as Callable).call(at[last])
	else:
		at[last] = value
	return d


## `d` naming its version as formats 1 to 8 do (`format_version`).
static func _with_old_version_key(d: Dictionary) -> Dictionary:
	d["format_version"] = d["version"]
	d.erase("version")
	return d


## `m` in format 9 without `metadata` and `villages` (every tile then in
## slice 0, so the slices still fit) is refused with each reported missing
## once, and nothing else.
static func missing_once_problems(m: MapData) -> Array[String]:
	var d: Dictionary = JSON.parse_string(MapJson.write_v9(m))
	d.erase("metadata")
	d.erase("villages")
	d["layers"]["slices"] = {"mapping": {"a": 0}, "rows": _rows(m.size).map(
			func(row: String) -> String: return row.replace(".", "a"))}
	var errors: Array = MapJson.read_v9(JSON.stringify(d))["errors"]
	if errors != ["metadata: missing", "villages: missing"]:
		return ["metadata and villages left out: %s, not each \"missing\" once" % str(errors.slice(0, 4))]
	return []


## A change of a row: its character `x` made `c`.
static func _char_at(x: int, c: String) -> Callable:
	return func(row: String) -> String: return row.substr(0, x) + c + row.substr(x + 1)


## A treasure of a kind without placement (OBJECT_PLACE, as the campaign's
## are) is read: object placement isn't refused yet (decision 2b).
static func _placement_problems(text: String) -> Array[String]:
	var d: Dictionary = JSON.parse_string(text)
	var unplaced := ""
	for id in TreasureData.ids():
		var t := TreasureData.find(id)
		if t.placement == null and not t.holds_item:
			unplaced = String(id)
	var treasure := _first(d, MapJson.TREASURE)
	if unplaced == "" or treasure.is_empty():
		return ["no treasure kind without placement, or no treasure on the map"]
	treasure["treasure"] = unplaced
	var r := MapJson.read_v9(JSON.stringify(d))
	var m: MapData = r["map"]
	if m == null:
		return ["a treasure off its placement is refused (%s)" % _first_errors(r)]
	var rules := MapModelChecks.problems(m).map(func(p: Dictionary) -> StringName: return p["rule"])
	if not MapModelChecks.OBJECT_PLACE in rules:
		return ["the treasure of a kind without placement breaks no object placement: the case tests nothing"]
	return []


## The first errors of read result `r`, joined.
static func _first_errors(r: Dictionary) -> String:
	return "; ".join(PackedStringArray((r["errors"] as Array).slice(0, 3)))


## The file's first object of `kind` ({} if none).
static func _first(d: Dictionary, kind: String) -> Dictionary:
	for o: Dictionary in d.get("objects", []):
		if o["kind"] == kind:
			return o
	return {}


## The first village's first building (one with materials: a village piece).
static func _building(d: Dictionary) -> Dictionary:
	return d["villages"][0]["buildings"][0]


## `count` rows of `count` plain tiles.
static func _rows(count: int) -> Array:
	var out: Array = []
	for _row in count:
		out.append(".".repeat(count))
	return out


## `layer`'s row `y` with its character `x` made `c`.
static func _set_char(layer: Dictionary, x: int, y: int, c: String) -> void:
	layer["rows"][y] = _char_at(x, c).call(layer["rows"][y])


## A ground id no tile of `m` has.
static func _unused_ground(m: MapData) -> String:
	for i in GroundData.count():
		if not m.grounds.has(i):
			return GroundData.id_at(i)
	return ""


## `d` with sub-layer `sub` of `layer` disagreeing with its kind on one tile:
## `.` where the kind has a value (`dot`), else a value where it has none.
static func _sub_disagrees(d: Dictionary, layer: String, sub: String, dot: bool) -> Dictionary:
	var target: Dictionary = d["layers"][layer][sub]
	var value: String = (target["mapping"] as Dictionary).keys()[0]
	var t := _disagreeing_tile(d, layer, dot)
	if t.x >= 0:
		_set_char(target, t.x, t.y, "." if dot else value)
	return d


## `d` with a building of a kind without materials, given a material, added
## to the first village (where it stands doesn't matter: refused first).
static func _with_plain_building(d: Dictionary, n: int) -> Dictionary:
	var kind := ""
	for id in BuildingData.ids():
		if not BuildingData.placed_by_map(id):
			kind = String(id)
			break
	d["villages"][0]["buildings"].append({
		"id": 100000, "kind": kind, "position": [n - 1, n - 1], "flip": false, "material": "stone",
		"upgrade": 1, "hp": 1, "construction": 1,
	})
	return d


## `d` with its first village twice.
static func _with_village_copy(d: Dictionary) -> Dictionary:
	d["villages"].append(d["villages"][0].duplicate(true))
	return d


## `d` with the first village's first building twice, under another id.
static func _with_twin_building(d: Dictionary) -> Dictionary:
	var twin: Dictionary = _building(d).duplicate()
	twin["id"] = 100000
	d["villages"][0]["buildings"].append(twin)
	return d


## `d` with its first road tile (_road_tile) on a mountain (+2).
static func _road_on_mountain(d: Dictionary) -> Dictionary:
	var t := _road_tile(d)
	_set_char(d["layers"]["level"], t.x, t.y, "^")
	return d


## The file's first road tile, row by row.
static func _road_tile(d: Dictionary) -> Vector2i:
	var roads: Array = d["layers"]["road"]["rows"]
	for y in roads.size():
		var x := (roads[y] as String).find("R")
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i.ZERO


## The file's first tile off the map's edge without road, row by row.
static func _inland_tile(d: Dictionary) -> Vector2i:
	var roads: Array = d["layers"]["road"]["rows"]
	for y in range(1, roads.size() - 1):
		var row: String = roads[y]
		for x in range(1, row.length() - 1):
			if row[x] == ".":
				return Vector2i(x, y)
	return Vector2i.ZERO


## `d` with a second camp (id 100000) guarding what camp `camp` guards.
static func _with_second_camp(d: Dictionary, camp: int, guarded: Variant) -> Dictionary:
	var twin: Dictionary = d["objects"][camp].duplicate(true)
	twin["id"] = 100000
	twin["guards"] = guarded
	d["objects"].append(twin)
	return d


## `d` with `objects` added at the end of its list.
static func _with_objects(d: Dictionary, objects: Array) -> Dictionary:
	(d["objects"] as Array).append_array(objects.duplicate(true))
	return d


## One object of every kind (MapJson.OBJECT_KINDS) with every key, of a kind
## that exists, ids from 100001 on; where it stands is left to the map model
## (the cases on them are refused, or read, before it matters).
static func _one_of_each() -> Array[Dictionary]:
	var site := UnlockSiteData.find(UnlockSiteData.ids()[0])
	var at := [1, 1]
	var one_tile_lairs := LairThemeData.ids().filter(
			func(id: StringName) -> bool: return LairThemeData.find(id).sizes.has(1))
	var out: Array[Dictionary] = [
		{"id": 100001, "kind": MapJson.TREASURE, "position": at, "size": 1,
				"treasure": String(TreasureData.ids()[0]), "tier": 1, "reward": {"gold": 1}},
		{"id": 100002, "kind": MapJson.CAMP, "position": at, "size": 1, "tier": 1, "guards": null,
				"monsters": [String(EnemyData.ids()[0])]},
		{"id": 100003, "kind": MapJson.UNLOCK, "position": at, "size": 1, "site": String(UnlockSiteData.ids()[0]),
				"unlocks": String(site.unlocks), "wave": site.wave},
		_ruin_of(MapJson.RUIN_BUILDINGS[0]),
		_lair_of(one_tile_lairs[0], 1),
		{"id": 100006, "kind": MapJson.MINE, "position": at, "size": 1, "front": [2, 1]},
	]
	return out


## A lair (id 100005) of `theme`, `size` wide.
static func _lair_of(theme: StringName, size: int) -> Dictionary:
	return {
		"id": 100005, "kind": MapJson.LAIR, "position": [1, 1], "size": size, "theme": String(theme),
		"front": [2, 1],
	}


## [a lair theme, a size 1 to 3 it doesn't list]: the smallest such size, its
## first theme in the table.
static func unlisted_lair() -> Array:
	for size in [1, 2, 3]:
		for id in LairThemeData.ids():
			if not LairThemeData.find(id).sizes.has(size):
				return [id, size]
	return []


## A ruin (id 100004) of `building`, `size` wide (-1: as wide as the building).
static func _ruin_of(building: String, size := -1) -> Dictionary:
	var side := BuildingData.find(StringName(building)).size if size < 0 else size
	return {"id": 100004, "kind": MapJson.RUIN, "position": [1, 1], "size": side, "building": building}


## Where _disagreeing_tile is, as an error names it after "row": "y, column
## x" (the tile _sub_disagrees changes in each of `layer`'s other sub-layers).
static func _first_place(d: Dictionary, layer: String, dot: bool) -> String:
	var t := _disagreeing_tile(d, layer, dot)
	return "%d, column %d" % [t.y, t.x]


## The first tile, row by row, where `layer`'s kind is `.` (`dot` false) or
## has a value (`dot` true).
static func _disagreeing_tile(d: Dictionary, layer: String, dot: bool) -> Vector2i:
	var kinds: Array = d["layers"][layer].values()[0]["rows"]
	for y in kinds.size():
		for x in (kinds[y] as String).length():
			if ((kinds[y] as String)[x] == ".") != dot:
				return Vector2i(x, y)
	return Vector2i(-1, -1)
