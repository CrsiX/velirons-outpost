extends "res://tests/bot_base.gd"
## Headless test of saving and loading (docs/save-design.md): a game with
## every kind of state saved and loaded again gives the same save; the loaded
## game runs on (a wave, the autosave after it); a loaded game's difficulty
## doesn't outlive it; saving only between waves,
## never in the tutorial; the files (header-only list, refusals, delete,
## autosaves kept for the newest games only); Continue's pick; the game log
## file, complete at any moment and continued by a loaded game; two villages
## (a caravan, a unit on its way, the hero supporting, a fallen village).
## Saves go to a folder of their own (SaveGame.dir_override). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/save_bot.tscn
## Exits 0 when every check passes.

const DIR := "user://save_bot"
const GONE_DIR := DIR + "/gone"
const SUMMON_SCRIPT := preload("res://scripts/units/summon.gd")


func _run() -> void:
	check(DirAccess.get_files_at("user://").is_empty() and DirAccess.get_directories_at("user://").is_empty(),
			"a bot starts on an empty user:// (%s)" % OS.get_user_data_dir())
	check(Settings.player_name == "" and Settings.ui_scale == 1.0 and not Settings.map_layers.values().has(false),
			"and on the default device settings")
	SaveGame.dir_override = DIR
	_clear_dir()
	await _single()
	await _difficulty()
	await _files()
	await _tutorial()
	await _villages()
	_clear_dir()
	SaveGame.dir_override = ""
	finish()


func _clear_dir() -> void:
	for d: String in [GONE_DIR, DIR]:  # (a crashed run's _continue_gone folder too)
		if DirAccess.dir_exists_absolute(d):
			for f in DirAccess.get_files_at(d):
				DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(GONE_DIR)


func _new_game(villages: int = 1, seed_value: int = 7) -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = seed_value
	game.test_villages = villages
	add_child(game)
	await frames(3)


## The game saved in `body` (Settings.pending_save), built paused so nothing moves before it's looked at.
func _load_game(body: Dictionary) -> void:
	Settings.pending_save = body
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	get_tree().paused = true
	await frames(3)


func _end_game() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	game.queue_free()
	await frames(3)


## Differences between two saves' bodies ("path: a != b"), at most `limit`.
func _diff(a: Variant, b: Variant, path: String, out: Array[String], limit: int = 12) -> void:
	if out.size() >= limit:
		return
	if a is Dictionary and b is Dictionary:
		var keys := {}
		for k in (a as Dictionary).keys() + (b as Dictionary).keys():
			keys[k] = true
		for k in keys:
			if not a.has(k) or not b.has(k):
				out.append("%s/%s: only in %s" % [path, str(k), "the first" if a.has(k) else "the second"])
			else:
				_diff(a[k], b[k], "%s/%s" % [path, str(k)], out, limit)
		return
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			out.append("%s: %d entries != %d" % [path, (a as Array).size(), (b as Array).size()])
			return
		for i in (a as Array).size():
			_diff(a[i], b[i], "%s[%d]" % [path, i], out, limit)
		return
	if (a is float or a is int) and (b is float or b is int):
		if absf(float(a) - float(b)) > 0.001:
			out.append("%s: %s != %s" % [path, str(a), str(b)])
		return
	if a is Vector2 and b is Vector2:
		if (a as Vector2).distance_to(b) > 0.001:
			out.append("%s: %s != %s" % [path, str(a), str(b)])
		return
	if typeof(a) != typeof(b) or a != b:
		out.append("%s: %s != %s" % [path, str(a).left(60), str(b).left(60)])


## The body without what a load makes anew (the id counter: walking units get new bodies).
func _comparable(body: Dictionary) -> Dictionary:
	var d := body.duplicate(true)
	(d["game"] as Dictionary).erase("next_nid")
	return d


func _same_body(a: Dictionary, b: Dictionary, what: String) -> void:
	var out: Array[String] = []
	_diff(_comparable(a), _comparable(b), "", out)
	check(out.is_empty(), "%s: saving the loaded game gives the same save%s" % [what, "" if out.is_empty() else " (" + "; ".join(out) + ")"])


# --- single player -----------------------------------------------------------------------

func _wall_towers(v: Village) -> Array[Tower]:
	var out: Array[Tower] = []
	for b in v.buildings():
		if b.kind == "wall_tower":
			out.append(b)
	return out


func _place_done(kind: String, near: Vector2i) -> Building:
	var t := find_spot(kind, near)
	var b := game.construction.place(kind, t)
	if b:
		game.construction.complete(b)
	return b


