class_name Enemy
extends Unit
## Any attacker. The base class only walks the road flow field to the nearest
## gate, takes damage and dies; everything else is the kind's behavior script
## (its EnemyData's behavior, see scripts/units/enemies/). All numbers come
## from its kind's data (data(), data/enemies/<kind>.tres); strength and loot
## through the data's scaled_* getters (difficulty) and hit_damage() /
## spell_damage() (a boss's power too).
##
## What only some enemies have is a component in scripts/units/enemies/components/,
## null on the rest and made from the data (docs/enemies-design.md §13): look
## (EnemyLook, every enemy), siege, water, mount, flight, status, decay, legion.
## State of one kind is in its behavior. Enemy keeps what every enemy has and the
## questions anyone may ask of it. Its _process ticks the components that run over
## time at their places in the frame, and _draw calls their drawing.

signal killed(enemy: Enemy)
signal reached_gate(enemy: Enemy)
## Gone without a fight (a rat that stopped bothering): no corpse, no gold.
signal vanished(enemy: Enemy)


## What it does about its road and its village: walks its road (or goes where its
## behavior leads it); breaks in, off the road, tile by tile along the siege field
## (Siege, docs/siege-design.md §5), hitting the barrier in its way; lurks, a lurker()
## roaming outside walls it can't break (Config.LURK_LEASH, docs/enemies-design.md §9);
## retreats, beaten but not killed (CaptainBehavior, CommanderBehavior): nothing
## targets it; or leaves, having given up (Waves: only enemies that can't get in are
## left): it walks back the way it came and vanishes at the map edge, and can be
## killed on the way.
enum Course { ROAD, SIEGE, LURK, RETREAT, LEAVE }
## Is it one of the dead come back? Either way it is pale and unholy, and holy
## damage hurts it more. RAISED by a necromancer: it drains away (`decay`),
## pays less and leaves no corpse. UNDEAD from the start (a raised spider
## mother's eggs and their spiderlings): no drain.
enum Undeath { NONE, RAISED, UNDEAD }


## How many tiles farther a low_priority enemy (a spider egg) counts for
## whoever picks a target: anything else in reach comes first.
const LOW_PRIORITY_TILES := 1000.0
## The keys of `fx`, what each shows and the value it holds.
## A siren's song ring: its radius in tiles.
const FX_SONG := &"song"
## A leviathan's water column: the grid position it blasts.
const FX_JET := &"jet"
## With FX_JET: how far it has wound up (0..1).
const FX_WIND := &"wind"
## An octopus's reaching or holding arms: the grid position of every tip.
const FX_ARMS := &"arms"
## The hero's net over it: true.
const FX_NET := &"net"
## A carrier's glint (it carries an item): true.
const FX_GLINT := &"glint"
## A wrathwood still waking: the art name of the tree it was.
const FX_WAKE := &"wake"
## A wrathwood's arms in the ground, casting its roots: true.
const FX_CAST := &"cast"
## A wrathwood's roots round everyone it holds: [grid position, how far
## the roots have gone (0..1)] each.
const FX_GRIP := &"grip"


## Its kind's id (data/enemies/<kind>.tres). Setting it, wherever (setup,
## _become, a co-op client's net_mount), looks the kind's data up once for
## data(), which is asked many times a frame.
var kind: StringName = &"":
	set(value):
		kind = value
		_data = EnemyData.find(value)
var max_hp := 10.0
var hp := 10.0
var wave := 0
var behavior: EnemyBehavior
## Number within its kind (see label()).
var uid := 0
## Whoever dealt the killing blow (for the log, and who gets the gold); a
## Village if the shooter was gone when its shot landed (Combat.hit).
var killer: Node = null
## The killing blow's damage category (a ghoul slain by holy damage is laid to
## rest); PURE until it is killed.
var killed_by := Damage.Category.PURE
## A ghoul: how many times it has risen again (Waves.rise_ghoul).
var rises := 0
## The village this enemy is sent against (its raid hits that village's huts).
var target_village: Village = null
## Its own small sideways offset from the tiles' middles, so a group doesn't
## walk in single file (setup; none for a water-bound kind).
var jitter := Vector2.ZERO
## Walking speed without slows; ice mages slow it for a while.
var base_speed := 1.0
## What it looks like: its art, a slime's colour, the squash and the slither
## (EnemyLook). Every enemy has one, made before anything else reads it.
var look: EnemyLook
## What wears off: slow, roots, the hero's net, the immunity to being thrown
## back (EnemyStatus), or null: nothing has touched it yet. Made by slow, root,
## net and push_back, and on every machine when fx has FX_NET.
var status: EnemyStatus = null
## What the Dread Legion's leaders do to it (EnemyLegion: haste, guard, the
## rings of banners and commanders), or null: not a `legion` kind. Made by setup.
var legion: EnemyLegion = null
## Set by a behavior that moved the enemy itself this frame (rats off the road).
var self_moved := false
## Came out of a lair that woke up this wave (WarningLights mark it).
var from_lair := false
## Its wave's HP factor (a raised corpse keeps it).
var hp_scale := 1.0
## An item it carries (an item id, data/items/, "" for none; docs/items-design.md
## §5, ItemDrops): killed, it drops it in a sack. Shown by a glint (FX_GLINT).
var carried_item := &""
## A name of its own (the campaign's Legion captains: "Lysa"), shown over
## its head and used in the log; "" for the rest.
var given_name := ""
## Spared for a scene of a scenario's story (scenario 9's octopus while its
## alarm plays): nothing targets or hurts it meanwhile.
var spared := false
## Where it came onto the map (its road's first tile).
var home_tile := Vector2i.ZERO
## Ask is_raised() and is_undead(); make_raised() and make_undead() set it, and
## on a co-op client the Replicator.
var undeath := Undeath.NONE
## The necromancer kind behind its undeath (make_raised, make_undead): its
## raised_holy, raised_poison and raised_death count on top of its own resist
## (damage_factor). A raised mother's eggs and their spiderlings get hers.
## Null while not undead, and on a co-op client (it works out no damage).
var raiser: NecromancerData = null
## The drain on a raised enemy (make_raised), or null: not draining.
var decay: EnemyDecay = null
## Its wings, bat form, landing and shadow (EnemyFlight), or null: it never flew
## or hovered (a vampire gets one when it first turns into a bat).
var flight: EnemyFlight = null
## What a behavior shows besides the sprite (co-op clients get it too), keyed
## by the FX_* constants. Untyped: a client takes it as it comes off the wire.
var fx := {}
## Only Enemy writes it: ask is_sieging(), is_lurking(), is_retreating() and
## is_leaving(); start_retreat(), give_up() and leave_siege() change it from
## outside, and EnemySiege through start_siege() and start_lurk().
var course := Course.ROAD
## How it gets into its village (breaks in, lurks, raids): null for the kinds
## that never do (entry NONE) and the water-bound ones (setup).
var siege: EnemySiege = null
## How it lives in the water (dives, wades, ripples): null for the kinds whose
## habitat is LAND (setup).
var water: EnemyWater = null
## The animal it rides (docs/enemies-design.md §10.12) and its HP, charge and
## halt: null on foot. While it lives every hit lands on it (take_damage), none
## on the rider. Made by give_mount, freed by dismount.
var mount: EnemyMount = null
## A scenario's errand for it, or null (scenario 9's Legion company,
## LegionCompany): asked first when its walk ends, and whether the siege leaves it alone.
var errand: Errand = null
## Its damage and spell damage x this (a scenario's boss: the leviathan).
var power := 1.0
## Game.clock when it last took damage (-INF: never).
var hurt_at := -INF

