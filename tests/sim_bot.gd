extends "res://tests/bot_base.gd"
## Headless end-to-end test of every core mechanic. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/sim_bot.tscn
## Exits 0 when every check passes. Drives real input events where the
## interaction matters (drag & drop, taps), and the public APIs elsewhere.

const SEED := 20260926
## Folders of data/ that hold no table of kinds: sub-resources the tables'
## files point at, single resources and map files; title_scenes is a table but
## read by the title only (core names no UI class): checked beside them.
const NOT_TABLES := ["building_levels", "build_queue", "hero", "maps", "title_maps", "title_scenes"]

## Every game event logged during the run: [level, text].
var history: Array = []
## Every command submitted during the run: [type, args, ok].
var cmd_log: Array = []


## Title screen: menu, difficulty toggle and its effect on enemy stats.
func _test_title() -> void:
	var title: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	await frames(3)
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://ui/title/title.tscn", "the game starts on the title screen")
	check(title.singleplayer_button.is_visible_in_tree() and title.exit_button.is_visible_in_tree() and not title.play_button.is_visible_in_tree(), "the title menu offers Singleplayer and Exit")
	await tap(center(title.singleplayer_button))
	check(title.play_button.is_visible_in_tree() and title.difficulty_button.is_visible_in_tree() and title.back_button.is_visible_in_tree() and not title.singleplayer_button.is_visible_in_tree(), "Singleplayer opens a sub-menu with Play, Difficulty and Back")
	await tap(center(title.back_button))
	check(title.singleplayer_button.is_visible_in_tree() and not title.play_button.is_visible_in_tree(), "Back returns to the main menu")
	check(title.multiplayer_button.is_visible_in_tree(), "the main menu also offers Multiplayer")
	await tap(center(title.multiplayer_button))
	var mp := title.mp_menu
	check(mp.is_visible_in_tree() and mp.join_page.identity.name_edit.is_visible_in_tree() and mp.join_page.identity.swatches.size() == Config.VILLAGE_COLORS.size() and mp.join_page.host_button.is_visible_in_tree() and mp.join_page.address_edit.is_visible_in_tree() and mp.join_page.back_button.is_visible_in_tree(), "Multiplayer: village name, colours, Host game, games found, join by address, Back")
	check(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(mp.get_global_rect()), "the multiplayer page fits the screen")
	await tap(center(mp.join_page.identity.swatches[3]))
	check(Settings.player_color == 3, "picking a colour")
	var swatch := mp.join_page.identity.swatches[3]
	var swatch_box := swatch.get_theme_stylebox("normal") as StyleBoxFlat
	check(swatch_box.bg_color == Config.VILLAGE_COLORS[3] and swatch_box.border_color == Color.WHITE,
			"the picked colour's swatch has a white border")
	mp.join_page.identity.refresh_swatches()
	check(swatch.get_theme_stylebox("normal") == swatch_box, "a refresh makes no new style boxes for the swatches")
	await tap(center(mp.join_page.back_button))
	check(title.singleplayer_button.is_visible_in_tree() and not mp.is_visible_in_tree() and not Net.is_online(), "Back returns to the main menu")
	await tap(center(title.singleplayer_button))
	var seen: Array[String] = [title.difficulty_button.text]
	var mults: Array[float] = [EnemyData.find(&"goblin").scaled_hp() / EnemyData.find(&"goblin").hp]
	for i in 3:
		await tap(center(title.difficulty_button))
		seen.append(title.difficulty_button.text)
		mults.append(EnemyData.find(&"goblin").scaled_hp() / EnemyData.find(&"goblin").hp)
	check(seen == ["Difficulty: Normal", "Difficulty: Hard", "Difficulty: Easy", "Difficulty: Normal"], "difficulty toggles normal > hard > easy > normal")
	check(is_equal_approx(mults[1], 1.5) and is_equal_approx(mults[2], 0.67) and is_equal_approx(mults[3], 1.0), "enemy values scale x1.5 on hard, x0.67 on easy")
	Settings.difficulty = Settings.Difficulty.HARD
	check(is_equal_approx(EnemyData.find(&"goblin").scaled_speed(), EnemyData.find(&"goblin").speed * Config.difficulty_multiplier(Settings.Difficulty.HARD, &"speed")) and EnemyData.find(&"goblin").scaled_gold_on_kill() == roundi(EnemyData.find(&"goblin").gold_on_kill * 1.5), "difficulty scales speed (by its own factor) and loot too")
	Settings.difficulty = Settings.Difficulty.NORMAL
	var land := get_window().size
	get_window().size = Vector2i(1080, 2400)
	await frames(4)
	var pv := get_viewport().get_visible_rect()
	var menu_ok := true
	for b in [title.play_button, title.difficulty_button, title.back_button]:
		menu_ok = menu_ok and pv.encloses(b.get_global_rect()) and b.get_global_rect().position.y > title.title_label.get_global_rect().end.y
	check(Layout.portrait and menu_ok and pv.encloses(title.title_label.get_global_rect()), "portrait title screen: title and menu fit, menu below the title")
	get_window().size = land
	await frames(4)
	title.queue_free()
	await frames(2)


# --- input helpers -----------------------------------------------------------------

func mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	get_viewport().push_input(e, true)


func motion(pos: Vector2, rel: Vector2 = Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(e, true)


func tap(pos: Vector2) -> void:
	mouse(pos, true)
	await frames(1)
	mouse(pos, false)
	await frames(2)


func center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func screen(world_pos: Vector2) -> Vector2:
	return game.camera.world_to_screen(world_pos)


# --- helpers ----------------------------------------------------------------------

var _guard_touched := false


func check_silent_guard(g: Gatherer, guarded: Corpse) -> void:
	if is_instance_valid(guarded) and g.target == guarded:
		_guard_touched = true


## The buildable tile nearest to `near` that a builder can walk to.
func find_spot(kind: String, near: Vector2i) -> Vector2i:
	var cands: Array = []
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			if game.construction.placement_error(kind, t) == "":
				cands.append([Vector2(t).distance_to(Vector2(near)), t])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for c in cands:
		var t: Vector2i = c[1]
		for nb in [t, t + Vector2i(1, 0), t + Vector2i(-1, 0), t + Vector2i(0, 1), t + Vector2i(0, -1)]:
			if game.world.pathing.is_walkable(nb) and not game.world.pathing.find_path(game.player_village.center, nb).is_empty():
				return t
	return Vector2i(-1, -1)


## Every villager lives in exactly one intact hut, and each hut holds at most one.
func residency_ok() -> bool:
	var seen := {}
	for c in game.population.civilians:
		if not is_instance_valid(c.hut) or c.hut.resident != c or not c.hut.is_intact() or seen.has(c.hut):
			return false
		seen[c.hut] = true
	for h in game.player_village.huts():
		if h.resident != null and not game.population.civilians.has(h.resident):
			return false
	return true


## Takes the hero out of play (or back in) so the older, deterministic checks
## aren't disturbed by her fighting or taking jobs; her own section tests her.
func bench_hero(benched: bool) -> void:
	var h := game.hero
	h.process_mode = Node.PROCESS_MODE_DISABLED if benched else Node.PROCESS_MODE_INHERIT
	if benched:
		h.remove_from_group(Groups.MELEE_DEFENDERS)
	elif not h.dead:
		h.add_to_group(Groups.MELEE_DEFENDERS)


## A tile on the road just outside a gate, `dist` tiles out.
func outside_gate(gate: Vector2i, dist: int) -> Vector2i:
	return game.world.pathing.nearest_road(gate + (gate - game.player_village.center).sign() * dist)


## A gate with a road leading away from it (not every gate has one).
func open_gate() -> Vector2i:
	for g in game.player_village.gates:
		if game.map.is_road(g + (g - game.player_village.center).sign() * 2):
			return g
	return game.player_village.gates[0]


func spawn_dummy(kind: String, at: Vector2, hp_scale: float, far: Vector2i) -> Enemy:
	game.waves._spawn({"kind": kind, "spawn": far, "hp_scale": hp_scale})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.speed = 0.0
	e.set_grid_pos(at)
	return e


## A point `dist` tiles from `p`, in one of 16 directions, on a tile ground
## units can walk; `p` itself if there is none.
func open_spot_near(p: Vector2, dist: float) -> Vector2:
	for k in 16:
		var q := p + Vector2.RIGHT.rotated(TAU * k / 16.0) * dist
		if game.world.pathing.is_walkable(Vector2i(q.round())):
			return q
	return p


## Visible buttons under `n`.
func buttons_in(n: Node) -> Array[Button]:
	var out: Array[Button] = []
	for c in n.find_children("*", "Button", true, false):
		if (c as Button).is_visible_in_tree():
			out.append(c)
	return out


## Every visible HUD button outside the dock's scroll area lies fully on screen.
func hud_buttons_on_screen(hud: Hud) -> String:
	var vp := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
	for b in buttons_in(hud._root):
		if hud.dock.scroll.is_ancestor_of(b) or hud.info_panel.scroll.is_ancestor_of(b):
			continue  # (scroll areas: their buttons may lie scrolled away)
		if not vp.encloses(b.get_global_rect()):
			return "%s '%s' at %s" % [b.get_path(), IconTokens.plain(b), b.get_global_rect()]
	return ""


## Was something logged at `level` containing `part` (since the run began)?
func logged(part: String, level: int = -1) -> bool:
	for e in history:
		if part in e[1] and (level == -1 or e[0] == level):
			return true
	return false


## Screen position of the unit figure standing on `p`.
func unit_on(p: MilitaryPost) -> Vector2:
	return screen(p.to_global(p.unit_pick_rect().get_center()))


## Press at `from`, move in steps to `to` and release there.
func drag(from: Vector2, to: Vector2, release: bool = true) -> void:
	mouse(from, true)
	await frames(1)
	for i in range(1, 9):
		motion(from.lerp(to, i / 8.0), (to - from) / 8.0)
		await frames(1)
	if release:
		mouse(to, false)
		await frames(2)


func civs(role: String) -> Array:
	return game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == role)


## Fog falls again on the player's land farther than `radius` from the village
## centre (the explorers may have seen the whole map by then), so explore tests
## have fog to go for.
func refog_away_from_village(radius: float) -> void:
	var fogged: PackedByteArray = game.fog.explored_of[0].duplicate()
	for i in fogged.size():
		if Vector2(i % game.map.size, i / game.map.size).distance_to(Vector2(game.player_village.center)) > radius:
			fogged[i] = 0
	game.fog.explored_of[0] = fogged
	game.fog.set_local(0)


# --- the test run -----------------------------------------------------------------

