class_name ChoiceButton
extends Button
## One choice of a ChoiceGrid (the map editor): its words, the current one framed.

## What choosing it picks.
var value: Variant


func set_data(p_value: Variant, label: String, current: bool) -> void:
	value = p_value
	text = label
	UiTheme.style_selected(self, current)
