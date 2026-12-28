class_name ConfirmRequest
extends RefCounted
## One question for the ConfirmDialog (`ask`): what it says and what its
## buttons do. Whoever asks sets the fields below that differ from the usual.

## In the title row, in `title_color`.
var title: String
var title_color := UiTheme.GOLD
var question: String
## On the confirm button (icon tokens allowed).
var yes_text: String
## On the other button.
var no_text := "Cancel"
## The confirm button is red, else green.
var danger := false
## Enter presses the confirm button.
var enter_confirms := false
## Runs on the confirm button. It closes the dialog itself, or, if its command
## is answered later, calls `ConfirmDialog.answered` then.
var yes: Callable
## Runs if the question goes away unconfirmed: Cancel, Esc, or another
## question asked in its place (optional).
var cancelled := Callable()
## Greys out the confirm button while it returns false (optional).
var can_confirm := Callable()


func _init(title_text: String, question_text: String, yes_button_text: String, on_yes: Callable) -> void:
	title = title_text
	question = question_text
	yes_text = yes_button_text
	yes = on_yes
