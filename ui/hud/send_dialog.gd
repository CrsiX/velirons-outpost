class_name SendDialog
extends Dialog
## Co-op help (docs/multiplayer-design.md): gold, food or building material by
## caravan to another village, less the help tax (Relics.help_tax). One row
## per resource (SendRow) picks the amounts; the "To:" button steps through
## the other villages. Opened from the Village tab's *Send resources...*.

## A command was refused (the Hud shows a toast).
signal failed(error: String)
## A caravan set off for `village_name` (the Hud shows a toast).
signal sent(village_name: String)

const RowScene := preload("res://ui/hud/send_row.tscn")

## Resource -> amount picked.
var amounts: Dictionary[String, int] = {"gold": 0, "food": 0, "materials": 0}
## The receiving village's id (-1: none).
var target := -1
## Resource -> its row.
var rows: Dictionary[String, SendRow] = {}

var _game: Game
var _village: Village
## A caravan was sent and waits for its answer: Send is off.
var _waiting := false

@onready var row_box: VBoxContainer = %Rows
@onready var target_button: Button = %Target
@onready var tax_label: Label = %Tax
@onready var send_button: Button = %Send


func _ready() -> void:
	super()
	for res: String in Economy.RESOURCES:
		var row: SendRow = RowScene.instantiate()
		row_box.add_child(row)
		row.set_data(res)
		row.stepped.connect(step.bind(res))
		rows[res] = row
	target_button.pressed.connect(func() -> void:
		target = _game.player_village.next_other(target)
		refresh())
	send_button.pressed.connect(_send)


func bind(game: Game) -> void:
	_game = game


## Sends from `v` (the local player's village); a new village closes it.
func bind_village(v: Village) -> void:
	if _village:
		_village.economy.changed.disconnect(refresh)
	_village = v
	v.economy.changed.connect(refresh)
	target = -1
	close()


func open() -> void:
	if target < 0 or _game.villages[target] == _village:
		target = _game.player_village.next_other(-1)
	open_dialog()
	refresh()


## Adds `n` of `res` (clamped to what the village has).
func step(n: int, res: String) -> void:
	amounts[res] = clampi(amounts[res] + n, 0, int(_village.economy.amount(res)))
	refresh()


## The amounts (never more than the village has), the target and what arrives.
func refresh() -> void:
	if not visible or _village == null:
		return
	var tax := Relics.help_tax(_game)
	var got: Array[String] = []
	for res: String in Economy.RESOURCES:
		amounts[res] = mini(amounts[res], int(_village.economy.amount(res)))
		rows[res].set_amount(amounts[res])
		if amounts[res] > 0:
			got.append("%d %s" % [floori(amounts[res] * (1.0 - tax)), "material" if res == "materials" else res])
	target_button.text = "To: %s   (tap to change)" % Hud.village_text(_game, target)
	var to_name := _game.villages[target].village_name if target >= 0 else "-"
	tax_label.text = "Tax %d %%: %s receives %s" % [roundi(tax * 100.0), to_name, ", ".join(got) if not got.is_empty() else "nothing yet"]
	send_button.disabled = got.is_empty() or target < 0 or _waiting


## Sends the caravan; Send stays off until the answer (a co-op client waits
## for the host), which closes the dialog or, refused, keeps the amounts.
func _send() -> void:
	var args := {"target": target}
	args.merge(amounts)
	var to_name := _game.villages[target].village_name
	_waiting = true
	refresh()
	_game.command("send_caravan", args, func(r: Dictionary) -> void:
		_waiting = false
		if r["ok"]:
			sent.emit(to_name)
			for res: String in amounts:
				amounts[res] = 0
			close()
		else:
			failed.emit(str(r["error"]))
		refresh())
