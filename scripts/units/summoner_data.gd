class_name SummonerData
extends MilitaryData
## A summoner kind (summoner, fire summoner, druid; SummonerBehavior): it
## summons elementals while enemies are near and has no attack of its own.
## Values in data/military/<id>.tres (see MilitaryData).

## What it summons (a SummonData id in data/summons/).
@export var summon: StringName = &""

@export_group("Stats")
## Seconds between summons.
@export var interval := Vector2.ZERO
## At most this many of its summons at once (rounded).
@export var max_summons := Vector2.ZERO
## Its summons' HP and damage: times their SummonData hp and damage.
@export var summon_hp := Vector2.ZERO
@export var summon_damage := Vector2.ZERO
## Each of its summons' blows roots the enemy for this many seconds (the
## druid's thornlings; then the enemy is immune for a while: SummonData
## root_immunity).
@export var root := Vector2.ZERO


func range_of(s: Stat) -> Vector2:
	match s:
		Stat.INTERVAL:
			return interval
		Stat.MAX_SUMMONS:
			return max_summons
		Stat.SUMMON_HP:
			return summon_hp
		Stat.SUMMON_DAMAGE:
			return summon_damage
		Stat.ROOT:
			return root
	return super(s)
