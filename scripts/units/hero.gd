class_name Hero
extends Civilian
## The hero: part villager, part soldier, with a sword for close combat.
## Starts in the village centre; the player picks what she does (her mode):
##   Protect - waits in the centre; when enemies come near the walls she goes out
##             and fights them (inside the walls first, then the nearest, then the strongest).
##   Build / Explore / Gather - the villager jobs, done a little less well.
##   Train   - at training grounds with a unit ready, passes her XP on to it;
##             without such grounds she protects instead, but drops any fight as
##             soon as a unit is ready to train.
##   Rest    - walks back to the village centre and goes into the town hall,
##             fighting nobody: out of reach and out of sight, she heals fast
##             there (a devastated hall: she rests in the centre instead).
##   Support - (co-op) walks to another village (`support_target`) and protects
##             it as in Protect mode: its gates, its centre. She keeps her XP,
##             heals idling in its centre, and when downed revives at home and
##             walks back. The village she helps can't give her orders.
##             Under Swift aid she may go through two open town halls
##             (_passage_way).
## Whenever she idles in the village centre (any mode) she slowly gets her HP
## back: HeroData rest_regen per second after rest_delay seconds; inside
## the town hall (Rest) faster (hall_regen).
## Every action except training earns XP (HeroData xp_<action>; the
## blow that kills an enemy earns a KILL bonus on top; both pay more while
## she is badly hurt, combat_xp_factor). XP is a float, shown rounded down. When her
## HP runs out she is downed: all XP is lost, she leaves no corpse, and she revives
## in the village centre when the wave is over (downed between waves: when the
## next one begins), still in the same mode.
## She has no hut, eats nothing and doesn't count as a villager.
## Equipment (docs/items-design.md): four slots (ItemData.Slot); an empty
## slot is its default item, today's plain hero. Worn items change her by
## modifiers (`eq`), multiplied across slots; swaps only while she is idle at
## her post at home and the town hall stands (`swap_error`). Kept when downed.

## Something shown about her in words or numbers changed (her HP: a whole point).
signal changed
## She got some HP back by resting, every frame while she does: only for what
## shows her HP as a bar.
signal rest_healed
## Struck down (0 HP).
signal downed

## How each is shown (name, word, icon, hint) is its HeroModeData.
enum Mode { PROTECT, BUILD, EXPLORE, GATHER, TRAIN, REST, SUPPORT }
## The groups she is always in: an observer for the fog, and a hero for every
## village's healing mages.
const GROUPS: Array[StringName] = [Groups.OBSERVERS, Groups.HEROES]
## The groups she is in only while in play (out of the town hall and not
## downed): enemies find and hit her through them. Never "villagers": to
## enemies she is a melee defender, not a villager, and code that merges the
## two groups must see her once.
const IN_PLAY_GROUPS: Array[StringName] = [Groups.MELEE_DEFENDERS]

var mode := Mode.PROTECT
var xp := 0.0
## 0-based: level 1 ... HeroData.max_level. Bought with her own XP; kept when downed.
var level := 0
var target: Enemy = null
var training_at: TrainingGrounds = null
## Her villager jobs, one per mode that has one.
var jobs: Dictionary[Mode, CivilianJob] = {}
## Support mode: the village she goes to protect.
var support_target: Village = null
## Real seconds left of her pause after a unit levelled up (Train).
var train_pause := 0.0
## The monster camp she was ordered to clear (docs/world-design.md §9.3).
var camp_target: MonsterCamp = null
## A warrior's war cry (Combat.war_cry): her sword is faster.
var cry := Haste.new()
## What she wears: ItemData.Slot -> item id (data/items/); a slot not in it holds
## its default. Read-only: it changes only as a whole (equip, unequip, wear), so
## what is worked out from it (_factors and the like) is never out of date.
var equipped: Dictionary[ItemData.Slot, StringName] = {}:
	set(items):
		equipped = items
		equipped.make_read_only()
		_factors.clear()
		_flags.clear()
		_effect_items.clear()
		var attack := worn_item(ItemData.Slot.WEAPON).attack
		_weapon_attack = AttackData.find(attack) if attack != &"" else null
## Seconds until her net (an accessory) can be thrown again.
var net_cooldown := 0.0
## Her figure in pieces, the arm that walks, swings and hammers (only a picture).
var look: HeroLook
## Where she lives instead of her village's centre (scenario 7: her tent
## outside the walls until Fiona lets her in); (-1, -1): the centre.
var home_override := Vector2i(-1, -1)
## Resting inside her town hall (Rest mode; _update_hall): hidden, out of reach.
var in_hall := false
## Tiles she may not walk into (scenario 9: the village, while the priests
## shut her out; an empty rect: none). Her ways go round it, and she leaves
## enemies in it alone.
var barred := Rect2i()

## The answers of eq, eq_flag and worn_with by field name, each worked out when
## first asked after `equipped` changed: she asks for every enemy she weighs.
var _factors: Dictionary[StringName, float] = {}
var _flags: Dictionary[StringName, bool] = {}
var _effect_items: Dictionary[StringName, ItemData] = {}
## Her weapon's attack (weapon_attack).
var _weapon_attack: AttackData = null
var _attack_timer := Cooldown.new()
var _think_timer := 0.0
## Where her target stood when she planned her chase path (_fight plans
## again once it has moved well away from there).
var _chase_from := Vector2.INF
## Instance id of the enemy her chase path leads to (0: none).
var _chased_id := 0
## Seconds until a chase may be planned again only because the target moved.
var _replan_in := 0.0
## Enemies she found no way to (instance id -> the tile it stood on): not
## picked again while they stay there, so a target across a river isn't
## searched for every frame.
var _no_way: Dictionary[int, Vector2i] = {}
var _train_acc := 0.0
## Walking back to the village centre after a fight (Protect).
var _returning := false
## Seconds she has been idling in the village centre (see _regen).
var _idle_time := 0.0
## Resting: the next snore's Z in ... s.
var _snore_in := 0.0
var _snores := 0
## Seconds she has had none of `camp_target`'s monsters she could get to (HeroData camp_give_up).
var _camp_stuck := 0.0
## Her few steps between her post and the hall's door (TownHall.door_spot),
## the mode's own walking paused meanwhile: 1 going in, -1 coming out, 0 none.
var _door_walk := 0
## The hall was looked at once: a new or loaded game starts her inside at once.
var _hall_checked := false
## Her fast healing inside the hall is under way (for the log: _note_hall_heal).
var _hall_healing := false
## Swift aid: [the open hall she walks into, the one she comes out of] on her
## way to a post (_walk_home), or empty.
var _passage: Array[TownHall] = []
var _glow_tween: Tween


func setup_hero(p_game: Game, p_village: Village) -> void:
	game = p_game
	village = p_village
	role = "hero"
	var spec := HeroData.instance()
	# (The initialiser alone doesn't run the setter.)
	equipped = {}
	speed = walk_speed()
	base_max_hp = spec.hp_at(0)
	hp = max_hp()
	_init_sprite(art_name(village.color, game.villages.size()))
	look = HeroLook.new(self)
	UnitFx.add_halo(sprite, game, func() -> Vector2: return grid_pos)
	UnitFx.add_cry_mark(sprite, game, func() -> Haste: return cry)
	set_grid_pos(Vector2(village.center))
	at_home = true
	for group in GROUPS:
		add_to_group(group)
	_set_in_play(true)
	jobs[Mode.BUILD] = BuildJob.new(spec.build_efficiency)
	jobs[Mode.EXPLORE] = HeroExploreJob.new(spec.explore_reveal)
	jobs[Mode.GATHER] = GatherJob.new(spec.gather_capacity)
	for j: CivilianJob in jobs.values():
		j.bind(self)
	# Back when a wave is over, or (downed between waves) when the next one begins.
	for sig: Signal in [game.waves.wave_finished, game.waves.wave_started]:
		sig.connect(func(_n: int) -> void:
			if dead:
				revive())


