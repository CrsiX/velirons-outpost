extends "res://tests/bot_base.gd"
## End-to-end tests of the map file format (docs/map-editor-design.md §6, §10)
## on generated maps: LegacyMap (in memory) <-> JSON (text) <-> packed bytes
## (MapData.to_bytes, as in BakedMap and the co-op start), the canonical
## export, the tolerant import and every kind of refusal; the canonical format 9
## export (MapJson.write_v9, tests/map_v9_rules.gd) and its reader with every
## refusal (MapJson.read_v9, tests/map_v9_reading.gd); then maps from JSON
## played: a wave on a loaded map, a non-standard village with one approach,
## and a village nobody plays (ownerless ruins). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/map_format_bot.tscn

const LayerRules := preload("res://tests/map_layer_rules.gd")
const V9Rules := preload("res://tests/map_v9_rules.gd")
const V9Reading := preload("res://tests/map_v9_reading.gd")

## [map type, size, villages, seed] of the generated maps the conversions run on.
const MAPS: Array = [
	["temperate", 75, 1, 38], ["highlands", 75, 1, 5], ["coast", 75, 1, 11], ["desert", 75, 1, 7],
	["volcanic", 75, 1, 3], ["temperate", 50, 1, 21], ["coast", 100, 3, 4], ["temperate", 200, 1, 9],
]


## Whether a map read back in format 9 had a ford, and a bridge: only then do
## the round trips compare derived crossings rather than empty layers.
var _v9_fords := false
var _v9_bridges := false


func _run() -> void:
	Engine.time_scale = 1.0
	var small: LegacyMap = null
	var two: LegacyMap = null
	for spec in MAPS:
		var m := await _generated(spec)
		if spec[1] == 50:
			small = m
		_generated_material(m, str(spec[0]))
		_conversions(m, "%s %dx%d, %d %s" % [spec[0], spec[1], spec[1], spec[2], "village" if spec[2] == 1 else "villages"])
	_builtin_layers()
	var crossed := "fords %s, bridges %s" % [_v9_fords, _v9_bridges]
	check(_v9_fords and _v9_bridges, "format 9: a map with fords and one with bridges were read back (%s)" % crossed)
	_tolerant(small)
	_refusals(small)
	_packed_refusals(small)
	_packed_parts_checked(small)
	_relics(small)
	_materials(small)
	_town_hall(small)
	_old_ruin_tower(small)
	_unguarded_camp(small)
	_palette_overflow(small)
	_bad_crossing(small)
	_sizes()
	_v9_sizes(small)
	_v9_numbers(small)
	_v9_overflow(small)
	_v9_ids(small)
	_v9_reading(small)
	_unknown_zone()
	await _play_loaded()
	await _play_odd_village()
	await _play_materials()
	two = MapGenerator.generate(12, 2, "temperate")
	two.meta = {"name": "Two villages"}
	_village_bounds(two)
	await _play_ownerless(MapJson.read(MapJson.write(two))["map"])
	Settings.custom_map = null
	finish()


func _generated(spec: Array) -> LegacyMap:
	await frames(1)
	var t0 := Time.get_ticks_msec()
	var m := MapGenerator.generate(int(spec[3]), int(spec[2]), str(spec[0]), int(spec[1]))
	m.meta = {"name": "Test %s %d" % [spec[0], spec[1]], "author": "bot", "description": "A generated map.\nSecond line \"quoted\".",
		"origin": {"generator_seed": int(spec[3]), "edited": false, "game_version": "test"}}
	print("  (generated %s %dx%d in %.1f s)" % [spec[0], m.size, m.size, (Time.get_ticks_msec() - t0) / 1000.0])
	return m


# --- conversions -----------------------------------------------------------------------------

func _conversions(g: LegacyMap, what: String) -> void:
	var j1 := MapJson.write(g)
	check(j1 == MapJson.write(g), "%s: exporting twice gives the same bytes" % what)
	var r := MapJson.read(j1)
	var m1: LegacyMap = r["map"]
	check(m1 != null and (r["errors"] as Array).is_empty(), "%s: the export reads back without errors %s" % [what, str((r["errors"] as Array).slice(0, 3))])
	if m1 == null:
		return
	var diff := differ(g, m1)
	var why := "" if diff == "" else " (" + diff + ")"
	check(diff == "", "%s: LegacyMap -> JSON -> LegacyMap: equal in every stored field%s" % [what, why])
	check(MapJson.write(m1) == j1, "%s: JSON -> LegacyMap -> JSON: byte-identical" % what)
	var m2 := MapData.from_bytes(m1.to_bytes())
	check(m2.to_bytes() == m1.to_bytes() and LayerRules.layers_of(m2) == LayerRules.layers_of(m1),
		"%s: LegacyMap -> packed -> LegacyMap: the same layers, packed the same again" % what)
	check(LayerRules.layers_of(g) == LayerRules.layers_of(m1),
		"%s: the export read back has the generated map's layers" % what)
	check(j1.begins_with("{\n  \"format\": \"velirons-outpost-map\",\n  \"format_version\": %d,\n" % MapJson.VERSION) and j1.ends_with("}\n") and not "\t" in j1 and not "\r" in j1, "%s: canonical layout (2-space indent, \\n, a final newline)" % what)
	var lines := j1.split("\n")
	check(lines.size() > g.size * 6 and lines.size() < g.size * 7 + 200 + g.objects.size() + g.crossings.size() + g.village_layout.size(), "%s: one line per row, object, crossing and piece (%d lines)" % [what, lines.size()])
	var v9 := V9Rules.problems(g)
	check(v9.is_empty(), "%s: written in format 9, canonical and saying what the map holds (%s)" % [what, "; ".join(v9)])
	var v9_back := V9Reading.round_trip_problems(g, what)
	check(v9_back.is_empty(), "%s: format 9 read back is the same map (%s)" % [what, "; ".join(v9_back)])
	_note_crossings(g)
	if not _v9_fords and g.bridge_grounds.count(MapData.EMPTY) < g.bridge_grounds.size():
		var fords := V9Reading.ford_problems(g)
		check(fords.is_empty(), "%s: format 9 reads fords back (%s)" % [what, "; ".join(fords)])
		_v9_fords = true
	if g.villages.size() >= 2:
		var village_ids := V9Reading.village_id_problems(g)
		check(village_ids.is_empty(), "%s: format 9 refuses a village id twice (%s)" % [what, "; ".join(village_ids)])
		var once := V9Reading.missing_once_problems(g)
		check(once.is_empty(), "%s: format 9 reports metadata and villages missing once (%s)" % [what, "; ".join(once)])
	var errs := MapChecks.errors(MapChecks.run(m1)).map(func(p: Dictionary) -> String: return p["text"])
	check(errs.is_empty(), "%s: a generated map passes the custom map checks %s" % [what, str(errs.slice(0, 3))])
	if m1.villages.size() >= 3:
		_for_game(m1, what)
	var mini_diff := differ(MapJson.read(JSON.stringify(JSON.parse_string(j1)))["map"], m1, true)
	check(mini_diff == "", "%s: minified JSON (keys sorted) reads the same%s" % [what, "" if mini_diff == "" else " (" + mini_diff + ")"])


## Notes whether `m`, read back in format 9, has a ford or a bridge.
func _note_crossings(m: MapData) -> void:
	_v9_fords = _v9_fords or m.fords.has(1)
	_v9_bridges = _v9_bridges or m.bridge_grounds.count(MapData.EMPTY) < m.bridge_grounds.size()


