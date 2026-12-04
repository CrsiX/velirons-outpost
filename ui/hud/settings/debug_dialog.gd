class_name DebugDialog
extends Dialog
## The Debug page (debug builds only, OS.is_debug_build): cheats as commands
## (Commands._debug), so they work for a co-op client too. At once, no
## confirmation; only a refusal shows (a toast). Spawn enemy... and Give
## item... ask the settings for their lists (DebugListDialog).

## Something to tell the player (the Hud shows a toast).
signal toast_requested(text: String, color: Color)
## Spawn enemy... was pressed.
signal enemies_requested
## Give item... was pressed.
signal items_requested

var _game: Game

@onready var spawn_button: Button = %SpawnButton
@onready var items_button: Button = %ItemsButton
## The web build only (no file to look at in a browser).
@onready var log_button: Button = %LogButton
@onready var back_button: Button = %BackButton


func _ready() -> void:
	super()
	for e: Array in [[%GoldButton, "gold"], [%FoodButton, "food"], [%MaterialsButton, "materials"],
			[%XpButton, "xp"], [%RevealButton, "reveal"], [%UnlockButton, "unlock"]]:
		var b: Button = e[0]
		b.pressed.connect(_command.bind({"what": e[1]}))
	spawn_button.pressed.connect(enemies_requested.emit)
	items_button.pressed.connect(items_requested.emit)
	log_button.pressed.connect(func() -> void: _game.game_log.download())
	back_button.pressed.connect(close)


func bind(game: Game) -> void:
	_game = game


func open() -> void:
	items_button.visible = _game.items_enabled()
	log_button.visible = OS.has_feature("web") and _game.game_log != null and _game.game_log.active()
	open_dialog()


func _command(args: Dictionary) -> void:
	var r := _game.command("debug", args)
	if not r.get("ok", false):
		toast_requested.emit(str(r.get("error", "Failed")), UiTheme.BAD)
