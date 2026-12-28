extends "res://tests/bot_base.gd"
## Headless test of rats (and the other packs: ghouls), villager HP, farm defence, dropped loot, tear-down,
## fog details and safety inside the walls. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/rat_bot.tscn
## Exits 0 when every check passes.

const SEED := 777
const LayerRules := preload("res://tests/map_layer_rules.gd")

var logs: Array[String] = []


func _run() -> void:
	_test_config()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEED
	game.disable_fog = true
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	game.player_village.events.logged.connect(func(_l: int, text: String) -> void: logs.append(text))
	Engine.time_scale = 6.0
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	_bench_hero(true)
	await _test_packs()
	_test_ghoul_packs()
	await _test_farm()
	await _test_gate()
	await _test_villagers()
	await _test_defence()
	await _test_loot()
	await _test_teardown()
	await _test_boxed_in_tower()
	await _test_fog()
	await _test_safe_walls()
	await _test_rats_give_up()
	finish()


## A rat (or `kind`) standing on `at`, walking the road from there.
func spawn(kind: String, at: Vector2, hp_scale: float = 1.0) -> Enemy:
	game.waves._spawn({"kind": kind, "spawn": game.map.land_spawns()[0], "hp_scale": hp_scale, "village": game.player_village})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(at)
	if e.behavior is RatBehavior:
		(e.behavior as RatBehavior)._to_road(e)
	return e


func rats() -> Array:
	return get_tree().get_nodes_in_group(Groups.ENEMIES).filter(func(e) -> bool: return e.kind == "rat" and not e.dead)


# --- config ---------------------------------------------------------------------------------

func _test_config() -> void:
	var rat := EnemyData.find(&"rat") as RatData
	var fastest := 0.0
	for k in EnemyData.ids():
		if k != &"rat":
			fastest = maxf(fastest, EnemyData.find(k).speed)
	for k in CivilianData.ids():
		fastest = maxf(fastest, CivilianData.find(k).speed)
	for k in MilitaryData.ids():
		fastest = maxf(fastest, MilitaryData.find(k).speed)
	fastest = maxf(fastest, HeroData.instance().speed)
	fastest = maxf(fastest, Config.CARAVAN_SPEED)
	for s in SummonData.ids():
		fastest = maxf(fastest, SummonData.find(s).speed)
	check(rat.speed > fastest, "rats are faster than any other unit (%.1f > %.1f)" % [rat.speed, fastest])
	check(rat.hp < EnemyData.find(&"goblin").hp / 2.0, "rats are frail (%.0f HP)" % rat.hp)
	var dps := rat.damage / rat.attack_cooldown
	check(dps < 1.0, "their bites do very little damage (%.2f per second)" % dps)
	check(not rat.corpse and rat.bite_range < rat.farm_search, "no corpse; they bite closer than they look for farms")


# --- packs ------------------------------------------------------------------------------------

## Ghouls come in packs the same way (PACKS.ghoul): never before their wave,
## whole packs of their size, each from one spawn, and never alone in a wave.
func _test_ghoul_packs() -> void:
	var w := game.waves
	var gp := EnemyData.find(&"ghoul").packs
	check(EnemyData.find(&"ghoul").wave_mix == null, "ghouls aren't in the wave mix: only in packs")
	var before: Array = w._share(gp.from_wave - 1, 1.0, game.map.land_spawns(), game.player_village)
	check(not before.any(func(sp: Dictionary) -> bool: return sp["kind"] == "ghoul"), "no ghouls before wave %d" % gp.from_wave)
	var runs: Array[int] = []
	var same_spawn := true
	var lone := false
	var tries := 0
	while runs.is_empty() and tries < 60:
		tries += 1
		var share: Array = w._share(gp.from_wave + 2, 1.0, game.map.land_spawns(), game.player_village)
		var count := share.filter(func(sp: Dictionary) -> bool: return sp["kind"] == "ghoul").size()
		lone = lone or count == 1
		var i := 0
		while i < share.size():
			if share[i]["kind"] == "ghoul" and not share[i].has("gap"):
				var n := 1
				while i + n < share.size() and share[i + n]["kind"] == "ghoul" and share[i + n].get("gap", 0.0) > 0.0:
					same_spawn = same_spawn and share[i + n]["spawn"] == share[i]["spawn"]
					n += 1
				runs.append(n)
				i += n
			else:
				i += 1
	var lo := gp.size.x
	var hi := gp.size.y
	check(not runs.is_empty() and runs.all(func(n: int) -> bool: return n >= lo and n <= hi) and same_spawn, "from wave %d ghouls come in packs of %d-%d from one spawn %s" % [gp.from_wave, lo, hi, str(runs)])
	check(not lone and lo >= 2, "a ghoul never comes alone")


func _test_packs() -> void:
	var w := game.waves
	var before: Array = w._share(EnemyData.find(&"rat").packs.from_wave - 1, 1.0, game.map.land_spawns(), game.player_village)
	check(not before.any(func(sp: Dictionary) -> bool: return sp["kind"] == "rat"), "no rats before wave %d" % EnemyData.find(&"rat").packs.from_wave)
	var share: Array = []
	for tries in 40:
		share = w._share(6, 1.0, game.map.land_spawns(), game.player_village)
		if share.any(func(sp: Dictionary) -> bool: return sp["kind"] == "rat"):
			break
	# Packs: runs of rats from one spawn, the followers with the short gap.
	var runs: Array[int] = []
	var i := 0
	var same_spawn := true
	while i < share.size():
		if share[i]["kind"] == "rat" and not share[i].has("gap"):
			var n := 1
			while i + n < share.size() and share[i + n].get("gap", 0.0) > 0.0:
				same_spawn = same_spawn and share[i + n]["spawn"] == share[i]["spawn"]
				n += 1
			runs.append(n)
			i += n
		else:
			i += 1
	check(not runs.is_empty() and runs.all(func(n: int) -> bool: return n >= EnemyData.find(&"rat").packs.size.x and n <= EnemyData.find(&"rat").packs.size.y) and same_spawn, "later waves bring packs of 4-7 rats from one spawn %s" % str(runs))
	# Spawned: a moment apart, so a little space between them.
	for sp in share:
		if sp["kind"] == "rat":
			w._queue.append(sp)
	var first_pack := runs[0] if not runs.is_empty() else 0
	w._queue = w._queue.filter(func(sp: Dictionary) -> bool: return sp["kind"] == "rat").slice(0, first_pack)
	w._spawn_timer = 0.0
	w.countdown = 0.0  # (spawning runs only between countdowns)
	# Each rat's gap to the one before it, the moment it appears (later a faster one,
	# each rolling its own speed, may close in on the one ahead).
	var seen_ids: Array[int] = []
	var last: Array = [null]  # (the rat that came last; an array: the lambda changes it)
	var gaps: Array[float] = []
	var out := await wait_until(func() -> bool:
		for r in rats():
			if not seen_ids.has(r.get_instance_id()):
				if last[0] != null and is_instance_valid(last[0]):
					gaps.append((r as Enemy).grid_pos.distance_to((last[0] as Enemy).grid_pos))
				seen_ids.append(r.get_instance_id())
				last[0] = r
		return seen_ids.size() >= first_pack, 20.0)
	var min_gap: float = gaps.min() if not gaps.is_empty() else 0.0
	check(out and gaps.size() == first_pack - 1 and min_gap > 0.08, "the pack comes out a moment apart: a little space between each rat and the one before (closest %.2f tiles; %s)" % [min_gap, str(gaps.map(func(g: float) -> String: return "%.2f" % g))])
	# A fire mage's explosion catches several of them (a pack bunched up).
	var rs := rats()
	for k in rs.size():
		rs[k].set_grid_pos(rs[0].grid_pos + Vector2(0.3 * k, 0.0))
	var pack_hp := rs.map(func(e: Enemy) -> float: return e.hp)
	var gold0 := game.economy.amount("gold")  # (before the fireball: it may kill them all)
	var corpses0 := game.corpses.count()
	var fm := MilitaryUnit.new("fire_mage")
	fm.village = game.player_village
	Combat.hit(game, fm, rs[0], fm.stat(MilitaryData.Stat.DAMAGE), game.hero, rs[0].hit_point())
	var hurt := 0
	for k in rs.size():
		if not is_instance_valid(rs[k]) or rs[k].dead or rs[k].hp < pack_hp[k]:
			hurt += 1
	check(hurt >= 2, "a fireball's splash hits several rats of a pack (%d)" % hurt)
	for r: Enemy in rats():
		kill(r, game.hero)
	await clear_enemies()
	check(game.economy.amount("gold") > gold0 and game.corpses.count() == corpses0, "killed rats pay a little gold and leave no corpse")
	w._queue.clear()
	w.countdown = 99999.0


