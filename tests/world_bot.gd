extends "res://tests/bot_base.gd"
## Headless test of the world generation rework (docs/world-design.md): the
## generator's promises for every player count and map type (slices, zones,
## water, volcanoes, roads, objects, fairness, determinism), then gameplay in
## a running game: finding objects, the hero's Explore priorities, looting,
## camps, unlock sites, ruined watchtowers, mines and the miner, walking
## speeds, building rules, relics, map type and seed. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/world_bot.tscn
## Exits 0 when every check passes.

const LayerRules := preload("res://tests/map_layer_rules.gd")


func _run() -> void:
	_test_generator()
	await _test_game()
	await _test_explore_moves()
	await _test_map_choice()
	finish()


# --- the generator ----------------------------------------------------------------------------

func _test_generator() -> void:
	var cases := [[1, 101, "temperate"], [1, 102, "temperate"], [2, 201, "temperate"], [3, 301, "temperate"], [4, 401, "temperate"],
		[1, 111, "highlands"], [3, 311, "highlands"], [1, 121, "coast"], [4, 421, "coast"], [1, 131, "desert"], [2, 231, "desert"],
		[1, 141, "volcanic"], [2, 241, "volcanic"], [8, 801, "temperate"]]
	var all_ok := {}
	for cs in cases:
		var m := MapGenerator.generate(cs[1], cs[0], cs[2])
		var errs := _map_errors(m, cs[0], cs[2])
		var tag := "%d players, %s, seed %d" % [cs[0], cs[2], cs[1]]
		check(errs.is_empty(), "map %s: %s" % [tag, "all promises kept" if errs.is_empty() else "; ".join(errs)])
		all_ok[cs[2]] = all_ok.get(cs[2], true) and errs.is_empty()
	# Determinism and the network round trip.
	var a := MapGenerator.generate(4242, 3, "coast")
	var b := MapGenerator.generate(4242, 3, "coast")
	check(a.to_bytes() == b.to_bytes(), "the same seed and map type give the same map")
	var c := MapData.from_bytes(a.to_bytes())
	var crossings_again := c.fords == a.fords and c.bridge_grounds == a.bridge_grounds
	check(c.to_bytes() == a.to_bytes() and LayerRules.layers_of(c) == LayerRules.layers_of(a) and crossings_again,
		"a map survives to_bytes / from_bytes (its layers, the crossings derived again)")
	var other := MapGenerator.generate(4243, 3, "coast")
	check(other.to_bytes() != a.to_bytes(), "another seed gives another map")


## Every promise of docs/world-design.md that can be checked on the data.
func _map_errors(m: LegacyMap, players: int, type: String) -> Array[String]:
	var e: Array[String] = []
	var n := m.size * m.size
	# Slices: equal tile counts, every slice reaches the edge.
	var counts: Array[int] = []
	counts.resize(players)
	counts.fill(0)
	var edge_counts: Array[int] = []
	edge_counts.resize(players)
	edge_counts.fill(0)
	for y in m.size:
		for x in m.size:
			var s := m.slice_of[y * m.size + x]
			counts[s] += 1
			if m.is_edge(Vector2i(x, y)):
				edge_counts[s] += 1
	if counts.max() - counts.min() > maxi(2, n / 100):
		e.append("slice sizes %s" % str(counts))
	if edge_counts.min() == 0:
		e.append("a slice without map edge")
	if m.villages.size() != players:
		e.append("%d villages" % m.villages.size())
	var near := 0
	for v in m.villages:
		var d := Vector2(v["center"]).distance_to(m.slices[int(v["slice"])]["center"])
		if d <= Config.VILLAGE_CENTER_RADIUS + 0.01:
			near += 1
		elif d > Config.VILLAGE_CENTER_RADIUS + 12.0:
			e.append("village %d is %.0f tiles from its slice's centre" % [m.villages.find(v), d])
		if m.slice_of[m.index(v["center"])] != int(v["slice"]):
			e.append("village outside its slice")
		# Fair land: no steppe, swamp or ash close to the walls.
		for dy in range(-7, 8):
			for dx in range(-7, 8):
				var t: Vector2i = v["center"] + Vector2i(dx, dy)
				if Vector2(dx, dy).length() <= Config.ZONE_FAIR_CLEAR - 1.0 and m.in_bounds(t) and m.zone(t) in ["steppe", "swamp", "ash"] and not m.in_village(t) and not m.is_road(t):
					e.append("%s at %s next to a village" % [m.zone(t), str(t)])
					break
	if near * 5 < players * 4:
		e.append("only %d of %d villages within %d tiles of their slice's centre" % [near, players, int(Config.VILLAGE_CENTER_RADIUS)])
	# Zones: ash only around volcanoes; steppe capped.
	var steppe := 0
	var water := 0
	var trees := 0
	var meadow := 0
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			var z := m.zone(t)
			if z == "steppe":
				steppe += 1
			if z == "meadow":
				meadow += 1
			if m.is_water(t):
				water += 1
			if m.is_forest(t):
				trees += 1
			if z == "ash":
				var ok := false
				for vc in m.volcanoes:
					ok = ok or Vector2(t).distance_to(Vector2(vc)) <= Config.VOLCANO_ASH_RADIUS + 3.0
				if not ok and m.get_terrain(t) != LegacyMap.Terrain.LAVA and not m.crossings.has(t):
					e.append("ash land at %s without a volcano" % str(t))
					return e
	if steppe > MapTypeData.find(StringName(type)).steppe_cap() * n + 1:
		e.append("steppe %d %%" % roundi(100.0 * steppe / n))
	if meadow < 0.05 * n:
		e.append("meadow only %d %%" % roundi(100.0 * meadow / n))
	if trees < 0.12 * n or trees > 0.7 * n:
		e.append("trees %d %%" % roundi(100.0 * trees / n))
	match type:
		"coast":
			if water < 0.1 * n:
				e.append("coast map with only %d %% water" % roundi(100.0 * water / n))
		"volcanic":
			if m.volcanoes.is_empty():
				e.append("volcanic map without a volcano")
			elif (
					m.count_terrain(LegacyMap.Terrain.LAVA) == 0
					and not m.crossings.values().any(func(x: Array) -> bool: return int(x[1]) == LegacyMap.Terrain.LAVA)
			):
				e.append("volcanic map without lava")
	for vc in m.volcanoes:
		for v in m.villages:
			if Vector2(vc).distance_to(Vector2(v["center"])) < 8.0:
				e.append("volcano next to a village")
	# Roads: 4-connected; spawns reach their village; approaches; links.
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			if m.is_road(t) and not m.gates.has(t) and not MapData.neighbors4(t).any(func(nb: Vector2i) -> bool: return m.is_road(nb)):
				e.append("lone road tile %s (next to: %s)" % [str(t), str(MapData.neighbors4(t).map(func(nb: Vector2i) -> String: return "%d/%s%s" % [m.get_terrain(nb), m.zone(nb).substr(0, 2), "*" if m.buildings.has(nb) else ""]))])
			if m.crossings.has(t):
				var under := int(m.crossings[t][1])
				var art: String = m.crossings[t][0]
				if (art == "tile_ford") != (under == LegacyMap.Terrain.SHALLOW) or not m.is_road(t):
					e.append("crossing %s: %s over %d" % [str(t), art, under])
	for i in m.villages.size():
		var v := m.villages[i]
		if (v["home_spawns"] as Array).is_empty():
			e.append("village %d without spawns" % i)
		var field := GenChecks.road_field(m, v["gates"])
		for s in v["home_spawns"]:
			if field[m.index(s)] >= 1 << 29:
				e.append("spawn %s can't reach village %d" % [str(s), i])
		var ap := GenRoads.approaches(m, v)
		if ap < 2 or ap > 4:
			e.append("village %d has %d approaches" % [i, ap])
	if players > 1:
		var degree := {}
		for l in m.village_links:
			degree[l.x] = degree.get(l.x, 0) + 1
			degree[l.y] = degree.get(l.y, 0) + 1
		var need := 1 if players == 2 else Config.VILLAGE_MIN_LINKS
		for i in players:
			if degree.get(i, 0) < need:
				e.append("village %d has %d road links" % [i, degree.get(i, 0)])
		if players == 3 and m.village_links.size() != 3:
			e.append("3 villages but %d links" % m.village_links.size())
	# Objects.
	var reach := _reach(m)
	var sites := {}
	for o in m.objects:
		var t: Vector2i = o["position"]
		match o["kind"]:
			"mine":
				var front: Vector2i = o["front"]
				if not m.is_mountain(t) or not m.is_passable(front):
					e.append("mine at %s not at the foot of a range" % str(t))
				if not (m.is_road(front) or MapData.neighbors4(front).any(func(nb: Vector2i) -> bool: return m.is_road(nb))):
					e.append("mine at %s without a road" % str(t))
				if reach[m.index(front)] < 0:
					e.append("mine at %s unreachable" % str(t))
			"treasure":
				if o["treasure"] == "shipwreck" and not m.beaches.has(t):
					e.append("shipwreck off the beach")
				if o["treasure"] == "dragon_bones" and m.zone(t) != "ash":
					e.append("dragon bones outside ash land")
			"unlock":
				var key: String = o["site"]
				if not sites.has(key):
					sites[key] = []
				(sites[key] as Array).append(int(o["slice"]))
		if o["kind"] != "mine":
			var ok := false
			for p in Building.footprint(t, int(o.get("size", 1))):
				ok = ok or reach[m.index(p)] >= 0 or MapData.neighbors4(p).any(func(nb: Vector2i) -> bool: return m.in_bounds(nb) and reach[m.index(nb)] >= 0)
			if not ok:
				e.append("%s at %s unreachable" % [o["kind"], str(t)])
	var copies := maxi(1, players / 2)
	for key in UnlockSiteData.ids():
		var slices: Array = sites.get(String(key), [])
		if slices.size() != copies:
			e.append("%d copies of the %s (want %d)" % [slices.size(), key, copies])
		var uniq := {}
		for s in slices:
			uniq[s] = true
		if uniq.size() != slices.size():
			e.append("two %s copies in one slice" % key)
	if m.objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "mine").is_empty():
		e.append("no mine")
	# Every slice gets the same number of treasures.
	var per := {}
	for o in m.objects:
		if o["kind"] == "treasure" and not o.get("sack", false):
			per[int(o["slice"])] = per.get(int(o["slice"]), 0) + 1
	if per.size() == players and (per.values().max() - per.values().min()) > 1:
		e.append("treasures per slice %s" % str(per.values()))
	return e


