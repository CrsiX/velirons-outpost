class_name MapJson
extends RefCounted
## Maps as JSON files (docs/map-editor-design.md §6): `write` gives the
## canonical text (2-space indent, keys in a fixed order, sorted lists, one
## object per line), so the same map always gives the same bytes; `read` takes
## any valid JSON of the format (minified, keys in any order, whole floats,
## missing optional keys, a BOM, CRLF) and refuses anything else with a list
## of every problem and where it is. Both are format 8, on a LegacyMap's old
## fields. `write_v9` writes format 9 (docs/map-model-design.md §15.1) from any
## MapData's model, canonical in the same way (minified inside a save), and
## `read_v9` reads it into a plain MapData as tolerantly and as strictly, its
## model rules checked by MapModelChecks.

const FORMAT := "velirons-outpost-map"
const VERSION := 8
## One character per tile; the index is the LegacyMap.Terrain value.
const TERRAIN_CODES := ".RFDMWSL"
## One character per tile; the index is the zone's (ZoneData.index_of, its order).
const ZONE_CODES := "mophswac"
const PALETTE_LETTERS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
## Format 9, the map model's (docs/map-model-design.md §15.1), written by
## write_v9 and read by read_v9 (no caller yet: docs/TODO-map-model-plan.md 3c).
const VERSION_9 := 9
## Format 9's level codes, one character per tile; the index is the level
## plus MapData.LEVEL_OFFSET (chasm to mountain).
const LEVEL_CODES := "_-.+^"
## Format 9's road codes; the index is MapData.roads' value (none, road).
const ROAD_CODES := ".R"
## The longest texts a map file holds: part of the map format
## (docs/map-model-design.md §15.1), never tunables. A map type has no length
## of its own: it must name a known one.
const NAME_MAX := 64
const AUTHOR_MAX := 64
const DESCRIPTION_MAX := 1024
const GAME_VERSION_MAX := 64
## Format 9's top-level keys in file order, and those a file may leave out.
const TOP_KEYS_9: Array[String] = ["format", "version", "metadata", "layers", "villages", "objects", "spawns"]
const TOP_OPTIONAL_9: Array[String] = ["objects", "spawns"]
## Format 9's metadata keys in file order, and those a file may leave out.
const METADATA_KEYS: Array[String] = ["name", "map_type", "origin", "description", "author"]
const METADATA_OPTIONAL: Array[String] = ["origin", "description", "author"]
## Format 9's layers in file order, and those a file may leave out (empty).
const LAYERS_9: Array[String] = ["level", "ground", "plants", "fluid", "structure", "road", "decor", "slices"]
const LAYERS_OPTIONAL_9: Array[String] = ["structure", "decor"]
## Format 9's fixed-code layers: [the MapData layer, its codes].
const FIXED_LAYERS := {"level": ["levels", LEVEL_CODES], "road": ["roads", ROAD_CODES]}
## Format 9's layers split into sub-layers, each in file order with the
## MapData layer it holds; the first is the layer's kind, which says where the
## others have a value (sub_values says what they map to).
const SUB_LAYERS := {
	"ground": {"kind": "grounds", "variant": "ground_variants"},
	"plants": {"species": "plants", "stage": "plant_stages", "variant": "plant_variants"},
	"fluid": {"kind": "fluids", "depth": "fluid_depths"},
	"structure": {"kind": "structures", "variant": "structure_variants"},
	"decor": {"kind": "decorations", "variant": "decoration_variants"},
}
## The table each sub-layered layer's kinds are the ids of (a kind's table
## index is its value in MapData; its `variants()` its number of variants).
const KIND_TABLES := {
	"ground": preload("res://scripts/world/ground_data.gd"),
	"plants": preload("res://scripts/world/plant_data.gd"),
	"fluid": preload("res://scripts/world/fluid_data.gd"),
	"structure": preload("res://scripts/world/structure_data.gd"),
	"decor": preload("res://scripts/world/decoration_data.gd"),
}
## Sub-layers by what they hold: a tree stage, a depth, a variant (a whole
## number; a file may leave it out: 0 where the kind is set).
const STAGE := "stage"
const DEPTH := "depth"
const VARIANT := "variant"
## A format 9 building's keys, and those a file may leave out with their
## default; `material` is there exactly for a kind that has materials
## (BuildingData.placed_by_map).
const BUILDING_KEYS: Array[String] = ["id", "kind", "position", "flip", "material", "upgrade", "hp", "construction"]
const BUILDING_DEFAULTS := {"flip": false, "upgrade": 1, "hp": 1.0, "construction": 1.0}
## Format 9's layers whose kind every tile has: never `.`.
const ALWAYS_SET: Array[String] = ["ground"]
## A format 9 map is at least this many tiles wide (§15.1).
const MIN_SIZE_9 := 10
const SPAWN_KINDS: Array[String] = [MapData.SPAWN_LAND, MapData.SPAWN_WATER, MapData.SPAWN_CHASM]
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
## The object kinds that are one tile wide in format 9 (its `size` 1).
const ONE_TILE_KINDS: Array[String] = [CAMP, UNLOCK, MINE]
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
	LAIR: {"fields": ["theme", "front"], "required": ["theme", "front"]},
	MINE: {"fields": ["front"], "required": ["front"]},
}
## Format 8's lair names its art (LairThemeData.art_of of its theme and size)
## instead of its theme.
const OLD_LAIR_FIELDS := {"fields": ["art", "front"], "required": ["art", "front"]}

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
## anything else on one line (`_inline`). With an empty `step` all of it on one
## line without any whitespace (minified, `_inline`'s compact form).
static func _json(value: Variant, indent: String, step := "  ") -> String:
	if step == "":
		return _inline(value, true)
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