## Its kind's data, kept by the `kind` setter (data()).
var _data: EnemyData = null


## A new enemy of `p_kind`, set up (see setup) but not on the map yet: whoever
## makes it gives it what is its own (wave, village, signals, ...), then calls
## enter_map. Every enemy of the game is made here.
static func create(p_game: Game, route: Array[Vector2i], p_hp_scale: float, p_kind: StringName) -> Enemy:
	var e := Enemy.new()
	e.setup(p_game, route, p_hp_scale, p_kind)
	return e


func _init() -> void:
	look = EnemyLook.new(self)


func _process(delta: float) -> void:
	if dead:
		if stays_when_dead():
			# A shell is seen like any enemy.
			_update_visibility()
		return
	if flight != null:
		flight.tick(delta)
	if submerged() or not fx.is_empty():
		queue_redraw()
	if water != null and water.wades():
		water.wade(delta)
	behavior.animate(self, delta)
	_show_net()
	if mount != null:
		mount.charge_look(delta)
	if game.is_client:
		if water != null:
			water.tick_client(delta)
		net_follow(delta)  # the host simulates; we just follow
		_update_visibility()  # (by our own village's fog, not the host's)
		return
	if data().submerges:
		water.tick_dive(delta)
	if mount != null:
		mount.tick(delta)
	if decay != null:
		decay.tick(delta)
		if dead:
			return
	# The throw-back immunity, the roots, the slow and the net run out here.
	# The immunity is read only from outside this frame step (push_back,
	# can_be_pushed), never by the calls above.
	if status != null and status.tick(delta):
		# The hero's net: it waits it out.
		_set_moving(false)
		_update_visibility()
		return
	# The behavior may hold the enemy in place (fighting, casting), or move it
	# itself (rats going for a farm).
	self_moved = false
	if behavior.tick(self, delta):
		if dead:
			return
		if not self_moved:
			_set_moving(false)
	elif siege != null and siege.tick(delta):
		if dead:
			return
	elif step_path(delta):
		if is_leaving():
			vanish()
			return
		if siege != null and siege.held_at_gate(delta):
			_set_moving(false)
			_update_visibility()
			return
		if errand != null and errand.on_path_end(self):
			_update_visibility()
			return  # (a scenario's errand took care of it)
		if behavior.on_path_end(self):
			return  # (a thief turning back, or escaping)
		if entry() == EnemyData.Entry.SIEGE:
			# A held wall loses no hut (docs/enemies-design.md §9): from the end
			# of its road it breaks in, lurks, or (it can't) gives up.
			_adopt_village_here()
			if siege == null or not siege.start_at_end():
				_log_unbroken_entry()
				vanish()
			_update_visibility()
			return
		get_in("its road ended (entry %s)" % str(EnemyData.Entry.find_key(entry())).to_lower())
		return
	_update_visibility()