# --- farms ------------------------------------------------------------------------------------

var farm: Farm


func _test_farm() -> void:
	farm = game.world.buildings.filter(func(b: Building) -> bool: return b is Farm)[0]
	farm.stored = 30.0
	var road := game.world.pathing.nearest_road(farm.tile)
	var rs: Array[Enemy] = []
	for k in 3:
		rs.append(spawn("rat", Vector2(road) + Vector2(k * 0.3, 0.0)))
	var went := await wait_until(func() -> bool: return farm.has_rats(), 20.0)
	check(went and (rs[0].behavior as RatBehavior).farm == farm, "a rat near a farm leaves the road and goes for it")
	# The farmer is away, so nothing but the rats changes the stock.
	game.population.unassign_farmer(farm)
	await require_until(func() -> bool: return farm.rats.size() == 3, 10.0)
	var s0 := farm.stored
	await wait(3.0)
	check(farm.stored < s0 - 0.5, "they eat the stored food (%.1f -> %.1f)" % [s0, farm.stored])
	game.population.assign_farmer(farm)
	farm.stored = 5.0
	await wait(2.0)
	check(farm.stored <= 5.0, "while rats are on it, the farm grows nothing (%.1f)" % farm.stored)
	check(" ".join(farm.info()["lines"]).contains("eating the crops"), "the farm's panel says rats are eating the crops")
	var moved := false
	var p0 := rs[1].grid_pos
	for k in 60:
		await get_tree().process_frame
		moved = moved or rs[1].grid_pos.distance_to(p0) > 0.3 or absf(rs[1].sprite.rotation) > 0.02
	check(moved and farm.tiles().has(rs[1].current_tile()), "they wander about the field, nibbling")
	# Left alone, a rat on a farm is gone after vanish_after seconds; attacked, it stays.
	# (Nobody about to bite: a rat back on the field from a bite starts counting again.)
	game.population.unassign_farmer(farm)
	for c: Civilian in game.population.civilians:
		if c.role == "farmer" and not c.at_home:
			c.arrive_home()
	var kept := rs[2]
	var t := 0.0
	var gone := false
	var gold0 := game.economy.amount("gold")
	while t < (EnemyData.find(&"rat") as RatData).vanish_after + 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		farm.stored = maxf(farm.stored, 10.0)  # (food left: they stay)
		if is_instance_valid(kept) and not kept.dead and int(t * 10) % 50 == 0:
			kept.behavior.on_damaged(kept, game.hero)  # (someone keeps after it)
		gone = not is_instance_valid(rs[0]) or rs[0].dead
		if gone and t > (EnemyData.find(&"rat") as RatData).vanish_after + 1.0:
			break
	check(gone and t >= (EnemyData.find(&"rat") as RatData).vanish_after - 0.5, "a rat left alone on a farm vanishes after %.0f s (%.0f s)" % [(EnemyData.find(&"rat") as RatData).vanish_after, t])
	check(is_instance_valid(kept) and not kept.dead, "one that is attacked stays")
	check(game.economy.amount("gold") == gold0, "vanishing rats give no gold")
	await clear_enemies()
	# Leftover rats once the rest of the wave is gone: all gone within LURK_LINGER.
	game.waves.wave = 3
	game.waves.countdown = 0.0
	var r2 := spawn("rat", Vector2(road))
	var linger := await wait_until(func() -> bool: return game.waves.leftover_deadline > 0.0, 5.0)
	var cleared := await wait_until(when_gone(r2, func(x: Object) -> bool: return x.dead), Config.LURK_LINGER + 5.0)
	check(linger and cleared and not game.waves.in_progress(), "rats alone at the end of a wave vanish within %.0f s and the wave ends" % Config.LURK_LINGER)
	await wait(0.5)
	game.waves.countdown = 99999.0
	game.waves.leftovers_leave = false


# --- the gate --------------------------------------------------------------------------------

func _test_gate() -> void:
	var v := game.player_village
	v.economy.add("food", 300 - v.economy.amount("food"))
	var huts := v.intact_huts().size()
	var g: Vector2i = v.gates[0]
	for gg in v.gates:
		if game.map.road_at(gg + (gg - v.center).sign() * 2):
			g = gg
	var r := spawn("rat", Vector2(g + (g - v.center).sign() * 2))
	# (no farm near this gate for the test)
	(r.behavior as RatBehavior).state = RatBehavior.State.ROAD
	for f in game.world.buildings:
		if f is Farm:
			f.complete = false
	var got_in := await wait_until(when_gone(r, func(x: Object) -> bool: return x.dead), 20.0)
	for f in game.world.buildings:
		if f is Farm:
			f.complete = true
	var eaten := 300 - int(v.economy.amount("food"))
	var want := maxi((EnemyData.find(&"rat") as RatData).gate_eat, roundi(300 * (EnemyData.find(&"rat") as RatData).gate_eat_share))
	# (the villagers eat a little meanwhile)
	check(got_in and eaten >= want and eaten <= want + 2 and v.intact_huts().size() == huts, "a rat through the gate eats max(5, 5 %%) of the food (%d) and burns nothing" % eaten)
	check(logs.any(func(l: String) -> bool: return "got into the village and ate %d food" % want in l), "the log says so")
	v.economy.add("food", 300 - v.economy.amount("food"))
	v.economy.add("food", -290)
	var r3 := spawn("rat", Vector2(g + (g - v.center).sign() * 2))
	(r3.behavior as RatBehavior).state = RatBehavior.State.ROAD
	for f in game.world.buildings:
		if f is Farm:
			f.complete = false
	await require_until(when_gone(r3, func(x: Object) -> bool: return x.dead), 20.0)
	for f in game.world.buildings:
		if f is Farm:
			f.complete = true
	check(logs.any(func(l: String) -> bool: return "ate %d food" % (EnemyData.find(&"rat") as RatData).gate_eat in l), "with little food left, it eats at least %d" % (EnemyData.find(&"rat") as RatData).gate_eat)