## `value` as JSON text on one line, a space after each comma and colon (none
## when `compact`); a Block as its entries; a tile (Vector2i) as [x, y]; a
## float whole as `1`, else in its shortest form that reads back the same
## (`0.4`). Keys keep the dictionary's order. A value of any other type than
## these and text, a whole number, true / false and null is a bug in the
## caller: an engine error, and written as null (which the reader refuses where
## a value is required).
static func _inline(value: Variant, compact := false) -> String:
	if value is Block:
		return _inline((value as Block).value, compact)
	var comma := "," if compact else ", "
	var colon := ":" if compact else ": "
	var parts := PackedStringArray()
	if value is Dictionary:
		var d: Dictionary = value
		for key: String in d:
			parts.append(_q(key) + colon + _inline(d[key], compact))
		return "{%s}" % comma.join(parts)
	if value is Array or value is PackedStringArray:
		for entry: Variant in value:
			parts.append(_inline(entry, compact))
		return "[%s]" % comma.join(parts)
	if value is Vector2i:
		var t: Vector2i = value
		return "[%d%s%d]" % [t.x, comma, t.y]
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
		out.append(_object_of(o, head, int(o.get("guards", -1)) + 1, false))
	return out


## Object `o` as written: `head` (id, kind, where, size), then its kind's
## fields (OBJECT_FIELDS), a camp's `guards` being `guards`, the id of the
## treasure it guards (format 9: null for none). A lair is written with its
## theme in format 9 (`v9`), with its theme's art at its size in format 8.
static func _object_of(o: Dictionary, head: Dictionary, guards: Variant, v9: bool) -> Dictionary:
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
			var theme := str(o["theme"])
			if v9:
				d["theme"] = theme
			else:
				d["art"] = LairThemeData.art_of(StringName(theme), int(o["size"]))
			d["front"] = front
		RUIN:
			d["building"] = str(o.get("building", "watchtower"))
		MINE:
			var front: Vector2i = o["front"]
			d["front"] = front
	return d


## Each object's slice: its centre tile's (the game's anchor); a camp's is its treasure's (it may stand
## just over the border), as the generator makes them.
static func derive_object_slices(m: MapData) -> void:
	for o in m.objects:
		var at := MapData.anchor_of(o["position"], int(o.get("size", 1)))
		o["slice"] = int(m.slice_of[m.index(at)]) if m.in_bounds(at) else 0
	for o in m.objects:
		var g := int(o.get("guards", -1))
		if o["kind"] == CAMP and g >= 0 and g < m.objects.size():
			o["slice"] = m.objects[g]["slice"]


## An object's art, from its fields. Every kind but a lair keeps it as its
## `art` too; a lair's is its theme's at its size (LairThemeData.art_of).
static func object_art(o: Dictionary) -> String:
	match str(o["kind"]):
		TREASURE: return str(o["treasure"])
		CAMP: return "camp"
		UNLOCK: return UnlockSite.dormant_art(StringName(str(o["site"])))
		RUIN: return RuinedTower.art_of(StringName(str(o.get("building", "watchtower"))))
		MINE: return "mine"
		LAIR: return LairThemeData.art_of(StringName(str(o["theme"])), int(o["size"]))
	return ""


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
## or spawn per line, indented by two spaces and ending in a newline; with
## `indented` false (inside a save) the same JSON minified: one line without
## any whitespace. Returns "" (and an error) when a sub-layer has more values
## than mapping characters (`mapping_error`).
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
	if not indented:
		return _json(Block.new(doc), "", "")
	return _json(Block.new(doc), "") + "\n"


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


## The layers in file order (LAYERS_9): level and road in fixed codes
## (FIXED_LAYERS), the others as sub-layers (SUB_LAYERS) of a mapping and rows
## (`_mapped`), the slices one mapped layer. A sub-layer with more values than
## mapping characters is added to `too_many`.
static func _layers_v9(m: MapData, too_many: Array[String]) -> Dictionary:
	var out := {}
	for layer in LAYERS_9:
		if FIXED_LAYERS.has(layer):
			var codes: PackedByteArray = m.get(FIXED_LAYERS[layer][0])
			var letters: String = FIXED_LAYERS[layer][1]
			var rows := _code_rows(m, func(i: int) -> String: return letters[codes[i]])
			out[layer] = Block.new({"rows": Block.new(rows)})
		elif SUB_LAYERS.has(layer):
			var subs: Dictionary = SUB_LAYERS[layer]
			var kinds: PackedByteArray = m.get(subs.values()[0])
			var written := {}
			for sub: String in subs:
				var own: PackedByteArray = m.get(subs[sub])
				# A stage is `.` where it is empty (a low plant), the others where the kind is.
				var present := own if sub == STAGE else kinds
				var where := "layers.%s.%s" % [layer, sub]
				written[sub] = _mapped(m, own, sub_values(layer, sub), present, where, too_many)
			out[layer] = Block.new(written)
		else:
			# Every tile is in a slice: none is `.`.
			out[layer] = _mapped(m, m.slice_of, [], PackedByteArray(), "layers.slices", too_many)
	return out


