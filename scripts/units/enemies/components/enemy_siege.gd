class_name EnemySiege
extends Node
## How an enemy gets into its village (docs/siege-design.md §5, §5.3 and
## docs/enemies-design.md §9): it breaks in along the siege field, hitting the
## barrier in its way; a lurker roams outside walls it can't break; inside the
## walls it goes for a hut or another building. A component of Enemy, like
## BarrierPart of a building: Enemy.setup adds one as a child and keeps it in
## Enemy.siege, null for the kinds that never break in (entry NONE) and the
## water-bound ones (check for null; Enemy.lurker() is true for those too).
## It has no _process: Enemy._process calls tick at its place in the frame. The
## course (Enemy.course) stays the enemy's: this asks Enemy.start_siege and
## start_lurk to change it, never writes it.

## Whether it raids once it is in (docs/siege-design.md §5.3), rolled when it
## gets in (Game.raid_roll, its kind's raid_chance): UNDECIDED not yet, RAIDS
## it burns something, SPARES it melts away, DONE it devastated the town hall
## (it is gone, burning nothing).
enum Raid { UNDECIDED, RAIDS, SPARES, DONE }

## The enemy it leads, given when it is made.
var enemy: Enemy
## The barrier in its way while it breaks in, or null.
var breach: Building = null
## The seconds it has lurked in all.
var lurked := 0.0
## Seconds an intact gate has held it (entry SLIP).
var slip_time := 0.0
## The hut it got to: Game.on_enemy_reached_gate burns this one.
var raid_hut: Hut = null
## What it goes for inside the walls (a hut, the town hall or another building,
## by a coin flip), or null.
var raid_target: Building = null
var raid := Raid.UNDECIDED
## The last barrier it broke while breaking in (its label; for the log).
var broke_through := ""
## When it last stopped breaking in (game.clock; -INF: never), for the log.
var left_at := -INF
var _blow_cd := 0.0
var _scan := 0.0
var _lurk_rest := 0.0


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemySiege"


## Breaking in: returns true while the siege moves (or holds) it this frame.
func tick(delta: float) -> bool:
	var v := enemy.target_village
	if not enemy.is_sieging():
		if not may_siege() or not enemy.game.siege.in_zone(v, enemy.current_tile()):
			return false
		if enemy.game.siege.value(v, enemy.current_tile(), enemy.flies()) >= Siege.BLOCKED:
			return false
		enemy.start_siege()
		enemy.path = PackedVector2Array()
		enemy.path_index = 0
		v.events.debug("%s leaves the road to break into %s" % [enemy.label(), v.village_name])
	elif not may_siege():
		enemy.leave_siege()
		return false
	var air := enemy.flies()
	if enemy.lurker():
		return _lurk_tick(v, delta)
	_blow_cd -= delta
	_scan -= delta
	if air:
		breach = null
	if is_instance_valid(breach) and breach.complete and not breach.devastated:
		_at_barrier(v)
		return true
	if is_instance_valid(breach) and breach.devastated:
		broke_through = "%s at %s" % [breach.label(), breach.tile]
	breach = null
	if enemy.path_index < enemy.path.size():
		enemy.step_path(delta)
		return true
	var here := enemy.current_tile()
	if v.rect.grow(-1).has_point(here):
		return _raid_tick(v, delta, "by the siege field" + (" (flying)" if air else ""))
	var hut := enemy.game.siege.hut_at(v, here)
	if hut != null:
		raid_hut = hut
		enemy.get_in("by the siege field" + (" (flying)" if air else ""))
		return true
	if not air:
		var under := enemy.game.siege.barrier_at(v, here)
		if under != null:
			breach = under  # (standing on it: a gate it walked onto)
			return true
	if enemy.game.siege.value(v, here, air) >= Siege.BLOCKED:
		return _to_field(v, enemy.game.siege.field_entry(v, here, air), delta)  # (its road ended short of the village)
	var n := enemy.game.siege.next_step(v, here, air)
	if n == here:
		enemy.stand_still()  # (no way in from here: wait)
		return true
	var b := enemy.game.siege.barrier_at(v, n) if not air else null
	if b != null:
		breach = b
		enemy.face(Vector2(n))
		return true
	enemy.follow(PackedVector2Array([enemy.grid_pos, Vector2(n) + enemy.jitter]))
	enemy.step_path(delta)
	return true


