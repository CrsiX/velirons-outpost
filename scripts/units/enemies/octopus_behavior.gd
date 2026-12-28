class_name OctopusBehavior
extends AquaBehavior
## The gigantic octopus (docs/aquatic-design.md §8): never leaves deep water;
## it moves (slowly, up or under) towards a deep tile from which someone of
## ours is in reach of its arms, else to the one nearest the village. Each of
## its arms reaches for one of ours within arm_range (never two arms on one):
## villagers outside, the hero, units out of their barracks, elementals. A
## hooked one is pulled towards it (Unit.force_move, into deep water too:
## there it drowns; the hero is downed; flyers don't drown), takes
## spell_damage per second and fights the arm (Unit.held_by). While reaching
## or holding, an arm is a target of its own (an Enemy of its arm_kind, not a
## wave member): at 0 HP it lets go and is gone for arm_respawn s; its HP is
## kept between grapples (no healing). It dives (every arm lets go) for
## dive_time s after losing dive_loss of its max HP within dive_window s, and
## can't dive again for dive_lockout s. An arm with nobody in reach smashes a
## building of ours within arm_range instead (SMASH: arm_smash HP every
## smash_cooldown s; docs/siege-design.md §5.5). A scenario can make it grab
## someone (grab): that arm may hold its catch in the shallows for a while
## (ArmSlot.wait), unharmed if so asked, before it pulls it into the deep (scenario
## 9's priest); while that catch is its `focus` its other arms stay idle.

enum Arm { IDLE, REACH, HOLD, GONE, SMASH }

## Its arms, all of them, out or not.
var arms: Array[ArmSlot] = []
var _started := false
var _clock := 0.0
var _plan := 0.0
var _hp_log: Array[HpSample] = []
var _sample := 0.0
var _dive_left := 0.0
var _lockout := 0.0
## A scripted catch (grab) it holds on to alone: no other arm reaches or
## smashes meanwhile. null: none.
var focus: Node = null
## Those a scenario wants held, never drowned at once (their instance id ->
## seconds; set through hold_when_caught): whichever arm catches one holds it
## in the shallows that long, hurting it, and has its focus (as grab()), from
## the moment it takes hold.
var catch_hold := {}


func tick(enemy: Enemy, delta: float) -> bool:
	enemy.self_moved = true
	_clock += delta
	if not _started:
		_start(enemy)
	_sample -= delta
	if _sample <= 0.0:
		_sample = _octo(enemy).hp_sample
		log_hp(_hp_log, _clock, _octo(enemy).dive_window, enemy.hp)
	_lockout -= delta
	if _dive_left > 0.0:
		_dive_left -= delta
		if _dive_left <= 0.0:
			enemy.water.surface()
	elif enemy.water.state == EnemyWater.Dive.DOWN and not enemy.water.must_be_under():
		enemy.water.surface()  # (through under a bridge: up again)
	_plan -= delta
	if _plan <= 0.0 or _goal.x < 0:
		_plan = _octo(enemy).replan
		_goal = _spot(enemy, _octo(enemy).arm_range - 0.5)
	if _swim(enemy, delta):
		enemy.stand_still()
	_tick_arms(enemy, delta)
	return true


func _start(enemy: Enemy) -> void:
	_started = true
	var hp := EnemyData.find(_octo(enemy).arm_kind).scaled_hp() * enemy.hp_scale
	for i in _octo(enemy).arms:
		var a := ArmSlot.new()
		a.hp = hp
		a.cd = i * _octo(enemy).arm_stagger
		a.tip = enemy.grid_pos
		arms.append(a)


