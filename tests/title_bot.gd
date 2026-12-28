extends "res://tests/bot_base.gd"
## Headless test of the title screen's background game (TitleBackdrop,
## TitleSceneData): black first, then every scene with its posts
## manned, its enemies coming, slow motion, no sound, no input, no raids, no
## defeat; the next scene after the last one's time; all undone on leaving.
## Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/title_bot.tscn
## Exits 0 when every check passes.

var title: TitleScreen
var bd: TitleBackdrop
## No frame while a scene is made takes more than 1 / this of the whole time.
const MAX_FRAME_SHARE := 6


func _run() -> void:
	var diff := Settings.difficulty
	title = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	bd = title.backdrop
	check(bd != null and bd.modulate == Color.BLACK and bd.game == null, "the title screen starts on black, the game not made yet")
	check(title.singleplayer_button.is_visible_in_tree(), "the menu is there at once")
	await _check_version()
	# The scene is made over many frames, none of them a long freeze of the menu.
	var longest := [0, 0]  # (real usec, frames)
	var start := Time.get_ticks_usec()
	var last := [start]
	var watch := func() -> void:
		var now := Time.get_ticks_usec()
		if not bd.playing:
			longest[0] = maxi(longest[0], now - last[0])
			longest[1] += 1
		last[0] = now
	get_tree().process_frame.connect(watch)
	check(await wait_until(func() -> bool: return bd.playing, 30.0), "then the first scene's game is made")
	get_tree().process_frame.disconnect(watch)
	var total := Time.get_ticks_usec() - start
	# (Frame times and the frame count depend on the machine: not checked with CI set.)
	var summary := "made over %d frames in %d ms, the longest %d ms" % [longest[1], total / 1000, longest[0] / 1000]
	if OS.get_environment("CI") == "":
		check(longest[1] >= 10 and longest[0] * MAX_FRAME_SHARE < total, summary)
	else:
		print("    (CI: not checked) ", summary)
	check(bd.game.preset_map != null, "on its baked map")
	_baked_maps()
	check(bd.index >= 0 and bd.index < TitleSceneData.ids().size(), "a random scene first (%d)" % bd.index)
	await frames(2)
	check(bd.modulate.v > 0.0 and bd.modulate.v < 1.0 - Config.TITLE_BACKDROP_SHADE + 0.01, "and it fades in")
	await wait(Config.TITLE_BACKDROP_FADE_IN * bd.scene.speed + 0.5)
	check(is_equal_approx(bd.modulate.v, 1.0 - Config.TITLE_BACKDROP_SHADE), "up to the shade (%.2f)" % bd.modulate.v)
	check(is_equal_approx(Engine.time_scale, bd.scene.speed), "slow motion: speed %.2f (the scene's %.2f)" % [Engine.time_scale, bd.scene.speed])
	check(Sfx.muted, "no sound")
	await _input_check()
	for i in TitleSceneData.ids().size():
		if i != bd.index:
			bd.play(i)
		await _scene(i)
	check(Settings.difficulty == diff and not Settings.tutorial_next, "the settings are untouched")
	_settings_rules()
	# Its time over, a random next scene, never the same one twice in a row.
	var started := [bd.index]
	bd.scene_started.connect(func(n: int) -> void: started.append(n))
	var black := [false]
	var watch_black := func() -> void:
		black[0] = black[0] or (bd.modulate == Color.BLACK and bd.game == null)
	get_tree().process_frame.connect(watch_black)
	var real := Config.TITLE_BACKDROP_DURATION + 2.0
	await wait(real * bd.scene.speed)
	get_tree().process_frame.disconnect(watch_black)
	check(started.size() == 2, "after its time the next scene plays: %s" % [started])
	check(black[0], "it fades to black, and the next one is made in the dark")
	var picks := {}
	var repeat := false
	for k in 300:
		var was := bd.index
		var n := bd._pick_next()
		repeat = repeat or n == was
		picks[n] = true
		bd.index = n
	check(not repeat and not (started.size() == 2 and started[0] == started[1]), "never the scene just played")
	check(picks.size() == TitleSceneData.ids().size(), "every scene comes up (%d of %d)" % [picks.size(), TitleSceneData.ids().size()])
	title.queue_free()
	await frames(2)
	check(Engine.time_scale == 1.0 and not Sfx.muted, "leaving the title screen: normal speed and sound again")
	await _start_screen()
	_one_start()
	finish()


