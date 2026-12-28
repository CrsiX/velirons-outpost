class_name StatsGraph
extends Control
## The Timeline's line graph (StatsTimeline's %Graph): time along the bottom,
## a faint line at each wave start with its number, one line per village in
## its colour. Hovering or tapping shows the values at that time. It draws
## itself (_draw); it clips what it draws. Its colours, font sizes and spacing
## are the theme's StatsGraph variation.

## A village's line; its dot while it has a single sample; the dot under the pointer.
@export var line_width := 2.5
@export var point_radius := 3.0
@export var hover_radius := 4.0

## {"name", "times", "marks", "lines": [{"name", "color", "values"}]} (StatsScreen.timeline_data).
var data: Dictionary = {}
## The sample under the pointer (-1: none).
var hover := -1


func set_data(d: Dictionary) -> void:
	data = d
	hover = -1
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) or event is InputEventScreenDrag:
		hover_at(event.position.x)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover >= 0:
		hover = -1
		queue_redraw()


## Picks the sample nearest to x (local).
func hover_at(x: float) -> void:
	var times: PackedFloat32Array = data.get("times", PackedFloat32Array())
	if times.is_empty():
		return
	var t := _time_at(x)
	var best := 0
	for i in times.size():
		if absf(times[i] - t) < absf(times[best] - t):
			best = i
	if best != hover:
		hover = best
		queue_redraw()


func _span() -> float:
	var times: PackedFloat32Array = data.get("times", PackedFloat32Array())
	return maxf(times[times.size() - 1] if not times.is_empty() else 0.0, 1.0)


func _top_value() -> float:
	var top := 0.0
	for l in data.get("lines", []):
		for v in (l["values"] as PackedFloat32Array):
			top = maxf(top, v)
	return nice_ceiling(top)


## A round number >= v for the top of the axis (1, 2, 5 × 10^n).
static func nice_ceiling(v: float) -> float:
	if v <= 0.0:
		return 1.0
	var mag := pow(10.0, floorf(log(v) / log(10.0)))
	for f in [1.0, 2.0, 5.0, 10.0]:
		if f * mag >= v:
			return f * mag
	return 10.0 * mag


func _plot() -> Rect2:
	var left := get_theme_constant(&"margin_left")
	var top := get_theme_constant(&"margin_top")
	var w := size.x - left - get_theme_constant(&"margin_right")
	var h := size.y - top - get_theme_constant(&"margin_bottom")
	return Rect2(left, top, maxf(w, 1.0), maxf(h, 1.0))


func _time_at(x: float) -> float:
	var r := _plot()
	return clampf((x - r.position.x) / r.size.x, 0.0, 1.0) * _span()


func _point(t: float, v: float, top: float) -> Vector2:
	var r := _plot()
	return Vector2(r.position.x + t / _span() * r.size.x, r.end.y - clampf(v / top, 0.0, 1.0) * r.size.y)


func _draw() -> void:
	var font := get_theme_default_font()
	var r := _plot()
	draw_rect(r, get_theme_color(&"plot_color"))
	var times: PackedFloat32Array = data.get("times", PackedFloat32Array())
	if times.size() < 1:
		return
	var top := _top_value()
	var axis_size := get_theme_font_size(&"axis_font_size")
	var axis_color := get_theme_color(&"axis_color")
	# Grid: 0, half and top.
	var value_x := get_theme_constant(&"value_left")
	var value_w := r.position.x - value_x - get_theme_constant(&"value_gap")
	for f in [0.0, 0.5, 1.0]:
		var y: float = r.end.y - f * r.size.y
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), get_theme_color(&"grid_color"))
		var value_pos := Vector2(value_x, y + get_theme_constant(&"value_baseline"))
		var value := StatsFormat.number(top * f)
		draw_string(font, value_pos, value, HORIZONTAL_ALIGNMENT_RIGHT, value_w, axis_size, axis_color)
	# Waves.
	var marks: Array = data.get("marks", [])
	var wave_size := get_theme_font_size(&"wave_font_size")
	var wave_color := get_theme_color(&"wave_font_color")
	var wave_w := get_theme_constant(&"wave_width")
	var step := maxi(1, ceili(marks.size() / maxf(r.size.x / get_theme_constant(&"wave_spacing"), 1.0)))
	for i in marks.size():
		var x := _point(float(marks[i][0]), 0.0, top).x
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), get_theme_color(&"wave_line_color"))
		if i % step == 0:
			var wave_pos := Vector2(x - wave_w / 2.0, r.position.y - get_theme_constant(&"wave_gap"))
			var wave := str(int(marks[i][1]))
			draw_string(font, wave_pos, wave, HORIZONTAL_ALIGNMENT_CENTER, wave_w, wave_size, wave_color)
	# Time along the bottom.
	var time_y := r.end.y + get_theme_constant(&"time_baseline")
	var time_w := get_theme_constant(&"time_width")
	var end_pos := Vector2(r.end.x - time_w, time_y)
	var end_time := StatsFormat.time(_span())
	draw_string(font, Vector2(r.position.x, time_y), "0:00", HORIZONTAL_ALIGNMENT_LEFT, -1, axis_size, axis_color)
	draw_string(font, end_pos, end_time, HORIZONTAL_ALIGNMENT_RIGHT, time_w, axis_size, axis_color)
	# The lines.
	for l in data.get("lines", []):
		var vals: PackedFloat32Array = l["values"]
		var pts := PackedVector2Array()
		for i in mini(vals.size(), times.size()):
			pts.append(_point(times[i], vals[i], top))
		if pts.size() >= 2:
			draw_polyline(pts, l["color"], line_width, true)
		elif pts.size() == 1:
			draw_circle(pts[0], point_radius, l["color"])
	# The values under the pointer.
	if hover >= 0 and hover < times.size():
		var x := _point(times[hover], 0.0, top).x
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), get_theme_color(&"hover_line_color"))
		var lines: Array = ["%s at %s" % [data.get("name", ""), StatsFormat.time(times[hover])]]
		var cols: Array = [get_theme_color(&"tooltip_font_color")]
		for l in data.get("lines", []):
			var vals: PackedFloat32Array = l["values"]
			if hover < vals.size():
				draw_circle(_point(times[hover], vals[hover], top), hover_radius, l["color"])
				var prefix := (str(l["name"]) + ": ") if data["lines"].size() > 1 else ""
				lines.append(prefix + StatsFormat.number(vals[hover]))
				cols.append(l["color"])
		var tip_size := get_theme_font_size(&"tooltip_font_size")
		var line_h := get_theme_constant(&"tooltip_line_height")
		var pad := get_theme_constant(&"tooltip_padding")
		var gap := get_theme_constant(&"tooltip_gap")
		var w := 0.0
		for s: String in lines:
			w = maxf(w, font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, tip_size).x)
		var box_y := r.position.y + get_theme_constant(&"tooltip_top")
		var box := Rect2(x + gap, box_y, w + 2 * pad, lines.size() * line_h + pad)
		if box.end.x > r.end.x:
			box.position.x = x - gap - box.size.x
		draw_rect(box, get_theme_color(&"tooltip_color"))
		for i in lines.size():
			var line_pos := box.position + Vector2(pad, get_theme_constant(&"tooltip_baseline") + i * line_h)
			draw_string(font, line_pos, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, tip_size, cols[i])