func _tick_arms(enemy: Enemy, delta: float) -> void:
	var up := enemy.water.state == EnemyWater.Dive.UP
	var taken := {}
	# Whether an arm may still find someone this frame: one is free to reach, and
	# none has looked in vain (whoever an arm finds only ever leaves less to find).
	var search := false
	for a in arms:
		if a.is_out():
			taken[a.target] = true
		elif up and a.state == Arm.IDLE and a.cd <= delta:
			search = true
	var folk: Array[Node] = []
	if search:
		folk = people(enemy.game, true)
	for p in folk:
		if is_instance_valid(p.held_by) or (p is Unit and (p as Unit).immovable()):
			taken[p] = true  # (another octopus holds it already; heavy boots: it can't)
	var tips: Array = []
	for a in arms:
		match a.state:
			Arm.GONE:
				a.respawn -= delta
				if a.respawn <= 0.0:
					a.state = Arm.IDLE
					a.hp = EnemyData.find(_octo(enemy).arm_kind).scaled_hp() * enemy.hp_scale
					a.cd = 0.0
					home_village(enemy).events.debug("%s grows its arm back" % enemy.label())
			Arm.IDLE:
				a.cd -= delta
				if search and a.cd <= 0.0 and not is_instance_valid(focus):
					var t := nearest_within(enemy, folk, _octo(enemy).arm_range, taken)
					if t == null:
						t = _building_in_reach(enemy, taken)
					if t != null:
						taken[t] = true
						_reach(enemy, a, t)
					else:
						search = false
			Arm.REACH:
				var t: Variant = a.target
				var arm_reach := _octo(enemy).arm_range + 1.0
				if (
						not up or not _target_ok(t)
						or (not a.far and _target_pos(enemy, t).distance_to(enemy.grid_pos) > arm_reach)
				):
					_retract(a, _octo(enemy).arm_cooldown * _octo(enemy).arm_retract)
					continue
				var to := _target_pos(enemy, t)
				var tip := a.tip.move_toward(to, _octo(enemy).arm_reach_speed * delta)
				_set_tip(a, tip)
				if tip.distance_to(to) < 0.15:
					if t is Building:
						a.state = Arm.SMASH
						a.hit = 0.0
						var msg := "%s smashes %s" % [enemy.label(), (t as Building).label()]
						enemy.game.log_for(t, EventLog.Level.DEBUG, msg)
					else:
						a.state = Arm.HOLD
						t.held_by = a.node
						(a.node.behavior as ArmBehavior).holding = true
						if catch_hold.has(t.get_instance_id()) and a.wait <= 0.0:
							a.wait = float(catch_hold[t.get_instance_id()])
							a.harm = true
							focus = t
						enemy.game.log_for(t, EventLog.Level.DEBUG, "%s grabs %s" % [enemy.label(), enemy.game.who(t)])
			Arm.SMASH:
				var b: Variant = a.target
				if not up or not _target_ok(b):
					_retract(a, _octo(enemy).arm_cooldown * _octo(enemy).arm_retract)
					continue
				a.hit -= delta
				var spot := _target_pos(enemy, b)
				# The tip rises and slams down.
				var lift := clampf(a.hit / _octo(enemy).smash_cooldown, 0.0, 1.0)
				_set_tip(a, spot.move_toward(enemy.grid_pos, 0.35 * lift))
				if a.hit <= 0.0:
					a.hit = _octo(enemy).smash_cooldown
					(b as Building).take_damage(_octo(enemy).arm_smash, enemy, Damage.Category.MELEE)
			Arm.HOLD:
				if not up:
					_retract(a, _octo(enemy).arm_cooldown * _octo(enemy).arm_retract)  # (under a bridge: it lets go)
					continue
				_hold(enemy, a, delta)
		if a.is_out():
			tips.append(a.tip)
	if tips.is_empty():
		enemy.fx.erase(Enemy.FX_ARMS)
	else:
		enemy.fx[Enemy.FX_ARMS] = tips


## The nearest building of any village within arm_range that enemies can hurt
## (not huts, not taken by another arm), or null.
func _building_in_reach(enemy: Enemy, taken: Dictionary) -> Node:
	var best: Node = null
	var best_d := _octo(enemy).arm_range
	for b in enemy.game.world.buildings:
		# Too far for any of its tiles, however they lie round its anchor.
		if Vector2(b.tile).distance_to(enemy.grid_pos) - b.size > best_d:
			continue
		if b is Hut or taken.has(b) or not b.can_be_hurt():
			continue
		var d := _target_pos(enemy, b).distance_to(enemy.grid_pos)
		if d <= best_d:
			best_d = d
			best = b
	return best


## Where an arm goes for `t`: a person's place, or the tile of a building
## nearest the octopus.
static func _target_pos(enemy: Enemy, t: Node) -> Vector2:
	if t is Building:
		var best := Vector2(t.tile)
		for tt in (t as Building).tiles():
			if Vector2(tt).distance_to(enemy.grid_pos) < best.distance_to(enemy.grid_pos):
				best = Vector2(tt)
		return best
	return t.grid_pos


static func _target_ok(t) -> bool:
	if is_instance_valid(t) and t is Building:
		return (t as Building).can_be_hurt()
	return reachable(t)


