extends "res://tests/bot_base.gd"
## Headless test of the guided tutorial (docs/tutorial-design.md, part A): its
## setup (map, small village, waiting waves), every one of the 13 steps done
## with commands as a player would, the two tutorial waves, Play on / Skip
## leading to a normal game, the defeat button, a start given up and the title
## screen's Tutorial button. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/tutorial_bot.tscn
## Exits 0 when every check passes.

var tut: Tutorial


## Moves the camera so that tile `t` is at `screen` (as near as the camera's bounds let it).
func put_tile_at(t: Vector2i, screen: Vector2) -> Vector2:
	var cam: Camera2D = game.camera
	cam.focus(Iso.to_world(t))
	for i in 3:
		await frames(1)  # (the canvas transform follows the camera a frame later)
		cam.position += (cam.world_to_screen(Iso.to_world(t)) - screen) / cam.zoom.x
	await frames(2)
	return tut.highlight.tiles_screen_pos()


## The marked spot under the top bar or the open dock counts as out of view
## (only the edge arrow); with the dock folded, its part of the screen is map again.
func _out_of_view() -> void:
	var hud: Hud = game.hud
	var h: TutorialHighlight = tut.highlight
	var area := hud.map_rect()
	var side := hud.dock.panel.get_global_rect()
	check(is_equal_approx(area.position.y, hud.top_height()) and area.end.x <= side.position.x + 0.5, "the map area: below the top bar, left of the sidebar (%s)" % str(area))
	await put_tile_at(tut.tower_tile, get_viewport().get_visible_rect().get_center())
	check(h.tiles_in_view(), "the spot in the middle: in view")
	var at := await put_tile_at(tut.tower_tile, Vector2(side.get_center().x, area.get_center().y))
	if side.has_point(at):
		check(not h.tiles_in_view(), "under the open sidebar: out of view, only the edge arrow")
		hud.set_dock_open(false)
		await frames(3)
		check(hud.map_rect().end.x > side.position.x and h.tiles_in_view(), "the sidebar folded: the same spot is in view")
		hud.set_dock_open(true)
		await frames(3)
		hud.show_tab(Dock.Tab.BUILD)
	else:
		check(false, "the camera can put the spot under the sidebar (%s)" % str(at))
	at = await put_tile_at(tut.tower_tile, Vector2(area.get_center().x, hud.top_height() / 2.0))
	check(at.y > hud.top_height() or not h.tiles_in_view(), "under the top bar: out of view")
	game.camera.focus(Iso.to_world(tut.tower_tile))
	await frames(2)


## A negative length picks nothing and keeps the road picked before, and a
## spot that wasn't picked is never marked (its footprint would sit around tile (0, 0)).
func _unpicked_spots() -> void:
	var rs := RoadSpots.new(game)
	var ok := rs.pick_route(Config.TUTORIAL_SPAWN_DISTANCE, Config.TUTORIAL_SEED)
	var route: Array[Vector2i] = rs.route.duplicate()
	var spawn := rs.spawn_tile
	check(ok and not route.is_empty(), "a road picked (%d tiles)" % route.size())
	check(not rs.pick_route(-1, Config.TUTORIAL_SEED) and rs.route == route and rs.spawn_tile == spawn, "a negative length: no road picked, the one before kept")
	var picked: Array[Vector2i] = [tut.tower_tile, tut.farm_tile, tut.barracks_tile]
	tut.tower_tile = Vector2i(-1, -1)
	tut.farm_tile = Vector2i(-1, -1)
	tut.barracks_tile = Vector2i(-1, -1)
	for i in [1, 4, 9]:  # (the watchtower's, the farm's and the barracks' steps)
		var p: Dictionary = (tut.steps[i]["point"] as Callable).call()
		check((p.get("tiles", []) as Array).is_empty(), "step %d with no spot picked marks no tiles (%s)" % [i + 1, str(p.get("tiles"))])
	tut.tower_tile = picked[0]
	tut.farm_tile = picked[1]
	tut.barracks_tile = picked[2]


