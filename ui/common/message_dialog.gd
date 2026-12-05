class_name MessageDialog
extends Dialog
## A message with an OK under it (the map editor: why a map can't be played or
## read). OK, its X and Esc close it.

## Width of the text at most (narrower when the screen is).
@export var text_width := 420.0

@onready var text: Label = %Text
@onready var ok_button: Button = %OkButton


func _ready() -> void:
	super()
	ok_button.pressed.connect(close)


## Shows `message` under `title_text`.
func show_message(title_text: String, message: String) -> void:
	title.text = title_text
	text.text = message
	open_dialog()
	refit.call_deferred()  # (the label's wrapping settles a frame later)


func _fit() -> void:
	text.custom_minimum_size.x = minf(text_width, room().x - 36.0)
	super()
