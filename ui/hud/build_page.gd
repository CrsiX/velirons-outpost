class_name BuildPage
extends DockPage
## The dock's Build tab: an entry per building the player can place, with its
## cost (greyed out while the village can't pay; hidden where the game doesn't
## allow it, Game.allows_building). A tap picks the building to place; a drag
## off the dock places it where it is let go (the Dock follows the press).

## An entry's button was tapped (Game.toggle_build, unless it was a drag).
signal build_pressed(kind: String)
## An entry's button went down: it may become a drag onto the map.
signal build_down(kind: String)

## The buildings offered, in order.
const KINDS: Array[String] = ["watchtower", "barracks", "farm", "camp", "lightstone", "training", "market", "stall"]

## Kind -> its entry.
var entries := {}
## Kind -> its entry's button.
var buttons := {}

@onready var grid: GridContainer = %Grid


func set_columns(n: int) -> void:
	grid.columns = n


func _build() -> void:
	for kind in KINDS:
		var spec := BuildingData.find(StringName(kind))
		var e := _entry(grid)
		e.set_data(Art.tex(spec.art), spec.display_name, spec.description, "Place  (%s)" % spec.cost.icons(), spec.art, game.player_village.banner_tint())
		e.button.tooltip_text = "Tap, then tap the map; or drag it onto the map"
		e.pressed.connect(func() -> void: build_pressed.emit(kind))
		e.button_down.connect(func() -> void: build_down.emit(kind))
		entries[kind] = e
		buttons[kind] = e.button


func _refresh() -> void:
	for kind: String in entries:
		(buttons[kind] as Button).disabled = not village.economy.can_afford_cost(BuildingData.find(StringName(kind)).cost)
		(entries[kind] as Control).visible = game.allows_building(kind)
