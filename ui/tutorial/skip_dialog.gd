class_name TutorialSkipDialog
extends Dialog
## "Skip the tutorial?" (docs/tutorial-design.md §3.1): Play on in this
## village, Back to title, or Back to the tutorial (also Esc). The game is
## dimmed behind it and takes no taps meanwhile (`dims_screen`).

## Play on (true) or Back to title (false).
signal finish_pressed(play_on: bool)

## Width of the text at most (narrower when the screen is).
@export var text_width := 400.0

@onready var text: Label = %Text
@onready var play_on_button: Button = %PlayOnButton
@onready var title_button: Button = %TitleButton
@onready var back_button: Button = %BackButton


func _ready() -> void:
	super()
	play_on_button.pressed.connect(finish_pressed.emit.bind(true))
	title_button.pressed.connect(finish_pressed.emit.bind(false))
	back_button.pressed.connect(close)


## The text as wide as `text_width`, less on a narrow screen.
func _fit() -> void:
	text.custom_minimum_size.x = minf(text_width, room().x - 2.0 * 16.0)
	super()
