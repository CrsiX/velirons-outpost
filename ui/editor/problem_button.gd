class_name ProblemButton
extends Button
## One of the map's problems in the inspector (MapChecks): an error in red, a
## warning in yellow; pressing it shows its tile (none: it can't be pressed).


## Shows problem `p` ({"level", "text", "tile"}).
func set_data(p: Dictionary) -> void:
	var error: bool = p["level"] == "error"
	text = ("Error: " if error else "Warning: ") + str(p["text"])
	add_theme_color_override("font_color", UiTheme.BAD if error else UiTheme.WARN)
	disabled = (p["tile"] as Vector2i).x < 0