func _draw() -> void:
	if not dead and water != null:
		water.draw()
	if legion != null:
		legion.draw()
	if status != null and status.is_rooted() and not dead:
		status.draw_roots()
	if behavior != null and not dead:
		behavior.draw(self)
	if fx.has(FX_GLINT) and not dead and not _is_down():
		_draw_glint()
	if given_name != "" and not dead:
		var f := ThemeDB.fallback_font
		var w := f.get_string_size(given_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var y := _bar_y() - 10.0
		var outline := Color(0.08, 0.06, 0.05, 0.9)
		draw_string_outline(
				f, Vector2(-w / 2.0, y), given_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, outline
		)
		draw_string(f, Vector2(-w / 2.0, y), given_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("e8d8b0"))
	if dead or _is_down():
		return
	var bar_y := -62.0 if flies() else _bar_y()
	if hp < max_hp:
		_draw_hp_bar(28.0, bar_y, 5.0, hp / max_hp, Color("4a1510"), Color("d8412f"))
		bar_y += 7.0
	# Its mount's, brown.
	if mount != null and mount.hp < mount.max_hp:
		_draw_hp_bar(28.0, bar_y, 4.0, mount.hp / mount.max_hp, Color("3a2614"), Color("b07a3a"))


func _animate(delta: float) -> void:
	if (water != null and water.wades()) or hovers():
		return  # (see EnemyWater.wade: no walking sway in the water; a ghost floats instead)
	if look.slithers():
		look.slither()
		return
	if not look.is_jelly():
		super._animate(delta)
		if mount != null and mount.charge_ready:
			sprite.rotation += -0.12 if sprite.flip_h else 0.12
		return
	look.squash(delta)


func _set_moving(v: bool) -> void:
	super._set_moving(v)
	if not v and look.is_jelly():
		look.unsquash()
	if not v and look.slithers():
		look.coil()


func _walk_factor() -> float:
	if is_rooted() or (mount != null and mount.halt_left > 0.0):
		# Held by roots, or a halberdier halted its mount.
		return 0.0
	return 1.0 if flies() or habitat() != EnemyData.Habitat.LAND or data().ethereal else super._walk_factor()


func setup(p_game: Game, route: Array[Vector2i], p_hp_scale: float, p_kind: StringName) -> void:
	game = p_game
	kind = p_kind
	hp_scale = p_hp_scale
	var d := data()
	max_hp = d.hp if d.fixed_hp else d.scaled_hp() * hp_scale
	hp = max_hp
	speed = d.scaled_speed() * _speed_roll()
	base_speed = speed
	if d is SlimeData and not (d as SlimeData).colors.is_empty():
		var colors := (d as SlimeData).colors
		look.color = colors[randi() % colors.size()]
	_init_sprite(look.unit_art())
	var pts := PackedVector2Array()
	# A small sideways offset per enemy so groups don't walk in single file
	# (not in deep water: monsters there keep to the tiles' middles).
	if habitat() != EnemyData.Habitat.WATER:
		var j := Config.ENEMY_PATH_JITTER
		jitter = Vector2(randf_range(-j, j), randf_range(-j, j))
	for t in route:
		pts.append(Vector2(t) + jitter)
	home_tile = route[0]
	set_grid_pos(pts[0])
	follow(pts)
	behavior = d.make_behavior()
	if d.entry != EnemyData.Entry.NONE and habitat() != EnemyData.Habitat.WATER:
		siege = EnemySiege.new(self)
		add_child(siege)
	if d is MountedData:
		give_mount((d as MountedData).mount, (d as MountedData).mount_hp)
	if d.flying or d.hover:
		flight = EnemyFlight.new(self)
		add_child(flight)
		flight.take_off()
	if habitat() != EnemyData.Habitat.LAND:
		water = EnemyWater.new(self)
		add_child(water)
	if habitat() == EnemyData.Habitat.WATER and game.world and game.world.pathing:
		water.body = game.world.pathing.body_of(current_tile())
	if d.legion:
		legion = EnemyLegion.new(self)
		add_child(legion)
	add_to_group(Groups.ENEMIES)
	_update_visibility()


## Onto the map as a new enemy: numbered within its kind, registered with the
## game and added to the world.
func enter_map() -> void:
	uid = game.next_id(kind)
	nid = game.register(self)
	game.world.objects.add_child(self)


## Onto the map with the ids it already has (a loaded game, or the co-op host's).
func enter_map_as(p_uid: int, p_nid: int) -> void:
	uid = p_uid
	nid = p_nid
	game.register_as(self, nid)
	game.world.objects.add_child(self)


## Co-op: turns towards `v` (its target fell), along the roads from where it
## is (an amphibian: roads and water; water-bound monsters only change sides).
func retarget(v: Village, rng: RandomNumberGenerator) -> void:
	if habitat() == EnemyData.Habitat.WATER:
		target_village = v
		return
	var amph := is_amphibian()
	var from := current_tile()
	if not (amph and game.map.is_wet(from)):
		from = game.world.pathing.nearest_road(from)
	var field := v.id if game.world.pathing.enemy_distance(from, v.id, amph) < Pathing.UNREACHABLE else -1
	var route := game.world.pathing.enemy_route(from, rng, field, amph)
	var old := target_village
	target_village = v
	leave_siege()
	var pts := PackedVector2Array([grid_pos])
	for t in route:
		pts.append(Vector2(t) + jitter)
	follow(pts)
	var old_name: String = old.village_name if old else "?"
	game.log_all(EventLog.Level.DEBUG, "%s turns from %s to %s" % [label(), old_name, v.village_name])


## Ice: walks at `factor` of its speed for `seconds` (the strongest slow
## running counts; EnemyStatus keeps each slow's own time).
func slow(factor: float, seconds: float) -> void:
	_status().slow(factor, seconds)


func is_slowed() -> bool:
	return status != null and status.is_slowed()


## The speed factor of the strongest slow on it now (1: none).
func slow_factor() -> float:
	return status.slow_factor if is_slowed() else 1.0


## Its walking speed as if no slow were on it.
func unslowed_speed() -> float:
	return base_speed if is_slowed() else speed


## A thornling's blow roots it in place for `seconds`: it can't walk (_walk_factor),
## but fights, casts and shoots on. Not a flyer, not while rooted, and not again
## until `immunity` seconds after a root wore off (the thornling's root_immunity). Whether it took.
func root(seconds: float, immunity: float) -> bool:
	if dead or flies() or is_rooted() or (status != null and game.clock < status.root_free_at):
		return false
	_status().root(seconds, immunity)
	return true


func is_rooted() -> bool:
	return status != null and status.is_rooted()


## Can the hero's net (ItemData.net_cooldown) hold it? Not a water-only kind, a
## boss ("pin_proof", or one with a name), one under a net already, or one
## that isn't up.
func can_be_netted() -> bool:
	return targetable() and not is_netted() and habitat() != EnemyData.Habitat.WATER and not data().pin_proof and given_name == ""


## Under the hero's net for `seconds`: no walking, no blows, no spells (its
## behaviour waits). Shown to everyone through FX_NET.
func net(seconds: float) -> void:
	if not can_be_netted():
		return
	_status().net(seconds)
	_set_moving(false)


func is_netted() -> bool:
	return status != null and status.is_netted()


## Would a throw-back move it now (what push_back does)?
func can_be_pushed() -> bool:
	return (
			(status == null or status.push_immune <= 0.0)
			and (is_sieging() or (path.size() >= 2 and habitat() != EnemyData.Habitat.WATER))
	)


## Spatial magic: thrown `tiles` back along its road (away from the village),
## at most once every `immunity` seconds. Returns whether it moved.
func push_back(tiles: float, immunity: float) -> bool:
	if is_sieging() and (status == null or status.push_immune <= 0.0):
		_status().push_immune = immunity
		siege.push_back(tiles)
		return true
	if (status != null and status.push_immune > 0.0) or path.size() < 2 or habitat() == EnemyData.Habitat.WATER:
		# Water-bound monsters have no road to be thrown back along.
		return false
	_status().push_immune = immunity
	var left := tiles
	var pos := grid_pos
	var i := mini(path_index, path.size() - 1)
	while left > 0.0 and i > 0:
		var prev := path[i - 1]
		var d := pos.distance_to(prev)
		if d >= left:
			pos = pos.move_toward(prev, left)
			left = 0.0
		else:
			pos = prev
			left -= d
			i -= 1
	path_index = i
	set_grid_pos(pos)
	Combat.burst(game, "warp", position + Vector2(0, -16), 0.8)
	return true


## Its kind's data (data/enemies/<kind>.tres; read only).
func data() -> EnemyData:
	return _data


## Its riding kind's data, or null (MountedData: it rides by itself).
func mounted_data() -> MountedData:
	return data() as MountedData


## Is it riding an animal (a mount that lives)?
func is_mounted() -> bool:
	return mount != null


## The HP of the animal it rides, 0 on foot (added to its own HP by what asks
## how much it takes to kill it).
func mount_hp() -> float:
	return mount.hp if mount != null else 0.0


## What kind of damage its blows do (its kind's attack_category).
func attack_category() -> Damage.Category:
	return data().attack_category


## One blow of its at `foe` (one of ours, not a building) for `amount`: a hit
## of its attack_category, or for a poisoner a dose (Poison.give).
func blow(foe: Node, amount: float) -> void:
	if attack_category() == Damage.Category.POISON:
		Poison.give(foe, amount, self)
	else:
		foe.take_damage(amount, self, attack_category())


## Flies (gargoyles; a vampire in bat form): keeps to the roads, but no
## ground slows it, and only ranged attacks and other flyers can go for it.
func flies() -> bool:
	return flight != null and flight.flies()


## Where its kind lives: land, roads and water (amphibian) or deep water only.
func habitat() -> EnemyData.Habitat:
	return data().habitat


## Walks the amphibians' flow field (roads and water). Raised from its corpse
## it keeps that, but never dives again.
func is_amphibian() -> bool:
	return habitat() == EnemyData.Habitat.AMPHIBIAN


## On a deep water tile (where it may dive; melee reaches it only from the shore).
func on_deep() -> bool:
	return game.map.is_deep(current_tile())


## The one test every targeting site uses: alive and up (not diving, down or
## surfacing).
func targetable() -> bool:
	return (
			not dead
			and (water == null or water.state == EnemyWater.Dive.UP)
			and not is_retreating()
			and not spared
			and not is_faded()
	)


## Does a hit of `category` hurt it at all? A ghost takes none of a melee or
## projectile hit: whoever deals only that can't go for it.
func hurt_by(category: Damage.Category) -> bool:
	return damage_factor(category) > 0.0


## What it takes of a hit of `category`: its kind's "resist", and for the
## raised and undead their raiser's raised_holy, raised_poison and
## raised_death on top.
func damage_factor(category: Damage.Category) -> float:
	var f := data().resist.factor(category)
	if undeath != Undeath.NONE and raiser != null:
		if category == Damage.Category.HOLY:
			f *= raiser.raised_holy
		elif category == Damage.Category.POISON:
			f *= raiser.raised_poison
		elif category == Damage.Category.DEATH:
			f *= raiser.raised_death
	if category == Damage.Category.HOLY and is_unholy() and game != null:
		f *= 1.0 + Relics.map_bonus(game, "sun_holy")  # (a Sun disc)
	return f


## Villagers run from it? (Not a kind that "scares" nobody, nor a faded ghost.)
func scary() -> bool:
	return data().scares and not is_faded()


## A ghost out of sight (docs/enemies-design.md §10.13): untargetable, harmless,
## and no villager runs from it (EnemyBehavior.is_hidden; GhostBehavior).
func is_faded() -> bool:
	return behavior != null and behavior.is_hidden()


## Down (or on its way down or up): ripples instead of the monster.
func submerged() -> bool:
	return water != null and water.state != EnemyWater.Dive.UP


## Moves the walking phase on by `by` and returns it (EnemyWater's sway, EnemyLook's squash;
## `_bob` is the Unit's).
func advance_bob(by: float) -> float:
	_bob += by
	return _bob


## Can a melee blow from someone standing at `from` (grid) go for it? Not
## while it is under; on deep water only from a walkable tile next to it
## (§2.1); and a siren in water only from inside a High Priest's aura (§6),
## unless the blow is a `flame` (a fire elemental's).
func melee_ok(from: Vector2, flame := false) -> bool:
	if not targetable():
		return false
	var t := current_tile()
	if not flame and data().melee_proof_in_water and game.map.in_water(t) and not Combat.in_holy_aura(game, from):
		return false
	if game.map.is_deep(t):
		return game.world.pathing.stand_near(t, from) != Vector2i(-1, -1)
	return true


## A melee attacker's reach towards it: on deep water it is struck from the
## tile next to it (Config.AQUA_MELEE_REACH), so at least that.
func melee_reach(base: float) -> float:
	return maxf(base, Config.AQUA_MELEE_REACH) if on_deep() else base


## A name and a look of its own (a named Legion captain).
func set_identity(p_name: String, p_art: String) -> void:
	given_name = p_name
	look.set_art_override(p_art)
	queue_redraw()


## Split off a bigger slime: it pops out of it.
func pop_in() -> void:
	scale = Vector2(0.4, 0.4)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Stops its walking look (its behavior holds it where it is); its path stays.
func stand_still() -> void:
	_set_moving(false)


## On a mount (docs/enemies-design.md §10.12): `animal` (an enemy kind) with
## `base_hp` HP, scaled like its own HP (wave, difficulty). A kind that doesn't
## ride by itself (a captain a scenario puts on a horse) gets the animal's
## ridden_speed.
func give_mount(animal: StringName, base_hp: float) -> void:
	if mount == null:
		mount = EnemyMount.new(self)
		add_child(mount)
	mount.reset(animal, base_hp * hp_scale * Settings.enemy_multiplier(&"hp"))
	if not data() is MountedData:
		var ridden := EnemyData.find(animal).ridden_speed * Settings.enemy_multiplier(&"speed")
		set_walk_speed(ridden * _speed_roll())
		look.refresh()
	queue_redraw()


## Its walking speed without slows is `v` now (a slow on it goes on).
func set_walk_speed(v: float) -> void:
	base_speed = v
	speed = v * slow_factor()


## Its mount is gone: `slain` (killed by `source`: Waves.mount_fell credits
## `source` with the kill, pays its gold and lays its corpse) or it got off (at
## a gate: the mount runs off). `killer` stays the rider's own, unset here.
## A kind with a "rider" turns into that kind here, in place; anyone else
## goes on on foot. Then its behavior hears of it (on_dismount). `source` is a
## Variant: it may be freed already.
func dismount(source: Variant = null, slain := true) -> void:
	if mount == null or dead:
		return
	var animal := mount.animal
	if slain:
		game.waves.mount_fell(self, animal, source)
	else:
		_run_off(animal)
		log_event(EventLog.Level.DEBUG, "%s gets off its %s" % [label(), animal])
	mount.queue_free()
	mount = null
	Combat.burst(game, "dust", position, 0.7)
	var rider := mounted_data().rider if mounted_data() != null else &""
	if rider != "":
		_become(rider)
	else:
		var walk := data().scaled_speed() * _speed_roll()
		set_walk_speed(walk * (data().retreat_speed if is_retreating() else 1.0))
		look.refresh()
	# Riding, its path was wherever it rode (a hunt, the ring round the
	# village): on foot that path's end would count as its road's end, so it
	# finds its road again (a retreat, an errand or a siege lead it themselves).
	if errand == null and course == Course.ROAD and not game.is_client and is_instance_valid(target_village):
		back_to_road()
		log_event(EventLog.Level.DEBUG, "%s goes back to its road on foot" % label())
	queue_redraw()
	behavior.on_dismount(self, slain)


## Back to the nearest road and along it to its target village, from where it
## stands (after a rider's hunt, or when it gets off its mount).
func back_to_road() -> void:
	var pathing := game.world.pathing
	var road := pathing.nearest_road(current_tile())
	var v := target_village
	var own_field: bool = (
			v and game.villages.size() > 1
			and pathing.enemy_distance(road, v.id) < Pathing.UNREACHABLE
	)
	var field := v.id if own_field else -1
	var route := pathing.enemy_route(road, RandomNumberGenerator.new(), field)
	var pts := pathing.find_path(current_tile(), road)
	if pts.is_empty():
		pts = PackedVector2Array([grid_pos])
	pts[0] = grid_pos
	for t in route.slice(1):
		pts.append(Vector2(t))
	follow(pts)


## Co-op client: the host's mount, its HP and the charge (and the kind it is now).
func net_mount(p_kind: StringName, p_mount: StringName, p_hp: float, p_max: float, p_charge: bool) -> void:
	var looks := false
	if p_kind != kind:
		kind = p_kind
		looks = true
	if p_mount != (mount.animal if mount != null else &""):
		if p_mount == &"":
			Combat.local_burst(game, "dust", position, 0.7)
			mount.queue_free()
			mount = null
		elif mount == null:
			mount = EnemyMount.new(self)
			add_child(mount)
			mount.animal = p_mount
		else:
			mount.animal = p_mount
		looks = true
	if mount != null:
		mount.hp = p_hp
		mount.max_hp = p_max
		mount.charge_ready = p_charge
	if looks:
		look.refresh()


## Into the air (`on`) as a bat, or back on its feet: a puff of dark smoke,
## shrinking into it and growing out again in the new shape (EnemyFlight).
func set_airborne(on: bool) -> void:
	if _flight_for(on):
		flight.set_bat(on)


## A flyer comes down (`on`: a vulture landing at its meal, a ground target
## then) or takes off again (EnemyFlight).
func set_landed(on: bool) -> void:
	if _flight_for(on):
		flight.set_landed(on)


## Its sprite at the size it is drawn at, times what its behavior says
## (EnemyBehavior.look_scale: a fed vulture is bigger). `Art.apply` resets the
## size, so EnemyFlight.set_landed calls this after it.
func apply_look_scale() -> void:
	sprite.scale = Vector2(0.5, 0.5) * (behavior.look_scale(self) if behavior != null else 1.0)


## What its walking speed is multiplied by now: by the ground under it, or 0 while roots or a halt hold it.
func walk_factor() -> float:
	return _walk_factor()


## Raised from its corpse by a necromancer of kind `by`: `share` of its HP,
## draining to 0 in `seconds`.
func make_raised(by: NecromancerData, share: float, seconds: float) -> void:
	undeath = Undeath.RAISED
	raiser = by
	max_hp *= share
	hp = max_hp
	if decay == null:
		decay = EnemyDecay.new(self)
		add_child(decay)
	decay.rate = max_hp / maxf(seconds, 0.1)
	modulate = Color(0.7, 1.0, 0.75, 0.8)
	queue_redraw()


## Undead from the start (Undeath), from the undeath of `by` (its raiser; null
## on a co-op client): as pale as the raised.
func make_undead(by: NecromancerData) -> void:
	undeath = Undeath.UNDEAD
	raiser = by
	modulate = Color(0.7, 1.0, 0.75, 0.8)


## Raised by a necromancer?
func is_raised() -> bool:
	return undeath == Undeath.RAISED


## Undead from the start? (Not the raised: is_raised.)
func is_undead() -> bool:
	return undeath == Undeath.UNDEAD


## Did the drain kill it (no gold), and not a blow? True already while its
## `killed` signal runs.
func has_decayed() -> bool:
	return decay != null and decay.is_crumbling


## Unholy: its kind is, or it was raised or is undead (the Inquisitor hunts it).
func is_unholy() -> bool:
	return undeath != Undeath.NONE or data().unholy


## Not part of any wave (a camp guard, a wrathwood; EnemyBehavior.wild; a
## guard of a place, AquaBehavior.post: scenario 9's octopus).
func wild() -> bool:
	return behavior != null and behavior.wild()


## Comes last for whoever picks a target (a spider egg; see LOW_PRIORITY_TILES).
func low_priority() -> bool:
	return data().low_priority


## Does it stay on the map after it died (a hatched egg's broken shell,
## EnemyBehavior.stays_when_dead)?
func stays_when_dead() -> bool:
	return behavior != null and behavior.stays_when_dead()


## Log name, numbered per kind: "goblin 4".
func label() -> String:
	if given_name != "":
		return given_name
	return "%s %d" % [data().display_name.to_lower(), uid]


## Its blows' damage: its kind's, scaled by difficulty, x `power` (a boss).
func hit_damage() -> float:
	return data().scaled_damage() * power


## Its spells' damage: its kind's, scaled by difficulty, x `power` (a boss).
func spell_damage() -> float:
	return data().scaled_spell_damage() * power


## How much faster its blows and shots come: a Dread Legion soldier within a
## living banner-bearer's banner_radius strikes 1 + banner_haste times as
## fast, within a commander's command_radius 1 + command_haste times (the
## strongest counts); everyone else 1. Checked every Config.LEGION_LOOK_EVERY.
func haste() -> float:
	if legion == null:
		return 1.0
	legion.look_for_leaders()
	return legion.haste


## The share of damage it takes: a Dread Legion soldier within a living
## commander's command_radius takes command_guard x (the strongest counts).
func guard() -> float:
	if legion == null:
		return 1.0
	legion.look_for_leaders()
	return legion.guard


## Tiles left until the village centre (lower = more dangerous): breaking
## in, straight there; on its road, the road to the gate plus the way in.
func remaining() -> int:
	if is_sieging() and is_instance_valid(target_village):
		return floori(grid_pos.distance_to(Vector2(target_village.center)))
	return path.size() - path_index + Config.VILLAGE_HALF


## Where a shot lands on it: above its middle, higher on a flyer.
func hit_point() -> Vector2:
	return global_position + Vector2(0, -34 if flies() else -18)


## Walks its own path (set with follow) for a behavior that took over.
## Returns true at the end of it.
func walk_own(delta: float) -> bool:
	self_moved = true
	return step_path(delta)


## Takes back the `walk_own` of this frame: it stands at `pos` again, on its way to
## point `index` of its path, and doesn't count as having moved itself.
func undo_walk(pos: Vector2, index: int) -> void:
	set_grid_pos(pos)
	path_index = index
	self_moved = false


## Leaves the map without a fight: no corpse, no gold.
func vanish() -> void:
	if dead:
		return
	dead = true
	remove_from_group(Groups.ENEMIES)
	behavior.on_death(self)
	vanished.emit(self)
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 0.0, 0.5)
	tw.tween_property(self, "scale", Vector2(0.6, 0.6), 0.5)
	tw.chain().tween_callback(queue_free)


