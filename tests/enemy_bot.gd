extends "res://tests/bot_base.gd"
## Headless test of the thief, the gargoyle, the necromancer, the vampire,
## the monster lairs, slimes, the spider mother, the wrathwood, vultures,
## wolves and riders, ghosts, poison, the snake, ghouls, what co-op clients
## get of an enemy's state, camp guards of kinds with a behaviour of their
## own, and the balancing bot's movement trace naming enemies. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/enemy_bot.tscn
## Exits 0 when every check passes.

const SEED := 778
## Where _test_move_trace writes its trace (removed after).
const MOVE_TRACE := "user://enemy_bot_moves.jsonl"
## The group of the enemies _client_copy makes.
const CLIENT_COPIES := &"client_copies"

var logs: Array[String] = []
## Levels of the "raised from the dead" log lines.
var raise_levels: Array[int] = []


func _run() -> void:
	_test_config()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEED
	game.disable_fog = true
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true
	await frames(3)
	# Only _test_wrathwood wakes trees
	game.wrathwoods.allowed = false
	game.waves.countdown = 99999.0
	game.waves.hold = true
	game.player_village.events.logged.connect(func(l: int, text: String) -> void:
		logs.append(text)
		if "raised" in text:
			raise_levels.append(l))
	Engine.time_scale = 6.0
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	_bench_hero(true)
	await _test_kill_xp()
	await _test_move_trace()
	await _test_thief()
	await _test_unpaid_kills()
	await _test_gargoyle()
	await _test_necromancer()
	await _test_fog_corpses()
	await _test_vampire()
	await _test_lairs()
	await _test_slimes()
	await _test_spiders()
	await _test_wrathwood()
	await _test_vultures()
	await _test_riders()
	await _test_ghosts()
	await _test_no_village_logs()
	await _test_poison()
	await _test_snake()
	await _test_ghouls()
	await _test_effect_dice()
	await _test_replication()
	await _test_camp_guards()
	await _test_attack_rate()
	_test_path_changes()
	finish()


## An enemy of `kind` at `at`. `walk`: it walks the roads from there to the
## village; else it stands still.
func spawn(kind: String, at: Vector2, hp_scale: float = 1.0, walk: bool = false) -> Enemy:
	game.waves._spawn({
		"kind": kind,
		"spawn": game.map.edge_spawns[0],
		"hp_scale": hp_scale,
		"village": game.player_village,
	})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(at)
	if walk:
		var road := game.world.pathing.nearest_road(Vector2i(at.round()))
		var route := game.world.pathing.enemy_route(road, RandomNumberGenerator.new(), -1)
		var pts := PackedVector2Array([at])
		for t in route:
			pts.append(Vector2(t))
		e.follow(pts)
	else:
		e.speed = 0.0
		e.follow(PackedVector2Array([at, at + Vector2(0.001, 0)]))
	return e


## An enemy strikes as often as its cooldown says at any game speed and frame
## rate (docs/military-design.md §6b).
func _test_attack_rate() -> void:
	var h := game.hero
	h.add_to_group(Groups.MELEE_DEFENDERS)
	h.hp = 1e6
	var gob := _still("goblin", h.grid_pos + Vector2(0.4, 0.0))
	var strikes := func(step: float) -> bool:
		var before := h.hp
		gob.behavior.tick(gob, step)
		return h.hp < before
	var cooldown := gob.data().attack_cooldown
	for s in FRAME_STEPS:
		var every := mean_interval(strikes, s)
		check(
			absf(every / cooldown - 1.0) < 0.01,
			"frames of %.3f s: a goblin's blow every %.4f s (cooldown %.2f)" % [s, every, cooldown],
		)
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.hp = h.max_hp()
	kill(gob)
	await clear_corpses()


## The hero's blow that kills an enemy earns HeroData xp_kill on top of its xp_hit.
func _test_kill_xp() -> void:
	var hero := game.hero
	var per_hit := int(HeroData.instance().xp_hit)
	var bonus := int(HeroData.instance().xp_kill)
	check(bonus == 10, "the kill bonus is 10 XP")
	var g := spawn("goblin", Vector2(game.player_village.center) + Vector2(1, 0), 1000.0)
	var hp0 := hero.hp
	hero.hp = hero.max_hp()
	var xp0: float = hero.xp
	hero._strike(g)
	check(not g.dead and hero.xp - xp0 == per_hit, "a hit that doesn't kill: %d XP (+%d)" % [per_hit, hero.xp - xp0])
	g.hp = 0.1
	xp0 = hero.xp
	hero._strike(g)
	check(
		g.dead and hero.xp - xp0 == per_hit + bonus,
		"the last hit: %d + %d XP (+%d)" % [per_hit, bonus, hero.xp - xp0],
	)
	# Badly hurt, a fight pays more: x1 at HeroData low_hp_xp_below, the top factor at 0 HP.
	var below := HeroData.instance().low_hp_xp_below
	var top := HeroData.instance().low_hp_xp_top
	hero.hp = hero.max_hp() * below
	check(is_equal_approx(hero.combat_xp_factor(), 1.0), "at %d %% HP a fight's XP is as usual" % roundi(below * 100.0))
	hero.hp = hero.max_hp() * below * 0.5
	var mid := (1.0 + top) * 0.5
	check(
		is_equal_approx(hero.combat_xp_factor(), mid),
		"halfway down from there: x%.2f (x%.2f)" % [mid, hero.combat_xp_factor()],
	)
	var g2 := spawn("goblin", Vector2(game.player_village.center) + Vector2(1, 0), 1000.0)
	xp0 = hero.xp
	hero._strike(g2)
	check(
		not g2.dead and is_equal_approx(hero.xp - xp0, per_hit * mid),
		"a hit while hurt: %.2f XP (+%.2f)" % [per_hit * mid, hero.xp - xp0],
	)
	hero.hp = hero.max_hp() * 0.001
	check(hero.combat_xp_factor() > top - 0.01 and hero.combat_xp_factor() <= top, "near death: about x%.1f" % top)
	kill(g2)
	hero.hp = hp0
	await frames(2)


## The movement trace (BalanceMoveTrace) names each enemy by its number,
## also on the line of the road it is given while it is made (Enemy.setup,
## before Waves._add numbers it).
func _test_move_trace() -> void:
	var trace := BalanceMoveTrace.new()
	add_child(trace)
	check(trace.setup(game, MOVE_TRACE, {}), "the movement trace opens its file")
	var at := Vector2(game.player_village.center) + Vector2(1, 0)
	var a := spawn("goblin", at, 1000.0)
	var b := spawn("goblin", at, 1000.0)
	# Two paths before it is (back) on the map: both lines are written once it is.
	var parent := b.get_parent()
	parent.remove_child(b)
	b.follow(PackedVector2Array([at + Vector2(1, 0)]))
	b.follow(PackedVector2Array([at + Vector2(2, 0)]))
	parent.add_child(b)
	trace.finish()
	trace.queue_free()
	var labels := {}
	var b_moves := 0
	var f := FileAccess.open(MOVE_TRACE, FileAccess.READ)
	while f != null and not f.eof_reached():
		var line := f.get_line()
		var d: Variant = JSON.parse_string(line) if line != "" else null
		if d is Dictionary and str(d.get("k", "")).begins_with("Enemy/"):
			labels[str(d["k"])] = true
			if d["k"] == "Enemy/goblin#%d" % b.uid and d.get("e") == "move":
				b_moves += 1
	f = null
	DirAccess.remove_absolute(MOVE_TRACE)
	check(a.uid > 0 and a.uid != b.uid, "two enemies get their own numbers (%d, %d)" % [a.uid, b.uid])
	check(
		labels.has("Enemy/goblin#%d" % a.uid) and labels.has("Enemy/goblin#%d" % b.uid),
		"the trace names both by number (%s)" % str(labels.keys()),
	)
	check(b_moves >= 3, "paths given off the map are all traced once it is back (%d move lines)" % b_moves)
	check(
		not labels.keys().any(func(k: String) -> bool: return k.ends_with("#0")),
		"no enemy in the trace is #0 (%s)" % str(labels.keys()),
	)
	kill(a)
	kill(b)
	await frames(2)


## What holy damage does to the unholy on top of their resist: a Sun disc the
## village may have picked up during the run (Relics "sun_holy", map-wide).
func sun_holy() -> float:
	return 1.0 + Relics.map_bonus(game, "sun_holy")


func clear_corpses() -> void:
	for c in game.corpses.corpses.duplicate():
		game.corpses.remove(c)
	await frames(2)


func ensure_role(role: String) -> Civilian:
	for c in game.population.civilians:
		if c.role == role:
			return c
	game.economy.add("food", 100)
	while game.population.free_homes().is_empty():
		var spare := game.population.civilians.filter(func(c: Civilian) -> bool: return c.role in ["explorer", "miner"])
		game.population.kill(spare.back() if not spare.is_empty() else game.population.civilians.back())
	return game.population.recruit(role)


## A road tile about `steps` road tiles out from a gate.
func road_out(steps: int) -> Vector2i:
	var v := game.player_village
	var gate: Vector2i = v.gates[0]
	var t := gate
	var seen := {gate: true}
	for i in steps:
		var nxt := t
		for n in MapData.neighbors4(t):
			if game.map.is_road(n) and not seen.has(n) and not game.map.in_village(n):
				nxt = n
				break
		if nxt == t:
			break
		seen[nxt] = true
		t = nxt
	return t


# --- config --------------------------------------------------------------------------------------

func _test_config() -> void:
	var thief := EnemyData.find(&"thief")
	var goblin := EnemyData.find(&"goblin")
	var orc := EnemyData.find(&"orc")
	var gargoyle := EnemyData.find(&"gargoyle")
	var necro := EnemyData.find(&"necromancer")
	check(
		thief.speed > goblin.speed and thief.speed < EnemyData.find(&"rat").speed
		and thief.hp == goblin.hp and thief.damage == goblin.damage,
		"the thief: a goblin's strength, quicker (%.1f)" % thief.speed,
	)
	check(
		thief.gold_on_kill > 0 and thief.collect.gold > 0 and thief.collect.food == 0,
		"a thief pays a little gold at once and as a corpse, no food",
	)
	check(
		gargoyle.flying and is_equal_approx(gargoyle.speed, orc.speed)
		and gargoyle.gold_on_kill > 0 and gargoyle.collect.gold < gargoyle.collect.food,
		"the gargoyle flies, as slow as an orc; kill gold, a corpse mostly of food",
	)
	check(
		necro.speed < EnemyData.find(&"skeleton").speed and necro.speed > orc.speed
		and necro.damage == 0.0 and necro.hp == goblin.hp,
		"the necromancer: between skeleton and orc in speed, goblin HP, no attack",
	)
	check(
		necro.gold_on_kill >= 4 * goblin.gold_on_kill
		and necro.collect.gold == 0 and necro.collect.food == 0 and not necro.revivable,
		"much gold on kill; its corpse yields nothing and can't be raised",
	)
	var witch_range := (EnemyData.find(&"witch") as WitchData).spell_range
	var watchtower := BuildingData.find(&"watchtower") as TowerData
	check(
		witch_range <= watchtower.range_at(1),
		"a witch can't outrange a level 1 watchtower (%.1f vs %.1f)" % [witch_range, watchtower.base_range],
	)
	var firsts := {}
	for kind in ["thief", "gargoyle", "necromancer"]:
		for n in range(1, 30):
			if Config.wave_composition(n).has(kind):
				firsts[kind] = n
				break
	var want := {}
	for kind in ["thief", "gargoyle", "necromancer"]:
		want[kind] = EnemyData.find(kind).wave_mix.from_wave
	check(firsts == want, "they join from their waves (%s)" % str(firsts))
	var late := Config.wave_composition(40)
	check(
		late.has(Config.WAVE_FILLER) and late.has("necromancer") and late.has("skeleton"),
		"late waves still have some of everything (%s)" % str(late),
	)
	for kind in ["thief", "gargoyle", "necromancer"]:
		check(
			ResourceLoader.exists("res://art/unit_%s.svg" % kind)
			and ResourceLoader.exists("res://art/corpse_%s.svg" % kind),
			"%s art and corpse" % kind,
		)
	check(ResourceLoader.exists("res://art/unit_gargoyle_flap.svg"), "the gargoyle has a second wing pose")
	# A rider turns into its "rider" in place (Enemy.dismount): what decides how
	# an enemy moves and gets in has to be the same for both.
	var riders: Array[StringName] = []
	for id in EnemyData.ids():
		var md := EnemyData.find(id) as MountedData
		if md == null or md.rider == &"":
			continue
		riders.append(id)
		var foot := EnemyData.find(md.rider)
		var differ := ["entry", "habitat", "legion", "flying", "hover"].filter(func(f: String) -> bool:
			# A field that is gone (renamed) is null on both: that is no agreement.
			return md.get(f) == null or md.get(f) != foot.get(f))
		check(
			differ.is_empty(),
			"a %s and the %s it becomes get in, move and belong alike (differ in: %s)" % [id, md.rider, differ],
		)
	check(riders.has(&"goblin_raider") and riders.has(&"legion_cavalry"), "the rider kinds: %s" % str(riders))
	# A kind that names another (arm, eggs, hatchling, rider, mount) names one that exists.
	var named: Array[String] = []
	for id in EnemyData.ids():
		var d := EnemyData.find(id)
		var refs: Array[StringName] = []
		if d is OctopusData:
			refs.append((d as OctopusData).arm_kind)
		if d is SpiderMotherData:
			refs.append((d as SpiderMotherData).lays)
		if d is EggData:
			refs.append((d as EggData).hatch_into)
		if d is MountedData:
			refs.append((d as MountedData).rider)
			refs.append((d as MountedData).mount)
		for r in refs:
			named.append("%s>%s" % [id, r])
			check(EnemyData.exists(r), "%s names the kind %s, which exists" % [id, r])
	check(named.size() >= 7, "kinds that name others: %s" % str(named))


# --- thief ---------------------------------------------------------------------------------------------

func _test_thief() -> void:
	var v := game.player_village
	game.waves.wave = 10
	v.economy.add("gold", 500 - v.economy.amount("gold"))
	var huts := v.intact_huts().size()
	var start := Vector2(road_out(6))
	var th := spawn("thief", start, 1.0, true)
	var tb := th.behavior as ThiefBehavior
	var stole := await wait_until(func() -> bool: return tb.loot_gold > 0 or th.dead, 30.0)
	var taken := 500 - int(v.economy.amount("gold"))
	# max(randi(10, 20), 4 % of 500 = 20) = 20
	check(
		stole and taken == 20 and tb.loot_gold == 20 and not th.dead and v.intact_huts().size() == huts,
		"at the gate a thief steals max(wave..2x wave, 4 %%) of the gold (%d) and burns no hut" % taken,
	)
	check(
		logs.any(func(l: String) -> bool: return "stole 20 gold" in l) and tb.sack != null and tb.sack.visible,
		"logged; it carries a sack of coins",
	)
	await wait(1.0)
	check(
		not th.dead
		and th.grid_pos.distance_to(start) < th.path[th.path_index - 1].distance_to(Vector2(v.gates[0])) + 50.0
		and (th.behavior as ThiefBehavior).escaping,
		"it runs back the way it came",
	)
	# Killed on the way: its gold at once, the loot in its corpse; a gatherer brings it all home.
	var gold0 := int(v.economy.amount("gold"))
	th.take_damage(1e9, game.hero)
	await frames(2)
	var paid := int(v.economy.amount("gold")) - gold0
	var c: Corpse = game.corpses.corpses.back() if not game.corpses.corpses.is_empty() else null
	check(
		paid == EnemyData.find(&"thief").scaled_gold_on_kill()
		and c != null and c.kind == "thief" and c.extra_gold == 20,
		"killed: +%d gold at once; its corpse holds the 20 stolen" % paid,
	)
	var ga := ensure_role("gatherer")
	var gold1 := int(v.economy.amount("gold"))
	var gold_home := gold1 + 20 + EnemyData.find(&"thief").scaled_collect().gold
	var home := await wait_until(func() -> bool: return int(v.economy.amount("gold")) >= gold_home, 120.0)
	check(
		ga != null and home,
		"a gatherer brings the corpse home: its value plus the stolen gold (+%d)"
		% (int(v.economy.amount("gold")) - gold1),
	)
	# One that gets away takes the gold with it.
	v.economy.add("gold", 300 - v.economy.amount("gold"))
	var th2 := spawn("thief", Vector2(road_out(3)), 1.0, true)
	var away := await wait_until(when_gone(th2, func(x: Object) -> bool: return x.dead), 60.0)
	check(
		away and int(v.economy.amount("gold")) < 300
		and logs.any(func(l: String) -> bool: return "got away with" in l),
		"one that makes it back is gone with the gold",
	)
	await clear_enemies()
	await _test_thief_repath()


## A wave's enemy, or a mount, that no village killed pays nobody; all the rest
## of its death happens as usual.
func _test_unpaid_kills() -> void:
	print("-- kills no village made")
	var v := game.player_village
	var at := Vector2(road_out(8))
	await clear_corpses()
	_check_unpaid_kill(spawn("goblin", at), null, "nobody")
	_check_unpaid_kill(spawn("goblin", at), spawn("orc", at + Vector2(1.0, 0.0)), "an enemy")
	await clear_enemies()
	# What it carries is left behind.
	var thief := spawn("thief", at)
	(thief.behavior as ThiefBehavior).loot_gold = 20
	ItemDrops.give(thief, &"feather_boots")
	var objects := game.world.map_objects.duplicate()
	_check_unpaid_kill(thief, null, "nobody")
	var dropped := game.world.map_objects.filter(func(o: MapObject) -> bool: return not objects.has(o))
	check(
		(game.corpses.corpses.back() as Corpse).extra_gold == 20 and dropped.size() == 1,
		"its corpse holds the stolen gold, and its item lies in a sack (%d)" % dropped.size())
	for o: MapObject in dropped:
		game.world.remove_map_object(o)
	# A ghoul slain by holy light is still laid to rest, and counted.
	var rest0 := game.stats.value(v.id, "ghoul.laid_to_rest")
	var gold0 := v.economy.amount("gold")
	spawn("ghoul", at).take_damage(1e9, null, Damage.Category.HOLY)
	check(
		(game.corpses.corpses.back() as Corpse).at_rest and v.economy.amount("gold") == gold0
		and game.stats.value(v.id, "ghoul.laid_to_rest") == rest0 + 1.0,
		"a ghoul nobody killed with holy light pays nobody, but is laid to rest and counted")
	# A mount: its animal's corpse, but no gold.
	var raider := spawn("goblin_raider", at)
	var animal := raider.mount.animal
	gold0 = v.economy.amount("gold")
	var n_corpses := game.corpses.count()
	var n_logs := logs.size()
	raider.take_damage(1e9, null, Damage.Category.PROJECTILE)
	var falls := logs.slice(n_logs).filter(func(l: String) -> bool: return " falls (by something" in l)
	check(
		not raider.dead and not raider.is_mounted() and v.economy.amount("gold") == gold0,
		"a mount nobody killed pays nobody (%s)" % [v.economy.amount("gold") - gold0])
	check(
		game.corpses.count() == n_corpses + 1 and (game.corpses.corpses.back() as Corpse).kind == animal
		and falls.size() == 1 and "gold" not in falls[0],
		"it leaves its corpse, and its log line names no gold (%s)" % str(falls))
	await clear_enemies()
	await clear_corpses()


## `killer`, who has no village, kills the wave's enemy `e`: no gold, no gold
## text, no coin, no gold in the log; it counts, leaves its corpse and is gone
## from the wave all the same.
func _check_unpaid_kill(e: Enemy, killer: Node, who: String) -> void:
	var v := game.player_village
	var gold0 := v.economy.amount("gold")
	var kills0 := game.stats.value(v.id, "kills")
	var left0 := game.waves.enemies_left()
	var n_corpses := game.corpses.count()
	var n_logs := logs.size()
	var feedback := _kill_feedback(e, killer)
	check(
		e.dead and v.economy.amount("gold") == gold0
		and not feedback.has("gold text") and not feedback.has("coin"),
		"a %s killed by %s pays nobody: no gold, no gold text, no coin (%s)" % [e.kind, who, str(feedback)])
	var killed := logs.slice(n_logs).filter(func(l: String) -> bool: return l.begins_with("killed %s" % e.label()))
	check(killed.size() == 1 and "gold" not in killed[0], "its log line names no gold (%s)" % str(killed))
	check(
		game.corpses.count() == n_corpses + 1 and game.waves.enemies_left() == left0 - 1
		and game.stats.value(v.id, "kills") == kills0 + 1.0,
		"it leaves its corpse, the wave has one enemy less, and it counts as a kill")


## Chasing a trade caravan, a thief finds its way to it again every
## ThiefData.rob_repath_every seconds, not more often (its own timer, apart
## from the one it looks for caravans with).
func _test_thief_repath() -> void:
	var th := _still("thief", Vector2(road_out(8)))
	var tb := th.behavior as ThiefBehavior
	var tc := TradeCaravan.new()
	tc.grid_pos = Vector2(road_out(5))
	tc.cargo = {"food": 5}
	tb.prey = tc
	var step := 0.05
	var span := 2.0
	var repaths := 0
	for i in roundi(span / step):
		th.path = PackedVector2Array()
		tb.tick(th, step)
		if not th.path.is_empty():
			repaths += 1
	var every := (th.data() as ThiefData).rob_repath_every
	var expected := ceili(span / every)
	check(
		repaths >= expected - 1 and repaths <= expected + 1 and tb.prey == tc and not tb.escaping,
		"a thief after a caravan finds its way to it again every %.1f s: %d times in %.1f s (expected about %d)"
		% [every, repaths, span, expected],
	)
	tc.free()
	kill(th)
	await clear_corpses()


# --- gargoyle -------------------------------------------------------------------------------------------

func _test_gargoyle() -> void:
	var v := game.player_village
	# Flying: no ground slows it.
	var slow := Vector2i(-1, -1)
	for y in game.map.size:
		for x in game.map.size:
			if slow == Vector2i(-1, -1) and game.map.walk_factor(Vector2i(x, y)) < 1.0:
				slow = Vector2i(x, y)
	var gob := spawn("goblin", Vector2(slow))
	var ga := spawn("gargoyle", Vector2(slow))
	check(
		slow != Vector2i(-1, -1) and gob.walk_factor() < 1.0 and ga.walk_factor() == 1.0 and ga.flies(),
		"swamps and fords slow a goblin (x%.1f), not a gargoyle" % gob.walk_factor(),
	)
	# It looks like it flies: wings beat, it bobs, its shadow stays below.
	var arts := {}
	var offs := {}
	for k in 40:
		await get_tree().process_frame
		arts[ga.sprite.texture] = true
		offs[snappedf(ga.sprite.offset.y, 0.5)] = true
	check(
		arts.size() == 2 and offs.size() > 3 and _shadow_shown(ga, true),
		"it flaps its wings (2 poses), bobs up and down, and casts a shadow",
	)
	await clear_enemies()
	# Ground melee can't go for it; ranged can.
	var near := Vector2(road_out(2))
	var g2 := spawn("gargoyle", near, 5.0)
	_bench_hero(false)
	game.hero.set_mode(Hero.Mode.PROTECT)
	await frames(2)
	check(game.hero._pick_enemy() == null, "the hero doesn't go for a gargoyle at the gate")
	var el: Summon = preload("res://scripts/units/summon.gd").new()
	el.village = v
	el.setup(game, Vector2i(near.round()), Vector2i(near.round()) + Vector2i(1, 0), 50.0, 5.0, "earth")
	game.world.objects.add_child(el)
	el._pick_target()
	var earth_t := el.target
	var fire: Summon = preload("res://scripts/units/summon.gd").new()
	fire.village = v
	fire.setup(game, Vector2i(near.round()), Vector2i(near.round()) + Vector2i(1, 0), 50.0, 5.0, "fire")
	game.world.objects.add_child(fire)
	fire._pick_target()
	check(
		earth_t == null and fire.target == g2,
		"an earth elemental can't go for it; a fire elemental (a flyer too) can",
	)
	el.crumble()
	fire.crumble()
	await frames(2)
	var in_reach := game.world.towers().filter(func(t: Tower) -> bool:
		return Vector2(t.tile).distance_to(near) <= t.range_tiles())
	var tw: Tower = in_reach[0] if not in_reach.is_empty() else null
	var ar := game.army.recruit("archer")
	if tw:
		game.army.station(ar, tw)
	var hp0 := g2.hp
	var shot := await wait_until(func() -> bool: return g2.hp < hp0 or g2.dead, 60.0)
	check(tw != null and shot, "an archer on a tower shoots it")
	game.army.unstation(ar)
	await clear_enemies()
	# Counter-strikes: it hits the hero; her blow is ready, so she hits back.
	var hero := game.hero
	hero.base_max_hp = 5000.0
	hero.hp = 5000.0
	var g3 := spawn("gargoyle", hero.grid_pos + Vector2(0.6, 0.0), 5.0)
	hero.at_home = false
	var hp3 := g3.hp
	var hit_back := await wait_until(func() -> bool: return g3.hp < hp3, 20.0)
	check(
		hit_back and hero.target != g3 and hero.hp < 5000.0,
		"hit by a gargoyle, the hero strikes back (it loses %.0f HP), though she never goes for it" % (hp3 - g3.hp),
	)
	hero.set_mode(Hero.Mode.REST)
	_bench_hero(true)
	await clear_enemies()
	# Barracks with only melee benches don't turn out for a lone flyer.
	var spot := Vector2i(-1, -1)
	for y in range(v.center.y - 12, v.center.y + 12):
		for x in range(v.center.x - 12, v.center.x + 12):
			if (
					spot == Vector2i(-1, -1) and game.construction.placement_error("barracks", Vector2i(x, y)) == ""
					and Vector2(x, y).distance_to(Vector2(v.center)) > 6
			):
				spot = Vector2i(x, y)
	game.economy.add("materials", 300)
	game.economy.add("gold", 300)
	var b: Barracks = game.construction.place("barracks", spot)
	game.construction.queue.erase(b)
	b.progress = b.build_time
	game.construction.complete(b)
	var sb := game.army.recruit("shield_bearer")
	game.army.station(sb, b)
	await require_until(func() -> bool: return sb.state == MilitaryUnit.State.STATIONED, 60.0)
	spawn("gargoyle", b.act_center() + Vector2(1.5, 1.5), 5.0)
	await wait(2.0)
	check(not sb.out, "a barracks with only melee units doesn't turn out for a gargoyle")
	game.army.unstation(sb)
	await clear_enemies()
	await clear_corpses()


