class_name GhostBehavior
extends EnemyBehavior
## A ghost (docs/enemies-design.md §10.13; GhostData): it picks one living
## villager of its village and hunts them, not the village. It follows its
## road for road_share of it, then flies (Pathing.ghost_path) to where its
## target is. Faded (untargetable, harmless, unseen by villagers) unless
## revealed (a working light stone's light, a High Priest's aura, a hero's lantern) or hunting
## within melee range + solid_margin of its target. Within reach of its target
## while still on its road, it leaves the road. A miner target inside a
## mine is driven out once the ghost stands by the mine. Its target fled home
## (hidden in the village), or hiding out of sight elsewhere (_hiding: a
## forester resting in his tent), it lurks: faded, strolling a few tiles at a
## time, until they come out again; after `retreats` escapes home, or lurk_max s
## of lurking in all, it gives up. Its
## target gone (dead, retired or given up) it roams faded for roam_time s, then
## vanishes. Revealed and
## hurt, it hits back at whoever hurt it if they are in reach (a tower it
## ignores). Moves itself: tick always holds the enemy.

enum Mode { ROAD, SEARCH, LURK, ROAM }

var mode := Mode.ROAD
## Out of sight: untargetable, harmless, and no villager runs from it (is_hidden;
## set_faded).
var faded := false
## The villager it hunts (null: none, or its hunt is over).
var target: Civilian = null
## Seconds it has hunted in all (faded or solid; the road counts).
var hunted := 0.0
var enraged := false
## How often its target got home safe while it was after them.
var retreats := 0
## Seconds it has lurked in all (over all its lurks; lurk_max ends the hunt).
var lurked := 0.0
var _fade_tween: Tween
## The target was running (evading) and not home yet.
var _chased := false
var _picked := false
var _roam_left := 0.0
var _lit := false
var _scan := 0.0
var _attack_timer := Cooldown.new()
var _hurt_by: Node = null
var _goal := Vector2.INF
var _replan := 0.0
var _detour := Vector2.INF
var _detour_roll := 0.0
var _roam_to := Vector2.INF
var _lurk_to := Vector2.INF


func tick(enemy: Enemy, delta: float) -> bool:
	enemy.self_moved = true
	var gc := _ghost(enemy)
	if not _picked:
		_pick(enemy)
	_attack_timer.tick(delta)
	_scan -= delta
	if _scan <= 0.0:
		_scan = gc.light_scan
		_lit = _revealed(enemy)
	if mode != Mode.ROAM:
		if _target_gone():
			_lose_target(enemy, _gone_why())
		else:
			_track_retreats(enemy)
	if mode == Mode.LURK:
		lurked += delta
		if lurked >= gc.lurk_max:
			_lose_target(enemy, "%s stayed hidden %d s" % [target.label(), roundi(lurked)])
	if mode == Mode.ROAD or mode == Mode.SEARCH:
		hunted += delta
		if not enraged and hunted >= gc.enrage_after:
			enraged = true
			enemy.set_walk_speed(enemy.unslowed_speed() * gc.enrage_speed)
			note(enemy, "%s hunts faster" % enemy.label())
	var reach := Config.SUMMON_ATTACK_RANGE
	# Its road may run past its target (a mine by the road): it leaves the road there.
	if mode == Mode.ROAD and enemy.grid_pos.distance_to(target.grid_pos) <= reach:
		_leave_road(enemy)
	var close := (
			(mode == Mode.ROAD or mode == Mode.SEARCH)
			and enemy.grid_pos.distance_to(target.grid_pos) <= reach + gc.solid_margin
	)
	set_faded(enemy, not (_lit or close))
	if mode == Mode.ROAM:
		_roam_left -= delta
		if _roam_left <= 0.0:
			note(enemy, "%s fades away" % enemy.label())
			enemy.vanish()
			return true
	if not faded and _fight(enemy, reach):
		return true
	match mode:
		Mode.ROAD:
			var share := float(enemy.path_index) / maxf(float(enemy.path.size()), 1.0)
			if enemy.walk_own(delta) or share >= gc.road_share:
				_leave_road(enemy)
		Mode.SEARCH:
			_search(enemy, delta, reach)
		Mode.LURK:
			if _lurk_to == Vector2.INF or enemy.grid_pos.distance_to(_lurk_to) < 0.5:
				_lurk_to = _lurk_point(enemy)
			_fly_to(enemy, _lurk_to, delta)
		Mode.ROAM:
			if _roam_to == Vector2.INF or enemy.grid_pos.distance_to(_roam_to) < 0.6:
				_roam_to = _roam_point(enemy)
			_fly_to(enemy, _roam_to, delta)
	return true


func is_hidden() -> bool:
	return faded


