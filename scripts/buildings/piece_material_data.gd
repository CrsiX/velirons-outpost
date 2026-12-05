class_name PieceMaterialData
extends Resource
## What a village's pieces can be made of (docs/siege-design.md §2a;
## Building.made_of, Building.material). Every piece has its own (map files,
## format 5); the generator gives a village one, by map type (MapTypeData
## piece_material): sandstone in the desert, basalt by volcanoes, sea-worn pale
## limestone on the coast, rough dry-stone granite (round brochs for towers) in
## the highlands. Ice (blocks of glacier ice under snow, icicles, igloos for
## huts) has no map type: only hand-made maps have it. Wood is an improvised
## palisade with tents for forward outposts: only hand-made maps have it. The
## id ("sandstone") is what saves, map files and the network name. Values in
## data/piece_materials/<id>.tres: the numbers of every table are in data/,
## single tunable values in config.gd. Never written at runtime.

## What the player calls it ("Sandstone").
@export var display_name := ""
## Prefixes its pieces' art names ("sandstone_": "sandstone_wall_2"; "wood_hut"
## is a tent); "": the plain names (stone).
@export var art_prefix := ""
## Scales the HP (BUILDING_HP), prices and upgrade costs (PIECE_PRICES,
## PIECE_LEVELS, TOWER_LEVELS, the town hall's levels: each amount rounded, at
## least 1) and build and upgrade times of the pieces in
## Config.PIECE_MATERIAL_SCALED; a hut only looks the part.
@export var factor := 1.0
## The defence class (data/defense_classes/) of its walls, gates and wall towers.
@export var defense := ""
## The name its town hall goes by instead ("Field Command", a war tent;
## TownHall.display_name); "": the plain one.
@export var hall_name := ""
## Its place in lists (the editor, the library).
@export var order := 0

static var _table: DataTable


## Art name `art` ("wall_2", "gate_ruin", "wall_tower_front") in this material: "wood_wall_2".
func art_name(art: String) -> String:
	return art_prefix + art


## `cost` for a piece of this material: every amount times its factor, rounded, at least 1.
func scaled_cost(cost: Dictionary) -> Dictionary:
	var out := {}
	for k in cost:
		out[k] = maxi(1, roundi(float(cost[k]) * factor)) if int(cost[k]) > 0 else cost[k]
	return out


## The table of every material (data/piece_materials/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/piece_materials")
	return _table


## Material `id`'s data, null if there is no such material.
static func find(id: StringName) -> PieceMaterialData:
	return table().find(id) as PieceMaterialData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every material's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## Every material's id as a String (as saves and map files keep it), in order.
static func keys() -> Array[String]:
	var out: Array[String] = []
	for id in ids():
		out.append(String(id))
	return out
