class_name Civilian
extends Unit
## A villager. Lives in the village; hidden while resting at home.
## Subclasses implement their job as a small state machine in `_tick`.
## Every villager outside watches its surroundings (surveillance) and runs
## home when an enemy comes close; subclasses react in `_on_evade`.

signal died(civ: Civilian)

## Number within its role (see label()).
var uid := 0
## Co-op client: what the host says this villager is doing.
var net_status := ""
var role := &""
## A name of their own (a scenario's named villager: "Einar"); "" for none.
var given_name := ""
## The village this villager (or hero) belongs to; set before setup().
var village: Village
## The hut this villager lives in (every villager has one home: this, or the
## town hall with Hall quarters, then this is null; home_building).
var hut: Hut = null
var at_home := true
## Its own max HP, before any boost (the hero's comes from her level). What it
## really has is max_hp(); a boost goes into hp_boost, never into this.
var base_max_hp := Config.CIVILIAN_HP
## A scenario's multiplier on its max HP for a while (scenario 9's priest in the
## octopus's grip), back to 1 when it is over. Not saved: only a scenario sets
## it, and scenarios are not saved.
var hp_boost := 1.0
var hp := Config.CIVILIAN_HP
var rest_timer := 0.0
var evading := false
## Recovering (Config.CIVILIAN_RECOVER_SHARE; docs/village-design.md): a hit
## left it badly hurt, so it goes home and stays there until its HP is full,
## then back to work. Only damage starts it (take_damage); never the hero.
var recovering := false
var _threat_timer := 0.0
## Fleeing away from enemies (not home: flees_away).
var _fleeing_away := false
## Seconds until a fleeing villager looks whether the enemies are gone.
var _flee_check := 0.0


## Its walking speed: its role's, plus what its village's advancements add (Quick feet).
func walk_speed() -> float:
	return CivilianData.find(role).speed * (1.0 + (village.walk_bonus(role) if village else 0.0))


## Its max HP: base_max_hp times its hp_boost and what its village's
## advancements add (Thick-skinned; never for the hero, see hp_share). Worked
## out on each call, so researching it raises only the max: the current HP
## stays and heals at home.
func max_hp() -> float:
	return base_max_hp * hp_boost * (1.0 + hp_share())


## The share its max HP is raised by (Thick-skinned: "civilian_hp").
func hp_share() -> float:
	return village.adv_bonus("civilian_hp") if village else 0.0


func setup(p_game: Game, p_role: StringName) -> void:
	game = p_game
	role = p_role
	speed = walk_speed()
	_init_sprite("unit_" + String(role))
	set_grid_pos(Vector2(village.center))
	_set_home(true)
	hp = max_hp()
	rest_timer = randf_range(0.2, 1.5)
	add_to_group(Groups.OBSERVERS)
	# Enemies can hurt them; see take_damage.
	add_to_group(Groups.VILLAGERS)


func display_name() -> String:
	return CivilianData.find(role).display_name


## What it's doing, for panels (status(); on co-op clients as the host says).
func status_text() -> String:
	if game.is_client:
		return net_status
	if recovering and not _fleeing_away:
		return "recovering" if at_home else "going home to recover"
	return status()


## Log name, numbered per role: "farmer 3"; a named villager by name.
func label() -> String:
	return given_name if given_name != "" else "%s %d" % [display_name().to_lower(), uid]


func _process(delta: float) -> void:
	if dead:
		return
	if game.is_client:
		net_follow(delta)  # the host simulates; we just follow
		return
	_home_regen(delta)
	if not at_home and not evading and wants_to_evade() and not inside_walls():
		_threat_timer -= delta
		if _threat_timer <= 0.0:
			_threat_timer = 0.25
			if enemy_nearby():
				_evade()
	if evading:
		_flee_check -= delta
		if _flee_check <= 0.0:
			_flee_check = Config.FLEE_CHECK_EVERY
			if not _enemy_within(clear_radius()):
				_coast_clear()
				return
			if _fleeing_away and enemy_nearby():
				_flee_away_or_home()  # (more of them on the way: another way, or home)
		if step_path(delta):
			if _fleeing_away:
				# Got away: work again if the coast is clear, else on (or home).
				if _enemy_within(clear_radius()):
					_flee_away_or_home()
				else:
					_coast_clear()
				return
			arrive_home()
			evading = false
			rest_timer = Config.EVADE_REST
			_after_evade()
		return
	if recovering and at_home:
		if hp < max_hp():
			return  # (home until full, whatever its role or rest timer says)
		recovering = false
		_after_recover()
	_tick(delta)