# --- necromancer --------------------------------------------------------------------------------------------

func _test_necromancer() -> void:
	var necro := EnemyData.find(&"necromancer") as NecromancerData
	var v := game.player_village
	await clear_enemies()
	await clear_corpses()
	var at := Vector2(road_out(8))
	var c := game.corpses.spawn("goblin", game.waves.wave, at + Vector2(1.5, 0.0))
	c.hp_scale = 2.0
	var nec := spawn("necromancer", at)
	var nb := nec.behavior as NecromancerBehavior
	var started := await wait_until(func() -> bool: return nb.corpse == c, 5.0)
	check(
		started and nb.channel_to == c.grid_pos and c.raising_by == nec,
		"a necromancer stops at a corpse and channels on it (the green beam)",
	)
	await wait(necro.cast_time * 0.6)
	check(game.corpses.corpses.has(c), "slowly: nothing rises before its cast time is up")
	var risen := await wait_until(when_gone(c, func(x: Object) -> bool: return not game.corpses.corpses.has(x)), 10.0)
	var raised: Array = get_tree().get_nodes_in_group(Groups.ENEMIES).filter(func(e: Enemy) -> bool:
		return e.is_raised())
	var g: Enemy = raised[0] if not raised.is_empty() else null
	check(risen and g != null and g.kind == "goblin", "then the corpse rises as a goblin again")
	if g == null:
		return
	var full: float = EnemyData.find(&"goblin").scaled_hp() * 2.0
	check(
		is_equal_approx(g.max_hp, full * 0.5) and g.modulate.g > g.modulate.r,
		"with half the HP of the original (%.0f of %.0f), pale and green" % [g.max_hp, full],
	)
	check(
		raise_levels.size() == 1 and raise_levels[0] == EventLog.Level.INFO
		and logs.any(func(l: String) -> bool: return "A necromancer raised a dead goblin" in l),
		"the first raise is logged (Info)",
	)
	check(nb.channel_to == Vector2.INF and nb.corpse == null, "the necromancer walks on")
	# Right after a raise it won't start the next spell for a while.
	var c3 := game.corpses.spawn("orc", game.waves.wave, nec.grid_pos + Vector2(-1.0, 0.5))
	var soon := await wait_until(func() -> bool: return nb.corpse == c3, necro.cast_time * 0.5)
	check(not soon, "after a raise it walks on for a while before the next spell")
	# Its HP drains away; decayed it pays nothing and leaves no corpse.
	var h1 := g.hp
	await wait(2.0)
	var rate := (h1 - g.hp) / 2.0
	check(
		rate > 0.0 and absf(rate - g.max_hp / necro.raise_decay) < g.max_hp * 0.05,
		"its HP drains to 0 over %.0f s (%.2f HP/s)" % [necro.raise_decay, rate],
	)
	var gold0 := int(v.economy.amount("gold"))
	g.speed = 0.0
	var seen := {}
	var decayed := await wait_until(func() -> bool:
		if g.dead:
			seen["decayed"] = g.has_decayed()
		return g.dead, 30.0)
	await frames(2)
	var c2: Corpse = null
	for x in game.corpses.corpses:
		if x.kind == "goblin":
			c2 = x
	check(
		decayed and seen.get("decayed", false) and int(v.economy.amount("gold")) == gold0 and c2 == null,
		"decayed: no gold and no corpse",
	)
	# The second raise (the orc, after the cooldown): logged at Debug only; killed, half the gold.
	var again := await wait_until(func() -> bool: return raise_levels.size() >= 2, 30.0)
	check(again and raise_levels[1] == EventLog.Level.DEBUG, "the next raise is logged at Debug only")
	var orc: Enemy = null
	for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if e.is_raised() and e.kind == "orc" and not e.dead:
			orc = e
	# It may have drained away already: raise a fresh one
	if orc == null:
		var c5 := game.corpses.spawn("orc", game.waves.wave, nec.grid_pos + Vector2(0.5, 1.0))
		nb._cool = 0.0
		await require_until(when_gone(c5, func(x: Object) -> bool: return not game.corpses.corpses.has(x)), 20.0)
		for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
			if e.is_raised() and e.kind == "orc" and not e.dead:
				orc = e
	if orc:
		var gold1 := int(v.economy.amount("gold"))
		orc.take_damage(1e9, game.hero)
		await frames(2)
		var got := int(v.economy.amount("gold")) - gold1
		check(
			got == floori(EnemyData.find(&"orc").scaled_gold_on_kill() * 0.5),
			"a raised orc killed pays half an orc's gold, rounded down (%d)" % got,
		)
		check(not game.corpses.corpses.any(func(x: Corpse) -> bool: return x.kind == "orc"), "and leaves no corpse")
	# Never its own kind, nor corpses already claimed; a lost corpse ends the spell.
	await clear_corpses()
	var nc := game.corpses.spawn("necromancer", game.waves.wave, nec.grid_pos + Vector2(1.0, 0.0))
	nb._cool = 0.0
	await wait(1.5)
	check(nb.corpse == null and not nc.revivable, "a necromancer's corpse can't be raised")
	# The nearest corpse it may not raise (claimed by a gatherer, another necromancer's, not revivable)
	# doesn't stop it: it takes the nearest one it may.
	var reach := (nec.data() as NecromancerData).raise_range
	var other_nec := spawn("necromancer", nec.grid_pos + Vector2(0.0, reach + 6.0))
	other_nec.set_process(false)
	for blocked in ["claimed", "raised by another", "not revivable"]:
		await clear_corpses()
		await wait(0.3)
		var near := game.corpses.spawn(
			"goblin" if blocked != "not revivable" else "necromancer",
			game.waves.wave,
			nec.grid_pos + Vector2(0.5, 0.0),
		)
		var far := game.corpses.spawn("orc", game.waves.wave, nec.grid_pos + Vector2(0.0, minf(2.0, reach * 0.8)))
		if blocked == "claimed":
			near.claimed_by = game.hero
		elif blocked == "raised by another":
			near.raising_by = other_nec
		nb._cool = 0.0
		var took_far := await wait_until(func() -> bool: return nb.corpse == far, 5.0)
		check(
			took_far and nb.corpse != near
			and near.grid_pos.distance_to(nec.grid_pos) < far.grid_pos.distance_to(nec.grid_pos),
			"a nearer corpse it may not raise (%s) is passed over: it raises the farther one" % blocked,
		)
	kill(other_nec)
	await clear_corpses()
	# A spell on a vanished corpse is lost, with its cool-down.
	await wait(0.3)
	var c4 := game.corpses.spawn("goblin", game.waves.wave, nec.grid_pos + Vector2(1.0, 0.0))
	nb._cool = 0.0
	await require_until(func() -> bool: return nb.corpse == c4, 5.0)
	game.corpses.remove(c4)
	await wait(1.0)
	check(
		nb.corpse == null and nb.channel_to == Vector2.INF
		and not get_tree().get_nodes_in_group(Groups.ENEMIES).any(
			func(e: Enemy) -> bool: return e.is_raised() and not e.dead),
		"the corpse gone mid-spell: the cast is lost")
	# One of our fighters near: it stands and waits for its next raise.
	await clear_corpses()
	nec.speed = necro.speed
	var road := game.world.pathing.nearest_road(Vector2i(nec.grid_pos.round()))
	var route := game.world.pathing.enemy_route(road, RandomNumberGenerator.new(), -1)
	var pts := PackedVector2Array([nec.grid_pos])
	for t in route:
		pts.append(Vector2(t))
	nec.follow(pts)
	var hero := game.hero
	# Benched: she stands there, it doesn't fight.
	hero.add_to_group(Groups.MELEE_DEFENDERS)
	hero.set_grid_pos(nec.grid_pos + Vector2(1.5, 0.0))
	# It looks for fighters every 0.3 s: until then it may take a step
	await wait(0.4)
	var p0 := nec.grid_pos
	await wait(1.6)
	var held := nec.grid_pos.distance_to(p0) < 0.05
	hero.set_grid_pos(Vector2(v.center))
	hero.remove_from_group(Groups.MELEE_DEFENDERS)
	await wait(2.0)
	check(
		held and nec.grid_pos.distance_to(p0) > 0.5,
		"a fighter of ours near: the necromancer stands and waits; gone: it walks on",
	)
	# A post whose unit can't hurt it (a Healing Mage, a High Priest) doesn't hold it; an archer's does.
	var tw: Tower = game.world.towers()[0]
	var back := nec.grid_pos
	nec.set_grid_pos(Vector2(tw.tile) + Vector2(1.5, 0.0))
	var none_near := not NecromancerBehavior._fighter_near(nec, (nec.data() as NecromancerData).raise_range)
	var held_by := {}
	for kind in ["healing_mage", "high_priest", "archer"]:
		var u := MilitaryUnit.new(kind)
		u.village = v
		u.state = MilitaryUnit.State.STATIONED
		tw.garrison = u
		var on_tower := NecromancerBehavior._fighter_near(nec, (nec.data() as NecromancerData).raise_range)
		tw.garrison = null
		var so: Soldier = preload("res://scripts/units/soldier.gd").new()
		so.setup(game, u, Vector2i(nec.grid_pos.round()))
		game.world.objects.add_child(so)
		var outside := NecromancerBehavior._fighter_near(nec, (nec.data() as NecromancerData).raise_range)
		so.free()
		held_by[kind] = [on_tower, outside]
	nec.set_grid_pos(back)
	check(
		none_near and str(held_by["healing_mage"]) == "[false, false]"
		and str(held_by["high_priest"]) == "[false, false]",
		"a Healing Mage or a High Priest (on a tower or out) doesn't hold a necromancer: they can't hurt it (%s)"
		% str(held_by),
	)
	check(str(held_by["archer"]) == "[true, true]", "an archer (on a tower or out) does")
	# Killed, it pays a lot; its corpse is worth nothing.
	var gold2 := int(v.economy.amount("gold"))
	nec.take_damage(1e9, game.hero)
	await frames(2)
	check(
		int(v.economy.amount("gold")) - gold2 == necro.scaled_gold_on_kill()
		and game.corpses.corpses.any(func(x: Corpse) -> bool: return x.kind == "necromancer"),
		"killed: +%d gold; it leaves a corpse" % (int(v.economy.amount("gold")) - gold2),
	)
	# A debug necromancer (Waves.spawn_at) counts for no wave, nor do the dead it raises.
	await clear_enemies()
	await clear_corpses()
	var w := game.waves
	var alive0: int = w.enemies_left()
	var dn := w.spawn_at("necromancer", Vector2i(at.round()), v, 1)
	dn.speed = 0.0
	var dc := game.corpses.spawn("goblin", w.wave, at + Vector2(0.5, 0.0))
	var ends: Array[int] = []
	var on_end := func(n: int) -> void: ends.append(n)
	w.wave_finished.connect(on_end)
	var dg := w.raise_corpse(dc, dn)
	check(
		dg != null and w.enemies_left() == alive0 and not w.in_progress(),
		"a debug necromancer's raised dead don't count for the wave either (left %d, was %d)"
		% [w.enemies_left(), alive0],
	)
	kill(dg, game.hero)
	kill(dn, game.hero)
	await frames(2)
	w.wave_finished.disconnect(on_end)
	check(w.enemies_left() == alive0 and ends.is_empty(), "killed, they end no wave (wave ends %s)" % str(ends))


# --- corpses in the fog --------------------------------------------------------------------------

## Dropped items (sacks) a gatherer of `v` would go for now (GatherJob._pick_sack).
func _sacks_to_fetch(v: Village) -> int:
	var n := 0
	for o in game.world.map_objects:
		var s := o as Treasure
		if (
				s != null and s.data.get("sack", false) and s.lootable() and s.is_found_by(v)
				and not s.reward().has("item") and not s.reward().has("salvage") and ItemDrops.room_for(v, s.reward())
		):
			n += 1
	return n


func _test_fog_corpses() -> void:
	var v := game.player_village
	await clear_enemies()
	await clear_corpses()
	var ga := ensure_role("gatherer")
	var t := road_out(5)
	var explorers := game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "explorer")
	for ex in explorers:
		# They would go and explore it
		ex.set_process(false)
	# Items dropped by the kills above go first (a gatherer fetches dropped loot before
	# corpses), each a long walk out and back: they're all home before the timed part.
	var fetched := await wait_until(
		func() -> bool: return _sacks_to_fetch(v) == 0 and is_instance_valid(ga) and ga.at_home,
		240.0,
	)
	check(fetched, "(the items dropped earlier are fetched first: %d left)" % _sacks_to_fetch(v))
	var hidden := game.corpses.spawn("goblin", game.waves.wave, Vector2(t))
	game.fog.explored_of[v.id][game.map.index(t)] = 0
	await wait(8.0)
	check(
		game.corpses.corpses.has(hidden) and hidden.claimed_by == null,
		"a corpse in the fog (unexplored land) isn't gathered",
	)
	game.fog.explored_of[v.id][game.map.index(t)] = 1
	var taken := await wait_until(
		when_gone(hidden, func(x: Object) -> bool: return not game.corpses.corpses.has(x)),
		60.0,
	)
	check(ga != null and taken, "once that land is explored, a gatherer fetches it")
	for ex in explorers:
		ex.set_process(true)


# --- vampire and damage categories ------------------------------------------------------------------

func _test_vampire() -> void:
	var vampire := EnemyData.find(&"vampire") as VampireData
	var goblin := EnemyData.find(&"goblin")
	var v := game.player_village
	await clear_enemies()
	await clear_corpses()
	var has_category := func(id: StringName) -> bool:
		return Damage.Category.values().has(AttackData.find(id).category)
	check(
		AttackData.ids().all(has_category)
		and EnemyData.find(&"witch").attack_category == Damage.Category.MAGICAL,
		"every attack has a damage category (the witch's is magical)",
	)
	var first := -1
	for n in range(1, 30):
		if first < 0 and Config.wave_composition(n).has("vampire"):
			first = n
	check(first == vampire.wave_mix.from_wave and first == 13, "vampires join from wave 13")
	check(
		vampire.hp == 2.0 * goblin.hp and vampire.speed < goblin.speed
		and vampire.damage / vampire.attack_cooldown == goblin.damage / goblin.attack_cooldown,
		"a vampire: twice a goblin's HP, slower, a goblin's blows",
	)
	check(
		vampire.gold_on_kill == 6 and vampire.collect.gold == 8 and vampire.collect.food == 0,
		"loot: 6 gold, a corpse of 8 gold, no food",
	)
	# Magic hurts it less: a fireball (and its splash) 0.67 x, an arrow in full.
	var at := Vector2(road_out(7))
	var vp := spawn("vampire", at, 10.0)
	var fm := MilitaryUnit.new("fire_mage")
	fm.village = v
	var h0 := vp.hp
	Combat.hit(game, fm, vp, 10.0, null, vp.hit_point())
	var magic := h0 - vp.hp
	var ar := MilitaryUnit.new("archer")
	ar.village = v
	h0 = vp.hp
	Combat.hit(game, ar, vp, 10.0, null, vp.hit_point())
	var arrow := h0 - vp.hp
	check(
		is_equal_approx(magic, 6.7) and is_equal_approx(arrow, 10.0),
		"magic does 0.67 x to a vampire (%.1f of 10), an arrow all of it (%.1f)" % [magic, arrow],
	)
	var gob := spawn("goblin", at + Vector2(0.5, 0.0), 10.0)
	h0 = gob.hp
	Combat.hit(game, fm, gob, 10.0, null, gob.hit_point())
	check(is_equal_approx(h0 - gob.hp, 10.0), "a goblin takes magic in full")
	gob.take_damage(1e9)
	# Never killed in one blow: a deadly hit leaves it a bat with a third of its HP.
	vp.take_damage(1e9, null, Damage.Category.PROJECTILE)
	check(
		not vp.dead and is_equal_approx(vp.hp, vp.max_hp * vampire.bat_below) and _is_bat(vp),
		"a deadly blow at full HP: it keeps %d %% of its HP and becomes a bat"
		% roundi(vampire.bat_below * 100),
	)
	vp.take_damage(1e9, null, Damage.Category.PROJECTILE)
	check(vp.dead, "only once: the next deadly blow kills it")
	# A slowed vampire that turns into a bat, or lands, is no longer slowed, nor tinted by the frost.
	var sv := spawn("vampire", at + Vector2(0.0, -0.6), 10.0)
	sv.set_walk_speed(vampire.speed)
	sv.slow(0.5, 100.0)
	check(sv.is_slowed() and sv.sprite.self_modulate != Color.WHITE, "a frozen vampire is slowed and blue")
	sv.take_damage(1e9, null, Damage.Category.PROJECTILE)
	check(
		_is_bat(sv) and not sv.is_slowed() and sv.sprite.self_modulate == Color.WHITE
		and is_equal_approx(sv.speed, vampire.bat_speed),
		"turning into a bat it shakes off the frost: no slow, no tint, at bat speed",
	)
	sv.slow(0.5, 100.0)
	(sv.behavior as VampireBehavior)._land(sv)
	check(
		not sv.is_slowed() and sv.sprite.self_modulate == Color.WHITE
		and is_equal_approx(sv.speed, vampire.speed),
		"frozen again in the air, landing shakes it off: no slow, no tint, its walking speed",
	)
	kill(sv)
	var rv := spawn("vampire", at + Vector2(0.0, 0.6), 10.0)
	rv.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 0.5, 1000.0)
	rv.take_damage(1e9, null, Damage.Category.PROJECTILE)
	check(
		not rv.dead and absf(rv.hp - rv.max_hp * vampire.bat_below) < 0.5
		and rv.max_hp < vampire.hp * 10.0,
		"a raised vampire too, at a third of its (halved) max HP",
	)
	kill(rv)
	await frames(2)
	await clear_corpses()
	# It drains what it really takes: 4 damage at a villager with 2 HP left: +2 x 0.67.
	var vic: Civilian = ensure_role("gatherer")
	vic.set_process(false)
	vic.at_home = false
	vic.visible = true
	# Far out: as a bat it flies 18 tiles along the road
	var spot := Vector2(road_out(28))
	vic.set_grid_pos(spot)
	vic.hp = 2.0
	var va := spawn("vampire", spot + Vector2(0.6, 0.0), 1.0, true)
	va.speed = 0.0
	va.hp = 30.0
	var bit := await wait_until(when_gone(vic, func(x: Object) -> bool: return x.dead), 10.0)
	await frames(1)
	check(
		bit and is_equal_approx(va.hp, 30.0 + 2.0 * 0.67),
		"it heals 67 %% of the HP really taken (2 of a 4 blow: +%.2f)" % (va.hp - 30.0),
	)
	# Never above its max.
	var hero := game.hero
	hero.add_to_group(Groups.MELEE_DEFENDERS)
	hero.base_max_hp = 5000.0
	hero.hp = 5000.0
	hero.set_grid_pos(va.grid_pos + Vector2(0.5, 0.0))
	va.hp = va.max_hp - 0.5
	await require_until(func() -> bool: return hero.hp < 4990.0, 10.0)
	check(is_equal_approx(va.hp, va.max_hp), "and never above its max HP")
	# Below a third of its HP, once, a bat for 10 s: it flies and doesn't bite.
	# Its road leads out and back, so the bat's flight never reaches a gate.
	var vb := va.behavior as VampireBehavior
	var loop := PackedVector2Array([va.grid_pos])
	# Back and forth, 40 tiles: longer than the bat's 18
	for k in 40:
		loop.append(va.grid_pos + Vector2(1.0 if k % 2 == 0 else 0.0, 0.0))
	va.follow(loop)
	va.hp = va.max_hp * 0.2
	await frames(3)
	var hhp := hero.hp
	check(
		_is_bat(va) and va.flies() and is_equal_approx(va.speed, vampire.bat_speed)
		and is_equal_approx(va.hp, va.max_hp * vampire.bat_below),
		"below a third of its HP it turns into a bat (back at a third): it flies, and fast",
	)
	await wait(0.6)
	var arts := {}
	for k in 30:
		await get_tree().process_frame
		arts[va.sprite.texture] = true
	check(
		arts.has(Art.tex("unit_vampire_bat"))
		and arts.has(Art.tex("unit_vampire_bat_flap")) and _shadow_shown(va, false),
		"it beats its bat wings over its shadow",
	)
	check(
		is_equal_approx(hero.hp, hhp) and game.hero._pick_enemy() == null,
		"a bat doesn't bite, and the hero can't go for it",
	)
	var landed := await wait_until(func() -> bool: return not _is_bat(va), vampire.bat_time + 3.0)
	await wait(1.0)
	check(
		landed and vb.bat_used and not _is_bat(va)
		and va.sprite.texture == Art.tex("unit_vampire") and is_equal_approx(va.speed, 0.0),
		"after %.0f s it lands as a vampire again, at its old speed"
		% vampire.bat_time,
	)
	check(not _is_bat(va), "only once: still low on HP, it stays on its feet")
	hero.remove_from_group(Groups.MELEE_DEFENDERS)
	hero.set_grid_pos(Vector2(v.center))
	# Raised by a necromancer once.
	kill(va, hero)
	await frames(2)
	var vc: Corpse = null
	for c in game.corpses.corpses:
		if c.kind == "vampire":
			vc = c
	check(vc != null and vc.revivable and vc.extra_gold == 0, "its corpse can be raised (once)")
	# A bat at a gate: no harm done; it gains a third of its HP and flies back.
	# Landed, the vampire walks to the village again.
	var huts := v.intact_huts().size()
	var people := game.population.count()
	var near := spawn("vampire", Vector2(road_out(3)), 1.0, true)
	near.take_damage(1e9, null, Damage.Category.PROJECTILE)
	var nb2 := near.behavior as VampireBehavior
	var turned := await wait_until(func() -> bool: return nb2.fled, 10.0)
	var gate_hp := near.hp
	check(
		turned and _is_bat(near)
		and is_equal_approx(gate_hp, near.max_hp * (vampire.bat_below + vampire.bat_gate_heal))
		and v.intact_huts().size() == huts and game.population.count() == people,
		"a bat at a gate gains a third of its HP back (%.0f of %.0f), burns nothing and kills nobody"
		% [gate_hp, near.max_hp],
	)
	var g0 := near.grid_pos.distance_to(Vector2(v.center))
	await wait(1.0)
	check(near.grid_pos.distance_to(Vector2(v.center)) > g0 + 0.5, "and flies back the way it came")
	var down := await wait_until(func() -> bool: return not _is_bat(near), vampire.bat_time + 3.0)
	var to_gate := false
	if down and not near.path.is_empty():
		for gt in v.gates:
			to_gate = to_gate or near.path[near.path.size() - 1].distance_to(Vector2(gt)) < 1.5
	check(
		down and not nb2.fled and (to_gate or near.is_sieging())
		and near.speed < vampire.bat_speed,
		"landed, the vampire walks to the village again",
	)
	kill(near)
	# Holy damage: a necromancer 1.5 x, a goblin 0.75 x, a raised goblin 2 x that (docs/acolyte-design.md).
	var nk := spawn("necromancer", at, 10.0)
	var gb := spawn("goblin", at + Vector2(0.5, 0.0), 10.0)
	var rg := spawn("goblin", at + Vector2(-0.5, 0.0), 10.0)
	rg.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 1.0, 1000.0)
	var hs := [nk.hp, gb.hp, rg.hp]
	for e in [nk, gb, rg]:
		e.take_damage(10.0, null, Damage.Category.HOLY)
	check(
		is_equal_approx(hs[0] - nk.hp, 15.0 * sun_holy()) and is_equal_approx(hs[1] - gb.hp, 7.5)
		and absf(hs[2] - rg.hp - 15.0 * sun_holy()) < 0.2,
		"holy damage: a necromancer takes 1.5 x, a goblin 0.75 x, a raised goblin 2 x that",
	)
	await clear_enemies()
	await clear_corpses()


# --- monster lairs -------------------------------------------------------------------------------

## A lair of `art` beside the road tile `door`, found by us.
func _make_lair(art: String, door: Vector2i) -> MonsterLair:
	var t := Vector2i(-1, -1)
	for n in MapData.neighbors4(door):
		if (
				t.x < 0 and game.map.in_bounds(n) and not game.map.is_road(n) and not game.map.in_village(n)
				and not game.map.buildings.has(n) and game.world.pathing.is_walkable(n)
		):
			t = n
	var d := {"kind": "lair", "art": art, "tile": t, "size": 1, "slice": 0, "front": door}
	game.map.objects.append(d)
	var o := game.world._add_map_object(game.map.objects.size() - 1, d) as MonsterLair
	o.on_found(game.player_village.id, true)
	return o


