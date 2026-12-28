class_name WitchBehavior
extends EnemyBehavior
## Walks to the village until something worth enchanting is within spell range:
##   1. whoever last attacked her (a tower's unit, or a melee defender: the
##      hero, a soldier, an elemental),
##   2. otherwise the nearest manned tower, military unit outside (walking,
##      or out of a barracks: even a summoner, who never attacks her) or
##      villager outside.
## She then stands and casts a pink bolt every `spell_cooldown` seconds. A bolt
## enchants a tower's unit for `spell_cooldown * enchant_ratio` seconds (it stops
## shooting/summoning; no damage), or deals `spell_damage` to an elemental,
## a unit or a villager outside.
## Witches never fight in melee.
##
## Anti-stall tracker: she counts her casts per target. A target that has taken
## `spell_ignore_after` casts is ignored from then on, unless that same target
## attacks her again, which resets its count. So she can't stand still forever
## bewitching something that never fights back (e.g. a tower just out of its
## unit's range, or a summoner, whose elementals attack rather than the tower).

const BOLT_SCRIPT := preload("res://scripts/units/enemies/spell_bolt.gd")

var attacker: Node = null
var target: Node = null
var _cooldown := Cooldown.new(0.4)
## Casts per target, keyed by instance id (targets may be freed meanwhile;
## their counts are dropped when she starts on a new one).
var _casts: Dictionary = {}


func tick(enemy: Enemy, delta: float) -> bool:
	_cooldown.tick(delta)
	target = _choose_target(enemy)
	if target == null:
		return false
	enemy.face(_target_grid(target))
	if _cooldown.is_ready():
		_cooldown.restart(_witch(enemy).spell_cooldown)
		var bolt: SpellBolt = BOLT_SCRIPT.new()
		enemy.game.world.effects.add_child(bolt)
		bolt.launch(enemy, target)
		var n := count_cast(target)
		var who := enemy.game.who(target)
		enemy.game.log_for(target, EventLog.Level.DEBUG, "%s casts a spell at %s" % [enemy.label(), who])
		if n == int(_witch(enemy).spell_ignore_after):
			var msg := "%s now ignores %s (%d spells without an answer)" % [enemy.label(), who, n]
			enemy.game.log_for(target, EventLog.Level.DEBUG, msg)
	return true


## At a barrier with nothing better in range: a bolt at it, spell_damage x
## her `siege`, every spell_cooldown.
func siege_attack(enemy: Enemy, b: Building) -> float:
	var dmg := enemy.spell_damage() * enemy.data().siege
	if dmg <= 0.0:
		return 0.0
	var bolt: SpellBolt = BOLT_SCRIPT.new()
	enemy.game.world.effects.add_child(bolt)
	bolt.launch(enemy, b)
	bolt.damage = dmg
	bolt.at_building = true
	return _witch(enemy).spell_cooldown


## Counts a spell at `n` (tick, for each she casts; the bots, to hand her a
## count); starting on a new target she drops the counts of freed ones.
## Returns the spells at `n` now.
func count_cast(n: Node) -> int:
	var id := n.get_instance_id()
	if not _casts.has(id):
		_forget_freed()
	_casts[id] = _casts.get(id, 0) + 1
	return int(_casts[id])


## How many targets she keeps a count of (read-only, for the bots).
func counted_targets() -> int:
	return _casts.size()


## How many spells she has cast at `n` since it last attacked her.
func casts_at(n: Node) -> int:
	return _casts.get(n.get_instance_id(), 0)


func is_ignoring(n: Node, enemy: Enemy) -> bool:
	return casts_at(n) >= int(_witch(enemy).spell_ignore_after)


func on_damaged(enemy: Enemy, source: Node) -> void:
	if source is Tower or source.is_in_group(Groups.MELEE_DEFENDERS):
		if attacker != source:
			var msg := "%s turns on %s, who attacked her" % [enemy.label(), enemy.game.who(source)]
			enemy.game.log_for(source, EventLog.Level.DEBUG, msg)
		attacker = source
		_casts.erase(source.get_instance_id())  # it fought back: fair game again


func _forget_freed() -> void:
	for id: int in _casts.keys():
		if not is_instance_id_valid(id):
			_casts.erase(id)


func _choose_target(enemy: Enemy) -> Node:
	var reach := _witch(enemy).spell_range
	if (
			_valid(attacker) and not is_ignoring(attacker, enemy)
			and _target_grid(attacker).distance_to(enemy.grid_pos) <= reach
	):
		return attacker
	var best: Node = null
	var best_d := INF
	var tree := enemy.get_tree()
	for list: Array in [
		enemy.game.world.buildings,
		tree.get_nodes_in_group(Groups.FIELD_UNITS),
		tree.get_nodes_in_group(Groups.VILLAGERS),
	]:
		for t: Node in list:
			if t is Building and not t is Tower:
				continue
			# Every frame: the distance first, it is the cheapest check.
			var d := _target_grid(t).distance_to(enemy.grid_pos)
			if d > reach or d >= best_d:
				continue
			if not _valid(t) or is_ignoring(t, enemy) or _unseen(enemy, t):
				continue
			best_d = d
			best = t
	return best


## A usable target: a finished tower with a unit on duty, a living melee
## defender (hero, soldier, elemental), or a villager out in the open.
## Untyped on purpose: the remembered attacker may already be freed, and a freed
## object can't be passed as a typed Node argument.
static func _valid(n) -> bool:
	if not is_instance_valid(n):
		return false
	if n is Tower:
		return n.complete and n.garrison != null
	if n.is_in_group(Groups.MELEE_DEFENDERS):
		return not n.dead
	if n.is_in_group(Groups.VILLAGERS):
		return n.is_exposed()
	return false


static func _target_grid(n: Node) -> Vector2:
	return Vector2(n.tile) if n is Tower else n.grid_pos


## Its kind's data.
static func _witch(e: Enemy) -> WitchData:
	return e.data() as WitchData
