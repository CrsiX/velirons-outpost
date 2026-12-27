class_name DeathRayBehavior
extends MilitaryBehavior
## Death Priest (docs/acolyte-design.md §8; DeathPriestData): burns one enemy
## with a steady ray that climbs step by step while it stays on it (the
## focus). The focus never moves to a better target. It ends when the enemy
## dies, leaves its range, can't be hit any more or loses its mount, when a
## witch bewitches the priest or an octopus's arm grabs it; then the steps are
## lost and it waits its cooldown before it picks again. Attack speed (war cry,
## hunger, a siren, ...) changes only that cooldown.

## The enemy the ray is on; only while is_focused().
var target: Enemy = null
## Its look, while it burns; a co-op client's comes from the host (DeathRay.show_net).
var ray: DeathRay = null

var _focused := false
# Seconds on this target, in plain time.
var _held := 0.0
var _tick_in := 0.0
# The mount the target rode when the focus began: without it, it is a new target.
var _mount := &""
# What is left of the cooldown, as of _cooled_at (Game.clock): the time passes
# also while it isn't ticked (walking on a sortie, bewitched).
var _cooldown := 0.0
var _cooled_at := 0.0


func tick(post: Node, unit: MilitaryUnit, delta: float) -> void:
	if _focused and not _holds(post, unit):
		_end_focus(post, unit)
	if not _focused:
		_cool_down(post, unit)
		if _cooldown > 0.0:
			return
		var next := _pick(post, unit)
		if next == null:
			return
		_start_focus(post, unit, next)
	post.face(target.grid_pos)
	_held += delta
	_tick_in -= delta
	while _focused and _tick_in <= 0.0:
		_tick_in += _priest(unit).tick_time
		_burn(post, unit)


func on_leave(post: Node, unit: MilitaryUnit) -> void:
	if _focused and is_instance_valid(post):
		_end_focus(post, unit)
	else:
		_drop()


func interrupt(post: Node, unit: MilitaryUnit) -> void:
	if _focused:
		_end_focus(post, unit)


func is_focused() -> bool:
	return _focused


## [target's nid, strength 0..1, [nids of the unholy it feeds]]; [] without a focus.
func net_state() -> Array:
	if not _focused or not is_instance_valid(target) or not is_instance_valid(ray):
		return []
	return [target.nid, snappedf(ray.strength, 0.01), ray.fed_nids()]


func info_lines(unit: MilitaryUnit) -> Array[String]:
	var d := _priest(unit)
	var out: Array[String] = [
		"Death Ray: %.0f to %.0f damage a second, stronger every %s s on the same enemy (%d steps)" % [
			unit.stat(MilitaryData.Stat.RAY_START), unit.stat(MilitaryData.Stat.RAY_TOP), str(d.step_time), d.steps],
		"Waits %.1f s before the next enemy" % unit.stat(MilitaryData.Stat.COOLDOWN),
		"Can't hurt the unholy; from step %d the ray feeds those within %.1f tiles of its target" % [d.tithe_from(), d.tithe_radius],
		"Own range (outside): %.1f tiles" % unit.field_range(),
	]
	var on := ray.target() if is_instance_valid(ray) else null
	if on != null:
		out.append("On %s: step %d of %d, %.0f damage a second" % [on.label(), step(unit), d.steps, dps(unit)])
	return out


## The step the ray is at (0 without a focus).
func step(unit: MilitaryUnit) -> int:
	if _focused:
		return _priest(unit).step_at(_held)
	# A co-op client's: the host tells only its ray.
	return roundi(ray.strength * _priest(unit).steps) if is_instance_valid(ray) else 0


## Damage per second at the step it is at.
func dps(unit: MilitaryUnit) -> float:
	return lerpf(unit.stat(MilitaryData.Stat.RAY_START), unit.stat(MilitaryData.Stat.RAY_TOP), _priest(unit).climb(step(unit)))


static func _priest(unit: MilitaryUnit) -> DeathPriestData:
	return unit.data() as DeathPriestData


## The octopus's arm that holds the priest out on a sortie (null: none).
static func _grabbed_by(post: Node) -> Enemy:
	var s := post as Soldier
	if s == null or not is_instance_valid(s.held_by):
		return null
	var arm := s.held_by as Enemy
	return arm if arm != null and not arm.dead else null


static func _in_range(post: Node, e: Enemy) -> bool:
	return e.grid_pos.distance_to(post.act_center()) <= post.act_range()


func _pick(post: Node, unit: MilitaryUnit) -> Enemy:
	var arm := _grabbed_by(post)
	if arm != null:
		return arm if arm.targetable() and unit.can_face(arm) and _in_range(post, arm) else null
	var foes := enemies_near(post, post.act_range(), unit)
	return foes[0] if not foes.is_empty() else null


## Can the ray stay on its target?
func _holds(post: Node, unit: MilitaryUnit) -> bool:
	if not is_instance_valid(target) or not target.targetable() or (target.mount.animal if target.mount != null else &"") != _mount:
		return false
	var arm := _grabbed_by(post)
	return (arm == null or arm == target) and unit.can_face(target) and _in_range(post, target)


func _start_focus(post: Node, unit: MilitaryUnit, e: Enemy) -> void:
	target = e
	_mount = e.mount.animal if e.mount != null else &""
	_focused = true
	_held = 0.0
	_tick_in = 0.0
	ray = DeathRay.new()
	ray.setup(post.game, post as Node2D, e)
	post.game.world.effects.add_child(ray)
	unit.village.sound(unit.attack_data().sound, 0.1)


## The steps are lost, and it gathers itself for its cooldown.
func _end_focus(post: Node, unit: MilitaryUnit) -> void:
	_drop()
	_cooldown = unit.stat(MilitaryData.Stat.COOLDOWN)
	_cooled_at = post.game.clock


## The time since the last look, at its attack speed now.
func _cool_down(post: Node, unit: MilitaryUnit) -> void:
	var now: float = post.game.clock
	if _cooldown > 0.0:
		_cooldown -= (now - _cooled_at) * unit.rate(post.game, post.act_center())
	_cooled_at = now


func _drop() -> void:
	_focused = false
	target = null
	_held = 0.0
	if is_instance_valid(ray):
		ray.queue_free()
	ray = null


## One hit of the ray, what it gives back to the priest and the unholy.
func _burn(post: Node, unit: MilitaryUnit) -> void:
	var d := _priest(unit)
	var at := step(unit)
	# A mount takes the hit alone (EnemyMount.hurt), so only its HP count.
	var riding := _mount != &""
	var before := target.mount_hp() if riding else target.hp
	target.take_damage(dps(unit) * d.tick_time, post, unit.damage_category())
	var drained := maxf(before - maxf(target.mount_hp() if riding else target.hp, 0.0), 0.0)
	if unit.hp < unit.max_hp():
		unit.heal(minf(drained * d.self_heal, unit.max_hp() * d.self_heal_cap * d.tick_time))
		if is_instance_valid(unit.walker):
			unit.walker.queue_redraw()
	var fed: Array[Enemy] = []
	if at >= d.tithe_from():
		fed = _tithe(d, drained)
	ray.show_step(float(at) / d.steps, fed)
	if not _holds(post, unit):
		_end_focus(post, unit)


## Every unholy enemy near the target gets an even part of its tithe; returns them.
func _tithe(d: DeathPriestData, drained: float) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node in target.get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e != target and not e.dead and e.is_unholy() and e.grid_pos.distance_to(target.grid_pos) <= d.tithe_radius:
			out.append(e)
	for e in out:
		e.heal(drained * d.tithe_share / out.size())
	return out
