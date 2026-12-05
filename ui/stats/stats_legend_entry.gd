class_name StatsLegendEntry
extends Label
## A village in the Timeline's legend (StatsTimeline): a square and its name, in its colour.


func set_data(village_name: String, color: Color) -> void:
	text = "■ " + village_name
	add_theme_color_override("font_color", color)