# --- villagers ---------------------------------------------------------------------------------

func _test_villagers() -> void:
	var v := game.player_village
	check(game.population.count("explorer") == 0, "with the whole map revealed, nobody starts as an explorer")
	ensure_role("explorer")
	var ex: Civilian = v.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "explorer")[0]
	check(
			is_equal_approx(ex.max_hp(), Config.CIVILIAN_HP) and ex.is_in_group(Groups.VILLAGERS),
			"villagers have %.0f HP" % Config.CIVILIAN_HP)
	ex.set_process(false)
	ex.at_home = false
	ex.visible = true
	var spot := reachable_near(v.center + Vector2i(7, 0))
	ex.set_grid_pos(Vector2(spot))
	var r := spawn("rat", Vector2(spot) + Vector2(1.2, 0.0))
	var bitten := await wait_until(func() -> bool: return ex.hp < ex.max_hp(), 10.0)
	check(bitten and (r.behavior as RatBehavior).state == RatBehavior.State.CHASE, "a rat bites a villager within reach")
	r.take_damage(1e9)
	# Any enemy hurts villagers; at 0 HP they die, with the cause.
	var gob := spawn("goblin", Vector2(spot) + Vector2(0.4, 0.0), 20.0)
	gob.speed = 0.0
	var hp0 := ex.hp
	var hit := await wait_until(func() -> bool: return ex.hp < hp0, 10.0)
	check(hit, "a goblin hits a villager too")
	ex.take_damage(1e9, gob)
	await frames(2)
	check(not v.population.civilians.has(ex) and logs.any(func(l: String) -> bool: return "died from the attack of goblin" in l), "at 0 HP the villager dies (logged with the cause)")
	if is_instance_valid(ex) and not ex.dead:
		ex.set_process(true)  # (it lived on: later tests mustn't find it frozen)
	gob.take_damage(1e9)
	# Hurt villagers heal at home.
	var fo: Civilian = v.population.civilians[0]
	fo.hp = 5.0
	fo.at_home = true
	await wait(2.0)
	check(fo.hp > 5.0, "at home they heal (%.1f HP)" % fo.hp)
	await clear_enemies()


# --- protecting farms -----------------------------------------------------------------------------

