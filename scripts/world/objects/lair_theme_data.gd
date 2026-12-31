class_name LairThemeData
extends Resource
## One monster lair theme (docs/world-objects-design.md §9.6; MonsterLair): its
## look's name, the sizes it comes in, the kinds it sends and its guards. A lair
## object names its theme by id (lair_cave) and has a size; its art comes from
## both (art_of). Config.LAIRS picks a theme by zone. Values in
## data/lair_themes/<id>.tres: the numbers of every table are in data/, single
## tunable values in config.gd. Never written at runtime.

## What the player calls it ("hollow tree"), lower case.
@export var display_name := ""
## The footprint sides it comes in (1: 1x1, 2: 2x2), each with its own art
## (art_of); a lair of another size is refused.
@export var sizes: Array[int] = []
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


## The art a lair of theme `theme`, `size` tiles wide, is drawn with; "" if
## there is no such theme or it doesn't come in that size. Its smallest size
## has the theme's own id as its art (lair_cave, the hollow tree's 2x2
## lair_tree), a larger one the id with "_big" (lair_cave_big).
static func art_of(theme: StringName, size: int) -> String:
	var t := find(theme)
	if t == null or not t.sizes.has(size):
		return ""
	return String(theme) if size == t.sizes.min() else String(theme) + "_big"


## Why a lair of this theme can't be `size` tiles wide ("no cave is 3 tiles
## wide"), "" if it comes in that size.
func size_refusal(size: int) -> String:
	if sizes.has(size):
		return ""
	return "no %s is %d tile%s wide" % [display_name, size, "" if size == 1 else "s"]