func _reach(m: MapData) -> PackedInt32Array:
	var r := PackedInt32Array()
	r.resize(m.size * m.size)
	r.fill(-1)
	for vi in m.villages.size():
		var start: Vector2i = m.villages[vi]["center"]
		if r[m.index(start)] >= 0:
			continue
		var q: Array[Vector2i] = [start]
		r[m.index(start)] = vi
		var h := 0
		while h < q.size():
			var t := q[h]
			h += 1
			for nb in MapData.neighbors4(t):
				if m.in_bounds(nb) and r[m.index(nb)] < 0 and m.is_passable(nb):
					r[m.index(nb)] = vi
					q.append(nb)
	return r


# --- a running game ----------------------------------------------------------------------------

## A single-player seed whose map has every kind of object.
func _full_seed() -> int:
	for sd in range(7001, 7040):
		var m := MapGenerator.generate(sd, 1, "temperate")
		var kinds := {}
		for o in m.objects:
			var k: String = o["kind"]
			if k == "treasure" and o["guard"] < 0:
				k = "free_treasure"
			kinds[k] = true
		if kinds.has("free_treasure") and kinds.has("camp") and kinds.has("unlock") and kinds.has("ruin") and kinds.has("mine"):
			return sd
	return 7001


func _test_game() -> void:
	var sd := _full_seed()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = sd
	game.disable_fog = false
	add_child(game)
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	Engine.time_scale = 8.0
	var w := game.world
	var v := game.player_village
	var hero := v.hero
	var logs: Array[String] = []
	v.events.logged.connect(func(_l: int, text: String) -> void: logs.append(text))
	check(w.map_objects.size() == game.map.objects.size() and w.map_objects.all(func(o: MapObject) -> bool: return game.entity(o.nid) == o), "every map object is spawned and has its id (seed %d)" % sd)
	check(w.water != null and w.lava != null and w.ground_top != null, "water, lava and the layer over them are drawn")
	check(not game.is_unlocked("summoner") and not game.is_unlocked("apprentice") and not game.is_unlocked("miner") and game.is_unlocked("archer") and game.is_unlocked("shield_bearer"), "summoner, apprentice and miner start locked; archer and shield bearer don't")
	check(game.army.recruit("summoner") == null and game.command("recruit_unit", {"kind": "apprentice"})["error"] == "Not unlocked yet", "locked units can't be recruited")
	for role in CivilianData.ids():
		var data := CivilianData.find(role)
		var villager := data.new_civilian() if data.script_class != null else null
		check(villager != null, "%s's script_class extends Civilian" % role)
		if villager != null:
			villager.free()
		if data.locked:
			check(
					data.locked_hint != "" and game.population.recruit_error(role) == data.locked_hint,
					"a locked role says what has to be done first (%s: %s)" % [role, data.locked_hint],
			)
	game.hud.army_page.refresh()
	game.hud.village_page.refresh()
	check(not (game.hud.army_page.entries["summoner"] as Control).visible and (game.hud.army_page.entries["archer"] as Control).visible and not (game.hud.village_page.entries["miner"] as Control).visible, "locked units and the miner aren't in the tabs")

	_test_freed_tree_claimant(w, v)
	_test_goal_search_stops_early(w.pathing, v.center)

	# Finding objects: an Info line, and only then does the hero know about them.
	var free_t: Treasure = null
	for o in w.map_objects:
		if o is Treasure and (o as Treasure).guard() == null and free_t == null:
			free_t = o
	logs.clear()
	game.fog.reveal(Vector2(free_t.tile), 1.5, v.id)
	await frames(2)
	check(free_t.is_found_by(v) and logs.any(func(l: String) -> bool: return l.begins_with("Found ") and "hero loots it in Explore mode" in l), "exploring a treasure logs it at Info level: the hero loots it in Explore mode")
	check(free_t.visible, "found objects show up on the map")

	# The hero loots in Explore mode and carries the loot home.
	hero.base_max_hp = 5000.0
	hero.hp = 5000.0
	var gold0 := game.economy.amount("gold")
	var job: HeroExploreJob = hero.jobs[Hero.Mode.EXPLORE]
	hero.set_mode(Hero.Mode.EXPLORE)
	var went := await wait_until(func() -> bool: return job.obj == free_t, 10.0)
	check(went, "in Explore mode the hero goes for the found treasure first")
	var looted := await wait_until(func() -> bool: return free_t.looted, 120.0)
	check(looted and job.task == HeroExploreJob.Task.CARRYING, "she loots it and carries the loot home")
	var paid := await wait_until(func() -> bool: return job.task != HeroExploreJob.Task.CARRYING, 120.0)
	var r := free_t.reward()
	check(paid and (not r.has("gold") or game.economy.amount("gold") >= gold0 + int(r["gold"]) - 1), "home again, the village gets the loot (%s)" % Treasure.reward_text(r))

	# Claims come before loot.
	var ruin: RuinedTower = w.map_objects.filter(func(o: MapObject) -> bool: return o is RuinedTower)[0]
	var loot2: Treasure = null
	for o in w.map_objects:
		if o is Treasure and not o.looted and (o as Treasure).guard() == null:
			loot2 = o
	hero.set_mode(Hero.Mode.PROTECT)
	await require_until(func() -> bool: return hero.at_home, 60.0)
	logs.clear()
	game.fog.reveal(Vector2(ruin.tile), 1.5, v.id)
	if loot2:
		game.fog.reveal(Vector2(loot2.tile), 1.5, v.id)
	await frames(2)
	check(logs.any(func(l: String) -> bool: return "ruined watchtower. The hero can claim it (Explore mode)" in l), "a found ruin says only the hero can claim it (Info)")
	hero.set_mode(Hero.Mode.EXPLORE)
	var first := await wait_until(func() -> bool: return job.obj != null, 10.0)
	check(first and job.obj == ruin, "claims come before loot: she heads for the ruin")
	var claimed := await wait_until(func() -> bool: return ruin.village == v, 120.0)
	check(claimed, "the hero claims the ruined watchtower")
	var info: Dictionary = ruin.info()
	var restore: Array = info["actions"].filter(func(a: Dictionary) -> bool: return str(a["label"]).begins_with("Restore"))
	check(restore.size() == 1, "its panel offers Restore (half cost)")
	game.economy.add("materials", 200)
	var mat0 := game.economy.amount("materials")
	var rr := game.command("restore_ruin", {"ruin": ruin.nid})
	var site = game.entity(int(rr.get("id", 0)))
	check(rr["ok"] and site is Tower and site.devastated and site.repairing and site.village == v and mat0 - game.economy.amount("materials") == RuinedTower.restore_cost().materials, "restoring is an order: a devastated watchtower repaired for half the cost, by a builder")

	# Guarded treasures wait for their camp; the camp needs an explicit order.
	var camp: MonsterCamp = w.map_objects.filter(func(o: MapObject) -> bool: return o is MonsterCamp)[0]
	var guarded: Treasure = game.world.map_object(int(camp.data["guards"]))
	check(guarded.guard() == camp and not guarded.lootable(), "a guarded treasure can't be looted before its camp is cleared")
	check(camp.alive().size() == (camp.data["monsters"] as Array).size(), "the camp's monsters stand by their camp")
	# Someone fleeing from a camp's guards uncovers the camp (so the hero can be sent).
	var hidden := w.map_objects.filter(func(o: MapObject) -> bool: return o is MonsterCamp and not (o is MonsterLair) and not o.is_found_by(v) and not (o as MonsterCamp).alive().is_empty())
	if not hidden.is_empty():
		var far_camp: MonsterCamp = hidden[0]
		var guard_e: Enemy = far_camp.alive()[0]
		var runner: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "explorer")[0] if game.population.count("explorer") > 0 else game.population.civilians[0]
		runner.at_home = false
		runner.evading = false
		runner.hp = 1e6  # (the guards hit it as it runs; it must live for the tests after)
		runner.set_grid_pos(Vector2(game.world.pathing.nearest_walkable(Vector2i((guard_e.grid_pos + Vector2(3.0, 0)).round()))))
		var fled := await wait_until(func() -> bool: return runner.evading, 5.0)
		check(fled and far_camp.is_found_by(v) and game.map.is_explored(far_camp.tile), "a villager fleeing from a camp's guards uncovers the camp (fled %s)" % fled)
		# (an explorer runs away, not home, and explores on: Civilian.flees_away; for the
		# checks below it starts from home again)
		await require_until(func() -> bool: return runner.at_home or not runner.evading, 60.0)
		runner.evading = false
		if runner is Explorer:
			(runner as Explorer).job.release()
			(runner as Explorer).job.state = ExploreJob.State.RESTING
		runner.arrive_home()
		runner.hp = runner.max_hp()
		check(far_camp.info()["actions"].any(func(a: Dictionary) -> bool: return a["label"] == "Attack with the hero"), "and its panel offers Attack with the hero")
		# Fled from them on the way to some fog: that fog waits while they live (the way runs past them).
		if runner is Explorer:
			var scout := (runner as Explorer).job
			var fog := scout.choose_target(v.center)
			scout.target = fog
			runner.set_grid_pos(guard_e.grid_pos + Vector2(2.0, 0.0))
			scout.on_evade()
			var next := scout.choose_target(v.center)
			check(fog != Vector2i(-1, -1) and next != fog and Vector2(next).distance_to(Vector2(fog)) > Config.EXPLORER_BLOCKED_RADIUS, "a scout that fled from camp guards on its way to some fog picks other fog while they live (%s, not %s)" % [next, fog])
			scout._blocked = [[fog, [0]]]  # (as if the guards were dead: no instance has id 0)
			var again := scout.choose_target(v.center)
			check(Vector2(again).distance_to(Vector2(fog)) <= Config.EXPLORER_BLOCKED_RADIUS and scout._blocked.is_empty(), "with them gone, that fog is next again (%s for %s)" % [again, fog])
			runner.arrive_home()
	hero.set_mode(Hero.Mode.PROTECT)
	await require_until(func() -> bool: return hero.at_home, 60.0)
	logs.clear()
	game.fog.reveal(Vector2(camp.tile), 2.5, v.id)
	game.fog.reveal(Vector2(guarded.tile), 1.5, v.id)
	await frames(2)
	check(logs.any(func(l: String) -> bool: return "monster camp" in l and "Attack with the hero" in l), "a found camp says how to clear it")
	var labels: Array = camp.info()["actions"].map(func(a: Dictionary) -> String: return a["label"])
	check(labels.has("Attack with the hero"), "the camp's panel has Attack with the hero")
	# A mode button is a new order: she gives the camp up (also Rest: home, and she heals there).
	game.command("attack_camp", {"camp": camp.nid})
	await wait(1.0)
	hero.hp = hero.max_hp() - 20.0  # (the bot gave her a lot of HP: 20 to heal back)
	hero.set_mode(Hero.Mode.REST)
	check(hero.camp_target == null and logs.any(func(l: String) -> bool: return "gives up on the" in l), "on the way, a mode button (Rest) cancels the camp order")
	var healed := await wait_until(func() -> bool: return hero.at_home and hero.hp >= hero.max_hp(), 90.0)
	check(healed, "and resting at home she heals to full (%.0f / %.0f HP, home %s, at %s, mode %d, %.2fx)" % [hero.hp, hero.max_hp(), hero.at_home, str(hero.grid_pos.snapped(Vector2(0.1, 0.1))), hero.mode, Engine.time_scale])
	hero.set_mode(Hero.Mode.PROTECT)
	# Monsters she can't get at: she gives the order up after camp_give_up s (she isn't stuck).
	var rock := Vector2i(-1, -1)
	for y in game.map.size:
		for x in game.map.size:
			if rock.x < 0 and game.world.pathing.stand_near(Vector2i(x, y), Vector2(v.center)) == Vector2i(-1, -1):
				rock = Vector2i(x, y)
	var spots: Array[Vector2] = []
	for e in camp.alive():
		spots.append(e.grid_pos)
		e.set_grid_pos(Vector2(rock))
		e.set_process(false)
	logs.clear()
	game.command("attack_camp", {"camp": camp.nid})
	var gave_up := await wait_until(func() -> bool: return hero.camp_target == null, HeroData.instance().camp_give_up + 3.0)
	check(rock.x >= 0 and gave_up and logs.any(func(l: String) -> bool: return "can't get at" in l), "a camp she can't reach: she gives the order up")
	for i in camp.alive().size():
		camp.alive()[i].set_grid_pos(spots[i])
		camp.alive()[i].set_process(true)
	await require_until(func() -> bool: return hero.at_home, 60.0)
	check(game.command("attack_camp", {"camp": camp.nid})["ok"] and hero.camp_target == camp, "ordered: the hero sets off to clear it")
	var cleared := await wait_until(func() -> bool: return camp.cleared, 180.0)
	await frames(3)
	check(cleared and hero.camp_target == null, "she clears the camp and goes back to her mode")
	check(guarded.lootable(), "then its treasure is free")

	# Unlock sites: dormant until their wave; then the hero unlocks the unit for everyone.
	var circle: UnlockSite = null
	for o in w.map_objects:
		if o is UnlockSite and o.data["site"] == "stone_circle":
			circle = o
	check(circle != null and not circle.awake and not circle.claimable(), "the stone circle sleeps before its wave")
	# (the hero may have passed it on her way to the camp: forget it again)
	circle.found_by.erase(v.id)
	var fog_e: PackedByteArray = game.fog.explored_of[v.id]
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var t: Vector2i = circle.tile + Vector2i(dx, dy)
			if game.map.in_bounds(t):
				fog_e[game.map.index(t)] = 0
	game.fog.explored_of[v.id] = fog_e
	logs.clear()
	game.waves.wave_started.emit(UnlockSiteData.find(&"stone_circle").wave)
	await frames(2)
	check(circle.awake and logs.has(UnlockSiteData.find(&"stone_circle").rumour), "at its wave it awakens; not found yet: a rumour in the log")
	logs.clear()
	game.fog.reveal(Vector2(circle.tile), 1.5, v.id)
	await frames(2)
	check(logs.any(func(l: String) -> bool: return "awakened stone circle" in l and "(Explore mode)" in l), "finding it then says the hero can unlock the summoner there")
	# Fled from monsters at it: she sets it aside, explores near it, and looks again later.
	var hjob: HeroExploreJob = hero.jobs[Hero.Mode.EXPLORE]
	hjob.obj = circle
	hjob.task = HeroExploreJob.Task.TO_OBJECT
	game.waves._spawn({"kind": "goblin", "spawn": game.map.land_spawns()[0], "hp_scale": 1.0, "village": v})
	var gob: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	gob.set_grid_pos(hero.grid_pos + Vector2(1.0, 0.0))
	gob.speed = 0.0
	hjob.on_evade()
	var picked := hjob._pick_task()
	check(hjob.site_blocked(circle) and not (picked and hjob.obj == circle), "fled from monsters on her way to a site, the hero sets it aside")
	check(hjob._bias(circle.tile + Vector2i(2, 0)) > 1.5 and hjob._bias(circle.tile + Vector2i(30, 30)) == 1.0, "and fog near it counts more while she explores")
	if picked:
		hjob._drop_task()
	gob.take_damage(1e9)
	hjob._blocked_sites[circle.get_instance_id()].until = game.clock - 1.0
	check(not hjob.site_blocked(circle), "once the monsters she fled from are gone, she goes for it again")
	# A site she fled from that someone else frees meanwhile: forgotten, not kept as a freed key.
	var set_aside := w.add_dropped_loot(hero.current_tile(), {})
	hjob.obj = set_aside
	hjob.task = HeroExploreJob.Task.TO_OBJECT
	hjob.on_evade()
	var was_blocked := hjob.site_blocked(set_aside)
	w.remove_map_object(set_aside)
	await frames(2)
	var kept: int = hjob.set_aside_count()
	hero.set_mode(Hero.Mode.EXPLORE)
	var forgot := await wait_until(func() -> bool: return hjob.set_aside_count() == 0, 5.0)
	check(was_blocked and kept == 1 and forgot, "a site she set aside that is gone meanwhile is forgotten at her next pick (%d kept)" % hjob.set_aside_count())
	var unlocked := await wait_until(func() -> bool: return game.is_unlocked("summoner"), 180.0)
	check(unlocked and circle.used, "the hero unlocks the summoner at the stone circle")
	game.hud.army_page.refresh()
	game.hud.village_page.refresh()
	check((game.hud.army_page.entries["summoner"] as Control).visible and game.army.recruit("summoner") != null, "now it's in the Army tab and can be recruited")

	# Mines: walking up to one unlocks the miner for everyone; one miner per mine.
	var mine: Mine = w.map_objects.filter(func(o: MapObject) -> bool: return o is Mine)[0]
	hero.set_mode(Hero.Mode.REST)
	await require_until(func() -> bool: return hero.at_home, 60.0)
	game.fog.reveal(Vector2(mine.tile), 2.5, v.id)
	game.unlocks.erase("miner")  # (someone may have passed a mine while exploring)
	logs.clear()
	var walker: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "explorer")[0]
	walker.set_process(false)
	walker.at_home = false
	walker.visible = true
	walker.set_grid_pos(Vector2(mine.visit_tile()))
	var miner_ok := await wait_until(func() -> bool: return game.is_unlocked("miner"), 5.0)
	check(miner_ok and logs.any(func(l: String) -> bool: return "reached a mine" in l and "recruit miners" in l), "walking up to a mine unlocks the miner for everyone (Info)")
	walker.set_process(true)
	walker.head_home()
	game.economy.add("food", 200)
	# Room for two miners.
	while game.population.free_homes().size() < 2:
		game.population.kill(game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "gatherer" or c.role == "builder").back())
	var m1: Miner = game.population.recruit("miner")
	check(m1 != null and m1.mine == mine and m1.state == Miner.State.TO_MINE, "a new miner goes to the found mine by himself")
	var working := await wait_until(func() -> bool: return m1.state == Miner.State.WORKING, 120.0)
	check(working and mine.worker == m1 and not m1.visible and not m1.wants_to_evade(), "he works inside, safe")
	var g0 := game.economy.amount("gold")
	await wait(20.0)
	var rate := (game.economy.amount("gold") - g0) / 20.0
	check(rate > 0.05 and rate <= Config.MINE_GOLD_RATE + 0.06, "the mine brings about %.1f gold per second (%.2f)" % [Config.MINE_GOLD_RATE, rate])
	var m2: Miner = game.population.recruit("miner")
	check(m2 != null and m2.mine == null, "a second miner has no free mine to go to")
	m2.assign(mine)
	var turned := await wait_until(func() -> bool: return m2.state == Miner.State.RETURNING or m2.state == Miner.State.IDLE, 120.0)
	check(turned and mine.worker == m1 and m2.mine == null, "sent to the taken mine anyway, he's turned away and walks home")
	var hut: Hut = m1.hut
	var m1_id := m1.get_instance_id()  # (freed with his hut: has(m1) would be an engine error)
	hut.destroy("a test")
	await frames(2)
	check(not game.population.civilians.any(func(c: Civilian) -> bool: return c.get_instance_id() == m1_id) and mine.is_free(), "the miner dies when his hut is destroyed; the mine is free again")

	# Walking speeds, building rules.
	var map := game.map
	# A tile of shallow fluid one may wade and one of slow open ground, found by
	# their kinds' fields.
	var shallow := Vector2i(-1, -1)
	var slow_ground := Vector2i(-1, -1)
	var water_t := Vector2i(-1, -1)
	for y in map.size:
		for x in map.size:
			var t := Vector2i(x, y)
			var fluid := map.fluid_at(t)
			var open := not map.road_at(t) and map.plant_at(t) == null and map.structure_at(t) == null
			var wade := fluid != null and map.fluid_depth_at(t) == FluidData.SHALLOW and fluid.shallow_passable
			if open and wade and fluid.shallow_walk < 1.0 and shallow.x < 0:
				shallow = t
			if open and fluid == null and map.ground_at(t).walk < 1.0 and slow_ground.x < 0:
				slow_ground = t
			if map.is_water(t) and water_t.x < 0:
				water_t = t
	if shallow.x >= 0:
		var waded := is_equal_approx(map.walk_factor(shallow), map.fluid_at(shallow).shallow_walk)
		check(waded and w.pathing.is_walkable(shallow), "shallow water: walkable, at its fluid's shallow walk")
	if slow_ground.x >= 0:
		var ground_walk := map.ground_at(slow_ground).walk
		check(is_equal_approx(map.walk_factor(slow_ground), ground_walk), "slow ground (the swamp's mud) slows walking")
	# A felled tree: the tile walkable, only the plant gone (the ground and its
	# variant stay); a packed copy (saves, clients) holds the change.
	var tree := Vector2i(-1, -1)
	var home := Vector2(game.player_village.center)
	for t in map.all_tiles():
		var nearer := tree.x < 0 or Vector2(t).distance_to(home) < Vector2(tree).distance_to(home)
		if w.is_tree(t) and map.building_at(t) == null and nearer:
			tree = t
	if tree.x >= 0:
		var stood := not map.is_passable(tree) and map.has_blocking_tree(tree) and not w.pathing.is_walkable(tree)
		var ground := [map.ground_at(tree), map.ground_variant_at(tree)]
		w.remove_tree(tree)
		var open := map.is_passable(tree) and not map.has_blocking_tree(tree) and w.pathing.is_walkable(tree)
		check(stood and open, "a tree blocks the way; felled, its tile is walkable")
		check(map.plant_at(tree) == null and ground == [map.ground_at(tree), map.ground_variant_at(tree)],
			"and nothing grows there, its ground and variant as they were")
		var again := MapData.from_bytes(map.to_bytes())
		check(again.plant_at(tree) == null and LayerRules.layers_of(map) == LayerRules.layers_of(again),
			"and a packed copy (saves, clients) has the same layers")
	if water_t.x >= 0:
		check(game.construction.placement_error("watchtower", water_t, true) == "Water is in the way", "nothing is built on water")
	var crossings := map.all_tiles().filter(map.is_crossing)
	if not crossings.is_empty():
		check(w.pathing.enemy_distance(crossings[-1]) < Pathing.UNREACHABLE, "bridges and fords are road")
	_test_clear_decor(w)
	_test_grids_follow_set_solid(w.pathing)
	_test_village_distance_follows_objects(w, v)

	# Enemies swing at what they fight (a lunge and back).
	game.waves._spawn({"kind": "goblin", "spawn": game.map.land_spawns()[0], "hp_scale": 50.0})
	var gb: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	# The blow tweens the rig while the walk bob goes on writing the sprite: at
	# normal speed (at the bot's speed the blow is over within a frame or two),
	# with the goblin walking. A repeated blow or hit replaces its tween rather
	# than adding one: two swings and two flashes leave exactly two live tweens.
	var speed_was := Engine.time_scale
	Engine.time_scale = 1.0
	await require_until(func() -> bool: return gb.moving, 5.0)
	check(gb.moving, "the goblin walks (so its walk bob runs during the blow)")
	var live_before := _live_tweens()
	gb.swing(gb.grid_pos + Vector2(1, 0))
	gb.swing(gb.grid_pos + Vector2(1, 0))
	gb.flash()
	gb.flash()
	check(_live_tweens() - live_before == 2, "a repeated blow and hit flash replace their tweens (%d new live tweens)" % (_live_tweens() - live_before))
	check(gb.sprite.modulate.g < 0.9, "a hit flashes the sprite")
	var bob_ys: Array[float] = []
	var lunged := false
	var sprite_x_moved := false
	for i in 6:
		await frames(1)
		bob_ys.append(gb.sprite.position.y)
		lunged = lunged or gb.rig.position.length() > 0.5 or absf(gb.rig.rotation) > 0.01
		sprite_x_moved = sprite_x_moved or absf(gb.sprite.position.x) > 0.001
	check(lunged, "an enemy's melee blow is animated")
	check(not sprite_x_moved and bob_ys.max() - bob_ys.min() > 0.01, "the walk bob keeps the sprite while the blow moves the rig")
	await wait(0.6)
	check(gb.rig.position.length() < 0.01 and absf(gb.rig.rotation) < 0.001, "the rig is back at rest after the blows")
	check(gb.sprite.modulate.is_equal_approx(Color.WHITE), "the flash fades back to white")
	Engine.time_scale = speed_was
	gb.take_damage(1e9)

	# The hero levels up with her own XP.
	hero.xp = 0
	var refused := game.command("hero_level_up")
	check(not refused["ok"] and "Not enough XP" in refused["error"], "without enough XP she can't level up (%s)" % refused.get("error", ""))
	var cost := hero.level_up_cost()
	hero.xp = cost + 7
	# At normal speed: the glow and the hit flash during it are short.
	speed_was = Engine.time_scale
	Engine.time_scale = 1.0
	var up := game.command("hero_level_up")
	check(up["ok"] and hero.level == 1 and hero.xp == 7 and is_equal_approx(hero.max_hp(), HeroData.instance().hp_at(1)) and HeroData.instance().damage_at(1) > HeroData.instance().damage_at(0), "spending %d XP she reaches level 2: %d HP, %.0f damage" % [cost, int(hero.max_hp()), HeroData.instance().damage_at(1)])
	var fx := hero.get_node_or_null("LevelUpFx")
	check(fx != null and fx.get_child_count() == 3 and (fx.get_child(1) as Sprite2D).texture == Art.tex("levelup_chevrons"), "glowing chevrons rise over her head")
	var y0: float = fx.position.y if fx else 0.0
	await frames(3)
	check(is_instance_valid(fx) and fx.position.y < y0, "and float upwards")
	await wait(0.15)
	live_before = _live_tweens()
	hero.take_damage(1.0)
	hero.take_damage(1.0)
	check(_live_tweens() - live_before == 1, "two hits while she glows leave one flash tween")
	check(hero.sprite.modulate.g < 0.9 and hero.rig.modulate.r > 1.1, "a hit shows while she glows from the level-up")
	await wait(0.2)
	check(
			hero.sprite.modulate.is_equal_approx(Color.WHITE) and hero.rig.modulate.r > 1.05,
			"the glow outlasts the hit's flash (%s)" % hero.rig.modulate)
	await wait(0.3)
	check(hero.rig.modulate.is_equal_approx(Color.WHITE), "and fades back to white")
	Engine.time_scale = speed_was
	var gone := await wait_until(when_gone(fx), 10.0)
	check(gone, "then fade away")
	game.hud.hero_panel.visible = true
	game.hud.hero_panel.refresh()
	check("Level 2" in game.hud.hero_panel.stats.text and ("Level up to 3  (%d XP)" % hero.level_up_cost()) == IconTokens.plain(game.hud.hero_panel.level_button) and game.hud.hero_panel.level_button.disabled, "her panel shows the level and the next level's cost")
	game.hud.hero_panel.visible = false
	check(HeroData.instance().level_cost(HeroData.instance().max_level - 1) == 0 and HeroData.instance().level_cost(0) < HeroData.instance().level_cost(HeroData.instance().max_level - 2), "each level costs more; none past the last")

	# Relics.
	var tower: Tower = w.buildings.filter(func(b: Building) -> bool: return b is Tower)[0]
	var range0 := tower.range_tiles()
	job.carrying = {"relic": "hawkeye"}
	job.carrying_from = "standing stones"
	job.task = HeroExploreJob.Task.CARRYING
	job._pay()
	check(v.relics.has("hawkeye") and is_equal_approx(tower.range_tiles(), range0 * 1.1), "a relic's bonus: +10 % tower range")
	# A mode change while carrying: the loot is dropped and she carries nothing home.
	var n0 := w.map_objects.size()
	hero.set_mode(Hero.Mode.EXPLORE)
	job.carrying = {"gold": 40}
	job.carrying_from = "chest"
	job.task = HeroExploreJob.Task.CARRYING
	hero.set_mode(Hero.Mode.BUILD)
	var dropped: MapObject = w.map_objects.back() if w.map_objects.size() > n0 else null
	check(dropped is Treasure and (dropped as Treasure).reward().get("gold", 0) == 40, "a mode change while carrying drops the loot")
	check(job.task == HeroExploreJob.Task.NONE and job.carrying.is_empty() and job.status() != "carrying loot home", "and her explore job carries nothing home any more (task %d, %s)" % [job.task, job.status()])
	# A camp order while carrying: she keeps the loot and takes it home afterwards.
	hero.set_mode(Hero.Mode.EXPLORE)
	job.carrying = {"gold": 45}
	job.carrying_from = "chest"
	job.task = HeroExploreJob.Task.CARRYING
	var ordered := order_camp()
	check(ordered != null and job.task == HeroExploreJob.Task.CARRYING, "a camp order leaves her the loot she carries")
	var before_pay := game.economy.amount("gold")
	await end_camp_order(ordered)
	var brought := await wait_until(func() -> bool: return job.task != HeroExploreJob.Task.CARRYING, 120.0)
	check(
			brought and job.carrying.is_empty() and game.economy.amount("gold") >= before_pay + 45,
			"the order over, she takes it home and is paid (%+d gold)" % (game.economy.amount("gold") - before_pay))
	# Downed while carrying: the loot is dropped for anyone.
	n0 = w.map_objects.size()
	hero.set_mode(Hero.Mode.EXPLORE)
	job.carrying = {"gold": 50}
	job.carrying_from = "chest"
	job.task = HeroExploreJob.Task.CARRYING
	hero.take_damage(1e9)
	await frames(2)
	var sack: MapObject = w.map_objects.back() if w.map_objects.size() > n0 else null
	check(sack is Treasure and sack.data.get("sack", false) and (sack as Treasure).reward().get("gold", 0) == 50, "downed while carrying, the hero drops the loot where she fell")
	check(hero.level == 1 and hero.xp == 0, "downed, she loses her XP but keeps her level")
	game.queue_free()
	await frames(3)


