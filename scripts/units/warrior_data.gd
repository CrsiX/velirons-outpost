class_name WarriorData
extends MilitaryData
## A kind with a war cry (the warrior): out on a sortie, at once and then
## every cry_interval s, every ally within cry_radius tiles (units out, tower
## units, summons, heroes, himself) is hasted by `cry` for `cry_time` s: all
## its attack, summon and heal timers run 1 + cry times as fast. One haste per
## unit, never stacked: an equal or stronger cry refills it, a weaker one
## counts once it has run out (Combat.war_cry). Values in
## data/military/<id>.tres (see MilitaryData).

@export var cry_interval := 0.0
@export var cry_radius := 0.0

@export_group("Stats")
@export var cry := Vector2.ZERO
@export var cry_time := Vector2.ZERO


func range_of(s: Stat) -> Vector2:
	match s:
		Stat.CRY:
			return cry
		Stat.CRY_TIME:
			return cry_time
	return super(s)