## Villages 2 and 0 of a map played (in that order): the map remapped for them.
func _for_game(m: LegacyMap, what: String) -> void:
	var g := m.for_game([2, 0])
	var n := m.villages.size()
	var rest := range(n).filter(func(k: int) -> bool: return k != 2 and k != 0)
	check(g.played == 2 and g.villages.size() == n and g.villages[0]["center"] == m.villages[2]["center"] and g.villages[1]["center"] == m.villages[0]["center"], "%s, villages 3 and 1 played: they become villages 1 and 2, of 2 played" % what)
	check(g.villages[2]["center"] == m.villages[rest[0]]["center"] and g.is_abandoned(2) and not g.is_abandoned(1), "%s: the other villages come after them, abandoned" % what)
	var s2 := int(m.villages[2]["slice"])
	var ok := true
	for i in m.slice_of.size():
		if (m.slice_of[i] == s2) != (g.slice_of[i] == 0):
			ok = false
			break
	var slices_ok := range(n).all(func(k: int) -> bool: return int(g.villages[k]["slice"]) == k)
	check(ok and slices_ok, "%s: the first played village's slice is slice 0, every village's slice its number" % what)
	var objs_ok := true
	for i in m.objects.size():
		if (int(m.objects[i]["slice"]) == s2) != (int(g.objects[i]["slice"]) == 0):
			objs_ok = false
	check(objs_ok, "%s: objects keep their slice under its new number" % what)
	var want: Array = (m.villages[2]["home_spawns"] as Array) + (m.villages[0]["home_spawns"] as Array)
	check(_sorted(g.land_spawns()) == _sorted(want) and g.gates.size() == 8, "%s: only the played villages' spawns and gates send and are sought" % what)
	var order: Array = [2, 0] + rest
	var kept := range(n).all(func(k: int) -> bool:
		return g.villages[k]["buildings"] == m.villages[order[k]]["buildings"])
	var ids := func(map: MapData) -> Array: return map.objects.map(func(o: Dictionary) -> int: return int(o["id"]))
	check(kept and ids.call(g) == ids.call(m),
		"%s: every village keeps its buildings, every building and object its id" % what)
	var back := MapData.from_bytes(g.to_bytes())
	check(back.played == g.played and back.land_spawns() == g.land_spawns(), "%s: who plays travels in the packed map (co-op start)" % what)


## The first stored field where `a` and `b` differ ("" if none); `meta`
## only counts with `with_meta`.
func differ(a: LegacyMap, b: LegacyMap, with_meta: bool = false) -> String:
	if a == null or b == null:
		return "a map is missing"
	if a.size != b.size:
		return "size %d vs %d" % [a.size, b.size]
	for f in ["terrain", "zones", "slice_of"]:
		var pa: PackedByteArray = a.get(f)
		var pb: PackedByteArray = b.get(f)
		if pa != pb:
			for i in pa.size():
				if i >= pb.size() or pa[i] != pb[i]:
					return "%s at %s" % [f, str(Vector2i(i % a.size, i / a.size))]
	for f in ["props", "decor", "crossings", "beaches"]:
		var da: Dictionary = a.get(f)
		var db: Dictionary = b.get(f)
		if da.size() != db.size():
			return "%s: %d vs %d entries" % [f, da.size(), db.size()]
		for k in da:
			if not db.has(k) or str(da[k]) != str(db[k]):
				return "%s at %s: %s vs %s" % [f, str(k), str(da[k]), str(db.get(k))]
	for f in ["volcanoes", "gates", "village_links"]:
		if _sorted(a.get(f)) != _sorted(b.get(f)):
			return "%s: %s vs %s" % [f, str(a.get(f)), str(b.get(f))]
	if a.village_rect != b.village_rect:
		return "village_rect"
	if a.villages.size() != b.villages.size():
		return "villages: %d vs %d" % [a.villages.size(), b.villages.size()]
	for i in a.villages.size():
		var va := a.villages[i]
		var vb := b.villages[i]
		for k in ["center", "rect", "slice"]:
			if va.get(k) != vb.get(k):
				return "village %d %s: %s vs %s" % [i, k, str(va.get(k)), str(vb.get(k))]
		for k in ["gates", "home_spawns"]:
			if _sorted(va.get(k, [])) != _sorted(vb.get(k, [])):
				return "village %d %s" % [i, k]
	if a.village_layout.size() != b.village_layout.size():
		return "village_layout: %d vs %d pieces" % [a.village_layout.size(), b.village_layout.size()]
	for i in a.village_layout.size():
		var pa := a.village_layout[i]
		var pb := b.village_layout[i]
		for k in ["kind", "tile", "flip", "owner", "material"]:
			if pa.get(k) != pb.get(k):
				return "village_layout[%d].%s: %s vs %s" % [i, k, str(pa.get(k)), str(pb.get(k))]
	if a.objects.size() != b.objects.size():
		return "objects: %d vs %d" % [a.objects.size(), b.objects.size()]
	for i in a.objects.size():
		var oa := a.objects[i]
		var ob := b.objects[i]
		if oa.keys().size() != ob.keys().size():
			return "objects[%d] (%s): keys %s vs %s" % [i, oa["kind"], str(oa.keys()), str(ob.keys())]
		for k in oa:
			if not ob.has(k) or typeof(oa[k]) != typeof(ob[k]) or (oa[k] != ob[k] if oa[k] is Dictionary else str(oa[k]) != str(ob[k])):
				return "objects[%d].%s: %s vs %s" % [i, k, var_to_str(oa[k]), var_to_str(ob.get(k))]
	if a.slices.size() != b.slices.size():
		return "slices: %d vs %d" % [a.slices.size(), b.slices.size()]
	for i in a.slices.size():
		if not (a.slices[i]["center"] as Vector2).is_equal_approx(b.slices[i]["center"]) or int(a.slices[i].get("tiles", 0)) != int(b.slices[i].get("tiles", 0)):
			return "slice %d: %s vs %s" % [i, str(a.slices[i]), str(b.slices[i])]
	if a.map_type != b.map_type or a.seed_value != b.seed_value:
		return "map type / seed: %s %d vs %s %d" % [a.map_type, a.seed_value, b.map_type, b.seed_value]
	if with_meta and var_to_str(a.meta) != var_to_str(b.meta):
		return "meta: %s vs %s" % [str(a.meta), str(b.meta)]
	return ""


func _sorted(list) -> Array:
	var out: Array = (list as Array).duplicate()
	out.sort_custom(func(x, y) -> bool: return str(x) < str(y))
	return out


## Every built-in map file (the campaign's hand-edited maps among them) read
## gets the map model's layers (LegacyMap) keeping every model rule
## (MapModelChecks) and LegacyMap's own promises, the same each time it is
## read. What they break of the rules only reported for now
## (MapModelChecks.REPORTED_ONLY) is printed.
func _builtin_layers() -> void:
	var files := DirAccess.get_files_at(MapLibrary.builtin_dir())
	var read := 0
	for f in files:
		if not f.ends_with(".json"):
			continue
		var path := MapLibrary.builtin_dir().path_join(f)
		var m: LegacyMap = MapLibrary.load_file(path)["map"]
		check(m != null, "%s reads" % f)
		if m == null:
			continue
		read += 1
		var found := LayerRules.model_problems(m)
		var broken: Array[String] = found[0]
		var reported: Array[String] = found[1]
		check(broken.is_empty(), "%s: keeps every rule of the map model (%s)" % [f, "; ".join(broken)])
		if broken.is_empty():
			var promises := LayerRules.conversion_problems(m)
			check(promises.is_empty(), "%s: variants within their kinds, no named one but forest floors (%s)" % [
				f, "; ".join(promises)])
		if not reported.is_empty():
			print("  REPORT %s breaks, not asserted yet: %s" % [f, "; ".join(reported)])
		var written := MapJson.write(m)
		var lairs_kept := _lairs_of(AtomicFile.read_text(path)) == _lairs_of(written)
		check(lairs_kept and MapJson.write(MapJson.read(written)["map"]) == written,
				"%s: written in format 8, its lairs as the file has them (theme and size back to their art)," % f
				+ " and read and written again byte-identical")
		var again: LegacyMap = MapLibrary.load_file(path)["map"]
		check(LayerRules.layers_of(again) == LayerRules.layers_of(m), "%s: read twice, the same layers" % f)
		var packed := MapData.from_bytes(m.to_bytes())
		check(LayerRules.layers_of(packed) == LayerRules.layers_of(m), "%s: and packed and unpacked too" % f)
		var unconverted := m.unconverted_arts()
		check(unconverted.is_empty(), "%s: every old prop and decoration converts (%s)" % [f, str(unconverted)])
		var moving := LayerRules.movement_problems(m)
		check(moving.is_empty(), "%s: walkable as the old terrain, fords and bridges as §2 says (%s)" % [
			f, "; ".join(moving)])
		var asked := LayerRules.query_problems(m)
		var same := "building, trees, roads and crossings read from the layers as from the old fields"
		check(asked.is_empty(), "%s: %s (%s)" % [f, same, "; ".join(asked)])
		var lists := LayerRules.list_problems(m)
		check(lists.is_empty(), "%s: spawns and buildings as the old fields say (%s)" % [f, "; ".join(lists)])
		var v9 := V9Rules.problems(m)
		check(v9.is_empty(), "%s: written in format 9, canonical and saying what the map holds (%s)" % [
			f, "; ".join(v9)])
		var v9_back := V9Reading.round_trip_problems(m, f)
		check(v9_back.is_empty(), "%s: format 9 read back is the same map (%s)" % [f, "; ".join(v9_back)])
		_note_crossings(m)
		var looks := LayerRules.look_problems(m)
		check(looks.is_empty(), "%s: drawn from the layers, bridges in their ends' look (%s)" % [f, "; ".join(looks)])
	check(read > 0, "the built-in maps are there (%d read)" % read)