## A tree claimed by someone is passed over; once the claimant is freed without
## releasing it, the tree is free again, without an engine error.
func _test_freed_tree_claimant(w: World, v: Village) -> void:
	var none := Vector2i(-1, -1)
	var seeker := Node.new()
	var claimant := Node.new()
	var nearest := func() -> Vector2i:
		return w.find_tree(v.center, Config.START_REVEAL_RADIUS, seeker).get("tree", none)
	var tree: Vector2i = nearest.call()
	w.claim_tree(tree, claimant)
	var while_claimed: Vector2i = nearest.call()
	claimant.free()
	var once_freed: Vector2i = nearest.call()
	seeker.free()
	check(tree != none and while_claimed != tree and once_freed == tree,
			"a claimed tree is passed over until its claimant is gone (%s, %s, %s)" % [tree, while_claimed, once_freed])


## A search with a goal (World.find_tree) gives the goal the steps the full
## search gives it and leaves the land beyond alone.
func _test_goal_search_stops_early(p: Pathing, from: Vector2i) -> void:
	var order := PackedInt32Array()
	var steps := p.distance_field(from, order)
	var goal := order[order.size() / 10]
	var goals := PackedByteArray()
	goals.resize(steps.size())
	goals[goal] = 1
	var seen := PackedInt32Array()
	var bounded := p.distance_field(from, seen, goals)
	check(bounded[goal] == steps[goal] and seen.size() < order.size() / 2,
			"a search with a goal stops there (%d steps, %d of %d tiles)" % [bounded[goal], seen.size(), order.size()])


