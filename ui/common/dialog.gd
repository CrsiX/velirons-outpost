class_name Dialog
extends PanelContainer
## The base dialog (docs/ui-design.md §0): a title row with a square close
## button on its right and a rule under it, then the body, where an inheriting
## scene puts its content (%Body). It joins the popup stack (PopupStack) by
## itself, so Esc closes it like its close button. Shown centred in its parent
## and kept clear of the parent's edges; it fits itself again when the parent
## is resized. Not a Godot Window (see the design doc).

## Emitted when it closes (its close button, Esc, or close()).
signal closed

## Room kept free around the dialog in its parent.
@export var screen_margin := 24.0

@onready var title: Label = %Title
@onready var close_button: Button = %CloseButton
@onready var body: VBoxContainer = %Body


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	close_button.pressed.connect(close)
	PopupStack.register(self, close)
	var parent := get_parent() as Control
	if parent:
		parent.resized.connect(refit)


## Shows it, sized and centred.
func open_dialog() -> void:
	visible = true
	refit()


## Hides it (what Esc and the close button do). Inheriting dialogs forget
## what they showed in an override and call this.
func close() -> void:
	if visible:
		visible = false
		closed.emit()


## Sized and centred again (the content or the screen changed).
func refit() -> void:
	if visible:
		_fit()


## The room its parent gives it, less the margins.
func room() -> Vector2:
	return get_parent_area_size() - Vector2(screen_margin, screen_margin) * 2.0


## At its content's size, centred. Inheriting dialogs that size their content
## to the room do that first, then call this.
func _fit() -> void:
	reset_size()
	position = ((get_parent_area_size() - size) / 2.0).max(Vector2(8, 8)).floor()
