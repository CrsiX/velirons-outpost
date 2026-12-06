class_name Journal
extends Control
## A page found in a scenario (docs/scenarios-design.md §7): a journal
## fragment, a letter, a logbook, shown over the game on parchment. Single
## player pauses meanwhile, the game grey behind it (like the settings), and
## goes on at the speed before; Close or Esc closes it (it is on the
## PopupStack). The runner adds it to the HUD (ScenarioRunner.show_journal).

signal closed

## The page's widest; on a narrower screen it keeps `margin` from each side.
@export var max_width := 560.0
@export var margin := 32.0

var game: Game
## The game's speed when it opened (Game.SPEEDS index), -1 while closed.
var _speed_before := -1

## Greys the game behind the page while it is paused.
@onready var gray: ColorRect = %Gray
@onready var close_button: Button = %CloseButton
@onready var _page: VBoxContainer = %Page
@onready var _title: Label = %Title
@onready var _text: Label = %Text


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	Layout.bleed(gray)  # (in the HUD's safe area: grey the whole screen)
	close_button.pressed.connect(close_page)
	resized.connect(_fit)
	PopupStack.register(self, close_page)


func bind(p_game: Game) -> void:
	game = p_game


func open(title: String, text: String) -> void:
	_title.text = title
	_text.text = text
	if not visible and not game.networked:
		_speed_before = game.speed_index
		game.apply_speed(Game.SPEEDS.find(0.0))
	gray.visible = _speed_before >= 0
	visible = true
	_fit()
	var flat := " ".join(Array(text.split("\n", false)).map(func(l: String) -> String: return l.strip_edges()))  # (one line in the log)
	game.events.info("%s: %s" % [title, flat.left(60) + ("..." if flat.length() > 60 else "")])


func close_page() -> void:
	if not visible:
		return
	visible = false
	gray.visible = false
	if _speed_before >= 0:
		game.apply_speed(_speed_before)
		_speed_before = -1
	closed.emit()


func title() -> String:
	return _title.text


func text() -> String:
	return _text.text


func _fit() -> void:
	_page.custom_minimum_size.x = minf(max_width, size.x - 2.0 * margin)