func _test_lairs() -> void:
	var v := game.player_village
	var w := game.waves
	await clear_enemies()
	var a := _make_lair("lair_crypt", road_out(12))
	var b := _make_lair("lair_cave", road_out(18))
	game.world._schedule_lairs()
	var at: Array = []
	for o in game.world.map_objects:
		if o is MonsterLair and int(o.data["slice"]) == 0:
			at.append(o.wake_wave)
	at.sort()
	var want: Array = []
	for k in at.size():
		want.append(Config.LAIR_FROM_WAVE + k * Config.LAIR_EVERY)
	check(
		at.size() >= 2 and at == want,
		"a slice's lairs wake one by one: the first at wave 10, then one every 3 waves (%s)" % str(at),
	)
	for o in game.world.map_objects:
		if o is MonsterLair:
			# The map's own lairs sleep through this test
			o.wake_wave = 0
	a.wake_wave = 10
	b.wake_wave = 13
	check(not game.command("attack_camp", {"camp": a.nid})["ok"], "a sleeping lair can't be attacked")
	a.found_by.erase(v.id)
	logs.clear()
	game.world.wake_lairs(9)
	check(not a.awake and a.alive().is_empty(), "before its wave a lair sleeps, with no guards")
	w.wave = 10
	game.world.wake_lairs(10)
	var guards := LairThemeData.find(&"lair_crypt").guards
	var wave_strong := func(g: Enemy) -> bool:
		return g.behavior is CampBehavior and is_equal_approx(g.hp_scale, pow(Config.WAVE_HP_GROWTH, 9))
	check(
		a.awake and not b.awake and a.alive().size() == guards.size() and a.alive().all(wave_strong),
		"at wave 10 the first lair wakes up, with %d guards as strong as the wave" % guards.size(),
	)
	check(a._glow != null and a._glow.visible, "awake, it glows red")
	var says_where := func(l: String) -> bool:
		return "Something stirs in a crypt somewhere to the" in l and "Skeletons will come out" in l
	check(logs.any(says_where), "not found yet: the log says roughly which way it is and what comes out")
	# One more spawn point: its share of the wave, its theme's kinds only.
	var share: Array = w._share(10, 1.0, game.map.edge_spawns, v)
	var pts := mini(Config.wave_spawn_points(10), game.map.edge_spawns.size())
	# Packs come on top
	var plain := share.filter(func(sp: Dictionary) -> bool: return EnemyData.find(sp["kind"]).packs == null)
	var from_lair := plain.filter(func(sp: Dictionary) -> bool: return sp.has("lair"))
	var expect := 0
	for i in plain.size():
		if i % (pts + 1) == pts:
			expect += 1
	check(
		from_lair.size() == expect and expect > 0,
		"the lair is one more spawn point: %d of %d enemies (%d edge spawns + the lair)"
		% [from_lair.size(), plain.size(), pts],
	)
	check(
		from_lair.all(func(sp: Dictionary) -> bool: return sp["kind"] == "skeleton" and sp["spawn"] == a.door()),
		"a crypt at wave 10 sends skeletons, from its door",
	)
	var comp := {}
	for sp in plain:
		comp[sp["kind"]] = comp.get(sp["kind"], 0) + 1
	# Water monsters too, if water by the village lets them come
	var elig := w.aqua(v)
	check(
		comp == Config.wave_composition(10, not elig.is_empty(), elig.keys()),
		"the wave keeps its mix (the lair takes its kinds from the share)",
	)
	check(
		str(b.kinds_for(13)) == str([&"orc", &"gargoyle"])
		and str(a.kinds_for(13)) == str([&"skeleton", &"necromancer", &"vampire"])
		and str(b.kinds_for(3)) == str([&"orc"]) and str(b.kinds_for(1)) == str([&"goblin"]),
		"themes: a cave sends orcs and gargoyles, a crypt skeletons, necromancers and vampires"
		+ " (once their wave has come; goblins before)",
	)
	w._spawn(from_lair[0])
	await frames(2)
	var e: Enemy = null
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if node.from_lair:
			e = node
	var to_gate := e != null and v.gates.has(Vector2i(e.path[e.path.size() - 1].round()))
	check(
		e != null and Vector2i(e.path[0].round()) == a.door() and to_gate,
		"its enemies walk its winding road and on to a gate",
	)
	check(
		game.world.warnings.enabled() == (Settings.difficulty != Settings.Difficulty.HARD),
		"the warning lights mark the new road in (easy and normal), even after wave %d"
		% Config.WARNING_LIGHT_WAVES,
	)
	kill(e)
	# Cleared by the hero: loot at its door, quiet for 3 waves, then awake again.
	a.on_found(v.id, true)
	check(
		game.command("attack_camp", {"camp": a.nid})["ok"] and game.hero.camp_target == a,
		"an awake lair can be attacked with the hero",
	)
	logs.clear()
	for g in a.alive():
		kill(g, game.hero)
	await frames(3)
	game.hero.camp_target = null
	var sacks := game.world.map_objects.filter(func(o: MapObject) -> bool: return o.data.get("sack", false))
	check(
		a.cleared and not a.awake and not a._glow.visible and a.quiet_until == 11 + Config.LAIR_QUIET_WAVES,
		"cleared, it sleeps (no glow) until wave %d" % (11 + Config.LAIR_QUIET_WAVES),
	)
	check(
		not sacks.is_empty()
		and Vector2(sacks.back().tile).distance_to(Vector2(a.door())) <= 1.5
		and not (sacks.back().data["reward"] as Dictionary).is_empty(),
		"it leaves a sack of loot at its door (%s)"
		% (str(sacks.back().data["reward"]) if not sacks.is_empty() else "none"),
	)
	check(logs.any(func(l: String) -> bool: return "cleared a monster lair" in l), "the log says so")
	check(
		w._share(11, 1.0, game.map.edge_spawns, v).all(func(sp: Dictionary) -> bool: return not sp.has("lair")),
		"a cleared lair sends nobody",
	)
	game.world.wake_lairs(13)
	check(b.awake and not a.awake, "wave 13: the next lair of the slice wakes up; the cleared one still sleeps")
	logs.clear()
	game.world.wake_lairs(14)
	check(
		a.awake and a.alive().size() == guards.size()
		and logs.any(func(l: String) -> bool: return "The crypt to the" in l and "woken up again" in l),
		"wave 14: it wakes up again, with new guards, and the log says so",
	)
	for l in [a, b]:
		for g in l.alive():
			kill(g)
	await clear_enemies()


# --- slimes ------------------------------------------------------------------------------------------

func _slimes(kind: String) -> Array:
	return get_tree().get_nodes_in_group(Groups.ENEMIES).filter(func(e: Enemy) -> bool:
		return e.kind == kind and not e.dead)


func _test_slimes() -> void:
	print("-- slimes")
	var s3 := EnemyData.find(&"slime3") as SlimeData
	var s2 := EnemyData.find(&"slime2") as SlimeData
	var s1 := EnemyData.find(&"slime1") as SlimeData
	check(
		s3.hp == 40.0 and s3.damage == EnemyData.find(&"orc").damage
		and s3.attack_cooldown == EnemyData.find(&"orc").attack_cooldown
		and s3.speed == EnemyData.find(&"orc").speed,
		"a big slime: 40 HP, an orc's blows and pace",
	)
	check(
		s3.hp == 2.0 * s2.hp and s2.hp == 2.0 * s1.hp and s3.damage == 2.0 * s2.damage
		and s2.damage == 2.0 * s1.damage,
		"each level has twice the HP and damage of the one below",
	)
	check(
		s1.speed > s2.speed and s2.speed == EnemyData.find(&"goblin").speed and s2.speed > s3.speed,
		"level 1 is fast, level 2 normal, level 3 slow",
	)
	check(
		[s3, s2, s1].all(func(d: SlimeData) -> bool: return not d.corpse and d.behavior == MeleeBehavior),
		"slimes leave no corpse (nothing to raise) and walk the roads like goblins and orcs",
	)
	check(
		s3.raid_chance == 1.0 and s2.raid_chance == 0.25 and s1.raid_chance == 0.1,
		"at the gate: a big slime always burns a hut, a slime a quarter, a small one a tenth of the time",
	)
	var first := 0
	for n in range(1, 30):
		if Config.wave_composition(n).has("slime3"):
			first = n
			break
	check(
		first == 4 and not Config.wave_composition(12).has("slime2")
		and not Config.wave_composition(12).has("slime1"),
		"big slimes march from wave 4 (%d); the smaller ones only come out of them" % first,
	)
	var art_ok := true
	var widths: Array[float] = []
	for lv in [3, 2, 1]:
		widths.append(Art.tex("unit_slime%d" % lv).get_width())
		for c in s3.colors:
			art_ok = art_ok and ResourceLoader.exists("res://art/unit_slime%d_%s.svg" % [lv, c])
	check(art_ok and Array(s3.colors) == ["red", "blue", "yellow", "green", "pink"], "every level in all 5 colours")
	check(
		widths[0] > widths[1] and widths[1] > widths[2],
		"the bigger the level, the bigger the sprite %s" % str(widths),
	)
	# The die: each colour about a fifth of the time.
	var counts := {}
	for i in 500:
		var e: Enemy = Enemy.new()
		e.setup(game, [Vector2i(game.player_village.center)] as Array[Vector2i], 1.0, "slime3")
		counts[e.look.color] = counts.get(e.look.color, 0) + 1
		e.free()
	check(
		counts.size() == 5 and counts.values().all(func(n: int) -> bool: return n > 60 and n < 140),
		"each spawned slime rolls its colour, all equally likely %s" % str(counts),
	)
	var shares := {}
	for kind in ["slime3", "slime2", "slime1", "goblin"]:
		var e: Enemy = Enemy.new()
		e.setup(game, [Vector2i(game.player_village.center)] as Array[Vector2i], 1.0, kind)
		var hits := 0
		for i in 4000:
			hits += 1 if game.raid_roll(e) else 0
		shares[kind] = hits / 4000.0
		e.free()
	check(
		shares["slime3"] == 1.0 and shares["goblin"] == 1.0
		and absf(shares["slime2"] - 0.25) < 0.04 and absf(shares["slime1"] - 0.1) < 0.03,
		"the gate roll: big slime always, slime ~25 %%, small slime ~10 %% %s" % str(shares),
	)

	# A big slime splits into 2 slimes, each into 2 small ones; those just die.
	await clear_corpses()
	var at := Vector2(road_out(8))
	var big := spawn("slime3", at, 1.0, true)
	await frames(2)
	check(
		big.look.color in (EnemyData.find(&"slime3") as SlimeData).colors
		and big.sprite.texture == Art.tex("unit_slime3_" + big.look.color),
		"it shows its colour (%s)" % big.look.color,
	)
	var col := big.look.color
	var big_pos := big.grid_pos
	var big_target := big.target_village
	var alive0: int = game.waves._alive
	var gold0 := int(game.economy.amount("gold"))
	big.take_damage(1e9, game.hero)
	await frames(2)
	var mids := _slimes("slime2")
	var in_colour := func(e: Enemy) -> bool:
		return e.look.color == col and e.sprite.texture == Art.tex("unit_slime2_" + col)
	check(mids.size() == 2 and mids.all(in_colour), "slain, it splits into 2 slimes of its colour")
	var walks_on := func(e: Enemy) -> bool:
		return e.grid_pos.distance_to(big_pos) < 0.6 and e.path.size() >= 2 and e.target_village == big_target
	check(
		mids.all(walks_on) and mids[0].grid_pos.distance_to(mids[1].grid_pos) > 0.2,
		"side by side where it died, walking on along its road",
	)
	check(
		game.waves._alive == alive0 + 1 and game.corpses.corpses.is_empty()
		and int(game.economy.amount("gold")) - gold0 == EnemyData.find(&"slime3").scaled_gold_on_kill(),
		"both count for the wave; no corpse; the kill pays %d gold"
		% EnemyData.find(&"slime3").scaled_gold_on_kill(),
	)
	check(logs.any(func(l: String) -> bool: return "splits into" in l), "the split is logged")
	for m: Enemy in mids:
		m.take_damage(1e9, game.hero)
	await frames(2)
	var smalls := _slimes("slime1")
	check(
		smalls.size() == 4 and smalls.all(func(e: Enemy) -> bool: return e.look.color == col)
		and game.waves._alive == alive0 + 3,
		"each slime splits into 2 small slimes (4, same colour)",
	)
	for m: Enemy in smalls:
		m.take_damage(1e9, game.hero)
	await frames(2)
	check(
		_slimes("slime1").is_empty() and _slimes("slime2").is_empty()
		and game.corpses.corpses.is_empty() and game.waves._alive == alive0 - 1,
		"small slimes just die: no split, no corpse; all gone, the wave is clear of them",
	)

	# At the gate: a big slime burns a hut; the smaller ones may melt away.
	# Whoever lives in a burned hut dies: enough people, so the village stands.
	game.economy.add("food", 300)
	while game.population.count() < 6 and not game.population.free_homes().is_empty():
		game.population.recruit("builder")
	for kind in ["slime1", "slime2", "slime3"]:
		var huts := game.player_village.intact_huts().size()
		var n_logs := logs.size()
		var e := spawn(kind, Vector2(road_out(2)), 1.0, true)
		# An open gate: breaking in is siege_bot's
		(game.map.building_at(game.player_village.gates[0]) as Building).take_damage(1e6)
		var t := 0.0
		while is_instance_valid(e) and not e.dead and t < 20.0:
			await wait(0.25)
			t += 0.25
		await frames(2)
		var lost := huts - game.player_village.intact_huts().size()
		var melted := logs.slice(n_logs).any(func(l: String) -> bool: return "melted away" in l)
		var ok := lost == 1 and not melted if kind == "slime3" else (lost == 1) != melted
		check(
			(not is_instance_valid(e) or e.dead) and ok,
			"%s at the gate: %d hut%s destroyed%s"
			% [kind, lost, "" if lost == 1 else "s", " (it melted away)" if melted else ""],
		)
	check(_slimes("slime2").is_empty() and _slimes("slime1").is_empty(), "nothing splits at the gate")

	var lib := Library.entries("enemies")
	var bigs := lib.filter(func(d: Dictionary) -> bool: return "slime" in str(d["name"]).to_lower())
	var e3: Dictionary = bigs[0] if bigs.size() == 1 else {}
	check(
		bigs.size() == 1 and e3["name"] == "Slime" and e3["art"] == "unit_slime3",
		"the library has one entry, \"Slime\", showing the big slime",
	)
	check(
		e3.get("text", "") == "Slain, it splits into two smaller slimes, and each of those into two more."
		and ("HP %s" % Library._n(EnemyData.find(&"slime3").scaled_hp())) in "\n".join(e3.get("facts", [])),
		"its text only tells of the split; its numbers are the big slime's",
	)



# --- spiders (docs/enemies-design.md §10.9) -----------------------------------------------------------

func _of_kind(kind: String) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if (node as Enemy).kind == kind and not node.dead:
			out.append(node)
	return out


func _test_spiders() -> void:
	var necro := EnemyData.find(&"necromancer") as NecromancerData
	print("-- spiders")
	await clear_enemies()
	await clear_corpses()
	var sm := EnemyData.find(&"spider_mother") as SpiderMotherData
	var egg_cfg := EnemyData.find(&"spider_egg") as EggData
	var sl := EnemyData.find(&"spiderling")
	check(
		sm.hp == 90.0 and sm.hp > EnemyData.find(&"orc").hp
		and sm.speed < EnemyData.find(&"orc").speed and sm.behavior == SpiderMotherBehavior,
		"a spider mother: more HP than an orc (90), slower",
	)
	check(
		sm.corpse and sm.collect.gold > 0 and sm.collect.food == 0 and sm.resist.holy == 0.75,
		"her corpse brings gold, no food; holy x0.75 (Wilderness)",
	)
	check(
		not sl.corpse and sl.raid_chance == 0.0 and sl.speed == 1.8
		and sl.behavior == MeleeBehavior and sl.siege > 0.0 and sl.gold_on_kill == 1,
		"spiderlings: goblin-like, break walls, burn no huts, no corpse, 1 gold",
	)
	check(
		sl.hp <= 2.0 * EnemyData.find(&"rat").hp
		and sl.damage <= 3.0 * EnemyData.find(&"rat").damage
		and sl.speed < EnemyData.find(&"rat").speed,
		"a spiderling is about a rat's strength (and rats stay the fastest)",
	)
	check(
		egg_cfg.hp == 1.0 and egg_cfg.fixed_hp and not egg_cfg.library and egg_cfg.entry == EnemyData.Entry.NONE,
		"an egg: 1 HP, fixed; no library entry of its own",
	)
	var first := 0
	for n in range(1, 30):
		if Config.wave_composition(n).has("spider_mother"):
			first = n
			break
	check(
		first == 9 and "spider_mother" in LairThemeData.find(&"lair_tree").kinds,
		"spider mothers march from wave 9 (%d) and come out of hollow trees" % first,
	)
	var caps := [9, 13, 14, 19, 24].map(func(n: int) -> int: return Config.wave_max_count("spider_mother", n))
	check(
		caps == [2, 2, 3, 4, 5] and Config.wave_max_count("goblin", 30) == -1
		and Config.wave_max_count("leviathan", 40) == 2,
		"at most 2 a wave, one more every 5 waves (waves 9/13/14/19/24: %s)" % str(caps),
	)
	var art_ok := true
	for a in [
		"unit_spider_mother",
		"corpse_spider_mother",
		"unit_spiderling",
		"unit_spider_egg",
		"unit_spider_egg_shell",
	]:
		art_ok = art_ok and ResourceLoader.exists("res://art/%s.svg" % a)
	check(
		art_ok and Art.tex("unit_spider_mother").get_width() > Art.tex("unit_orc").get_width(),
		"art for mother, corpse, spiderling, egg and shell; she is bigger than an orc",
	)

	# On her way she lays a clutch every lay_every s, without stopping.
	var alive0: int = game.waves._alive
	var m := spawn("spider_mother", Vector2(road_out(20)), 1.0, true)
	var mb := m.behavior as SpiderMotherBehavior
	# Slow, so she stays out on the road through all of this
	m.speed = 0.25
	m.base_speed = 0.25
	await frames(2)
	var lay_r := float(sm.lay_near)
	# Level 3: the top without the Fortifications advancements
	var wt3 := (BuildingData.find(&"wall_tower") as TowerData).range_at(3)
	check(
		lay_r > wt3 and lay_r < wt3 + 1.0 and float(sm.lay_every) == 15.0,
		"she lays her first clutch within %s tiles of a manned post (a level 3 wall tower: %.1f), then every %s s"
		% [sm.lay_near, wt3, sm.lay_every],
	)
	check(
		not mb.started and _of_kind("spider_egg").is_empty() and not SpiderMotherBehavior.post_near(m, lay_r),
		"far out on the road, with no manned post near, she lays nothing",
	)
	var towers := game.world.towers()
	towers.sort_custom(func(a: Building, b: Building) -> bool:
		return Vector2(a.tile).distance_to(m.grid_pos) > Vector2(b.tile).distance_to(m.grid_pos))
	# The one farthest from her
	var tw := towers[0] as Tower
	var ar := game.army.recruit("archer")
	game.army.station(ar, tw)
	await require_until(func() -> bool: return ar.state == MilitaryUnit.State.STATIONED, 60.0)
	var road_pos := m.grid_pos
	m.grid_pos = Vector2(tw.tile) + Vector2(lay_r - 0.3, 0.0)
	var by_manned := SpiderMotherBehavior.post_near(m, lay_r)
	m.grid_pos = Vector2(tw.tile) + Vector2(lay_r + 0.3, 0.0)
	var beyond := SpiderMotherBehavior.post_near(m, lay_r)
	game.army.unstation(ar)
	m.grid_pos = Vector2(tw.tile) + Vector2(lay_r - 0.3, 0.0)
	var by_empty := SpiderMotherBehavior.post_near(m, lay_r)
	m.grid_pos = road_pos
	check(
		by_manned and not beyond and not by_empty,
		"a manned tower counts within %s tiles (%s), not beyond (%s), an empty one not (%s)"
		% [sm.lay_near, by_manned, beyond, by_empty],
	)
	check(not mb.started and _of_kind("spider_egg").is_empty(), "still nothing laid on the road")
	mb.started = true
	mb._lay = 0.01
	await frames(3)
	var eggs := _of_kind("spider_egg")
	check(eggs.size() >= 4 and eggs.size() <= 6, "she lays a clutch of 4-6 eggs (%d)" % eggs.size())
	var laid_round := func(e: Enemy) -> bool:
		return e.grid_pos.distance_to(m.grid_pos) < 1.2 and e.max_hp == 1.0 and e.hp == 1.0
	check(eggs.all(laid_round), "around her, each with 1 HP")
	check(game.waves._alive == alive0 + 1 + eggs.size(), "the eggs count for the wave")
	var villager: Civilian = game.population.civilians[0]
	var vpos := villager.grid_pos
	var lone := spawn("spider_egg", Vector2(road_out(3)))
	villager.grid_pos = lone.grid_pos + Vector2(0.5, 0.0)
	var scared_by_egg := villager.enemy_nearby()
	villager.grid_pos = vpos
	kill(lone)
	check(
		not mb.waiting() and m.moving and absf(mb._lay - float(sm.lay_every)) < 0.5,
		"on her way she doesn't stop for them; the next clutch in %s s" % sm.lay_every,
	)
	var hard := Enemy.new()
	hard.setup(game, [Vector2i(game.player_village.center)] as Array[Vector2i], 50.0, "spider_egg")
	check(hard.max_hp == 1.0, "an egg has 1 HP whatever the wave")
	hard.free()
	# Towers go for eggs last.
	var gob := spawn("goblin", eggs[0].grid_pos + Vector2(0.3, 0.0))
	var post := game.world.towers()[0]
	var near := MilitaryBehavior.enemies_near(post, 1000.0)
	var low := near.map(func(e: Enemy) -> bool: return e.low_priority())
	var first_low := low.find(true)
	check(
		near.has(gob) and first_low > near.find(gob) and not low.slice(first_low).has(false),
		"towers pick real enemies before eggs",
	)
	kill(gob)
	await clear_corpses()
	# The eggs wobble before they hatch, then a spiderling comes out of each.
	var wobbled := false
	var t := 0.0
	var hatch_t := float(egg_cfg.hatch_time)
	while t < hatch_t + 1.0 and not eggs.all(func(e: Enemy) -> bool: return _egg(e).shell):
		if eggs.any(func(e: Enemy) -> bool: return not _egg(e).shell and absf(e.sprite.rotation) > 0.05):
			wobbled = true
		await wait(0.1)
		t += 0.1
	check(wobbled, "eggs wobble before they hatch")
	await frames(2)
	var lings := _of_kind("spiderling")
	check(
		eggs.all(func(e: Enemy) -> bool:
			return (
					is_instance_valid(e) and _egg(e).shell and not e.is_in_group(Groups.ENEMIES)
					and e.sprite.texture == Art.tex("unit_spider_egg_shell")
			)),
		"hatched, each egg is a broken shell nothing can target",
	)
	check(
		lings.size() == eggs.size()
		and lings.all(func(e: Enemy) -> bool: return e.path.size() >= 2 and e.target_village == m.target_village),
		"a spiderling out of every egg (%d), walking to the village" % lings.size(),
	)
	check(game.waves._alive == alive0 + 1 + lings.size(), "the spiderlings count for the wave instead of the eggs")
	villager.grid_pos = lings[0].grid_pos + Vector2(0.5, 0.0)
	var scared_by_ling := villager.enemy_nearby()
	villager.grid_pos = vpos
	check(not scared_by_egg and scared_by_ling, "villagers don't run from eggs, only from what hatches")
	check(
		lings.all(func(e: Enemy) -> bool: return absf(e.hp_scale - m.hp_scale) < 0.001),
		"as strong as their mother's wave",
	)
	await wait(float(egg_cfg.shell_time) + 1.0)
	check(
		eggs.all(func(e) -> bool: return not is_instance_valid(e)),
		"the shells are gone after %s s" % egg_cfg.shell_time,
	)
	for e in lings:
		kill(e, game.hero)
	await frames(2)
	check(game.corpses.corpses.is_empty(), "spiderlings leave no corpse")

	# Hurt with too few of her young around: she stops, lays and waits.
	mb._lay = 99.0
	mb._alarm_cd = 0.0
	m.take_damage(1.0, game.hero)
	await frames(3)
	eggs = _of_kind("spider_egg")
	var pos := m.grid_pos
	check(
		eggs.size() >= 4 and mb.waiting(),
		"attacked with no young near, she lays a clutch (%d) and guards it" % eggs.size(),
	)
	await wait(hatch_t * 0.6)
	check(m.grid_pos.distance_to(pos) < 0.05 and mb.waiting(), "she stays by her eggs until they hatch")
	# Hit again while waiting (cooldown): no second clutch.
	var n_eggs := eggs.size()
	m.take_damage(1.0, game.hero)
	await frames(3)
	check(_of_kind("spider_egg").size() == n_eggs, "no new clutch while she waits / cools down")
	await require_until(func() -> bool: return not mb.waiting(), hatch_t + 2.0)
	await wait(1.0)
	check(m.grid_pos.distance_to(pos) > 0.1, "hatched: she walks on")
	for e in _of_kind("spiderling"):
		kill(e, game.hero)
	await frames(2)
	# Surrounded by her young, a hit makes her lay nothing.
	var guards: Array[Enemy] = []
	for i in int(sm.guard_count):
		guards.append(spawn("spiderling", m.grid_pos + Vector2(0.3 * i - 0.3, 0.4)))
	mb._alarm_cd = 0.0
	m.take_damage(1.0, game.hero)
	await frames(3)
	check(
		SpiderMotherBehavior.guards(m) >= int(sm.guard_count)
		and _of_kind("spider_egg").is_empty() and not mb.waiting(),
		"surrounded by her young (%d), a hit doesn't make her lay" % SpiderMotherBehavior.guards(m),
	)
	for e in guards:
		kill(e, game.hero)
	await frames(2)
	# Smashing the clutch ends her wait.
	mb._alarm_cd = 0.0
	m.take_damage(1.0, game.hero)
	await frames(3)
	eggs = _of_kind("spider_egg")
	var gold0 := int(game.economy.amount("gold"))
	var alive1: int = game.waves._alive
	for e in eggs:
		e.take_damage(1.0, game.hero)
	await frames(3)
	check(
		not mb.waiting() and game.corpses.corpses.is_empty()
		and game.waves._alive == alive1 - eggs.size()
		and int(game.economy.amount("gold")) == gold0,
		"smashed eggs (one hit each): no corpse, no gold, she stops waiting",
	)
	# Laid out (max_clutches, timed and alarmed together): no more clutches.
	var laid := mb.clutches
	mb.clutches = int(sm.max_clutches)
	mb._lay = 0.01
	await frames(3)
	var timed_out := _of_kind("spider_egg").is_empty()
	mb._alarm_cd = 0.0
	m.take_damage(1.0, game.hero)
	await frames(3)
	check(
		laid == 3 and int(sm.max_clutches) == 5 and timed_out
		and _of_kind("spider_egg").is_empty() and not mb.waiting(),
		"she counts every clutch (%d so far) and lays no more after %s, timed or alarmed" % [laid, sm.max_clutches],
	)
	# Killed: a corpse with gold only.
	kill(m, game.hero)
	await frames(2)
	var corpse: Corpse = null
	for c in game.corpses.corpses:
		if c.kind == "spider_mother":
			corpse = c
	check(corpse != null, "she leaves a corpse")

	# Raised by a necromancer she lays undead eggs; their spiderlings are undead too.
	var nec := spawn("necromancer", corpse.grid_pos + Vector2(0.5, 0.0))
	var risen := game.waves.raise_corpse(corpse, nec)
	kill(nec)
	await frames(2)
	var rb := risen.behavior as SpiderMotherBehavior
	risen.speed = 0.0
	await frames(3)
	eggs = _of_kind("spider_egg")
	check(
		eggs.size() >= 4 and absf(rb._lay - float(sm.lay_every)) < 0.5 and rb.clutches == 1,
		"raised, she lays a clutch at once (%d eggs; counted afresh: %d), the next in %s s (%.1f)"
		% [eggs.size(), rb.clutches, sm.lay_every, rb._lay],
	)
	check(float(sm.lay_every) < float(necro.raise_decay), "raised, she lays at least once more before she drains away")
	var unholy_egg := func(e: Enemy) -> bool:
		return e.is_undead() and e.is_unholy() and Soldier.hunt_class(e) == "unholy"
	check(
		risen.is_raised() and rb != null and eggs.size() >= 4 and eggs.all(unholy_egg),
		"a raised mother lays undead eggs: unholy, the Inquisitor hunts them",
	)
	var hp0 := eggs[0].hp
	eggs[0].take_damage(0.1, null, Damage.Category.HOLY)
	check(
		absf((hp0 - eggs[0].hp) - 0.1 * 0.75 * float(necro.raised_holy)) < 0.001,
		"holy damage hurts undead eggs x%s more" % necro.raised_holy,
	)
	await require_until(
		func() -> bool: return eggs.all(func(e: Enemy) -> bool: return not is_instance_valid(e) or _egg(e).shell),
		hatch_t + 2.0,
	)
	await frames(2)
	lings = _of_kind("spiderling")
	var undead_ling := func(e: Enemy) -> bool:
		return e.is_undead() and not e.is_raised() and e.decay == null and Soldier.hunt_class(e) == "unholy"
	check(not lings.is_empty() and lings.all(undead_ling), "their spiderlings are undead (unholy, no drain)")
	hp0 = lings[0].hp
	lings[0].take_damage(1.0, null, Damage.Category.HOLY)
	check(
		absf((hp0 - lings[0].hp) - 0.75 * float(necro.raised_holy)) < 0.001,
		"holy damage hurts undead spiderlings x%s more" % necro.raised_holy,
	)
	var plain := spawn("spiderling", Vector2(road_out(12)))
	check(Soldier.hunt_class(plain) == "" and not plain.is_unholy(), "an ordinary spiderling isn't unholy")
	await clear_enemies()

	# At the gate a spiderling burns nothing: it scuttles off.
	var huts := game.player_village.intact_huts().size()
	var n_logs := logs.size()
	var ling := spawn("spiderling", Vector2(road_out(2)), 1.0, true)
	(game.map.building_at(game.player_village.gates[0]) as Building).take_damage(1e6)
	await require_until(when_gone(ling, func(x: Object) -> bool: return x.dead), 20.0)
	await frames(2)
	check(
		game.player_village.intact_huts().size() == huts
		and logs.slice(n_logs).any(func(l: String) -> bool: return "scuttled off" in l),
		"a spiderling that gets in burns no hut: it scuttles off",
	)

	var lib := Library.entries("enemies")
	var names := lib.map(func(d: Dictionary) -> String: return d["name"])
	check(
		"Spider mother" in names and "Spiderling" in names and not ("Spider egg" in names),
		"the library has the spider mother and the spiderling (eggs are part of her entry)",
	)
	var facts := "\n".join(lib[names.find("Spider mother")]["facts"])
	check("Lays 4-6 eggs" in facts and "from wave 9" in facts, "her entry tells of the eggs and her wave")


