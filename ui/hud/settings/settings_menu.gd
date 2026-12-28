class_name SettingsMenu
extends Control
## The settings, the game's pause menu (docs/ui-design.md): Continue, Save...,
## Load..., log level, UI size, the map's name or seed, Debug... (debug builds),
## Back to editor and Back to title (Leave game in co-op). Over every other
## menu. The single player or the co-op host pauses while it is open (greyed
## behind it in single player; in co-op the Hud's pause veil greys the game);
## for a co-op client the game keeps running. Closed, the game goes on at the
## speed it had. Save... and Debug... open dialogs in its place.

## Something to tell the player (the Hud shows a toast).
signal toast_requested(text: String, color: Color)

const DebugDialogScene := preload("res://ui/hud/settings/debug_dialog.tscn")
const DebugListScene := preload("res://ui/hud/settings/debug_list_dialog.tscn")
const SaveListScene := preload("res://ui/title/save_list.tscn")

## The saved games, for Load... (over the settings).
var save_list: SaveList
## Debug builds only (OS.is_debug_build), else null: the Debug page and its lists.
var debug_dialog: DebugDialog
var enemy_dialog: DebugListDialog
var item_dialog: DebugListDialog

var _game: Game
var _confirm: ConfirmDialog
var _pause := GamePause.new()

## Everything drawn before it (the map and the HUD) in grey, single player only.
@onready var gray: ColorRect = %Gray
## The settings' own box (hidden while one of its dialogs is open).
@onready var panel: PanelContainer = %Panel
@onready var continue_button: Button = %ContinueButton
@onready var save_button: Button = %SaveButton
@onready var load_button: Button = %LoadButton
@onready var log_button: Button = %LogButton
@onready var ui_size_button: Button = %UiSizeButton
## Not shown yet (English only so far): a flag per language.
@onready var language_button: Button = %LanguageButton
@onready var map_label: Label = %MapLabel
## "The game keeps running." (a co-op client).
@onready var note: Label = %Note
@onready var debug_button: Button = %DebugButton
## Back to the map editor (a game its Play started).
@onready var editor_button: Button = %EditorButton
@onready var title_button: Button = %TitleButton
@onready var save_dialog: SaveDialog = %SaveDialog


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	Layout.bleed(gray)
	PopupStack.register(self, close)
	continue_button.pressed.connect(close)
	save_button.pressed.connect(func() -> void:
		panel.visible = false
		save_dialog.open())
	load_button.pressed.connect(_choose_save)
	log_button.pressed.connect(func() -> void:
		_game.events.cycle_level()
		_game.events.debug("log level: %s" % _game.events.level_name())
		refresh())
	ui_size_button.pressed.connect(func() -> void:
		Settings.cycle_ui_scale()
		_game.events.debug("UI size: %s" % Settings.ui_scale_name())
		refresh())
	language_button.pressed.connect(func() -> void:
		Settings.cycle_language()
		_game.events.debug("language: %s" % Settings.language_name())
		refresh())
	editor_button.pressed.connect(func() -> void: _game.go_to_editor())
	title_button.pressed.connect(ask_back_to_title)
	debug_button.visible = OS.is_debug_build()  # (a debug export, or run from the editor; never a release export)
	save_dialog.closed.connect(_on_dialog_closed)
	save_dialog.toast_requested.connect(toast_requested.emit)
	save_list = SaveListScene.instantiate()
	add_child(save_list)


## `game` is the game it pauses and shows; `confirm` asks before leaving it.
func bind(game: Game, confirm: ConfirmDialog) -> void:
	_game = game
	_confirm = confirm
	save_dialog.bind(game)
	save_list.bind(confirm)
	if OS.is_debug_build():
		_build_debug()


## Pauses the game (the host), greys it out (single player) and shows the menu.
func open() -> void:
	if visible:
		return
	var pauses := _game.is_host_player()
	if pauses:
		_pause.hold(_game)
	gray.visible = pauses and not _game.networked  # (co-op: the pause veil, which spares the top bar)
	note.visible = not pauses
	title_button.text = "Leave game" if _game.networked else "Back to title"
	panel.visible = true
	refresh()
	visible = true
	_game.events.debug("open settings (game paused)" if pauses else "open settings")