## A building clearing its tiles (World.clear_decor), on open tiles of the
## running map given a decoration, a low plant drawn as a sprite (cactus, reeds)
## and one drawn as a tile (the meadow): the decoration and the sprite plant go,
## the tile plant stays, the ground and its variant stay as they were.
func _test_clear_decor(w: World) -> void:
	var map := w.map
	var open := map.all_tiles().filter(func(t: Vector2i) -> bool:
		var bare := map.plant_at(t) == null and map.decoration_at(t) == null
		return bare and map.buildable_at(t) and map.building_at(t) == null)
	var sprite_plant := -1
	var tile_plant := -1
	for i in PlantData.count():
		var plant := PlantData.at(i)
		if not plant.is_tree and plant.drawn_as_tile:
			tile_plant = i
		elif not plant.is_tree and sprite_plant < 0:
			sprite_plant = i
	check(open.size() >= 3 and sprite_plant >= 0 and tile_plant >= 0, "open tiles and both kinds of low plant to clear")
	if open.size() < 3 or sprite_plant < 0 or tile_plant < 0:
		return
	var decorated: Vector2i = open[0]
	var sprite_t: Vector2i = open[1]
	var tile_t: Vector2i = open[2]
	map.decorations[map.index(decorated)] = 0
	map.decoration_variants[map.index(decorated)] = 1
	for pair: Array in [[sprite_t, sprite_plant], [tile_t, tile_plant]]:
		map.plants[map.index(pair[0])] = pair[1]
		map.plant_stages[map.index(pair[0])] = MapData.EMPTY
	var grounds := [decorated, sprite_t, tile_t].map(func(t: Vector2i) -> Array:
		return [map.ground_at(t), map.ground_variant_at(t)])
	for t: Vector2i in [decorated, sprite_t, tile_t]:
		w.clear_decor(t)
	var grounds_after := [decorated, sprite_t, tile_t].map(func(t: Vector2i) -> Array:
		return [map.ground_at(t), map.ground_variant_at(t)])
	check(map.decoration_at(decorated) == null and map.decoration_variant_at(decorated) == 0,
		"a building clears a decoration")
	check(map.plant_at(sprite_t) == null, "and a low plant drawn as a sprite")
	check(map.plant_at(tile_t) == PlantData.at(tile_plant), "but not one drawn as a tile")
	check(grounds == grounds_after, "and leaves the ground and its variant")


