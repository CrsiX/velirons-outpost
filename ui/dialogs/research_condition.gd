class_name ResearchCondition
extends HBoxContainer
## One condition of an advancement in the research dialog's details: a tick
## or a cross, and the condition, green once met.

const CHECK := preload("res://art/icon_check.svg")
const CROSS := preload("res://art/icon_no.svg")

@onready var mark: TextureRect = %Mark
@onready var label: Label = %Text


## `text`, met or not, wrapping at `w` (the row's width).
func set_data(text: String, met: bool, w: float) -> void:
	mark.texture = CHECK if met else CROSS
	label.text = text
	if met:
		label.add_theme_color_override("font_color", UiTheme.GOOD)
	else:
		label.remove_theme_color_override("font_color")
	ResearchDetails.wrap_label(label, w - mark.custom_minimum_size.x - get_theme_constant("separation"))
