class_name SupportData
extends MilitaryData
## A support kind (the High Priest; SupportBehavior, docs/acolyte-design.md):
## no attack, only a weak melee counter-strike (damage / cooldown) when hit in
## melee. Its aura: allies within reach (on a tower the tower's range, out of
## the barracks on a sortie its own field_range) deal +aura x damage (the
## strongest aura counts, never stacked). Values in data/military/<id>.tres
## (see MilitaryData).

## Necromancers in its aura, or raising a corpse in it, take this many times as long.
@export var necro_slow := 1.0

@export_group("Stats")
## The damage its aura adds (a share).
@export var aura := Vector2.ZERO
## Units downed on a barracks bench in its aura revive this many times as fast.
@export var revive := Vector2.ZERO


func range_of(s: Stat) -> Vector2:
	match s:
		Stat.AURA:
			return aura
		Stat.REVIVE:
			return revive
	return super(s)
