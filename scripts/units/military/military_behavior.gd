class_name MilitaryBehavior
extends RefCounted
## What a military unit does at its post. One instance per unit, so a behavior
## can keep its own state (cooldowns, summons, ...).
##
## The "post" is whatever the unit acts from: a Tower (tower range, can't be
## hurt) or, out on a barracks sortie, the unit's own body (Soldier; own
## range). Both offer: game, village, act_center() (grid), act_range(),
## sight_radius(), face(grid), recoil(), muzzle_position(), outer_tile(), label().
## Melee units (barracks only) use this base: their fighting is the Soldier's.


## Called every frame while the unit is at work.
func tick(_post: Node, _unit: MilitaryUnit, _delta: float) -> void:
	pass


## Called when the unit stops (withdrawn, back on its bench, downed, its tower lost).
func on_leave(_post: Node, _unit: MilitaryUnit) -> void:
	pass


## Called when something stops it while it stays at its post (a witch's spell).
func interrupt(_post: Node, _unit: MilitaryUnit) -> void:
	pass


## Is it bound to one enemy, so that out on a sortie it stands and doesn't look
## for another (a Death Priest's ray)?
func is_focused() -> bool:
	return false


## What a co-op client needs to show what it is doing ([]: nothing).
func net_state() -> Array:
	return []


## Stat lines for panels and the army tab.
func info_lines(unit: MilitaryUnit) -> Array[String]:
	var out: Array[String] = []
	if unit.has_stat(MilitaryData.Stat.DAMAGE):
		out.append("Damage %.0f, every %.2f s" % [unit.stat(MilitaryData.Stat.DAMAGE), unit.stat(MilitaryData.Stat.COOLDOWN)])
	if unit.has_stat(MilitaryData.Stat.CRY):
		out.append("War cry every %.0f s: allies within %.1f tiles +%d%% attack speed for %.1f s" % [(unit.data() as WarriorData).cry_interval, (unit.data() as WarriorData).cry_radius, roundi(100.0 * unit.stat(MilitaryData.Stat.CRY)), unit.stat(MilitaryData.Stat.CRY_TIME)])
	if unit.has_stat(MilitaryData.Stat.RAGE):
		out.append("Rage: up to %.1fx as fast near 0 HP" % (1.0 / maxf(1.0 - unit.stat(MilitaryData.Stat.RAGE), 0.05)))
		out.append("Below %d%% HP it heals %d%% of the damage it deals" % [roundi(100.0 * (unit.data() as BerserkerData).lifesteal_below), roundi(100.0 * unit.stat(MilitaryData.Stat.LIFESTEAL))])
	if unit.role() == MilitaryData.Role.MELEE and unit.hits_flyers():
		out.append("Reaches flyers (reach %.1f tiles)" % unit.field_range())
	return out


## Enemies within `radius` tiles of the post that can be hit (not under
## water; and, given the `unit` that would go for them, only those its damage
## hurts), by the unit's targeting rule (Targeting: the default is nearest the
## village centre); low-priority ones (spider eggs) last; where the scenario
## says so, an octopus's arm holding one of ours first of all. Under "frost"
## the rule also weighs every enemy within the blast's radius beyond `radius`.
static func enemies_near(post: Node, radius: float, unit: MilitaryUnit = null) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var pool: Array[Enemy] = []
	var c: Vector2 = post.act_center()
	var rule := Targeting.rule(post.village, post, unit.data().targeting_better) if unit != null else "default"
	var beyond := Targeting.reach_beyond(rule, unit)
	for node in post.get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		var d := e.grid_pos.distance_to(c)
		if d > radius + maxf(beyond, 0.0) or not e.targetable():
			continue
		if beyond >= 0.0:
			pool.append(e)
		if d <= radius and (unit == null or unit.can_face(e)):
			out.append(e)
	var arms_first: bool = post.game.scenario != null and post.game.scenario.spec.arms_first
	var keys := Targeting.keys(rule, out, unit, pool)
	out.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		if arms_first and ArmBehavior.holds(a) != ArmBehavior.holds(b):
			return ArmBehavior.holds(a)  # (an octopus's arm with one of ours in its grip: cut it first)
		if a.low_priority() != b.low_priority():
			return b.low_priority()
		var ka: float = keys.get(a.get_instance_id(), 0.0)
		var kb: float = keys.get(b.get_instance_id(), 0.0)
		if ka != kb:
			return ka < kb
		return a.remaining() < b.remaining())
	return out
