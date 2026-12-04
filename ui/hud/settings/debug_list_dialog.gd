class_name DebugListDialog
extends Dialog
## A Debug list (debug builds only): "enemies" spawns any kind at the edge of
## the map, now; "items" puts any equipment into the armoury. A button per
## kind (DebugPick), two columns, scrolled when they don't fit.

## Something to tell the player (the Hud shows a toast).
signal toast_requested(text: String, color: Color)

const PickScene := preload("res://ui/hud/settings/debug_pick.tscn")

## Which list: set before it enters the tree.
@export_enum("enemies", "items") var list := "enemies"
## The item list's height at most (a long list; the enemies take what the screen has).
@export var items_height := 420.0

var _game: Game

@onready var scroll: ScrollContainer = %Scroll
@onready var grid: GridContainer = %Grid
@onready var back_button: Button = %BackButton


func _ready() -> void:
	super()
	back_button.pressed.connect(close)
	if list == "items":
		title.text = "Give item"
		for id: String in Config.ITEMS:
			if Config.ordinary_item(id):
				_add(str(Config.ITEMS[id]["name"]), Art.tex(Config.item_icon(id)), true, _give.bind(id))
	else:
		title.text = "Spawn enemy"
		for kind: String in Config.ENEMIES:
			if Config.ENEMIES[kind]["behavior"] == "arm":
				continue  # (an octopus's arm only comes with its octopus)
			_add(str(Config.ENEMIES[kind]["name"]), Art.tex("unit_" + str(Config.ENEMIES[kind]["art"])), false,
				_command.bind({"what": "spawn", "kind": kind}))


func bind(game: Game) -> void:
	_game = game


func open() -> void:
	scroll.scroll_vertical = 0
	open_dialog()


func _add(text: String, icon: Texture2D, clip: bool, pressed: Callable) -> void:
	var b: DebugPick = PickScene.instantiate()
	grid.add_child(b)
	b.set_data(text, icon, clip)
	b.pressed.connect(pressed)


## The list as tall as it is, less on a short screen.
func _fit() -> void:
	scroll.custom_minimum_size.y = 0.0
	var chrome := get_combined_minimum_size().y
	var h := minf(grid.get_combined_minimum_size().y, room().y - chrome)
	if list == "items":
		h = minf(h, items_height)
	scroll.custom_minimum_size.y = maxf(h, 60.0)
	super()


func _give(id: String) -> void:
	var r := _game.command("debug", {"what": "item", "kind": id})
	if r.get("ok", false):
		toast_requested.emit("%s: into the armoury" % Config.ITEMS[id]["name"], UiTheme.GOOD)
	else:
		toast_requested.emit(str(r.get("error", "Failed")), UiTheme.BAD)


func _command(args: Dictionary) -> void:
	var r := _game.command("debug", args)
	if not r.get("ok", false):
		toast_requested.emit(str(r.get("error", "Failed")), UiTheme.BAD)
