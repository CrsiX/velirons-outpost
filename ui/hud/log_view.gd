class_name LogView
extends VBoxContainer
## The event log on screen (docs/ui-design.md): recent game events of the
## village shown (EventLog) as plain, slightly see-through text, no box, the
## newest at the bottom; each line fades out at the end of its life. Bottom
## left in landscape, across the bottom in portrait; the Hud says where (fit).
## Never catches taps. The lines are labels of the theme's `LogLabel` and its
## variations, which hold their colours and how see-through they are.

## The look (theme type) of a line by its level: debug, info, important.
const LEVEL_LOOKS: Array[StringName] = [&"LogDebugLabel", &"LogLabel", &"LogImportantLabel"]
## A line fades out over its last this many seconds.
const FADE := 3.0

## A line's height (a 15 px line with its outline).
@export var line_height := 23.0

var _events: EventLog
## How many lines fit (fit); at most EventLog.MAX_SHOWN.
var _room := EventLog.MAX_SHOWN
var _dirty := true
## The entries shown now, one per visible line.
var _shown: Array[Dictionary] = []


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
	if _events == null:
		return
	if _dirty:
		refresh()
	_fade()


## Puts the newest entries that fit into the lines.
func refresh() -> void:
	_dirty = false
	_shown = _events.visible_entries()
	if _shown.size() > _room:
		_shown = _shown.slice(_shown.size() - _room)
	while get_child_count() < _shown.size():
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.y = line_height
		add_child(l)
	for i in get_child_count():
		var l := get_child(i) as Label
		l.visible = i < _shown.size()
		if not l.visible:
			continue
		l.text = _shown[i]["text"]
		l.theme_type_variation = LEVEL_LOOKS[_shown[i]["level"]]


## The lines shown now.
func lines() -> Array[String]:
	var out: Array[String] = []
	for l in get_children():
		if (l as Label).visible:
			out.append((l as Label).text)
	return out


## Fades each line by its age. It runs every frame, so it only tints the lines:
## a theme override would make each one work out its look and size again.
func _fade() -> void:
	var now := _events.now()
	for i in _shown.size():
		var left := EventLog.LIFETIME - (now - float(_shown[i]["time"]))
		(get_child(i) as Label).self_modulate.a = clampf(left / FADE, 0.0, 1.0)


func _on_changed() -> void:
	_dirty = true