func _reach(enemy: Enemy, a: ArmSlot, t: Node) -> void:
	var node: Enemy = load("res://scripts/units/enemy.gd").new()
	node.setup(enemy.game, [enemy.current_tile()] as Array[Vector2i], enemy.hp_scale, _octo(enemy).arm_kind)
	node.max_hp = EnemyData.find(_octo(enemy).arm_kind).scaled_hp() * enemy.hp_scale
	node.hp = a.hp
	node.wave = enemy.wave
	node.target_village = enemy.target_village
	node.set_grid_pos(enemy.grid_pos)
	(node.behavior as ArmBehavior).octopus = enemy
	node.uid = enemy.game.next_id(_octo(enemy).arm_kind)
	node.nid = enemy.game.register(node)
	enemy.game.world.objects.add_child(node)
	a.node = node
	a.target = t
	a.tip = enemy.grid_pos
	a.state = Arm.REACH


func _set_tip(a: ArmSlot, tip: Vector2) -> void:
	a.tip = tip
	if is_instance_valid(a.node) and not a.node.dead:
		a.node.set_grid_pos(tip)


## Holding: the arm's tip stays on its catch, pulls it in, hurts it, and
## drowns it once it is dragged into deep water.
func _hold(enemy: Enemy, a: ArmSlot, delta: float) -> void:
	var t: Variant = a.target
	if not reachable(t):
		_retract(a, _octo(enemy).arm_cooldown)
		return
	var u := t as Unit
	_set_tip(a, u.grid_pos)
	var to := enemy.grid_pos - u.grid_pos
	# A scenario's grab: stuck in the shallows for now.
	if a.wait > 0.0:
		a.wait -= delta
		var step := Vector2.ZERO  # (held still: a forced move all the same, so it can't walk off)
		if to.length() > 0.05 and not enemy.game.map.is_water(u.current_tile()):
			step = to.normalized() * minf(_octo(enemy).arm_pull * delta, to.length())
			if enemy.game.map.is_deep(Vector2i((u.grid_pos + step).round())):
				step = Vector2.ZERO
		u.force_move(step, enemy, true)
		if a.harm:
			u.take_damage(enemy.spell_damage() * delta, enemy, Damage.Category.MELEE)
		_set_tip(a, u.grid_pos)
		return
	if to.length() > 0.05:  # (all the way in: under its body is deep water)
		u.force_move(to.normalized() * minf(_octo(enemy).arm_pull * delta, to.length()), enemy, true)
	_set_tip(a, u.grid_pos)
	u.take_damage(enemy.spell_damage() * delta, enemy, Damage.Category.MELEE)
	if not reachable(t):
		_retract(a, _octo(enemy).arm_cooldown)
		return
	# Drown-proof: feather boots.
	var flies := u.flies() or u.drown_proof()
	if enemy.game.map.is_deep(u.current_tile()) and not flies:
		_drown(enemy, u)
		_retract(a, _octo(enemy).arm_cooldown)


## Pulled under: a villager or a unit dies (is downed), the hero is downed,
## an elemental crumbles.
func _drown(enemy: Enemy, u: Unit) -> void:
	u.held_by = null
	if u is Hero:
		(u as Hero).take_damage((u as Hero).hp + 1.0, enemy, Damage.Category.PURE)
	elif u is Civilian:
		var c := u as Civilian
		c.village.population.kill(c, "drowned, dragged under by %s" % enemy.label(), "enemies")
	elif u is Soldier:
		(u as Soldier).take_damage((u as Soldier).unit.hp + 1.0, enemy, Damage.Category.PURE)
	elif u is Summon:
		(u as Summon).crumble()


## The arm lets go and goes back to the body; `cooldown` s before it reaches again.
func _retract(a: ArmSlot, cooldown: float) -> void:
	var t: Variant = a.target
	if is_instance_valid(t) and t is Unit and t.held_by == a.node:
		t.held_by = null
	if is_instance_valid(a.node):
		if not a.node.dead:
			a.hp = a.node.hp
		a.node.dead = true
		a.node.remove_from_group(Groups.ENEMIES)
		a.node.queue_free()
	a.clear(Arm.IDLE)
	a.cd = cooldown
	if is_instance_valid(t) and t == focus:
		focus = null


## Whichever arm catches `t` from now on holds it `seconds` in the shallows
## (catch_hold); the holds of those freed meanwhile are dropped.
func hold_when_caught(t: Node, seconds: float) -> void:
	for id: int in catch_hold.keys():
		if not is_instance_id_valid(id):
			catch_hold.erase(id)
	catch_hold[t.get_instance_id()] = seconds