## A marked spot in the fog is explored when its mark appears, by the poll:
## asking the step what it points at changes nothing.
func _unexplored_spot() -> void:
	var dark := Vector2i(-1, -1)
	for i in game.map.size * game.map.size:
		var t := Vector2i(i % game.map.size, i / game.map.size)
		if not game.map.is_explored(t) and game.construction.placement_error("watchtower", t, true) == "":
			dark = t
			break
	var picked := tut.tower_tile
	tut.tower_tile = dark
	var p: Dictionary = (tut.steps[tut.step]["point"] as Callable).call()
	check(
			p["tiles"] == [dark] and not game.map.is_explored(dark),
			"a spot in the fog (%s): asking for it explores nothing" % dark,
	)
	await a_poll()
	check(tut.highlight.tiles == [dark] and game.map.is_explored(dark), "marked, it is explored")
	tut.tower_tile = picked
	await a_poll()


## A finished step's card stays for the pause in real seconds, at any game speed.
func _pause_in_real_time() -> void:
	var at := tut.step
	await require_until(func() -> bool: return tut.card.progress_label.text == "Well done!", 10.0)
	var real := 0.0
	while tut.step == at and real < 10.0:
		await frames(1)
		real += get_process_delta_time() / Engine.time_scale
	check(
			absf(real - Config.TUTORIAL_STEP_PAUSE) < 0.1,
			"the next card after %.2f real seconds at %dx" % [real, int(Engine.time_scale)],
	)


## The hero has the XP for her level however she loses it before she levels up.
func _xp_kept() -> void:
	var h := game.hero
	h.xp = 0.0
	(tut.steps[tut.step]["point"] as Callable).call()
	check(h.xp == 0.0, "asking the step what it points at gives her no XP")
	h.add_xp(1.0)
	check(h.xp >= h.level_up_cost(), "her XP spent: topped up again")
	h.take_damage(h.max_hp() * 100.0)
	check(h.dead and h.xp == 0.0, "struck down: her XP is lost")
	h.revive()
	check(h.xp >= h.level_up_cost(), "back again: topped up")


func _run() -> void:
	var diff := Settings.difficulty
	Settings.difficulty = Settings.Difficulty.HARD
	await _play_through()
	await _skip()
	await _defeat()
	await _given_up()
	await _title()
	check(Settings.difficulty == Settings.Difficulty.HARD, "the player's difficulty is back once the tutorial game is gone")
	Settings.difficulty = diff
	finish()


func _new_game() -> void:
	if is_instance_valid(game):
		game.queue_free()
		await frames(2)
	Settings.tutorial_next = true
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await frames(3)
	tut = game.tutorial


func at_step(i: int, timeout: float) -> bool:
	# The tutorial's poll and its pause between steps run in real time.
	var real := 2.0 * (Tutorial.POLL + Config.TUTORIAL_STEP_PAUSE)
	return await wait_until(
			func() -> bool: return tut.step == i and tut._next_in < 0.0,
			timeout + real * Engine.time_scale,
	)


## Waits until the tutorial has looked at its step again.
func a_poll() -> void:
	await wait((Tutorial.POLL + 0.05) * Engine.time_scale)


func steps_wait_text() -> String:
	return str(tut.steps[6]["wait_text"])


func cmd(type: String, args: Dictionary = {}) -> Dictionary:
	var r := game.command(type, args)
	if not r["ok"]:
		print("    (%s refused: %s)" % [type, r["error"]])
	return r