## Off the map at once, for one that only stops being out (an octopus's arm
## drawn back): no reward, and it neither died nor left, so its behavior's
## on_death is not called and no signal is emitted. One that leaves the fight
## for good goes through vanish.
func despawn() -> void:
	dead = true
	remove_from_group(Groups.ENEMIES)
	queue_free()


## A melee blow: a quick lunge towards the foe and back, swaying left and
## right (like a forester's axe).
func swing(grid_target: Vector2) -> void:
	face(grid_target)
	var lunge := (Iso.to_world(grid_target) - position).normalized() * 7.0
	var tw := rig_tween()
	tw.tween_property(rig, "position", lunge, 0.08)
	tw.parallel().tween_property(rig, "rotation", 0.18 if lunge.x >= 0.0 else -0.18, 0.08)
	tw.tween_property(rig, "rotation", -0.1 if lunge.x >= 0.0 else 0.1, 0.1)
	tw.tween_property(rig, "position", Vector2.ZERO, 0.14)
	tw.parallel().tween_property(rig, "rotation", 0.0, 0.14)


## Through: it burns a hut (EnemySiege.raid_hut, or one at random), eats food or steals
## (Game.on_enemy_reached_gate), and is gone. `how` says which way it came
## (for the log).
func get_in(how: String) -> void:
	_log_get_in(how)
	dead = true
	remove_from_group(Groups.ENEMIES)
	reached_gate.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)


