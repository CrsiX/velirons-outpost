class_name VillageIdentity
extends VBoxContainer
## Your village's name and colour (the multiplayer join page and the lobby,
## docs/multiplayer-design.md §3). The name goes into the settings as it is
## typed and is written to the device when it is committed (Enter, the field
## losing focus or leaving the screen, the app closing or going to the
## background), not on every keystroke; the colour is written when it is
## picked. A colour another player in the lobby has can't be picked.

## The name was typed.
signal name_changed(text: String)

const SwatchScene := preload("res://ui/title/colour_swatch.tscn")

## The colour picked (an index into Config.VILLAGE_COLORS).
var color := 0
## One per village colour, in Config.VILLAGE_COLORS order.
var swatches: Array[ColourSwatch] = []

# The name typed differs from the one last written to the device.
var _name_unsaved := false

@onready var name_edit: LineEdit = %NameEdit
@onready var _swatch_row: HBoxContainer = %Swatches


func _ready() -> void:
	for i in Config.VILLAGE_COLORS.size():
		var sw: ColourSwatch = SwatchScene.instantiate()
		_swatch_row.add_child(sw)
		sw.pressed.connect(pick_color.bind(i))
		swatches.append(sw)
	name_edit.text_changed.connect(_on_name_changed)
	name_edit.text_submitted.connect(func(_t: String) -> void: commit_name())
	name_edit.focus_exited.connect(commit_name)
	show_settings()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_EXIT_TREE, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			commit_name()


## The name and colour last used (the settings).
func show_settings() -> void:
	if name_edit.text.strip_edges() != Settings.player_name:
		name_edit.text = Settings.player_name
	color = Settings.player_color
	refresh_swatches()


func pick_color(i: int) -> void:
	color = i
	Settings.player_color = i
	Settings.save_player()
	_name_unsaved = false  # (written with the colour)
	refresh_swatches()


## Writes the name typed to the device if it changed since it was last
## written (Settings.save_player).
func commit_name() -> void:
	if _name_unsaved:
		_name_unsaved = false
		Settings.save_player()


## The swatches as they are now: the picked one, those other players have.
func refresh_swatches() -> void:
	var taken := {}
	for id: int in Net.players:
		if id != Net.my_id():
			taken[int(Net.players[id]["color"])] = true
	for i in swatches.size():
		swatches[i].set_data(Config.VILLAGE_COLORS[i], i == color, taken.has(i))


func _on_name_changed(t: String) -> void:
	Settings.player_name = t.strip_edges()
	_name_unsaved = true
	name_changed.emit(t)