func display_name() -> String:
	return given_name if given_name != "" else HeroData.instance().display_name


## "the hero"; in a scenario her name ("Brenna").
func label() -> String:
	return given_name if given_name != "" else "the hero"


# --- modes ---------------------------------------------------------------------------

func set_mode(m: int) -> void:
	if camp_target != null:  # (a new order: the camp can wait)
		village.events.info("The hero gives up on the %s" % camp_target.display_name().to_lower() if is_instance_valid(camp_target) else "The hero gives up on the camp")
		_end_camp()
	if m == mode:
		return
	_leave_mode()
	mode = m as Mode
	rest_timer = 0.0  # (no rest first: the new mode starts at once)
	_think_timer = 0.0  # (Protect looks for an enemy at once; the blow's cooldown stays)
	_stop_evading()
	village.events.debug("hero mode: %s" % mode_name())
	changed.emit()


func mode_name() -> String:
	return HeroModeData.of(mode).display_name


## Training grounds where a unit is ready to learn from her, or null.
func ready_grounds() -> TrainingGrounds:
	var best: TrainingGrounds = null
	var best_d := INF
	for b in village.buildings():
		if b is TrainingGrounds and b.is_ready_for_training():
			var d := Vector2(b.tile).distance_to(grid_pos)
			if d < best_d:
				best_d = d
				best = b
	return best


## What she is actually doing: Train falls back to Protect without ready grounds.
func effective_mode() -> Mode:
	if mode == Mode.TRAIN and ready_grounds() == null:
		return Mode.PROTECT
	return mode


func find_way(from: Vector2i, to: Vector2i) -> PackedVector2Array:
	if eq_flag(&"free_walk") and not barred.has_area():
		return game.world.pathing.free_path(from, to)  # (feather boots)
	return game.world.pathing.find_path_outside(from, to, barred)


## Feather boots: no ground slows her.
func _walk_factor() -> float:
	return 1.0 if eq_flag(&"free_walk") else super._walk_factor()


## Heavy steel boots: nothing moves or holds her (Unit.force_move).
func immovable() -> bool:
	return eq_flag(&"immovable")


## Feather boots: an octopus can pull her into deep water, but it can't drown her.
func drown_proof() -> bool:
	return eq_flag(&"free_walk")


## Her max HP is her level's alone: Thick-skinned is for villagers only.
func hp_share() -> float:
	return 0.0


## Her walking speed (HeroData), times what she wears.
func walk_speed() -> float:
	return HeroData.instance().speed * eq(&"speed")


func home_spot() -> Vector2i:
	return home()


## Her post: where she stands guard, rests, heals and revives (the centre of
## base(), or home_override at home).
func home() -> Vector2i:
	if home_override != Vector2i(-1, -1) and base() == village:
		return home_override
	return base().center


## Walks back to her post (home()).
func head_home() -> void:
	var p := find_way(current_tile(), home())
	if p.is_empty():
		arrive_home()
		return
	follow(p)


## Where she stands guard and rests: the supported village in Support mode,
## else her own.
func base() -> Village:
	if mode == Mode.SUPPORT and support_target != null and support_target != village:
		return support_target
	return village


func set_support_target(v: Village) -> void:
	if v == support_target:
		return
	support_target = v
	target = null
	_returning = false
	if v:
		village.events.debug("the hero will support %s" % v.village_name)
	changed.emit()


func _leave_mode() -> void:
	if mode == Mode.SUPPORT and at_home and base() != village:
		_set_home(false)  # standing in someone else's village: walk from there
	_drop_work()
	sprite.rotation = 0.0


## A new order while she runs from enemies takes effect at once, wherever she
## is: she stops running unless her new mode is a villager job and an enemy is
## still close (then that job flees on, as it would anyway).
func _stop_evading() -> void:
	if not evading:
		return
	if wants_to_evade() and not inside_walls() and enemy_nearby():
		_on_evade()
		return
	evading = false
	path = PackedVector2Array()
	path_index = 0
	_set_moving(false)


## Lets go of whatever she was doing: her mode's job, training, a fight.
func _drop_work() -> void:
	_passage.clear()
	if jobs.has(mode):
		jobs[mode].release()
	_stop_training()
	target = null
	_returning = false


func _stop_training() -> void:
	train_pause = 0.0
	if is_instance_valid(training_at) and training_at.trainee_hero == self:
		training_at.trainee_hero = null
	training_at = null


# --- Civilian hooks ------------------------------------------------------------------------

## She stays visible in the village centre (villagers vanish into their huts).
## Back at her post: her own village centre, or the one she supports.
func arrive_home() -> void:
	set_grid_pos(Vector2(home()))
	_set_home(true)
	_set_moving(false)


func _set_home(v: bool) -> void:
	at_home = v
	visible = not dead and not in_hall


## Runs away (not home) from enemies only while exploring.
func flees_away() -> bool:
	return mode == Mode.EXPLORE


## Only runs from enemies while doing villager jobs; a defender stands and fights.
func wants_to_evade() -> bool:
	return camp_target == null and effective_mode() in [Mode.BUILD, Mode.EXPLORE, Mode.GATHER]


## Gives her `amount` XP that no action of hers earned (on_action pays those).
func add_xp(amount: float) -> void:
	xp += amount
	changed.emit()


## Pays the XP for one `action`, times `factor` (combat_xp_factor).
func on_action(action: HeroData.XpAction, factor: float = 1.0) -> void:
	var n := HeroData.instance().xp_for(action) * eq(&"xp") * factor  # (a scholar's tome)
	xp += n
	game.stats.count(village, "hero.xp", n)
	game.stats.count(village, "hero.xp." + HeroData.xp_id(action), n)
	changed.emit()


## Her "hit" / "kill" XP factor at her HP now: x1 from HeroData low_hp_xp_below
## of her max HP up, rising in a straight line to low_hp_xp_top at 0 HP.
func combat_xp_factor() -> float:
	var below := HeroData.instance().low_hp_xp_below
	var share := hp / maxf(max_hp(), 0.001)
	if share >= below or below <= 0.0:
		return 1.0
	return lerpf(HeroData.instance().low_hp_xp_top, 1.0, clampf(share / below, 0.0, 1.0))


func exploring_target() -> Vector2i:
	return jobs[Mode.EXPLORE].exploring_target() if mode == Mode.EXPLORE else Vector2i(-1, -1)


## After a load: everything about her is back in place (SaveGame).
func notify_restored() -> void:
	changed.emit()


## After a load: her mode's villager job asks what to do from where she
## stands; the other modes (and a camp to clear) decide that every frame anyway.
func resume_work() -> void:
	if camp_target == null and jobs.has(mode):
		jobs[mode].resume()


func _on_evade() -> void:
	if jobs.has(mode):
		jobs[mode].on_evade()