# --- the wrathwood (docs/enemies-design.md §10.10) ---------------------------------------------------

## Trees near `f`'s camp that can wake (a chance above 0), nobody has chopped
## yet and he can stand next to, nearest first.
func _wakeable_trees(f: Forester) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var w := game.world
	for t: Vector2i in game.map.props:
		if (
				w.is_tree(t) and game.wrathwoods.chance(f.village, t) > 0.0 and w.tree_progress(t) == 0.0
				and Vector2(t).distance_to(Vector2(f.camp.tile)) <= Config.FORESTER_SEARCH_RADIUS
		):
			for n in MapData.neighbors4(t):
				if w.pathing.is_walkable(n) and w.pathing.can_reach(f.village.center, n):
					out.append(t)
					break
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a).distance_to(Vector2(f.camp.tile)) < Vector2(b).distance_to(Vector2(f.camp.tile)))
	return out


## `f` starts chopping the tree on `t` (standing next to it, out of the village).
func _chop(f: Forester, t: Vector2i) -> void:
	f._release_tree()
	f.tree = t
	game.world.claim_tree(t, f)
	f.carrying = 0
	f.visible = true
	f.evading = false
	f.set_grid_pos(Vector2(f._stand_tile()))
	f._set_home(false)
	f.state = Forester.State.CHOPPING
	f._timer = Config.FORESTER_CHOP_SESSION


func _test_wrathwood() -> void:
	print("-- wrathwood")
	await clear_enemies()
	await clear_corpses()
	var lt := EnemyData.find(&"wrathwood") as WrathwoodData
	var cfg := EnemyData.find(&"wrathwood") as WrathwoodData
	var trees := game.wrathwoods
	var v := game.player_village
	var wave0: int = game.waves.wave
	check(
		AttackData.find(&"fireball").category == Damage.Category.FIRE
		and AttackData.find(&"orb").category == Damage.Category.MAGICAL,
		"fire is a damage category of its own: fireballs do fire damage, orbs stay magical",
	)
	var water_fire := func(k: String) -> bool: return EnemyData.find(k).resist.fire == 0.5
	check(
		lt.resist.fire == 2.0 and lt.resist.projectile == 0.5
		and ["crab", "siren", "leviathan", "octopus", "octopus_arm"].all(water_fire),
		"a wrathwood takes x2 fire and x0.5 projectiles; water monsters x0.5 fire",
	)
	check(
		int(lt.gold_on_kill) == 35 and int(lt.collect.materials) == 40
		and int(lt.collect.gold) == 0 and int(lt.collect.food) == 0 and not lt.revivable,
		"35 gold a kill; its log: 40 building material, nothing else, and it can't be raised",
	)
	check(
		EnemyData.find(&"wrathwood").wave_mix == null and not Config.wave_composition(40).has("wrathwood"),
		"it never comes with a wave",
	)
	var art_ok := true
	for a in ["unit_wrathwood", "unit_wrathwood_grip", "corpse_wrathwood"]:
		art_ok = art_ok and ResourceLoader.exists("res://art/%s.svg" % a)
	check(
		art_ok and Art.tex("unit_wrathwood").get_height() > Art.tex("unit_orc").get_height(),
		"art for it, its root grip and its log; it towers over an orc",
	)
	trees.allowed = true

	# The odds.
	var kinds := {}
	for t: Vector2i in game.map.props:
		kinds[game.map.props[t]] = t
	trees.felled[v.id] = 0
	if kinds.has("tree_oak"):
		check(is_equal_approx(trees.chance(v, kinds["tree_oak"]), 0.015), "an oak wakes with 1.5 %")
	if kinds.has("tree_pine_0"):
		check(is_equal_approx(trees.chance(v, kinds["tree_pine_0"]), 0.003), "a pine with 0.3 %")
	if kinds.has("tree_dead"):
		trees.felled[v.id] = 50
		check(trees.chance(v, kinds["tree_dead"]) == 0.0, "a dead tree never, whatever was felled")
	if kinds.has("tree_oak"):
		trees.felled[v.id] = 20
		check(
			is_equal_approx(trees.chance(v, kinds["tree_oak"]), 0.015 + 20 * float(cfg.remember)),
			"the forest remembers: +%s %% for each tree felled" % Library._n(float(cfg.remember) * 100.0),
		)
		trees.felled[v.id] = 1000
		check(
			is_equal_approx(trees.chance(v, kinds["tree_oak"]), float(cfg.max_chance)),
			"at most %s %%" % Library._n(float(cfg.max_chance) * 100.0),
		)
	trees.felled[v.id] = 0
	game.waves.wave = int(cfg.from_wave) - 1
	check(not trees.may_wake(v), "none before wave %d" % int(cfg.from_wave))
	game.waves.wave = int(cfg.from_wave)
	check(trees.may_wake(v), "from wave %d on" % int(cfg.from_wave))

	# A tree already chopped at doesn't roll; felling it counts for the forest's memory.
	var f := ensure_role("forester") as Forester
	check(f != null and is_instance_valid(f.camp), "a forester with his camp")
	if f == null or not is_instance_valid(f.camp):
		return
	var cands := _wakeable_trees(f)
	check(cands.size() >= 2, "trees near the camp that can wake (%d)" % cands.size())
	if cands.size() < 2:
		return
	trees.always = true
	var t1 := cands[1]
	game.world._chopped[t1] = game.world.tree_chop_time(t1) - 0.05
	_chop(f, t1)
	await frames(10)
	check(
		not game.world.is_tree(t1) and trees.of_village(v) == null and trees.felled[v.id] == 1,
		"a tree already chopped at falls as ever, and counts as felled (%d)" % trees.felled[v.id],
	)

	# The first blow on a fresh tree: it wakes.
	var t0 := cands[0]
	var art := str(game.map.props[t0])
	var alive0: int = game.waves._alive
	var n_logs := logs.size()
	_chop(f, t0)
	await frames(3)
	var e := trees.of_village(v)
	var b := e.behavior as WrathwoodBehavior if e else null
	check(
		e != null and e.grid_pos.distance_to(Vector2(t0)) < 0.01 and not game.world.is_tree(t0)
		and game.map.terrain[game.map.index(t0)] == MapData.Terrain.GRASS,
		"at the first blow the tree wakes: meadow where it stood, a wrathwood on it",
	)
	if e == null:
		trees.always = false
		return
	check(
		b.forester == f and b.camp == f.camp and b.home == t0 and b.state == WrathwoodBehavior.State.WAKING,
		"it is after the forester and his camp; its old tile is its home",
	)
	check(e.wild() and game.waves._alive == alive0 and game.waves.enemies_left() == 0, "it counts for no wave")
	check(
		logs.slice(n_logs).any(func(l: String) -> bool: return "woke up as a wrathwood" in l and f.label() in l),
		"logged: it woke up, and whom it is after",
	)
	check(
		e.fx.has(Enemy.FX_WAKE) and e.sprite.texture == Art.tex(art),
		"while it wakes it still looks like its tree (%s)" % art,
	)
	check(f.state == Forester.State.GOING_HOME, "the forester runs")
	check(
		absf(e.hp_scale - pow(Config.WAVE_HP_GROWTH, game.waves.wave - 1)) < 0.001 and not trees.may_wake(v),
		"as strong as the wave's enemies; one at a time",
	)
	var still := e.grid_pos
	await wait(float(lt.wake_time) * 0.6)
	check(e.grid_pos == still and absf(e.sprite.rotation) > 0.0, "it shudders where it stands while it wakes")
	await require_until(func() -> bool: return b.state != WrathwoodBehavior.State.WAKING, 5.0)
	await frames(2)
	check(not e.fx.has(Enemy.FX_WAKE) and e.sprite.texture == Art.tex("unit_wrathwood"), "awake: out of its tree")
	check(
		b.state == WrathwoodBehavior.State.CHASE
		or (b.state == WrathwoodBehavior.State.CAMP and not f.is_exposed()),
		"after the forester (or, him home already, his camp: state %d)" % b.state,
	)

	# Chase, then the camp.
	var camp := b.camp
	await require_until(func() -> bool: return b.state != WrathwoodBehavior.State.CHASE, 90.0)
	check(
		b.state == WrathwoodBehavior.State.CAMP and (not f.is_exposed() or f.dead),
		"the forester is home (or dead): it turns to his camp",
	)
	await require_until(func() -> bool: return camp.devastated, 120.0)
	check(camp.devastated, "it smashes the camp (devastated)")
	await frames(3)
	check(b.state == WrathwoodBehavior.State.WANDER, "then it wanders about")
	b.wander_left = 0.05
	await require_until(func() -> bool: return b.state == WrathwoodBehavior.State.GUARD, 120.0)
	check(
		b.state == WrathwoodBehavior.State.GUARD
		and e.grid_pos.distance_to(Vector2(t0)) < 0.1 and b.boost_left > 0.0,
		"back on its old tile it guards it, healing faster for a while",
	)

	# Regrowth.
	await wait(0.6)
	b.boost_left = 0.0
	e.hp = e.max_hp * 0.5
	await wait(1.0)
	var gain := (e.hp - e.max_hp * 0.5) / e.max_hp
	check(
		WrathwoodBehavior._trees_near(e, float(lt.regrow_radius)) and gain > 0.03 and gain < 0.06,
		"near trees it heals about %s %% of its HP a second (%.1f %%)"
		% [Library._n(float(lt.regrow) * 100.0), gain * 100.0],
	)
	b.boost_left = 5.0
	e.hp = e.max_hp * 0.5
	await wait(1.0)
	gain = (e.hp - e.max_hp * 0.5) / e.max_hp
	check(gain > 0.065, "with the home boost, twice that (%.1f %%)" % (gain * 100.0))

	# Its territory, the root grip, and its leash.
	var h := game.hero
	h.add_to_group(Groups.MELEE_DEFENDERS)
	h.hp = h.max_hp()
	h.set_grid_pos(Vector2(t0) + Vector2(1.0, 0.5))
	b._grip = 0.0
	await frames(3)
	check(
		b._held.has(h) and h.is_forced() and e.fx.has(Enemy.FX_GRIP) and e.fx.has(Enemy.FX_CAST)
		and e.sprite.texture == Art.tex("unit_wrathwood_grip"),
		"roots hold whoever is close (the hero) in place; it plunges its arms into the ground",
	)
	var hp0: float = h.hp
	await wait(float(lt.grip_time) + 1.0)
	check(
		b._foe == h and h.hp < hp0 and not b._held.has(h) and not e.fx.has(Enemy.FX_GRIP),
		"it fights the intruder in its territory; the roots let go after %s s" % lt.grip_time,
	)
	h.set_grid_pos(Vector2(t0) + Vector2(float(lt.leash) + 3.0, 0.0))
	await wait(0.5)
	check(b._foe == null, "it doesn't follow beyond its leash")
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.hp = h.max_hp()
	h.set_grid_pos(Vector2(v.center))

	# Fire and arrows.
	var hp1 := e.hp
	e.take_damage(10.0, null, Damage.Category.FIRE)
	var by_fire := hp1 - e.hp
	hp1 = e.hp
	e.take_damage(10.0, null, Damage.Category.PROJECTILE)
	check(
		is_equal_approx(by_fire, 20.0) and is_equal_approx(hp1 - e.hp, 5.0),
		"fire hurts it twice as much, arrows half",
	)

	# Killed: gold, a log, and quiet for a few waves.
	var gold0 := int(v.economy.amount("gold"))
	n_logs = logs.size()
	var kills0 := game.stats.value(v.id, "kills")
	kill(e, game.hero)
	await frames(2)
	check(game.stats.value(v.id, "kills") == kills0 + 1.0, "a wrathwood the hero kills counts for her village")
	var paid_line := "+%d gold" % lt.scaled_gold_on_kill()
	check(logs.slice(n_logs).any(func(l: String) -> bool: return "wrathwood has fallen" in l and paid_line in l),
			"logged with its gold")
	var log_corpse: Corpse = null
	for c in game.corpses.corpses:
		if c.kind == "wrathwood":
			log_corpse = c
	check(
		int(v.economy.amount("gold")) - gold0 == EnemyData.find(&"wrathwood").scaled_gold_on_kill(),
		"killed: %d gold" % (int(v.economy.amount("gold")) - gold0),
	)
	check(log_corpse != null and not log_corpse.revivable, "it leaves a log of living wood no necromancer can raise")
	check(
		trees.calm_until[v.id] == game.waves.wave + int(cfg.quiet_waves) and not trees.may_wake(v),
		"no other for %d waves" % int(cfg.quiet_waves),
	)
	var g := ensure_role("gatherer") as Gatherer
	var res0 := [v.economy.amount("gold"), v.economy.amount("food"), v.economy.amount("materials")]
	g.job.carried.assign(["wrathwood"])
	g.job._deliver()
	check(
		is_equal_approx(v.economy.amount("materials") - res0[2], float(lt.collect.materials))
		and v.economy.amount("gold") == res0[0] and v.economy.amount("food") == res0[1],
		"brought home, the log pays 40 building material, no gold or food",
	)
	await clear_corpses()

	# Debug: wake one now.
	trees.always = false
	var r: Dictionary = game.command("debug", {"what": "spawn", "kind": "wrathwood"})
	var e2 := trees.of_village(v)
	check(r["ok"] and e2 != null, "Debug: Spawn enemy wakes a wrathwood (%s)" % str(r))
	# Killed by no village: nobody is paid.
	_check_unpaid_wrathwood(e2, null, "nobody")
	await clear_corpses()
	game.command("debug", {"what": "spawn", "kind": "wrathwood"})
	_check_unpaid_wrathwood(trees.of_village(v), spawn("goblin", Vector2(v.center)), "an enemy")
	await clear_enemies()
	await clear_corpses()

	var lib := Library.entries("enemies")
	var names := lib.map(func(d: Dictionary) -> String: return d["name"])
	var facts := "\n".join(lib[names.find("Wrathwood")]["facts"]) if names.has("Wrathwood") else ""
	check(
		"Never in a wave" in facts and "40 building material" in facts and "Takes 2 x fire damage" in facts,
		"the library has it, with its waking, its log and its fire weakness",
	)
	trees.calm_until[v.id] = 0
	trees.allowed = false
	game.waves.wave = wave0


## A killer freed before its kill counts (a tower torn down meanwhile): "other"
## for the village the raider `e` marches on, without an engine error. Each call
## has its own lambda, since an engine error ends the function it happens in.
func _check_freed_killer(e: Enemy, v: Village) -> void:
	var others0 := game.stats.value(v.id, "kill_by.other")
	var hp0 := e.mount_hp()
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	(func() -> void: game.stats.on_kill(e, _freed_node())).call()
	var counted := game.stats.value(v.id, "kill_by.other") - others0
	(func() -> void: e.mount.hurt(1.0, _freed_node(), Damage.Category.PURE)).call()
	var lost := hp0 - e.mount_hp()
	(func() -> void: e.dismount(_freed_node(), true)).call()
	OS.remove_logger(errors)
	check(
		errors.seen.is_empty() and counted == 1.0,
		"a kill by someone freed since counts as 'other' (%s)" % str(errors.seen))
	check(is_equal_approx(lost, 1.0), "a mount takes a hit from someone freed since (%.1f HP)" % lost)
	check(
		not e.is_mounted() and game.stats.value(v.id, "kill_by.other") == others0 + 2.0,
		"a mount slain by someone freed since falls and counts as 'other'")
	kill(e)


func _freed_node() -> Variant:
	var node := Node.new()
	node.free()
	return node


## `killer`, who has no village, kills the wrathwood `e`: no gold, no gold text,
## no coin, no gold in the log; the log of wood and the quiet waves all the same.
func _check_unpaid_wrathwood(e: Enemy, killer: Node, who: String) -> void:
	check(e != null, "a wrathwood for %s to kill" % who)
	if e == null:
		return
	var v := game.player_village
	var gold0 := v.economy.amount("gold")
	var kills0 := game.stats.value(v.id, "kills")
	var n_logs := logs.size()
	var n_corpses := game.corpses.corpses.size()
	game.wrathwoods.calm_until[v.id] = 0
	var feedback := _kill_feedback(e, killer)
	check(e.dead and v.economy.amount("gold") == gold0 and not feedback.has("gold text") and not feedback.has("coin"),
			"a wrathwood killed by %s pays nobody: no gold, no gold text, no coin" % who)
	check(game.stats.value(v.id, "kills") == kills0, "and counts for no village's kills")
	var fallen := logs.slice(n_logs).filter(func(l: String) -> bool: return "wrathwood has fallen" in l)
	check(fallen.size() == 1 and "gold" not in fallen[0], "its log line names no gold (%s)" % str(fallen))
	check(game.corpses.corpses.size() == n_corpses + 1 and game.wrathwoods.calm_until[v.id] > game.waves.wave,
			"it still leaves its log and quiet waves")


## Kills `e` by `killer` and gives what the player sees and hears of it at once:
## the name of every sound, and "gold text" for every floating text with an icon.
func _kill_feedback(e: Enemy, killer: Node) -> Array[String]:
	var feedback: Array[String] = []
	var on_effect := func(n: Node) -> void:
		if n is RichTextLabel:
			feedback.append("gold text")
	var on_sound := func(sound: String) -> void: feedback.append(sound)
	game.world.effects.child_entered_tree.connect(on_effect)
	Sfx.played.connect(on_sound)
	kill(e, killer)
	game.world.effects.child_entered_tree.disconnect(on_effect)
	Sfx.played.disconnect(on_sound)
	return feedback


# --- vultures (docs/enemies-design.md §10.11) ---------------------------------------------------