func _test_defence() -> void:
	var v := game.player_village
	var hero := game.hero
	_bench_hero(false)
	hero.set_mode(Hero.Mode.PROTECT)
	hero.base_max_hp = 5000.0
	hero.hp = 5000.0
	var road := game.world.pathing.nearest_road(farm.tile)
	var r := spawn("rat", Vector2(road), 30.0)
	await require_until(func() -> bool: return farm.has_rats(), 20.0)
	var goes := await wait_until(func() -> bool: return hero.target == r, 10.0)
	check(goes, "Protect: with nothing near the gates, the hero goes for rats on her farm")
	# A real threat at a gate comes first.
	var g: Vector2i = v.gates[0]
	var gob := spawn("goblin", Vector2(game.world.pathing.nearest_road(g + (g - v.center).sign() * 3)), 50.0)
	gob.speed = 0.0
	var turned := await wait_until(func() -> bool: return hero.target == gob, 10.0)
	check(turned, "an enemy near a gate comes before rats on a farm")
	await clear_enemies()
	hero.set_mode(Hero.Mode.REST)
	_bench_hero(true)
	await clear_enemies()
	# Barracks guard farms within twice their range.
	game.economy.add("materials", 500)
	game.economy.add("gold", 500)
	var spot := Vector2i(-1, -1)
	var best := INF
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(farm.tile))
			if d > 6.0 and d < 7.5 and game.construction.placement_error("barracks", t) == "" and d < best:
				best = d
				spot = t
	var b: Barracks = game.construction.place("barracks", spot)
	game.construction.queue.erase(b)
	b.progress = b.build_time
	game.construction.complete(b)
	await frames(2)
	var u := game.army.recruit("shield_bearer")
	game.army.station(u, b)
	await require_until(func() -> bool: return b.slots[0] == u, 60.0)
	var dist := Vector2(farm.tile).distance_to(b.act_center())
	check(dist > b.activation_range() and dist <= b.activation_range() * Config.BARRACKS_FARM_RANGE_FACTOR, "(a farm beyond the barracks' range, within twice it: %.1f)" % dist)
	spawn("rat", Vector2(road), 30.0)
	await require_until(func() -> bool: return farm.has_rats(), 20.0)
	var out := await wait_until(func() -> bool: return u.out and is_instance_valid(u.walker) and (u.walker as Soldier).farm == farm, 10.0)
	check(out, "the barracks send their unit out to the farm with rats")
	# A real threat near the barracks comes first.
	var sw := u.walker as Soldier
	var gob2 := spawn("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i(b.act_center().round()) + Vector2i(1, 1))), 50.0)
	gob2.speed = 0.0
	var sw_ref: WeakRef = weakref(sw)  # (back on its bench the walker is freed: don't capture it)
	var turned2 := await wait_until(func() -> bool:
		var x := sw_ref.get_ref() as Soldier
		return x != null and x.farm == null and x.target == gob2, 10.0)
	check(turned2, "an enemy at the barracks calls it back from the farm")
	await clear_enemies()
	await require_until(func() -> bool: return not u.out, 30.0)
	# A plain rat: dealt with quickly.
	var r3 := spawn("rat", Vector2(road))
	await require_until(func() -> bool: return farm.has_rats(), 20.0)
	var killed := await wait_until(when_gone(r3, func(x: Object) -> bool: return x.dead), 30.0)
	var back := await wait_until(func() -> bool: return not u.out, 30.0)
	check(killed and back, "it deals with the rats and goes back to its bench")
	await clear_enemies()


# --- dropped loot ------------------------------------------------------------------------------

func _test_loot() -> void:
	var v := game.player_village
	var hero := game.hero
	_bench_hero(false)
	var job: HeroExploreJob = hero.jobs[Hero.Mode.EXPLORE]
	hero.set_mode(Hero.Mode.EXPLORE)
	await frames(2)
	hero.at_home = false
	hero.set_grid_pos(Vector2(reachable_near(v.center + Vector2i(6, 3))))
	job.carrying = {"gold": 40}
	job.carrying_from = "buried chest"
	job.task = HeroExploreJob.Task.CARRYING
	var n0 := game.world.map_objects.size()
	hero.set_mode(Hero.Mode.REST)
	await frames(2)
	var sack: Treasure = game.world.map_objects.back() if game.world.map_objects.size() > n0 else null
	check(sack != null and sack.data.get("sack", false) and sack.reward().get("gold", 0) == 40, "changing her mode while carrying loot drops it")
	_bench_hero(true)
	# A gatherer picks it up and brings it home.
	game.economy.add("food", 200)
	while game.population.free_homes().is_empty():
		game.population.kill(game.population.civilians.back())
	var ga: Civilian = game.population.recruit("gatherer")
	for o in game.world.map_objects.duplicate():  # (an item a camp guard killed earlier dropped: not this test's)
		if o is Treasure and o != sack and o.data.get("sack", false):
			(o as Treasure).mark_looted()
	var gold0 := game.economy.amount("gold")
	var picked := await wait_until(when_gone(sack, func(x: Object) -> bool: return x.looted), 60.0)
	var paid := await wait_until(func() -> bool: return game.economy.amount("gold") >= gold0 + 40, 60.0)
	check(ga != null and picked and paid, "a gatherer picks up the dropped loot and brings it home (+40 gold)")
	await _test_gather_loot()


## What someone gathering carries when they are stopped: loot stays on the map
## whole, the corpses and the gold found on them are lost.
func _test_gather_loot() -> void:
	var v := game.player_village
	var hero := game.hero
	for g: Civilian in game.population.civilians.duplicate():
		if g is Gatherer:
			game.population.kill(g)
	_bench_hero(false)
	var out := reachable_near(v.center + Vector2i(6, 3))
	var salvage := {"goods": {"food": 5}, "market": 0, "merchants": true, "wave": 0, "item": "longsword", "price": 9}
	var rewards: Array[Dictionary] = [
		{"gold": 40, "food": 3}, {"relic": "hawkeye"}, {"equipment": "flame_sword"}, {"salvage": salvage},
	]
	for reward in rewards:
		for downed: bool in [true, false]:
			var how := "%s %s" % ["downed with" if downed else "a new mode with", str(reward.keys())]
			_gather_with(reward, out)
			if downed:
				hero.take_damage(1e9)
			else:
				hero.set_mode(Hero.Mode.PROTECT)
			var sacks := _sacks()
			check(
					sacks.size() == 1 and sacks[0].tile == out and sacks[0].reward() == reward,
					"%s: she leaves it whole on her tile" % how)
			var job: GatherJob = hero.jobs[Hero.Mode.GATHER]
			check(
					job.loot.is_empty() and job.carried.is_empty()
					and job.carried_fallen == 0 and job.carried_gold == 0,
					"%s: she carries nothing any more, corpses and their gold are lost" % how)
			if sacks.size() == 1:
				var saved := MapData.from_bytes(game.map.to_bytes()).objects[sacks[0].index]
				check(saved["reward"] == reward, "%s: the sack is saved whole" % how)
			if downed:
				hero.revive()
			_clear_sacks()
	# Nothing but corpses: no sack.
	_gather_with({}, out)
	hero.set_mode(Hero.Mode.PROTECT)
	check(_sacks().is_empty(), "with corpses alone a new mode leaves no sack")
	# In a gateway: the gate keeps its place on the map.
	var gate := v.gates[0]
	var gate_building := game.map.building_at(gate)
	_gather_with({"gold": 40}, gate)
	hero.set_mode(Hero.Mode.PROTECT)
	var by_gate := _sacks()
	check(
			gate_building != null and game.map.building_at(gate) == gate_building
			and by_gate.size() == 1 and Vector2(by_gate[0].tile).distance_to(Vector2(gate)) < 2.0,
			"in a gateway the loot lands beside the gate")
	_clear_sacks()
	# A camp order keeps the load.
	_gather_with({"gold": 40}, out)
	order_camp()
	var ordered := hero.camp_target != null
	hero.set_mode(Hero.Mode.GATHER)
	var kept: GatherJob = hero.jobs[Hero.Mode.GATHER]
	check(
			ordered and hero.camp_target == null and _sacks().is_empty()
			and kept.loot == {"gold": 40} and kept.carried.size() == 1,
			"a camp order, taken back too, leaves her load with her")
	# Dropped and fetched again it pays the same, once.
	hero.set_mode(Hero.Mode.PROTECT)
	var gold0 := game.economy.amount("gold")
	hero.set_mode(Hero.Mode.GATHER)
	var again := await wait_until(func() -> bool: return kept.loot == {"gold": 40}, 60.0)
	var paid := await wait_until(func() -> bool: return kept.loot.is_empty() and hero.at_home, 60.0)
	check(
			again and paid and _sacks().is_empty() and game.economy.amount("gold") == gold0 + 40,
			"the hero gathering again fetches the loot she dropped and is paid for it at home")
	await _test_load_after_camp(out)
	_bench_hero(true)
	# A gatherer killed on the way, and one who retires.
	for killed: bool in [true, false]:
		ensure_role("gatherer")
		var ga: Gatherer = game.population.civilians.filter(func(c: Civilian) -> bool: return c is Gatherer)[0]
		ga.at_home = false
		ga.set_grid_pos(Vector2(out))
		ga.job.loot = {"equipment": "flame_sword"}
		ga.job.carried.assign(["goblin"])
		if killed:
			game.population.kill(ga)
		else:
			game.population.retire(ga)
		var left := _sacks()
		check(
				left.size() == 1 and left[0].tile == out and left[0].reward() == {"equipment": "flame_sword"},
				"a gatherer %s on the way leaves the loot on the spot" % ("killed" if killed else "retired"))
		_clear_sacks()


## A camp order over while the hero carries a load: she goes on as a gatherer
## with that load does, and is paid when she gets home, once.
func _test_load_after_camp(out: Vector2i) -> void:
	var v := game.player_village
	var hero := game.hero
	var job: GatherJob = hero.jobs[Hero.Mode.GATHER]
	var per_corpse := v.corpse_yield("corpse_gold", EnemyData.find(&"goblin").scaled_collect().gold)
	game.corpses.clear_wave(99)

	# Nothing left to collect: home.
	_gather_with({"gold": 40}, out)
	job.carried_fallen = 0
	var gold := game.economy.amount("gold")
	await end_camp_order(order_camp())
	check(
			hero.camp_target == null and job.state == GatherJob.State.RETURNING,
			"the camp done and nothing left to collect: she carries her load home (%s)" % hero.status())
	await require_until(func() -> bool: return hero.at_home, 60.0)
	check(
			not job.has_load() and game.economy.amount("gold") == gold + 40 + 7 + per_corpse,
			"and is paid as she gets there (+%d gold)" % (game.economy.amount("gold") - gold))
	await wait(3.0)
	check(game.economy.amount("gold") == gold + 40 + 7 + per_corpse, "only once")

	# Room for more and a safe corpse near by: that one first.
	var corpse := game.corpses.spawn(&"goblin", 1, Vector2(reachable_near(out + Vector2i(1, 0))))
	_gather_with({}, out)
	job.carried_fallen = 0
	gold = game.economy.amount("gold")
	await end_camp_order(order_camp())
	check(job.target == corpse and corpse.claimed_by == hero, "with room for more she goes for the next corpse")
	await require_until(func() -> bool: return hero.at_home, 60.0)
	check(
			not job.has_load() and game.economy.amount("gold") == gold + 7 + 2 * per_corpse,
			"and brings both home (+%d gold)" % (game.economy.amount("gold") - gold))

	# The fallen go to the graveyard before the rest goes home.
	var graveyard := game.construction.place("graveyard", find_spot("graveyard", out)) as Graveyard
	check(graveyard != null, "(a graveyard)")
	if graveyard == null:
		return
	game.construction.complete(graveyard)
	_gather_with({"gold": 40}, out)
	gold = game.economy.amount("gold")
	await end_camp_order(order_camp())
	check(job.state == GatherJob.State.TO_GRAVE, "with one of the fallen she heads for the graveyard first")
	await require_until(func() -> bool: return hero.at_home, 90.0)
	check(
			graveyard.buried == 1 and not job.has_load()
			and game.economy.amount("gold") == gold + 40 + 7 + per_corpse,
			"buries it there, then is paid at home (+%d gold)" % (game.economy.amount("gold") - gold))
	game.world.remove_building(graveyard)


## The hero gathering, out at `at` with `loot`, a corpse, one of the fallen
## and stolen gold.
func _gather_with(loot: Dictionary, at: Vector2i) -> void:
	var hero := game.hero
	hero.set_mode(Hero.Mode.GATHER)
	hero.at_home = false
	hero.set_grid_pos(Vector2(at))
	var job: GatherJob = hero.jobs[Hero.Mode.GATHER]
	job.loot = loot.duplicate(true)
	job.carried.assign(["goblin"])
	job.carried_fallen = 1
	job.carried_gold = 7


## The dropped-loot sacks on the map.
func _sacks() -> Array[Treasure]:
	var out: Array[Treasure] = []
	for o in game.world.map_objects:
		if o is Treasure and o.data.get("sack", false):
			out.append(o)
	return out


func _clear_sacks() -> void:
	for s in _sacks():
		game.world.remove_map_object(s)


# --- tear-down ---------------------------------------------------------------------------------

## Earlier tests kill villagers: makes sure one of `role` is there (a hut
## freed from a gatherer or explorer if need be).
## The walkable tile nearest `at` that the village can walk to (a fixed offset
## from the centre may land in a clearing the woods close in).
func reachable_near(at: Vector2i) -> Vector2i:
	var center := game.player_village.center
	var best := game.world.pathing.nearest_walkable(at)
	var best_d := INF
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_squared_to(Vector2(at))
			if d < best_d and game.map.village_at(t) < 0 and game.world.pathing.is_walkable(t) and game.world.pathing.can_reach(center, t):
				best = t
				best_d = d
	return best


func ensure_role(role: String) -> void:
	if game.population.count(role) > 0:
		return
	game.economy.add("food", 100)
	while game.population.free_homes().is_empty():
		var spare := game.population.civilians.filter(func(c: Civilian) -> bool: return c.role in ["gatherer", "explorer", "miner"])
		game.population.kill(spare.back() if not spare.is_empty() else game.population.civilians.back())
	game.population.recruit(role)


func built(kind: String) -> Building:
	game.economy.add("materials", 300)
	game.economy.add("gold", 300)
	var b := game.construction.place(kind, open_spot(kind, game.player_village.center + Vector2i(6, 6)))
	game.construction.queue.erase(b)
	b.progress = b.build_time
	game.construction.complete(b)
	return b


func _test_teardown() -> void:
	var v := game.player_village
	await clear_enemies()
	ensure_role("builder")
	# A manned tower: the unit leaves at once, a builder takes it down, 33 % back.
	var tower := built("watchtower") as Tower
	var u := game.army.recruit("archer")
	game.army.station(u, tower)
	await require_until(func() -> bool: return u.state == MilitaryUnit.State.STATIONED, 60.0)
	var d := game.building_info(tower)
	var acts: Array = d["actions"]
	check(not acts.is_empty() and str(acts.back()["label"]).begins_with("Tear down"), "a finished building's panel ends with \"Tear down\" (%s)" % IconTokens.plain_text(str(acts.back()["label"])))
	var mats := game.economy.amount("materials")
	check(game.command("tear_down", {"building": tower.nid})["ok"] and tower.tearing_down, "Tear down marks it, no questions asked")
	check(u.state != MilitaryUnit.State.STATIONED and tower.garrison == null and not tower.can_garrison(), "its unit leaves at once, and nobody can be stationed there")
	check(game.construction.queue.has(tower) and tower.has_work(), "it's a job for the builders now")
	var info_d := game.building_info(tower)
	check((info_d["actions"] as Array).any(func(x: Dictionary) -> bool: return x["label"] == "Stop tear-down"), "its panel offers \"Stop tear-down\"")
	var home := await wait_until(func() -> bool: return u.state == MilitaryUnit.State.RESERVE, 60.0)
	check(home, "the unit walks back into the reserve")
	var want := floori(BuildingData.find(&"watchtower").cost.materials * Config.TEARDOWN_REFUND)
	var gone := await wait_until(when_gone(tower, func(x: Object) -> bool: return (x as Node).is_queued_for_deletion()), 90.0)
	await frames(2)
	if not gone:
		print("    (builders %d, tower builder %s, %.0f%%, queue %s)" % [game.population.count("builder"), tower.builder, 100 * tower.work_fraction(), game.construction.queue.map(func(x: Building) -> String: return x.label())])
	check(gone and game.economy.amount("materials") >= mats + want and logs.any(func(l: String) -> bool: return "torn down: +%d materials" % want in l), "a builder tears it down: +%d materials (33 %%), logged" % want)
	# A barracks, upgraded once: the upgrade counts; a pending upgrade is refunded; stoppable.
	var b := built("barracks") as Barracks
	b.level = 2
	b.hp = b.max_hp()
	b.fit_slots()
	var spent: int = BuildingData.find(&"barracks").cost.materials + BuildingData.find(&"barracks").at_level(2).cost.materials
	check(b.teardown_refund() == floori(spent * Config.TEARDOWN_REFUND), "paid upgrades count towards the refund (%d)" % b.teardown_refund())
	game.construction.order_upgrade(b)
	var before := game.economy.amount("materials")
	game.command("tear_down", {"building": b.nid})
	check(not b.upgrading and game.economy.amount("materials") == before + BuildingData.find(&"barracks").at_level(3).cost.materials, "a pending upgrade is called off and refunded")
	check(game.command("stop_tear_down", {"building": b.nid})["ok"] and not b.tearing_down and b.working() and not game.construction.queue.has(b), "Stop tear-down: it works again as before")
	# A farm: its farmer is freed (or moves to another vacant farm); huts can't go.
	ensure_role("farmer")
	var f := built("farm") as Farm
	game.population.unassign_farmer(f)
	if farm.worker == null:
		game.population.assign_farmer(farm)
	var worker: Civilian = farm.worker
	game.command("tear_down", {"building": farm.nid})
	if not (worker != null and farm.worker == null and worker.workplace() == f):
		print("    (worker %s, farm.worker %s, now at %s, f %s, farms %s)" % [worker.label() if worker else "none", farm.worker, worker.workplace().label() if worker and worker.workplace() else "-", f.label(), game.world.buildings.filter(func(x: Building) -> bool: return x is Farm).map(func(x: Building) -> String: return "%s:%s" % [x.label(), x.worker != null])])
	check(worker != null and farm.worker == null and worker.workplace() == f, "a farm's farmer is freed at once and moves to a vacant farm")
	game.population.unassign_farmer(f)
	game.command("stop_tear_down", {"building": farm.nid})
	check(farm.worker == worker, "spared, a free farmer takes it up again")
	var hut: Building = v.intact_huts()[0]
	check(not game.command("tear_down", {"building": hut.nid})["ok"] and not hut.can_tear_down(), "village huts can't be torn down")
	var wall: Building = game.world.buildings.filter(func(x: Building) -> bool: return x.kind == "wall_tower")[0]
	check(not wall.can_tear_down(), "nor the wall towers")
	# Barracks range on the map, like a tower's.
	game.select(b)
	check(is_equal_approx(game.world.overlay._range, b.activation_range()) and game.world.overlay._range_center == b.act_center(), "a selected barracks shows its range (%.1f)" % b.activation_range())
	game.deselect()


## A spot for `kind` near `near` with open ground all round it (trees may
## come right up to the walls, which would box a tower in).
func open_spot(kind: String, near: Vector2i) -> Vector2i:
	var size: int = BuildingData.find(StringName(kind)).size
	var best := find_spot(kind, near)
	var best_d := INF
	for dy in range(-10, 11):
		for dx in range(-10, 11):
			var t := near + Vector2i(dx, dy)
			if game.construction.placement_error(kind, t) != "" or game.map.in_village(t):
				continue
			var foot := Building.footprint(t, size)
			var open := true
			for f in foot:
				for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
					var n: Vector2i = f + d
					if not foot.has(n) and (not game.world.pathing.is_walkable(n) or game.map.in_village(n) or game.map.building_at(n) != null):
						open = false
			var dist := Vector2(dx, dy).length()
			if open and dist < best_d and game.world.pathing.can_reach(game.player_village.center, t + Vector2i(size / 2 + 1, 0)):
				best_d = dist
				best = t
	return best


# --- a tower boxed in by trees -------------------------------------------------------------------

## The free tile next to a tower nearest the village can be a pocket cut off
## by trees; units must use a tile they can actually reach.
func _test_boxed_in_tower() -> void:
	var v := game.player_village
	await clear_enemies()
	var tower := built("watchtower") as Tower
	var t := tower.tile
	var toward := Vector2i((Vector2(v.center) - Vector2(t)).sign())  # the corner facing the village
	if toward.x == 0:
		toward.x = 1
	if toward.y == 0:
		toward.y = 1
	var pocket := t + toward
	var trees: Array[Vector2i] = []
	for d in [Vector2i(toward.x, 0), Vector2i(0, toward.y), toward * 2, Vector2i(toward.x * 2, toward.y), Vector2i(toward.x, toward.y * 2), Vector2i(toward.x * 2, 0), Vector2i(0, toward.y * 2)]:
		trees.append(t + d)
	var old := _keep_tiles(trees + [pocket])
	for tt in trees:
		_set_wooded(tt, true)
	_set_wooded(pocket, false)
	var reach := game.world.pathing.find_path(v.center, tower.work_tile())
	var u := game.army.recruit("archer")
	var err := game.army.station_error(u, tower)
	check(err == "" and not reach.is_empty() and tower.work_tile() != pocket, "a tower whose nearest free side is cut off by trees can still be manned (%s)" % err)
	# Placing: a tower that nobody could reach once it's built is refused.
	var spot := find_spot("watchtower", v.center + Vector2i(-7, 6))
	var ring_tiles: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx != 0 or dy != 0:
				ring_tiles.append(spot + Vector2i(dx, dy))
	var ring := _keep_tiles(ring_tiles)
	for n in ring_tiles:
		_set_wooded(n, true)
	var why := game.construction.placement_error("watchtower", spot)
	check(why.begins_with("Nobody could get to it"), "a tower ringed by trees can't be placed (%s)" % why)
	_restore_tiles(ring)
	check(game.construction.placement_error("watchtower", spot) == "", "with a way next to it, it can")
	_restore_tiles(old)
	game.army.units.erase(u)


# --- fog: every unit explores a little; explorers look into forest --------------------------------

func unexplore(tiles: Array[Vector2i]) -> void:
	var vid := game.player_village.id
	for t in tiles:
		game.fog.explored_of[vid][game.map.index(t)] = 0
		game.map.explored[game.map.index(t)] = 0


func around(c: Vector2i, r: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := int(ceil(r))
	for dy in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var t := c + Vector2i(dx, dy)
			if game.map.in_bounds(t) and Vector2(dx, dy).length() <= r:
				out.append(t)
	return out


## Buildings only watch; a manned tower explores all it watches, a light stone
## what it lights, a manned barracks its turn-out area (not watching it).
func _test_building_fog() -> void:
	var v := game.player_village
	var vid := v.id
	v.economy.add("gold", 200.0)
	var tower := built("watchtower") as Tower
	var grounds := built("training")  # (no worker walks out from it, unlike a camp)
	var stone := built("lightstone")
	var barracks := built("barracks") as Barracks
	barracks.level = barracks.max_level()  # (its turn-out area reaches past its building sight)
	barracks.refresh()
	check(tower.explore_radius() == 0.0 and grounds.explore_radius() == 0.0 and barracks.explore_radius() == 0.0, "an empty tower, the training grounds and an empty barracks explore nothing (they only watch)")
	var a := game.army.recruit("archer")
	var s := game.army.recruit("shield_bearer")
	check(a != null and s != null, "(an archer and a shield bearer recruited)")
	game.army.station(a, tower)
	game.army.station(s, barracks)
	await require_until(func() -> bool: return tower.garrison == a and barracks.slots[0] == s, 60.0)
	await require_until(func() -> bool: return a.walker == null and s.walker == null, 10.0)
	var tpatch := around(tower.tile, tower.sight_radius())
	var bpatch: Array[Vector2i] = []
	bpatch.assign(around(barracks.tile, barracks.activation_range() + 1.0).filter(func(t: Vector2i) -> bool: return Vector2(t).distance_to(barracks.act_center()) <= barracks.activation_range()))
	var spatch := around(stone.tile, stone.building_data().sight)
	unexplore(tpatch)
	unexplore(bpatch)
	unexplore(spatch)
	await wait(0.6)
	var known := func(t: Vector2i) -> bool: return game.fog.is_explored_by(vid, t)
	check(tower.sight_radius() > Config.BUILDING_SIGHT and tpatch.all(known), "a manned tower explores all it watches (%.1f tiles)" % tower.sight_radius())
	check(spatch.all(known), "a light stone explores what it lights")
	check(bpatch.all(known), "a manned barracks explores its turn-out area")
	var far := bpatch.filter(func(t: Vector2i) -> bool: return Vector2(t).distance_to(barracks.sight_center()) > barracks.sight_radius() + 0.5)
	var bad := far.filter(func(t: Vector2i) -> bool: return game.fog.is_watched_by(vid, t) and not _watched_by_other(t, barracks))
	check(not far.is_empty() and bad.is_empty(), "it doesn't watch that area beyond its own building sight (%d of %d tiles watched)" % [bad.size(), far.size()])
	game.army.eject(tower)
	game.army.eject(barracks)
	await require_until(func() -> bool: return a.state == MilitaryUnit.State.RESERVE and s.state == MilitaryUnit.State.RESERVE, 60.0)
	for b: Building in [tower, grounds, stone, barracks]:
		game.world.remove_building(b)
	await frames(2)
	game.army.units.erase(a)
	game.army.units.erase(s)


## Whether an observer other than `but` watches tile `t`.
func _watched_by_other(t: Vector2i, but: Node) -> bool:
	for node in get_tree().get_nodes_in_group(Groups.OBSERVERS):
		if node != but and FogLayer.observer_village(node) == game.player_village.id and node.sight_radius() > 0.0 and Vector2(t).distance_to(node.sight_center()) <= node.sight_radius():
			return true
	return false


func _test_fog() -> void:
	var v := game.player_village
	var vid := v.id
	await clear_enemies()
	# The hero building (not exploring) uncovers the fog around her, and learns.
	game.fog.disabled = false  # (this bot plays without fog)
	var hero := game.hero
	_bench_hero(false)
	hero.set_mode(Hero.Mode.BUILD)
	await frames(2)
	hero.set_process(false)  # (stands still where we put her)
	var spot := reachable_near(v.center + Vector2i(9, -3))
	hero.at_home = false
	hero.visible = true
	hero.set_grid_pos(Vector2(spot))
	var patch := around(spot, 1.5)
	unexplore(patch)
	var xp0 := hero.xp
	await wait(0.6)
	check(patch.all(func(t: Vector2i) -> bool: return game.fog.is_explored_by(vid, t)) and hero.xp > xp0, "the hero in Build mode uncovers the fog around her and earns XP (+%d)" % (hero.xp - xp0))
	hero.set_process(true)
	hero.set_mode(Hero.Mode.REST)
	_bench_hero(true)
	# So does a villager at work (no XP: only the hero learns).
	ensure_role("gatherer")
	var ga: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "gatherer")[0]
	ga.set_process(false)
	ga.at_home = false
	ga.visible = true
	var spot2 := reachable_near(v.center + Vector2i(-9, 4))
	ga.set_grid_pos(Vector2(spot2))
	var patch2 := around(spot2, 1.5)
	unexplore(patch2)
	await wait(0.6)
	check(patch2.all(func(t: Vector2i) -> bool: return game.fog.is_explored_by(vid, t)), "a villager outside uncovers the fog around it too")
	ga.set_process(true)
	ga.arrive_home()
	await _test_building_fog()
	game.fog.disabled = true
	# Unexplored forest next to open land: the explorer goes to its edge and looks in.
	game.fog.reveal_all()
	var edge := Vector2i(-1, -1)
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			if edge == Vector2i(-1, -1) and game.map.has_blocking_tree(t) and Vector2(t).distance_to(Vector2(v.center)) < 20.0:
				for nb in [t + Vector2i(1, 0), t + Vector2i(-1, 0), t + Vector2i(0, 1), t + Vector2i(0, -1)]:
					if game.world.pathing.is_walkable(nb) and game.world.pathing.can_reach(v.center, nb):
						edge = t
	var woods: Array[Vector2i] = around(edge, 1.5).filter(game.map.has_blocking_tree)
	unexplore(woods)
	ensure_role("explorer")
	var ex: Explorer = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "explorer")[0]
	var goal := ex.job.choose_target(v.center)
	var sees := woods.any(func(t: Vector2i) -> bool: return Vector2(t).distance_to(Vector2(ex.job.stand)) <= ex.job.reveal)
	check(goal != Vector2i(-1, -1) and game.world.pathing.is_walkable(ex.job.stand) and sees, "fog over forest by open land is a target: the explorer goes where it sees into it (%s)" % ex.job.stand)
	var seen := await wait_until(func() -> bool: return woods.all(func(t: Vector2i) -> bool: return game.fog.is_explored_by(vid, t)), 90.0)
	check(seen, "and uncovers it from there")
	# Land cleared of trees: walkable, reachable and explored like any other.
	var wall: Array[Vector2i] = []
	var base := reachable_near(v.center + Vector2i(0, 10))
	for dx in range(-6, 7):
		wall.append(base + Vector2i(dx, 2))
	var beyond := base + Vector2i(0, 4)
	var keep := _keep_tiles(wall + [beyond])
	for t in wall:
		_set_wooded(t, true)
	_set_wooded(beyond, false)
	var blocked := game.world.pathing.find_path(base, beyond).size()
	for t in wall.slice(5, 8):
		game.world.remove_tree(t)
	var cut: Array[Vector2i] = wall.slice(5, 8)
	var path := game.world.pathing.find_path(base, beyond)
	var through := false
	for p in path:
		through = through or cut.has(Vector2i(p))
	check(game.world.pathing.can_reach(base, wall[6]) and not path.is_empty() and (through or blocked > 0), "paths lead through a cut forest (%d steps)" % path.size())
	unexplore(cut)
	var goal2 := ex.job.choose_target(base)
	check(goal2 != Vector2i(-1, -1) and cut.any(func(t: Vector2i) -> bool: return Vector2(t).distance_to(Vector2(ex.job.stand)) <= ex.job.reveal), "unexplored cleared land is a target too: the explorer goes where it sees it (%s)" % ex.job.stand)
	_restore_tiles(keep)


