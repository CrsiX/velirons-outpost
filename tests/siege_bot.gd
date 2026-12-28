extends "res://tests/bot_base.gd"
## Headless test of building HP, devastation, repairs, gate and wall levels,
## and enemies breaking into the village (docs/siege-design.md). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/siege_bot.tscn
## Exits 0 when every check passes.

const SEED := 778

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
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	_bench_hero(true)
	game.economy.add("materials", 2000)
	game.economy.add("gold", 2000)
	game.siege.raid_hut_weight = 1.0  # (raiders burn huts; _test_raid_targets flips the coin)
	Engine.time_scale = 6.0
	_test_hp()
	_test_town_hall()
	_test_hp_panels()
	_test_inside()
	await _test_hall_levels()
	await _test_builder_crew()
	await _test_last_stand()
	await _test_repair()
	await _test_devastated_tower()
	await _test_farm()
	await _test_levels()
	_test_teardown_refund()
	await _test_huts_first()
	await _test_queue_rules()
	await _test_chain()
	_test_field()
	await _test_break_in()
	await _test_weaker_wall()
	await _test_broken_wall()
	await _test_fight_first()
	await _test_flyer()
	await _test_slip()
	await _test_witch()
	_test_defense()
	await _test_no_siege()
	await _test_lurk_round_the_gate()
	await _test_road_end()
	await _test_lurkers_leave()
	await _test_exposed()
	_test_hero_targets()
	await _test_push()
	await _test_raid_targets()
	await _test_raid_target_gone()
	await _test_blow_rate()
	_test_save()
	_test_stats()
	await _test_stand_lost()
	finish()


# --- helpers --------------------------------------------------------------------------------------

## An enemy of `kind` at `at` (grid), walking the roads to the village from there.
func spawn(kind: String, at: Vector2) -> Enemy:
	game.waves._spawn({"kind": kind, "spawn": game.map.land_spawns()[0], "hp_scale": 1.0, "village": game.player_village})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(at)
	var road := game.world.pathing.nearest_road(Vector2i(at.round()))
	var route := game.world.pathing.enemy_route(road, RandomNumberGenerator.new(), -1)
	var pts := PackedVector2Array([at])
	for t in route:
		pts.append(Vector2(t))
	e.follow(pts)
	return e


## A standing enemy at `at` that never walks.
func spawn_still(kind: String, at: Vector2) -> Enemy:
	var e := spawn(kind, at)
	e.speed = 0.0
	e.follow(PackedVector2Array([at, at + Vector2(0.001, 0)]))
	return e


## The gate whose road we use, and the way into the village through it.
func gate() -> StaticPiece:
	return game.map.building_at(game.player_village.gates[0]) as StaticPiece


## One step from the gate into the village.
func inward(g: Vector2i) -> Vector2i:
	var r := game.player_village.rect
	if g.x == r.position.x:
		return Vector2i(1, 0)
	if g.x == r.end.x - 1:
		return Vector2i(-1, 0)
	if g.y == r.position.y:
		return Vector2i(0, 1)
	return Vector2i(0, -1)


## The two walls beside the gate.
func walls_beside(g: Vector2i) -> Array[StaticPiece]:
	var d := inward(g)
	var side := Vector2i(d.y, d.x)
	var out: Array[StaticPiece] = []
	for t in [g + side, g - side]:
		var b = game.map.building_at(t)
		if b is StaticPiece and b.kind == "wall":
			out.append(b)
	return out


## A road tile about `steps` road tiles out from the gate.
func road_out(steps: int) -> Vector2i:
	var g: Vector2i = game.player_village.gates[0]
	var t := g
	var seen := {g: true}
	for i in steps:
		var nxt := t
		for n in MapData.neighbors4(t):
			if game.map.road_at(n) and not seen.has(n) and not game.map.in_village(n):
				nxt = n
				break
		if nxt == t:
			break
		seen[nxt] = true
		t = nxt
	return t


## Every village piece whole and at level 1 again; every hut standing.
func reset_village() -> void:
	for b in game.player_village.buildings():
		if b is StaticPiece or b.kind == "wall_tower":
			b.level = 1
			if b.devastated:
				b.set_devastated(false)
			b.hp = b.max_hp()
			b.refresh()
			b.queue_redraw()
		if b is Hut and (b as Hut).ruined:
			(b as Hut).ruined = false
			b.refresh()
		if b is TownHall:
			if b.devastated:
				b.set_devastated(false)
			b.hp = b.max_hp()
			b.refresh()
	var v := game.player_village
	v.last_stand = -1.0
	v.hall_lost = false
	v.no_more_stands = false
	game.siege.mark_stale(v, true)


## The village's town hall.
func hall() -> TownHall:
	return game.player_village.town_hall()


func intact() -> int:
	return game.player_village.intact_huts().size()


## Lets the builders finish everything queued.
func finish_work() -> void:
	await require_until(func() -> bool: return game.construction.queue.is_empty(), 90.0)


# --- config ---------------------------------------------------------------------------------------

func _test_config() -> void:
	var hp := func(kind: StringName) -> Array: return Array(BuildingData.find(kind).hp)
	check(hp.call(&"gate").slice(0, 3) == [80.0, 160.0, 320.0] and hp.call(&"wall").slice(0, 3) == [100.0, 200.0, 400.0] and hp.call(&"wall_tower").slice(0, 3) == [200.0, 400.0, 800.0] and hp.call(&"hut") == [1.0], "HP: gate 80/160/320, wall 100/200/400, wall tower 200/400/800 (levels 1-3), hut 1")
	check(hp.call(&"gate")[0] < hp.call(&"wall")[0], "a gate is weaker than a wall at level 1")
	for kind in BuildingData.ids():
		var d := BuildingData.find(kind)
		check(not d.hp.is_empty() and (d.level_table == null or d.hp.size() == d.level_count()), "%s has HP for each level" % kind)
		if d.level_table:
			check(d.at_level(d.level_count() + 1) == d.at_level(d.level_count()) and d.at_level(0) == d.at_level(1), "%s: a level past its table reads its last (or first) entry" % kind)
	check(BuildingData.find(&"hut").cost.materials == 80 and Hut.rebuild_cost().materials == 40, "a hut lists 80 material; rebuilding one costs 40")
	check(RuinedTower.restore_cost().to_dict() == {"materials": 15}, "restoring a ruined watchtower: half its price")
	for art in ["wall_ruin", "gate_ruin", "wall_tower_ruin", "rubble", "gate_2", "gate_3", "wall_2", "wall_3"]:
		check(ResourceLoader.exists("res://art/%s.svg" % art), "art: %s" % art)
	check(EnemyData.find(&"rat").entry == EnemyData.Entry.SLIP and EnemyData.find(&"thief").entry == EnemyData.Entry.SLIP, "rats and thieves slip through gates")
	check(EnemyData.find(&"goblin").siege > 0.0 and EnemyData.find(&"necromancer").siege == 0.0, "goblins hurt walls, necromancers can't")


# --- HP, repairs, devastation ------------------------------------------------------------------------

func _test_hp() -> void:
	var g := gate()
	var w := walls_beside(g.tile)
	var corners := game.player_village.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower")
	check(g.hp == 80.0 and g.max_hp() == 80.0 and not w.is_empty() and w[0].hp == 100.0 and corners.size() == 4 and corners[0].hp == 200.0, "the village's pieces start at full HP")
	var hut: Hut = game.player_village.intact_huts()[0]
	check(hut.max_hp() == 1.0 and not hut.can_repair(), "a hut has 1 HP and is rebuilt, not repaired")


