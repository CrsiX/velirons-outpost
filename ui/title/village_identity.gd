class_name VillageIdentity
extends VBoxContainer
## Your village's name and colour (the multiplayer join page and the lobby,
## docs/multiplayer-design.md §3). The name is kept in the settings as it is
## typed, the colour when it is picked; a colour another player in the lobby
## has can't be picked.

## The name was typed.
signal name_changed(text: String)

const SwatchScene := preload("res://ui/title/colour_swatch.tscn")

## The colour picked (an index into Config.VILLAGE_COLORS).
var color := 0
## One per village colour, in Config.VILLAGE_COLORS order.
var swatches: Array[ColourSwatch] = []

@onready var name_edit: LineEdit = %NameEdit
@onready var _swatch_row: HBoxContainer = %Swatches


func _ready() -> void:
	for i in Config.VILLAGE_COLORS.size():
		var sw: ColourSwatch = SwatchScene.instantiate()
		_swatch_row.add_child(sw)
		sw.pressed.connect(pick_color.bind(i))
		swatches.append(sw)
	name_edit.text_changed.connect(_on_name_changed)
	show_settings()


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
	refresh_swatches()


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
	Settings.save_player()
	name_changed.emit(t)
