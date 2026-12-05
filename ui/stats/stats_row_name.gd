class_name StatsRowName
extends HBoxContainer
## A Summary row's name, in the grid's first column: its icon (or a gap), the
## name; a sub-row indented and muted.

## The row's name.
var row_name := ""

@onready var icon: TextureRect = %Icon
@onready var name_label: Label = %RowName


## Shows row `r` ({"name", "icon", "sub"}, StatsScreen.summary_sections).
func set_data(r: Dictionary) -> void:
	row_name = str(r["name"])
	name_label.text = row_name
	var art: String = "" if r["sub"] else str(r["icon"])
	icon.texture = Art.tex(art) if art != "" and ResourceLoader.exists("res://art/%s.svg" % art) else null
	name_label.theme_type_variation = &"MutedLabel" if r["sub"] else &"BodyLabel"
