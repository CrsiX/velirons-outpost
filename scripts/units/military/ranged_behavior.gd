class_name RangedBehavior
extends MilitaryBehavior
## Archers, crossbowmen, swiftbowmen and the damage-dealing mages: shoots the
## enemy in range that is closest to reaching its gate, with the unit's attack
## (AttackData: arrows, bolts, orbs, fireballs, frost, warp).

var _cooldown := 0.3


func tick(post: Node, unit: MilitaryUnit, delta: float) -> void:
	_cooldown -= delta * unit.rate(post.game, post.act_center())
	var targets := enemies_near(post, post.act_range(), unit)
	if targets.is_empty():
		return
	var target := targets[0]
	post.face(target.grid_pos)
	if _cooldown <= 0.0:
		_cooldown = unit.stat(MilitaryData.Stat.COOLDOWN)
		Combat.attack(post.game, unit, post.muzzle_position(), target, post)
		post.recoil()


func info_lines(unit: MilitaryUnit) -> Array[String]:
	var out := super.info_lines(unit)
	if unit.has_stat(MilitaryData.Stat.SPLASH):
		out.append("Explodes: %d%% damage to others within %.1f tiles" % [roundi(100.0 * unit.attack_data().splash_share), unit.stat(MilitaryData.Stat.SPLASH)])
	if unit.has_stat(MilitaryData.Stat.SLOW):
		out.append("Slows the enemy hit to %d%% speed for %.1f s" % [roundi(100.0 * unit.stat(MilitaryData.Stat.SLOW)), unit.stat(MilitaryData.Stat.SLOW_TIME)])
	if unit.has_stat(MilitaryData.Stat.PUSH):
		out.append("Throws the enemy hit %.1f tiles back" % unit.stat(MilitaryData.Stat.PUSH))
	out.append("Own range (outside): %.1f tiles" % unit.field_range())
	return out
