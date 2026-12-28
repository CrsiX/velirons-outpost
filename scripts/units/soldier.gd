class_name Soldier
extends Unit
## The body of a MilitaryUnit outside: walking to or from a post (or another
## village), or out on a sortie from a bench post (BenchPost). Soldiers watch their surroundings
## (surveillance) and can be hurt (enemies stop to fight them; witches'
## spells hit them): the damage goes to the unit's HP, and at 0 it is downed
## (Army.down). Walking soldiers don't fight back, they keep walking.
##
## On a sortie (docs/military-design.md §5) it fights near its bench post:
## melee units close in and strike; ranged units walk until the nearest enemy
## is within their own range, then shoot (their behavior, with this body as
## the post); healers stay with their comrades; summoners step outside and
## summon; a Death Priest stands still while its ray is on an enemy; a High
## Priest (support) keeps with its comrades and blesses them.
## They never chase beyond the post's turn-out range + SORTIE_LEASH and walk back to
## their bench once no enemy is left in range. They step down from their bench
## to the yard's way out (LEAVE) and back onto it (SEAT), so nobody pops in or
## out of sight at the post. An Inquisitor picks its target
## by its "hunt" priorities (witches, then the unholy; see _hunt_distance).
## A warrior shouts his war cry while out (Combat.war_cry); a halberdier goes
## for flyers too; a berserker turns redder as it loses HP (its rage:
## MilitaryUnit.rate).

signal arrived(soldier: Soldier)

enum Mode { WALK, LEAVE, SORTIE, BACK, SEAT }

var unit: MilitaryUnit
var mode := Mode.WALK
## The bench post it turned out from (on a sortie).
var bench_post: BenchPost = null
## Out to guard this farm, stall or market (a Larder) against rats (else:
## around its bench post).
var farm: Larder = null
var target: Enemy = null
## Its unit's village (for surveillance, gold for kills, the log).
var village: Village:
	get: return unit.village if unit else null

var _think := 0.0
var _strike_cd := Cooldown.new()
var _cry_cd := Cooldown.new()
var _calm := 0.0
var _chase_tile := Vector2i(-9999, -9999)


func setup(p_game: Game, p_unit: MilitaryUnit, from: Vector2i) -> void:
	game = p_game
	unit = p_unit
	speed = unit.data().speed
	_init_sprite("unit_" + unit.kind)
	UnitFx.show_unit(sprite, unit.kind)
	UnitFx.add_halo(sprite, game, func() -> Vector2: return grid_pos if unit.data().blessable else Vector2.INF)
	UnitFx.add_cry_mark(sprite, game, func() -> Haste: return unit.cry)
	UnitFx.add_hunger_mark(sprite, game, func() -> MilitaryUnit: return unit)
	set_grid_pos(Vector2(from))
	add_to_group(Groups.OBSERVERS)
	add_to_group(Groups.MELEE_DEFENDERS)
	add_to_group(Groups.FIELD_UNITS)


func label() -> String:
	return unit.label()


## Starts walking to `tile`. Returns false when there is no way there.
func walk_to(tile: Vector2i) -> bool:
	var p := game.world.pathing.find_path(current_tile(), tile)
	if p.is_empty():
		return false
	follow(p)
	return true


## Its unit became another kind (specialised while out or on the way): its
## look and its walking speed follow.
func refresh_kind() -> void:
	speed = unit.data().speed
	sprite.self_modulate = Color.WHITE  # (a berserker's red; _process sets it again for one)
	UnitFx.show_unit(sprite, unit.kind)
	queue_redraw()


func start_sortie(b: BenchPost, p_farm: Larder = null) -> void:
	bench_post = b
	farm = p_farm
	mode = Mode.SORTIE
	_calm = 0.0
	# A warrior shouts as soon as he is out.
	_cry_cd = Cooldown.new()
	UnitFx.show_unit(sprite, unit.kind)
	var bench := b.bench_point(unit)
	if bench.is_finite():
		set_grid_pos(bench)
		follow(PackedVector2Array([bench, Vector2(b.work_tile())]))
		mode = Mode.LEAVE