func _test_vultures() -> void:
	await clear_enemies()
	await clear_corpses()
	var w := game.waves
	var vc := EnemyData.find(&"vulture") as VultureData
	var sp := EnemyData.find(&"vulture") as VultureData
	check(
		sp.flying and sp.own_way and sp.gold_on_kill == 2 and sp.collect.gold == 0
		and sp.collect.food == 3 and sp.wave_mix == null,
		"a vulture: a flyer with its own way, 2 gold; its corpse 3 food, no gold; not in the wave mix",
	)
	var s6: Scenario = load("res://scripts/scenarios/scenario_6.gd").new()
	check(
		int(vc.from_wave) == 6 and w.vultures_from == 6 and s6.vultures_from_wave == 4,
		"vultures from wave 6 (scenario 6: from wave 4)",
	)
	# Packs: one per per_corpses edible corpses at the wave's start, at most max_packs.
	var spot := Vector2(road_out(12))
	var lay := func(n: int, kind: String = "goblin") -> void:
		for i in n:
			game.corpses.spawn(kind, w.wave, spot + Vector2(0.2 * (i % 5), 0.2 * floorf(i / 5.0)))
	lay.call(4)
	lay.call(3, "vulture")
	lay.call(1, "wrathwood")
	var none := w._vulture_packs(6, 1.0)
	lay.call(1)
	var early := w._vulture_packs(5, 1.0)
	var one := w._vulture_packs(6, 1.0)
	var packs := {}
	for e in one:
		packs[e["pack"]] = true
	var edge_ok := one.all(func(e: Dictionary) -> bool:
		var t: Vector2i = e["spawn"]
		var on_edge := t.x == 0 or t.y == 0 or t.x == game.map.size - 1 or t.y == game.map.size - 1
		return e["kind"] == "vulture" and on_edge)
	check(
		none.is_empty() and early.is_empty() and packs.size() == 1
		and one.size() >= int(vc.birds.x) and one.size() <= int(vc.birds.y) and edge_ok,
		"4 edible corpses (vultures' and the log don't count): none;"
		+ " 5: one pack of %d at the map's edge; none before wave 6" % one.size(),
	)
	lay.call(20)
	packs.clear()
	for e in w._vulture_packs(6, 1.0):
		packs[e["pack"]] = true
	check(packs.size() == int(vc.max_packs), "25 corpses: %d packs at most (%d)" % [int(vc.max_packs), packs.size()])
	await clear_corpses()
	# The sky: open land and deep water, never forest or mountains.
	var pathing := game.world.pathing
	var deep := Vector2i(-1, -1)
	var wood := Vector2i(-1, -1)
	var rock := Vector2i(-1, -1)
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			if deep.x < 0 and game.map.is_deep(t) and game.map.building_at(t) == null:
				deep = t
			if wood.x < 0 and game.map.is_forest(t):
				wood = t
			if rock.x < 0 and game.map.get_terrain(t) == MapData.Terrain.MOUNTAIN:
				rock = t
	var edge := pathing.sky_edge(Vector2i(spot.round()))
	var way := pathing.sky_path(edge, Vector2i(spot.round()))
	var way_ok := way.size() > 1
	for p in way:
		way_ok = (
				way_ok and pathing.sky_open(Vector2i(p.round()))
				and game.map.get_terrain(Vector2i(p.round())) != MapData.Terrain.MOUNTAIN
		)
	check(
		(deep.x < 0 or pathing.sky_open(deep))
		and (wood.x < 0 or pathing.sky_open(wood))
		and (rock.x < 0 or not pathing.sky_open(rock))
		and way_ok,
		"vultures fly over open land, forest and deep water, never mountains (a way of %d tiles from the edge)"
		% way.size(),
	)
	# Flying in, landing, eating.
	var meal := game.corpses.spawn("goblin", w.wave, spot)
	var v := spawn("vulture", Vector2(edge))
	v.speed = v.base_speed
	var vb := v.behavior as VultureBehavior
	var alive0: int = w.enemies_left()
	check(vb != null and v.flies() and not _is_landed(v), "a vulture flies")
	var landed := await wait_until(func() -> bool: return _is_landed(v) or v.dead, 90.0)
	check(
		landed and _is_landed(v) and not v.flies()
		and v.grid_pos.distance_to(meal.grid_pos) < 0.8 and vb.pack.target == meal,
		"it flies to the corpse and lands on it: a ground target now",
	)
	var base_hp := v.max_hp
	vb.finish_meal(v, 0.9)
	check(
		vb.meals == 1 and absf(v.max_hp - base_hp * 1.25) < 0.01
		and absf(v.power - 1.25) < 0.01 and game.corpses.corpses.has(meal),
		"a meal: +25 %% HP and damage; this time the corpse stays (%d meals, %.1f HP)" % [vb.meals, v.max_hp],
	)
	for i in 6:
		vb.finish_meal(v, 0.9)
	check(
		vb.meals == int(vc.max_meals) and absf(v.max_hp - base_hp * 2.0) < 0.01 and absf(v.power - 2.0) < 0.01,
		"at most %d meals: twice as strong (%.1f HP)" % [int(vc.max_meals), v.max_hp],
	)
	vb.finish_meal(v, 0.1)
	await frames(3)
	check(
		not is_instance_valid(meal) or not game.corpses.corpses.has(meal),
		"after a meal the corpse may be gone (vanish_chance)",
	)
	await frames(5)
	check(not _is_landed(v), "nothing left to eat: it takes off")
	# Hurt by a tower it flees; hurt by one of ours in the field it turns on them.
	var tw: Tower = game.world.towers()[0]
	vb.on_damaged(v, tw)
	check(
		vb._flee_until > game.clock and vb._flee_to.distance_to(tw.act_center()) >= tw.range_tiles(),
		"shot at by a tower it flees out of its range",
	)
	vb._flee_until = -INF
	# Benched: out of it.
	game.hero.add_to_group(Groups.MELEE_DEFENDERS)
	vb.on_damaged(v, game.hero)
	game.hero.remove_from_group(Groups.MELEE_DEFENDERS)
	check(vb.state == VultureBehavior.State.CHASE and vb._foe_hit == game.hero, "hurt by the hero it turns on her")
	vb.state = VultureBehavior.State.FLY
	vb._foe_hit = null
	# No corpse anywhere: it searches, then leaves the map (no corpse, no gold).
	var how := []
	v.killed.connect(func(_e: Enemy) -> void: how.append("killed"))
	v.vanished.connect(func(_e: Enemy) -> void: how.append("vanished"))
	var seen := [v]
	var gone := await wait_until(
		func() -> bool: return not is_instance_valid(seen[0]) or (seen[0] as Enemy).dead,
		float(vc.search_time) + 120.0,
	)
	await frames(2)
	check(
		gone and how == ["vanished"] and w.enemies_left() == alive0 - 1 and game.corpses.corpses.is_empty(),
		"with nothing left it searches, then flies off the map: gone, not killed (no gold), no corpse (%s)"
		% str(how),
	)
	# Killed: a corpse vultures never eat; a necromancer raises it, and it is a vulture again.
	var v2 := spawn("vulture", spot)
	kill(v2, game.hero)
	await frames(2)
	var vc2: Corpse = null
	for c in game.corpses.corpses:
		if c.kind == "vulture":
			vc2 = c
	check(
		vc2 != null and not VulturePack.edible(vc2, v2.data() as VultureData),
		"a dead vulture leaves a corpse that vultures never eat",
	)
	var nec := spawn("necromancer", spot + Vector2(0.5, 0.0))
	var risen := w.raise_corpse(vc2, nec)
	kill(nec)
	await frames(3)
	check(
		risen != null and risen.is_raised() and risen.behavior is VultureBehavior
		and (risen.behavior as VultureBehavior).pack != null,
		"raised, it is a vulture with a pack of its own",
	)
	kill(risen)
	await frames(2)
	# A pack outlives its birds: one freed, the other still counts and keeps its place.
	var pk := VulturePack.new(game, vc, null)
	var b1 := spawn("vulture", spot)
	var b2 := spawn("vulture", spot + Vector2(0.5, 0.0))
	pk.add(b1)
	pk.add(b2)
	kill(b1)
	var freed := await wait_until(when_gone(b1), 10.0)
	var left := pk.alive()
	var kept := freed and left.size() == 1 and left[0] == b2 and pk.index_of(b2) == 1
	check(kept, "a pack with a freed bird: the other is its one living bird, still number 2")
	kill(b2)
	await frames(2)
	# The campaign's fallen are food too: an eaten one is lost.
	var fallen := game.corpses.spawn_fallen(spot)
	var v3 := spawn("vulture", spot)
	var vb3 := v3.behavior as VultureBehavior
	vb3._land(v3, fallen)
	var n_logs := logs.size()
	vb3.finish_meal(v3, 0.1)
	await frames(2)
	check(
		VulturePack.edible(fallen, v3.data() as VultureData) == false
		and logs.slice(n_logs).any(func(l: String) -> bool: return "eaten one of the fallen" in l),
		"the fallen are edible: an eaten one is lost (logged)",
	)
	kill(v3)
	await clear_enemies()
	await clear_corpses()


# --- wolves and riders (docs/enemies-design.md §10.12) ------------------------------------------------

## Every gate, wall and wall tower of `v` whole again.
func _mend_walls(v: Village) -> void:
	for b in game.world.buildings:
		if b is Building and b.village == v and b.barrier != null:
			if b.devastated:
				b.set_devastated(false)
			b.hp = b.max_hp()
	game.siege.mark_stale(v, true)

func _test_riders() -> void:
	await clear_enemies()
	await clear_corpses()
	var v := game.player_village
	var w := game.waves
	var first := {}
	for n in range(1, 20):
		for k in ["wolf", "goblin_raider"]:
			if not first.has(k) and Config.wave_composition(n).has(k):
				first[k] = n
	check(
		first.get("wolf", 0) == 5 and first.get("goblin_raider", 0) == 7
		and first["goblin_raider"] - first["wolf"] >= 2,
		"wolves join from wave 5, goblin raiders from wave 7 (two waves later)",
	)
	check(
		is_equal_approx(
			EnemyData.find(&"goblin_raider").wave_mix.share,
			0.5 * EnemyData.find(&"orc").wave_mix.share,
		)
		and EnemyData.find(&"goblin_raider").wave_mix.max_count == 0,
		"the raider's share is half the orc's, no cap",
	)
	check(
		EnemyData.find(&"wolf").resist.holy == 1.0
		and EnemyData.find(&"horse").resist.holy == 1.0 and not EnemyData.find(&"wolf").unholy,
		"the wolf and the horse are animals: holy x1",
	)
	check(
		EnemyData.find(&"wolf").collect.gold == 0 and EnemyData.find(&"wolf").collect.food > 0
		and EnemyData.find(&"horse").collect.gold == 0
		and EnemyData.find(&"horse").collect.food > EnemyData.find(&"wolf").collect.food,
		"corpses: a wolf's and a horse's give food, no gold (a horse more)",
	)
	check(
		EnemyData.find(&"goblin_raider").gold_on_kill < EnemyData.find(&"goblin").gold_on_kill
		and EnemyData.find(&"goblin_raider").gold_on_kill > EnemyData.find(&"rat").gold_on_kill
		and EnemyData.find(&"legion_cavalry").gold_on_kill == EnemyData.find(&"goblin_raider").gold_on_kill,
		"a mount's kill gold: below a goblin's, above a rat's",
	)
	check(
		EnemyData.find(&"wolf").speed > EnemyData.find(&"goblin").speed
		and EnemyData.find(&"wolf").speed < EnemyData.find(&"rat").speed
		and EnemyData.find(&"goblin_raider").speed > EnemyData.find(&"wolf").speed,
		"speeds: goblin < wolf < raider, wolf < rat",
	)
	# Packs: a share's wolves come in packs of 2-3 from one spawn, a lone one gets a second.
	var sp0 := game.map.edge_spawns[0]
	var lone: Array = [w._spec("goblin", sp0, 1.0, v), w._spec("wolf", sp0, 1.0, v), w._spec("goblin", sp0, 1.0, v)]
	w._pack_up(lone, 1.0, v)
	var wolves := lone.filter(func(e: Dictionary) -> bool: return e["kind"] == "wolf")
	check(wolves.size() == 2 and lone.size() == 4, "a lone wolf in a share gets a second (%d)" % wolves.size())
	var many: Array = []
	for i in 7:
		many.append(w._spec("wolf", game.map.edge_spawns[i % game.map.edge_spawns.size()], 1.0, v))
		many.append(w._spec("goblin", sp0, 1.0, v))
	w._pack_up(many, 1.0, v)
	var packs: Array[int] = []
	var same_spawn := true
	var i := 0
	while i < many.size():
		if many[i]["kind"] == "wolf" and not many[i].has("gap"):
			var n := 1
			while i + n < many.size() and many[i + n]["kind"] == "wolf" and many[i + n].has("gap"):
				same_spawn = same_spawn and many[i + n]["spawn"] == many[i]["spawn"]
				n += 1
			packs.append(n)
			i += n
		else:
			i += 1
	check(
		packs.reduce(func(a: int, b: int) -> int: return a + b, 0) == 7
		and packs.all(func(n: int) -> bool: return n >= 2 and n <= 4) and same_spawn,
		"7 wolves: packs of 2-3 (%s), each from one spawn, a moment apart" % str(packs),
	)
	# A goblin raider: its mount takes every hit, none carries over.
	var at := Vector2(road_out(10))
	var r := spawn("goblin_raider", at)
	check(
		r.is_mounted() and r.mount.animal == "wolf"
		and is_equal_approx(r.mount_hp(), (EnemyData.find(&"goblin_raider") as MountedData).mount_hp)
		and r.hp == r.max_hp and is_equal_approx(r.max_hp, EnemyData.find(&"goblin").hp),
		"a goblin raider rides a wolf (%.0f HP), the goblin's %.0f HP whole" % [r.mount_hp(), r.max_hp],
	)
	var ar := MilitaryUnit.new("archer")
	ar.village = v
	Combat.hit(game, ar, r, 10.0, null, r.hit_point())
	check(
		is_equal_approx(r.mount_hp(), (EnemyData.find(&"goblin_raider") as MountedData).mount_hp - 10.0)
		and r.hp == r.max_hp,
		"an arrow hits the wolf, not the goblin",
	)
	var acolyte := MilitaryUnit.new("acolyte")
	acolyte.village = v
	var mh := r.mount_hp()
	Combat.hit(game, acolyte, r, 4.0, null, r.hit_point())
	check(is_equal_approx(mh - r.mount_hp(), 4.0), "holy damage x1 on the wolf (%.2f of 4)" % (mh - r.mount_hp()))
	var gold0 := game.economy.amount("gold")
	var kills0 := game.stats.value(v.id, "kill.goblin_raider")
	r.take_damage(1e9, game.hero, Damage.Category.PROJECTILE)
	# Paid at once, with any kill-gold relic or advancement; read before other income comes in
	var kill_gold := int(game.economy.amount("gold") - gold0)
	check(
		not r.dead and r.kind == "goblin" and not r.is_mounted()
		and r.hp == r.max_hp and r.behavior is MeleeBehavior
		and not (r.behavior is MountedBehavior),
		"a deadly blow kills only the wolf: the goblin fights on, unhurt (%s)" % r.label(),
	)
	check(
		is_equal_approx(
			r.speed / EnemyData.find(&"goblin").scaled_speed(),
			clampf(r.speed / EnemyData.find(&"goblin").scaled_speed(), 0.9, 1.1),
		),
		"on foot it walks at a goblin's speed (%.2f)" % r.speed,
	)
	# It stands where the bot put it
	r.speed = 0.0
	await frames(2)
	var wolf_corpse := game.corpses.corpses.filter(func(c: Corpse) -> bool: return c.kind == "wolf")
	check(
		wolf_corpse.size() == 1 and wolf_corpse[0].grid_pos.distance_to(r.grid_pos) < 0.6
		and kill_gold == v.kill_gold(EnemyData.find(&"goblin_raider").scaled_gold_on_kill()),
		"the wolf leaves its corpse where it fell and pays %d gold (%d wolf corpses, %.1f tiles off, %d gold)"
		% [
			v.kill_gold(EnemyData.find(&"goblin_raider").scaled_gold_on_kill()),
			wolf_corpse.size(),
			wolf_corpse[0].grid_pos.distance_to(r.grid_pos) if not wolf_corpse.is_empty() else -1.0,
			kill_gold,
		],
	)
	check(game.stats.value(v.id, "kill.goblin_raider") == kills0 + 1.0, "the mount counts as a raider killed")
	kill(r)
	await frames(2)
	await clear_corpses()
	# Whoever kills the mount gets the credit (Waves.mount_fell is told who);
	# the rider on foot has no killer yet.
	var rh := spawn("goblin_raider", at)
	var by_hero0 := game.stats.value(v.id, "kill_by.hero")
	var hero_kills0 := game.stats.value(v.id, "hero.kills")
	rh.take_damage(1e9, game.hero, Damage.Category.MELEE)
	check(
		not rh.dead and not rh.is_mounted() and rh.killer == null
		and game.stats.value(v.id, "kill_by.hero") == by_hero0 + 1.0
		and game.stats.value(v.id, "hero.kills") == hero_kills0 + 1.0,
		"a mount the hero kills counts as the hero's kill; the rider has no killer yet",
	)
	kill(rh)
	await frames(2)
	await clear_corpses()
	_check_freed_killer(spawn("goblin_raider", at), v)
	await frames(2)
	await clear_corpses()
	# The halberdier: x vs_mounted on the mount only, it halts the mount and spends its charge.
	var hb := MilitaryUnit.new("halberdier")
	hb.village = v
	var r2 := spawn("goblin_raider", at)
	r2.mount.charge_ready = true
	mh = r2.mount_hp()
	Combat.hit(game, hb, r2, 4.0, null, r2.hit_point())
	check(
		is_equal_approx(mh - r2.mount_hp(), 4.0 * MilitaryData.find(&"halberdier").vs_mounted)
		and r2.mount.halt_left > 0.0 and not r2.mount.charge_ready,
		"a halberdier does x%s to a mount, halts it and breaks its charge"
		% str(MilitaryData.find(&"halberdier").vs_mounted),
	)
	# Riding off its road (a hunt): on foot it goes back to its road, so the
	# end of where it rode never counts as reaching the village.
	var chase_end := at + Vector2(2.0, 2.0)
	r2.follow(PackedVector2Array([at, chase_end]))
	var raider_data := r2.data()
	r2.dismount(null, true)
	# Enemy.data() is kept when the kind is set: it follows the change.
	check(
		raider_data == EnemyData.find(&"goblin_raider") and r2.kind == &"goblin"
		and r2.data() == EnemyData.find(&"goblin")
		and is_equal_approx(r2.max_hp, EnemyData.find(&"goblin").scaled_hp() * r2.hp_scale),
		"its data follows its kind: a goblin's on foot (%s)" % str(r2.data()),
	)
	var foot_end: Vector2 = r2.path[r2.path.size() - 1] if not r2.path.is_empty() else chase_end
	check(
		foot_end.distance_to(chase_end) > 0.5
		and game.world.pathing.enemy_distance(Vector2i(foot_end.round()), -1) == 0,
		"unhorsed off its road, the goblin heads back along its road to the village (path ends at %s)"
		% str(foot_end),
	)
	var h0 := r2.hp
	Combat.hit(game, hb, r2, 4.0, null, r2.hit_point())
	check(
		is_equal_approx(h0 - r2.hp, 4.0 * EnemyData.find(&"goblin").resist.melee),
		"but only x1 to the goblin on foot",
	)
	kill(r2)
	await frames(2)
	await clear_corpses()
	var so: Soldier = load("res://scripts/units/soldier.gd").new()
	so.unit = MilitaryUnit.new("halberdier")
	var so2: Soldier = load("res://scripts/units/soldier.gd").new()
	so2.unit = MilitaryUnit.new("shield_bearer")
	check(
		MountedBehavior.breaks_charge(so) and not MountedBehavior.breaks_charge(so2),
		"a halberdier breaks charges, a shield bearer doesn't",
	)
	so.free()
	so2.free()
	# The charge: after charge_distance tiles ridden without a fight, x charge_x on the first blow.
	var hero := game.hero
	hero.add_to_group(Groups.MELEE_DEFENDERS)
	hero.base_max_hp = 5000.0
	hero.hp = 5000.0
	var spot := Vector2(road_out(16))
	hero.set_grid_pos(spot)
	# Nobody else outside: it hunts anyone, and a gatherer out for loot would be its prey instead.
	var homebound: Array = v.population.civilians.duplicate()
	for c: Civilian in homebound:
		if not c.at_home:
			c.arrive_home()
		c.set_process(false)
	var r3 := spawn("goblin_raider", spot + Vector2(0.0, 0.0), 1.0, true)
	r3.set_grid_pos(Vector2(road_out(10)))
	var rb := r3.behavior as MountedBehavior
	var hunted := await wait_until(
		func() -> bool: return rb.state == MountedBehavior.State.HUNT and rb._prey == hero,
		10.0,
	)
	var hit := await wait_until(func() -> bool: return hero.hp < 5000.0, 20.0)
	check(
		hunted and hit
		and is_equal_approx(
			5000.0 - hero.hp,
			EnemyData.find(&"goblin_raider").scaled_damage() * Config.MOUNTED_CHARGE_X,
		),
		"it rides at the hero and charges: x%s on the first blow (%.1f)"
		% [str(Config.MOUNTED_CHARGE_X), 5000.0 - hero.hp],
	)
	var hp1 := hero.hp
	await require_until(func() -> bool: return hero.hp < hp1, 5.0)
	check(
		is_equal_approx(hp1 - hero.hp, EnemyData.find(&"goblin_raider").scaled_damage()),
		"the next blow, standing: no charge (%.1f)" % (hp1 - hero.hp),
	)
	for c: Civilian in homebound:
		if is_instance_valid(c):
			c.set_process(true)
	hero.remove_from_group(Groups.MELEE_DEFENDERS)
	hero.set_grid_pos(Vector2(v.center))
	# Who it hunts: the raider anything outside, Legion riders only melee fighters.
	var vic: Civilian = ensure_role("gatherer")
	vic.set_process(false)
	vic.at_home = false
	vic.visible = true
	vic.set_grid_pos(r3.grid_pos + Vector2(1.0, 0.0))
	rb._prey = null
	check(rb._find_prey(r3) == vic, "a raider hunts a villager outside")
	var cav := spawn("legion_cavalry", r3.grid_pos + Vector2(0.0, 1.0))
	var cb := cav.behavior as MountedBehavior
	check(
		cav.is_mounted() and cav.mount.animal == "horse" and cb._find_prey(cav) == null,
		"Legion cavalry leaves villagers be",
	)
	hero.add_to_group(Groups.MELEE_DEFENDERS)
	hero.set_grid_pos(cav.grid_pos + Vector2(1.0, 0.0))
	check(cb._find_prey(cav) == hero, "but rides at the hero")
	# Whom it can't reach it leaves be a while; the skips that ran out, and
	# those of targets freed meanwhile, are dropped.
	var stale := Node.new()
	cb.leave_be(cav, stale, 100.0)
	stale.free()
	cb.leave_be(cav, vic, -1.0)
	cb.leave_be(cav, hero, 5.0)
	check(cb.skip_count() == 3, "a rider leaves be whom it can't get at")
	# A search or two: it thinks every 0.25 s.
	await wait(0.4)
	check(
		cb.state != MountedBehavior.State.HUNT and cb.skip_count() == 1,
		"it doesn't ride at the hero it leaves be, and forgets the skips that ran out or whose target is gone"
		+ " (%d kept)" % cb.skip_count(),
	)
	hero.remove_from_group(Groups.MELEE_DEFENDERS)
	hero.set_grid_pos(Vector2(v.center))
	vic.at_home = true
	vic.set_process(true)
	var foot := spawn("legion_footman", cav.grid_pos + Vector2(3.0, 0.0))
	cb._think = 0.0
	await frames(3)
	check(cb.state == MountedBehavior.State.ESCORT and cb._lead == foot, "with a footman about it keeps with him")
	kill(foot)
	kill(cav)
	kill(r3)
	await frames(2)
	await clear_corpses()
	# Circling: mounted it never breaks in; it rides round the village, then gets off at a gate.
	# Earlier tests left some broken: a breach it would ride through
	_mend_walls(v)
	var r4 := spawn("goblin_raider", Vector2(road_out(12)), 1.0, true)
	var b4 := r4.behavior as MountedBehavior
	var circled := await wait_until(func() -> bool: return b4.state == MountedBehavior.State.CIRCLE, 30.0)
	var inside := false
	var t := 0.0
	while t < 8.0 and r4.is_mounted():
		inside = inside or v.rect.has_point(r4.current_tile()) or r4.is_sieging()
		await get_tree().process_frame
		t += get_process_delta_time()
	check(
		circled and not inside and Hero.rect_distance(v.rect, r4.grid_pos) <= Config.MOUNTED_APPROACH + 1.5,
		"mounted it circles the village and never breaks in",
	)
	gold0 = game.economy.amount("gold")
	b4._calm = Config.MOUNTED_CIRCLE_TIME
	var off := await wait_until(func() -> bool: return not r4.is_mounted(), 40.0)
	check(
		off and r4.kind == "goblin" and game.corpses.corpses.is_empty() and game.economy.amount("gold") == gold0,
		"after %s s without a fight it gets off at a gate: no corpse, no gold, a goblin on foot"
		% str(Config.MOUNTED_CIRCLE_TIME),
	)
	var broke := await wait_until(when_gone(r4, func(x: Object) -> bool: return x.is_sieging() or x.dead), 20.0)
	check(broke, "and breaks in on foot")
	await clear_enemies()
	await clear_corpses()
	# Breached (a broken gate): it rides in like anyone on foot and burns a hut.
	var gate_b: Building = game.map.building_at(v.gates[0])
	gate_b.take_damage(1e9, null)
	game.siege.mark_stale(v, true)
	var huts0 := v.intact_huts().size()
	# A hut, not the town hall: the coin flip is siege_bot's
	game.siege.raid_hut_weight = 1.0
	var r5 := spawn("goblin_raider", Vector2(road_out(12)), 1.0, true)
	var b5 := r5.behavior as MountedBehavior
	var rode_in := await wait_until(func() -> bool: return b5.state == MountedBehavior.State.IN, 40.0)
	var burned := await wait_until(func() -> bool: return v.intact_huts().size() < huts0, 40.0)
	check(gate_b.devastated and rode_in and burned, "through a broken gate it rides in, mounted, and burns a hut")
	game.siege.raid_hut_weight = Config.SIEGE_RAID_HUT_WEIGHT
	_mend_walls(v)
	for b in v.buildings():
		if b is Hut and not (b as Hut).is_intact():
			(b as Hut).ruined = false
			(b as Hut).refresh()
	await clear_enemies()
	await clear_corpses()
	# A wolf through the gate kills the villager of the hut it got to; the hut stands.
	var hut: Hut = null
	for b in v.intact_huts():
		if is_instance_valid((b as Hut).resident):
			hut = b
			break
	var victim: Civilian = hut.resident
	var people := game.population.count()
	var wf := spawn("wolf", Vector2(v.center))
	wf.siege.raid_hut = hut
	wf.dead = true
	wf.remove_from_group(Groups.ENEMIES)
	game.on_enemy_reached_gate(wf)
	check(
		game.population.count() == people - 1 and (victim.dead or not is_instance_valid(victim))
		and hut.is_intact(),
		"a wolf through the gate kills a villager in their hut; the hut stands",
	)
	w._enemy_gone(wf)
	wf.queue_free()
	await frames(2)
	# Raised: an undead wolf (unholy, x2 holy); the undead horse bolts, never fights, and falls apart.
	var nec := spawn("necromancer", Vector2(road_out(20)))
	var wc := game.corpses.spawn("wolf", w.wave, Vector2(road_out(18)))
	var uw := w.raise_corpse(wc, nec)
	var hp_w := uw.hp
	uw.take_damage(4.0, null, Damage.Category.HOLY)
	check(
		uw.kind == "wolf" and uw.is_raised() and uw.is_unholy() and is_equal_approx(hp_w - uw.hp, 8.0 * sun_holy()),
		"a raised wolf is an undead wolf: unholy, x2 holy damage",
	)
	kill(uw)
	var hc := game.corpses.spawn("horse", w.wave, Vector2(road_out(18)))
	var uh := w.raise_corpse(hc, nec)
	check(
		uh.kind == "horse" and uh.behavior is FleeBehavior and uh.is_raised()
		and float(EnemyData.find(&"horse").damage) == 0.0,
		"a raised horse is an undead horse that never fights",
	)
	if not is_instance_valid(vic) or vic.dead:
		# A raid above may have burned their hut
		vic = ensure_role("gatherer")
	vic.set_process(false)
	vic.at_home = false
	vic.visible = true
	var vhp: float = vic.hp
	vic.set_grid_pos(uh.grid_pos + Vector2(0.5, 0.0))
	var start := uh.grid_pos
	await wait(4.0)
	check(
		vic.hp == vhp and uh.grid_pos.distance_to(start) > 1.0,
		"it bolts (%.1f tiles) and bites nobody" % uh.grid_pos.distance_to(start),
	)
	vic.at_home = true
	vic.set_process(true)
	var gone := await wait_until(when_gone(uh, func(x: Object) -> bool: return x.dead), 40.0)
	check(gone, "it falls apart of the drain")
	kill(nec)
	await frames(2)
	await clear_corpses()
	# A scenario's rider: a captain on a horse rides with its own look, and fights on on foot.
	w._spawn({
		"kind": "legion_captain",
		"spawn": game.map.edge_spawns[0],
		"hp_scale": 1.0,
		"village": v,
		"name": "Torben",
		"mount": "horse",
		"mount_hp": 60.0,
	})
	var cap: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	check(
		cap.is_mounted() and cap.mount.animal == "horse" and is_equal_approx(cap.mount_hp(), 60.0)
		and cap.look.unit_art() == "unit_legion_captain_mounted"
		and cap.speed > EnemyData.find(&"legion_captain").scaled_speed() * 1.2,
		"a captain a scenario puts on a horse: its HP, the mounted look, faster",
	)
	logs.clear()
	cap.take_damage(1e9, null, Damage.Category.PROJECTILE)
	await frames(2)
	check(
		not cap.is_mounted() and cap.kind == "legion_captain"
		and not cap.dead and not cap.is_retreating()
		and cap.look.unit_art() == "unit_legion_captain"
		and logs.any(func(l: String) -> bool: return "horse falls" in l),
		"its horse falls: Torben fights on on foot (logged)",
	)
	check(game.corpses.corpses.any(func(c: Corpse) -> bool: return c.kind == "horse"), "the horse's corpse lies there")
	await clear_enemies()
	# A captain or a downed commander that falls back while frozen stays slowed until the frost wears off.
	var fallers: Array[Enemy] = [
		spawn("legion_captain", Vector2(road_out(9)), 1.0),
		spawn("legion_king", Vector2(road_out(11)), 1.0),
	]
	for f in fallers:
		f.set_walk_speed(1.0)
		f.slow(0.5, 1.0)
		f.take_damage(1e9, null, Damage.Category.PROJECTILE)
	var rs: Array[float] = [
		EnemyData.find(&"legion_captain").retreat_speed,
		EnemyData.find(&"legion_king").retreat_speed,
	]
	check(
		fallers.all(func(f: Enemy) -> bool: return f.is_retreating() and f.is_slowed())
		and is_equal_approx(fallers[0].speed, rs[0] * 0.5)
		and is_equal_approx(fallers[1].speed, rs[1] * 0.5),
		"frozen, a captain and a commander fall back still slowed (%.2f, %.2f tiles/s)"
		% [fallers[0].speed, fallers[1].speed],
	)
	await wait(1.5)
	check(
		not fallers[0].is_slowed() and not fallers[1].is_slowed()
		and is_equal_approx(fallers[0].speed, rs[0]) and is_equal_approx(fallers[1].speed, rs[1]),
		"the frost off, they fall back at their full retreat speed (%.2f, %.2f tiles/s)"
		% [fallers[0].speed, fallers[1].speed],
	)
	for f in fallers:
		# Falling back, they can't be killed
		f.vanish()
	await clear_enemies()
	await clear_corpses()