func _after_evade() -> void:
	if jobs.has(mode):
		jobs[mode].after_evade()


func sight_radius() -> float:
	return 0.0 if at_home or dead else HeroData.instance().sight


func _tick(delta: float) -> void:
	if _door_walk != 0 and _door_step(delta):
		return
	if camp_target != null:
		if is_instance_valid(camp_target) and not camp_target.cleared and not camp_target.alive().is_empty():
			_update_hall()  # (out of the hall first, if she rested there)
			_attack_camp(delta)
			_regen(delta)
			return
		_end_camp()
	match mode:
		Mode.PROTECT:
			_protect(delta)
		Mode.BUILD, Mode.EXPLORE, Mode.GATHER:
			jobs[mode].tick(delta)
			if jobs[mode].is_idle() and not at_home:
				# Switched to it out in the field, nothing to do yet: home.
				_return_home(delta)
			else:
				_returning = false
		Mode.TRAIN:
			var g := ready_grounds()
			if g != null:
				_train(g, delta)
			else:
				_stop_training()
				_protect(delta)  # stand-in until a unit is ready to train
		Mode.REST:
			target = null
			_return_home(delta)
		Mode.SUPPORT:
			_protect(delta)  # relative to base(): the village she supports
	_update_hall()
	_regen(delta)


## Idle in the village centre: after a short while the HP comes back, slowly
## there, fast inside the town hall (hall_regen). A hearth stone adds to both.
func _regen(delta: float) -> void:
	var idle := at_home and not evading and not is_instance_valid(target) and grid_pos.distance_to(Vector2(home())) < 0.2
	_idle_time = _idle_time + delta if idle else 0.0
	_note_hall_heal(in_hall and _idle_time >= HeroData.instance().rest_delay and hp < max_hp())
	if _idle_time < HeroData.instance().rest_delay or hp >= max_hp():
		return
	var shown_hp := int(hp)
	hp = minf(max_hp(), hp + (hall_regen() if in_hall else HeroData.instance().rest_regen) * delta)
	queue_redraw()
	hp = minf(max_hp(), hp + village.relic_bonus("hero_rest") * delta)  # (a hearth stone)
	if hp >= max_hp():
		village.events.debug("the hero is fully rested (%d HP)" % int(max_hp()))
	rest_healed.emit()
	# Full HP counts too: her status says so, and her max HP may have a fraction.
	if int(hp) != shown_hp or hp >= max_hp():
		changed.emit()


## Logs (Debug) when her fast healing inside the town hall starts and stops, and why it stopped.
func _note_hall_heal(on: bool) -> void:
	if on == _hall_healing:
		return
	_hall_healing = on
	if on:
		village.events.debug("the hero starts healing in the town hall (%.1f HP/s, %d / %d HP)" % [hall_regen() + village.relic_bonus("hero_rest"), int(hp), int(max_hp())])
		return
	var why := "full HP" if hp >= max_hp() else ("she is down" if dead else ("she left it" if not in_hall else "interrupted"))
	village.events.debug("the hero stops healing in the town hall: %s (%d / %d HP)" % [why, int(hp), int(max_hp())])


## Fights with a melee weapon (anything but thrown axes): what critical hits need.
func has_melee_weapon() -> bool:
	return not throws()


## HP per second resting inside the town hall: max(max HP x hall_regen_share, hall_regen_min).
func hall_regen() -> float:
	return maxf(max_hp() * HeroData.instance().hall_regen_share, HeroData.instance().hall_regen_min)


## Rest mode at home in her own village goes into its town hall (unless it is
## devastated); any other mode, an order or a devastated hall brings her out.
## She walks from her post to its door and in, and comes out of the door
## (TownHall.door_spot); a new or loaded game starts her inside at once.
## Inside she is out of sight and out of every enemy's reach, and her place is
## her post (resting, swapping equipment).
func _update_hall() -> void:
	var first := not _hall_checked
	_hall_checked = true
	if _door_walk != 0:
		return
	var want := _hall_wanted()
	if in_hall and not want:
		_set_in_hall(false)
		_walk_out()
	elif want and not in_hall and grid_pos.distance_to(Vector2(home())) < 0.2:
		if first:
			_set_in_hall(true)
		else:
			_walk_in()


## Should she be inside the hall (wherever she stands at home)?
func _hall_wanted() -> bool:
	var h := village.town_hall()
	return mode == Mode.REST and camp_target == null and not dead and at_home and not evading \
		and base() == village and home_override == Vector2i(-1, -1) and is_instance_valid(h) and not h.devastated


## From her post to the path in front of the door, then to the door.
func _walk_in() -> void:
	var h := village.town_hall()
	follow(PackedVector2Array([grid_pos, h.door_front(), h.door_spot()]))
	_door_walk = 1


## Out of the door onto the path in front of it; from there her mode walks her on.
func _walk_out() -> void:
	var h := village.town_hall()
	if not is_instance_valid(h):
		return
	set_grid_pos(h.door_spot())
	_set_home(false)
	_returning = false
	follow(PackedVector2Array([h.door_spot(), h.door_front()]))
	_door_walk = -1


## A step of the walk to or from the door; false when it is called off (on her
## way in she isn't wanted inside any more: she goes on from where she stands).
func _door_step(delta: float) -> bool:
	if _door_walk > 0 and not _hall_wanted():
		_door_walk = 0
		path = PackedVector2Array()
		path_index = 0
		_returning = false
		_set_home(false)
		return false
	if step_path(delta):
		if _door_walk > 0:
			_set_in_hall(true)
			set_grid_pos(Vector2(home()))  # (inside, her place is her post)
		_door_walk = 0
	return true


func _set_in_hall(on: bool) -> void:
	in_hall = on
	visible = not on and not dead
	_set_in_play(not on and not dead)
	village.events.debug("the hero %s the town hall" % ("goes into" if on else "comes out of"))
	changed.emit()


## In or out of `IN_PLAY_GROUPS`, where enemies find her.
func _set_in_play(on: bool) -> void:
	for group in IN_PLAY_GROUPS:
		if on:
			add_to_group(group)
		else:
			remove_from_group(group)


# --- Protect -----------------------------------------------------------------------------------

func _protect(delta: float) -> void:
	_think_timer -= delta
	var lost := target != null and (not is_instance_valid(target) or target.dead or _slipped_away())
	if _think_timer <= 0.0 or lost:
		_think_timer = 0.3
		_retarget()
	if is_instance_valid(target) and not target.dead:
		_fight(delta)
		if target != null:
			return
		# She dropped it: look for the next one at once, before turning home.
		_retarget()
		if target != null:
			return
	target = null
	_return_home(delta)


## Her target is out of reach and past her leash while she is inside it: she lets
## it go at once, since a step over the line after it would lift the leash
## (_pick_enemy, out_far) and lead her on. Rats on her farms are held to no leash.
func _slipped_away() -> bool:
	if _on_her_farm(target) or target.grid_pos.distance_to(grid_pos) <= reach_to(target):
		return false
	var centre := Vector2(home())
	var leash := HeroData.instance().leash
	return target.grid_pos.distance_to(centre) > leash and grid_pos.distance_to(centre) <= leash


## Picks her target (_pick_enemy keeps the one she has unless another is clearly better).
func _retarget() -> void:
	var t := _pick_enemy()
	if t != null and t != target:
		village.events.debug("the hero attacks %s" % t.label())
	target = t