## A tree with a free tile next to it that can be walked to from the village.
func _reachable_tree(t: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if game.world.pathing.is_walkable(t + d) and not game.world.pathing.find_path(game.player_village.center, t + d).is_empty():
			return true
	return false


func _single() -> void:
	print("-- single player: everything saved and loaded")
	await _new_game()
	var v := game.player_village
	var w := game.world
	game.waves.hold = true
	for res in Economy.RESOURCES:
		v.economy.add(res, 5000)
	check(game.game_id != "" and game.save_error() == "", "a new game has an id and can be saved before wave 1")
	var c := v.center
	# Buildings: finished, a site, an upgrade, a tear-down, barracks, a ruined hut rebuilt.
	var tower := _place_done("watchtower", c + Vector2i(5, 0))
	var site := game.construction.place("watchtower", find_spot("watchtower", c + Vector2i(-5, 3)))
	site.progress = site.build_time * 0.4
	game.construction.order_upgrade(tower)
	tower.upgrade_progress = tower.upgrade_time * 0.25
	var barracks := _place_done("barracks", c + Vector2i(0, 6))
	game.construction.order_upgrade(barracks)
	game.construction.complete(barracks)
	var stone := _place_done("lightstone", c + Vector2i(6, 6))
	game.construction.order_tear_down(stone)
	stone.teardown_progress = 1.0
	var empty_hut: Hut = null
	for h in v.huts():
		if (h as Hut).resident == null and (h as Hut).is_intact():
			empty_hut = h
	empty_hut.destroy("a test")
	game.construction.order_rebuild(empty_hut)
	for b in v.buildings():
		if b is Farm:
			(b as Farm).stored = 7.5
	# Units: on a tower, on a bench, in the reserve, downed, specialised, a summoner with an elemental, training.
	var walls := _wall_towers(v)
	var archer := v.army.recruit("archer")
	v.army.station(archer, walls[0])
	v.army._on_arrived(archer.walker)
	archer.level = 4
	archer.hp = 20.0
	var bearer := v.army.recruit("shield_bearer")
	v.army.station(bearer, barracks)
	v.army._on_arrived(bearer.walker)
	var spare := v.army.recruit("archer")
	spare.level = 2
	v.army.upgrade(spare, "crossbowman")
	var downed := v.army.recruit("archer")
	v.army.down(downed)
	var marching := v.army.recruit("archer")
	v.army.station(marching, tower)
	game.unlock("summoner")
	var summoner := v.army.recruit("summoner")
	v.army.station(summoner, walls[1])
	v.army._on_arrived(summoner.walker)
	var el: Summon = SUMMON_SCRIPT.new()
	el.village = v
	el.setup(game, walls[1].tile, walls[1].work_tile(), 30.0, 5.0, "earth")
	el.uid = game.next_id("elemental")
	el.nid = game.register(el)
	w.objects.add_child(el)
	(summoner.behavior as SummonerBehavior).summons.append(el)
	el.hp = 17.0
	# The hero: level 2, out in the field carrying loot.
	var h := game.hero
	h.xp = 400
	h.level_up()
	h.xp = 33
	h.hp = h.max_hp() - 5.0
	h.set_mode(Hero.Mode.EXPLORE)
	h.set_grid_pos(Vector2(c + Vector2i(4, 4)))
	h._set_home(false)
	var ex := h.jobs[Hero.Mode.EXPLORE] as HeroExploreJob
	ex.carrying = {"gold": 30}
	ex.carrying_from = "chest"
	ex.task = HeroExploreJob.Task.CARRYING
	h.head_home()
	# A gatherer out with corpses, the world: corpses, a hurt camp guard, trees, fog, a relic.
	var gath := v.population.recruit("gatherer") as Gatherer
	gath.job.carried.assign(["goblin", "orc"])
	gath.job.carried_gold = 3
	gath.set_grid_pos(Vector2(c + Vector2i(3, -4)))
	gath._set_home(false)
	game.corpses.spawn("orc", 0, Vector2(tower.work_tile()))
	var guard: Enemy = null
	for o in w.map_objects:
		if o is MonsterCamp and not (o as MonsterCamp).alive().is_empty():
			guard = (o as MonsterCamp).alive()[0]
			guard.hp -= 3.0
			break
	var trees: Array[Vector2i] = []
	for t: Vector2i in game.map.props:
		if w.is_tree(t) and Vector2(t).distance_to(Vector2(c)) < 14.0 and trees.size() < 2 and _reachable_tree(t):
			trees.append(t)
	w.remove_tree(trees[0])
	w.chop_tree(trees[1], 2.5)
	game.fog.reveal(Vector2(c + Vector2i(12, 0)), 4.0, v.id)
	v.relics.append(String(RelicData.ids()[0]))
	await frames(10)
	# Right before saving (no frame in between): a forester at his tree, a builder out in the field.
	var forester: Forester = null
	var builder: Builder = null
	for civ in v.population.civilians:
		if civ is Forester:
			forester = civ
		elif civ is Builder:
			builder = civ
	forester._release_tree()
	forester.tree = trees[1]
	w.claim_tree(trees[1], forester)
	forester.carrying = 0
	forester.state = Forester.State.CHOPPING
	forester.set_grid_pos(Vector2(forester._stand_tile()))
	forester._set_home(false)
	builder.job.release()
	builder.job.state = BuildJob.State.RESTING
	builder.set_grid_pos(Vector2(barracks.work_tile()))
	builder._set_home(false)
	# Recovering (docs/village-design.md): a farmer at home, an explorer still out on the way home.
	var farmer: Farmer = null
	var scout: Explorer = null
	for civ in v.population.civilians:
		if civ is Farmer:
			farmer = civ
		elif civ is Explorer:
			scout = civ
	farmer.hp = 4.0
	farmer.recovering = true
	scout.hp = 5.0
	scout.recovering = true
	scout.set_grid_pos(Vector2(c + Vector2i(3, -4)))
	scout._set_home(false)
	# A wrathwood out wandering, hurt, after the forester (docs/enemies-design.md §10.10).
	var lt_tile := Vector2i(-1, -1)
	for t: Vector2i in game.map.props:
		if w.is_tree(t) and not trees.has(t) and Vector2(t).distance_to(Vector2(c)) < 16.0:
			lt_tile = t
			break
	game.wrathwoods.felled[v.id] = 4
	game.wrathwoods.calm_until[v.id] = 2
	var living := game.wrathwoods.wake(lt_tile, v, forester)
	var lb := living.behavior as WrathwoodBehavior
	lb.state = WrathwoodBehavior.State.WANDER
	lb.wander_left = 7.5
	living.fx.erase(Enemy.FX_WAKE)
	living.hp = living.max_hp * 0.6
	living.set_grid_pos(Vector2(lt_tile) + Vector2(0.4, 0.2))
	# A war cry on each kind of holder (docs/military-design.md §3a).
	var cry_ends := game.clock + 500.0
	var holders: Array[Haste] = [archer.cry, el.cry, h.cry]
	for i in holders.size():
		holders[i].refresh(game.clock, 0.25 * (i + 1), 500.0)
	get_tree().paused = true
	var err := game.save_named("Bot game")
	check(err == "", "Save: written (%s)" % err)
	var path := SaveGame.path_for("Bot game")
	var r := SaveGame.read(path)
	check(r["error"] == "" and r["header"]["name"] == "Bot game" and not r["header"]["auto"] and int(r["header"]["wave"]) == 0,
		"the file reads back, its header names it (%s)" % r["error"])
	check(not FileAccess.file_exists(path + ".tmp"), "no temporary file is left behind")
	var listed := SaveGame.list(false)
	check(listed.size() == 1 and listed[0]["path"] == path and not listed[0].has("body"), "the list has it (headers only)")
	check(SaveGame.list(true).is_empty(), "a single-player save isn't a co-op save")
	check(SaveGame.newest_single() == path, "Continue would load it")
	var body: Dictionary = r["body"]
	var gold := v.economy.amount("gold")
	var id := game.game_id
	var site_progress := site.progress
	var ids := {"site": site.nid, "tower": tower.nid, "barracks": barracks.nid, "archer": archer.nid, "wall0": walls[0].nid,
		"marching": marching.nid, "spare": spare.nid, "downed": downed.nid, "summoner": summoner.nid, "gath": gath.nid, "guard": guard.nid,
		"forester": forester.nid, "builder": builder.nid, "living": living.nid, "farmer": farmer.nid, "scout": scout.nid}
	var living_hp := living.hp
	var guard_hp := guard.hp
	var stats_time := game.stats.time
	var nid_before := game._next_nid
	# Read while the game still holds the file open: what a crash now would leave.
	game.log_all(EventLog.Level.DEBUG, "the last line before a crash")
	var log_path := game.game_log.path
	var log_before := FileAccess.get_file_as_string(log_path)
	check(log_before.begins_with("Game version: ") and log_before.ends_with("the last line before a crash\n"),
			"every line is in the game log file at once")
	await _end_game()

	await _load_game(body)
	v = game.player_village
	w = game.world
	check(game.loaded and game.game_id == id, "the loaded game keeps the game's id")
	var log_after := FileAccess.get_file_as_string(log_path)
	check(game.game_log.path == log_path and log_after.begins_with(log_before)
			and log_after.trim_prefix(log_before).contains("Game resumed"), "and goes on in its game log file")
	_same_body(body, SaveGame.capture(game), "single player")
	check(village_lists_right(), "the village lists its restored buildings")
	check(game._next_nid >= nid_before, "new ids don't clash with saved ones")
	check(absf(v.economy.amount("gold") - gold) < 0.01, "the gold is back (%d)" % int(v.economy.amount("gold")))
	var site2 := game.entity(ids["site"]) as Building
	check(site2 != null and not site2.complete and absf(site2.progress - site_progress) < 0.01 and v.construction.queue.has(site2), "the site is there, as far along, in the build queue")
	var tower2 := game.entity(ids["tower"]) as Tower
	check(tower2 != null and tower2.upgrading and tower2.level == 1 and v.construction.queue.has(tower2), "the ordered tower upgrade waits for a builder")
	var barracks2 := game.entity(ids["barracks"]) as Barracks
	check(barracks2 != null and barracks2.level == 2 and barracks2.slots[0] != null and barracks2.slots[0].kind == "shield_bearer", "the barracks: level 2, the shield bearer on its bench")
	var archer2 := game.entity(ids["archer"]) as MilitaryUnit
	check(body["villages"][0]["hero"]["cry"] == [0.75, cry_ends], "a save holds a war cry as its strength and its end")
	check(archer2 != null and archer2.state == MilitaryUnit.State.STATIONED and archer2.level == 4 and absf(archer2.hp - 20.0) < 0.01
		and archer2.post == game.entity(ids["wall0"]) and archer2.post.garrison == archer2, "the archer is on its wall tower, level 5, hurt")
	var march2 := game.entity(ids["marching"]) as MilitaryUnit
	check(march2 != null and march2.state == MilitaryUnit.State.MARCHING and is_instance_valid(march2.walker) and tower2.incoming == march2, "the marching archer walks on to its tower")
	check((game.entity(ids["spare"]) as MilitaryUnit).kind == "crossbowman", "the specialised unit is a crossbowman")
	var down2 := game.entity(ids["downed"]) as MilitaryUnit
	check(down2.state == MilitaryUnit.State.DOWNED and down2.revive_left > 0.0, "the downed unit waits to revive")
	var summ2 := game.entity(ids["summoner"]) as MilitaryUnit
	var summons: Array = (summ2.behavior as SummonerBehavior).summons
	# (idle, it heals its SummonData.regen per second from the load on)
	check(summons.size() == 1 and (summons[0] as Summon).hp >= 16.99 and (summons[0] as Summon).hp < 20.0, "the summoner's elemental is back, as hurt as it was")
	h = game.hero
	holders = [archer2.cry, (summons[0] as Summon).cry, h.cry]
	for i in holders.size():
		check(holders[i].bonus == 0.25 * (i + 1) and holders[i].until == cry_ends, "war cry %d of 3 is back" % (i + 1))
	check(h.level == 1 and h.xp == 33 and not h.at_home and (h.jobs[Hero.Mode.EXPLORE] as HeroExploreJob).task == HeroExploreJob.Task.CARRYING and not h.path.is_empty(),
		"the hero: level 2, her XP, out in the field carrying her loot home (%d, %d, %s, %d)" % [h.level, h.xp, h.at_home, (h.jobs[Hero.Mode.EXPLORE] as HeroExploreJob).task])
	var gath2 := game.entity(ids["gath"]) as Gatherer
	check(gath2 != null and gath2.job.carried.size() == 2 and not gath2.evading and gath2.job.state == GatherJob.State.TO_CORPSE
		and gath2.job.target == game.corpses.corpses[0] and gath2.hut != null and gath2.hut.resident == gath2,
		"the gatherer goes on from where he was: room for more, so to the corpse, with his load (state %d)" % gath2.job.state)
	var for2 := game.entity(ids["forester"]) as Forester
	check(for2 != null and for2.tree == trees[1] and for2.state == Forester.State.TO_TREE and not for2.evading and for2.camp != null,
		"the forester at his tree goes on with that tree (state %d), not home first" % for2.state)
	var bui2 := game.entity(ids["builder"]) as Builder
	check(bui2 != null and bui2.job.state == BuildJob.State.TO_SITE and bui2.job.site != null and bui2.job.site.builder_crew.has(bui2.get_instance_id()) and not bui2.evading,
		"the builder out in the field walks from there to a site (state %d)" % bui2.job.state)
	check(game.corpses.corpses.size() == 1 and game.corpses.corpses[0].kind == "orc", "the corpse lies there")
	var farmer2 := game.entity(ids["farmer"]) as Farmer
	check(farmer2 != null and farmer2.recovering and farmer2.at_home and absf(farmer2.hp - 4.0) < 0.01, "the farmer recovering at home still recovers there")
	var scout2 := game.entity(ids["scout"]) as Explorer
	check(scout2 != null and scout2.recovering and not scout2.at_home and scout2.evading and scout2.status_text() == "going home to recover" and scout2.job.state == ExploreJob.State.RESTING,
		"the explorer recovering out in the field walks home, not on exploring (%s)" % (scout2.status_text() if scout2 else "gone"))
	var living2 := game.entity(ids["living"]) as Enemy
	var lb2 := living2.behavior as WrathwoodBehavior if living2 else null
	check(living2 != null and lb2 != null and absf(living2.hp - living_hp) < 0.01 and lb2.state == WrathwoodBehavior.State.WANDER and is_equal_approx(lb2.wander_left, 7.5)
		and lb2.home == lt_tile and living2.grid_pos.distance_to(Vector2(lt_tile) + Vector2(0.4, 0.2)) < 0.001 and lb2.forester == for2 and lb2.camp == for2.camp,
		"the wrathwood is back: where it was, as hurt, wandering, its home and its forester and camp")
	check(game.wrathwoods.felled[v.id] == 4 and game.wrathwoods.calm_until[v.id] == 2 and not w.is_tree(lt_tile), "what the forest remembers is kept")
	var guard2 := game.entity(ids["guard"]) as Enemy
	check(guard2 != null and absf(guard2.hp - guard_hp) < 0.01 and guard2.behavior is CampBehavior, "the hurt camp guard is still hurt")
	check(not w.is_tree(trees[0]) and absf(w.tree_progress(trees[1]) - 2.5 / w.tree_chop_time(trees[1])) < 0.01, "the felled tree is gone, the chopped one as far chopped")
	check(game.fog.is_explored_by(v.id, c + Vector2i(12, 0)), "the explored land is explored")
	check(v.relics.size() == 1, "the relic is kept")
	check(absf(game.stats.time - stats_time) < 0.01 and game.stats.enabled, "the statistics go on from where they were")
	var lines: Array = v.events.entries.map(func(e: Dictionary) -> String: return str(e["text"]))
	check(lines.any(func(l: String) -> bool: return l.begins_with("Game loaded: wave 0")) and lines.size() <= 3,
		"the log says it was loaded, and nothing of the restore (%s)" % str(lines))
	var cam_off: float = game.camera.position.distance_to(Iso.tile_to_world(v.center))
	check(cam_off < 1.0, "the view starts on the village")

	# It runs on: a wave comes and goes, then the autosave.
	get_tree().paused = false
	Engine.time_scale = 4.0
	game.waves.hold = false
	game.waves.call_next(v)
	await frames(2)
	check(game.save_block() == Game.SaveBlock.WAVE and game.save_error() != "", "during a wave it can't be saved")
	game.hud.settings.refresh()
	check(game.hud.settings.save_button.disabled and game.hud.settings.save_button.text == "Save... (between waves)", "the settings' Save is greyed out and says when it can")
	check(
			await wait_until(func() -> bool:
				return (
						not get_tree().get_nodes_in_group(Groups.ENEMIES).filter(
								func(e: Enemy) -> bool: return not (e.behavior is CampBehavior)).is_empty()
						or not game.waves.in_progress()
				), 20.0),
			"the wave comes")
	for k in 40:
		for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
			if not ((e as Enemy).behavior is CampBehavior):
				kill(e)
		await frames(5)
		if not game.waves.in_progress():
			break
	await frames(5)
	var auto := SaveGame.auto_path(game.game_id)
	check(not game.waves.in_progress() and FileAccess.file_exists(auto), "after the wave the game saved itself (%s)" % auto.get_file())
	game.hud.settings.refresh()
	check(game.save_block() == Game.SaveBlock.NONE and not game.hud.settings.save_button.disabled and game.hud.settings.save_button.text == "Save...", "between waves the settings' Save is plain and can be pressed")
	var ar := SaveGame.read(auto)
	check(ar["error"] == "" and ar["header"]["auto"] and int(ar["header"]["wave"]) == 1, "the autosave: wave 1, marked as an autosave")
	check(SaveGame.newest_single() == auto and SaveGame.newest_of(game.game_id) == auto, "Continue (and Load last save) now take the autosave, the newest")
	check(await wait_until(when_gone(site2, func(x: Object) -> bool: return x.complete), 120.0), "a builder finishes the saved site")
	await _end_game()


# --- difficulty ---------------------------------------------------------------------------

## A loaded game plays on the save's difficulty but leaves the player's own
## choice as it was once it is gone; a saved value out of range is clamped.
func _difficulty() -> void:
	print("-- difficulty: the save's, then the player's again")
	var mine := Settings.difficulty
	Settings.difficulty = Settings.Difficulty.HARD
	await _new_game()
	var body := SaveGame.capture(game)
	await _end_game()
	Settings.difficulty = Settings.Difficulty.EASY
	await _load_game(body)
	check(
			game.difficulty == Settings.Difficulty.HARD and Settings.difficulty == game.difficulty,
			"a Hard save loads on Hard (%s, %s)" % [Settings.NAMES[game.difficulty], Settings.difficulty_name()],
	)
	await _end_game()
	check(Settings.difficulty == Settings.Difficulty.EASY, "once the loaded game is gone, the player's Easy is back (%s)" % Settings.difficulty_name())
	body["game"]["difficulty"] = 99
	await _load_game(body)
	check(Settings.difficulty == Settings.Difficulty.HARD, "a saved difficulty out of range is clamped (%d)" % Settings.difficulty)
	await _end_game()
	Settings.difficulty = mine


# --- files ---------------------------------------------------------------------------

func _files() -> void:
	print("-- files")
	var good := SaveGame.newest_single()
	var raw := FileAccess.get_file_as_bytes(good)
	var bad_magic := DIR.path_join("bad1.vsave")
	var f := FileAccess.open(bad_magic, FileAccess.WRITE)
	f.store_buffer("NOPE and more bytes here".to_ascii_buffer())
	f.close()
	check(SaveGame.read(bad_magic)["error"] == "Not a save file", "a file that isn't a save is refused")
	var other := raw.duplicate()
	other.encode_u32(4, SaveGame.FORMAT + 1)
	f = FileAccess.open(DIR.path_join("bad2.vsave"), FileAccess.WRITE)
	f.store_buffer(other)
	f.close()
	check(SaveGame.read(DIR.path_join("bad2.vsave"))["error"] == "Made with another version of the game", "another format version is refused")
	var r := SaveGame.read(good)
	var body: Dictionary = r["body"]
	(body["units"] as Array).append({"k": "dragon_rider", "v": 0})
	check(SaveGame.check(body) == "Made with another version of the game", "a kind this version doesn't know is refused")
	_gone_ids(SaveGame.read(good)["body"])
	var errs := SaveGame.list(false).filter(func(e: Dictionary) -> bool: return e["error"] != "")
	check(errs.size() == 2, "the list shows the broken files too (with why)")
	SaveGame.delete(bad_magic)
	SaveGame.delete(DIR.path_join("bad2.vsave"))
	check(SaveGame.list(false).all(func(e: Dictionary) -> bool: return e["error"] == ""), "Delete removes them")
	_broken_lengths(raw)
	# A newer co-op save doesn't change what Continue loads.
	var h: Dictionary = (r["header"] as Dictionary).duplicate()
	h["coop"] = true
	h["villages"] = [{"name": "A", "color": "ffffff"}, {"name": "B", "color": "000000"}]
	h["saved_at"] = int(h["saved_at"]) + 100
	SaveGame.write(DIR.path_join("coop.vsave"), h, r["body"])
	check(SaveGame.newest_single() == good and SaveGame.list(true).size() == 1, "Continue ignores a newer co-op save; the lobby lists it")
	SaveGame.delete(DIR.path_join("coop.vsave"))
	_cut_off_write(good)
	# Autosaves: only the newest games' are kept.
	for i in 7:
		var ah: Dictionary = (r["header"] as Dictionary).duplicate()
		ah["auto"] = true
		ah["saved_at"] = 1000 + i
		SaveGame.write(SaveGame.auto_path("old%d" % i), ah, r["body"])
	SaveGame._prune_autosaves()
	var autos := SaveGame.list(false).filter(func(e: Dictionary) -> bool: return str(e["path"]).get_file().begins_with(SaveGame.AUTO_PREFIX))
	check(autos.size() == Config.SAVE_KEEP_AUTOSAVES and not FileAccess.file_exists(SaveGame.auto_path("old0")) and FileAccess.file_exists(good),
		"autosaves are kept for the newest %d games only" % Config.SAVE_KEEP_AUTOSAVES)
	check(SaveGame.path_for("Auto-1").get_file() != SaveGame.auto_path("1").get_file() and SaveGame.path_for("My / Game!").get_file() == "my-game.vsave",
		"save names make safe file names, never an autosave's")
	# The title screen's Continue.
	var title: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	await frames(2)
	check(title.continue_button.visible and title.continue_path == SaveGame.newest_single() and title.continue_label.text.begins_with("Wave"),
		"the Singleplayer page offers Continue, with what it is (%s)" % title.continue_label.text)
	check(not title.singleplayer_button.get_parent().get_children().any(func(n: Node) -> bool: return n is Button and (n as Button).text == "Continue"),
		"the main page has no Continue")
	# The save list's map: only the land the save had explored (its fog), nothing else.
	title.save_list.choose(false, func(_p: String) -> void: pass)
	await frames(2)
	var shown := SaveGame.read(title.save_list.selected_path())
	var fog: PackedByteArray = shown["body"]["fog"][0]
	var m := SaveGame.saved_map(shown["body"])
	var img: Image = title.save_list.preview._tex.get_image()
	var hidden := 0
	var leaked := 0
	for i in fog.size():
		var black := _is_fog(img.get_pixel(i % m.size, i / m.size))
		if fog[i] == 0:
			hidden += 1
			leaked += 0 if black else 1
		elif black:
			leaked += 1
	check(hidden > 0 and leaked == 0, "the save list's map shows only the explored land (%d tiles hidden, %d wrong)" % [hidden, leaked])
	var objs := m.objects.filter(func(o: Dictionary) -> bool: return fog[m.index(o["position"])] == 0)
	check(not objs.is_empty() and objs.all(func(o: Dictionary) -> bool: return _is_fog(img.get_pixelv(o["position"]))), "and no object hidden in the fog is marked (%d of them)" % objs.size())
	title.save_list.close()
	# A save chosen closes the list like Cancel does (`closed`); a load that
	# fails says why in red, and the page shown again has the plain line back.
	var closes := [0]
	title.save_list.closed.connect(func() -> void: closes[0] += 1)
	var load_missing := func(_p: String) -> void:
		# A save gone meanwhile; the failed load (and the list's close) finds the real one again.
		title.continue_path = DIR.path_join("missing.vsave")
		title.continue_game()
	title.save_list.choose(false, load_missing)
	await frames(1)
	title.save_list.load_button.pressed.emit()
	check(closes[0] == 1 and not title.save_list.visible, "choosing a save closes the list (closed: %d)" % closes[0])
	check(title.continue_label.text.begins_with("Can't open the file\nWave") and title.continue_label.get_theme_color("font_color").is_equal_approx(UiTheme.BAD)
		and title.continue_path == good, "a load that fails says why in red, over the save Continue loads now (%s)" % title.continue_label.text)
	title.save_list.choose(false, func(_p: String) -> void: pass)
	await frames(1)
	title.save_list.close()
	check(title.continue_label.text.begins_with("Wave") and not title.continue_label.get_theme_color("font_color").is_equal_approx(UiTheme.BAD),
		"and back on the page, the Continue line is the save's again, not red (%s)" % title.continue_label.text)
	_continue_gone(title, r)
	title.queue_free()
	await frames(2)


## Continue's save deleted behind the title's back: the failed load names the
## save Continue loads now, and with none left Continue hides (Enter then
## starts a new game, as on a page without saves).
func _continue_gone(title: TitleScreen, r: Dictionary) -> void:
	SaveGame.dir_override = GONE_DIR
	DirAccess.make_dir_recursive_absolute(SaveGame.dir())
	var older := SaveGame.dir().path_join("older.vsave")
	var newer := SaveGame.dir().path_join("newer.vsave")
	SaveGame.write(older, r["header"], r["body"])
	var h: Dictionary = (r["header"] as Dictionary).duplicate()
	h["saved_at"] = int(h["saved_at"]) + 100
	h["wave"] = int(h.get("wave", 0)) + 1
	SaveGame.write(newer, h, r["body"])
	title.refresh_continue()
	var older_summary := SaveGame.summary(SaveGame.read(older)["header"])
	check(title.continue_path == newer and title.continue_label.text == SaveGame.summary(h), "Continue offers the newer save first")
	SaveGame.delete(newer)
	title.continue_game()
	check(title.continue_button.visible and title.continue_path == older
		and title.continue_label.text == "Can't open the file\n" + older_summary,
		"a Continue whose save is gone names the save it loads now (%s)" % title.continue_label.text)
	SaveGame.delete(older)
	title.continue_game()
	check(not title.continue_button.visible and title.continue_path == "" and title.continue_label.visible
		and title.continue_label.text == "Can't open the file" and title.play_button.theme_type_variation == &"TitleMenuPrimaryButton",
		"with no save left Continue hides and the page says why (%s)" % title.continue_label.text)
	DirAccess.remove_absolute(SaveGame.dir())
	SaveGame.dir_override = DIR
	title.refresh_continue()


## A write cut off between setting the old save aside and renaming the new one
## in (Windows' way): only the .bak and a stale .tmp are left. The save is still
## listed once, under its own name, and loads; writing it again Windows' way
## (with no save there, then over it) leaves only the save; Delete takes the
## side files too.
func _cut_off_write(good: String) -> void:
	var r := SaveGame.read(good)
	var cut := SaveGame.path_for("Cut off")
	var h: Dictionary = (r["header"] as Dictionary).duplicate()
	h["name"] = "Cut off"
	h["saved_at"] = int(h["saved_at"]) - 100
	SaveGame.write(cut, h, r["body"])
	DirAccess.rename_absolute(cut, cut + AtomicFile.BAK_SUFFIX)
	var f := FileAccess.open(cut + AtomicFile.TMP_SUFFIX, FileAccess.WRITE)
	f.store_buffer("half a save".to_ascii_buffer())
	f.close()
	var listed := SaveGame.list(false).filter(func(e: Dictionary) -> bool: return e["path"] == cut)
	var side := SaveGame.list(false).filter(func(e: Dictionary) -> bool: return str(e["path"]).get_extension() != SaveGame.EXT)
	check(listed.size() == 1 and listed[0]["error"] == "" and side.is_empty(), "a save left only as its .bak is listed once, as itself")
	check(SaveGame.read(cut)["error"] == "" and SaveGame.exists("Cut off"), "it loads, and its name counts as taken")
	var native := AtomicFile.rename_replaces
	AtomicFile.rename_replaces = false
	h["saved_at"] = int(h["saved_at"]) + 1
	var first := SaveGame.write(cut, h, r["body"])
	h["saved_at"] = int(h["saved_at"]) + 1
	var second := SaveGame.write(cut, h, r["body"])
	AtomicFile.rename_replaces = native
	var files := DirAccess.get_files_at(DIR)
	var leftovers := Array(files).filter(func(n: String) -> bool: return n.begins_with(cut.get_file()) and n != cut.get_file())
	check(first == "" and second == "" and leftovers.is_empty() and int(SaveGame.read(cut, false)["header"]["saved_at"]) == int(h["saved_at"]),
		"writing over it Windows' way (old save set aside, then replaced) leaves only the new save")
	DirAccess.copy_absolute(cut, cut + AtomicFile.BAK_SUFFIX)
	SaveGame.delete(cut)
	check(AtomicFile.on_disk(cut) == "" and not FileAccess.file_exists(cut + AtomicFile.BAK_SUFFIX), "Delete removes the save's .bak too")


## The lengths a save file gives (its header's, its body's unpacked) are read
## from the file: a header of 0 or past the file's end, or a body of 0 or above
## Config.SAVE_BODY_MAX, is refused as broken before anything that size is made
## (the memory peak doesn't grow by the cap). `good` is a real save.
func _broken_lengths(good: PackedByteArray) -> void:
	var body_at := 12 + good.decode_u32(8)
	check(good.decode_u32(body_at) <= Config.SAVE_BODY_MAX / 16, "a real save's body is far below the cap")
	var cases := [[8, 0xFFFFFFF0, "a header length past the file's end"], [8, 0, "a header length of 0"], [body_at, Config.SAVE_BODY_MAX + 1, "a body claimed just above the cap"],
		[body_at, 0xFFFFFFF0, "a body claimed at 4 GiB"], [body_at, 0, "a body claimed empty"]]
	var path := DIR.path_join("bad_length.vsave")
	var used := OS.get_static_memory_usage()
	var peak := OS.get_static_memory_peak_usage()
	check(peak - used < Config.SAVE_BODY_MAX, "the memory peak can still show a cap-sized buffer")
	for c: Array in cases:
		var bad := good.duplicate()
		bad.encode_u32(c[0], c[1])
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bad)
		f.close()
		check(SaveGame.read(path)["error"] == "Broken file", "%s is refused as broken" % c[2])
		SaveGame.delete(path)
	# The peak only moves past its old mark: it did if what was made reached the cap.
	var top := OS.get_static_memory_peak_usage()
	var grew := top - used if top > peak else 0
	check(grew < Config.SAVE_BODY_MAX, "nothing the size a broken file claims is made (%d bytes made at most)" % grew)