func _test_repair() -> void:
	var g := gate()
	g.take_damage(30.0)
	check(g.hp == 50.0 and not g.devastated and g.working(), "a gate hit for 30: 50 / 80 HP, still standing")
	var info := game.building_info(g)
	var labels: Array = info["actions"].map(func(a: Dictionary) -> String: return a["label"])
	check(info["lines"].any(func(l: String) -> bool: return "{hp} 50 / 80" in l) and labels.any(func(l: String) -> bool: return l.begins_with("Repair")), "its panel shows its HP and offers a repair")
	# 40 (its repair price) x 50 % x 30 / 80 missing = 7.5 -> 8
	check(g.repair_cost().to_dict() == {"materials": 8},
		"the repair costs half the price times the missing share, rounded up (%s)" % g.repair_cost().text())
	await wait(1.0)
	check(g.hp == 50.0, "it doesn't heal by itself")
	var mat := int(game.economy.amount("materials"))
	var r := game.command("repair", {"building": g.nid})
	check(r["ok"] and mat - int(game.economy.amount("materials")) == 8 and g.repairing, "the repair is ordered and paid")
	await finish_work()
	check(g.hp == 80.0 and not g.repairing and logs.any(func(l: String) -> bool: return "repaired" in l), "a builder repairs it to full HP")
	check(not game.command("repair", {"building": g.nid})["ok"], "nothing to repair at full HP")
	# Cancelling before any work refunds it all.
	g.take_damage(40.0)
	mat = int(game.economy.amount("materials"))
	game.command("repair", {"building": g.nid})
	game.construction.cancel(g)
	check(int(game.economy.amount("materials")) == mat and not g.repairing and g.hp == 40.0, "a repair cancelled before any work: everything back")
	reset_village()


func _test_devastated_tower() -> void:
	var v := game.player_village
	var spot := find_spot("watchtower", v.center + Vector2i(6, 0))
	var r := game.command("place_building", {"kind": "watchtower", "tile": spot})
	await finish_work()
	var tw := game.entity(int(r.get("id", 0))) as Tower
	check(tw != null and tw.complete and tw.hp == 100.0 and tw.is_solid(), "a new watchtower: 100 HP")
	var ar := game.army.recruit("archer")
	game.army.station(ar, tw)
	await require_until(func() -> bool: return tw.garrison == ar, 60.0)
	tw.take_damage(1000.0)
	check(tw.devastated and tw.hp == 0.0 and not tw.working() and not tw.is_solid() and tw.sight_radius() == 0.0, "at 0 HP it is devastated: it does nothing, blocks nothing, sees nothing")
	check(tw.garrison == null and (ar.state == MilitaryUnit.State.RETURNING or ar.state == MilitaryUnit.State.RESERVE), "its archer walks back home")
	check(logs.any(func(l: String) -> bool: return "devastated" in l), "logged")
	check(game.building_info(tw)["title"].begins_with("Devastated"), "its panel says so")
	check(game.army.station_error(ar, tw) != "", "nobody can be stationed on it")
	check(not tw.can_upgrade(), "it can't be upgraded")
	check(tw.repair_cost().to_dict() == {"materials": 15},
		"repairing it costs half its price (%s)" % tw.repair_cost().text())
	game.command("repair", {"building": tw.nid})
	await finish_work()
	check(not tw.devastated and tw.hp == 100.0 and tw.working() and tw.is_solid(), "repaired, it works again")
	# A ruined watchtower restored: a devastated watchtower repaired.
	game.construction.order_upgrade(tw)
	await finish_work()
	check(tw.level == 2 and tw.hp == 200.0, "a level 2 watchtower has 200 HP")
	tw.take_damage(1000.0)
	check(tw.repair_cost().to_dict() == {"materials": 30},
		"devastated after an upgrade: half of price and upgrade (%s)" % tw.repair_cost().text())
	game.command("repair", {"building": tw.nid})
	await finish_work()
	var top := tw.building_data().level_count()
	var saved := SaveGame.building_state(tw)
	saved["lvl"] = top + 5
	SaveGame.apply_building(tw, saved)
	check(tw.level == top and tw.range_tiles() > 0.0 and not game.building_info(tw)["title"].is_empty(), "a saved level past the table is held to its last (%d)" % tw.level)
	game.world.remove_building(tw)
	await frames(2)


func _test_farm() -> void:
	var farm: Farm = game.player_village.buildings().filter(func(b: Building) -> bool: return b is Farm)[0]
	var farmer := farm.worker
	farm.take_damage(farm.max_hp() * 0.3)
	await frames(2)
	check(farm.hp_bar_shown, "a hurt farm shows its HP bar")
	farm.take_damage(1000.0)
	check(farm.devastated and farm.worker == null and not farm.working(), "a devastated farm loses its farmer")
	check(farm._rubble != null and farm._rubble.visible, "rubble lies on it")
	await frames(2)
	check(not farm.hp_bar_shown, "a devastated farm shows no HP bar")
	game.command("repair", {"building": farm.nid})
	await finish_work()
	check(not farm.devastated and farm.working() and farm.worker != null, "repaired, a farmer takes it again (%s)" % (farm.worker.label() if farm.worker else "none"))
	check(farmer == null or farm.worker == farmer, "the same farmer")


func _test_levels() -> void:
	var g := gate()
	g.take_damage(30.0)
	check(g.can_upgrade() and g.upgrade_cost().to_dict() == {"materials": 30}, "a gate can be upgraded (30 material)")
	var r := game.command("upgrade_tower", {"building": g.nid})
	await finish_work()
	check(r["ok"] and g.level == 2 and g.max_hp() == 160.0 and g.hp == 130.0, "level 2: 160 max HP, keeping the 30 it was missing (%.0f)" % g.hp)
	check(g.sprite.texture == Art.tex("gate_2"), "it looks it")
	g.take_damage(1000.0)
	check(g.devastated and not g.can_upgrade() and g.sprite.texture == Art.tex("gate_ruin"), "a devastated gate: its ruin, no upgrade")
	check(g.repair_cost().to_dict() == {"materials": 35},
		"its repair: half of price and upgrade (%s)" % g.repair_cost().text())
	var w := walls_beside(g.tile)[0]
	check(w.upgrade_cost().to_dict() == {"materials": 35}, "a wall upgrades for 35")
	reset_village()


func _test_teardown_refund() -> void:
	var farm: Farm = game.player_village.buildings().filter(func(b: Building) -> bool: return b is Farm)[0]
	farm.hp = farm.max_hp() * 0.5
	# 50 material x 33 % x 50 % = 8.25 -> 8
	check(farm.teardown_refund() == 8, "tear-down gives back less of a damaged building (%d)" % farm.teardown_refund())
	farm.hp = 0.0
	check(farm.teardown_refund() == 0, "nothing of a devastated one")
	farm.hp = farm.max_hp()


