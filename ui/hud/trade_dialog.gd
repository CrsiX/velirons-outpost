class_name TradeDialog
extends Dialog
## Emergency trading (docs/village-design.md §2): gold for food or building
## material at a poor rate, one button per bundle (Config.EMERGENCY_TRADE).
## Opened by tapping the food or material counter in the top bar, for that
## good (`good`); tapping the same counter again closes it. The buttons follow
## the gold while it is open.

## A purchase was refused: `error` says why (the Hud shows a toast).
signal failed(error: String)

const BundleScene := preload("res://ui/common/rich_button.tscn")

## The good it trades: "food" or "materials".
var good := "materials"
## One per bundle in Config.EMERGENCY_TRADE["bundles"], in order.
var bundle_buttons: Array[RichButton] = []

var _game: Game
var _village: Village

@onready var rate_label: Label = %Rate
@onready var bundles: HBoxContainer = %Bundles


func _ready() -> void:
	super()
	for n: int in Config.EMERGENCY_TRADE["bundles"]:
		var b: RichButton = BundleScene.instantiate()
		b.custom_minimum_size = Vector2(0, 50)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bundles.add_child(b)
		b.pressed.connect(_buy.bind(n))
		bundle_buttons.append(b)
	_show(good)


func bind(game: Game) -> void:
	_game = game


## Trades for `v` (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		_village.economy.changed.disconnect(refresh)
	_village = v
	v.economy.changed.connect(refresh)
	refresh()


## Opens it for `good`, or closes it when it already shows that good.
func toggle(p_good: String) -> void:
	if visible and good == p_good:
		close()
		return
	_show(p_good)
	open_dialog()
	refresh()


## The buttons on while the village can pay for their bundle.
func refresh() -> void:
	if _village == null:
		return
	var sizes: Array = Config.EMERGENCY_TRADE["bundles"]
	var gold := int(Config.EMERGENCY_TRADE[good]["gold"])
	for i in bundle_buttons.size():
		bundle_buttons[i].disabled = not _village.economy.can_afford({"gold": gold * int(sizes[i])})


func _show(p_good: String) -> void:
	good = p_good
	var rate: Dictionary = Config.EMERGENCY_TRADE[good]
	var what := "food" if good == "food" else "building material"
	title.text = "Emergency trading: %s" % what
	rate_label.text = "%d %s for %d gold" % [int(rate["amount"]), what, int(rate["gold"])]
	var sizes: Array = Config.EMERGENCY_TRADE["bundles"]
	for i in bundle_buttons.size():
		bundle_buttons[i].rich_text = "+%d {%s}  (%d {gold})" % [int(rate["amount"]) * int(sizes[i]), good, int(rate["gold"]) * int(sizes[i])]
	refit()


func _buy(n: int) -> void:
	var r := _game.command("emergency_buy", {"good": good, "bundles": n})
	if not r["ok"]:
		failed.emit(str(r["error"]))
