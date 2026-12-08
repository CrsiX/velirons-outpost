class_name DamageCategoryData
extends Resource
## One damage category's entry on the library's Damage page (Library._damage;
## the category itself is Damage.Category). Values in
## data/damage_categories/<id>.tres, the id being Damage.id: the numbers of
## every table are in data/, single tunable values in config.gd. Never written
## at runtime. Who deals it and who resists it are read from the units' and
## enemies' data, so only a new category needs a file here.

@export var display_name := ""
@export var description := ""
## Its picture in the library (an art name).
@export var art := ""

static var _table: DataTable


## The table of every category's entry (data/damage_categories/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/damage_categories")
	return _table


## `category`'s entry.
static func of(category: Damage.Category) -> DamageCategoryData:
	return find(Damage.id(category))


## The entry with id `id`, null if there is none.
static func find(id: StringName) -> DamageCategoryData:
	return table().find(id) as DamageCategoryData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every entry's id, by id (Damage.Category's order is the library's).
static func ids() -> Array[StringName]:
	return table().ids()