# --- tolerant import -------------------------------------------------------------------------

func _tolerant(m: LegacyMap) -> void:
	var text := MapJson.write(m)
	var want: LegacyMap = MapJson.read(text)["map"]
	var d: Dictionary = JSON.parse_string(text)
	# Keys in another order (sorted), minified, CRLF and a BOM.
	var variants := {
		"minified with sorted keys": JSON.stringify(d),
		"tab-indented": JSON.stringify(d, "\t"),
		"\\r\\n line ends": text.replace("\n", "\r\n"),
		"a UTF-8 BOM": String.chr(0xFEFF) + text,
		"whole numbers as floats": text.replace("\"size\": %d," % m.size, "\"size\": %d.0," % m.size).replace("\"tier\": 1,", "\"tier\": 1.0,"),
	}
	for what in variants:
		var r := MapJson.read(variants[what])
		check(r["map"] != null and differ(r["map"], want, true) == "", "import accepts %s %s" % [what, str((r["errors"] as Array).slice(0, 2))])
	# Lists in another order, optional keys left out (their defaults are what the file had).
	var e: Dictionary = JSON.parse_string(text)
	(e["objects"] as Array).reverse()
	(e["crossings"] as Array).reverse()
	for v in e["villages"]:
		(v["pieces"] as Array).reverse()
		(v["spawns"] as Array).reverse()
		for p in v["pieces"]:
			if p["flip"] == false:
				p.erase("flip")
	(e["villages"] as Array).reverse()
	for o in e["objects"]:
		if o["size"] == 1.0:
			o.erase("size")
	for k in ["legend", "author", "description"]:
		e.erase(k)
	var r2 := MapJson.read(JSON.stringify(e, "  ", false))
	var got: LegacyMap = r2["map"]
	if got:
		got.meta["author"] = want.meta["author"]
		got.meta["description"] = want.meta["description"]
	check(got != null and differ(got, want, true) == "", "import accepts reordered lists and missing optional keys (flip, size, legend, author, description) %s" % str((r2["errors"] as Array).slice(0, 2)))
	# A format 8 lair whose art isn't its size's (the old editor let any art be
	# picked): its theme from the art, the file's size, written back with that
	# size's art. Size left out is 1.
	var odd: Dictionary = JSON.parse_string(text)
	var odd_lairs := [["lair_cave_big", 1, [1, 1]], ["lair_cave", 2, [1, 4]], ["lair_cave_big", null, [1, 8]]]
	for l in odd_lairs:
		_with_lair(odd, l[0], 1 if l[1] == null else l[1], l[2])
		if l[1] == null:
			(odd["objects"].back() as Dictionary).erase("size")
	var ro := MapJson.read(JSON.stringify(odd))
	var back: Array = []
	var arts: Array = []
	if ro["map"] != null:
		back = _lairs_of(MapJson.write(ro["map"])).slice(-odd_lairs.size())
		var lairs := (ro["map"] as LegacyMap).objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "lair")
		arts = lairs.slice(-odd_lairs.size()).map(func(o: Dictionary) -> Array: return [o["theme"], o["size"]])
	var arts_ok := arts == [["lair_cave", 1], ["lair_cave", 2], ["lair_cave", 1]]
	var back_ok := back.map(func(l: Array) -> Array: return [int(l[1]), l[2]]) == [
		[1, "lair_cave"], [2, "lair_cave_big"], [1, "lair_cave"],
	]
	check(arts_ok and back_ok, "import accepts a format 8 lair whose art isn't its size's: the art's theme at the"
			+ " file's size, written back with that size's art %s %s %s" % [str(arts), str(back),
			str((ro["errors"] as Array).slice(0, 2))])
	# Origin left out: no seed (0), nothing else changes.
	var f: Dictionary = JSON.parse_string(text)
	f.erase("origin")
	var r3: LegacyMap = MapJson.read(JSON.stringify(f))["map"]
	check(r3 != null and r3.seed_value == 0 and r3.meta["origin"]["generator_seed"] == null, "without \"origin\" the map has no generator seed")
	# Seeds beyond 10^9 (random ones reach 2^32) are read back as they were.
	var big_ok := r3 != null
	for big: int in [4294967295, 9007199254740991]:
		if r3 == null:
			break
		r3.meta["origin"]["generator_seed"] = big
		var rb: LegacyMap = MapJson.read(MapJson.write(r3))["map"]
		big_ok = big_ok and rb != null and rb.seed_value == big
	check(big_ok, "a generator seed up to 2^53 (2^32 - 1, 2^53 - 1) comes back unchanged")


# --- refusals --------------------------------------------------------------------------------

