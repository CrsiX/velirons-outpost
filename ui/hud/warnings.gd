class_name Warnings
extends VBoxContainer
## The red warnings centred under the top bar, stacked when several show
## (docs/ui-design.md §8): the last stand, no builder, the food shortage. Each
## counts game seconds and checks itself a few times a second; paused time
## doesn't count. Never catches the pointer.

## Seconds between checks.
@export var interval := 0.25
## Below the top bar, and from the screen's edges (and the sidebar).
@export var below_top := 34.0
@export var margin := 20.0

var _game: Game
var _tick := 0.0
## Game seconds the build queue has waited with nobody to work on it.
var no_builder_for := 0.0

## The last stand's countdown while the town hall must be repaired
## (docs/village-design.md §3b), above the other two.
@onready var stand_warning: Label = %StandWarning
## Shown once the build queue has waited Config.NO_BUILDER_DELAY game seconds
## with nobody to work on it (no builder, and the hero alive but not building).
@onready var builder_warning: Label = %BuilderWarning
## A countdown over the last Config.STARVATION_WARNING s before a villager
## starves, with a tip how to fix it.
@onready var food_warning: Label = %FoodWarning


func _ready() -> void:
	# (shown in the editor; hidden until due)
	for l in [stand_warning, builder_warning, food_warning]:
		l.visible = false
	set_process(false)


func bind(game: Game) -> void:
	_game = game
	set_process(true)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		# The builder's warning waits game seconds, not while the game is paused.
		refresh(0.0 if get_tree().paused else interval - _tick)
		_tick = interval


## Checks every warning; `game_delta`: game seconds since the last check.
func refresh(game_delta := 0.0) -> void:
	no_builder_for = no_builder_for + game_delta if nobody_builds() else 0.0
	builder_warning.visible = no_builder_for >= Config.NO_BUILDER_DELAY
	food_warning.visible = food_warning_due()
	if food_warning.visible:
		food_warning.text = food_warning_text()
	stand_warning.visible = _game.player_village.last_stand_left() >= 0.0
	if stand_warning.visible:
		stand_warning.text = stand_warning_text()


## Under the top bar (`top`, its height), `right` kept free on the right (the sidebar).
func fit(top: float, right: float) -> void:
	offset_top = top + below_top
	offset_left = margin
	offset_right = -(right + margin)


## Work waiting, but nobody to do it?
func nobody_builds() -> bool:
	var h: Hero = _game.hero
	if _game.construction.queue.is_empty() or _game.population.count("builder") > 0:
		return false
	return h != null and not h.dead and h.effective_mode() != Hero.Mode.BUILD


## Out of food, and a villager starves within Config.STARVATION_WARNING s?
func food_warning_due() -> bool:
	var p := _game.population
	return p.starving and p.starve_left() <= Config.STARVATION_WARNING


## The food-shortage countdown with its tip, by what is missing:
## no farm -> build one; farms but no farmer -> recruit one; a free farm and a
## farmer without a farm -> assign them; all worked -> just the warning.
func food_warning_text() -> String:
	var farms: Array[Farm] = []
	for b in _game.world.buildings:
		if b is Farm and b.kind == "farm" and b.village == _game.player_village and b.working():
			farms.append(b)
	var tip := ""
	if farms.is_empty():
		tip = "Build a farm (Build tab)."
	elif _game.population.count("farmer") == 0:
		tip = "Recruit a farmer (Village tab)."
	elif farms.any(func(f: Farm) -> bool: return f.farmer == null) and not _game.population.free_farmers().is_empty():
		tip = "Assign a farmer to a farm (tap the farm)."
	var left := maxi(ceili(_game.population.starve_left()), 1)
	return "Food shortage: a villager starves in %d." % left + (" " + tip if tip != "" else "")


## The last stand's countdown, and what to do when the repair can't be paid.
func stand_warning_text() -> String:
	var v := _game.player_village
	var t := "Last stand: repair the %s within %d s, or the village falls." % [v.hall_text(), maxi(ceili(v.last_stand_left()), 1)]
	if v.stand_unpaid:
		t += " Not enough building material for the repair: buy some (tap the material counter)."
	return t