## A ghost turns faded or solid (the look takes GhostData.phase_time).
func set_faded(enemy: Enemy, on: bool) -> void:
	if faded == on:
		return
	faded = on
	if _fade_tween:
		_fade_tween.kill()
	if enemy.dead:
		return
	var gd := _ghost(enemy)
	var to: float = gd.faded_alpha if on else 1.0
	_fade_tween = enemy.create_tween()
	_fade_tween.tween_property(enemy, "modulate:a", to, gd.phase_time)


## Its target: a living villager of its village, at random (none: it roams).
func _pick(enemy: Enemy) -> void:
	_picked = true
	var pool: Array[Civilian] = []
	if is_instance_valid(enemy.target_village):
		for civ in enemy.target_village.population.civilians:
			if not civ.dead:
				pool.append(civ)
	if pool.is_empty():
		_lose_target(enemy, "nobody lives in the village")
		return
	target = pool[randi() % pool.size()]
	note(enemy, "%s hunts %s" % [enemy.label(), target.label()])


## Why its target is gone (for the log).
func _gone_why() -> String:
	if target == null or not is_instance_valid(target):
		return "its target is gone"
	if target.dead:
		return "%s died" % target.label()
	return "%s no longer lives in the village" % target.label()


## Dead, retired (out of the village's people), or freed.
func _target_gone() -> bool:
	return (
			target == null
			or not is_instance_valid(target)
			or target.dead
			or not target.village.population.civilians.has(target)
	)


## Off its road: from now on it flies to its target.
func _leave_road(enemy: Enemy) -> void:
	mode = Mode.SEARCH
	_goal = Vector2.INF
	note(enemy, "%s leaves the road and flies to %s at %s" % [enemy.label(), target.label(), target.current_tile()])


## Out of sight away from home (a miner in his mine, a forester resting in his
## tent): the ghost can't strike them, so it drives them out (a miner, see
## _search) or lurks until they come out.
static func _hiding(c: Civilian) -> bool:
	return not c.at_home and not c.visible


## Its target running home and getting there: one escape (they may be hunted again
## when they come out), and after `retreats` of them it gives up. While they are
## hidden at home it lurks, and goes after them again when they come out.
func _track_retreats(enemy: Enemy) -> void:
	if target.evading and not target.at_home:
		_chased = true
	if target.at_home:
		if _chased:
			_chased = false
			retreats += 1
			note(enemy, "%s escaped %s (%d)" % [target.label(), enemy.label(), retreats])
			if retreats >= _ghost(enemy).retreats:
				_lose_target(enemy, "%s got away %d times" % [target.label(), retreats])
				return
		if mode == Mode.SEARCH:
			mode = Mode.LURK
			_lurk_to = Vector2.INF
			_detour = Vector2.INF
			note(enemy, "%s is home safe: %s lurks until they come out" % [target.label(), enemy.label()])
	elif mode == Mode.LURK and not _hiding(target):
		mode = Mode.SEARCH
		_goal = Vector2.INF
		note(enemy, "%s came out: %s hunts them again" % [target.label(), enemy.label()])


## No one left to hunt (`why`): it fades and roams for roam_time s, then vanishes.
func _lose_target(enemy: Enemy, why: String) -> void:
	target = null
	mode = Mode.ROAM
	_roam_left = _ghost(enemy).roam_time
	_goal = Vector2.INF
	_detour = Vector2.INF
	note(enemy, "%s has no one left to haunt (%s): it roams, then fades away" % [enemy.label(), why])


## Lit by a working light stone, or in a High Priest's aura (any village's).
static func _revealed(enemy: Enemy) -> bool:
	if Combat.in_holy_aura(enemy.game, enemy.grid_pos):
		return true
	for b in enemy.game.world.buildings:
		if b is LightStone and b.working() and Vector2(b.tile).distance_to(enemy.grid_pos) <= b.building_data().sight:
			return true
	for node in enemy.game.get_tree().get_nodes_in_group(Groups.HEROES):  # (a hero's lantern)
		var h := node as Hero
		if h.ghost_light() > 0.0 and h.grid_pos.distance_to(enemy.grid_pos) <= h.ghost_light():
			return true
	return false


## Solid: a blow at whoever hurt it (in reach), else at its target in reach
## (not one sheltered: it then hovers there; not one hiding, whom _search drives
## out or lurks for). True while it holds.
func _fight(enemy: Enemy, reach: float) -> bool:
	if (
			is_instance_valid(_hurt_by) and not _hurt_by.dead
			and (_hurt_by.grid_pos as Vector2).distance_to(enemy.grid_pos) <= reach * 1.5
	):
		_strike(enemy, _hurt_by)
		return true
	_hurt_by = null
	if mode == Mode.ROAM or mode == Mode.LURK or target == null or enemy.grid_pos.distance_to(target.grid_pos) > reach:
		return false
	if _hiding(target):
		return false
	if not _sheltered(target):
		_strike(enemy, target)
	enemy.face(target.grid_pos)
	enemy.stand_still()
	return true