## Data ids change between versions without a new format: a save naming an
## advancement, relic, item, corpse or unlocked unit whose data is gone (also
## one worn or carried home) is refused like an unknown kind; a renamed
## advancement (Research.RENAMED) still loads. A body missing a part, or naming
## a village it hasn't, is broken.
func _gone_ids(saved: Dictionary) -> void:
	const GONE := "no_such_id"
	var cases := {
		"a researched advancement": func(b: Dictionary) -> void: b["villages"][0]["res"]["done"].append(GONE),
		"the advancement under research": func(b: Dictionary) -> void: b["villages"][0]["res"]["cur"] = GONE,
		"a locked advancement": func(b: Dictionary) -> void: b["villages"][0]["res"]["locked"].append(GONE),
		"a relic": func(b: Dictionary) -> void: b["villages"][0]["relics"].append(GONE),
		"an armoury item": func(b: Dictionary) -> void: b["villages"][0]["arm"].append(GONE),
		"a corpse the hero carries": func(b: Dictionary) -> void: b["villages"][0]["hero"]["gather"]["carried"].append(GONE),
		"a corpse a gatherer carries": func(b: Dictionary) -> void:
			for d: Dictionary in b["civilians"]:
				if d.has("job"):
					d["job"]["carried"].append(GONE),
		"a marketplace's item offer": func(b: Dictionary) -> void:
			b["buildings"].append({"k": "market", "mk": {"io": [GONE], "ro": [], "sl": []}}),
		"a marketplace's relic offer": func(b: Dictionary) -> void:
			b["buildings"].append({"k": "market", "mk": {"io": [], "ro": [GONE], "sl": []}}),
		"an item for sale": func(b: Dictionary) -> void:
			b["buildings"].append({"k": "market", "mk": {"io": [], "ro": [], "sl": [{"id": GONE}]}}),
		"a trade caravan's item": func(b: Dictionary) -> void: b["trade"].append({"it": GONE}),
		"an unlocked unit": func(b: Dictionary) -> void: b["game"]["unlocks"].append(GONE),
		"an item the hero wears": func(b: Dictionary) -> void: b["villages"][0]["hero"]["eq"][ItemData.Slot.WEAPON] = GONE,
		"an item the hero carries home": func(b: Dictionary) -> void: b["villages"][0]["hero"]["carry"] = {"gold": 5, "equipment": GONE},
		"a relic the hero carries home": func(b: Dictionary) -> void: b["villages"][0]["hero"]["carry"] = {"relic": GONE},
		"a relic the hero gathered": func(b: Dictionary) -> void: b["villages"][0]["hero"]["gather"]["loot"] = {"relic": GONE},
		"an item a gatherer carries": func(b: Dictionary) -> void:
			for d: Dictionary in b["civilians"]:
				if d.has("job"):
					d["job"]["loot"] = {"equipment": GONE},
		"salvage a gatherer carries": func(b: Dictionary) -> void:
			for d: Dictionary in b["civilians"]:
				if d.has("job"):
					d["job"]["loot"] = {"salvage": {"goods": {}, "market": 0, "merchants": false, "item": GONE, "price": 1}},
	}
	check(SaveGame.check(saved) == "", "the saved game itself passes the check")
	for what: String in cases:
		var b: Dictionary = saved.duplicate(true)
		(cases[what] as Callable).call(b)
		check(SaveGame.check(b) == "Made with another version of the game", "a save naming %s whose data is gone is refused" % what)
	var renamed: Dictionary = saved.duplicate(true)
	var old_id: String = Research.RENAMED.keys()[0]
	renamed["villages"][0]["res"]["done"].append(old_id)
	renamed["villages"][0]["res"]["cur"] = old_id
	check(SaveGame.check(renamed) == "", "a renamed advancement (%s) still loads" % old_id)
	# A body without a part it always holds is broken, not passed: a missing key
	# inside check() would end it with "" (loadable).
	for key: String in SaveGame.BODY_KEYS:
		var cut: Dictionary = saved.duplicate(true)
		cut.erase(key)
		check(SaveGame.check(cut) == "Broken file", "a body without \"%s\" is a broken file" % key)
	var no_unlocks: Dictionary = saved.duplicate(true)
	no_unlocks["game"].erase("unlocks")
	check(SaveGame.check(no_unlocks) == "Broken file", "a body without the game's unlocks is a broken file")
	var bad_map: Dictionary = saved.duplicate(true)
	bad_map["map"] = PackedByteArray([1, 2, 3, 4, 5])
	check(SaveGame.check(bad_map) == "Broken file", "a body whose map doesn't unpack is a broken file")
	for key: String in SaveGame.VILLAGE_KEYS:
		var cut: Dictionary = saved.duplicate(true)
		cut["villages"][0].erase(key)
		check(SaveGame.check(cut) == "Broken file", "a village without \"%s\" is a broken file" % key)
	for key: String in SaveGame.HERO_KEYS:
		var cut: Dictionary = saved.duplicate(true)
		cut["villages"][0]["hero"].erase(key)
		check(SaveGame.check(cut) == "Broken file", "a hero without \"%s\" is a broken file" % key)
	# A villager or unit restores into its village by number: one the body
	# hasn't is broken, not an index error halfway through the load.
	for part: String in ["civilians", "units"]:
		check(not (saved[part] as Array).is_empty(), "the saved game has %s to test with" % part)
		for vid: Variant in [-1, (saved["villages"] as Array).size(), "0"]:
			var off: Dictionary = saved.duplicate(true)
			off[part][0]["v"] = vid
			check(SaveGame.check(off) == "Broken file", "%s naming village %s of %d is a broken file" % [part, var_to_str(vid), (saved["villages"] as Array).size()])


