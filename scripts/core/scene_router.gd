class_name SceneRouter
extends RefCounted
## The way from one main scene to another (title, game, map editor): every
## change goes through here, so the next scene always starts at normal speed
## and unpaused. A start behind the start screen goes through
## `Loading.start_game`, which ends here too.

const TITLE_SCENE := "res://ui/title/title.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const EDITOR_SCENE := "res://scenes/map_editor.tscn"


static func to_title(tree: SceneTree) -> void:
	_change(tree, TITLE_SCENE)


## A new game, also from a running one. What it plays waits in Settings or Net.
static func to_game(tree: SceneTree) -> void:
	_change(tree, GAME_SCENE)


static func to_editor(tree: SceneTree) -> void:
	_change(tree, EDITOR_SCENE)


## Normal speed, not paused: both are the engine's, so they outlive the scene that set them.
static func reset_time(tree: SceneTree) -> void:
	Engine.time_scale = 1.0
	tree.paused = false


static func _change(tree: SceneTree, path: String) -> void:
	reset_time(tree)
	tree.change_scene_to_file(path)