func _refusals(m: LegacyMap) -> void:
	var text := MapJson.write(m)
	# A lair theme and a size it doesn't list, named by an art of that theme.
	var lair: Array = V9Reading.unlisted_lair()
	var lair_art := LairThemeData.art_of(lair[0], LairThemeData.find(lair[0]).sizes.min())
	var cases: Array = [
		["not JSON at all", func(_d: Dictionary) -> String: return "this is { not json", "not valid JSON"],
		["a list at the top", func(_d: Dictionary) -> String: return "[1, 2]", "must hold a JSON object"],
		["a wrong format", func(d: Dictionary) -> Variant: d["format"] = "something-else"; return d, "format"],
		["a format that isn't text", func(d: Dictionary) -> Variant: d["format"] = 5; return d, "format: must be"],
		["a newer version", func(d: Dictionary) -> Variant: d["format_version"] = 99; return d, "newer than this game knows"],
		["a missing required key", func(d: Dictionary) -> Variant: d.erase("objects"); return d, "objects: missing"],
		["an unknown key", func(d: Dictionary) -> Variant: d["extra"] = 1; return d, "extra: unknown key"],
		["an unknown key in an object", func(d: Dictionary) -> Variant: d["objects"][0]["colour"] = "red"; return d, "objects[0].colour: unknown key"],
		["a wrong type", func(d: Dictionary) -> Variant: d["name"] = 12; return d, "name: must be text"],
		["a size that isn't a map size", func(d: Dictionary) -> Variant: d["size"] = 60; return d, "size: must be one of"],
		["a fractional number", func(d: Dictionary) -> Variant: d["villages"][0]["center"] = [3.5, 4]; return d, "must be a whole number"],
		["a short row", func(d: Dictionary) -> Variant: d["layers"]["terrain"][12] = str(d["layers"]["terrain"][12]).substr(1); return d, "layers.terrain row 12: has %d characters" % (m.size - 1)],
		["an unknown code", func(d: Dictionary) -> Variant: d["layers"]["terrain"][12] = "X" + str(d["layers"]["terrain"][12]).substr(1); return d, "layers.terrain row 12, column 0: unknown code \"X\""],
		["an unknown zone code", func(d: Dictionary) -> Variant: d["layers"]["zone"][5] = "X" + str(d["layers"]["zone"][5]).substr(1); return d, "layers.zone row 5, column 0: unknown code \"X\""],
		["an undefined palette letter", func(d: Dictionary) -> Variant: d["layers"]["props"]["rows"][3] = "Z" + str(d["layers"]["props"]["rows"][3]).substr(1); return d, "letter \"Z\" isn't in the palette"],
		["an unknown art", func(d: Dictionary) -> Variant: d["layers"]["props"]["palette"]["a"] = "no_such_art"; return d, "unknown art \"no_such_art\""],
		["an unknown object kind", func(d: Dictionary) -> Variant: d["objects"][0]["kind"] = "dragon"; return d, "objects[0].kind: must be one of"],
		["an unknown enemy in a camp", func(d: Dictionary) -> Variant: return _with_camp(d, ["goblin", "balrog"]), "unknown enemy \"balrog\""],
		["a number among a camp's monsters", func(d: Dictionary) -> Variant: return _with_camp(d, ["goblin", 1]), "monsters: unknown enemy \"1"],
		["a null among a camp's monsters", func(d: Dictionary) -> Variant: return _with_camp(d, [null, "goblin"]), "monsters: unknown enemy \"<null>\""],
		["a coordinate outside", func(d: Dictionary) -> Variant: d["objects"][0]["tile"] = [m.size, 3]; return d, "is outside the map"],
		["duplicate ids", func(d: Dictionary) -> Variant: d["objects"][1]["id"] = d["objects"][0]["id"]; return d, "is used twice"],
		["a dangling reference", func(d: Dictionary) -> Variant: return _with_camp(d, ["goblin"], 9999), "9999 isn't the id of a treasure"],
		["too many villages", func(d: Dictionary) -> Variant: d["villages"].append(d["villages"][0].duplicate(true)); return d, "holds at most 1"],
		["a crossing off the road", func(d: Dictionary) -> Variant: d["crossings"] = [{"tile": [0, 0], "art": "tile_ford", "under": "shallow"}]; d["layers"]["terrain"][0] = "." + str(d["layers"]["terrain"][0]).substr(1); return d, "isn't road in layers.terrain"],
		["a bad map type", func(d: Dictionary) -> Variant: d["map_type"] = "<script>"; return d, "map_type: must be one of"],
		["a name too long", func(d: Dictionary) -> Variant: d["name"] = "x".repeat(MapJson.NAME_MAX + 1); return d, "name: must be 1 to %d characters" % MapJson.NAME_MAX],
		["an unknown material", func(d: Dictionary) -> Variant: _piece(d, "wall")["material"] = "marble"; return d, "material: must be one of"],
		["an unknown relic", func(d: Dictionary) -> Variant: _treasure(d)["reward"] = {"relic": "holy_grail"}; return d, "unknown relic \"holy_grail\""],
		["an item as a relic", func(d: Dictionary) -> Variant: _treasure(d)["reward"] = {"relic": "net"}; return d, "unknown relic \"net\""],
		["a relic as an item", func(d: Dictionary) -> Variant: _treasure(d)["reward"] = {"equipment": "hawkeye"}; return d, "unknown item \"hawkeye\""],
		["a campaign item", func(d: Dictionary) -> Variant: _treasure(d)["reward"] = {"equipment": "first_kings_hand"}; return d, "unknown item \"first_kings_hand\""],
		["an unknown lair art", func(d: Dictionary) -> Variant: return _with_lair(d, "lair_dragon_nest", 1),
				"art: unknown lair art \"lair_dragon_nest\""],
		["a lair art no theme has", func(d: Dictionary) -> Variant: return _with_lair(d, "chest", 1),
				"art: unknown lair art \"chest\""],
		["a lair of a size its theme doesn't list",
				func(d: Dictionary) -> Variant: return _with_lair(d, lair_art, int(lair[1])),
				"size: " + LairThemeData.find(lair[0]).size_refusal(lair[1])],
	]
	for c in cases:
		var d: Dictionary = JSON.parse_string(text)
		var made = (c[1] as Callable).call(d)
		var src: String = made if made is String else JSON.stringify(made)
		var r := MapJson.read(src)
		var errs: Array = r["errors"]
		var named := errs.any(func(e: String) -> bool: return str(c[2]) in e)
		check(r["map"] == null and named, "import refuses %s, naming the place (%s)" % [c[0], errs[0] if not errs.is_empty() else "no error"])
	# The map list summarises a file without checking it all: a format that isn't text is no map file there either.
	var odd: Dictionary = JSON.parse_string(text)
	odd["format"] = 5
	var path := "user://map_format_bot_odd_format.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(odd))
	f.close()
	check(MapLibrary.summary(path)["error"] == "not a map file", "the map list calls a file whose format isn't text \"not a map file\"")
	DirAccess.remove_absolute(path)


## A packed map (a save's, or one the co-op host sends) gives its unpacked size
## itself: a broken one, or one claiming more than Config.SAVE_BODY_MAX, is
## refused (null) before anything that size is made.
func _packed_refusals(m: LegacyMap) -> void:
	var good := m.to_bytes()
	var used := OS.get_static_memory_usage()
	var peak := OS.get_static_memory_peak_usage()
	check(peak - used < Config.SAVE_BODY_MAX, "the memory peak can still show a cap-sized buffer")
	for claimed: int in [0, Config.SAVE_BODY_MAX + 1, 0xFFFFFFF0]:
		var bad := good.duplicate()
		bad.encode_u32(0, claimed)
		check(MapData.from_bytes(bad) == null, "a packed map claiming %d bytes is refused" % claimed)
	check(MapData.from_bytes(PackedByteArray([1, 2])) == null, "a packed map cut short is refused")
	var unknown := MapData.unpack(good)
	var plants: PackedByteArray = unknown["plants"]
	plants[0] = PlantData.count()
	unknown["plants"] = plants
	check(MapData.from_bytes(MapData.pack(unknown)) == null, "a packed map with a kind past its table is refused")
	var no_ground := MapData.unpack(good)
	var grounds: PackedByteArray = no_ground["grounds"]
	grounds[0] = MapData.EMPTY
	no_ground["grounds"] = grounds
	check(MapData.from_bytes(MapData.pack(no_ground)) == null, "a packed map with a tile of no ground is refused")
	# The peak only moves past its old mark: it did if what was made reached the cap.
	var top := OS.get_static_memory_peak_usage()
	var grew := top - used if top > peak else 0
	check(grew < Config.SAVE_BODY_MAX, "nothing the size a broken packed map claims is made (%d bytes made at most)" % grew)


## What a packed map holds is checked too: a key that is missing or of the
## wrong type, a list of other elements, a size no map has or a layer of
## another length is refused (null) with one error naming it, and no script
## error.
func _packed_parts_checked(m: MapData) -> void:
	var parts := MapData.unpack(m.to_bytes())
	# [what is wrong, the change to the parts, what the error says]
	var cases: Array = [
		["a size no map has", func(d: Dictionary) -> void: d["size"] = m.size + 1, "size"],
		["a size far too big", func(d: Dictionary) -> void: d["size"] = 1 << 40, "size"],
		["the size of a bigger map", func(d: Dictionary) -> void: d["size"] = Config.MAP_SIZES[-1], "layer"],
		["gates that aren't tiles", func(d: Dictionary) -> void: d["gates"] = d["villages"], "\"gates\""],
	]
	for key: String in parts:
		cases.append(["no \"%s\"" % key, func(d: Dictionary) -> void: d.erase(key), key])
		cases.append(["a wrong type of \"%s\"" % key, func(d: Dictionary) -> void: d[key] = 0.5, key])
		if parts[key] is PackedByteArray:
			var short: PackedByteArray = parts[key].slice(1)
			cases.append(["a short \"%s\"" % key, func(d: Dictionary) -> void: d[key] = short, key])
	for c: Array in cases:
		var d := parts.duplicate()
		(c[1] as Callable).call(d)
		var errors := ErrorLog.new()
		OS.add_logger(errors)
		var back := MapData.from_bytes(MapData.pack(d))
		OS.remove_logger(errors)
		var why := errors.seen[0] if errors.seen.size() == 1 else ""
		var named := "A packed map is broken" in why and str(c[2]) in why
		check(back == null and named, "a packed map with %s is refused, saying so (%s)" % [c[0], str(errors.seen)])


