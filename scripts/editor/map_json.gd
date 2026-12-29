class_name MapJson
extends RefCounted
## Maps as JSON files (docs/map-editor-design.md §6): `write` gives the
## canonical text (2-space indent, keys in a fixed order, sorted lists, one
## object per line), so the same map always gives the same bytes; `read` takes
## any valid JSON of the format (minified, keys in any order, whole floats,
## missing optional keys, a BOM, CRLF) and refuses anything else with a list
## of every problem and where it is. Both are format 8, on a LegacyMap's old
## fields; `write_v9` writes format 9 (docs/map-model-design.md §15.1) from any
## MapData's model, canonical in the same way.

const FORMAT := "velirons-outpost-map"
const VERSION := 8
## One character per tile; the index is the LegacyMap.Terrain value.
const TERRAIN_CODES := ".RFDMWSL"
## One character per tile; the index is the zone's (ZoneData.index_of, its order).
const ZONE_CODES := "mophswac"
const PALETTE_LETTERS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
## Format 9, the map model's (docs/map-model-design.md §15.1), written by
## write_v9 (not yet read: docs/TODO-map-model-plan.md 3b, 3c).
const VERSION_9 := 9
## Format 9's level codes, one character per tile; the index is the level
## plus MapData.LEVEL_OFFSET (chasm to mountain).
const LEVEL_CODES := "_-.+^"
## Format 9's road codes; the index is MapData.roads' value (none, road).
const ROAD_CODES := ".R"
const UNDER := {"water": LegacyMap.Terrain.WATER, "shallow": LegacyMap.Terrain.SHALLOW, "lava": LegacyMap.Terrain.LAVA}
## (format 6 added the town hall: one per village, 2x2, "tile" its top-left;
## older files have none, which MapChecks refuses outside a campaign scenario; format 7
## added a treasure's "equipment" reward, an item id (data/items/) that isn't a
## default or a campaign item (ItemData.ordinary): older files simply have none. A "relic" is any relic,
## Relics.is_relic; a game that can't use it gets another, Relics.usable; format 8
## renamed a ruin's "tower" to "watchtower", which older files are read as.)
const PIECE_KINDS: Array[String] = ["wall", "gate", "wall_tower", "hut", "town_hall"]
## The map objects' kinds (an object's "kind"; World.OBJECT_SCRIPTS makes each
## one's MapObject). The map's own dicts hold them as plain strings, which
## compare equal to these.
const TREASURE := &"treasure"
const CAMP := &"camp"
const UNLOCK := &"unlock"
const RUIN := &"ruin"
const LAIR := &"lair"
const MINE := &"mine"
const OBJECT_KINDS: Array[String] = [TREASURE, CAMP, UNLOCK, RUIN, LAIR, MINE]
## A treasure's reward key for its item for the hero (an item id).
const EQUIPMENT_REWARD := "equipment"
const REWARD_KEYS: Array[String] = ["gold", "food", "materials", "hero_xp", "heal_units", "relic", EQUIPMENT_REWARD]

const TOP_KEYS: Array[String] = [
	"format", "format_version", "name", "author", "description", "size", "map_type", "origin",
	"legend", "layers", "crossings", "volcanoes", "water_spawns", "villages", "village_links", "objects",
]
const TOP_REQUIRED: Array[String] = ["format", "format_version", "name", "size", "map_type", "layers", "villages", "objects"]
const LAYER_KEYS: Array[String] = ["terrain", "zone", "slice", "beach", "props", "decor"]
const LAYER_REQUIRED: Array[String] = ["terrain", "zone", "slice", "props"]
const ORIGIN_KEYS: Array[String] = ["generator_seed", "edited", "game_version"]
## A generator seed is any whole number a JSON number holds exactly (2^53):
## random seeds go up to 2^32, typed ones further (Settings.parse_seed).
const SEED_LIMIT := 9007199254740992.0
## Per object kind: its own fields (besides id, kind, tile, size) and which of them are required.
const OBJECT_FIELDS := {
	TREASURE: {"fields": ["treasure", "tier", "reward"], "required": ["treasure", "tier"]},
	CAMP: {"fields": ["tier", "guards", "monsters"], "required": ["tier", "guards"]},
	UNLOCK: {"fields": ["site", "unlocks", "wave"], "required": ["site"]},
	RUIN: {"fields": ["building"], "required": []},
	LAIR: {"fields": ["art", "front"], "required": ["art", "front"]},
	MINE: {"fields": ["front"], "required": ["front"]},
}

## What a ruin ("ruin" object) can have been: a watchtower or (2x2) barracks.
const RUIN_BUILDINGS: Array[String] = ["watchtower", "barracks"]
## A ruined watchtower's name before format 8.
const OLD_RUIN_TOWER := "tower"

const LEGEND := {
	"terrain": ". grass, R road, F forest, D desert, M mountain, W deep water, S shallow water, L lava",
	"zone": "m meadow, o oak, p pine, h heath, s steppe, w swamp, a ash, c city",
	"slice": "0-7 the slice (village area) a tile belongs to",
	"beach": "b beach, . none",
	"props": ". none, else a letter of props.palette",
	"decor": ". none, else a letter of decor.palette",
}


# --- writing ---------------------------------------------------------------------------------

## The canonical JSON text of `m` (its `meta` gives the name and the rest),
## or "" (and an error) when a layer has more arts than palette letters
## (`palette_error`): such a file would give two arts one letter and lose one.
## The text is built as values in key order and laid out by `_json`: a `Block`
## one entry per line, anything else on one line.
static func write(m: LegacyMap) -> String:
	var overflow := palette_error(m)
	if overflow != "":
		push_error("MapJson: can't write \"%s\": %s" % [map_name(m), overflow])
		return ""
	var meta := m.meta
	var doc := {
		"format": FORMAT,
		"format_version": VERSION,
		"name": map_name(m),
		"author": str(meta.get("author", "")),
		"description": str(meta.get("description", "")),
		"size": m.size,
		"map_type": m.map_type,
		"origin": Block.new(_origin_of(m)),
		"legend": Block.new(LEGEND),
		"layers": Block.new(_layers_of(m)),
		"crossings": Block.new(_crossings_of(m)),
		"volcanoes": _sorted_tiles(m.volcanoes),
		"water_spawns": _sorted_tiles(m.water_spawns),
		"villages": Block.new(_villages_of(m)),
		"village_links": _links_of(m),
		"objects": Block.new(_objects_of(m)),
	}
	return _json(Block.new(doc), "") + "\n"


