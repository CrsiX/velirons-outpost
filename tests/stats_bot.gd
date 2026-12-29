extends "res://tests/bot_base.gd"
## Headless test of the in-game statistics (docs/statistics-design.md): the
## counters (kills by kind and by whom, earned and spent, recruits, losses,
## huts), sampling every 15 game seconds (game speed counts, a pause doesn't),
## the top-bar button (from wave 2, T, pausing single player), the three tabs,
## the game-over button, several villages (columns, the best value marked), and the
## numbers surviving the trip to a co-op client (to_net / from_net). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/stats_bot.tscn
## Exits 0 when every check passes.


func _run() -> void:
	await _single()
	await _villages()
	finish()


func _key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func _tower() -> Tower:
	for b in game.player_village.buildings():
		if b is Tower:
			return b
	return null


## The Timeline's metric picker: an icon button with the metric's name beside
## it, opening a grid of small icons that fits on the screen (landscape and portrait).
func _metric_picker(scr: StatsScreen) -> void:
	var pick: MetricButton = scr.timeline.pick_button
	var name_label: Label = scr.timeline.metric_label
	var metric_name: String = StatsFormat.METRICS[StatsScreen.last_metric][0]
	check(
			pick.text == "" and name_label.text == metric_name,
			"the picker shows only an icon, the metric's name beside it (%s)" % name_label.text,
	)
	var sizes := [get_window().size]
	for sz in [Vector2i(400, 700), Vector2i(1280, 720)]:
		get_window().size = sz
		get_viewport().size = sz
		await frames(4)
		pick = scr.timeline.pick_button
		pick.pressed.emit()
		await frames(2)
		var icons := scr.picker.buttons
		var vp := scr.get_viewport_rect()
		var box := scr.picker.box.get_global_rect()
		var small := icons.all(func(b: Button) -> bool: return b.size.x <= 80.0 and b.size.y <= 80.0 and b.text == "")
		check(
				scr.picker.visible and icons.size() == StatsFormat.METRICS.size() and small,
				"%dx%d: the picker opens: every metric as a small icon, no text" % [sz.x, sz.y],
		)
		check(vp.encloses(box), "%dx%d: and the whole picker is on the screen (%s in %s)" % [sz.x, sz.y, box, vp])
		if sz.x == 400:
			icons[1].pressed.emit()  # Food
			await frames(2)
			check(not scr.picker.visible and StatsScreen.last_metric == 1 and scr.timeline.metric_label.text == "Food"
				and (scr.find_children("*", "StatsGraph", true, false)[0] as StatsGraph).data["name"] == "Food", "a tap on an icon picks it: the name beside it and the graph follow")
		else:
			var tap := InputEventMouseButton.new()
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.pressed = true
			scr.picker.gui_input.emit(tap)
			await frames(1)
			check(not scr.picker.visible, "a tap outside the icons closes it")
	get_window().size = sizes[0]
	get_viewport().size = sizes[0]
	StatsScreen.last_metric = 0
	await frames(3)


## The Summary's rows named `row_name`.
func _rows(scr: StatsScreen, row_name: String) -> Array:
	return scr.summary.find_children("*", "StatsRowName", true, false).filter(func(n: StatsRowName) -> bool: return n.row_name == row_name)


## The Summary's section buttons titled `title`.
func _sections(scr: StatsScreen, title: String) -> Array:
	return scr.summary.find_children("*", "StatsSectionButton", true, false).filter(func(n: StatsSectionButton) -> bool: return n.section == title)


## The award cards' titles.
func _award_titles(scr: StatsScreen) -> Array:
	return scr.awards_box.find_children("*", "AwardCard", true, false).map(func(n: AwardCard) -> String: return n.award_title)