## How it gets into a village: it breaks in, slips through a gate, or never goes in.
func entry() -> EnemyData.Entry:
	return data().entry


## Breaking into its village, or lurking outside it: the siege leads it, not its road.
func is_sieging() -> bool:
	return course == Course.SIEGE or course == Course.LURK


## Roaming outside walls it can't break.
func is_lurking() -> bool:
	return course == Course.LURK


## Beaten and falling back: nothing targets it.
func is_retreating() -> bool:
	return course == Course.RETREAT


## Gave up, and on its way off the map.
func is_leaving() -> bool:
	return course == Course.LEAVE


## Leaves the siege (a new target village, or a vampire turning into a bat) for
## its road. One that retreats or leaves goes on doing so.
func leave_siege() -> void:
	if is_sieging():
		if siege != null:
			siege.note_left()
		course = Course.ROAD
	if siege != null:
		siege.breach = null


## Beaten, but not killed: it falls back from now on. Its behavior sends it on
## its way (CaptainBehavior, CommanderBehavior).
func start_retreat() -> void:
	# First, while it is still sieging: the siege's end is recorded there.
	leave_siege()
	course = Course.RETREAT


## EnemySiege: it breaks in from here (from its road, or a lurker: a breach
## opened).
func start_siege() -> void:
	course = Course.SIEGE