# --- inside the walls is safe ----------------------------------------------------------------

func _test_safe_walls() -> void:
	var v := game.player_village
	await clear_enemies()
	ensure_role("builder")
	var hut: Hut = null
	for h in v.intact_huts():
		if hut == null and not is_instance_valid((h as Hut).resident):
			hut = h
	if hut == null:
		hut = v.intact_huts()[0]
	hut.destroy("test")
	# A goblin right outside the nearest gate, rooted there.
	var gate: Vector2i = v.gates[0]
	for g in v.gates:
		if Vector2(g).distance_to(Vector2(hut.tile)) < Vector2(gate).distance_to(Vector2(hut.tile)):
			gate = g
	var out := gate + (gate - v.center).sign()
	var gob := spawn("goblin", Vector2(game.world.pathing.nearest_walkable(out)), 50.0)
	gob.speed = 0.0
	check(Vector2(hut.tile).distance_to(gob.grid_pos) < Config.EVADE_RADIUS, "(a goblin %.1f tiles from the ruined hut, outside the gate)" % Vector2(hut.tile).distance_to(gob.grid_pos))
	var b: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "builder")[0]
	var fled := false
	game.economy.add("materials", 100)
	game.construction.order_rebuild(hut)
	var built := false
	var t := 0.0
	while t < 60.0 and not built:
		await get_tree().process_frame
		t += get_process_delta_time()
		fled = fled or b.evading
		built = hut.is_intact()
	check(built and not fled, "a builder rebuilds a hut inside the walls with a goblin at the gate, and doesn't flee")
	# Inside the walls nobody can be hurt.
	b.set_process(false)
	b.at_home = false
	b.visible = true
	b.set_grid_pos(Vector2(hut.tile))
	var hp0 := b.hp
	b.take_damage(5.0, gob)
	check(b.inside_walls() and not b.is_exposed() and b.hp == hp0, "inside the walls a villager can't be hurt")
	b.set_grid_pos(Vector2(game.world.pathing.nearest_walkable(out + (gate - v.center).sign() * 2)))
	check(not b.inside_walls() and b.is_exposed(), "outside it can")
	b.set_process(true)
	b.arrive_home()
	await clear_enemies()


