class_name NecromancerBehavior
extends EnemyBehavior
## Necromancers (data/enemies/necromancer.tres) have no attack. When the
## corpse of another enemy lies within raise_range (and nobody else is raising
## or carrying it), one stops and channels on it for cast_time seconds (a
## green beam, `channel_to`); then it rises again (Waves.raise_corpse)
## and the necromancer walks on for at least cast_time before the next one.
## A corpse that is gone before the spell is done: the cast is lost.
## While one of the village's fighters is near (the hero, a soldier or an
## elemental within raise_range, or a manned tower that has it in range; a
## Healing Mage or High Priest, who can't hurt it, doesn't count), it
## doesn't walk on: it stays and waits for its next raise. In a High
## Priest's aura (it or the corpse) the spell takes necro_slow x as long.
## At walls it can't break it lurks (Enemy.lurker) and goes for corpses within
## the leash; it never raises one inside the walls of a village without a
## breach (docs/enemies-design.md §9).

var corpse: Corpse = null
## Where its spell is on a corpse (grid position; INF = none): the beam is drawn
## to it, on a co-op client too (the replicator sets it there).
var channel_to := Vector2.INF
var _channel := 0.0
var _cool := 0.0
var _scan := 0.0
var _ally_scan := 0.0
## A fighter of the village is near: it stands and waits (see tick).
var _held := false
## The corpse it went for last time it lurked (for the log: only changes are told).
var _lurk_corpse_id := 0


func tick(enemy: Enemy, delta: float) -> bool:
	var cast := _necro(enemy).cast_time
	_cool -= delta
	if corpse != null:
		if not _corpse_ok(enemy):
			enemy.game.log_all(EventLog.Level.DEBUG, "%s loses its spell" % enemy.label())
			enemy.game.stats.count(enemy.target_village, Stats.NECRO_LOST_SPELLS)
			_stop(enemy)
			_cool = cast
			return false
		# Near a High Priest (it or the corpse in an aura) the spell takes longer.
		enemy.game.stats.count(enemy.target_village, Stats.NECRO_CHANNEL_S, delta)
		var slow_here := Combat.necro_slow(enemy.game, enemy.grid_pos)
		var slow_there := Combat.necro_slow(enemy.game, corpse.grid_pos)
		_channel += delta / maxf(slow_here, slow_there)
		enemy.face(corpse.grid_pos)
		corpse.modulate = Color(0.7, 1.0, 0.75).lerp(Color.WHITE, 0.5 + 0.5 * sin(_channel * 6.0))
		if _channel >= cast:
			var c := corpse
			_stop(enemy)
			_cool = cast
			enemy.game.waves.raise_corpse(c, enemy)
			return false
		return true
	_ally_scan -= delta
	if _ally_scan <= 0.0:
		_ally_scan = _necro(enemy).ally_scan
		var held := _fighter_near(enemy, _necro(enemy).raise_range)
		if held != _held:
			var why := (
					"%s stands and waits: a fighter of ours is near" if held
					else "%s walks on: no fighter near"
			)
			note(enemy, why % enemy.label())
		_held = held
	if _held:
		enemy.game.stats.count(enemy.target_village, Stats.NECRO_HELD_S, delta)
	if _cool > 0.0:
		return _held
	_scan -= delta
	if _scan > 0.0:
		return _held
	_scan = _necro(enemy).corpse_scan
	var c := _find(enemy)
	if c == null:
		return _held
	corpse = c
	c.raising_by = enemy
	_channel = 0.0
	channel_to = c.grid_pos
	enemy.game.log_all(EventLog.Level.DEBUG, "%s starts raising %s (%s)" % [enemy.label(), c.label(), c.kind])
	return true


func on_death(enemy: Enemy) -> void:
	_stop(enemy)


## Every frame, on every machine: the beam flickers, so it is drawn anew.
func animate(enemy: Enemy, _delta: float) -> void:
	if channel_to != Vector2.INF:
		enemy.queue_redraw()


## The necromancer's green beam to the corpse, flickering.
func draw(enemy: Enemy) -> void:
	if channel_to == Vector2.INF:
		return
	var to := Iso.to_world(channel_to) - enemy.position
	var from := Vector2(8, -40)
	var a := 0.45 + 0.3 * sin(Time.get_ticks_msec() / 90.0)
	enemy.draw_line(from, to, Color(0.42, 1.0, 0.54, a * 0.5), 6.0)
	enemy.draw_line(from, to, Color(0.75, 1.0, 0.8, a), 2.0)
	enemy.draw_circle(to, 7.0 + 2.0 * sin(Time.get_ticks_msec() / 120.0), Color(0.42, 1.0, 0.54, a * 0.35))


## Lurking: the nearest corpse it may raise within the leash.
func lurk_goal(enemy: Enemy) -> Vector2:
	var best: Corpse = null
	var best_d := INF
	for c in enemy.game.corpses.corpses:
		if not _raisable(enemy, c) or not enemy.siege.in_lurk_range(enemy.target_village, Vector2i(c.grid_pos.round())):
			continue
		var d := c.grid_pos.distance_to(enemy.grid_pos)
		if d < best_d:
			best_d = d
			best = c
	var id := best.get_instance_id() if best != null else 0
	if id != _lurk_corpse_id:
		_lurk_corpse_id = id
		if best != null:
			note(enemy, "%s, lurking, walks to %s (%s) at %s" % [
				enemy.label(),
				best.label(),
				best.kind,
				Vector2i(best.grid_pos.round()),
			])
		else:
			note(enemy, "%s, lurking, has no corpse to go for and roams" % enemy.label())
	return best.grid_pos if best != null else Vector2.INF


func _corpse_ok(enemy: Enemy) -> bool:
	return (
			is_instance_valid(corpse) and enemy.game.corpses.corpses.has(corpse)
			and corpse.claimed_by == null and corpse.raising_by == enemy
	)


func _stop(enemy: Enemy) -> void:
	if is_instance_valid(corpse):
		corpse.modulate = Color.WHITE
		if corpse.raising_by == enemy:
			corpse.raising_by = null
	corpse = null
	channel_to = Vector2.INF


## The nearest corpse it may raise: another kind's, never raised before, not
## claimed by a gatherer or another necromancer.
static func _find(enemy: Enemy) -> Corpse:
	var best: Corpse = null
	var best_d := _necro(enemy).raise_range
	for c in enemy.game.corpses.corpses:
		if not _raisable(enemy, c):
			continue
		var d := c.grid_pos.distance_to(enemy.grid_pos)
		if d <= best_d:
			best_d = d
			best = c
	return best


## May it raise `c`? Revivable, nobody else at it, and not inside the walls
## of a village without a breach (what rose there would be in unbroken).
static func _raisable(enemy: Enemy, c: Corpse) -> bool:
	if not c.revivable or c.claimed_by != null or (c.raising_by != null and is_instance_valid(c.raising_by)):
		return false
	var vid := enemy.game.map.village_at(Vector2i(c.grid_pos.round()))
	return vid < 0 or vid >= enemy.game.villages.size() or enemy.game.siege.open_way(enemy.game.villages[vid])


## Its kind's data.
static func _necro(e: Enemy) -> NecromancerData:
	return e.data() as NecromancerData