## EnemySiege: a lurker finds no open way and roams outside the walls.
func start_lurk() -> void:
	course = Course.LURK


## A line about it for its target village's log; none for an enemy with no
## target village (a camp or lair guard, a wild monster), as no village is
## involved. Not on a co-op client: the host logs it, and its log reaches the
## clients. New enemy lines go through here (EnemyBehavior.note for a debug
## line).
func log_event(level: EventLog.Level, text: String) -> void:
	if not game.is_client and is_instance_valid(target_village):
		target_village.events.add(level, text)


## Gives up (Waves: only enemies that can't get in are left of the wave):
## walks back the way it came and vanishes at the map edge, no loot. It can
## still be killed on the way. Nothing for one already on its way off the map.
func give_up() -> void:
	if is_leaving() or is_retreating() or dead:
		return
	leave_siege()
	course = Course.LEAVE
	log_event(EventLog.Level.INFO, "%s gives up and leaves" % label().capitalize())
	var back := CaptainBehavior.way_back(self)
	if back.size() < 2:
		vanish()
		return
	follow(back)


## A blow of its devastated `b` (Construction.on_devastated): passed on to its
## raid (EnemySiege), which may end the enemy's life.
func on_devastated_target(b: Building) -> void:
	if siege != null:
		siege.on_devastated_target(b)