func _run() -> void:
	await _test_title()
	var scene: PackedScene = load("res://scenes/main.tscn")
	game = scene.instantiate()
	game.map_seed = SEED
	game.disable_fog = false  # the test needs real fog
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true  # (this test predates unit unlocks: tests/world_bot.gd)
	for e in game.events.entries:  # logged while the level was set up
		history.append([e["level"], e["text"]])
	game.events.logged.connect(func(level: int, text: String) -> void: history.append([level, text]))
	game.commands.applied.connect(func(_v: Village, type: String, args: Dictionary, r: Dictionary) -> void: cmd_log.append([type, args.duplicate(true), r["ok"]]))
	await frames(3)
	var hud := game.hud
	var map := game.map
	print("viewport ", get_viewport().get_visible_rect().size)

	check(not hud.end_screen.visible and not get_tree().paused, "no pop-up over the level; it starts right away")
	var flags := banner_flags(game.villages)
	check(flags["shown"] == 0 and game.player_village.banner_tint().a == 0.0, "one village: its banners keep the art's crimson, no tinted flag (%s)" % str(flags))

	# --- camera, sidebar, fullscreen -----------------------------------------------
	var cam := game.camera
	var cam0 := cam.position
	var from := Vector2(400, 400)
	mouse(from, true)
	await frames(1)
	for i in range(1, 9):
		motion(from + Vector2(-20.0 * i, -10.0 * i), Vector2(-20, -10))
		await frames(1)
	mouse(from + Vector2(-160, -80), false)
	await frames(2)
	check(cam.position.distance_to(cam0) > 50.0, "dragging the map pans the camera")
	# Firefox (mobile, touch simulation) reports touch-made mouse motion with far-off
	# `relative` values: the map follows the finger's position all the same.
	cam.focus(cam0)
	var c1 := cam.position
	mouse(from, true)
	await frames(1)
	for i in range(1, 6):
		motion(from + Vector2(10.0 * i, 6.0 * i), Vector2(4000, -3000))
		await frames(1)
	mouse(from + Vector2(50, 30), false)
	await frames(2)
	# The first step stays within the drag threshold: the other four pan.
	check(cam.position.distance_to(c1 - Vector2(40, 24) / cam.zoom) < 1.0, "a drag pans by the pointer's move, whatever its reported relative motion (%s)" % (cam.position - c1))
	var z0 := cam.zoom.x
	for i in 3:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		wheel.position = Vector2(400, 400)
		get_viewport().push_input(wheel, true)
		await frames(1)
	check(cam.zoom.x > z0, "mouse wheel zooms in")
	for i in 40:
		cam.zoom_at(Vector2(400, 400), 1.3)
	check(is_equal_approx(cam.zoom.x, CameraController.MAX_ZOOM), "zoom stops at its maximum")
	cam.position = Vector2(1e6, 1e6)
	cam.focus(cam.position)
	check(cam.bounds.has_point(cam.position) or cam.position.is_equal_approx(cam.bounds.end), "the camera can't leave the map")
	cam.zoom = Vector2(0.75, 0.75)
	cam.focus(Iso.tile_to_world(game.player_village.center))
	await frames(2)
	await tap(center(hud.dock.toggle_button))
	check(not hud.dock.panel.visible, "sidebar collapses")
	await tap(center(hud.dock.toggle_button))
	check(hud.dock.panel.visible, "and expands again")
	check(hud.top_bar.settings_button.is_visible_in_tree() and hud.top_bar.settings_button.icon == Art.tex("icon_settings") and hud.top_bar.settings_requested.is_connected(hud.open_settings), "a settings (gear) button sits in the top bar where fullscreen was")

	# --- HUD layout & speed button ------------------------------------------------
	var vp := get_viewport().get_visible_rect().size
	await frames(2)
	check(absf(hud.dock.panel.get_global_rect().end.x - vp.x) < 1.0, "sidebar is flush with the right screen edge (%.0f vs %.0f)" % [hud.dock.panel.get_global_rect().end.x, vp.x])
	check(hud.top_bar.get_global_rect().end.x <= vp.x + 0.5 and hud.top_bar.get_combined_minimum_size().x <= 1280.0, "top bar fits a 1280px-wide screen (needs %.0f)" % hud.top_bar.get_combined_minimum_size().x)
	check(hud.dock.toggle_button.get_global_rect().end.x <= hud.dock.panel.get_global_rect().position.x, "sidebar toggle sits left of the sidebar")
	var speeds_seen: Array[String] = []
	for i in 4:
		await tap(center(hud.top_bar.speed_button))
		speeds_seen.append("paused" if get_tree().paused else "%dx" % int(Engine.time_scale))
	check(speeds_seen == ["2x", "4x", "paused", "1x"], "one speed button cycles 1x > 2x > 4x > paused > 1x (%s)" % str(speeds_seen))
	await wait(2.0)
	check(game.waves.countdown < Config.FIRST_WAVE_DELAY and game.waves.wave == 0, "first wave counts down on its own (%.1fs left)" % game.waves.countdown)
	game.waves.countdown = 99999.0  # hold the first wave while the economy is tested

	# --- portrait: the device is turned upright -----------------------------------
	var win := get_window()
	var land_size := win.size
	check(not Layout.portrait and not hud.dock.handle.visible, "landscape to begin with (window %s)" % land_size)
	win.size = Vector2i(1080, 2400)
	await frames(4)
	var pv := get_viewport().get_visible_rect().size
	check(Layout.portrait and is_equal_approx(pv.x, 720.0), "turning the screen upright switches to portrait, 720 wide like landscape is 720 high (%s)" % pv)
	check(hud.top_bar.box.vertical and hud.top_bar.get_global_rect().end.x <= pv.x + 0.5 and hud.top_bar.get_combined_minimum_size().x <= pv.x, "portrait: the top bar takes two rows and fits the width")
	var sr := hud.dock.panel.get_global_rect()
	check(absf(sr.end.y - pv.y) < 1.0 and absf(sr.size.x - pv.x) < 1.0 and sr.position.x < 0.5, "portrait: the sidebar is now a bar along the bottom")
	check(
			(
					not hud.dock.scroll.visible
					and hud.dock.tab_buttons[Dock.Tab.BUILD].is_visible_in_tree()
					and sr.size.y < 120.0
			),
			"it starts folded: just the handle and the tabs (%.0f px)" % sr.size.y,
	)
	var off := hud_buttons_on_screen(hud)
	check(off == "", "portrait: every button is on screen %s" % off)
	await tap(center(hud.dock.toggle_button))
	var open_r := hud.dock.panel.get_global_rect()
	check(hud.dock.scroll.visible and open_r.size.y > sr.size.y + 100.0 and absf(open_r.end.y - pv.y) < 1.0, "the chevron expands it from the bottom (%.0f px)" % open_r.size.y)
	check(open_r.position.y > hud.top_bar.get_global_rect().end.y + 200.0, "the open sheet leaves the map visible above it")
	await tap(center(hud.dock.toggle_button))
	check(not hud.dock.scroll.visible, "the chevron folds it again")
	await tap(center(hud.dock.tab_buttons[Dock.Tab.VILLAGE]))
	check(
			hud.dock.scroll.visible and hud.dock.pages[Dock.Tab.VILLAGE].visible,
			"tapping a tab opens the sheet on that page",
	)
	await tap(center(hud.dock.tab_buttons[Dock.Tab.VILLAGE]))
	check(not hud.dock.scroll.visible, "tapping the open tab folds the sheet")
	# Swipe the handle up to open, down to close.
	var hc := center(hud.dock.handle)
	mouse(hc, true)
	await frames(1)
	motion(hc + Vector2(0, -60), Vector2(0, -60))
	mouse(hc + Vector2(0, -80), false)
	await frames(3)
	check(hud.dock.scroll.visible, "swiping the handle up opens the sheet")
	hc = center(hud.dock.handle)
	mouse(hc, true)
	await frames(1)
	motion(hc + Vector2(0, 60), Vector2(0, 60))
	mouse(hc + Vector2(0, 80), false)
	await frames(3)
	check(not hud.dock.scroll.visible, "swiping it down folds the sheet")
	# Every button of every page can be scrolled into view inside the open sheet.
	hud.dock.set_sheet_open(true)
	var unreachable: Array[String] = []
	for tab: Dock.Tab in hud.dock.pages:
		if hud.dock.current_tab != tab:
			hud.dock.press_tab(tab)
		await frames(3)
		for b in buttons_in(hud.dock.pages[tab]):
			hud.dock.scroll.ensure_control_visible(b)
			await frames(2)
			var clip := hud.dock.scroll.get_global_rect().grow(0.5)
			if not clip.encloses(b.get_global_rect()) or not Rect2(Vector2.ZERO, pv).encloses(b.get_global_rect()):
				unreachable.append("%s:%s" % [Dock.Tab.find_key(tab), IconTokens.plain(b)])
	check(unreachable.is_empty() and hud.build_page.grid.columns == 2, "portrait: all dock buttons are reachable (two columns of entries) %s" % str(unreachable))
	# Placing a building folds the sheet out of the way; Cancel brings it back.
	hud.dock.press_tab(Dock.Tab.BUILD)
	await frames(3)
	check(hud.dock.scroll.visible, "back on the Build page")
	await tap(center(hud.build_page.buttons["watchtower"]))
	check(game.mode == Game.Mode.BUILD and not hud.dock.scroll.visible and hud.mode_controls.hint_panel.visible, "portrait: placing a building folds the sheet")
	var mp := hud.mode_controls.hint_panel.get_global_rect()
	check(Rect2(Vector2.ZERO, pv).encloses(mp) and mp.position.y >= hud.top_bar.get_global_rect().end.y, "the placement hint fits under the top bar")
	await tap(center(hud.mode_controls.cancel_button))
	check(game.mode == Game.Mode.NONE and hud.dock.scroll.visible, "Cancel brings the sheet back")
	# Selecting something folds the sheet; the info panel sits just above it.
	game.select(game.world.towers()[0])
	await frames(3)
	var ip := hud.info_panel.get_global_rect()
	check(not hud.dock.scroll.visible and ip.end.y <= hud.dock.panel.get_global_rect().position.y + 0.5 and ip.position.y > 0.0 and ip.end.x <= pv.x + 0.5, "portrait: a selection folds the sheet, its panel sits above it")
	await tap(center(hud.dock.toggle_button))
	check(hud.dock.scroll.visible and not hud.info_panel.visible, "opening the sheet closes the info panel")
	hud.dock.set_sheet_open(false)
	# Hero and trade panels fit, and only one of them is open at a time.
	await tap(center(hud.top_bar.hero_button))
	check(hud.hero_panel.visible and Rect2(Vector2.ZERO, pv).encloses(hud.hero_panel.get_global_rect()), "portrait: the hero panel fits the screen")
	await tap(center(hud.top_bar.materials_button))
	check(hud.trade_dialog.visible and not hud.hero_panel.visible and Rect2(Vector2.ZERO, pv).encloses(hud.trade_dialog.get_global_rect()), "portrait: the trade dialog fits and replaces the hero panel")
	hud.trade_dialog.close()
	off = hud_buttons_on_screen(hud)
	check(off == "", "portrait: still every button on screen %s" % off)
	var plog := hud.log_view.get_global_rect()
	check(absf(plog.size.x - (pv.x - 20.0)) < 1.5 and plog.end.y <= hud.dock.panel.get_global_rect().position.y + 0.5, "portrait: the log runs across the screen, just above the bottom bar")
	# A tablet held upright gets a wider portrait canvas.
	win.size = Vector2i(1536, 2048)
	await frames(4)
	check(Layout.portrait and hud_buttons_on_screen(hud) == "", "portrait tablet: everything fits (%s)" % get_viewport().get_visible_rect().size)
	# And back to landscape.
	win.size = land_size
	await frames(4)
	vp = get_viewport().get_visible_rect().size
	check(not Layout.portrait and not hud.top_bar.box.vertical and not hud.dock.handle.visible, "turning back gives the landscape layout")
	check(hud.dock.panel.visible and hud.dock.scroll.visible and absf(hud.dock.panel.get_global_rect().end.x - vp.x) < 1.0 and hud.dock.toggle_button.get_parent() == hud.dock, "the sidebar is back on the right with its toggle")
	check(hud.dock.toggle_button.get_global_rect().end.x <= hud.dock.panel.get_global_rect().position.x and hud_buttons_on_screen(hud) == "", "landscape: toggle beside the sidebar, every button on screen")
	hud.dock.select_tab(Dock.Tab.BUILD)
	game.waves.countdown = 99999.0

	# --- map -------------------------------------------------------------------
	var total := map.size * map.size
	var forest := map.count_terrain(MapData.Terrain.FOREST)
	var desert := map.count_terrain(MapData.Terrain.DESERT)
	var mountain := map.count_terrain(MapData.Terrain.MOUNTAIN)
	print("map %dx%d: %d spawns, forest %d%%, desert %d%%, mountain %d%%, road %d tiles" % [map.size, map.size, map.land_spawns().size(),
		100 * forest / total, 100 * desert / total, 100 * mountain / total, map.count_terrain(MapData.Terrain.ROAD)])
	check(map.size == 75, "map is 75x75")
	# Enemy config is complete and readable.
	var cfg_ok := true
	for kind in EnemyData.ids():
		var e := EnemyData.find(kind)
		cfg_ok = cfg_ok and e.display_name != "" and e.art != "" and e.hp > 0.0 and e.attack_cooldown > 0.0 and _is_behavior(e.behavior)
		cfg_ok = cfg_ok and ResourceLoader.exists("res://art/unit_%s.svg" % e.art) and (not e.corpse or ResourceLoader.exists("res://art/corpse_%s.svg" % e.art))
	check(cfg_ok, "every enemy kind has its name, art, HP, cooldown, a behavior script (an EnemyBehavior) and its art")
	var mix_ok := true
	for n in range(1, 16):
		var comp := Config.wave_composition(n)
		var in_wave := 0
		for k in comp:
			in_wave += comp[k]
		mix_ok = mix_ok and in_wave == Config.wave_size(n)
		for kind in EnemyData.wave_ids():
			if n < EnemyData.find(kind).wave_mix.from_wave and comp.has(String(kind)):
				mix_ok = false
	check(mix_ok, "wave mix adds up and nobody shows up before their first wave")
	check(not Config.wave_composition(4).has("witch") and Config.wave_composition(5).has("witch"), "witches first appear in wave %d" % EnemyData.find(&"witch").wave_mix.from_wave)
	check(not Config.wave_composition(2).has("orc") and Config.wave_composition(3).has("orc"), "orcs first appear in wave %d" % EnemyData.find(&"orc").wave_mix.from_wave)
	var gob := EnemyData.find(&"goblin")
	var orc := EnemyData.find(&"orc")
	var wit := EnemyData.find(&"witch") as WitchData
	check(orc.speed < gob.speed and orc.hp > gob.hp and orc.damage > gob.damage * 2.0, "orcs: slower, tougher, much harder hitting")
	check(orc.gold_on_kill > 0 and orc.collect.gold == 0 and orc.collect.food > gob.collect.food, "orcs: gold on kill only, more food when gathered")
	check(wit.hp < gob.hp and wit.damage == 0 and wit.gold_on_kill > gob.gold_on_kill and wit.collect.gold > gob.collect.gold and wit.collect.food <= gob.collect.food, "witches: frail, no melee, rich kill, a corpse with some gold and little food")
	check(is_equal_approx(wit.spell_cooldown, 2.0 * MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.COOLDOWN, 0)), "witch spell cycle is twice an archer's shot interval")
	Settings.difficulty = Settings.Difficulty.HARD
	var hard_hp := gob.scaled_hp()
	var hard_gold := gob.scaled_gold_on_kill()
	Settings.difficulty = Settings.Difficulty.NORMAL
	check(hard_hp > gob.scaled_hp() and hard_gold > gob.scaled_gold_on_kill(), "difficulty scales strength and loot (the scaled_* getters); cooldowns and ranges are read as they are")
	# (the zones in detail: tests/world_bot.gd)
	check(forest > total * 0.12 and forest < total * 0.7, "a good share of forest (%d%%)" % (100 * forest / total))
	check(desert <= total * Config.DESERT_MAX_SHARE + 1, "at most 20% steppe")
	var desert_near := false
	for y in map.size:
		for x in map.size:
			var t := Vector2i(x, y)
			var near := Vector2(t).distance_to(Vector2(game.player_village.center)) < Config.ZONE_FAIR_CLEAR
			if map.get_terrain(t) == MapData.Terrain.DESERT and near:
				desert_near = true
	check(not desert_near, "no steppe next to the village")
	check(mountain > 20, "mountain ranges")
	check(map.gates.all(func(g: Vector2i) -> bool: return map.is_road(g)), "gate tiles are dirt road")
	var layout_ok := true
	for p in MapData.standard_pieces(game.player_village.center):
		for t in MapData.piece_footprint(p):
			var b: Building = map.building_at(t)
			if b == null or b.kind != p["kind"]:
				layout_ok = false
	var hall := game.player_village.town_hall()
	check(layout_ok and hall != null and hall.tiles().size() == 4, "village matches Config.VILLAGE_LAYOUT, its 2x2 town hall included")
	var centre := game.player_village.center
	check(map.building_at(centre) == null and map.is_village_path(centre) and game.world.pathing.is_walkable(centre), "the village centre is the free middle of the path cross")
	check(map.gates.size() == 4, "4 gates")
	check(map.land_spawns().size() >= Config.SP_SPAWNS.x - 1, "edge spawns around the map (%d)" % map.land_spawns().size())
	var all_reach := true
	for s in map.land_spawns():
		if game.world.pathing.enemy_distance(s) >= Pathing.UNREACHABLE:
			all_reach = false
	check(all_reach, "every edge spawn reaches a gate by road")
	var road_in_village := false
	for y in range(map.village_rect.position.y + 1, map.village_rect.end.y - 1):
		for x in range(map.village_rect.position.x + 1, map.village_rect.end.x - 1):
			road_in_village = road_in_village or map.is_road(Vector2i(x, y))
	check(not road_in_village, "no road inside the village walls")
	var route := game.world.pathing.enemy_route(map.land_spawns()[0], RandomNumberGenerator.new())
	check(map.gates.has(route[-1]) and route.all(func(t: Vector2i) -> bool: return map.is_road(t) or map.gates.has(t)), "enemy route stays on roads and ends at a gate")

	# --- start state -----------------------------------------------------------
	check(game.population.count() == 4 and game.population.cap() == 9, "4 civilians, 9 huts")
	check(civs("builder").size() == 1 and civs("farmer").size() == 1 and civs("forester").size() == 1 and civs("explorer").size() == 1, "one builder, farmer, forester, explorer")
	var start_farms := game.world.buildings.filter(func(b: Building) -> bool: return b is Farm)
	var start_farm: Farm = start_farms[0] if start_farms.size() == 1 else null
	var start_camps := game.world.buildings.filter(func(b: Building) -> bool: return b is WorkerCamp)
	check(start_farm != null and start_farm.complete and start_camps.size() == 1 and start_camps[0].complete, "a farm and a worker camp stand near the village from the start")
	var start_camp: WorkerCamp = start_camps[0] if not start_camps.is_empty() else null
	check(start_camp != null and Vector2(start_camp.tile).distance_to(Vector2(game.player_village.center)) < 10.0 and game.construction._trees_near(start_camp.tile, 5) >= 6, "the starting camp is close to the village, by the trees")
	_check_start_farm_soil()
	check(game.economy.amount("materials") == Config.START_MATERIALS and game.economy.amount("gold") == Config.START_GOLD, "the starting buildings were free")
	check(start_farm != null and start_farm.worker == civs("farmer")[0] and start_camp != null and start_camp.worker == civs("forester")[0], "the starting farmer and forester work there")
	# Keep material income out of the exact economy checks below; the camp
	# section puts this forester back to work.
	game.population.unassign_forester(start_camp)
	check(residency_ok(), "each starting villager lives in its own hut")
	# --- the player's village ------------------------------------------------------
	var pvil := game.player_village
	check(game.villages.size() == 1 and game.villages[0] == pvil and pvil.village_name == "Veliron's Outpost" and pvil.is_local(), "single player: one village, the player's")
	check(game.economy == pvil.economy and game.population == pvil.population and game.army == pvil.army and game.construction == pvil.construction and game.hero == pvil.hero and game.events == pvil.events, "the game's economy, population, army, construction, hero and log are the village's")
	check(game.world.buildings.all(func(b: Building) -> bool: return b.village == pvil) and game.workers().all(func(c: Civilian) -> bool: return c.village == pvil), "every building, villager and the hero belong to the village")
	check(pvil.is_standing() and not pvil.fallen and pvil.intact_huts().size() == game.population.cap(), "the village is standing")
	check(civs("farmer")[0].label() == "farmer 1" and game.world.towers()[0].label() == "wall tower 1"
			and game.player_village.huts()[0].label() == "hut 1",
			"entities are numbered per kind for the log (farmer 1, wall tower 1, hut 1)")
	check(game.events.shown_level == EventLog.Level.INFO and hud.log_view.lines().all(func(t: String) -> bool: return not logged(t, EventLog.Level.DEBUG)), "the log shows Info and up at the start")
	check(logged("assign farmer 1 to farm 1 (automatic)", EventLog.Level.DEBUG) and logged("farmer 1 moves into hut", EventLog.Level.DEBUG), "debug log: villagers moving in and being assigned")
	# --- hero at the start ---------------------------------------------------------
	var hero := game.hero
	check(hero != null and hero.grid_pos.distance_to(Vector2(game.player_village.center)) < 0.1 and hero.visible, "the hero starts in the village centre")
	check(hero.mode == Hero.Mode.PROTECT and hero.xp == 0 and is_equal_approx(hero.hp, HeroData.instance().hp_at(0)), "the hero starts in Protect mode with 0 XP and full HP")
	check(not game.population.civilians.has(hero) and game.population.count() == 4, "the hero doesn't count as a villager")
	check(hud.top_bar.hero_button.is_visible_in_tree() and IconTokens.plain(hud.top_bar.hero_button) == "XP 0" and hud.top_bar.hero_button.icon == Art.tex("icon_hero"), "top bar shows the hero button with her XP")
	await tap(center(hud.top_bar.hero_button))
	check(hud.hero_panel.visible and hud.hero_panel.mode_word.text == "protecting" and hud.hero_panel.mode_icon.texture == Art.tex("mode_protect"), "tapping the hero button opens her panel: \"Hero: protecting\" with the shield")
	var shown := hud.hero_panel.mode_buttons.values().filter(func(b: Button) -> bool: return b.visible)
	check(shown.size() == Hero.Mode.size() - 1 and not hud.hero_panel.mode_buttons[Hero.Mode.SUPPORT].visible and shown.all(func(b: Button) -> bool: return b.text == "" and b.icon != null), "one icon button per mode (no Support in single player)")
	check(Hero.Mode.values().all(func(m: Hero.Mode) -> bool: return hud.hero_panel.mode_buttons[m].icon == Art.tex(HeroModeData.of(m).icon)), "each mode's button shows its HeroModeData icon")
	var seen_modes: Array[String] = []
	var words: Array[String] = []
	for i in [Hero.Mode.BUILD, Hero.Mode.EXPLORE, Hero.Mode.GATHER, Hero.Mode.TRAIN, Hero.Mode.REST, Hero.Mode.PROTECT]:
		await tap(center(hud.hero_panel.mode_buttons[i]))
		seen_modes.append(hero.mode_name())
		words.append(hud.hero_panel.mode_word.text)
	check(seen_modes == ["Build", "Explore", "Gather", "Train", "Rest", "Protect"] and words == ["building", "exploring", "gathering", "training", "resting", "protecting"], "tapping a mode's icon sets it; the title names it (%s)" % str(words))
	check(hud.hero_panel.mode_buttons[Hero.Mode.PROTECT].has_theme_stylebox_override("normal") and not hud.hero_panel.mode_buttons[Hero.Mode.REST].has_theme_stylebox_override("normal"), "the current mode's icon is framed")
	var col := hud.hero_panel.mode_buttons[Hero.Mode.PROTECT].get_parent()
	check(col.get_index() < hud.hero_panel.level_button.get_index() and hud.hero_panel.stats.get_index() < col.get_index() and hud.hero_panel.goto_button.get_index() == hud.hero_panel.goto_button.get_parent().get_child_count() - 1, "order: stats, mode icons, level up, ..., Go to hero last")
	hero.set_mode(Hero.Mode.TRAIN)
	hud.hero_panel.refresh()
	check(hud.hero_panel.train_label.visible and "Training Grounds" in hud.hero_panel.train_label.text and "Training Grounds" in hud.hero_panel.mode_hint.text, "Train mode says it needs training grounds")
	hero.set_mode(Hero.Mode.PROTECT)
	game.camera.focus(game.camera.position + Vector2(900, 400))
	await tap(center(hud.hero_panel.goto_button))
	check(game.camera.position.distance_to(hero.position) < 2.0, "'Go to hero' centres the camera on her")
	await tap(center(hud.hero_panel.close_button))  # (X, at the end of the title row)
	check(not hud.hero_panel.visible, "the hero panel closes")
	bench_hero(true)
	var wall_towers := game.world.towers().filter(func(t: Tower) -> bool: return t.kind == "wall_tower")
	check(wall_towers.size() == 4 and wall_towers.all(func(t: Tower) -> bool: return t.garrison == null), "4 unmanned wall towers")
	var o := game.player_village.rect.position
	check(game.world.pathing.astar.is_point_solid(o + Vector2i(0, 1)) and not game.world.pathing.astar.is_point_solid(o + Vector2i(Config.VILLAGE_HALF, 0)), "walls block, gates don't")
	var some_forest: Vector2i = map.props.keys().filter(func(t: Vector2i) -> bool: return map.is_forest(t))[0]
	var some_mountain: Vector2i = map.props.keys().filter(func(t: Vector2i) -> bool: return map.is_mountain(t))[0]
	check(game.world.pathing.astar.is_point_solid(some_forest) and game.world.pathing.astar.is_point_solid(some_mountain), "forest and mountains block villagers")
	var vc := game.player_village.center
	check(start_farm != null and maxi(absi(start_farm.tile.x - vc.x), absi(start_farm.tile.y - vc.y)) <= Config.START_BUILDING_RADIUS, "the starting farm stands within START_BUILDING_RADIUS of the centre")
	# A farm's nine tiles on buildable ground that has no fertility (§4.1).
	var barren_tile: Vector2i = Vector2i(-1, -1)
	for i in total:
		var bt := Vector2i(i % map.size, i / map.size)
		var barren := Building.footprint(bt, BuildingData.find("farm").size).all(func(f: Vector2i) -> bool:
			return map.buildable_at(f) and map.ground_at(f).fertility == 0.0)
		if barren:
			barren_tile = bt
			break
	game.fog.reveal(Vector2(barren_tile), 2.0)
	game.economy.add("materials", 1000)
	var barren_err := game.construction.placement_error("farm", barren_tile)
	check(barren_err == "Too little fertile ground here", "no farms on barren ground (%s)" % barren_err)
	check(game.construction.placement_error("watchtower", some_mountain) != "", "nothing on mountains")
	game.economy.add("materials", -1000)
	var explored0 := game.fog.explored_count()
	check(explored0 > 50 and explored0 < 300, "fog of war around the village (%d tiles explored)" % explored0)

	Engine.time_scale = 6.0

	# --- explorer ---------------------------------------------------------------
	await wait(25.0)
	var explored1 := game.fog.explored_count()
	check(explored1 > explored0 + 15, "explorer reveals the map (%d -> %d)" % [explored0, explored1])
	# Surveillance: explored land near the (unmanned) village isn't watched;
	# land around a villager outside is.
	var ex0: Explorer = civs("explorer")[0]
	check(not game.fog.is_watched(game.player_village.center + Vector2i(0, -6)) or not ex0.at_home, "explored land without observers is only darkened")
	# Buildings watch their surroundings: huts and gates as far as their data's sight.
	var hut_sight := BuildingData.find(BuildingData.HUT).sight
	var gate_sight := BuildingData.find(BuildingData.GATE).sight
	var hut_ok := true
	var gate_ok := true
	for y in map.size:
		for x in map.size:
			var t := Vector2i(x, y)
			if not map.is_explored(t):
				continue
			for h in game.player_village.intact_huts():
				if Vector2(t).distance_to(Vector2(h.tile)) <= hut_sight and not map.is_watched(t):
					hut_ok = false
			for g in map.gates:
				if Vector2(t).distance_to(Vector2(g)) <= gate_sight and not map.is_watched(t):
					gate_ok = false
	check(hut_ok, "every tile within %d of a hut is under surveillance" % int(hut_sight))
	check(gate_ok, "every tile within %d of an (unmanned) gate is under surveillance" % int(gate_sight))
	if not ex0.at_home:
		check(game.fog.is_watched(ex0.current_tile()), "land around a villager outside is under surveillance")

	# --- construction: watchtower ------------------------------------------------
	var mats := game.economy.amount("materials")
	var spot := find_spot("watchtower", game.player_village.center + Vector2i(0, -5))
	check(spot != Vector2i(-1, -1), "found a spot for a watchtower")
	check(game.construction.placement_error("watchtower", Vector2i(25, 25)) != "", "can't build inside the village")
	var road_tile: Vector2i = open_gate() + (open_gate() - game.player_village.center).sign()
	check(game.construction.placement_error("watchtower", road_tile) != "", "can't build on a road")
	# Place it through the real UI: Build tab button, then tap the tile.
	await tap(center(hud.build_page.buttons["watchtower"]))
	check(game.mode == Game.Mode.BUILD, "build button enters build mode")
	await tap(screen(Iso.tile_to_world(spot)))
	var watchtower: Tower = map.building_at(spot)
	check(watchtower != null and not watchtower.complete, "tap placed a construction site")
	check(game.economy.amount("materials") == mats - 30, "watchtower cost 30 materials")
	game.cancel_mode()
	var builder: Builder = civs("builder")[0]
	await require_until(func() -> bool: return builder.state == Builder.State.TO_SITE or builder.state == Builder.State.BUILDING, 10.0)
	check(builder.visible and builder.site == watchtower, "builder leaves the village for the site")
	var done := await wait_until(func() -> bool: return watchtower.complete, 60.0)
	check(done, "builder completes the watchtower")
	check(game.world.pathing.astar.is_point_solid(spot), "finished tower blocks walking")
	await require_until(func() -> bool: return builder.at_home, 30.0)
	check(builder.at_home, "builder walks back home")

	# --- trade + farm -------------------------------------------------------------
	var gold := game.economy.amount("gold")
	var m_amount: int = Config.EMERGENCY_TRADE_AMOUNT[Economy.Res.MATERIALS]
	var m_gold: int = Config.EMERGENCY_TRADE_GOLD[Economy.Res.MATERIALS]
	var f_amount: int = Config.EMERGENCY_TRADE_AMOUNT[Economy.Res.FOOD]
	var f_gold: int = Config.EMERGENCY_TRADE_GOLD[Economy.Res.FOOD]
	await tap(center(hud.top_bar.materials_button))
	check(
			hud.trade_dialog.visible and hud.trade_dialog.good == Economy.Res.MATERIALS,
			"tapping materials opens emergency trading for material",
	)
	await tap(center(hud.trade_dialog.bundle_buttons[0]))
	check(game.economy.amount("gold") == gold - m_gold and game.economy.amount("materials") == mats - 30 + m_amount, "bought %d materials for %d gold" % [m_amount, m_gold])
	var food_had := game.economy.amount("food")
	await tap(center(hud.top_bar.food_button))
	check(hud.trade_dialog.visible and hud.trade_dialog.good == Economy.Res.FOOD, "tapping food switches it to food")
	await tap(center(hud.trade_dialog.bundle_buttons[0]))
	check(game.economy.amount("gold") == gold - m_gold - f_gold and game.economy.amount("food") >= food_had + f_amount - 1.0, "bought %d food for %d gold" % [f_amount, f_gold])
	await tap(center(hud.top_bar.food_button))
	check(not hud.trade_dialog.visible, "tapping food again closes it")
	# The starting farm took the plot next to the walls: clear the trees off the
	# nearest other 3x3 patch of grass / forest (as foresters would).
	game.fog.reveal(Vector2(game.player_village.center), 12.0)
	var patch := Vector2i(-1, -1)
	var patch_d := INF
	for y in range(-10, 11):
		for x in range(-10, 11):
			var pc := game.player_village.center + Vector2i(x, y)
			var fits := true
			for t in Building.footprint(pc, 3):
				fits = fits and map.is_explored(t) and not map.in_village(t) and map.building_at(t) == null and map.get_terrain(t) in [MapData.Terrain.GRASS, MapData.Terrain.FOREST]
			if fits and Vector2(pc - game.player_village.center).length() < patch_d:
				patch_d = Vector2(pc - game.player_village.center).length()
				patch = pc
	if patch != Vector2i(-1, -1):
		for t in Building.footprint(patch, 3):
			if game.world.is_tree(t):
				game.world.remove_tree(t)
	var farm_spot := find_spot("farm", game.player_village.center + Vector2i(5, 0))
	check(farm_spot != Vector2i(-1, -1), "found a 3x3 farm spot")
	var before_farm := game.economy.amount("materials")
	var farm: Farm = game.construction.place("farm", farm_spot)
	check(farm != null and before_farm - game.economy.amount("materials") == BuildingData.find(&"farm").cost.materials, "farm placed for 50 materials")
	check(game.construction.placement_error("watchtower", farm_spot + Vector2i(1, 1)) != "", "farm occupies its 3x3 footprint")
	done = await wait_until(func() -> bool: return farm.complete, 90.0)
	check(done, "builder completes the farm")
	check(farm.worker == null and game.population.free_farmers().is_empty(), "the new farm stays empty: the only farmer works the starting farm")
	game.economy.add("food", 100)
	var farmer: Farmer = game.population.recruit("farmer")
	check(farmer != null and farm.worker == farmer and farmer.farm == farm, "a farmer bought now goes straight to the empty farm")
	check(not game.population.assign_farmer(farm), "a farm holds only one farmer")
	var spare: Farmer = game.population.recruit("farmer")
	check(spare != null and spare.farm == null, "with every farm worked, another farmer stays idle")
	check(game.population.vacant_workplaces("builder").is_empty() and game.population.vacant_workplaces("farmer").is_empty(), "roles without a workplace get none")
	var food_before := game.economy.amount("food")
	var got_food := await wait_until(func() -> bool: return farmer.state == Farmer.State.RETURNING and farmer.carrying > 0, 90.0)
	check(got_food, "farmer harvests food at the farm")
	var carried := farmer.carrying
	var f0 := game.economy.amount("food")
	await require_until(func() -> bool: return farmer.at_home, 60.0)
	check(logged("%s brings %d food home" % [farmer.label(), carried], EventLog.Level.DEBUG) and game.economy.amount("food") > f0 - 5.0, "farmer delivers food home (+%d)" % carried)
	check(food_before > 0.0, "upkeep leaves food positive so far")

	# --- light stone --------------------------------------------------------------------
	game.economy.add("materials", 500)
	var ls_spot := find_spot("lightstone", game.player_village.center + Vector2i(0, 7))
	var ls: LightStone = game.construction.place("lightstone", ls_spot)
	check(ls != null, "light stone placed")
	await require_until(func() -> bool: return ls.complete, 90.0)
	check(ls.complete and game.world.pathing.astar.is_point_solid(ls_spot), "builder raises the light stone (it blocks walking)")
	await wait(0.5)
	var lit := true
	for y in range(-6, 7):
		for x in range(-6, 7):
			var t := ls_spot + Vector2i(x, y)
			if map.is_explored(t) and Vector2(x, y).length() <= ls.building_data().sight and not map.is_watched(t):
				lit = false
	check(lit, "light stone keeps %.1f tiles under surveillance without anyone in it" % ls.building_data().sight)
	var ls_building: Building = ls
	check(not (ls_building is Tower) and game.army.station_error(null, game.world.pick_building(ls.position + Vector2(0, -40)) as Tower) != "", "nobody can be stationed on a light stone")

	# --- worker camp & forester ----------------------------------------------------------
	var camp_spot := Vector2i(-1, -1)
	var best_trees := 0
	for y in map.size:
		for x in map.size:
			var t := Vector2i(x, y)
			if game.construction.placement_error("camp", t) != "":
				continue
			var n := 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					if game.world.is_tree(t + Vector2i(dx, dy)) and map.is_explored(t + Vector2i(dx, dy)):
						n += 1
			if n > best_trees and not game.world.pathing.find_path(game.player_village.center, t).is_empty():
				best_trees = n
				camp_spot = t
	var camp: WorkerCamp = game.construction.place("camp", camp_spot)
	check(camp != null, "worker camp placed near the forest (%d trees around)" % best_trees)
	var idle_fo: Forester = civs("forester")[0]
	check(idle_fo.camp == null and start_camp.worker == null, "the starting forester is idle (unassigned earlier)")
	await require_until(func() -> bool: return camp.complete, 90.0)
	check(camp.complete, "builder puts up the worker camp")
	check(camp.worker == idle_fo, "a finished camp takes the idle forester right away")
	game.economy.add("food", 100)
	var new_fo: Forester = game.population.recruit("forester")
	check(new_fo != null and start_camp.worker == new_fo, "a forester bought now goes to the empty starting camp")
	var fo: Forester = camp.worker
	check(not game.population.assign_forester(camp), "a camp holds only one forester")
	await require_until(func() -> bool: return fo.state == Forester.State.CHOPPING, 90.0)
	var the_tree := fo.tree
	check(fo.state == Forester.State.CHOPPING and game.world.is_tree(the_tree), "forester walks from the camp to a tree and chops it")
	_check_chop_times(the_tree)
	var mats0 := game.economy.amount("materials")
	await require_until(func() -> bool: return fo.state == Forester.State.AT_CAMP, 60.0)
	check(game.economy.amount("materials") >= mats0 + Config.FORESTER_MATERIAL_PER_TRIP, "back at the camp, the forester delivers building material")
	check(game.world.is_tree(the_tree) and game.world.tree_progress(the_tree) > 0.0, "the tree is partly chopped (%d%%)" % int(100 * game.world.tree_progress(the_tree)))
	await require_until(func() -> bool: return fo.state == Forester.State.CHOPPING, 60.0)
	check(fo.tree == the_tree, "the forester returns to the same tree")
	game.world._chopped[the_tree] = game.world.tree_chop_time(the_tree) - 0.3
	await require_until(func() -> bool: return not game.world.is_tree(the_tree), 10.0)
	check(map.get_terrain(the_tree) == MapData.Terrain.GRASS and game.world.pathing.is_walkable(the_tree), "a felled tree leaves walkable meadow")
	await require_until(func() -> bool: return fo.state == Forester.State.CHOPPING, 90.0)
	check(fo.tree != the_tree and game.world.is_tree(fo.tree), "the forester moves on to the next tree")
	game.population.unassign_forester(camp)

	# --- army: recruit + drag & drop onto a wall tower ------------------------------
	game.economy.add("gold", 500)
	hud.dock.select_tab(Dock.Tab.ARMY)
	await frames(2)
	var gold2 := game.economy.amount("gold")
	await tap(center(hud.army_page.recruit_buttons["archer"]))
	check(game.army.reserve().size() == 1 and game.economy.amount("gold") == gold2 - 40, "archer recruited for 40 gold")
	await frames(2)
	var card: Button = hud.army_page.cards[0]
	var wt: Tower = wall_towers[0]
	var target := screen(wt.position + Vector2(0, -50))
	var start := center(card)
	mouse(start, true)
	await frames(1)
	var steps := 8
	for i in range(1, steps + 1):
		motion(start.lerp(target, float(i) / steps))
		await frames(1)
	mouse(target, false)
	await frames(2)
	check(wt.incoming != null and wt.garrison == null, "dragged archer marches out (not instantly on the tower)")
	check(game.army.reserve().is_empty() and game.army.walking().size() == 1, "marching archer has left the reserve")
	check(not game.fog.is_watched(wt.tile + Vector2i(-3, -3)) or game.army.walking().size() == 1, "unmanned wall tower doesn't watch")
	var arrived := await wait_until(func() -> bool: return wt.garrison != null, 30.0)
	check(arrived, "archer reaches the wall tower and mans it")
	await frames(2)
	check(game.fog.is_watched(wt.tile + Vector2i(-3, -3)), "a manned tower keeps its whole range under surveillance")
	# Tap mode: tap a card, then tap the new watchtower.
	await tap(center(hud.army_page.recruit_buttons["archer"]))
	await frames(2)
	card = hud.army_page.cards[0]
	await tap(center(card))
	check(game.mode == Game.Mode.STATION, "tapping a reserve card enters station mode")
	await tap(screen(watchtower.position + Vector2(0, -40)))
	check(watchtower.incoming != null, "tap-to-station sends an archer to the watchtower")
	await require_until(func() -> bool: return watchtower.garrison != null, 60.0)
	check(watchtower.garrison != null, "archer arrives at the watchtower")
	var unit := watchtower.garrison
	# Withdraw: the archer walks home before it's back in the reserve.
	game.army.unstation(unit)
	check(watchtower.garrison == null and unit.state == MilitaryUnit.State.RETURNING and not game.army.reserve().has(unit), "withdrawn archer walks home first")
	await require_until(func() -> bool: return unit.state == MilitaryUnit.State.RESERVE, 60.0)
	check(game.army.reserve().has(unit), "withdrawn archer is back in the reserve")
	game.army.station(unit, watchtower)
	await require_until(func() -> bool: return watchtower.garrison != null, 60.0)
	check(game.army.upgrade(unit) and unit.level == 1, "archer upgraded with gold")

	# --- stationed units: tap to select, drag & drop to move or withdraw ----------
	var wa: MilitaryUnit = wt.garrison
	var t2: Tower = wall_towers[1]
	await tap(unit_on(wt))
	check(game.selected_unit == wa and hud.info_panel.visible and hud.info_panel.title.text == "Archer", "tapping the archer on its tower selects the unit, not the tower")
	var ulabels: Array = []
	for b in buttons_in(hud.info_panel.actions):
		ulabels.append(IconTokens.plain(b))
	check(ulabels.any(func(l: String) -> bool: return l.begins_with("Upgrade")) and "Withdraw" in ulabels, "the unit panel offers Upgrade and Withdraw (%s)" % str(ulabels))
	await tap(screen(wt.position + Vector2(0, -6)))
	check(game.selected == wt and game.selected_unit == null, "tapping the tower itself still selects the tower")
	game.deselect()
	var to2 := screen(t2.position + Vector2(0, -40))
	check(not hud.is_over_ui(to2) and not hud.is_over_ui(unit_on(wt)), "(both towers are on screen)")
	await drag(unit_on(wt), to2, false)
	check(hud.drag_feedback.ghost.visible and wt._unit_sprite.modulate.a < 0.5, "dragging: the unit follows the pointer, dimmed on its old post")
	check(not game.world.overlay._targets.is_empty() and game.world.overlay._hover == t2.tiles() and game.world.overlay._arrow, "dragging: free posts light up, the one under the pointer in green, with an arrow")
	check(hud.drag_feedback.ghost.modulate.g > hud.drag_feedback.ghost.modulate.r, "the unit image turns green over a free post")
	mouse(to2, false)
	await frames(2)
	check(wa.state == MilitaryUnit.State.MARCHING and wa.post == t2 and wt.garrison == null and t2.incoming == wa, "dropped on a free tower, the unit walks over from its old post")
	check(not hud.drag_feedback.ghost.visible and game.world.overlay._targets.is_empty() and wt._unit_sprite.modulate.a == 1.0, "the drag preview is gone after the drop")
	await require_until(func() -> bool: return t2.garrison == wa, 60.0)
	check(t2.garrison == wa and wa.state == MilitaryUnit.State.STATIONED, "it takes up the new post")
	check(logged("drag %s from %s to %s" % [wa.label(), wt.label(), t2.label()], EventLog.Level.DEBUG), "debug log: the drag & drop move")
	# Onto a unit on another post that fits both: they swap, two curved arrows back and forth.
	var wto := screen(watchtower.position + Vector2(0, -40))
	await drag(unit_on(t2), wto, false)
	var ov := game.world.overlay
	check(ov._arrow and ov._swap and ov._hover == watchtower.tiles() and ov._arrow_to.distance_to(game._figure_pos(unit)) < 1.0, "dragging onto a unit it can swap with: two arrows between the two units")
	mouse(wto, false)
	await frames(2)
	check(wa.state == MilitaryUnit.State.MARCHING and wa.post == watchtower and unit.state == MilitaryUnit.State.MARCHING and unit.post == t2, "dropped on a manned tower: the two units swap posts")
	check(not ov._swap and not ov._arrow, "the swap arrows are gone after the drop")
	await require_until(func() -> bool: return t2.garrison == unit and watchtower.garrison == wa, 60.0)
	check(t2.garrison == unit and watchtower.garrison == wa, "each takes up the other's post")
	check(logged("drag %s from %s onto %s on %s (swap)" % [wa.label(), t2.label(), unit.label(), watchtower.label()], EventLog.Level.DEBUG), "debug log: the drag & drop swap")
	game.command("swap_units", {"unit": wa.nid, "other": unit.nid})
	await require_until(func() -> bool: return t2.garrison == wa and watchtower.garrison == unit, 60.0)
	# Onto bare ground: nothing happens.
	var bare := Vector2i(-1, -1)
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var bt := t2.tile + Vector2i(dx, dy)
			if bare == Vector2i(-1, -1) and absi(dx) + absi(dy) >= 3 and map.building_at(bt) == null and game.world.pick_building(Iso.tile_to_world(bt)) == null and not hud.is_over_ui(screen(Iso.tile_to_world(bt))):
				bare = bt
	await drag(unit_on(t2), screen(Iso.tile_to_world(bare)))
	check(wa.post == t2 and t2.garrison == wa and wa.state == MilitaryUnit.State.STATIONED, "dropped on open ground: nothing happens")
	# Onto the dock: withdraw.
	var dock_at := hud.dock.panel.get_global_rect().get_center()
	await drag(unit_on(t2), dock_at, false)
	check(hud.drag_feedback.dock_hint.visible and hud.dock.panel.modulate != Color.WHITE, "over the sidebar it offers to withdraw the unit")
	mouse(dock_at, false)
	await frames(2)
	check(wa.state == MilitaryUnit.State.RETURNING and t2.garrison == null, "dropped on the sidebar, the unit is withdrawn")
	await require_until(func() -> bool: return wa.state == MilitaryUnit.State.RESERVE, 60.0)
	game.army.station(wa, wt)
	await require_until(func() -> bool: return wt.garrison == wa, 60.0)
	# --- commands: every player action is a checked, serialisable command -----------
	var bad := game.command("launch_rockets")
	check(not bad["ok"] and "Unknown" in bad["error"], "an unknown command is refused")
	check(not game.command("withdraw_unit", {"unit": 999999})["ok"] and not game.command("upgrade_tower", {})["ok"], "commands naming nothing (bad or missing ids) are refused")
	# Each names a real entity, but of another kind than the command takes.
	var wrong_kind := {
		"upgrade_tower": {"building": wa.nid},
		"withdraw_unit": {"unit": watchtower.nid},
		"attack_camp": {"camp": watchtower.nid},
		"restore_ruin": {"ruin": watchtower.nid},
		"assign_miner": {"mine": watchtower.nid},
		"unassign_miner": {"mine": watchtower.nid},
		"retire_villager": {"civilian": wa.nid},
	}
	var accepted: Array[String] = []
	for type: String in wrong_kind:
		if game.command(type, wrong_kind[type])["ok"]:
			accepted.append(type)
	check(accepted.is_empty(), "commands naming an entity of the wrong kind are refused (accepted: %s)" % [accepted])
	var other: Village = Village.new()
	other.create(game, 1, "Elsewhere", Color.RED)
	add_child(other)
	watchtower.village = other
	var foreign := game.command("upgrade_tower", {"building": watchtower.nid})
	watchtower.village = pvil
	unit.village = other
	var foreign_unit := game.command("upgrade_unit", {"unit": unit.nid})
	unit.village = pvil
	check(not foreign["ok"] and not foreign_unit["ok"], "a village can't give orders for another village's tower or unit (%s / %s)" % [foreign["error"], foreign_unit["error"]])
	var speed_other := game.commands.submit(other, "set_speed", {"index": 1})
	check(not speed_other["ok"] and speed_other["error"] == "The host sets the speed" and is_equal_approx(Engine.time_scale, 6.0), "only the host sets the game speed")
	other.queue_free()
	var mat_c0 := game.economy.amount("materials")
	var rb := game.command("emergency_buy", {"good": "materials", "bundles": 1})
	check(rb["ok"] and game.economy.amount("materials") == mat_c0 + Config.EMERGENCY_TRADE_AMOUNT[Economy.Res.MATERIALS], "a valid command is applied")
	var plain := cmd_log.all(func(c: Array) -> bool: return bytes_to_var(var_to_bytes(c[1])) == c[1] and not c[1].values().any(func(x) -> bool: return x is Object))
	check(not cmd_log.is_empty() and plain, "command arguments are plain data that survive serialisation (%d commands so far)" % cmd_log.size())

	# Man the other wall towers too.
	for t in wall_towers.slice(1):
		game.army.station(game.army.recruit("archer"), t)
	await require_until(func() -> bool: return wall_towers.all(func(t: Tower) -> bool: return t.garrison != null), 60.0)
	check(wall_towers.all(func(t: Tower) -> bool: return t.garrison != null), "all wall towers manned")
	# Balance comes later: make the defence sturdy so the rest of the run is deterministic.
	game.economy.add("gold", 20000)
	for u in game.army.units:
		while u.can_upgrade() and game.army.upgrade(u):
			pass

	# --- waves ----------------------------------------------------------------------
	var gold3 := game.economy.amount("gold")
	game.waves.countdown = 2.0
	var started := await wait_until(func() -> bool: return game.waves.wave == 1, 5.0)
	check(started and game.waves.in_progress(), "wave 1 starts by itself when the timer runs out")
	var warned := await wait_until(func() -> bool: return not game.world.warnings.spots.is_empty(), 20.0)
	check(warned, "early wave on normal: a red warning light marks where hidden enemies are headed")
	if warned:
		var wspot: Vector2 = game.world.warnings.spots[0]
		var near_watched := false
		var near_unwatched := false
		for d in [Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
			var t := Vector2i((wspot + d).round())
			near_watched = near_watched or game.fog.is_watched(t)
			near_unwatched = near_unwatched or not game.fog.is_watched(t)
		check(near_watched and near_unwatched, "the light sits on the edge between hidden and watched land")
	Settings.difficulty = Settings.Difficulty.HARD
	check(not game.world.warnings.enabled(), "no warning lights on hard")
	Settings.difficulty = Settings.Difficulty.EASY
	check(game.world.warnings.enabled(), "warning lights on easy")
	Settings.difficulty = Settings.Difficulty.NORMAL
	var real_wave := game.waves.wave
	game.waves.wave = Config.WARNING_LIGHT_WAVES + 1
	check(not game.world.warnings.enabled(), "no warning lights after wave %d" % Config.WARNING_LIGHT_WAVES)
	game.waves.wave = real_wave
	await frames(2)
	check(hud.top_bar.enemies_label.text == str(game.waves.enemies_left()) and game.waves.enemies_left() == Config.wave_size(1), "HUD shows the enemy count (%s)" % hud.top_bar.enemies_label.text)
	var cleared := await wait_until(func() -> bool: return not game.waves.in_progress(), 240.0)
	check(cleared, "wave 1 ends")
	print("  wave 1: gold %d -> %d, civilians %d, huts %d" % [gold3, game.economy.amount("gold"), game.population.count(), game.population.cap()])

	# --- event log & settings dialog ---------------------------------------------------
	var ev := game.events
	var cd0 := game.waves.countdown  # (restored below for the countdown check)
	await frames(2)
	check(logged("Wave 1 begins", EventLog.Level.INFO) and hud.log_view.lines().has("Wave 1 is over"), "the log shows the wave starting and ending at Info level (%s)" % str(hud.log_view.lines()))
	check(logged("killed goblin", EventLog.Level.DEBUG) and not hud.log_view.lines().any(func(t: String) -> bool: return t.begins_with("killed")), "kills are logged at debug level, hidden at Info")
	var lr := hud.log_view.get_global_rect()
	var vpl := get_viewport().get_visible_rect().size
	check(lr.position.x < 12.0 and absf(lr.end.y - (vpl.y - 10.0)) < 1.5 and lr.size.y <= EventLog.MAX_SHOWN * hud.log_view.line_height + 1.0, "the log sits bottom left with a capped height (%s)" % lr)
	check(hud.log_view.mouse_filter == Control.MOUSE_FILTER_IGNORE and hud.log_view.get_class() == "VBoxContainer" and hud.log_view.get_children().all(func(l: Label) -> bool: return (l.get_theme_color("font_color") as Color).a < 0.85), "the log is bare, see-through text that never catches taps")
	for i in 12:
		ev.info("test info line %d, long enough to need most of the width of the field" % i)
	game.select(game.world.towers()[0])
	hud.hero_panel.visible = true
	hud.hero_panel.refresh()
	await frames(3)
	var lb := hud.log_view.get_global_rect()
	check(not lb.intersects(hud.info_panel.get_global_rect()) and not lb.intersects(hud.hero_panel.get_global_rect()) and hud.log_view.clip_contents, "a full log stays clear of the info and hero panels")
	check(hud.log_view.get_children().all(func(l: Label) -> bool: return not l.visible or lb.encloses(l.get_global_rect().grow(-0.5))), "log lines never spill out of the log field")
	hud.hero_panel.visible = false
	game.deselect()
	await frames(2)
	for i in 25:
		ev.debug("test debug %d" % i)
	ev.important("test important")
	var n_debug := ev.entries.filter(func(e: Dictionary) -> bool: return e["level"] == EventLog.Level.DEBUG).size()
	check(n_debug == EventLog.MAX_PER_LEVEL and ev.entries.any(func(e: Dictionary) -> bool: return e["text"] == "test important"), "each level keeps only its newest %d messages, so debug spam can't push out important ones" % EventLog.MAX_PER_LEVEL)
	# Settings: pauses at the current speed, greys the game, colourful dialog.
	hud.set_speed_index(1)  # 2x
	await tap(center(hud.top_bar.settings_button))
	check(hud.settings.visible and get_tree().paused, "the gear opens the settings and pauses the game")
	var dialog := hud.settings.panel
	check(dialog.get_global_rect().get_center().distance_to(vpl / 2.0) < 4.0, "the dialog is centred")
	var gray := hud.settings.gray
	check(gray.material is ShaderMaterial and "hint_screen_texture" in (gray.material as ShaderMaterial).shader.code and gray.get_global_rect().size == vpl, "behind it the whole screen is shown in grayscale")
	check(hud.settings.continue_button.text == "Continue" and hud.settings.log_button.text == "Log level: Info" and hud.settings.language_button.icon == Art.tex("flag_gb") and hud.settings.language_button.text == "" and hud.settings.title_button.text == "Back to title", "buttons: Continue, Log level, a British flag for English, Back to title")
	var red := hud.settings.title_button.get_theme_stylebox("normal") as StyleBoxFlat
	check(red.bg_color.r > 0.6 and red.bg_color.g < 0.3 and hud.settings.title_button.pressed.get_connections().size() > 0, "Back to title is red and wired")
	hud.settings.title_button.pressed.emit()
	check(hud.confirm_dialog.visible and hud.confirm_dialog.yes_button.text == "Yes" and hud.confirm_dialog.no_button.text == "No" and PopupStack.top() == hud.confirm_dialog, "Back to title asks first (Yes / No)")
	hud.escape()
	check(not hud.confirm_dialog.visible and hud.settings.visible and is_instance_valid(game) and game.is_inside_tree(), "Esc answers no: still in the game")
	await tap(center(hud.settings.log_button))
	await frames(2)
	check(hud.settings.log_button.text == "Log level: Important" and hud.log_view.lines().has("test important") and not hud.log_view.lines().has("Wave 1 is over"), "log level Important: only important messages, old ones included")
	await tap(center(hud.settings.log_button))
	await frames(2)
	check(hud.settings.log_button.text == "Log level: None" and hud.log_view.lines().is_empty(), "log level None: the log field is empty")
	await tap(center(hud.settings.log_button))
	await frames(2)
	check(hud.settings.log_button.text == "Log level: Debug" and hud.log_view.lines().has("test debug 24") and hud.log_view.lines().size() == EventLog.MAX_SHOWN, "log level Debug: everything, the newest %d" % EventLog.MAX_SHOWN)
	await tap(center(hud.settings.log_button))
	check(hud.settings.log_button.text == "Log level: Info", "and back to Info")
	await tap(center(hud.settings.language_button))
	check(Settings.language == "en" and hud.settings.language_button.icon == Art.tex("flag_gb"), "language toggles through the supported ones (just English)")
	await tap(center(hud.settings.continue_button))
	check(not hud.settings.visible and not get_tree().paused and is_equal_approx(Engine.time_scale, 2.0), "Continue closes it and resumes at the earlier speed (2x)")
	hud.set_speed_index(0)
	Engine.time_scale = 6.0  # (the test's own pace)
	# Messages disappear 30 s after they were logged.
	var aged := 0
	for e in ev.entries:
		e["time"] -= EventLog.LIFETIME + 1.0
		e["aged"] = true
		aged += 1
	ev.info("fresh message")
	ev._prune_timer = 0.0  # (it prunes every 0.5 s of real time; the test runs faster)
	await frames(3)
	check(aged > 0 and not ev.entries.any(func(e: Dictionary) -> bool: return e.has("aged")) and hud.log_view.lines().has("fresh message"), "messages are cleared %d s after they were logged; newer ones stay" % int(EventLog.LIFETIME))
	game.waves.countdown = cd0
	check(game.economy.amount("gold") > gold3, "archers killed enemies for gold")
	check(absf(game.waves.countdown - Config.WAVE_BUFFER) < 2.0, "next wave counts down from %ds after the last enemy" % int(Config.WAVE_BUFFER))
	await wait(5.0)
	var bonus := game.waves.early_call_bonus()
	var gold4 := game.economy.amount("gold")
	await tap(center(hud.top_bar.call_button))
	check(game.waves.wave == 2 and game.economy.amount("gold") == gold4 + bonus and bonus > 0, "calling early starts wave 2 with +%d gold" % bonus)
	await require_until(func() -> bool: return not game.waves.in_progress(), 240.0)
	var auto := await wait_until(func() -> bool: return game.waves.wave == 3, Config.WAVE_BUFFER + 5.0)
	check(auto, "wave 3 starts automatically after the buffer")
	var skel := (
			game.waves._queue.filter(func(q: Dictionary) -> bool: return q["kind"] == "skeleton").size()
			+ get_tree().get_nodes_in_group(Groups.ENEMIES).filter(
					func(e: Enemy) -> bool: return e.kind == "skeleton").size()
	)
	check(skel > 0, "skeletons march with the goblins in wave 3 (%d)" % skel)
	await require_until(func() -> bool: return not game.waves.in_progress(), 300.0)
	game.waves.countdown = 99999.0
	game.waves.hold = true  # no more real waves: later sections spawn their own enemies

	# --- corpses & gatherer --------------------------------------------------------------
	var cs := game.corpses
	check(cs.count() > 0 and cs.corpses.all(func(c: Corpse) -> bool: return c.wave == 3), "only wave-3 corpses remain (older waves cleared) : %d" % cs.count())
	# Kill payout is instant; the corpse stays where the enemy died.
	var road_spot: Vector2i = map.gates[1] + (map.gates[1] - game.player_village.center).sign() * 2
	game.waves._spawn({"kind": "goblin", "spawn": road_spot, "hp_scale": 1.0})
	var victim: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	victim.speed = 0.0
	var g_before := game.economy.amount("gold")
	var n_before := cs.count()
	victim.take_damage(1e9, game.hero)
	check(game.economy.amount("gold") == g_before + EnemyData.find(&"goblin").gold_on_kill, "killing pays gold_on_kill instantly")
	check(cs.count() == n_before + 1 and cs.corpses.back().tile() == victim.current_tile(), "a corpse is left where the enemy died")
	game.waves.countdown = 99999.0  # the test goblin's death re-armed the wave timer
	# Skeletons: gold only, no food; bones stay behind.
	game.waves._spawn({"kind": "skeleton", "spawn": road_spot, "hp_scale": 1.0})
	var bones: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	bones.speed = 0.0
	var gs := game.economy.amount("gold")
	bones.take_damage(1e9, game.hero)
	check(bones.kind == "skeleton" and game.economy.amount("gold") == gs + EnemyData.find(&"skeleton").scaled_gold_on_kill(), "a killed skeleton pays gold")
	check(cs.corpses.back().kind == "skeleton", "and leaves its bones")
	var no_food := true
	for dif in [Settings.Difficulty.EASY, Settings.Difficulty.NORMAL, Settings.Difficulty.HARD]:
		Settings.difficulty = dif
		no_food = no_food and EnemyData.find(&"skeleton").scaled_collect().food == 0 and EnemyData.find(&"skeleton").scaled_collect().gold > 0
	Settings.difficulty = Settings.Difficulty.HARD
	var goblin_spec := EnemyData.find(&"goblin")
	var hard_ok := is_equal_approx(goblin_spec.scaled_hp(), goblin_spec.hp * 1.5) \
		and is_equal_approx(goblin_spec.scaled_speed(), goblin_spec.speed * 1.2) \
		and is_equal_approx(goblin_spec.scaled_damage(), goblin_spec.damage * 1.5)
	Settings.difficulty = Settings.Difficulty.NORMAL
	check(no_food, "skeleton corpses give gold but never food, on every difficulty")
	check(hard_ok, "on Hard enemies have x1.5 HP and damage, but only x1.2 speed (per value)")
	cs.remove(cs.corpses.back())
	game.waves.countdown = 99999.0
	# Expiry.
	var rotting: Corpse = cs.spawn("goblin", 3, Vector2(road_spot))
	rotting.time_left = 0.05
	await frames(3)
	check(not is_instance_valid(rotting) or not cs.corpses.has(rotting), "uncollected corpses rot away")
	cs.rot = false
	var kept: Corpse = cs.spawn("goblin", 3, Vector2(road_spot))
	var buried: Corpse = cs.spawn_fallen(Vector2(road_spot))
	kept.time_left = 0.05
	await frames(5)
	check(cs.corpses.has(kept) and not kept.is_processing() and not buried.is_processing(),
			"corpses that don't rot lie idle, without processing")
	cs.rot = true
	await frames(5)
	check(not is_instance_valid(kept) or not cs.corpses.has(kept), "they rot once corpses rot again")
	check(cs.corpses.has(buried) and not buried.is_processing(), "but a fallen soldier still lies idle")
	cs.remove(buried)
	# Wave cleanup: corpses of wave N vanish when wave N+1 is finished.
	var old: Corpse = cs.spawn("goblin", 3, Vector2(road_spot))
	var newer: Corpse = cs.spawn("goblin", 4, Vector2(road_spot))
	game.waves.wave_finished.emit(4)
	check((not is_instance_valid(old) or not cs.corpses.has(old)) and cs.corpses.has(newer), "wave-3 corpses disappear when wave 4 is finished")
	cs.remove(newer)
	# Unsafe corpse: a living goblin stands guard far out on a road, so the
	# gatherer must ignore that corpse (but not the safe ones elsewhere).
	var far_route := game.world.pathing.enemy_route(map.land_spawns()[0], RandomNumberGenerator.new())
	var far_spot: Vector2i = far_route[far_route.size() / 3]
	var guarded: Corpse = cs.spawn("goblin", 3, Vector2(far_spot))
	game.waves._spawn({"kind": "goblin", "spawn": far_spot, "hp_scale": 1000.0})
	var guard: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	guard.speed = 0.0
	for t in game.world.towers():
		if t.garrison: game.army.unstation(t.garrison)  # keep the guard alive
	check(not cs.is_safe(guarded) and not cs.available().has(guarded), "corpses next to living enemies are unsafe")
	# Pile of corpses to test capacity and payout.
	var pile_gate: Vector2i = open_gate()
	for gt in map.gates:
		if Vector2(gt).distance_to(Vector2(far_spot)) > Vector2(pile_gate).distance_to(Vector2(far_spot)):
			pile_gate = gt
	var pile: Vector2i = pile_gate + (pile_gate - game.player_village.center).sign() * 2
	check(cs.is_safe(cs.spawn("goblin", 3, Vector2(pile))), "corpses away from enemies are safe")
	for i in Config.GATHERER_CAPACITY + 2:
		cs.spawn("goblin", 3, Vector2(pile))
	game.economy.add("food", 200)
	game.population.civilian_lost.connect(func(c: Civilian) -> void: print("  LOST %s food=%.0f pop=%d cap=%d enemies=%d" % [c.role, game.economy.amount("food"), game.population.count(), game.population.cap(), game.waves.enemies_left()]))
	var gatherer: Gatherer = game.population.recruit("gatherer")
	check(gatherer != null, "gatherer recruited with food")
	var max_carried := 0
	var trip_done := false
	var g0 := game.economy.amount("gold")
	var f0g := game.economy.amount("food")
	var t_run := 0.0
	var delivered := 0
	while t_run < 120.0:
		await get_tree().process_frame
		t_run += get_process_delta_time()
		game.waves.countdown = 99999.0
		max_carried = maxi(max_carried, gatherer.carried.size())
		check_silent_guard(gatherer, guarded)
		if gatherer.state == Gatherer.State.RETURNING and gatherer.carried.size() > 0:
			delivered = gatherer.carried.size()
			await require_until(func() -> bool: return gatherer.at_home, 60.0)
			trip_done = true
			break
	check(trip_done, "gatherer fetches corpses and walks home")
	check(max_carried == Config.GATHERER_CAPACITY, "gatherer carries up to %d corpses per trip (%d)" % [Config.GATHERER_CAPACITY, max_carried])
	var exp_gold: int = delivered * EnemyData.find(&"goblin").collect.gold
	var exp_food: int = delivered * EnemyData.find(&"goblin").collect.food
	check(game.economy.amount("gold") >= g0 + exp_gold, "delivery pays gold_on_collect (+%d)" % exp_gold)
	check(game.economy.amount("food") >= f0g + exp_food - 10.0, "delivery pays food_on_collect (+%d)" % exp_food)
	check(not _guard_touched, "gatherer never went for the guarded corpse")
	guard.take_damage(1e9)
	game.waves.countdown = 99999.0
	cs.clear_wave(99)
	for t in game.world.towers():
		if t.garrison == null and t.incoming == null and not game.army.reserve().is_empty():
			game.army.station(game.army.reserve()[0], t)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)

	# --- tower panel, tower levels -------------------------------------------------------
	game.waves.countdown = 99999.0
	var labels: Array = watchtower.info()["actions"].map(func(x: Dictionary) -> String: return x["label"])
	var can_up := watchtower.garrison != null and not watchtower.garrison.upgrade_options().is_empty()
	check(labels.size() == (3 if can_up else 2) and labels[0].begins_with("Upgrade tower") and (not can_up or labels[1].begins_with("Upgrade ")) and labels[-1] == "Withdraw", "tower panel offers Upgrade tower, Upgrade <unit>... and Withdraw (%s)" % str(labels))
	var empty_tower: Tower = null
	for t in game.world.towers():
		if t.complete and t.garrison == null and t.incoming == null:
			empty_tower = t
	if empty_tower:
		var el: Array = empty_tower.info()["actions"].map(func(x: Dictionary) -> String: return x["label"])
		check(not el.any(func(l: String) -> bool: return "Send" in l or "Station" in l or "rcher" in l), "unmanned tower has no station button (%s)" % str(el))
	check(watchtower.level == 1 and wall_towers.all(func(t: Tower) -> bool: return t.level == 1), "all towers start at level 1")
	# Its panel open, short of material: Upgrade tower is greyed out, and turns on once enough comes in.
	var tower_up := func() -> Button:
		for b in buttons_in(hud.info_panel.actions):
			if IconTokens.plain(b).begins_with("Upgrade tower"):
				return b
		return null
	var tm: int = BuildingData.find(&"watchtower").at_level(2).cost.materials
	game.economy.set_amounts({"materials": 0})  # (none: still too few after a forester's delivery or two)
	game.select(watchtower)
	await wait(0.6)
	var up_b: Button = tower_up.call()
	var greyed := up_b != null and up_b.disabled
	game.economy.add("materials", tm, "foresters")
	await wait(0.6)
	up_b = tower_up.call()
	check(greyed and up_b != null and not up_b.disabled, "the tower panel open: Upgrade tower is greyed out while too poor, and turns on once the material is there")
	game.deselect()
	game.economy.add("materials", 200)
	var r1 := watchtower.range_tiles()
	var m1 := game.economy.amount("materials")
	check(game.construction.order_upgrade(watchtower) and game.economy.amount("materials") == m1 - BuildingData.find(&"watchtower").at_level(2).cost.materials, "tower upgrade ordered for building material")
	check(watchtower.upgrading and watchtower.complete and watchtower.garrison != null, "tower stays finished and manned while upgrading")
	game.waves._spawn({"kind": "goblin", "spawn": far_spot, "hp_scale": 1000.0})
	var dummy: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	dummy.speed = 0.0
	dummy.set_grid_pos(Vector2(watchtower.tile) + Vector2(2.0, 0.0))
	var hp_start := dummy.hp
	var fired_during := await wait_until(func() -> bool: return dummy.hp < hp_start and watchtower.upgrading, 10.0)
	check(fired_during, "the stationed unit keeps shooting while the tower is being upgraded")
	dummy.take_damage(1e9)  # (a goblin this close would make the builder flee)
	var up_done := await wait_until(func() -> bool: return not watchtower.upgrading and watchtower.level == 2, 120.0)
	check(up_done and watchtower.level == 2, "a builder completes the tower upgrade")
	check(is_equal_approx(watchtower.range_tiles(), r1 + (BuildingData.find(&"watchtower").at_level(2) as TowerLevelData).range_bonus), "tower level raises the unit's range (%.1f -> %.1f)" % [r1, watchtower.range_tiles()])
	check(watchtower.sprite.texture == Art.tex("watchtower_2"), "level 2 tower looks different")
	game.waves.countdown = 99999.0

	# --- summoner & earth elementals ------------------------------------------------------
	game.economy.add("gold", 2000)
	var sm_tower: Tower = wall_towers[1]
	if sm_tower.garrison:
		game.army.unstation(sm_tower.garrison)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	var summoner := game.army.recruit("summoner")
	check(summoner != null and summoner.kind == "summoner", "summoner recruited with gold")
	game.army.station(summoner, sm_tower)
	await require_until(func() -> bool: return sm_tower.garrison == summoner, 60.0)
	check(sm_tower.garrison == summoner and sm_tower._unit_sprite.texture == Art.tex("unit_summoner"), "summoner stands on the tower")
	var sb: SummonerBehavior = summoner.behavior
	await wait(8.0)
	check(sb.summons.is_empty(), "no summons while no enemy is in sight")
	# A tough, stationary goblin next to the tower.
	var sm_spot := Vector2i(-1, -1)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var t := sm_tower.tile + Vector2i(dx, dy)
			var d := Vector2(t).distance_to(Vector2(sm_tower.tile))
			if sm_spot == Vector2i(-1, -1) and d >= 2.0 and d <= 3.0 and not map.in_village(t) and game.world.pathing.is_walkable(t):
				sm_spot = t
	game.waves._spawn({"kind": "goblin", "spawn": far_spot, "hp_scale": 1000.0})
	var brute: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	brute.speed = 0.0
	brute.set_grid_pos(Vector2(sm_spot))
	for t in game.world.towers():
		if t.garrison and t.garrison.kind == "archer":
			game.army.unstation(t.garrison)  # let the elementals do the fighting
	var got := await wait_until(func() -> bool: return sb.summons.size() >= 1, 20.0)
	check(got, "summoner summons earth elementals when an enemy comes into sight")
	var first: Summon = sb.summons[0] if got else null
	if first:
		check(is_equal_approx(first.max_hp, EnemyData.find(&"goblin").hp) and is_equal_approx(first.damage, EnemyData.find(&"goblin").damage), "a level-1 elemental is as strong as a goblin")
	await wait(MilitaryData.find(&"summoner").stat_at(MilitaryData.Stat.INTERVAL, 0) * 4.0)
	check(sb.summons.size() <= roundi(summoner.stat(MilitaryData.Stat.MAX_SUMMONS)), "summons never exceed the cap (%d/%d)" % [sb.summons.size(), roundi(summoner.stat(MilitaryData.Stat.MAX_SUMMONS))])
	var hp_b := brute.hp
	var fought := await wait_until(func() -> bool: return brute.hp < hp_b and sb.summons.any(func(e) -> bool: return is_instance_valid(e) and e.hp < e.max_hp), 30.0)
	if not fought:
		print("  detail: brute at %s hp %.0f/%.0f; summons: %s" % [brute.grid_pos, brute.hp, hp_b, str(sb.summons.map(func(e) -> String: return "%s tgt=%s hp=%.0f path=%d/%d" % [e.grid_pos, e.target != null, e.hp, e.path_index, e.path.size()]))])
	check(fought, "elementals fight the enemy in close combat, and it fights back")
	var corpses_before := cs.count()
	var doomed: Summon = sb.summons[0] if not sb.summons.is_empty() else null
	if doomed:
		doomed.take_damage(1e9)
		await frames(3)
		check(doomed.dead and cs.count() == corpses_before, "a slain elemental leaves no corpse")
	var survivor: Summon = null
	for e in sb.summons:
		if is_instance_valid(e) and not e.dead:
			survivor = e
	var old_hp := survivor.max_hp if survivor else 0.0
	var old_cap := roundi(summoner.stat(MilitaryData.Stat.MAX_SUMMONS))  # (rounded, as SummonerBehavior does)
	var old_interval := summoner.stat(MilitaryData.Stat.INTERVAL)
	check(game.army.upgrade(summoner), "summoner upgraded with gold")
	check(summoner.stat(MilitaryData.Stat.INTERVAL) < old_interval and roundi(summoner.stat(MilitaryData.Stat.MAX_SUMMONS)) > old_cap, "upgrade: faster summoning and a higher cap")
	var is_new := func(e) -> bool: return is_instance_valid(e) and not e.dead and e != survivor and is_equal_approx(e.max_hp, summoner.stat(MilitaryData.Stat.SUMMON_HP))
	await require_until(func() -> bool: return sb.summons.any(is_new), 30.0)
	var newest: Array = sb.summons.filter(is_new)
	check(not newest.is_empty(), "new summons get the upgraded stats")
	if survivor and is_instance_valid(survivor):
		check(is_equal_approx(survivor.max_hp, old_hp), "existing summons keep their old stats")
	game.army.unstation(summoner)
	await frames(3)
	check(
			sb.summons.is_empty() and get_tree().get_nodes_in_group(Groups.SUMMONS).is_empty(),
			"withdrawing the summoner dismisses its elementals")
	brute.take_damage(1e9)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	game.waves.countdown = 99999.0

	# --- orc ---------------------------------------------------------------------------------
	game.waves._spawn({"kind": "orc", "spawn": far_spot, "hp_scale": 1.0})
	var brute_orc: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	check(brute_orc.kind == "orc" and brute_orc.behavior is MeleeBehavior and brute_orc.max_hp == EnemyData.find(&"orc").scaled_hp(), "orcs spawn with their own stats and melee behavior")
	var g_orc := game.economy.amount("gold")
	brute_orc.take_damage(1e9, game.hero)
	check(game.economy.amount("gold") == g_orc + EnemyData.find(&"orc").scaled_gold_on_kill() and cs.corpses.back().kind == "orc", "a killed orc pays gold and leaves a corpse")
	cs.remove(cs.corpses.back())
	game.waves.countdown = 99999.0

	# --- witch: bewitches manned towers --------------------------------------------------------
	var wt_tower: Tower = watchtower
	if wt_tower.garrison == null:
		game.army.station(game.army.recruit("archer"), wt_tower)
		await require_until(func() -> bool: return wt_tower.garrison != null, 60.0)
	var wspot2 := Vector2i(-1, -1)
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var t := wt_tower.tile + Vector2i(dx, dy)
			var d := Vector2(t).distance_to(Vector2(wt_tower.tile))
			if wspot2 == Vector2i(-1, -1) and d >= 2.5 and d <= (EnemyData.find(&"witch") as WitchData).spell_range and game.world.pathing.is_walkable(t) and not map.in_village(t):
				wspot2 = t
	game.waves._spawn({"kind": "witch", "spawn": far_spot, "hp_scale": 1000.0})
	var hag: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	hag.speed = 0.0
	hag.set_grid_pos(Vector2(wspot2))
	check(hag.kind == "witch" and hag.behavior is WitchBehavior, "witch spawned with the witch behavior")
	var bewitched := await wait_until(func() -> bool: return wt_tower.is_enchanted(), 10.0)
	check(bewitched, "a witch in range bewitches the manned tower with her spell")
	check(wt_tower._spell_glow.visible, "the bewitched unit has a pink glow around its head")
	var expected_enchant: float = (EnemyData.find(&"witch") as WitchData).spell_cooldown * (EnemyData.find(&"witch") as WitchData).enchant_ratio
	check(wt_tower.enchanted <= expected_enchant + 0.01 and wt_tower.enchanted > expected_enchant - 0.5, "the spell lasts %.0f%% of her cooldown (%.2fs)" % [100 * (EnemyData.find(&"witch") as WitchData).enchant_ratio, expected_enchant])
	# While bewitched the unit fires nothing new.
	var seen_arrows := {}
	for n in game.world.effects.get_children():
		if n is Shot:
			seen_arrows[n] = true
	var fired_while_bewitched := false
	var t_w := 0.0
	while wt_tower.is_enchanted() and t_w < 3.0:
		await get_tree().process_frame
		t_w += get_process_delta_time()
		for n in game.world.effects.get_children():
			if n is Shot and not seen_arrows.has(n) and (n as Shot).source == wt_tower:
				fired_while_bewitched = true
	check(not fired_while_bewitched, "a bewitched unit does not shoot")
	var gap := await wait_until(func() -> bool: return not wt_tower.is_enchanted(), 3.0)
	check(gap, "between casts the unit gets a short window to act")
	hag.take_damage(1e9)
	await wait(0.5)

	# --- witch vs summoner: attacker first, spells hurt elementals -------------------------------
	var sm2 := summoner
	var sm_t: Tower = wall_towers[1]
	if sm2.state != MilitaryUnit.State.STATIONED:
		await require_until(func() -> bool: return sm2.state == MilitaryUnit.State.RESERVE, 60.0)
		game.army.station(sm2, sm_t)
		await require_until(func() -> bool: return sm_t.garrison == sm2, 60.0)
	var sb2: SummonerBehavior = sm2.behavior
	game.waves._spawn({"kind": "witch", "spawn": far_spot, "hp_scale": 1000.0})
	var hag2: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	hag2.speed = 0.0
	hag2.set_grid_pos(Vector2(sm_spot))
	var wb: WitchBehavior = hag2.behavior
	var engaged := await wait_until(func() -> bool: return wb.attacker is Summon, 40.0)
	check(engaged, "an elemental attacks the witch")
	if engaged:
		var foe: Summon = wb.attacker
		var hp0 := foe.hp
		var retaliates := await wait_until(func() -> bool: return wb.target == foe, 5.0)
		check(retaliates, "the witch turns her spells on whoever attacks her")
		var hurt := await wait_until(when_gone(foe, func(x: Object) -> bool: return x.hp < hp0), 8.0)
		check(hurt, "her spell damages earth elementals")
		var keep_fighting := sb2.summons.any(func(e) -> bool: return is_instance_valid(e) and not e.dead)
		check(keep_fighting or not is_instance_valid(foe), "existing elementals keep fighting while their summoner may be bewitched")
	# Regression: elementals dying and being freed while their tower is bewitched
	# (the tower doesn't update then) used to break the summoner for good.
	sm_t.enchant(3.0)
	for e in sb2.summons:
		if is_instance_valid(e) and not e.dead:
			e.take_damage(1e9)
	await wait(1.5)  # long enough for the dead elementals to be freed
	var resumed := await wait_until(func() -> bool: return sb2.summons.size() > 0 and sb2.summons.all(func(x) -> bool: return is_instance_valid(x)), 20.0)
	check(resumed, "summoner keeps summoning after its elementals died while it was bewitched")
	hag2.take_damage(1e9)
	game.army.unstation(sm2)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	game.waves.countdown = 99999.0

	# --- witch anti-stall tracker ----------------------------------------------------------
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	var reach: float = (EnemyData.find(&"witch") as WitchData).spell_range
	# A tower whose unit can't hurt her (a healing mage): a fresh watchtower.
	var lone: Tower = null
	if lone == null:
		game.economy.add("materials", 100)
		lone = game.construction.place("watchtower", find_spot("watchtower", game.player_village.center + Vector2i(-7, 0)))
		await require_until(func() -> bool: return lone.complete, 90.0)
	game.economy.add("gold", 100)
	var healer := game.army.recruit("apprentice")
	healer.set_kind("healing_mage")
	game.army.station(healer, lone)
	await require_until(func() -> bool: return lone.garrison != null, 60.0)
	var limit := (EnemyData.find(&"witch") as WitchData).spell_ignore_after
	var cast_cd: float = (EnemyData.find(&"witch") as WitchData).spell_cooldown
	var outward := (Vector2(lone.tile) - Vector2(game.player_village.center)).normalized()
	var stall_pos := Vector2(lone.tile) + outward * (minf(lone.range_tiles(), reach) - 0.6)
	game.waves._spawn({"kind": "witch", "spawn": far_spot, "hp_scale": 1.0})
	var w3: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	w3.speed = 0.0
	w3.set_grid_pos(stall_pos)
	var wb3: WitchBehavior = w3.behavior
	# A target freed meanwhile: its count goes when she starts on a new one.
	var freed_target := Node.new()
	wb3.count_cast(freed_target)
	freed_target.free()
	var n0: int = wb3.counted_targets()
	var probe := Node.new()
	wb3.count_cast(probe)
	check(wb3.counted_targets() == n0, "she drops her counts for targets freed meanwhile (%d kept, %d before the new one)" % [wb3.counted_targets(), n0])
	probe.free()
	check(stall_pos.distance_to(Vector2(lone.tile)) <= reach and lone.garrison.kind == "healing_mage", "witch parked by a tower whose unit can't hurt her (a healing mage)")
	var gave_up := await wait_until(func() -> bool: return wb3.casts_at(lone) >= limit and wb3.target == null, limit * cast_cd + 20.0)
	check(gave_up, "after %d spells at a tower that can't hurt her, the witch ignores it (%d casts)" % [limit, wb3.casts_at(lone)])
	check(is_instance_valid(w3) and not w3.dead and is_equal_approx(w3.hp, w3.max_hp), "the tower's unit really could not hurt her")
	await wait(3.0)
	check(not lone.is_enchanted(), "the ignored tower is no longer bewitched")
	if is_instance_valid(w3) and not w3.dead:
		w3.take_damage(1.0, lone)
		check(wb3.casts_at(lone) == 0, "when that tower attacks her again, her count for it resets")
		var retarget := await wait_until(func() -> bool: return wb3.target == lone, 3.0)
		check(retarget, "and she targets it again")
		w3.take_damage(1e9)
	game.waves.countdown = 99999.0
	# A walking witch next to a tower manned only by a summoner must not stall.
	game.army.unstation(lone.garrison)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	await require_until(func() -> bool: return summoner.state == MilitaryUnit.State.RESERVE, 60.0)
	game.army.station(summoner, lone)
	await require_until(func() -> bool: return lone.garrison == summoner, 60.0)
	var near_gate: Vector2i = open_gate()
	for gt in map.gates:
		if Vector2(gt).distance_to(Vector2(lone.tile)) < Vector2(near_gate).distance_to(Vector2(lone.tile)):
			near_gate = gt
	var approach: Array[Vector2i] = []
	for sp in map.land_spawns():
		var r := game.world.pathing.enemy_route(sp, RandomNumberGenerator.new())
		if r[-1] == near_gate:
			approach = r
			break
	if approach.is_empty():
		check(false, "found a road leading to the summoner's gate")
	else:
		for b in game.player_village.buildings():  # (whole walls: she takes the road to that gate)
			if b.devastated:
				b.set_devastated(false)
			b.hp = b.max_hp()
		game.siege.mark_stale(game.player_village, true)
		# On her road where it passes the tower (near the village she breaks in
		# by the nearest way, which needn't be this gate).
		var by_tower := approach[maxi(0, approach.size() - 10)]
		for t in approach:
			if not game.map.in_village(t) and Vector2(t).distance_to(Vector2(lone.tile)) < Vector2(by_tower).distance_to(Vector2(lone.tile)):
				by_tower = t
		game.waves._spawn({"kind": "witch", "spawn": by_tower, "hp_scale": 1.0})
		var w4: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		var wb4: WitchBehavior = w4.behavior
		var saw_summoner := false
		var t4 := 0.0
		while is_instance_valid(w4) and not w4.dead and t4 < limit * cast_cd + 90.0:
			await get_tree().process_frame
			t4 += get_process_delta_time()
			saw_summoner = saw_summoner or wb4.target == lone
		check(saw_summoner, "the witch bewitches the summoner's tower on her way")
		check(not is_instance_valid(w4) or w4.dead, "but she never stalls there: she is killed or walks on (after %.0fs)" % t4)
	game.army.unstation(summoner)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	game.waves.countdown = 99999.0

	# --- demolition at the gate -------------------------------------------------------
	game.siege.raid_hut_weight = 1.0  # (raiders burn huts here; the coin flip is siege_bot's)
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	var huts0 := game.population.cap()
	var pop0 := game.population.count()
	var homes := {}
	for h in game.player_village.intact_huts():
		homes[h] = h.resident != null  # a bool: a dead resident's object would read as null later
	var gate: Vector2i = open_gate()
	var outside := gate + (gate - game.player_village.center).sign()
	# (The gate broken already: breaking in is siege_bot's.)
	var gate_b: Building = game.map.building_at(gate)
	gate_b.take_damage(1e6)
	game.waves._spawn({"kind": "goblin", "spawn": outside, "hp_scale": 1.0})
	await require_until(func() -> bool: return game.population.cap() < huts0, 20.0)
	var burned: Array = homes.keys().filter(func(h: Hut) -> bool: return not h.is_intact())
	check(burned.size() == 1, "an enemy that gets in destroys exactly one hut")
	var had_resident: bool = burned.size() == 1 and homes[burned[0]]
	check(game.population.count() == pop0 - (1 if had_resident else 0), "only that hut's resident dies (hut was %s)" % ("occupied" if had_resident else "empty"))
	check(residency_ok(), "everyone else still lives in their own hut")
	game.waves.countdown = 99999.0
	# Hard difficulty: still exactly one hut per enemy that gets in.
	Settings.difficulty = Settings.Difficulty.HARD
	var huts_h := game.population.cap()
	game.waves._spawn({"kind": "orc", "spawn": outside, "hp_scale": 1.0})
	await require_until(func() -> bool: return game.population.cap() < huts_h, 20.0)
	await wait(1.0)
	check(game.population.cap() == huts_h - 1, "on hard, an enemy at the gate still destroys exactly one hut")
	Settings.difficulty = Settings.Difficulty.NORMAL
	game.siege.raid_hut_weight = Config.SIEGE_RAID_HUT_WEIGHT
	gate_b.set_devastated(false)
	gate_b.hp = gate_b.max_hp()
	game.waves.countdown = 99999.0
	# Direct checks for both cases.
	var empty_huts := game.player_village.intact_huts().filter(func(h: Hut) -> bool: return h.resident == null)
	if not empty_huts.is_empty():
		var p1 := game.population.count()
		(empty_huts[0] as Hut).destroy()
		check(game.population.count() == p1, "destroying an empty hut kills nobody")
	var lived := game.player_village.intact_huts().filter(func(h: Hut) -> bool: return h.resident != null)
	if not lived.is_empty():
		var victim_civ: Civilian = (lived[0] as Hut).resident
		var p2 := game.population.count()
		(lived[0] as Hut).destroy()
		check(game.population.count() == p2 - 1 and not game.population.civilians.has(victim_civ), "destroying an occupied hut kills exactly its resident")
	huts0 = game.population.cap() + game.player_village.huts().filter(func(h: Hut) -> bool: return h.ruined).size()
	for h in game.player_village.huts().filter(func(h: Hut) -> bool: return h.ruined).slice(1):
		(h as Hut).finish()  # keep one ruin for the rebuild test
	huts0 = game.population.cap() + 1
	game.waves.countdown = 99999.0  # that goblin's end re-armed the wave timer

	# --- civilians evade enemies ----------------------------------------------------------
	var the_farm: Farm = game.world.buildings.filter(func(b: Building) -> bool: return b is Farm)[0]
	if the_farm.worker == null:
		if game.population.free_farmers().is_empty():
			game.population.spawn("farmer")
		game.population.assign_farmer(the_farm)
	var fm: Farmer = the_farm.worker
	# Wait until the farmer is well outside the walls, so the evasion is observable.
	await require_until(func() -> bool: return not fm.at_home and fm.state == Farmer.State.TO_FARM and fm.grid_pos.distance_to(Vector2(game.player_village.center)) > 3.0, 90.0)
	game.waves._spawn({"kind": "goblin", "spawn": map.land_spawns()[0], "hp_scale": 100.0})
	var threat: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	threat.speed = 0.0
	threat.set_grid_pos(fm.grid_pos + Vector2(1.5, 0))
	var fled := await wait_until(func() -> bool: return fm.evading, 2.0)
	check(fled, "a farmer who spots an enemy runs home" + ("" if fled else " [fm home=%s state=%s dead=%s pos=%s | goblin dead=%s pos=%s dist=%.1f]" % [fm.at_home, fm.state, fm.dead, fm.grid_pos, threat.dead if is_instance_valid(threat) else "freed", threat.grid_pos if is_instance_valid(threat) else Vector2.ZERO, fm.grid_pos.distance_to(threat.grid_pos) if is_instance_valid(threat) else -1.0]))
	var safe := await wait_until(func() -> bool: return fm.at_home, 30.0)
	check(safe and not fm.evading, "the farmer reaches the village safely")
	threat.take_damage(1e9)
	await wait(1.0)

	# --- rebuild the ruin ----------------------------------------------------------------
	var ruin: Hut = game.player_village.huts().filter(func(h: Hut) -> bool: return h.ruined)[0]
	game.economy.add("materials", 100)
	if civs("builder").is_empty():
		game.population.spawn("builder")
	check(game.construction.order_rebuild(ruin), "rebuild ordered on the ruined lot")
	game.select(ruin)  # (a cancelled rebuild leaves the ruin standing: it stays the selection)
	game.construction.cancel(ruin)
	check(ruin.ruined and game.selected == ruin, "a cancelled rebuild leaves the ruin, still selected")
	game.deselect()
	check(game.construction.order_rebuild(ruin), "and it can be ordered again")
	var rebuilt := await wait_until(func() -> bool: return ruin.is_intact(), 90.0)
	check(rebuilt and game.population.cap() == huts0, "builder rebuilds the hut")

	# --- two explorers split up -------------------------------------------------------------
	game.economy.add("food", 500)
	var e2: Explorer = game.population.recruit("explorer")
	check(e2 != null, "explorer recruited with food")
	while civs("explorer").size() < 2:  # raids may have killed the first one
		if game.population.spawn("explorer") == null:
			break
	# (Late in the game little fog may be left, or only by camps and wrathwoods
	# where they flee: fog falls again away from the village (the hero test
	# does the same; the sections before it only build near the village).)
	refog_away_from_village(12.0)
	var ex := civs("explorer").slice(0, 2)
	# Each must head for some fog within the window, not necessarily in the
	# same frame (one may be fleeing or resting a moment): each one's first
	# target, and the first pair seen at once (claims hold against current
	# targets, so that is what the distinct-fog check compares when there is one).
	var first_target: Array[Vector2i] = []
	first_target.resize(ex.size())
	first_target.fill(Vector2i(-1, -1))
	var pair: Array[Vector2i] = []
	var watch := func() -> bool:
		var now: Array[Vector2i] = []
		for i in ex.size():
			var e: Explorer = ex[i]
			if not e.dead and e.state == Explorer.State.EXPLORING and e.target != Vector2i(-1, -1):
				now.append(e.target)
				if first_target[i] == Vector2i(-1, -1):
					first_target[i] = e.target
		if pair.is_empty() and now.size() >= 2:
			pair.assign(now.slice(0, 2))
		return not pair.is_empty()
	# One may be on its way home from the far side of the map (all was explored):
	# it looks for fog again only once it is there and has rested.
	await try_until(watch, 90.0)
	if ex.size() >= 2 and first_target.all(func(t: Vector2i) -> bool: return t != Vector2i(-1, -1)):
		var seen: Array[Vector2i] = []
		seen.assign(first_target if pair.is_empty() else pair)
		check(Vector2(seen[0]).distance_to(Vector2(seen[1])) >= Config.EXPLORER_CLAIM_RADIUS * 0.5, "explorers head for different fog (%s vs %s%s)" % [seen[0], seen[1], "" if not pair.is_empty() else ", their first targets"])
	else:
		check(false, "both explorers are exploring (first targets %s): %s" % [first_target, str(ex.map(func(e: Explorer) -> String: return "state %s target %s evading %s at_home %s dead %s" % [e.state, e.target, e.evading, e.at_home, e.dead]))])

	# --- population cap ----------------------------------------------------------------------
	while game.population.count() < game.population.cap():
		if game.population.recruit("farmer") == null:
			break
	check(game.population.count() == game.population.cap(), "recruited up to the hut cap")
	check(game.population.recruit_error("builder") != "", "recruiting is blocked at the cap")
	game.economy.add("gold", 1000)
	game.population.kill_random(1)
	check(game.population.recruit("farmer") != null, "a freed hut place can be filled again")

	# --- starvation ----------------------------------------------------------------------------
	for f in game.world.buildings.filter(func(b: Building) -> bool: return b is Farm):
		game.population.unassign_farmer(f)
	game.corpses.clear_wave(99)  # gathered corpses would bring in food
	await wait(8.0)  # let any farmer already carrying food get home
	var pop1 := game.population.count()
	game.economy.consume_food(100000.0)
	await wait(Config.STARVATION_INTERVAL + 2.0)
	check(game.population.count() < pop1, "a villager starves when food runs out")
	await _hunger_checks()

	# --- UI texts talk about enemies, not goblins -------------------------------------------
	var texts := ""
	for b in game.world.buildings:
		var inf: Dictionary = b.info()
		texts += " ".join(inf["lines"]) + " "
	for role in CivilianData.ids():
		texts += CivilianData.find(role).description + " "
	for kind in MilitaryData.ids():
		texts += MilitaryData.find(kind).description + " "
	check(not "oblin" in texts, "building panels and descriptions say enemies, not goblins")

	# --- cancelling construction refunds ---------------------------------------------------------
	game.economy.add("materials", 100)
	var mat_c := game.economy.amount("materials")
	var cspot := find_spot("watchtower", game.player_village.center + Vector2i(6, 0))
	var csite := game.construction.place("watchtower", cspot)
	if csite:
		game.construction.cancel(csite)
		var mat_back := game.economy.amount("materials")  # (at once: a forester may bring wood home meanwhile)
		await frames(2)
		check(mat_back == mat_c and map.building_at(cspot) == null, "cancelling an untouched construction site refunds it in full and frees the tile")

	# ...and it leaves the selection alone unless the site was the selection.
	var keep := game.player_village.town_hall()
	var ospot := find_spot("watchtower", game.player_village.center + Vector2i(6, 0))
	var osite := game.construction.place("watchtower", ospot)
	if osite:
		game.select(keep)
		game.construction.cancel(osite)
		check(game.selected == keep, "cancelling a site keeps another building selected")
		var sspot := find_spot("watchtower", game.player_village.center + Vector2i(6, 0))
		var ssite := game.construction.place("watchtower", sspot)
		if ssite:
			game.select(ssite)
			game.construction.cancel(ssite)
			check(game.selected == null, "cancelling the selected site deselects it")

	# ...and a site a builder has worked on only gives back what is left of it.
	var price: int = BuildingData.find(&"watchtower").cost.materials
	for share in [0.5, 0.9]:
		var pspot := find_spot("watchtower", game.player_village.center + Vector2i(6, 0))
		var psite := game.construction.place("watchtower", pspot)
		if psite == null:
			continue
		psite.progress = psite.build_time * share
		var left := game.economy.amount("materials")
		game.construction.cancel(psite)
		var back := game.economy.amount("materials") - left
		await frames(2)
		check(back == floori(price * (1.0 - share)), "a site %d%% built gives %d of its %d back (got %d)" % [int(share * 100.0), floori(price * (1.0 - share)), price, back])

	# An ordered upgrade scales the same way: what is left of the upgrade's price.
	game.economy.add("materials", 200)
	var uspot := find_spot("watchtower", game.player_village.center + Vector2i(6, 0))
	var utower := game.construction.place("watchtower", uspot) as Tower
	if utower:
		game.construction.complete(utower)  # (stand it up at once: the upgrade is what we test)
		var uprice: int = BuildingData.find(&"watchtower").at_level(2).cost.materials
		for share in [0.0, 0.5, 0.9]:
			check(game.construction.order_upgrade(utower), "the tower takes an upgrade order")
			utower.upgrade_progress = utower.upgrade_time * share
			var left := game.economy.amount("materials")
			game.construction.cancel(utower)
			var back := game.economy.amount("materials") - left
			await frames(2)
			check(not utower.upgrading and back == floori(uprice * (1.0 - share)), "an upgrade %d%% done gives %d of its %d back (got %d)" % [int(share * 100.0), floori(uprice * (1.0 - share)), uprice, back])
		game.world.remove_building(utower)

	# --- the hero ------------------------------------------------------------------------------
	await _test_hero(far_spot)

	# --- the Debug page: debug builds only (the bots run one) --------------------------------
	var dbg_buttons: Array = hud.settings.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Debug...")
	check(OS.is_debug_build() and dbg_buttons.size() == 1, "a debug build: the settings dialog has a Debug... button")
	var gold_d := game.economy.amount("gold")
	check(game.command("debug", {"what": "gold"})["ok"] and game.economy.amount("gold") == gold_d + Commands.DEBUG_AMOUNT, "and its commands work (+%d gold)" % Commands.DEBUG_AMOUNT)

	# --- revealing the map (the Debug page), no fog (Game.disable_fog: the title backdrop) ---
	game.fog.reveal_all()
	await wait(0.5)
	check(game.fog.explored_count() == map.size * map.size and game.fog.watched_count() < map.size * map.size, "revealing the map explores everything but unwatched land stays dark")
	game.fog.set_disabled(true)
	await frames(2)
	check(game.fog.explored_count() == map.size * map.size and game.fog.watched_count() == map.size * map.size, "without fog the whole map is explored and visible")
	game.fog.set_disabled(false)

	# --- the UI went through commands ------------------------------------------------------
	var seen_cmds := {}
	for c in cmd_log:
		if c[2]:
			seen_cmds[c[0]] = true
	var want_cmds := ["place_building", "emergency_buy", "recruit_unit", "station_unit", "move_unit", "swap_units", "withdraw_unit", "call_wave", "set_speed", "hero_mode"]
	check(want_cmds.all(func(t: String) -> bool: return seen_cmds.has(t)), "taps and drags in the UI were applied as commands (missing: %s)" % str(want_cmds.filter(func(t: String) -> bool: return not seen_cmds.has(t))))
	check(pvil.update_fallen() == false and pvil.is_standing(), "the village still stands before the defeat test")

	# --- entity registry: freed things drop out ---------------------------------------------
	game.waves._spawn({"kind": "goblin", "spawn": map.land_spawns()[0], "hp_scale": 1.0})
	var gone: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	var gone_id := gone.nid
	var had: bool = game.entity(gone_id) == gone
	gone.take_damage(1e9)
	await wait(1.0)
	game.waves.countdown = 99999.0
	check(had and game.entity(gone_id) == null and not game._entities.has(gone_id), "a dead enemy leaves the entity registry")
	var stale := game._entities.values().filter(func(o) -> bool: return not is_instance_valid(o)).size()
	check(stale == 0, "after the whole run the registry holds no freed entities (%d entries)" % game._entities.size())

	await _test_flee_resume()
	await _test_recovering()

	# --- the event log saw everything ------------------------------------------------------
	var expect := {
		EventLog.Level.DEBUG: ["recruit archer", "recruit farmer", "assign forester", "unassign forester", "place watchtower", "starts work on", "send archer", "takes up its post on",
			"withdraw archer", "is back in the reserve", "level-up archer", "drag archer", "move archer", "select ", "killed goblin", "killed skeleton", "appears at", "left behind",
			"collected corpse", "corpses home", "cut down tree", "building material at", "food home", "summoned earth elemental", "crumbles", "casts a spell at", "bewitched by",
			"fights earth elemental", "the hero attacks", "hero mode: ", "flees home", "goes home to recover", "heads for the fog", "emergency trading: 10 building material", "game speed", "open settings", "log level", "rotted away", "order upgrade of", "broke into the village"],
		EventLog.Level.INFO: ["Wave 1 begins", "Wave 1 is over", "watchtower 1 finished", "upgraded to level 2", "The hero returns", "fully trained to level 2", "rebuilt", " cancelled: "],
		EventLog.Level.IMPORTANT: ["destroyed by goblin", "destroyed by orc", "died when", "died of starvation", "The hero was struck down"],
	}
	var missing: Array[String] = []
	for level in expect:
		for part in expect[level]:
			if not logged(part, level):
				missing.append("%s: %s" % [EventLog.LEVEL_NAMES[level], part])
	check(missing.is_empty(), "the log has entries for every kind of action and event (%d logged) %s" % [history.size(), str(missing)])

	# --- defeat -------------------------------------------------------------------------------
	game.population.kill_random(game.population.count())
	await frames(2)
	check(game.game_over and hud.end_screen.visible, "losing every villager ends the game")
	check(game.player_village.fallen and not game.command("recruit_unit", {"kind": "archer"})["ok"], "the village has fallen, and no more commands are taken")
	check(hud.end_screen.main_button.is_visible_in_tree() and hud.end_screen.menu_button.is_visible_in_tree(), "defeat screen offers Try again and Main menu")
	await frames(2)
	var panel_rect: Rect2 = hud.end_screen.panel.get_global_rect()
	var vp_center := get_viewport().get_visible_rect().size / 2.0
	check(panel_rect.get_center().distance_to(vp_center) < 4.0 and hud.end_screen.get_global_rect().size == get_viewport().get_visible_rect().size, "defeat screen is centred and covers the whole screen (%s vs %s)" % [panel_rect.get_center(), vp_center])

	# --- data is never written at runtime (gdscript-gotchas) -------------------------------
	_test_tables()
	var changed := data_changed()
	check(changed.is_empty(), "every data resource is unchanged after a game %s" % str(changed))

	finish()