## The village's walking distances follow a solid map object that goes: a
## lair's tiles, out of reach while it stands, are walked once it is removed.
func _test_village_distance_follows_objects(w: World, v: Village) -> void:
	var dist := w.village_distance(v)
	var lair: MonsterLair = null
	var freed := Vector2i(-1, -1)
	for o in w.map_objects:
		if not (o is MonsterLair):
			continue
		for t in o.tiles():
			for n: Vector2i in [t + Vector2i.LEFT, t + Vector2i.RIGHT, t + Vector2i.UP, t + Vector2i.DOWN]:
				if w.map.is_passable(t) and w.map.in_bounds(n) and not o.tiles().has(n) and dist[w.map.index(n)] < Pathing.UNREACHABLE:
					lair = o as MonsterLair
					freed = t
					break
			if lair:
				break
		if lair:
			break
	if lair == null:
		check(true, "(no lair next to the village's reach on this map: distance check skipped)")
		return
	var before := dist[w.map.index(freed)]
	w.remove_map_object(lair)
	var after := w.village_distance(v)[w.map.index(freed)]
	var order_has := w.village_order(v).has(w.map.index(freed))
	check(before == Pathing.UNREACHABLE and after < Pathing.UNREACHABLE and order_has, "a removed lair's tile is walked from the village at once (%d -> %d)" % [before, after])


