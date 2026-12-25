class_name LairThemeData
extends Resource
## One monster lair theme (docs/world-objects-design.md §9.6; MonsterLair): its
## look's name, the kinds it sends and its guards. The id is the lair's art
## without "_big" (lair_cave); Config.LAIRS picks one by zone. Values in
## data/lair_themes/<id>.tres: the numbers of every table are in data/, single
## tunable values in config.gd. Never written at runtime.

## What the player calls it ("hollow tree"), lower case.
@export var display_name := ""
## The enemy kinds it sends with a wave (those whose wave has come; goblins
## otherwise).
@export var kinds: Array[StringName] = []
## The enemy kinds standing guard by it when it wakes, one per guard.
@export var guards: Array[StringName] = []
## Where it may stand (docs/map-model-design.md §14.1, §14.3). Today's
## generator still picks a theme by zone (Config.LAIRS), so a theme not named
## there (the ice cave) is never generated yet.
@export var placement: ObjectPlacement = null
## Its place in lists (the library).
@export var order := 0

static var _table: DataTable


## The table of every theme (data/lair_themes/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/lair_themes")
	return _table


## Theme `id`'s data, null if there is no such theme.
static func find(id: StringName) -> LairThemeData:
	return table().find(id) as LairThemeData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every theme's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()