func _process(delta: float) -> void:
	if unit and unit.has_stat(MilitaryData.Stat.RAGE):  # (the berserker: redder the more HP it has lost)
		var missing := clampf(1.0 - unit.hp / unit.max_hp(), 0.0, 1.0)
		sprite.self_modulate = Color(1.0, 1.0 - 0.6 * missing, 1.0 - 0.6 * missing)
	if game.is_client:
		net_follow(delta)  # the host simulates; we just follow
		return
	if dead:
		return
	match mode:
		Mode.WALK:
			# A unit sent to another village is theirs as soon as it's inside their walls.
			var entered := unit.state == MilitaryUnit.State.TRAVELLING and unit.travel_to.rect.has_point(current_tile())
			if step_path(delta) or entered:
				arrived.emit(self)
		Mode.LEAVE:
			if step_path(delta):
				mode = Mode.SORTIE
		Mode.SORTIE:
			_sortie(delta)
		Mode.BACK:
			if step_path(delta):
				_to_bench()
		Mode.SEAT:
			if step_path(delta):
				arrived.emit(self)


# --- bench post sortie ---------------------------------------------------------------------

## Out on a sortie (stepping down from its bench counts; walking back doesn't).
func out_fighting() -> bool:
	return mode == Mode.SORTIE or mode == Mode.LEAVE


## Back at its bench post: up onto its bench (then it is home).
func _to_bench() -> void:
	var bench := bench_post.bench_point(unit) if is_instance_valid(bench_post) else Vector2.INF
	if not bench.is_finite():
		arrived.emit(self)
		return
	follow(PackedVector2Array([grid_pos, bench]))
	mode = Mode.SEAT


func _sortie(delta: float) -> void:
	if not is_instance_valid(bench_post):
		mode = Mode.WALK
		arrived.emit(self)
		return
	_think -= delta
	_strike_cd.tick(delta * unit.rate(game, grid_pos))
	if unit.has_stat(MilitaryData.Stat.CRY):
		_war_cry(delta)
	if unit.behavior.is_focused():
		# Its ray is on an enemy: it stands its ground until that ends.
		_calm = 0.0
		_set_moving(false)
		unit.behavior.tick(self, unit, delta)
		return
	if _think <= 0.0:
		_think = 0.3
		if farm != null and (not is_instance_valid(farm) or bench_post.enemy_near()):
			farm = null  # a real threat at the barracks comes first
		target = _nearest_foe()
	if target == null:
		_calm += delta
		if _calm >= 1.0:  # nobody left in range: back to the bench
			mode = Mode.BACK
			if not walk_to(bench_post.work_tile()):
				_to_bench()
		elif unit.role() in [MilitaryData.Role.HEALER, MilitaryData.Role.SUMMONER, MilitaryData.Role.SUPPORT]:
			unit.behavior.tick(self, unit, delta)
		return
	_calm = 0.0
	match unit.role():
		MilitaryData.Role.MELEE:
			if target.grid_pos.distance_to(grid_pos) > target.melee_reach(unit.field_range()):
				_close_in(delta, target.grid_pos)
			else:
				_set_moving(false)
				face(target.grid_pos)
				if _strike_cd.is_ready():
					_strike_cd.restart(unit.stat(MilitaryData.Stat.COOLDOWN))
					Combat.attack(game, unit, muzzle_position(), target, self)
					recoil()
		MilitaryData.Role.RANGED:
			if target.grid_pos.distance_to(grid_pos) > unit.field_range() * 0.95:
				_close_in(delta, target.grid_pos)
			else:
				_set_moving(false)
				unit.behavior.tick(self, unit, delta)
		MilitaryData.Role.HEALER, MilitaryData.Role.SUPPORT:
			var mates := _comrades_center()
			if mates.distance_to(grid_pos) > 1.2:
				_close_in(delta, mates)
			else:
				_set_moving(false)
			unit.behavior.tick(self, unit, delta)
		MilitaryData.Role.SUMMONER:
			_set_moving(false)  # summons from just outside the barracks
			unit.behavior.tick(self, unit, delta)