## The file's first treasure.
func _treasure(d: Dictionary) -> Dictionary:
	for o in d["objects"]:
		if o["kind"] == "treasure":
			return o
	return {}


## Every relic (village-wide, map-wide) in a treasure reads and writes back
## unchanged, and the editor's picker offers each, saying what kind it is.
func _relics(m: LegacyMap) -> void:
	var text := MapJson.write(m)
	var ok := true
	for id in Relics.pool_for(Config.MAX_PLAYERS):
		var d: Dictionary = JSON.parse_string(text)
		_treasure(d)["reward"] = {"relic": id}
		var r := MapJson.read(JSON.stringify(d))
		if r["map"] == null:
			ok = false
			print("  relic %s refused: %s" % [id, str(r["errors"])])
			continue
		var back: Dictionary = JSON.parse_string(MapJson.write(r["map"]))
		ok = ok and _treasure(back).get("reward", {}) == {"relic": String(id)}
	check(ok, "every relic (%d) in a treasure reads and writes back" % Relics.pool_for(Config.MAX_PLAYERS).size())
	check(MapInspector.relic_choice_name("sun_disc") == "Sun disc (map-wide)" and "co-op only" in MapInspector.relic_choice_name("peace_ribbon") and MapInspector.relic_choice_name("hawkeye") == "Hawk-eye relic", "the editor's relic picker says which are map-wide or co-op only")


## The first piece of `kind` in the file's first village.
func _piece(d: Dictionary, kind: String) -> Dictionary:
	for p in d["villages"][0]["pieces"]:
		if p["kind"] == kind:
			return p
	return {}


## The lairs of format 8 text `text`, as written: [tile, size, art, front] each, in order.
func _lairs_of(text: String) -> Array:
	var objects: Array = JSON.parse_string(text)["objects"]
	return objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "lair").map(
			func(o: Dictionary) -> Array: return [o["tile"], o["size"], o["art"], o["front"]])


## A lair (format 8: named by its art) of `art`, `size` wide, on `tile`, its
## door east of it.
func _with_lair(d: Dictionary, art: String, size: int, tile := [1, 1]) -> Dictionary:
	var top := 0
	for o in d["objects"]:
		top = maxi(top, int(o["id"]))
	var front := [int(tile[0]) + size, tile[1]]
	d["objects"].append({"id": top + 1, "kind": "lair", "tile": tile, "size": size, "art": art, "front": front})
	return d


## A camp guarding treasure `guards` (default: the first treasure) with `monsters`.
func _with_camp(d: Dictionary, monsters: Array, guards: int = -1) -> Dictionary:
	var treasure := -1
	var top := 0
	for o in d["objects"]:
		top = maxi(top, int(o["id"]))
		if o["kind"] == "treasure" and treasure < 0:
			treasure = int(o["id"])
	d["objects"].append({"id": top + 1, "kind": "camp", "tile": [1, 1], "size": 1, "tier": 1, "guards": guards if guards >= 0 else treasure, "monsters": monsters})
	return d


# --- materials (docs/siege-design.md §2a) ----------------------------------------------------

## The generator gives a village one material, by map type.
func _generated_material(m: LegacyMap, map_type: String) -> void:
	var want := MapTypeData.material_for(map_type)
	check(m.village_layout.all(func(p: Dictionary) -> bool: return p["material"] == want), "%s: every piece, huts too, is %s" % [map_type, want])


## Mixed materials come back from a file; a file without them (format 4) gets its map type's.
func _materials(m: LegacyMap) -> void:
	var mixed := m.copy()
	var k := 0
	for p in mixed.village_layout:
		p["material"] = PieceMaterialData.keys()[k % PieceMaterialData.keys().size()] if p["kind"] != "hut" else "basalt"
		k += 1
	var text := MapJson.write(mixed)
	var hut_lines := Array(text.split("\n")).filter(func(l: String) -> bool: return '"kind": "hut"' in l)
	check('"material": "wood"' in text and not hut_lines.is_empty() and hut_lines.all(func(l: String) -> bool: return '"material": "basalt"' in l), "the export writes each piece's material, huts too")
	var back: LegacyMap = MapJson.read(text)["map"]
	check(back != null and differ(back, mixed) == "", "every piece keeps its material through a file (%s)" % (differ(back, mixed) if back else "not read"))
	var d: Dictionary = JSON.parse_string(text)
	d["format_version"] = 4
	for p in d["villages"][0]["pieces"]:
		p.erase("material")
	d["map_type"] = "temperate"
	var old: LegacyMap = MapJson.read(JSON.stringify(d))["map"]
	check(old != null and old.village_layout.all(func(p: Dictionary) -> bool: return p["material"] == "stone"), "a format 4 temperate file (no materials) reads as all stone")
	d["map_type"] = "desert"
	var dry: LegacyMap = MapJson.read(JSON.stringify(d))["map"]
	check(dry != null and dry.village_layout.all(func(p: Dictionary) -> bool: return p["material"] == "sandstone"), "a format 4 desert file (no materials) reads as all sandstone, the map type's")


## A village of wood: 60 % of the HP, costs and times, its own art; a sandstone piece among it.
func _play_materials() -> void:
	var g := MapGenerator.generate(38, 1, "temperate")
	g.meta = {"name": "Wooden outpost"}
	var odd := Vector2i(-1, -1)
	for p in g.village_layout:
		p["material"] = "wood"
		if p["kind"] == "wall" and odd.x < 0:
			odd = p["tile"]
			p["material"] = "sandstone"
	Settings.custom_map = (MapJson.read(MapJson.write(g))["map"] as LegacyMap).to_map()
	Settings.custom_village = 0
	await _start_game()
	var wood := PieceMaterialData.find(&"wood")
	var f := wood.factor
	var wall: StaticPiece = null
	var gate: StaticPiece = null
	var tower: Tower = null
	var other: StaticPiece = null
	for b in game.player_village.buildings():
		if b.tile == odd:
			other = b
		elif b.kind == "wall" and wall == null:
			wall = b
		elif b.kind == "gate" and gate == null:
			gate = b
		elif b.kind == "wall_tower" and tower == null:
			tower = b
	check(wall != null and wall.made_of == "wood" and is_equal_approx(wall.max_hp(), BuildingData.find(&"wall").hp[0] * f) and wall.hp == wall.max_hp(), "a wooden wall has %s %% of a stone wall's HP" % Library._n(f * 100.0))
	check(gate != null and gate.upgrade_cost().to_dict() == wood.scaled_cost(BuildingData.find(&"gate").at_level(2).cost).to_dict() and gate.upgrade_cost().materials < BuildingData.find(&"gate").at_level(2).cost.materials, "its upgrade costs less (%s)" % (gate.upgrade_cost().text() if gate else ""))
	check(gate != null and is_equal_approx(gate.build_time, BuildingData.find(&"gate").build_time * f) and gate.materials_spent() == roundi(float(BuildingData.find(&"gate").cost.materials) * f), "and it counts a cheaper price and a shorter build time for repairs")
	check(tower != null and tower.made_of == "wood" and is_equal_approx(tower.hp_at(3), BuildingData.find(&"wall_tower").hp[2] * f) and tower.upgrade_cost().to_dict() == wood.scaled_cost(BuildingData.find(&"wall_tower").at_level(2).cost).to_dict(), "a wooden wall tower too: HP and upgrades")
	check(wall != null and wall._look() == "wood_wall" and tower != null and tower._look() == "wood_wall_tower" and tower._front_art() == "wood_wall_tower_front", "they look wooden")
	check(tower != null and Art.info(tower._art())["platform"] < Art.info("wall_tower")["platform"], "the wooden tower's deck is lower: its unit stands on it")
	check(other != null and other.made_of == "sandstone" and is_equal_approx(other.max_hp(), BuildingData.find(&"wall").hp[0]) and other._look() == "sandstone_wall", "a sandstone wall among them is as strong as stone and looks its own")
	if wall:
		wall.take_damage(wall.max_hp() + 1.0, null)
		check(wall.devastated and wall._look() == "wood_wall_ruin", "a devastated wooden wall shows its own ruin")
	if gate:
		gate.level = 2
		gate.refresh()
		check(gate._look() == "wood_gate_2", "and a gate its level")
	var hut: Hut = game.player_village.intact_huts()[0]
	check(hut.made_of == "wood" and hut.sprite.texture == Art.tex("wood_hut") and hut.max_hp() == 1.0 and hut.build_time == BuildingData.find(&"hut").build_time, "a hut of wood is a tent, as fragile and as dear as a cabin")
	hut.destroy("test")
	check(hut.sprite.texture == Art.tex("wood_hut_ruin"), "burnt, its ruin")
	await _end_game()
	Settings.custom_map = null