func enemy_nearby() -> bool:
	return _enemy_within(flee_radius())


## How close an enemy comes before she runs: EVADE_RADIUS, less with Fearless
## (AdvancementData flee_radius).
func flee_radius() -> float:
	return Config.EVADE_RADIUS * _fear()


## How far the nearest enemy must be before she goes back to work (FLEE_CLEAR_RADIUS, less with Fearless).
func clear_radius() -> float:
	return Config.FLEE_CLEAR_RADIUS * _fear()


func _fear() -> float:
	var a: AdvancementData = village.adv_with(&"flee_radius") if village != null else null
	return a.flee_radius if a != null else 1.0


func _enemy_within(r: float) -> bool:
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var g := node as Enemy
		if not g.dead and g.scary() and g.grid_pos.distance_to(grid_pos) < r:
			return true
	return false


func _evade() -> void:
	_reveal_camps()
	evading = true
	_flee_check = Config.FLEE_CHECK_EVERY
	_on_evade()
	sprite.rotation = 0.0
	float_text("Enemies!", UiTheme.ALARM)
	_flee_away_or_home()


## Runs away from the enemies if its role may (flees_away) and there is
## somewhere to go, else home.
func _flee_away_or_home() -> void:
	if flees_away():
		var to := _away_tile()
		if to != Vector2i(-1, -1):
			var p := game.world.pathing.find_path(current_tile(), to)
			if not p.is_empty():
				village.events.debug("%s flees from enemies to %s" % [label(), str(to)])
				_fleeing_away = true
				follow(p)
				return
	village.events.debug("%s flees home from enemies" % label())
	_fleeing_away = false
	head_home()


## Whether it runs away from enemies instead of home (FLEE_AWAY_DISTANCE off,
## see _away_tile). Villagers run home; the explorer and the hero exploring
## override this, since going home would waste the exploring done.
func flees_away() -> bool:
	return false


## A tile about FLEE_AWAY_DISTANCE away, on explored land the village can
## reach, in a direction that doesn't lead towards the enemies near it, as
## far from the nearest of them as can be (at least clear_radius()); or
## (-1, -1).
func _away_tile() -> Vector2i:
	var foes: Array[Vector2] = []
	var sum := Vector2.ZERO
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var g := node as Enemy
		if not g.dead and g.scary() and g.grid_pos.distance_to(grid_pos) < 3.0 * Config.FLEE_AWAY_DISTANCE:
			foes.append(g.grid_pos)
			if g.grid_pos.distance_to(grid_pos) < Config.EVADE_RADIUS + 1.0:
				sum += (g.grid_pos - grid_pos).normalized()
	var towards := sum.normalized()
	var pathing := game.world.pathing
	var best := Vector2i(-1, -1)
	var best_d := clear_radius()
	for i in 16:
		var dir := Vector2.from_angle(TAU * i / 16.0)
		if dir.dot(towards) > 0.1:
			continue  # (towards them)
		var t := Vector2i((grid_pos + dir * Config.FLEE_AWAY_DISTANCE).round())
		if not pathing.is_walkable(t) or not game.fog.is_explored_by(village.id, t) or not pathing.can_reach(village.center, t):
			continue
		var d := INF
		for f in foes:
			d = minf(d, f.distance_to(Vector2(t)))
		if d >= best_d:
			best_d = d
			best = t
	return best


## No enemy near any more: back to work; recovering, on home instead (the
## flee ends there).
func _coast_clear() -> void:
	if not recovering:
		_back_to_work()
	elif _fleeing_away:
		_fleeing_away = false
		head_home()