## The queue's buckets (BuildQueueData): gate and wall repairs, hut
## rebuilds, wall tower repairs, gate and wall upgrades, wall tower upgrades,
## military repairs, new military buildings, military upgrades, the rest;
## each job ordered in the reverse order, so the queue's own order is no help.
func _test_huts_first() -> void:
	var c := game.construction
	var v := game.player_village
	await finish_work()
	game.economy.add("materials", 2000)
	var g := gate()
	var walls := walls_beside(v.gates[0])
	var corner: Building = v.buildings().filter(func(x: Building) -> bool: return x.kind == "wall_tower")[0]
	var farm: Building = v.buildings().filter(func(x: Building) -> bool: return x is Farm and x.working())[0]
	farm.take_damage(30.0)
	c.order_repair(farm)  # 9: the rest
	var wt := c.place("watchtower", find_spot("watchtower", v.center + Vector2i(-7, 0)))
	wt.progress = wt.build_time
	c.queue.erase(wt)
	c.complete(wt)
	c.order_upgrade(wt)  # 8: a military upgrade
	var tower := c.place("watchtower", find_spot("watchtower", v.center + Vector2i(7, 0)))  # 7: a new military building
	var hurt := c.place("watchtower", find_spot("watchtower", v.center + Vector2i(0, 7)))
	hurt.progress = hurt.build_time
	c.queue.erase(hurt)
	c.complete(hurt)
	hurt.take_damage(40.0)
	c.order_repair(hurt)  # 6: a military repair
	var corner2: Building = v.buildings().filter(func(x: Building) -> bool: return x.kind == "wall_tower" and x != corner)[0]
	c.order_upgrade(corner2)  # 5: a wall tower upgrade
	c.order_upgrade(walls[0])  # 4: a wall upgrade
	corner.take_damage(50.0)
	c.order_repair(corner)  # 3: a wall tower repair
	var hut: Hut = v.intact_huts().back()
	var res := hut.resident
	hut.resident = null  # (nobody dies in this test)
	hut.destroy("test")
	hut.resident = res
	c.order_rebuild(hut)  # 2: a hut rebuild
	g.take_damage(30.0)
	c.order_repair(g)  # 1: a gate repair, ordered last
	var want: Array[Building] = [g, hut, corner, walls[0], corner2, hurt, tower, wt, farm]
	var got: Array[Building] = []
	for site in c.queue:
		site.builder_crew.clear()
	var again := c.claim(game.hero)
	c.release(again, game.hero, false)
	check(again == g and c.claim(game.hero) == g, "the gate repair ordered last comes first, and again when picked anew (after fleeing)")
	c.release(g, game.hero, false)
	for i in want.size():
		var s := c.claim(game.hero)
		got.append(s)
	var names := got.map(func(x: Building) -> String: return x.label() if x else "-")
	check(got == want, "builders take the buckets in order: gate repair, hut, wall tower repair, wall upgrade, wall tower upgrade, tower repair, new tower, tower upgrade, the rest (%s)" % ", ".join(names))
	check(Construction.job_type(hut) == "repair" and Construction.job_type(tower) == "build" and Construction.job_type(walls[0]) == "upgrade", "a hut rebuild counts as a repair")
	for site in got:
		if site:
			c.release(site, game.hero, false)
	for site: Building in want:
		c.cancel(site)
	hurt.hp = hurt.max_hp()
	tower = null
	reset_village()
	await finish_work()


## Config.BUILD_QUEUE_*: within a bucket the nearest job, unless an older one
## has waited long enough; started jobs first; a job fled from too often
## drops a bucket until it has been calm a while; none with an enemy in sight
## near it.
func _test_queue_rules() -> void:
	var c := game.construction
	var v := game.player_village
	await finish_work()
	var hero := game.hero
	var from: Vector2 = Vector2(v.center) if hero.at_home else hero.grid_pos
	var cands: Array = v.buildings().filter(func(b: Building) -> bool: return b is Workplace and b.working())
	cands.sort_custom(func(a: Building, b: Building) -> bool: return Vector2(a.tile).distance_to(from) < Vector2(b.tile).distance_to(from))
	var near: Building = cands.front()
	var far: Building = cands.back()
	far.take_damage(10.0)
	c.order_repair(far)  # (older)
	near.take_damage(10.0)
	c.order_repair(near)
	var first := c.claim(hero)
	check(c.bucket(near) == c.bucket(far) and first == near, "the same bucket: the nearest job first")
	c.release(first, hero, false)
	var gap := Vector2(far.tile).distance_to(from) - Vector2(near.tile).distance_to(from)
	far.queued_at -= (gap / Config.BUILD_QUEUE_AGE_TILES_PER_MIN + 0.5) * 60.0
	first = c.claim(hero)
	check(first == far, "but one that has waited long enough goes first (%.0f tiles further)" % gap)
	c.release(first, hero, false)
	near.repair_progress = 0.1
	first = c.claim(hero)
	check(first == near, "a job already started goes first in its bucket")
	c.release(first, hero, false)
	# Demoted after fleeing from it twice; back once calm.
	var g := gate()
	g.take_damage(20.0)
	c.order_repair(g)
	var hut: Hut = v.intact_huts().back()
	var res := hut.resident
	hut.resident = null  # (nobody dies in this test)
	hut.destroy("test")
	hut.resident = res
	c.order_rebuild(hut)
	hut.progress = 0.1  # (started: first in its bucket)
	first = c.claim(hero)
	check(first == g, "a gate repair before a hut rebuild")
	var b0 := c.bucket(g)
	for i in Config.BUILD_QUEUE_DEMOTE_AFTER:
		c.release(g, hero, false, true)
		if i + 1 < Config.BUILD_QUEUE_DEMOTE_AFTER:
			c.claim(hero)
	first = c.claim(hero)
	check(c.bucket(g) == b0 + 1 and c.bucket(g) == c.bucket(hut) and first == hut, "fled from %d times, the gate drops a bucket: the hut rebuild under way goes first" % Config.BUILD_QUEUE_DEMOTE_AFTER)
	c.release(first, hero, false)
	c._process(Config.BUILD_QUEUE_DEMOTE_CALM + 0.1)
	first = c.claim(hero)
	check(g.interrupts == 0 and first == g, "and is back after %d s without enemies near it" % int(Config.BUILD_QUEUE_DEMOTE_CALM))
	c.release(first, hero, false)
	# An enemy in sight near a job outside the walls: skipped meanwhile. The
	# gate is worked from inside, safe while no enemy has broken in.
	var e := spawn_still("goblin", Vector2(road_out(2)))
	check(not c.in_danger(g), "a gate (worked from inside the walls) is safe with a goblin outside it")
	c.release(g, hero, false)
	near.repair_progress = 0.0
	var wp: Building = cands.filter(func(b: Building) -> bool: return b is Workplace)[0]
	e.set_grid_pos(Vector2(wp.work_tile()) + Vector2(0.3, 0.3))  # (in the building's sight)
	game.fog.update_surveillance()
	check(c.in_danger(wp), "a job outside with an enemy in sight near it waits (%s, watched %s)" % [wp.label(), game.fog.is_watched_by(game.player_village.id, e.current_tile())])
	kill(e)
	await clear_enemies()
	for site: Building in [far, near, g, hut]:
		c.cancel(site)
		site.hp = site.max_hp()
	reset_village()


## A builder done with a job walks straight on to the next one close by.
func _test_chain() -> void:
	var c := game.construction
	await finish_work()
	var builders: Array = game.population.civilians.filter(func(x: Civilian) -> bool: return x is Builder)
	var walls := walls_beside(game.player_village.gates[0])
	for w in walls:
		w.take_damage(30.0)
		c.order_repair(w)
	var done := await wait_until(func() -> bool: return walls.any(func(w: Building) -> bool: return w.hp >= w.max_hp()), 90.0)
	var other: Building = walls[0] if walls[0].hp < walls[0].max_hp() else walls[1]
	var b: Builder = builders[0] if builders.size() == 1 else null
	check(done and walls.size() == 2 and b != null and not b.at_home and b.job.site == other, "the builder goes straight on to the wall next to it, not home first")
	await finish_work()
	reset_village()