## Pathing.set_solid keeps every grid made on first use in step (wrathwoods,
## vultures, ghosts, the hero in feather boots): a tile made solid on open
## ground is flown, drifted and walked round once each grid is built; a tile
## off the map is ignored without an engine error.
func _test_grids_follow_set_solid(p: Pathing) -> void:
	var map := game.map
	var t := Vector2i(-1, -1)
	for y in range(1, map.size - 1):
		for x in range(3, map.size - 3):
			var open := true
			for dy in range(-1, 2):
				for dx in range(-3, 4):
					var c := Vector2i(x + dx, y + dy)
					open = open and p.is_walkable(c) and map.building_at(c) == null and not map.is_deep(c) and not map.has_blocking_tree(c)
			if open:
				t = Vector2i(x, y)
				break
		if t.x >= 0:
			break
	check(t.x >= 0, "an open stretch of ground for the grid check")
	if t.x < 0:
		return
	var a := t - Vector2i(3, 0)
	var b := t + Vector2i(3, 0)
	var ways := func() -> Dictionary:
		return {"wood": p.wood_path(a, b), "sky": p.sky_path(a, b), "ghost": p.ghost_path(a, b), "free": p.free_path(a, b)}
	ways.call()  # (makes every grid)
	p.set_solid(t, true)
	var around: Dictionary = ways.call()
	p.set_solid(t, false)
	var through: Array[String] = []
	for k: String in around:
		if (around[k] as PackedVector2Array).is_empty() or Vector2(t) in (around[k] as PackedVector2Array):
			through.append(k)
	check(through.is_empty(), "a tile made solid after the grids were made is gone round on each of them (through it or no way: %s)" % [through])
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	p.set_solid(Vector2i(-1, -1), true)
	p.set_solid(Vector2i(map.size, 0), false)
	OS.remove_logger(errors)
	check(errors.seen.is_empty(), "set_solid off the map is ignored (errors: %s)" % [errors.seen])
	_test_wood_grid_solid_objects(p)


## The wrathwood's grid closes a forest tile under something solid (a lair), so
## its paths go round it and end next to it; under a map object that isn't
## solid the forest stays open (docs/enemies-design.md §10.10).
func _test_wood_grid_solid_objects(p: Pathing) -> void:
	var map := game.map
	var t := Vector2i(-1, -1)
	for y in range(1, map.size - 1):
		for x in range(2, map.size - 2):
			var open := map.has_blocking_tree(Vector2i(x, y))
			for dy in range(-1, 2):
				for dx in range(-2, 3):
					open = open and p.wood_open(Vector2i(x + dx, y + dy))
			if open:
				t = Vector2i(x, y)
				break
		if t.x >= 0:
			break
	check(t.x >= 0, "a patch of forest for the wood grid check")
	if t.x < 0:
		return
	var a := t - Vector2i(2, 0)
	var b := t + Vector2i(2, 0)
	var stub := _ObjectStub.new()
	map.buildings[t] = stub
	p.set_solid(t, true)
	var across := p.wood_path(a, b)
	var to_it := p.wood_path(a, t)
	var end := Vector2(-9, -9) if to_it.is_empty() else to_it[to_it.size() - 1]
	var end_next := Vector2i(end) != t and Vector2(t).distance_to(end) < 1.5
	check(not across.is_empty() and Vector2(t) not in across, "a wrathwood's path goes round a solid object on forest")
	check(end_next, "a wrathwood's path to a solid object on forest ends next to it (%s)" % [to_it])
	stub.solid = false
	p.set_solid(t, false)
	to_it = p.wood_path(a, t)
	end = Vector2(-9, -9) if to_it.is_empty() else to_it[to_it.size() - 1]
	check(p.wood_open(t) and Vector2i(end) == t, "forest under an object that isn't solid stays open to a wrathwood")
	map.buildings.erase(t)
	p.set_solid(t, false)
	stub.free()


