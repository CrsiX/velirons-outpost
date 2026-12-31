extends RefCounted
## Map format 9's canonical export (MapJson.write_v9; docs/map-model-design.md
## §15.1) checked for map_format_bot: `problems` writes a map and lists every
## rule of the canonical layout the text breaks, reading it with Godot's own
## JSON parser, never MapJson. The key lists are §15.1's.

const TOP_KEYS: Array[String] = ["format", "version", "metadata", "layers", "villages", "objects", "spawns"]
const METADATA_KEYS: Array[String] = ["name", "map_type", "origin", "description", "author"]
const ORIGIN_KEYS: Array[String] = ["generator_seed", "edited", "game_version"]
const LAYER_KEYS: Array[String] = ["level", "ground", "plants", "fluid", "structure", "road", "decor", "slices"]
## The layers split into sub-layers, each with its sub-layers in order; the
## first is the layer's kind.
const SUB_LAYERS := {
	"ground": ["kind", "variant"],
	"plants": ["species", "stage", "variant"],
	"fluid": ["kind", "depth"],
	"structure": ["kind", "variant"],
	"decor": ["kind", "variant"],
}
## The fixed codes: level `_` chasm to `^` mountain (index = level + 2), road.
const LEVEL_CODES := "_-.+^"
const ROAD_CODES := ".R"
const MAPPING_CHARS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"


## What `m`'s format 9 text breaks of the canonical layout, one line each
## (none: it keeps every rule): the same bytes each time and from a plain copy
## of the map, the keys and layers in order, rows of the map's size, mappings in
## order of first appearance with `.` exactly where the tile has no such kind,
## every tile saying what the map holds, lists sorted, each entry on one line
## with every key, whole numbers as `1`, the indent, and the minified text
## (inside a save) the same JSON.
static func problems(m: MapData) -> Array[String]:
	var out: Array[String] = []
	var text := MapJson.write_v9(m)
	if text == "":
		return ["nothing written"]
	if MapJson.write_v9(m) != text:
		out.append("written twice, the bytes differ")
	if MapJson.write_v9(MapData.from_bytes(m.to_bytes())) != text:
		out.append("a plain copy of the map (packed and unpacked) writes other bytes")
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return out + ["not a JSON object: %s" % json.get_error_message()]
	var doc: Dictionary = json.data
	out.append_array(_layout_problems(m, text, doc))
	if not _keys_are(doc, TOP_KEYS, "top level", out):
		return out
	if doc["format"] != "velirons-outpost-map" or not is_equal_approx(float(doc["version"]), 9.0):
		out.append("format %s, version %s" % [str(doc["format"]), str(doc["version"])])
	var meta: Dictionary = doc["metadata"]
	if _keys_are(meta, METADATA_KEYS, "metadata", out):
		_keys_are(meta["origin"], ORIGIN_KEYS, "metadata.origin", out)
	out.append_array(_layer_problems(m, doc["layers"]))
	out.append_array(_list_problems(m, doc))
	return out


## The text's lines: no tab or CR, a final newline, a 2-space indent, one row
## string per line, each building, object and spawn on one line, no whole
## number written as `1.0` (outside strings); minified (`indented` false) one
## line without whitespace outside strings, and the same JSON.
static func _layout_problems(m: MapData, text: String, doc: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if "\t" in text or "\r" in text or not text.ends_with("}\n"):
		out.append("not \\n line ends with a final newline, or tabs")
	var row_line := RegEx.create_from_string("^ *\"[^\"]*\",?$")
	var entry_line := RegEx.create_from_string("^ *\\{\"(id|kind)\": .*\\},?$")
	var rows := 0
	var entries := 0
	var odd := 0
	for line in text.split("\n"):
		var lead := line.length() - line.lstrip(" ").length()
		if lead % 2 != 0:
			odd += 1
		if row_line.search(line) != null:
			rows += 1
		var entry := entry_line.search(line)
		if entry != null and JSON.parse_string(line.strip_edges().trim_suffix(",")) is Dictionary:
			entries += 1
	if odd > 0:
		out.append("%d lines not indented by a multiple of 2 spaces" % odd)
	var row_layers := 3
	for layer: String in SUB_LAYERS:
		row_layers += (SUB_LAYERS[layer] as Array).size()
	if rows != m.size * row_layers:
		out.append("%d row lines, not one per row of each of %d (sub-)layers" % [rows, row_layers])
	var listed: int = (doc.get("objects", []) as Array).size() + (doc.get("spawns", []) as Array).size()
	for v: Dictionary in doc.get("villages", []):
		listed += (v["buildings"] as Array).size()
	if entries != listed:
		out.append("%d one-line entries for %d buildings, objects and spawns" % [entries, listed])
	var strings := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"")
	var numbers := strings.sub(text, "\"\"", true)
	if RegEx.create_from_string("[0-9]\\.0(?![0-9])").search(numbers) != null:
		out.append("a whole number written with a fraction")
	var flat := MapJson.write_v9(m, false)
	if RegEx.create_from_string("\\s").search(strings.sub(flat, "\"\"", true)) != null:
		out.append("minified, whitespace outside strings")
	if JSON.parse_string(flat) != doc:
		out.append("minified, not the same JSON")
	return out


