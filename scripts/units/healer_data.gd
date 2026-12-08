class_name HealerData
extends MilitaryData
## A healer kind (the Healing Mage; HealerBehavior): no damage, it heals every
## allied unit and hero around it (not summons). Values in
## data/military/<id>.tres (see MilitaryData).

@export_group("Stats")
## HP it heals each ally, every cooldown seconds.
@export var heal := Vector2.ZERO
## Tiles it heals around itself off a tower (on one, the tower's range).
@export var radius := Vector2.ZERO


func range_of(s: Stat) -> Vector2:
	match s:
		Stat.HEAL:
			return heal
		Stat.RADIUS:
			return radius
	return super(s)