## An explorer on a fresh map (Config.EXPLORE_*): it keeps to its targets and
## its heading, and uncovers much more fog per tile walked than the old
## nearest-fog rule did (over 20 maps, medians old -> new: 1.6 -> 6.8 tiles
## between targets, a reversal every 3.5 -> 59 tiles, 1.7 -> 2.7 fog tiles per
## tile walked; tools/explore_trace.gd measures it).
func _test_explore_moves() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = 2
	add_child(game)
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	Engine.time_scale = 8.0
	game.hero.set_mode(Hero.Mode.REST)
	var ex: Explorer = game.population.civilians.filter(func(c: Civilian) -> bool: return c is Explorer)[0]
	var fog0 := game.fog.explored_count()
	var walked := 0.0
	var targets := 0
	var last_target := ex.job.target
	var last := ex.grid_pos
	var t := 0.0
	var next := 0.25
	var sample := ex.grid_pos
	var heading := Vector2.ZERO
	var reversals := 0
	while t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		walked += ex.grid_pos.distance_to(last)
		last = ex.grid_pos
		if ex.job.target != last_target:
			targets += 1
			last_target = ex.job.target
		if t >= next:
			next += 0.25
			var step := ex.grid_pos - sample
			sample = ex.grid_pos
			if step.length() >= 0.05:
				if heading != Vector2.ZERO and absf(heading.angle_to(step)) > deg_to_rad(135.0):
					reversals += 1
				heading = step
	var fog := game.fog.explored_count() - fog0
	var per_target := walked / maxf(1.0, targets)
	var per_reversal := walked / maxf(1.0, reversals)
	check(walked > 60.0 and per_target >= 4.0, "an explorer keeps to its target: %.1f tiles walked per target (%d targets in %.0f tiles)" % [per_target, targets, walked])
	check(per_reversal >= 20.0, "and to its heading: a reversal every %.1f tiles (%d)" % [per_reversal, reversals])
	check(fog / maxf(1.0, walked) >= 1.9, "and uncovers %.1f fog tiles per tile walked" % (fog / maxf(1.0, walked)))
	Engine.time_scale = 1.0
	game.queue_free()
	await frames(3)


# --- map type and seed from the menu -----------------------------------------------------------

## Buttons and text fields under `root` that aren't fully on screen.
func _off_screen(root: Control) -> Array:
	var vp := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
	var out := []
	for c in root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if ctl.is_visible_in_tree() and (ctl is Button or ctl is LineEdit) and not vp.encloses(ctl.get_global_rect()):
			out.append(str(ctl.get("text")))
	return out


## A lobby change fills the lobby's player rows once, right away, in the menu
## and with the lobby's scene open on its own; your colour is the session's.
func _test_lobby_refresh() -> void:
	for path: String in ["res://ui/title/multiplayer_menu.tscn", "res://ui/title/lobby.tscn"]:
		var page: Control = load(path).instantiate()
		add_child(page)
		var lobby: Lobby = page.lobby if page is MultiplayerMenu else page
		var file := path.get_file()
		var color := (Settings.player_color + 2) % Config.VILLAGE_COLORS.size()
		Net.host("Tester", color)
		check(
				lobby.visible and lobby.players_box.get_child_count() == 1 and lobby.identity.color == color
				and lobby.identity.name_edit.text == Settings.player_name,
				"%s: hosting shows the lobby with our row, name and colour" % file)
		var added: Array[int] = [0]
		lobby.players_box.child_entered_tree.connect(func(_n: Node) -> void: added[0] += 1)
		lobby.seed_edit.grab_focus()
		Net.lobby_changed.emit()
		check(added[0] == 1, "%s: a lobby change makes each player's row once (%d)" % [file, added[0]])
		check(lobby.seed_edit.has_focus(), "%s: and the field typed in keeps the focus" % file)
		lobby.leave_button.pressed.emit()
		check(lobby.players_box.get_child_count() == 0 and not Net.is_online(), "%s: Leave empties it" % file)
		if page is MultiplayerMenu:
			check(page.join_page.visible and not lobby.visible, "%s: and shows the join page" % file)
		page.free()


