class_name PlayMapDialog
extends Dialog
## The map editor's Play (docs/map-editor-design.md): which village is yours
## (with several; the others stand empty) and the difficulty. Play hands it
## to the editor; Cancel, its X and Esc close it.

## Play was pressed for village `village`.
signal play_requested(village: int)

## Width of its content at most (narrower when the screen is).
@export var content_width := 420.0

var _village := 0
var _villages := 1

@onready var village_label: Label = %VillageLabel
@onready var villages: ChoiceGrid = %Villages
@onready var difficulty_button: Button = %DifficultyButton
@onready var play_button: Button = %PlayButton
@onready var cancel_button: Button = %CancelButton


func _ready() -> void:
	super()
	villages.picked.connect(func(v: Variant) -> void:
		_village = int(v)
		_show())
	difficulty_button.pressed.connect(func() -> void:
		Settings.cycle_difficulty()
		_show())
	play_button.pressed.connect(func() -> void:
		close()
		play_requested.emit(_village))
	cancel_button.pressed.connect(close)


## Opens it for a map of `village_count` villages (the first one chosen).
func open(village_count: int) -> void:
	_villages = village_count
	_village = 0
	_show()
	open_dialog()


func _show() -> void:
	village_label.visible = _villages > 1
	villages.visible = _villages > 1
	var items := []
	for n in _villages:
		items.append([n, "Village %d" % (n + 1)])
	villages.set_items(items, _village, 4)
	difficulty_button.text = "Difficulty: %s" % Settings.difficulty_name()
	refit.call_deferred()


func _fit() -> void:
	body.custom_minimum_size.x = minf(content_width, room().x - 36.0)
	super()
