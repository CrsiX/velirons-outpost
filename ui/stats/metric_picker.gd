class_name MetricPicker
extends Control
## The Timeline's metric picker (StatsScreen): every metric as an icon
## (MetricButton) in as many columns as fit, so the whole grid is on the screen
## (no scrolling), shown under (or above) the button that opened it. It covers
## the screen: a tap outside the icons closes it.

## The player picked metric `i` (an index into StatsScreen.METRICS); the picker is closed.
signal picked(i: int)

const ButtonScene := preload("res://ui/stats/metric_button.tscn")

## The icons' columns at most, and the room one takes (with the gap).
@export var max_columns := 7
@export var cell := 62.0
## Its distance from the button that opened it and from the screen's edges.
@export var gap := 6.0
@export var edge := 8.0

## The icons, in METRICS' order.
var buttons: Array[MetricButton] = []

@onready var box: PanelContainer = %Box
@onready var grid: GridContainer = %Grid


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	for i in StatsScreen.METRICS.size():
		var b: MetricButton = ButtonScene.instantiate()
		grid.add_child(b)
		b.set_data(i)
		b.pressed.connect(func() -> void:
			close()
			picked.emit(i))
		buttons.append(b)
	gui_input.connect(_on_gui_input)


func _on_gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		close()


## Opens by `anchor` (a global rect), metric `selected` framed.
func open(anchor: Rect2, selected: int) -> void:
	var vp := size if size.x > 0.0 else get_viewport_rect().size
	grid.columns = clampi(int((vp.x - 40.0) / cell), 1, max_columns)
	for b in buttons:
		b.set_selected(b.metric == selected)
	visible = true
	box.reset_size()
	var s := box.get_combined_minimum_size()
	box.size = s
	var pos := Vector2(anchor.position.x, anchor.end.y + gap)
	if pos.y + s.y > vp.y - edge:  # (no room below: above it)
		pos.y = anchor.position.y - gap - s.y
	pos.x = clampf(pos.x, edge, maxf(vp.x - edge - s.x, edge))
	pos.y = clampf(pos.y, edge, maxf(vp.y - edge - s.y, edge))
	box.position = pos.floor()


func close() -> void:
	visible = false
