class_name SendUnitDialog
extends Dialog
## Co-op help: a reserve unit walks to another village and joins its army for
## good (docs/multiplayer-design.md). Opened from the Army tab's *Send...*
## beside *Upgrade selected*; the "To:" button steps through the other villages.

## A command was refused (the Hud shows a toast).
signal failed(error: String)
## The unit with id `unit_id`, named `unit_name`, set off for `village_name`
## (the Hud shows a toast and forgets the selected reserve card).
signal sent(unit_id: int, unit_name: String, village_name: String)

## The unit to send (null: closed).
var unit: MilitaryUnit
## The receiving village's id (-1: none).
var target := -1

var _game: Game
var _village: Village
## The unit was sent and waits for its answer: Go is off.
var _waiting := false

@onready var target_button: Button = %Target
@onready var go_button: Button = %Go


func _ready() -> void:
	super()
	target_button.pressed.connect(func() -> void:
		target = _game.player_village.next_other(target)
		refresh())
	go_button.pressed.connect(_send)


func bind(game: Game) -> void:
	_game = game


## Sends from `v` (the local player's village); a new village closes it.
func bind_village(v: Village) -> void:
	if _village:
		_village.army.changed.disconnect(refresh)
	_village = v
	v.army.changed.connect(refresh)
	target = -1
	close()


func open(u: MilitaryUnit) -> void:
	if u == null:
		return
	unit = u
	if target < 0 or _game.villages[target] == _village:
		target = _game.player_village.next_other(-1)
	open_dialog()
	refresh()


func close() -> void:
	unit = null
	super()


func refresh() -> void:
	if not visible:
		return
	if unit:
		title.text = "Send %s (level %d)" % [unit.display_name(), unit.level + 1]
	target_button.text = "To: %s   (tap to change)" % Hud.village_text(_game, target)
	go_button.disabled = not _sendable() or target < 0 or _waiting


## The unit is still in the reserve (it may have been stationed or sent meanwhile).
func _sendable() -> bool:
	return is_instance_valid(unit) and _village.army.reserve().has(unit)


## Sends the unit; Go stays off until the answer (a co-op client waits for
## the host), which closes the dialog or, refused, says why.
func _send() -> void:
	var nid := unit.nid
	var who := unit.display_name()
	var to_name := _game.villages[target].village_name
	_waiting = true
	refresh()
	_game.command("send_unit", {"unit": nid, "target": target}, func(r: Dictionary) -> void:
		_waiting = false
		if r["ok"]:
			sent.emit(nid, who, to_name)
			if visible and is_instance_valid(unit) and unit.nid == nid:
				close()
		else:
			failed.emit(str(r["error"]))
		refresh())