## Goes for `target` and strikes it when in reach.
func _fight(delta: float) -> void:
	_returning = false
	if not can_hit(target):
		target = null  # it dived, or it's out of a sword's reach
		return
	if at_home:
		_set_home(false)
	_replan_in -= delta
	var dist := target.grid_pos.distance_to(grid_pos)
	if dist <= reach_to(target):
		_set_moving(false)
		face(target.grid_pos)
		if _attack_timer.is_ready():
			_attack_timer.restart(attack_cooldown())
			_strike(target)
	else:
		# A new path only when the old one is walked, the target is another,
		# or it has moved well away from where the path ends (not every
		# tile it steps onto: each plan turns her a little).
		var drifted := _replan_in <= 0.0 and target.grid_pos.distance_to(_chase_from) > HeroData.instance().chase_drift
		if path_index >= path.size() or target.get_instance_id() != _chased_id or drifted:
			_chase()
		if target != null:
			step_path(delta)


## Walks back to the village centre (Protect re-targets on the way, see
## _pick_enemy). Never teleports: a chase path may still be half walked.
func _return_home(delta: float) -> void:
	if at_home and grid_pos.distance_to(Vector2(home())) > 0.2:
		_set_home(false)  # her post moved (Support): set off
	if not at_home:
		if not _returning:
			_returning = true
			_walk_home()
		elif not _passage.is_empty() and not _passage_open():
			_walk_home()  # a hall closed on her way to its door: plan again
		if step_path(delta):
			if grid_pos.distance_to(Vector2(home())) < 0.1:
				_returning = false
				arrive_home()
			elif not _passage.is_empty() and grid_pos.distance_to(_passage[0].door_spot()) < 0.1:
				_pass_through()
			else:
				_walk_home()  # that path ended elsewhere: plan again


## A walkable path from here to her post; straight across if none. Between
## villages under Swift aid it may lead to an open hall's door instead
## (_passage_way).
func _walk_home() -> void:
	_passage.clear()
	var to := home()
	var centre := Vector2(to)
	var p := find_way(current_tile(), to)
	if p.is_empty():
		# Standing on a tile the pathing doesn't allow (e.g. mid-chase on a
		# corner): try from a walkable neighbour.
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			p = find_way(current_tile() + d, to)
			if not p.is_empty():
				p.insert(0, grid_pos)
				break
	if p.is_empty():
		p = PackedVector2Array([grid_pos, centre])
	# From where she stands, not back to her tile's centre first.
	if Vector2i(p[0].round()) == current_tile():
		p[0] = grid_pos
	p[p.size() - 1] = centre
	var via := _passage_way(p, to)
	follow(via if not via.is_empty() else p)


# --- Swift aid (docs/advancements-design.md) ----------------------------------------------------

## The way to her post through two open halls (Village.hall_open), when it is
## shorter than `direct`: to an open hall's door, and on from the door of her
## post's village's hall. Only while her own village's hall is open too; one
## passage per trip. Sets _passage; empty when walking is as short.
func _passage_way(direct: PackedVector2Array, to: Vector2i) -> PackedVector2Array:
	var dest := base()
	if game == null or not village.hall_open() or not dest.hall_open():
		return PackedVector2Array()
	var exit := dest.town_hall()
	var tail := find_way(Vector2i(exit.door_front().round()), to)
	if tail.is_empty():
		return PackedVector2Array()
	var rest := Hero.path_length(tail) + exit.door_spot().distance_to(exit.door_front())
	var best := Hero.path_length(direct)
	var way := PackedVector2Array()
	for v in game.villages:
		if v == dest or not v.hall_open():
			continue
		var h := v.town_hall()
		var head := find_way(current_tile(), Vector2i(h.door_front().round()))
		if head.is_empty():
			continue
		head.insert(0, grid_pos)
		head[head.size() - 1] = h.door_front()
		head.append(h.door_spot())
		var length := Hero.path_length(head) + rest
		if length < best:
			best = length
			way = head
			_passage.assign([h, exit])
	return way


## Both halls of her passage are still open.
func _passage_open() -> bool:
	for h in _passage:
		if not is_instance_valid(h) or h.village == null or not h.village.hall_open():
			return false
	return true


## At the first hall's door: out of the other's at once, then on to her post.
func _pass_through() -> void:
	var out := _passage[1]
	_passage.clear()
	set_grid_pos(out.door_spot())
	follow(PackedVector2Array([out.door_spot(), out.door_front()]))
	village.events.info("The hero takes the passage to %s's %s" % [out.village.village_name, out.name_in_text()])


## The length of a path (grid tiles).
static func path_length(p: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, p.size()):
		total += p[i - 1].distance_to(p[i])
	return total


## The hero's art: crimson cape and plume (unit_hero) when she is the only
## hero, else her village's colour (unit_hero_c<i>, i the colour's index in
## Config.VILLAGE_COLORS), so each player tells their own apart and every peer
## shows the same hero alike. A colour not in the list keeps the crimson.
static func art_name(color: Color, village_count: int) -> String:
	if village_count > 1:
		for i in Config.VILLAGE_COLORS.size():
			var c := Config.VILLAGE_COLORS[i]
			if absf(c.r - color.r) + absf(c.g - color.g) + absf(c.b - color.b) < 0.02:
				return "unit_hero_c%d" % i
	return "unit_hero"


## Distance from `p` (grid) to the nearest tile of `r` (0 inside).
static func rect_distance(r: Rect2i, p: Vector2) -> float:
	var cx := clampf(p.x, r.position.x, r.end.x - 1)
	var cy := clampf(p.y, r.position.y, r.end.y - 1)
	return p.distance_to(Vector2(cx, cy))


## Enemies within her reach wherever they stand, and those near the walls (or
## near her) within her leash, by _target_cost: inside the walls first, then
## close and in a group; spider eggs last; rats on her farms when there is
## nothing else. She keeps the target she has unless another is clearly better
## (HeroData.switch_margin), and never leaves one she can strike. Enemies she
## can't get within reach of (a wrathwood in the forest) aren't picked.
func _pick_enemy() -> Enemy:
	var data := HeroData.instance()
	var centre := Vector2(home())
	# Beyond her leash (another mode took her out there): she still takes on
	# what is within her sight on her way back.
	var out_far := grid_pos.distance_to(centre) > data.leash
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.is_faded() or not e.hurt_by(weapon_category()):
			continue  # (a ghost: faded, or her weapon can't hurt it)
		if (e.flies() and not reaches_flyers()) or not can_hit(e):
			continue  # (flyers: out of a blade's reach, she only hits back; under water or out at sea: none)
		if barred.has_area() and barred.has_point(e.current_tile()):
			continue  # (where she may not go)
		# She can strike it from where she stands: no leash, no way to it needed.
		if e.grid_pos.distance_to(grid_pos) <= reach_to(e):
			found.append(e)
			continue
		var near_me := not at_home and e.grid_pos.distance_to(grid_pos) <= data.sight
		if e.grid_pos.distance_to(centre) > data.leash and not (out_far and near_me):
			continue
		# Near the wall ring (docs/siege-design.md §6).
		var near_walls := Hero.rect_distance(base().rect, e.grid_pos) <= data.alert_radius
		if not (near_walls or near_me) or _stand_for(e) == Vector2i(-1, -1):
			continue
		if _no_way.get(e.get_instance_id(), Vector2i(-1, -1)) == e.current_tile():
			continue
		found.append(e)
	var keep := target if is_instance_valid(target) and not target.dead else null
	if not found.is_empty():
		var best: Enemy = null
		var best_cost := INF
		var keep_cost := INF
		for e in found:
			var cost := _target_cost(e, found)
			if cost < best_cost:
				best_cost = cost
				best = e
			if e == keep:
				keep_cost = cost
		if keep_cost < INF and (keep.grid_pos.distance_to(grid_pos) <= reach_to(keep) or keep_cost <= best_cost + data.switch_margin):
			return keep
		return best
	# Last priority: rats on her village's farms, however far out (no leash).
	var rat: Enemy = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if not e.targetable() or not _on_her_farm(e):
			continue
		if e == keep:
			return keep
		var d := e.grid_pos.distance_to(grid_pos)
		if d < best_d:
			best_d = d
			rat = e
	return rat