# --- an enemy with no target village ------------------------------------------------------------

## An enemy without a target village writes no line to any village's log
## (Enemy.log_event): a ghost that picks nobody, roams and fades away does so
## without an error and without a line.
func _test_no_village_logs() -> void:
	await clear_enemies()
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	var g := game.waves.spawn_at("ghost", game.map.edge_spawns[0], game.player_village, 1)
	# Before its first tick: it picks nobody, as it has no village.
	g.target_village = null
	var faded_line := "%s fades away" % g.label()
	var gone := await wait_until(when_gone(g), (EnemyData.find(&"ghost") as GhostData).roam_time + 6.0)
	var logged := game.player_village.events.entries.any(func(e: Dictionary) -> bool: return e["text"] == faded_line)
	var g2 := spawn("goblin", Vector2(road_out(10)))
	g2.target_village = null
	var test_line := "a test line with no village"
	g2.log_event(EventLog.Level.IMPORTANT, test_line)
	var has_line := func(v: Village) -> bool:
		return v.events.entries.any(func(e: Dictionary) -> bool: return e["text"] == test_line)
	var line_logged := game.villages.any(has_line)
	OS.remove_logger(errors)
	check(
		gone and not logged and errors.seen.is_empty(),
		"a ghost with no village roams and fades away without a line in the player village's log"
		+ " (gone %s, logged %s, errors: %s)" % [gone, logged, errors.seen],
	)
	check(not line_logged, "an enemy's line with no village reaches no village's log")
	await clear_enemies()


# --- ghosts (docs/enemies-design.md §10.13) --------------------------------------------------------

## A ghost spawned the way a wave does. `target`: the villager it hunts (it flies
## straight at them); none: it roams. `still`: it doesn't move.
func spawn_ghost(at: Vector2, target: Civilian, still := false, hp_scale := 1.0) -> Enemy:
	game.waves._spawn({
		"kind": "ghost",
		"spawn": game.map.edge_spawns[0],
		"hp_scale": hp_scale,
		"village": game.player_village,
	})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(at)
	var gb := e.behavior as GhostBehavior
	gb._picked = true
	if target != null:
		gb.target = target
		gb.mode = GhostBehavior.Mode.SEARCH
	else:
		gb.mode = GhostBehavior.Mode.ROAM
		gb._roam_left = 1000.0
	if still:
		e.speed = 0.0
		e.base_speed = 0.0
	return e


## A villager of `role` standing outside at `at`, not doing anything on its own.
func stand_villager(role: String, at: Vector2) -> Civilian:
	var c := ensure_role(role)
	c.set_process(false)
	c.at_home = false
	c.visible = true
	c.evading = false
	c.recovering = false
	c.hp = c.max_hp()
	c.set_grid_pos(at)
	return c


## A summoned elemental of `kind` standing at `at`.
func _elemental(kind: String, at: Vector2, hp := 100.0) -> Summon:
	var el: Summon = SummonerBehavior.SUMMON_SCRIPT.new()
	el.setup(game, Vector2i(at.round()), Vector2i(at.round()), hp, 2.0, kind)
	el.village = game.player_village
	game.world.objects.add_child(el)
	el.set_grid_pos(at)
	return el


func _test_ghosts() -> void:
	await clear_enemies()
	var w := game.waves
	var v := game.player_village
	var gc := EnemyData.find(&"ghost") as GhostData
	var sp := EnemyData.find(&"ghost") as GhostData
	var gob := EnemyData.find(&"goblin")
	check(
		sp.hp == gob.hp and sp.speed == gob.speed and sp.damage == gob.damage
		and sp.attack_cooldown == gob.attack_cooldown and sp.gold_on_kill == gob.gold_on_kill,
		"a ghost has a goblin's HP, speed, blows and kill gold",
	)
	var rs := sp.resist
	check(
		rs.melee == 0.0 and rs.projectile == 0.0 and rs.fire == 0.75
		and rs.holy == 2.0 and rs.magical == 1.0 and rs.pure == 1.0
		and sp.unholy and not sp.corpse,
		"melee and projectile x0, fire x0.75, magical and pure x1, holy x2; unholy; no corpse",
	)
	var mix := sp.wave_mix
	var biggest := 0
	for i in 20:
		biggest = maxi(biggest, w._kinds(60, v).count("ghost"))
	check(
		mix.from_wave == 12 and Config.wave_max_count("ghost", 60) == 1
		and not Config.wave_composition(11).has("ghost") and Config.wave_composition(12).has("ghost")
		and biggest == 1,
		"in the waves from wave 12, one per village at most",
	)
	# It spawns faded.
	var alive0: int = w.enemies_left()
	var g := spawn_ghost(Vector2(road_out(10)), null, true, 1000.0)
	await frames(3)
	check(
		(g.behavior as GhostBehavior).faded and g.modulate.a < 0.5
		and not g.targetable() and w.enemies_left() == alive0 + 1,
		"a ghost counts for the wave, faded: untargetable and 20 %% opaque (alpha %.2f)" % g.modulate.a,
	)
	# Damage while faded: none. Solid: melee and projectile x0, the rest by its table.
	var dmg := {"melee": 10.0, "projectile": 10.0, "magical": 10.0, "pure": 10.0, "fire": 10.0, "holy": 10.0}
	var cats := {
		"melee": Damage.Category.MELEE,
		"projectile": Damage.Category.PROJECTILE,
		"magical": Damage.Category.MAGICAL,
		"pure": Damage.Category.PURE,
		"fire": Damage.Category.FIRE,
		"holy": Damage.Category.HOLY,
	}
	var hp0 := g.hp
	for cat: String in dmg:
		g.take_damage(dmg[cat], null, cats[cat])
	check(g.hp == hp0, "faded, it takes no damage of any kind")
	(g.behavior as GhostBehavior).set_faded(g, false)
	var got := {}
	for cat: String in dmg:
		var before := g.hp
		g.take_damage(dmg[cat], null, cats[cat])
		got[cat] = before - g.hp
	check(
		got["melee"] == 0.0 and got["projectile"] == 0.0 and absf(got["fire"] - 7.5) < 0.01
		and absf(got["magical"] - 10.0) < 0.01 and absf(got["pure"] - 10.0) < 0.01
		and absf(got["holy"] - 20.0 * sun_holy()) < 0.01,
		"solid: melee 0, projectile 0, fire 7.5, magical 10, pure 10, holy %.0f of 10 (%s)"
		% [20.0 * sun_holy(), str(got)],
	)
	# Who can go for it: only units dealing a hurting kind of damage.
	var can := {}
	var no := [
		"archer",
		"crossbowman",
		"swiftbowman",
		"shield_bearer",
		"warrior",
		"berserker",
		"halberdier",
		"summoner",
		"druid",
	]
	var yes := [
		"healing_mage",
		"high_priest",
		"fire_summoner",
		"apprentice",
		"fire_mage",
		"ice_mage",
		"spatial_mage",
		"acolyte",
		"inquisitor",
	]
	for k: String in no + yes:
		can[k] = MilitaryUnit.new(k).can_face(g)
	check(
		no.all(func(k: String) -> bool: return not can[k]) and yes.all(func(k: String) -> bool: return can[k]),
		"archers, bowmen, shield bearers and their branches, earth and thorn summoners: can't face it;"
		+ " fire summoners, mages, the acolyte line (and healers, who deal no damage): can (%s)" % str(can),
	)
	var tower: Building = game.world.towers()[0]
	g.set_grid_pos(Vector2(tower.tile) + Vector2(1, 1))
	(g.behavior as GhostBehavior).set_faded(g, false)
	var near_archer := MilitaryBehavior.enemies_near(tower, 30.0, MilitaryUnit.new("archer"))
	var near_fire := MilitaryBehavior.enemies_near(tower, 30.0, MilitaryUnit.new("fire_mage"))
	check(
		near_archer.is_empty() and near_fire.has(g),
		"a tower's archer finds no target in a revealed ghost, a fire mage does",
	)
	var earth := _elemental("earth", g.grid_pos)
	var fire := _elemental("fire", g.grid_pos)
	check(not earth._can_hit(g) and fire._can_hit(g), "an earth elemental can't go for it, a fire elemental can")
	earth.crumble()
	fire.crumble()
	# Villagers see it only solid.
	var c := stand_villager("builder", Vector2(road_out(10)) + Vector2(0, 1))
	g.set_grid_pos(c.grid_pos + Vector2(0.5, 0))
	(g.behavior as GhostBehavior).set_faded(g, true)
	check(not c.enemy_nearby() and not g.scary(), "a faded ghost next to a villager doesn't scare them")
	(g.behavior as GhostBehavior).set_faded(g, false)
	check(c.enemy_nearby() and g.scary(), "a solid one does")
	g.vanish()
	await clear_enemies()
	# Light stones reveal it within their light.
	var spot := find_spot("lightstone", v.center + Vector2i(0, 9))
	var stone := game.construction.place("lightstone", spot)
	game.construction.complete(stone)
	var g2 := spawn_ghost(Vector2(spot) + Vector2(3, 0), null, true, 1000.0)
	await wait(0.6)
	check(
		not (g2.behavior as GhostBehavior).faded and g2.targetable() and g2.modulate.a > 0.9,
		"within a light stone's light it is revealed: solid and targetable",
	)
	g2.set_grid_pos(Vector2(spot) + Vector2(stone.building_data().sight + 1.0, 0))
	await wait(0.6)
	check((g2.behavior as GhostBehavior).faded and not g2.targetable(), "out of its light it is faded again")
	g2.set_grid_pos(Vector2(spot) + Vector2(stone.building_data().sight - 0.5, 0))
	await wait(0.6)
	var edge_lit := not (g2.behavior as GhostBehavior).faded
	stone.devastated = true
	await wait(0.6)
	check(
		edge_lit and (g2.behavior as GhostBehavior).faded,
		"the light reaches as far as the stone's own light; a devastated stone reveals nothing",
	)
	stone.devastated = false
	# A lit ghost fights back at what hurt it that it can reach, and ignores what it can't.
	g2.set_grid_pos(Vector2(spot) + Vector2(1, 1))
	await wait(0.6)
	var f2 := _elemental("fire", g2.grid_pos + Vector2(0.4, 0), 500.0)
	var e2 := _elemental("earth", g2.grid_pos + Vector2(-0.4, 0), 500.0)
	var hp_g := g2.hp
	await wait(6.0)
	check(
		g2.hp < hp_g and f2.hp < f2.max_hp and e2.hp == e2.max_hp,
		"revealed, hit by a fire elemental: it hits back at it, and leaves an earth elemental alone",
	)
	f2.crumble()
	e2.crumble()
	g2.take_damage(1.0, tower, Damage.Category.FIRE)
	check((g2.behavior as GhostBehavior)._hurt_by != tower, "hurt by a tower (a building), it holds no grudge")
	g2.vanish()
	# The hunt: faded while far, solid within melee range + 1, the villager runs and is hurt.
	await clear_enemies()
	var home := Vector2(road_out(8))
	var prey := stand_villager("builder", home)
	var hunter := spawn_ghost(home + Vector2(9, 0), prey)
	var hb := hunter.behavior as GhostBehavior
	await frames(2)
	check(hb.faded and not prey.enemy_nearby(), "hunting from afar it is faded, and the villager doesn't run")
	var reach := Config.SUMMON_ATTACK_RANGE + float(gc.solid_margin)
	var at_prey := func() -> bool:
		return is_instance_valid(hunter) and hunter.grid_pos.distance_to(prey.grid_pos) <= reach - 0.05
	var arrived := await wait_until(at_prey, 40.0)
	await frames(3)
	check(
		arrived and not hb.faded and prey.enemy_nearby(),
		"within melee range + %s tiles of its target it turns solid, and the villager sees it" % gc.solid_margin,
	)
	var hurt := await wait_until(func() -> bool: return prey.hp < prey.max_hp(), 20.0)
	check(hurt, "it hits its target")
	prey.hp = prey.max_hp()
	prey.set_grid_pos(prey.grid_pos + Vector2(7, 0))
	await frames(3)
	check(hb.faded, "its target out of reach again: faded")
	# A solid ghost inside the walls is a breach, a faded one is not.
	var inner := stand_villager("builder", Vector2(v.center))
	hunter.set_grid_pos(Vector2(v.center) + Vector2(0.6, 0))
	hunter.speed = 0.0
	hunter.base_speed = 0.0
	hb.target = inner
	await wait(0.6)
	check(not hb.faded and game.siege.breached(v.id), "a solid ghost inside the walls breaches the village")
	inner.set_grid_pos(Vector2(v.center) + Vector2(3, 0))
	await wait(0.6)
	check(hb.faded and not game.siege.breached(v.id), "a faded one inside doesn't")
	# The enrage: after enrage_after seconds of hunting it moves twice as fast.
	hunter.speed = 1.0
	hunter.base_speed = 1.0
	hb.hunted = float(gc.enrage_after) - 0.1
	await wait(0.5)
	check(
		hb.enraged and absf(hunter.base_speed - float(gc.enrage_speed)) < 0.01,
		"after %d s of hunting it is %sx as fast" % [int(gc.enrage_after), gc.enrage_speed],
	)
	hunter.vanish()
	# It floats: bobbing up and down over a shadow, never the walking sway, moving or still.
	await clear_enemies()
	var bobber := spawn_ghost(home, null, true)
	var offs := {}
	for k in 90:
		await get_tree().process_frame
		offs[snappedf(bobber.sprite.offset.y, 0.5)] = true
	var span := 0.0
	for o: float in offs:
		span = maxf(span, absf(o - offs.keys()[0]))
	check(
		offs.size() > 8 and span >= 4.0 and _shadow_shown(bobber, false) and not bobber.flies(),
		"a ghost hovers: it bobs up and down (%d heights, %.1f px) over a shadow, and is no flyer"
		% [offs.size(), span],
	)
	bobber.vanish()
	var mover := spawn_ghost(home + Vector2(9, 0), stand_villager("builder", home))
	var swayed := false
	for k in 60:
		await get_tree().process_frame
		swayed = swayed or mover.sprite.rotation != 0.0 or mover.sprite.position.y != 0.0
	check(not swayed and mover.moving, "flying along it has no walking sway (no tilt, no hop)")
	mover.vanish()
	# Its target flees home and hides: it lurks, strolling 3 to 6 tiles at a time, and when
	# they come out it hunts them again; the third escape and it gives up.
	await clear_enemies()
	var shy := stand_villager("builder", home)
	var lurker := spawn_ghost(home + Vector2(2, 0), shy)
	var lb := lurker.behavior as GhostBehavior
	var step := gc.lurk_step
	for n in int(gc.retreats):
		shy.at_home = false
		shy.visible = true
		shy.evading = true
		await frames(3)
		check(lb.mode == GhostBehavior.Mode.SEARCH, "escape %d: it is after them (hunting)" % (n + 1))
		shy.evading = false
		shy.at_home = true
		shy.visible = false
		await frames(3)
		if n < int(gc.retreats) - 1:
			check(
				lb.mode == GhostBehavior.Mode.LURK and lb.faded and lb.retreats == n + 1 and lb.target == shy,
				"escape %d: it lurks, faded, and keeps its target" % (n + 1),
			)
			if n == 0:
				var good := 0
				for k in 40:
					var d := lurker.grid_pos.distance_to(lb._lurk_point(lurker))
					good += 1 if d >= float(step[0]) - 0.01 and d <= float(step[1]) + 0.01 else 0
				var from := lurker.grid_pos
				lurker.speed = lurker.base_speed
				# It strolls there and on to the next place, which may lead back: the
				# farthest it got from where it stood, not where it is after 6 s.
				var farthest := [0.0]
				await try_until(func() -> bool:
					farthest[0] = maxf(farthest[0], lurker.grid_pos.distance_to(from))
					return false, 6.0)
				var lurk_note := (
						"lurking: it strolls to places %s-%s tiles away (%d of 40 picks;"
						+ " %.1f tiles from where it stood at most), faded, with no clear goal"
				)
				check(
					good >= 36 and farthest[0] > 1.0 and lb.mode == GhostBehavior.Mode.LURK and lb.faded,
					lurk_note % [step[0], step[1], good, farthest[0]],
				)
	check(
		lb.retreats == int(gc.retreats) and lb.mode == GhostBehavior.Mode.ROAM and lb.target == null,
		"the %dth escape and it gives up: it roams, its decay starts" % int(gc.retreats),
	)
	var given_up := await wait_until(when_gone(lurker), float(gc.roam_time) + 8.0)
	check(given_up, "and it vanishes within %d s" % int(gc.roam_time))
	# A target already home when it arrives (never fled, so no escape counts): after
	# lurk_max s of lurking it gives up all the same.
	await clear_enemies()
	var homebody := stand_villager("builder", home)
	homebody.at_home = true
	homebody.visible = false
	var waiter := spawn_ghost(home + Vector2(2, 0), homebody)
	var wb := waiter.behavior as GhostBehavior
	await frames(3)
	check(
		wb.mode == GhostBehavior.Mode.LURK and wb.retreats == 0,
		"its target already home: it lurks, and no escape counts (retreats %d)" % wb.retreats,
	)
	wb.lurked = float(gc.lurk_max) - 0.5
	await wait(1.0)
	check(
		wb.mode == GhostBehavior.Mode.ROAM and wb.target == null,
		"after %s s of lurking in all it gives up and roams" % gc.lurk_max,
	)
	waiter.vanish()
	homebody.at_home = false
	homebody.visible = true
	# A target hiding out of sight away from home (a forester resting in his tent): it
	# lurks without counting an escape, hunts again once they show, and gives up after
	# lurk_max s of lurking in all, so a hidden villager can't hold the wave.
	await clear_enemies()
	var hider := stand_villager("forester", home + Vector2(6, 0))
	hider.visible = false
	var seeker := spawn_ghost(hider.grid_pos + Vector2(0.4, 0), hider, true)
	var sk := seeker.behavior as GhostBehavior
	await frames(3)
	check(
		sk.mode == GhostBehavior.Mode.LURK and sk.faded and sk.retreats == 0,
		"its target hiding out of sight: it lurks, faded, and no escape counts (mode %d, retreats %d)"
		% [sk.mode, sk.retreats],
	)
	# Out of its reach when they show: a blow would send them running home (an escape).
	var hide_at := hider.grid_pos
	hider.set_grid_pos(hide_at + Vector2(3, 0))
	hider.visible = true
	await frames(3)
	check(
		sk.mode == GhostBehavior.Mode.SEARCH and sk.retreats == 0,
		"they show again: it hunts them again (mode %d, retreats %d)" % [sk.mode, sk.retreats],
	)
	hider.set_grid_pos(hide_at)
	hider.visible = false
	await frames(3)
	check(sk.mode == GhostBehavior.Mode.LURK, "hidden again by it: it lurks again (mode %d)" % sk.mode)
	sk.lurked = float(gc.lurk_max) - 0.5
	await wait(1.0)
	check(
		sk.mode == GhostBehavior.Mode.ROAM and sk.target == null,
		"hidden for lurk_max s of lurking in all: it gives up and roams",
	)
	seeker.vanish()
	hider.visible = true
	hider.set_process(true)
	# The target gone (killed, retired): it fades, roams, and vanishes after roam_time, no gold.
	for how in ["retired", "killed"]:
		await clear_enemies()
		var victim := stand_villager("forester", home) if how == "retired" else stand_villager("builder", home)
		var h2 := spawn_ghost(home + Vector2(1, 0), victim)
		await frames(3)
		# Kill gold only: a chest looted meanwhile isn't the ghost's
		var gold0 := _kill_gold()
		var corpses0: int = game.corpses.corpses.size()
		var left0: int = w._alive
		if how == "retired":
			game.population.retire(victim)
		else:
			game.population.kill(victim, "in a test")
		await frames(3)
		var roam := h2.behavior as GhostBehavior
		check(
			roam.mode == GhostBehavior.Mode.ROAM and roam.target == null and roam.faded,
			"its target %s: it fades and roams" % how,
		)
		var gone := await wait_until(when_gone(h2), float(gc.roam_time) + 8.0)
		await frames(2)
		var gold_got := _kill_gold() - gold0
		var corpses_got := game.corpses.corpses.size() - corpses0
		var vanish_note := (
				"it vanishes within %d s of it: no gold, no corpse, and the wave no longer counts it"
				+ " (gone %s, alive %d of %d, kill gold %+d, corpses %+d; gold earned from %s)"
		)
		check(
			gone and w._alive == left0 - 1 and gold_got == 0 and corpses_got == 0,
			vanish_note % ([int(gc.roam_time), gone, w._alive, left0 - 1, gold_got, corpses_got] + _gold_sources()),
		)
	# A miner inside his mine is driven out when the ghost stands by it.
	await clear_enemies()
	var mines: Array = game.world.map_objects.filter(func(o: MapObject) -> bool: return o is Mine)
	if mines.is_empty():
		check(true, "(no mine on this map: the miner part is skipped)")
	else:
		var mine: Mine = mines[0]
		game.economy.add("food", 100)
		var miner := ensure_role("miner") as Miner
		miner.set_process(false)
		miner.mine = mine
		mine.worker = miner
		miner.state = Miner.State.WORKING
		miner.at_home = false
		miner.visible = false
		miner.set_grid_pos(Vector2(mine.visit_tile()))
		var mg := spawn_ghost(Vector2(mine.visit_tile()) + Vector2(6, 0), miner)
		var out := await wait_until(func() -> bool: return miner.state != Miner.State.WORKING, 40.0)
		await frames(2)
		check(
			out and miner.visible and miner.evading and mine.worker == null and miner.mine == null,
			"the ghost at the mine drives the miner out: he runs, and is unassigned",
		)
		await frames(3)
		check(
			not (mg.behavior as GhostBehavior).faded and miner.enemy_nearby(),
			"now it sees him: solid, and he runs for the village",
		)
		mg.vanish()
		# Its road running past the mine (still on the road, in reach): it leaves the road
		# and drives him out all the same, instead of hovering by the mine for ever.
		await clear_enemies()
		miner.evading = false
		miner.mine = mine
		mine.worker = miner
		miner.state = Miner.State.WORKING
		miner.at_home = false
		miner.visible = false
		miner.set_grid_pos(Vector2(mine.visit_tile()))
		var rg := spawn_ghost(Vector2(mine.visit_tile()) + Vector2(0.5, 0), miner, true)
		var rb := rg.behavior as GhostBehavior
		rb.mode = GhostBehavior.Mode.ROAD
		rg.follow(PackedVector2Array([Vector2(mine.visit_tile()) + Vector2(12, 0)]))
		var out2 := await wait_until(func() -> bool: return miner.state != Miner.State.WORKING, 5.0)
		check(
			out2 and rb.mode == GhostBehavior.Mode.SEARCH and miner.visible,
			"a ghost whose road runs past the mine leaves the road there and drives the miner out (mode %d)"
			% rb.mode,
		)
		rg.vanish()
		miner.set_process(true)
	for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
		(e as Enemy).vanish()
	await frames(3)


