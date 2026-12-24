class_name HeroModeData
extends Resource
## How one of the hero's modes is shown (the mode itself is Hero.Mode; what she
## does in it is Hero's code): its name, the word in her panel's title, its icon
## and the hint under her status line, which the library shows too. Values in
## data/hero_modes/<id>.tres, the id being HeroModeData.id (Hero.Mode.PROTECT is
## &"protect"); library_bot checks every mode has one. Never written at runtime.

## Her mode buttons' tooltips, the library's page names, the debug log.
@export var display_name := ""
## The mode as a word for her panel's title ("Hero: protecting") and the
## hotkey's toast.
@export var word := ""
## Its picture (an art name, art/mode_*.svg): wordless on purpose
## (docs/hero-design.md).
@export var icon := ""
## What the mode does, under her panel's status line and on its library page.
@export_multiline var hint := ""

static var _table: DataTable
## Hero.Mode's ids in its order (id()), made the first time one is asked for.
static var _ids_by_mode: Array[StringName] = []


## The table of every mode's entry (data/hero_modes/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/hero_modes")
	return _table


## The mode's id: its data file's name (Hero.Mode.PROTECT is &"protect").
static func id(mode: Hero.Mode) -> StringName:
	if _ids_by_mode.is_empty():
		for key: String in Hero.Mode.keys():
			_ids_by_mode.append(StringName(key.to_lower()))
	return _ids_by_mode[mode]


## `mode`'s entry.
static func of(mode: Hero.Mode) -> HeroModeData:
	return find(id(mode))


## The entry with id `p_id`, null if there is none.
static func find(p_id: StringName) -> HeroModeData:
	return table().find(p_id) as HeroModeData


## Every entry's id, by id (Hero.Mode's order is the panel's and the library's).
static func ids() -> Array[StringName]:
	return table().ids()