## A rat on (or on its way to) a farm of the village she protects.
func _on_her_farm(e: Enemy) -> bool:
	var rat := e.behavior as RatBehavior
	return rat != null and is_instance_valid(rat.farm) and rat.farm.village == base()


## How little she wants to go for `e` (lower first), in tiles of walking:
## its distance, less for every other enemy of `found` close to it
## (HeroData.pick_group_tiles each); far less inside the walls, far more for a spider egg.
func _target_cost(e: Enemy, found: Array[Enemy]) -> float:
	var data := HeroData.instance()
	var cost := e.grid_pos.distance_to(grid_pos)
	for o in found:
		if o != e and o.grid_pos.distance_to(e.grid_pos) <= data.pick_group_radius:
			cost -= data.pick_group_tiles
	if base().rect.has_point(e.current_tile()):
		cost -= 1000.0  # a breach is the worst case
	if e.low_priority():
		cost += Enemy.LOW_PRIORITY_TILES * 3.0
	return cost


## Where she stands to strike `e`: its own tile if she can walk there, else
## the nearest open neighbour within her reach of it (on the shore of deep
## water, at a forest's edge); (-1, -1) if there is none.
func _stand_for(e: Enemy) -> Vector2i:
	var t := e.current_tile()
	if _open_ground(t):
		return t
	var best := Vector2i(-1, -1)
	var best_d := INF
	var reach := reach_to(e)
	for k in 8:
		var nb := t + Vector2i([-1, 1, 0, 0, -1, 1, -1, 1][k], [0, 0, -1, 1, -1, -1, 1, 1][k])
		if not _open_ground(nb) or Vector2(nb).distance_to(e.grid_pos) > reach:
			continue
		var d := Vector2(nb).distance_squared_to(grid_pos)
		if d < best_d:
			best_d = d
			best = nb
	return best


## Ground her paths can lead over (find_way): feather boots walk more of it.
func _open_ground(t: Vector2i) -> bool:
	var pathing := game.world.pathing
	if eq_flag(&"free_walk") and not barred.has_area():
		return pathing.free_open(t)
	return pathing.is_walkable(t)


func _chase() -> void:
	var data := HeroData.instance()
	_chase_from = target.grid_pos
	_chased_id = target.get_instance_id()
	_replan_in = data.chase_replan_every
	var stand := _stand_for(target)
	var p := find_way(current_tile(), stand) if stand != Vector2i(-1, -1) else PackedVector2Array()
	if p.is_empty():
		if _no_way.size() > 64:
			_no_way.clear()
		_no_way[target.get_instance_id()] = target.current_tile()
		target = null
		return
	p[0] = grid_pos
	p[p.size() - 1] = target.grid_pos if stand == target.current_tile() else Vector2(stand)
	follow(p)


## A flyer hit her: if her blow is ready she strikes back at once.
func counter_strike(e: Enemy) -> void:
	if dead or not _attack_timer.is_ready() or e.dead or not e.hurt_by(weapon_category()):
		return
	_attack_timer.restart(attack_cooldown())
	_strike(e)


func _strike(foe: Enemy) -> void:
	var crit := Combat.critical(game, village, foe) if has_melee_weapon() else 1.0  # (Eye for vital points)
	var dmg := blow_damage() * (1.0 + Combat.holy_bonus(game, grid_pos)) * crit  # (a High Priest blesses her)
	if throws():
		_throw(foe, dmg)
	else:
		_land_blow(foe, dmg)
	look.on_blow()
	village.sound("hit", 0.25)


## How fast her blow's cooldown runs right now (a war cry, a song): her
## swing's frames run as fast (HeroLook).
func blow_rate() -> float:
	# In heavy boots no song slows her.
	return Combat.haste(game, cry, Vector2.INF if immovable() else grid_pos)


## Seconds (at blow_rate) until her blow is ready again; 0 or less: ready.
func blow_in() -> float:
	return _attack_timer.left


## Her next blow will land on her target as soon as it is ready: she has one
## within reach (HeroLook starts the swing's wind-up then).
func blow_foreseen() -> bool:
	return not dead and not in_hall and is_instance_valid(target) and not target.dead and can_hit(target) and target.grid_pos.distance_to(grid_pos) <= reach_to(target)


## Building or repairing on a site right now: her arm hammers (HeroLook).
func hammering() -> bool:
	if game.is_client:
		return look.net_hammering
	return not dead and camp_target == null and mode == Mode.BUILD and (jobs[Mode.BUILD] as BuildJob).state == BuildJob.State.BUILDING


## On a site she stands still: only her arm hammers (BuildJob wobbles a builder).
func build_motion(_delta: float) -> void:
	sprite.rotation = 0.0


# --- levels -------------------------------------------------------------------------------------

func level_up_cost() -> int:
	return HeroData.instance().level_cost(level)


func can_level_up() -> bool:
	return level < HeroData.instance().max_level - 1 and xp >= level_up_cost()


## Spends her XP on the next level: more HP (she gains the difference now) and
## a harder sword.
func level_up() -> bool:
	if not can_level_up():
		return false
	xp -= level_up_cost()
	var old_max := max_hp()
	level += 1
	base_max_hp = HeroData.instance().hp_at(level)
	if not dead:
		hp = minf(max_hp(), hp + max_hp() - old_max)
	village.events.info("The hero reached level %d: %d HP, %d damage" % [level + 1, int(max_hp()), int(HeroData.instance().damage_at(level))])
	float_text("Level %d!" % (level + 1), UiTheme.GOLD)
	play_level_up_fx()
	village.sound("build")
	queue_redraw()
	changed.emit()
	return true


func _process(delta: float) -> void:
	if not dead:
		look.update(delta)
	elif look.swinging():
		look.stop()  # (downed mid-swing: no half-turned figure when she is back)
	if not dead and not game.is_client:
		# Her blow's cooldown runs in every mode, also while she flees, and no
		# mode change resets it: switching modes never gives her an extra blow.
		_attack_timer.tick(delta * blow_rate())
		_tick_net(delta)
		if is_instance_valid(held_by) and not held_by.dead:
			# An octopus's arm holds her: she fights it, whatever her mode, even fleeing.
			target = held_by as Enemy
			_fight(delta)
			return
	super(delta)
	_snore(delta)


