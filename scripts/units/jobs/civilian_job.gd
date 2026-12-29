class_name CivilianJob
extends RefCounted
## A villager's job as a small state machine, driven by its worker (a Civilian).
## Jobs are shared: the builder, explorer and gatherer each run one, and the
## hero runs the same jobs (a bit less efficiently) depending on its mode.

var w: Civilian


func bind(worker: Civilian) -> void:
	w = worker


## Advance the job; called from the worker's _tick.
func tick(_delta: float) -> void:
	pass


## The worker is about to run home from an enemy.
func on_evade() -> void:
	pass


## The worker got home safely after evading.
func after_evade() -> void:
	pass


## A loaded game (docs/save-design.md): the worker stands out in the field
## with its job's state as it was saved (what it carries, its claims) and
## asks once what to do from here. The same after a flee cut short, and for the
## hero with a load once her camp order is over.
func resume() -> void:
	pass


## Back to resting where the worker stands: gives back its claims and forgets
## its target, but keeps what it carries.
func reset() -> void:
	pass


## The worker died or switched jobs: a reset that lets go of its load too.
func release() -> void:
	reset()


## Carrying something to bring home (or to the market, the graveyard).
func has_load() -> bool:
	return false


## Resting, waiting for something to do.
func is_idle() -> bool:
	return true


func status() -> String:
	return "resting"


## Unexplored tile this job is heading for (explorers avoid each other's).
func exploring_target() -> Vector2i:
	return Vector2i(-1, -1)


## Puts `reward`, loot the worker carried, down where it stands: a sack to pick
## up again, on the nearest free tile (a sack on a building's tile would take
## that building's place on the map), on its own if there is none near.
func _put_down(reward: Dictionary) -> void:
	var at := ItemDrops.free_tile(w.game, w.current_tile())
	w.game.world.add_dropped_loot(at if at != Vector2i(-1, -1) else w.current_tile(), reward)
