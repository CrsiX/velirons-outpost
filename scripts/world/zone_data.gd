class_name ZoneData
extends Resource
## One zone of the land (docs/world-terrain-design.md; MapData.zone, GenZones):
## its ground art, its trees and decoration, and its rules. The city is never
## generated: only map files (the campaign's capital) have it. The id
## ("meadow") is what map code, saves and the network name; a map stores each
## tile's zone as the zone's index in `order` (MapData.zones, MapJson's
## ZONE_CODES). Values in data/zones/<id>.tres: the numbers of every table are
## in data/, single tunable values in config.gd. Never written at runtime.

## The zone a volcano's ring of ash land is (the generator's and the map
## editor's volcanoes).
const ASH := &"ash"
## The zone whose trees and boulders stand in where a tile's own zone has none
## (the map editor's tidy-up).
const STAND_IN := &"oak"

## What the player calls it ("Oak woods").
@export var display_name := ""
## Ground art variants.
@export var ground: Array[String] = []
## Ground art under its trees; "": its plain ground.
@export var forest_floor := ""
## Share of its land under trees.
@export var trees := 0.0
## Its trees and their weights (picked along the list: its order is part of
## the map a seed makes).
@export var tree_mix: Array[ZoneArt] = []
## Chance of a decoration prop (not trees; walkable; cleared by buildings) on
## its open land, and the decorations and their weights.
@export var decor := 0.0
@export var decor_mix: Array[ZoneArt] = []
## Added to a farm's yield when more than half its tiles are this zone (only
## meadow has one; docs/village-design.md).
@export var farm_bonus := 0.0
## Nothing grows here: no farms.
@export var no_farms := false
## Its open land is desert terrain, not grass (MapData.Terrain).
@export var desert_ground := false
## What stands on its mountain tiles instead of peaks (the city's houses),
## drawn on its own ground; empty: peaks.
@export var peaks: Array[String] = []
## The bridge style the old crossings name for a bridge in it (MapData.crossings,
## as map files of format 8 write them); a bridge is drawn in its ends'
## ground's style (GroundData.bridge_style, MapLooks).
@export var bridge_style := ""
## Its place in lists and its index in a map's zone layer.
@export var order := 0

static var _table: DataTable
static var _keys: Array[String] = []
static var _by_index: Array[ZoneData] = []


## Its tree arts, in order.
func tree_arts() -> Array[String]:
	return _arts(tree_mix)


## Its decoration arts, in order.
func decor_arts() -> Array[String]:
	return _arts(decor_mix)


static func _arts(mix: Array[ZoneArt]) -> Array[String]:
	var out: Array[String] = []
	for a in mix:
		out.append(a.art)
	return out


## The table of every zone (data/zones/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/zones")
		for id in _table.ids():
			_keys.append(String(id))
			_by_index.append(_table.find(id) as ZoneData)
	return _table


## Zone `id`'s data, null if there is no such zone.
static func find(id: StringName) -> ZoneData:
	return table().find(id) as ZoneData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every zone's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## Every zone's id as a String (as maps and saves keep it), in order.
static func keys() -> Array[String]:
	table()
	return _keys.duplicate()


## How many zones there are.
static func count() -> int:
	table()
	return _keys.size()


## The id of the zone at index `i` of a map's zone layer.
static func id_at(i: int) -> String:
	table()
	return _keys[i]


## The data of the zone at index `i` of a map's zone layer.
static func at(i: int) -> ZoneData:
	table()
	return _by_index[i]


## Zone `id`'s index in a map's zone layer, -1 if there is no such zone.
static func index_of(id: String) -> int:
	table()
	return _keys.find(id)
