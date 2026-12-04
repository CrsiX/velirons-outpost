class_name SaveDialog
extends Dialog
## Save... (docs/save-design.md §4.2): a name, prefilled "<map> · wave N", and
## Save; a name in use asks first (the button turns into Save over it). Opened
## from the settings, which show again when it closes.

## Something to tell the player (the Hud shows a toast).
signal toast_requested(text: String, color: Color)

var _game: Game
## The name is in use and the player was asked: Save now saves over it.
var _overwrite := false

@onready var name_edit: LineEdit = %NameEdit
@onready var hint: Label = %Hint
@onready var save_button: Button = %SaveButton
@onready var back_button: Button = %BackButton


func _ready() -> void:
	super()
	name_edit.max_length = int(Config.SAVE["name_max"])
	name_edit.text_changed.connect(func(_t: String) -> void:
		_overwrite = false
		refresh())
	name_edit.text_submitted.connect(func(_t: String) -> void: _save_now())
	save_button.pressed.connect(_save_now)
	back_button.pressed.connect(close)


func bind(game: Game) -> void:
	_game = game


## Shown with the name prefilled.
func open() -> void:
	var map_text := MapJson.map_name(_game.map) if not _game.map.meta.is_empty() else Settings.map_type_name(_game.map.map_type)
	name_edit.text = ("%s · %s" % [map_text, SaveGame.wave_text(_game.waves.wave).to_lower()]).left(int(Config.SAVE["name_max"]))
	_overwrite = false
	refresh()
	open_dialog()


## The hint and the button as the name is now.
func refresh() -> void:
	var exists := SaveGame.exists(name_edit.text)
	save_button.text = "Save over it" if _overwrite else "Save"
	hint.text = "A save named \"%s\" exists already. Save over it?" % name_edit.text.strip_edges() if _overwrite else (
		"Saves only between waves. Every game also saves itself after each wave." if not exists else "A save with this name exists already.")
	hint.add_theme_color_override("font_color", UiTheme.BAD if _overwrite else UiTheme.MUTED)
	save_button.disabled = name_edit.text.strip_edges() == ""


func _save_now() -> void:
	var n := name_edit.text.strip_edges()
	if n == "":
		return
	if SaveGame.exists(n) and not _overwrite:
		_overwrite = true
		refresh()
		return
	var err := _game.save_named(n)
	if err != "":
		hint.text = "Couldn't save: %s" % err
		hint.add_theme_color_override("font_color", UiTheme.BAD)
		return
	close()
	toast_requested.emit("Game saved", UiTheme.GOOD)