# --- sizes -----------------------------------------------------------------------------------

func _sizes() -> void:
	for n in Config.MAP_SIZES:
		check(Config.MAP_SIZE_SLOTS.has(n), "%dx%d maps have a village limit (%d)" % [n, n, Config.MAP_SIZE_SLOTS.get(n, 0)])
	check(is_equal_approx(Config.gen_area_scale(Config.map_size(1), 1), 1.0) and is_equal_approx(Config.gen_area_scale(Config.map_size(4), 4), 1.0), "the generator's amounts are unscaled at the usual sizes")
	var a := MapGenerator.generate(38, 1, "temperate")
	var b := MapGenerator.generate(38, 1, "temperate", Config.map_size(1))
	check(a.to_bytes() == b.to_bytes(), "asking for the usual size gives the very same map")


## LegacyMap.set_zone with an id no zone has (a caller's bug): it pushes an
## error (an expected "ERROR:" line in the log) and paints meadow instead of
## an index past the zone table, which crashed the next zone(t).
func _unknown_zone() -> void:
	var m := LegacyMap.new(Config.MAP_SIZES[0])
	var t := Vector2i(2, 3)
	m.set_zone(t, "oak")
	m.set_zone(t, "no_such_zone")
	check(m.zones[m.index(t)] < ZoneData.count() and m.zone(t) == "meadow" and m.zone_data(t) == ZoneData.find(&"meadow"), "an unknown zone id paints meadow, not an index past the zone table (%d)" % m.zones[m.index(t)])


# --- format 9 --------------------------------------------------------------------------------

## A map of every size (`m`'s layers repeated over it) writes canonically.
## These are layout fixtures, not maps the model allows: the seams cut
## structures of several tiles and giants. Without villages they keep every
## tile in slice 0.
func _v9_sizes(m: LegacyMap) -> void:
	var layers: Array[String] = []
	layers.assign(MapData.PACKED_LAYERS)
	for n in Config.MAP_SIZES:
		var big := MapData.new(n)
		big.map_type = m.map_type
		for layer in layers:
			if layer == "slice_of":
				continue
			var from: PackedByteArray = m.get(layer)
			var to := PackedByteArray()
			to.resize(n * n)
			for i in n * n:
				to[i] = from[m.index(Vector2i(i % n % m.size, i / n % m.size))]
			big.set(layer, to)
		var found := V9Rules.problems(big)
		check(found.is_empty(), "format 9: a %dx%d map writes canonically (%s)" % [n, n, "; ".join(found)])


## Hit points and construction are written as `1` when whole and a fraction
## in its shortest form.
func _v9_numbers(base: LegacyMap) -> void:
	var m := base.to_map()
	var b: Dictionary = m.villages[0]["buildings"][0]
	b["hp"] = 0.4
	b["construction"] = 0.25
	var text := MapJson.write_v9(m)
	var line := "\"hp\": 0.4, \"construction\": 0.25}"
	var whole := "\"upgrade\": 1, \"hp\": 1, \"construction\": 1}"
	check(line in text and whole in text,
		"format 9: a building's hp 0.4 and construction 0.25 as written, whole ones as 1")
	var found := V9Rules.problems(m)
	check(found.is_empty(), "format 9: such a map writes canonically (%s)" % "; ".join(found))


## A sub-layer's mapping holds one character per value: as many values as
## characters write; one more is refused (write_v9 gives "" and an error,
## mapping_error says why) instead of giving two values one character.
func _v9_overflow(base: LegacyMap) -> void:
	var limit := MapJson.PALETTE_LETTERS.length()
	var m := base.to_map()
	for i in limit:
		m.ground_variants[i] = i
	var found := V9Rules.problems(m)
	check(MapJson.mapping_error(m) == "" and found.is_empty(),
		"format 9: %d different ground variants (every mapping character) write (%s)" % [limit, "; ".join(found)])
	m.ground_variants[limit] = limit
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	var text := MapJson.write_v9(m)
	OS.remove_logger(errors)
	var why := MapJson.mapping_error(m)
	check(text == "" and errors.seen.size() == 1 and "layers.ground.variant" in why,
		"format 9: %d aren't written, with an error and the sub-layer named (%s; %s)" % [limit + 1, why, errors.seen])


## Object ids that aren't index + 1 (as every map the bot writes numbers
## them), in an order other than the list's, a camp guarding a treasure and an
## object 3 tiles wide: the objects sorted by id, a camp's `guards` its
## treasure's id, a position the top-left tile, not the anchor. A layout
## fixture, not a map the model allows (the wide object covers what it covers).
func _v9_ids(base: LegacyMap) -> void:
	var m := base.to_map()
	var camp := -1
	var treasure := -1
	for i in m.objects.size():
		m.objects[i]["id"] = 1000 - i
		var kind := StringName(str(m.objects[i]["kind"]))
		if kind == MapJson.CAMP and camp == -1:
			camp = i
		elif kind == MapJson.TREASURE and treasure == -1:
			treasure = i
	var taken := m.villages.any(func(v: Dictionary) -> bool: return (v["buildings"] as Array).any(
			func(b: Dictionary) -> bool: return int(b["id"]) > 1000 - m.objects.size()))
	check(camp != -1 and treasure != -1 and not taken,
		"format 9: the small map has a camp and a treasure, no building with an object's new id")
	if camp == -1 or treasure == -1:
		return
	var back := V9Reading.round_trip_problems(m, "ids not in list order")
	check(back.is_empty(), "format 9: ids not in list order read back the same (%s)" % "; ".join(back))
	m.objects[camp]["guards"] = treasure
	m.objects[treasure]["size"] = 3
	var found := V9Rules.problems(m)
	check(found.is_empty(), "format 9: ids not in list order, a guarded treasure 3 wide write (%s)" % "; ".join(found))


## The format 9 reader on the small map: JSON's freedoms and the optional
## keys accepted, every format rule refused with its place (model rules
## through MapModelChecks), object placement not refused.
func _v9_reading(m: LegacyMap) -> void:
	var tolerated := V9Reading.tolerance_problems(m)
	check(tolerated.is_empty(), "format 9: import accepts what JSON and §15.1 allow (%s)" % "; ".join(tolerated))
	var refused := V9Reading.refusal_problems(m)
	check(refused.is_empty(), "format 9: import refuses every broken rule, naming the place (%s)" % "; ".join(refused))


# --- playing maps from files -----------------------------------------------------------------

func _start_game() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await require_until(func() -> bool: return game.hud != null and game.stats != null and game.player_village.hero != null, 60.0)
	await frames(3)


func _end_game() -> void:
	game.queue_free()
	await frames(3)
	game = null
	Engine.time_scale = 1.0