## The tables of kinds (DataTable): every folder of data/ that is one is in
## DataTable.every(), each loads every file of its folder, its ids are unique
## and come by `order` then id, the list is the table's own read-only one, and
## an unknown id finds nothing.
func _test_tables() -> void:
	var tables := DataTable.every()
	tables.append(TitleSceneData.table())
	var dirs: Array[String] = []
	var bad: Array[String] = []
	for t in tables:
		dirs.append(t.dir)
		var ids := t.ids()
		var files := Array(ResourceLoader.list_directory(t.dir)).filter(func(f: String) -> bool: return not f.ends_with("/"))
		var unique := {}
		for id in ids:
			unique[id] = true
		var sorted := ids.duplicate()
		sorted.sort_custom(func(a: StringName, b: StringName) -> bool:
			var oa: Variant = t.find(a).get(&"order")
			var ob: Variant = t.find(b).get(&"order")
			if oa != null and oa != ob:
				return int(oa) < int(ob)
			return String(a) < String(b))
		var ok := not ids.is_empty() and ids.size() == files.size() and unique.size() == ids.size() and ids == sorted
		ok = ok and ids.is_read_only() and is_same(ids, t.ids()) and DataTable.of(t.dir) == t
		ok = ok and ids.all(func(id: StringName) -> bool: return t.has(id) and t.find(id) != null)
		ok = ok and t.find(&"no_such_kind") == null and not t.has(&"no_such_kind")
		if not ok:
			bad.append(t.dir)
	check(bad.is_empty(), "every table loads each file of its folder, by order then id, read-only, nothing for an unknown id %s" % str(bad))
	var missing: Array[String] = []
	for f in ResourceLoader.list_directory("res://data"):
		var dir := "res://data".path_join(f.trim_suffix("/"))
		if f.ends_with("/") and not f.trim_suffix("/") in NOT_TABLES and not dir in dirs:
			missing.append(dir)
	var unique_dirs := {}
	for d in dirs:
		unique_dirs[d] = true
	check(missing.is_empty() and unique_dirs.size() == dirs.size(), "every table of data/ is in DataTable.every() (%d tables) %s" % [tables.size(), str(missing)])


