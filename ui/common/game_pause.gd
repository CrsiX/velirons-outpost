class_name GamePause
extends RefCounted
## Pauses a game while a screen is open and puts it back to the speed it ran
## at when the screen closes (docs/ui-design.md §0). The settings, the library
## and the statistics each hold one and decide themselves when they pause.

## The game is paused by this hold now.
var active := false

var _game: Game
var _speed_before := 0


## Pauses `game`, remembering its speed (nothing if already held).
func hold(game: Game) -> void:
	if active:
		return
	_game = game
	_speed_before = game.speed_index
	active = true
	game.get_tree().paused = true


## Back to the speed from before hold(); the game's refusal if it refused,
## else "" (also when nothing was held).
func release() -> String:
	if not active:
		return ""
	active = false
	var r := _game.command("set_speed", {"index": _speed_before})
	return "" if r["ok"] else str(r["error"])