## Can't break anything and goes on foot: a lurker (Config.LURK_LEASH).
func lurker() -> bool:
	return data().is_lurker() and not flies()


## `source` is whoever dealt the damage (a Tower, or a melee defender; the
## Village of a shooter gone since); behaviors may react to it. `category` is
## scaled by the kind's "resist" table (a vampire takes less from magic).
func take_damage(amount: float, source: Node = null, category := Damage.Category.PURE) -> void:
	if dead or spared or is_faded():
		return
	if mount != null:
		mount.hurt(amount, source, category)
		return
	amount *= damage_factor(category)
	if category != Damage.Category.PURE:
		amount *= guard()  # (a commander's soldiers)
	hp -= amount
	hurt_at = game.clock
	behavior.on_hurt(self)
	queue_redraw()
	flash(Config.HIT_FLASH_ENEMY)
	if hp <= 0.0:
		dead = true
		killer = source
		killed_by = category
		remove_from_group(Groups.ENEMIES)
		behavior.on_death(self)
		killed.emit(self)
		if data().release:
			_release()
			return
		var tw := create_tween().set_parallel()
		tw.tween_property(self, "scale", Vector2(1.2, 0.3), 0.25)
		tw.tween_property(self, "modulate:a", 0.0, 0.25)
		tw.chain().tween_callback(queue_free)
		return
	if source != null:
		behavior.on_damaged(self, source)


## Gets `amount` HP back, never over its max (a Death Priest's tithe).
func heal(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	hp = minf(max_hp, hp + amount)
	queue_redraw()


## Floats instead of walking (a ghost): bobs gently over its shadow, moving or not.
func hovers() -> bool:
	return flight != null and flight.hovers()


## A ring on the ground round the enemy (a banner's reach, a commander's command, EnemyWater's song).
func draw_ring(c: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, w)


## The status component, made if it isn't there yet (only where something
## changes: queries ask `status` and never make one).
func _status() -> EnemyStatus:
	if status == null:
		status = EnemyStatus.new(self)
		add_child(status)
	return status


## The net over it while fx says so (every machine). A co-op client has no
## status until fx first has FX_NET.
func _show_net() -> void:
	var on := fx.has(FX_NET) and not dead
	if on:
		_status().show_net(true)
	elif status != null:
		status.show_net(false)


## Fully under (not diving or surfacing): nothing of it is drawn but ripples.
func _is_down() -> bool:
	return water != null and water.state == EnemyWater.Dive.DOWN


## A walking speed factor (one roll between Config.ENEMY_SPEED_JITTER_MIN and _MAX).
func _speed_roll() -> float:
	return randf_range(Config.ENEMY_SPEED_JITTER_MIN, Config.ENEMY_SPEED_JITTER_MAX)


## Turns into `new_kind` where it stands (a raider's goblin): a new number,
## its HP (the same share of it), speed, behavior and look; its wave and
## target stay (Enemy.dismount puts it back on its road).
func _become(new_kind: StringName) -> void:
	var share := hp / max_hp if max_hp > 0.0 else 1.0
	var old := label()
	kind = new_kind
	uid = game.next_id(kind)
	max_hp = data().scaled_hp() * hp_scale
	hp = max_hp * share
	set_walk_speed(data().scaled_speed() * _speed_roll())
	behavior = data().make_behavior()
	look.refresh()
	log_event(EventLog.Level.DEBUG, "%s fights on as %s" % [old, label()])


## The mount runs off the map: its picture galloping away and fading (a
## look only: no corpse, no gold).
func _run_off(animal: StringName) -> void:
	var s := Art.sprite("unit_" + EnemyData.find(animal).art)
	var away := Vector2.RIGHT
	if is_instance_valid(target_village):
		away = (grid_pos - Vector2(target_village.center)).normalized()
	s.flip_h = Iso.to_world(away).x < 0.0
	s.position = position
	game.world.effects.add_child(s)
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, "position", Iso.to_world(grid_pos + away * 4.0), 1.6)
	tw.tween_property(s, "modulate:a", 0.0, 1.6).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)


## Makes `flight` when `needed` and there is none yet (a vampire's first bat
## form). Returns false if there is still none: then there is nothing to turn off.
func _flight_for(needed: bool) -> bool:
	if flight == null and needed:
		flight = EnemyFlight.new(self)
		add_child(flight)
	return flight != null