## May break into its village by the siege field now?
func may_siege() -> bool:
	return (
			enemy.entry() == EnemyData.Entry.SIEGE
			and enemy.habitat() != EnemyData.Habitat.WATER
			and not (enemy.flight != null and enemy.flight.is_bat())
			and not enemy.is_retreating()
			and not enemy.is_leaving()
			and (enemy.mount == null or enemy.mount.ride_in)
			and not enemy.game.is_client
			and is_instance_valid(enemy.target_village)
			and not enemy.target_village.fallen
			and not enemy.wild()
			and not (enemy.errand != null and enemy.errand.has_method("holds") and enemy.errand.holds(enemy))
	)


## A "slip" enemy at the end of its road on an intact gate: held for Config.SIEGE_SLIP_TIME.
func held_at_gate(delta: float) -> bool:
	if enemy.entry() != EnemyData.Entry.SLIP:
		return false
	var b = enemy.game.map.building_at(enemy.current_tile())
	if not (b is Gate and b.barrier.holds()):
		return false
	if slip_time == 0.0 and b.village:
		b.village.events.debug("%s is held up at %s" % [enemy.label(), b.label()])
	slip_time += delta
	return slip_time < Config.SIEGE_SLIP_TIME


## The road ended (it never got near enough to switch, e.g. raised at the
## gate, or the road ends short of the village): break in (or lurk) from
## here, at its target village (Enemy has already taken the village it stands
## in for it). Returns whether it does.
func start_at_end() -> bool:
	if not may_siege():
		return false
	enemy.start_siege()
	var vid := enemy.game.map.village_at(enemy.current_tile())
	var msg := "%s's road ended at %s (in village #%d): it breaks in from there" % [
		enemy.label(),
		enemy.current_tile(),
		vid,
	]
	enemy.log_event(EventLog.Level.DEBUG, msg)
	return true


## Records that it stopped breaking in (Enemy.leave_siege), for the log.
func note_left() -> void:
	left_at = enemy.game.clock


## A blow of its devastated `b` (Construction.on_devastated): the town hall
## it went for ends its raid (it is gone, as after burning a hut); anything
## else, it picks again.
func on_devastated_target(b: Building) -> void:
	if b != raid_target or enemy.dead:
		return
	raid_target = null
	if b is TownHall:
		raid = Raid.DONE
		enemy.get_in("it devastated %s" % b.label())


## May a lurker of `v` be on `t`? Outside its walls, within the leash.
func in_lurk_range(v: Village, t: Vector2i) -> bool:
	if v.rect.has_point(t) or not enemy.game.world.pathing.is_walkable(t):
		return false
	return Hero.rect_distance(v.rect, Vector2(t)) <= Config.SIEGE_APPROACH + Config.LURK_LEASH


## The way a lurker takes from `from` to `to`: never through `v`'s walls (an
## intact gate is open to find_way, but not to something that can't break
## in), and never further out than its leash (or than it already is). Empty if
## there is none. The snake asks it too, so it only picks prey it can walk to.
func lurk_way(v: Village, from: Vector2i, to: Vector2i) -> PackedVector2Array:
	var p := enemy.game.world.pathing.find_path_outside(from, to, v.rect)
	var limit := maxf(Config.SIEGE_APPROACH + Config.LURK_LEASH, Hero.rect_distance(v.rect, Vector2(from)))
	for at in p:
		if Hero.rect_distance(v.rect, at) > limit:
			return PackedVector2Array()
	return p


## Is `at` within reach (plus Config.LURK_TOWER_MARGIN) of a manned tower of any village whose unit can hurt it?
func tower_reach(at: Vector2) -> bool:
	var margin := Config.LURK_TOWER_MARGIN
	for b in enemy.game.world.towers():
		var t := b as Tower
		if (
				t and t.garrison != null and t.garrison.state == MilitaryUnit.State.STATIONED
				and t.garrison.can_hurt(enemy)
				and t.act_center().distance_to(at) <= t.range_tiles() + margin
		):
			return true
	return false


## Spatial magic on an enemy breaking in: thrown back up the field, tile by
## tile, over ground it can walk.
func push_back(tiles: float) -> void:
	var v := enemy.target_village
	var air := enemy.flies()
	var t := enemy.current_tile()
	for i in maxi(1, roundi(tiles)):
		var best := t
		var here := enemy.game.siege.value(v, t, air)
		var best_k := -INF
		for n in MapData.neighbors4(t):
			var val := enemy.game.siege.value(v, n, air)
			if (
					val >= Siege.BLOCKED or val <= here
					or enemy.game.siege.enter_cost(v, n, air) > Config.SIEGE_SLOW_COST
					or (not air and enemy.game.siege.barrier_at(v, n) != null)
			):
				continue
			# Farther from the huts; between equals, farther from the walls.
			var k := val * 100.0 + Hero.rect_distance(v.rect, Vector2(n))
			if k > best_k:
				best_k = k
				best = n
		if best == t:
			break
		t = best
	breach = null
	enemy.path = PackedVector2Array()
	enemy.path_index = 0
	enemy.set_grid_pos(Vector2(t) + enemy.jitter)
	Combat.burst(enemy.game, "warp", enemy.position + Vector2(0, -16), 0.8)


