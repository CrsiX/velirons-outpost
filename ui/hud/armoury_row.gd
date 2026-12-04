class_name ArmouryRow
extends HBoxContainer
## One item or relic in the armoury dialog (ArmouryDialog): its icon, name (a
## count for copies) and text, and its buttons: the action (Put on / Take off;
## none for relics) and *Sell...* (to the market dialog).

## The action button was pressed.
signal action_pressed(id: String)
## *Sell...* was pressed.
signal sell_pressed(id: String)

## The item or relic shown (Config.ITEMS / Config.RELICS key).
var id := ""

@onready var icon: TextureRect = %Icon
@onready var name_label: Label = %Name
@onready var desc_label: Label = %Desc
@onready var buttons: HBoxContainer = %Buttons
@onready var action_button: Button = %Action
@onready var sell_button: Button = %Sell


func _ready() -> void:
	action_button.pressed.connect(func() -> void: action_pressed.emit(id))
	sell_button.pressed.connect(func() -> void: sell_pressed.emit(id))


## Shows `p_id` (`copies` of it). `action`: the action button's words ("" for
## none), `off` greys it out and `why` says why. `sell`: *Sell...* is offered;
## `sell_error` says why it can't be sold now ("" if it can).
func set_data(p_id: String, copies: int, action: String, off: bool, why: String, sell: bool, sell_error: String) -> void:
	id = p_id
	name = "Item_" + p_id
	var relic := Config.RELICS.has(p_id)
	var it: Dictionary = Config.RELICS[p_id] if relic else Config.ITEMS[p_id]
	icon.texture = Art.tex(Config.relic_icon(p_id) if relic else Config.item_icon(p_id))
	name_label.text = str(it["name"]) + ("  x%d" % copies if copies > 1 else "")
	var d := str(it["desc"])
	if relic:
		d = d.substr(0, 1).to_upper() + d.substr(1) + "."
	desc_label.text = d
	action_button.visible = action != ""
	action_button.text = action
	action_button.disabled = off
	action_button.tooltip_text = why
	sell_button.visible = sell
	sell_button.disabled = sell_error != ""
	sell_button.tooltip_text = sell_error if sell_error != "" else "At the marketplace"
	buttons.visible = action != "" or sell


## The text column's width (the dialog's content width less the icon).
func set_width(w: float) -> void:
	desc_label.custom_minimum_size.x = w
	buttons.custom_minimum_size.x = w
