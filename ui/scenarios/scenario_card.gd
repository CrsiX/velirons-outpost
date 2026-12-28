class_name ScenarioCard
extends PanelContainer
## A scenario's card (top left, under the top bar): the teaching card's title
## and text (a tick when it is done), a hint that comes up once when something
## goes wrong, and the scenario's objectives (ObjectiveRow) with a tick each.
## The heading folds it to a single line. The runner places it (`place`)
## whenever the HUD's corner changes; its height follows its content by itself.

const RowScene := preload("res://ui/scenarios/objective_row.tscn")

## Its width in landscape; in portrait the screen's less `margin` on each side, up to `portrait_max_width`.
@export var landscape_width := 360.0
@export var portrait_max_width := 520.0
## From the screen's left edge, and from a panel beside it (landscape).
@export var margin := 10.0
## Under the top bar, a panel above it (portrait) or the placing hint.
@export var gap := 6.0

var folded := false
## Objective id -> its ObjectiveRow, in order.
var rows := {}

## The width it was last placed with.
var _width := landscape_width

@onready var head: Button = %Head
@onready var body: VBoxContainer = %Body
## The teaching card (its title, tick and text); hidden while there is none.
@onready var lesson: VBoxContainer = %Lesson
@onready var _tick: TextureRect = %Tick
@onready var _title: Label = %Title
@onready var _text: Label = %Text
@onready var _hint: Label = %Hint
@onready var _goals: VBoxContainer = %Goals


func _ready() -> void:
	visible = false  # (shown in the editor; the runner shows it)
	head.pressed.connect(func() -> void: set_folded(not folded))
	minimum_size_changed.connect(_fit)
	# A hidden control's minimum size changes without the signal.
	visibility_changed.connect(_fit)


## Moves it to `at`, as wide as `room` (the HUD's width) allows.
func place(at: Vector2, room: float, portrait: bool) -> void:
	_width = minf(room - 2.0 * margin, portrait_max_width) if portrait else landscape_width
	_fit()
	position = at


func set_folded(on: bool) -> void:
	folded = on
	body.visible = not on
	head.icon = Art.tex("icon_collapse" if on else "icon_sheet_down")  # (the chevron points right, or down)
	# Its height at once: folded to the heading, or unfolded.
	_fit()


## The teaching card shown now; an empty title hides it (no card).
func show_lesson(title: String, text: String) -> void:
	lesson.visible = title != ""
	_title.text = title
	_title.remove_theme_color_override("font_color")
	_text.text = text
	_tick.visible = false


func lesson_done() -> void:
	_tick.visible = true
	_title.add_theme_color_override("font_color", UiTheme.GOOD)


## Whether the card shown now is ticked off (done).
func is_lesson_done() -> bool:
	return lesson.visible and _tick.visible


func lesson_title() -> String:
	return _title.text if lesson.visible else ""


func lesson_text() -> String:
	return _text.text


func set_lesson_text(t: String) -> void:
	_text.text = t


## A hint ("" hides it); unfolds the card so it is seen.
func show_hint(t: String) -> void:
	_hint.text = t
	_hint.visible = t != ""
	if t != "":
		set_folded(false)


func hint() -> String:
	return _hint.text if _hint.visible else ""


## The objectives: [{"id", "text"}], in order.
func set_objectives(list: Array[Dictionary]) -> void:
	for c in _goals.get_children():
		c.queue_free()
	rows.clear()
	for o in list:
		var row: ObjectiveRow = RowScene.instantiate()
		_goals.add_child(row)
		row.set_data(str(o["text"]))
		row.set_state(false, "")
		rows[o["id"]] = row


## Shows or hides one objective's row (one that appears later: "shown").
func show_objective(id: String, on: bool) -> void:
	if rows.has(id):
		(rows[id] as ObjectiveRow).visible = on


## One objective's state: done (ticked, green), failed (crossed, red: it
## can't be done any more) and its progress ("3 / 9").
func set_objective(id: String, done: bool, detail: String, failed := false) -> void:
	if rows.has(id):
		(rows[id] as ObjectiveRow).set_state(done, detail, failed)


## As wide as it was placed, and only as tall as its content.
func _fit() -> void:
	custom_minimum_size.x = _width
	size = Vector2(_width, 0.0)
