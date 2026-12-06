class_name InquisitorData
extends MilitaryData
## A hunter kind (the inquisitor; Soldier.pick_target). Its target: the lowest
## "effective distance" (real distance minus the bonus of the enemy's class)
## among enemies within the barracks' reach; a class's enemies farther than its
## max are ignored. Classes (Soldier.hunt_class): the witch, and the unholy
## (Enemy.is_unholy). It drops its fight only for an enemy at least
## hunt_switch tiles better. Values in data/military/<id>.tres (see MilitaryData).

## Witches: the bonus (x) in tiles, within at most (y) tiles.
@export var hunt_witch := Vector2.ZERO
## The unholy: the bonus (x) in tiles, within at most (y) tiles.
@export var hunt_unholy := Vector2.ZERO
@export var hunt_switch := 0.0


## The (bonus, max) of hunt class `c` ("witch", "unholy"); (0, 0) for any other.
func hunt_of(c: String) -> Vector2:
	match c:
		"witch":
			return hunt_witch
		"unholy":
			return hunt_unholy
	return Vector2.ZERO
