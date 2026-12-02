class_name EndScreen
extends ColorRect
## The end of a game (docs/ui-design.md): lost or won, or in co-op the session
## ended (the host left, the connection was lost). It dims the whole screen and
## takes every click; its box stays in the safe area. The main button goes on
## (Try again, Next scenario, Main menu ...); under it, as the game allows, Main
## menu, Load last save, Play again / Main menu and Statistics.

## Statistics was pressed (the Hud opens them over this screen).
signal stats_requested
## Loading the last save failed (a toast).
signal failed(error: String)

## It shows a won game (a scenario: its second button plays it again).
var won := false

var _game: Game
## What the main button does for the game shown.
var _main_action := Callable()

@onready var panel: PanelContainer = %Panel
@onready var title: Label = %Title
@onready var subtitle: Label = %Subtitle
@onready var main_button: Button = %MainButton
## A won scenario: Main menu, under the main button (Next scenario / Show campaign map).
@onready var title_button: Button = %TitleButton
@onready var load_button: Button = %LoadButton
@onready var menu_button: Button = %MenuButton
@onready var stats_button: Button = %StatsButton


func _ready() -> void:
	visible = false  # (shown in the editor; hidden until the game ends)
	Layout.bleed(self)  # (the dim covers the whole screen)
	Layout.inset(%Center)  # (the box stays clear of a phone's cutout)
	main_button.pressed.connect(func() -> void: _main_action.call())
	title_button.pressed.connect(func() -> void: _game.go_to_title())
	load_button.pressed.connect(_load_last_save)
	menu_button.pressed.connect(func() -> void:
		if won:  # (a scenario: Play again)
			_game.restart()
		else:
			_game.go_to_title())
	stats_button.pressed.connect(stats_requested.emit)


func bind(game: Game) -> void:
	_game = game


## The game is over: lost, or `won` (a scenario: then the main button plays
## the next scenario, or after the last one shows the campaign map; Main menu
## and Play again come under it).
func show_game_over(p_title: String, p_subtitle: String, p_won := false) -> void:
	title.text = p_title
	title.add_theme_color_override("font_color", UiTheme.GOOD if p_won else UiTheme.BAD)
	subtitle.text = p_subtitle
	var again_tutorial := _game.tutorial != null and _game.tutorial.active
	var next := p_won and not _game.networked and _game.scenario != null
	var last := next and Campaign.scenario(_game.scenario_number + 1) == null
	if next:
		main_button.text = "Show campaign map" if last else "Next scenario"
	else:
		main_button.text = "Main menu" if _game.networked or p_won else ("Try the tutorial again" if again_tutorial else "Try again")
	main_button.icon = (Art.tex("icon_campaign") if last else Art.tex("icon_next")) if next else null
	won = p_won
	title_button.visible = next
	menu_button.text = "Play again" if p_won else "Main menu"
	menu_button.visible = not _game.networked  # (networked: the main button is the way out)
	load_button.visible = not _game.networked and not _game.tutorial_mode and _game.backdrop == null and SaveGame.newest_of(_game.game_id) != ""
	stats_button.visible = _game.backdrop == null
	var game := _game
	if next:
		_main_action = func() -> void: game.play_next_scenario()
	elif _game.networked or p_won:
		_main_action = func() -> void: game.go_to_title()
	else:
		_main_action = func() -> void: game.restart(again_tutorial)
	visible = true


## Co-op: the session is over; the only way on is the main menu.
func show_session_ended(reason: String) -> void:
	title.text = reason
	title.add_theme_color_override("font_color", UiTheme.BAD)
	subtitle.text = "The game can't go on without the host."
	main_button.text = "Main menu"
	main_button.icon = null
	menu_button.visible = false  # (the main button already goes there)
	title_button.visible = false
	load_button.visible = false
	var game := _game
	_main_action = func() -> void: game.go_to_title()
	visible = true


func _load_last_save() -> void:
	var err := _game.load_save(SaveGame.newest_of(_game.game_id))
	if err != "":
		failed.emit(err)