# --- the siege field ----------------------------------------------------------------------------------

func _test_field() -> void:
	var v := game.player_village
	var g := gate()
	var front := g.tile - inward(g.tile)
	var s := game.siege
	check(s.in_zone(v, front) and not s.in_zone(v, v.rect.position - Vector2i(5, 5)), "the band around the walls is the siege zone")
	check(s.next_step(v, front, false) == g.tile and s.barrier_at(v, g.tile) == g, "in front of the gate the way in leads through it")
	# A corner tower: broken, it leads nowhere while both its walls stand.
	var corner: Building = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower")[0]
	var adj_huts := MapData.neighbors4(corner.tile).filter(func(t: Vector2i) -> bool: return s.hut_at(v, t) != null)
	check(adj_huts.is_empty(), "no hut is next to a corner (only diagonally)")
	corner.take_damage(1e6)
	check(corner.devastated and not corner.is_solid(), "a corner tower can be devastated")
	var through := s.value(v, corner.tile, false)
	var wall_cost := s.enter_cost(v, walls_beside(g.tile)[0].tile, false)
	check(through >= wall_cost, "through a broken corner tower still means breaking a wall (%d >= %d)" % [through, wall_cost])
	reset_village()


func _test_break_in() -> void:
	var g := gate()
	var huts := intact()
	var gob := spawn("goblin", Vector2(road_out(7)))
	gob.max_hp = 1e6
	gob.hp = 1e6
	var at_gate := await wait_until(func() -> bool: return gob.siege.breach == g, 40.0)
	check(at_gate and gob.is_sieging(), "a goblin leaves its road near the village and goes for the gate")
	await wait(3.0)
	check(not gob.dead and g.hp < 80.0 and intact() == huts and gob.current_tile() != g.tile, "it stops in front of the gate and hits it (%.0f HP left); no hut burns yet" % g.hp)
	var gone := await wait_until(func() -> bool: return gob.dead, 60.0)
	check(gone and g.devastated, "the gate breaks; the goblin walks in")
	var burnt := game.player_village.huts().filter(func(h: Hut) -> bool: return h.ruined)
	check(intact() == huts - 1 and burnt.size() == 1 and Vector2(burnt[0].tile).distance_to(Vector2(g.tile)) <= 3.0, "it burns the hut nearest the gate")
	check(logs.any(func(l: String) -> bool: return "under attack" in l), "the first blow at the gate is announced")
	reset_village()


func _test_weaker_wall() -> void:
	var g := gate()
	g.level = 3
	g.hp = g.max_hp()
	var w := walls_beside(g.tile)[0]
	w.hp = 20.0
	game.siege.mark_stale(game.player_village, true)
	var gob := spawn("goblin", Vector2(road_out(7)))
	gob.max_hp = 1e6
	gob.hp = 1e6
	var hit := await wait_until(func() -> bool: return is_instance_valid(gob.siege.breach) and gob.siege.breach != null, 40.0)
	check(hit and gob.siege.breach == w, "with the gate upgraded, the weaker wall beside it is attacked (%s)" % (gob.siege.breach.label() if hit else "none"))
	var gone := await wait_until(func() -> bool: return gob.dead, 40.0)
	check(gone and w.devastated and g.hp == g.max_hp(), "it breaks the wall and gets in past the gate")
	reset_village()


func _test_broken_wall() -> void:
	var g := gate()
	var w := walls_beside(g.tile)[0]
	w.take_damage(1e6)
	var huts := intact()
	var gob := spawn("goblin", Vector2(road_out(7)))
	var gone := await wait_until(func() -> bool: return gob.dead, 40.0)
	check(gone and g.hp == g.max_hp() and intact() == huts - 1, "a broken wall: enemies walk round the gate and in through the gap")
	reset_village()


func _test_fight_first() -> void:
	var g := gate()
	var gob := spawn("goblin", Vector2(road_out(7)))
	gob.max_hp = 1e6
	gob.hp = 1e6
	await require_until(func() -> bool: return gob.siege.breach == g, 40.0)
	var hero := game.hero
	hero.base_max_hp = 1e6
	hero.hp = 1e6
	_bench_hero(false)
	hero.set_grid_pos(gob.grid_pos + Vector2(0.4, 0.0))
	await wait(2.0)
	var hp0 := g.hp
	await wait(2.0)
	check(logs.any(func(l: String) -> bool: return "fights the hero" in l) and g.hp == hp0, "a defender comes first: the goblin turns from the gate to fight the hero")
	_bench_hero(true)
	await clear_enemies()
	hero.hp = 100.0
	hero.base_max_hp = HeroData.instance().hp_at(hero.level)
	hero.hp = hero.max_hp()
	reset_village()


func _test_flyer() -> void:
	var g := gate()
	var huts := intact()
	var ga := spawn("gargoyle", Vector2(road_out(6)))
	var gone := await wait_until(func() -> bool: return ga.dead, 60.0)
	check(gone and g.hp == g.max_hp() and intact() == huts - 1, "a gargoyle flies over the walls and burns a hut; the gate is untouched")
	reset_village()


func _test_slip() -> void:
	var v := game.player_village
	var g := gate()
	v.economy.add("food", 500 - v.economy.amount("food"))
	var rat := spawn("rat", Vector2(road_out(4)))
	rat.max_hp = 1e6
	rat.hp = 1e6
	for b in game.world.buildings:
		if b is Farm:
			(rat.behavior as RatBehavior).ignore(b)  # (straight to the gate)
	var at := await wait_until(func() -> bool: return rat.dead or rat.current_tile() == g.tile, 40.0)
	check(at and not rat.dead, "a rat reaches the gate")
	await wait(1.5)
	check(not rat.dead and rat.siege.slip_time > 0.0 and not logs.any(func(l: String) -> bool: return "got into the village and ate" in l), "an intact gate holds it a while")
	var gone := await wait_until(when_gone(rat, func(x: Object) -> bool: return x.dead), 20.0)
	check(gone and logs.any(func(l: String) -> bool: return "got into the village and ate" in l) and g.hp == g.max_hp(), "then it slips through and eats food; the gate is unhurt")
	reset_village()


func _test_witch() -> void:
	var g := gate()
	var wi := spawn("witch", Vector2(road_out(7)))
	wi.max_hp = 1e6
	wi.hp = 1e6
	var hurt := await wait_until(func() -> bool: return g.hp < g.max_hp(), 60.0)
	check(hurt and not wi.dead, "a witch casts her bolts at the gate when nothing else is in range")
	await clear_enemies()
	reset_village()


## Defence classes (docs/siege-design.md §2b): stone and wood take half from
## projectiles, wood more from fire, no building anything from poison.
func _test_defense() -> void:
	var g := gate()
	var w := walls_beside(g.tile)[0]
	check(g.defense() == "stone_defense" and game.player_village.intact_huts()[0].defense() == "civilian", "a stone gate is stone defence, a hut civilian")
	var hp0 := g.hp
	g.take_damage(10.0, null, Damage.Category.PROJECTILE)
	check(is_equal_approx(g.hp, hp0 - 5.0), "a stone gate takes half from arrows (%.1f)" % (hp0 - g.hp))
	g.take_damage(10.0, null, Damage.Category.POISON)
	check(is_equal_approx(g.hp, hp0 - 5.0), "poison does nothing to it")
	w.made_of = "wood"
	var whp := w.hp
	w.take_damage(10.0, null, Damage.Category.FIRE)
	check(w.defense() == "wood_defense" and is_equal_approx(w.hp, whp - 15.0), "a wooden wall takes x1.5 from fire (%.1f)" % (whp - w.hp))
	w.made_of = "stone"
	var huts := intact()
	var hut: Hut = game.player_village.intact_huts()[0]
	hut.take_damage(50.0, null, Damage.Category.POISON)
	check(hut.is_intact() and intact() == huts, "a poison blow doesn't burn a hut")
	reset_village()


