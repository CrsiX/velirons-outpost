class_name MapTypeData
extends Resource
## One map type (docs/world-design.md §8; MapGenerator, GenContext.type): how it
## shifts the generator's fields and scales its water, mountains and mines, and
## what its villages are built of. The id ("desert") is what saves, map files
## and the lobby name. Values in data/map_types/<id>.tres: the numbers of every
## table are in data/, single tunable values in config.gd. Never written at
## runtime.

## Chosen instead of a map type's id: one of them, by the seed
## (Settings.resolve_map_type). A String, as Settings and the lobby keep it.
const RANDOM := "random"

## What the player calls it ("Highlands").
@export var display_name := ""
## Shifts of the rank-normalised height and moisture fields.
@export var height := 0.0
@export var moisture := 0.0
## How many map edges are sea, from x to y (a random count in between).
@export var coast_edges := Vector2i.ZERO
## Multipliers for the lake and river counts, the mountain share and the mines.
@export var lakes := 1.0
@export var rivers := 1.0
@export var mountains := 1.0
@export var mines := 1.0
## Volcanoes, from x to y.
@export var volcanoes := Vector2i.ZERO
## Rivers run as lava.
@export var lava_rivers := false
## The chance of a lagoon by each village (Config.LAGOON_SIZE).
@export var lagoon := 0.0
## Steppe at most this share of the map; 0: Config.DESERT_MAX_SHARE.
@export var steppe_max := 0.0
## What the generator builds its villages' pieces of: a material's id
## (data/piece_materials/, docs/siege-design.md §2a; mapgen_bot checks it names one).
@export var piece_material := &""
## The monsters of its camps, by the tier of the treasure they guard (tier 1
## first): enemy ids, one per monster (docs/map-model-design.md §14.4).
@export var camp_rosters: Array[PackedStringArray] = []
## "Random" may pick it, the Map buttons (title, lobby) cycle through it and
## the bots' sweeps play it. Off for a type whose own generator isn't designed
## yet (the Frozen until docs/TODO-map-model-plan.md 7a: until then it is
## generated with the Temperate's generator settings); asked for by name, it
## still generates.
@export var in_random := true
## Its place in lists (the Map button's cycle, "random" picks by it; the
## first one in random is the default type).
@export var order := 0

static var _table: DataTable


## Steppe at most this share of the map.
func steppe_cap() -> float:
	return steppe_max if steppe_max > 0.0 else Config.DESERT_MAX_SHARE


## The table of every map type (data/map_types/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/map_types")
	return _table


## Map type `id`'s data, null if there is no such type.
static func find(id: StringName) -> MapTypeData:
	return table().find(id) as MapTypeData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every map type's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## Every map type's id as a String (as saves, map files and Settings keep it), in order.
static func keys() -> Array[String]:
	var out: Array[String] = []
	for id in ids():
		out.append(String(id))
	return out


## Every map type's id that is in random (`in_random`), in order.
static func random_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in ids():
		if find(id).in_random:
			out.append(id)
	return out


## Every map type's id that is in random, as a String, in order: what
## "random" picks from and the Map buttons cycle through.
static func random_keys() -> Array[String]:
	var out: Array[String] = []
	for id in random_ids():
		out.append(String(id))
	return out


## The default map type (the first one in random).
static func first() -> String:
	var keys := random_keys()
	assert(not keys.is_empty(), "no map type in data/map_types/ is in random")
	return keys[0]


## The map type a game or the generator gets for `key` (a plain string, as
## Settings and the lobby keep it): a known type as it is, in random or not;
## "random" one of the types in random, by `seed_value`; an unknown key the
## default type. Settings and GenContext both go through it.
static func resolve(key: String, seed_value: int) -> String:
	if exists(StringName(key)):
		return key
	if key != RANDOM:
		return first()
	var keys := random_keys()
	return keys[posmod(seed_value, keys.size())]


## The monsters of a camp guarding a tier-`tier` treasure on map type `id`
## (the first type's for an unknown one), as plain strings, as the map keeps
## them (a new list each call).
static func camp_roster(id: String, tier: int) -> Array:
	var t := find(StringName(id))
	if t == null:
		t = find(StringName(first()))
	return t.camp_roster_of(tier)


## What map type `id`'s villages are built of; stone for an unknown type.
static func material_for(id: String) -> String:
	var t := find(StringName(id))
	return String(t.piece_material) if t else "stone"


## The monsters of a camp guarding a tier-`tier` treasure, as plain strings,
## as the map keeps them (a new list each call).
func camp_roster_of(tier: int) -> Array:
	return Array(camp_rosters[clampi(tier, 1, camp_rosters.size()) - 1])