## A preview pixel in the fog colour (8 bits per channel: not exact).
func _is_fog(c: Color) -> bool:
	return absf(c.r - MapPlan.FOG.r) < 0.01 and absf(c.g - MapPlan.FOG.g) < 0.01 and absf(c.b - MapPlan.FOG.b) < 0.01


func _tutorial() -> void:
	print("-- tutorial")
	game = load("res://scenes/main.tscn").instantiate()
	game.tutorial_mode = true
	add_child(game)
	await frames(3)
	check(game.save_error() != "", "the tutorial can't be saved")
	game.hud.open_settings()
	await frames(1)
	check(not game.hud.settings.save_button.visible and not game.hud.settings.load_button.visible, "its settings have no Save or Load")
	game.hud.close_settings()
	await _end_game()


# --- two villages ------------------------------------------------------------------------

func _posted_ids(v: Village) -> Array:
	return v.army.posted().map(func(u: MilitaryUnit) -> int: return u.nid)


func _villages() -> void:
	print("-- two villages")
	await _new_game(2, 11)
	game.waves.hold = true
	var a := game.villages[0]
	var b := game.villages[1]
	for res in Economy.RESOURCES:
		a.economy.add(res, 2000)
	var r := game.commands.submit(a, "send_caravan", {"target": 1, "gold": 100})
	check(r["ok"], "a caravan is on its way")
	var u := a.army.recruit("archer")
	a.army.send(u, b)
	var unit_nid := u.nid
	# Two units on one post, the one made first the last to join the army.
	var barracks := _place_done("barracks", a.center + Vector2i(0, 6))
	game.construction.order_upgrade(barracks)
	game.construction.complete(barracks)
	var early := b.army.recruit("shield_bearer")
	var late := a.army.recruit("shield_bearer")
	a.army.adopt(early)
	for bearer: MilitaryUnit in [early, late]:
		a.army.station(bearer, barracks)
		a.army._on_arrived(bearer.walker)
	var posted_ids := [early.nid, late.nid]
	check(_posted_ids(a) == posted_ids, "two units on one post are listed in the order they were made")
	game.commands.submit(a, "hero_mode", {"mode": Hero.Mode.SUPPORT})
	game.commands.submit(a, "hero_support", {"target": 1})
	for civ in b.population.civilians.duplicate():
		b.population.kill(civ, "in a test")
	await frames(20)
	check(b.fallen and not a.fallen and not game.game_over, "the second village has fallen, the first stands")
	get_tree().paused = true
	var body := SaveGame.capture(game)
	var hd := SaveGame.header(game, "Two", false)
	check(hd["coop"] and (hd["villages"] as Array).size() == 2, "a game of two villages is a co-op save")
	var seen := SaveGame.seen(body)
	var f0: PackedByteArray = body["fog"][0]
	var f1: PackedByteArray = body["fog"][1]
	var union_ok := true
	for i in seen.size():
		if seen[i] != maxi(f0[i], f1[i]):
			union_ok = false
	check(union_ok and seen.count(1) > f0.count(1) and seen.count(1) > f1.count(1) and seen.count(0) > 0,
		"its preview shows the land every village explored together (%d tiles, %d and %d alone)" % [seen.count(1), f0.count(1), f1.count(1)])
	await _end_game()
	await _load_game(body)
	check(game.villages.size() == 2 and game.villages[1].fallen, "both villages are back, the fallen one fallen")
	_same_body(body, SaveGame.capture(game), "two villages")
	check(_posted_ids(game.villages[0]) == posted_ids, "and in the same order after loading")
	var u2 := game.entity(unit_nid) as MilitaryUnit
	check(u2 != null and u2.state == MilitaryUnit.State.TRAVELLING and u2.travel_to == game.villages[1] and is_instance_valid(u2.walker), "the unit walks on to the other village")
	check(game.villages[0].hero.mode == Hero.Mode.SUPPORT and game.villages[0].hero.support_target == game.villages[1], "the hero still supports the other village")
	var caravans := game.world.objects.get_children().filter(func(n: Node) -> bool: return n is Caravan)
	check(caravans.size() == 1 and (caravans[0] as Caravan).to == game.villages[1] and (caravans[0] as Caravan).cargo.get("gold", 0) == 100, "the caravan goes on with its cargo")
	await _end_game()
