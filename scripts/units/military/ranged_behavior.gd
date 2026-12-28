class_name RangedBehavior
extends MilitaryBehavior
## Archers, crossbowmen, swiftbowmen and the damage-dealing mages: shoots the
## enemy in range that is closest to reaching its gate, with the unit's attack
## (AttackData: arrows, bolts, orbs, fireballs, frost, warp).

var _cooldown := Cooldown.new(0.3)
## The enemy it last shot at: under a rule that picks only when it shoots
## (Targeting.picks_on_shot), it keeps facing it in between.
var _aim: Enemy = null


func tick(post: Node, unit: MilitaryUnit, delta: float) -> void:
	_cooldown.tick(delta * unit.rate(post.game, post.act_center()))
	if not _cooldown.is_ready() and Targeting.picks_on_shot(Targeting.rule(post.village, post, unit.data().targeting_better)):
		if is_instance_valid(_aim) and _aim.targetable():
			post.face(_aim.grid_pos)
		return
	var targets := enemies_near(post, post.act_range(), unit)
	if targets.is_empty():
		return
	var target := targets[0]
	_aim = target
	post.face(target.grid_pos)
	if _cooldown.is_ready():
		_cooldown.restart(unit.stat(MilitaryData.Stat.COOLDOWN))
		Combat.attack(post.game, unit, post.muzzle_position(), target, post)
		post.recoil()


func info_lines(unit: MilitaryUnit) -> Array[String]:
	var out := super.info_lines(unit)
	var splash := unit.has_stat(MilitaryData.Stat.SPLASH)
	if splash and unit.attack_data().splash_share > 0.0:
		out.append("Explodes: %d%% damage to others within %.1f tiles" % [roundi(100.0 * unit.attack_data().splash_share), unit.stat(MilitaryData.Stat.SPLASH)])
	if unit.has_stat(MilitaryData.Stat.SLOW):
		out.append("Slows the enemy hit to %d%% speed for %.1f s" % [roundi(100.0 * unit.stat(MilitaryData.Stat.SLOW)), unit.stat(MilitaryData.Stat.SLOW_TIME)])
		if splash:
			out.append("Frost blast: slows everyone within %.1f tiles too, to %d%% speed at the edge (%d%% of the slowdown)"
				% [unit.stat(MilitaryData.Stat.SPLASH), roundi(100.0 * Combat.frost_factor(unit, unit.stat(MilitaryData.Stat.SPLASH))), roundi(100.0 * unit.attack_data().slow_edge_share)])
	if unit.has_stat(MilitaryData.Stat.PUSH):
		out.append("Throws the enemy hit %.1f tiles back" % unit.stat(MilitaryData.Stat.PUSH))
	out.append("Own range (outside): %.1f tiles" % unit.field_range())
	return out
