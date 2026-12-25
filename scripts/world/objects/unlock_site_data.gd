class_name UnlockSiteData
extends Resource
## One kind of unit-unlock site (docs/world-objects-design.md §9.4;
## UnlockSite): the unit it unlocks, when it awakens, where the generator puts
## it. The id ("stone_circle") is what map files, scenarios (Scenario.sites)
## and saves name; awake, its art is "<id>_awake". Values in data/unlock_sites/<id>.tres: the
## numbers of every table are in data/, single tunable values in config.gd.
## Never written at runtime. When new units are added: ask how each one is
## unlocked.

## What the player calls it ("Stone circle").
@export var display_name := ""
## Its art while dormant ("stone_circle", "chapel_ruin").
@export var art := ""
## The military unit it unlocks for every player (a MilitaryData id, a
## locked one: military_bot checks that every locked unit has a site).
@export var unlocks := &""
## The wave it awakens at.
@export var wave := 0
## How far from a village the generator puts it, in tiles (from x to y).
@export var distance := Vector2.ZERO
## Where it may stand (docs/map-model-design.md §14.1, §14.4); not read by
## today's generator yet.
@export var placement: ObjectPlacement = null
## How long the hero spends there to unlock the unit, in seconds.
@export var visit_time := 0.0
## The log's line, at its wave, for a player who hasn't found one yet (also
## the library's text).
@export var rumour := ""
## The log's line, at its wave, for a player who has found one.
@export var awake_text := ""
## Its place in lists; the generator places the kinds in this order (part of
## the map a seed makes).
@export var order := 0

static var _table: DataTable


## The table of every unlock site (data/unlock_sites/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/unlock_sites")
	return _table


## Site `id`'s data, null if there is no such site.
static func find(id: StringName) -> UnlockSiteData:
	return table().find(id) as UnlockSiteData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every site's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()
