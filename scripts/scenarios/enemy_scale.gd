class_name EnemyScale
extends Resource
## A scenario's own enemy strength (Scenario.enemy_scale, applied through
## Settings.enemy_multiplier): what the enemies' hp, damage and spell damage
## are multiplied by instead of the difficulty's factor. Everything else
## (speed, loot) still takes the difficulty's. A scenario without one
## (null) uses the difficulty for everything.

@export var hp := 1.0
@export var damage := 1.0
@export var spell_damage := 1.0


static func make(p_hp: float, p_damage: float, p_spell_damage: float) -> EnemyScale:
	var s := EnemyScale.new()
	s.hp = p_hp
	s.damage = p_damage
	s.spell_damage = p_spell_damage
	return s