func _play_through() -> void:
	print("-- setup")
	await _new_game()
	var v := game.player_village
	check(tut != null and tut.active, "the tutorial runs (from Settings.tutorial_next)")
	check(not Settings.tutorial_next, "the request is used up")
	check(game.map.seed_value == 1337 and game.map.map_type == "highlands", "map: Highlands, seed 1337")
	check(
			game.difficulty == Settings.Difficulty.EASY and Settings.difficulty == game.difficulty,
			"difficulty: Easy",
	)
	var roles := v.population.civilians.map(func(c: Civilian) -> String: return c.role)
	roles.sort()
	check(roles == ["builder", "forester"], "only a builder and a forester (%s)" % str(roles))
	var kinds := v.buildings().filter(func(b: Building) -> bool: return not (b is Hut) and b.kind != "gate").map(func(b: Building) -> String: return b.kind)
	check(not kinds.has("farm") and kinds.has("camp"), "the forester's camp and no farm (%s)" % str(kinds))
	check(int(v.economy.amount("materials")) == Config.TUTORIAL_MATERIALS, "the tutorial's resources")
	check(game.hero.mode == Hero.Mode.REST, "the hero rests")
	check(game.waves.hold and not game.corpses.rot, "waves wait, corpses don't rot")
	check(tut.card.visible and tut.card.title_label.text == "Welcome!" and tut.card.progress_label.text == "Step 1 of 13", "card: step 1 of 13, the welcome")
	check(tut.card.go_button.is_visible_in_tree() and tut.card.go_button.text == "Let's go", "with a Let's go button")
	check(not game.hud.dock_open(), "the dock starts folded")
	var camp: Building = v.buildings().filter(func(b: Building) -> bool: return b.kind == "camp")[0]
	check(camp.tile == Config.TUTORIAL_CAMP_TILE and not game.construction._hidden(camp.tile), "the camp stands in plain view by the forest (%s)" % str(camp.tile))
	check(tut.skip_dialog.get_parent() == tut.highlight.get_parent() and tut.skip_dialog.get_index() > tut.highlight.get_index(), "the skip dialog goes over the highlight")
	for t in [tut.tower_tile, tut.farm_tile, tut.barracks_tile]:
		check(t != Vector2i(-1, -1), "a spot was picked: %s" % str(t))
	check(game.construction.placement_error("watchtower", tut.tower_tile) == "", "the watchtower spot can be built on now")
	check(game.construction.placement_error("farm", tut.farm_tile) == "", "the farm field can be built on now")
	check(game.construction.placement_error("barracks", tut.barracks_tile) == "", "the barracks spot can be built on now")
	check(tut.route.size() == Config.TUTORIAL_SPAWN_DISTANCE + 1 and tut.route.has(tut.spawn_tile), "the waves' road: %d tiles" % tut.route.size())
	_unpicked_spots()
	await wait(1.0)
	var hall := game.player_village.town_hall()
	check(game.hero.in_hall and hall.get_children().any(func(c: Node) -> bool: return c.name.begins_with("Snore")), "the resting hero snores in the town hall")
	tut.card.go_button.pressed.emit()
	check(tut.step == 1 and tut.card.title_label.text == "Build a watchtower" and not tut.card.go_button.visible, "Let's go: step 2")
	await wait(0.5)
	check(
			(
					not game.hud.dock_open()
					and tut.highlight.target == game.hud.control_for(ControlRef.new(ControlRef.Kind.DOCK_BUTTON))
			),
			"step 2 points at the folded dock's button first",
	)
	game.hud.dock.toggle_button.pressed.emit()
	await wait(0.5)
	check(game.hud.dock_open() and game.hud.dock.current_tab == Dock.Tab.BUILD, "opened, it shows the Build tab")
	var tower_entry := game.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"watchtower"))
	check(
			tut.highlight.target == tower_entry and tut.highlight.tiles == [tut.tower_tile],
			"then the Watchtower entry and the spot",
	)
	await _out_of_view()
	await _unexplored_spot()
	check(game.waves.countdown == Config.FIRST_WAVE_DELAY, "no countdown")
	Engine.time_scale = 8.0

	print("-- steps 2-3: the watchtower")
	game.begin_build("watchtower")
	await a_poll()
	check(tut.highlight.target == null, "placing: only the spot is marked")
	game._try_place(tut.tower_tile)
	check(game.mode == Game.Mode.NONE and game.build_kind == "", "placed: build mode ends by itself")
	await _pause_in_real_time()
	check(await at_step(2, 5.0), "step 3 once the site is placed")
	check(await at_step(3, 60.0), "step 4 once the tower is finished")
	var tower: Tower = tut._towers()[0]

	print("-- step 4: an archer")
	check(
			tut.highlight.target == game.hud.control_for(ControlRef.new(ControlRef.Kind.RECRUIT, &"archer")),
			"points at the archer entry (Army tab)",
	)
	check(game.hud.dock.current_tab == Dock.Tab.ARMY, "the Army tab opened")
	var u: MilitaryUnit = game.entity(int(cmd("recruit_unit", {"kind": "archer"})["id"]))
	cmd("station_unit", {"unit": u.nid, "post": tower.nid})
	await frames(20)
	check(
			(
					game.army.reserve().is_empty()
					and tut.highlight.target != game.hud.control_for(ControlRef.new(ControlRef.Kind.RESERVE))
			),
			"the reserve is empty: not outlined",
	)
	check(await at_step(4, 60.0), "step 5 once the archer is on the tower")

	print("-- step 5: a farm")
	check(
			(
					game.hud.dock.current_tab == Dock.Tab.BUILD
					and tut.highlight.target == game.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"farm"))
			),
			"points at the farm entry",
	)
	check(tut.highlight.tiles.size() == 9, "and marks the 3x3 field")
	cmd("place_building", {"kind": "farm", "tile": tut.farm_tile})
	await a_poll()
	check(
			tut.highlight.target == game.hud.control_for(ControlRef.new(ControlRef.Kind.VILLAGER, &"farmer")),
			"then at the farmer entry",
	)
	cmd("recruit_villager", {"role": "farmer"})
	check(await at_step(5, 90.0), "step 6 once the farm is worked")

	print("-- step 6: wave 1")
	check(tut.highlight.target == game.hud.control_for(ControlRef.new(ControlRef.Kind.CALL)), "points at Call now")
	var gold := int(v.economy.amount("gold"))
	Engine.time_scale = 1.0
	cmd("call_wave")
	check(int(v.economy.amount("gold")) > gold, "calling early pays")
	await wait(0.5)
	var queued := game.waves._queue.map(func(sp: Dictionary) -> String: return sp["kind"])
	check(game.waves.wave == 1 and game.waves.enemies_left() == 2, "wave 1: 2 enemies (%d)" % game.waves.enemies_left())
	check(queued.all(func(k: String) -> bool: return k == "goblin"), "goblins")
	check(game.waves._queue.all(func(sp: Dictionary) -> bool: return sp["spawn"] == tut.spawn_tile), "from the tutorial's road")
	await wait(2.0)
	check(tut.step == 5 and game.corpses.count() == 0, "step 6 done, but step 7 waits for the wave")
	check(tut.card.text_label.text == steps_wait_text(), "the card: here they come")
	Engine.time_scale = 8.0
	check(await wait_until(func() -> bool: return tut.step == 6, 120.0), "step 7 comes...")
	check(game.corpses.count() > 0, "...with the first corpse")

	print("-- step 7: a gatherer")
	cmd("recruit_villager", {"role": "gatherer"})
	check(await wait_until(func() -> bool: return not game.waves.in_progress(), 120.0), "wave 1 is over")
	check(game.player_village.intact_huts().size() == game.player_village.huts().size(), "no hut burnt: the archer won")
	check(not game.waves.can_call() and not cmd("call_wave")["ok"], "wave 2 can't be called")
	check(game.waves.countdown > 0.0, "a countdown is set...")
	var cd := game.waves.countdown
	await wait(2.0)
	check(game.waves.countdown == cd, "...but stands still")
	check(await at_step(7, 120.0), "step 8 once a corpse is home (%d delivered)" % v.corpses_delivered)

	print("-- step 8: the hero explores")
	check(
			tut.highlight.target == game.hud.control_for(ControlRef.new(ControlRef.Kind.HERO)),
			"points at the hero button",
	)
	game.hud.top_bar.hero_button.pressed.emit()
	await a_poll()
	check(
			tut.highlight.target == game.hud.control_for(ControlRef.hero_mode(Hero.Mode.EXPLORE)),
			"then at the Explore mode",
	)
	check(tut.card.position.x >= game.hud.corner_panel_rect().end.x, "the card moves beside the hero panel")
	# The villager list opens in that corner too; the material dialog in the middle.
	game.hud.top_bar.people_button.pressed.emit()
	await frames(2)
	check(game.hud.people_panel.visible and tut.card.position.x >= game.hud.people_panel.get_global_rect().end.x, "and beside the villager list")
	game.hud.top_bar.materials_button.pressed.emit()
	await frames(2)
	check(game.hud.trade_dialog.visible and not tut.card.get_global_rect().intersects(game.hud.trade_dialog.get_global_rect()), "and clear of the material dialog")
	game.hud.trade_dialog.close()
	await frames(2)
	check(is_equal_approx(tut.card.position.x, 10.0), "all closed: back in the corner")
	game.hud.top_bar.hero_button.pressed.emit()
	await frames(2)
	cmd("hero_mode", {"mode": Hero.Mode.EXPLORE})
	check(await at_step(8, 120.0), "step 9 once she has earned XP")

	print("-- step 9: a hero level")
	check(game.hero.xp >= game.hero.level_up_cost(), "she has the XP for it (%d)" % game.hero.xp)
	_xp_kept()
	cmd("hero_level_up")
	check(await at_step(9, 5.0), "step 10 at level 2")

	print("-- step 10: barracks")
	check(game.waves.wave == 1, "wave 2 waits for the barracks")
	# The picked spot taken (as in a real game): the nearest free one is marked instead.
	cmd("place_building", {"kind": "watchtower", "tile": tut.barracks_tile})
	var marked: Array = tut.steps[tut.step]["point"].call()["tiles"]
	var spot: Vector2i = marked[0] if not marked.is_empty() else tut.barracks_tile
	check(spot != tut.barracks_tile and game.construction.placement_error("barracks", spot, true) == "" and Vector2(spot).distance_to(Vector2(tut.barracks_tile)) <= 4.0, "the barracks spot is taken: a free one close by is marked %s (was %s)" % [spot, tut.barracks_tile])
	check(tut.steps[tut.step]["point"].call()["tiles"] == marked, "and it stays put")
	var corner := Vector2i(1, 1)  # (unexplored: nothing can go anywhere near)
	check(game.construction.placement_error("barracks", corner, true) != "" and tut._spot("barracks", corner) == corner, "with no free spot near: the picked one all the same (%s, %s)" % [game.construction.placement_error("barracks", corner, true), tut._spot("barracks", corner)])
	cmd("place_building", {"kind": "barracks", "tile": spot})
	check(await wait_until(func() -> bool: return tut._barracks().any(func(b: Barracks) -> bool: return b.complete), 90.0), "the barracks are built")
	var barracks: Barracks = tut._barracks()[0]
	var sb: MilitaryUnit = game.entity(int(cmd("recruit_unit", {"kind": "shield_bearer"})["id"]))
	cmd("station_unit", {"unit": sb.nid, "post": barracks.nid})
	# Counted as it starts: the step pause lasts several game seconds at this speed.
	var before := get_tree().get_nodes_in_group(Groups.ENEMIES).map(func(e: Enemy) -> int: return e.get_instance_id())
	check(await wait_until(func() -> bool: return game.waves.wave == 2, 60.0), "wave 2 starts once a shield bearer is on a bench")
	var w2 := {}
	for sp in game.waves._queue:
		w2[sp["kind"]] = w2.get(sp["kind"], 0) + 1
	for e: Enemy in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if e.get_instance_id() not in before:
			w2[e.kind] = w2.get(e.kind, 0) + 1
	check(game.waves.enemies_left() == 6, "with 6 enemies (%d)" % game.waves.enemies_left())
	check(w2.get(&"orc", 0) >= 1, "with an orc (%s)" % str(w2))
	check(await wait_until(func() -> bool: return tut.step == 10, 60.0), "and step 11")

	print("-- step 11: a unit level")
	check(await at_step(10, 5.0), "the card shows it")
	await frames(2)
	check(tut.highlight.units.has(u) and tut.highlight.tiles.is_empty() and tut.highlight.target == null, "the stationed units are outlined (on their figures, not the towers)")
	check(tut.highlight.units.all(func(x: MilitaryUnit) -> bool: return x.state == MilitaryUnit.State.STATIONED and x.post.unit_rect(x).has_area()), "only units shown on a post")
	check(not tut.highlight.unit_screen_rects().is_empty(), "their figures on screen")
	# Nobody on a post: a unit in the reserve, else the Army tab.
	var real_stationed := game.army.units.filter(func(x: MilitaryUnit) -> bool: return x.state == MilitaryUnit.State.STATIONED)
	for x in real_stationed:
		x.state = MilitaryUnit.State.RESERVE
	var p1: Dictionary = tut._promote_point()
	check(
			(p1["hud"][0] as ControlRef).kind == ControlRef.Kind.RESERVE and not p1.has("units"),
			"no manned post, a unit in the reserve: the reserve",
	)
	for x in real_stationed:
		x.state = MilitaryUnit.State.DOWNED
	var p2: Dictionary = tut._promote_point()
	check(
			game.hud.control_for(p2["hud"][0]) == game.hud.dock.tab_buttons[Dock.Tab.ARMY] and not p2.has("units"),
			"no unit to promote at all: the Army tab",
	)
	for x in real_stationed:
		x.state = MilitaryUnit.State.STATIONED
	check(cmd("upgrade_unit", {"unit": u.nid})["ok"], "the archer goes up a level")
	check(await at_step(11, 5.0), "step 12")

	print("-- step 12: a tower upgrade")
	check(cmd("upgrade_tower", {"building": tower.nid})["ok"], "the watchtower upgrade is ordered")
	check(await at_step(12, 120.0), "step 13 once it's finished (level %d)" % tower.level)

	print("-- step 13: the end")
	check(tut.card.end_row.visible and not tut.card.skip_button.visible, "the end card: Play on / Back to title")
	check(await wait_until(func() -> bool: return not game.waves.in_progress(), 180.0), "wave 2 is over")
	Engine.time_scale = 1.0
	check(game.waves.wave == 2 and not game.waves.can_call(), "wave 3 waits for the end card")
	tut.finish(true)
	await frames(2)
	check(not tut.active and not is_instance_valid(tut.card) and not is_instance_valid(tut.highlight), "Play on: the card is gone")
	check(not tut.is_processing(), "and the tutorial idles")
	check(not game.waves.hold and not game.waves.call_locked and game.corpses.rot and game.waves.scripted.is_empty(), "a normal game: waves and corpses as ever")
	cd = game.waves.countdown
	await wait(1.0)
	check(game.waves.countdown < cd, "the countdown runs")
	check(game.waves.can_call(), "wave 3 can be called")
	game.command("call_wave")
	await wait(0.2)
	check(game.waves.wave == 3 and game.waves.enemies_left() == Config.wave_size(3) or game.waves.enemies_left() > 2, "wave 3 is a normal wave (%d enemies)" % game.waves.enemies_left())


