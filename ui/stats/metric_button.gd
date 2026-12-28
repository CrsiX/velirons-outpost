class_name MetricButton
extends Button
## A Timeline metric (StatsFormat.METRICS) as just its icon, its name on hover.
## With the chevron (`drop`), it is the button that opens the metric picker.

## Its width as an icon alone, and with the chevron.
@export var icon_width := 56.0
@export var drop_width := 76.0

## Its metric (an index into StatsFormat.METRICS).
var metric := 0

@onready var icon_rect: TextureRect = %Icon
@onready var chevron: TextureRect = %Chevron


func set_data(i: int, drop := false) -> void:
	metric = i
	tooltip_text = StatsFormat.METRICS[i][0]
	icon_rect.texture = Art.tex(StatsFormat.METRICS[i][2])
	chevron.visible = drop
	custom_minimum_size.x = drop_width if drop else icon_width


func set_selected(on: bool) -> void:
	UiTheme.style_selected(self, on)