## The enemy within its bench post's reach nearest to this soldier. With "hunt"
## priorities (Inquisitor) the lowest effective distance (see _hunt_distance);
## it keeps its current target unless another is hunt_switch tiles better.
## Held by an octopus's arm, it fights the arm. Monsters under water are no
## targets; melee goes only for what it can reach (Enemy.melee_ok).
func _nearest_foe() -> Enemy:
	if is_instance_valid(held_by) and not held_by.dead:
		return held_by as Enemy
	var reach := bench_post.activation_range() + Config.SORTIE_LEASH
	var home := bench_post.act_center()
	if farm != null:
		reach = Config.FARM_DEFENSE_LEASH
		home = Vector2(farm.tile)
	var best: Enemy = null
	var best_d := INF
	var flyers := unit.hits_flyers()
	var hunt := unit.data() as InquisitorData
	var current_d := INF
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if not e.targetable() or e.grid_pos.distance_to(home) > reach:
			continue
		if not unit.can_face(e):
			continue  # (a ghost takes no melee or projectile damage)
		if e.flies() and not flyers:
			continue  # (out of a blade's reach: it only gets hit back, see counter_strike)
		if unit.role() == MilitaryData.Role.MELEE and not e.melee_ok(grid_pos):
			continue  # (under water out of reach, or a siren in the water)
		var d := _hunt_distance(e, e.grid_pos.distance_to(grid_pos), hunt) + (Enemy.LOW_PRIORITY_TILES if e.low_priority() else 0.0)
		if e == target:
			current_d = d
		if d < best_d:
			best_d = d
			best = e
	if hunt != null and current_d < INF and best_d > current_d - hunt.hunt_switch:
		return target  # not clearly better: it stays in its fight
	return best


## An Inquisitor's priority class of `e`: "witch" (a witch: WitchData),
## "unholy" (Enemy.is_unholy: EnemyData.unholy, raised by a necromancer, or
## undead) or "".
static func hunt_class(e: Enemy) -> String:
	if e.data() is WitchData:
		return "witch"
	if e.is_unholy():
		return "unholy"
	return ""


## `d` (tiles) minus the bonus of `e`'s class in `hunt` (an inquisitor's
## data; null: none), if it is within that class's max; beyond it, `e` counts
## like any other enemy.
static func _hunt_distance(e: Enemy, d: float, hunt: InquisitorData) -> float:
	var c := hunt_class(e) if hunt != null else ""
	var h := hunt.hunt_of(c) if c != "" else Vector2.ZERO
	if h == Vector2.ZERO or d > h.y:
		return d
	return d - h.x


## A warrior out on a sortie: at once, and then every cry_interval seconds,
## his war cry hastes every ally around him (Combat.war_cry).
func _war_cry(delta: float) -> void:
	_cry_cd.tick(delta * unit.hunger_rate())
	if not _cry_cd.is_ready():
		return
	_cry_cd.restart((unit.data() as WarriorData).cry_interval)
	Combat.war_cry(game, village, grid_pos, (unit.data() as WarriorData).cry_radius, unit.stat(MilitaryData.Stat.CRY), unit.stat(MilitaryData.Stat.CRY_TIME))
	village.events.debug("%s shouts a war cry" % label())
	recoil()


## A flyer hit it: a melee unit whose blow is ready strikes back at once.
func counter_strike(e: Enemy) -> void:
	if dead or not out_fighting() or unit.role() != MilitaryData.Role.MELEE or not _strike_cd.is_ready() or e.dead:
		return
	_strike_cd.restart(unit.stat(MilitaryData.Stat.COOLDOWN))
	face(e.grid_pos)
	Combat.attack(game, unit, muzzle_position(), e, self)
	recoil()


