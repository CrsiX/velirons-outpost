class_name PersonRow
extends HBoxContainer
## One villager in the villager list (PeoplePanel): their picture, name, what
## they are doing (and their HP while hurt), View and Retire.

## View: move the view to them.
signal view_requested(c: Civilian)
## Retire: they leave the village for good (PeoplePanel asks first).
signal retire_requested(c: Civilian)

## The villager shown.
var civilian: Civilian
## What the status line says, without icons (IconTokens.plain_text).
var status_text := ""

@onready var icon: TextureRect = %Icon
@onready var name_label: Label = %NameLabel
@onready var status: RichTextLabel = %Status
@onready var view_button: Button = %View
@onready var retire_button: Button = %Retire


func _ready() -> void:
	view_button.pressed.connect(func() -> void: view_requested.emit(civilian))
	retire_button.pressed.connect(func() -> void: retire_requested.emit(civilian))


func set_data(c: Civilian) -> void:
	civilian = c
	icon.texture = Art.tex("unit_" + c.role)
	name_label.text = c.label().capitalize()
	view_button.tooltip_text = "Move the view to %s" % c.label()
	retire_button.tooltip_text = "%s leaves the village for good; their hut becomes free" % c.label().capitalize()
	refresh()


## The status line follows what they do and their HP.
func refresh() -> void:
	if not is_instance_valid(civilian):
		return
	var s := civilian.status_text()
	if civilian.hp < civilian.max_hp() - 0.5:
		s += "   {hp} %d / %d" % [ceili(civilian.hp), ceili(civilian.max_hp())]
	status_text = IconTokens.plain_text(s)
	status.text = IconTokens.bbcode(s, status.get_theme_font_size("normal_font_size"))
