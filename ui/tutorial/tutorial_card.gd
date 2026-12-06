class_name TutorialCard
extends PanelContainer
## The tutorial's card (docs/tutorial-design.md §3.1): the step's title (a
## tick and green once it is done), what to do, a button for a step that goes
## on by it (the welcome's "Let's go"), "Step n of N" and Skip tutorial; the
## last step shows Play on / Back to title instead. Top left under the top
## bar; it keeps its place beside a panel open in that corner itself
## (Hud.corner_card_position), every frame while shown. The tutorial
## (Tutorial) fills it and listens to its signals.

## The step's button (the welcome's "Let's go").
signal go_pressed
## Skip tutorial: the tutorial asks first (TutorialSkipDialog).
signal skip_pressed
## The end card's Play on (true) or Back to title (false).
signal finish_pressed(play_on: bool)

## Its width in landscape; in portrait the screen's less `margin` on each side, up to `portrait_max_width`.
@export var landscape_width := 360.0
@export var portrait_max_width := 520.0
## From the screen's left edge, and from a panel beside it (landscape).
@export var margin := 10.0
## Under the top bar, a panel above it (portrait) or the placing hint.
@export var gap := 6.0

var hud: Hud

@onready var title_label: Label = %Title
@onready var text_label: Label = %Text
@onready var progress_label: Label = %Progress
@onready var go_button: Button = %GoButton
## Play on / Back to title, on the last step.
@onready var end_row: HBoxContainer = %EndRow
@onready var play_on_button: Button = %PlayOnButton
@onready var title_button: Button = %TitleButton
@onready var skip_button: Button = %SkipButton
@onready var _tick: TextureRect = %Tick


func _ready() -> void:
	visible = false  # (shown in the editor; the tutorial shows it)
	go_button.pressed.connect(go_pressed.emit)
	skip_button.pressed.connect(skip_pressed.emit)
	play_on_button.pressed.connect(finish_pressed.emit.bind(true))
	title_button.pressed.connect(finish_pressed.emit.bind(false))


## Places it under `p_hud`'s top bar (call after adding it to the HUD).
func bind(p_hud: Hud) -> void:
	hud = p_hud


func _process(_delta: float) -> void:
	if visible and hud != null:
		place()


## Step `index` (0-based) of `count`: its title and text; `button` ("": none)
## goes on; the last step shows the end row instead of Skip tutorial.
func show_step(index: int, count: int, title: String, text: String, button: String) -> void:
	title_label.text = title
	title_label.remove_theme_color_override("font_color")
	_tick.visible = false
	text_label.text = text
	progress_label.text = "Step %d of %d" % [index + 1, count]
	var last := index == count - 1
	end_row.visible = last
	skip_button.visible = not last
	go_button.visible = button != ""
	go_button.text = button
	if hud != null:
		place()  # (at once, its new height too)


## The step is done: a tick, the title green, "Well done!".
func show_done() -> void:
	_tick.visible = true
	title_label.add_theme_color_override("font_color", UiTheme.GOOD)
	progress_label.text = "Well done!"


## Top left under the top bar, beside a panel open in that corner.
func place() -> void:
	var w := minf(hud.ui_size().x - 2.0 * margin, portrait_max_width) if hud.is_portrait() else landscape_width
	custom_minimum_size.x = w
	size = Vector2(w, 0.0)
	position = hud.corner_card_position(margin, gap)