## The words sub-layer `sub` of format 9's layer `layer` (SUB_LAYERS) maps its
## characters to, in the order of the values MapData holds (a kind's table
## ids, the tree stages, the depths); empty for a sub-layer of whole numbers
## (a variant).
static func sub_values(layer: String, sub: String) -> Array:
	if sub == STAGE:
		return DataTable.plain(PlantData.STAGES)
	if sub == DEPTH:
		return DataTable.plain(FluidData.DEPTHS)
	if sub == VARIANT:
		return []
	return DataTable.plain(KIND_TABLES[layer].ids())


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
		buildings.sort_custom(_id_before)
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
## camp's `guards` the id of its treasure (null when it guards none). Not a
## dropped loot sack: it exists only in a running game.
static func _objects_v9(m: MapData) -> Array[Dictionary]:
	var objects: Array[Dictionary] = []
	for o in m.objects:
		if not o.get("sack", false):
			objects.append(o)
	objects.sort_custom(_id_before)
	var out: Array[Dictionary] = []
	for o in objects:
		var position: Vector2i = o["position"]
		var head := {"id": int(o["id"]), "kind": str(o["kind"]), "position": position, "size": int(o.get("size", 1))}
		var g := int(o.get("guards", -1))
		var guards: Variant = null if g == -1 else int(m.objects[g]["id"])
		out.append(_object_of(o, head, guards, true))
	return out


