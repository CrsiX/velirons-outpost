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
## Dims the rest of the screen while open and takes its clicks (a ScreenDim
## just under the dialog in its parent).
@export var dims_screen := false

const ScreenDimScene := preload("res://ui/common/screen_dim.tscn")

var _dim: Control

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
	visibility_changed.connect(_show_dim)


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


## For a dialog that uses the arrow keys, while another popup covers it: takes
## an arrow's press all the same, so it doesn't reach the camera and pan the
## map behind them. (The popup on top comes later in the tree: it had it first.)
func swallow_arrows(event: InputEvent) -> void:
	for a: StringName in [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]:
		if event.is_action(a):
			get_viewport().set_input_as_handled()
			return


## The dim (dims_screen) under it while it is shown, made the first time.
func _show_dim() -> void:
	if not dims_screen:
		return
	if _dim == null and visible:
		_dim = ScreenDimScene.instantiate()
		get_parent().add_child(_dim)
		tree_exiting.connect(_drop_dim, CONNECT_ONE_SHOT)
	if _dim:
		_dim.visible = visible
		if visible:  # (just under it)
			var at := get_index()
			get_parent().move_child(_dim, at if _dim.get_index() > at else at - 1)


## Leaving the tree: its dim goes with it.
func _drop_dim() -> void:
	if is_instance_valid(_dim):
		_dim.queue_free()
	_dim = null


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
