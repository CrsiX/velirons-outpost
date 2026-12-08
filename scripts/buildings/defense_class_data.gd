class_name DefenseClassData
extends Resource
## How buildings take each damage category (docs/siege-design.md §2b): one
## class per building (BuildingData.defense; walls, gates and wall towers by
## their material, its defense in data/piece_materials/; Building.defense_class). Values
## in data/defense_classes/<id>.tres: the numbers of every table are in data/,
## single tunable values in config.gd. Never written at runtime.
## `resist` multiplies an enemy's own "siege" factor.

@export var display_name := ""
@export var description := ""
## Its picture in the library (an art name).
@export var art := ""
## Its place in lists (the library).
@export var order := 0
## Damage taken by category.
@export var resist := Resistances.new()

static var _table: DataTable


## The table of every defence class (data/defense_classes/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/defense_classes")
	return _table


## Defence class `id`'s data, null if there is no such class.
static func find(id: StringName) -> DefenseClassData:
	return table().find(id) as DefenseClassData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every defence class's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()
