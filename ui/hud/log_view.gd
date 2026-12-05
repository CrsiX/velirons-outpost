class_name LogView
extends VBoxContainer
## The event log on screen (docs/ui-design.md): recent game events of the
## village shown (EventLog) as plain, slightly see-through text, no box, the
## newest at the bottom; each line fades out at the end of its life. Bottom
## left in landscape, across the bottom in portrait; the Hud says where (fit).
## Never catches taps. The lines are labels of the theme's `LogLabel`.

## Line colours by level: debug, info, important (a state of each line).
const LEVEL_COLORS: Array[Color] = [Color("b8ab90"), Color("efe3c8"), Color("ff9a86")]
## How opaque a line is at most.
const ALPHA := 0.78
## A line fades out over its last this many seconds.
const FADE := 3.0

## A line's height (a 15 px line with its outline).
@export var line_height := 23.0

var _events: EventLog
## How many lines fit (fit); at most EventLog.MAX_SHOWN.
var _room := EventLog.MAX_SHOWN
var _dirty := true


## Shows `v`'s log (the local player's village).
func bind_village(v: Village) -> void:
	if _events:
		_events.changed.disconnect(_on_changed)
	_events = v.events
	_events.changed.connect(_on_changed)
	_dirty = true


## Between `top` and `bottom` (offsets from the bottom edge, negative), from
## the left edge to `right`: as many lines as fit, the newest kept.
func fit(left: float, right: float, top: float, bottom: float) -> void:
	offset_left = left
	offset_right = right
	offset_bottom = bottom
	var room := clampi(floori((bottom - top) / line_height), 0, EventLog.MAX_SHOWN)
	if room != _room:
		_room = room
		_dirty = true
	offset_top = bottom - line_height * room
	visible = room > 0


func _process(_delta: float) -> void:
	if _events and (_dirty or not _events.entries.is_empty()):
		refresh()  # (every frame while messages fade)


## The lines as they are now: the newest that fit, each faded by its age.
func refresh() -> void:
	_dirty = false
	var shown := _events.visible_entries()
	if shown.size() > _room:
		shown = shown.slice(shown.size() - _room)  # (only what fits, the newest)
	while get_child_count() < shown.size():
		var l := Label.new()
		l.theme_type_variation = &"LogLabel"
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.y = line_height
		add_child(l)
	var now := _events.now()
	for i in get_child_count():
		var l := get_child(i) as Label
		l.visible = i < shown.size()
		if not l.visible:
			continue
		var e: Dictionary = shown[i]
		l.text = e["text"]
		var fade := clampf((EventLog.LIFETIME - (now - float(e["time"]))) / FADE, 0.0, 1.0)
		l.add_theme_color_override("font_color", Color(LEVEL_COLORS[e["level"]], ALPHA * fade))


## The lines shown now.
func lines() -> Array[String]:
	var out: Array[String] = []
	for l in get_children():
		if (l as Label).visible:
			out.append((l as Label).text)
	return out


func _on_changed() -> void:
	_dirty = true