## A lurker at its village: in through a breach if there is one (the open
## field: no intact barrier on the way), else it roams outside the walls.
func _lurk_tick(v: Village, delta: float) -> bool:
	var here := enemy.current_tile()
	if enemy.game.siege.open_way(v):
		if enemy.is_lurking():
			enemy.start_siege()
			enemy.path = PackedVector2Array()
			enemy.path_index = 0
			v.events.debug("%s goes in through the breach" % enemy.label())
		if enemy.path_index < enemy.path.size():
			enemy.step_path(delta)
			return true
		if v.rect.grow(-1).has_point(here):
			return _raid_tick(v, delta, "a lurker through a breach")
		var hut := enemy.game.siege.hut_at(v, here)
		if hut != null:
			raid_hut = hut
			enemy.get_in("a lurker through a breach")
			return true
		if enemy.game.siege.open_value(v, here) >= Siege.BLOCKED:
			return _to_field(v, enemy.game.siege.open_entry(v, here), delta)
		var n := enemy.game.siege.open_next_step(v, here)
		if n == here:
			enemy.stand_still()
			return true
		enemy.follow(PackedVector2Array([enemy.grid_pos, Vector2(n) + enemy.jitter]))
		enemy.step_path(delta)
		return true
	if not enemy.is_lurking():
		enemy.start_lurk()
		enemy.path = PackedVector2Array()
		enemy.path_index = 0
		_lurk_rest = 0.0
		v.events.debug("%s can't break in and lurks outside the walls" % enemy.label())
	lurked += delta
	if enemy.path_index < enemy.path.size():
		enemy.step_path(delta)
		return true
	enemy.stand_still()
	_lurk_rest -= delta
	if _lurk_rest > 0.0:
		return true
	_lurk_rest = randf_range(Config.LURK_REST.x, Config.LURK_REST.y)
	var goal := enemy.behavior.lurk_goal(enemy)
	var p := PackedVector2Array()
	if goal != Vector2.INF and in_lurk_range(v, Vector2i(goal.round())):
		var at := Vector2i(goal.round())
		if at == here:
			return true  # (on its quarry's tile: the behaviour bites)
		p = lurk_way(v, here, at)
	if p.size() < 2:  # (nobody to go for, or no way to them: it roams instead of standing still)
		var to := _roam_tile(v)
		if to != here:
			p = lurk_way(v, here, to)
	if p.size() >= 2:
		p[0] = enemy.grid_pos
		enemy.follow(p)
	return true


## Somewhere to roam to: a stretch away, outside `v`'s walls within the
## leash; shy kinds ("lurk_shy") out of the reach of manned towers.
func _roam_tile(v: Village) -> Vector2i:
	var here := enemy.current_tile()
	var shy := enemy.data().lurk_shy
	var fallback := here
	for i in 16:
		var d := Vector2.from_angle(randf() * TAU) * randf_range(Config.LURK_STRETCH.x, Config.LURK_STRETCH.y)
		var t := Vector2i((enemy.grid_pos + d).round())
		if not in_lurk_range(v, t):
			continue
		if shy and tower_reach(Vector2(t)):
			if fallback == here:
				fallback = t
			continue
		return t
	return fallback


## Walks from outside its village's field to `to`, the field tile nearest it
## (from where the field leads on). Without one it waits.
func _to_field(_v: Village, to: Vector2i, delta: float) -> bool:
	if to.x < 0:
		enemy.stand_still()
		return true
	var p := enemy.find_way(enemy.current_tile(), to)
	if p.size() < 2:
		enemy.stand_still()
		return true
	p[0] = enemy.grid_pos
	enemy.follow(p)
	enemy.step_path(delta)
	return true


## In front of a barrier: hits it (EnemyBehavior.siege_attack) and now and
## then checks for a clearly cheaper way.
func _at_barrier(v: Village) -> void:
	enemy.stand_still()
	enemy.face(Vector2(breach.tile))
	if _scan <= 0.0:
		_scan = Config.SIEGE_RESCAN
		var here := enemy.current_tile()
		var now := enemy.game.siege.way_cost(v, breach.tile, false)
		var best := enemy.game.siege.best_way(v, here, false)
		if best < Siege.BLOCKED and best + Config.SIEGE_SWITCH_MARGIN * Siege.STEP < now:
			breach = null
			return
	if _blow_cd > 0.0:
		return
	var cd := enemy.behavior.siege_attack(enemy, breach)
	if cd > 0.0:
		_blow_cd = cd