## The spawns by position (row, then column). Two kinds of spawn on one tile
## go by kind, only so that the order is total and the bytes the same.
static func _spawns_v9(m: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in m.spawns:
		var position: Vector2i = s["position"]
		out.append({"kind": str(s["kind"]), "position": position})
	out.sort_custom(_spawn_before)
	return out


## Spawn `a` comes before `b` in a format 9 file: by position (row, then
## column), two kinds on one tile by kind.
static func _spawn_before(a: Dictionary, b: Dictionary) -> bool:
	if a["position"] != b["position"]:
		return MapData.row_order(a["position"], b["position"])
	return str(a["kind"]) < str(b["kind"])


## Entry `a` (a building, an object) has a lower id than `b`.
static func _id_before(a: Dictionary, b: Dictionary) -> bool:
	return int(a["id"]) < int(b["id"])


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


## Reads a format 9 map file's text (docs/map-model-design.md §15.1) into a
## plain MapData (never a LegacyMap): its layers (a variant too high for its
## kind wrapped round), villages with their buildings, objects (top-left
## `position`, a camp's `guards` its treasure's index, -1 for none) and
## spawns, with what follows from them (crossings, the villages' rects, gates
## and slices, the objects' slices). Returns {"map": MapData, "errors": []} or
## {"map": null, "errors": [every problem, with where]}: first the format's own
## rules; a file that keeps them is then refused on every rule of the map
## model it breaks (MapModelChecks, each problem with its tile) but those only
## reported for now (MapModelChecks.REPORTED_ONLY: object placement).
static func read_v9(text: String) -> Dictionary:
	var r := Reader.new()
	var m := r.run_v9(text)
	return {"map": m if r.errors.is_empty() else null, "errors": r.errors}


## A Dictionary, Array or PackedStringArray that `write` lays out one entry
## per line; a container not wrapped in a Block goes on one line.
class Block:
	var value: Variant

	func _init(entries: Variant) -> void:
		value = entries


## Reads one file's text (`read`, `read_v9`): every value it takes from the
## JSON is a Variant until checked, and a helper that checks one returns it, or
## null after recording the error.
class Reader:
	var errors: Array[String] = []
	var size := 0
	## The file's format_version, for reading what older formats wrote.
	var format_version := 0

	func err(where: String, what: String) -> void:
		if errors.size() < 200:
			errors.append("%s: %s" % [where, what] if where != "" else what)

	func run(text: String) -> LegacyMap:
		var d := _document(text, "format_version", 1, VERSION)
		if d.is_empty():
			return null
		_keys(d, TOP_KEYS, TOP_REQUIRED, "")
		var sz: Variant = whole(d.get("size"), "size")
		if sz == null:
			return null
		if not Config.MAP_SIZES.has(sz):
			err("size", "must be one of %s" % str(Config.MAP_SIZES))
			return null
		size = sz
		var m := LegacyMap.new(size)
		var meta := {
			"name": text_field(d, "name", 1, NAME_MAX, ""),
			"author": text_field(d, "author", 0, AUTHOR_MAX, ""),
			"description": text_field(d, "description", 0, DESCRIPTION_MAX, ""),
		}
		var mt: Variant = d.get("map_type", "temperate")
		if mt is String and MapTypeData.exists(StringName(mt)):
			m.map_type = mt
		else:
			err("map_type", "must be one of %s" % ", ".join(MapTypeData.keys()))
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
		if d.has("objects"):
			_objects(d["objects"], m)
		if not errors.is_empty():
			return null
		m.derive()
		MapJson.derive_object_slices(m)
		m.fill()
		return m

	## Reads format 9 text (read_v9).
	func run_v9(text: String) -> MapData:
		var d := _document(text, "version", VERSION_9, VERSION_9)
		if d.is_empty():
			return null
		_keys(d, TOP_KEYS_9, _required(TOP_KEYS_9, TOP_OPTIONAL_9), "")
		if not d.has("layers"):
			return null
		size = _size_v9(d["layers"])
		if size == 0:
			return null
		var m := MapData.new(size)
		# A required key left out is reported once, by _keys.
		if d.has("metadata"):
			_metadata(d["metadata"], m)
		var village_list: Variant = d.get("villages")
		var village_count := (village_list as Array).size() if village_list is Array else 0
		_layers_v9(d["layers"], m, village_count)
		if d.has("villages"):
			_villages_v9(village_list, m)
		_objects(d.get("objects", []), m)
		_spawns(d.get("spawns", []), m)
		if not errors.is_empty():
			return null
		m.derive_crossings()
		m.derive_villages()
		MapJson.derive_object_slices(m)
		for p in MapModelChecks.problems(m):
			if not p["rule"] in MapModelChecks.REPORTED_ONLY:
				err("map model (%s)" % p["rule"], str(p["text"]))
		return m

	## The file's JSON object, once it is one of this game's map files and
	## its version (at `version_key`) is `oldest` to `newest` (which sets
	## format_version); else {} (and an error).
	func _document(text: String, version_key: String, oldest: int, newest: int) -> Dictionary:
		var json := JSON.new()
		if json.parse(MapJson.without_bom(text)) != OK:
			err("", "not valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()])
			return {}
		if not (json.data is Dictionary):
			err("", "the file must hold a JSON object")
			return {}
		var d: Dictionary = json.data
		var fmt: Variant = d.get("format")
		if not (fmt is String and fmt == FORMAT):
			err("format", "must be \"%s\"" % FORMAT)
			return {}
		if not d.has(version_key):
			# Formats 1 to 8 name their version `format_version`, format 9 `version`.
			var other := "version" if version_key == "format_version" else "format_version"
			var hint := ""
			if d.has(other):
				hint = " (\"%s\" is format %s's key)" % [other, "9" if other == "version" else "1 to 8"]
			err(version_key, "missing" + hint)
			return {}
		var version: Variant = whole(d[version_key], version_key)
		if version == null:
			return {}
		if version > newest:
			err(version_key, "%d is newer than this game knows (%d): update the game" % [version, newest])
			return {}
		if version < oldest:
			err(version_key, "must be at least %d" % oldest)
			return {}
		format_version = version
		return d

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

	## `keys` without those in `optional`: the required ones.
	func _required(keys: Array[String], optional: Array[String]) -> Array[String]:
		var out: Array[String] = []
		out.assign(keys.filter(func(k: String) -> bool: return not optional.has(k)))
		return out

	## A whole number (written as 37 or 37.0) below `limit`, else null (and an
	## error). JSON numbers come in as floats: exact up to SEED_LIMIT.
	func whole(v: Variant, where: String, limit := 1e9) -> Variant:
		if v is int:
			return v
		if v is float and is_finite(v) and v == floorf(v) and absf(v) < limit:
			return int(v)
		err(where, "must be a whole number")
		return null

	## The text at `key` of `d` (which is at `where`; `default` when
	## missing), else null (and an error).
	func text_field(d: Dictionary, key: String, lo: int, hi: int, default: String, where := "") -> Variant:
		if not d.has(key):
			return default
		var v: Variant = d[key]
		if not (v is String):
			err(_at(where, key), "must be text")
			return null
		var s: String = v
		if key == "name":
			s = s.strip_edges()
		if s.length() < lo or s.length() > hi:
			err(_at(where, key), "must be %d to %d characters long" % [lo, hi])
			return null
		return s

	## A share from 0 to 1, else null (and an error).
	func share(v: Variant, where: String) -> Variant:
		if (v is float or v is int) and v >= 0 and v <= 1:
			return float(v)
		err(where, "must be a number from 0 to 1")
		return null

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

	## The map's origin at `where`, its keys `required` there (format 9: all).
	func _origin(v: Variant, where := "origin", required: Array[String] = []) -> Dictionary:
		var o := {"generator_seed": null, "edited": false, "game_version": ""}
		if not (v is Dictionary):
			err(where, "must be an object")
			return o
		_keys(v, ORIGIN_KEYS, required, where)
		if v.get("generator_seed") != null:
			o["generator_seed"] = whole(v["generator_seed"], where + ".generator_seed", SEED_LIMIT)
		if v.has("edited"):
			if v["edited"] is bool:
				o["edited"] = v["edited"]
			else:
				err(where + ".edited", "must be true or false")
		if v.has("game_version"):
			if v["game_version"] is String and (v["game_version"] as String).length() <= GAME_VERSION_MAX:
				o["game_version"] = v["game_version"]
			else:
				err(where + ".game_version", "must be text of at most %d characters" % GAME_VERSION_MAX)
		return o

	## Format 9's metadata into `m` (its meta, map_type and seed). Without an
	## origin it is a hand-made map (§15.1): no seed, edited.
	func _metadata(v: Variant, m: MapData) -> void:
		if not (v is Dictionary):
			err("metadata", "must be an object")
			return
		var md: Dictionary = v
		_keys(md, METADATA_KEYS, _required(METADATA_KEYS, METADATA_OPTIONAL), "metadata")
		var meta := {
			"name": text_field(md, "name", 1, NAME_MAX, "", "metadata"),
			"author": text_field(md, "author", 0, AUTHOR_MAX, "", "metadata"),
			"description": text_field(md, "description", 0, DESCRIPTION_MAX, "", "metadata"),
		}
		var map_type: Variant = md.get("map_type")
		if map_type is String and MapTypeData.exists(StringName(map_type)):
			m.map_type = map_type
		elif md.has("map_type"):
			err("metadata.map_type", "must be one of %s" % ", ".join(MapTypeData.keys()))
		var origin := {"generator_seed": null, "edited": true, "game_version": ""}
		if md.has("origin"):
			origin = _origin(md["origin"], "metadata.origin", ORIGIN_KEYS)
		meta["origin"] = origin
		m.seed_value = int(origin["generator_seed"]) if origin["generator_seed"] != null else 0
		m.meta = meta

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

	## The file's objects into `m`, sorted by id: each kind's fields
	## (OBJECT_FIELDS) and where it stands. Format 9 gives the top-left
	## `position` and requires every field and the size; format 8 gives the
	## `tile` the game anchors it at (Building.footprint), and its kind's
	## optional fields (and the size, 1) may be left out.
	func _objects(v: Variant, m: MapData) -> void:
		if not (v is Array):
			err("objects", "must be a list")
			return
		var v9 := format_version >= VERSION_9
		var place_key := "position" if v9 else "tile"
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
			var spec: Dictionary = OBJECT_FIELDS[kind] if v9 or kind != LAIR else OLD_LAIR_FIELDS
			var head: Array = ["id", "kind", place_key, "size"]
			var allowed: Array = head + spec["fields"]
			var required: Array = allowed if v9 else head.slice(0, 3) + spec["required"]
			_keys(o, allowed, required, where)
			var id: Variant = whole(o.get("id"), where + ".id")
			if id == null:
				continue
			if id < 1:
				err(where + ".id", "must be 1 or more")
				continue
			if by_id.has(id):
				err(where + ".id", "id %d is used twice" % id)
				continue
			var at: Variant = tile(o.get(place_key), "%s.%s" % [where, place_key])
			var sz: Variant = _object_size(o.get("size", 1), str(kind), where + ".size")
			if at == null or sz == null:
				continue
			var position: Vector2i = at if v9 else MapData.top_left_of(at, sz)
			var d := {"id": id, "kind": kind, "position": position, "size": sz}
			if _object_fields(o, d, where, m.map_type):
				by_id[id] = d
		if not errors.is_empty():
			return
		var ids: Array = by_id.keys()
		ids.sort()
		for id: int in ids:
			m.objects.append(by_id[id])
		_link_guards(m.objects)

	## A map object's size, else null (and an error): a whole number 1 to 3;
	## in format 9 1 for ONE_TILE_KINDS, and a ruin's or a lair's 1 or more
	## (its building's footprint, its theme's sizes: checked with its fields).
	func _object_size(v: Variant, kind: String, where: String) -> Variant:
		var sz: Variant = whole(v, where)
		if sz == null:
			return null
		if format_version >= VERSION_9 and kind in [RUIN, LAIR]:
			# Its building's footprint or its theme's sizes (_object_fields): any side 1 or more here.
			if sz < 1:
				err(where, "must be 1 or more")
				return null
		elif format_version >= VERSION_9 and ONE_TILE_KINDS.has(kind):
			if sz != 1:
				err(where, "%d, but a %s is 1 tile wide" % [sz, kind])
				return null
		elif sz < 1 or sz > 3:
			err(where, "must be 1 to 3")
			return null
		return sz

	## Camps name their treasure by id (format 9: null for none); in memory
	## `objects` (sorted by id) point at each other by index: a camp's `guards`
	## its treasure's (-1 for none), a treasure's `guard` its camp's (-1 for
	## none). A dangling id, or two camps on one treasure, is an error.
	func _link_guards(objects: Array[Dictionary]) -> void:
		var index_of := {}
		for k in objects.size():
			var id := int(objects[k]["id"])
			if not index_of.has(id):
				index_of[id] = k
			if objects[k]["kind"] == TREASURE:
				objects[k]["guard"] = -1
		for k in objects.size():
			var o := objects[k]
			if o["kind"] != CAMP:
				continue
			if o["guards"] == null:
				o["guards"] = -1
				continue
			var gid: int = o["guards"]
			var where := "objects (id %d).guards" % int(o["id"])
			if not index_of.has(gid) or objects[index_of[gid]]["kind"] != TREASURE:
				err(where, "%d isn't the id of a treasure" % gid)
				continue
			var tr := objects[index_of[gid]]
			if tr["guard"] != -1:
				err(where, "treasure %d is guarded by two camps" % gid)
				continue
			o["guards"] = index_of[gid]
			tr["guard"] = k

	## The kind's own fields of object `o` into `d` and its art (a lair has
	## none: its theme's at its size), on a map of type `map_type` (a camp's
	## default monsters); false on an error.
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
				# A camp that guards no treasure: format 9 writes null, format 8
				# writes 0 (its ids start at 1); null in `d` both ways.
				var guards: Variant = o.get("guards")
				if format_version >= VERSION_9 and guards == null:
					d["guards"] = null
				else:
					var g: Variant = whole(guards, where + ".guards")
					d["guards"] = null if format_version < VERSION_9 and g != null and g == 0 else g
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
				# Format 8 names the lair's art, its theme with or without "_big"
				# (LairThemeData.art_of). An art that doesn't match the lair's size
				# (lair_cave_big at 1x1, the old editor let any art be picked) is
				# tolerated: the theme and the file's size are kept, and the lair is
				# written back with art_of's art for that size.
				var key := "theme" if format_version >= VERSION_9 else "art"
				var named: Variant = o.get(key)
				var theme: Variant = named
				if key == "art" and named is String and ArtManifest.SPRITES.has(named):
					theme = (named as String).trim_suffix("_big")
				var th: LairThemeData = LairThemeData.find(StringName(theme)) if theme is String else null
				if th == null:
					err("%s.%s" % [where, key], "unknown lair %s \"%s\"" % [key, str(named)])
				elif th.size_refusal(d["size"]) != "":
					err(where + ".size", th.size_refusal(d["size"]))
				d["theme"] = theme
				d["front"] = tile(o.get("front"), where + ".front")
			MINE:
				d["front"] = tile(o.get("front"), where + ".front")
			RUIN:
				var bk: Variant = o.get("building", "watchtower")
				if format_version < 8 and bk is String and bk == OLD_RUIN_TOWER:
					bk = "watchtower"
				if not RUIN_BUILDINGS.has(bk):
					err(where + ".building", "must be one of %s" % ", ".join(RUIN_BUILDINGS))
				elif format_version >= VERSION_9:
					# Format 9: a ruin is as wide as the building it was.
					var side := BuildingData.find(StringName(bk)).size
					if d["size"] != side:
						err(where + ".size", "%d, but a ruined %s is %d wide" % [d["size"], bk, side])
				d["building"] = bk
		if errors.size() > n:
			return false
		if d["kind"] != LAIR:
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

	# - format 9 -

	## The map's side: the number of format 9's `level` rows (every layer is
	## checked against it), or 0 (and an error) when `layers` isn't an object,
	## there are no rows or the side is below MIN_SIZE_9 or past the largest map
	## (Config.MAP_SIZES).
	func _size_v9(layers: Variant) -> int:
		if not (layers is Dictionary):
			err("layers", "must be an object")
			return 0
		var level: Variant = layers.get("level")
		var rows: Variant = level.get("rows") if level is Dictionary else null
		if not (rows is Array):
			err("layers.level.rows", "must be a list of rows, which give the map's size")
			return 0
		var n := (rows as Array).size()
		var largest: int = Config.MAP_SIZES.max()
		if n < MIN_SIZE_9 or n > largest:
			err("layers.level.rows", "%d rows, but a map is %d to %d tiles wide" % [n, MIN_SIZE_9, largest])
			return 0
		return n

	## Format 9's layers into `m`'s (the map has `village_count` villages, so
	## that many slices).
	func _layers_v9(v: Variant, m: MapData, village_count: int) -> void:
		if not (v is Dictionary):
			err("layers", "must be an object")
			return
		var layers: Dictionary = v
		_keys(layers, LAYERS_9, _required(LAYERS_9, LAYERS_OPTIONAL_9), "layers")
		for layer: String in FIXED_LAYERS:
			if not layers.has(layer):
				continue
			var where := "layers." + layer
			var fixed: Variant = layers[layer]
			if not (fixed is Dictionary):
				err(where, "must be an object with \"rows\"")
				continue
			_keys(fixed, ["rows"], ["rows"], where)
			var codes: String = FIXED_LAYERS[layer][1]
			var rows := code_rows(fixed.get("rows"), where + ".rows", codes)
			if not rows.is_empty():
				m.set(FIXED_LAYERS[layer][0], rows)
		for layer: String in SUB_LAYERS:
			if layers.has(layer):
				_sub_layers_v9(layers[layer], layer, m)
		if not layers.has("slices"):
			return
		var slices := mapped_rows(layers["slices"], "layers.slices", [], maxi(1, village_count))
		if slices.is_empty():
			return
		var out := m.filled_layer(0)
		for k in slices.size():
			if slices[k] < 0:
				_tile_err("layers.slices", k, "\".\", but every tile is in a slice")
			else:
				out[k] = slices[k]
		m.slice_of = out

	## Layer `layer`'s sub-layers (SUB_LAYERS) into `m`'s layers: each agrees
	## with the kind (a value exactly where the kind has one; a stage may also be
	## `.` there, a low plant's; a ground everywhere), a variant left out is 0
	## and a variant too high for its kind wraps round (§2).
	func _sub_layers_v9(v: Variant, layer: String, m: MapData) -> void:
		var where := "layers." + layer
		if not (v is Dictionary):
			err(where, "must be an object of sub-layers")
			return
		var subs: Dictionary = SUB_LAYERS[layer]
		var names: Array[String] = []
		names.assign(subs.keys())
		_keys(v, names, _required(names, [VARIANT]), where)
		var read := {}
		for sub in names:
			if v.has(sub):
				read[sub] = mapped_rows(v[sub], "%s.%s" % [where, sub], MapJson.sub_values(layer, sub), 0)
		var kind_sub := names[0]
		var kinds: PackedInt32Array = read.get(kind_sub, PackedInt32Array())
		if kinds.is_empty():
			return
		var kind_layer := m.filled_layer(MapData.EMPTY)
		for k in kinds.size():
			if kinds[k] >= 0:
				kind_layer[k] = kinds[k]
			elif ALWAYS_SET.has(layer):
				_tile_err("%s.%s" % [where, kind_sub], k, "\".\", but every tile has a ground")
		m.set(subs[kind_sub], kind_layer)
		var counts := _variant_counts(layer) if read.has(VARIANT) else PackedInt32Array()
		for sub in names.slice(1):
			var values: PackedInt32Array = read.get(sub, PackedInt32Array())
			if values.is_empty():
				continue
			var out := m.filled_layer(MapData.EMPTY if sub == STAGE else 0)
			for k in values.size():
				var has_kind := kinds[k] >= 0
				if (values[k] >= 0) != has_kind and not (sub == STAGE and has_kind):
					var what := "a value" if values[k] >= 0 else "\".\""
					_tile_err("%s.%s" % [where, sub], k, "%s where %s.%s %s" % [
						what, where, kind_sub, "has none" if values[k] >= 0 else "has one"])
				elif values[k] >= 0:
					out[k] = posmod(values[k], maxi(1, counts[kinds[k]])) if sub == VARIANT else values[k]
			m.set(subs[sub], out)

	## Each kind's number of variants in layer `layer` (by table index; a
	## layer with a variant sub-layer, KIND_TABLES).
	func _variant_counts(layer: String) -> PackedInt32Array:
		var out := PackedInt32Array()
		var table: Variant = KIND_TABLES[layer]
		for i: int in table.count():
			var kind: Variant = table.at(i)
			out.append(kind.variants())
		return out

	## A problem on tile index `k` of the rows at `where`.
	func _tile_err(where: String, k: int, what: String) -> void:
		err("%s row %d, column %d" % [where, k / size, k % size], what)

	## A format 9 mapped (sub-)layer at `where`, {"mapping", "rows"}: per tile
	## in index order its value's index in `values` (words), or with `values`
	## empty the whole number itself (0 or more; below `limit` if that is above
	## 0); -1 for `.`. Empty after an error: a character outside a-z, A-Z,
	## 0-9, a value that isn't one, two characters for one value, a row
	## character not in the mapping, an entry the rows don't use, rows not
	## `size` by `size`.
	func mapped_rows(v: Variant, where: String, values: Array, limit: int) -> PackedInt32Array:
		var out := PackedInt32Array()
		if not (v is Dictionary):
			err(where, "must be an object with \"mapping\" and \"rows\"")
			return out
		_keys(v, ["mapping", "rows"], ["mapping", "rows"], where)
		var mapping: Variant = v.get("mapping")
		if not (mapping is Dictionary):
			err(where + ".mapping", "must be an object")
			return out
		var n := errors.size()
		var value_of := {}
		var char_of := {}
		for c: String in mapping:
			if c.length() != 1 or PALETTE_LETTERS.find(c) < 0:
				err(where + ".mapping", "\"%s\" is not a mapping character (a-z, A-Z, 0-9)" % c)
				continue
			var value: Variant = _mapped_value(mapping[c], "%s.mapping.%s" % [where, c], values, limit)
			if value == null:
				continue
			if char_of.has(value):
				err("%s.mapping.%s" % [where, c], "the same value as \"%s\"" % char_of[value])
			else:
				char_of[value] = c
			value_of[c] = value
		var rows: Variant = v.get("rows")
		if not (rows is Array) or (rows as Array).size() != size:
			err(where + ".rows", "must be a list of %d rows" % size)
			return PackedInt32Array()
		out.resize(size * size)
		var used := {}
		for y in size:
			var row: Variant = rows[y]
			if not (row is String) or (row as String).length() != size:
				err("%s.rows row %d" % [where, y], "must be text of %d characters" % size)
				continue
			var s: String = row
			for x in size:
				var c := s[x]
				if c == ".":
					out[y * size + x] = -1
				elif value_of.has(c):
					used[c] = true
					out[y * size + x] = value_of[c]
				elif errors.size() < 200:
					err("%s.rows row %d, column %d" % [where, y, x], "\"%s\" isn't in the mapping" % c)
		for c: String in value_of:
			if not used.has(c):
				err("%s.mapping.%s" % [where, c], "isn't used in the rows")
		return out if errors.size() == n else PackedInt32Array()

	## A mapping's value at `where`: its index in `values`, or with `values`
	## empty a whole number 0 or more (below `limit` if that is above 0); else
	## null (and an error).
	func _mapped_value(v: Variant, where: String, values: Array, limit: int) -> Variant:
		if not values.is_empty():
			var i := values.find(v) if v is String else -1
			if i < 0:
				err(where, "unknown value \"%s\"" % str(v))
				return null
			return i
		var number: Variant = whole(v, where)
		if number == null:
			return null
		if number < 0 or (limit > 0 and number >= limit):
			err(where, "must be 0 to %d" % (limit - 1) if limit > 0 else "must be 0 or more")
			return null
		return number

	## Format 9's villages (ids exactly 0..n-1, at most the size's slots,
	## Config.MAP_SIZE_SLOTS) with their buildings into `m`, by id.
	func _villages_v9(v: Variant, m: MapData) -> void:
		if not (v is Array):
			err("villages", "must be a list")
			return
		var list: Array = v
		var slots := int(Config.MAP_SIZE_SLOTS.get(size, Config.MAP_SIZE_SLOTS.values().max()))
		if list.size() > slots:
			err("villages", "%d villages, but a %dx%d map holds at most %d" % [list.size(), size, size, slots])
			return
		var by_id := {}
		for i in list.size():
			var where := "villages[%d]" % i
			var e: Variant = list[i]
			if not (e is Dictionary):
				err(where, "must be an object")
				continue
			_keys(e, ["id", "center", "buildings"], ["id", "center", "buildings"], where)
			var id: Variant = whole(e.get("id"), where + ".id")
			if id == null:
				continue
			if id < 0 or id >= list.size():
				err(where + ".id", "ids must be 0 to %d" % (list.size() - 1))
				continue
			if by_id.has(id):
				err(where + ".id", "id %d is used twice" % id)
				continue
			var center: Variant = tile(e.get("center"), where + ".center")
			var listed: Variant = e.get("buildings")
			if not (listed is Array):
				err(where + ".buildings", "must be a list")
				continue
			var built: Array[Dictionary] = []
			for j in (listed as Array).size():
				var b: Variant = _building(listed[j], "%s.buildings[%d]" % [where, j])
				if b != null:
					built.append(b)
			built.sort_custom(MapJson._id_before)
			by_id[id] = {"center": center, "buildings": built}
		if not errors.is_empty():
			return
		for id in list.size():
			m.villages.append(by_id[id])

	## A format 9 building at `where` as the map holds it (BUILDING_KEYS, the
	## defaults filled in), else null (and an error).
	func _building(v: Variant, where: String) -> Variant:
		if not (v is Dictionary):
			err(where, "must be an object")
			return null
		var b: Dictionary = v
		var kind: Variant = b.get("kind")
		if not (kind is String and BuildingData.exists(StringName(kind))):
			err(where + ".kind", "unknown building \"%s\"" % str(kind))
			return null
		var has_material := BuildingData.placed_by_map(StringName(kind))
		var required: Array[String] = ["id", "kind", "position"]
		if has_material:
			required.append("material")
		_keys(b, BUILDING_KEYS, required, where)
		var n := errors.size()
		var id: Variant = whole(b.get("id"), where + ".id")
		if id != null and id < 1:
			err(where + ".id", "must be 1 or more")
		var out := {"id": id, "kind": kind, "position": tile(b.get("position"), where + ".position")}
		var flip: Variant = b.get("flip", BUILDING_DEFAULTS["flip"])
		if not (flip is bool):
			err(where + ".flip", "must be true or false")
		out["flip"] = flip
		var material: Variant = b.get("material")
		if has_material and b.has("material"):
			if not (material is String and PieceMaterialData.exists(StringName(material))):
				err(where + ".material", "must be one of %s" % ", ".join(PieceMaterialData.keys()))
			out["material"] = material
		elif b.has("material"):
			err(where + ".material", "a %s has no materials" % kind)
		var upgrade: Variant = whole(b.get("upgrade", BUILDING_DEFAULTS["upgrade"]), where + ".upgrade")
		var levels := BuildingData.find(StringName(kind)).level_count()
		if upgrade != null and (upgrade < 1 or upgrade > levels):
			err(where + ".upgrade", "must be 1 to %d for a %s" % [levels, kind])
		out["upgrade"] = upgrade
		out["hp"] = share(b.get("hp", BUILDING_DEFAULTS["hp"]), where + ".hp")
		out["construction"] = share(b.get("construction", BUILDING_DEFAULTS["construction"]), where + ".construction")
		return out if errors.size() == n else null

	## Format 9's spawns into `m`, in the order a file lists them
	## (MapJson._spawn_before).
	func _spawns(v: Variant, m: MapData) -> void:
		if not (v is Array):
			err("spawns", "must be a list")
			return
		var out: Array[Dictionary] = []
		for i in (v as Array).size():
			var where := "spawns[%d]" % i
			var sp: Variant = v[i]
			if not (sp is Dictionary):
				err(where, "must be an object")
				continue
			_keys(sp, ["kind", "position"], ["kind", "position"], where)
			var kind: Variant = sp.get("kind")
			if not SPAWN_KINDS.has(kind):
				err(where + ".kind", "must be one of %s" % ", ".join(SPAWN_KINDS))
				continue
			var position: Variant = tile(sp.get("position"), where + ".position")
			if position != null:
				out.append({"kind": kind, "position": position})
		out.sort_custom(MapJson._spawn_before)
		m.spawns = out
