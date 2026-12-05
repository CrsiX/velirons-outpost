class_name MetricButton
extends Button
## A Timeline metric (StatsScreen.METRICS) as just its icon, its name on hover.
## With the chevron (`drop`), it is the button that opens the metric picker.

## Its metric (an index into StatsScreen.METRICS).
var metric := 0

@onready var icon_rect: TextureRect = %Icon
@onready var chevron: TextureRect = %Chevron


func set_data(i: int, drop := false) -> void:
	metric = i
	tooltip_text = StatsScreen.METRICS[i][0]
	icon_rect.texture = Art.tex(StatsScreen.METRICS[i][2])
	chevron.visible = drop
	custom_minimum_size.x = 76.0 if drop else 56.0


func set_selected(on: bool) -> void:
	UiTheme.style_selected(self, on)