## A necromancer can't hurt the walls: it lurks outside them (never through
## a held wall), and goes in once a wall is broken (docs/enemies-design.md §9).
func _test_no_siege() -> void:
	var v := game.player_village
	var g := gate()
	var huts := intact()
	for c in game.corpses.corpses.duplicate():
		game.corpses.remove(c)
	var ne := spawn("necromancer", Vector2(road_out(6)))
	ne.max_hp = 1e6
	ne.hp = 1e6
	var lurks := await wait_until(func() -> bool: return ne.is_lurking(), 90.0)
	var spots := {}
	var outside := true
	var leash := Config.SIEGE_APPROACH + Config.LURK_LEASH + 1.0
	var t := 0.0
	# In a narrow pass a lurker may rest a while: then it is watched for longer.
	while t < 40.0 or (spots.size() < 4 and t < 150.0):
		await get_tree().process_frame
		t += get_process_delta_time()
		spots[ne.current_tile()] = true
		var ok_here := not v.rect.has_point(ne.current_tile()) and Hero.rect_distance(v.rect, ne.grid_pos) <= leash
		if outside and not ok_here:
			print("    lurker strayed to %s (%.1f from the walls, leash %.1f, inside %s)" % [ne.current_tile(), Hero.rect_distance(v.rect, ne.grid_pos), leash, v.rect.has_point(ne.current_tile())])
		outside = outside and ok_here
	check(lurks and not ne.dead and g.hp == g.max_hp() and intact() == huts, "a necromancer can't hurt the gate: it lurks, and no hut is lost")
	check(outside and spots.size() >= 4, "it roams outside the walls within the leash (%d tiles)" % spots.size())
	walls_beside(g.tile)[0].take_damage(1e6)
	var gone := await wait_until(func() -> bool: return ne.dead, 60.0)
	check(gone and intact() == huts - 1, "a wall broken: it goes in through the breach and burns a hut")
	reset_village()


## A lurker never takes the way through an intact gate (open to find_way, but
## not to what can't break in), even when that is the shortest: its quarry
## lies outside the next gate, across the village.
func _test_lurk_round_the_gate() -> void:
	var v := game.player_village
	var pathing := game.world.pathing
	for c in game.corpses.corpses.duplicate():
		game.corpses.remove(c)
	var ne := spawn("necromancer", Vector2(road_out(6)))
	ne.max_hp = 1e6
	ne.hp = 1e6
	# Two gates whose shortest way crosses the village, but with a way round within the leash.
	var from := Vector2i(-1, -1)
	var to := Vector2i(-1, -1)
	for i in v.gates.size():
		for j in v.gates.size():
			var a: Vector2i = v.gates[i] - inward(v.gates[i])
			var b: Vector2i = v.gates[j] - inward(v.gates[j])
			if i == j or from.x >= 0 or ne.siege.lurk_way(v, a, b).size() < 2:
				continue
			for p in pathing.find_path(a, b):
				if v.rect.has_point(Vector2i(p.round())):
					from = a
					to = b
	check(from.x >= 0, "(set-up) two gates, the shortest way between them through the village, a way round outside")
	if from.x < 0:
		await clear_enemies()
		return
	var inside := false
	for p in ne.siege.lurk_way(v, from, to):
		inside = inside or v.rect.has_point(Vector2i(p.round()))
	check(not inside, "the way for a lurker keeps out of the walls")
	var lurks := await wait_until(func() -> bool: return ne.is_lurking(), 90.0)
	ne.set_grid_pos(Vector2(from))
	ne.follow(PackedVector2Array([Vector2(from), Vector2(from) + Vector2(0.001, 0)]))
	var corpse := game.corpses.spawn("goblin", game.waves.wave, Vector2(to))
	var strayed := false
	var arrived := false
	var t := 0.0
	while t < 40.0 and not arrived:
		await get_tree().process_frame
		t += get_process_delta_time()
		strayed = strayed or v.rect.has_point(ne.current_tile())
		arrived = ne.grid_pos.distance_to(Vector2(to)) < 2.0 or not is_instance_valid(corpse)
	check(lurks and not strayed, "a lurker going for a corpse outside the next gate keeps out of the village")
	check(arrived, "it walks round the walls to the corpse")
	await clear_enemies()
	reset_village()


## An enemy whose road ends short of the village goes on from there: it
## breaks in by the field and never burns a hut through intact walls.
func _test_road_end() -> void:
	var g := gate()
	var huts := intact()
	var at := Vector2(road_out(9))
	var gob := spawn("goblin", at)
	gob.follow(PackedVector2Array([at, at + Vector2(0.01, 0)]))  # (its road ends here)
	gob.max_hp = 1e6
	gob.hp = 1e6
	var hitting := await wait_until(func() -> bool: return gob.siege.breach != null or g.hp < g.max_hp(), 60.0)
	check(hitting and not gob.dead and intact() == huts, "its road ended outside the village: it walks on and breaks in, no hut burned")
	await clear_enemies()
	reset_village()


## Once only enemies that can't get in are left (and have lurked a while),
## they give up and walk away; the wave can end.
func _test_lurkers_leave() -> void:
	var huts := intact()
	# None to raise: a raised goblin could break the gate for it.
	for c in game.corpses.corpses.duplicate():
		game.corpses.remove(c)
	game.waves.wave = 3
	game.waves.countdown = 0.0
	game.waves.hold = false
	var ne := spawn("necromancer", Vector2(road_out(6)))
	var left := await wait_until(func() -> bool: return ne.is_leaving(), Config.LURK_MIN_TIME + Config.LURK_LINGER + 60.0)
	check(left and intact() == huts, "a lone lurker gives up and leaves; no hut lost")
	var gone := await wait_until(when_gone(ne, func(x: Object) -> bool: return x.dead), 120.0)
	check(gone and not game.waves.in_progress(), "it vanishes at the map edge and the wave ends")
	await clear_enemies()
	game.waves.countdown = 99999.0
	game.waves.hold = true
	game.waves.leftovers_leave = false
	game.waves.leftover_deadline = -1.0


func _test_exposed() -> void:
	var v := game.player_village
	var walker: Civilian = null
	for c in game.population.civilians:
		if not c.at_home:
			walker = c
			break
	if walker == null:
		walker = game.population.civilians[0]
		walker.at_home = false
	var keep := walker.grid_pos
	walker.set_grid_pos(Vector2(v.center))
	await frames(2)
	check(walker.inside_walls() and not walker.is_exposed(), "inside the walls a villager is safe")
	var e := spawn_still("goblin", Vector2(v.center) + Vector2(1, 0))
	e.process_mode = Node.PROCESS_MODE_DISABLED  # (it stays there)
	await wait(0.6)
	check(game.siege.breached(v.id) and not walker.inside_walls(), "with an enemy inside the walls, villagers in there are exposed")
	await clear_enemies()
	await wait(0.6)
	check(not game.siege.breached(v.id), "safe again once it's gone")
	walker.set_grid_pos(keep)
	check(e == null or not is_instance_valid(e) or e.dead, "(the enemy is gone)")


