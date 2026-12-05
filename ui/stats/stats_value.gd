class_name StatsValue
extends Label
## A Summary row's number for one village (a cell of the grid); in co-op the
## best of the row in gold.

## The best value of its row (co-op).
var best := false


func set_data(p_text: String, sub: bool, p_best: bool) -> void:
	text = p_text
	best = p_best
	theme_type_variation = &"MutedLabel" if sub else &"BodyLabel"
	if best:
		add_theme_color_override("font_color", UiTheme.GOLD)
	else:
		remove_theme_color_override("font_color")
