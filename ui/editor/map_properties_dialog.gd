class_name MapPropertiesDialog
extends Dialog
## The map's name, author, description and type (docs/map-editor-design.md),
## also Save as (`save_after`: it saves to a new file then). OK / Save checks
## what was typed (the status line says what's wrong) and hands it on;
## Cancel, its X and Esc close it.

## OK (or Save) with what was typed, checked.
signal accepted(map_name: String, author: String, description: String, map_type: String, save_after: bool)
## What was typed can't be used: why.
signal failed(text: String)

## Width of its content at most (narrower when the screen is).
@export var content_width := 420.0

var _save_after := false

@onready var name_edit: LineEdit = %NameEdit
@onready var author_edit: LineEdit = %AuthorEdit
@onready var description_edit: TextEdit = %DescriptionEdit
@onready var type_edit: LineEdit = %TypeEdit
@onready var ok_button: Button = %OkButton
@onready var cancel_button: Button = %CancelButton


func _ready() -> void:
	super()
	ok_button.pressed.connect(_on_ok)
	cancel_button.pressed.connect(close)


## Opens it on map `m`'s properties; `save_after`: it is Save as.
func open(m: MapData, save_after: bool) -> void:
	_save_after = save_after
	title.text = "Save as" if save_after else "Map properties"
	ok_button.text = "Save" if save_after else "OK"
	name_edit.max_length = int(Config.EDITOR["name_max"])
	author_edit.max_length = int(Config.EDITOR["author_max"])
	type_edit.max_length = int(Config.EDITOR["map_type_max"])
	name_edit.text = str(m.meta.get("name", ""))
	author_edit.text = str(m.meta.get("author", ""))
	description_edit.text = str(m.meta.get("description", ""))
	type_edit.text = m.map_type
	open_dialog()


func _on_ok() -> void:
	var n := name_edit.text.strip_edges()
	var mt := type_edit.text.strip_edges()
	if n == "":
		failed.emit("The map needs a name")
		return
	if mt == "" or RegEx.create_from_string("^[A-Za-z0-9 _\\-]+$").search(mt) == null:
		failed.emit("The map type: letters, digits, spaces, _ and - only")
		return
	if description_edit.text.length() > int(Config.EDITOR["description_max"]):
		failed.emit("The description is too long")
		return
	close()
	accepted.emit(n, author_edit.text.strip_edges(), description_edit.text, mt, _save_after)


func _fit() -> void:
	body.custom_minimum_size.x = minf(content_width, room().x - 36.0)
	super()
