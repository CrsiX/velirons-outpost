class_name StatsTimeline
extends VBoxContainer
## The statistics' Timeline tab (StatsScreen): the metric shown (its icon
## opens the picker, its name beside it), the graph (StatsGraph, which draws
## itself) and, with several villages, a legend in their colours.

## The metric's button was pressed: the screen opens the picker under it.
signal pick_pressed

const LegendScene := preload("res://ui/stats/stats_legend_entry.tscn")

@onready var pick_button: MetricButton = %PickButton
@onready var metric_label: Label = %MetricName
@onready var graph: StatsGraph = %Graph
@onready var legend: HFlowContainer = %Legend


func _ready() -> void:
	pick_button.pressed.connect(pick_pressed.emit)


## Shows metric `i`: the graph's `data` (StatsGraph.data); a legend entry per
## village in `villages` ({"name", "color"}) when there are several.
func set_data(i: int, data: Dictionary, villages: Array[Dictionary]) -> void:
	pick_button.set_data(i, true)
	metric_label.text = StatsScreen.METRICS[i][0]
	graph.set_data(data)
	for c in legend.get_children():
		legend.remove_child(c)
		c.queue_free()
	legend.visible = villages.size() > 1
	if villages.size() > 1:
		for v in villages:
			var l: StatsLegendEntry = LegendScene.instantiate()
			legend.add_child(l)
			l.set_data(str(v["name"]), v["color"])
