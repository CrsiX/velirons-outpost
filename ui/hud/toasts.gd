class_name Toasts
extends VBoxContainer
## Short messages stacked under the top bar's warnings (Hud.toast), the newest
## at the bottom; a fifth pushes out the oldest. Centred over the map: beside
## the open sidebar, over everything while the tactical map covers it.

const ToastScene := preload("res://ui/hud/toast.tscn")

## How many show at most.
@export var max_shown := 4
## Below the top bar.
@export var below_top := 70.0


func _ready() -> void:
	for c in get_children():
		c.free()  # (the sample shown in the editor)


func add(text: String, color: Color = UiTheme.TEXT) -> void:
	var t: Toast = ToastScene.instantiate()
	add_child(t)
	t.set_data(text, color)
	if get_child_count() > max_shown:
		get_child(0).queue_free()


## Under the top bar (`top`, its height), `right` kept free on the right (the sidebar).
func fit(top: float, right: float) -> void:
	offset_top = top + below_top
	offset_left = 0.0
	offset_right = -right