# --- rats move on from empty farms -----------------------------------------------------------------

func _test_rats_give_up() -> void:
	await clear_enemies()
	# No barracks turning out for the rats.
	for u in game.army.stationed():
		game.army.unstation(u)
	# The freed units walk home past the farms first: a rat goes for a unit or
	# a villager passing within its bite range and then never gets to the farm
	# in time. Wait for the walkers, then keep every villager home and still.
	check(await wait_until(func() -> bool: return game.army.walking().is_empty(), 30.0), "(the freed units are home: %d still walking)" % game.army.walking().size())
	var parked: Array[Civilian] = []
	for c in game.population.civilians:
		if not c.dead and not (c is Hero):
			c.set_process(false)
			c.arrive_home()
			parked.append(c)
	var farms: Array = game.world.buildings.filter(func(x: Building) -> bool: return x is Farm and x.working())
	var decoy: Farm = farms[0]
	# A bare farm (nothing stored, nobody working it): rats don't stay.
	game.population.unassign_farmer(decoy)
	decoy.stored = 0.0
	decoy.since_gain = 100.0
	var road := game.world.pathing.nearest_road(decoy.tile)
	var r := spawn("rat", Vector2(road))
	# Larder.rats is keyed by instance id (a rat may be freed).
	var rid := r.get_instance_id()
	var came := await wait_until(func() -> bool: return decoy.rats.has(rid), 20.0)
	var t0 := 0.0
	var left := false
	# Whom it chased meanwhile, if anyone: a failure then names its cause.
	var chased: Array[String] = []
	while t0 < 12.0 and not left:
		await get_tree().process_frame
		t0 += get_process_delta_time()
		left = not is_instance_valid(r) or r.dead or (r.behavior as RatBehavior).ignores(decoy)
		_note_chase(r, chased)
	check(came and left and t0 < 10.0, "a rat on an empty, barren farm gives it up within seconds (%.1f s; chased: %s)" % [t0, _names(chased)])
	var back := false
	for k in 120:
		await get_tree().process_frame
		back = back or decoy.rats.has(rid)
		_note_chase(r, chased)
	check(not back, "and never goes back to it (chased: %s)" % _names(chased))
	# The farms it gave up on are kept by instance id, the torn-down ones dropped.
	var rb := RatBehavior.new()
	var stale := Node.new()
	var stale_id := stale.get_instance_id()
	stale.free()
	rb.ignored[stale_id] = true
	rb.ignore(decoy)
	check(rb.ignores(decoy) and rb.ignored.size() == 1, "a rat forgets the farms it gave up on once they are gone (%d kept)" % rb.ignored.size())
	await clear_enemies()
	# A stocked farm: eaten empty first; 15 s after its last growth they move on, before 30 s.
	decoy.stored = 2.0
	decoy.since_gain = 0.0
	var pack: Array = []  # (untyped: rats that moved on and left are freed)
	var pack_ids: Array[int] = []
	for k in 3:
		var e := spawn("rat", Vector2(road) + Vector2(0.3 * k, 0.0))
		pack.append(e)
		pack_ids.append(e.get_instance_id())
	await require_until(func() -> bool: return pack_ids.all(func(id: int) -> bool: return decoy.rats.has(id)), 20.0)
	check(decoy.barren(0.0) == false, "(it has food at first: %.1f stored, worked by %s)" % [decoy.stored, decoy.worker.label() if is_instance_valid(decoy.worker) else "nobody"])
	var t := 0.0
	var gone := false
	var gave_up := {}  # rat -> how long the farm had grown nothing when it gave up
	while t < 40.0 and not gone:
		await get_tree().process_frame
		t += get_process_delta_time()
		gone = true
		for x in pack:
			if is_instance_valid(x) and not x.dead:
				if (x.behavior as RatBehavior).ignores(decoy):
					if not gave_up.has(x):
						gave_up[x] = decoy.since_gain
				else:
					gone = false
	var earliest: float = gave_up.values().min() if not gave_up.is_empty() else -1.0
	check(gone and not gave_up.is_empty() and decoy.stored <= 0.001 and earliest >= (EnemyData.find(&"rat") as RatData).give_up_after - 0.05 and t < (EnemyData.find(&"rat") as RatData).vanish_after, "they eat it empty, then move on once it grew nothing for %.0f s (first at %.1f s, all within %.0f s of arriving: before vanishing at %.0f s)" % [(EnemyData.find(&"rat") as RatData).give_up_after, earliest, t, (EnemyData.find(&"rat") as RatData).vanish_after])
	await clear_enemies()
	for c in parked:
		if is_instance_valid(c):
			c.set_process(true)