## The hero: protect, downed and revival, villager jobs, training grounds.
func _test_hero(far: Vector2i) -> void:
	var map := game.map
	var hero := game.hero
	game.economy.add("food", 500)  # (this part is about the hero, not about food)
	var hud := game.hud
	var cs := game.corpses
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)  # the hero should do the fighting
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	bench_hero(false)
	game.waves.countdown = 99999.0
	var military_xp0 := {}
	for u in game.army.units:
		military_xp0[u] = [u.level, u.train_xp]

	# Protect: goes out to an enemy near a gate, fights it, gains XP; it fights back.
	var gate: Vector2i = open_gate()
	var brute := spawn_dummy("goblin", Vector2(outside_gate(gate, 3)), 1000.0, far)
	var went_out := await wait_until(func() -> bool: return hero.target == brute and not hero.at_home, 5.0)
	check(went_out, "Protect: the hero goes out to an enemy approaching a gate")
	var hp_b := brute.hp
	var fought := await wait_until(func() -> bool: return brute.hp < hp_b and hero.hp < hero.max_hp(), 40.0)
	check(fought, "the hero fights it with her sword, and it fights back")
	check(hero.xp > 0 and IconTokens.plain(hud.top_bar.hero_button) == "XP %d" % hero.xp, "each hit earns the hero XP, shown in the top bar (XP %d)" % hero.xp)
	# Re-targeting: the nearest next, at once (an orc's max HP doesn't draw her).
	# Both on ground she can walk to (by the gate much is wall, and she skips
	# what she can't reach): the goblin nearer than the orc.
	var weak := spawn_dummy("goblin", open_spot_near(hero.grid_pos, 1.5), 1.0, far)
	var strong := spawn_dummy("orc", open_spot_near(hero.grid_pos, 2.5), 1.0, far)
	brute.take_damage(1e9)
	await wait(0.8)
	check(hero.target == weak or not is_instance_valid(weak) or weak.dead, "after a kill she picks the nearest enemy, not the strongest")
	for e in [weak, strong]:
		if is_instance_valid(e):
			e.take_damage(1e9)
	game.waves.countdown = 99999.0
	# She walks back (no teleport), and picks up a new threat on the way.
	var after_fight := hero.grid_pos
	await frames(3)
	# A few frames' walk at most (a teleport would put her in the centre).
	check(not hero.at_home and hero.grid_pos.distance_to(after_fight) < 1.0 and hero.grid_pos.distance_to(Vector2(game.player_village.center)) > 1.0, "after the last kill the hero walks back instead of teleporting")
	await wait(0.6)
	var on_way := hero.grid_pos
	check(not hero.at_home and on_way.distance_to(Vector2(game.player_village.center)) < after_fight.distance_to(Vector2(game.player_village.center)), "...heading for the village centre")
	# Beside her on the side away from the centre: one by the centre would be
	# among the villagers (and gone with one of them) before she gets there.
	var from_centre := (hero.grid_pos - Vector2(game.player_village.center)).normalized()
	var late := spawn_dummy("goblin", hero.grid_pos + from_centre * 1.5 + from_centre.orthogonal() * 0.5, 50.0, far)
	var retargeted := await wait_until(func() -> bool: return hero.target == late, 3.0)
	check(retargeted, "on the way home she turns on a new threat nearby")
	late.take_damage(1e9)
	game.waves.countdown = 99999.0
	var walk := {"ok": true, "last": hero.grid_pos}  # (lambdas capture locals by value)
	var home := await wait_until(func() -> bool:
		walk["ok"] = walk["ok"] and hero.grid_pos.distance_to(walk["last"]) < 1.0
		walk["last"] = hero.grid_pos
		return hero.at_home, 40.0)
	check(walk["ok"], "the whole way back is walked, never jumped")
	# Resting in the centre brings her HP back, slowly and only up to the max.
	hero.hp = hero.max_hp() * 0.5
	var hp_low := hero.hp
	await wait(HeroData.instance().rest_delay * 0.5)
	check(is_equal_approx(hero.hp, hp_low), "no healing in the first %.0f s of idling" % HeroData.instance().rest_delay)
	var seen := {"changed": 0, "healed": 0, "drawn": 0, "stale": 0}
	var on_changed := func() -> void: seen["changed"] += 1
	var on_healed := func() -> void: seen["healed"] += 1
	var on_drawn := func() -> void: seen["drawn"] += 1
	var bar := game.hud.top_bar.hero_button.health_bar
	hero.changed.connect(on_changed)
	hero.rest_healed.connect(on_healed)
	bar.draw.connect(on_drawn)
	game.hud.hero_panel.visible = true
	var watch_until := game.clock + HeroData.instance().rest_delay + 4.0
	while game.clock < watch_until:
		await get_tree().process_frame
		if not " %d / %d " % [int(hero.hp), int(hero.max_hp())] in game.hud.hero_panel.stats.get_parsed_text():
			seen["stale"] += 1
	game.hud.hero_panel.visible = false
	hero.changed.disconnect(on_changed)
	hero.rest_healed.disconnect(on_healed)
	bar.draw.disconnect(on_drawn)
	var gained := hero.hp - hp_low
	check(
			seen["changed"] > 0 and seen["changed"] <= ceili(gained) and seen["stale"] == 0
			and seen["healed"] > seen["changed"] and seen["drawn"] >= seen["healed"] - 1,
			"resting refreshes her panel once per HP, never late, and her health bar every frame (%s)" % seen)
	check(gained > 0.0 and gained <= HeroData.instance().rest_regen * (HeroData.instance().rest_delay + 4.5), "idle in the village centre she slowly gets HP back (+%.1f)" % gained)
	hero.hp = hero.max_hp() - 0.3
	await wait(2.0)
	check(is_equal_approx(hero.hp, hero.max_hp()) and logged("the hero is fully rested", EventLog.Level.DEBUG), "healing stops at her max HP")
	# Rest mode: back to the centre, no fighting, heals there.
	hero.set_mode(Hero.Mode.EXPLORE)
	await require_until(func() -> bool: return not hero.at_home and hero.grid_pos.distance_to(Vector2(game.player_village.center)) > 4.0, 60.0)
	hero.hp = hero.max_hp() * 0.6
	hero.set_mode(Hero.Mode.REST)
	var rest_walk := {"ok": true, "last": hero.grid_pos}
	var rested := await wait_until(func() -> bool:
		rest_walk["ok"] = rest_walk["ok"] and hero.grid_pos.distance_to(rest_walk["last"]) < 1.0
		rest_walk["last"] = hero.grid_pos
		return hero.at_home, 60.0)
	var explore_job := hero.jobs[Hero.Mode.EXPLORE] as HeroExploreJob
	check(
			rested and rest_walk["ok"] and explore_job.target == Vector2i(-1, -1),
			"Rest: the hero drops her job and walks back to the centre")
	var hall := game.player_village.town_hall()
	var at_door := {"min": 99.0}
	var went_in := await wait_until(func() -> bool:
		if hero.visible:  # (she walks up to its door, still in sight)
			at_door["min"] = minf(at_door["min"], hero.grid_pos.distance_to(hall.door_spot()))
		return hero.in_hall, 10.0)
	check(went_in and at_door["min"] < 0.4 and hero.grid_pos.distance_to(Vector2(game.player_village.center)) < 0.2, "she walks to the town hall's door and in; inside, her place is her post (closest to the door in sight: %.2f)" % at_door["min"])
	check(
			hero.in_hall and not hero.visible
			and not hero.is_in_group(Groups.MELEE_DEFENDERS) and not hero.is_in_group(Groups.VILLAGERS),
			"and goes into the town hall: out of sight and out of reach")
	var near := spawn_dummy("goblin", Vector2(outside_gate(gate, 2)), 50.0, far)
	await wait(2.0)
	check(hero.target == null and hero.at_home and near.hp == near.max_hp, "Rest: she ignores enemies near the gate")
	near.take_damage(1e9)
	game.waves.countdown = 99999.0
	hero.hp = 1.0
	var hp_r := hero.hp
	await require_until(func() -> bool: return hero._idle_time >= HeroData.instance().rest_delay + 2.0, 30.0)
	var rate := hero.hall_regen()
	check(rate == maxf(hero.max_hp() * HeroData.instance().hall_regen_share, HeroData.instance().hall_regen_min) and rate > HeroData.instance().rest_regen, "in the hall she heals max(max HP x %s, %s) per second (%.1f), faster than in the centre" % [str(HeroData.instance().hall_regen_share), str(HeroData.instance().hall_regen_min), rate])
	check(hero.hp > hp_r + HeroData.instance().rest_regen * 2.5 and "in the town hall" in hero.status(), "Rest: she heals there, fast (%s, +%.1f)" % [hero.status(), hero.hp - hp_r])
	check(logged("the hero starts healing in the town hall", EventLog.Level.DEBUG), "the start of her healing in there is logged (Debug)")
	# A devastated hall: out into the centre, the slow rate.
	hall.devastated = true
	await frames(3)
	check(
			not hero.in_hall and hero.visible and hero.is_in_group(Groups.MELEE_DEFENDERS)
			and hero.grid_pos.distance_to(hall.door_spot()) < 0.5,
			"its hall devastated: she comes out of its door")
	check(logged("the hero stops healing in the town hall: she left it", EventLog.Level.DEBUG), "and the end of her healing in there is logged, with why")
	var back := await wait_until(func() -> bool: return hero.at_home and hero.grid_pos.distance_to(Vector2(game.player_village.center)) < 0.2, 10.0)
	check(back and not hero.in_hall and "in the centre" in hero.status(), "and rests in the centre instead")
	hall.devastated = false
	check(await wait_until(func() -> bool: return hero.in_hall, 10.0), "(back in once it stands)")
	hero.hp = hero.max_hp()
	hero.set_mode(Hero.Mode.PROTECT)
	await frames(2)
	check(
			not hero.in_hall and hero.visible and hero.is_in_group(Groups.MELEE_DEFENDERS)
			and hero.grid_pos.distance_to(hall.door_spot()) < 0.5,
			"a new order brings her out of the door")
	check(
			not hero.is_in_group(Groups.VILLAGERS),
			"out of the hall she is a melee defender again, never a villager to enemies")
	# Enemies merge the melee defenders and the villagers: a cleave beside her takes her once.
	var champ := spawn_dummy("legion_champion", Vector2(far), 1.0, far)
	var beside := spawn_dummy("goblin", hero.grid_pos + Vector2(0.5, 0.0), 1.0, far)
	hero.hp = 1e6
	EnemyBehavior.cleave(champ, beside)
	var cleft := 1e6 - hero.hp
	hero.hp = 1e6
	champ.blow(hero, champ.hit_damage() * champ.data().cleave)
	var one_share := 1e6 - hero.hp
	check(cleft > 0.0 and is_equal_approx(cleft, one_share), "a cleave beside her hits her once (%.1f, one share %.1f)" % [cleft, one_share])
	kill(champ)
	kill(beside)
	hero.hp = hero.max_hp()
	await frames(2)
	var to_centre := await wait_until(func() -> bool: return hero.at_home and hero.grid_pos.distance_to(Vector2(game.player_village.center)) < 0.2, 10.0)
	check(home and to_centre, "with no enemy about she returns to the centre")

	# Downed: XP lost, no corpse, back at the end of the wave, same mode.
	hero.set_mode(Hero.Mode.GATHER)
	var corpses0 := cs.count()
	hero.take_damage(1e9)
	await frames(2)
	check(hero.dead and not hero.visible and hero.xp == 0 and cs.count() == corpses0, "a downed hero loses all XP, vanishes and leaves no corpse")
	check(
			not game.workers().has(hero)
			and not hero.is_in_group(Groups.MELEE_DEFENDERS) and not hero.is_in_group(Groups.VILLAGERS),
			"a downed hero neither works nor fights")
	check(hud.top_bar.hero_button.modulate != Color.WHITE and "downed" in hero.status(), "the HUD shows the hero is down")
	game.waves.wave_finished.emit(game.waves.wave)
	await frames(2)
	check(not hero.dead and hero.visible and is_equal_approx(hero.hp, hero.max_hp()) and hero.grid_pos.distance_to(Vector2(game.player_village.center)) < 0.5, "she revives in the village centre when the wave is over (dead %s, visible %s, HP %.0f/%.0f, %.2f from the centre, %s)" % [hero.dead, hero.visible, hero.hp, hero.max_hp(), hero.grid_pos.distance_to(Vector2(game.player_village.center)), hero.status()])
	check(hero.mode == Hero.Mode.GATHER, "her mode survives being downed")
	check(
			hero.is_in_group(Groups.MELEE_DEFENDERS) and not hero.is_in_group(Groups.VILLAGERS),
			"revived, she is a melee defender again, not a villager")
	# Downed between waves: back when the next one begins, not only after it.
	hero.take_damage(1e9)
	await frames(2)
	var between := not game.waves.in_progress() and "next wave begins" in hero.status()
	game.waves.wave_started.emit(game.waves.wave + 1)
	await frames(2)
	check(hero.dead == false and between and hero.visible and hero.grid_pos.distance_to(Vector2(game.player_village.center)) < 0.1, "downed between waves, she revives when the next one begins")
	game.waves.countdown = 99999.0

	# Gather: brings corpses home like a gatherer, a little fewer at a time.
	for g in civs("gatherer"):
		game.population.kill(g)
	var pile: Vector2i = outside_gate(gate, 2)
	for i in 4:
		cs.spawn("goblin", 3, Vector2(pile))
	var gold_g := game.economy.amount("gold")
	var max_carried := 0
	var t_run := 0.0
	var gj: GatherJob = hero.jobs[Hero.Mode.GATHER]
	await require_until(func() -> bool: return gj.target != null, 10.0)
	var fetched := gj.target
	check(order_camp() != null and hero.camp_target != null, "the hero is sent to a camp")
	check(
			fetched != null and cs.available().has(fetched) and gj.is_idle(),
			"a camp order: the corpse she was after is free at once")
	check("clearing a" in hero.status(), "her panel says what she is doing (%s)" % hero.status())
	await frames(2)
	hero.set_mode(hero.mode)
	while t_run < 90.0 and not (gj.state == GatherJob.State.RESTING and max_carried > 0):
		await get_tree().process_frame
		t_run += get_process_delta_time()
		max_carried = maxi(max_carried, gj.carried.size())
	check(max_carried == HeroData.instance().gather_capacity and game.economy.amount("gold") > gold_g, "Gather: the hero brings %d corpses home for gold" % max_carried)
	check(hero.xp >= max_carried, "each corpse earns her XP (XP %d)" % hero.xp)
	cs.clear_wave(99)

	# Explore: reveals fog, each step that uncovers land earns XP. (Here without
	# treasures or claims to go for first; the priorities: tests/world_bot.gd.)
	for o in game.world.map_objects:
		if o is Treasure:
			(o as Treasure).looted = true
		elif o is RuinedTower:
			o.village = game.villages[0]
		elif o is UnlockSite:
			(o as UnlockSite).used = true
	# (The explorers may have seen the whole map by now: fog falls again on
	# everything a stretch away from the village, for her to uncover.)
	refog_away_from_village(12.0)
	hero.set_mode(Hero.Mode.EXPLORE)
	var xp_e := hero.xp
	var ex0 := game.fog.explored_count()
	var explored := await wait_until(func() -> bool: return game.fog.explored_count() > ex0 + 10 and hero.xp > xp_e, 90.0)
	check(explored, "Explore: the hero uncovers fog and earns XP (+%d tiles)" % (game.fog.explored_count() - ex0))
	check(not civs("explorer").any(func(e: Explorer) -> bool: return e.target != Vector2i(-1, -1) and Vector2(e.target).distance_to(Vector2(hero.exploring_target())) < 1.0), "explorers don't head for the hero's patch of fog")
	# New tiles uncovered pay XP always, whatever she does (here: gathering by unknown land).
	var fresh_xp: Array[bool] = []
	var pos0 := hero.grid_pos
	for m in [Hero.Mode.GATHER, Hero.Mode.EXPLORE]:
		hero.set_mode(m)
		var unknown := Vector2i(-1, -1)
		for i in game.map.size * game.map.size:
			var t := Vector2i(i % game.map.size, i / game.map.size)
			if not game.fog.is_explored_by(0, t) and game.map.is_passable(t):
				unknown = t
				break
		var xp_g := hero.xp
		hero.grid_pos = Vector2(unknown)
		game.fog.update_surveillance()
		fresh_xp.append(unknown != Vector2i(-1, -1) and game.fog.is_explored_by(0, unknown) and hero.xp > xp_g)
	hero.grid_pos = pos0
	check(fresh_xp == [true, true], "new tiles she uncovers pay XP in any mode, not just while exploring (gather, explore: %s)" % str(fresh_xp))
	# A new mode while she flees takes effect at once, out where she is.
	await require_until(func() -> bool: return not hero.at_home and hero.grid_pos.distance_to(Vector2(game.player_village.center)) > 5.0, 60.0)
	# A tile next to her she can walk to (not a tree or water), the one nearest the
	# centre: she explores about as far out as her leash, and from inside it she
	# would ignore a chaser past it and out of her reach.
	var by: Vector2i = hero.current_tile()
	var by_d := INF
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var nb: Vector2i = hero.current_tile() + d
		var nb_d := Vector2(nb).distance_to(Vector2(game.player_village.center))
		if nb_d < by_d and game.world.pathing.find_path(hero.current_tile(), nb).size() > 0:
			by = nb
			by_d = nb_d
	var chaser := spawn_dummy("goblin", Vector2(by), 50.0, far)
	var fled_e := await wait_until(func() -> bool: return hero.evading, 3.0)
	hero.set_mode(Hero.Mode.GATHER)
	await frames(2)
	check(fled_e and hero.evading, "fleeing in Explore, switched to Gather with the enemy still near: she flees on")
	hero.set_mode(Hero.Mode.PROTECT)
	await frames(2)
	var away := hero.grid_pos.distance_to(Vector2(game.player_village.center))
	check(not hero.evading and not hero.at_home and away > 3.0, "switched to Protect while fleeing: she stops at once, out in the field (%.1f tiles out)" % away)
	var hit := await wait_until(func() -> bool: return chaser.hp < chaser.max_hp, 10.0)
	check(hit and hero.target == chaser, "and fights the enemy right there")
	# Switching modes back and forth while she fights (Protect -> Explore ->
	# Protect every few frames): her blows never come faster than the cooldown.
	var blow_times: Array[float] = []
	var hp_was := chaser.hp
	var t_sw := 0.0
	var n_frame := 0
	while t_sw < 8.0:
		n_frame += 1
		if n_frame % 3 == 0:
			hero.set_mode(Hero.Mode.EXPLORE)
			hero.set_mode(Hero.Mode.PROTECT)
		await get_tree().process_frame
		t_sw += get_process_delta_time()
		if chaser.hp < hp_was:
			blow_times.append(t_sw)
		hp_was = chaser.hp
	var gap := INF
	for k in range(1, blow_times.size()):
		gap = minf(gap, blow_times[k] - blow_times[k - 1])
	check(blow_times.size() >= 3 and gap >= HeroData.instance().attack_cooldown - 0.02, "switching modes while she fights gives no faster blows (%d blows in 8 s, the closest %.2f s apart, cooldown %.1f s)" % [blow_times.size(), gap, HeroData.instance().attack_cooldown])
	hero.set_mode(Hero.Mode.PROTECT)
	chaser.take_damage(1e9)
	hero.set_mode(Hero.Mode.EXPLORE)

	# Build: works on sites like a builder (at half speed) even with no builder left.
	for b in civs("builder"):
		game.population.kill(b)
	hero.set_mode(Hero.Mode.BUILD)
	game.economy.add("materials", 500)
	game.economy.add("gold", 500)
	var spot := find_spot("training", game.player_village.center + Vector2i(0, 7))
	var m0 := game.economy.amount("materials")
	var g0 := game.economy.amount("gold")
	var grounds: TrainingGrounds = game.construction.place("training", spot)
	check(grounds != null and grounds is TrainingGrounds, "training grounds placed")
	if grounds == null:
		return
	var cost := BuildingData.find(&"training").cost.to_dict()
	check(game.economy.amount("materials") == m0 - cost["materials"] and game.economy.amount("gold") == g0 - cost["gold"], "training grounds cost %d materials and %d gold" % [cost["materials"], cost["gold"]])
	check(grounds.tiles().size() == 4 and grounds.tiles().all(func(t: Vector2i) -> bool: return map.building_at(t) == grounds), "training grounds take 2x2 tiles")
	var xp_b := hero.xp
	var bj := hero.jobs[Hero.Mode.BUILD] as BuildJob
	var building := await wait_until(func() -> bool: return bj.site == grounds and grounds.progress > 0.0, 60.0)
	check(building, "Build: the hero builds with no builder around")
	var interrupts := grounds.interrupts
	order_camp()
	check(
			hero.camp_target != null and not grounds.has_builder() and bj.is_idle()
			and grounds.interrupts == interrupts,
			"a camp order: her building site is free at once, and doesn't count as fled from")
	await frames(2)
	hero.set_mode(hero.mode)
	var again := await wait_until(func() -> bool: return bj.state == BuildJob.State.BUILDING, 30.0)
	check(again and bj.site == grounds, "and claims it again to build on")
	var built := await wait_until(func() -> bool: return grounds.complete, 120.0)
	check(built and hero.xp > xp_b, "she finishes the training grounds and earns XP while building (+%d)" % (hero.xp - xp_b))

	# Train without a unit there: she protects instead, and drops the fight once a unit is ready.
	hero.set_mode(Hero.Mode.TRAIN)
	await frames(2)
	check(hero.effective_mode() == Hero.Mode.PROTECT and "protecting" in hero.status(), "Train with no unit at the grounds: the hero protects")
	hud.hero_panel.visible = true
	hud.hero_panel.refresh()
	check("No unit ready" in hud.hero_panel.train_label.text and not hud.hero_panel.train_bar.visible, "the panel says no unit is ready")
	var foe := spawn_dummy("goblin", Vector2(outside_gate(gate, 3)), 1000.0, far)
	await require_until(func() -> bool: return hero.target == foe, 10.0)
	var archer := game.army.recruit("archer")
	check(archer != null and game.army.station(archer, grounds), "an archer is sent to the training grounds")
	var arrived := await wait_until(func() -> bool: return grounds.garrison == archer and archer.state == MilitaryUnit.State.STATIONED, 60.0)
	check(arrived and grounds.is_ready_for_training(), "the archer takes the grounds' unit slot")
	var dropped := await wait_until(func() -> bool: return hero.target == null and hero.training_at == grounds, 3.0)
	check(dropped, "as soon as a unit is ready she abandons the fight and heads for the grounds")
	foe.take_damage(1e9)
	game.waves.countdown = 99999.0

	# Training: XP moves from the hero to the unit, which levels up without gold.
	var need0 := archer.train_xp_needed()
	check(is_equal_approx(need0, MilitaryData.find(&"archer").train_xp.x), "level 2 needs %d XP on normal" % int(need0))
	hero.xp = int(need0) + 25
	var gold_t := game.economy.amount("gold")
	var at := await wait_until(func() -> bool: return hero.training_at == grounds and hero.grid_pos.distance_to(Vector2(grounds.work_tile())) < 0.3, 60.0)
	check(at, "the hero walks to the training grounds")
	var partial := await wait_until(func() -> bool: return archer.train_xp > 0.0, 10.0)
	hud.hero_panel.refresh()
	check(partial and "XP needed" in hud.hero_panel.train_label.text and hud.hero_panel.train_bar.visible and hud.hero_panel.train_bar.value > 0.0, "the panel shows XP needed, XP she has and the progress (%s)" % hud.hero_panel.train_label.text)
	check("Training to level 2" in " ".join(grounds.info()["lines"]), "the grounds' panel shows the unit's training progress")
	var leveled := await wait_until(func() -> bool: return archer.level == 1, 60.0)
	check(leveled and game.economy.amount("gold") == gold_t, "the archer reaches level 2 by training, without gold")
	check(hero.xp == 25 and archer.train_xp == 0.0, "exactly the XP needed was passed on (hero has %d left)" % hero.xp)
	# After a level-up she pauses (real seconds), so her mode can be changed and her XP kept.
	check(hero.train_pause > 0.0 and "pausing after a level-up" in hero.status() and logged("reached level 2. The hero pauses", EventLog.Level.INFO), "after the level-up the hero pauses, and says so (%s)" % hero.status())
	hud.hero_panel.refresh()
	check("change her mode now to keep her XP" in hud.hero_panel.train_label.text, "the hero panel shows the pause")
	# 1.5 s by the clock the pause counts (frame time, unscaled), not the wall
	# clock: headless frames come much faster than real time.
	var t_pause := 0.0
	while t_pause < 1.5:
		await get_tree().process_frame
		t_pause += get_process_delta_time() / maxf(Engine.time_scale, 0.001)
	check(hero.xp == 25 and archer.train_xp == 0.0, "during the pause (%.0f s, even at %.0fx speed) no XP goes on" % [HeroData.instance().train_pause, Engine.time_scale])
	hero.set_mode(Hero.Mode.PROTECT)
	await frames(2)
	check(hero.xp == 25 and hero.train_pause == 0.0, "changing her mode then keeps her XP")
	hero.set_mode(Hero.Mode.TRAIN)
	check(archer.train_xp_needed() > need0, "the next level needs more XP (%d > %d)" % [int(archer.train_xp_needed()), int(need0)])
	game.difficulty = Settings.Difficulty.HARD
	var need_hard := archer.train_xp_needed()
	game.difficulty = Settings.Difficulty.EASY
	var need_easy := archer.train_xp_needed()
	game.difficulty = Settings.Difficulty.NORMAL
	check(need_hard > archer.train_xp_needed() and need_easy < archer.train_xp_needed(), "XP needed grows with difficulty (easy %d, normal %d, hard %d)" % [int(need_easy), int(archer.train_xp_needed()), int(need_hard)])
	hero.xp = 0
	await wait(1.0)
	check("no XP left" in hero.status() and hero.training_at == grounds, "with no XP left she waits at the grounds")
	# Its bar is redrawn when it moves, not every frame.
	var draws: Array[int] = [0]
	var count_draw := func() -> void: draws[0] += 1
	grounds.draw.connect(count_draw)
	await frames(10)
	var idle_draws := draws[0]
	archer.train_xp += 1.0
	await frames(3)
	check(
			idle_draws == 0 and draws[0] == 1,
			"the grounds redraw once for new XP, not while nothing changes (%d, %d)" % [idle_draws, draws[0]],
	)
	archer.train_xp -= 1.0
	grounds.draw.disconnect(count_draw)
	while archer.can_train():
		archer.level += 1
	await wait(0.5)
	check(not grounds.is_ready_for_training() and hero.effective_mode() == Hero.Mode.PROTECT, "a fully trained unit frees the hero to protect")
	var others_ok := true
	for u in military_xp0:
		if is_instance_valid(u) and u != archer:
			others_ok = others_ok and u.level == military_xp0[u][0] and u.train_xp == military_xp0[u][1]
	check(others_ok, "other military units gain no XP from fighting")
	game.army.unstation(archer)
	hero.set_mode(Hero.Mode.PROTECT)
	hud.hero_panel.visible = false
	await require_until(func() -> bool: return game.army.walking().is_empty(), 60.0)
	await _test_hero_leash(far)


