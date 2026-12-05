class_name StatsVillageLabel
extends Label
## A village's name in its colour, over its Summary column (several villages).


func set_data(p_text: String, color: Color) -> void:
	text = p_text
	add_theme_color_override("font_color", color)