## Adds whom rat `r` is chasing now (if anyone, not yet listed) to `chased`.
func _note_chase(r: Variant, chased: Array[String]) -> void:
	if not is_instance_valid(r) or r.dead:
		return
	var rb := (r as Enemy).behavior as RatBehavior
	if rb.state == RatBehavior.State.CHASE and is_instance_valid(rb.foe):
		var who := game.who(rb.foe)
		if not chased.has(who):
			chased.append(who)


func _names(list: Array[String]) -> String:
	return ", ".join(list) if not list.is_empty() else "nobody"


## Test setup: tile `t` wooded (a grown tree of the first species that grows
## on its ground) or `on` false open land, written into the layers (what the
## game reads), its pathing following. The old fields are left as they are, so
## nothing in a test using it may make the layers again from them.
func _set_wooded(t: Vector2i, on: bool) -> void:
	var m := game.map
	var k := m.index(t)
	m.levels[k] = MapData.LEVEL_OFFSET
	m.roads[k] = 0
	m.fluids[k] = MapData.EMPTY
	m.structures[k] = MapData.EMPTY
	m.decorations[k] = MapData.EMPTY
	m.plants[k] = MapData.EMPTY
	m.plant_stages[k] = MapData.EMPTY
	m.plant_variants[k] = 0
	if on:
		var ground := StringName(GroundData.id_at(m.grounds[k]))
		var species := PlantData.ids().filter(func(id: StringName) -> bool: return PlantData.find(id).is_tree and PlantData.find(id).grows_on(ground))
		if not species.is_empty():
			m.plants[k] = PlantData.index_of(species[0])
			m.plant_stages[k] = PlantData.stage_index(&"grown")
	m.derive_crossings()
	if on and not m.has_blocking_tree(t):
		check(false, "set-up: a tree planted on %s stands (a species grows on its ground)" % str(t))
	game.world.pathing.set_solid(t, false)


## Every layer's byte on `tiles` (tests/map_layer_rules.gd), to put back with
## _restore_tiles.
func _keep_tiles(tiles: Array) -> Dictionary:
	var out := {}
	for t: Vector2i in tiles:
		out[t] = LayerRules.layers_of(game.map).map(func(layer: PackedByteArray) -> int: return layer[game.map.index(t)])
	return out


## Puts back what _keep_tiles kept, its pathing following.
func _restore_tiles(kept: Dictionary) -> void:
	for t: Vector2i in kept:
		for i in LayerRules.LAYER_NAMES.size():
			var layer: PackedByteArray = game.map.get(LayerRules.LAYER_NAMES[i])
			layer[game.map.index(t)] = kept[t][i]
			game.map.set(LayerRules.LAYER_NAMES[i], layer)
	# (_set_wooded's derive_crossings may have changed other tiles of a road run)
	game.map.derive_crossings()
	for t: Vector2i in kept:
		game.world.pathing.set_solid(t, false)