## A direction from the centre in which the ground around her leash's edge is
## open, so that only the leash decides whom she goes for; ZERO if there is none.
func _open_way_out() -> Vector2:
	var centre := Vector2(game.player_village.center)
	var leash := HeroData.instance().leash
	for i in 64:
		var dir := Vector2.from_angle(TAU * i / 64.0)
		var open := true
		for step in 12:
			var t := Vector2i((centre + dir * (leash - 2.0 + step * 0.5)).round())
			open = open and game.world.pathing.is_walkable(t)
		if open and game.world.pathing.can_reach(game.player_village.center, Vector2i((centre + dir * leash).round())):
			return dir
	return Vector2.ZERO


## Protect by the edge of her leash, she just inside it: an enemy past it is
## struck within her reach, ignored out of it, and never followed over the line.
func _test_hero_leash(far: Vector2i) -> void:
	var hero := game.hero
	var worn := hero.equipped.duplicate()
	var centre := Vector2(game.player_village.center)
	var leash := HeroData.instance().leash
	var dir := _open_way_out()
	check(dir != Vector2.ZERO, "(open ground by the edge of her leash)")
	if dir == Vector2.ZERO:
		return
	var post := centre + dir * (leash - 0.1)
	var beside := centre + dir * (leash + 0.4)
	var beyond := centre + dir * (leash + 1.5)
	await clear_enemies()
	hero.hp = hero.max_hp()
	# A new mode each time: she looks for an enemy at once.
	hero.set_mode(Hero.Mode.REST)
	hero.set_grid_pos(post)
	var foe := spawn_dummy("goblin", beyond, 1000.0, far)
	hero.set_mode(Hero.Mode.PROTECT)
	var went_for := await wait_until(func() -> bool: return hero.target != null, 1.5)
	check(
			not went_for and is_equal_approx(foe.hp, foe.max_hp) and hero.grid_pos.distance_to(centre) < leash - 0.5,
			"an enemy past her leash and out of her reach is ignored: she walks home")

	hero.set_mode(Hero.Mode.REST)
	hero.set_grid_pos(post)
	foe.set_grid_pos(beside)
	hero.set_mode(Hero.Mode.PROTECT)
	var struck := await wait_until(func() -> bool: return foe.hp < foe.max_hp, 3.0)
	check(struck and hero.target == foe, "an enemy just past her leash and within her reach is struck")

	# Thrown axes reach that far: she throws from where she stands.
	hero.wear({ItemData.Slot.WEAPON: &"throwing_axes"})
	hero.set_mode(Hero.Mode.REST)
	hero.set_grid_pos(post)
	var hp0 := foe.hp
	hero.set_mode(Hero.Mode.PROTECT)
	var thrown := await wait_until(func() -> bool: return foe.hp < hp0, 4.0)
	check(thrown and hero.grid_pos.distance_to(post) < 0.1, "with throwing axes she strikes it there without a step")
	hero.wear(worn)
	await clear_enemies()

	# One steps out of reach right after she picked it, long before she thinks
	# again. The rat is after no farm (it does nothing at all), so it is no exception.
	for kind: String in ["goblin", "rat"]:
		foe = spawn_dummy(kind, beside, 1000.0, far)
		foe.process_mode = Node.PROCESS_MODE_DISABLED
		hero.set_mode(Hero.Mode.REST)
		hero.set_grid_pos(post)
		hero.set_mode(Hero.Mode.PROTECT)
		var picked := await wait_until(func() -> bool: return hero.target == foe, 1.0)
		foe.set_grid_pos(beyond)
		var over := await wait_until(func() -> bool: return hero.grid_pos.distance_to(centre) > leash, 1.5)
		check(
				picked and not over and hero.target == null,
				"a %s steps out of her reach: she doesn't follow it past her leash" % kind)
		foe.process_mode = Node.PROCESS_MODE_INHERIT
		await clear_enemies()
	game.waves.countdown = 99999.0
	hero.hp = hero.max_hp()


