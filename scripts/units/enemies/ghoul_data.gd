class_name GhoulData
extends EnemyData
## A ghoul (docs/enemies-design.md §10.17; Corpse, Waves.rise_ghoul): its corpse
## rises again while a living ghoul stays within wake_range for wake_time x a
## random factor in wake_jitter (x..y, rolled anew each time; x
## Combat.necro_slow in a High Priest's aura), with rise_hp x its max HP of
## before, at full HP; it joins the waker's wave. A ghoul killed by holy
## damage, or whose next max HP would be below min_hp (not scaled by
## difficulty), is laid to rest: its corpse never rises.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var wake_range := 0.0
@export var wake_time := 0.0
@export var wake_jitter := Vector2.ZERO
@export var rise_hp := 0.0
@export var min_hp := 0.0
