class_name EnemyFamilyData
extends Resource
## One enemy family (docs/enemies-design.md §5): a description of what may
## come, for the library and scenario texts, never a number; nothing in the
## simulation reads it. Values in data/enemy_families/<id>.tres: the numbers of
## every table are in data/, single tunable values in config.gd. Never written
## at runtime.

@export var display_name := ""
## What the player is told to expect.
@export var description := ""
## Its place in lists (the library groups enemies family by family).
@export var order := 0

static var _table: DataTable


## The table of every family (data/enemy_families/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/enemy_families")
	return _table


## Family `id`'s data, null if there is no such family.
static func find(id: StringName) -> EnemyFamilyData:
	return table().find(id) as EnemyFamilyData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every family's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()