func _single() -> void:
	print("-- single player")
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await frames(3)
	var st := game.stats
	var v := game.player_village
	var hud := game.hud
	check(st != null and st.enabled, "a game has its statistics, counting")
	check(st.times.size() == 1 and st.times[0] == 0.0, "the first sample is taken at the start")
	check(st.series(0, "villagers")[0] == float(v.population.count()), "it holds the villagers at the start")
	check(not st.has_value(0, "built") and not st.has_value(0, "recruit.builder"), "what comes with the start doesn't count")

	# Sampling in game time.
	Engine.time_scale = 4.0
	await require_until(func() -> bool: return st.time > 15.5, 30.0)
	Engine.time_scale = 1.0
	check(st.times.size() == 2 and absf(st.times[1] - 15.0) < 0.5, "the next sample after 15 game seconds, at 4x too (%s)" % str(st.times))
	hud.set_speed_index(Game.SPEEDS.find(0.0))
	await frames(2)
	var t0 := st.time
	await wait(0.5)
	check(st.time == t0, "no game time passes while paused")
	hud.set_speed_index(Game.SPEEDS.find(1.0))
	await frames(2)

	# Kills: by whom and what.
	_bench_hero(true)
	var gold0 := st.value(0, "earn.gold.kills")
	var g := game.waves.debug_spawn("goblin", v)
	kill(g, game.hero)
	await frames(2)
	check(st.value(0, "kills") == 1.0 and st.value(0, "kill.goblin") == 1.0 and st.value(0, "kill_by.hero") == 1.0, "a goblin killed by the hero: counted by kind and by whom")
	check(st.value(0, "hero.kills") == 1.0 and not (st.villages[0]["hero_waves"] as Dictionary).is_empty(), "the hero's kills, per wave too")
	check(st.value(0, "earn.gold.kills") - gold0 == float(EnemyData.find(&"goblin").scaled_gold_on_kill()), "its kill gold counts as gold from kills")
	var tower := _tower()
	var o := game.waves.debug_spawn("orc", v)
	kill(o, tower)
	await frames(2)
	check(st.value(0, "kill.orc") == 1.0 and st.value(0, "kill_by.tower") == 1.0, "an orc killed by a tower")
	check((st.villages[0]["towers"] as Dictionary).has(tower.nid), "the tower is in the running for Deadliest tower")
	var r := game.waves.debug_spawn("skeleton", v)
	r.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 1.0, 1000.0)
	kill(r, tower)
	var d := game.waves.debug_spawn("goblin", v)
	d.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 1.0, 1000.0)
	d.decay.is_crumbling = true
	kill(d)
	await frames(2)
	check(st.value(0, "kill.raised") == 1.0 and st.value(0, "kills") == 3.0, "raised dead count as such; one that crumbled counts for nobody")
	var w := game.waves.debug_spawn("witch", v)
	var gold1 := st.value(0, "earn.gold.kills")
	kill(w)
	await frames(2)
	check(st.value(0, "kill.witch") == 1.0 and st.value(0, "kill_by.other") == 1.0, "no killer known: 'other'")
	check(st.value(0, "earn.gold.kills") == gold1, "and nobody is paid for it")
	_bench_hero(false)

	# Economy and the village.
	var food0 := st.value(0, "earn.food")
	game.economy.add("food", 500)
	game.economy.add("gold", 500)
	check(st.value(0, "earn.food") == food0, "resources without a source (debug, start) aren't earnings")
	v.population.recruit("builder")
	check(st.value(0, "recruit.builder") == 1.0 and st.value(0, "spend.food.villagers") == float(CivilianData.find(&"builder").cost.food), "a recruit: counted, and its food as spent on villagers")
	v.army.recruit("archer")
	check(st.value(0, "units_recruited") == 1.0 and st.value(0, "spend.gold.units") == float(MilitaryData.find(&"archer").cost.gold), "an archer: counted, and its gold as spent on units")
	var huts0 := v.intact_huts().size()
	var hut: Hut = null
	for h in v.intact_huts():
		if (h as Hut).resident != null:
			hut = h
	hut.destroy("goblin 99")
	await frames(2)
	check(st.value(0, "huts_burned") == 1.0 and st.value(0, "lost.hut") == 1.0, "a burned hut and its villager, lost to the fire")
	check(st.value(0, "lost.*") >= 1.0 and st.value(0, "lost.*") == st.value(0, "lost.hut") + st.value(0, "lost.enemies") + st.value(0, "lost.starved") + st.value(0, "lost.hall") + st.value(0, "lost.other"),
		"\"lost.*\" sums the villagers lost to every cause")
	check(st.closest_call(0) == [huts0 - 1, game.waves.wave], "Closest call: the fewest intact huts so far, and in which wave")
	var th := game.waves.debug_spawn("thief", v)
	var stolen := game.thief_steals(th)
	check(stolen > 0 and st.value(0, "stolen") == float(stolen), "gold stolen by a thief")
	kill(th)
	await frames(2)

	# The button: from wave 2.
	check(hud.top_bar.stats_button != null and hud.top_bar.stats_button.get_index() == hud.top_bar.book_button.get_index() + 1, "the statistics button sits right of the library")
	check(not hud.top_bar.stats_available() and hud.top_bar.stats_button.modulate.a < 1.0 and "wave 2" in hud.top_bar.stats_button.tooltip_text, "before wave 2 it's greyed out and says when")
	hud.top_bar.stats_button.pressed.emit()
	await frames(1)
	check(not hud.stats_screen.visible, "and it doesn't open")
	game.waves.wave = 2
	hud.top_bar.refresh()
	check(hud.top_bar.stats_available() and hud.top_bar.stats_button.modulate.a == 1.0, "from wave 2 it's available")
	hud.set_speed_index(Game.SPEEDS.find(2.0))
	await frames(1)
	hud.game_keys._unhandled_key_input(_key(KEY_T))
	await frames(2)
	var scr := hud.stats_screen
	check(scr.visible and get_tree().paused, "T opens it and pauses the game")
	check(hud.stats_screen.gray.visible and hud.stats_screen.gray.get_index() == 0, "paused: the game behind it turns grey")
	hud.toggle_pause()
	check(get_tree().paused and scr.visible, "Space does nothing while it's open")

	# The tabs.
	scr.show_tab("summary")
	await frames(2)
	check(not _rows(scr, "Enemies killed").is_empty() and not _rows(scr, "Goblins").is_empty(), "Summary: the kill rows")
	check(_rows(scr, "Gargoyles").is_empty(), "sub-rows only where something happened")
	check(_sections(scr, "Co-op").is_empty(), "no Co-op section with one village")
	var mil: Button = _sections(scr, "Military")[0]
	check(mil.icon == Art.tex("icon_sheet_down") and mil.text == "Military", "an open section: its chevron points down")
	mil.pressed.emit()
	await frames(2)
	check(_rows(scr, "Enemies killed").is_empty(), "a section folds")
	mil = _sections(scr, "Military")[0]
	check(mil.icon == Art.tex("icon_collapse") and mil.text == "Military", "folded: its chevron points right")
	mil.pressed.emit()
	await frames(2)
	check(not _rows(scr, "Enemies killed").is_empty(), "and opens again")
	scr.show_tab("timeline")
	await frames(2)
	var graphs := scr.find_children("*", "StatsGraph", true, false)
	check(graphs.size() == 1 and (graphs[0] as StatsGraph).data["lines"].size() == 1, "Timeline: a graph with one line")
	var graph: StatsGraph = graphs[0]
	graph.hover_at(graph.size.x - 20.0)
	check(graph.hover == st.times.size() - 1, "hovering shows the newest sample at the right end")
	graph.add_theme_constant_override(&"margin_left", int(graph.size.x) - 14)
	graph.hover_at(graph.size.x - 20.0)
	check(st.times.size() > 1 and graph.hover == 0, "the graph's margins are the theme's: a wide one moves the plot")
	graph.remove_theme_constant_override(&"margin_left")
	await _metric_picker(scr)
	scr.show_tab("awards")
	await frames(2)
	var titles := _award_titles(scr)
	check("Deadliest tower" in titles and "Hero's finest wave" in titles and "Closest call" in titles, "Awards: %s" % str(titles))
	check(not "Best neighbour" in titles, "no Best neighbour alone")
	scr._unhandled_key_input(_key(KEY_ESCAPE))
	await frames(2)
	check(not scr.visible and not get_tree().paused and Game.SPEEDS[hud.game.speed_index] == 2.0, "Escape closes it; the game goes on at 2x")
	hud.set_speed_index(Game.SPEEDS.find(1.0))
	await frames(1)
	game.networked = true  # (as in co-op)
	hud.open_stats()
	check(scr.visible and not get_tree().paused and not hud.stats_screen.gray.visible, "co-op: it doesn't pause, nor turn grey")
	var fetched := [0]
	var count_fetch := func() -> void: fetched[0] += 1
	st.updated.connect(count_fetch)
	await wait(Config.STATS_CLIENT_REFRESH + 0.1)
	check(fetched[0] == 1, "co-op: the open screen fetches the numbers again now and then (%d)" % fetched[0])
	scr._unhandled_key_input(_key(KEY_T))
	await frames(1)
	check(not scr.visible, "T closes it too")
	game.networked = false
	hud.set_speed_index(Game.SPEEDS.find(0.0))
	hud.open_stats()
	check(scr.visible and hud.stats_screen.gray.visible, "opened while paused, the game behind it turns grey too")
	fetched[0] = 0
	await wait(Config.STATS_CLIENT_REFRESH + 0.1)
	check(fetched[0] == 0, "paused: nothing new to fetch")
	st.updated.disconnect(count_fetch)
	scr.close()
	await frames(1)
	check(get_tree().paused and Game.SPEEDS[hud.game.speed_index] == 0.0, "paused before: still paused after")
	hud.set_speed_index(Game.SPEEDS.find(1.0))
	await frames(1)

	# A co-op client gets the numbers: through the same encoding as an RPC.
	var copy := Stats.new()
	copy.game = game
	add_child(copy)
	check(not copy.received, "a client has nothing before the host answers")
	copy.from_net(bytes_to_var(var_to_bytes(st.to_net())))
	check(copy.received and copy.value(0, "kills") == st.value(0, "kills") and copy.series(0, "gold") == st.series(0, "gold") and copy.times == st.times, "the host's counters and samples arrive whole")
	check((copy.villages[0]["towers"] as Dictionary).size() == 1, "the award tables too")
	copy.queue_free()

	# Sending or saving the numbers changes none of them: the hero's running
	# streak only goes into the copy (the counter takes it in at a sample).
	check(is_instance_valid(game.hero) and not game.hero.dead, "the hero is up, her streak running")
	var streak0 := st.value(0, "hero.streak")
	var counters0: Dictionary = (st.villages[0]["c"] as Dictionary).duplicate()
	st.time += 100.0  # (as if long past the last sample)
	var sent := st.to_net()
	var saved := st.save_state()
	var sent2 := st.to_net()
	st.time -= 100.0
	check(st.villages[0]["c"] == counters0 and st.value(0, "hero.streak") == streak0, "to_net and save_state leave the counters alone")
	check(float(sent["villages"][0]["c"]["hero.streak"]) >= 100.0 and streak0 < 100.0, "the copy has the running streak (%s)" % str(sent["villages"][0]["c"].get("hero.streak")))
	check(sent2["villages"] == sent["villages"] and saved["villages"] == sent["villages"], "asking twice, or saving, gives the same numbers")

	# Game over: every hut burns in a later wave.
	var n0 := st.times.size()
	var cc0 := st.closest_call(0)
	var burned0 := st.value(0, "huts_burned")
	var left0 := v.intact_huts().size()
	game.waves.wave += 1
	var huts := v.intact_huts()
	huts.sort_custom(func(a: Building, b: Building) -> bool: return (a as Hut).resident == null and (b as Hut).resident != null)
	for h in huts:  # (the empty ones first: the last villager dies with the last hut)
		(h as Hut).destroy("goblin 98")
	await frames(3)
	check(game.game_over and st.ended and st.times.size() == n0 + 1, "game over: one last sample, then it stops")
	check(st.value(0, "huts_burned") == burned0 + left0, "the last hut counts too, though its villager's death ends the game")
	check((st.villages[0]["fell_waves"] as Dictionary).has(game.waves.wave) and st.closest_call(0) == cc0,
		"Closest call leaves out the wave the village fell in (%s, not 0 huts in wave %d)" % [str(st.closest_call(0)), game.waves.wave])
	var cards := scr.awards().filter(func(a: Dictionary) -> bool: return a["title"] == "Closest call")
	check(cards.size() == 1 and cards[0]["text"].begins_with("%d intact hut" % cc0[0]) and cards[0]["detail"] == "in wave %d" % cc0[1], "and its card says so")
	var k0 := st.value(0, "kills")
	kill(game.waves.debug_spawn("goblin", v), game.hero)
	await frames(2)
	check(st.value(0, "kills") == k0, "nothing counts after the end")
	check(hud.end_screen.stats_button.visible, "the game-over screen has a Statistics button")
	hud.end_screen.stats_button.pressed.emit()
	await frames(2)
	check(scr.visible and scr.get_index() > hud.end_screen.get_index(), "it opens the statistics over the game-over screen")
	check(hud.top_bar.food_rate_label.text.begins_with("(") and hud.top_bar.food_rate_label.text.ends_with("/min)") and str(int(game.economy.amount("food"))) == hud.top_bar.food_button.text, "the food rate is a label of its own next to the amount")
	scr.close()
	game.queue_free()
	await frames(3)
	get_tree().paused = false


