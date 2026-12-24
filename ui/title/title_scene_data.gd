class_name TitleSceneData
extends Resource
## One scene of the title screen's background (TitleBackdrop): a fresh game on
## its own fixed map with a fixed setup, playing itself. Values in
## data/title_scenes/<id>.tres: the numbers of every table are in data/,
## single tunable values in config.gd (what every scene shares:
## TITLE_BACKDROP_*). Never written at runtime.
## The maps (map_type, map_seed) are baked beforehand into data/title_maps/:
## rerun tools/bake_title_maps.tscn after changing them or the map generator
## (tests/title_bot.gd says when they are stale; a missing one is generated).

## For the log and the tests.
@export var display_name := ""
## Its place in the list (TITLE_BACKDROP_RANDOM off: the order they play in).
@export var order := 0
@export var map_type := &""
@export var map_seed := 0
## Which road the scene is on: 0 = the shortest from the map edge to a gate,
## 1 = the next, ... (several can share their last stretch).
@export var road := 0
## Game speed behind the menu (1.0: normal).
@export var speed := 1.0
## The hero's mode (its HeroModeData id: "protect").
@export var hero := ""
## The village's start (Game.start_civilians, Game.start_buildings).
@export var civilians: Array[StringName] = []
@export var buildings: Array[StringName] = []
## What stands there, ready, before it starts.
@export var posts: Array[TitlePost] = []
## Groups of enemies coming down the road.
@export var enemies: Array[TitleEnemyGroup] = []
@export_group("Camera")
## Where the camera drifts from and to in the scene's time.
@export var camera_from: TitleCameraSpot
@export var camera_to: TitleCameraSpot
@export var camera_zoom := 1.0

static var _table: DataTable


## The table of every scene (data/title_scenes/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/title_scenes")
	return _table


## Scene `id`'s data, null if there is no such scene.
static func find(id: StringName) -> TitleSceneData:
	return table().find(id) as TitleSceneData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every scene's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()