# --- poison (docs/enemies-design.md §4) ----------------------------------------------------

func _test_poison() -> void:
	var mother_data := EnemyData.find(&"spider_mother") as SpiderMotherData
	print("-- poison")
	await clear_enemies()
	var v := game.player_village
	check(DamageCategoryData.of(Damage.Category.POISON) != null, "poison is a damage category")
	var sm := EnemyData.find(&"spider_mother") as SpiderMotherData
	check(
		sm.attack_category == Damage.Category.POISON and float(sm.siege) == 0.0 and sm.is_lurker(),
		"the spider mother bites with poison and can't break walls: she lurks",
	)
	var at := Vector2(road_out(14))
	var m := spawn("spider_mother", at + Vector2(0, 3))
	# Only the source of the doses here
	m.set_process(false)
	var p := Poison.params(sm)
	var el := _elemental("earth", at, 1000.0)
	el.set_process(false)
	Poison.give(el, 10.0, m)
	var dose := Poison.of(el)
	check(
		dose != null and is_equal_approx(el.hp, 990.0) and is_equal_approx(dose.dose, 10.0 * p.decay),
		"a dose: its first tick at once, the next %s x smaller" % _n(p.decay),
	)
	var running := Poison.total(dose.dose, dose.decay, dose.cutoff)
	Poison.give(el, 1.0, m)
	check(
		Poison.of(el) == dose and is_equal_approx(Poison.total(dose.dose, dose.decay, dose.cutoff), running),
		"a weaker dose doesn't replace it",
	)
	var hp1 := el.hp
	await wait(p.interval + 0.3)
	check(el.hp < hp1 and el.hp > hp1 - 10.0, "a tick later it hurts again, less (%.2f)" % (hp1 - el.hp))
	var all := Poison.total(10.0, p.decay, p.cutoff)
	var ended := await wait_until(func() -> bool: return Poison.of(el) == null, 40.0)
	check(
		ended and absf((1000.0 - el.hp) - all) < 0.01,
		"it wears off below its cut-off, having dealt its total (%.2f of %.2f)" % [1000.0 - el.hp, all],
	)
	el.queue_free()
	# Who can't be poisoned: the undead, the raised, the unnatural.
	var sk := spawn("skeleton", at + Vector2(1, 0))
	var sl := spawn("slime3", at + Vector2(2, 0))
	var gob := spawn("goblin", at + Vector2(3, 0))
	var raised := spawn("goblin", at + Vector2(4, 0))
	raised.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 1.0, 1000.0)
	for e in [sk, sl, gob, raised]:
		Poison.give(e, 5.0, m)
	check(
		Poison.of(sk) == null and Poison.of(sl) == null and Poison.of(raised) == null and Poison.of(gob) != null,
		"skeletons, slimes and the raised can't be poisoned; a goblin can",
	)
	await clear_enemies()
	# Poison already in a villager goes on at home.
	var f := stand_villager("farmer", at + Vector2(-1, 0))
	f.hp = f.max_hp()
	Poison.give(f, 2.0, null)
	f.at_home = true
	f.visible = false
	var hp_home := f.hp
	await wait(Config.POISON_INTERVAL + 0.3)
	check(f.hp < hp_home, "a poisoned villager who got home still takes the ticks")
	f.at_home = false
	f.visible = true
	f.hp = f.max_hp()
	f.set_process(true)
	for c in f.get_children():
		if c is Poison:
			c.queue_free()
	# Her bite poisons; she lurks at the walls and burns no hut through them.
	for k in 3:
		# The big slime above splits when it dies: its young too
		await clear_enemies()
	var huts := v.intact_huts().size()
	var gate_b := game.map.building_at(v.gates[0]) as Building
	var gate_hp := gate_b.hp
	var mother := spawn("spider_mother", Vector2(road_out(5)), 1.0, true)
	mother.max_hp = 1e6
	mother.hp = 1e6
	# No eggs: her spiderlings would break walls
	(mother.behavior as SpiderMotherBehavior).clutches = mother_data.max_clutches
	var lurks := await wait_until(func() -> bool: return mother.is_lurking(), 60.0)
	await wait(10.0)
	check(
		lurks and gate_b.hp == gate_hp and v.intact_huts().size() == huts,
		"at the walls she lurks: the gate takes nothing, no hut burns",
	)
	if not (lurks and gate_b.hp == gate_hp and v.intact_huts().size() == huts):
		var enemy_notes := get_tree().get_nodes_in_group(Groups.ENEMIES).map(func(e: Enemy) -> String:
			var breach := "-"
			if e.siege != null and is_instance_valid(e.siege.breach):
				breach = e.siege.breach.label()
			return "%s at %s breach %s" % [e.label(), e.current_tile(), breach])
		var huts_now := v.intact_huts().size()
		var open_way := game.siege.open_way(v)
		print(
			"    mother: lurks %s at %s, gate %.0f/%.0f, huts %d -> %d, open way %s; enemies %s"
			% [lurks, mother.current_tile(), gate_b.hp, gate_hp, huts, huts_now, open_way, enemy_notes],
		)
	var target := _elemental("earth", mother.grid_pos + Vector2(0.4, 0), 1000.0)
	var bitten := await wait_until(func() -> bool: return Poison.of(target) != null, 10.0)
	check(bitten, "her bite poisons whoever it hits")
	target.queue_free()
	await clear_enemies()
	await clear_corpses()


static func _n(x) -> String:
	return Library._n(float(x))


# --- snake (docs/enemies-design.md §10.14) ----------------------------------------------------

func _test_snake() -> void:
	print("-- snake")
	await clear_enemies()
	await clear_corpses()
	var v := game.player_village
	var sn := EnemyData.find(&"snake") as SnakeData
	var s3 := EnemyData.find(&"slime3") as SlimeData
	check(
		sn.family == "beasts"
		and sn.attack_category == Damage.Category.POISON and float(sn.siege) == 0.0
		and sn.raid == "maul" and sn.is_lurker(),
		"a snake: a beast, poison only, breaks nothing (lurks), mauls",
	)
	check(
		sn.hp == s3.hp and sn.speed == s3.speed and sn.gold_on_kill == s3.gold_on_kill
		and int(sn.collect.food) > 0 and sn.corpse,
		"about a big slime's strength and kill gold; a corpse with food",
	)
	check(
		int(EnemyData.find(&"snake").wave_mix.from_wave) > int(EnemyData.find(&"slime3").wave_mix.from_wave),
		"it comes after the slimes",
	)
	var frames_ok := (
			ResourceLoader.exists("res://art/unit_snake.svg") and ResourceLoader.exists("res://art/corpse_snake.svg")
	)
	for i in int(sn.slither):
		frames_ok = frames_ok and ResourceLoader.exists("res://art/unit_snake_slither_%d.svg" % i)
	check(frames_ok, "art: coiled, %d slither frames, corpse" % int(sn.slither))
	# It slithers: frames by distance moved, coiled when it stops.
	var huts := v.intact_huts().size()
	var s := spawn("snake", Vector2(road_out(10)), 1.0, true)
	s.max_hp = 1e6
	s.hp = 1e6
	var seen := {}
	for i in 90:
		await get_tree().process_frame
		if s.moving:
			seen[s.sprite.texture] = true
	check(
		seen.size() >= 3 and not seen.has(Art.tex("unit_snake")),
		"moving, it shows its slither frames (%d seen)" % seen.size(),
	)
	# At the walls it lurks and goes for whoever is outside.
	var lurks := await wait_until(func() -> bool: return s.is_lurking(), 90.0)
	check(lurks and v.intact_huts().size() == huts, "at intact walls it lurks; no hut lost")
	var still := await wait_until(func() -> bool: return not s.moving, 20.0)
	check(still and s.sprite.texture == Art.tex("unit_snake"), "standing, it is coiled")
	# Someone in its hunt radius it has no way to (a pocket across woods or water): it
	# lets them be and roams on, rather than lying still and staring at them.
	var here := s.current_tile()
	var hunt := float(sn.hunt_radius)
	var cut_off := Vector2i(-1, -1)
	var reach := ceili(hunt)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var t := here + Vector2i(dx, dy)
			# 3 tiles at least: out of biting reach, never its own tile
			var dist := Vector2(t).distance_to(s.grid_pos)
			if (
					cut_off == Vector2i(-1, -1) and dist >= 3.0 and dist <= hunt - 1.0
					and game.world.pathing.is_walkable(t) and s.siege.in_lurk_range(v, t)
					and s.find_way(here, t).size() < 2
			):
				cut_off = t
	var prey := stand_villager("forester", Vector2(cut_off if cut_off != Vector2i(-1, -1) else here))
	if cut_off != Vector2i(-1, -1):
		# Whether it went for them, whether it moved
		var seen_it := [false, false]
		# Not the prey itself: a lambda mustn't hold what may be freed
		var prey_id := prey.get_instance_id()
		await try_until(func() -> bool:
			seen_it[0] = seen_it[0] or (s.behavior as SnakeBehavior)._quarry_id == prey_id
			seen_it[1] = seen_it[1] or s.moving
			return false, 8.0)
		# A roam pick it has no way to costs it a further rest: in a tight spot several can fail in a row.
		await require_until(func() -> bool:
			seen_it[0] = seen_it[0] or (s.behavior as SnakeBehavior)._quarry_id == prey_id
			seen_it[1] = seen_it[1] or s.moving
			return seen_it[1], 22.0)
		check(
			not seen_it[0] and seen_it[1] and is_instance_valid(prey) and not prey.dead and Poison.of(prey) == null,
			"someone it has no way to (%s, from %s): it lets them be and roams on (went for them: %s, moved: %s)"
			% [cut_off, here, seen_it[0], seen_it[1]],
		)
	else:
		print("  (no tile within its hunt radius that it has no way to, from %s: that check is left out)" % here)
	# Someone it can get to: it goes for them and poisons them.
	if not is_instance_valid(prey) or prey.dead:
		prey = stand_villager("forester", s.grid_pos)
	# It picks whom to go for between stretches: next to it, not where a stretch it is on ends
	await require_until(func() -> bool: return not s.moving, 20.0)
	here = s.current_tile()
	var spot := Vector2i(-1, -1)
	for d in [
		Vector2i(2, 0),
		Vector2i(-2, 0),
		Vector2i(0, 2),
		Vector2i(0, -2),
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
		Vector2i(1, 1),
		Vector2i(-1, -1),
		Vector2i(1, -1),
		Vector2i(-1, 1),
	]:
		var t: Vector2i = here + d
		# Woods or water may come up to the walls
		if (
				game.world.pathing.is_walkable(t) and s.siege.in_lurk_range(v, t)
				and s.siege.lurk_way(v, here, t).size() >= 2
		):
			spot = t
			break
	check(spot != Vector2i(-1, -1), "a tile beside it that it has a way to (%s, from %s)" % [spot, here])
	prey.set_grid_pos(Vector2(spot))
	var bit := await wait_until(
		when_gone(prey, func(x: Object) -> bool: return (x as Civilian).dead or Poison.of(x as Civilian) != null),
		30.0,
	)
	check(bit, "it goes for a villager outside it can get to and poisons them")
	if not bit and is_instance_valid(prey):
		var prey_tile := prey.current_tile()
		var walkable := game.world.pathing.is_walkable(prey_tile)
		var in_range := s.siege.in_lurk_range(v, prey_tile)
		print(
			"    snake at %s lurking %s, prey at %s walkable %s in range %s, at home %s, evading %s"
			% [s.current_tile(), s.is_lurking(), prey_tile, walkable, in_range, prey.at_home, prey.evading],
		)
	if is_instance_valid(prey):
		prey.set_process(true)
	# Through a breach it kills a villager in their hut and is gone; no hut burns.
	var people := v.population.civilians.size()
	var w := game.map.building_at(v.gates[0]) as Building
	w.take_damage(1e6)
	var gone := await wait_until(func() -> bool: return s.dead, 90.0)
	check(
		gone and v.intact_huts().size() == huts and v.population.civilians.size() <= people - 1,
		"through the breach it kills a villager and burns no hut",
	)
	_mend_walls(v)
	await clear_enemies()
	await clear_corpses()


## The gold the village has earned from kills (its statistics).
func _kill_gold() -> int:
	return int(game.stats.value(game.player_village.id, "earn.gold.kills"))


## Gold earned so far by source (the statistics), for a failure's message.
func _gold_sources() -> Array:
	var parts: PackedStringArray = []
	var c: Dictionary = game.stats.villages[0]["c"]
	for k: String in c:
		if k.begins_with("earn.gold."):
			parts.append("%s %d" % [k.trim_prefix("earn.gold."), int(c[k])])
	return [", ".join(parts)]



# --- ghouls --------------------------------------------------------------------------------------

## The ghoul (docs/enemies-design.md §10.17): its corpse rises while a living
## ghoul stays near it, weaker each time, until it is laid to rest.
func _test_ghouls() -> void:
	var v := game.player_village
	var gs := EnemyData.find(&"ghoul") as GhoulData
	await clear_enemies()
	await clear_corpses()
	check(
		gs.family == "undead" and gs.unholy and float(gs.resist.poison) == 0.0 and float(gs.resist.holy) > 1.0,
		"a ghoul is undead: unholy, no poison, extra holy damage",
	)
	check(
		float(gs.hp) <= EnemyData.find(&"goblin").hp and int(gs.collect.gold) == 0 and int(gs.collect.food) > 0,
		"as weak as a goblin; its corpse gives food only",
	)
	var slow_most := float(gs.wake_time) * float(gs.wake_jitter.y)
	var quick_least := float(gs.wake_time) * float(gs.wake_jitter.x)
	var at := Vector2(road_out(10))
	# Alone it stays dead.
	var g := spawn("ghoul", at, 2.0)
	var full := g.max_hp
	var gold0 := int(v.economy.amount("gold"))
	kill(g, game.hero)
	await frames(2)
	check(
		int(v.economy.amount("gold")) - gold0 == v.kill_gold(EnemyData.find(&"ghoul").scaled_gold_on_kill()),
		"killed: its kill gold",
	)
	var c: Corpse = game.corpses.corpses.back() if not game.corpses.corpses.is_empty() else null
	check(
		c != null and c.kind == "ghoul" and not c.revivable and not c.at_rest
		and is_equal_approx(c.rise_max, full * float(gs.rise_hp)),
		"it leaves a corpse a necromancer can't raise, with a next life of %d %% of its HP"
		% roundi(100.0 * float(gs.rise_hp)),
	)
	if c == null:
		return
	await wait(slow_most * 1.2)
	check(game.corpses.corpses.has(c) and not c.downed, "no other ghoul near: it lies still and stays dead")
	# A living ghoul near: downed (it twitches), and it gets up after its timer.
	var waker := spawn("ghoul", at + Vector2(1.2, 0.0), 2.0)
	var alive0: int = game.waves._alive
	var t0: float = game.clock
	var twitching := await wait_until(func() -> bool: return c.downed, 2.0)
	var twitched := await wait_until(
		func() -> bool: return not game.corpses.corpses.has(c) or c._twitch_left > 0.0,
		slow_most,
	)
	check(twitching and twitched, "another ghoul near: the body is downed and twitches")
	var risen := await wait_until(
		when_gone(c, func(x: Object) -> bool: return not game.corpses.corpses.has(x)),
		slow_most * 1.5,
	)
	var took: float = game.clock - t0
	var up: Enemy = null
	for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if e != waker and e.kind == "ghoul" and not e.dead:
			up = e
	check(
		risen and up != null and took >= quick_least * 0.9 and took <= slow_most * 1.1 + 0.6,
		"after %.1f-%.1f s it gets up again (%.1f s)" % [quick_least, slow_most, took],
	)
	if up == null:
		return
	check(
		is_equal_approx(up.max_hp, full * float(gs.rise_hp)) and is_equal_approx(up.hp, up.max_hp)
		and up.rises == 1,
		"with %d %% of its max HP, at full HP (%.1f of %.1f)"
		% [roundi(100.0 * float(gs.rise_hp)), up.max_hp, full],
	)
	check(
		up.wave == waker.wave and up.target_village == waker.target_village and game.waves._alive == alive0 + 1,
		"it joins the waker's wave: one more enemy",
	)
	check(
		logs.any(func(l: String) -> bool: return "A slain ghoul gets up again!" in l)
		and game.stats.value(v.id, "ghoul.rises") >= 1.0,
		"the first rise is logged and counted",
	)
	up.speed = 0.0
	# Killed again: its kill gold again, and the next life halves once more.
	gold0 = int(v.economy.amount("gold"))
	kill(up, game.hero)
	await frames(2)
	check(
		int(v.economy.amount("gold")) - gold0 == v.kill_gold(EnemyData.find(&"ghoul").scaled_gold_on_kill()),
		"every life pays its kill gold",
	)
	var c2: Corpse = game.corpses.corpses.back()
	check(
		c2.kind == "ghoul" and c2.rises == 1 and is_equal_approx(c2.rise_max, up.max_hp * float(gs.rise_hp)),
		"the next life: half of that again",
	)
	# The waker walks off: the body lies still, and the timer starts afresh.
	await require_until(func() -> bool: return c2.downed, 2.0)
	await wait(quick_least * 0.6)
	waker.set_grid_pos(at + Vector2(float(gs.wake_range) + 3.0, 0.0))
	var stilled := await wait_until(func() -> bool: return not c2.downed, 1.0)
	waker.set_grid_pos(at + Vector2(1.2, 0.0))
	await require_until(func() -> bool: return c2.downed, 2.0)
	await wait(quick_least * 0.6)
	check(
		stilled and game.corpses.corpses.has(c2),
		"the waker gone out of range: still again; back, the timer starts afresh",
	)
	# Gathered while downed: gone for good.
	game.corpses.remove(c2)
	await wait(slow_most * 1.2)
	check(
		get_tree().get_nodes_in_group(Groups.ENEMIES).filter(
			func(e: Enemy) -> bool: return e.kind == "ghoul" and not e.dead).size() == 1,
		"a downed body carried away never rises")
	# Below min_hp: laid to rest.
	var weak := spawn("ghoul", at, 1.0)
	weak.max_hp = float(gs.min_hp) / float(gs.rise_hp) * 0.9
	weak.hp = weak.max_hp
	kill(weak, game.hero)
	await frames(2)
	var c3: Corpse = game.corpses.corpses.back()
	await wait(slow_most * 1.2)
	check(
		c3.at_rest and game.corpses.corpses.has(c3) and not c3.downed,
		"a next life below %s HP: laid to rest, it never rises" % _n(gs.min_hp),
	)
	await clear_corpses()
	# Holy damage lays it to rest at once.
	var holy := spawn("ghoul", at, 5.0)
	var rest0 := game.stats.value(v.id, "ghoul.laid_to_rest")
	holy.take_damage(1e9, game.hero, Damage.Category.HOLY)
	await frames(2)
	var c4: Corpse = game.corpses.corpses.back()
	await wait(slow_most * 1.2)
	check(
		c4.at_rest and game.corpses.corpses.has(c4) and not c4.downed
		and game.stats.value(v.id, "ghoul.laid_to_rest") == rest0 + 1.0,
		"killed by holy damage: laid to rest (and counted)",
	)
	await clear_corpses()
	# Fire is no exception.
	var burnt := spawn("ghoul", at, 5.0)
	burnt.take_damage(1e9, game.hero, Damage.Category.FIRE)
	await frames(2)
	check(not (game.corpses.corpses.back() as Corpse).at_rest, "killed by fire it can rise again")
	await clear_corpses()
	# A High Priest's aura makes the timer necro_slow x as long.
	var tw: Tower = game.world.towers().filter(func(t: Tower) -> bool: return not t is TownHall)[0]
	var pr := MilitaryUnit.new("high_priest")
	pr.village = v
	pr.state = MilitaryUnit.State.STATIONED
	var old_garrison := tw.garrison
	tw.garrison = pr
	var near_t := Vector2(tw.tile) + Vector2(1.5, 0.5)
	var slowed := spawn("ghoul", near_t, 2.0)
	waker.set_grid_pos(near_t + Vector2(1.0, 0.0))
	var f := Combat.necro_slow(game, near_t)
	kill(slowed, game.hero)
	await frames(2)
	var c5: Corpse = game.corpses.corpses.back()
	await wait(slow_most * 1.2)
	var held := game.corpses.corpses.has(c5) and c5.downed
	var later := await wait_until(
		when_gone(c5, func(x: Object) -> bool: return not game.corpses.corpses.has(x)),
		slow_most * f,
	)
	tw.garrison = old_garrison
	check(f > 1.0 and held and later, "in a High Priest's aura it takes %.0f x as long" % f)
	await clear_enemies()
	await clear_corpses()


## Purely visual dice (a burst's sparks, a corpse's flip, art and twitch) leave
## the global random sequence, which the game's own rolls come from, as it was.
func _test_effect_dice() -> void:
	print("-- effect dice")
	var at := Vector2(game.player_village.center)
	seed(1)
	var expected := randi()
	seed(1)
	for kind: String in ["explosion", "dust", "blow_flame"]:
		Combat.local_burst(game, kind, at, 1.0)
	check(randi() == expected, "a burst's sparks leave the game's random sequence alone")
	seed(1)
	game.corpses.spawn_fallen(at)
	check(randi() == expected, "so do a corpse's flip and a fallen soldier's look")
	var c := game.corpses.spawn("ghoul", 0, at)
	seed(1)
	c.net_downed(true)
	var twitched := false
	# Its own frames only, so nothing else in the game rolls in between.
	for i in 300:
		c.notification(Node.NOTIFICATION_PROCESS)
		twitched = twitched or c.find_children("*", "Sprite2D", false, false).any(
			func(s: Sprite2D) -> bool: return s.rotation != 0.0)
	check(twitched and randi() == expected, "so does a downed body's twitch")
	randomize()
	await clear_corpses()


# --- what a co-op client gets (Replicator) ------------------------------------------------------------

## Enemies as a co-op client has them, in every state and look of their own
## that aqua_bot doesn't cover: what the host describes goes through the
## network's encoding and is applied to a fresh enemy.
func _test_replication() -> void:
	print("-- replication")
	await clear_enemies()
	await clear_corpses()
	var rep := Replicator.new()
	rep.game = game
	_test_replicated_undead(rep)
	await _test_replicated_flyers(rep)
	await _test_replicated_ghost(rep)
	await _test_replicated_riders(rep)
	_test_replicated_thief(rep)
	_test_replicated_spells(rep)
	rep.free()
	# The copies count for no wave and were never hurt: just away with them.
	for node in get_tree().get_nodes_in_group(CLIENT_COPIES):
		node.remove_from_group(Groups.ENEMIES)
		node.queue_free()
	await clear_enemies()
	await clear_corpses()


## An enemy of `kind` that stands still and does nothing by itself, so only
## what the test sets can differ from its copy.
func _still(kind: String, at: Vector2) -> Enemy:
	var e := spawn(kind, at)
	e.set_process(false)
	return e