## Back to the game at the speed it was running at before (Continue, Esc).
func close() -> void:
	if not visible:
		return
	visible = false
	for d: Dialog in [save_dialog, debug_dialog, enemy_dialog, item_dialog]:
		if d:
			d.close()
	panel.visible = true
	_game.events.debug("close settings")
	var err := _pause.release()
	if err != "":
		toast_requested.emit(err, UiTheme.BAD)


## "Back to title" / "Leave game": are you sure? (Esc: no, Enter: yes).
func ask_back_to_title() -> void:
	var title_text := "Leave game?" if _game.networked else "Back to title?"
	var request := ConfirmRequest.new(title_text, "Are you sure?", "Yes", func() -> void:
		_confirm.close()
		_game.go_to_title())
	request.title_color = UiTheme.BAD
	request.danger = true
	request.no_text = "No"
	request.enter_confirms = true
	_confirm.ask(request)


## The buttons' words and which of them show, as the game is now.
func refresh() -> void:
	log_button.text = "Log level: %s" % _game.events.level_name()
	ui_size_button.text = "UI size: %s" % Settings.ui_scale_name()
	if not _game.map.meta.is_empty():  # (a map from a file)
		map_label.text = "Map: %s  ·  %s" % [MapJson.map_name(_game.map), Settings.map_type_name(_game.map.map_type)]
		map_label.tooltip_text = "A map from a file (Singleplayer: Map: Custom...)"
	else:
		map_label.text = "Map: %s  ·  seed %d" % [Settings.map_type_name(_game.map.map_type), _game.map.seed_value]
	editor_button.visible = Settings.editor_play and not _game.networked
	var savable := _game.backdrop == null and not _game.tutorial_mode and not _game.is_client
	save_button.visible = savable
	var why := _game.save_error()
	save_button.disabled = why != ""
	save_button.tooltip_text = why if why != "" else "Save the game on this device"
	save_button.text = "Save... (between waves)" if _game.save_block() == Game.SaveBlock.WAVE else "Save..."
	load_button.visible = savable and not _game.networked and not Settings.editor_play
	language_button.icon = Art.tex(Settings.language_flag())
	language_button.tooltip_text = "Language: %s" % Settings.language_name()


func _process(_delta: float) -> void:
	if visible and panel.visible:
		refresh()  # (the log level (F3), saving between waves, ...)


func _choose_save() -> void:
	save_list.choose(false, func(path: String) -> void:
		var err := _game.load_save(path)
		if err != "":
			toast_requested.emit(err, UiTheme.BAD),
	Callable(), "Load a game", "Load", "Leave this game?", "Progress since the last save is lost.")


## The Debug page and its enemy and item lists (debug builds only).
func _build_debug() -> void:
	debug_dialog = DebugDialogScene.instantiate()
	enemy_dialog = DebugListScene.instantiate()
	enemy_dialog.list = "enemies"
	item_dialog = DebugListScene.instantiate()
	item_dialog.list = "items"
	for d: Dialog in [debug_dialog, enemy_dialog, item_dialog]:
		add_child(d)
		move_child(d, save_list.get_index())  # (the save list stays over everything)
	debug_dialog.bind(_game)
	enemy_dialog.bind(_game)
	item_dialog.bind(_game)
	debug_dialog.toast_requested.connect(toast_requested.emit)
	enemy_dialog.toast_requested.connect(toast_requested.emit)
	item_dialog.toast_requested.connect(toast_requested.emit)
	debug_button.pressed.connect(func() -> void:
		panel.visible = false
		debug_dialog.open())
	debug_dialog.closed.connect(_on_dialog_closed)
	debug_dialog.enemies_requested.connect(_open_list.bind(enemy_dialog))
	debug_dialog.items_requested.connect(_open_list.bind(item_dialog))
	enemy_dialog.closed.connect(_on_list_closed)
	item_dialog.closed.connect(_on_list_closed)


## The settings' box back when its dialog closes.
func _on_dialog_closed() -> void:
	panel.visible = true


## A debug list in place of the Debug page; the page back when it closes
## (unless the whole menu closed).
func _open_list(d: DebugListDialog) -> void:
	debug_dialog.visible = false
	d.open()


func _on_list_closed() -> void:
	if visible and not debug_dialog.visible:
		debug_dialog.open()
