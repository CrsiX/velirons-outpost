class_name ConfirmDialog
extends Dialog
## Asks before something final (docs/ui-design.md §0): a title, the question,
## a confirm button and Cancel (or No) under it. No close button: Cancel and
## Esc close it. The question is a ConfirmRequest; one asked while another is
## open takes its place, and the earlier one is cancelled.
## Shown over every other menu, the settings too (a question asked from them).

## Width of the question at most (narrower when the screen is).
@export var text_width := 420.0

## The question open now; null while closed.
var request: ConfirmRequest

## The confirm button was pressed and its answer isn't known yet: the button
## is greyed out, and closing no longer cancels the question.
var _accepted := false

@onready var text: Label = %Text
@onready var yes_button: RichButton = %YesButton
@onready var no_button: Button = %NoButton


func _ready() -> void:
	super()
	yes_button.pressed.connect(_on_yes)
	no_button.pressed.connect(close)
	set_process(false)


func _process(_delta: float) -> void:
	# What it costs may have become too much, or affordable.
	_refresh_yes()


func _unhandled_key_input(event: InputEvent) -> void:
	if request and request.enter_confirms and event.is_action_pressed(&"confirm") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_on_yes()


## Asks `asked`, in place of a question still open.
func ask(asked: ConfirmRequest) -> void:
	title.text = asked.title
	title.add_theme_color_override("font_color", asked.title_color)
	text.text = asked.question
	yes_button.rich_text = asked.yes_text
	yes_button.theme_type_variation = &"DangerButton" if asked.danger else &"GoodButton"
	no_button.text = asked.no_text
	var cancelled := _replace_request(asked)
	_refresh_yes()
	# Over the dialog it was asked from, the settings too.
	get_parent().move_child(self, -1)
	open_dialog()
	# The variation and the label's wrapping settle a frame later.
	refit.call_deferred()
	if cancelled.is_valid():
		cancelled.call()


func close() -> void:
	var cancelled := _replace_request(null)
	super()
	if cancelled.is_valid():
		cancelled.call()


## The answer to the command that the `yes` of `asked` sent: `ok` closes the
## dialog, else the confirm button can be pressed again. Nothing if the
## dialog was closed or asked something else since.
func answered(asked: ConfirmRequest, ok: bool) -> void:
	if asked != request:
		return
	if ok:
		close()
		return
	_accepted = false
	_refresh_yes()


## `next` (null: none) is the question from now on. Returns what tells the
## earlier one that it was cancelled, for the caller to run once the dialog
## is up to date (it may ask again); empty if it was confirmed.
func _replace_request(next: ConfirmRequest) -> Callable:
	var cancelled := request.cancelled if request and not _accepted else Callable()
	request = next
	_accepted = false
	set_process(next != null)
	return cancelled


func _refresh_yes() -> void:
	yes_button.disabled = _accepted or (request.can_confirm.is_valid() and not request.can_confirm.call())


## The question as wide as `text_width`, less on a narrow screen.
func _fit() -> void:
	text.custom_minimum_size.x = minf(text_width, room().x - 16.0)
	super()


func _on_yes() -> void:
	if request == null or yes_button.disabled:
		return
	_accepted = true
	_refresh_yes()
	# Held here, as `yes` may close the dialog, which lets go of the request.
	var asked := request
	asked.yes.call()
