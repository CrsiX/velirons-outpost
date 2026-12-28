class_name MeleeBehavior
extends EnemyBehavior
## Goblins, skeletons, orcs, slimes, gargoyles (and, extended, thieves and
## vampires): stop to fight any defender that
## stands in the way (group "melee_defenders": the hero, soldiers, elementals),
## or a villager outside in reach, then walk on.
## Enemies with 0 damage never stop.

var _attack_timer := Cooldown.new()
var _scan_timer := 0.0
## A melee defender, or a villager in reach.
var _foe: Unit = null


func tick(enemy: Enemy, delta: float) -> bool:
	if enemy.hit_damage() <= 0.0 or not enemy.targetable():
		return false  # (a crab under water swims on)
	_attack_timer.tick(delta)
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = Config.MELEE_SCAN_EVERY
		# A Variant: it may be freed by now.
		var before: Variant = _foe
		_foe = null
		for node: Unit in enemy.get_tree().get_nodes_in_group(Groups.MELEE_DEFENDERS):
			if not node.dead and node.grid_pos.distance_to(enemy.grid_pos) <= Config.SUMMON_ATTACK_RANGE:
				_foe = node
				break
		if _foe == null:  # villagers in reach get hit too (they flee)
			for node: Unit in enemy.get_tree().get_nodes_in_group(Groups.VILLAGERS):
				if (
						node.is_exposed() and not _unseen(enemy, node)
						and node.grid_pos.distance_to(enemy.grid_pos) <= Config.SUMMON_ATTACK_RANGE
				):
					_foe = node
					break
		if _foe != null and not (is_instance_valid(before) and before == _foe):
			enemy.game.log_for(_foe, EventLog.Level.DEBUG, "%s fights %s" % [enemy.label(), _foe.label()])
	if (
			not is_instance_valid(_foe) or _foe.dead or _unseen(enemy, _foe)
			or _foe.grid_pos.distance_to(enemy.grid_pos) > Config.SUMMON_ATTACK_RANGE * Config.MELEE_LOSE_X
	):
		_foe = null
		return false
	enemy.face(_foe.grid_pos)
	if _attack_timer.is_ready():
		_attack_timer.restart(enemy.data().attack_cooldown / enemy.haste())
		enemy.swing(_foe.grid_pos)
		cleave(enemy, _foe)
		_hit(enemy, _foe)
		# A flyer out of a ground fighter's reach still gets hit back.
		if enemy.flies() and is_instance_valid(_foe) and not _foe.dead:
			_foe.counter_strike(enemy)
	return true


## One blow at `foe` (a vampire drains from it, see VampireBehavior).
func _hit(enemy: Enemy, foe: Unit) -> void:
	enemy.blow(foe, enemy.hit_damage())
