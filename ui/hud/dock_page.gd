class_name DockPage
extends VBoxContainer
## A page of the dock (BuildPage, VillagePage, ArmyPage): it follows the
## village shown and the game by itself (resources, people, army, buildings,
## waves, corpses: what its entries' costs, counts and locks depend on) and
## refreshes once per frame at most.

## A command was refused (the Hud shows a toast); the pages emit it.
@warning_ignore("unused_signal")
signal failed(error: String)

const EntryScene := preload("res://ui/hud/dock_entry.tscn")

var game: Game
var village: Village

var _queued := false


func bind(p_game: Game) -> void:
	game = p_game
	for sig: Signal in [game.waves.changed, game.corpses.changed]:
		sig.connect(queue_refresh)
	_build()


## Shows `v` (the local player's village).
func bind_village(v: Village) -> void:
	if village:
		for sig: Signal in _village_signals(village):
			sig.disconnect(queue_refresh)
	village = v
	for sig: Signal in _village_signals(v):
		sig.connect(queue_refresh)
	refresh()


## Refreshes once this frame is done.
func queue_refresh() -> void:
	if not _queued:
		_queued = true
		refresh.call_deferred()


## Entries side by side: one column, or `n` (a wide portrait screen).
func set_columns(_n: int) -> void:
	pass


func refresh() -> void:
	_queued = false
	if village != null:
		_refresh()


## A new entry in `grid`.
func _entry(grid: GridContainer) -> DockEntry:
	var e: DockEntry = EntryScene.instantiate()
	grid.add_child(e)
	return e


## Makes the entries (`game` is set).
func _build() -> void:
	pass


## Shows the village as it is now (`village` is set).
func _refresh() -> void:
	pass


func _village_signals(v: Village) -> Array[Signal]:
	return [v.economy.changed, v.population.changed, v.army.changed, v.construction.changed]