func _test_hero_targets() -> void:
	var v := game.player_village
	var hero := game.hero
	var r := v.rect
	# Off a corner, far from every gate.
	var by_wall := Vector2(r.position.x - 4, r.position.y - 4)
	var far := true
	for gt in v.gates:
		far = far and by_wall.distance_to(Vector2(gt)) > HeroData.instance().alert_radius
	var e := spawn_still("goblin", by_wall)
	hero.set_grid_pos(Vector2(v.center))
	check(far and hero._pick_enemy() == e, "the hero goes for enemies by the walls, not only by the gates")
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var inside := spawn_still("goblin", Vector2(v.center) + Vector2(0, 1))
	inside.process_mode = Node.PROCESS_MODE_DISABLED
	var near := spawn_still("goblin", Vector2(v.center) + Vector2(0, -0.5))
	near.process_mode = Node.PROCESS_MODE_DISABLED
	near.set_grid_pos(Vector2(r.position.x - 1, v.center.y))
	hero.set_grid_pos(Vector2(r.position.x, v.center.y))
	check(hero._pick_enemy() == inside, "enemies inside the walls come first")
	for x in [e, inside, near]:
		kill(x)
	hero.set_grid_pos(Vector2(v.center))


func _test_push() -> void:
	var g := gate()
	var gob := spawn("goblin", Vector2(road_out(7)))
	gob.max_hp = 1e6
	gob.hp = 1e6
	await require_until(func() -> bool: return gob.siege.breach == g, 40.0)
	var v0 := game.siege.value(game.player_village, gob.current_tile(), false)
	var moved := gob.push_back(2.0, 1.0)
	check(moved and game.siege.value(game.player_village, gob.current_tile(), false) > v0 and gob.siege.breach == null, "spatial magic throws a besieger back, away from the huts")
	await clear_enemies()
	reset_village()


func _test_save() -> void:
	var g := gate()
	g.take_damage(30.0)
	var w := walls_beside(g.tile)[0]
	w.take_damage(1e6)
	var body := SaveGame.capture(game)
	var gs: Dictionary = {}
	var ws: Dictionary = {}
	for d: Dictionary in body["buildings"]:
		if d["n"] == g.nid:
			gs = d
		if d["n"] == w.nid:
			ws = d
	check(float(gs.get("hp", 0.0)) == 50.0 and bool(ws.get("dv", false)), "a save holds HP and devastation")
	reset_village()


func _test_stats() -> void:
	var st := game.stats
	var vid := game.player_village.id
	check(st.value(vid, "building_damage") > 0.0 and st.value(vid, "devastated") > 0.0 and st.value(vid, "repairs") > 0.0, "the statistics count damage, devastation and repairs")
	check(st.value(vid, "spend.materials.repairs") > 0.0, "material spent on repairs")


# --- the town hall and the last stand (docs/village-design.md §3a, §3b) -----------------------------

func _test_town_hall() -> void:
	var v := game.player_village
	var h := hall()
	check(h != null and h.tiles().size() == 4 and h.tile == v.center - Vector2i(2, 2), "the town hall: 2x2 in the back quarter")
	check(h.hp == BuildingData.find(&"town_hall").hp[0] and not h.is_solid() and h.defense() == "stone_defense", "full HP, stone defence; walkable like a hut")
	check(not h.can_tear_down() and not h.can_garrison() and h.repair_cost().is_zero(),
		"never torn down; no post at level 1")
	check(v.center == v.rect.position + Vector2i(3, 3) and game.map.building_at(v.center) == null, "the centre is the free middle of the path cross")
	check(game.hero.home() == v.center, "the hero's post is the centre")


## The HP line and the repair in a building's panel, in each state: its lines
## come first and its actions last. The town hall says what its devastation
## costs, and its last stand's repair can't be called off; other repairs can,
## during a last stand too.
func _test_hp_panels() -> void:
	var v := game.player_village
	var h := hall()
	var g := gate()
	var hall_down := "Devastated: the hero can't rest inside and its post is empty until it is repaired."
	var piece_down := "Devastated: it does nothing until it is repaired."
	_check_hp_panel(h, ["{hp} %d / %d" % [roundi(h.max_hp()), roundi(h.max_hp())]], [], "a whole town hall")
	for b: Building in [h, g]:
		var down := hall_down if b == h else piece_down
		var text := "town hall" if b == h else "gate"
		b.hp = b.max_hp() * 0.5
		var hurt := "{hp} %d / %d" % [ceili(b.hp), roundi(b.max_hp())]
		_check_hp_panel(b, [hurt], [_repair_label(b)], "a hurt %s" % text)
		b.start_repair(b.repair_cost())
		_check_cancellable(b, hurt, "a hurt %s under repair" % text)
		b.cancel_repair()
		b.set_devastated(true)
		_check_hp_panel(b, [down], [_repair_label(b)], "a devastated %s" % text)
		b.start_repair(b.repair_cost())
		_check_cancellable(b, down, "a devastated %s under repair" % text)
		v.last_stand = 60.0
		if b == h:
			for share: float in [0.0, 1.0]:
				b.repair_progress = b.repair_time * share
				var progress := "Repairing: %d%% (waiting for a builder)" % roundi(100.0 * share)
				_check_hp_panel(b, [down, progress], [], "the last stand's repair at %d%%" % roundi(100.0 * share))
			b.cancel_repair()
			_check_hp_panel(b, [down], [_repair_label(b)], "the last stand's repair not yet paid")
		else:
			_check_cancellable(b, down, "a devastated %s under repair in a last stand" % text)
			b.cancel_repair()
		reset_village()


func _repair_label(b: Building) -> String:
	return "Repair (%s)" % b.repair_cost().icons()


## Its repair can be called off: for all of its price at the start, for nothing at the end.
func _check_cancellable(b: Building, first: String, text: String) -> void:
	b.repair_progress = 0.0
	var back := b.repair_paid.icons()
	_check_hp_panel(
			b, [first, "Repairing: 0% (waiting for a builder)", "%s back if you cancel now" % back],
			["Cancel repair (+%s)" % back], text)
	b.repair_progress = b.repair_time
	_check_hp_panel(
			b, [first, "Repairing: 100% (waiting for a builder)", "Too far along to get anything back"],
			["Cancel repair"], "%s, nearly done" % text)


## `add_hp_info` puts `lines` above the panel's own and `labels`' actions below its own.
func _check_hp_panel(b: Building, lines: Array[String], labels: Array[String], text: String) -> void:
	var d := b.info()
	var shown: Array[String] = d["lines"]
	var actions: Array[Dictionary] = d["actions"]
	var want_lines := lines + shown
	var want_labels := _labels(actions) + labels
	b.add_hp_info(shown, actions)
	check(
			shown == want_lines and _labels(actions) == want_labels,
			"the panel of %s: %s, %s" % [text, shown, _labels(actions)])