## Resting in the village: Z's keep rising from her head and fade away, small
## to big ("Zzz" in motion). Co-op clients too: they know her mode.
func _snore(delta: float) -> void:
	if dead or mode != Mode.REST or grid_pos.distance_to(Vector2(home())) > 0.3:
		_snore_in = 0.0
		return
	_snore_in -= delta
	if _snore_in > 0.0:
		return
	_snore_in = 0.8
	var big := _snores % 3  # (z, z, Z)
	_snores += 1
	var z := Label.new()
	z.name = "Snore"
	z.text = "Z" if big == 2 else "z"
	z.mouse_filter = Control.MOUSE_FILTER_IGNORE
	z.add_theme_font_size_override("font_size", 16 + 5 * big)
	z.add_theme_color_override("font_color", Color("e8ecff"))
	z.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.16, 0.8))
	z.add_theme_constant_override("outline_size", 5)
	z.position = Vector2(6.0, -64.0)
	z.modulate.a = 0.0
	var rise := Vector2(16.0, -40.0)
	var hall := village.town_hall()
	if in_hall and is_instance_valid(hall):  # (she is inside: the Z's rise from its roof)
		z.position = Vector2(-30.0, -float(Art.info(hall._art()).get("roof", 110.0)) + 10.0)
		hall.add_child(z)
	else:
		add_child(z)
	var tw := z.create_tween().set_parallel()
	tw.tween_property(z, "position", z.position + rise, 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(z, "modulate:a", 1.0, 0.3)
	tw.tween_property(z, "modulate:a", 0.0, 1.0).set_delay(1.0)
	tw.chain().tween_callback(z.queue_free)


## Three glowing chevrons rise over her head (co-op clients play it too,
## when the host says her level went up).
func play_level_up_fx() -> void:
	var fx := Node2D.new()
	fx.name = "LevelUpFx"
	fx.position = Vector2(0, -52)
	add_child(fx)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow := Sprite2D.new()
	glow.texture = Art.tex("levelup_glow")
	glow.material = add
	glow.scale = Vector2.ONE * 0.75
	fx.add_child(glow)
	var chev := Sprite2D.new()
	chev.texture = Art.tex("levelup_chevrons")
	chev.scale = Vector2.ONE * 0.38
	fx.add_child(chev)
	var shine := Sprite2D.new()  # (the chevrons once more, added on top: they glow)
	shine.texture = chev.texture
	shine.material = add
	shine.scale = chev.scale * 1.08
	fx.add_child(shine)
	fx.modulate.a = 0.0
	var tw := fx.create_tween().set_parallel()
	tw.tween_property(fx, "position:y", -96.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(fx, "modulate:a", 1.0, 0.25)
	tw.tween_property(glow, "scale", Vector2.ONE * 1.15, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(shine, "modulate:a", 0.25, 0.4).set_delay(0.25)
	tw.chain().tween_property(fx, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(fx.queue_free)
	# She lights up for a moment as well: on the rig, so a hit's flash on the
	# sprite tints the glow instead of ending it.
	if _glow_tween != null:
		_glow_tween.kill()
	rig.modulate = Config.LEVEL_UP_GLOW
	_glow_tween = create_tween()
	_glow_tween.tween_property(rig, "modulate", Color.WHITE, Config.LEVEL_UP_GLOW_TIME)


# --- monster camps -------------------------------------------------------------------------------

## Ordered from the camp's panel: go and clear it, whatever the mode.
func attack_camp(camp: MonsterCamp) -> void:
	if dead:
		return
	var job := jobs.get(mode) as HeroExploreJob
	if job != null:
		job._drop_task()  # keeps her loot
	camp_target = camp
	target = null
	_returning = false
	_stop_evading()
	village.events.info("The hero sets off to clear a %s" % camp.display_name().to_lower())
	changed.emit()


func _attack_camp(delta: float) -> void:
	# None of its monsters she can get to for a while: she gives up the order.
	_camp_stuck = _camp_stuck + delta if not is_instance_valid(target) or target.dead else 0.0
	if _camp_stuck >= HeroData.instance().camp_give_up:
		village.events.info("The hero can't get at the %s's monsters and gives up" % camp_target.display_name().to_lower())
		_end_camp()
		return
	_think_timer -= delta
	if _think_timer <= 0.0 or not is_instance_valid(target) or target.dead:
		_think_timer = 0.3
		var best: Enemy = null
		var best_d := INF
		for e in camp_target.alive():
			var d := e.grid_pos.distance_to(grid_pos)
			if d < best_d:
				best_d = d
				best = e
		target = best
	if is_instance_valid(target) and not target.dead:
		_fight(delta)


func _end_camp() -> void:
	camp_target = null
	_camp_stuck = 0.0
	target = null
	_returning = false
	sprite.rotation = 0.0
	var job: CivilianJob = jobs.get(mode)
	if job is HeroExploreJob and (job as HeroExploreJob).task == HeroExploreJob.Task.CARRYING:
		head_home()
	elif job != null:
		# The job picks up from where she stands, its old claims given back.
		job.reset()
	changed.emit()


# --- Train --------------------------------------------------------------------------------------

func _train(g: TrainingGrounds, delta: float) -> void:
	target = null  # abandon any fight
	if training_at != g:
		_stop_training()
		training_at = g
		g.trainee_hero = self
		village.events.debug("the hero heads to %s to train %s" % [g.label(), g.trainable_unit().label()])
		if not head_out(g.work_tile()):
			return
	if grid_pos.distance_to(Vector2(g.work_tile())) > 0.2:
		if path_index >= path.size():
			head_out(g.work_tile())
		step_path(delta)
		return
	_set_moving(false)
	if train_pause > 0.0:
		# A unit just levelled up: a moment to change her mode and keep the XP.
		train_pause -= delta / maxf(Engine.time_scale, 0.001)
		sprite.rotation = 0.0
		if train_pause <= 0.0:
			changed.emit()
		return
	if xp <= 0:
		return  # nothing left to pass on
	_bob += delta * 9.0
	sprite.rotation = sin(_bob) * 0.2  # sparring
	_train_acc += HeroData.instance().train_rate * delta
	var n := minf(floorf(_train_acc), xp)  # (the last fraction of her XP goes too)
	if n > 0:
		_train_acc -= n
		var unit := g.trainable_unit()
		var level_before := unit.level
		var used := village.army.train(unit, n)
		xp -= used
		if unit.level > level_before and xp > 0:
			train_pause = HeroData.instance().train_pause
			_train_acc = 0.0
			sprite.rotation = 0.0
			village.events.info("%s reached level %d. The hero pauses %d s: change her mode now to keep her %d XP." % [unit.label().capitalize(), unit.level + 1, HeroData.instance().train_pause, xp])
		changed.emit()


# --- health -----------------------------------------------------------------------------------

## (The hero heals her own way: see _regen.)
func _home_regen(_delta: float) -> void:
	pass


## A hit on her: what she wears may block it, scale it or strike back
## (docs/items-design.md §6); PURE (drowning, a drain) is never changed.
func take_damage(amount: float, source = null, category := Damage.Category.PURE) -> void:
	if dead:
		return
	if category != Damage.Category.PURE:
		var block := eq_block(category)
		if block > 0.0 and randf() < block:  # (no roll without a shield: the defaults leave the random sequence alone)
			float_text("Blocked", UiTheme.BLOCKED)
			return
		var foe: Enemy = source if is_instance_valid(source) and source is Enemy else null
		if foe != null and category == Damage.Category.MELEE and eq(&"thorns") > 0.0 and not foe.dead:
			foe.take_damage(amount * eq(&"thorns"), self, Damage.Category.PURE)  # (thorn mail)
		amount *= eq(&"taken") * eq_resist(category)
		if foe != null and foe.flies():
			amount *= eq(&"flyer_taken")
	hp -= amount
	queue_redraw()
	flash(Config.HIT_FLASH_UNIT)
	changed.emit()
	if hp <= 0.0:
		_downed(source)


## Out of the fight until the wave ends. XP is lost; the mode is kept.
func _downed(source = null) -> void:
	village.events.important("The hero was struck down by %s (%d XP lost); back after the wave" % [game.who(source), xp])
	float_text("Hero down!", UiTheme.ALARM)
	game.stats.on_hero_down(village)
	camp_target = null
	_drop_work()
	dead = true
	evading = false
	in_hall = false
	_door_walk = 0
	xp = 0.0
	hp = 0.0
	_set_in_play(false)
	visible = false
	path = PackedVector2Array()
	village.sound("death")
	changed.emit()
	downed.emit()


func revive() -> void:
	dead = false
	hp = max_hp()
	set_grid_pos(Vector2(village.center if home_override == Vector2i(-1, -1) else home_override))  # (at home, even in Support mode)
	path = PackedVector2Array()
	at_home = true
	visible = true
	_set_in_play(true)
	village.events.info("The hero returns to the village")
	game.stats.on_hero_back(village)
	float_text("The hero returns!", UiTheme.GOLD)
	changed.emit()


func status() -> String:
	if dead:
		return "downed - revives when the wave is over" if game.waves.in_progress() else "downed - revives when the next wave begins"
	if evading:
		return "fleeing from enemies"
	match effective_mode():
		Mode.PROTECT:
			if mode == Mode.TRAIN:
				return "protecting (no unit ready at training grounds)"
			return "fighting a %s" % target.data().display_name.to_lower() if is_instance_valid(target) and not target.dead else "guarding the village"
		Mode.SUPPORT:
			var b := base()
			if is_instance_valid(target) and not target.dead:
				return "fighting a %s at %s" % [target.data().display_name.to_lower(), b.village_name]
			if b == village:
				return "no village to support"
			return "protecting %s" % b.village_name if at_home or grid_pos.distance_to(Vector2(b.center)) < 6.0 else "on the way to %s" % b.village_name
		Mode.REST:
			if not at_home:
				return "walking back to rest"
			var where := "in the town hall" if in_hall else "in the centre"
			return "resting %s (HP recovering)" % where if hp < max_hp() else "resting %s (full HP)" % where
		Mode.TRAIN:
			if xp <= 0:
				return "at the training grounds: no XP left to pass on"
			if train_pause > 0.0:
				return "pausing after a level-up (%d s): change her mode to keep her XP" % ceili(train_pause)
			return "training a %s" % training_at.garrison.display_name().to_lower() if is_instance_valid(training_at) and training_at.garrison else "walking to the training grounds"
	return jobs[mode].status()


func _draw() -> void:
	if dead or hp >= max_hp():
		return
	_draw_hp_bar(30.0, -52.0, 5.0, hp / max_hp(), Color("3a2a10"), Color("e8c040"))


# --- equipment (docs/items-design.md) -------------------------------------------------------

## The item in `slot`: what she wears there, or its default.
func worn(slot: ItemData.Slot) -> StringName:
	return equipped.get(slot, ItemData.default_id(slot))


## What she wears as saves and snapshots hold it: slot -> item id as a plain string.
func equipped_plain() -> Dictionary:
	var out := {}
	for slot: ItemData.Slot in equipped:
		out[slot] = String(equipped[slot])
	return out


## What she wears in `slot` (its default if nothing).
func worn_item(slot: ItemData.Slot) -> ItemData:
	return ItemData.find(worn(slot))


## A modifier of what she wears, by its ItemData field name: factors (1 by
## default) multiply across the slots; a share (0 by default) is 0 unless a
## worn item has it (several multiply).
func eq(field: StringName) -> float:
	if not _factors.has(field):
		_factors[field] = _worked_out_factor(field)
	return _factors[field]


func _worked_out_factor(field: StringName) -> float:
	var none: float = ItemData.neutral(field)
	var f := 1.0
	var any := false
	for slot: ItemData.Slot in equipped:
		var v: float = worn_item(slot).get(field)
		if v != none:
			f *= v
			any = true
	return f if any else none


## Does a worn item have flag `field` (an ItemData bool)?
func eq_flag(field: StringName) -> bool:
	if not _flags.has(field):
		_flags[field] = _worked_out_flag(field)
	return _flags[field]


func _worked_out_flag(field: StringName) -> bool:
	assert(ItemData.neutral(field) is bool, "Hero.eq_flag: %s is no flag" % field)
	for slot: ItemData.Slot in equipped:
		if worn_item(slot).get(field):
			return true
	return false


## The first worn item (in slot order) with effect `field`, or null.
func worn_with(field: StringName) -> ItemData:
	if not _effect_items.has(field):
		_effect_items[field] = _first_worn_with(field)
	return _effect_items[field]


func _first_worn_with(field: StringName) -> ItemData:
	# Asked first, so a misspelled name fails with nothing worn too.
	var none: Variant = ItemData.neutral(field)
	for slot: ItemData.Slot in ItemData.Slot.values():
		if equipped.has(slot) and worn_item(slot).get(field) != none:
			return worn_item(slot)
	return null


## The share of a hit of `category` she still takes (resistances multiply).
func eq_resist(category: Damage.Category) -> float:
	var f := 1.0
	for slot: ItemData.Slot in equipped:
		var r := worn_item(slot).resist
		if r != null:
			f *= r.factor(category)
	return f


## The chance a hit of `category` is blocked whole (several blocks: each gets its chance).
func eq_block(category: Damage.Category) -> float:
	var through := 1.0
	for slot: ItemData.Slot in equipped:
		var b := worn_item(slot).block
		if b != null:
			through *= 1.0 - b.chance(category)
	return 1.0 - through


## Her weapon's attack, or null for her plain sword.
func weapon_attack() -> AttackData:
	return _weapon_attack


## What her blows do: her weapon's attack's category, else her sword's.
func weapon_category() -> Damage.Category:
	var a := weapon_attack()
	return a.category if a != null else HeroData.instance().category


## Thrown axes: a ranged weapon.
func throws() -> bool:
	var a := weapon_attack()
	return a != null and a.projectile != ""


func reaches_flyers() -> bool:
	return throws() or eq_flag(&"hits_flyers")


## Can she go for `e` with her weapon from where she stands? A thrown axe:
## anything up and in sight; a blade: Enemy.melee_ok (a burning one reaches a siren in water).
## A blade with no shore reach (the great axe) has nothing on deep water as a
## target unless it is in her reach now (feather boots: she walks out to it).
func can_hit(e: Enemy) -> bool:
	if throws():
		return e.targetable()
	if not e.melee_ok(grid_pos, eq_flag(&"flame")):
		return false
	if eq_flag(&"no_shore_reach") and not eq_flag(&"free_walk") and e.on_deep():
		return e.grid_pos.distance_to(grid_pos) <= reach_to(e)
	return true


## How close she must be to strike `e`. A blade reaches one on deep water from
## the shore (Enemy.melee_reach), except one with no shore reach (the great axe).
func reach_to(e: Enemy) -> float:
	if throws():
		return worn_item(ItemData.Slot.WEAPON).throw_range
	var base := HeroData.instance().attack_range * eq(&"reach")
	return base if eq_flag(&"no_shore_reach") else e.melee_reach(base)


func attack_cooldown() -> float:
	return HeroData.instance().attack_cooldown * eq(&"cooldown")


## One blow's damage before blessings and crits: her level's, times what she wears.
func blow_damage() -> float:
	return HeroData.instance().damage_at(level) * eq(&"damage")


## A blade's blow on `foe` (and, with a great axe, everyone around her; with a
## mace, the one behind it): damage, a poison dose, healing from what it dealt.
func _land_blow(foe: Enemy, dmg: float) -> void:
	var cat := weapon_category()
	var hits: Array[Array] = [[foe, dmg]]
	var circle := worn_with(&"circle_radius")
	if circle != null:
		hits.clear()
		for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
			var e := node as Enemy
			if e.grid_pos.distance_to(grid_pos) <= circle.circle_radius and e.hurt_by(cat) and can_hit(e) and (reaches_flyers() or not e.flies() or e == foe):
				hits.append([e, dmg * circle.circle_share])
	var behind := worn_with(&"behind_share")
	if behind != null:
		var b := _behind(foe, behind.behind_reach)
		if b != null:
			hits.append([b, dmg * behind.behind_share])
	var dealt := 0.0
	var xp_factor := combat_xp_factor()  # (before the lifesteal below heals her)
	for h in hits:
		var e: Enemy = h[0]
		if e.dead:
			continue
		var before := e.hp + e.mount_hp()
		e.take_damage(h[1], self, cat)
		dealt += before - maxf(e.hp, 0.0) - maxf(e.mount_hp(), 0.0)
		if eq(&"poison") > 0.0 and not e.dead:
			Poison.give(e, float(h[1]) * eq(&"poison"), self)
		on_action(HeroData.XpAction.HIT, xp_factor)
		if e.dead:  # the last hit: a bonus
			on_action(HeroData.XpAction.KILL, xp_factor)
	var struck: Array = []
	for h in hits:
		struck.append(h[0])
	look.blow_fx(foe, struck)
	if eq(&"lifesteal") > 0.0 and dealt > 0.0:
		hp = minf(max_hp(), hp + dealt * eq(&"lifesteal"))
		queue_redraw()
		changed.emit()


## The enemy behind `foe` seen from her: the nearest one within `reach` of the
## spot a tile beyond it, on the line from her through it; null if none.
func _behind(foe: Enemy, reach: float) -> Enemy:
	var dir := (foe.grid_pos - grid_pos).normalized()
	if dir == Vector2.ZERO:
		return null
	var spot := foe.grid_pos + dir
	var best: Enemy = null
	var best_d := reach
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e == foe or not e.hurt_by(weapon_category()) or not can_hit(e) or (e.flies() and not reaches_flyers()):
			continue
		var d := e.grid_pos.distance_to(spot)
		if d <= best_d:
			best_d = d
			best = e
	return best


## Thrown axes: a projectile at `foe` that strikes when it lands.
func _throw(foe: Enemy, dmg: float) -> void:
	var a := weapon_attack()
	var shot := Shot.new()
	shot.source = self
	game.world.effects.add_child(shot)
	var from := position + Vector2(0, -30)
	# The hero may be freed while the axe flies, and a lambda that uses `self`
	# then is invalid (the axe would never land); one whose capture was freed
	# is an engine error (gdscript-gotchas). So it holds the hero's id.
	var hero_id := get_instance_id()
	shot.launch(a, from, foe, func(t, at: Vector2) -> void:
		if not is_instance_valid(t) or t.dead or not (t as Enemy).targetable():
			return
		var hero := instance_from_id(hero_id) as Hero
		if hero != null:
			hero.look.throw_fx(at)
		(t as Enemy).take_damage(dmg, hero, a.category)
		if hero != null and not hero.dead:
			var xp_factor := hero.combat_xp_factor()
			hero.on_action(HeroData.XpAction.HIT, xp_factor)
			if t.dead:
				hero.on_action(HeroData.XpAction.KILL, xp_factor))
	if game.replicator and game.replicator.hosting:
		game.replicator.shot(String(worn_item(ItemData.Slot.WEAPON).attack), from, foe.hit_point())


## Her net (an accessory) on its cooldown: thrown at her target when it is in range.
func _tick_net(delta: float) -> void:
	var n := worn_with(&"net_cooldown")
	if n == null:
		return
	net_cooldown = maxf(net_cooldown - delta, 0.0)
	if net_cooldown > 0.0 or not is_instance_valid(target) or target.dead or in_hall:
		return
	if target.grid_pos.distance_to(grid_pos) > n.net_range or not target.can_be_netted():
		return
	target.net(n.net_time)
	net_cooldown = n.net_cooldown
	village.events.debug("the hero nets %s" % target.label())


## Ghosts within this many tiles of her show themselves (a lantern); 0: none.
func ghost_light() -> float:
	return 0.0 if dead or in_hall else eq(&"ghost_light")


## Why she can't change her equipment now ("" when she can): only while she is
## idle at her post at home (not downed, fleeing, fighting or on an order) and
## its town hall stands and isn't devastated.
func swap_error() -> String:
	if not game.items_enabled():
		return "There is no equipment here"
	if dead:
		return "The hero is down"
	if not village.armoury.is_open():
		return "The %s is devastated: the armoury is closed" % village.hall_text()
	if camp_target != null or evading or is_instance_valid(target) or base() != village \
			or not at_home or grid_pos.distance_to(Vector2(home())) > 0.3:
		return "She changes equipment only while idle at her post in the village"
	return ""


## Puts on `id` (data/items/); whatever was in its slot goes to the armoury.
## The caller checks the armoury holds it and swap_error.
func equip(id: StringName) -> void:
	var it := ItemData.find(id)
	village.armoury.take(id)
	var old := worn(it.slot)
	var items := equipped.duplicate()
	items[it.slot] = id
	equipped = items
	if old != ItemData.default_id(it.slot):
		village.armoury.items.append(old)  # (the place `id` left: never over the cap)
		village.armoury.changed.emit()
	village.events.info("The hero puts on the %s" % it.display_name.to_lower())
	_apply_equipment()


## Takes off what is in `slot` (back to its default); it goes to the armoury.
func unequip(slot: ItemData.Slot) -> void:
	var old := worn(slot)
	var items := equipped.duplicate()
	items.erase(slot)
	equipped = items
	village.armoury.add(old)
	village.events.info("The hero takes off the %s" % ItemData.find(old).display_name.to_lower())
	_apply_equipment()


## She wears exactly `items` (slot -> item id) from now on, whatever she wore
## before; the armoury is left alone (a load, a snapshot, a test).
func wear(items: Dictionary) -> void:
	var worn_now: Dictionary[ItemData.Slot, StringName] = {}
	worn_now.assign(items)
	equipped = worn_now
	_apply_equipment()


## What she wears applies to what is set up front: walking speed, her jobs.
func _apply_equipment() -> void:
	var spec := HeroData.instance()
	speed = walk_speed()
	(jobs[Mode.BUILD] as BuildJob).efficiency = spec.build_efficiency * eq(&"build")
	(jobs[Mode.EXPLORE] as HeroExploreJob).reveal = spec.explore_reveal * eq(&"explore")
	(jobs[Mode.GATHER] as GatherJob).capacity = roundi(spec.gather_capacity * eq(&"gather"))
	changed.emit()