## A goblin standing `at`, not walking.
func still_goblin(at: Vector2) -> Enemy:
	game.waves._spawn({"kind": "goblin", "spawn": game.map.land_spawns()[0], "hp_scale": 1.0, "village": game.player_village})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(at)
	e.speed = 0.0
	e.follow(PackedVector2Array([at, at + Vector2(0.001, 0)]))
	return e


## Config.FLEE_*: a fleeing villager looks every few seconds whether the enemies
## are gone and goes back to work from where it is; an explorer runs away from
## them, not home.
func _test_flee_resume() -> void:
	var v := game.player_village
	var fo: Forester = null
	for c in game.population.civilians:
		if c is Forester:
			fo = c
	if fo == null:  # (the game so far may have cost us him: a new one, a camp and a hut for him)
		if game.world.buildings.filter(func(b: Building) -> bool: return b is WorkerCamp and b.village == v and b.working()).is_empty():
			var camp := game.construction.place("camp", find_spot("camp", v.center + Vector2i(6, -6)))
			game.construction.queue.erase(camp)
			camp.progress = camp.build_time
			game.construction.complete(camp)
		if game.population.free_homes().is_empty():
			var spare := game.population.civilians.filter(func(c: Civilian) -> bool: return c.role in ["gatherer", "explorer", "builder"])
			game.population.retire(spare.back() if not spare.is_empty() else game.population.civilians.back())
		game.economy.add("food", 200)
		game.economy.add("materials", 100)
		fo = game.population.recruit("forester") as Forester
	var out := await wait_until(func() -> bool: return fo != null and fo.state == Forester.State.CHOPPING, 90.0)
	var e := still_goblin(fo.grid_pos + Vector2(1.5, 0.0))
	var fled := await wait_until(func() -> bool: return fo.evading, 3.0)
	if is_instance_valid(e):
		kill(e)
	var back := await wait_until(func() -> bool: return not fo.evading, Config.FLEE_CHECK_EVERY + 1.0)
	check(out and fled and back and not fo.at_home and fo.state != Forester.State.GOING_HOME, "a forester who fled goes back to work once the goblin is gone, without walking home first")
	# The explorer runs off sideways, away from the goblin, then explores on.
	var ex: Explorer = null
	for c in game.population.civilians:
		if c is Explorer:
			ex = c
	if ex == null:
		ex = game.population.recruit("explorer") as Explorer
	var hero_mode: int = game.hero.mode
	game.command("hero_mode", {"mode": Hero.Mode.REST})  # (she'd go for the goblin)
	# (out in the field 14 tiles from home, on its way: there may be no fog left by now)
	var spot := Vector2i(-1, -1)
	for i in 32:
		var t := v.center + Vector2i((Vector2.from_angle(TAU * i / 32.0) * 14.0).round())
		if game.world.pathing.is_walkable(t) and game.world.pathing.can_reach(v.center, t) and game.fog.is_explored_by(v.id, t):
			spot = t
			break
	var far := spot != Vector2i(-1, -1)
	if far:
		ex._set_home(false)
		ex.set_grid_pos(Vector2(spot))
		ex.job.resume()
	var home_dir := (Vector2(v.center) - ex.grid_pos).normalized()
	var at := ex.grid_pos - home_dir * 2.0  # (between it and the far fog)
	var e2 := still_goblin(at)
	var fled2 := await wait_until(func() -> bool: return ex.evading, 3.0)
	var end := ex.path[ex.path.size() - 1] if ex.path.size() > 0 else ex.grid_pos
	check(far and fled2 and ex._fleeing_away and end.distance_to(at) >= Config.FLEE_CLEAR_RADIUS - 0.5 and end.distance_to(Vector2(v.center)) > 3.0,
		"an explorer runs away from the goblin, not home (%.1f tiles from it; goblin alive %s)" % [end.distance_to(at), is_instance_valid(e2) and not e2.dead])
	if is_instance_valid(e2):
		kill(e2)
	var back2 := await wait_until(func() -> bool: return not ex.evading, Config.FLEE_CHECK_EVERY + 1.0)
	check(back2 and not ex.at_home and ex.job.state != ExploreJob.State.RESTING, "and its job goes on from there once it is gone (exploring, or home when nothing is left to find)")
	game.command("hero_mode", {"mode": hero_mode})
	await clear_enemies()