func _strike(enemy: Enemy, foe: Node) -> void:
	enemy.face(foe.grid_pos)
	enemy.stand_still()
	if not _attack_timer.is_ready():
		return
	_attack_timer.restart(enemy.data().attack_cooldown / enemy.haste())
	enemy.swing(foe.grid_pos)
	enemy.blow(foe, enemy.hit_damage())


## Flying to its target; a miner inside his mine is driven out by the ghost
## standing next to it; for another target hiding out of sight it lurks.
func _search(enemy: Enemy, delta: float, reach: float) -> void:
	var to := target.grid_pos
	var d := enemy.grid_pos.distance_to(to)
	if target is Miner and (target as Miner).state == Miner.State.WORKING and d <= reach + 0.7:
		(target as Miner).drive_out(enemy)
		return
	if _hiding(target) and d <= reach:
		mode = Mode.LURK
		_lurk_to = Vector2.INF
		_detour = Vector2.INF
		note(enemy, "%s hides out of sight: %s lurks until they come out" % [target.label(), enemy.label()])
		return
	if d <= reach * 0.75:
		enemy.stand_still()
		return
	_detour_roll -= delta
	if _detour == Vector2.INF and _detour_roll <= 0.0:
		_detour_roll = _ghost(enemy).replan
		if d > 2.0 * _ghost(enemy).detour_length and randf() < _ghost(enemy).detour_chance:
			var aside: Vector2 = (to - enemy.grid_pos).normalized().rotated(randf_range(-1.2, 1.2))
			_detour = _open_near(enemy, enemy.grid_pos + aside * _ghost(enemy).detour_length)
	if _detour != Vector2.INF:
		if enemy.grid_pos.distance_to(_detour) < 1.0 or _detour == enemy.grid_pos:
			_detour = Vector2.INF
		else:
			to = _detour
	_fly_to(enemy, to, delta)


func on_damaged(_enemy: Enemy, source: Node) -> void:
	if is_instance_valid(source) and source.is_in_group(Groups.MELEE_DEFENDERS):
		_hurt_by = source  # (a tower it can't get at is ignored)


## Flies towards `to` (grid), the way plotted again now and then.
func _fly_to(enemy: Enemy, to: Vector2, delta: float) -> void:
	if enemy.grid_pos.distance_to(to) < 0.1:
		enemy.stand_still()
		return
	_replan -= delta
	if _goal == Vector2.INF or _goal.distance_to(to) > 0.6 or _replan <= 0.0:
		_goal = to
		_replan = _ghost(enemy).replan
		var pts := enemy.game.world.pathing.ghost_path(enemy.current_tile(), Vector2i(to.round()))
		if pts.size() > 1:
			pts.remove_at(0)  # (the tile it is on)
		else:
			pts.clear()
		if not pts.is_empty():
			pts.remove_at(pts.size() - 1)
		pts.append(to)
		enemy.follow(pts)
	if enemy.walk_own(delta):
		enemy.stand_still()


## The open tile nearest `p` (looking a few tiles round), else where it is.
func _open_near(enemy: Enemy, p: Vector2) -> Vector2:
	var pathing := enemy.game.world.pathing
	var t := Vector2i(p.round())
	for r in 4:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if pathing.ghost_open(t + Vector2i(dx, dy)):
					return Vector2(t + Vector2i(dx, dy))
	return enemy.grid_pos


## A place 3 to 6 tiles (lurk_step) away to stroll to, not farther than lurk_leash
## from its target; if none is found, one back towards them.
func _lurk_point(enemy: Enemy) -> Vector2:
	var gc := _ghost(enemy)
	var step := gc.lurk_step
	var pathing := enemy.game.world.pathing
	for i in 10:
		var p := enemy.grid_pos + Vector2.from_angle(randf() * TAU) * randf_range(step.x, step.y)
		if pathing.ghost_open(Vector2i(p.round())) and p.distance_to(target.grid_pos) <= gc.lurk_leash:
			return p
	return _open_near(enemy, enemy.grid_pos.move_toward(target.grid_pos, step.y))


## A place a roam_leg or so away to drift to.
func _roam_point(enemy: Enemy) -> Vector2:
	var leg := _ghost(enemy).roam_leg
	for i in 8:
		var p := enemy.grid_pos + Vector2.from_angle(randf() * TAU) * leg * randf_range(0.6, 1.0)
		if enemy.game.world.pathing.ghost_open(Vector2i(p.round())):
			return p
	return enemy.grid_pos


## Its kind's data.
static func _ghost(e: Enemy) -> GhostData:
	return e.data() as GhostData
