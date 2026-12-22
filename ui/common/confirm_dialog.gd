class_name ConfirmDialog
extends Dialog
## Asks before something final (docs/ui-design.md §0): a title, the question,
## a confirm button and Cancel (or No) under it. No close button: Cancel and
## Esc close it. The caller's `yes` runs on the confirm button and closes the
## dialog itself when the action went through (a refused one leaves it open).
## A `yes` whose command waits for the co-op host's reply calls `wait` and
## later `answered`: the confirm button stays greyed out meanwhile.
## Shown over every other menu, the settings too (a question asked from them).

## Width of the question at most (narrower when the screen is).
@export var text_width := 420.0

var _yes := Callable()
## Whether the confirm button can be pressed now, checked every frame while
## open (resources come and go); empty: always.
var _can_confirm := Callable()
## Whether Enter presses the confirm button.
var _enter_confirms := false
## Counts asks and closes, so a late answer (`answered`) to an earlier
## question never closes a later one.
var _asked := 0
## A `yes` waits for its answer (`wait`): the confirm button is greyed out.
var _waiting := false

@onready var text: Label = %Text
@onready var yes_button: RichButton = %YesButton
@onready var no_button: Button = %NoButton


func _ready() -> void:
	super()
	yes_button.pressed.connect(_on_yes)
	no_button.pressed.connect(close)


## Asks `question` under `title_text` (in `color`). The confirm button says
## `yes_text` (icon tokens allowed), red when `danger`, else green, and runs
## `yes`; `can_confirm` (optional) greys it out while it returns false. The
## other button says `no_text`; with `enter_confirms` Enter presses the
## confirm button.
func ask(title_text: String, color: Color, question: String, yes_text: String, danger: bool, yes: Callable, can_confirm := Callable(), no_text := "Cancel", enter_confirms := false) -> void:
	title.text = title_text
	title.add_theme_color_override("font_color", color)
	text.text = question
	yes_button.rich_text = yes_text
	yes_button.theme_type_variation = &"DangerButton" if danger else &"GoodButton"
	no_button.text = no_text
	_yes = yes
	_can_confirm = can_confirm
	_asked += 1
	_waiting = false
	_enter_confirms = enter_confirms
	_refresh_yes()
	get_parent().move_child(self, -1)  # (over the dialog it was asked from, the settings too)
	open_dialog()
	refit.call_deferred()  # (the variation and the label's wrapping settle a frame later)


func close() -> void:
	_yes = Callable()
	_can_confirm = Callable()
	_asked += 1
	_waiting = false
	super()


## For a `yes` whose command is answered later: greys out the confirm button
## until `answered` is called with the number this returns.
func wait() -> int:
	_waiting = true
	_refresh_yes()
	return _asked


## The answer to the `yes` that `wait` returned `ticket` for: `ok` closes the
## dialog, else the confirm button can be pressed again. Nothing if the
## dialog was closed or asked something else since.
func answered(ticket: int, ok: bool) -> void:
	if ticket != _asked or not visible:
		return
	if ok:
		close()
		return
	_waiting = false
	_refresh_yes()


func _process(_delta: float) -> void:
	if visible:
		_refresh_yes()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and _enter_confirms and event.is_action_pressed(&"confirm") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_on_yes()


func _refresh_yes() -> void:
	yes_button.disabled = _waiting or (_can_confirm.is_valid() and not _can_confirm.call())


func _on_yes() -> void:
	if _yes.is_valid() and not yes_button.disabled:
		_yes.call()


## The question as wide as `text_width`, less on a narrow screen.
func _fit() -> void:
	text.custom_minimum_size.x = minf(text_width, room().x - 16.0)
	super()