func _close_in(delta: float, to: Vector2) -> void:
	var pathing := game.world.pathing
	var tile := Vector2i(to.round())
	var open := pathing.is_walkable(tile)
	if not open:
		var stand := pathing.stand_near(tile, grid_pos)  # (it stands where we can't: get as near as we can)
		tile = stand if stand != Vector2i(-1, -1) else pathing.nearest_walkable(tile)
	if path_index >= path.size() or tile != _chase_tile:
		_chase_tile = tile
		var p := pathing.find_path(current_tile(), tile)
		if p.is_empty():
			return
		p[0] = grid_pos
		if open:
			p[p.size() - 1] = to
		follow(p)
	step_path(delta)


## Where the other units out from the same bench post are (or its door).
func _comrades_center() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for s in get_tree().get_nodes_in_group(Groups.FIELD_UNITS):
		var so := s as Soldier
		if so != self and so.bench_post == bench_post and so.out_fighting() and not so.dead:
			sum += so.grid_pos
			n += 1
	return sum / n if n > 0 else Vector2(bench_post.work_tile())


## Hungry (its village out of food), it walks Config.HUNGER_PENALTY slower.
func _walk_factor() -> float:
	return super._walk_factor() * (1.0 - Config.HUNGER_PENALTY if unit and unit.hungry() else 1.0)


# --- taking hits ---------------------------------------------------------------------------

func _is_dead() -> bool:
	return unit == null or unit.is_downed() or is_queued_for_deletion()


func take_damage(amount: float, source = null, category := Damage.Category.PURE) -> void:
	if dead:
		return
	if unit.hungry():
		amount *= 1.0 + Config.HUNGER_PENALTY
	unit.hp -= amount
	# A High Priest hit in melee on a sortie strikes back once its blow is ready.
	if unit.role() == MilitaryData.Role.SUPPORT and category == Damage.Category.MELEE and source is Enemy and out_fighting() \
			and _strike_cd.is_ready() and unit.hp > 0.0 and not source.dead:
		_strike_cd.restart(unit.stat(MilitaryData.Stat.COOLDOWN))
		face(source.grid_pos)
		Combat.attack(game, unit, muzzle_position(), source, self)
		recoil()
	queue_redraw()
	flash(Config.HIT_FLASH_UNIT)
	if unit.hp <= 0.0:
		village.army.down(unit, source)


## Downed: gone with a little flash; no corpse.
func vanish() -> void:
	remove_from_group(Groups.MELEE_DEFENDERS)
	remove_from_group(Groups.FIELD_UNITS)
	remove_from_group(Groups.OBSERVERS)
	set_process(false)
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_property(self, "scale", Vector2(1.3, 0.4), 0.35)
	tw.chain().tween_callback(queue_free)


# --- the "post" behaviors act from on a sortie (see MilitaryBehavior) ---------------------

func act_center() -> Vector2:
	return grid_pos


func act_range() -> float:
	return unit.field_range()


func recoil() -> void:
	var tw := rig_tween()
	tw.tween_property(rig, "position", Vector2(0, -3), 0.06)
	tw.tween_property(rig, "position", Vector2.ZERO, 0.1)
	UnitFx.cast(sprite, unit.kind)


func muzzle_position() -> Vector2:
	return global_position + Vector2(0, -24)


func outer_tile() -> Vector2i:
	return current_tile()


func sight_radius() -> float:
	return Config.UNIT_SIGHT


func sight_center() -> Vector2:
	return grid_pos


func _draw() -> void:
	if dead or unit.hp >= unit.max_hp():  # (dead: also without a unit)
		return
	_draw_hp_bar(26.0, -50.0, 4.0, unit.hp / unit.max_hp(), Color("3a2a10"), Color("e0c050"))