## A scenario's grab (scenario 9's priest at the harbour): an idle arm (or
## the first one) reaches for `t` at once, whatever its reach; once it holds,
## it drags `t` only into the shallows and keeps it there for `wait` s (not
## hurting it unless `harm`) before pulling it into the deep. `t` is its
## focus from now on: every other arm lets go and stays idle. Called again
## for the same catch it sets the wait and the harm anew. Returns false if
## no arm is left.
func grab(enemy: Enemy, t: Node, wait: float, harm := true) -> bool:
	if not _started:
		_start(enemy)
	focus = t
	for a in arms:
		if a.target == t:
			a.wait = wait
			a.harm = harm
			return true
	for a in arms:
		if a.is_out():
			_retract(a, _octo(enemy).arm_cooldown * _octo(enemy).arm_retract)
	for a in arms:
		if a.state == Arm.IDLE:
			_reach(enemy, a, t)
			a.wait = wait
			a.harm = harm
			a.far = true
			return true
	focus = null
	return false


## The seconds left of the scripted hold on `t`, whom an arm holds or reaches for, or 0.
func hold_left(t: Node) -> float:
	for a in arms:
		if a.target == t and a.state in [Arm.REACH, Arm.HOLD]:
			return a.wait
	return 0.0


## An arm's HP ran out (ArmBehavior): it lets go and is gone for a while.
func arm_cut(enemy: Enemy, node: Enemy) -> void:
	for a in arms:
		if a.node != node:
			continue
		var t: Variant = a.target
		if is_instance_valid(t) and t is Unit and t.held_by == node:
			t.held_by = null
		a.clear(Arm.GONE)
		a.hp = 0.0
		if is_instance_valid(t) and t == focus:
			focus = null
		a.respawn = _octo(enemy).arm_respawn
		home_village(enemy).events.debug("%s loses an arm" % enemy.label())


## Seconds of HP samples it keeps (read-only; at most about dive_window).
func hp_log_span() -> float:
	return log_span(_hp_log, _clock)


func on_hurt(enemy: Enemy) -> void:
	if _lockout > 0.0 or _dive_left > 0.0 or enemy.water.state != EnemyWater.Dive.UP:
		return
	var lost := recent_loss(_hp_log, _clock, _octo(enemy).dive_window, enemy.hp)
	if lost >= _octo(enemy).dive_loss * enemy.max_hp and enemy.water.dive_down():
		for a in arms:
			if a.is_out():
				_retract(a, _octo(enemy).arm_cooldown * _octo(enemy).arm_retract)
		enemy.fx.erase(Enemy.FX_ARMS)
		_dive_left = Relics.dive_time(enemy.game, _octo(enemy).dive_time)  # (a Stormglass)
		_lockout = _dive_left + _octo(enemy).dive_lockout
		_hp_log.clear()
		home_village(enemy).events.debug("%s dives, letting go of everything" % enemy.label())


## An arm reaching, holding or smashing counts as a fight too.
func engaged(enemy: Enemy) -> bool:
	return super(enemy) or arms.any(func(a: ArmSlot) -> bool: return a.is_out())


func on_death(enemy: Enemy) -> void:
	for a in arms:
		if a.is_out():
			_retract(a, 0.0)
	enemy.fx.erase(Enemy.FX_ARMS)


## Its kind's data.
static func _octo(e: Enemy) -> OctopusData:
	return e.data() as OctopusData


## One of its arms.
class ArmSlot:
	extends RefCounted
	var state := Arm.IDLE
	## Its HP, kept between grapples.
	var hp := 0.0
	## IDLE: seconds until it may reach again.
	var cd := 0.0
	## GONE: seconds until it has grown back.
	var respawn := 0.0
	## The arm on the map while it is out, else null. Others may free it: check is_instance_valid.
	var node: Enemy = null
	## Whom or what it goes for, or null. A Variant, since others may free it: a
	## typed variable or parameter refuses a freed node.
	var target: Variant = null
	## Where its tip is (grid).
	var tip := Vector2.ZERO
	## SMASH: seconds until its next blow.
	var hit := 0.0
	## Seconds it still holds its catch in the shallows (a scenario's hold), or 0.
	var wait := 0.0
	## A scenario's grab: it reaches for its target however far away.
	var far := false
	## Whether it hurts its catch during `wait`.
	var harm := true

	## Reaching, holding or smashing.
	func is_out() -> bool:
		return state == Arm.REACH or state == Arm.HOLD or state == Arm.SMASH

	## Nobody and nothing on it any more, nor a scenario's wishes; now in `next`.
	func clear(next: Arm) -> void:
		state = next
		node = null
		target = null
		wait = 0.0
		far = false
		harm = true