func _villages() -> void:
	print("-- several villages (Game.test_villages)")
	game = load("res://scenes/main.tscn").instantiate()
	game.test_villages = 2
	add_child(game)
	await frames(3)
	var st := game.stats
	check(st.villages.size() == 2 and st.series(1, "huts").size() == 1, "one set of numbers per village")
	for i in 3:
		var e := game.waves.debug_spawn("goblin", game.villages[1])
		kill(e, game.villages[1].hero)
	await frames(2)
	check(st.value(1, "kills") == 3.0 and st.value(0, "kills") == 0.0, "kills go to the killer's village")
	st.count(game.villages[0], "caravan_sent.gold", 100)
	st.count(game.villages[0], "caravans_sent")
	game.waves.wave = 3
	game.hud.open_stats("summary")
	await frames(3)
	var scr := game.hud.stats_screen
	check(get_tree().paused, "several villages on one device: pauses like single player")
	var grids := scr.find_children("*", "GridContainer", true, false)
	check(not grids.is_empty() and (grids[0] as GridContainer).columns == 3, "a column per village")
	check(not _sections(scr, "Co-op").is_empty(), "the Co-op section with 2 villages")
	var best := scr.summary.find_children("*", "StatsValue", true, false).filter(func(n: StatsValue) -> bool: return n.best)
	check(not best.is_empty(), "the best value in a row is marked")
	scr.show_tab("timeline")
	await frames(2)
	var graph: StatsGraph = scr.find_children("*", "StatsGraph", true, false)[0]
	check(graph.data["lines"].size() == 2, "the Timeline has a line per village")
	scr.show_tab("awards")
	await frames(2)
	var titles := _award_titles(scr)
	check("Best neighbour" in titles, "Awards: Best neighbour in co-op")
	scr.close()
	await frames(1)
	check(not get_tree().paused, "closing it goes on")
	game.queue_free()
	await frames(3)