func _play_loaded() -> void:
	var g := MapGenerator.generate(38, 1, "temperate")
	g.meta = {"name": "Loaded map", "origin": {"generator_seed": 38, "edited": false, "game_version": ""}}
	var m: LegacyMap = MapJson.read(MapJson.write(g))["map"]
	Settings.custom_map = m.to_map()
	Settings.custom_village = 0
	await _start_game()
	check(
			(
				game.map.meta.get("name") == "Loaded map"
				and game.map.size == 75
				and game.map.played == game.map.villages.size()
				and game.map is not LegacyMap
			),
			"a map from JSON is the game's map, a plain MapData",
	)
	check(game.player_village.center == m.villages[0]["center"] and game.player_village.intact_huts().size() == 9, "the village stands where the file says, all its huts intact")
	check(game.player_village.buildings().any(func(b: Building) -> bool: return b is Farm), "the starting farm found a spot of its own")
	game.waves.countdown = 0.5
	var started := await wait_until(func() -> bool: return game.waves.wave == 1 and game.waves.enemies_left() > 0, 30.0)
	check(started, "a wave starts on it")
	Engine.time_scale = 4.0
	var near := await wait_until(func() -> bool:
		return get_tree().get_nodes_in_group(Groups.ENEMIES).any(func(e: Enemy) -> bool:
			return not e.dead and e.grid_pos.distance_to(Vector2(game.player_village.center)) < 12.0), 120.0)
	check(near, "its enemies come down the roads to the village")
	await _end_game()


## One gate left (the others walled up) and a missing hut: the warnings, no errors, and it plays.
func _play_odd_village() -> void:
	var g := MapGenerator.generate(38, 1, "temperate")
	g.meta = {"name": "Odd village"}
	var m: LegacyMap = MapJson.read(MapJson.write(g))["map"]
	# Keep the gate most spawns reach by road; the other spawns go.
	var keep := Vector2i(-1, -1)
	var reach: Array = []
	for gate: Vector2i in m.villages[0]["gates"]:
		var field := GenChecks.road_field(m, [gate])
		var r: Array = (m.villages[0]["home_spawns"] as Array).filter(func(sp: Vector2i) -> bool: return field[m.index(sp)] < 1 << 29)
		if r.size() > reach.size():
			reach = r
			keep = gate
	check(keep.x >= 0, "a gate some spawn reaches by road")
	var kept: Array[Vector2i] = []
	kept.assign(reach)
	m.villages[0]["home_spawns"] = kept
	for p in m.village_layout:
		if p["kind"] == "gate" and p["tile"] != keep:
			p["kind"] = "wall"
	var dropped := false
	for i in m.village_layout.size():
		if m.village_layout[i]["kind"] == "hut" and not dropped:
			m.village_layout.remove_at(i)
			dropped = true
			break
	m.derive()
	# Lairs and mines whose road only led to a closed gate go too.
	var to_gate := GenChecks.road_field(m, [keep])
	m.objects.assign(m.objects.filter(func(o: Dictionary) -> bool: return not o["kind"] in ["lair", "mine"] or to_gate[m.index(o["front"])] < 1 << 29))
	var problems := MapChecks.run(m)
	var warns: Array = problems.filter(func(p: Dictionary) -> bool: return p["level"] == "warning").map(func(p: Dictionary) -> String: return p["text"])
	check(MapChecks.errors(problems).is_empty(), "one gate and 8 huts: no errors %s" % str(MapChecks.errors(problems).map(func(p: Dictionary) -> String: return p["text"])))
	check(warns.any(func(w: String) -> bool: return "fewer than 2 approaches" in w) and warns.any(func(w: String) -> bool: return "standard layout" in w), "but warnings: one approach, not the standard layout")
	var back: LegacyMap = MapJson.read(MapJson.write(m))["map"]
	check(back != null and back.village_pieces(0).size() == MapData.standard_pieces(Vector2i.ZERO).size() - 1 and differ(back, m) == "", "the odd village survives the file as it is")
	Settings.custom_map = back.to_map()
	Settings.custom_village = 0
	await _start_game()
	check(game.player_village.intact_huts().size() == 8 and game.player_village.gates.size() == 1, "the game builds it as the file says: 8 huts, 1 gate")
	game.waves.countdown = 0.5
	check(await wait_until(func() -> bool: return game.waves.wave == 1 and game.waves.enemies_left() > 0, 30.0), "and a wave starts on it")
	await _end_game()


## Village 1 of a two-village map played alone: village 0 is an ownerless ruin.
func _play_ownerless(m: LegacyMap) -> void:
	check(m != null and m.villages.size() == 2, "a two-village map from JSON")
	if m == null:
		return
	Settings.custom_map = m.to_map()
	Settings.custom_village = 1
	await _start_game()
	var v := game.player_village
	check(game.villages.size() == 1 and v.center == m.villages[1]["center"], "single player on village 2: one village, at the second's place")
	check(game.map.played == 1 and game.map.villages[1]["center"] == m.villages[0]["center"], "the other is abandoned")
	var ruins: Array = game.world.buildings.filter(func(b: Building) -> bool: return b.abandoned)
	var huts: Array = ruins.filter(func(b: Building) -> bool: return b is Hut)
	var halls: Array = ruins.filter(func(b: Building) -> bool: return b is TownHall)
	check(ruins.size() == MapData.standard_pieces(Vector2i.ZERO).size() and huts.size() == 9 and huts.all(func(h: Hut) -> bool: return h.village == null and not h.is_intact()), "it stands: every piece, nobody's, every hut a ruin")
	check(halls.size() == 1 and halls[0].devastated and halls[0].village == null and v.last_stand_left() < 0.0, "its town hall a ruin too, and no last stand for it")
	var r: Dictionary = game.command("rebuild_hut", {"building": huts[0].nid})
	check(not r["ok"] and game.building_info(huts[0])["actions"].is_empty() and "abandoned" in str(game.building_info(huts[0])["lines"]), "its ruins can't be rebuilt (no actions, refused)")
	var ring: Array = ruins.filter(func(b: Building) -> bool: return b is Tower)
	game.economy.add("gold", 500)
	var archer := game.army.recruit("archer")
	r = game.command("station_unit", {"unit": archer.nid if archer else 0, "post": ring[0].nid})
	check(archer != null and not r["ok"] and "isn't your tower" in str(r.get("error", "")), "its wall towers can't be manned")
	check(game.map.land_spawns().all(func(s: Vector2i) -> bool: return (m.villages[1]["home_spawns"] as Array).has(s)) and not game.map.land_spawns().is_empty(), "only the played village's spawns send waves")
	check(game.map.gates.all(func(t: Vector2i) -> bool: return v.gates.has(t)), "and enemies head only for its gates")
	check(game.fog.is_explored_by(v.id, m.villages[0]["center"]), "the ruined village is known on the map")
	game.waves.countdown = 0.5
	check(await wait_until(func() -> bool: return game.waves.wave == 1 and game.waves.enemies_left() > 0, 30.0), "a wave starts")
	await frames(5)
	check(
			get_tree().get_nodes_in_group(Groups.ENEMIES).all(
					func(e: Enemy) -> bool: return e.target_village == v or e.behavior is CampBehavior),
			"its enemies all go for the played village")
	await _end_game()


## A village partly outside the map, two villages on top of each other, and
## two in one slice are errors (docs/map-editor-design.md §5.4).
func _village_bounds(two: LegacyMap) -> void:
	check(MapChecks.errors(MapChecks.run(two)).is_empty(), "two generated villages pass the checks")
	var over: LegacyMap = MapJson.read(MapJson.write(two))["map"]
	var shift: Vector2i = over.villages[0]["center"] - over.villages[1]["center"] + Vector2i(3, 2)
	for q in over.village_layout:
		if int(q.get("owner", 0)) == 1:
			q["tile"] += shift
	check(MapChecks.play_error(over).contains("overlap"), "two villages overlapping are refused: %s" % MapChecks.play_error(over))
	var shared: LegacyMap = MapJson.read(MapJson.write(two))["map"]
	shared.villages[1]["slice"] = shared.villages[0].get("slice", 0)
	var shared_errs := MapChecks.errors(MapChecks.run(shared)).map(func(e: Dictionary) -> String: return e["text"])
	var one_slice := shared_errs.any(func(t: String) -> bool: return t.contains("in one slice"))
	check(one_slice, "two villages in one slice are refused: %s" % str(shared_errs))
	var out: LegacyMap = MapJson.read(MapJson.write(two))["map"]
	var left := out.size
	for q in out.village_pieces(0):
		left = mini(left, (q["tile"] as Vector2i).x)
	for q in out.village_layout:
		if int(q.get("owner", 0)) == 0:
			q["tile"] -= Vector2i(left + 1, 0)
	var errs := MapChecks.errors(MapChecks.run(out)).map(func(e: Dictionary) -> String: return e["text"])
	check(errs.any(func(t: String) -> bool: return t.contains("lies outside the map")), "a village partly outside the map is refused: %s" % str(errs))


