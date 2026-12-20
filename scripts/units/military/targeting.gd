class_name Targeting
extends RefCounted
## Which enemy a unit goes for first (docs/advancements-design.md §5). The
## default for everyone is the one nearest the village centre
## (Enemy.remaining). A village with Better targeting gives every tower's unit
## (and its elementals) the rule of its kind (MilitaryData.targeting_better,
## SummonData.targeting_better); with
## Manual targeting every tower has a switch (Tower.targeting) its unit and its
## elementals follow. Barracks sorties keep the default. Scenario overrides (an
## octopus's arm holding one of ours) and spider eggs last stay above any rule
## (MilitaryBehavior.enemies_near).


## The rule for a unit or summon whose kind's Better targeting rule is
## `better` (its data's targeting_better), acting from `post` (a Tower, or a
## Soldier out of its barracks; null: none).
static func rule(v: Village, post: Node, better: String) -> String:
	if v == null or not (post is Tower):
		return "default"
	match v.targeting():
		"manual":
			return (post as Tower).targeting
		"better":
			return better
	return "default"


## Sort keys of `foes` by `rule` (lower goes first; ties: nearest the centre):
## enemy instance id -> key. `unit`: who would shoot; for the "frost" rule,
## `pool` holds every enemy its blast could reach (MilitaryBehavior.enemies_near
## gathers them within the post's range plus the blast's radius).
static func keys(rule: String, foes: Array, unit: MilitaryUnit = null, pool: Array[Enemy] = []) -> Dictionary:
	var out := {}
	if rule == "default":
		return out
	var r := float(Config.TARGETING_GROUP_RADIUS)
	for node in foes:
		var e := node as Enemy
		var k := 0.0
		match rule:
			"weakest":
				k = e.hp + e.mount_hp()
			"strongest":
				k = -(e.hp + e.mount_hp())
			"fastest":
				k = -e.speed
			"frost":
				k = -slow_gained(unit, e, pool)
			"group":
				for other in foes:
					if other != e and (other as Enemy).grid_pos.distance_to(e.grid_pos) <= r:
						k -= 1.0
			"pushable":
				k = 0.0 if e.can_be_pushed() else 1.0
			"unholy":
				k = 0.0 if e.is_unholy() else 1.0
			"support":
				k = 0.0 if e.data().support else 1.0
		out[e.get_instance_id()] = k
	return out


## How far beyond its post's range `unit`'s targeting looks under `rule`:
## the frost blast's radius for "frost", else -1 (nothing beyond).
static func reach_beyond(rule: String, unit: MilitaryUnit) -> float:
	if rule != "frost" or unit == null or not unit.has_stat(MilitaryData.Stat.SPLASH):
		return -1.0
	return unit.stat(MilitaryData.Stat.SPLASH)


## Whether a unit under `rule` picks its target only when it shoots (the
## "frost" sum is too dear to work out every frame; RangedBehavior).
static func picks_on_shot(rule: String) -> bool:
	return rule == "frost"


## The ice mage's rule (docs/advancements-design.md §5): how much slow
## `unit`'s frost blast on `e` would add, summed over `others` (`e` among
## them): each one's slowdown there minus the one it walks with now (never
## below 0), times its unslowed speed. Only strength counts, not a running
## slow's time left. Like the blast (Combat.hit), it counts only what can be
## targeted: never the dead or a faded ghost, as candidate or in a blast.
static func slow_gained(unit: MilitaryUnit, e: Enemy, others: Array[Enemy]) -> float:
	if unit == null or not e.targetable() or not unit.has_stat(MilitaryData.Stat.SLOW):
		return 0.0
	var r := unit.stat(MilitaryData.Stat.SPLASH) if unit.has_stat(MilitaryData.Stat.SPLASH) else 0.0
	var full := unit.stat(MilitaryData.Stat.SLOW)
	var edge := unit.attack_data().slow_edge_share
	var sum := 0.0
	for o in others:
		var d := o.grid_pos.distance_to(e.grid_pos)
		if d > r or not o.targetable():
			continue
		var gain := o.slow_factor() - Combat.frost_at(full, edge, r, d)
		if gain > 0.0:
			sum += gain * o.unslowed_speed()
	return sum
