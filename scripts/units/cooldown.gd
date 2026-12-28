class_name Cooldown
extends RefCounted
## The wait between two attacks of a unit, an elemental or an enemy
## (docs/military-design.md §6b). An attack can only come on a frame, so it
## comes a little late; that time is taken off the next wait, so that nobody
## attacks slower at a high game speed or a low frame rate.

## Seconds until the next attack; 0 or less: ready.
var left := 0.0

## The last tick's step.
var _step := 0.0


func _init(p_left := 0.0) -> void:
	left = p_left


## `step`: the frame's game time, times how fast the attacker's timers run.
func tick(step: float) -> void:
	left -= step
	_step = step


func is_ready() -> bool:
	return left <= 0.0


## Attacked: the next one is due after `time`. The time it came late counts
## only if the wait ended in the last tick. Whoever stood ready for longer had
## nobody to attack, and has nothing to catch up on.
func restart(time: float) -> void:
	var is_late := left <= 0.0 and left + _step > 0.0
	left = time + (left if is_late else 0.0)
	_step = 0.0
