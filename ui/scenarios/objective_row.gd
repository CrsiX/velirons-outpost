class_name ObjectiveRow
extends HBoxContainer
## One of a scenario's objectives on its card (ScenarioCard): a dot while
## open, a tick once done (green), a cross once it can't be done any more
## (red), and its progress ("3 / 9") after its words.

## Its words without the progress.
var base_text := ""

@onready var tick: TextureRect = %Tick
@onready var cross: TextureRect = %Cross
@onready var dot: Label = %Dot
@onready var text_label: Label = %Text


func set_data(text: String) -> void:
	base_text = text
	text_label.text = text


func set_state(done: bool, detail: String, failed := false) -> void:
	tick.visible = done and not failed
	cross.visible = failed
	dot.visible = not done and not failed
	text_label.text = base_text + ("  (%s)" % detail if detail != "" and not done else "")
	text_label.add_theme_color_override("font_color", UiTheme.BAD if failed else (UiTheme.GOOD if done else UiTheme.TEXT))