## Format 6's town hall: written and read back as one 2x2 piece; a village
## without one (an older file) reads, but can't be played.
func _town_hall(m: LegacyMap) -> void:
	var text := MapJson.write(m)
	check('"kind": "town_hall"' in text and '"format_version": %d' % MapJson.VERSION in text, "the town hall is written as a piece (format %d)" % MapJson.VERSION)
	var back: LegacyMap = MapJson.read(text)["map"]
	check(back != null and back.village_pieces(0).filter(func(p: Dictionary) -> bool: return p["kind"] == "town_hall").size() == 1, "and read back")
	var d: Dictionary = JSON.parse_string(text)
	var pieces: Array = d["villages"][0]["pieces"]
	var hall: Dictionary = pieces.filter(func(p: Dictionary) -> bool: return p["kind"] == "town_hall")[0]
	pieces.append({"kind": "hut", "tile": [int(hall["tile"][0]) + 1, int(hall["tile"][1]) + 1]})
	var r: Dictionary = MapJson.read(JSON.stringify(d))
	check(r["map"] == null and str(r["errors"]).contains("a second village piece"), "a piece on the hall's other tiles is refused")
	pieces.pop_back()
	pieces.erase(hall)
	d["format_version"] = 5
	var old: LegacyMap = MapJson.read(JSON.stringify(d))["map"]
	check(old != null, "a format 5 file (no town hall) still reads")
	check(old != null and MapChecks.play_error(old).contains("has no town hall"), "but it is refused for play: %s" % (MapChecks.play_error(old) if old else "-"))


## A palette layer holds one letter per art (MapJson.PALETTE_LETTERS): as
## many different arts as letters write and read back exactly; one more is
## refused (write gives "" and an error, save writes nothing, the checks warn)
## instead of giving the extra arts the last letter and losing them.
func _palette_overflow(base: LegacyMap) -> void:
	var limit := MapJson.PALETTE_LETTERS.length()
	var arts: Array = ArtManifest.SPRITES.keys()
	arts.sort()
	check(arts.size() > limit, "there are more arts (%d) than palette letters (%d) to test with" % [arts.size(), limit])
	for layer in ["props", "decor"]:
		var m := base.copy()
		m.meta = {"name": "Palette %s" % layer}
		var tiles: Dictionary = m.props if layer == "props" else m.decor
		tiles.clear()
		for i in limit:
			tiles[Vector2i(i % m.size, i / m.size)] = arts[i]
		var r := MapJson.read(MapJson.write(m))
		var back: LegacyMap = r["map"]
		var got: Dictionary = {} if back == null else (back.props if layer == "props" else back.decor)
		check(MapJson.palette_error(m) == "" and got == tiles, "%s: %d different arts (every palette letter) write and read back exactly %s" % [layer, limit, r["errors"]])
		tiles[Vector2i(limit % m.size, limit / m.size)] = arts[limit]
		var errors := ErrorLog.new()
		OS.add_logger(errors)
		var text := MapJson.write(m)
		var path := MapLibrary.user_dir().path_join("palette-overflow.json")
		var saved := MapLibrary.save(m, path)
		OS.remove_logger(errors)
		check(text == "" and errors.seen.size() == 2, "%s: %d different arts aren't written (no art given the last letter and lost), with an error each time (%s)" % [layer, limit + 1, errors.seen])
		check(saved == "" and AtomicFile.on_disk(path) == "", "%s: saving such a map writes no file" % layer)
		AtomicFile.remove(path)
		var warned := MapChecks.run(m).any(func(p: Dictionary) -> bool: return p["level"] == "warning" and str(p["text"]) == "It can't be saved: " + MapJson.palette_error(m))
		check(MapJson.palette_error(m) != "" and warned, "%s: the map's checks say it can't be saved and why" % layer)


## A value a map file can't hold (here a crossing over grass) is an engine
## error when written, and the file it gives is refused on reading.
func _bad_crossing(base: LegacyMap) -> void:
	var m := base.copy()
	var t := Vector2i(1, 1)
	m.set_terrain(t, LegacyMap.Terrain.ROAD)
	m.crossings[t] = ["bridge_charred_x", LegacyMap.Terrain.GRASS]
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	var text := MapJson.write(m)
	OS.remove_logger(errors)
	var spans := errors.seen.any(func(e: String) -> bool: return e.contains("crossing on [1, 1]"))
	check(errors.seen.size() == 1 and spans, "writing a crossing over grass is an engine error (%s)" % [errors.seen])
	var r := MapJson.read(text)
	check(r["map"] == null and str(r["errors"]).contains("].under: must be"), "and the file it gives is refused on reading (%s)" % [r["errors"]])


## A camp that guards no treasure is written in format 8 as `"guards": 0` (its
## ids start at 1) and reads back as guarding none, so an editor map with one
## saves and opens again unchanged.
func _unguarded_camp(base: LegacyMap) -> void:
	var m := base.copy()
	var camp := m.objects.find_custom(func(o: Dictionary) -> bool: return o["kind"] == MapJson.CAMP)
	if camp < 0:
		check(false, "format 8: the small map has a camp")
		return
	var g := int(m.objects[camp]["guards"])
	if g >= 0:
		m.objects[g]["guard"] = -1
	m.objects[camp]["guards"] = -1
	var text := MapJson.write(m)
	var written: Dictionary = JSON.parse_string(text)
	var camps: Array = written["objects"].filter(func(o: Dictionary) -> bool: return o["kind"] == MapJson.CAMP)
	var zero := camps.any(func(o: Dictionary) -> bool: return o["guards"] == 0.0)
	var r := MapJson.read(text)
	var back: LegacyMap = r["map"]
	var none := back != null and back.objects.any(
			func(o: Dictionary) -> bool: return o["kind"] == MapJson.CAMP and int(o["guards"]) == -1)
	var same := back != null and MapJson.write(back) == text
	var what := "format 8: a camp guarding nothing is written as \"guards\": 0, read back as none, written the same"
	check(zero and none and same, "%s (%s)" % [what, str((r["errors"] as Array).slice(0, 2))])


## Format 8 renamed a ruin's "tower" to "watchtower": an older file's still
## reads as one, a newer file's is refused.
func _old_ruin_tower(m: LegacyMap) -> void:
	var d: Dictionary = JSON.parse_string(MapJson.write(m))
	var objects: Array = d["objects"]
	var next_id := 1
	for o: Dictionary in objects:
		next_id = maxi(next_id, int(o["id"]) + 1)
	objects.append({"id": next_id, "kind": "ruin", "tile": [1, 1], "size": 1, "building": "tower"})
	d["format_version"] = 7
	var old: LegacyMap = MapJson.read(JSON.stringify(d))["map"]
	var ruins: Array = old.objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "ruin") if old else []
	check(ruins.any(func(o: Dictionary) -> bool: return o["building"] == "watchtower" and o["position"] == Vector2i(1, 1)), "a format 7 ruin \"tower\" reads as a watchtower")
	d["format_version"] = MapJson.VERSION
	var r: Dictionary = MapJson.read(JSON.stringify(d))
	check(r["map"] == null and str(r["errors"]).contains("must be one of watchtower"), "a format %d ruin \"tower\" is refused" % MapJson.VERSION)