## The enemies are gone: no more running, back to work from right here.
func _back_to_work() -> void:
	village.events.debug("%s: the enemies are gone, back to work" % label())
	evading = false
	_fleeing_away = false
	path = PackedVector2Array()
	path_index = 0
	_set_moving(false)
	resume_work()


## Fleeing from a monster camp's guards: the camp is uncovered (and found) for
## our village, so the hero can be sent to attack it even while the fog by it
## stays (explorers keep away from camps).
func _reveal_camps() -> void:
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var g := node as Enemy
		if g.dead or g.grid_pos.distance_to(grid_pos) >= Config.EVADE_RADIUS or not (g.behavior is CampBehavior):
			continue
		var camp := (g.behavior as CampBehavior).camp as MapObject
		if is_instance_valid(camp) and not camp.is_found_by(village):
			game.fog.reveal(Vector2(camp.tile), Config.CAMP_REVEAL, village.id)
			camp.on_found(village.id, false)
			village.events.info("%s fled from %s" % [label().capitalize(), camp.label()])


## A loaded game (docs/save-design.md): out in the field (state, carried
## loads and claims as saved), it asks once what to do from here and does it.
## Roles override this; by default it walks home and starts again from there.
func resume_work() -> void:
	evading = true
	_fleeing_away = false
	_flee_check = Config.FLEE_CHECK_EVERY
	_on_evade()
	head_home()


## Sent home at once, the way fleeing goes (and resting there after), from
## wherever they are: a scenario's story (scenario 9's priest, freed from the
## octopus, runs for his church).
func run_home() -> void:
	evading = true
	_on_evade()
	head_home()


## Override: false for units that stand and fight (the hero in Protect mode).
func wants_to_evade() -> bool:
	return true


## Override: true while at its workplace, tending it (the trader, the merchant).
func tending() -> bool:
	return false


## Override: called for every action worth experience (only the hero learns).
## One frame of building on a site: a builder wobbles as it hammers (the
## hero only swings her arm, Hero.build_motion).
func build_motion(delta: float) -> void:
	_bob += delta * 14.0
	sprite.rotation = sin(_bob) * 0.15


func on_action(_action: HeroData.XpAction) -> void:
	pass


## The building this villager works at (farm, camp), or null. Roles with a
## workplace (CivilianData.works_at) implement assign(b) / unassign() too.
func workplace() -> Building:
	return null


## Override: unexplored tile this unit is heading for, if exploring.
func exploring_target() -> Vector2i:
	return Vector2i(-1, -1)


## Override: drop or pause the current job when running from enemies.
func _on_evade() -> void:
	pass


## Override: back home safely after evading.
func _after_evade() -> void:
	pass


## Override: recovered at home (HP full again), about to go on with its role's
## usual leave-home logic.
func _after_recover() -> void:
	pass


# --- surveillance (Groups.OBSERVERS) -------------------------------------------

func sight_radius() -> float:
	return 0.0 if at_home or dead else Config.UNIT_SIGHT


func sight_center() -> Vector2:
	return grid_pos


## Override with the job logic.
func _tick(_delta: float) -> void:
	pass


## Short status line for the UI.
func status() -> String:
	if evading:
		return "fleeing from enemies"
	return "resting" if at_home else "out"


func _set_home(v: bool) -> void:
	at_home = v
	visible = not v


## Leave the village towards `target`. Returns false when there's no way there.
func head_out(target: Vector2i) -> bool:
	return head_out_on(find_way(home_spot() if at_home else current_tile(), target))  # (from home: that is where they come out)


## head_out along a way already found (from home_spot() when at home, else
## from where it stands). False when it is empty.
func head_out_on(p: PackedVector2Array) -> bool:
	if p.is_empty():
		return false
	if at_home:
		set_grid_pos(Vector2(home_spot()))
		_set_home(false)
	elif p.size() > 1:
		p[0] = grid_pos  # from where it stands: no step back to its tile's centre first
	follow(p)
	return true


