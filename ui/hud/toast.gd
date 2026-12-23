class_name Toast
extends Label
## One short message over the map (Toasts.add): it stays a moment, then fades
## out and frees itself. Never catches the pointer.

## Seconds it stays, then how long it fades (real time, whatever the game speed).
@export var stay := 1.8
@export var fade := 0.6


## Shows `text` in `color` (a run-time state: good, bad, gold, muted) and starts fading.
func set_data(p_text: String, color: Color) -> void:
	text = p_text
	add_theme_color_override("font_color", color)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(stay)
	tw.tween_property(self, "modulate:a", 0.0, fade)
	tw.tween_callback(queue_free)