## A colour another player has shows darkened, in its own hue, and can't be
## picked; once they leave, it shows as it is again.
func _test_taken_colours() -> void:
	var lobby: Lobby = load("res://ui/title/lobby.tscn").instantiate()
	add_child(lobby)
	Net.host("Tester", 0)
	var colors := Config.VILLAGE_COLORS
	# Players without a device: nothing is sent to them.
	for i in range(1, colors.size()):
		Net.players[i + 1] = {"name": "Player %d" % i, "color": i, "ready": true, "slot": -1, "online": false}
	Net.lobby_changed.emit()
	var wrong: Array[String] = []
	for i in range(1, colors.size()):
		var swatch := lobby.identity.swatches[i]
		var shown := (swatch.get_theme_stylebox("disabled") as StyleBoxFlat).bg_color
		var darker := shown.get_luminance() < colors[i].get_luminance()
		if not swatch.disabled or not darker or absf(shown.h - colors[i].h) > 0.01:
			wrong.append("%d: %s for %s" % [i, shown.to_html(false), colors[i].to_html(false)])
	check(wrong.is_empty(), "colours other players have show darkened and can't be picked %s" % str(wrong))
	for i in range(1, colors.size()):
		Net.players.erase(i + 1)
	Net.lobby_changed.emit()
	var free_again := range(1, colors.size()).all(func(i: int) -> bool:
		var swatch := lobby.identity.swatches[i]
		return not swatch.disabled and (swatch.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == colors[i])
	check(free_again, "once those players leave, their colours show as they are and can be picked")
	Net.leave()
	lobby.free()


## A new lobby starts on the title's map type and seed; what the host picks in
## it (every type in random, Random, a seed, back from a map file) stays there.
func _test_lobby_map() -> void:
	var order := MapTypeData.random_keys()
	order.append(MapTypeData.RANDOM)
	var own_type := order[1]
	var own_seed := 77
	Settings.map_type = own_type
	Settings.map_seed = own_seed
	var own_kept := func() -> bool: return Settings.map_type == own_type and Settings.map_seed == own_seed
	var title: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	await frames(3)
	title.show_page(title.mp_menu)
	Net.host("Tester", 0)
	check(Net.map_type == own_type and Net.map_seed == own_seed, "a new lobby starts on the title's map type and seed")
	var lobby := title.mp_menu.lobby
	var seen: Array[String] = []
	var kept := true
	for i in order.size():
		lobby.map_button.pressed.emit()
		# After Random: Custom..., cancelled.
		if title.picker.visible:
			title.picker.close()
		seen.append(Net.map_type)
		kept = kept and own_kept.call()
	check(seen == order.slice(2) + order.slice(0, 2),
			"the lobby's Map button goes through every type in random and Random %s" % str(seen))
	check(kept, "and the title's map type stays as it was")
	lobby.seed_edit.text_submitted.emit("5150")
	check(Net.map_seed == 5150 and own_kept.call(), "a seed typed in the lobby is the lobby's, the title's stays")
	Net.set_custom_map(MapLibrary.load_file("res://data/maps/capital.json")["map"])
	lobby.map_button.pressed.emit()
	check(Net.custom_map == null and Net.map_type == order[0] and own_kept.call(),
			"Map after a map file: the first type, in the lobby only")
	Net.leave()
	# As after a co-op game: the title screen is made anew.
	title.queue_free()
	await frames(2)
	title = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	await frames(3)
	title.show_page(title.singleplayer_page)
	var map_text := title.map_button.text
	var seed_text := title.seed_edit.text
	check(map_text == "Map: %s" % Settings.map_type_name(own_type) and seed_text == str(own_seed),
			"the Singleplayer page still shows its own map and seed (%s, %s)" % [map_text, seed_text])
	Net.host("Tester", 0)
	check(Net.map_type == own_type and Net.map_seed == own_seed, "and the next lobby starts on them again")
	Net.leave()
	title.queue_free()
	await frames(2)
	Settings.map_type = MapTypeData.first()
	Settings.map_seed = 0


func _test_title_ui() -> void:
	_test_lobby_refresh()
	_test_taken_colours()
	await _test_lobby_map()
	var t = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await frames(3)
	t.show_page(t.singleplayer_page)
	await frames(4)
	var seen: Array[String] = []
	for i in MapTypeData.random_ids().size() + 1:
		t.map_button.pressed.emit()  # (this crashed once: a typed array)
		await frames(1)
		if t.picker.visible:  # (after Random: Custom..., a map file; cancelled, back to the first type)
			t.picker.close()
			await frames(1)
		seen.append(Settings.map_type)
	check(seen.has("random") and seen.has("coast") and seen[-1] == "temperate" and t.map_button.text == "Map: Temperate", "the Map button cycles every map type, Random and Custom... (cancelled: back to the first type)")
	t.seed_edit.text_changed.emit("5150")
	check(Settings.map_seed == 5150, "typing a seed sets it")
	var sizes := [Vector2i(1280, 720), Vector2i(720, 1280)]
	for sz in sizes:
		get_window().size = sz
		get_viewport().size = sz
		await frames(4)
		t.show_page(t.main_page)
		await frames(4)
		var off := _off_screen(t)
		check(off.is_empty(), "%dx%d: the main page fits on screen %s" % [sz.x, sz.y, str(off)])
		t.show_page(t.singleplayer_page)
		await frames(4)
		off = _off_screen(t)
		check(off.is_empty(), "%dx%d: the Singleplayer page fits on screen %s" % [sz.x, sz.y, str(off)])
		t.show_page(t.mp_menu)
		Net.host("Tester", 0)
		t.mp_menu.refresh()
		await frames(6)
		var m: MultiplayerMenu = t.mp_menu
		off = _off_screen(t)
		var side := m.lobby.players_pane.get_global_rect().end.x <= m.lobby.settings_pane.get_global_rect().position.x + 0.5
		var stacked := m.lobby.players_pane.get_global_rect().end.y <= m.lobby.settings_pane.get_global_rect().position.y + 0.5
		check(off.is_empty() and (stacked if sz.y > sz.x else side) and m.lobby.settings_pane.is_ancestor_of(m.lobby.start_button) and m.lobby.settings_pane.is_ancestor_of(m.lobby.map_button) and m.lobby.players_pane.is_ancestor_of(m.lobby.players_box), "%dx%d: lobby with the players on the %s, settings and Start / Leave on the %s, all on screen %s" % [sz.x, sz.y, "top" if sz.y > sz.x else "left", "bottom" if sz.y > sz.x else "right", str(off)])
		check(m.lobby.address_label.visible and m.lobby.address_label.text == Lobby.host_address_text(LanDiscovery.local_addresses()), "%dx%d: the host sees where others can join (%s)" % [sz.x, sz.y, m.lobby.address_label.text])
		Net.leave()
		m.refresh()
		t.show_page(t.main_page)
		await frames(2)
	# The host's addresses (docs/multiplayer-design.md §8.2): private IPv4 only,
	# no loopback, link-local, IPv6, mobile data, container bridges or VPNs.
	var ifaces := [
		{"name": "lo", "addresses": ["127.0.0.1", "0:0:0:0:0:0:0:1"]},
		{"name": "rmnet_data0", "addresses": ["10.44.1.7", "100.71.3.2"]},
		{"name": "wlan0", "addresses": ["192.168.1.20", "fe80:0:0:0:1:2:3:4", "169.254.3.3"]},
		{"name": "eth0", "addresses": ["172.20.0.5", "172.32.0.1", "10.0.0.9", "192.168.1.20"]},
		{"name": "docker0", "addresses": ["172.17.0.1"]},
		{"name": "br-3f2a9c", "addresses": ["172.18.0.1"]},
		{"name": "lxcbr0", "addresses": ["10.0.3.1"]},
		{"name": "wg0", "addresses": ["10.8.0.2"]},
	]
	# Games on the network: a running game only for a missing player (§8.2).
	var mm: MultiplayerMenu = t.mp_menu
	var running := {"name": "Ada", "players": 2, "max": 3, "difficulty": "Normal", "proto": Net.PROTOCOL, "running": true, "wave": 4, "missing": ["Bob"]}
	var made: Array[Button] = []  # (game_button makes a button nobody adds: freed below)
	var button_for := func(g: Dictionary) -> Button:
		var b := mm.join_page.game_button(g)
		made.append(b)
		return b
	mm.join_page.identity.name_edit.text = "bob "
	var gb: Button = button_for.call(running)
	check(not gb.disabled and gb.text == "Ada   running, wave 4   rejoin as Bob", "a running game someone left: listed with its wave, open to them (%s)" % gb.text)
	mm.join_page.identity.name_edit.text = "Eve"
	check(button_for.call(running).disabled, "but not to anyone else")
	check(button_for.call(running.merged({"wave": 0}, true)).text.contains("running, before wave 1"), "before the first wave it says so")
	var lobby_g := {"name": "Ada", "players": 3, "max": 3, "difficulty": "Normal", "proto": Net.PROTOCOL}
	check(button_for.call(lobby_g).disabled and not button_for.call(lobby_g.merged({"players": 2}, true)).disabled, "a lobby is open until it is full")
	for made_button in made:
		made_button.free()
	mm.join_page.identity.name_edit.text = Settings.player_name
	# The village name: in the settings as it is typed, written to the device
	# only when committed (Enter, or the field losing focus).
	var identity := mm.join_page.identity
	var name_was := Settings.player_name
	var stored_name := func() -> String:
		var cf := ConfigFile.new()
		cf.parse(AtomicFile.read_text(Settings.PLAYER_FILE))
		return str(cf.get_value("player", "name", ""))
	t.show_page(t.mp_menu)
	await frames(2)
	identity.name_edit.grab_focus()
	identity.name_edit.text = "Wren"
	identity.name_edit.text_changed.emit("Wren")
	var typed_kept: bool = Settings.player_name == "Wren" and stored_name.call() == name_was
	identity.name_edit.text_submitted.emit("Wren")
	var submitted_saved: bool = stored_name.call() == "Wren"
	identity.name_edit.text = "Wren2"
	identity.name_edit.text_changed.emit("Wren2")
	var still_unsaved: bool = stored_name.call() == "Wren"
	identity.name_edit.release_focus()
	check(typed_kept and submitted_saved and still_unsaved and stored_name.call() == "Wren2", "a typed village name is kept in the settings at once and written to the device on Enter or when the field loses focus")
	identity.name_edit.text = name_was
	identity.name_edit.text_changed.emit(name_was)
	identity.commit_name()
	var found := LanDiscovery.lan_addresses(ifaces)
	check(found == PackedStringArray(["192.168.1.20", "172.20.0.5", "10.0.0.9"]), "the lobby shows the host's local network addresses only %s" % str(found))
	var port_was := Net.game_port
	Net.game_port = Net.GAME_PORT + 5
	check(Lobby.host_address_text(PackedStringArray(["192.168.1.20"])) == "Others can join at 192.168.1.20:%d" % Net.game_port, "with an unusual port the address names it")
	Net.game_port = Net.GAME_PORT
	check(Lobby.host_address_text(PackedStringArray(["192.168.1.20", "10.0.0.9"])) == "Others can join at 192.168.1.20 or 10.0.0.9", "the usual port isn't shown")
	Net.game_port = port_was
	Settings.map_seed = 0
	Settings.map_type = "temperate"
	# Freeing the shown menu (the game starting) stops listening for games
	# and frees the discovery port (§8.2). A port of its own, so a game or
	# another bot holding the usual one doesn't get in the way.
	var discovery_port_was := Net.discovery_port
	Net.discovery_port = Net.DISCOVERY_PORT + 1000 + randi() % 1000
	t.show_page(t.mp_menu)
	await frames(2)
	var listened := Net.discovery.is_listening()
	t.queue_free()
	await frames(2)
	var probe := PacketPeerUDP.new()
	var port_free := probe.bind(Net.discovery_port) == OK
	probe.close()
	check(listened and not Net.discovery.is_listening() and port_free, "the multiplayer menu listens while shown and stops when freed (port %d free)" % Net.discovery_port)
	Net.discovery_port = discovery_port_was


func _test_map_choice() -> void:
	await _test_title_ui()
	Settings.map_type = "coast"
	Settings.map_seed = 5150
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await frames(3)
	check(game.map.map_type == "coast" and game.map.seed_value == 5150, "the menu's map type and seed are used (coast, 5150)")
	game.hud.open_settings()
	check("Coast" in game.hud.settings.map_label.text and "5150" in game.hud.settings.map_label.text, "the settings dialog shows the map type and seed")
	game.hud.close_settings()
	check(Settings.parse_seed("") == 0 and Settings.parse_seed("123") == 123 and Settings.parse_seed("hello") != 0, "seeds: empty = random, digits, or any text")
	var picked := Settings.resolve_map_type("random", 3)
	check(
			picked in MapTypeData.random_keys() and Settings.resolve_map_type("desert", 3) == "desert",
			"Random picks one of the map types"
	)
	Settings.map_type = "temperate"
	Settings.map_seed = 0
	game.queue_free()
	await frames(3)


## Tweens running now; a killed one stays listed until the tree drops it, but is no longer valid.
func _live_tweens() -> int:
	return get_tree().get_processed_tweens().filter(func(t: Tween) -> bool: return t.is_valid()).size()


## A stand-in map object for the wood grid check: solid or not, as set.
class _ObjectStub:
	extends Building

	var solid := true

	func is_solid() -> bool:
		return solid