static func _layer_problems(m: MapData, layers: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not _keys_are(layers, LAYER_KEYS, "layers", out):
		return out
	var level := _fixed_rows(m, layers["level"], LEVEL_CODES, "level", out)
	var road := _fixed_rows(m, layers["road"], ROAD_CODES, "road", out)
	var decoded := {}
	for layer: String in SUB_LAYERS:
		if not _keys_are(layers[layer], SUB_LAYERS[layer], "layers." + layer, out):
			continue
		for sub: String in SUB_LAYERS[layer]:
			decoded[layer + "." + sub] = _mapped_rows(m, layers[layer][sub], "layers.%s.%s" % [layer, sub], out)
	decoded["slices"] = _mapped_rows(m, layers["slices"], "layers.slices", out)
	if not out.is_empty():
		return out
	for layer: String in SUB_LAYERS:
		var kind: Array = decoded[layer + "." + SUB_LAYERS[layer][0]]
		for sub: String in SUB_LAYERS[layer]:
			var values: Array = decoded[layer + "." + sub]
			for i in values.size():
				# A stage is also "." for a low plant.
				var agrees := (values[i] == null) == (kind[i] == null) or (sub == "stage" and values[i] == null)
				if not agrees:
					var at := Vector2i(i % m.size, i / m.size)
					out.append("layers.%s.%s: \".\" at [%d, %d] but not in its kind" % [layer, sub, at.x, at.y])
					break
	for t in m.all_tiles():
		var said := _tile_said(m, t, level, road, decoded)
		if said != "":
			out.append("[%d, %d]: %s" % [t.x, t.y, said])
			break
	return out


## What the file says of tile `t` that the map doesn't hold ("" if nothing).
static func _tile_said(
		m: MapData, t: Vector2i, level: PackedStringArray, road: PackedStringArray, d: Dictionary,
) -> String:
	var i := m.index(t)
	var wrong := PackedStringArray()
	if LEVEL_CODES.find(level[t.y][t.x]) - 2 != m.level_at(t):
		wrong.append("level")
	if (road[t.y][t.x] == "R") != m.road_at(t):
		wrong.append("road")
	var said := {
		"ground.kind": GroundData.index_of(str(d["ground.kind"][i])) == m.grounds[i],
		"ground.variant": _number(d["ground.variant"][i]) == m.ground_variant_at(t),
		"plants.species": _kind_index(d["plants.species"][i], PlantData.index_of) == m.plants[i],
		"plants.stage": _stage(d["plants.stage"][i]) == m.plant_stage_at(t),
		"plants.variant": _number(d["plants.variant"][i]) == (m.plant_variant_at(t) if m.plant_at(t) != null else -1),
		"fluid.kind": _kind_index(d["fluid.kind"][i], FluidData.index_of) == m.fluids[i],
		"fluid.depth": _depth(d["fluid.depth"][i]) == m.fluid_depth_at(t),
		"structure.kind": _kind_index(d["structure.kind"][i], StructureData.index_of) == m.structures[i],
		"structure.variant": _number(d["structure.variant"][i]) == (
				m.structure_variant_at(t) if m.structure_at(t) != null else -1),
		"decor.kind": _kind_index(d["decor.kind"][i], DecorationData.index_of) == m.decorations[i],
		"decor.variant": _number(d["decor.variant"][i]) == (
				m.decoration_variant_at(t) if m.decoration_at(t) != null else -1),
		"slices": _number(d["slices"][i]) == m.slice_at(t),
	}
	for key: String in said:
		if not said[key]:
			wrong.append(key)
	return "" if wrong.is_empty() else "the file's %s isn't the map's" % ", ".join(wrong)


## A fixed-code layer's rows ({"rows"} only, the map's size, only `codes`).
static func _fixed_rows(
		m: MapData, layer: Variant, codes: String, where: String, out: Array[String],
) -> PackedStringArray:
	var rows := PackedStringArray()
	if not _keys_are(layer, ["rows"], "layers." + where, out):
		return rows
	rows = PackedStringArray(layer["rows"])
	if not _square(m, rows, "layers." + where, out):
		return PackedStringArray()
	for row in rows:
		for c in row:
			if not c in codes:
				out.append("layers.%s: code \"%s\" isn't one of \"%s\"" % [where, c, codes])
				return PackedStringArray()
	return rows


## A mapped layer's value on every tile in index order (null for `.`), after
## checking it: {"mapping", "rows"}, rows of the map's size, the mapping's
## characters MAPPING_CHARS' first ones in order of first appearance (row by
## row), each used, each value once, every row character `.` or mapped.
static func _mapped_rows(m: MapData, layer: Variant, where: String, out: Array[String]) -> Array:
	if not _keys_are(layer, ["mapping", "rows"], where, out):
		return []
	var mapping: Dictionary = layer["mapping"]
	var rows := PackedStringArray(layer["rows"])
	if not _square(m, rows, where, out):
		return []
	var seen := ""
	var values := []
	for row in rows:
		for c in row:
			if c == ".":
				values.append(null)
				continue
			if not mapping.has(c):
				out.append("%s: \"%s\" in the rows isn't in the mapping" % [where, c])
				return []
			if not c in seen:
				seen += c
			values.append(mapping[c])
	var keys := "".join(PackedStringArray(mapping.keys()))
	if keys != seen or keys != MAPPING_CHARS.left(keys.length()):
		out.append("%s: mapping characters \"%s\", in order of first appearance \"%s\"" % [where, keys, seen])
	var unique := {}
	for v: Variant in mapping.values():
		unique[v] = true
	if unique.size() != mapping.size():
		out.append("%s: a value mapped twice" % where)
	return values


## The rows are the map's size, each row that long.
static func _square(m: MapData, rows: PackedStringArray, where: String, out: Array[String]) -> bool:
	var square := rows.size() == m.size and Array(rows).all(func(r: String) -> bool: return r.length() == m.size)
	if not square:
		out.append("%s: %d rows, not %d of %d" % [where, rows.size(), m.size, m.size])
	return square


## The villages (ids 0..n-1 in order) with their buildings, the objects and
## the spawns: as many as the map has, sorted (ids, spawns by row then
## column), every key in order (a building's `material` only for a kind with
## materials), no id twice, and each entry what the map holds: a village's
## centre, a building's or object's values by its id (a camp guarding its
## treasure by that one's id), the spawns the map's (kind, position) pairs.
static func _list_problems(m: MapData, doc: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var ids := {}
	var villages: Array = doc["villages"]
	if villages.size() != m.villages.size():
		out.append("%d villages, the map has %d" % [villages.size(), m.villages.size()])
		return out
	for k in villages.size():
		var v: Dictionary = villages[k]
		if not _keys_are(v, ["id", "center", "buildings"], "villages[%d]" % k, out):
			continue
		if int(v["id"]) != k:
			out.append("villages[%d] has id %s" % [k, str(v["id"])])
		if _tile(v["center"]) != m.villages[k]["center"]:
			out.append("villages[%d]: center %s, the map's is %s" % [k, str(v["center"]), m.villages[k]["center"]])
		var buildings: Array = v["buildings"]
		var held := _by_id(m.villages[k]["buildings"])
		if buildings.size() != held.size():
			out.append("villages[%d]: %d buildings, the map has %d" % [k, buildings.size(), held.size()])
		for b: Dictionary in buildings:
			var where := "villages[%d] building %s" % [k, str(b.get("id"))]
			var keys := ["id", "kind", "position", "flip"]
			if BuildingData.placed_by_map(StringName(str(b.get("kind", "")))):
				keys.append("material")
			keys.append_array(["upgrade", "hp", "construction"])
			if _keys_are(b, keys, where, out):
				_building_problems(b, held.get(int(b["id"]), {}), where, out)
		_sorted_ids(buildings, "villages[%d].buildings" % k, ids, out)
	var objects: Array = doc["objects"]
	var on_map := _by_id(m.objects.filter(func(o: Dictionary) -> bool: return not o.get("sack", false)))
	if objects.size() != on_map.size():
		out.append("%d objects, the map has %d" % [objects.size(), on_map.size()])
	for o: Dictionary in objects:
		var where := "object %s" % str(o.get("id"))
		var fields: Array = MapJson.OBJECT_FIELDS[o["kind"]]["fields"]
		if _keys_are(o, ["id", "kind", "position", "size"] + fields, where, out):
			_object_problems(m, o, on_map.get(int(o["id"]), {}), where, out)
	_sorted_ids(objects, "objects", ids, out)
	var spawns: Array = doc["spawns"]
	var written := {}
	for k in spawns.size():
		if not _keys_are(spawns[k], ["kind", "position"], "spawns[%d]" % k, out):
			continue
		written[[str(spawns[k]["kind"]), _tile(spawns[k]["position"])]] = true
		if k > 0 and not _row_before(spawns[k - 1]["position"], spawns[k]["position"]):
			out.append("spawns[%d] not after spawns[%d] by row, then column" % [k, k - 1])
	var held_spawns := {}
	for sp in m.spawns:
		held_spawns[[str(sp["kind"]), sp["position"]]] = true
	if spawns.size() != m.spawns.size() or written != held_spawns:
		out.append("the spawns %s, the map's %s" % [str(written.keys()), str(held_spawns.keys())])
	return out


## Where written building `b` isn't the map's `held` (the one with its id).
static func _building_problems(b: Dictionary, held: Dictionary, where: String, out: Array[String]) -> void:
	if held.is_empty():
		out.append("%s: no building of the map has its id" % where)
		return
	var same: bool = (
			str(b["kind"]) == str(held["kind"])
			and _tile(b["position"]) == held["position"]
			and b["flip"] == bool(held["flip"])
			and (not b.has("material") or str(b["material"]) == str(held["material"]))
			and int(b["upgrade"]) == int(held["upgrade"])
			and is_equal_approx(float(b["hp"]), float(held["hp"]))
			and is_equal_approx(float(b["construction"]), float(held["construction"]))
	)
	if not same:
		out.append("%s is %s, the map's %s" % [where, str(b), str(held)])


## Where written object `o` isn't the map's `held` (the one with its id): its
## kind, top-left position and size, and a camp's `guards` the id of the
## object the map's camp guards (by index), null for none.
static func _object_problems(m: MapData, o: Dictionary, held: Dictionary, where: String, out: Array[String]) -> void:
	if held.is_empty():
		out.append("%s: no object of the map has its id" % where)
		return
	var same: bool = (
			str(o["kind"]) == str(held["kind"])
			and _tile(o["position"]) == held["position"]
			and int(o["size"]) == int(held.get("size", 1))
	)
	if not same:
		out.append("%s is %s, the map's %s" % [where, str(o), str(held)])
	if o.has("guards"):
		var g := int(held.get("guards", -1))
		var guards: Variant = null if g == -1 else float(m.objects[g]["id"])
		if o["guards"] != guards:
			out.append("%s guards %s, the map's camp guards id %s" % [where, str(o["guards"]), str(guards)])


## The entries' ids rise; none was seen before (in `ids`, which gets them).
static func _sorted_ids(entries: Array, where: String, ids: Dictionary, out: Array[String]) -> void:
	var last := -INF
	for e: Dictionary in entries:
		var id := float(e["id"])
		if id <= last:
			out.append("%s: id %d not after %d" % [where, int(id), int(last)])
		if ids.has(id):
			out.append("%s: id %d used twice" % [where, int(id)])
		ids[id] = true
		last = id


## The map's entries `entries` by their id.
static func _by_id(entries: Array) -> Dictionary:
	var out := {}
	for e: Dictionary in entries:
		out[int(e["id"])] = e
	return out


## A written position [x, y] as a tile.
static func _tile(v: Variant) -> Vector2i:
	return Vector2i(int(v[0]), int(v[1])) if v is Array and (v as Array).size() == 2 else Vector2i(-1, -1)


## Position `a` comes before `b` (or is the same tile, two kinds of spawn).
static func _row_before(a: Array, b: Array) -> bool:
	return a[1] < b[1] or (a[1] == b[1] and a[0] <= b[0])


## `d`'s keys are exactly `keys`, in that order (else a line in `out`).
static func _keys_are(d: Variant, keys: Array, where: String, out: Array[String]) -> bool:
	if not (d is Dictionary):
		out.append("%s isn't an object" % where)
		return false
	var got: Array = (d as Dictionary).keys()
	if str(got) != str(keys):
		out.append("%s has the keys %s, not %s" % [where, str(got), str(keys)])
		return false
	return true


## A mapped variant or slice: a whole number, or -1 for `.` (or not whole).
static func _number(v: Variant) -> int:
	if v == null or not (v is float) or float(v) != floorf(v):
		return -1
	return int(v)


## A mapped kind id's table index (`index_of`), MapData.EMPTY for `.`.
static func _kind_index(v: Variant, index_of: Callable) -> int:
	return MapData.EMPTY if v == null else int(index_of.call(str(v)))


static func _stage(v: Variant) -> int:
	return -1 if v == null else PlantData.stage_index(StringName(str(v)))


static func _depth(v: Variant) -> int:
	return -1 if v == null else FluidData.DEPTHS.find(StringName(str(v)))