## A client's new enemy for the host's `e`, standing still like it.
func _client_copy(rep: Replicator, e: Enemy) -> Enemy:
	var desc: Array = bytes_to_var(var_to_bytes(rep._describe(e)))
	var id := game._next_nid
	rep._spawn(id, desc[1], desc[2], desc[3])
	var copy := game.entity(id) as Enemy
	copy.set_process(false)
	copy.add_to_group(CLIENT_COPIES)
	return copy


## The host's `e` as it is now, sent to the client that has `copy` of it.
func _send(rep: Replicator, e: Enemy, copy: Enemy) -> void:
	rep._apply_state(copy, bytes_to_var(var_to_bytes(rep._describe(e)[3])))


## The keys of the host's state of `e` that `copy` would describe otherwise
## ("vis" is each side's own fog).
func _state_diff(rep: Replicator, e: Enemy, copy: Enemy) -> Array[String]:
	var host: Dictionary = rep._describe(e)[3]
	# A list that isn't a full description, as of a dead enemy, differs in everything
	var mine: Array = rep._describe(copy)
	var client: Dictionary = mine[3] if mine.size() > 3 else {}
	var out: Array[String] = []
	for key: String in host:
		if key != "vis" and (not client.has(key) or host[key] != client[key]):
			out.append(key)
	return out


## Same state, same picture?
func _in_step(rep: Replicator, e: Enemy, copy: Enemy) -> bool:
	var diff := _state_diff(rep, e, copy)
	var same := (
			diff.is_empty() and copy.kind == e.kind and copy.sprite.texture == e.sprite.texture
			and copy.modulate.is_equal_approx(e.modulate) and copy.sprite.scale.is_equal_approx(e.sprite.scale)
	)
	if not same:
		print(
			"    %s: state %s; texture %s / %s, modulate %s / %s, scale %s / %s"
			% [
				e.label(),
				diff,
				e.sprite.texture.resource_path,
				copy.sprite.texture.resource_path,
				e.modulate,
				copy.modulate,
				e.sprite.scale,
				copy.sprite.scale,
			],
		)
	return same


func _shadow_shown(e: Enemy, first := true) -> bool:
	var sh := e.flight.shadow if e.flight != null else null
	return sh != null and sh.visible and (not first or sh.get_index() == 0)


func _is_bat(e: Enemy) -> bool:
	return e.flight != null and e.flight.is_bat()


func _is_landed(e: Enemy) -> bool:
	return e.flight != null and e.flight.is_landed()


func _test_replicated_undead(rep: Replicator) -> void:
	var at := Vector2(road_out(10))
	var pale := Color(0.7, 1.0, 0.75, 0.8)
	var plain := _still("orc", at)
	var known := _client_copy(rep, plain)
	check(
		_in_step(rep, plain, known) and not known.is_raised()
		and not known.is_undead() and known.modulate == Color.WHITE,
		"a client's orc: plain",
	)
	plain.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 0.5, 1000.0)
	var fresh := _client_copy(rep, plain)
	_send(rep, plain, known)
	for c: Enemy in [fresh, known]:
		var when := "just met" if c == fresh else "known before"
		check(
			_in_step(rep, plain, c) and c.is_raised() and not c.is_undead()
			and c.is_unholy() and c.modulate == pale and is_equal_approx(c.max_hp, plain.max_hp)
			and c.sprite.texture == Art.tex("unit_orc"),
			"raised: pale, unholy, at half the HP on a client (%s)" % when,
		)
	var ling := _still("spiderling", at)
	ling.make_undead(EnemyData.find(&"necromancer") as NecromancerData)
	var ling2 := _client_copy(rep, ling)
	check(
		_in_step(rep, ling, ling2) and ling2.is_undead() and not ling2.is_raised()
		and ling2.is_unholy() and ling2.modulate == pale,
		"undead from the start: as pale, but not raised",
	)


func _test_replicated_flyers(rep: Replicator) -> void:
	var at := Vector2(road_out(10))
	# A vampire into a bat and back (the change takes a moment).
	var vp := _still("vampire", at)
	var vp2 := _client_copy(rep, vp)
	check(
		_in_step(rep, vp, vp2) and not _is_bat(vp2) and not vp2.flies()
		and (vp2.flight == null or vp2.flight.shadow == null),
		"a client's vampire: on its feet, no shadow",
	)
	vp.set_airborne(true)
	_send(rep, vp, vp2)
	var bat := _client_copy(rep, vp)
	await wait(0.6)
	for c: Enemy in [bat, vp2]:
		check(
			_in_step(rep, vp, c) and _is_bat(c) and c.flies()
			and c.sprite.texture == Art.tex("unit_vampire_bat")
			and c.sprite.scale.is_equal_approx(Vector2(0.5, 0.5)) and _shadow_shown(c),
			"as a bat: it flies, with the bat's look over its shadow (%s)"
			% ("just met" if c == bat else "known before"),
		)
	vp.set_airborne(false)
	_send(rep, vp, vp2)
	await wait(0.6)
	check(
		_in_step(rep, vp, vp2) and not vp2.flies()
		and vp2.sprite.texture == Art.tex("unit_vampire") and not _shadow_shown(vp2),
		"and back on its feet as a vampire, the shadow gone",
	)
	# A vulture lands, eats twice, and takes off again, bigger.
	var vu := _still("vulture", at)
	var vu2 := _client_copy(rep, vu)
	check(
		_in_step(rep, vu, vu2) and vu2.flies() and not _is_landed(vu2) and _shadow_shown(vu2),
		"a client's vulture: in the air over its shadow",
	)
	vu.set_landed(true)
	var vub := vu.behavior as VultureBehavior
	vub.set_meals(vu, 2)
	var big := Vector2(0.6, 0.6)
	var eating := _client_copy(rep, vu)
	_send(rep, vu, vu2)
	for c: Enemy in [eating, vu2]:
		check(
			_in_step(rep, vu, c) and _is_landed(c) and not c.flies()
			and (c.behavior as VultureBehavior).meals == 2
			and c.sprite.texture == Art.tex("unit_vulture_landed")
			and c.sprite.scale.is_equal_approx(big) and not _shadow_shown(c),
			"landed and fed twice: on the ground, a fifth bigger, no shadow (%s)"
			% ("just met" if c == eating else "known before"),
		)
	vu.set_landed(false)
	_send(rep, vu, vu2)
	check(
		_in_step(rep, vu, vu2) and vu2.flies()
		and vu2.sprite.texture == Art.tex("unit_vulture") and vu2.sprite.scale.is_equal_approx(big)
		and _shadow_shown(vu2),
		"off again: flying, still bigger, its shadow back",
	)


func _test_replicated_ghost(rep: Replicator) -> void:
	var gd := EnemyData.find(&"ghost") as GhostData
	var gh := _still("ghost", Vector2(road_out(10)))
	var gh2 := _client_copy(rep, gh)
	check(
		_in_step(rep, gh, gh2)
		and not (gh2.behavior as GhostBehavior).faded and gh2.targetable()
		and gh2.scary() and _shadow_shown(gh2),
		"a client's solid ghost: over its shadow, feared",
	)
	(gh.behavior as GhostBehavior).set_faded(gh, true)
	_send(rep, gh, gh2)
	var unseen := _client_copy(rep, gh)
	await wait(gd.phase_time + 0.2)
	for c: Enemy in [unseen, gh2]:
		check(
			_in_step(rep, gh, c) and (c.behavior as GhostBehavior).faded
			and not c.targetable() and not c.scary()
			and is_equal_approx(c.modulate.a, gd.faded_alpha),
			"faded: all but unseen, untargetable, feared by nobody (%s)"
			% ("just met" if c == unseen else "known before"),
		)
	(gh.behavior as GhostBehavior).set_faded(gh, false)
	_send(rep, gh, gh2)
	await wait(gd.phase_time + 0.2)
	check(
		_in_step(rep, gh, gh2)
		and not (gh2.behavior as GhostBehavior).faded and gh2.targetable()
		and is_equal_approx(gh2.modulate.a, 1.0),
		"and solid again",
	)


func _test_replicated_riders(rep: Replicator) -> void:
	var at := Vector2(road_out(10))
	var r := _still("goblin_raider", at)
	r.take_damage(5.0, null)
	r.mount.charge_ready = true
	var r2 := _client_copy(rep, r)
	# The red of the hit is gone
	await wait(0.2)
	var number_before := r.uid
	check(
		_in_step(rep, r, r2) and r2.is_mounted() and r2.mount.animal == &"wolf"
		and r2.mount_hp() == snappedf(r.mount_hp(), 0.5) and r2.mount_hp() < r2.mount.max_hp
		and r2.mount.max_hp == r.mount.max_hp and r2.hp == r2.max_hp and r2.mount.charge_ready
		and r2.sprite.texture == Art.tex("unit_goblin_raider"),
		"a client's raider: its hurt wolf (%.0f of %.0f HP) and its charge" % [r2.mount_hp(), r2.mount.max_hp],
	)
	r.dismount(null, true)
	_send(rep, r, r2)
	check(
		r2.data() == EnemyData.find(&"goblin"),
		"a client's raider gets a goblin's data with its kind (%s)" % str(r2.data()),
	)
	check(
		r.kind == &"goblin" and _in_step(rep, r, r2) and r2.kind == &"goblin"
		and not r2.is_mounted() and r2.mount_hp() == 0.0
		and r2.sprite.texture == Art.tex("unit_goblin"),
		"its wolf slain, it is a goblin on foot there too",
	)
	check(
		r.behavior is MeleeBehavior and not (r.behavior is MountedBehavior) and r2.behavior is MountedBehavior,
		"only the host changes its behaviour: a client's keeps the raider's",
	)
	check(
		r.uid != number_before and r2.uid == r.uid and r2.label() == r.label(),
		"the goblin has the host's new number there too (%s, the host's %s)" % [r2.label(), r.label()],
	)
	# A captain a scenario put on a horse: a rider by its state alone.
	game.waves._spawn({
		"kind": "legion_captain",
		"spawn": game.map.edge_spawns[0],
		"hp_scale": 1.0,
		"village": game.player_village,
		"mount": "horse",
		"mount_hp": 60.0,
	})
	var cap: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	cap.set_process(false)
	var cap2 := _client_copy(rep, cap)
	check(
		_in_step(rep, cap, cap2) and cap2.is_mounted() and cap2.mount.animal == &"horse"
		and cap2.mount_hp() == 60.0
		and cap2.sprite.texture == Art.tex("unit_legion_captain_mounted"),
		"a captain on a horse: mounted, with the mounted look",
	)
	cap.dismount(null, true)
	_send(rep, cap, cap2)
	check(
		cap.kind == &"legion_captain" and _in_step(rep, cap, cap2) and not cap2.is_mounted()
		and cap2.sprite.texture == Art.tex("unit_legion_captain"),
		"and on foot again",
	)


func _test_replicated_thief(rep: Replicator) -> void:
	var th := _still("thief", Vector2(road_out(10)))
	var th2 := _client_copy(rep, th)
	check(_in_step(rep, th, th2) and not _sack_shown(th2), "a client's thief: empty-handed")
	var tb := th.behavior as ThiefBehavior
	tb.set_loot(th, 20)
	var robber := _client_copy(rep, th)
	_send(rep, th, th2)
	for c: Enemy in [robber, th2]:
		check(
			_in_step(rep, th, c) and _loot(c).loot_gold == 20 and _loot(c).loot_cargo == null and _sack_shown(c),
			"with 20 stolen gold: a sack (%s)" % ("just met" if c == robber else "known before"),
		)
	tb.set_loot(th, 0)
	_send(rep, th, th2)
	check(_in_step(rep, th, th2) and _loot(th2).loot_gold == 0 and not _sack_shown(th2), "the gold gone: no sack")
	var haul := TradeCaravan.Haul.new()
	haul.goods = {"food": 5}
	tb.set_cargo(th, haul)
	_send(rep, th, th2)
	check(
		_in_step(rep, th, th2) and _loot(th2).loot_cargo != null and _loot(th2).loot_gold == 0 and _sack_shown(th2),
		"with a caravan's cargo: a sack too",
	)
	tb.set_cargo(th, null)
	_send(rep, th, th2)
	check(_in_step(rep, th, th2) and _loot(th2).loot_cargo == null and not _sack_shown(th2), "the cargo gone: no sack")


## A spider egg's shell (its EggBehavior).
func _egg(e: Enemy) -> EggBehavior:
	return e.behavior as EggBehavior


## A thief's loot and sack (its ThiefBehavior).
func _loot(e: Enemy) -> ThiefBehavior:
	return e.behavior as ThiefBehavior


func _sack_shown(e: Enemy) -> bool:
	return _loot(e).sack != null and _loot(e).sack.visible


func _test_replicated_spells(rep: Replicator) -> void:
	var at := Vector2(road_out(10))
	var nec := _still("necromancer", at)
	var nb := nec.behavior as NecromancerBehavior
	nb.channel_to = at + Vector2(1.5, 0.5)
	var nec2 := _client_copy(rep, nec)
	var nb2 := nec2.behavior as NecromancerBehavior
	check(
		_in_step(rep, nec, nec2) and nb2.channel_to == at + Vector2(1.5, 0.5),
		"a client's necromancer: its beam to the corpse",
	)
	nb.channel_to = Vector2.INF
	_send(rep, nec, nec2)
	check(_in_step(rep, nec, nec2) and nb2.channel_to == Vector2.INF, "the spell over: no beam")
	var egg := _still("spider_egg", at)
	var egg2 := _client_copy(rep, egg)
	check(
		_in_step(rep, egg, egg2) and not _egg(egg2).shell and not egg2.dead
		and egg2.sprite.texture == Art.tex("unit_spider_egg"),
		"a client's egg: whole",
	)
	_egg(egg).hatch_out(egg)
	var broken := _client_copy(rep, egg)
	_send(rep, egg, egg2)
	for c: Enemy in [broken, egg2]:
		check(
			_in_step(rep, egg, c) and _egg(c).shell and c.dead and not c.targetable()
			and c.sprite.texture == Art.tex("unit_spider_egg_shell"),
			"hatched: only its broken shell (%s)" % ("just met" if c == broken else "known before"),
		)


# --- camp guards: any kind, with a guard's behaviour -----------------------------------------------------

## A camp without monsters of its own on the road tile `at`.
func _make_camp(at: Vector2i) -> MonsterCamp:
	var d := {"kind": "camp", "tile": at, "size": 1, "slice": 0, "monsters": []}
	game.map.objects.append(d)
	return game.world._add_map_object(game.map.objects.size() - 1, d) as MonsterCamp


func _test_camp_guards() -> void:
	print("-- camp guards")
	await clear_enemies()
	await clear_corpses()
	var camp := _make_camp(road_out(14))
	# A vampire on guard has no bat to turn into.
	var below := (EnemyData.find(&"vampire") as VampireData).bat_below
	var vp := camp.add_guard(&"vampire", 10.0)
	var left := vp.max_hp * below * 0.5
	vp.take_damage(vp.max_hp - left, null)
	await wait(0.5)
	check(
		vp.behavior is CampBehavior and not vp.dead and is_equal_approx(vp.hp, left)
		and not _is_bat(vp) and not vp.flies() and vp.targetable()
		and vp.sprite.texture == Art.tex("unit_vampire"),
		"a camp's vampire hurt below %d %% stays on its feet (%.1f of %.0f HP)"
		% [roundi(below * 100.0), vp.hp, vp.max_hp],
	)
	vp.take_damage(vp.max_hp, null, Damage.Category.PROJECTILE)
	check(
		vp.dead and not _is_bat(vp) and camp.alive().is_empty() and camp.cleared,
		"and the next deadly blow kills it, like any fighter",
	)
	var vp2 := _make_camp(road_out(16)).add_guard(&"vampire", 10.0)
	vp2.take_damage(1e9, null, Damage.Category.PROJECTILE)
	check(vp2.dead and not _is_bat(vp2), "even the first, at full HP")
	# A guard's kill gold: to the killer's village, or to nobody.
	var payers := _make_camp(road_out(16))
	var paid := payers.add_guard(&"goblin", 1.0)
	var unpaid := payers.add_guard(&"goblin", 1.0)
	var gold0 := _kill_gold()
	var worth := game.player_village.kill_gold(paid.data().scaled_gold_on_kill())
	var feedback := _kill_feedback(paid, game.hero)
	var shown_once := feedback.count("gold text") == 1 and feedback.count("coin") == 1
	check(worth > 0 and _kill_gold() == gold0 + worth and shown_once,
			"a camp guard the hero kills pays her village, with one gold text and one coin (%s)" % str(feedback))
	feedback = _kill_feedback(unpaid, null)
	check(unpaid.dead and _kill_gold() == gold0 + worth and not feedback.has("gold text") and not feedback.has("coin"),
			"one killed by nobody pays nobody: no gold, no gold text, no coin (%s)" % str(feedback))
	# One a shot kills whose shooter is gone: its unit's village is paid.
	var v := game.player_village
	var shooter := MilitaryUnit.new(&"archer")
	shooter.village = v
	var last_camp := _make_camp(road_out(16))
	var last := last_camp.add_guard(&"goblin", 1.0)
	gold0 = _kill_gold()
	var kills0 := game.stats.value(v.id, "kills")
	var n_logs := logs.size()
	Combat.hit(game, shooter, last, 1e9, null, last.hit_point())
	var told := logs.slice(n_logs).filter(func(l: String) -> bool: return v.village_name in l)
	check(last.dead and _kill_gold() == gold0 + worth, "a guard shot by a unit gone since pays the unit's village")
	check(game.stats.value(v.id, "kills") == kills0 + 1, "and counts as that village's kill")
	check(
		last_camp.cleared and told.size() == 2,
		"the log names the village for the kill and for the cleared camp (%s)" % str(told))
	# Slimes on guard keep their colours through a save.
	var slimes := _make_camp(road_out(18))
	var want := {}
	var colors := (EnemyData.find(&"slime3") as SlimeData).colors
	for color in colors:
		var s := slimes.add_guard(&"slime3", 1.0)
		s.look.set_color(color)
		want[s.nid] = color
	var saved: Array = bytes_to_var(var_to_bytes(SaveGame.capture(game)["guards"]))
	var mine := saved.filter(func(d: Dictionary) -> bool: return int(d["camp"]) == slimes.index)
	for s in slimes.alive():
		s.remove_from_group(Groups.ENEMIES)
		s.queue_free()
	slimes.monsters.clear()
	await frames(2)
	for d: Dictionary in mine:
		slimes.restore_guard(d)
	var got := {}
	for s in slimes.alive():
		if s.sprite.texture == Art.tex("unit_slime3_" + s.look.color):
			got[s.nid] = s.look.color
	check(
		not colors.is_empty() and want.size() == colors.size() and got == want,
		"a camp's slimes keep their colours through a save (%s)" % str(got.values()),
	)
	for s in slimes.alive():
		kill(s)
	await frames(3)
	await _test_camp_guard_walks()
	await clear_enemies()
	await clear_corpses()


## A guard walks (its walk shown) a found way round what blocks it to its foe,
## and back to its spot: never straight through water, buildings or walls.
func _test_camp_guard_walks() -> void:
	var pathing := game.world.pathing
	var c := road_out(20)
	var camp := _make_camp(c)
	# A wall across the straight line from where it stands to the hero, with a way round.
	var wall: Array[Vector2i] = []
	for dy in range(-1, 2):
		var t := c + Vector2i(0, dy)
		if pathing.is_walkable(t):
			wall.append(t)
			pathing.set_solid(t, true)
	# Its spot by the fire off the wall
	var g := camp.add_guard(&"goblin", 50.0)
	var home := (g.behavior as CampBehavior).home
	var start := Vector2(c + Vector2i(-2, 0))
	var foe_at := Vector2(c + Vector2i(2, 0))
	var way := pathing.find_path(Vector2i(start), Vector2i(foe_at))
	check(
		pathing.is_walkable(Vector2i(start)) and pathing.is_walkable(Vector2i(foe_at))
		and not pathing.is_walkable(c) and way.size() > 5,
		"a wall between a camp's guard and the hero, with a way round (%d steps)" % way.size(),
	)
	g.set_grid_pos(start)
	var h := game.hero
	h.hp = h.max_hp()
	h.set_grid_pos(foe_at)
	h.add_to_group(Groups.MELEE_DEFENDERS)
	var walked := 0
	var through := 0
	var t0 := 0.0
	var last := g.grid_pos
	while t0 < 8.0 and g.grid_pos.distance_to(foe_at) > Config.SUMMON_ATTACK_RANGE:
		await get_tree().process_frame
		t0 += get_process_delta_time()
		if g.grid_pos.distance_to(last) > 0.0001 and g.moving:
			walked += 1
		if not pathing.is_walkable(g.current_tile()):
			through += 1
		last = g.grid_pos
	check(
		g.grid_pos.distance_to(foe_at) <= Config.SUMMON_ATTACK_RANGE + 0.05 and through == 0,
		"the guard goes round the wall to the hero, never through it (%d frames inside it)" % through,
	)
	check(walked > 10, "and its walk shows while it goes (%d frames)" % walked)
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.set_grid_pos(Vector2(game.player_village.center))
	h.hp = h.max_hp()
	await wait(0.5)
	walked = 0
	through = 0
	t0 = 0.0
	last = g.grid_pos
	while t0 < 15.0 and g.grid_pos.distance_to(home) > 0.05:
		await get_tree().process_frame
		t0 += get_process_delta_time()
		if g.grid_pos.distance_to(last) > 0.0001 and g.moving:
			walked += 1
		if not pathing.is_walkable(g.current_tile()):
			through += 1
		last = g.grid_pos
	check(
		g.grid_pos.distance_to(home) <= 0.05 and through == 0 and walked > 10,
		"nobody left: it walks back to its spot, round the wall (%d frames walking, %d inside it)"
		% [walked, through],
	)
	await frames(2)
	check(not g.moving, "and stands there")
	# A foe on a tile it can't stand on (as deep water, or forest under the
	# hero's feather boots): it strikes from the tile next to it.
	var f_tile := Vector2i(foe_at)
	pathing.set_solid(f_tile, true)
	h.set_grid_pos(foe_at + Vector2(0.3, 0.2))
	h.add_to_group(Groups.MELEE_DEFENDERS)
	var hp0: float = h.hp
	through = 0
	t0 = 0.0
	while t0 < 8.0 and h.hp >= hp0:
		await get_tree().process_frame
		t0 += get_process_delta_time()
		if not pathing.is_walkable(g.current_tile()):
			through += 1
	check(
		h.hp < hp0 and through == 0,
		"a foe on a tile it can't stand on: it strikes from the next tile (%.1f HP taken, %d frames off the ground)"
		% [hp0 - h.hp, through],
	)
	pathing.set_solid(f_tile, false)
	h.hp = h.max_hp()
	# Beyond its leash (pushed, or loaded there), it still steps back in after a foe.
	var out := Vector2i(-1, -1)
	for r in range(int(Config.CAMP_LEASH) + 1, int(Config.CAMP_LEASH) + 3):
		for dx in range(-r, r + 1):
			for dy in [-r, r]:
				for t: Vector2i in [c + Vector2i(dx, dy), c + Vector2i(dy, dx)]:
					if (
							out.x < 0 and Vector2(t).distance_to(Vector2(c)) > Config.CAMP_LEASH
							and not pathing.find_path(t, f_tile).is_empty()
					):
						out = t
	check(out.x >= 0, "a spot beyond the leash with a way to the hero (%s)" % str(out))
	if out.x >= 0:
		g.set_grid_pos(Vector2(out))
		h.set_grid_pos(foe_at)
		var d0 := g.grid_pos.distance_to(Vector2(c))
		await wait(1.5)
		check(
			g.grid_pos.distance_to(Vector2(c)) < d0 - 0.5,
			"beyond its leash it steps back towards the camp after the hero (%.1f -> %.1f tiles)"
			% [d0, g.grid_pos.distance_to(Vector2(c))],
		)
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.set_grid_pos(Vector2(game.player_village.center))
	h.hp = h.max_hp()
	for t in wall:
		pathing.set_solid(t, false)
	kill(g)
	await frames(3)


# --- changing the path under an enemy -------------------------------------------------------------------

## What the behaviours do to a path besides `follow`: forget it, swap it, take a step back.
func _test_path_changes() -> void:
	print("-- path changes")
	var at := Vector2(road_out(8))
	var e := _still("goblin", at)
	var way := PackedVector2Array([at, at + Vector2(1.0, 0.0), at + Vector2(2.0, 0.0)])
	e.set_walk_speed(1.0)
	e.follow(way)
	var index := e.path_index
	e.self_moved = false
	e.walk_own(10.0)
	check(e.path_index == way.size() and e.self_moved, "a goblin walks its path to the end")
	e.undo_walk(at, index)
	check(
		e.grid_pos == at and e.path_index == index and not e.self_moved,
		"a walk taken back: where it was, on its way to the same point",
	)
	var longer := way.duplicate()
	longer.append(at + Vector2(3.0, 0.0))
	e.set_grid_pos(at + Vector2(0.5, 0.0))
	e.swap_path(longer)
	check(e.path == longer and e.path_index == index, "a path swapped under it: it goes on, not back to the start")
	e.clear_path()
	check(e.path.is_empty() and e.path_index == 0 and e.moving, "a path forgotten: none left, its walking look stays")
	kill(e)