## Where they step out from when they leave home, and go in when they get
## back (the village centre; the hero: her own post, a tent outside the walls
## in some scenarios; a resident: a home of their own, scenario 9's church).
func home_spot() -> Vector2i:
	return village.center


## The building it lives in: its hut, or the town hall (Hall quarters); null for none.
func home_building() -> Building:
	if is_instance_valid(hut):
		return hut
	var h := village.town_hall() if village != null else null
	return h if h != null and h.resident == self else null


func head_home() -> void:
	var p := find_way(current_tile(), home_spot())
	if p.is_empty():
		arrive_home()  # stuck somewhere: just teleport home
		return
	follow(p)


func arrive_home() -> void:
	set_grid_pos(Vector2(home_spot()))
	_set_home(true)
	_set_moving(false)


## Out and about where enemies can get at it (not at home, not inside a mine,
## not inside the village walls).
func is_exposed() -> bool:
	return not at_home and not dead and visible and not inside_walls()


## Within the village walls: safe while no enemy is in there too
## (docs/siege-design.md §5.3), so villagers working there (a builder on a
## hut) carry on through an attack until the walls are broken.
func inside_walls() -> bool:
	var vid := game.map.village_at(current_tile())
	if vid < 0:
		return game.map.in_village(current_tile())  # (a ruin nobody plays)
	return not game.siege.breached(vid)


## Hurt by an enemy (a blow, a bite, a spell): at 0 HP the villager dies.
## Villagers never fight back; they flee (see _evade). Poison already in them
## goes on at home too (Poison). Any hit that leaves them below
## CIVILIAN_RECOVER_SHARE of their max HP sends them home to recover.
func take_damage(amount: float, source = null, category := Damage.Category.PURE) -> void:
	if dead or (category != Damage.Category.POISON and not is_exposed()):
		return
	hp -= amount
	queue_redraw()
	flash(Config.HIT_FLASH_UNIT)
	if hp <= 0.0:
		hp = 0.0
		var why := "from the attack of %s" % game.who(source)
		if category == Damage.Category.POISON:
			why = "of %s's poison" % game.who(source) if is_instance_valid(source) else "of poison"
		village.population.kill(self, why, "enemies")
		return
	if not evading and is_exposed() and wants_to_evade():
		_evade()
	if not recovering and hp < Config.CIVILIAN_RECOVER_SHARE * max_hp():
		_start_recovering()


## A hit left it below CIVILIAN_RECOVER_SHARE: home to recover. Fleeing, the
## flee runs on and ends at home (_coast_clear); at home, it stays; out with
## no enemy to run from (poison), it walks home at once.
func _start_recovering() -> void:
	recovering = true
	village.events.debug("%s goes home to recover" % label())
	if not evading and not at_home:
		head_home_to_recover()


## Recovering out in the field and not fleeing (a poison tick, a loaded game):
## home at once the way fleeing goes, the job dropped for others to take and
## whatever it carries kept for home.
func head_home_to_recover() -> void:
	evading = true
	_fleeing_away = false
	_flee_check = Config.FLEE_CHECK_EVERY
	sprite.rotation = 0.0
	_on_evade()
	head_home()


## At home, hurt villagers regen their HP (recovering ones stay until full).
func _home_regen(delta: float) -> void:
	if not at_home:
		return
	var most := max_hp()
	if hp < most:
		hp = minf(most, hp + Config.CIVILIAN_REGEN * delta)
		queue_redraw()


func _draw() -> void:
	if dead or at_home:
		return
	var most := max_hp()
	if hp >= most:
		return
	_draw_hp_bar(24.0, -44.0, 4.0, hp / most, Color("3a2a10"), Color("8fd05a"))


## Called by Population when this villager is killed (or retires: `note` is
## what floats up). Subclasses release jobs.
func kill(note: String = "lost") -> void:
	if dead:
		return
	dead = true
	_release_jobs()
	died.emit(self)
	if visible:
		float_text("%s %s" % [display_name(), note], UiTheme.ALARM if note == "lost" else UiTheme.MUTED)
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 0.0, 0.4)
		tw.tween_callback(queue_free)
	else:
		queue_free()


func _release_jobs() -> void:
	pass