func _labels(actions: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for a in actions:
		out.append(a["label"])
	return out


## Free tiles inside take 1x1 buildings; the path cross and big ones are refused.
func _test_inside() -> void:
	var v := game.player_village
	var c := game.construction
	check(c.placement_error("watchtower", v.center + Vector2i(1, -1)) == "", "a watchtower may go on a free tile inside the walls")
	check(c.placement_error("lightstone", v.center + Vector2i(-1, 1)) == "", "so may a light stone")
	check(c.placement_error("watchtower", v.center + Vector2i(0, 1)) == "Keep the village's paths free", "never on the path cross")
	check(c.placement_error("farm", v.center + Vector2i(1, 1)) == "Must be outside the village walls", "nothing bigger than 1x1 inside")
	check(c.placement_error("watchtower", hall().tile) != "", "nor on the town hall")


## Upgrades: level 2 adds the tower post with a level-3 watchtower's range.
func _test_hall_levels() -> void:
	var h := hall()
	var r := game.command("upgrade_tower", {"building": h.nid})
	await finish_work()
	check(r["ok"] and h.level == 2 and h.hp == BuildingData.find(&"town_hall").hp[1] and h.can_garrison(), "level 2: more HP, and a tower post")
	var want := (BuildingData.find(&"watchtower") as TowerData).range_at(3)
	check(is_equal_approx(h.range_tiles(), want), "its post shoots as far as a level-3 watchtower (%.1f)" % h.range_tiles())
	var ar := game.army.recruit("archer")
	game.army.station(ar, h)
	var on := await wait_until(func() -> bool: return h.garrison == ar and ar.state == MilitaryUnit.State.STATIONED, 60.0)
	check(on and h._unit_sprite.visible, "an archer takes the post on the hall")
	var mid := Vector2(h.tile) + Vector2(0.5, 0.5)
	check(h.act_center() == mid and h.sight_center() == mid, "its post is the middle of the 2x2: ranges and targeting count from there")
	check(is_zero_approx(h._unit_sprite.position.x) and h.position == Iso.to_world(mid) and h._unit_sprite.position.y < -100.0, "its unit is drawn centred over the middle, up on the roof podium (%s)" % str(h._unit_sprite.position))
	game.army.unstation(ar)
	await require_until(func() -> bool: return h.garrison == null and h.incoming == null, 30.0)
	await _test_hall_bench(h)
	h.level = 1
	h.hp = h.max_hp()
	h.refresh()


## Level 3: one barracks bench on the hall's front tile (HallBench). A unit
## that fights only in barracks, dropped on the hall, goes there; it turns out
## for enemies within a level-1 barracks' range of the front tile.
func _test_hall_bench(h: TownHall) -> void:
	var b := h.bench
	check(b != null and not b.working() and not b.can_garrison() and game.post_for(game.army.recruit("shield_bearer"), h) == h, "below level 3 the bench is idle: nothing goes there")
	game.economy.add("materials", 500)
	game.command("upgrade_tower", {"building": h.nid})
	await finish_work()
	check(h.level == 3 and b.working() and b.capacity() == 1, "level 3: one bench")
	check(b.tile == h.tile + Vector2i(1, 1) and b.act_center() == Vector2(h.tile + Vector2i(1, 1)), "on the front (bottom-right) tile, where its unit turns out from")
	var bench_lv := TownHallData.instance().bench_range_level
	check(is_equal_approx(b.activation_range(), (BuildingData.find(&"barracks").at_level(bench_lv) as BarracksLevelData).turn_out_range), "with a level-%d barracks' range (%.1f)" % [bench_lv, b.activation_range()])
	check(b.tiles().is_empty() and game.map.building_at(b.tile) == h and not b.can_be_hurt(), "part of the hall: no tiles, no HP of its own")
	var sb: MilitaryUnit = game.army.reserve().filter(func(u: MilitaryUnit) -> bool: return u.kind == "shield_bearer")[0]
	var archer := game.army.recruit("archer")
	check(game.post_for(sb, h) == b and game.post_for(archer, h) == h, "dropped on the hall: a shield bearer goes to the bench, an archer to the free tower post")
	h.set_slot(0, archer)  # (the tower post taken: an archer, who fights in barracks too, goes to the bench)
	check(game.post_for(game.army.recruit("archer"), h) == b, "with the tower post taken, an archer goes to the bench")
	h.set_slot(0, null)
	var r := game.command("station_unit", {"unit": sb.nid, "post": b.nid})
	var seated := await wait_until(func() -> bool: return b.slots[0] == sb and sb.state == MilitaryUnit.State.STATIONED, 60.0)
	check(r["ok"] and seated and b._bench_sprites[0].visible, "the shield bearer takes the bench")
	var info := game.building_info(h)
	check(str(info["lines"]).contains("On the bench: Shield Bearer") and info["actions"].any(func(x: Dictionary) -> bool: return str(x["label"]).contains("(bench)")), "the hall's panel shows the bench, its unit and what to do with it")
	var body := SaveGame.capture(game)
	var saved: Array = body["buildings"].filter(func(d: Dictionary) -> bool: return d["n"] == h.nid)
	check(not body["buildings"].any(func(d: Dictionary) -> bool: return d["k"] == "hall_bench") and saved.size() == 1 and int(saved[0].get("bn", 0)) == b.nid, "a save holds the bench in its hall (its id), not on its own")
	var near := Vector2(b.tile) + Vector2(0.0, -3.0)  # (just outside the top wall)
	var gob := spawn_still("goblin", near)
	gob.max_hp = 1e6
	gob.hp = 1e6
	var out := await wait_until(func() -> bool: return sb.out, 10.0)
	check(out, "an enemy within its range: the bench's unit turns out")
	await clear_enemies()
	await require_until(func() -> bool: return not sb.out, 30.0)
	game.army.unstation(sb)
	await require_until(func() -> bool: return b.slots[0] == null and b.incoming_slots[0] == null, 30.0)


## Several builders on one site: their work adds up; a far builder joins only
## when that saves more than its walk.
func _test_builder_crew() -> void:
	var c := game.construction
	await finish_work()
	var second := game.population.recruit("builder")
	var h := hall()
	h.take_damage(h.max_hp() * 0.6)
	c.order_repair(h)
	var both := await wait_until(func() -> bool: return h.builder_crew.size() >= 2, 30.0)
	check(second != null and both, "two builders work on the hall's repair at once")
	await finish_work()
	check(h.hp == h.max_hp(), "repaired")
	check(not Construction.worth_joining(h, 5.0, 1.0), "nothing left to do: nobody joins")
	h.repairing = true
	h.repair_time = 40.0
	h.repair_progress = 0.0
	h.builder_crew[0] = 1.0
	check(Construction.worth_joining(h, 3.0, 1.0) and not Construction.worth_joining(h, 30.0, 1.0), "a long job is worth a short walk, not a long one")
	h.repair_progress = 37.0
	check(not Construction.worth_joining(h, 2.0, 1.0), "the last seconds aren't worth a walk")
	h.builder_crew.clear()
	h.repairing = false
	game.population.retire(second)  # (the other tests count on one builder)


## Devastated with villagers alive: the countdown runs, the repair is
## ordered by itself, and it ends once the hall is whole again.
func _test_last_stand() -> void:
	var v := game.player_village
	var h := hall()
	var mat := v.economy.amount("materials")
	v.economy.add("materials", -mat)
	h.take_damage(1e6)
	check(h.devastated and v.last_stand_left() > 0.0 and v.is_standing(), "devastated: the last stand starts, the village still stands")
	check(is_equal_approx(v.last_stand_left(), TownHallData.instance().last_stand(Settings.difficulty)), "its countdown is the difficulty's")
	check(not h.repairing and v.stand_unpaid and "Not enough building material" in game.hud.warnings.stand_warning_text(), "no material: the repair waits and the warning says so")
	await wait(0.6)
	check(game.hud.warnings.stand_warning.visible, "the last stand's banner shows")
	v.economy.add("materials", mat)
	await frames(3)
	check(h.repairing and game.construction.bucket(h) == 0, "with material it is ordered by itself, in the top bucket")
	var r := game.command("cancel_site", {"building": h.nid})
	check(
			h.repairing and r == Commands.fail("The last stand's repair can't be called off"),
			"calling that repair off is refused (%s)" % r.get("error", "accepted"))
	var before := v.last_stand_left()
	await wait(1.0)
	check(v.last_stand_left() < before, "the countdown runs")
	var saved := await wait_until(func() -> bool: return v.last_stand_left() < 0.0, 200.0)
	check(saved and not h.devastated and h.hp == h.max_hp() and not v.hall_lost and v.is_standing(), "repaired in time: the village stands")
	check(logs.any(func(l: String) -> bool: return "The town hall is repaired" in l), "logged")
	await wait(0.6)
	check(not game.hud.warnings.stand_warning.visible, "the banner is gone")
	reset_village()


## Inside, a raider's coin flip: the town hall (or a building inside) instead
## of a hut; whoever devastates the hall is gone, and the last stand starts.
func _test_raid_targets() -> void:
	var v := game.player_village
	if game.population.count("builder") == 0:
		game.population.recruit("builder")  # (the hut-burning tests above may have burned the builder's home)
	var g := gate()
	g.take_damage(1e6)
	var h := hall()
	h.hp = 15.0
	game.siege.raid_hut_weight = 0.0
	var huts := intact()
	var gob := spawn("goblin", Vector2(road_out(6)))
	gob.max_hp = 1e6
	gob.hp = 1e6
	var going := await wait_until(func() -> bool: return gob.siege.raid_target == h, 60.0)
	check(going, "with the coin on the other side, a goblin inside goes for the town hall")
	var gone := await wait_until(func() -> bool: return gob.dead, 60.0)
	check(gone and gob.siege.raid == EnemySiege.Raid.DONE and h.devastated and intact() == huts, "it devastates the hall and is gone, burning no hut")
	check(v.last_stand_left() > 0.0, "the last stand starts")
	game.siege.raid_hut_weight = 1.0
	var again := await wait_until(func() -> bool: return v.last_stand_left() < 0.0 and not h.devastated, 120.0)
	check(again, "(repaired again)")
	if not again:
		var bs: Array = game.population.civilians.filter(func(x: Civilian) -> bool: return x is Builder)
		print("    stand %.1f, repairing %s, builder_crew %s, hp %.0f, queue %s, materials %d, builders %s" % [v.last_stand_left(), h.repairing, h.builder_crew, h.hp,
			game.construction.queue.map(func(x: Building) -> String: return x.label()), int(v.economy.amount("materials")),
			bs.map(func(x: Builder) -> String: return "%s %s at %s" % [x.label(), x.status(), x.current_tile()])])
	reset_village()


## A raider whose target is torn down (World.remove_building frees it) picks
## another one instead of tripping over the freed building every frame.
func _test_raid_target_gone() -> void:
	var v := game.player_village
	var spot := Vector2i(-1, -1)
	var best := INF
	var inner := v.rect.grow(-1)
	for y in range(inner.position.y, inner.end.y):
		for x in range(inner.position.x, inner.end.x):
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_squared_to(Vector2(v.center))
			if d < best and game.construction.placement_error("watchtower", t) == "":
				best = d
				spot = t
	var r := game.command("place_building", {"kind": "watchtower", "tile": spot})
	await finish_work()
	var tw := game.entity(int(r.get("id", 0))) as Tower
	check(tw != null and tw.complete, "(a watchtower inside the walls at %s)" % spot)
	gate().take_damage(1e6)
	var gob := spawn("goblin", Vector2(road_out(6)))
	gob.max_hp = 1e6
	gob.hp = 1e6
	var raiding := await wait_until(func() -> bool: return gob.siege.raid == EnemySiege.Raid.RAIDS and gob.siege.raid_target != null, 60.0)
	check(raiding, "(a goblin gets in and raids)")
	if raiding and tw != null:
		var id := tw.get_instance_id()
		var held := {"at_free": false}
		tw.tree_exiting.connect(func() -> void:
			held.at_free = is_instance_valid(gob.siege.raid_target) and gob.siege.raid_target.get_instance_id() == id, CONNECT_ONE_SHOT)
		gob.siege.raid_target = tw
		game.world.remove_building(tw)
		await frames(1)
		check(held.at_free and not is_instance_id_valid(id), "(the raider still went for the tower when it was freed)")
		var picked := await wait_until(func() -> bool: return is_instance_valid(gob.siege.raid_target) or gob.dead, 10.0)
		check(picked, "its target torn down, a raider picks another one")
	await clear_enemies()
	reset_village()


## A barrier or a building inside the walls is hit as often as the enemy's
## cooldown says at any game speed and frame rate, whichever way it came in.
func _test_blow_rate() -> void:
	var g := gate()
	var h := hall()
	var gob := spawn("goblin", Vector2(road_out(6)))
	await _check_blow_rate(gob, g, "a goblin at the gate")
	await clear_enemies()
	g.take_damage(1e6)
	gob = spawn("goblin", Vector2(road_out(6)))
	gob.siege.raid_target = h
	await _check_blow_rate(gob, h, "a goblin inside the walls")
	await clear_enemies()
	var ne := spawn("necromancer", Vector2(road_out(6)))
	ne.behavior = _HittingLurker.new()
	ne.siege.raid_target = h
	await _check_blow_rate(ne, h, "a lurker in through a breach")
	await clear_enemies()
	reset_village()


## Once `e` has left its road, leads it to `b` by its siege's ticks alone (no
## frame runs meanwhile) and measures its blows there. `b` is mended before each
## tick, so that it stands.
func _check_blow_rate(e: Enemy, b: Building, who: String) -> void:
	await require_until(func() -> bool: return e.is_sieging(), 40.0)
	var strikes := func(step: float) -> bool:
		b.hp = b.max_hp()
		e.siege.tick(step)
		return b.hp < b.max_hp()
	var arrived := false
	for i in 600:
		arrived = arrived or strikes.call(0.1)
	check(arrived and not e.dead, "(%s gets to %s and hits it)" % [who, b.label()])
	var cooldown := e.data().attack_cooldown
	for s in FRAME_STEPS:
		var every := mean_interval(strikes, s)
		var text := "frames of %.3f s: %s strikes every %.4f s (cooldown %.2f)" % [s, who, every, cooldown]
		check(absf(every / cooldown - 1.0) < 0.01, text)


## The countdown runs out: the hall has fallen, and so has the village.
func _test_stand_lost() -> void:
	var v := game.player_village
	for b in game.population.civilians.duplicate():
		if b is Builder:
			b.process_mode = Node.PROCESS_MODE_DISABLED  # (nobody repairs it)
	hall().take_damage(1e6)
	v.last_stand = 0.3
	var fell := await wait_until(func() -> bool: return v.fallen, 10.0)
	check(fell and v.hall_lost and not v.is_standing() and game.game_over, "not repaired in time: the village falls (single player: the game is lost)")
	if not fell:
		print("    stand %.1f, lost %s, fallen %s, over %s, pop %d" % [v.last_stand_left(), v.hall_lost, v.fallen, game.game_over, game.population.count()])


## No kind that lurks can hurt a building, so this gives one a blow, to
## measure the rate on a lurker's way in.
class _HittingLurker:
	extends EnemyBehavior

	func siege_attack(enemy: Enemy, b: Building) -> float:
		b.take_damage(1.0, enemy)
		return enemy.data().attack_cooldown