## Asked twice in one frame, the start screen changes to the game once; called
## off before the next frame, not at all.
func _one_start() -> void:
	var waiting := get_tree().process_frame.get_connections().size()
	Loading.start_game(true)
	Loading.start_game(true)
	var now := get_tree().process_frame.get_connections().size()
	check(now == waiting + 1, "two starts in one frame: one scene change waits")
	Loading.cancel()
	now = get_tree().process_frame.get_connections().size()
	check(now == waiting, "a start called off at once: no scene change waits")


## The start screen (docs/ui-design.md §2a): free play's game is made under
## the black, the bar only goes forward and is full before the fade; a seed
## whose every try fails gives up with a notice, the bar never full.
func _start_screen() -> void:
	var was_seed := Settings.map_seed
	Settings.map_seed = 4242
	var seen: Array[float] = []
	var watch := func() -> void:
		if Loading.active:
			seen.append(Loading.value())
	get_tree().process_frame.connect(watch)
	Loading.begin(true)
	check(Loading.covering() and Loading.value() == 0.0, "Play: black at once, the bar empty")
	var g: Game = load(SceneRouter.GAME_SCENE).instantiate()
	add_child(g)
	check(await wait_until(func() -> bool: return not Loading.active, 300.0), "the game is made, then it fades in")
	get_tree().process_frame.disconnect(watch)
	check(_forward(seen) and seen.any(func(f: float) -> bool: return f > 0.0 and f < 1.0), "the bar fills, never backwards (%d steps, %s)" % [seen.size(), _ends(seen)])
	check(not seen.is_empty() and seen[-1] == 1.0, "and is full before the fade")
	check(Loading.covering() and g.world.map != null, "fading in over the made map")
	check(Loading.value() < 0.0, "with the bar gone (plain black, then the fade)")
	await wait(Config.LOADING_BLACK + Config.LOADING_FADE + 0.5)
	check(not Loading.covering(), "then the black is gone")
	g.apply_speed(Game.SPEEDS.find(Game.SPEEDS.max()))
	g.apply_speed(Game.SPEEDS.find(0.0))
	g.queue_free()
	await frames(2)
	check(Engine.time_scale == 1.0 and not get_tree().paused, "a game that goes takes its speed and pause with it")
	# Every try fails: no game, the title says why.
	seen.clear()
	get_tree().process_frame.connect(watch)
	MapGenerator.fail_for_test = true
	var gave_up := [false]
	Game.give_up_for_test = func() -> void: gave_up[0] = true
	Loading.begin(true)
	g = load(SceneRouter.GAME_SCENE).instantiate()
	add_child(g)
	check(await wait_until(func() -> bool: return gave_up[0], 300.0), "a map that fails every try gives the start up")
	get_tree().process_frame.disconnect(watch)
	MapGenerator.fail_for_test = false
	Game.give_up_for_test = Callable()
	var last := float(Config.MAP_TRIES) / float(Config.MAP_TRIES + 1)
	check(_forward(seen) and not seen.is_empty() and seen.max() <= last + 0.001 and seen.max() > last - 0.05, "after %d tries, the bar at most %.2f (%s)" % [Config.MAP_TRIES, last, _ends(seen)])
	check(Loading.notice.contains("seed 4242"), "with a notice for the title: %s" % Loading.notice)
	Loading.notice = ""
	Loading.cancel()
	g.queue_free()
	Settings.map_seed = was_seed
	await frames(2)


func _forward(seen: Array[float]) -> bool:
	for i in range(1, seen.size()):
		if seen[i] < seen[i - 1]:
			return false
	return true


func _ends(seen: Array[float]) -> String:
	return "-" if seen.is_empty() else "%.2f .. %.2f" % [seen[0], seen[-1]]