## Debug detail of how it got in: where, which way, what it broke last, the
## hut it got to and whether its village had a way in without breaking
## anything (if not, and it broke nothing, something let it through).
func _log_get_in(how: String) -> void:
	var v := target_village
	if not is_instance_valid(v):
		return
	var open := game.siege.open_way(v)
	var text := (
			"%s gets in at %s: %s; sieging %s, lurking %s, mount '%s', last broke %s, to %s; "
			+ "village open way %s, in village #%d"
	)
	v.events.debug(text % [
		label(),
		current_tile(),
		how,
		is_sieging(),
		is_lurking(),
		mount.animal if mount != null else &"",
		siege.broke_through if siege != null and siege.broke_through != "" else "nothing",
		siege.raid_hut.label() if siege != null and is_instance_valid(siege.raid_hut) else "no hut",
		open,
		game.map.village_at(current_tile()),
	])


## The road ended: if it stands in another village than its target, that one
## becomes its target (before it tries to break in from there).
func _adopt_village_here() -> void:
	var vid := game.map.village_at(current_tile())
	if vid >= 0 and vid < game.villages.size() and (not is_instance_valid(target_village) or target_village.id != vid):
		target_village = game.villages[vid]


## Its road ended and it couldn't break in or lurk from there: it gives up
## (vanish) rather than get in without a breach. Logged loudly with the
## reason, as this shouldn't happen.
func _log_unbroken_entry() -> void:
	var v := target_village
	if not is_instance_valid(v):
		return
	v.events.important("%s couldn't get at the village and leaves: %s" % [label().capitalize(), _no_siege_reason()])
	v.events.debug(_unbroken_entry_details())


## Everything needed to find out from the game log file why its road ended
## where it couldn't go on (debug detail of _log_unbroken_entry).
func _unbroken_entry_details() -> String:
	var v := target_village
	var here := current_tile()
	var at_vid := game.map.village_at(here)
	var parts: Array[String] = []
	parts.append("enemy %s #%d wave %d, hp %.1f/%.1f, behavior %s" % [
		kind,
		uid,
		wave,
		hp,
		max_hp,
		behavior.get_script().resource_path.get_file(),
	])
	parts.append("raised %s, undead %s, from_lair %s, wild %s, named '%s'" % [
		is_raised(),
		is_undead(),
		from_lair,
		wild(),
		given_name,
	])
	parts.append("mount '%s' (ride_in %s), airborne %s, habitat %s, retreating %s, errand %s" % [
		mount.animal if mount != null else &"",
		mount != null and mount.ride_in,
		flight != null and flight.is_bat(),
		str(EnemyData.Habitat.find_key(habitat())).to_lower(),
		is_retreating(),
		errand != null,
	])
	parts.append("tile %s, path %d points (index %d) from %s to %s" % [
		here,
		path.size(),
		path_index,
		path[0] if path.size() > 0 else Vector2.INF,
		path[path.size() - 1] if path.size() > 0 else Vector2.INF,
	])
	parts.append("sieging %s, left a siege %s, raid_hut %s" % [
		is_sieging(),
		("%.1f s ago" % (game.clock - siege.left_at)) if siege != null and siege.left_at > -INF else "never",
		siege.raid_hut.label() if siege != null and is_instance_valid(siege.raid_hut) else "none",
	])
	parts.append("target village #%d %s rect %s fallen %s; tile in village #%d" % [
		v.id,
		v.village_name,
		v.rect,
		v.fallen,
		at_vid,
	])
	parts.append("in siege zone %s, field value %d, best way %d" % [
		game.siege.in_zone(v, here),
		game.siege.value(v, here, false),
		game.siege.best_way(v, here, false),
	])
	var b := game.map.building_at(here) as Building
	var on_tile := "nothing"
	if b != null:
		on_tile = "%s (complete %s, devastated %s, hp %.0f)" % [b.label(), b.complete, b.devastated, b.hp]
	parts.append("on tile: %s" % on_tile)
	parts.append("village huts intact %d, clock %.1f" % [v.intact_huts().size(), game.clock])
	return "Couldn't get at the village, details: " + "; ".join(parts)


## Why EnemySiege.may_siege() is false (for the log; there may be no EnemySiege).
func _no_siege_reason() -> String:
	if flight != null and flight.is_bat():
		return "airborne"
	if habitat() == EnemyData.Habitat.WATER:
		return "in the water"
	if is_retreating():
		return "retreating"
	if mount != null and not mount.ride_in:
		return "mounted"
	if not is_instance_valid(target_village) or target_village.fallen:
		return "no target village"
	if wild():
		return "wild"
	if errand != null:
		return "held by an errand"
	if is_leaving():
		return "leaving"
	return "unknown"


## Only seen while under surveillance (near villagers, soldiers or manned towers).
func _update_visibility() -> void:
	visible = game.fog.is_watched(current_tile())


## A Dread Legion soldier falls (docs/story-design.md §5): the pale colour
## fades into a living one, a breath goes out, and it sinks down and is gone.
func _release() -> void:
	Combat.burst(game, "release", position + Vector2(0, -34), 0.6)
	sprite.self_modulate = Color(0.8, 0.85, 0.95)
	var tw := create_tween()
	tw.tween_property(sprite, "self_modulate", Color(1.08, 0.95, 0.85), 0.45)
	tw.tween_interval(0.35)
	tw.tween_property(self, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(self, "scale", Vector2(1.0, 0.85), 0.6)
	tw.tween_callback(queue_free)


## A carrier's glint (FX_GLINT), above its shoulder.
func _draw_glint() -> void:
	ItemDrops.draw_glint(self, Vector2(16.0, _bar_y() + 2.0))


## Where its HP bar goes: its kind's hp_bar_y, higher on a horse it doesn't
## ride by itself (a captain a scenario mounted).
func _bar_y() -> float:
	var y := data().hp_bar_y
	return y - 18.0 if mount != null and not data() is MountedData else y