## Why `m` can't be written ("" when it can): a palette layer (props,
## decor) holds one letter per art, so at most PALETTE_LETTERS' count of
## different arts each.
static func palette_error(m: LegacyMap) -> String:
	var too_many := PackedStringArray()
	for problem: String in [_palette_overflow("Trees and peaks use", m, m.props), _palette_overflow("Decor uses", m, m.decor)]:
		if problem != "":
			too_many.append(problem)
	if too_many.is_empty():
		return ""
	return "%s; a map file holds at most %d per layer" % [" and ".join(too_many), PALETTE_LETTERS.length()]


## "<label> <n> different arts" when the layer `arts` has more arts on the
## map's tiles than palette letters (as _palette_layer counts them), else "".
static func _palette_overflow(label: String, m: LegacyMap, arts: Dictionary) -> String:
	var seen := {}
	for t: Vector2i in arts:
		if m.in_bounds(t):
			seen[str(arts[t])] = true
	return "%s %d different arts" % [label, seen.size()] if seen.size() > PALETTE_LETTERS.length() else ""


## The map's name for files and lists ("Untitled map" if it has none).
static func map_name(m: MapData) -> String:
	var n := str(m.meta.get("name", "")).strip_edges()
	return n if n != "" else "Untitled map"


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## The map's `origin` as written: its meta's, or for a map without a file
## behind it (generated, baked) its seed, not edited, this game's version.
static func _origin_of(m: MapData) -> Dictionary:
	var origin: Dictionary = m.meta.get("origin", {"generator_seed": m.seed_value if m.seed_value != 0 else null})
	var seed_value: Variant = origin.get("generator_seed", null)
	var generator_seed: Variant = null
	if seed_value != null:
		generator_seed = int(seed_value)
	return {
		"generator_seed": generator_seed,
		"edited": bool(origin.get("edited", false)),
		"game_version": str(origin.get("game_version", game_version())),
	}


static func _q(s: String) -> String:
	return JSON.stringify(s)


## `value` as JSON text: a Block one entry per line (the entries at `indent`
## and `step`, the closing bracket at `indent`; an empty one as `[]` or `{}`),
## anything else on one line (`_inline`).
static func _json(value: Variant, indent: String, step := "  ") -> String:
	if not (value is Block):
		return _inline(value)
	var entries_of: Variant = (value as Block).value
	var is_object := entries_of is Dictionary
	var inner := indent + step
	var entries := PackedStringArray()
	if is_object:
		for key: String in entries_of:
			entries.append("%s%s: %s" % [inner, _q(key), _json(entries_of[key], inner, step)])
	else:
		for entry: Variant in entries_of:
			entries.append(inner + _json(entry, inner, step))
	var brackets := "{}" if is_object else "[]"
	if entries.is_empty():
		return brackets
	return "%s\n%s\n%s%s" % [brackets[0], ",\n".join(entries), indent, brackets[1]]


## `value` as JSON text on one line, a space after each comma and colon; a
## tile (Vector2i) as [x, y]; a float whole as `1`, else in its shortest form
## that reads back the same (`0.4`). Keys keep the dictionary's order. A value
## of any other type than these and text, a whole number, true / false and
## null is a bug in the caller: an engine error, and written as null (which
## the reader refuses where a value is required).
static func _inline(value: Variant) -> String:
	var parts := PackedStringArray()
	if value is Dictionary:
		var d: Dictionary = value
		for key: String in d:
			parts.append("%s: %s" % [_q(key), _inline(d[key])])
		return "{%s}" % ", ".join(parts)
	if value is Array or value is PackedStringArray:
		for entry: Variant in value:
			parts.append(_inline(entry))
		return "[%s]" % ", ".join(parts)
	if value is Vector2i:
		var t: Vector2i = value
		return "[%d, %d]" % [t.x, t.y]
	match typeof(value):
		TYPE_STRING, TYPE_STRING_NAME:
			return _q(str(value))
		TYPE_INT, TYPE_BOOL, TYPE_NIL:
			return JSON.stringify(value)
		TYPE_FLOAT:
			var f: float = value
			if is_finite(f):
				return str(int(f)) if f == floorf(f) and absf(f) < SEED_LIMIT else var_to_str(f)
	push_error("MapJson: can't write %s (a %s) into a map file" % [str(value), type_string(typeof(value))])
	return "null"