func _input_check() -> void:
	var g := bd.game
	var cam := g.camera.position
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.pressed = true
	Input.parse_input_event(ev)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_WHEEL_UP
	mb.pressed = true
	mb.position = Vector2(600, 400)
	Input.parse_input_event(mb)
	await frames(3)
	check(not get_tree().paused and g.speed_index == 0, "keys don't reach the game (Space doesn't pause it)")
	check(is_equal_approx(g.camera.zoom.x, bd.scene.camera_zoom), "the wheel doesn't zoom it")
	check(cam != Vector2.ZERO and not g.hud.visible, "no HUD")


func _scene(i: int) -> void:
	var sc := TitleSceneData.find(TitleSceneData.ids()[i])
	var name := sc.display_name
	print("-- scene %d: %s" % [i, name])
	check(await wait_until(func() -> bool: return bd.playing and bd.index == i and bd.game.is_inside_tree(), 30.0), "%s: its game plays" % name)
	var g := bd.game
	check(g.backdrop == bd and not g.tutorial_mode and g.disable_fog, "%s: a backdrop game without fog" % name)
	check(g.map_seed == sc.map_seed and g.map.map_type == sc.map_type, "%s: on its map (%s, seed %d)" % [name, g.map.map_type, g.map_seed])
	check(not bd.route.is_empty(), "%s: its road (to %s)" % [name, str(bd.route.back()) if not bd.route.is_empty() else "-"])
	check(HeroModeData.id(g.hero.mode) == StringName(sc.hero), "%s: the hero %s" % [name, g.hero.mode_name()])
	var used: Array = []
	for p in sc.posts:
		var b := _post(g, p, used)
		check(b != null, "%s: a %s stands there%s" % [name, p.kind, " (a site)" if p.site else ""])
		if b == null:
			continue
		used.append(b)
		if p.site:
			check(not b.complete and g.construction.queue.has(b), "%s: the %s is a site to build" % [name, p.kind])
			continue
		if p.level > 0:
			check(b.level == p.level, "%s: the %s at level %d" % [name, p.kind, b.level])
		var units := p.units
		for k in units.size():
			var u: MilitaryUnit = (b as MilitaryPost).slots[k]
			check(u != null and u.kind == units[k].kind and u.level == units[k].level - 1 and u.state == MilitaryUnit.State.STATIONED,
				"%s: %s level %d on it" % [name, units[k].kind, units[k].level])
	var kinds := {}
	for grp in sc.enemies:
		for k: String in grp.kinds:
			kinds[k] = true
	var huts := g.player_village.intact_huts().size()
	var seen := {}
	var t := 0.0
	while t < 10.0:  # (game seconds; the scene lasts duration x speed)
		await get_tree().process_frame
		t += get_process_delta_time()
		for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
			if not ((e as Enemy).behavior is CampBehavior):  # (monster camps' guards stay home)
				seen[(e as Enemy).kind] = true
	for k in kinds:
		check(seen.has(k), "%s: %ss come down the road" % [name, k])
	if kinds.is_empty():
		check(seen.is_empty(), "%s: no enemies" % name)
	check(is_instance_valid(g) and bd.game == g, "%s: still playing" % name)
	if not is_instance_valid(g):
		return
	check(not g.game_over and g.player_village.intact_huts().size() == huts, "%s: no raids, no defeat" % name)


## Every scene's map is baked (data/title_maps/), and the bake is up to date.
func _baked_maps() -> void:
	for key: Array in load("res://tools/bake_title_maps.gd").maps():
		var baked := BakedMap.load_map(str(key[0]), int(key[1]))
		var fresh := MapGenerator.generate(int(key[1]), 1, str(key[0]))
		check(baked != null and baked.to_bytes() == fresh.to_bytes(),
			"the baked map %s is up to date (else: godot --headless --path . res://tools/bake_title_maps.tscn)" % BakedMap.path(str(key[0]), int(key[1])))