func _skip() -> void:
	print("-- skip")
	await _new_game()
	tut.card.skip_button.pressed.emit()
	check(tut.skip_dialog.visible, "Skip tutorial asks first")
	var back: Button = tut.skip_dialog.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Back to the tutorial")[0]
	back.pressed.emit()
	check(not tut.skip_dialog.visible and tut.active, "Back to the tutorial: it goes on")
	tut.open_skip_dialog()
	var on: Button = tut.skip_dialog.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Play on")[0]
	on.pressed.emit()
	await frames(2)
	check(not tut.active, "Play on: it's over")
	check(not game.waves.hold and game.waves.scripted.is_empty(), "no tutorial waves left")
	var cd := game.waves.countdown
	await wait(1.0)
	check(game.waves.countdown < cd, "the normal countdown runs")


func _defeat() -> void:
	print("-- defeat")
	await _new_game()
	game.game_over = true
	game.hud.show_game_over("Fallen", "test")
	check(game.hud.end_screen.main_button.text == "Try the tutorial again", "defeat offers the tutorial again")
	await frames(1)
	check(not tut.card.visible, "the card hides on defeat")
	game.hud.end_screen.visible = false
	game.game_over = false
	tut.finish(true)
	game.hud.show_game_over("Fallen", "test")
	check(game.hud.end_screen.main_button.text == "Try again", "after the tutorial: a plain Try again")
	game.queue_free()
	await frames(2)


