class_name NewMapDialog
extends Dialog
## The map editor's New (docs/map-editor-design.md): generate a map (size,
## map type, villages, seed) or start a blank one. *Make it* hands the choice
## to the editor (EditorUi asks first when it must); Cancel, its X and Esc
## close it.

## Make it was pressed: {"size", "type", "seed", "villages", "blank"}.
signal make_requested(choice: Dictionary)

## Width of its content at most (narrower when the screen is).
@export var content_width := 420.0

## What is chosen now.
var choice := {}

@onready var sizes: ChoiceGrid = %Sizes
@onready var blank_toggle: CheckBox = %BlankToggle
@onready var generated: VBoxContainer = %Generated
@onready var types: ChoiceGrid = %Types
@onready var villages: ChoiceGrid = %Villages
@onready var seed_edit: LineEdit = %SeedEdit
@onready var make_button: Button = %MakeButton
@onready var cancel_button: Button = %CancelButton


func _ready() -> void:
	super()
	sizes.picked.connect(func(v: Variant) -> void:
		choice["size"] = v
		choice["villages"] = mini(choice["villages"], int(Config.MAP_SIZE_SLOTS[v]))
		_show())
	blank_toggle.toggled.connect(func(on: bool) -> void:
		choice["blank"] = on
		_show())
	types.picked.connect(func(v: Variant) -> void:
		choice["type"] = v
		_show())
	villages.picked.connect(func(v: Variant) -> void:
		choice["villages"] = v
		_show())
	seed_edit.text_changed.connect(func(text: String) -> void: choice["seed"] = text)
	make_button.pressed.connect(func() -> void: make_requested.emit(choice.duplicate()))
	cancel_button.pressed.connect(close)


## Opens it with the defaults (Config.EDITOR_NEW_MAP_*), one village and a random seed.
func open() -> void:
	choice = {
		"size": Config.EDITOR_NEW_MAP_SIZE,
		"type": Config.EDITOR_NEW_MAP_TYPE,
		"seed": "",
		"villages": 1,
		"blank": false,
	}
	seed_edit.text = ""
	blank_toggle.set_pressed_no_signal(false)
	_show()
	open_dialog()


func _show() -> void:
	var size_items := []
	for n in Config.MAP_SIZES:
		size_items.append([n, "%d" % n])
	sizes.set_items(size_items, choice["size"], 4)
	generated.visible = not choice["blank"]
	var type_items := []
	for k in MapTypeData.keys() + [MapTypeData.RANDOM]:
		type_items.append([k, Settings.map_type_name(k)])
	types.set_items(type_items, choice["type"], 3)
	var village_items := []
	for n in range(1, int(Config.MAP_SIZE_SLOTS[choice["size"]]) + 1):
		village_items.append([n, str(n)])
	villages.set_items(village_items, choice["villages"], 4)
	refit.call_deferred()


func _fit() -> void:
	body.custom_minimum_size.x = minf(content_width, room().x - 36.0)
	super()