## The building the scene's post `p` made (not one counted already).
func _post(g: Game, p: TitlePost, used: Array) -> Building:
	if p.kind == "wall_tower":
		for b in g.player_village.buildings():
			if b.kind == "wall_tower" and (b as Tower).garrison != null:
				return b
		return null
	for b in g.player_village.buildings():
		if p.shore and b.kind == p.kind and not used.has(b) and not g.map.in_village(b.tile) \
				and Building.footprint(b.tile, BuildingData.find(b.kind).size).any(func(f: Vector2i) -> bool: return MapData.neighbors4(f).any(func(n: Vector2i) -> bool: return g.map.is_water(n))):
			return b
	for b in g.player_village.buildings():
		if b.kind == p.kind and not used.has(b) and not g.map.in_village(b.tile) and not p.shore:
			# (By the road lo to hi tiles before the gate; where woods close in
			# there, a little further along or a few tiles off it: TitleBackdrop._by_road.)
			for d in range(maxi(0, p.at.x - 6), p.at.y + 7):
				for f in Building.footprint(b.tile, BuildingData.find(b.kind).size):
					var r := bd.road_tile(d)
					if maxi(absi(f.x - r.x), absi(f.y - r.y)) <= 4:
						return b
	return null


## The build's version and commit (BuildInfo): from the stamp only, "unknown"
## without one (and in the editor), shown small in the bottom right.
func _check_version() -> void:
	check(BuildInfo.game_version() == "unknown" and BuildInfo.game_commit() == "unknown", "in the editor binary the version and the commit are unknown (a stamp is never read)")
	check(title.version_label == null or not title.version_label.visible, "the title screen shows no version then")
	BuildInfo.test_stamp = {"COMMIT": "abc123de-dirty", "TAG": "v5.2.1"}
	check(BuildInfo.game_version() == "v5.2.1" and BuildInfo.game_commit() == "abc123de-dirty", "a stamp gives the latest tag and the commit")
	check(BuildInfo.display_text() == "v5.2.1 (abc123de-dirty)", "shown as the tag with the commit in brackets")
	title.show_version()
	var label := title.version_label
	check(label != null and label.visible and label.text == "v5.2.1 (abc123de-dirty)", "the title screen shows both")
	check(label != null and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT and label.get_theme_font_size("font_size") <= 14, "in small letters, right-aligned")
	await frames(2)
	var vp := title.get_viewport_rect().size
	check(label != null and label.get_global_rect().end.x > vp.x - 20.0 and label.get_global_rect().end.y > vp.y - 20.0, "in the very bottom right")
	BuildInfo.test_stamp = {"COMMIT": "abc123de", "TAG": ""}
	check(BuildInfo.game_version() == "unknown" and BuildInfo.display_text() == "abc123de", "no tag yet: just the commit")
	title.show_version()
	check(label != null and label.text == "abc123de", "and the label follows")
	BuildInfo.test_stamp = {}
	check(BuildInfo.game_commit() == "unknown" and BuildInfo.display_text() == "", "no stamp: unknown, nothing to show")
	title.show_version()
	check(label != null and not label.visible, "the label is hidden again")
	BuildInfo.test_stamp = null


## The Settings' pure rules: village names (one compiled pattern, asked again
## and again) and the difficulty's toggle and names. Nothing is written.
func _settings_rules() -> void:
	var names_ok := true
	for _i in 2:
		names_ok = names_ok and Settings.name_error("Ash-Vale 2") == "" and Settings.name_error("Ørsted's") == ""
		names_ok = names_ok and Settings.name_error("A") != "" and Settings.name_error("Bad<name>") != ""
	check(names_ok, "village names: letters, digits, spaces, ' and -, 2 to 20 characters (asked twice)")
	var seen: Array[Settings.Difficulty] = []
	var d := Settings.Difficulty.NORMAL
	for _i in Settings.CYCLE.size():
		d = Settings.CYCLE[d]
		seen.append(d)
	check(seen == [Settings.Difficulty.HARD, Settings.Difficulty.EASY, Settings.Difficulty.NORMAL], "the difficulty toggles normal -> hard -> easy -> normal")
	check(Settings.difficulty_of(Settings.NAMES[Settings.Difficulty.HARD].to_lower()) == Settings.Difficulty.HARD, "a difficulty's name leads back to it")