# --- inside the walls (docs/siege-design.md §5.3) ---------------------------------------

## Inside its village: whether it raids is rolled once (raid_chance); a
## raider goes for a target by a coin flip (raid_target) and burns it (a
## hut: it is gone) or hits it until it is devastated (the town hall: it is
## gone; anything else: it picks again). Kinds with a raid of their own
## (a wolf's maul) get in at once. Returns true (it is busy here).
func _raid_tick(v: Village, delta: float, how: String) -> bool:
	if enemy.data().raid != "":
		enemy.get_in(how)
		return true
	if raid == Raid.UNDECIDED:
		raid = Raid.RAIDS if enemy.game.raid_roll(enemy) else Raid.SPARES
		if raid == Raid.SPARES:
			enemy.get_in(how)  # (Game.on_enemy_reached_gate: it melts away)
			return true
	if not _raid_target_ok(v, raid_target):
		raid_target = _pick_raid_target(v)
		enemy.path = PackedVector2Array()
		enemy.path_index = 0
		if raid_target != null:
			v.events.debug("%s goes for %s" % [enemy.label(), raid_target.label()])
	if raid_target == null:
		enemy.stand_still()  # (nothing left to burn: it waits for the defenders)
		return true
	var here := enemy.current_tile()
	if raid_target is Hut:
		if here == raid_target.tile:
			raid_hut = raid_target as Hut
			enemy.get_in(how)
			return true
		return _raid_walk(raid_target.tile, delta)
	if raid_target.neighbour_tiles().has(here):
		enemy.stand_still()
		enemy.face(Vector2(raid_target.tile))
		_blow_cd -= delta
		if _blow_cd <= 0.0:
			var cd := enemy.behavior.siege_attack(enemy, raid_target)
			if cd > 0.0:
				_blow_cd = cd
		return true
	var stand := _stand_by(raid_target)
	if stand.x < 0:
		raid_target = null  # (no way to it: pick again)
		enemy.stand_still()
		return true
	return _raid_walk(stand, delta)


## Walks to `to` inside its village (flyers straight there). False never: it is busy.
func _raid_walk(to: Vector2i, delta: float) -> bool:
	if enemy.flies():
		enemy.follow(PackedVector2Array([enemy.grid_pos, Vector2(to) + enemy.jitter]))
	else:
		var p := enemy.find_way(enemy.current_tile(), to)
		if p.size() < 2:
			raid_target = null  # (cut off: pick again)
			enemy.stand_still()
			return true
		p[0] = enemy.grid_pos
		enemy.follow(p)
	enemy.step_path(delta)
	return true


## A walkable tile next to `b` (nearest this enemy), or (-1, -1).
func _stand_by(b: Building) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	var pathing := enemy.game.world.pathing
	for t in b.neighbour_tiles():
		if not pathing.is_walkable(t) or not (enemy.flies() or pathing.can_reach(enemy.current_tile(), t)):
			continue
		var d := Vector2(t).distance_squared_to(enemy.grid_pos)
		if d < best_d:
			best_d = d
			best = t
	return best


## Still worth going for: its village's, and an intact hut or a complete,
## not devastated building (_pick_raid_target keeps the others to inside the
## walls). `b` is a Variant: raid_target may hold a building already freed
## (torn down, World.remove_building), and a freed node passed to a
## `Building` argument is a script error before the check here runs.
func _raid_target_ok(v: Village, b: Variant) -> bool:
	if not is_instance_valid(b):
		return false
	var building := b as Building
	if building.village != v:
		return false
	if building is Hut:
		return (building as Hut).is_intact()
	return building.complete and not building.devastated


## The coin flip (Config.SIEGE_RAID_HUT_WEIGHT): the nearest intact hut or
## the nearest other target (the town hall, a building inside the walls;
## only for those that can hurt buildings). With only one kind left, that one.
func _pick_raid_target(v: Village) -> Building:
	var hut: Building = null
	var other: Building = null
	var hut_d := INF
	var other_d := INF
	var breaks := enemy.data().siege > 0.0
	for b in v.buildings():
		if not _raid_target_ok(v, b) or b.barrier != null or b is Warehouse or b is HallBench:
			continue
		var d := Vector2(b.tile).distance_squared_to(enemy.grid_pos)
		if b is Hut:
			if d < hut_d:
				hut_d = d
				hut = b
		elif breaks and v.rect.grow(-1).has_point(b.tile) and d < other_d:
			other_d = d
			other = b
	if hut == null or other == null:
		return hut if hut != null else other
	return hut if enemy.game.raid_rng.randf() < enemy.game.siege.raid_hut_weight else other
