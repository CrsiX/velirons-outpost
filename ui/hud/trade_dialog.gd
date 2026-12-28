class_name TradeDialog
extends Dialog
## Emergency trading (docs/village-design.md §2): gold for food or building
## material at a poor rate, one button per bundle (Config.EMERGENCY_TRADE_*).
## Opened by tapping the food or material counter in the top bar, for that
## good (`good`); tapping the same counter again closes it. The buttons follow
## the gold while it is open.

## A purchase was refused: `error` says why (the Hud shows a toast).
signal failed(error: String)

const BundleScene := preload("res://ui/common/rich_button.tscn")

## The good it trades: food or materials.
var good := Economy.Res.MATERIALS
## One per bundle in Config.EMERGENCY_TRADE_BUNDLES, in order.
var bundle_buttons: Array[RichButton] = []

var _game: Game
var _village: Village

@onready var rate_label: Label = %Rate
@onready var bundles: HBoxContainer = %Bundles


func _ready() -> void:
	super()
	for n: int in Config.EMERGENCY_TRADE_BUNDLES:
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


## Opens it for `good`, or closes it when it already shows that good. A good
## there is no emergency trading for does nothing.
func toggle(p_good: Economy.Res) -> void:
	if not Config.EMERGENCY_TRADE_GOLD.has(p_good):
		return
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
	var gold: int = Config.EMERGENCY_TRADE_GOLD[good]
	for i in bundle_buttons.size():
		var price := Cost.make(gold * Config.EMERGENCY_TRADE_BUNDLES[i])
		bundle_buttons[i].disabled = not _village.economy.can_afford_cost(price)


func _show(p_good: Economy.Res) -> void:
	good = p_good
	var amount: int = Config.EMERGENCY_TRADE_AMOUNT[good]
	var gold: int = Config.EMERGENCY_TRADE_GOLD[good]
	var what := "food" if good == Economy.Res.FOOD else "building material"
	title.text = "Emergency trading: %s" % what
	rate_label.text = "%d %s for %d gold" % [amount, what, gold]
	var sizes := Config.EMERGENCY_TRADE_BUNDLES
	for i in bundle_buttons.size():
		bundle_buttons[i].rich_text = (
				"+%d {%s}  (%d {gold})" % [amount * sizes[i], Economy.id(good), gold * sizes[i]]
		)
	refit()


func _buy(n: int) -> void:
	var r := _game.command("emergency_buy", {"good": Economy.id(good), "bundles": n})
	if not r["ok"]:
		failed.emit(str(r["error"]))