static func _sorted_tiles(tiles: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(tiles)
	out.sort_custom(MapData.row_order)
	return out


static func _layers_of(m: LegacyMap) -> Dictionary:
	return {
		"terrain": Block.new(_code_rows(m, func(i: int) -> String: return TERRAIN_CODES[m.terrain[i]])),
		"zone": Block.new(_code_rows(m, func(i: int) -> String: return ZONE_CODES[m.zones[i]])),
		"slice": Block.new(_code_rows(m, func(i: int) -> String: return str(m.slice_of[i]))),
		"beach": Block.new(_code_rows(m, func(i: int) -> String: return "b" if m.beaches.has(Vector2i(i % m.size, i / m.size)) else ".")),
		"props": _palette_layer(m, m.props),
		"decor": _palette_layer(m, m.decor),
	}


static func _code_rows(m: MapData, code: Callable) -> PackedStringArray:
	var rows := PackedStringArray()
	for y in m.size:
		var row := PackedStringArray()
		for x in m.size:
			row.append(code.call(y * m.size + x))
		rows.append("".join(row))
	return rows


## A layer of art names: a palette (letters in order of first use) and rows.
static func _palette_layer(m: LegacyMap, arts: Dictionary) -> Block:
	var letters := {}
	var rows := PackedStringArray()
	for y in m.size:
		var row := PackedStringArray()
		for x in m.size:
			var t := Vector2i(x, y)
			if not arts.has(t):
				row.append(".")
				continue
			var art := str(arts[t])
			if not letters.has(art):
				# write refused a layer with more arts than letters
				letters[art] = PALETTE_LETTERS[letters.size()]
			row.append(letters[art])
		rows.append("".join(row))
	var palette := {}
	for art: String in letters:
		palette[letters[art]] = art
	return Block.new({"palette": Block.new(palette), "rows": Block.new(rows)})


static func _crossings_of(m: LegacyMap) -> Array[Dictionary]:
	var tiles: Array = m.crossings.keys()
	tiles.sort_custom(MapData.row_order)
	var out: Array[Dictionary] = []
	for t: Vector2i in tiles:
		var under := int(m.crossings[t][1])
		var under_key: Variant = UNDER.find_key(under)
		if under_key == null:
			# Written as null, which the reader refuses.
			push_error("MapJson: the crossing on [%d, %d] spans terrain %d, which isn't water, shallow water or lava" % [t.x, t.y, under])
		out.append({"tile": t, "art": str(m.crossings[t][0]), "under": under_key})
	return out


static func _villages_of(m: LegacyMap) -> Array[Block]:
	var out: Array[Block] = []
	for i in m.villages.size():
		var v: Dictionary = m.villages[i]
		var center: Vector2i = v["center"]
		var pieces := m.village_pieces(i)
		pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return MapData.row_order(a["tile"], b["tile"]))
		var written: Array[Dictionary] = []
		for p: Dictionary in pieces:
			var tile: Vector2i = p["tile"]
			written.append({"kind": str(p["kind"]), "tile": tile, "flip": bool(p["flip"]), "material": str(p["material"])})
		out.append(Block.new({
			"id": i,
			"center": center,
			"spawns": _sorted_tiles(v.get("home_spawns", [])),
			"pieces": Block.new(written),
		}))
	return out


## Each link once, the lower village id first.
static func _links_of(m: LegacyMap) -> Array[Vector2i]:
	var links: Array[Vector2i] = []
	for l in m.village_links:
		links.append(Vector2i(mini(l.x, l.y), maxi(l.x, l.y)))
	links.sort_custom(MapData.row_order)
	return links