## Recovering (Config.CIVILIAN_RECOVER_SHARE, docs/village-design.md): a hit
## that leaves a villager below the share sends them home (a flee ends there),
## where they stay until full, then back to work; above it they flee and work
## on; a poison tick counts as a hit, a max HP rise doesn't; never the hero.
func _test_recovering() -> void:
	var v := game.player_village
	var share := Config.CIVILIAN_RECOVER_SHARE
	var fo: Forester = null
	for c in game.population.civilians:
		if c is Forester:
			fo = c
	var chopping := func() -> bool: return fo.state == Forester.State.CHOPPING and fo.is_exposed() and not fo.evading
	# Above the share: he flees, then works on out there.
	var out := await wait_until(chopping, 90.0)
	fo.hp = fo.max_hp()
	fo.take_damage(fo.max_hp() * (1.0 - share) * 0.5)
	var fled := fo.evading and not fo.recovering
	var back := await wait_until(func() -> bool: return not fo.evading, Config.FLEE_CHECK_EVERY + 1.0)
	check(out and fled and back and not fo.at_home and not fo.recovering,
		"a hit that leaves the forester above the recovering share: he flees, then works on out there (HP %.0f / %.0f)" % [fo.hp, fo.max_hp()])
	# Below it, no enemy near: home at once with the wood he carries, and there until full.
	out = await wait_until(chopping, 60.0)
	var delivered := fo.camp.delivered
	fo.carrying = 2
	fo.take_damage(fo.hp - fo.max_hp() * share * 0.5)
	check(out and fo.recovering and fo.evading and fo.status_text() == "going home to recover" and logged("%s goes home to recover" % fo.label(), EventLog.Level.DEBUG),
		"a hit below the share: the forester goes home to recover, and the log says so (DEBUG; %s)" % fo.status_text())
	var home := await wait_until(func() -> bool: return fo.at_home, 60.0)
	check(home and fo.recovering and fo.carrying == 0 and fo.camp.delivered == delivered + 2, "he walks home, the wood he carried delivered there")
	fo.rest_timer = 0.0
	await wait(1.0)
	check(fo.at_home and fo.recovering and fo.hp < fo.max_hp() and fo.status_text() == "recovering",
		"at home he stays while hurt, rested or not (%s, HP %.1f / %.0f)" % [fo.status_text(), fo.hp, fo.max_hp()])
	var full := await wait_until(func() -> bool: return not fo.recovering, fo.max_hp() / Config.CIVILIAN_REGEN + 3.0)
	check(full and fo.hp >= fo.max_hp() and fo.status_text() != "recovering", "he regens to full HP, and recovering ends")
	check(await wait_until(func() -> bool: return not fo.at_home, 10.0), "then he goes back to work")
	# Poison: each tick is a hit; only the HP now counts, not what is still to come.
	out = await wait_until(chopping, 60.0)
	fo.hp = fo.max_hp() * share + 1.5
	Poison.give(fo, 1.0, null)
	var first := not fo.recovering and fo.hp >= fo.max_hp() * share and Poison.of(fo) != null
	var ticked := await wait_until(func() -> bool: return fo.recovering, 3.0)
	check(out and first and ticked and fo.hp < fo.max_hp() * share, "poison: the first tick leaves him above the share (no recovering for the poison to come), a later one below it starts recovering")
	check(await wait_until(func() -> bool: return fo.at_home, 60.0), "and he goes home with it")
	fo.hp = fo.max_hp()
	# A max HP rise alone (Thick-skinned) starts nothing.
	out = await wait_until(func() -> bool: return not fo.recovering and not fo.at_home, 30.0)
	var had := v.research.done.has(&"thick_skinned")
	fo.hp = fo.max_hp() * share + 0.5
	if not had:
		v.research.done.append(&"thick_skinned")
	await wait(0.5)
	var rose := fo.hp < fo.max_hp() * share
	check(out and (had or rose) and not fo.recovering, "his max HP rising (Thick-skinned) to leave him below the share starts no recovering (HP %.1f / %.0f)" % [fo.hp, fo.max_hp()])
	if not had:
		v.research.done.erase(&"thick_skinned")
	fo.hp = fo.max_hp()
	# Fleeing away (the explorer): the flee runs as usual but ends at home.
	var ex: Explorer = null
	for c in game.population.civilians:
		if c is Explorer:
			ex = c
	var hero_mode: int = game.hero.mode
	game.command("hero_mode", {"mode": Hero.Mode.REST})  # (she'd go for the goblin)
	var spot := Vector2i(-1, -1)
	for i in 32:
		var t := v.center + Vector2i((Vector2.from_angle(TAU * i / 32.0) * 14.0).round())
		if game.world.pathing.is_walkable(t) and game.world.pathing.can_reach(v.center, t) and game.fog.is_explored_by(v.id, t):
			spot = t
			break
	var far := ex != null and spot != Vector2i(-1, -1)
	if far:
		ex.hp = ex.max_hp()
		ex._set_home(false)
		ex.set_grid_pos(Vector2(spot))
		ex.job.resume()
		var at := ex.grid_pos - (Vector2(v.center) - ex.grid_pos).normalized() * 2.0
		var e := still_goblin(at)
		var away := await wait_until(func() -> bool: return ex.evading, 3.0)
		ex.take_damage(ex.hp - ex.max_hp() * share * 0.5)
		# (fleeing away, its status is the flee's, not "going home to recover")
		var on := ex.recovering and ex.evading and ex.status_text() == "fleeing from enemies"
		if is_instance_valid(e):
			kill(e)
		var home2 := await wait_until(func() -> bool: return ex.at_home, 90.0)
		check(away and on and home2 and ex.recovering, "an explorer hit below the share while fleeing away runs on, then home instead of back to work")
		ex.hp = ex.max_hp()
	else:
		check(false, "an explorer and a spot to send it to for the recovering test")
	game.command("hero_mode", {"mode": hero_mode})
	# The hero has her own Rest mode: a hit leaves her as she is.
	var hero := game.hero
	var hero_hp := hero.hp
	hero.hp = hero.max_hp()
	hero.take_damage(hero.max_hp() * (1.0 - share * 0.4))
	await frames(2)
	check(not hero.dead and not hero.recovering and int(hero.mode) == hero_mode and not logged("%s goes home to recover" % hero.label()), "the hero badly hurt does not recover like a villager")
	hero.hp = maxf(hero_hp, 1.0)
	await clear_enemies()


