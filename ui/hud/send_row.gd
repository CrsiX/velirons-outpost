class_name SendRow
extends HBoxContainer
## One resource in the send dialog (SendDialog): its icon, the amount picked
## and the step buttons (-50 ... +50, All).

## A step button was pressed: `step` to add (All: a very large number).
signal stepped(step: int)

## What "All" adds: more than any village holds (the dialog clamps it).
const ALL := 1 << 30

## Step -> its button (-50, -10, 10, 50, and ALL for All).
var step_buttons: Dictionary[int, Button] = {}

@onready var icon: TextureRect = %Icon
@onready var amount_label: Label = %Amount


func _ready() -> void:
	step_buttons = {-50: %Minus50, -10: %Minus10, 10: %Plus10, 50: %Plus50, ALL: %All}
	for step: int in step_buttons:
		step_buttons[step].pressed.connect(func() -> void: stepped.emit(step))


## Shows `res` ("gold", "food", "materials").
func set_data(res: String) -> void:
	name = res.capitalize()
	icon.texture = Art.tex("icon_" + res)


func set_amount(n: int) -> void:
	amount_label.text = str(n)
