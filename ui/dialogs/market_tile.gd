class_name MarketTile
extends Button
## A tile in the market dialog's shelves (MarketShelf): a round button with
## the art, the gold ring while selected, and its two badges sticking out past
## it: the amount or the time left at the bottom (`Amount`), the price at the
## top (`Price`; red: we pay, green: we get gold). "..." (to the armoury) and
## the next relic have no art.

## The tile's key in the dialog (MarketDialog.entries).
var key := ""

var _empty := false
var _selected := false

@onready var icon_rect: TextureRect = %Icon
@onready var amount_badge: PanelContainer = %Amount
@onready var amount_label: Label = %AmountText
@onready var price_badge: PanelContainer = %Price
@onready var price_label: Label = %PriceText


## Shows entry `e` (MarketDialog.entries): its art, badges and dimming.
func set_data(e: Dictionary) -> void:
	if key != str(e["key"]):
		key = str(e["key"])
		name = "Tile_" + key.replace(":", "_")
	var art := str(e["art"])
	_empty = art == ""
	icon_rect.visible = not _empty
	if not _empty:
		icon_rect.texture = Art.tex(art)
	icon_rect.modulate = Color(1, 1, 1, 0.4) if bool(e["dim"]) else Color.WHITE
	text = "..." if key == "more" else ""
	if key == "more":
		tooltip_text = "More in the armoury"
	var a := str(e["amount"])
	amount_badge.visible = a != ""
	amount_label.text = a
	price_badge.visible = int(e["price"]) >= 0
	price_label.text = str(int(e["price"]))
	price_badge.theme_type_variation = &"PriceBadgeGet" if bool(e["get"]) else &"PriceBadgePay"
	_style()


func set_selected(on: bool) -> void:
	_selected = on
	_style()


func _style() -> void:
	if _empty:
		theme_type_variation = &"MarketTileEmptySelected" if _selected else &"MarketTileEmpty"
	else:
		theme_type_variation = &"MarketTileSelected" if _selected else &"MarketTile"