## The army eats, goes hungry at 0 food, and named villagers starve last
## (docs/village-design.md §2a). Food is at 0 when this starts.
func _hunger_checks() -> void:
	var pop := game.population
	game.economy.add("gold", 500)
	var base := pop.upkeep()
	var u := game.army.recruit("archer")
	check(u != null and is_equal_approx(pop.upkeep() - base, Config.MILITARY_UPKEEP_BASE), "a level 1 archer eats MILITARY_UPKEEP_BASE food per second")
	var top := Config.MAX_UNIT_LEVEL - 1
	var want := Config.MILITARY_UPKEEP_BASE * (1.0 + Config.MILITARY_UPKEEP_PER_LEVEL * top) * Config.MILITARY_UPKEEP_SPEC
	check(is_equal_approx(MilitaryData.find(&"crossbowman").upkeep_at(top), want), "a level 10 specialisation eats base x (1 + per_level x 9) x spec")
	check(pop.food_per_second() < 0.0 and is_equal_approx(pop.upkeep(), Config.FOOD_UPKEEP * pop.count() + pop.army_upkeep()), "the food flow counts the army's upkeep")
	await frames(2)
	check(pop.starving and u.hungry() and is_equal_approx(u.rate(game), 1.0 - Config.HUNGER_PENALTY), "food at 0: the army is hungry, its timers run HUNGER_PENALTY slower")
	check(u.food_lines().any(func(l: String) -> bool: return l.begins_with("Hungry")), "a hungry unit's panel says so")
	var c: Dictionary = game.stats.villages[game.player_village.id]["c"]
	var hungry_before := float(c.get("hungry_time", 0.0))
	await frames(10)
	check(float(c.get("hungry_time", 0.0)) > hungry_before, "the statistics count the time out of food")
	var post: MilitaryPost = null
	for b in game.world.buildings:
		if b is MilitaryPost and b.village == game.player_village and game.army.station_error(u, b) == "":
			post = b
			break
	check(post != null and game.army.station(u, post), "the hungry archer walks to a post")
	var s := u.walker as Soldier
	if s != null:
		var ground := game.world.map.walk_factor(s.current_tile())
		check(is_equal_approx(s._walk_factor(), ground * (1.0 - Config.HUNGER_PENALTY)), "a hungry soldier walks HUNGER_PENALTY slower")
		var hp := u.hp
		s.take_damage(5.0, null, Damage.Category.MELEE)
		check(is_equal_approx(hp - u.hp, 5.0 * (1.0 + Config.HUNGER_PENALTY)), "a hungry soldier takes HUNGER_PENALTY more damage")
		u.hp = u.max_hp()
		check(s.sprite.get_node_or_null("HungerMark") != null, "a soldier carries the hunger mark")
	game.economy.add("food", 200)
	await frames(2)
	check(not pop.starving and not u.hungry() and is_equal_approx(u.rate(game), 1.0), "food again: nobody is hungry")
	var army_ate := float(c.get("spend.food.upkeep_army", 0.0))
	await frames(10)
	check(float(c.get("spend.food.upkeep_army", 0.0)) > army_ate and float(c.get("spend.food.upkeep_villagers", 0.0)) > 0.0, "the statistics count the food the army and the villagers eat")
	if s != null and is_instance_valid(s):
		check(is_equal_approx(s._walk_factor(), game.world.map.walk_factor(s.current_tile())), "fed, a soldier walks at its speed again")
	# Who starves first: ordinary villagers, then named ones.
	var civs := pop.civilians.duplicate()
	if civs.size() >= 2:
		for civ: Civilian in civs:
			civ.given_name = "Named"
		var plain: Civilian = civs[0]
		plain.given_name = ""
		var picks := {}
		for i in 20:
			picks[pop.starve_victim()] = true
		check(picks.size() == 1 and picks.has(plain), "an ordinary villager starves before any named one")
		plain.given_name = "Named"
		check(pop.starve_victim() != null, "with only named villagers left, one of them starves")
		for civ: Civilian in civs:
			civ.given_name = ""


## Does `s` extend EnemyBehavior? (Asked of the script, so nothing is made.)
func _is_behavior(s: Script) -> bool:
	while s != null:
		if s == EnemyBehavior:
			return true
		s = s.get_base_script()
	return false



## A tree's chop time is its species' at its stage (§2: a variant never changes
## behaviour): every tree of one species and stage on the map takes as long as
## `tree`'s kind, more than 0, a dead tree less than a grown one.
func _check_chop_times(tree: Vector2i) -> void:
	var w := game.world
	var m := game.map
	var by_kind := {}
	var same := true
	for k in m.size * m.size:
		var t := Vector2i(k % m.size, k / m.size)
		if not m.has_tree(t):
			continue
		var key := "%s %d" % [m.plant_at(t).display_name, m.plant_stage_at(t)]
		var took: float = by_kind.get(key, w.tree_chop_time(t))
		same = same and is_equal_approx(took, w.tree_chop_time(t))
		by_kind[key] = took
	var what := "%s at stage %s" % [m.plant_at(tree).display_name, PlantData.STAGES[m.plant_stage_at(tree)]]
	check(w.tree_chop_time(tree) > 0.0 and same, "chop time comes from the tree's species and stage (%s: %.0fs)" % [
		what, w.tree_chop_time(tree)])
	var grown := PlantData.stage_index(&"grown")
	var dead := PlantData.stage_index(&"dead")
	var plant := m.plant_at(tree)
	check(plant.stage_chop_time(dead) < plant.stage_chop_time(grown), "a dead tree is chopped sooner than a grown one")


## The start farm takes a spot in a better soil band (Farm.soil_band) before a
## nearer one (Construction.start_spot): every buildable tile near the village,
## outside its walls, gets the fertile buildable ground of the lowest band, then
## one farm's tiles farther out the ground of the highest. The grounds are put
## back after.
func _check_start_farm_soil() -> void:
	var map := game.map
	var worse := -1
	var better := -1
	for i in GroundData.count():
		var g := GroundData.at(i)
		if not g.buildable or g.fertility <= 0.0:
			continue
		if worse == -1 or g.fertility < GroundData.at(worse).fertility:
			worse = i
		if better == -1 or g.fertility > GroundData.at(better).fertility:
			better = i
	var better_band := Farm.soil_band(GroundData.at(better).fertility)
	if Farm.soil_band(GroundData.at(worse).fertility) == better_band:
		print("  (skipped: every fertile buildable ground is in one soil band)")
		return
	var saved := map.grounds.duplicate()
	var painted := map.grounds.duplicate()
	var centre := game.player_village.center
	var size := BuildingData.find(&"farm").size
	# Past the start's radius too, so no spot at its edge keeps a tile of the old ground.
	var r := Config.START_BUILDING_RADIUS + size
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t := centre + Vector2i(dx, dy)
			if not game.player_village.rect.has_point(t) and map.buildable_at(t):
				painted[map.index(t)] = worse
	map.grounds = painted
	var nearest := game.construction.start_spot(&"farm")
	if nearest == Vector2i(-1, -1):
		map.grounds = saved
		print("  (skipped: no room for a farm near the village)")
		return
	# A spot farther out, clear of the nearest one's tiles; one the start skips
	# (by a gate, hidden behind the walls or a tree) leaves the nearest: then try another.
	var far_from := Vector2(nearest).distance_to(Vector2(centre))
	var got := nearest
	var tries := 0
	for dy in range(-Config.START_BUILDING_RADIUS, Config.START_BUILDING_RADIUS + 1):
		for dx in range(-Config.START_BUILDING_RADIUS, Config.START_BUILDING_RADIUS + 1):
			var t := centre + Vector2i(dx, dy)
			var apart := maxi(absi(t.x - nearest.x), absi(t.y - nearest.y)) >= size
			var far := apart and Vector2(t).distance_to(Vector2(centre)) > far_from
			if got != nearest or tries >= 10 or not far or game.construction.placement_error(&"farm", t, true) != "":
				continue
			tries += 1
			var trial := painted.duplicate()
			for f in Building.footprint(t, size):
				trial[map.index(f)] = better
			map.grounds = trial
			got = game.construction.start_spot(&"farm")
	var got_band := Farm.soil_band(Farm.fertility(map, Building.footprint(got, size)))
	map.grounds = saved
	var band_name: String = Farm.Soil.keys()[got_band]
	var text := "the start farm takes better soil before a nearer spot (%s, tried %d)" % [band_name, tries]
	check(tries > 0 and got_band == better_band, text)
