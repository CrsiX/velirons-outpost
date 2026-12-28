class_name Errand
extends Node
## What a scenario has some enemies do instead of going for the village
## (Enemy.errand; scenario 9's LegionCompany).


## Called when `_enemy`'s walk ends. True: the errand took care of it, and the
## end of the path it was given isn't a gate.
func on_path_end(_enemy: Enemy) -> bool:
	return false


## True while the siege leaves `_enemy` alone (it goes its own way inside).
func holds(_enemy: Enemy) -> bool:
	return false
