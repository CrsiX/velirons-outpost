class_name MarketShelf
extends OrientationBox
## One shelf of the market dialog (what the guild sells, what we sell, what
## the other players sell): its name beside the tiles (MarketTile) in
## landscape, above them in portrait. A thin rule parts the shelf's groups
## (goods, items, relics). The other players' shelf says so when it is empty.

## A tile was pressed.
signal tile_pressed(key: String)

const TileScene := preload("res://ui/dialogs/market_tile.tscn")

## The name's width beside the tiles (landscape), and a tile's height.
@export var label_width := 120.0
@export var tile_side := 76.0

## Key -> its tile, on this shelf.
var tiles: Dictionary[String, MarketTile] = {}

@onready var label: Label = %Label
@onready var flow: HFlowContainer = %Flow
@onready var empty_label: Label = %Empty


func _ready() -> void:
	super()
	for c in flow.get_children():
		if c != empty_label:
			flow.remove_child(c)
			c.free()  # (the scene's samples)


## The shelf's name, and its tiles from `shelf` (MarketDialog.entries), built anew.
func set_data(title: String, shelf: Array[Dictionary]) -> void:
	label.text = title
	for c in flow.get_children():
		if c != empty_label:
			flow.remove_child(c)
			c.queue_free()
	tiles.clear()
	empty_label.visible = shelf.is_empty()
	var group := -1
	for e: Dictionary in shelf:
		if group >= 0 and int(e["group"]) != group:
			var sep := VSeparator.new()
			sep.theme_type_variation = &"TileGroupRule"
			sep.custom_minimum_size = Vector2(0, tile_side * 0.8)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.add_child(sep)
		group = int(e["group"])
		var t: MarketTile = TileScene.instantiate()
		flow.add_child(t)
		t.set_data(e)
		var k := str(e["key"])
		t.pressed.connect(func() -> void: tile_pressed.emit(k))
		tiles[k] = t


## Laid out for `width` in all (the name beside the tiles in landscape).
func arrange(portrait: bool, width: float) -> void:
	label.custom_minimum_size = Vector2.ZERO if portrait else Vector2(label_width, tile_side)
	flow.custom_minimum_size.x = width - (0.0 if portrait else label_width + float(landscape_separation))