## A start given up before the steps begin (no map after every try) leaves
## neither the tutorial nor its difficulty behind.
func _given_up() -> void:
	print("-- a start given up")
	var gave_up := [false]
	MapGenerator.fail_for_test = true
	Game.give_up_for_test = func() -> void: gave_up[0] = true
	Loading.begin(true)
	await _new_game()
	check(await wait_until(func() -> bool: return gave_up[0], 300.0), "with no map the start gives up")
	MapGenerator.fail_for_test = false
	Game.give_up_for_test = Callable()
	Loading.notice = ""
	Loading.cancel()
	check(not tut.active and Settings.difficulty == Settings.Difficulty.EASY, "the tutorial never began, its difficulty was set")
	game.queue_free()
	await frames(2)
	check(not is_instance_valid(tut), "the tutorial goes with its game")
	check(Settings.difficulty == Settings.Difficulty.HARD, "and the player's difficulty is back")


func _title() -> void:
	print("-- title screen")
	var t = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await frames(2)
	var tb: Button = t.tutorial_button
	check(tb.is_visible_in_tree() and tb.get_index() == t.multiplayer_button.get_index() + 1, "Tutorial is on the main page, under Multiplayer")
	check(tb.icon == Art.tex("icon_tutorial"), "its icon is the scholar's cap, no tick: it can always be played again")
	t.queue_free()
	await frames(1)