static func _objects_of(m: LegacyMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in m.objects.size():
		# Dropped loot only exists in a running game.
		if m.objects[i].get("sack", false):
			continue
		var o := m.objects[i]
		var side := int(o.get("size", 1))
		# Format 8 anchors an object as Building.footprint does; its id is its index plus 1.
		var head := {"id": i + 1, "kind": str(o["kind"]), "tile": MapData.anchor_of(o["position"], side), "size": side}
		out.append(_object_of(o, head, int(o.get("guards", -1)) + 1))
	return out


## Object `o` as written: `head` (id, kind, where, size), then its kind's
## fields (OBJECT_FIELDS), a camp's `guards` being `guards`, the id of the
## treasure it guards.
static func _object_of(o: Dictionary, head: Dictionary, guards: int) -> Dictionary:
	var d := head.duplicate()
	match str(o["kind"]):
		TREASURE:
			d["treasure"] = str(o["treasure"])
			d["tier"] = int(o["tier"])
			var reward: Dictionary = o.get("reward", {})
			var written := {}
			for k in REWARD_KEYS:
				if not reward.has(k):
					continue
				if k in ["relic", EQUIPMENT_REWARD]:
					written[k] = str(reward[k])
				else:
					written[k] = int(reward[k])
			d["reward"] = written
		CAMP:
			d["tier"] = int(o["tier"])
			d["guards"] = guards
			var monsters: Array[String] = []
			for k: Variant in o.get("monsters", []):
				monsters.append(str(k))
			d["monsters"] = monsters
		UNLOCK:
			d["site"] = str(o["site"])
			d["unlocks"] = str(o["unlocks"])
			d["wave"] = int(o["wave"])
		LAIR:
			var front: Vector2i = o["front"]
			d["art"] = str(o["art"])
			d["front"] = front
		RUIN:
			d["building"] = str(o.get("building", "watchtower"))
		MINE:
			var front: Vector2i = o["front"]
			d["front"] = front
	return d


## Each object's slice: its centre tile's (the game's anchor); a camp's is its treasure's (it may stand
## just over the border), as the generator makes them.
static func derive_object_slices(m: LegacyMap) -> void:
	for o in m.objects:
		var at := MapData.anchor_of(o["position"], int(o.get("size", 1)))
		o["slice"] = int(m.slice_of[m.index(at)]) if m.in_bounds(at) else 0
	for o in m.objects:
		var g := int(o.get("guards", -1))
		if o["kind"] == CAMP and g >= 0 and g < m.objects.size():
			o["slice"] = m.objects[g]["slice"]


## An object's art where it follows from its fields (all but a lair's).
static func object_art(o: Dictionary) -> String:
	match str(o["kind"]):
		TREASURE: return str(o["treasure"])
		CAMP: return "camp"
		UNLOCK: return UnlockSite.dormant_art(StringName(str(o["site"])))
		RUIN: return RuinedTower.art_of(StringName(str(o.get("building", "watchtower"))))
		MINE: return "mine"
	return str(o.get("art", ""))


## What a ruin of `size` was (RUIN_BUILDINGS): the one of that footprint,
## else the first.
static func ruin_building(size: int) -> String:
	for b in RUIN_BUILDINGS:
		if BuildingData.find(StringName(b)).size == size:
			return b
	return RUIN_BUILDINGS[0]


# --- writing format 9 ------------------------------------------------------------------------

## The canonical format 9 text of `m`'s model (docs/map-model-design.md §15.1):
## its layers, villages with their buildings, objects and spawns, never a
## LegacyMap's old fields, so any MapData writes. The same map always gives the
## same bytes: keys in the order §15.1 lists them, mapping characters in order of
## first appearance, every key written, lists sorted, one row, building, object
## or spawn per line, indented by two spaces, or by nothing (`indented` false:
## inside a save). Returns "" (and an error) when a sub-layer has more values than
## mapping characters (`mapping_error`).
static func write_v9(m: MapData, indented := true) -> String:
	var too_many: Array[String] = []
	var layers := _layers_v9(m, too_many)
	if not too_many.is_empty():
		push_error("MapJson: can't write \"%s\": %s" % [map_name(m), _mapping_overflow(too_many)])
		return ""
	var doc := {
		"format": FORMAT,
		"version": VERSION_9,
		"metadata": Block.new({
			"name": map_name(m),
			"map_type": m.map_type,
			"origin": _origin_of(m),
			"description": str(m.meta.get("description", "")),
			"author": str(m.meta.get("author", "")),
		}),
		"layers": Block.new(layers),
		"villages": Block.new(_villages_v9(m)),
		"objects": Block.new(_objects_v9(m)),
		"spawns": Block.new(_spawns_v9(m)),
	}
	return _json(Block.new(doc), "", "  " if indented else "") + "\n"


## Why `m` can't be written in format 9 ("" when it can): a sub-layer's
## mapping holds one character per value, so at most PALETTE_LETTERS' count of
## different values each.
static func mapping_error(m: MapData) -> String:
	var too_many: Array[String] = []
	_layers_v9(m, too_many)
	return "" if too_many.is_empty() else _mapping_overflow(too_many)


static func _mapping_overflow(too_many: Array[String]) -> String:
	var listed := " and ".join(PackedStringArray(too_many))
	return "%s; a map file holds at most %d per sub-layer" % [listed, PALETTE_LETTERS.length()]


## The layers in file order: level and road in fixed codes, the others as
## sub-layers of a mapping and rows (`_mapped`), the slices one mapped layer.
## A sub-layer with more values than mapping characters is added to `too_many`.
static func _layers_v9(m: MapData, too_many: Array[String]) -> Dictionary:
	var none: Array = []
	return {
		"level": Block.new({"rows": Block.new(_code_rows(m, func(i: int) -> String: return LEVEL_CODES[m.levels[i]]))}),
		"ground": _sub_layers(m, "ground", {
			"kind": [m.grounds, DataTable.plain(GroundData.ids()), m.grounds],
			"variant": [m.ground_variants, none, m.grounds],
		}, too_many),
		"plants": _sub_layers(m, "plants", {
			"species": [m.plants, DataTable.plain(PlantData.ids()), m.plants],
			"stage": [m.plant_stages, DataTable.plain(PlantData.STAGES), m.plant_stages],
			"variant": [m.plant_variants, none, m.plants],
		}, too_many),
		"fluid": _sub_layers(m, "fluid", {
			"kind": [m.fluids, DataTable.plain(FluidData.ids()), m.fluids],
			"depth": [m.fluid_depths, DataTable.plain(FluidData.DEPTHS), m.fluids],
		}, too_many),
		"structure": _sub_layers(m, "structure", {
			"kind": [m.structures, DataTable.plain(StructureData.ids()), m.structures],
			"variant": [m.structure_variants, none, m.structures],
		}, too_many),
		"road": Block.new({"rows": Block.new(_code_rows(m, func(i: int) -> String: return ROAD_CODES[m.roads[i]]))}),
		"decor": _sub_layers(m, "decor", {
			"kind": [m.decorations, DataTable.plain(DecorationData.ids()), m.decorations],
			"variant": [m.decoration_variants, none, m.decorations],
		}, too_many),
		# Every tile is in a slice: none is `.`.
		"slices": _mapped(m, m.slice_of, none, PackedByteArray(), "layers.slices", too_many),
	}


## Layer `layer` as its sub-layers, each [codes, names, present] of `_mapped`.
static func _sub_layers(m: MapData, layer: String, sub_layers: Dictionary, too_many: Array[String]) -> Block:
	var out := {}
	for sub: String in sub_layers:
		var spec: Array = sub_layers[sub]
		out[sub] = _mapped(m, spec[0], spec[1], spec[2], "layers.%s.%s" % [layer, sub], too_many)
	return Block.new(out)


## A mapped (sub-)layer: {"mapping": character -> value, "rows"}. A tile's
## value is `names[codes[i]]`, or the number `codes[i]` itself where `names`
## is empty; `.` where `present[i]` is MapData.EMPTY (nowhere for an empty
## `present`). Characters go to the values in order of first appearance (row
## by row, PALETTE_LETTERS' order); more values than characters are added to
## `too_many` as `where`'s.
static func _mapped(
		m: MapData, codes: PackedByteArray, names: Array, present: PackedByteArray, where: String,
		too_many: Array[String],
) -> Block:
	var index_of := {}
	var rows := PackedStringArray()
	for y in m.size:
		var row := PackedStringArray()
		for x in m.size:
			var i := y * m.size + x
			if not present.is_empty() and present[i] == MapData.EMPTY:
				row.append(".")
				continue
			var value: Variant = codes[i] if names.is_empty() else names[codes[i]]
			if not index_of.has(value):
				index_of[value] = index_of.size()
			var k: int = index_of[value]
			# past the last character: refused below
			row.append(PALETTE_LETTERS[k] if k < PALETTE_LETTERS.length() else "?")
		rows.append("".join(row))
	if index_of.size() > PALETTE_LETTERS.length():
		too_many.append("%s uses %d different values" % [where, index_of.size()])
	var mapping := {}
	for value: Variant in index_of:
		var k: int = index_of[value]
		if k < PALETTE_LETTERS.length():
			mapping[PALETTE_LETTERS[k]] = value
	return Block.new({"mapping": mapping, "rows": Block.new(rows)})


## Each village (its index its id) with its buildings sorted by id, each
## with every key; `material` only for a kind that has materials
## (BuildingData.placed_by_map).
static func _villages_v9(m: MapData) -> Array[Block]:
	var out: Array[Block] = []
	for i in m.villages.size():
		var v := m.villages[i]
		var center: Vector2i = v["center"]
		var buildings: Array = v["buildings"].duplicate()
		buildings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
		var written: Array[Dictionary] = []
		for b: Dictionary in buildings:
			var position: Vector2i = b["position"]
			var d := {"id": int(b["id"]), "kind": str(b["kind"]), "position": position, "flip": bool(b["flip"])}
			if BuildingData.placed_by_map(StringName(str(b["kind"]))):
				d["material"] = str(b["material"])
			d["upgrade"] = int(b["upgrade"])
			d["hp"] = float(b["hp"])
			d["construction"] = float(b["construction"])
			written.append(d)
		out.append(Block.new({"id": i, "center": center, "buildings": Block.new(written)}))
	return out


## The objects sorted by id, each with its map id and top-left `position`, a
## camp's `guards` the id of its treasure (-1 when it guards none). Not a
## dropped loot sack: it exists only in a running game.
static func _objects_v9(m: MapData) -> Array[Dictionary]:
	var objects: Array[Dictionary] = []
	for o in m.objects:
		if not o.get("sack", false):
			objects.append(o)
	objects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
	var out: Array[Dictionary] = []
	for o in objects:
		var position: Vector2i = o["position"]
		var head := {"id": int(o["id"]), "kind": str(o["kind"]), "position": position, "size": int(o.get("size", 1))}
		var g := int(o.get("guards", -1))
		var guards := -1 if g == -1 else int(m.objects[g]["id"])
		out.append(_object_of(o, head, guards))
	return out


## The spawns by position (row, then column). Two kinds of spawn on one tile
## go by kind, only so that the order is total and the bytes the same.
static func _spawns_v9(m: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in m.spawns:
		var position: Vector2i = s["position"]
		out.append({"kind": str(s["kind"]), "position": position})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["position"] != b["position"]:
			return MapData.row_order(a["position"], b["position"])
		return str(a["kind"]) < str(b["kind"])
	)
	return out


# --- reading ---------------------------------------------------------------------------------

## `text` without a leading UTF-8 byte order mark. (By its code: in an exported
## game a "\uFEFF" literal comes out empty, and every text "begins with" it.)
static func without_bom(text: String) -> String:
	return text.substr(1) if not text.is_empty() and text.unicode_at(0) == 0xFEFF else text


## Reads a map file's text. Returns {"map": LegacyMap, "errors": []} or, when the
## file breaks the format, {"map": null, "errors": [every problem, with where]}.
static func read(text: String) -> Dictionary:
	var r := Reader.new()
	var m := r.run(text)
	return {"map": m if r.errors.is_empty() else null, "errors": r.errors}


## A Dictionary, Array or PackedStringArray that `write` lays out one entry
## per line; a container not wrapped in a Block goes on one line.
class Block:
	var value: Variant

	func _init(entries: Variant) -> void:
		value = entries


## Reads one file's text (`read`): every value it takes from the JSON is a
## Variant until checked, and a helper that checks one returns it, or null
## after recording the error.
class Reader:
	var errors: Array[String] = []
	var size := 0
	## The file's format_version, for reading what older formats wrote.
	var format_version := 0

	func err(where: String, what: String) -> void:
		if errors.size() < 200:
			errors.append("%s: %s" % [where, what] if where != "" else what)

	func run(text: String) -> LegacyMap:
		text = MapJson.without_bom(text)
		var json := JSON.new()
		if json.parse(text) != OK:
			err("", "not valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()])
			return null
		if not (json.data is Dictionary):
			err("", "the file must hold a JSON object")
			return null
		var d: Dictionary = json.data
		_keys(d, TOP_KEYS, TOP_REQUIRED, "")
		var fmt: Variant = d.get("format")
		if not (fmt is String and fmt == FORMAT):
			err("format", "must be \"%s\"" % FORMAT)
			return null
		var version: Variant = whole(d.get("format_version"), "format_version")
		if version == null:
			return null
		if version > VERSION:
			err("format_version", "%d is newer than this game knows (%d): update the game" % [version, VERSION])
			return null
		if version < 1:
			err("format_version", "must be at least 1")
			return null
		format_version = version
		var sz: Variant = whole(d.get("size"), "size")
		if sz == null:
			return null
		if not Config.MAP_SIZES.has(sz):
			err("size", "must be one of %s" % str(Config.MAP_SIZES))
			return null
		size = sz
		var m := LegacyMap.new(size)
		var meta := {
			"name": text_field(d, "name", 1, Config.EDITOR_NAME_MAX, ""),
			"author": text_field(d, "author", 0, Config.EDITOR_AUTHOR_MAX, ""),
			"description": text_field(d, "description", 0, Config.EDITOR_DESCRIPTION_MAX, ""),
		}
		var mt: Variant = text_field(d, "map_type", 1, Config.EDITOR_MAP_TYPE_MAX, "temperate")
		if mt != null and RegEx.create_from_string("^[A-Za-z0-9 _\\-]+$").search(mt) == null:
			err("map_type", "only letters, digits, spaces, _ and - please")
		m.map_type = str(mt) if mt != null else "temperate"
		meta["origin"] = _origin(d.get("origin", {}))
		m.seed_value = int(meta["origin"]["generator_seed"]) if meta["origin"]["generator_seed"] != null else 0
		m.meta = meta
		if d.has("legend") and not (d["legend"] is Dictionary):
			err("legend", "must be an object")
		_layers(d.get("layers"), m)
		_crossings(d.get("crossings", []), m)
		var vol := tile_list(d.get("volcanoes", []), "volcanoes")
		m.volcanoes.assign(vol)
		m.water_spawns.assign(tile_list(d.get("water_spawns", []), "water_spawns"))  # (format 2; none in a format 1 file)
		_villages(d.get("villages"), m)
		_links(d.get("village_links", []), m)
		_objects(d.get("objects"), m)
		if not errors.is_empty():
			return null
		m.derive()
		MapJson.derive_object_slices(m)
		m.fill()
		return m

	# - basic values -

	func _keys(d: Dictionary, allowed: Array, required: Array, where: String) -> void:
		for k: Variant in d:
			if not allowed.has(k):
				err(_at(where, str(k)), "unknown key")
		for k: String in required:
			if not d.has(k):
				err(_at(where, k), "missing")

	func _at(where: String, key: String) -> String:
		return key if where == "" else "%s.%s" % [where, key]

	## A whole number (written as 37 or 37.0) below `limit`, else null (and an
	## error). JSON numbers come in as floats: exact up to SEED_LIMIT.
	func whole(v: Variant, where: String, limit := 1e9) -> Variant:
		if v is int:
			return v
		if v is float and is_finite(v) and v == floorf(v) and absf(v) < limit:
			return int(v)
		err(where, "must be a whole number")
		return null

	## The text at `key` (`default` when missing), else null (and an error).
	func text_field(d: Dictionary, key: String, lo: int, hi: int, default: String) -> Variant:
		if not d.has(key):
			return default
		var v: Variant = d[key]
		if not (v is String):
			err(key, "must be text")
			return null
		var s: String = v
		if key == "name":
			s = s.strip_edges()
		if s.length() < lo or s.length() > hi:
			err(key, "must be %d to %d characters long" % [lo, hi])
			return null
		return s

	## A tile [x, y] on the map, else null (and an error).
	func tile(v: Variant, where: String) -> Variant:
		if not (v is Array) or (v as Array).size() != 2:
			err(where, "must be a tile [x, y]")
			return null
		var x: Variant = whole(v[0], where + "[0]")
		var y: Variant = whole(v[1], where + "[1]")
		if x == null or y == null:
			return null
		var t := Vector2i(int(x), int(y))
		if t.x < 0 or t.y < 0 or t.x >= size or t.y >= size:
			err(where, "[%d, %d] is outside the map (0 to %d)" % [t.x, t.y, size - 1])
			return null
		return t

	func tile_list(v: Variant, where: String) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		if not (v is Array):
			err(where, "must be a list")
			return out
		for i in (v as Array).size():
			var t: Variant = tile(v[i], "%s[%d]" % [where, i])
			if t != null:
				if out.has(t):
					err("%s[%d]" % [where, i], "[%d, %d] is listed twice" % [t.x, t.y])
				else:
					out.append(t)
		out.sort_custom(MapData.row_order)
		return out

	func _origin(v: Variant) -> Dictionary:
		var o := {"generator_seed": null, "edited": false, "game_version": ""}
		if not (v is Dictionary):
			err("origin", "must be an object")
			return o
		_keys(v, ORIGIN_KEYS, [], "origin")
		if v.get("generator_seed") != null:
			o["generator_seed"] = whole(v["generator_seed"], "origin.generator_seed", SEED_LIMIT)
		if v.has("edited"):
			if v["edited"] is bool:
				o["edited"] = v["edited"]
			else:
				err("origin.edited", "must be true or false")
		if v.has("game_version"):
			if v["game_version"] is String and (v["game_version"] as String).length() <= 40:
				o["game_version"] = v["game_version"]
			else:
				err("origin.game_version", "must be text of at most 40 characters")
		return o

	# - layers -

	func _layers(v: Variant, m: LegacyMap) -> void:
		if not (v is Dictionary):
			err("layers", "must be an object")
			return
		_keys(v, LAYER_KEYS, LAYER_REQUIRED, "layers")
		var terrain := code_rows(v.get("terrain"), "layers.terrain", TERRAIN_CODES)
		if not terrain.is_empty():
			m.terrain = terrain
		var zones := code_rows(v.get("zone"), "layers.zone", ZONE_CODES)
		if not zones.is_empty():
			m.zones = zones
		var slices := code_rows(v.get("slice"), "layers.slice", "01234567")
		if not slices.is_empty():
			m.slice_of = slices
		if v.has("beach"):
			var beach := code_rows(v["beach"], "layers.beach", ".b")
			for i in beach.size():
				if beach[i] == 1:
					m.beaches[Vector2i(i % size, i / size)] = true
		m.props = palette_layer(v.get("props"), "layers.props")
		if v.has("decor"):
			m.decor = palette_layer(v["decor"], "layers.decor")

	## A layer of `size` rows of `size` characters, each one of `codes`: the
	## code indices, row by row (empty after an error).
	func code_rows(v: Variant, where: String, codes: String) -> PackedByteArray:
		var out := PackedByteArray()
		if v == null:
			return out
		if not (v is Array):
			err(where, "must be a list of %d rows" % size)
			return out
		var rows: Array = v
		if rows.size() != size:
			err(where, "has %d rows, needs %d" % [rows.size(), size])
			return out
		out.resize(size * size)
		var ok := true
		for y in size:
			var row: Variant = rows[y]
			if not (row is String):
				err("%s row %d" % [where, y], "must be text")
				ok = false
				continue
			var s: String = row
			if s.length() != size:
				err("%s row %d" % [where, y], "has %d characters, needs %d" % [s.length(), size])
				ok = false
				continue
			for x in size:
				var c := codes.find(s[x])
				if c < 0:
					err("%s row %d, column %d" % [where, y, x], "unknown code \"%s\"" % s[x])
					ok = false
					if errors.size() >= 200:
						return PackedByteArray()
					continue
				out[y * size + x] = c
		return out if ok else PackedByteArray()

	## {"palette": {letter: art}, "rows": [...]} -> tile -> art.
	func palette_layer(v: Variant, where: String) -> Dictionary:
		var out := {}
		if v == null:
			return out
		if not (v is Dictionary):
			err(where, "must be an object with \"palette\" and \"rows\"")
			return out
		_keys(v, ["palette", "rows"], ["palette", "rows"], where)
		var pal := {}
		var pv: Variant = v.get("palette", {})
		if not (pv is Dictionary):
			err(where + ".palette", "must be an object")
			return out
		for letter: Variant in pv:
			if not (letter is String) or (letter as String).length() != 1 or PALETTE_LETTERS.find(letter) < 0:
				err("%s.palette" % where, "\"%s\" is not a palette letter (a-z, A-Z, 0-9)" % str(letter))
				continue
			var art: Variant = pv[letter]
			if not (art is String) or not ArtManifest.SPRITES.has(art):
				err("%s.palette.%s" % [where, letter], "unknown art \"%s\"" % str(art))
				continue
			pal[letter] = art
		var rows: Variant = v.get("rows")
		if not (rows is Array) or (rows as Array).size() != size:
			err(where + ".rows", "must be a list of %d rows" % size)
			return out
		for y in size:
			var row: Variant = rows[y]
			if not (row is String) or (row as String).length() != size:
				err("%s.rows row %d" % [where, y], "must be text of %d characters" % size)
				continue
			var s: String = row
			for x in size:
				if s[x] == ".":
					continue
				if not pal.has(s[x]):
					err("%s.rows row %d, column %d" % [where, y, x], "letter \"%s\" isn't in the palette" % s[x])
					if errors.size() >= 200:
						return out
					continue
				out[Vector2i(x, y)] = pal[s[x]]
		return out

	# - crossings, villages, objects -

	func _crossings(v: Variant, m: LegacyMap) -> void:
		if not (v is Array):
			err("crossings", "must be a list")
			return
		for i in (v as Array).size():
			var where := "crossings[%d]" % i
			var c: Variant = v[i]
			if not (c is Dictionary):
				err(where, "must be an object")
				continue
			_keys(c, ["tile", "art", "under"], ["tile", "art", "under"], where)
			var t: Variant = tile(c.get("tile"), where + ".tile")
			var art: Variant = c.get("art")
			if not (art is String) or not ArtManifest.SPRITES.has(art):
				err(where + ".art", "unknown art \"%s\"" % str(art))
				continue
			if not UNDER.has(c.get("under")):
				err(where + ".under", "must be \"water\", \"shallow\" or \"lava\"")
				continue
			if t == null:
				continue
			if m.crossings.has(t):
				err(where, "a second crossing on [%d, %d]" % [t.x, t.y])
				continue
			if not m.terrain.is_empty() and m.get_terrain(t) != LegacyMap.Terrain.ROAD:
				err(where, "[%d, %d] isn't road in layers.terrain" % [t.x, t.y])
				continue
			m.crossings[t] = [art, int(UNDER[c["under"]])]

	func _villages(v: Variant, m: LegacyMap) -> void:
		if not (v is Array):
			err("villages", "must be a list")
			return
		var list: Array = v
		var slots := int(Config.MAP_SIZE_SLOTS.get(size, 8))
		if list.size() > slots:
			err("villages", "%d villages, but a %dx%d map holds at most %d" % [list.size(), size, size, slots])
			return
		var by_id := {}
		var used := {}
		for i in list.size():
			var where := "villages[%d]" % i
			var d: Variant = list[i]
			if not (d is Dictionary):
				err(where, "must be an object")
				continue
			_keys(d, ["id", "center", "spawns", "pieces"], ["id", "center", "pieces"], where)
			var id: Variant = whole(d.get("id"), where + ".id")
			if id == null:
				continue
			if id < 0 or id >= list.size():
				err(where + ".id", "ids must be 0 to %d" % (list.size() - 1))
				continue
			if by_id.has(id):
				err(where + ".id", "id %d is used twice" % id)
				continue
			var center: Variant = tile(d.get("center"), where + ".center")
			var spawns := tile_list(d.get("spawns", []), where + ".spawns")
			var pieces: Array[Dictionary] = []
			var pv: Variant = d.get("pieces")
			if not (pv is Array):
				err(where + ".pieces", "must be a list")
				continue
			for j in (pv as Array).size():
				var pw := "%s.pieces[%d]" % [where, j]
				var p: Variant = pv[j]
				if not (p is Dictionary):
					err(pw, "must be an object")
					continue
				_keys(p, ["kind", "tile", "flip", "material"], ["kind", "tile"], pw)
				if not PIECE_KINDS.has(p.get("kind")):
					err(pw + ".kind", "must be one of %s" % ", ".join(PIECE_KINDS))
					continue
				var t: Variant = tile(p.get("tile"), pw + ".tile")
				var flip: Variant = p.get("flip", false)
				if not (flip is bool):
					err(pw + ".flip", "must be true or false")
					continue
				# None given (format 4): the map type's, as the generator would.
				var mat: Variant = p.get("material", MapTypeData.material_for(m.map_type))
				if not (mat is String and PieceMaterialData.exists(StringName(mat))):
					err(pw + ".material", "must be one of %s" % ", ".join(PieceMaterialData.keys()))
					continue
				if t == null:
					continue
				var clash := MapData.piece_footprint({"kind": p["kind"], "tile": t}).filter(func(q: Vector2i) -> bool: return used.has(q))
				if not clash.is_empty():
					err(pw, "a second village piece on [%d, %d]" % [clash[0].x, clash[0].y])
					continue
				for q in MapData.piece_footprint({"kind": p["kind"], "tile": t}):
					used[q] = true
				pieces.append({"kind": p["kind"], "tile": t, "flip": flip, "material": mat})
			if center == null:
				continue
			pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return MapData.row_order(a["tile"], b["tile"]))
			by_id[id] = {"center": center, "home_spawns": spawns, "pieces": pieces}
		if not errors.is_empty():
			return
		for id in list.size():
			var e: Dictionary = by_id[id]
			m.villages.append({"center": e["center"], "home_spawns": e["home_spawns"]})
			for p in e["pieces"]:
				p["owner"] = id
				m.village_layout.append(p)

	func _links(v: Variant, m: LegacyMap) -> void:
		if not (v is Array):
			err("village_links", "must be a list")
			return
		var seen := {}
		for i in (v as Array).size():
			var where := "village_links[%d]" % i
			var l: Variant = v[i]
			if not (l is Array) or (l as Array).size() != 2:
				err(where, "must be a pair of village ids [a, b]")
				continue
			var a: Variant = whole(l[0], where + "[0]")
			var b: Variant = whole(l[1], where + "[1]")
			if a == null or b == null:
				continue
			if a == b or a < 0 or b < 0 or a >= m.villages.size() or b >= m.villages.size():
				err(where, "must name two different villages (0 to %d)" % (m.villages.size() - 1))
				continue
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not seen.has(key):
				seen[key] = true
				m.village_links.append(key)
		m.village_links.sort_custom(MapData.row_order)

	func _objects(v: Variant, m: LegacyMap) -> void:
		if not (v is Array):
			err("objects", "must be a list")
			return
		var by_id := {}
		for i in (v as Array).size():
			var where := "objects[%d]" % i
			var o: Variant = v[i]
			if not (o is Dictionary):
				err(where, "must be an object")
				continue
			var kind: Variant = o.get("kind")
			if not OBJECT_KINDS.has(kind):
				err(where + ".kind", "must be one of %s" % ", ".join(OBJECT_KINDS))
				continue
			var spec: Dictionary = OBJECT_FIELDS[kind]
			var allowed: Array = ["id", "kind", "tile", "size"] + spec["fields"]
			_keys(o, allowed, ["id", "kind", "tile"] + spec["required"], where)
			var id: Variant = whole(o.get("id"), where + ".id")
			if id == null:
				continue
			if id < 1:
				err(where + ".id", "must be 1 or more")
				continue
			if by_id.has(id):
				err(where + ".id", "id %d is used twice" % id)
				continue
			var t: Variant = tile(o.get("tile"), where + ".tile")
			var sz: Variant = whole(o.get("size", 1), where + ".size")
			if sz != null and (sz < 1 or sz > 3):
				err(where + ".size", "must be 1 to 3")
				sz = null
			if t == null or sz == null:
				continue
			# Format 8's tile is the game's anchor (Building.footprint); in memory the top-left tile.
			var d := {"kind": kind, "position": MapData.top_left_of(t, sz), "size": sz}
			if _object_fields(o, d, where, m.map_type):
				by_id[id] = d
		if not errors.is_empty():
			return
		var ids: Array = by_id.keys()
		ids.sort()
		var index_of := {}
		for k in ids.size():
			index_of[ids[k]] = k
		for id in ids:
			m.objects.append(by_id[id])
		# Camps name their treasure by id; in memory both point at each other by index.
		for o in m.objects:
			if o["kind"] == TREASURE:
				o["guard"] = -1
		for k in m.objects.size():
			var o := m.objects[k]
			if o["kind"] != CAMP:
				continue
			var gid: int = o["guards"]
			if not index_of.has(gid) or m.objects[index_of[gid]]["kind"] != TREASURE:
				err("objects (id %d).guards" % ids[k], "%d isn't the id of a treasure" % gid)
				continue
			var tr := m.objects[index_of[gid]]
			if tr["guard"] != -1:
				err("objects (id %d).guards" % ids[k], "treasure %d is guarded by two camps" % gid)
				continue
			o["guards"] = index_of[gid]
			tr["guard"] = k

	## The kind's own fields of object `o` into `d` (with the art), on a map of
	## type `map_type` (a camp's default monsters); false on an error.
	func _object_fields(o: Dictionary, d: Dictionary, where: String, map_type: String) -> bool:
		var n := errors.size()
		match str(d["kind"]):
			TREASURE:
				var kind: Variant = o.get("treasure")
				if not (kind is String and TreasureData.exists(StringName(kind))):
					err(where + ".treasure", "unknown treasure \"%s\"" % str(kind))
				d["treasure"] = kind
				d["tier"] = _tier(o.get("tier"), where + ".tier")
				d["reward"] = _reward(o.get("reward", {}), where + ".reward")
			CAMP:
				d["tier"] = _tier(o.get("tier"), where + ".tier")
				d["guards"] = whole(o.get("guards"), where + ".guards")
				var tier: int = d["tier"] if d["tier"] != null else 1
				var mons: Variant = o.get("monsters", MapTypeData.camp_roster(map_type, tier))
				var list: Array = []
				if not (mons is Array):
					err(where + ".monsters", "must be a list of enemy kinds")
				else:
					for k: Variant in mons:
						if not (k is String and EnemyData.exists(StringName(k))):
							err(where + ".monsters", "unknown enemy \"%s\"" % str(k))
						list.append(k)
				d["monsters"] = list
			UNLOCK:
				var site: Variant = o.get("site")
				if not (site is String) or not UnlockSiteData.exists(StringName(site)):
					err(where + ".site", "unknown site \"%s\"" % str(site))
					return false
				var sd := UnlockSiteData.find(StringName(site))
				var unlocks: Variant = o.get("unlocks", String(sd.unlocks))
				if not (unlocks is String) or not (MilitaryData.exists(StringName(unlocks)) or CivilianData.exists(StringName(unlocks))):
					err(where + ".unlocks", "unknown unit \"%s\"" % str(unlocks))
				d["site"] = site
				d["unlocks"] = unlocks
				var wave: Variant = whole(o.get("wave", sd.wave), where + ".wave")
				if wave != null and wave < 1:
					err(where + ".wave", "must be 1 or more")
				d["wave"] = wave
			LAIR:
				var art: Variant = o.get("art")
				if not (art is String) or not (art as String).begins_with("lair_") or not ArtManifest.SPRITES.has(art):
					err(where + ".art", "unknown lair art \"%s\"" % str(art))
				d["art"] = art
				d["front"] = tile(o.get("front"), where + ".front")
			MINE:
				d["front"] = tile(o.get("front"), where + ".front")
			RUIN:
				var bk: Variant = o.get("building", "watchtower")
				if format_version < 8 and bk is String and bk == OLD_RUIN_TOWER:
					bk = "watchtower"
				if not RUIN_BUILDINGS.has(bk):
					err(where + ".building", "must be one of %s" % ", ".join(RUIN_BUILDINGS))
				d["building"] = bk
		if errors.size() > n:
			return false
		if not d.has("art"):
			d["art"] = MapJson.object_art(d)
		return true

	## A tier 1 to 3, else null (and an error).
	func _tier(v: Variant, where: String) -> Variant:
		var t: Variant = whole(v, where)
		if t != null and (t < 1 or t > 3):
			err(where, "must be 1 to 3")
			return null
		return t

	func _reward(v: Variant, where: String) -> Dictionary:
		var out := {}
		if not (v is Dictionary):
			err(where, "must be an object")
			return out
		_keys(v, REWARD_KEYS, [], where)
		for k: Variant in v:
			if not REWARD_KEYS.has(k):
				continue
			if k == "relic":
				if not Relics.is_relic(str(v[k])):
					err(where + ".relic", "unknown relic \"%s\"" % str(v[k]))
				out[k] = v[k]
			elif k == EQUIPMENT_REWARD:
				if not ItemData.ordinary(str(v[k])):
					err(where + ".equipment", "unknown item \"%s\"" % str(v[k]))
				out[k] = v[k]
			else:
				var n: Variant = whole(v[k], "%s.%s" % [where, k])
				if n != null and n < 0:
					err("%s.%s" % [where, k], "must be 0 or more")
				out[k] = n
		return out
