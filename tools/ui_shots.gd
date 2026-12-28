extends Node
## Screenshots of the UI on a real display, for looking at the layout (headless
## runs can't render): the title screen, the map editor (both views, layers,
## tools, inspector, dialogs, the picker, portrait), the co-op lobby with a map
## file, a game on a map with an abandoned village, (`--only=swap`)
## dragging stationed units onto each other to swap them (mouse in landscape,
## real touch events in portrait), and (`--only=saves`) saving and loading:
## the settings with Save / Load, the save page, Continue, the save list (in
## landscape and portrait), and (`--only=siege`) building HP: hurt, devastated
## and upgraded walls, gates and buildings, their panels, a repair under way,
## goblins hitting a gate, the library's gate entry and the statistics, and
## (`--only=scenario`) scenario 1: the campaign page, the intro cutscene, the
## walk home, the arrival, the cards and objectives, the outro and the end
## (landscape, and the intro and a card in portrait; the campaign map: all
## open, a release build's progress with seals, a card, portrait); (`--only=campaign`)
## scenarios 2 and 3: Pell's arrival, his stall and its panel, a talk between
## waves, the Wardline's start, a journal page, a restored ruin and the road;
## (`--only=away`) scenarios 4 and 5: Wenna, the warehouse and the guild
## house, the rival's offer (a choice), a plundering goblin; the empty fort,
## the citadel in its pass, Sigmund found by his tent, a page (the game grey
## behind it), the Legion with its named captains;
## (`--only=exile`) scenarios 6 and 7: Anselm, the field of the fallen, the
## graveyard filling; Fiona at the gate, Brenna's tent, the druids' grove and
## its panel, Fiona's house;
## (`--only=court`) scenarios 8 and 9 (`--only=abbey`: just 9): Lothar under his flag, a crypt and its
## guards, a Legion camp and its panel, the Legion's kinds on a road, Rurik;
## the drowned abbey on its island with the octopus, the harbour and church, the octopus holding a priest, the eldest priest, Lysa coming, the seal struck, the leviathan;
## (`--only=siren_dive`) a siren before her first dive and after surfacing again
## (the pictures must match; it prints the sprite's offset), after a hit and a second dive;
## (`--only=ghouls`) ghouls: a pack, a still corpse, a downed one twitching, the
## rise, a risen one, one laid to rest, the library and the statistics;
## (`--only=spiders`) a spider mother laying eggs, eggs wobbling and hatching,
## the broken shells, spiderlings at a gate, undead ones, the library, and
## (`--only=undead_spiders`) a spider mother raised by a necromancer, in real
## time: the spell, her first clutch at once, undead eggs hatching, her next
## clutch, an acolyte's holy beams on undead spiderlings, her crumbling, her
## library entry (with the log at Debug; it prints what it sees), and
## (`--only=wrathwood`) a tree waking up under a forester's axe, the living
## tree chasing him, its roots holding the hero, smashing the camp, its log, and the library's Damage tab;
## (`--only=death_priest`) a Death Priest's ray without the HUD: step by step from a tower,
## feeding the unholy around its target, and on a sortie;
## (`--only=ghosts`) a ghost: faded on its road, revealed by a light stone, hunting
## its villager (solid, the villager runs), roaming and vanishing; prints what it
## sees; (`--only=vultures`) vultures; (`--only=riders`) wolves and riders: a wolf
## pack, a goblin raider charging a villager and circling the village, one
## unhorsed by its wolf's corpse, Legion cavalry with its footmen, the mounted
## captains and commanders (a hurt horse's bar), Rhodri on foot, an undead
## horse bolting, and the library's raider and halberdier;
## (`--only=relics`) relics: the library's Relics page, the armoury's Relics
## tab, the tactical map's rumours, the market's relic offer,
## a dropped relic;
## (`--only=banners`) banner cloth in all nine colours (docs/village-design.md §12):
## one village in crimson per material, then eight villages in their colours,
## levels 1 to 5 round each village, cloth pixels compared with the colour;
## (`--only=map`) the tactical map (M): manned towers with their rings, a hurt
## wall, the hero and units out, goblins on the roads, zoomed, toggles off,
## portrait; (`--only=tactical_map`, not in the full run) its chrome: M, each toggle hovered
## and clicked off and on, the wheel, Close hovered and pressed, Esc, landscape and portrait;
## (`--only=picking`) picking on the map in scenario 9's harbour village: taps
## through the church to the gate and wall behind it, the church see-through
## (it prints how long picking and measuring take on this renderer).
## (`--only=upgrade`) a unit's upgrade dialog: locked branches, prices too dear, the shield
## bearer, downed, a single option, the archer's, summoner's and acolyte's branches, a sheet of
## every unit card, portrait; (`--only=upgrade_dialog`, not in the full run) the same dialog in
## landscape and portrait, driven by mouse and keys: hover and press on a buy button, a bought
## level-up, Esc and the close button; (`--only=hud_overlay`, not in the full run) the end
## screens (won, lost: hover and press, session ended) and the co-op pause (grey below the top
## bar, the host's banner) in landscape and portrait; (`--only=confirm_dialog`, not in the full
## run) the confirmation (retire, back to title over the settings, a final research choice too
## dear and then affordable): hover and press, Cancel, Esc; (`--only=settings`, not in the full
## run) the settings (pause menu) in landscape and portrait: hover and press, the log level, the
## Save page (a name in use, save over it), the load list, the Debug page and its enemy and item
## lists, Esc back through them, co-op (the game keeps running), the library and statistics greying
## the paused game; (`--only=hero_panel`, not in the full run) the hero button (health bar full,
## hurt, low, down) and her panel in landscape and portrait: the button, X, every mode, Train
## without training grounds, level up (hover, press), her equipment, Go to hero, close, Esc;
## (`--only=people_panel`, not in the full run) the villager list in landscape and portrait: the
## people button (hover, tap), V, a hurt villager, View (hover, press), Retire (the question, Esc),
## destroyed huts (Rebuild all huts too dear, affordable, hover, pressed), it closing the hero
## panel and the hero panel closing it, X, Esc; (`--only=top_bar`, not in the full run) the top
## bar in landscape, portrait and a narrow window: hover and press on each button, the wave
## (call now, fighting, not yet, wave 2), the speed button through its speeds and
## Space, starving food, statistics greyed and available, food / material / people / map /
## library / statistics / settings opening;
## (`--only=title_screen`, not in the full run) the title screen and the start screen in
## landscape, portrait and a short window: the main page (hover and press), Singleplayer (Enter,
## its buttons, a seed typed), Back (Esc), the version, a start that gave up (its notice), the
## start screen's bar, "Waiting for clients..." and its fade;
## (`--only=multiplayer_menu`, not in the full run) the multiplayer join page (a colour hovered
## and picked, a name typed, games found, Join with no address), the lobby as host (alone, with
## players, a map file with villages, the saved-game list (co-op), Leave hovered) and as a
## client (ready, not ready), and the save list (Load..., an entry selected, an unreadable
## save, Delete asking, Esc, in the game's settings asking to leave), landscape and portrait;
## (`--only=library`, not in the full run) the library in landscape and portrait: from the book
## icon in a game (the game grey behind it; hover and press), every tab (hover, pressed), the
## wheel scrolling an entry list, Close (hover, press), Esc, opened while paused, in co-op (not
## grey), and from the title screen (Esc back to the menu);
## (`--only=stats`, not in the full run) the statistics in landscape and portrait: from the
## top bar's button (hover and press; the game grey behind it), the Summary (a section folded
## and opened, the wheel), every tab (hover, pressed), the Timeline (the graph hovered, the
## metric picker opened, an icon hovered and picked, a tap outside, Esc closing only the
## picker), the Awards, Close (hover, press), T reopening on the last tab and Esc, co-op (not
## grey), and two villages on one device (columns, the best marked, the legend);
## (`--only=map_editor`, not in the full run) the map editor's panels and dialogs in landscape
## and portrait, by clicks and keys: every tool tab, the tile under the pointer, the side
## panels folded, the inspector on each kind of object, a village and a tile, New (sizes,
## a type, Blank), Properties, Save as, Play, the map picker and its Delete question (Esc),
## F1, the questions (unsaved changes, a big map on the web, leaving), a message, and the
## portrait sheet opened by a tab and dragged down;
## (`--only=scenario_ui`, not in the full run) a scenario's cutscene, card and journal in
## landscape and portrait: a title card, a line typing and whole, the narrator's slanted line,
## Skip (hover, press), the card (its heading hovered, folded by a click and opened again, a
## hint, objectives done and failed), a journal page (Close hovered and pressed, Esc), and
## scenario 4's offer (a choice hovered);
## (`--only=tutorial_ui`, not in the full run) the tutorial's card, highlight and skip question in
## landscape and portrait: the welcome (Let's go hovered and pressed), the folded dock's button
## outlined, the Build entry and the marked spot, the spot out of view (the edge arrow), a step
## done, the card beside the hero panel, Skip tutorial (hover, the question, its buttons hovered,
## Back to the tutorial, Esc) and the end card;
## (`--only=dock_drag`, not in the full run) dragging from the dock onto the map in landscape
## and portrait: a Build entry dragged by mouse (mid-drag and dropped), a tap on one, a reserve
## card dragged onto a tower (mid-drag and dropped), and in portrait a Build entry dragged by
## finger (touch events);
## (`--only=portraits`) a sheet of every cutscene portrait;
## (`--only=keys`) the hotkeys help (F1, a real key press) in the game, landscape and
## portrait, and in the map editor; (`--only=store`, not in the full run) the store pictures at 2400x1080 (a
## 20:9 phone): the title, a hurt village being rebuilt, a big battle, the map
## editor and a calm village by a lake.
##
##   DISPLAY=:0 godot --path . res://tools/ui_shots.tscn -- --out=/some/dir [--only=editor] [--max]
##
## `--max`: the window maximised (the display's size) instead of 1280x720 for
## the landscape pictures; `--size=WxH` another size (e.g. 1920x1080);
## portrait is 540x960, `--portrait=WxH` another size (only the research set
## uses it; e.g. 1080x1920).
##
## `--cutout=l,t,r,b`: pretend the screen has a camera cutout (unusable edges
## in canvas units, Layout.force_insets), drawn black like the real thing;
## the game then also shows the library and a portrait picture (cutout on top).
##
## (A scene, not a --script: config.gd needs the autoloads.) Each picture is
## <out>/<nn>_<name>.png. Exits 2 on a bad option (an unknown `--only` set
## too), 1 if a picture can't be written.

## The kinds the shots look for by name: the one wall, barracks, enemy or
## corpse a picture is about.
const WALL := &"wall"
const BARRACKS := &"barracks"
const WATCHTOWER := &"watchtower"
const OCTOPUS_ARM := &"octopus_arm"
const SPIDER_EGG := &"spider_egg"
const SPIDERLING := &"spiderling"
const SPIDER_MOTHER := &"spider_mother"
const GHOUL := &"ghoul"
const HORSE := &"horse"
const WOLF := &"wolf"
const OPTIONS := {
	"--out=DIR": "where the pictures go (needed)",
	"--only=SET": "just this set of pictures (the sets are listed in tools/ui_shots.gd)",
	"--max": "the landscape window maximised to the display",
	"--size=WxH": "the landscape window's size (default 1280x720)",
	"--portrait=WxH": "the portrait window's size (default 540x960)",
	"--cutout=l,t,r,b": "pretend the screen has a camera cutout",
}

var out := ""
var only := ""
var maximize := false
var landscape := Vector2i(1280, 720)
var portrait := Vector2i(540, 960)
var cutout := Vector4.ZERO
var _cut_layer: CanvasLayer
var _n := 0
var _failed := 0


func _ready() -> void:
	var cli := CliArgs.parse("res://tools/ui_shots.tscn -- --out=DIR [options]", OPTIONS)
	out = ProjectSettings.globalize_path(cli.text("out"))
	only = cli.text("only")
	maximize = cli.has("max")
	landscape = _size_option(cli, "size", landscape)
	portrait = _size_option(cli, "portrait", portrait)
	if cli.has("cutout"):
		var v: Array = Array(cli.text("cutout").split(",")).map(func(x: String) -> String: return x.strip_edges())
		if v.size() == 4 and v.all(func(x: String) -> bool: return x.is_valid_float()):
			cutout = Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
		else:
			cli.fail("--cutout wants four numbers l,t,r,b, not \"%s\"" % cli.text("cutout"))
	if out == "":
		cli.fail("--out=DIR is needed")
	if only != "" and not _sets().any(func(entry: Array) -> bool: return entry[0] == only):
		cli.fail("--only: no picture set \"%s\" (see tools/ui_shots.gd)" % only)
	if cli.stop(get_tree()):
		return
	if not ThrowawayUserDir.use(get_tree()):
		return
	var err := DirAccess.make_dir_recursive_absolute(out)
	if err != OK:
		printerr("can't make %s (%s)" % [out, error_string(err)])
		get_tree().quit(1)
		return
	if cutout != Vector4.ZERO:
		_show_cutout(cutout)
	_run.call_deferred()


## The fake cutout: Layout keeps the UI clear of it, a black bar shows where.
func _show_cutout(v: Vector4) -> void:
	Layout.force_insets(v)
	if _cut_layer == null:
		_cut_layer = CanvasLayer.new()
		_cut_layer.layer = 128
		add_child(_cut_layer)
		var c := Control.new()
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.draw.connect(func() -> void:
			var r := c.get_rect()
			var ins := Layout.insets
			for b in [Rect2(0, 0, ins.x, r.size.y), Rect2(0, 0, r.size.x, ins.y), Rect2(r.size.x - ins.z, 0, ins.z, r.size.y), Rect2(0, r.size.y - ins.w, r.size.x, ins.w)]:
				if b.has_area():
					c.draw_rect(b, Color(0, 0, 0, 0.85)))
		c.resized.connect(c.queue_redraw)
		_cut_layer.add_child(c)
	_cut_layer.get_child(0).queue_redraw()


func _run() -> void:
	await _landscape()
	for entry: Array in _sets():
		if only == entry[0] or (only == "" and entry[2]):
			await (entry[1] as Callable).call()
	if _failed > 0:
		printerr("%d picture(s) could not be written to %s" % [_failed, out])
		get_tree().quit(1)
		return
	print("done: %d pictures in %s" % [_n, out])
	get_tree().quit(0)


## Every picture set `--only` can pick, in the order the full run takes them:
## [its name, its function, whether the full run (no --only) takes it].
func _sets() -> Array:
	return [
		["title", _title, true],
		["editor", _editor, true],
		["lobby", _lobby, true],
		["game", _game, true],
		["swap", _swap, true],
		["saves", _saves, true],
		["siege", _siege, true],
		["town_hall", _town_hall, true],
		["market", _market, true],
		["fortifications", _fortifications, true],
		["banners", _banners, true],
		["research", _research, true],
		["items", _items, true],
		["relics", _relics, true],
		["hero_look", _hero_look, true],
		["scenario", _scenario, true],
		["campaign", _campaign, true],
		["away", _away, true],
		["exile", _exile, true],
		["court", _court, true],
		["siren_dive", _siren_dive, false],
		["abbey", _abbey, false],
		["store", _store, false],
		["crown", _crown, true],
		["spiders", _spiders, true],
		["snakes", _snakes, true],
		["undead_spiders", _undead_spiders, true],
		["wrathwood", _wrathwood, true],
		["vultures", _vultures, true],
		["riders", _riders, true],
		["death_priest", _death_priest, true],
		["ghosts", _ghosts, true],
		["ghouls", _ghouls, true],
		["picking", _picking, true],
		["map", _tactical_map, true],
		["upgrade", _upgrade, true],
		["upgrade_dialog", _upgrade_dialog, false],
		["hud_overlay", _hud_overlay, false],
		["confirm_dialog", _confirm_dialog, false],
		["settings", _settings, false],
		["hero_panel", _hero_panel, false],
		["people_panel", _people_panel, false],
		["top_bar", _top_bar, false],
		["info_placing", _info_placing, false],
		["toasts_warnings", _toasts_warnings, false],
		["trade_send", _trade_send, false],
		["armoury", _armoury, false],
		["log_keys", _log_keys, false],
		["dock_pages", _dock_pages, false],
		["dock", _dock, false],
		["dock_drag", _dock_drag, false],
		["research_dialog", _research_dialog, false],
		["market_dialog", _market_dialog, false],
		["title_screen", _title_screen, false],
		["multiplayer_menu", _multiplayer_menu, false],
		["library", _library, false],
		["stats", _stats, false],
		["campaign_map", _campaign_map, false],
		["tactical_map", _tactical_map_chrome, false],
		["map_editor", _map_editor_ui, false],
		["scenario_ui", _scenario_ui, false],
		["tutorial_ui", _tutorial_ui, false],
		["portraits", _portraits, true],
		["keys", _keys, true],
	]


## A `--name=WxH` window size, or `default`.
func _size_option(cli: CliArgs, name: String, default: Vector2i) -> Vector2i:
	if not cli.has(name):
		return default
	var wh := cli.text(name).split("x")
	if wh.size() != 2 or not wh[0].is_valid_int() or not wh[1].is_valid_int() or wh[0].to_int() <= 0 or wh[1].to_int() <= 0:
		cli.fail("--%s wants a size WxH, not \"%s\"" % [name, cli.text(name)])
		return default
	return Vector2i(wh[0].to_int(), wh[1].to_int())


## Landscape: maximised with --max, else 1280x720.
func _landscape() -> void:
	if maximize:
		get_window().mode = Window.MODE_MAXIMIZED
		await _frames(20)
		print("window %s" % str(get_window().size))
	else:
		await _size(landscape)


func _size(s: Vector2i) -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = s
	await _frames(6)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_n += 1
	_saved(img.save_png(out.path_join("%02d_%s.png" % [_n, name])), name)


## Reports a picture written, or counts one that wasn't (the run then exits 1).
func _saved(err: Error, name: String) -> void:
	if err == OK:
		print("shot %s" % name)
	else:
		_failed += 1
		printerr("shot %s: can't write it (%s)" % [name, error_string(err)])


## A map file to show: two villages on 100x100, saved under your maps.
func _sample_map() -> MapData:
	var m := MapGenerator.generate(4242, 2, "temperate", 100)
	m.meta = {"name": "Shot map", "author": "ui_shots", "description": "Two villages for the pictures.", "origin": {"generator_seed": 4242, "edited": false, "game_version": ""}}
	m = MapJson.read(MapJson.write(m))["map"]
	MapLibrary.save(m, MapLibrary.user_dir().path_join("shot-map.json"))
	return m.to_map()


func _title() -> void:
	var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await _frames(30)
	await shot("title_main")
	Settings.custom_map = _sample_map()
	Settings.custom_village = 1
	t.show_page(t.singleplayer_page)
	t.update_sp_buttons()
	await _frames(10)
	await shot("title_singleplayer_custom")
	Settings.custom_map = null
	Settings.map_type = MapTypeData.RANDOM
	t.update_sp_buttons()
	t.cycle_map()
	t.picker.refresh(MapLibrary.user_dir().path_join("shot-map.json"))
	await _frames(10)
	await shot("title_picker")
	t.picker.close()
	t.queue_free()
	await _frames(3)


func _editor() -> void:
	_sample_map()
	var ed: MapEditor = load("res://scenes/map_editor.tscn").instantiate()
	add_child(ed)
	await _frames(10)
	var r := MapLibrary.load_file(MapLibrary.user_dir().path_join("shot-map.json"))
	ed.set_map(r["map"], MapLibrary.user_dir().path_join("shot-map.json"), false)
	ed.camera.zoom = Vector2(0.35, 0.35)
	await _frames(10)
	await shot("editor_iso")
	ed.layers["slices"] = true
	ed.layers["spawns"] = true
	ed.layers["rings"] = true
	ed.layers["flow"] = 0
	ed.redraw_layers()
	ed.ui.refresh()
	await _frames(5)
	await shot("editor_iso_layers")
	ed.layers["flow"] = -1
	ed.layers["zones"] = true
	ed.layers["passable"] = true
	ed.redraw_layers()
	await _frames(5)
	await shot("editor_iso_zones_passable")
	ed.layers["zones"] = false
	ed.layers["passable"] = false
	ed.redraw_layers()
	ed.toggle_view()
	await _frames(5)
	await shot("editor_plan")
	ed.camera.zoom = Vector2(0.55, 0.55)
	ed.view_tile(ed.map.villages[0]["center"])
	ed.layers["grid"] = true
	ed.redraw_layers()
	await _frames(5)
	await shot("editor_plan_zoomed_grid")
	ed.layers["grid"] = false
	ed.redraw_layers()
	ed.toggle_view()
	ed.camera.zoom = Vector2(0.8, 0.8)
	ed.view_tile(ed.map.villages[0]["center"])
	ed.ui.set_tool("terrain")
	ed.hover = ed.map.villages[0]["center"] + Vector2i(8, 2)
	ed._redraw_pointer()
	await _frames(5)
	await shot("editor_terrain_tool")
	ed.ui.set_tool("slice")
	await _frames(3)
	await shot("editor_slice_tool")
	ed.ui.set_panel_open(true, false)
	ed.ui.set_panel_open(false, false)
	await _frames(3)
	await shot("editor_panels_folded")
	ed.ui.set_panel_open(true, true)
	ed.ui.set_panel_open(false, true)
	var oi := -1
	for i in ed.map.objects.size():
		if ed.map.objects[i]["kind"] == "treasure":
			oi = i
			break
	ed.ui.set_tool("file")
	ed.select({"type": "object", "index": oi})
	ed.view_tile(ed.map.objects[oi]["position"])
	await _frames(5)
	await shot("editor_treasure_inspector")
	ed.select({"type": "village", "index": 0})
	ed.view_tile(ed.map.villages[0]["center"])
	await _frames(5)
	await shot("editor_village_inspector")
	ed.ui.set_tool("object")
	await _frames(3)
	await shot("editor_object_tool")
	ed.ui.show_new()
	await _frames(5)
	await shot("editor_new_dialog")
	ed.ui.close_dialog()
	ed.ui.show_properties(false)
	await _frames(5)
	await shot("editor_properties")
	ed.ui.close_dialog()
	ed.ui.show_play()
	await _frames(5)
	await shot("editor_play_dialog")
	ed.ui.close_dialog()
	ed.ui.picker.open(false, "Open a map", "Open")
	await _frames(8)
	await shot("editor_open_picker")
	ed.ui.picker.close()
	await _size(Vector2i(540, 960))
	await _frames(10)
	ed.ui.set_tool("terrain")
	await _frames(3)
	await shot("editor_portrait_folded")
	ed.ui.sheet.press_tab("tools")
	await _frames(5)
	await shot("editor_portrait_tools")
	ed.ui.set_tool("file")
	await _frames(5)
	await shot("editor_portrait_file")
	ed.ui.sheet.press_tab("info")
	await _frames(5)
	await shot("editor_portrait_info")
	ed.ui.sheet.press_tab("info")
	await _landscape()
	ed.queue_free()
	await _frames(3)


func _lobby() -> void:
	var m := _sample_map()
	Net.host("Shothost", 0)
	Net.set_custom_map(m)
	var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await _frames(20)
	t.show_page(t.mp_menu)
	t.mp_menu.refresh()
	await _frames(15)
	await shot("lobby_custom_map")
	Net.leave()
	t.queue_free()
	await _frames(3)


func _game() -> void:
	var m := _sample_map()
	Settings.custom_map = m
	Settings.custom_village = 1
	Settings.editor_play = true
	var g: Game = load("res://scenes/main.tscn").instantiate()
	add_child(g)
	await _frames(60)
	g.camera.focus(Iso.tile_to_world(m.villages[0]["center"]))
	g.camera.zoom = Vector2(0.6, 0.6)
	g.fog.reveal_all()
	await _frames(10)
	await shot("game_abandoned_village")
	for b in g.world.buildings:
		if b.abandoned and b is Hut:
			g.select(b)
			break
	await _frames(5)
	await shot("game_abandoned_hut_info")
	g.deselect()
	g.hud.open_settings()
	await _frames(5)
	await shot("game_settings_back_to_editor")
	g.hud.close_settings()
	if cutout != Vector4.ZERO:
		g.hud.open_library()
		await _frames(5)
		await shot("game_cutout_library")
		g.hud.library.close()
		await _size(Vector2i(540, 960))
		_show_cutout(Vector4(0, cutout.x + cutout.z, 0, 0))  # (turned upright: the camera on top)
		await _frames(10)
		await shot("game_cutout_portrait")
		_show_cutout(cutout)
		await _landscape()
	Settings.editor_play = false
	Settings.custom_map = null
	g.queue_free()
	await _frames(3)


# --- the title screen and the start screen ---------------------

func _title_screen() -> void:
	var at := func(b: Control) -> Vector2:
		return _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	var key := func(k: Key) -> void:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = k
			e.pressed = down
			Input.parse_input_event(e)
			await _frames(2)
		await _frames(6)
	for size: Vector2i in [landscape, portrait, Vector2i(1280, 520)]:
		var o := "land" if size == landscape else ("port" if size == portrait else "short")
		await _size(size)
		Settings.custom_map = null
		Settings.map_type = "temperate"
		Settings.map_seed = 0
		BuildInfo.test_stamp = {"COMMIT": "abc123de", "TAG": "v5.2.1"}
		Loading.notice = "The host left before the game started."
		var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
		add_child(t)
		await _frames(12)
		_mmove(Vector2(4, 4))
		await shot("ts_%s_main_notice" % o)
		await _frames(int(Config.LOADING_NOTICE_TIME * 60.0) + 70)
		_mmove(at.call(t.singleplayer_button))
		await _frames(6)
		await shot("ts_%s_main_hover" % o)
		var p: Vector2 = at.call(t.singleplayer_button)
		_mouse(p, true)
		await _frames(3)
		await shot("ts_%s_main_pressed" % o)
		_mouse(p, false)
		await _frames(10)
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("ts_%s_singleplayer" % o)
		await key.call(KEY_ESCAPE)
		await shot("ts_%s_esc_main" % o)
		await key.call(KEY_ENTER)
		t.seed_edit.text = "5150"
		t.seed_edit.text_changed.emit("5150")
		_mmove(at.call(t.difficulty_button))
		await _frames(6)
		await shot("ts_%s_enter_singleplayer_seed" % o)
		_mmove(at.call(t.back_button))
		_mouse(at.call(t.back_button), true)
		await _frames(2)
		_mouse(at.call(t.back_button), false)
		await _frames(8)
		_mmove(Vector2(4, 4))
		BuildInfo.test_stamp = {}
		t.show_version()
		await _frames(4)
		await shot("ts_%s_back_no_version" % o)
		BuildInfo.test_stamp = null
		Loading.begin(true)
		Loading.progress(0.4)
		await _frames(4)
		await shot("ts_%s_loading_bar" % o)
		Loading.set_waiting(true)
		await _frames(4)
		await shot("ts_%s_loading_waiting" % o)
		Loading.finish()
		await _frames(int(Config.LOADING_BLACK * 60.0) + int(Config.LOADING_FADE * 30.0))
		await shot("ts_%s_loading_fading" % o)
		await _frames(int(Config.LOADING_FADE * 60.0) + 10)
		Loading.begin(false)
		await _frames(4)
		await shot("ts_%s_loading_black" % o)
		Loading.cancel()
		t.queue_free()
		await _frames(4)
	Settings.map_seed = 0
	await _landscape()


# --- the multiplayer menu and the save list --------------------

## The visible button under `root` whose text begins with `text` (or whose tooltip is it).
func _mp_button(root: Node, text: String, nth: int = 0) -> Button:
	var found := 0
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and ((text != "" and b.text.begins_with(text)) or b.tooltip_text == text):
			if found == nth:
				return b
			found += 1
	return null


func _library() -> void:
	var at := func(b: Control) -> Vector2:
		return _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	var click := func(b: Control) -> void:
		var p: Vector2 = at.call(b)
		_mmove(p)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	var wheel := func(p: Vector2, n: int) -> void:
		for i in n:
			for down in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_WHEEL_DOWN
				e.pressed = down
				e.position = p
				e.global_position = p
				Input.parse_input_event(e)
			await _frames(2)
		await _frames(6)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		var g: Game = load("res://scenes/main.tscn").instantiate()
		g.map_seed = 777
		add_child(g)
		await _frames(60)
		g.waves.hold = true
		var book: Button = g.hud.top_bar.book_button
		_mmove(at.call(book))
		await _frames(6)
		await shot("library_%s_book_hover" % o)
		var p: Vector2 = at.call(book)
		_mouse(p, true)
		await _frames(2)
		await shot("library_%s_book_pressed" % o)
		_mouse(p, false)
		await _frames(10)
		var lib := g.hud.library
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("library_%s_open_%s" % [o, lib.tab])
		for key: String in Library.TABS:
			var tb := _button_exact(lib, str(Library.TAB_NAMES[key]))
			if key == "units":
				_mmove(at.call(tb))
				await _frames(6)
				await shot("library_%s_tab_hover" % o)
				var q: Vector2 = at.call(tb)
				_mouse(q, true)
				await _frames(2)
				await shot("library_%s_tab_pressed" % o)
				_mouse(q, false)
				await _frames(8)
			else:
				await click.call(tb)
			_mmove(Vector2(4, 4))
			await _frames(6)
			await shot("library_%s_tab_%s" % [o, key])
		await click.call(_button_exact(lib, "Enemies"))
		_mmove(Vector2(4, 4))
		await _frames(4)
		var mid := _win(Vector2(get_viewport().get_visible_rect().size / 2.0))
		await wheel.call(mid, 6)
		await shot("library_%s_scrolled" % o)
		var close := _button_exact(lib, "Close")
		_mmove(at.call(close))
		await _frames(6)
		await shot("library_%s_close_hover" % o)
		var c: Vector2 = at.call(close)
		_mouse(c, true)
		await _frames(2)
		await shot("library_%s_close_pressed" % o)
		_mouse(c, false)
		await _frames(10)
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("library_%s_closed" % o)
		# Esc closes it (opened on the tab shown last).
		await click.call(book)
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("library_%s_reopened_last_tab" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("library_%s_esc_closed" % o)
		# Paused before: grey too; co-op: not grey.
		g.hud.set_speed_index(Game.SPEEDS.find(0.0))
		g.hud.open_library("hero")
		await _frames(8)
		await shot("library_%s_paused_hero" % o)
		await _press_key(KEY_ESCAPE)
		g.hud.set_speed_index(Game.SPEEDS.find(1.0))
		await _frames(4)
		g.networked = true
		g.hud.open_library("buildings")
		await _frames(8)
		await shot("library_%s_coop_buildings" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		g.networked = false
		g.queue_free()
		await _frames(3)
		# From the title screen.
		var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
		add_child(t)
		await _frames(20)
		await click.call(_button_exact(t, "Library"))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("library_%s_title" % o)
		await click.call(_button_exact(t.library, "Advancements"))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("library_%s_title_advancements" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("library_%s_title_esc" % o)
		t.queue_free()
		await _frames(3)

# --- the campaign map ----------------------------------------

func _campaign_map() -> void:
	var at := func(c: Control, p: Vector2) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * p)
	var mid := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	var click := func(p: Vector2) -> void:
		_mmove(p)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	var away := Vector2(4, 4)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		Campaign.reset_progress()
		for n in [1, 2]:
			Campaign.complete(n)
		var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
		add_child(t)
		await _frames(30)
		var cm := t.campaign_map
		# Opened by its button, the way a player does (debug build: every place shown).
		await click.call(mid.call(t.campaign_button))
		_mmove(away)
		await _frames(6)
		await shot("cmap_%s_opening" % o)
		await _frames(150)
		await shot("cmap_%s_open" % o)
		# Back and Play: hover and pressed (released away, so nothing starts).
		var back := _button_exact(cm, "Back")
		_mmove(mid.call(back))
		await _frames(6)
		await shot("cmap_%s_back_hover" % o)
		var play := _mp_button(cm, "Play")
		_mmove(mid.call(play))
		await _frames(6)
		await shot("cmap_%s_play_hover" % o)
		_mouse(mid.call(play), true)
		await _frames(2)
		await shot("cmap_%s_play_pressed" % o)
		_mmove(away)
		await _frames(2)
		_mouse(away, false)
		await _frames(4)
		# A row on the scroll, then a pin with several scenarios, then one far away.
		var row := _mp_button(cm, "1.")
		_mmove(mid.call(row))
		await _frames(6)
		await shot("cmap_%s_row_hover" % o)
		await click.call(mid.call(row))
		_mmove(away)
		await _frames(40)
		await shot("cmap_%s_row_1" % o)
		await click.call(at.call(cm, cm.place_point("old_fort")))
		_mmove(away)
		await _frames(40)
		await shot("cmap_%s_pin_old_fort" % o)
		await click.call(at.call(cm, cm.place_point("capital")))
		_mmove(away)
		await _frames(40)
		await shot("cmap_%s_pin_capital" % o)
		# Arrow keys step, Esc rolls the scroll up.
		await _press_key(KEY_RIGHT)
		await _frames(40)
		await shot("cmap_%s_key_right" % o)
		await _press_key(KEY_LEFT)
		await _press_key(KEY_LEFT)
		await _frames(40)
		await shot("cmap_%s_key_left2" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(20)
		await shot("cmap_%s_esc_rolled_up" % o)
		# A drag pans; a tap on the map with the scroll open rolls it up.
		var c: Vector2 = mid.call(cm)
		await _mdrag(c, c + Vector2(-160, -90))
		_mouse(c + Vector2(-160, -90), false)
		await _frames(10)
		await shot("cmap_%s_dragged" % o)
		await click.call(at.call(cm, cm.place_point("outpost")))
		_mmove(away)
		await _frames(10)
		await shot("cmap_%s_unrolling" % o)
		await _frames(40)
		await shot("cmap_%s_pin_outpost" % o)
		await click.call(mid.call(cm) + Vector2(0, -cm.size.y * 0.3 * get_viewport().get_final_transform().get_scale().y))
		await _frames(20)
		await shot("cmap_%s_tapped" % o)
		# A release build with 1 to 4 done: only what is open, seals, the route drawing in.
		cm.show_all = false
		for n in [3, 4]:
			Campaign.complete(n)
		cm.open()
		await _frames(20)
		await shot("cmap_%s_release_drawing" % o)
		await _frames(150)
		await shot("cmap_%s_release" % o)
		cm.show_card(10)
		await _frames(40)
		await shot("cmap_%s_locked" % o)
		# Esc twice: the scroll, then the map; then Back.
		await _press_key(KEY_ESCAPE)
		await _press_key(KEY_ESCAPE)
		await _frames(10)
		await shot("cmap_%s_esc_closed" % o)
		await click.call(mid.call(t.campaign_button))
		await _frames(30)
		_mmove(mid.call(back))
		_mouse(mid.call(back), true)
		await _frames(2)
		await shot("cmap_%s_back_pressed" % o)
		_mouse(mid.call(back), false)
		await _frames(10)
		_mmove(away)
		await shot("cmap_%s_back_closed" % o)
		t.queue_free()
		await _frames(3)
	Campaign.reset_progress()
	await _landscape()


## Fills the statistics of `g` with made-up numbers and samples (the shots want something to show).
func _stats_fill(g: Game) -> void:
	var st := g.stats
	g.waves.wave = maxi(g.waves.wave, 4)
	for v in g.villages:
		var k := float(v.id + 1)
		for key in ["kills", "kill.goblin", "kill_by.tower", "kill_by.hero", "earn.gold", "earn.gold.kills", "earn.food", "earn.food.farms",
				"spend.gold", "spend.gold.units", "built", "recruit.builder", "units_recruited", "hero.kills", "hero.xp", "waves", "explored"]:
			st.count(v, key, roundf(k * (7.0 + float(key.length()))))
		st.count(v, "lost.enemies", k)
		st.count(v, "caravans_sent", k)
		st.count(v, "caravan_sent.gold", 40.0 * k)
		st.villages[v.id]["c"]["fastest_wave"] = 70.0 + 20.0 * k
		st.villages[v.id]["c"]["fastest_wave_n"] = 2.0
		st.credit(v, "gatherers", "Mira", 4.0 * k)
		st.credit(v, "explorers", "Tob", 90.0 * k)
		(st.villages[v.id]["hero_waves"] as Dictionary)[2] = int(3 * k)
		(st.villages[v.id]["towers"] as Dictionary)[9000 + v.id] = ["north tower", int(12 * k), 2, "archer"]
	for i in 6:
		st.time += 15.0
		if i == 1 or i == 4:
			st.wave_marks.append([st.time, 2 if i == 1 else 3])
		for v in g.villages:
			v.economy.add("gold", 40 + 30 * (i % 3) + 25 * v.id)
			v.economy.add("food", 20 * i)
		st._sample()
	st.updated.emit()


func _stats() -> void:
	var at := func(b: Control) -> Vector2:
		return _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	var click := func(b: Control) -> void:
		var p: Vector2 = at.call(b)
		_mmove(p)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	var away := func() -> void:
		_mmove(Vector2(4, 4))
		await _frames(6)
	var tip := func(root: Node, t: String) -> Button:
		for n in root.find_children("*", "Button", true, false):
			if (n as Button).is_visible_in_tree() and (n as Button).tooltip_text == t:
				return n
		return null
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		var g: Game = load("res://scenes/main.tscn").instantiate()
		g.map_seed = 777
		add_child(g)
		await _frames(60)
		g.waves.hold = true
		_stats_fill(g)
		g.hud.top_bar.refresh()
		await _frames(4)
		var scr := g.hud.stats_screen
		var btn: Button = g.hud.top_bar.stats_button
		_mmove(at.call(btn))
		await _frames(6)
		await shot("stats_%s_button_hover" % o)
		var p: Vector2 = at.call(btn)
		_mouse(p, true)
		await _frames(2)
		await shot("stats_%s_button_pressed" % o)
		_mouse(p, false)
		await _frames(10)
		await away.call()
		await shot("stats_%s_open_last_tab" % o)
		await click.call(_button_exact(scr, "Summary"))
		await away.call()
		await shot("stats_%s_summary" % o)
		await click.call(_button_exact(scr, "Military"))
		await away.call()
		await shot("stats_%s_military_folded" % o)
		await click.call(_button_exact(scr, "Military"))
		await away.call()
		var mid := _win(Vector2(get_viewport().get_visible_rect().size / 2.0))
		for i in 6:
			for down in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_WHEEL_DOWN
				e.pressed = down
				e.position = mid
				e.global_position = mid
				Input.parse_input_event(e)
			await _frames(2)
		await _frames(6)
		await shot("stats_%s_summary_scrolled" % o)
		# The tabs: hover and press on Timeline, then the graph and the picker.
		var tb := _button_exact(scr, "Timeline")
		_mmove(at.call(tb))
		await _frames(6)
		await shot("stats_%s_tab_hover" % o)
		var q: Vector2 = at.call(tb)
		_mouse(q, true)
		await _frames(2)
		await shot("stats_%s_tab_pressed" % o)
		_mouse(q, false)
		await _frames(8)
		await away.call()
		await shot("stats_%s_timeline" % o)
		var graph: Control = scr.find_children("*", "StatsGraph", true, false)[0]
		var gr := graph.get_global_rect()
		_mmove(_win(Vector2(gr.position.x + gr.size.x * 0.6, gr.get_center().y)))
		await _frames(6)
		await shot("stats_%s_graph_hover" % o)
		var pick: Button = null
		for m: Array in StatsFormat.METRICS:
			if pick == null:
				pick = tip.call(scr, str(m[0]))
		var target := "Food" if pick.tooltip_text != "Food" else "Gold"
		_mmove(at.call(pick))
		await _frames(6)
		await shot("stats_%s_pick_hover" % o)
		await click.call(pick)
		await shot("stats_%s_picker_open" % o)
		var icon: Button = tip.call(scr, target)
		_mmove(at.call(icon))
		await _frames(6)
		await shot("stats_%s_picker_icon_hover" % o)
		await click.call(icon)
		await away.call()
		await shot("stats_%s_%s_picked" % [o, target.to_lower()])
		await click.call(tip.call(scr, target))
		_mmove(Vector2(6, 6))
		_mouse(_win(Vector2(6, 6)), true)
		await _frames(2)
		_mouse(_win(Vector2(6, 6)), false)
		await _frames(6)
		await shot("stats_%s_picker_tap_outside" % o)
		await click.call(tip.call(scr, target))
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await away.call()
		await shot("stats_%s_picker_esc" % o)
		await click.call(_button_exact(scr, "Awards"))
		await away.call()
		await shot("stats_%s_awards" % o)
		var close := _button_exact(scr, "Close")
		_mmove(at.call(close))
		await _frames(6)
		await shot("stats_%s_close_hover" % o)
		var c: Vector2 = at.call(close)
		_mouse(c, true)
		await _frames(2)
		await shot("stats_%s_close_pressed" % o)
		_mouse(c, false)
		await _frames(10)
		await away.call()
		await shot("stats_%s_closed" % o)
		await _press_key(KEY_T)
		await _frames(6)
		await shot("stats_%s_t_reopened_last_tab" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("stats_%s_esc_closed" % o)
		g.networked = true
		g.hud.open_stats("summary")
		await _frames(8)
		await shot("stats_%s_coop" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		g.networked = false
		g.queue_free()
		await _frames(3)
		# Two villages on one device.
		var g2: Game = load("res://scenes/main.tscn").instantiate()
		g2.map_seed = 777
		g2.test_villages = 2
		add_child(g2)
		await _frames(60)
		g2.waves.hold = true
		_stats_fill(g2)
		g2.hud.open_stats("summary")
		await _frames(8)
		await shot("stats_%s_two_summary" % o)
		await click.call(_button_exact(g2.hud.stats_screen, "Timeline"))
		await away.call()
		await shot("stats_%s_two_timeline" % o)
		await click.call(_button_exact(g2.hud.stats_screen, "Awards"))
		await away.call()
		await shot("stats_%s_two_awards" % o)
		g2.hud.stats_screen.close()
		g2.queue_free()
		await _frames(3)


func _button_exact(root: Node, text: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		if (n as Button).is_visible_in_tree() and (n as Button).text == text:
			return n
	return null


func _multiplayer_menu() -> void:
	SaveGame.dir_override = "user://ui_shots_saves"
	DirAccess.make_dir_recursive_absolute(SaveGame.dir())
	var g: Game = load("res://scenes/main.tscn").instantiate()
	add_child(g)
	await _frames(60)
	g.save_named("Shot village")
	g.save_named("Second village")
	var bad := FileAccess.open(SaveGame.dir().path_join("broken.%s" % SaveGame.EXT), FileAccess.WRITE)
	bad.store_string("not a save")
	bad.close()
	# In the game: Load... asks before leaving it.
	g.hud.open_settings()
	await _frames(5)
	var at := func(b: Control) -> Vector2:
		return _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	var click := func(b: Control) -> void:
		var p: Vector2 = at.call(b)
		_mmove(p)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	await click.call(_mp_button(g.hud, "Load..."))
	await shot("mp_game_save_list")
	await click.call(_button_exact(g.hud.settings.save_list, "Load"))
	await _frames(4)
	await shot("mp_game_save_list_leave_asks")
	await _press_key(KEY_ESCAPE)
	await _frames(4)
	await shot("mp_game_save_list_leave_esc")
	await _press_key(KEY_ESCAPE)
	await _frames(4)
	await shot("mp_game_save_list_closed")
	g.hud.close_settings()
	g.queue_free()
	await _frames(3)
	var name_was := Settings.player_name
	var color_was := Settings.player_color
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		Settings.player_name = "Shothost"
		Settings.player_color = 0
		var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
		add_child(t)
		await _frames(20)
		# The save list from Singleplayer: Load...
		t.show_page(t.singleplayer_page)
		await _frames(4)
		await click.call(_mp_button(t, "Load..."))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("mp_%s_saves" % o)
		await click.call(_mp_button(t.save_list, "Second village"))
		_mmove(at.call(_mp_button(t.save_list, "Shot village")))
		await _frames(6)
		await shot("mp_%s_saves_second_hover" % o)
		await click.call(_mp_button(t.save_list, "broken"))
		await shot("mp_%s_saves_broken" % o)
		await click.call(_button_exact(t.save_list, "Delete"))
		await _frames(4)
		await shot("mp_%s_saves_delete_asks" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("mp_%s_saves_delete_esc" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("mp_%s_saves_closed" % o)
		# The join page.
		t.show_page(t.main_page)
		await _frames(4)
		await click.call(_mp_button(t, "Multiplayer"))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("mp_%s_join" % o)
		_mmove(at.call(_mp_button(t.mp_menu, "Village colour", 2)))
		await _frames(6)
		await shot("mp_%s_join_colour_hover" % o)
		await click.call(_mp_button(t.mp_menu, "Village colour", 2))
		await click.call(_mp_button(t.mp_menu, "Join"))
		var edit := t.mp_menu.find_children("*", "LineEdit", true, false)[0] as LineEdit
		edit.text = "Bob"
		edit.text_changed.emit("Bob")
		var now := Time.get_ticks_msec() / 1000.0 + 3600.0  # (heard "now": not dropped as stale while shooting)
		Net.discovery._games = {
			"a": {"address": "192.168.1.20", "port": Net.GAME_PORT, "name": "Ada", "players": 2, "max": 4, "difficulty": "Normal", "proto": Net.PROTOCOL, "seen": now, "running": false, "wave": 0, "missing": []},
			"b": {"address": "192.168.1.21", "port": Net.GAME_PORT, "name": "Cyra", "players": 3, "max": 3, "difficulty": "Hard", "proto": Net.PROTOCOL, "seen": now, "running": true, "wave": 4, "missing": ["Bob"]},
			"c": {"address": "192.168.1.22", "port": Net.GAME_PORT, "name": "Dain", "players": 1, "max": 4, "difficulty": "Easy", "proto": Net.PROTOCOL + 1, "seen": now, "running": false, "wave": 0, "missing": []},
		}
		Net.discovery.games_changed.emit()
		_mmove(at.call(_mp_button(t.mp_menu, "Ada")))
		await _frames(6)
		await shot("mp_%s_join_games_empty_address" % o)
		Net.discovery._games = {}
		Net.discovery.games_changed.emit()
		edit.text = "Shothost"
		edit.text_changed.emit("Shothost")
		# The lobby, as host.
		await click.call(_mp_button(t.mp_menu, "Host game"))
		_mmove(Vector2(4, 4))
		await _frames(10)
		await shot("mp_%s_lobby_alone" % o)
		# Players without a device, so offline: nothing is sent to them.
		Net.players[2] = {"name": "Bram", "color": 3, "ready": true, "slot": -1, "online": false}
		Net.players[3] = {
			"name": "A very long village name", "color": 5, "ready": false, "slot": -1, "online": false,
		}
		Net.lobby_changed.emit()
		_mmove(at.call(_mp_button(t.mp_menu, "Leave")))
		await _frames(10)
		await shot("mp_%s_lobby_players_leave_hover" % o)
		Net.players.erase(3)
		Net.set_custom_map(_sample_map())
		Net.players[2]["slot"] = 1
		Net.lobby_changed.emit()
		_mmove(Vector2(4, 4))
		await _frames(10)
		await shot("mp_%s_lobby_map_file" % o)
		Net.set_map(MapTypeData.first(), 0)
		await click.call(_mp_button(t.mp_menu, "Saved game..."))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("mp_%s_lobby_coop_saves" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("mp_%s_lobby_coop_saves_esc" % o)
		# As a client (faked: the host's own lobby seen with a client's controls).
		Net.role = Net.Role.CLIENT
		Net.players[1]["ready"] = false
		Net.lobby_changed.emit()
		await _frames(8)
		await shot("mp_%s_client_not_ready" % o)
		Net.players[1]["ready"] = true
		Net.lobby_changed.emit()
		await _frames(8)
		await shot("mp_%s_client_ready" % o)
		Net.role = Net.Role.HOST
		Net.players[1]["ready"] = false
		Net.players.erase(2)
		await click.call(_mp_button(t.mp_menu, "Leave"))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("mp_%s_left" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("mp_%s_esc_main" % o)
		t.queue_free()
		await _frames(4)
	Settings.player_name = name_was
	Settings.player_color = color_was
	Settings.save_player()
	for f in DirAccess.get_files_at(SaveGame.dir()):
		DirAccess.remove_absolute(SaveGame.dir().path_join(f))
	SaveGame.dir_override = ""
	await _landscape()


# --- the hotkeys help (F1) ---------------------------------------------------------------

func _press_key(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _keys() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.hold = true
	await _press_key(KEY_F1)
	await _frames(5)
	await shot("keys_help")
	await _size(portrait)
	await _frames(10)
	await shot("keys_help_portrait")
	await _press_key(KEY_F1)
	await _frames(5)
	await shot("keys_help_closed_portrait")
	await _landscape()
	g.queue_free()
	await _frames(3)
	_sample_map()
	var ed: MapEditor = load("res://scenes/map_editor.tscn").instantiate()
	add_child(ed)
	await _frames(10)
	await _press_key(KEY_F1)
	await _frames(5)
	await shot("keys_help_editor")
	await _size(portrait)
	await _frames(10)
	await shot("keys_help_editor_portrait")
	await _landscape()
	ed.queue_free()
	await _frames(3)


# --- a unit's upgrade dialog -----------------------------------------------------------

func _upgrade() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.unlocks["apprentice"] = true
	var ap := v.army.recruit("apprentice")
	ap.level = 1
	ap.train_xp = ap.train_xp_needed() * 0.4
	g.economy.add("gold", 400)
	g.hud.open_upgrade(ap)
	await _frames(10)
	await shot("upgrade_locked")
	ap.level = Config.BRANCH_MIN_LEVEL - 1
	ap.train_xp = 0.0
	g.economy.set_amounts({"gold": 110})
	await _frames(30)
	await shot("upgrade_mage_some_too_dear")
	var sb := v.army.recruit("shield_bearer")
	sb.level = 4
	g.economy.add("gold", 1000)
	g.hud.open_upgrade(sb)
	await _frames(10)
	await shot("upgrade_shield_bearer")
	v.army.down(sb)
	await _frames(30)
	await shot("upgrade_downed")
	var cb := v.army.recruit("archer")
	cb.level = Config.BRANCH_MIN_LEVEL - 1
	v.army.upgrade(cb, "crossbowman")
	cb.level = 4
	g.hud.open_upgrade(cb)
	await _frames(10)
	await shot("upgrade_single")
	for unit_kind in ["archer", "summoner", "acolyte"]:
		g.unlocks[unit_kind] = true
		var u := v.army.recruit(unit_kind)
		u.level = Config.BRANCH_MIN_LEVEL
		g.hud.open_upgrade(u)
		await _frames(10)
		await shot("upgrade_branches_" + unit_kind)
	g.hud.upgrade_dialog.close()
	await _unit_cards()
	g.hud.upgrade_dialog.close()
	await _size(Vector2i(540, 960))
	g.hud.open_upgrade(ap)
	await _frames(20)
	await shot("upgrade_portrait")
	await _landscape()
	g.queue_free()
	await _frames(3)


## The upgrade dialog in both orientations, through stable entry points only
## (Hud.open_upgrade, buttons found by their words or tooltip, real mouse and key events).
func _upgrade_dialog() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	for unit_kind in ["apprentice", "archer", "summoner", "acolyte"]:
		g.unlocks[unit_kind] = true
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		var ap := v.army.recruit("apprentice")
		ap.level = 1
		ap.train_xp = ap.train_xp_needed() * 0.4
		g.economy.add("gold", 1000)
		g.hud.open_upgrade(ap)
		await _frames(10)
		await shot("ud_%s_locked" % o)
		var buy := _button_in(g.hud.upgrade_dialog, func(b: Button) -> bool: return "{lvl}" in IconTokens.plain(b) or "+1 " in IconTokens.plain(b))
		if buy:
			var at := _win(buy.get_global_transform_with_canvas() * (buy.size / 2.0))
			_mmove(at)
			await _frames(6)
			await shot("ud_%s_hover_buy" % o)
			_mouse(at, true)
			await _frames(4)
			await shot("ud_%s_pressed_buy" % o)
			_mouse(at, false)
			await _frames(20)
			await shot("ud_%s_bought" % o)
			_mmove(Vector2(4, 4))
		var help := _button_in(g.hud.upgrade_dialog, func(b: Button) -> bool: return b.tooltip_text.ends_with("in the library"))
		if help:
			_mmove(_win(help.get_global_transform_with_canvas() * (help.size / 2.0)))
			await _frames(6)
			await shot("ud_%s_hover_help" % o)
			_mmove(Vector2(4, 4))
		ap.level = Config.BRANCH_MIN_LEVEL - 1
		ap.train_xp = 0.0
		g.economy.set_amounts({"gold": 110})
		await _frames(30)
		await shot("ud_%s_too_dear" % o)
		g.economy.add("gold", 2000)
		var sb := v.army.recruit("shield_bearer")
		sb.level = 4
		g.hud.open_upgrade(sb)
		await _frames(10)
		await shot("ud_%s_shield_bearer" % o)
		v.army.down(sb)
		await _frames(30)
		await shot("ud_%s_downed" % o)
		var cb := v.army.recruit("archer")
		cb.level = Config.BRANCH_MIN_LEVEL - 1
		v.army.upgrade(cb, "crossbowman")
		cb.level = 4
		g.hud.open_upgrade(cb)
		await _frames(10)
		await shot("ud_%s_single" % o)
		for unit_kind in ["archer", "summoner", "acolyte"]:
			var u := v.army.recruit(unit_kind)
			u.level = Config.BRANCH_MIN_LEVEL
			g.hud.open_upgrade(u)
			await _frames(10)
			await shot("ud_%s_branches_%s" % [o, unit_kind])
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("ud_%s_esc_closed" % o)
		g.hud.open_upgrade(cb)
		await _frames(10)
		var close := _button_in(g.hud.upgrade_dialog, func(b: Button) -> bool: return b.tooltip_text == "Close")
		if close:
			var cat := _win(close.get_global_transform_with_canvas() * (close.size / 2.0))
			_mmove(cat)
			await _frames(6)
			await shot("ud_%s_hover_close" % o)
			_mouse(cat, true)
			await _frames(2)
			_mouse(cat, false)
			await _frames(6)
			await shot("ud_%s_close_clicked" % o)
	await _landscape()
	g.queue_free()
	await _frames(3)


## The HUD's overlays, through the Hud's entry points only.
func _hud_overlay() -> void:
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		var g: Game = load("res://scenes/main.tscn").instantiate()
		g.map_seed = 777
		add_child(g)
		await _frames(60)
		g.waves.countdown = 99999.0
		g.waves.hold = true
		# Co-op pause as a client sees it (the banner, grey below the top bar).
		g.networked = true
		g.is_client = true
		g.hud.toast("A toast stays in colour", UiTheme.GOOD)
		g.hud.set_host_paused(true)
		await _frames(10)
		await shot("ov_%s_host_paused" % o)
		g.hud.set_host_paused(false)
		await _frames(4)
		await shot("ov_%s_host_resumed" % o)
		g.hud.set_host_paused(true)
		g.hud.show_session_ended("The host left the game")
		await _frames(10)
		await shot("ov_%s_session_ended" % o)
		g.networked = false
		g.is_client = false
		g.hud.show_game_over("Victory", "The outpost stands.\nYou held out for 12 waves.", true)
		await _frames(10)
		await shot("ov_%s_won" % o)
		g.hud.show_game_over("Defeat", "Every hut lies in ruins.\nYou held out for 3 waves.")
		await _frames(10)
		await shot("ov_%s_lost" % o)
		var main := _button_in(g.hud, func(b: Button) -> bool: return b.text == "Try again" or IconTokens.plain(b) == "Try again")
		if main:
			var at := _win(main.get_global_transform_with_canvas() * (main.size / 2.0))
			_mmove(at)
			await _frames(6)
			await shot("ov_%s_hover_main" % o)
			_mouse(at, true)
			await _frames(4)
			await shot("ov_%s_pressed_main" % o)
			_mmove(Vector2(4, 4))  # (let go off the button: nothing happens)
			await _frames(2)
			_mouse(Vector2(4, 4), false)
		var stats := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "Statistics")
		if stats:
			_mmove(_win(stats.get_global_transform_with_canvas() * (stats.size / 2.0)))
			await _frames(6)
			await shot("ov_%s_hover_stats" % o)
			_mmove(Vector2(4, 4))
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("ov_%s_lost_esc" % o)
		g.queue_free()
		await _frames(3)
	await _landscape()


## The confirmation dialog, through the Hud's entry points
## (PeoplePanel.ask_retire, ask_back_to_title, the research dialog's button), real mouse and key events.
func _confirm_dialog() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	var h := v.town_hall()
	h.level = 3
	h.refresh()
	v.research.done.append_array(["quick_feet", "drill_1", "caravan_rights"])
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		g.economy.add("food", 500)
		for i in 3:
			g.population.recruit("builder")
		await _frames(10)
		var civ: Civilian = null
		for c in g.population.civilians:
			if g.population.retire_error(c) == "":
				civ = c
				break
		g.hud.toggle_people(true)
		await _frames(4)
		g.hud.people_panel.ask_retire(civ)
		await _frames(10)
		await shot("cd_%s_retire" % o)
		var yes := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with("Retire ") and b.is_visible_in_tree() and b.get_global_rect().size.y > 50)
		if yes:
			var at := _win(yes.get_global_transform_with_canvas() * (yes.size / 2.0))
			_mmove(at)
			await _frames(6)
			await shot("cd_%s_hover_yes" % o)
			_mouse(at, true)
			await _frames(4)
			await shot("cd_%s_pressed_yes" % o)
			_mmove(Vector2(4, 4))  # (let go off the button: nothing happens)
			await _frames(2)
			_mouse(Vector2(4, 4), false)
		var no := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "Cancel")
		if no:
			var at := _win(no.get_global_transform_with_canvas() * (no.size / 2.0))
			_mmove(at)
			await _frames(6)
			await shot("cd_%s_hover_cancel" % o)
			_mouse(at, true)
			await _frames(2)
			_mouse(at, false)
			await _frames(6)
			await shot("cd_%s_cancelled" % o)
			_mmove(Vector2(4, 4))
		g.hud.people_panel.ask_retire(civ)
		await _frames(6)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("cd_%s_retire_esc" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		g.hud.open_settings()
		await _frames(6)
		g.hud.settings.ask_back_to_title()
		await _frames(10)
		await shot("cd_%s_back_to_title" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("cd_%s_back_to_title_esc" % o)
		g.hud.close_settings()
		await _frames(4)
		g.economy.add("gold", 1000)
		var d := g.hud.research_dialog
		g.hud.open_research()
		await _frames(10)
		d.show_tab(AdvancementData.Category.ARMS)
		d.select("manual_targeting")
		d.press_button()
		await _frames(10)
		await shot("cd_%s_final_choice" % o)
		g.economy.set_amounts({"gold": 0})
		await _frames(20)
		await shot("cd_%s_final_choice_too_dear" % o)
		g.economy.add("gold", 1000)
		await _frames(20)
		await shot("cd_%s_final_choice_affordable_again" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		d.close()
		await _frames(4)
	await _landscape()
	g.queue_free()
	await _frames(3)


## The settings with the save and debug pages, through the
## Hud's entry points (open_settings, open_library, open_stats), buttons found by their
## words, real mouse and key events.
func _settings() -> void:
	SaveGame.dir_override = "user://ui_shots_saves"
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.save_named("Shot village")
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == t)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		g.hud.open_settings()
		await _frames(10)
		await shot("st_%s_open" % o)
		var cont: Button = by_text.call("Continue")
		if cont:
			_mmove(_win(cont.get_global_transform_with_canvas() * (cont.size / 2.0)))
			await _frames(6)
			await shot("st_%s_hover_continue" % o)
		var lvl := _button_in(g.hud, func(b: Button) -> bool: return b.text.begins_with("Log level"))
		if lvl:
			var at := _win(lvl.get_global_transform_with_canvas() * (lvl.size / 2.0))
			_mmove(at)
			await _frames(4)
			_mouse(at, true)
			await _frames(4)
			await shot("st_%s_pressed_log" % o)
			_mouse(at, false)
			await _frames(6)
			await shot("st_%s_log_changed" % o)
			for i in 3:  # (round to where it was)
				_mouse(at, true)
				await _frames(2)
				_mouse(at, false)
				await _frames(2)
		_mmove(Vector2(4, 4))
		# Save...: the name prefilled; a name in use; save over it; Esc back.
		var save: Button = by_text.call("Save...")
		if save:
			var at := _win(save.get_global_transform_with_canvas() * (save.size / 2.0))
			_mouse(at, true)
			await _frames(2)
			_mouse(at, false)
			await _frames(10)
			await shot("st_%s_save_page" % o)
			var edits := g.hud.find_children("*", "LineEdit", true, false).filter(func(e: LineEdit) -> bool: return e.is_visible_in_tree())
			if not edits.is_empty():
				var e: LineEdit = edits[0]
				e.text = "Shot village"
				e.text_changed.emit(e.text)
				await _frames(4)
				await shot("st_%s_save_name_in_use" % o)
				var ok: Button = by_text.call("Save")
				if ok:
					var oat := _win(ok.get_global_transform_with_canvas() * (ok.size / 2.0))
					_mouse(oat, true)
					await _frames(2)
					_mouse(oat, false)
					await _frames(6)
					await shot("st_%s_save_over_it" % o)
			await _press_key(KEY_ESCAPE)
			await _frames(6)
			await shot("st_%s_save_esc" % o)
		# Load...: the saved games, Esc back.
		var load_b: Button = by_text.call("Load...")
		if load_b:
			var at := _win(load_b.get_global_transform_with_canvas() * (load_b.size / 2.0))
			_mouse(at, true)
			await _frames(2)
			_mouse(at, false)
			await _frames(10)
			await shot("st_%s_load_list" % o)
			await _press_key(KEY_ESCAPE)
			await _frames(6)
		# Debug...: the page, its enemy and item lists, Back and Esc.
		var dbg: Button = by_text.call("Debug...")
		if dbg:
			var at := _win(dbg.get_global_transform_with_canvas() * (dbg.size / 2.0))
			_mouse(at, true)
			await _frames(2)
			_mouse(at, false)
			await _frames(10)
			await shot("st_%s_debug" % o)
			var spawn: Button = by_text.call("Spawn enemy...")
			if spawn:
				spawn.pressed.emit()
				await _frames(10)
				await shot("st_%s_debug_enemies" % o)
				var back: Button = by_text.call("Back")
				if back:
					back.pressed.emit()
					await _frames(6)
					await shot("st_%s_debug_enemies_back" % o)
			var give: Button = by_text.call("Give item...")
			if give:
				give.pressed.emit()
				await _frames(10)
				await shot("st_%s_debug_items" % o)
				await _press_key(KEY_ESCAPE)
				await _frames(6)
				await shot("st_%s_debug_items_esc" % o)
			await _press_key(KEY_ESCAPE)
			await _frames(6)
			await shot("st_%s_debug_esc" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("st_%s_closed" % o)
		# Co-op: the game keeps running for a client.
		g.networked = true
		g.is_client = true
		g.hud.open_settings()
		await _frames(10)
		await shot("st_%s_coop_client" % o)
		g.hud.close_settings()
		g.networked = false
		g.is_client = false
		await _frames(4)
		# The library and statistics pause and grey the game too.
		g.hud.open_library()
		await _frames(10)
		await shot("st_%s_library" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		g.waves.wave = maxi(g.waves.wave, Config.STATS_FROM_WAVE)
		g.hud.open_stats()
		await _frames(10)
		await shot("st_%s_stats" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("st_%s_back_in_game" % o)
	await _landscape()
	g.queue_free()
	await _frames(3)


## The hero button and her panel, through the Hud's entry points
## (control_for, toggle_hero_panel), buttons found by their words, real mouse and key events.
func _hero_panel() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var h := g.hero
	for id in ["lance", "full_plate", "swift_boots"]:
		g.command("debug", {"what": "item", "kind": id})
	g.command("equip", {"item": "full_plate"})
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(6)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == t)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		var hb := g.hud.control_for(ControlRef.new(ControlRef.Kind.HERO))
		for share: float in [1.0, 0.4, 0.1]:
			h.hp = h.max_hp() * share
			await _frames(20)
			await shot("hp_%s_button_%d" % [o, int(share * 100)])
		h.hp = h.max_hp()
		var at := _win(hb.get_global_transform_with_canvas() * (hb.size / 2.0))
		_mmove(at)
		await _frames(6)
		await shot("hp_%s_hover_button" % o)
		await click.call(hb)
		await _frames(6)
		await shot("hp_%s_open" % o)
		for i: int in [Hero.Mode.BUILD, Hero.Mode.EXPLORE, Hero.Mode.GATHER, Hero.Mode.TRAIN, Hero.Mode.REST, Hero.Mode.PROTECT]:
			var mb := g.hud.control_for(ControlRef.hero_mode(i))
			await click.call(mb)
			await _frames(6)
			await shot("hp_%s_mode_%s" % [o, h.mode_name().to_lower()])
		_mmove(Vector2(4, 4))
		# Level up: not enough XP, then enough (hover, press).
		h.xp = h.level_up_cost()
		await _frames(20)
		await shot("hp_%s_level_ready" % o)
		var lb := g.hud.control_for(ControlRef.new(ControlRef.Kind.HERO_LEVEL))
		var lat := _win(lb.get_global_transform_with_canvas() * (lb.size / 2.0))
		_mmove(lat)
		await _frames(6)
		await shot("hp_%s_hover_level" % o)
		_mouse(lat, true)
		await _frames(4)
		await shot("hp_%s_pressed_level" % o)
		_mouse(lat, false)
		await _frames(10)
		await shot("hp_%s_levelled" % o)
		_mmove(Vector2(4, 4))
		# An equipment slot opens the armoury.
		var slot := _button_in(g.hud, func(b: Button) -> bool: return b.tooltip_text.begins_with("Armour:"))
		if slot:
			await click.call(slot)
			await _frames(6)
			await shot("hp_%s_armoury" % o)
			await _press_key(KEY_ESCAPE)
			await _frames(4)
		# Go to hero, then the close button, X and Esc.
		g.camera.focus(g.camera.position + Vector2(600, 300))
		var go: Button = by_text.call("Go to hero")
		if go:
			await click.call(go)
			await _frames(10)
			await shot("hp_%s_went_to_hero" % o)
		var x: Button = by_text.call("X")
		if x:
			await click.call(x)
			await _frames(4)
			await shot("hp_%s_closed" % o)
		await _press_key(KEY_X)
		await _frames(6)
		await shot("hp_%s_key_x" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("hp_%s_esc" % o)
		# Down: the button turns red, the panel says so.
		h.hp = 1.0
		h.take_damage(100.0, null)
		await _frames(20)
		await shot("hp_%s_down_button" % o)
		g.hud.toggle_hero_panel(true)
		await _frames(10)
		await shot("hp_%s_down_panel" % o)
		g.hud.toggle_hero_panel(false)
		h.revive()
		h.level = 0
		await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


## The villager list, through the Hud's entry points (the people
## button found by its tooltip, real mouse and key events, buttons found by their words).
func _people_panel() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var hover := func(b: Control) -> void:
		_mmove(_win(b.get_global_transform_with_canvas() * (b.size / 2.0)))
		await _frames(6)
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(6)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == t)
	var starts := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with(t))
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		var pop := _button_in(g.hud, func(b: Button) -> bool: return b.tooltip_text.begins_with("Civilians / huts"))
		await hover.call(pop)
		await shot("pp_%s_hover_people_button" % o)
		await click.call(pop)
		await _frames(6)
		await shot("pp_%s_open" % o)
		# A hurt villager shows its HP.
		var hurt: Civilian = g.population.civilians[0]
		hurt.hp = hurt.max_hp() * 0.4
		await _frames(20)
		await shot("pp_%s_hurt" % o)
		hurt.hp = hurt.max_hp()
		var view: Button = by_text.call("View")
		await hover.call(view)
		await shot("pp_%s_hover_view" % o)
		var at := _win(view.get_global_transform_with_canvas() * (view.size / 2.0))
		_mouse(at, true)
		await _frames(4)
		await shot("pp_%s_pressed_view" % o)
		_mouse(at, false)
		await _frames(10)
		await shot("pp_%s_viewed" % o)
		var retire: Button = by_text.call("Retire")
		await hover.call(retire)
		await shot("pp_%s_hover_retire" % o)
		await click.call(retire)
		await _frames(6)
		await shot("pp_%s_retire_question" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("pp_%s_retire_esc" % o)
		_mmove(Vector2(4, 4))
		# Destroyed huts: Rebuild all huts, too dear and then affordable.
		var empty := g.player_village.intact_huts().filter(func(b: Building) -> bool: return not is_instance_valid((b as Hut).resident))
		for b in empty.slice(0, 2):
			(b as Hut).destroy("shot")
		g.economy.add("materials", -g.economy.amount("materials"))
		await _frames(20)
		await shot("pp_%s_rebuild_too_dear" % o)
		g.economy.add("materials", 500)
		await _frames(20)
		await shot("pp_%s_rebuild" % o)
		var rebuild: Button = starts.call("Rebuild all huts")
		if rebuild:
			await hover.call(rebuild)
			await shot("pp_%s_hover_rebuild" % o)
			await click.call(rebuild)
			await _frames(10)
			await shot("pp_%s_rebuilt" % o)
		_mmove(Vector2(4, 4))
		# It shares the corner with the hero panel.
		await click.call(g.hud.control_for(ControlRef.new(ControlRef.Kind.HERO)))
		await _frames(6)
		await shot("pp_%s_hero_closes_it" % o)
		await click.call(pop)
		await _frames(6)
		await shot("pp_%s_it_closes_hero" % o)
		_mmove(Vector2(4, 4))
		var x := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "X")
		if x:
			await click.call(x)
			await _frames(4)
			await shot("pp_%s_closed" % o)
		await _press_key(KEY_V)
		await _frames(6)
		await shot("pp_%s_key_v" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("pp_%s_esc" % o)
		g.economy.add("food", 500)
		g.population.recruit("builder")  # (two huts stay empty for the portrait's rebuild)
		await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


func _top_bar() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = false
	var hover := func(b: Control) -> void:
		_mmove(_win(b.get_global_transform_with_canvas() * (b.size / 2.0)))
		await _frames(6)
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(6)
	var by_tip := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool:
			return Array(t.split("|")).any(func(p: String) -> bool: return b.tooltip_text.begins_with(p)))
	var top_shot := func(name: String) -> void:
		await shot(name)
	for size: Vector2i in [landscape, portrait, Vector2i(900, 600)]:
		var o := "land" if size == landscape else ("port" if size == portrait else "narrow")
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		g.waves.countdown = 125.0
		await _frames(10)
		await top_shot.call("tb_%s_bar" % o)
		# Each button: hover, pressed.
		for tip in ["Food:", "Building material", "Civilians / huts", "The hero", "Speed:", "Map:", "Library:", "Statistics|Available", "Settings"]:
			var b: Button = by_tip.call(tip)
			if b == null:
				print("no button %s" % tip)
				continue
			await hover.call(b)
			await shot("tb_%s_hover_%s" % [o, tip.get_slice("|", 0).to_lower().replace(" ", "_").replace(":", "").replace("/", "")])
		var call: Control = g.hud.control_for(ControlRef.new(ControlRef.Kind.CALL))
		await hover.call(call)
		await shot("tb_%s_hover_call" % o)
		var at := _win(call.get_global_transform_with_canvas() * (call.size / 2.0))
		_mouse(at, true)
		await _frames(4)
		await shot("tb_%s_pressed_call" % o)
		_mouse(at, false)
		await _frames(10)
		await shot("tb_%s_fighting" % o)
		g.waves._queue.clear()
		clear_enemies_of(g)
		await _frames(30)
		_mmove(Vector2(4, 4))
		# Not yet; waits; all survived.
		g.waves.call_locked = true
		await _frames(20)
		await shot("tb_%s_not_yet" % o)
		g.waves.call_locked = false
		await _frames(20)
		await shot("tb_%s_call_now_wave2" % o)
		# Starving.
		g.population.starving = true
		await _frames(20)
		await shot("tb_%s_starving" % o)
		g.population.starving = false
		# The speed button through its speeds, Space.
		var speed: Button = by_tip.call("Speed:")
		for i in 4:
			await click.call(speed)
			await shot("tb_%s_speed_%d" % [o, i])
		await _press_key(KEY_SPACE)
		await _frames(6)
		await shot("tb_%s_space" % o)
		await _press_key(KEY_SPACE)
		await _frames(6)
		await shot("tb_%s_space_again" % o)
		await _press_key(KEY_1)
		# What the buttons open.
		for tip in ["Food:", "Building material", "Civilians / huts", "Map:", "Library:", "Statistics|Available", "Settings"]:
			var b: Button = by_tip.call(tip)
			if b == null:
				continue
			await click.call(b)
			await _frames(10)
			await shot("tb_%s_open_%s" % [o, tip.get_slice("|", 0).to_lower().replace(" ", "_").replace(":", "").replace("/", "")])
			await _press_key(KEY_ESCAPE)
			await _frames(10)
			if g.hud.settings.visible:
				await _press_key(KEY_ESCAPE)
				await _frames(10)
			_mmove(Vector2(4, 4))
		g.waves.wave = 0
		g.waves.countdown = 99999.0
		await _frames(10)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.8: toasts (stacked, coloured, fading, Space's "Paused") and the red
## warnings under the top bar (no builder, food shortage, last stand), alone and
## stacked; beside the open sidebar, the closed one and over the tactical map.
func _toasts_warnings() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	var toasts := func() -> void:
		g.hud.toast("A plain toast")
		g.hud.toast("A good one", UiTheme.GOOD)
		g.hud.toast("A gold one", UiTheme.GOLD)
		g.hud.toast("A bad one: a much longer message that says what went wrong", UiTheme.BAD)
		g.hud.toast("A muted fifth one pushes out the first", UiTheme.MUTED)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		await toasts.call()
		await _frames(6)
		await shot("tw_%s_toasts" % o)
		await _game_wait(2.1)
		await shot("tw_%s_toasts_fading" % o)
		await _game_wait(1.0)
		await shot("tw_%s_toasts_gone" % o)
		await _press_key(KEY_SPACE)
		await _frames(6)
		await shot("tw_%s_paused_toast" % o)
		await _press_key(KEY_SPACE)
		await _game_wait(3.0)
		# No builder: something queued, no builder, the hero resting.
		for c in g.population.civilians.duplicate():
			if c is Builder:
				g.population.kill(c)
		g.hero.set_mode(Hero.Mode.REST)
		g.economy.add("materials", 500)
		var site: Building = g.construction.place("watchtower", _free_spot_in(g, "watchtower", v.center + Vector2i(-6, 6)))
		await _game_wait(Config.NO_BUILDER_DELAY + 1.0)
		await shot("tw_%s_no_builder" % o)
		# Food shortage under it.
		g.economy.set_amounts({"food": 0})
		await _frames(2)
		g.population.starve_timer = Config.STARVATION_INTERVAL - Config.STARVATION_WARNING + 0.5
		await _frames(20)
		await shot("tw_%s_builder_food" % o)
		# Last stand above both.
		var hall := v.town_hall()
		var mat := g.economy.amount("materials")
		g.economy.add("materials", -mat)
		hall.take_damage(1e6)
		await _frames(20)
		g.population.starve_timer = Config.STARVATION_INTERVAL - Config.STARVATION_WARNING + 0.5
		await _frames(10)
		await toasts.call()
		await _frames(6)
		await shot("tw_%s_all_three_toasts" % o)
		if o == "land":
			g.hud.set_dock_open(false)
			await _frames(10)
			await shot("tw_land_all_dock_closed")
			g.hud.set_dock_open(true)
			await _frames(6)
			g.hud.toggle_map(true)
			await _frames(10)
			await toasts.call()
			await _frames(6)
			await shot("tw_land_all_over_map")
			g.hud.toggle_map(false)
			await _frames(10)
		# Only the stand and the food (the hero builds).
		g.hero.set_mode(Hero.Mode.BUILD)
		await _frames(20)
		await shot("tw_%s_stand_food" % o)
		# Only the stand.
		g.economy.add("food", 100)
		await _frames(20)
		await shot("tw_%s_stand" % o)
		# Repaired: none.
		g.economy.add("materials", mat)
		hall.hp = hall.max_hp()
		hall.devastated = false
		v.last_stand = -1.0
		v.stand_unpaid = false
		if site != null and is_instance_valid(site):
			g.construction.cancel(site)
		await _game_wait(3.0)
		await shot("tw_%s_none" % o)
		g.population.recruit("builder")
		g.economy.add("food", 500)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.9: emergency trading (the food and material counters) and co-op
## help: send resources (the Village tab), send a reserve unit (the Army tab).
func _trade_send() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 12
	g.test_villages = 2
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var hover := func(b: Control) -> void:
		_mmove(_win(b.get_global_transform_with_canvas() * (b.size / 2.0)))
		await _frames(6)
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(6)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == t)
	var starts := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with(t) or b.text.begins_with(t))
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		g.economy.add("gold", 300 - g.economy.amount("gold"))
		await _frames(4)
		# Emergency trading: materials, then food, then food again closes it.
		await click.call(g.hud.top_bar.materials_button)
		await shot("ts_%s_trade_materials" % o)
		var bundle: Button = starts.call("+")
		await hover.call(bundle)
		await shot("ts_%s_trade_hover" % o)
		var at := _win(bundle.get_global_transform_with_canvas() * (bundle.size / 2.0))
		_mouse(at, true)
		await _frames(4)
		await shot("ts_%s_trade_pressed" % o)
		_mouse(at, false)
		await _frames(6)
		_mmove(Vector2(4, 4))
		await click.call(g.hud.top_bar.food_button)
		await shot("ts_%s_trade_food" % o)
		g.economy.add("gold", -g.economy.amount("gold") + 30)
		await _frames(6)
		await shot("ts_%s_trade_poor" % o)
		g.economy.add("gold", 1000)
		await _frames(6)
		await shot("ts_%s_trade_rich" % o)
		await click.call(g.hud.top_bar.food_button)
		await shot("ts_%s_trade_closed_by_counter" % o)
		await click.call(g.hud.top_bar.materials_button)
		await click.call(g.hud.control_for(ControlRef.new(ControlRef.Kind.HERO)))
		await shot("ts_%s_trade_hero_closes_it" % o)
		await click.call(g.hud.top_bar.materials_button)
		await shot("ts_%s_trade_closes_hero" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("ts_%s_trade_esc" % o)
		await click.call(g.hud.top_bar.materials_button)
		var close: Button = by_text.call("Close")
		if close:
			await click.call(close)
		else:
			await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("ts_%s_trade_close" % o)
		_mmove(Vector2(4, 4))
		# Send resources, from the Village tab.
		g.hud.show_tab(Dock.Tab.VILLAGE)
		await _frames(6)
		var entry: Button = by_text.call("Send resources...")
		g.hud.scroll_to(entry)
		await _frames(4)
		await click.call(entry)
		await shot("ts_%s_send_open" % o)
		var plus: Button = by_text.call("+50")
		await hover.call(plus)
		await shot("ts_%s_send_hover_step" % o)
		await click.call(plus)
		await click.call(plus)
		var all: Button = by_text.call("All")
		await shot("ts_%s_send_amounts" % o)
		var to: Button = starts.call("To:")
		await hover.call(to)
		await shot("ts_%s_send_hover_to" % o)
		await click.call(to)
		await shot("ts_%s_send_to_clicked" % o)
		if all:
			await click.call(all)
			await shot("ts_%s_send_all" % o)
		var go: Button = by_text.call("Send caravan")
		await hover.call(go)
		await shot("ts_%s_send_hover_go" % o)
		await click.call(go)
		await _frames(6)
		await shot("ts_%s_send_sent" % o)
		_mmove(Vector2(4, 4))
		await click.call(entry)
		await shot("ts_%s_send_empty" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(4)
		await shot("ts_%s_send_esc" % o)
		# Send a reserve unit, from the Army tab.
		g.economy.add("gold", 1000)
		g.economy.add("food", 1000)
		g.command("recruit_unit", {"kind": "archer"})
		g.hud.show_tab(Dock.Tab.ARMY)
		await _frames(10)
		var reserve := g.hud.control_for(ControlRef.new(ControlRef.Kind.RESERVE))
		g.hud.scroll_to(reserve)
		await _frames(4)
		await click.call(reserve.get_child(0))
		await _frames(4)
		g.cancel_mode()
		g.hud.show_tab(Dock.Tab.ARMY)
		await _frames(6)
		var send: Button = by_text.call("Send...")
		g.hud.scroll_to(send)
		await _frames(4)
		await hover.call(send)
		await shot("ts_%s_unit_hover_send" % o)
		await click.call(send)
		await shot("ts_%s_unit_open" % o)
		var uto: Button = starts.call("To:")
		await click.call(uto)
		await shot("ts_%s_unit_to_clicked" % o)
		var ugo: Button = by_text.call("Send")
		await hover.call(ugo)
		await shot("ts_%s_unit_hover_go" % o)
		await click.call(ugo)
		await _frames(6)
		await shot("ts_%s_unit_sent" % o)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(4)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.10: the armoury dialog (the hero panel's slot buttons): a slot's tab
## with what she wears and the armoury's items for it, Put on / Take off, the
## tabs, a full armoury, the relics, Sell... with and without a market.
func _armoury() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(60)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	var hover := func(b: Control) -> void:
		_mmove(_win(b.get_global_transform_with_canvas() * (b.size / 2.0)))
		await _frames(6)
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(8)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == t)
	for id in ["lance", "throwing_axes", "throwing_axes", "full_plate", "net", "swift_boots"]:
		g.command("debug", {"what": "item", "kind": id})
	g.command("equip", {"item": "full_plate"})
	for id in ["harvest", "harvest"]:
		g.command("debug", {"what": "relic", "kind": id})
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		if not g.hud.hero_panel.visible:
			await click.call(g.hud.control_for(ControlRef.new(ControlRef.Kind.HERO)))
		var slot: Button = g.hud.hero_panel.slot_buttons[ItemData.Slot.WEAPON]
		await click.call(slot)
		await shot("ar_%s_weapon" % o)
		var put_on: Button = by_text.call("Put on")
		await hover.call(put_on)
		await shot("ar_%s_hover_put_on" % o)
		await click.call(put_on)
		await shot("ar_%s_put_on" % o)
		var take_off: Button = _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with("Take off"))
		await click.call(take_off)
		await shot("ar_%s_taken_off" % o)
		var sell: Button = by_text.call("Sell...")
		await hover.call(sell)
		await shot("ar_%s_hover_sell_off" % o)
		for tab: String in ["Armour", "Accessory", "Movement", "Relics"]:
			var t: Button = by_text.call(tab)
			if t:
				await hover.call(t)
				await click.call(t)
				await shot("ar_%s_tab_%s" % [o, tab.to_lower()])
		_mmove(Vector2(4, 4))
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("ar_%s_esc" % o)
		# A full armoury: no taking off.
		g.hud.open_armoury(ItemData.Slot.ARMOUR)
		var n := 0
		while not v.armoury.full() and n < 40:
			g.command("debug", {"what": "item", "kind": "net"})
			n += 1
		await _frames(10)
		await shot("ar_%s_full" % o)
		var x := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "Close" or b.tooltip_text == "Close")
		if x:
			await click.call(x)
		else:
			await _press_key(KEY_ESCAPE)
		await shot("ar_%s_closed" % o)
		for i in n:
			v.armoury.take("net")
		await _frames(4)
	# A working market: Sell... opens the market dialog on that item.
	await _landscape()
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	g.economy.add("food", 2000)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in g.map.size:
		for xx in g.map.size:
			var t := Vector2i(xx, y)
			var d := Vector2(t).distance_to(Vector2(v.center))
			if d < best_d and g.construction.placement_error("market", t) == "":
				best_d = d
				best = t
	var m := v.construction._new_building("market", best, false) as Market
	m.finish()
	g.population.recruit("trader")
	for i in 600:
		await get_tree().process_frame
		if m.is_open():
			break
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		g.hud.open_armoury(ItemData.Slot.WEAPON)
		await _frames(10)
		await shot("ar_%s_market" % o)
		var sell: Button = by_text.call("Sell...")
		await hover.call(sell)
		await shot("ar_%s_hover_sell" % o)
		await click.call(sell)
		await _frames(6)
		await shot("ar_%s_sell_opens_market" % o)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 3a: the research dialog, played with the mouse and the keys: tabs,
## nodes (hover, click), arrows, Tab / Shift+Tab, Enter (Research, Cancel),
## a final choice, a narrow portrait (emblem tabs), Esc and its X.
func _research_dialog() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(60)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.economy.add("gold", 2000)
	g.economy.add("food", 400)
	g.economy.add("materials", 200)
	v.research.done.append_array(["quick_feet", "drill_1", "caravan_rights"])
	var h := v.town_hall()
	h.level = 3
	h.refresh()
	var at := func(b: Control) -> Vector2:
		return _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	var hover := func(b: Control) -> void:
		_mmove(at.call(b))
		await _frames(6)
	var click := func(b: Control) -> void:
		var p: Vector2 = at.call(b)
		_mmove(p)
		await _frames(2)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	var by_tip := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return b.tooltip_text == t)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with(t))
	var key := func(k: Key, shift := false) -> void:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = k
			e.shift_pressed = shift
			e.pressed = down
			Input.parse_input_event(e)
			await _frames(2)
		await _frames(4)
	for size: Vector2i in [landscape, portrait, Vector2i(400, 800)]:
		var o := "land" if size == landscape else ("port" if size == portrait else "narrow")
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		g.hud.open_research()
		await _frames(10)
		await shot("rd_%s_open" % o)
		await hover.call(by_tip.call(AdvancementData.find("more_damage").display_name))
		await shot("rd_%s_hover_node" % o)
		await click.call(by_tip.call(AdvancementData.find("more_damage").display_name))
		await shot("rd_%s_clicked_node" % o)
		await key.call(KEY_UP)
		await shot("rd_%s_key_up" % o)
		await key.call(KEY_RIGHT)
		await shot("rd_%s_key_right" % o)
		await hover.call(by_tip.call(str(Config.ADVANCEMENT_CATEGORIES[AdvancementData.Category.HEARTH])))
		await shot("rd_%s_hover_tab" % o)
		await click.call(by_tip.call(str(Config.ADVANCEMENT_CATEGORIES[AdvancementData.Category.HEARTH])))
		await shot("rd_%s_tab_hearth" % o)
		await key.call(KEY_TAB)
		await shot("rd_%s_key_tab" % o)
		await key.call(KEY_TAB, true)
		await key.call(KEY_TAB, true)
		await shot("rd_%s_key_shift_tab" % o)
		await click.call(by_tip.call(str(Config.ADVANCEMENT_CATEGORIES[AdvancementData.Category.STRONGHOLD])))
		_mmove(Vector2(4, 4))
		await key.call(KEY_ENTER)
		await _frames(10)
		await shot("rd_%s_under_way" % o)
		await hover.call(by_text.call("Cancel"))
		await shot("rd_%s_hover_cancel" % o)
		await click.call(by_text.call("Cancel"))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("rd_%s_cancelled" % o)
		await click.call(by_tip.call(str(Config.ADVANCEMENT_CATEGORIES[AdvancementData.Category.ARMS])))
		await click.call(by_tip.call(AdvancementData.find("manual_targeting").display_name))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("rd_%s_pair_half" % o)
		await click.call(by_text.call("Research"))
		await _frames(6)
		await shot("rd_%s_final_choice" % o)
		await key.call(KEY_ESCAPE)
		await shot("rd_%s_final_choice_esc" % o)
		var gold := g.economy.amount("gold")
		g.economy.set_amounts({"gold": 0})
		await _frames(20)
		await shot("rd_%s_too_dear" % o)
		g.economy.add("gold", gold)
		await _frames(20)
		await key.call(KEY_ESCAPE)
		await shot("rd_%s_esc" % o)
		g.hud.open_research()
		await _frames(10)
		await click.call(by_tip.call("Close"))
		await shot("rd_%s_closed_x" % o)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 3b: the market dialog, played with the mouse and the keys: K, tiles
## (hover, click), arrows, Enter (buy), selling the pile and an item, "..." to
## the armoury, the upgrade, a refusal's reason, a narrow portrait, Esc and
## its X; then co-op: the other players' shelf and the asking price's buttons.
func _market_dialog() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	g.economy.add("food", 2000)
	var m := _shots_market(g, v, 99.0)
	g.population.recruit("trader")
	for i in 600:
		await get_tree().process_frame
		if m.is_open():
			break
	m.put_up("food", 60)
	m.put_up("materials", 40)
	var pool := ItemDrops.pool(g)
	m.item_offer.assign(pool.slice(6, 8))  # (not among ours: each name on one tile)
	m.relic_offer.assign(["sun_disc"])
	m.restock_timer = 999.0
	for id in pool.slice(0, 5):
		v.armoury.add(id)
	v.armoury.add(pool[0])
	v.relics.append("harvest")
	m.sell_item(pool[4], -1)
	var at := func(b: Control) -> Vector2:
		return _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	var hover := func(b: Control) -> void:
		_mmove(at.call(b))
		await _frames(6)
	var click := func(b: Control) -> void:
		var p: Vector2 = at.call(b)
		_mmove(p)
		await _frames(2)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	var by_tip := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return b.tooltip_text == t)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with(t))
	var key := func(k: Key) -> void:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = k
			e.pressed = down
			Input.parse_input_event(e)
			await _frames(2)
		await _frames(4)
	var item_name := ItemData.find(pool[0]).display_name
	for size: Vector2i in [landscape, portrait, Vector2i(400, 800)]:
		var o := "land" if size == landscape else ("port" if size == portrait else "narrow")
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		await key.call(KEY_K)
		await _frames(6)
		await shot("md_%s_open" % o)
		await hover.call(by_tip.call("Building material"))
		await shot("md_%s_hover_tile" % o)
		await click.call(by_tip.call("Building material"))
		await shot("md_%s_clicked_tile" % o)
		_mmove(Vector2(4, 4))
		await key.call(KEY_RIGHT)
		await shot("md_%s_key_right" % o)
		await key.call(KEY_DOWN)
		await shot("md_%s_key_down" % o)
		await key.call(KEY_UP)
		await key.call(KEY_LEFT)
		await key.call(KEY_LEFT)
		await shot("md_%s_key_up_left" % o)
		await key.call(KEY_ENTER)
		await _frames(6)
		await shot("md_%s_enter_bought" % o)
		await click.call(by_tip.call("Food for sale"))
		await hover.call(by_text.call("Sell"))
		await shot("md_%s_pile_hover_sell" % o)
		await click.call(by_text.call("Sell"))
		_mmove(Vector2(4, 4))
		await _frames(6)
		await shot("md_%s_pile_sold" % o)
		await click.call(by_tip.call(item_name))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("md_%s_own_item" % o)
		await click.call(by_tip.call(Relics.name_of("sun_disc")))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("md_%s_relic" % o)
		await hover.call(by_text.call("Upgrade"))
		await shot("md_%s_hover_upgrade" % o)
		var gold := g.economy.amount("gold")
		g.economy.set_amounts({"gold": 0})
		await _frames(20)
		await shot("md_%s_too_dear" % o)
		g.economy.add("gold", gold)
		await _frames(20)
		await click.call(by_tip.call("More in the armoury"))
		await _frames(6)
		await shot("md_%s_more_armoury" % o)
		await key.call(KEY_ESCAPE)
		await shot("md_%s_armoury_esc" % o)
		await key.call(KEY_ESCAPE)
		await shot("md_%s_esc" % o)
		g.hud.open_market()
		await _frames(10)
		await click.call(by_tip.call("Close"))
		await shot("md_%s_closed_x" % o)
	await _landscape()
	g.queue_free()
	await _frames(3)
	await _market_dialog_coop()


## A finished market near `v`'s centre (`room`: tiles from it at most).
func _shots_market(g: Game, v: Village, room: float) -> Market:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in g.map.size:
		for x in g.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(v.center))
			if d < best_d and d < room and v.construction.placement_error("market", t) == "":
				best_d = d
				best = t
	var m := v.construction._new_building("market", best, false) as Market
	m.finish()
	return m


## Step 3b in co-op: the other players' shelf, buying theirs, the asking price.
func _market_dialog_coop() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 12
	g.test_villages = 2
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var ms: Array[Market] = []
	for v: Village in g.villages:
		v.economy.add("gold", 2000)
		v.economy.add("materials", 2000)
		v.economy.add("food", 2000)
		ms.append(_shots_market(g, v, 16.0))
		v.population.recruit("trader")
	for i in 900:
		await get_tree().process_frame
		if ms[0].is_open() and ms[1].is_open():
			break
	var a := g.villages[0]
	var b := g.villages[1]
	var pool := ItemDrops.pool(g)
	ms[0].item_offer.assign(pool.slice(6, 8))  # (not among ours: each name on one tile)
	ms[0].restock_timer = 999.0
	for id in pool.slice(0, 4):
		a.armoury.add(id)
		b.armoury.add(id)
	b.relics.append("hawkeye")
	ms[1].sell_item(pool[0], ms[1].guild_price(pool[0]))
	ms[1].sell_item("hawkeye", 300)
	ms[0].sell_item(pool[3], 500)
	var at := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	var click := func(c: Control) -> void:
		var p: Vector2 = at.call(c)
		_mmove(p)
		await _frames(2)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(8)
	var by_tip := func(t: String) -> Button:
		return _button_in(g.hud, func(c: Button) -> bool: return c.tooltip_text == t)
	var by_text := func(t: String) -> Button:
		return _button_in(g.hud, func(c: Button) -> bool: return IconTokens.plain(c) == t)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		g.hud.open_market()
		await _frames(10)
		_mmove(Vector2(4, 4))
		await shot("mdc_%s_open" % o)
		await click.call(by_tip.call(Relics.name_of("hawkeye")))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("mdc_%s_theirs" % o)
		await click.call(by_tip.call(ItemData.find(pool[1]).display_name))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("mdc_%s_asking" % o)
		await click.call(by_text.call("+50"))
		await click.call(by_text.call("+50"))
		await click.call(by_text.call("+10"))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("mdc_%s_asking_high" % o)
		await click.call(by_text.call("Guild's"))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("mdc_%s_asking_guild" % o)
		await click.call(by_tip.call(ItemData.find(pool[3]).display_name))
		_mmove(Vector2(4, 4))
		await _frames(4)
		await shot("mdc_%s_on_sale" % o)
		g.hud.market_dialog.close()
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.11: the event log (levels, beside the hero panel, above the info
## panel and the sheet, fading) and the F1 hotkeys dialog.
func _log_keys() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(6)
	var fill := func() -> void:
		for i in 6:
			g.events.debug("debug line %d" % i)
			g.events.info("info line %d: something happened in the village" % i)
		g.events.important("an important line")
		g.events.important("a very long important line that goes on and on so that it has to be cut short at the edge of the log field")
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		await fill.call()
		await _frames(6)
		await shot("lk_%s_log" % o)
		g.hud.toggle_hero_panel(true)
		await _frames(6)
		await shot("lk_%s_log_hero_panel" % o)
		g.hud.toggle_hero_panel(false)
		g.select(g.world.towers()[0] if not g.world.towers().is_empty() else g.player_village.town_hall())
		await _frames(10)
		await shot("lk_%s_log_info_panel" % o)
		g.deselect()
		if o == "port":
			g.hud.set_dock_open(true)
			await _frames(10)
			await shot("lk_port_log_sheet_open")
			g.hud.set_dock_open(false)
			await _frames(6)
		for i in 4:
			await _press_key(KEY_F3)
			await _frames(6)
			await shot("lk_%s_level_%s" % [o, g.events.level_name().to_lower()])
		await _game_wait(EventLog.LIFETIME - 1.5)
		await shot("lk_%s_log_fading" % o)
		await _game_wait(3.0)
		await shot("lk_%s_log_gone" % o)
		# F1: the hotkeys.
		await _press_key(KEY_F1)
		await _frames(6)
		await shot("lk_%s_keys" % o)
		var x := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "Close" or b.tooltip_text == "Close")
		if x:
			_mmove(_win(x.get_global_transform_with_canvas() * (x.size / 2.0)))
			await _frames(6)
			await shot("lk_%s_keys_hover_close" % o)
			await click.call(x)
		await shot("lk_%s_keys_closed" % o)
		g.hud.toggle_keys_help(false)
		await _press_key(KEY_F1)
		await _frames(6)
		await _press_key(KEY_F1)
		await _frames(6)
		await shot("lk_%s_keys_f1_again" % o)
		await _press_key(KEY_F1)
		await _frames(6)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("lk_%s_keys_esc" % o)
		g.hud.close_settings()
		await _frames(4)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.13: the dock itself: the landscape sidebar folded and shown, its
## button hovered; the portrait sheet folded, opened by the chevron and by a
## tab, pulled half-way by its handle, scrolled, and green under a unit card
## dragged back onto it.
func _dock() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.economy.add("gold", 1000)
	g.economy.add("food", 500)
	g.army.recruit("archer")
	var center := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	var press_move := func(at: Vector2) -> void:  # (a motion with the button held)
		var e := InputEventMouseMotion.new()
		e.position = at
		e.global_position = at
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(e)
	var tap := func(c: Control) -> void:
		var at: Vector2 = center.call(c)
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(10)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(8)
		await shot("dk_%s_start" % o)
		var toggle := g.hud.control_for(ControlRef.new(ControlRef.Kind.DOCK_BUTTON))
		_mmove(center.call(toggle))
		await _frames(6)
		await shot("dk_%s_hover_toggle" % o)
		await tap.call(toggle)
		await shot("dk_%s_toggled" % o)
		await tap.call(g.hud.control_for(ControlRef.new(ControlRef.Kind.DOCK_BUTTON)))
		await shot("dk_%s_toggled_back" % o)
		await tap.call(g.hud.control_for(ControlRef.dock_tab(Dock.Tab.VILLAGE)))
		await shot("dk_%s_tab_village" % o)
		await tap.call(g.hud.control_for(ControlRef.dock_tab(Dock.Tab.ARMY)))
		await shot("dk_%s_tab_army" % o)
		if size == portrait:
			# Tapping the open tab folds the dock.
			await tap.call(g.hud.control_for(ControlRef.dock_tab(Dock.Tab.ARMY)))
			await shot("dk_port_tab_again")
			# Pull the folded sheet up by its handle, half-way: a shot mid-drag.
			var tab_rect := g.hud.control_for(ControlRef.dock_tab(Dock.Tab.BUILD)).get_global_rect()
			var from := _win(Vector2(tab_rect.end.x + 40.0, tab_rect.position.y - 22.0))  # (the handle, over the tabs)
			_mouse(from, true)
			await _frames(2)
			for i in range(1, 9):
				press_move.call(from + Vector2(0, -20.0 * i))
				await _frames(2)
			await _frames(4)
			await shot("dk_port_handle_mid_drag")
			_mouse(from + Vector2(0, -160.0), false)
			await _frames(20)
			await shot("dk_port_handle_let_go")
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(6)
		g.hud.scroll_to(g.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"market")))
		await _frames(8)
		await shot("dk_%s_scrolled" % o)
		# A unit card dragged out onto the map and back over the dock.
		g.hud.show_tab(Dock.Tab.ARMY)
		await _frames(8)
		var card: Control = g.hud.control_for(ControlRef.new(ControlRef.Kind.RESERVE)).get_child(0)
		var at: Vector2 = center.call(card)
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		var out := _win(Vector2(120, 300))
		for i in range(1, 7):
			press_move.call(at.lerp(out, i / 6.0))
			await _frames(2)
		await _frames(6)
		await shot("dk_%s_card_on_map" % o)
		var back: Vector2 = center.call(g.hud.control_for(ControlRef.dock_tab(Dock.Tab.ARMY)))
		for i in range(1, 7):
			press_move.call(out.lerp(back, i / 6.0))
			await _frames(2)
		await _frames(6)
		await shot("dk_%s_card_over_dock" % o)
		_mouse(back, false)
		await _frames(20)
		await shot("dk_%s_card_dropped" % o)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Dragging from the dock onto the map (docs/ui-design.md §4): a Build entry
## by mouse (and, in portrait, by finger) and a reserve card onto a tower.
func _dock_drag() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.fog.reveal_all()
	g.economy.add("gold", 5000)
	g.economy.add("materials", 2000)
	g.economy.add("food", 500)
	var v := g.player_village
	var center := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	var on_map := func(world_pos: Vector2) -> Vector2:
		return _win(g.camera.world_to_screen(world_pos))
	var towers: Array = g.world.buildings.filter(func(b: Building) -> bool: return b is Tower and b.complete and b.village == v)
	towers.sort_custom(func(a: Tower, b: Tower) -> bool: return a.tile.y < b.tile.y or (a.tile.y == b.tile.y and a.tile.x < b.tile.x))
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		var tower: Tower = towers[0] if size == landscape else towers[1]  # (an unmanned one each time)
		await _size(size)
		g.camera.focus(tower.position + (Vector2(0, 200) if size == portrait else Vector2.ZERO))  # (portrait: above the sheet)
		await _frames(10)
		_mmove(Vector2(4, 4))
		# A Build entry (a light stone) dragged onto the map by mouse, to a free
		# spot in the map's upper middle (clear of the dock, the log and the edges).
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(8)
		var vp := g.get_viewport().get_visible_rect().size
		var spot := Vector2i(-1, -1)
		for fy in range(25, 45, 3):  # (near an edge the map would pan)
			for fx in range(20, 60, 3):
				var tile := Iso.to_tile(g.camera.screen_to_world(Vector2(vp.x * fx / 100.0, vp.y * fy / 100.0)))
				if spot == Vector2i(-1, -1) and g.construction.placement_error("lightstone", tile) == "":
					spot = tile
		print("light stone spot %s" % spot)
		var to: Vector2 = on_map.call(Iso.tile_to_world(spot))
		g.hud.scroll_to(g.hud.build_page.buttons["lightstone"])  # (below the first entries)
		await _frames(6)
		var from: Vector2 = center.call(g.hud.build_page.buttons["lightstone"])
		_mmove(from)
		await _frames(2)
		await _mdrag(from, to)
		await shot("dd_%s_build_mid_drag" % o)
		_mouse(to, false)
		await _frames(10)
		await shot("dd_%s_build_dropped" % o)
		g.cancel_mode()
		_mmove(Vector2(4, 4))
		await _frames(6)
		# A tap on a Build entry picks the building to place.
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(8)
		var b: Control = g.hud.build_page.buttons["tower"]
		var at: Vector2 = center.call(b)
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(10)
		await shot("dd_%s_build_tapped" % o)
		g.cancel_mode()
		await _frames(6)
		# A reserve card dragged onto a tower.
		var unit := g.army.recruit("archer")
		g.hud.show_tab(Dock.Tab.ARMY)
		await _frames(10)
		var card: Control = g.hud.army_page.cards.filter(func(c: ReserveCard) -> bool: return c.unit == unit)[0]
		at = center.call(card)
		var post: Vector2 = on_map.call(tower.position + Vector2(0, -40))
		_mmove(at)
		await _frames(2)
		await _mdrag(at, post)
		await shot("dd_%s_card_mid_drag" % o)
		_mouse(post, false)
		await _frames(20)
		await shot("dd_%s_card_dropped" % o)
		g.deselect()
		_mmove(Vector2(4, 4))
		await _frames(6)
		if size == portrait:
			# A Build entry dragged by finger.
			g.hud.show_tab(Dock.Tab.BUILD)
			await _frames(8)
			g.hud.scroll_to(g.hud.build_page.buttons["lightstone"])
			await _frames(6)
			from = center.call(g.hud.build_page.buttons["lightstone"])
			await _tdrag(from, to)
			await shot("dd_port_build_touch_mid_drag")
			_touch(to, false)
			await _frames(10)
			await shot("dd_port_build_touch_dropped")
			g.cancel_mode()
			await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.12: the dock's pages: Build (affordable or not), Village (counts,
## recruiting), Army (empty, units in stock, a hurt one, a downed one, a
## picked card with its unit and Upgrade selected).
func _dock_pages() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var hover := func(b: Control) -> void:
		_mmove(_win(b.get_global_transform_with_canvas() * (b.size / 2.0)))
		await _frames(6)
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(8)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(8)
		await shot("dp_%s_build" % o)
		var tower := g.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"watchtower"))
		await hover.call(tower)
		await shot("dp_%s_build_hover" % o)
		var mats := g.economy.amount("materials")
		g.economy.add("materials", -mats)
		await _frames(8)
		await shot("dp_%s_build_poor" % o)
		g.economy.add("materials", mats + 500)
		await _frames(4)
		var market := g.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"market"))
		g.hud.scroll_to(market)
		await _frames(6)
		await shot("dp_%s_build_scrolled" % o)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.VILLAGE)
		await _frames(8)
		await shot("dp_%s_village" % o)
		var farmer := g.hud.control_for(ControlRef.new(ControlRef.Kind.VILLAGER, &"farmer"))
		await hover.call(farmer)
		await click.call(farmer)
		await shot("dp_%s_village_recruited" % o)
		var gatherer := g.hud.control_for(ControlRef.new(ControlRef.Kind.VILLAGER, &"gatherer"))
		g.hud.scroll_to(gatherer)
		await _frames(6)
		await shot("dp_%s_village_scrolled" % o)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.ARMY)
		await _frames(8)
		await shot("dp_%s_army_start" % o)
		g.economy.add("gold", 1000)
		g.economy.add("food", 500)
		var archer := g.hud.control_for(ControlRef.new(ControlRef.Kind.RECRUIT, &"archer"))
		await click.call(archer)
		await click.call(archer)
		await click.call(g.hud.control_for(ControlRef.new(ControlRef.Kind.RECRUIT, &"shield_bearer")))
		var hurt: MilitaryUnit = g.army.reserve()[1]
		hurt.hp = hurt.max_hp() * 0.4
		var downed: MilitaryUnit = g.army.reserve()[2]
		var tw: Tower = g.world.towers().filter(func(t: Building) -> bool: return (t as Tower).can_garrison() and (t as Tower).garrison == null and (t as Tower).incoming == null)[0]
		g.army.station(downed, tw)
		await _frames(3)
		if downed.walker is Soldier:
			(downed.walker as Soldier).take_damage(1e9)
		await _frames(12)
		_mmove(Vector2(4, 4))
		await shot("dp_%s_army_units" % o)
		var reserve := g.hud.control_for(ControlRef.new(ControlRef.Kind.RESERVE))
		var card := reserve.get_child(0) as Control
		await hover.call(card)
		await shot("dp_%s_army_hover_card" % o)
		await click.call(reserve.get_child(0) as Control)  # (a downed unit's countdown rebuilds the cards)
		g.cancel_mode()
		await _frames(8)
		g.hud.scroll_to(reserve)
		await _frames(4)
		await shot("dp_%s_army_picked" % o)
		var up := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with("Upgrade selected"))
		if up:
			await hover.call(up)
			await shot("dp_%s_army_hover_upgrade" % o)
		g.hud.scroll_to(g.hud.control_for(ControlRef.new(ControlRef.Kind.RECRUIT, &"shield_bearer")))
		await _frames(6)
		await shot("dp_%s_army_recruit" % o)
		_mmove(Vector2(4, 4))
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Step 2.7: the info panel (a selection's lines and actions), the placing
## hint with Cancel, touch's Build / Cancel under the building, the stationing
## hint and the dragged unit's image.
func _info_placing() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(60)
	for k in Game.locked_kinds():
		g.unlocks[k] = true
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.economy.add("gold", 5000)
	g.economy.add("materials", 2000)
	var towers: Array = g.world.buildings.filter(func(b: Building) -> bool: return b is Tower and b.complete and b.village == v)
	towers.sort_custom(func(a: Tower, b: Tower) -> bool: return a.tile.y < b.tile.y or (a.tile.y == b.tile.y and a.tile.x < b.tile.x))
	var t1: Tower = towers[0]
	var archer := g.army.recruit("archer")
	g.army.station(archer, t1)
	var spare := g.army.recruit("archer")
	Engine.time_scale = 8.0
	for i in 600:
		await get_tree().process_frame
		if t1.garrison == archer and archer.state == MilitaryUnit.State.STATIONED:
			break
	Engine.time_scale = 1.0
	var hover := func(b: Control) -> void:
		_mmove(_win(b.get_global_transform_with_canvas() * (b.size / 2.0)))
		await _frames(6)
	var click := func(b: Control) -> void:
		var at := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
		_mmove(at)
		await _frames(2)
		_mouse(at, true)
		await _frames(2)
		_mouse(at, false)
		await _frames(6)
	var starts := func(t: String) -> Button:
		return _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b).begins_with(t))
	var tile_at := func(t: Vector2i) -> Vector2:
		return _win(g.camera.world_to_screen(Iso.tile_to_world(t)))
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		Layout.touch = false
		g.camera.focus(t1.position)
		await _frames(10)
		_mmove(Vector2(4, 4))
		# A tower with its archer: lines and actions; hover, press, a refresh in place.
		g.select(t1)
		await _frames(10)
		await shot("ip_%s_tower_info" % o)
		var up: Button = starts.call("Upgrade tower")
		if up:
			await hover.call(up)
			await shot("ip_%s_hover_upgrade" % o)
			var at := _win(up.get_global_transform_with_canvas() * (up.size / 2.0))
			_mouse(at, true)
			await _frames(4)
			await shot("ip_%s_pressed_upgrade" % o)
			_mouse(at, false)
			await _frames(10)
			await shot("ip_%s_upgraded" % o)
		var target: Button = starts.call("Target:")
		if target:
			await click.call(target)
			await shot("ip_%s_target_changed" % o)
		_mmove(Vector2(4, 4))
		var gold := g.economy.amount("gold")
		var mats := g.economy.amount("materials")
		g.economy.add("gold", -gold)
		g.economy.add("materials", -mats)
		await _frames(20)
		await shot("ip_%s_too_dear" % o)
		g.economy.add("gold", gold)
		g.economy.add("materials", mats)
		# The town hall: many lines (it scrolls where the screen is short).
		g.select(v.town_hall())
		await _frames(10)
		await shot("ip_%s_town_hall" % o)
		# The unit itself.
		g.select_unit(archer)
		await _frames(10)
		await shot("ip_%s_unit" % o)
		var x := _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "X")
		if x:
			await hover.call(x)
			await shot("ip_%s_hover_close" % o)
			await click.call(x)
			await shot("ip_%s_closed" % o)
		g.select(t1)
		await _frames(6)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("ip_%s_esc" % o)
		_mmove(Vector2(4, 4))
		# Placing with a mouse: the hint, Cancel, the preview under the pointer.
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(10)
		var entry: Control = g.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"farm"))
		await click.call(entry)
		await _frames(6)
		var free := _free_spot_in(g, "farm", v.center + Vector2i(6, 6))
		g.camera.focus(Iso.tile_to_world(free))
		await _frames(6)
		_mmove(tile_at.call(free))
		await _frames(10)
		await shot("ip_%s_placing" % o)
		var cancel: Button = _button_in(g.hud, func(b: Button) -> bool: return IconTokens.plain(b) == "Cancel")
		if cancel:
			await hover.call(cancel)
			await shot("ip_%s_hover_cancel" % o)
			await click.call(cancel)
			await shot("ip_%s_cancelled" % o)
		# Placing by touch: Build / Cancel under the building; a spot it can't go.
		g.hud.show_tab(Dock.Tab.BUILD)
		await _frames(10)
		await click.call(g.hud.control_for(ControlRef.new(ControlRef.Kind.BUILDING, &"farm")))
		Layout.touch = true
		g.camera.focus(Iso.tile_to_world(free))
		await _frames(6)
		var tp: Vector2 = tile_at.call(free)
		_touch(tp, true)
		await _frames(2)
		_touch(tp, false)
		await _frames(10)
		await shot("ip_%s_touch_preview" % o)
		g.camera.focus(Iso.tile_to_world(v.center))
		await _frames(6)
		tp = tile_at.call(v.center)
		_touch(tp, true)
		await _frames(2)
		_touch(tp, false)
		await _frames(10)
		await shot("ip_%s_touch_cant" % o)
		g.cancel_mode()
		Layout.touch = false
		await _frames(6)
		# Stationing a unit from the reserve: the hint and Cancel.
		g.begin_station(spare)
		await _frames(10)
		await shot("ip_%s_stationing" % o)
		g.cancel_mode()
		await _frames(6)
		# Dragging the archer: over a free post, over nothing, over the dock.
		g.hud.set_dock_open(true)
		g.camera.focus(t1.position)
		await _frames(10)
		var fig := _win(g.camera.world_to_screen(g._figure_pos(archer)))
		var t2: Tower = towers[1]
		await _mdrag(fig, _win(g.camera.world_to_screen(t2.position)))
		await shot("ip_%s_drag_free_post" % o)
		var empty := _win(g.camera.world_to_screen(Iso.tile_to_world(free)))
		await _mdrag_on(fig, empty)
		await shot("ip_%s_drag_nothing" % o)
		var dock: Vector2
		if o == "land":
			dock = _win(Vector2(g.hud.ui_size().x - 120.0, g.hud.ui_size().y * 0.6))
		else:
			dock = _win(Vector2(g.hud.ui_size().x * 0.5, g.hud.ui_size().y - 40.0))
		await _mdrag_on(fig, dock)
		await shot("ip_%s_drag_dock" % o)
		# Let go over nothing: it stays.
		await _mdrag_on(fig, empty)
		_mouse(empty, false)
		await _frames(10)
		await shot("ip_%s_dropped" % o)
		_mmove(Vector2(4, 4))
		g.deselect()
		await _frames(6)
	await _landscape()
	g.queue_free()
	await _frames(3)


## Moves a held pointer on from wherever it is to `to` (the button stays down).
func _mdrag_on(from: Vector2, to: Vector2) -> void:
	for i in range(1, 9):
		var e := InputEventMouseMotion.new()
		e.position = from.lerp(to, i / 8.0)
		e.global_position = e.position
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(e)
		await _frames(2)
	await _frames(4)


## The first visible button under `root` that `ok` accepts, or null.
func _button_in(root: Node, ok: Callable) -> Button:
	for c in root.get_children():
		if c is Button and (c as Button).is_visible_in_tree() and ok.call(c):
			return c
		var b := _button_in(c, ok)
		if b:
			return b
	return null


func _mmove(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)


## Every unit card big, on one sheet with its kind's name.
func _unit_cards() -> void:
	var cards: Array[Array] = []
	for kind in MilitaryData.ids():
		cards.append(["unit_card_" + kind, MilitaryData.find(kind).display_name])
	await _card_sheet("unit_cards", cards)


## The cutscene portraits, every one the scenarios' speakers use (tools/art/portraits.py).
func _portraits() -> void:
	await _size(landscape)
	var names: Array[String] = []
	for f in DirAccess.get_files_at("res://art"):
		if f.begins_with("portrait_") and f.ends_with(".svg"):
			names.append(f.get_basename())
	names.sort()
	var cards: Array[Array] = []
	for n in names:
		cards.append([n, n.trim_prefix("portrait_")])
	await _card_sheet("portraits", cards)


## A sheet of square cards: [art name, label] each, six to a row.
func _card_sheet(shot_name: String, cards: Array[Array]) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color("#20242c")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.position = Vector2(16, 8)
	grid.add_theme_constant_override("h_separation", 12)
	layer.add_child(grid)
	for c: Array in cards:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		var t := TextureRect.new()
		t.texture = Art.tex(str(c[0]))
		t.custom_minimum_size = Vector2(196, 196)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.add_child(t)
		var l := Label.new()
		l.text = str(c[1])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		grid.add_child(box)
	await _frames(5)
	await shot(shot_name)
	layer.queue_free()


# --- the tactical map (M) --------------------------------------------------------------

func _tactical_map() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.fog.reveal(Vector2(v.center), 22.0, v.id)
	for b in v.buildings():
		if b is Tower and b.barrier != null:
			var u := v.army.recruit("archer")
			v.army.station(u, b as MilitaryPost)
	var walls := v.buildings().filter(func(b: Building) -> bool: return b.kind == WALL)
	(walls[0] as Building).hp *= 0.35
	(walls[1] as Building).hp *= 0.7
	# Barracks at level 3 with three shield bearers, one hurt (one dot per bench).
	var spot := _free_spot_in(g, "barracks", v.center + Vector2i(6, 0))
	var bar := v.construction.place("barracks", spot) as Barracks
	bar.finish()
	for k in 2:
		bar.upgrading = true
		bar.finish_upgrade()
	v.economy.add("gold", 2000)
	var bearers: Array[MilitaryUnit] = []
	for k in 3:
		var sb := v.army.recruit("shield_bearer")
		v.army.station(sb, bar)
		bearers.append(sb)
	g.command("hero_mode", {"mode": Hero.Mode.EXPLORE})
	Engine.time_scale = 6.0
	await _frames(240)
	bearers[0].hp *= 0.4
	bearers[1].hp *= 0.7
	Engine.time_scale = 1.0
	var roads: Array[Vector2i] = []  # (road tiles 6-9 out: watched land, so the map shows them)
	for y in g.map.size:
		for x in g.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t - v.center).length()
			if g.map.road_at(t) and d >= 6.0 and d <= 9.0 and not v.rect.has_point(t):
				roads.append(t)
	for i in mini(roads.size(), 8):
		g.waves.spawn_at(["goblin", "orc", "gargoyle", "goblin"][i % 4], roads[i * roads.size() / 8], v, 1)
	await _frames(20)
	g.hud.toggle_map(true)
	await _frames(10)
	await shot("map_open")
	var m := g.hud.tactical_map
	m._center = Iso.tile_to_world(v.center)
	m.zoom_key(4.0)
	await _frames(5)
	await shot("map_zoomed")
	for k in ["rings", "hp", "units"]:
		g.hud.tactical_map.set_layer(k, false)
	await _frames(5)
	await shot("map_enemies_only")
	for k in ["rings", "hp", "units"]:
		g.hud.tactical_map.set_layer(k, true)
	await _size(Vector2i(540, 960))
	await _frames(10)
	await shot("map_portrait")
	await _landscape()
	g.queue_free()
	await _frames(3)


## The tactical map's chrome, as a player drives it: M opens it,
## each toggle hovered and clicked off and on, the wheel, Close hovered and pressed, Esc,
## landscape and portrait.
func _tactical_map_chrome() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 777
	add_child(g)
	await _frames(60)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	for k in Settings.map_layers.keys():
		Settings.map_layers[k] = true
	var mid := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	var click := func(p: Vector2) -> void:
		_mmove(p)
		await _frames(2)
		_mouse(p, true)
		await _frames(2)
		_mouse(p, false)
		await _frames(6)
	var away := Vector2(4, 4)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(away)
		await _press_key(KEY_M)
		await _frames(10)
		var m := g.hud.tactical_map
		await shot("tmap_%s_open" % o)
		for key: String in ["rings", "hp", "units", "enemies"]:
			var b: Button = m.buttons[key]
			_mmove(mid.call(b))
			await _frames(6)
			await shot("tmap_%s_hover_%s" % [o, key])
			await click.call(mid.call(b))
			_mmove(away)
			await _frames(4)
			await shot("tmap_%s_off_%s" % [o, key])
		for key: String in ["rings", "hp", "units", "enemies"]:
			await click.call(mid.call(m.buttons[key]))
		_mmove(away)
		await _frames(4)
		await shot("tmap_%s_all_on" % o)
		# The wheel zooms about the pointer.
		var c: Vector2 = mid.call(m)
		for i in 4:
			var w := InputEventMouseButton.new()
			w.button_index = MOUSE_BUTTON_WHEEL_UP
			w.pressed = true
			w.position = c
			w.global_position = c
			Input.parse_input_event(w)
			await _frames(2)
		await _frames(4)
		await shot("tmap_%s_wheel" % o)
		var close: Button = _button_in(m, func(b: Button) -> bool: return b.tooltip_text.begins_with("Close the map"))
		_mmove(mid.call(close))
		await _frames(6)
		await shot("tmap_%s_close_hover" % o)
		_mouse(mid.call(close), true)
		await _frames(2)
		await shot("tmap_%s_close_pressed" % o)
		_mouse(mid.call(close), false)
		await _frames(6)
		_mmove(away)
		await shot("tmap_%s_closed" % o)
		await _press_key(KEY_M)
		await _frames(6)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("tmap_%s_esc" % o)
	await _landscape()
	g.queue_free()
	await _frames(3)


# --- the map editor's panels and dialogs ------------------------

## Clicks the visible button labelled `text` under `root` (hovered first).
func _click_text(root: Node, text: String) -> bool:
	var b := _button_exact(root, text)
	if b == null:
		print("no button %s" % text)
		return false
	var sc := b.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc:
		(sc as ScrollContainer).ensure_control_visible(b)
		await _frames(3)
	var p := _win(b.get_global_transform_with_canvas() * (b.size / 2.0))
	_mmove(p)
	await _frames(2)
	_mouse(p, true)
	await _frames(2)
	_mouse(p, false)
	await _frames(6)
	return true


## Esc, only while the editor shows a popup (else Esc would leave it).
func _esc_popup(ed: MapEditor) -> void:
	if ed.ui.has_popup():
		await _press_key(KEY_ESCAPE)


func _map_editor_ui() -> void:
	_sample_map()
	var ed: MapEditor = load("res://scenes/map_editor.tscn").instantiate()
	add_child(ed)
	await _frames(10)
	var r := MapLibrary.load_file(MapLibrary.user_dir().path_join("shot-map.json"))
	ed.set_map(r["map"], MapLibrary.user_dir().path_join("shot-map.json"), false)
	ed.camera.zoom = Vector2(0.5, 0.5)
	ed.view_tile(ed.map.villages[0]["center"])
	var away := Vector2(640, 700)
	var first_of := func(kind: String) -> int:
		for i in ed.map.objects.size():
			if ed.map.objects[i]["kind"] == kind:
				return i
		return -1
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		await _frames(10)
		_mmove(_win(Vector2(4, 4)))
		await _frames(4)
		if o == "port":
			await shot("me_port_folded")
			await _click_text(ed, "Tools")
			await _frames(6)
		await shot("me_%s_file" % o)
		var tool_names := ["Terrain", "Zone", "Trees, peaks", "Decor", "Beach", "Road", "Volcano", "Village", "Pieces", "Spawn", "Water spawn", "Slice", "Objects"]
		for t: String in tool_names:
			await _click_text(ed, t)
			await _frames(4)
			await shot("me_%s_tool_%s" % [o, t.to_lower().replace(", ", "_").replace(" ", "_")])
		await _click_text(ed, "File")
		if o == "land":
			_mmove(_win(Vector2(640, 360)))
			await _frames(6)
			await shot("me_land_hover_tile")
			await _click_text(ed, "Tools")
			await _click_text(ed, "Inspector")
			_mmove(_win(Vector2(4, 4)))
			await _frames(4)
			await shot("me_land_folded")
			await _click_text(ed, "Tools")
			await _click_text(ed, "Inspector")
		else:
			await _click_text(ed, "Inspector")
			await _frames(6)
			await shot("me_port_inspector")
		for kind: String in ["treasure", "camp", "unlock", "lair", "ruin", "mine"]:
			var i: int = first_of.call(kind)
			if i < 0:
				continue
			ed.select({"type": "object", "index": i})
			await _frames(6)
			await shot("me_%s_inspect_%s" % [o, kind])
		ed.select({"type": "village", "index": 0})
		await _frames(6)
		await shot("me_%s_inspect_village" % o)
		ed.select({"type": "tile", "tile": ed.map.villages[0]["center"] + Vector2i(0, 4)})
		await _frames(6)
		await shot("me_%s_inspect_tile" % o)
		ed.select({})
		await _frames(4)
		if o == "port":
			for i in 2:
				if _button_exact(ed, "New") == null:
					await _click_text(ed, "Tools")
					await _frames(6)
		for d: String in ["New", "Properties", "Save as", "Play"]:
			await _click_text(ed, d)
			await _frames(6)
			await shot("me_%s_dialog_%s" % [o, d.to_lower().replace(" ", "_")])
			if d == "New":
				await _click_text(ed, "100")
				await _click_text(ed, "Highlands")
				await shot("me_%s_dialog_new_picked" % o)
				var blank := ed.find_children("*", "CheckBox", true, false).filter(func(c: CheckBox) -> bool: return c.is_visible_in_tree() and c.text.begins_with("Blank"))
				if not blank.is_empty():
					var cb: CheckBox = blank[0]
					var p := _win(cb.get_global_transform_with_canvas() * (cb.size / 2.0))
					_mouse(p, true)
					await _frames(2)
					_mouse(p, false)
					await _frames(6)
					await shot("me_%s_dialog_new_blank" % o)
			await _esc_popup(ed)
			await _frames(4)
		await shot("me_%s_dialogs_closed" % o)
		await _click_text(ed, "Open")
		await _frames(8)
		await shot("me_%s_picker" % o)
		await _click_text(ed, "Delete")
		await _frames(4)
		await shot("me_%s_picker_delete" % o)
		await _esc_popup(ed)
		await _frames(4)
		await shot("me_%s_picker_delete_esc" % o)
		await _esc_popup(ed)
		await _frames(4)
		await shot("me_%s_picker_closed" % o)
		await _press_key(KEY_F1)
		await _frames(6)
		await shot("me_%s_keys" % o)
		await _press_key(KEY_F1)
		await _frames(4)
		ed.dirty = true
		ed.ui.refresh()
		await _click_text(ed, "New")
		await _click_text(ed, "Make it")
		await _frames(4)
		await shot("me_%s_confirm_unsaved" % o)
		await _esc_popup(ed)
		await _esc_popup(ed)
		MapPicker.pretend_web = true
		await _click_text(ed, "New")
		await _click_text(ed, "150")
		await _click_text(ed, "Make it")
		await _frames(4)
		await shot("me_%s_confirm_big" % o)
		await _esc_popup(ed)
		await _esc_popup(ed)
		MapPicker.pretend_web = false
		await _click_text(ed, "Exit")
		await _frames(4)
		await shot("me_%s_confirm_leave" % o)
		await _esc_popup(ed)
		ed.ui.message("It can't be played yet", "Error: village 1 has no town hall.\nError: village 2 has no spawn.")
		await _frames(6)
		await shot("me_%s_message" % o)
		await _esc_popup(ed)
		ed.dirty = false
		ed.ui.refresh()
		await _frames(4)
		await shot("me_%s_end" % o)
		if o == "port":
			var tab := _button_exact(ed, "Tools")
			var from := _win(tab.get_global_transform_with_canvas() * (tab.size / 2.0))
			_mouse(from, true)
			await _frames(2)
			await _mdrag_on(from, from + Vector2(0, 300))
			_mouse(from + Vector2(0, 300), false)
			await _frames(10)
			await shot("me_port_dragged_down")
	_mmove(away)
	await _landscape()
	ed.queue_free()
	await _frames(3)


# --- saving and loading ---------------------------------------------------------------

func _saves() -> void:
	SaveGame.dir_override = "user://ui_shots_saves"
	var g: Game = load("res://scenes/main.tscn").instantiate()
	add_child(g)
	await _frames(60)
	g.save_named("Shot village")
	g.hud.open_settings()
	await _frames(5)
	await shot("saves_settings")
	g.hud.settings.save_button.pressed.emit()
	await _frames(5)
	await shot("saves_save_page")
	g.hud.close_settings()
	g.queue_free()
	await _frames(3)
	for portrait in [false, true]:
		if portrait:
			await _size(Vector2i(540, 960))
		var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
		add_child(t)
		await _frames(30)
		t.show_page(t.singleplayer_page)
		t.update_sp_buttons()
		await _frames(10)
		await shot("saves_title_singleplayer" + ("_portrait" if portrait else ""))
		t.save_list.choose(false, func(_p: String) -> void: pass)
		await _frames(10)
		await shot("saves_list" + ("_portrait" if portrait else ""))
		t.save_list.close()
		t.queue_free()
		await _frames(3)
	await _landscape()
	for f in DirAccess.get_files_at(SaveGame.dir()):
		DirAccess.remove_absolute(SaveGame.dir().path_join(f))
	SaveGame.dir_override = ""


# --- swapping stationed units --------------------------------------------------------

var _sg: Game


func _swap() -> void:
	_sg = load("res://scenes/main.tscn").instantiate()
	_sg.map_seed = 4242
	add_child(_sg)
	await _frames(30)
	for k in Game.locked_kinds():
		_sg.unlocks[k] = true
	_sg.fog.reveal_all()
	_sg.waves.countdown = 99999.0
	_sg.waves.hold = true
	var v := _sg.player_village
	var towers: Array = _sg.world.buildings.filter(func(b: Building) -> bool: return b is Tower and b.complete and b.village == v)
	towers.sort_custom(func(a: Tower, b: Tower) -> bool: return a.tile.y < b.tile.y or (a.tile.y == b.tile.y and a.tile.x < b.tile.x))
	var t1: Tower = towers[0]  # the two top wall towers
	var t2: Tower = towers[1]
	var t3: Tower = towers[2]
	_sg.economy.add("gold", 5000)
	_sg.economy.add("materials", 2000)
	var gate: Vector2i = v.gates.filter(func(g: Vector2i) -> bool: return g.y < v.center.y)[0]
	var bar := _sg.construction.place("barracks", _free_spot("barracks", gate + Vector2i(0, -4)))
	bar.progress = 1.0
	bar.finish()
	var mage := _sg.army.recruit("apprentice")
	_sg.army.upgrade(mage)
	_sg.army.upgrade(mage)
	_sg.army.upgrade(mage, "healing_mage")
	var a1 := _sg.army.recruit("archer")
	var a2 := _sg.army.recruit("archer")
	var aco := _sg.army.recruit("acolyte")
	var sb := _sg.army.recruit("shield_bearer")
	_sg.army.station(a1, t1)
	_sg.army.station(a2, t2)
	_sg.army.station(mage, t3)
	_sg.army.station(aco, bar)
	Engine.time_scale = 8.0
	for i in 600:
		await get_tree().process_frame
		if t1.garrison and t2.garrison and t3.garrison and bar.slots[0] != null:
			break
	Engine.time_scale = 1.0
	_sg.camera.focus((t1.position + t2.position + bar.position) / 3.0)
	_sg.camera.zoom = Vector2(0.9, 0.9)
	await _frames(10)
	await shot("swap_start")
	# Archer onto archer (tower to tower): two curved arrows.
	await _mdrag(_fig(a1), _fig(a2))
	await shot("swap_tower_tower")
	_mouse(_fig(a2), false)
	await _frames(3)
	Engine.time_scale = 8.0
	for i in 600:
		await get_tree().process_frame
		if t1.garrison == a2 and t2.garrison == a1:
			break
	Engine.time_scale = 1.0
	await _frames(5)
	# Archer onto the acolyte in the (full) barracks, pointer on the yard, not the figure.
	await _mdrag(_fig(a2), _win(_sg.camera.world_to_screen(bar.position)))
	await shot("swap_tower_barracks")
	_mouse(_win(_sg.camera.world_to_screen(bar.position)), false)
	await _frames(3)
	Engine.time_scale = 8.0
	for i in 600:
		await get_tree().process_frame
		if t1.garrison == aco and bar.slots[0] == a2:
			break
	Engine.time_scale = 1.0
	print("after: t1 %s t2 %s bar %s" % [t1.garrison.label() if t1.garrison else "-", t2.garrison.label() if t2.garrison else "-", bar.slots[0].label() if bar.slots[0] else "-"])
	await _frames(5)
	await shot("swap_done")
	# Shield bearer in barracks onto the healing mage on a tower: no swap.
	_sg.army.unstation(bar.slots[0])
	for i in 600:
		await get_tree().process_frame
		if bar.free_slot() >= 0:
			break
	_sg.army.station(sb, bar)
	Engine.time_scale = 8.0
	for i in 600:
		await get_tree().process_frame
		if bar.slots[0] == sb:
			break
	Engine.time_scale = 1.0
	_sg.camera.focus((t3.position + bar.position) / 2.0)
	await _frames(5)
	await _mdrag(_fig(sb), _fig(mage))
	await shot("swap_refused_shield_on_mage")
	_mouse(_fig(mage), false)
	await _frames(3)
	print("refused: sb on %s, mage on %s" % [sb.post.label(), mage.post.label()])
	# Portrait phone, real touch events.
	await _size(Vector2i(540, 960))
	_sg.camera.focus((t1.position + t2.position) / 2.0)
	await _frames(10)
	var tower_a: MilitaryUnit = t1.garrison
	var tower_b: MilitaryUnit = t2.garrison if t2.garrison else t3.garrison
	await _tdrag(_fig(tower_a), _fig(tower_b))
	await shot("swap_portrait_touch")
	_touch(_fig(tower_b), false)
	await _frames(3)
	print("touch: %s -> %s, %s -> %s" % [tower_a.label(), tower_a.post.label(), tower_b.label(), tower_b.post.label()])
	Engine.time_scale = 8.0
	for i in 600:
		await get_tree().process_frame
		if tower_a.state == MilitaryUnit.State.STATIONED and tower_b.state == MilitaryUnit.State.STATIONED:
			break
	Engine.time_scale = 1.0
	await _frames(5)
	await shot("swap_portrait_after")
	await _landscape()
	_sg.queue_free()
	await _frames(3)


func _free_spot(kind: String, near: Vector2i) -> Vector2i:
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := near + Vector2i(dx, dy)
				if _sg.construction.placement_error(kind, t) == "":
					return t
	return near


## Where `u`'s figure is, in window pixels (what Input events carry; the
## viewport is scaled in portrait).
func _fig(u: MilitaryUnit) -> Vector2:
	return _win(_sg.camera.world_to_screen(_sg._figure_pos(u)))


func _win(vp: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * vp


func _mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)


func _mdrag(from: Vector2, to: Vector2) -> void:
	_mouse(from, true)
	await _frames(2)
	for i in range(1, 13):
		var e := InputEventMouseMotion.new()
		e.position = from.lerp(to, i / 12.0)
		e.global_position = e.position
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(e)
		await _frames(2)
	await _frames(4)


func _touch(pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = pressed
	e.position = pos
	Input.parse_input_event(e)


func _tdrag(from: Vector2, to: Vector2) -> void:
	_touch(from, true)
	await _frames(2)
	var last := from
	for i in range(1, 13):
		var e := InputEventScreenDrag.new()
		e.index = 0
		e.position = from.lerp(to, i / 12.0)
		e.relative = e.position - last
		last = e.position
		Input.parse_input_event(e)
		await _frames(2)
	await _frames(4)


# --- building HP and sieges (docs/siege-design.md) ----------------------------------------

func _siege() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	var gates: Array[Vector2i] = v.gates.duplicate()
	gates.sort_custom(MapData.row_order)
	var pieces := func(at: Vector2i) -> Building: return g.map.building_at(at) as Building
	# The top gate hurt, the left gate at level 3, a wall at level 2, a wall
	# beside the right gate broken, a corner tower broken.
	var top: Building = pieces.call(gates[0])
	top.take_damage(45.0)
	var left: Building = pieces.call(gates[1])
	left.level = 3
	left.hp = left.max_hp()
	left.refresh()
	var right: Building = pieces.call(gates[2])
	for d in [Vector2i(0, 1), Vector2i(0, -1)]:
		var w: Building = pieces.call(right.tile + d)
		if w and w.kind == WALL:
			w.take_damage(1e6)
			break
	for d in [Vector2i(0, 1), Vector2i(0, -1)]:
		var w: Building = pieces.call(left.tile + d)
		if w and w.kind == WALL:
			w.level = 2
			w.hp = w.max_hp()
			w.refresh()
			break
	var corners: Array = v.buildings().filter(func(b: Building) -> bool: return b is Tower and b.barrier != null)
	corners.sort_custom(func(a: Building, b: Building) -> bool: return MapData.row_order(a.tile, b.tile))
	(corners[3] as Building).take_damage(1e6)
	(corners[0] as Building).take_damage(120.0)
	# Outside: the farm and a new watchtower devastated, a camp hurt.
	var tower := g.construction.place("watchtower", _free_spot_in(g, "watchtower", v.center + Vector2i(5, -1)))
	tower.progress = tower.build_time
	g.construction.complete(tower)
	tower.take_damage(1e6)
	for b in v.buildings():
		if b is Farm:
			b.take_damage(1e6)
		elif b is WorkerCamp:
			b.take_damage(20.0)
	await _frames(5)
	g.camera.focus(Iso.tile_to_world(v.center))
	g.camera.zoom = Vector2(0.85, 0.85)
	await _frames(10)
	await shot("siege_village")
	g.select(top)
	await _frames(5)
	await shot("siege_gate_hurt_panel")
	g.command("repair", {"building": top.nid})
	await _frames(70)
	g.select(top)
	await _frames(5)
	await shot("siege_gate_repairing")
	g.select(corners[3])
	await _frames(5)
	await shot("siege_corner_devastated_panel")
	g.select(left)
	await _frames(5)
	await shot("siege_gate_level3_panel")
	g.select(tower)
	await _frames(5)
	await shot("siege_watchtower_devastated_panel")
	g.deselect()
	# Goblins at the top gate (at level 3 now: they hit it a long while).
	await _frames(400)
	top.level = 3
	top.hp = top.max_hp()
	top.refresh()
	for b in v.buildings():  # (no other way in: they have to break the gate)
		if b.barrier != null and b.devastated:
			b.set_devastated(false)
			b.hp = b.max_hp()
	var road := gates[0]
	var seen := {road: true}
	for i in 7:
		for n in MapData.neighbors4(road):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				road = n
				break
	for k in 4:
		g.waves._spawn({"kind": "goblin" if k < 3 else "orc", "spawn": g.map.land_spawns()[0], "hp_scale": 50.0, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		var at := Vector2(road) + Vector2(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		e.set_grid_pos(at)
		var route := g.world.pathing.enemy_route(road, RandomNumberGenerator.new(), -1)
		var pts := PackedVector2Array([at])
		for t in route:
			pts.append(Vector2(t))
		e.follow(pts)
	Engine.time_scale = 3.0
	await _frames(110)
	Engine.time_scale = 1.0
	g.camera.focus(Iso.tile_to_world(gates[0]))
	g.camera.zoom = Vector2(1.2, 1.2)
	await _frames(10)
	await shot("siege_goblins_at_gate")
	g.select(top)
	await _frames(5)
	await shot("siege_gate_under_attack_panel")
	g.deselect()
	g.hud.open_library("buildings")
	await _frames(10)
	await shot("siege_library_buildings")
	g.hud.library.close()
	g.waves.wave = 3
	g.hud.open_stats("summary")
	await _frames(10)
	await shot("siege_stats_summary")
	g.hud.stats_screen.close()
	# Portrait, with a panel.
	await _size(Vector2i(540, 960))
	g.camera.focus(Iso.tile_to_world(v.center))
	g.camera.zoom = Vector2(0.7, 0.7)
	g.select(corners[0])
	await _frames(15)
	await shot("siege_portrait_panel")
	g.deselect()
	await _landscape()
	g.queue_free()
	await _frames(3)


## Advancements (docs/advancements-design.md): the research dialog (every
## tab; a final choice; a research under way), the hall's panel, the hall's
## bars, the library, a tower's targeting switch; the dialog and the panel in
## portrait (`--portrait`).
func _research() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.waves.wave = 8
	var v := g.player_village
	g.economy.add("gold", 2000)
	g.economy.add("food", 400)
	g.economy.add("materials", 200)
	var h := v.town_hall()
	h.level = 3
	h.refresh()
	g.stats.count(v, "earn.gold", 620.0)
	g.stats.count(v, "kill_by.melee", 12.0)
	v.research.done.append_array(["quick_feet", "drill_1", "caravan_rights"])
	g.camera.focus(h.position + Vector2(0, -60))
	g.camera.zoom = Vector2(1.1, 1.1)
	var d := g.hud.research_dialog
	g.hud.open_research()
	await _frames(10)
	await shot("research_arms")
	d.select("manual_targeting")
	d.press_button()
	await _frames(6)
	await shot("research_final_choice")
	g.hud.confirm_dialog.close()
	v.research.done.append("manual_targeting")
	v.research.locked.append("better_targeting")
	g.stats.count(v, "devastated.barrier")  # (Fortifications IV's deed)
	g.command("research", {"id": "fortifications_4"})
	v.research.progress = 0.4 * AdvancementData.find(&"fortifications_4").time
	d.close()
	g.hud.open_research()
	await _frames(10)
	await shot("research_stronghold_under_way")
	for cat in [AdvancementData.Category.ARMS, AdvancementData.Category.HEARTH, AdvancementData.Category.FRONTIER]:
		d.show_tab(cat)
		await _frames(6)
		await shot("research_" + AdvancementData.category_id(cat))
	# Some details: Murder holes, Fearless (its deed), an economy pair's half,
	# Tanning (a pair's half) and Skilled looting (needs either half, and a deed).
	for pick: String in ["murder_holes", "fearless", "clean_woodcutting", "tanning", "skilled_looting"]:
		d.show_tab(AdvancementData.find(pick).category)
		d.select(pick)
		await _frames(6)
		await shot("research_" + pick)
	d.close()
	g.select(h)
	await _frames(6)
	await shot("research_hall_panel")
	g.deselect()
	# The hall's bars: research alone, with HP (hurt), with an upgrade too.
	g.camera.focus(h.position + Vector2(0, -120))
	g.camera.zoom = Vector2(2.0, 2.0)
	h.hp = h.max_hp()
	h.queue_redraw()
	await _frames(6)
	await shot("research_bar")
	h.hp = h.max_hp() * 0.6
	h.queue_redraw()
	await _frames(6)
	await shot("research_bar_hurt")
	h.level = 2
	h.start_upgrade()
	h.upgrade_progress = 0.7 * h.upgrade_time
	h.queue_redraw()
	await _frames(6)
	await shot("research_bar_upgrade_hurt")
	g.camera.focus(h.position + Vector2(0, -60))
	g.camera.zoom = Vector2(1.1, 1.1)
	g.hud.open_library("advancements")
	await _frames(10)
	await shot("research_library")
	g.hud.library.close()
	var wt: Tower = v.buildings().filter(func(b: Building) -> bool: return b is Tower and b.barrier != null)[0]
	g.select(wt)
	await _frames(6)
	await shot("research_tower_targeting")
	g.deselect()
	# Murder holes: stakes shooting up under an enemy at a wall: three wall
	# pieces in a row on the side facing the camera (the wall with the largest
	# x + y and the ones in its row), an enemy just outside each.
	var walls: Array = v.buildings().filter(func(b: Building) -> bool: return b.kind == WALL)
	walls.sort_custom(func(a: Building, b: Building) -> bool:
		return a.tile.x - v.center.x + a.tile.y - v.center.y > b.tile.x - v.center.x + b.tile.y - v.center.y)
	var front: Building = walls[0]
	var row: Array = walls.filter(func(b: Building) -> bool: return b.tile.y == front.tile.y)
	var out_dir := Vector2(0, signf(front.tile.y - v.center.y))
	if row.size() < 3:
		row = walls.filter(func(b: Building) -> bool: return b.tile.x == front.tile.x)
		out_dir = Vector2(signf(front.tile.x - v.center.x), 0)
	row.sort_custom(func(a: Building, b: Building) -> bool:
		return Vector2(a.tile).distance_squared_to(front.tile) < Vector2(b.tile).distance_squared_to(front.tile))
	row = row.slice(0, 3)
	row.sort_custom(func(a: Building, b: Building) -> bool: return a.tile.x + a.tile.y < b.tile.x + b.tile.y)
	var foes: Array[Enemy] = []
	for i in 3:
		var w: Building = row[i]
		var foe := g.waves.spawn_at(["rat", "orc", "legion_cavalry"][i], g.map.land_spawns()[0], v, 1)
		foe.set_grid_pos(Vector2(w.tile) + out_dir * 0.9)
		foes.append(foe)
	g.camera.focus((foes[0].position + foes[2].position) * 0.5 + Vector2(40, 10))  # (a little right: the dock covers that side)
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(2)
	Engine.time_scale = 0.02  # (slow frames here would end the short effect before the picture)
	for foe in foes:
		Combat.local_burst(g, "spikes", foe.position, BarrierPart.spikes_radius(foe))
	await _frames(6)
	await shot("research_murder_holes_spikes")
	Engine.time_scale = 1.0
	for foe in foes:
		foe.queue_free()
	# Portrait (a phone): the dialog and the hall's panel.
	await _size(portrait)
	g.hud.open_research()
	await _frames(15)
	await shot("research_stronghold_portrait")
	d.show_tab(AdvancementData.Category.ARMS)
	await _frames(6)
	await shot("research_arms_portrait")
	d.close()
	g.select(h)
	await _frames(15)
	await shot("research_hall_panel_portrait")
	g.deselect()
	await _landscape()
	g.queue_free()
	await _frames(3)


## The hero's equipment (docs/items-design.md): her panel's slots, the armoury
## dialog, a weapon library page, a netted enemy.
func _items() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	for id in ["lance", "throwing_axes", "throwing_axes", "full_plate", "net", "swift_boots"]:
		g.command("debug", {"what": "item", "kind": id})
	g.command("equip", {"item": "full_plate"})
	g.command("equip", {"item": "swift_boots"})
	g.camera.focus(Iso.tile_to_world(v.center))
	g.camera.zoom = Vector2(1.1, 1.1)
	g.hud.toggle_hero_panel(true)
	await _frames(10)
	await shot("items_hero_panel")
	g.hud.open_armoury(ItemData.Slot.WEAPON)
	await _frames(10)
	await shot("items_armoury")
	g.hud.armoury_dialog.close()
	g.hud.toggle_hero_panel(false)
	g.hud.open_library("weapons")
	await _frames(10)
	await shot("items_library")
	g.hud.library.close()
	g.waves._spawn({"kind": "orc", "spawn": g.map.land_spawns()[0], "hp_scale": 50.0, "village": v})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(Vector2(v.center) + Vector2(4, 1))
	e.net(30.0)
	g.camera.focus(e.position)
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(10)
	await shot("items_net")
	await _size(Vector2i(540, 960))
	g.hud.open_armoury(ItemData.Slot.WEAPON)
	await _frames(15)
	await shot("items_armoury_portrait")
	g.hud.armoury_dialog.close()
	await _landscape()
	await _item_icons(g)
	g.queue_free()
	await _frames(3)


## The hero's figure (docs/items-design.md §6.1): a sheet of one swing per
## weapon (slowed down, the strike frame's effect included), the hammer, her
## still pictures in the library, and her walking.
func _hero_look() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	var h := v.hero
	g.hud.open_library("hero")
	await _frames(10)
	await shot("hero_look_library")
	g.hud.library.close()
	var cell := Vector2i(250, 150)
	var cols := 10
	var weapons: Array[String] = []
	for id in ItemData.ids():
		if ItemData.find(id).slot == ItemData.Slot.WEAPON:
			weapons.append(id)
	var sheet := Image.create(cell.x * cols, cell.y * (weapons.size() + 2), false, Image.FORMAT_RGBA8)
	sheet.fill(Color.BLACK)
	g.camera.zoom = Vector2(2.4, 2.4)
	for row in weapons.size():
		clear_enemies_of(g)
		var is_default := weapons[row] == ItemData.default_id(ItemData.Slot.WEAPON)
		h.wear({} if is_default else {ItemData.Slot.WEAPON: weapons[row]})
		h.set_mode(Hero.Mode.PROTECT)
		g.waves._spawn({"kind": "orc", "spawn": g.map.land_spawns()[0], "hp_scale": 500.0, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(Vector2(v.center) + Vector2(1.6, -1.4))  # (beside her on screen, not in front)
		e.net(9999.0)
		for i in 600:  # (until she swings at it)
			await _frames(1)
			g.camera.focus(h.position + Vector2(10, -24))
			if h.look.swinging() and h.target == e:
				break
		while h.look.swinging():  # (from the start of the next swing)
			await _frames(1)
		while not h.look.swinging():
			await _frames(1)
		Engine.time_scale = 0.2
		for c in cols:
			g.camera.focus(h.position + Vector2(10, -24))
			await RenderingServer.frame_post_draw
			_cell(sheet, h, cell, Vector2i(c, row))
			await _frames(6)
		Engine.time_scale = 1.0
	clear_enemies_of(g)
	h.wear({})
	# Hammering: a watchtower site with no forest in front of her.
	var spot := Vector2i(-1, -1)
	for r in range(4, 12):
		for d in [Vector2i(r, 0), Vector2i(0, r), Vector2i(-r, 0), Vector2i(0, -r), Vector2i(r, r), Vector2i(r, -r), Vector2i(-r, r)]:
			var t: Vector2i = v.center + d
			var clear := true
			for dy in range(0, 4):
				for dx in range(0, 4):
					clear = clear and not g.map.has_tree(t + Vector2i(dx, dy))
			if spot.x < 0 and clear and g.construction.placement_error("watchtower", t) == "":
				spot = t
	g.economy.add("materials", 500, "debug")
	var placed := g.command("place_building", {"kind": "watchtower", "tile": spot})
	h.set_mode(Hero.Mode.BUILD)
	for i in 3000:
		await _frames(1)
		if h.hammering():
			break
	print("hammer: spot %s placed %s hammering %s status %s" % [spot, placed, h.hammering(), h.status_text()])
	Engine.time_scale = 0.3
	for c in cols:
		g.camera.focus(h.position + Vector2(10, -24))
		await RenderingServer.frame_post_draw
		_cell(sheet, h, cell, Vector2i(c, weapons.size()))
		await _frames(4)
	# Walking home.
	h.set_mode(Hero.Mode.REST)
	for c in cols:
		g.camera.focus(h.position + Vector2(10, -24))
		await RenderingServer.frame_post_draw
		_cell(sheet, h, cell, Vector2i(c, weapons.size() + 1))
		await _frames(5)
	Engine.time_scale = 1.0
	_n += 1
	_saved(sheet.save_png(out.path_join("%02d_hero_look_sheet.png" % _n)), "hero_look_sheet")
	g.queue_free()
	await _frames(3)


## One cell of the hero's sheet: the screen around her.
func _cell(sheet: Image, h: Hero, cell: Vector2i, at: Vector2i) -> void:
	var img := get_viewport().get_texture().get_image()
	var c := Vector2i(h.get_global_transform_with_canvas().origin + Vector2(50 if not h.sprite.flip_h else -50, -58))
	sheet.blit_rect(img, Rect2i(c - cell / 2, cell), Vector2i(at.x * cell.x, at.y * cell.y))


func clear_enemies_of(_g: Game) -> void:
	for n in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := n as Enemy
		if not e.dead and not (e.behavior is CampBehavior):
			e.vanish()


## Relics (docs/items-design.md §7): the library's Relics page, the armoury's
## Relics tab, the tactical map's rumours (a
## Cartographer's chart), the market's relic offer (before and after its
## trader found one), a dropped relic and its
## floating text.
func _relics() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.hud.open_library("relics")
	await _frames(10)
	await shot("relics_library")
	for name: String in ["Sun disc", "Grave salt"]:
		await _scroll_to(g.hud.library, name)
		await shot("relics_library_%s" % name.to_snake_case().replace("'", ""))
	g.hud.library.close()
	await _frames(3)
	v.relics.assign(["hawkeye", "tithe_box", "tithe_box", "cartographers_chart", "kings_banner", "sun_disc", "stormglass"])
	v.armoury.set_items(["net"])
	g.hud.toggle_hero_panel(true)
	g.hud.open_armoury(ArmouryDialog.RELICS_TAB)
	await _frames(10)
	await shot("relics_armoury")
	g.hud.armoury_dialog.close()
	g.hud.toggle_hero_panel(false)
	await _frames(3)
	g.hud.toggle_map(true)
	await _frames(5)
	var tm := g.hud.tactical_map
	tm._zoom = Config.TACTICAL_MAP_MIN_ZOOM  # (the whole map: the rumours are out in the fog)
	tm._center = tm._map_center()
	tm.queue_redraw()
	await _frames(10)
	await shot("relics_map_rumours")
	g.hud.toggle_map(false)
	await _frames(3)
	g.fog.reveal_all()
	# The market's relic offer.
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in g.map.size:
		for x in g.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(v.center))
			if d < best_d and g.construction.placement_error("market", t) == "":
				best_d = d
				best = t
	if best.x >= 0:
		var m := v.construction._new_building("market", best, false) as Market
		m.finish()
		m.item_offer.assign(["flame_sword", "lance"])
		m.restock_timer = 999.0
		g.camera.focus(m.position + Vector2(0, -50))
		m.stationed = 95.0  # (no relic yet: how much of the trader's time it still takes)
		g.hud.open_market("next_relic")
		await _frames(10)
		await shot("relics_market_waiting")
		m.relic_offer.assign(["sun_disc"])
		g.hud.market_dialog.select("relic:sun_disc")
		await _frames(10)
		await shot("relics_market_offer")
		m.relic_offer.assign(["tithe_box"])
		g.hud.market_dialog.select("relic:tithe_box")
		await _frames(10)
		await shot("relics_market_offer_duplicate")
		g.hud.market_dialog.close()
	# A dropped relic, the floating text of one brought home.
	clear_enemies_of(g)
	g.hero.set_process(false)
	var at := ItemDrops.free_tile(g, v.center + Vector2i(4, 2))
	var sack := g.world.add_dropped_loot(at, {"relic": "grave_salt"})
	g.camera.focus(sack.position + Vector2(0, -20))
	g.camera.zoom = Vector2(2.6, 2.6)
	await _frames(12)
	g.world.float_text("{relic:masons_seal} Mason's seal", sack.position + Vector2(-40, -90), UiTheme.GOLD)
	await _frames(4)
	await shot("relics_sack_and_float")
	g.select(sack)
	await _frames(8)
	await shot("relics_dropped_panel")
	g.deselect()
	g.hero.set_process(true)
	g.queue_free()
	await _frames(3)


## Every item's and relic's icon where the game shows it (docs/items-design.md):
## the library's four slot pages and its relics, the armoury on each slot, the
## market's offer, a carrier's glint, a dropped item, floating texts.
func _item_icons(g: Game) -> void:
	var v := g.player_village
	for tab: String in Library.SLOT_TABS:
		g.hud.open_library(tab)
		await _frames(10)
		await shot("icons_library_%s" % tab)
		var names: Array = g.hud.library.shown_names()
		if names.size() > 4:
			await _scroll_to(g.hud.library, str(names[names.size() - 4]))
			await shot("icons_library_%s_more" % tab)
		g.hud.library.close()
		await _frames(3)
	g.hud.open_library("places")
	await _frames(10)
	await _scroll_to(g.hud.library, "Relics")
	await shot("icons_library_relics")
	g.hud.library.close()
	await _frames(3)
	var all: Array[String] = []
	for id in ItemData.ids():
		if not ItemData.find(id).slot_default:
			all.append(id)
	v.armoury.set_items(all)  # (over the cap: only to show every icon)
	g.hud.toggle_hero_panel(true)
	for slot: ItemData.Slot in ItemData.Slot.values():
		g.hud.open_armoury(slot)
		await _frames(10)
		await shot("icons_armoury_%s" % ItemData.slot_id(slot))
	g.hud.armoury_dialog.close()
	g.hud.toggle_hero_panel(false)
	v.armoury.set_items([])
	# The market's offer.
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in g.map.size:
		for x in g.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(v.center))
			if d < best_d and g.construction.placement_error("market", t) == "":
				best_d = d
				best = t
	if best.x >= 0:
		var m := v.construction._new_building("market", best, false) as Market
		m.finish()
		m.item_offer.assign(["flame_sword", "feather_boots", "rose_necklace"])
		m.restock_timer = 999.0
		g.camera.focus(m.position + Vector2(0, -50))
		g.hud.open_market("offer:0:flame_sword")
		await _frames(10)
		await shot("icons_market_offer")
		g.hud.market_dialog.close()
	# A carrier's glint, a dropped item, floating texts.
	clear_enemies_of(g)
	g.hero.set_grid_pos(Vector2(g.hero.home()))
	g.hero.set_process(false)  # (stays home: the carrier is the picture)
	var spot := Vector2(v.center) + Vector2(4, 1)  # (in the village's sight, as the net's picture)
	g.waves._spawn({"kind": "orc", "spawn": g.map.land_spawns()[0], "hp_scale": 50.0, "village": v, "item": "lance"})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(spot)
	e.speed = 0.0
	e.follow(PackedVector2Array([spot, spot + Vector2(0.001, 0)]))
	var sack := ItemDrops.drop(g, Vector2i(spot.round()) + Vector2i(1, 0), "mace")
	g.camera.focus(e.position + Vector2(0, -20))
	g.camera.zoom = Vector2(2.6, 2.6)
	await _frames(12)
	await shot("icons_carrier_and_sack")
	g.world.float_text("+{item:great_axe} Great axe", e.position + Vector2(-60, -110), UiTheme.GOLD)
	g.world.float_text("{relic:hawkeye} Hawk-eye relic", e.position + Vector2(60, -60), UiTheme.GOLD)
	await _frames(4)
	await shot("icons_float_texts")
	if sack != null:
		g.select(sack)
		await _frames(8)
		await shot("icons_dropped_item_panel")
		g.deselect()
	g.hero.set_process(true)


## Walls, gates, wall towers and a watchtower at levels 4 and 5 (the
## Fortifications advancements), in a few materials.
func _fortifications() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	var tower := g.construction.place("watchtower", _free_spot_in(g, "watchtower", v.center + Vector2i(5, 1)))
	if tower:
		tower.progress = tower.build_time
		g.construction.complete(tower)
	g.camera.focus(Iso.tile_to_world(v.center + Vector2i(3, 0)))
	g.camera.zoom = Vector2(1.3, 1.3)
	for mat: String in ["stone", "sandstone", "granite", "wood", "ice"]:
		for lvl in [3, 4, 5]:
			for b in g.world.buildings:
				if b.village == v and (b is StaticPiece or b is Tower) and not (b is TownHall):
					if BuildingData.placed_by_map(b.kind):
						b.made_of = mat
					b.level = lvl
					b.hp = b.max_hp()
					b.refresh()
			await _frames(6)
			await shot("fort_%s_%d" % [mat, lvl])
	g.queue_free()
	await _frames(3)


## The 7x7 village and its town hall (docs/village-design.md §3.1, §3a): each
## level up close, every material, the ruin, the panel and the last stand.
func _town_hall() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	var h := v.town_hall()
	g.camera.focus(Iso.tile_to_world(v.center))
	g.camera.zoom = Vector2(0.8, 0.8)
	await _frames(10)
	await shot("hall_village")
	var ar := g.army.recruit("archer")
	g.camera.focus(h.position + Vector2(0, -110))
	g.camera.zoom = Vector2(1.6, 1.6)
	for lvl in [1, 2, 3]:
		h.level = lvl
		h.hp = h.max_hp()
		if lvl == 2:  # (on its post at once, no walk there)
			ar.post = h
			ar.slot = 0
			ar.state = MilitaryUnit.State.STATIONED
			h.set_slot(0, ar)
		if lvl == 3:  # and a shield bearer on its bench
			var sb := g.army.recruit("shield_bearer")
			sb.post = h.bench
			sb.slot = 0
			sb.state = MilitaryUnit.State.STATIONED
			h.bench.set_slot(0, sb)
		h.refresh()
		await _frames(8)
		await shot("hall_level_%d" % lvl)
	for mat: String in PieceMaterialData.keys():
		for b in v.buildings():
			if BuildingData.placed_by_map(b.kind):
				b.made_of = mat
				b.refresh()
		await _frames(6)
		await shot("hall_%s" % mat)
	for b in v.buildings():
		if BuildingData.placed_by_map(b.kind):
			b.made_of = "stone"
			b.refresh()
	g.select(h)
	await _frames(6)
	await shot("hall_panel")
	g.deselect()
	h.take_damage(1e6)
	g.camera.zoom = Vector2(1.1, 1.1)
	await _frames(20)
	await shot("hall_last_stand")
	g.select(h)
	await _frames(6)
	await shot("hall_last_stand_panel")
	g.deselect()
	g.queue_free()
	await _frames(3)


## The marketplace (docs/market-design.md): its three levels with the trader,
## trade caravans on the road (ours, the guild's), salvage, its panel, the
## market dialog (the guild's food selected; items and a relic to sell, one on
## sale, selling one; the armoury's Sell...); then a co-op game: the other
## player's items to buy, ours on sale (a countdown, one waiting, one sold),
## an asking price at two values, a smaller UI and portrait.
func _market() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	g.economy.add("materials", 2000)
	g.economy.add("gold", 2000)
	g.economy.add("food", 2000)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in g.map.size:
		for x in g.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(v.center))
			if d < best_d and g.construction.placement_error("market", t) == "":
				best_d = d
				best = t
	var m := v.construction._new_building("market", best, false) as Market
	m.finish()
	g.population.recruit("trader")
	for i in 600:
		await get_tree().process_frame
		if m.is_open():
			break
	m.put_up("food", 60)
	m.put_up("materials", 40)
	var way := g.world.pathing.find_path(m.work_tile(), m.edge_tile())
	var out := m._send(TradeCaravan.Trip.OUTGOING, {"food": 40}, m.edge_tile())
	var inc := m._send(TradeCaravan.Trip.INCOMING, {"food": 50, "materials": 50}, m.edge_tile())
	for tc in [out, inc]:
		tc.set_process(false)
	out.set_grid_pos(way[mini(4, way.size() - 1)])
	out.face(way[mini(6, way.size() - 1)])
	inc.set_grid_pos(way[mini(8, way.size() - 1)])
	inc.face(way[mini(5, way.size() - 1)])
	var st := TradeCaravan._free_tile(g, Vector2i(way[mini(10, way.size() - 1)].round()) + Vector2i(1, 1))
	g.world.add_dropped_loot(st, {"salvage": {"goods": {"food": 30}, "market": m.nid, "merchants": true, "wave": 0}})
	m.restock_timer = 999.0
	g.camera.focus(m.position + Vector2(-60, -40))
	g.camera.zoom = Vector2(0.9, 0.9)
	await _frames(10)
	await shot("market_road")
	g.camera.focus(m.position + Vector2(0, -50))
	g.camera.zoom = Vector2(1.6, 1.6)
	for lvl in [1, 2, 3]:
		m.level = lvl
		m.hp = m.max_hp()
		m.refresh()
		await _frames(8)
		await shot("market_level_%d" % lvl)
	m.level = 1
	m.hp = m.max_hp()
	m.refresh()
	g.select(m)
	await _frames(8)
	await shot("market_panel")
	g.deselect()
	g.hud.open_market()
	await _frames(10)
	await shot("market_dialog")
	var pool := ItemDrops.pool(g)
	for id in pool.slice(0, 4):
		v.armoury.add(id)
	v.relics.append("harvest")
	m.sell_item(pool[3], -1)
	g.hud.market_dialog.select("own:" + pool[0])
	await _frames(10)
	await shot("market_dialog_sell")
	g.hud.market_dialog.select("sale:%d" % int(m.sales[0]["u"]))
	await _frames(6)
	await shot("market_dialog_sold")
	g.hud.market_dialog.close()
	g.hud.open_armoury(ItemData.find(pool[1]).slot)
	await _frames(8)
	await shot("market_armoury_sell")
	g.hud.armoury_dialog.close()
	g.queue_free()
	await _frames(3)
	await _market_coop()


func _market_coop() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 12
	g.test_villages = 2
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var ms: Array[Market] = []
	for v: Village in g.villages:
		v.economy.add("gold", 2000)
		v.economy.add("materials", 2000)
		v.economy.add("food", 2000)
		var best := Vector2i(-1, -1)
		var best_d := INF
		for y in g.map.size:
			for x in g.map.size:
				var t := Vector2i(x, y)
				var d := Vector2(t).distance_to(Vector2(v.center))
				if d < best_d and d < 16.0 and v.construction.placement_error("market", t) == "":
					best_d = d
					best = t
		var mk := v.construction._new_building("market", best, false) as Market
		mk.finish()
		v.population.recruit("trader")
		ms.append(mk)
	for i in 900:
		await get_tree().process_frame
		if ms[0].is_open() and ms[1].is_open():
			break
	var a := g.villages[0]
	var b := g.villages[1]
	var pool := ItemDrops.pool(g)
	for id in pool.slice(0, 4):
		a.armoury.add(id)
		b.armoury.add(id)
	a.relics.append("harvest")
	b.relics.append("harvest")
	b.relics.append("hawkeye")
	ms[1].sell_item(pool[0], ms[1].guild_price(pool[0]))
	ms[1].sell_item("harvest", 0)
	ms[1].sell_item(pool[1], 400)
	ms[0].sell_item(pool[2], ms[0].guild_price(pool[2]))
	ms[0].sell_item(pool[3], 500)
	ms[0].sell_item(pool[1], 0)
	ms[1].buy_sale(ms[0].nid, int(ms[0].sales[2]["u"]))
	g.camera.focus(ms[0].position + Vector2(0, -50))
	var d := g.hud.market_dialog
	g.hud.open_market()
	await _frames(10)
	await shot("market_coop_dialog")
	d.select("theirs:%d:%d" % [ms[1].nid, int(ms[1].sales[0]["u"])])
	await _frames(6)
	await shot("market_coop_buy_theirs")
	d.select("own:" + pool[0])
	await _frames(6)
	await shot("market_coop_asking")
	d.price += 200
	d.refresh()
	await _frames(4)
	await shot("market_coop_asking_high")
	Settings.ui_scale = 0.9
	Layout.refresh()
	await _frames(10)
	await shot("market_coop_scale_90")
	Settings.ui_scale = 1.0
	Layout.refresh()
	await _size(portrait)
	await _frames(15)
	await shot("market_coop_portrait")
	d.select("buy:food")
	await _frames(6)
	await shot("market_coop_portrait_buy")
	d.close()
	await _landscape()
	g.queue_free()
	await _frames(3)


func _free_spot_in(g: Game, kind: String, near: Vector2i) -> Vector2i:
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := near + Vector2i(dx, dy)
				if g.construction.placement_error(kind, t) == "":
					return t
	return near


# --- a scenario (docs/scenarios-design.md) -------------------------------------------------

func _scenario() -> void:
	var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await _frames(30)
	var cm := t.campaign_map
	t.open_campaign()
	await _frames(10)
	await shot("scenario_campaign_map")
	# A release build's view with 1 to 4 completed: only what is open, seals, the route.
	cm.show_all = false
	Campaign.reset_progress()
	for n in [1, 2, 3, 4]:
		Campaign.complete(n)
	cm.open()
	await _frames(10)
	await shot("scenario_campaign_progress")
	cm.show_card(4)
	await _frames(6)
	await shot("scenario_campaign_unrolling")
	await _frames(30)
	await shot("scenario_campaign_card")
	var win := get_window().size
	await _size(Vector2i(540, 960))
	cm.open()
	await _frames(6)
	await shot("scenario_campaign_portrait_unrolling")
	await _frames(30)
	await shot("scenario_campaign_portrait")
	await _size(win)
	Campaign.reset_progress()
	t.queue_free()
	await _frames(3)
	Settings.scenario_next = 1
	var g: Game = load("res://scenes/main.tscn").instantiate()
	add_child(g)
	var sc: ScenarioRunner = null
	for i in 600:
		await _frames(1)
		sc = g.scenario
		if sc and sc.cutscene and sc.cutscene.index >= 3:
			break
	await _frames(70)
	await shot("scenario_intro_title")
	await _cut_to_line(sc, "brenna")
	await shot("scenario_intro_brenna")
	await _cut_to_line(sc, "brenna", "Smoke")
	await _frames(20)
	await shot("scenario_intro_smoke")
	await _size(Vector2i(540, 960))
	await _frames(10)
	await shot("scenario_intro_portrait")
	await _landscape()
	sc.cutscene.skip()
	await _frames(90)
	await shot("scenario_walk_home")
	g.hero.set_grid_pos(Vector2(g.player_village.center))
	g.hero.arrive_home()
	for i in 120:
		await _frames(1)
		if sc.cutscene and sc.cutscene.line != "":
			break
	await _frames(40)
	await shot("scenario_arrival_einar")
	sc.cutscene.skip()
	await _frames(40)
	await shot("scenario_card_huts")
	g.command("rebuild_hut", {"building": g.player_village.huts().filter(func(h: Hut) -> bool: return h.ruined)[0].nid})
	await _frames(120)
	await shot("scenario_card_tower")
	await _size(Vector2i(540, 960))
	await _frames(20)
	await shot("scenario_card_portrait")
	await _landscape()
	g.hud.show_tab(Dock.Tab.ARMY)
	await _frames(10)
	await shot("scenario_army_tab")
	sc._hints_shown["hurt"] = true
	sc.card.show_hint(str(sc.hints[1]["text"]))
	await _frames(5)
	await shot("scenario_hint")
	sc.card.show_hint("")
	# No town hall in scenario 1 (docs/village-design.md §3c): she snores in the centre.
	g.hero.set_mode(Hero.Mode.REST)
	g.camera.focus(Iso.to_world(Vector2(g.player_village.center)))
	await _frames(150)
	await shot("scenario_snore_no_hall")
	# Straight to the end: the objectives met, the outro.
	var v := g.player_village
	for h: Hut in v.huts():
		if h.ruined:
			h.ruined = false
			h.refresh()
	for b: Building in sc.pieces("gate") + sc.pieces("wall_tower"):
		if b.devastated:
			b.set_devastated(false)
		b.hp = b.max_hp()
	v.population.spawn("gatherer")
	g.waves.wave = 5
	g.waves.hold = true
	for i in 300:
		await _frames(1)
		if sc.cutscene and sc.cutscene.line != "":
			break
	await _frames(30)
	await shot("scenario_outro")
	await _cut_to_line(sc, "pell")
	await _frames(120)
	await shot("scenario_outro_pell")
	if sc.cutscene:
		sc.cutscene.skip()
	await _frames(30)
	await shot("scenario_complete")
	g.queue_free()
	await _frames(3)
	Settings.scenario_next = 1
	g = load("res://scenes/main.tscn").instantiate()
	add_child(g)
	for i in 600:
		await _frames(1)
		if g.scenario and g.scenario.cutscene:
			break
	g.scenario.cutscene.skip()
	await _frames(10)
	var einar: Civilian = g.population.civilians.filter(func(c: Civilian) -> bool: return c.given_name == "Einar")[0]
	g.population.kill(einar, "from the attack of goblin 2", "enemies")
	await _frames(10)
	await shot("scenario_failed")
	g.queue_free()
	await _frames(3)


## On through the cutscene until `who` says a line (containing `part`).
func _cut_to_line(sc: ScenarioRunner, who: String, part := "") -> void:
	for i in 2000:
		var c := sc.cutscene
		if c == null or not c.running:
			return
		if c.line != "":
			var s: Dictionary = c.steps[c.index]
			if str(s["say"]) == who and (part == "" or c.line.contains(part)):
				await _frames(60)
				return
			c.advance()
			c.advance()
		await _frames(1)


# --- a scenario's cutscene, card and journal -------------------

func _scenario_ui() -> void:
	var away := Vector2(4, 4)
	var mid := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		_mmove(away)
		Settings.scenario_next = 2
		var g: Game = load("res://scenes/main.tscn").instantiate()
		add_child(g)
		var sc: ScenarioRunner = null
		for i in 900:
			await _frames(1)
			sc = g.scenario
			if sc and sc.cutscene and sc.cutscene.index >= 0 and sc.cutscene.steps[sc.cutscene.index].has("title"):
				break
		await _frames(70)
		await shot("scui_%s_title_card" % o)
		for i in 900:
			await _frames(1)
			if sc.cutscene.line != "":
				break
		await _frames(8)
		await shot("scui_%s_line_typing" % o)
		sc.cutscene.advance()
		await _frames(4)
		await shot("scui_%s_line_whole" % o)
		for i in 2000:
			var c := sc.cutscene
			if c.line != "" and bool(c.steps[c.index].get("italic", false)):
				break
			if c.line != "":
				c.advance()
				c.advance()
			await _frames(1)
		await _frames(120)
		await shot("scui_%s_italic" % o)
		var skip := _button_exact(sc.cutscene, "Skip")
		_mmove(mid.call(skip))
		await _frames(6)
		await shot("scui_%s_skip_hover" % o)
		_mouse(mid.call(skip), true)
		await _frames(2)
		await shot("scui_%s_skip_pressed" % o)
		_mouse(mid.call(skip), false)
		await _frames(4)
		_mmove(away)
		await _frames(60)
		await shot("scui_%s_card" % o)
		var head := _button_in(sc.card, func(b: Button) -> bool: return b.text.begins_with("Scenario"))
		_mmove(mid.call(head))
		await _frames(6)
		await shot("scui_%s_card_head_hover" % o)
		_mouse(mid.call(head), true)
		await _frames(2)
		_mouse(mid.call(head), false)
		await _frames(6)
		_mmove(away)
		await _frames(4)
		await shot("scui_%s_card_folded" % o)
		_mouse(mid.call(head), true)
		await _frames(2)
		_mouse(mid.call(head), false)
		await _frames(6)
		_mmove(away)
		await _frames(4)
		await shot("scui_%s_card_unfolded" % o)
		sc.card.show_hint(str(sc.hints[0]["text"]))
		await _frames(6)
		await shot("scui_%s_card_hint" % o)
		sc.card.show_hint("")
		var ids: Array = sc.objectives.map(func(ob: Dictionary) -> String: return str(ob["id"]))
		sc.card.lesson_done()
		sc.card.set_objective(ids[0], true, "")
		if ids.size() > 1:
			sc.card.set_objective(ids[1], false, "3 / 9")
		if ids.size() > 2:
			sc.card.set_objective(ids[2], false, "", true)
		await _frames(6)
		await shot("scui_%s_card_objectives" % o)
		sc.show_journal("A garrison journal, page 1", "The road is quiet tonight.\nWe lit the stones at dusk, as the captain wants it, and counted the carts that came up from the river: four, and one without a driver.\n\nNobody wants to say what that means.")
		await _frames(10)
		await shot("scui_%s_journal" % o)
		var close := _button_exact(sc.journal, "Close")
		_mmove(mid.call(close))
		await _frames(6)
		await shot("scui_%s_journal_close_hover" % o)
		_mouse(mid.call(close), true)
		await _frames(2)
		await shot("scui_%s_journal_close_pressed" % o)
		_mouse(mid.call(close), false)
		await _frames(6)
		_mmove(away)
		await shot("scui_%s_journal_closed" % o)
		sc.show_journal("Foreign coins", "Silver, but not ours.")
		await _frames(6)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("scui_%s_journal_esc" % o)
		g.queue_free()
		await _frames(3)
		g = await _scenario_game(4)
		sc = g.scenario
		sc.cutscene.skip()
		await _frames(30)
		sc.spec.on_wave_finished(sc, 3)
		for i in 900:
			await _frames(1)
			if sc.cutscene and sc.cutscene.choosing():
				break
			if sc.cutscene and sc.cutscene.line != "":
				sc.cutscene.advance()
				sc.cutscene.advance()
		await _frames(30)
		await shot("scui_%s_choice" % o)
		var pick := _button_in(sc.cutscene, func(b: Button) -> bool: return b.text != "Skip")
		_mmove(mid.call(pick))
		await _frames(6)
		await shot("scui_%s_choice_hover" % o)
		_mmove(away)
		sc.cutscene.choose(1)
		await _frames(10)
		sc.cutscene.skip()
		g.queue_free()
		await _frames(3)
	await _landscape()


func _tutorial_ui() -> void:
	var away := Vector2(4, 4)
	var mid := func(c: Control) -> Vector2:
		return _win(c.get_global_transform_with_canvas() * (c.size / 2.0))
	var hover_press := func(b: Button, name: String) -> void:
		_mmove(mid.call(b))
		await _frames(6)
		await shot(name + "_hover")
		_mouse(mid.call(b), true)
		await _frames(2)
		await shot(name + "_pressed")
		_mouse(mid.call(b), false)
		await _frames(6)
		_mmove(away)
	for size: Vector2i in [landscape, portrait]:
		var o := "land" if size == landscape else "port"
		await _size(size)
		_mmove(away)
		Settings.tutorial_next = true
		var g: Game = load("res://scenes/main.tscn").instantiate()
		add_child(g)
		await _frames(40)
		var tut := g.tutorial
		await shot("tut_%s_welcome" % o)
		await hover_press.call(_button_exact(g.hud, "Let's go"), "tut_%s_go" % o)
		await _frames(20)
		await shot("tut_%s_step2_dock" % o)
		g.hud.set_dock_open(true)
		await _frames(30)
		await shot("tut_%s_step2_entry" % o)
		g.camera.focus(Iso.to_world(tut.tower_tile))
		await _frames(20)
		await shot("tut_%s_step2_spot" % o)
		g.camera.focus(Iso.to_world(tut.tower_tile + Vector2i(30, 30)))
		await _frames(20)
		await shot("tut_%s_spot_away" % o)
		g.camera.focus(Iso.to_world(tut.tower_tile))
		g.hud.set_dock_open(false)
		await _frames(20)
		g.hud.toggle_hero_panel(true)
		await _frames(20)
		await shot("tut_%s_beside_hero" % o)
		g.hud.toggle_hero_panel(false)
		await _frames(10)
		var skip := _button_exact(g.hud, "Skip tutorial")
		await hover_press.call(skip, "tut_%s_skip" % o)
		await _frames(10)
		await shot("tut_%s_skip_question" % o)
		for t in ["Play on", "Back to title", "Back to the tutorial"]:
			var b := _button_exact(tut.skip_dialog, t)
			_mmove(mid.call(b))
			await _frames(6)
			await shot("tut_%s_skip_hover_%s" % [o, t.to_snake_case()])
		_mmove(away)
		var back := _button_exact(tut.skip_dialog, "Back to the tutorial")
		_mouse(mid.call(back), true)
		await _frames(2)
		_mouse(mid.call(back), false)
		await _frames(10)
		await shot("tut_%s_skip_back" % o)
		tut.open_skip_dialog()
		await _frames(6)
		await _press_key(KEY_ESCAPE)
		await _frames(6)
		await shot("tut_%s_skip_esc" % o)
		tut._step_done()
		await _frames(10)
		await shot("tut_%s_step_done" % o)
		tut._begin(tut.steps.size() - 1)
		await _frames(10)
		await shot("tut_%s_end_card" % o)
		await hover_press.call(_button_exact(g.hud, "Play on"), "tut_%s_end_play_on" % o)
		await _frames(10)
		await shot("tut_%s_played_on" % o)
		g.queue_free()
		await _frames(3)
	await _landscape()


## A scenario's game, its intro running (a few frames past its start).
## Picking (Config.PICK_*): the church in scenario 9's village hides a gate and
## walls behind it; taps at one spot go through them, the church turns
## see-through.
func _picking() -> void:
	var g := await _scenario_game(9)
	g.scenario.cutscene.skip()
	await _frames(30)
	var v := g.player_village
	g.fog.reveal(Vector2(v.center), 14.0, v.id)
	g.hud.set_dock_open(false)
	var church: Building = v.buildings().filter(func(b: Building) -> bool: return b is Church)[0]
	var hidden: Array[Building] = []
	var t0 := Time.get_ticks_usec()
	for b in g.world.buildings:
		if church.get_instance_id() in g.world._occluders(b):
			hidden.append(b)
	print("measuring what hides each of %d buildings: %d ms; the church hides %s" % [g.world.buildings.size(), (Time.get_ticks_usec() - t0) / 1000, hidden.map(func(b: Building) -> String: return b.label())])
	var hut: Building = v.buildings().filter(func(b: Building) -> bool: return b is Hut)[0]
	print("pixel test works on this renderer: %s" % [hut.covers(hut.art_rect().get_center()) != hut.covers(hut.art_rect().position + Vector2(1, 1))])
	if hidden.is_empty():
		return
	hidden.sort_custom(func(a: Building, b: Building) -> bool: return a is Gate and not b is Gate)
	var back := hidden[0]
	var spot := Vector2.INF
	var ar := back.art_rect()
	for i in 600:
		var p := ar.position + Vector2(fmod(i * 7.3, ar.size.x), fmod(i * 13.7, ar.size.y))
		if back.covers(p) and church.covers(p):
			spot = p
			break
	g.camera.focus(church.position + Vector2(0, -80))
	g.camera.zoom = Vector2(1.0, 1.0)
	await _frames(20)
	await shot("picking_church")
	t0 = Time.get_ticks_usec()
	var stack := g.world.pick_all(spot)
	print("pick_all: %d us, %s" % [Time.get_ticks_usec() - t0, stack.map(func(o: Object) -> String: return o.label())])
	for i in stack.size():
		g._tap_select(spot)
		await _frames(10)
		var sel: Object = g.selected_unit if g.selected_unit != null else g.selected
		await shot("picking_tap_%d_%s" % [i + 1, sel.label().replace(" ", "_").replace(",", "_")])
	g.deselect()
	await _frames(5)
	g.queue_free()
	await _frames(5)


func _scenario_game(n: int) -> Game:
	Settings.scenario_next = n
	var g: Game = load("res://scenes/main.tscn").instantiate()
	add_child(g)
	for i in 600:
		await _frames(1)
		if g.scenario and g.scenario.cutscene and g.scenario.cutscene.line != "":
			break
	return g


func _campaign() -> void:
	var g := await _scenario_game(2)
	var sc := g.scenario
	await _cut_to_line(sc, "pell")
	await shot("campaign_s2_reunion")
	sc.cutscene.skip()
	await _frames(30)
	await shot("campaign_s2_stall_card")
	var spot := sc.spots.by_road("stall", 3, 8, [])
	var b: Building = g.player_village.construction._new_building("stall", spot, true)
	g.player_village.population.assign_worker(b as Workplace, true)
	for i in 400:
		await _frames(1)
		if (b as Stall).is_open():
			break
	(b as Stall).stored = 24.0
	g.camera.focus(b.position)
	g.camera.zoom = Vector2(1.3, 1.3)
	g.select(b)
	await _frames(20)
	await shot("campaign_s2_stall_panel")
	g.deselect()
	sc.spec.on_wave_finished(sc, 1)
	for i in 300:
		await _frames(1)
		if sc.cutscene and sc.cutscene.line.contains("Orsin"):
			break
	await _frames(40)
	await shot("campaign_s2_news")
	sc.cutscene.skip()
	g.queue_free()
	await _frames(3)
	g = await _scenario_game(3)
	sc = g.scenario
	await _cut_to_line(sc, "pell", "There")
	await shot("campaign_s3_first_ruin")
	sc.cutscene.skip()
	await _frames(30)
	await shot("campaign_s3_cards")
	var v := g.player_village
	v.economy.add("materials", 900)
	v.economy.add("gold", 900)
	var site: Dictionary = sc.spec._north_sites(sc)[0]
	var ruin = sc.on_site(site)
	(ruin as RuinedTower).claim(v)
	g.command("restore_ruin", {"ruin": ruin.nid})
	var tower: Building = sc.on_site(site)
	tower.finish_repair()
	tower.repairing = false
	v.construction.queue.erase(tower)
	for i in 120:
		await _frames(1)
		if sc.journal and sc.journal.visible:
			break
	await _frames(10)
	await shot("campaign_s3_journal")
	sc.journal.close_page()
	g.army.recruit("archer")
	g.command("station_unit", {"unit": g.army.reserve()[0].nid, "post": tower.nid})
	var dark: Array[Vector2i] = sc.spec._dark_road(sc)
	for k in 2:
		if dark.size() > 3:
			var t := _free_spot_in(g, "lightstone", dark[dark.size() * (k + 1) / 3])
			if t != Vector2i(-1, -1):
				v.construction._new_building("lightstone", t, true)
	g.fog.reveal(Vector2(tower.tile), 14.0, v.id)
	g.camera.focus(tower.position)
	g.camera.zoom = Vector2(0.55, 0.55)
	await _frames(60)
	await shot("campaign_s3_road")
	g.queue_free()
	await _frames(3)


func _away() -> void:
	var g := await _scenario_game(4)
	var sc := g.scenario
	await _cut_to_line(sc, "wenna", "convoy")
	await shot("away_s4_wenna")
	sc.cutscene.skip()
	await _frames(30)
	var v := g.player_village
	var w: Building = sc.pieces("warehouse")[0]
	g.camera.focus(w.position)
	g.camera.zoom = Vector2(0.9, 0.9)
	await _frames(30)
	await shot("away_s4_warehouse_card")
	g.hero.set_mode(Hero.Mode.REST)
	var gob := g.waves.spawn_at("goblin", g.world.pathing.nearest_road(w.tile), v, 1)
	gob.max_hp = 1e6
	gob.hp = gob.max_hp
	for i in 1200:
		await _frames(1)
		if w.hp < w.max_hp():
			break
	g.select(w)
	await _frames(20)
	await shot("away_s4_warehouse_plundered")
	g.deselect()
	var home: Building = null
	for c in g.population.civilians:
		if c.given_name == "Wenna":
			home = c.hut
	if home:
		g.camera.focus(home.position)
		g.camera.zoom = Vector2(1.3, 1.3)
		g.select(home)
		await _frames(30)
		await shot("away_s4_guild_house")
		g.deselect()
	sc.spec.on_wave_finished(sc, 3)
	for i in 600:
		await _frames(1)
		if sc.cutscene and sc.cutscene.choosing():
			break
		if sc.cutscene and sc.cutscene.line != "":
			sc.cutscene.advance()
			sc.cutscene.advance()
	await _frames(30)
	await shot("away_s4_offer")
	sc.cutscene.choose(1)
	await _frames(10)
	sc.cutscene.skip()
	g.queue_free()
	await _frames(3)
	g = await _scenario_game(5)
	sc = g.scenario
	await _cut_to_line(sc, "pell")
	await shot("away_s5_empty_fort")
	sc.cutscene.skip()
	await _frames(30)
	await shot("away_s5_fort_card")
	g.camera.focus(Iso.to_world(Vector2(g.player_village.center)))
	g.camera.zoom = Vector2(0.9, 0.9)
	await _frames(20)
	await shot("away_s5_citadel")
	g.camera.zoom = Vector2(0.35, 0.35)
	await _frames(20)
	await shot("away_s5_pass")
	g.fog.reveal(Vector2(sc.spec.SIGMUND_TENT), 3.0, g.player_village.id)
	for i in 120:
		await _frames(1)
		if sc.cutscene != null:
			break
	await _cut_to_line(sc, "sigmund")
	await shot("away_s5_sigmund")
	sc.cutscene.skip()
	await _frames(30)
	(sc.spec._evidence(sc)[0] as Treasure).mark_looted()
	for i in 120:
		await _frames(1)
		if sc.journal and sc.journal.visible:
			break
	await _frames(10)
	await shot("away_s5_evidence_page")
	sc.journal.close_page()
	v = g.player_village
	var road := sc.road_in(v.center + Vector2i(0, -40), 9)
	g.hero.set_mode(Hero.Mode.REST)
	if not road.is_empty():
		var at: Vector2i = road[0]
		for k in 3:
			g.waves.spawn_at("legion_footman", at, v, 1)
		var lysa := g.waves.spawn_at("legion_captain", at, v, 1)
		lysa.set_identity("Lysa", "legion_captain_lysa")
		var torben := g.waves.spawn_at("legion_captain", at, v, 1)
		torben.set_identity("Torben", "legion_captain")
		g.fog.reveal(Vector2(at), 6.0, v.id)
		for i in 90:
			await _frames(1)
		lysa.take_damage(lysa.max_hp * 0.2)
		g.camera.focus(lysa.position)
		g.camera.zoom = Vector2(1.4, 1.4)
		await _frames(20)
		await shot("away_s5_legion")
	g.queue_free()
	await _frames(3)


func _exile() -> void:
	var g := await _scenario_game(6)
	var sc := g.scenario
	await _cut_to_line(sc, "anselm", "I bury them")
	await shot("exile_s6_anselm")
	sc.cutscene.skip()
	await _frames(30)
	var cl: Vector2i = sc.spec._clusters(sc)[0]
	g.camera.focus(Iso.to_world(Vector2(cl)))
	g.camera.zoom = Vector2(1.2, 1.2)
	await _frames(30)
	await shot("exile_s6_fallen")
	var gy: Graveyard = sc.pieces("graveyard")[0]
	gy.bury(11, g.hero)
	g.camera.focus(gy.position)
	g.camera.zoom = Vector2(1.1, 1.1)
	g.select(gy)
	await _frames(30)
	await shot("exile_s6_graveyard")
	g.deselect()
	var home: Building = null
	for c in g.population.civilians:
		if c.given_name == "Anselm":
			home = c.hut
	if home:
		g.camera.focus(home.position)
		g.camera.zoom = Vector2(1.3, 1.3)
		await _frames(20)
		await shot("exile_s6_anselms_house")
	g.queue_free()
	await _frames(3)
	g = await _scenario_game(7)
	sc = g.scenario
	await _cut_to_line(sc, "fiona", "camp outside")
	await shot("exile_s7_fiona")
	sc.cutscene.skip()
	await _frames(30)
	g.camera.focus(Iso.to_world(Vector2(sc.spec.tent_tile)))
	g.camera.zoom = Vector2(1.2, 1.2)
	await _frames(20)
	await shot("exile_s7_tent")
	var grove: Building = sc.pieces("grove")[0]
	g.camera.focus(grove.position)
	g.camera.zoom = Vector2(1.2, 1.2)
	g.select(grove)
	await _frames(30)
	await shot("exile_s7_grove")
	g.deselect()
	home = null
	for c in g.population.civilians:
		if c.given_name == "Fiona":
			home = c.hut
	if home:
		g.camera.focus(home.position)
		g.camera.zoom = Vector2(1.3, 1.3)
		await _frames(20)
		await shot("exile_s7_fiona_house")
	g.queue_free()
	await _frames(3)


func _court() -> void:
	var g := await _scenario_game(8)
	var sc := g.scenario
	await _cut_to_line(sc, "lothar", "welcome home")
	await shot("court_s8_lothar")
	sc.cutscene.skip()
	await _frames(30)
	var v := g.player_village
	var crypt := sc.lairs()[0] as MonsterLair
	g.fog.reveal(Vector2(crypt.tile), 5.0, v.id)
	crypt.on_wave(1)
	g.camera.focus(Iso.to_world(Vector2(crypt.tile)))
	g.camera.zoom = Vector2(1.2, 1.2)
	g.select(crypt)
	await _frames(30)
	await shot("court_s8_crypt")
	g.deselect()
	var camp: MonsterCamp = sc.spec._legion_camps(sc)[0]
	g.fog.reveal(Vector2(camp.tile), 5.0, v.id)
	g.camera.focus(Iso.to_world(Vector2(camp.tile)))
	g.select(camp)
	await _frames(30)
	await shot("court_s8_legion_camp")
	g.deselect()
	var road := sc.road_in(v.center + Vector2i(0, 30), 12)
	var at: Vector2i = road[0]
	g.fog.reveal(Vector2(at), 6.0, v.id)
	for k in ["legion_footman", "legion_archer", "legion_guard", "legion_banner", "legion_footman", "legion_champion"]:
		var e := g.waves.spawn_at(k, at, v, 1)
		if k == "legion_champion":
			e.set_identity("Rurik", "")
		await _frames(25)
	g.camera.focus(Iso.to_world(Vector2(road[4])))
	g.camera.zoom = Vector2(1.4, 1.4)
	await _frames(40)
	await shot("court_s8_legion")
	g.queue_free()
	await _frames(3)
	await _abbey()


## Scenario 9 (`--only=abbey`, and with scenario 8 in `court`): the mist, the
## abbey, the harbour and church, the rescue, the eldest priest, Lysa coming,
## the seal struck, the leviathan.
func _abbey() -> void:
	var g := await _scenario_game(9)
	var sc := g.scenario
	await _cut_to_line(sc, "", "Mist on the shore")
	await shot("court_s9_mist")
	sc.cutscene.skip()
	await _frames(30)
	var v := g.player_village
	var ab: Treasure = sc.spec._abbey(sc)
	g.fog.reveal(Vector2(ab.tile), 9.0, v.id)
	g.fog.reveal(Vector2(v.center), 14.0, v.id)
	var octo = sc.mark.get("octopus")
	if octo:
		(octo as Enemy).water.surface()
	g.camera.focus(Iso.to_world(Vector2(ab.tile)))
	g.camera.zoom = Vector2(0.9, 0.9)
	g.select(ab)
	await _frames(60)
	await shot("court_s9_abbey")
	g.deselect()
	# The village, its church and the harbour with the pier.
	g.camera.focus(Iso.to_world(Vector2(v.center) + Vector2(0, 4)))
	g.camera.zoom = Vector2(0.85, 0.85)
	await _frames(40)
	await shot("court_s9_harbour")
	# The beach: the ferry bell, boats, racks, driftwood; the beacon and gulls by the river's mouth.
	var quay: Vector2i = sc.spec._quay(sc)
	g.fog.reveal(Vector2(quay), 18.0, v.id)
	g.hud.set_dock_open(false)
	g.camera.focus(Iso.to_world(Vector2(quay) + Vector2(1, -1)))
	g.camera.zoom = Vector2(1.0, 1.0)
	await _frames(60)
	await shot("court_s9_beach")
	var beacon: Vector2i = sc.mark.get("beacon", quay)
	g.camera.focus(Iso.to_world(Vector2(beacon)) + Vector2(0, -60))
	await _frames(60)
	await shot("court_s9_beacon")
	g.hud.set_dock_open(true)
	# The rescue: the octopus holds the priest at the quay.
	sc.spec.on_wave_finished(sc, sc.spec.RESCUE_WAVE)
	await _cut_to_line(sc, "", "One of the priests")
	sc.cutscene.skip()
	var p: Resident = sc.spec._priest(sc, false)
	if p:
		p.at_home = false
		p.visible = true
		p.set_grid_pos(Vector2(quay))
	for i in 600:
		await _frames(1)
		if sc.mark.has("grabbed"):
			break
	await _frames(90)
	g.camera.focus(Iso.to_world(Vector2(quay)))
	g.camera.zoom = Vector2(1.2, 1.2)
	await _frames(20)
	await shot("court_s9_rescue")
	for e in g.get_tree().get_nodes_in_group(Groups.ENEMIES):
		if (e as Enemy).kind == OCTOPUS_ARM:
			(e as Enemy).take_damage(1e9, g.hero)
	await _cut_to_line(sc, "eldest", "You want to know")
	await shot("court_s9_eldest_priest")
	if sc.cutscene:
		sc.cutscene.skip()
	await _frames(10)
	# Wave 6: Lysa at the head of the Legion, seen in the fog on the far shore.
	g.waves.wave = sc.spec.LEGION_WAVES[0] - 1
	g.waves.start_now()
	await _cut_to_line(sc, "", "Out of the mist")
	await shot("court_s9_lysa")
	if sc.cutscene:
		sc.cutscene.skip()
	# The column at the abbey, striking the seal.
	for i in 1200:
		await _frames(1)
		if ab.seal_hp < ab.seal_max * 0.8:
			break
	g.camera.focus(Iso.to_world(Vector2(ab.tile)))
	g.camera.zoom = Vector2(1.0, 1.0)
	await _frames(20)
	await shot("court_s9_seal")
	# The leviathan, risen by the island.
	sc.spec._wake_leviathan(sc, false)
	await _frames(30)
	if sc.cutscene:
		sc.cutscene.skip()
	await _frames(10)
	var lev := sc.named_enemy("Leviathan")
	if lev:
		lev.water.surface()
		g.camera.focus(lev.position)
		g.camera.zoom = Vector2(1.1, 1.1)
	await _frames(40)
	await shot("court_s9_leviathan")
	g.queue_free()
	await _frames(3)


# --- scenarios 10 and 11: the marshal, the capital, the king ----------------------------------

func _crown() -> void:
	var g := await _scenario_game(10)
	var sc := g.scenario
	await _cut_to_line(sc, "einar")
	await shot("crown_s10_einar")
	sc.cutscene.skip()
	await _frames(30)
	var v := g.player_village
	var road: Array[Vector2i] = sc.spec._north_road(sc)
	var at: Vector2i = road[road.size() - 14]
	g.fog.reveal(Vector2(at), 6.0, v.id)
	var cv := sc.caravan(sc.spec._north_spawn(sc), {"gold": 80})
	cv.progress = float(road.size() - 18)
	for k in ["legion_footman", "legion_banner", "legion_footman", "legion_marshal", "legion_guard"]:
		var e := g.waves.spawn_at(k, at, v, 1)
		if k == "legion_marshal":
			e.set_identity("Halvard", "")
		await _frames(25)
	g.camera.focus(Iso.to_world(Vector2(road[road.size() - 11])))
	g.camera.zoom = Vector2(1.3, 1.3)
	await _frames(40)
	await shot("crown_s10_halvard")
	g.queue_free()
	await _frames(3)
	g = await _scenario_game(11)
	sc = g.scenario
	await _cut_to_line(sc, "", "He smiles")
	await shot("crown_s11_throne")
	sc.cutscene.skip()
	await _frames(30)
	v = g.player_village
	g.fog.reveal(Vector2(v.center), 16.0, v.id)
	g.camera.focus(Iso.to_world(Vector2(v.center) + Vector2(-6, -6)))
	g.camera.zoom = Vector2(0.6, 0.6)
	await _frames(60)
	await shot("crown_s11_city")
	var hall: Treasure = sc.spec._hall(sc)
	g.fog.reveal(Vector2(hall.tile), 9.0, v.id)
	var king := g.waves.spawn_at("legion_king", sc.spawn_near(hall.tile), v, 12)
	king.set_identity("Rhodri", "")
	var lothar := g.waves.spawn_at("legion_champion", sc.spawn_near(hall.tile), v, 12)
	lothar.set_identity("Lothar", "herald")
	await _frames(90)
	g.camera.focus(Iso.to_world(Vector2(hall.tile) + Vector2(1, 3)))
	g.camera.zoom = Vector2(1.0, 1.0)
	g.select(hall)
	await _frames(30)
	await shot("crown_s11_rhodri")
	g.deselect()
	Combat.burst(g, "curse", Iso.to_world(Vector2(hall.tile) + Vector2(1, 3.2)), 3.0)
	await _frames(40)
	await shot("crown_s11_curse")
	sc.play_scene([{"say": "cursed", "text": "..."}])
	await _frames(40)
	await shot("crown_s11_fiona")
	g.queue_free()
	await _frames(3)


# --- the spider mother (docs/enemies-design.md §10.9) ----------------------------------------

func _spiders() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	var gate: Vector2i = v.gates[0]
	var road := gate
	var seen := {road: true}
	for i in 9:
		for n in MapData.neighbors4(road):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				road = n
				break
	var spawn := func(kind: String, at: Vector2, hp_scale: float) -> Enemy:
		g.waves._spawn({"kind": kind, "spawn": g.map.land_spawns()[0], "hp_scale": hp_scale, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(at)
		var route := g.world.pathing.enemy_route(Vector2i(at.round()), RandomNumberGenerator.new(), -1)
		var pts := PackedVector2Array([at])
		for t in route:
			pts.append(Vector2(t))
		e.follow(pts)
		return e
	# A mother next to an orc and a goblin, for size; she lays a clutch.
	var m: Enemy = spawn.call("spider_mother", Vector2(road), 50.0)
	var orc: Enemy = spawn.call("orc", Vector2(road) + Vector2(0.9, -0.6), 50.0)
	var gob: Enemy = spawn.call("goblin", Vector2(road) + Vector2(-0.6, 0.9), 50.0)
	for e: Enemy in [m, orc, gob]:
		e.speed = 0.0
	(m.behavior as SpiderMotherBehavior).started = true
	(m.behavior as SpiderMotherBehavior)._lay = 0.01
	await _frames(5)
	g.camera.focus(Iso.to_world(m.grid_pos))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(10)
	await shot("spiders_mother_lays")
	orc.vanish()
	gob.vanish()
	# Wobbling just before they hatch, then the shells and the spiderlings.
	var eggs: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if (node as Enemy).kind == SPIDER_EGG:
			eggs.append(node)
	for e in eggs:
		(e.behavior as EggBehavior).age = (e.data() as EggData).hatch_time - 0.6
	await _frames(12)
	await shot("spiders_eggs_wobble")
	await _frames(40)
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if (node as Enemy).kind == SPIDERLING:
			node.speed = 0.0
	await _frames(20)
	await shot("spiders_hatched_shells")
	# Hurt, with her young gone: she stops and guards a new clutch.
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if (node as Enemy).kind == SPIDERLING:
			(node as Enemy).vanish()
	await _frames(30)
	m.take_damage(5.0, null)
	m.take_damage(1.0, g.hero)
	await _frames(10)
	await shot("spiders_mother_guards")
	# Spiderlings breaking the top gate.
	m.vanish()
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		(node as Enemy).vanish()
	await _frames(20)
	var near := gate
	seen = {near: true}
	for i in 2:
		for n in MapData.neighbors4(near):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				near = n
				break
	for k in 7:
		spawn.call("spiderling", Vector2(near) + Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)), 50.0)
	Engine.time_scale = 3.0
	await _frames(90)
	Engine.time_scale = 1.0
	g.camera.focus(Iso.tile_to_world(gate))
	g.camera.zoom = Vector2(1.4, 1.4)
	await _frames(10)
	await shot("spiders_spiderlings_at_gate")
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		(node as Enemy).vanish()
	await _frames(20)
	# A raised mother and her undead clutch.
	var c := g.corpses.spawn("spider_mother", 1, Vector2(road))
	c.hp_scale = 50.0
	var nec: Enemy = spawn.call("necromancer", Vector2(road) + Vector2(0.8, 0.0), 1.0)
	var risen := g.waves.raise_corpse(c, nec)
	nec.vanish()
	risen.speed = 0.0
	risen.decay.rate = 0.0
	await _frames(10)
	g.camera.focus(Iso.to_world(risen.grid_pos))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(10)
	await shot("spiders_undead_clutch")
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		(node as Enemy).vanish()
	g.hud.open_library("enemies")
	await _frames(10)
	await shot("spiders_library")
	g.hud.library.close()
	g.queue_free()
	await _frames(3)


# --- snakes, poison, lurking (docs/enemies-design.md §4, §9, §10.14) -----------------------

## A snake slithering and coiled, poison bubbles on a villager, the siege=0
## kinds lurking outside held walls, a snake in through a breach, and the
## library's snake, families, defence classes. Prints what it sees.
func _snakes() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.events.shown_level = EventLog.Level.DEBUG
	var v := g.player_village
	var h := g.hero  # (out of the way: he'd fight everything)
	h.process_mode = Node.PROCESS_MODE_DISABLED
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.visible = false
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	var gate: Vector2i = v.gates[0]
	var path: Array[Vector2i] = [gate]
	var seen := {gate: true}
	for i in 12:
		for n in MapData.neighbors4(path.back()):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				path.append(n)
				break
	var far := path[mini(9, path.size() - 1)]
	var spawn := func(kind: String, at: Vector2, hp_scale: float) -> Enemy:
		g.waves._spawn({"kind": kind, "spawn": g.map.land_spawns()[0], "hp_scale": hp_scale, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(at)
		var route := g.world.pathing.enemy_route(Vector2i(at.round()), RandomNumberGenerator.new(), -1)
		var pts := PackedVector2Array([at])
		for t in route:
			pts.append(Vector2(t))
		e.follow(pts)
		return e
	var clear := func() -> void:
		for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
			(node as Enemy).vanish()
	# A snake on the road beside a goblin (for size), slithering in.
	var s: Enemy = spawn.call("snake", Vector2(far), 50.0)
	var gob: Enemy = spawn.call("goblin", Vector2(far) + Vector2(0.9, -0.7), 50.0)
	gob.speed = 0.0
	g.camera.focus(Iso.to_world(s.grid_pos))
	g.camera.zoom = Vector2(2.2, 2.2)
	await _frames(14)
	g.camera.focus(Iso.to_world(s.grid_pos))
	await _frames(2)
	await shot("snake_slither_a")
	await _frames(7)
	g.camera.focus(Iso.to_world(s.grid_pos))
	await _frames(2)
	await shot("snake_slither_b")
	s.speed = 0.0
	s.path = PackedVector2Array()
	s.stand_still()
	await _frames(10)
	await shot("snake_coiled")
	clear.call()
	await _frames(10)
	# Poison bubbles on a villager (the snake's dose on her).
	var vil: Node2D = null
	for node in get_tree().get_nodes_in_group(Groups.VILLAGERS):
		if node is Civilian and (node as Civilian).visible:
			vil = node
			break
	if vil != null:
		var bite: Enemy = spawn.call("snake", vil.grid_pos + Vector2(0.8, 0.3), 50.0)
		bite.speed = 0.0
		bite.process_mode = Node.PROCESS_MODE_DISABLED
		vil.process_mode = Node.PROCESS_MODE_DISABLED  # (stays put; the bubbles draw on their own child)
		Poison.give(vil, 3.0, bite)
		Poison.of(vil).process_mode = Node.PROCESS_MODE_ALWAYS
		g.camera.focus(Iso.to_world(vil.grid_pos))
		g.camera.zoom = Vector2(2.2, 2.2)
		await _frames(30)
		print("villager poisoned: %s" % (Poison.of(vil) != null))
		await shot("snake_poisoned_villager")
		bite.process_mode = Node.PROCESS_MODE_INHERIT
		vil.process_mode = Node.PROCESS_MODE_INHERIT
		clear.call()
		await _frames(10)
	# The siege=0 kinds before held walls: a snake, a spider mother, a
	# necromancer with a corpse to raise. They lurk; nothing gets in.
	var huts_before := v.huts().filter(func(b: Building) -> bool: return not (b as Hut).ruined).size()
	g.corpses.spawn("goblin", 1, Vector2(path[mini(6, path.size() - 1)]) + Vector2(0.5, 0.5))
	var lurkers: Array[Enemy] = []
	for k: String in ["snake", "snake", "spider_mother", "necromancer"]:
		lurkers.append(spawn.call(k, Vector2(path[mini(4, path.size() - 1)]) + Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)), 50.0))
	g.camera.focus(Iso.tile_to_world(gate))
	g.camera.zoom = Vector2(1.2, 1.2)
	Engine.time_scale = 3.0
	for i in 3:
		await _game_wait(12.0)
		var states: Array[String] = []
		for e in lurkers:
			if is_instance_valid(e):
				states.append("%s lurking=%s at %s" % [e.kind, e.is_lurking(), str(e.current_tile())])
		print("t=%d: %s" % [(i + 1) * 12, ", ".join(states)])
		g.camera.focus(Iso.tile_to_world(gate))
		await _frames(2)
		await shot("snake_lurk_%d" % i)
	Engine.time_scale = 1.0
	var huts_after := v.huts().filter(func(b: Building) -> bool: return not (b as Hut).ruined).size()
	print("huts intact: %d before, %d after the lurk" % [huts_before, huts_after])
	print("gate: hp %.0f devastated %s" % [g.map.building_at(gate).hp if g.map.building_at(gate) else -1.0, g.map.building_at(gate).devastated if g.map.building_at(gate) else false])
	clear.call()
	await _frames(10)
	# A breach: the gate devastated, a snake goes in for one villager.
	var gb: Building = g.map.building_at(gate)
	if gb != null:
		gb.take_damage(1e9, null)
	var sn: Enemy = spawn.call("snake", Vector2(path[mini(3, path.size() - 1)]), 1.0)
	Engine.time_scale = 3.0
	var waited := 0.0
	while is_instance_valid(sn) and waited < 60.0:
		await _game_wait(0.5)
		waited += 0.5
		if is_instance_valid(sn):
			g.camera.focus(Iso.to_world(sn.grid_pos))
	Engine.time_scale = 1.0
	print("snake after breach: gone=%s after %.1f s; huts %d" % [not is_instance_valid(sn), waited, v.huts().filter(func(b: Building) -> bool: return not (b as Hut).ruined).size()])
	await _frames(10)
	await shot("snake_after_breach")
	# Killed: its corpse (food).
	var dead: Enemy = spawn.call("snake", Vector2(far), 1.0)
	dead.speed = 0.0
	await _frames(5)
	dead.take_damage(1e9, null)
	await _frames(20)
	g.camera.focus(Iso.to_world(Vector2(far)))
	g.camera.zoom = Vector2(2.2, 2.2)
	await _frames(10)
	await shot("snake_corpse")
	clear.call()
	# The library: the snake under Beasts, the defence classes, a building's defence.
	g.hud.open_library("enemies")
	await _frames(10)
	await _scroll_to(g.hud.library, "Snake")
	await shot("snake_library_enemy")
	g.hud.library.show_tab("damage")
	await _frames(10)
	await shot("snake_library_damage")
	await _scroll_to(g.hud.library, "Stone defence")
	await shot("snake_library_defences")
	g.hud.library.show_tab("buildings")
	await _frames(10)
	await _scroll_to(g.hud.library, "Barracks")
	await shot("snake_library_barracks")
	g.hud.library.close()
	g.queue_free()
	await _frames(3)


## Ghouls (docs/enemies-design.md §10.17): a pack on the road beside a goblin,
## one walking, a still corpse, a downed one twitching by a living ghoul, the
## rise, the weaker risen ghoul, one laid to rest by holy damage, the library
## and the statistics.
func _ghouls() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.events.shown_level = EventLog.Level.DEBUG
	var v := g.player_village
	var h := g.hero  # (out of the way: she'd fight everything)
	h.process_mode = Node.PROCESS_MODE_DISABLED
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.visible = false
	for tw in g.world.towers():
		if tw.garrison:
			g.army.unstation(tw.garrison)
	var gate: Vector2i = v.gates[0]
	var path: Array[Vector2i] = [gate]
	var seen := {gate: true}
	for i in 14:
		for n in MapData.neighbors4(path.back()):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				path.append(n)
				break
	var far := Vector2(path[mini(10, path.size() - 1)])
	var spawn := func(kind: String, at: Vector2, hp_scale: float, still: bool) -> Enemy:
		g.waves._spawn({"kind": kind, "spawn": g.map.land_spawns()[0], "hp_scale": hp_scale, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(at)
		if still:
			e.speed = 0.0
			e.follow(PackedVector2Array([at, at + Vector2(0.001, 0)]))
		else:
			var route := g.world.pathing.enemy_route(Vector2i(at.round()), RandomNumberGenerator.new(), -1)
			var pts := PackedVector2Array([at])
			for t in route:
				pts.append(Vector2(t))
			e.follow(pts)
		return e
	var clear := func() -> void:
		for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
			(node as Enemy).vanish()
		for c in g.corpses.corpses.duplicate():
			g.corpses.remove(c)
	var look := func(at: Vector2, zoom: float) -> void:
		g.camera.focus(Iso.to_world(at))
		g.camera.zoom = Vector2(zoom, zoom)
	# A pack of three on the road, a goblin beside them for size.
	for k in 3:
		spawn.call("ghoul", far + Vector2(0.55 * k, -0.35 * k), 20.0, true)
	spawn.call("goblin", far + Vector2(-0.6, 0.7), 20.0, true)
	look.call(far, 2.4)
	await _frames(20)
	await shot("ghoul_pack")
	clear.call()
	await _frames(5)
	# Walking.
	var walker: Enemy = spawn.call("ghoul", far, 20.0, false)
	await _frames(25)
	look.call(walker.grid_pos, 2.4)
	await _frames(2)
	await shot("ghoul_walking")
	clear.call()
	await _frames(5)
	# Slain alone: a still corpse, next to a goblin's.
	var lone: Enemy = spawn.call("ghoul", far, 2.0, true)
	var gob: Enemy = spawn.call("goblin", far + Vector2(1.2, 0.4), 2.0, true)
	await _frames(3)
	lone.take_damage(1e9, null)
	gob.take_damage(1e9, null)
	await _frames(30)
	look.call(far, 2.6)
	await _frames(5)
	var c: Corpse = null
	for x in g.corpses.corpses:
		if x.kind == GHOUL:
			c = x
	await shot("ghoul_corpse_still")
	# A living ghoul comes near: the body is downed and twitches.
	var waker: Enemy = spawn.call("ghoul", far + Vector2(-1.3, -0.6), 2.0, true)
	var f := 0
	while f < 300 and not (c.downed and c._twitch_left > 0.05):
		await _frames(1)
		f += 1
	print("ghoul corpse: downed=%s twitching=%s after %d frames" % [c.downed, c._twitch_left > 0.0, f])
	await shot("ghoul_corpse_twitch")
	f = 0
	while f < 200 and c._twitch_left > 0.0:
		await _frames(1)
		f += 1
	await shot("ghoul_corpse_downed_between_twitches")
	# It gets up: the moment, and the weaker ghoul after.
	f = 0
	var cpos := c.grid_pos
	while f < 1500 and is_instance_valid(c) and not c.is_queued_for_deletion():
		await _frames(1)
		f += 1
	await _frames(4)
	await shot("ghoul_rising")
	var up: Enemy = null
	for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if e != waker and e.kind == GHOUL and not e.dead:
			up = e
	if up != null:
		print("risen: %.1f / %.1f HP (rises %d); corpse at %s, risen at %s (%s), path %s" % [up.hp, up.max_hp, up.rises, str(cpos), str(up.grid_pos), str(up.position), str(up.path.slice(0, 3))])
		up.take_damage(up.max_hp * 0.3, null)  # (its HP bar shows)
		await _frames(20)
		look.call(up.grid_pos, 2.6)
		await _frames(3)
		await shot("ghoul_risen_hurt")
		# Holy damage: laid to rest, by the waker, never twitching.
		up.take_damage(1e9, null, Damage.Category.HOLY)
	await _frames(90)
	for x in g.corpses.corpses:
		if x.kind == GHOUL:
			print("holy kill: at rest=%s downed=%s" % [x.at_rest, x.downed])
	await shot("ghoul_laid_to_rest")
	clear.call()
	await _frames(5)
	# The library and the statistics.
	g.hud.open_library("enemies")
	await _frames(10)
	await _scroll_to(g.hud.library, "Ghoul")
	await shot("ghoul_library")
	g.hud.library.close()
	g.waves.wave = 8
	g.hud.open_stats("summary")
	await _frames(10)
	await shot("ghoul_stats_summary")
	g.hud.stats_screen.close()
	g.queue_free()
	await _frames(3)


## Scrolls the library's list to the entry named `name` (or says it isn't there).
func _scroll_to(lib: Library, name: String) -> void:
	for c in lib.list.get_children():
		if c is LibraryEntry and (c as LibraryEntry).entry_name == name:
			await _frames(3)
			lib.scroll.scroll_vertical = int((c as Control).position.y)
			await _frames(3)
			return
	print("library: no entry %s (shown: %s)" % [name, ", ".join(lib.shown_names())])


## Waits `seconds` of game time (the frame delta already counts the time scale).
func _game_wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


func _undead_spiders() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.events.shown_level = EventLog.Level.DEBUG
	var v := g.player_village
	var h := g.hero  # (out of the way: he'd fight everything)
	h.process_mode = Node.PROCESS_MODE_DISABLED
	h.remove_from_group(Groups.MELEE_DEFENDERS)
	h.visible = false
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	var gate: Vector2i = v.gates[0]
	var path: Array[Vector2i] = [gate]
	var seen := {gate: true}
	for i in 12:
		for n in MapData.neighbors4(path.back()):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				path.append(n)
				break
	var far := path[mini(10, path.size() - 1)]
	var spawn := func(kind: String, at: Vector2, hp_scale: float) -> Enemy:
		g.waves._spawn({"kind": kind, "spawn": g.map.land_spawns()[0], "hp_scale": hp_scale, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(at)
		var route := g.world.pathing.enemy_route(Vector2i(at.round()), RandomNumberGenerator.new(), -1)
		var pts := PackedVector2Array([at])
		for t in route:
			pts.append(Vector2(t))
		e.follow(pts)
		return e
	var count := func(kind: String) -> Array[Enemy]:
		var out: Array[Enemy] = []
		for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
			if (node as Enemy).kind == kind:
				out.append(node)
		return out
	# An acolyte on a watchtower by the road, nearer the village.
	g.unlocks["acolyte"] = true
	g.economy.add("gold", 500)
	g.economy.add("materials", 500)
	var tw := g.construction.place("watchtower", _free_spot_in(g, "watchtower", path[mini(5, path.size() - 1)] + Vector2i(1, 1)))
	tw.progress = tw.build_time
	g.construction.complete(tw)
	var aco := g.army.recruit("acolyte")
	g.army.station(aco, tw)
	# A spider mother killed on the road; a necromancer comes for her corpse.
	var m: Enemy = spawn.call("spider_mother", Vector2(far), 12.0)  # (tough: the acolyte shouldn't kill her before she drains away)
	m.speed = 0.0
	await _frames(5)
	m.take_damage(1e9, null)
	await _frames(20)
	var corpse: Corpse = null
	for c in g.corpses.corpses:
		if c.kind == SPIDER_MOTHER:
			corpse = c
	print("corpse: %s" % (corpse != null))
	var nec: Enemy = spawn.call("necromancer", Vector2(far) + Vector2(1.2, 0.4), 50.0)
	nec.speed = 0.3
	g.camera.focus(Iso.to_world(Vector2(far)))
	g.camera.zoom = Vector2(1.5, 1.5)
	await _game_wait(1.5)
	var nb := nec.behavior as NecromancerBehavior
	print("necromancer channels: %s" % (nb.corpse == corpse))
	await shot("undead_necromancer_channels")
	# The spell ends: she rises and lays a clutch at once.
	Engine.time_scale = 2.0
	var waited := 0.0
	while count.call("spider_mother").is_empty() and waited < 12.0:
		await _game_wait(0.1)
		waited += 0.1
	print("necromancer alive: %s" % (is_instance_valid(nec) and not nec.dead))
	var risen: Array[Enemy] = count.call("spider_mother")
	var mo: Enemy = risen[0] if not risen.is_empty() else null
	Engine.time_scale = 1.0
	await _frames(10)
	var eggs: Array[Enemy] = count.call("spider_egg")
	print("risen: %s raised=%s hp %.0f/%.0f, eggs %d undead %s, next clutch in %.1f s" % [mo != null, mo.is_raised() if mo else false, mo.hp if mo else 0.0, mo.max_hp if mo else 0.0, eggs.size(), eggs.all(func(e: Enemy) -> bool: return e.is_undead()), (mo.behavior as SpiderMotherBehavior)._lay if mo else -1.0])
	nec.vanish()
	if mo:
		mo.speed = 0.15
		mo.base_speed = 0.15
		g.camera.focus(Iso.to_world(mo.grid_pos))
	await _frames(10)
	await shot("undead_mother_rises_lays")
	# Undead eggs wobble, hatch; undead spiderlings walk to the village.
	await _game_wait((EnemyData.find(&"spider_egg") as EggData).hatch_time - 0.8)
	await shot("undead_eggs_wobble")
	await _game_wait(1.2)
	var lings: Array[Enemy] = count.call("spiderling")
	print("hatched: %d spiderlings, undead %s, drain %s" % [lings.size(), lings.all(func(e: Enemy) -> bool: return e.is_undead()), lings.any(func(e: Enemy) -> bool: return e.decay != null)])
	await shot("undead_spiderlings_hatch")
	# The acolyte's beams on undead spiderlings (x2 holy).
	g.camera.focus(Iso.tile_to_world(tw.tile))
	await _game_wait(3.0)
	await shot("undead_acolyte_beams")
	# Her second clutch, 15 s after rising.
	print("before the second clutch: mother %s, next clutch in %.1f s" % ["there" if is_instance_valid(mo) and not mo.dead else "gone", (mo.behavior as SpiderMotherBehavior)._lay if is_instance_valid(mo) else -1.0])
	if is_instance_valid(mo) and not mo.dead:
		g.camera.focus(Iso.to_world(mo.grid_pos))
		await _game_wait(maxf((mo.behavior as SpiderMotherBehavior)._lay + 0.3, 0.0))
		var alive := is_instance_valid(mo) and not mo.dead
		print("second clutch: eggs %d, mother %s" % [count.call("spider_egg").size(), "hp %.0f/%.0f" % [mo.hp, mo.max_hp] if alive else "gone"])
		await shot("undead_second_clutch")
	# She drains away: she crumbles to dust (no corpse, no gold).
	var corpses0 := g.corpses.corpses.size()
	await _game_wait(8.0)
	print("mother gone: %s, corpses %d -> %d" % [not is_instance_valid(mo) or mo.dead, corpses0, g.corpses.corpses.size()])
	await shot("undead_mother_crumbled")
	for e in g.events.entries:
		if "spider mother" in str(e["text"]) or "necromancer" in str(e["text"]):
			print("log: %s" % e["text"])
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		(node as Enemy).vanish()
	g.hud.open_library("enemies")
	await _frames(10)
	var lib: Library = g.hud.library
	await _scroll_to(lib, "Spider mother")
	await _frames(10)
	await shot("undead_library_spider_mother")
	lib.close()
	g.queue_free()
	await _frames(3)


# --- the wrathwood (docs/enemies-design.md §10.10) --------------------------------------------

func _wrathwood() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.waves.wave = 8
	var v := g.player_village
	var f: Forester = null
	for c in v.population.civilians:
		if c is Forester:
			f = c
	if f == null or not is_instance_valid(f.camp):
		print("wrathwood: no forester with a camp")
		g.queue_free()
		return
	var found := g.world.find_tree(f.camp.tile, 10.0, f)
	var t: Vector2i = found["tree"]
	f._release_tree()
	f.tree = t
	g.world.claim_tree(t, f)
	f.visible = true
	f.set_grid_pos(Vector2(found["stand"]))
	f._set_home(false)
	f.state = Forester.State.CHOPPING
	f._timer = 4.0
	g.wrathwoods.always = true
	g.camera.focus(Iso.tile_to_world(t))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(20)
	await shot("wrathwood_waking")
	var e := g.wrathwoods.of_village(v)
	if e == null:
		print("wrathwood: it didn't wake")
		g.queue_free()
		return
	var b := e.behavior as WrathwoodBehavior
	await _game_wait((e.data() as WrathwoodData).wake_time + 1.5)
	await shot("wrathwood_chasing")
	# Its roots hold the hero.
	var h := g.hero
	h.set_grid_pos(e.grid_pos + Vector2(0.9, 0.4))
	b._grip = 0.0
	await _frames(14)
	g.camera.focus(Iso.to_world(e.grid_pos))
	await _frames(4)
	await shot("wrathwood_grip_cast")
	await _game_wait(0.8)
	await shot("wrathwood_roots_hold")
	h.set_grid_pos(Vector2(v.center))
	# Smashing the camp.
	var camp := b.camp
	Engine.time_scale = 4.0
	var waited := 0.0
	while is_instance_valid(camp) and not camp.devastated and waited < 90.0:
		await _game_wait(0.5)
		waited += 0.5
	Engine.time_scale = 1.0
	g.camera.focus(Iso.tile_to_world(camp.tile))
	await _frames(10)
	await shot("wrathwood_camp_smashed")
	# Its log.
	e.take_damage(1e9, h)
	await _frames(20)
	await shot("wrathwood_log")
	g.hud.open_library("damage")
	await _frames(10)
	await shot("wrathwood_library_damage")
	g.hud.library.close()
	g.queue_free()
	await _frames(3)


## Vultures (docs/enemies-design.md §10.11): a pack flying in to the corpses by
## the road, landing and eating, one grown on its meals beside a hungry one,
## then searching once the corpses are gone. Prints what it sees.
func _vultures() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	var road: Vector2i = v.gates[0]
	var seen := {road: true}
	for i in 10:
		for n in MapData.neighbors4(road):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				road = n
				break
	var meal := g.corpses.spawn("goblin", 1, Vector2(road))
	g.corpses.spawn("orc", 1, Vector2(road) + Vector2(0.8, 0.5))
	g.corpses.spawn("skeleton", 1, Vector2(road) + Vector2(-0.6, 0.7))
	var pack := VulturePack.new(g, EnemyData.find(&"vulture") as VultureData, meal)
	var birds: Array[Enemy] = []
	var from := Vector2(road) + Vector2(-5.0, -4.0)
	for i in 3:
		g.waves._spawn({"kind": "vulture", "spawn": Vector2i(from.round()), "hp_scale": 1.0, "village": v, "pack": pack})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(from + Vector2(0.5 * i, -0.4 * i))
		birds.append(e)
	await _frames(40)
	g.camera.focus(Iso.to_world((birds[0].grid_pos + Vector2(road)) / 2.0))
	g.camera.zoom = Vector2(1.5, 1.5)
	await _frames(5)
	print("flying: %s" % str(birds.map(func(e: Enemy) -> String: return "%s at %s flies %s" % [e.label(), str(e.grid_pos.snapped(Vector2(0.1, 0.1))), e.flies()])))
	await shot("vultures_flying")
	Engine.time_scale = 3.0
	for i in 600:
		await get_tree().process_frame
		if birds.all(func(e: Enemy) -> bool: return e.flight != null and e.flight.is_landed()):
			break
	Engine.time_scale = 1.0
	g.camera.focus(Iso.tile_to_world(road))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(10)
	print("eating: %s" % str(birds.map(func(e: Enemy) -> String: return "%s landed %s on %s" % [e.label(), e.flight != null and e.flight.is_landed(), str(e.grid_pos.snapped(Vector2(0.1, 0.1)))])))
	await shot("vultures_eating")
	# One fed four times (twice as strong, drawn bigger) next to a hungry one.
	var vb := birds[0].behavior as VultureBehavior
	for i in 4:
		vb.finish_meal(birds[0], 0.9)
	await _frames(10)
	print("grown: %s %d meals, %.0f / %.0f HP, power %.2f; %s %d meals, %.0f HP" % [birds[0].label(), vb.meals, birds[0].hp, birds[0].max_hp, birds[0].power, birds[1].label(), (birds[1].behavior as VultureBehavior).meals, birds[1].max_hp])
	await shot("vultures_grown")
	# The corpses gone: they take off and search, spreading out.
	for c in g.corpses.corpses.duplicate():
		g.corpses.remove(c)
	await _game_wait(3.0)
	g.camera.zoom = Vector2(1.2, 1.2)
	await _frames(10)
	print("searching: mode %d, %s" % [pack.mode, str(birds.map(func(e: Enemy) -> String: return "%s flies %s" % [e.label(), e.flies()]))])
	await shot("vultures_searching")
	for e in birds:
		if is_instance_valid(e) and not e.dead:
			e.vanish()
	g.queue_free()
	await _frames(3)


## Wolves and riders (docs/enemies-design.md §10.12). Prints what it sees.
func _riders() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	g.hero.process_mode = Node.PROCESS_MODE_DISABLED
	g.hero.remove_from_group(Groups.MELEE_DEFENDERS)
	var road: Array[Vector2i] = [v.gates[0]]
	var seen := {v.gates[0]: true}
	for i in 24:
		for n in MapData.neighbors4(road.back()):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				road.append(n)
				break
	var spawn := func(kind: String, at: Vector2, walk: bool, extra := {}) -> Enemy:
		var sp := {"kind": kind, "spawn": g.map.land_spawns()[0], "hp_scale": 1.0, "village": v}
		sp.merge(extra)
		g.waves._spawn(sp)
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_grid_pos(at)
		if walk:
			var route := g.world.pathing.enemy_route(g.world.pathing.nearest_road(Vector2i(at.round())), RandomNumberGenerator.new(), -1)
			var pts := PackedVector2Array([at])
			for t in route:
				pts.append(Vector2(t))
			e.follow(pts)
		else:
			e.speed = 0.0
			e.base_speed = 0.0
			e.follow(PackedVector2Array([at, at + Vector2(0.001, 0.0)]))
		return e
	var far := Vector2(road[mini(20, road.size() - 1)])
	# A wolf pack on the road.
	var pack: Array[Enemy] = []
	for i in 3:
		pack.append(spawn.call("wolf", far + Vector2(0.4 * i, -0.3 * i), true))
	await _game_wait(2.0)
	g.camera.focus(Iso.to_world(pack[1].grid_pos))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(6)
	print("wolves: %s" % str(pack.map(func(e: Enemy) -> String: return "%s at %s" % [e.label(), str(e.grid_pos.snapped(Vector2(0.1, 0.1)))])))
	await shot("riders_wolf_pack")
	for e in pack:
		e.vanish()
	# A goblin raider charging a villager out in the open.
	var vic: Civilian = null
	for c in v.population.civilians:
		if c is Forester or c is Builder or c is Farmer:
			vic = c
	vic.set_process(false)
	vic.at_home = false
	vic.visible = true
	var mid := Vector2(road[mini(9, road.size() - 1)])
	var off := mid + Vector2(1.5, 1.5)
	vic.set_grid_pos(Vector2(g.world.pathing.nearest_walkable(Vector2i(off.round()))))
	var r: Enemy = spawn.call("goblin_raider", Vector2(road[mini(16, road.size() - 1)]), true)
	var rb := r.behavior as MountedBehavior
	for i in 900:
		await get_tree().process_frame
		if r.mount != null and r.mount.charge_ready and rb.state == MountedBehavior.State.HUNT and r.grid_pos.distance_to(vic.grid_pos) < 2.2:
			break
	g.camera.focus(Iso.to_world((r.grid_pos + vic.grid_pos) / 2.0))
	await _frames(2)
	print("raider: %s, state %d, charge %s, %.1f tiles from %s" % [r.label(), rb.state, r.mount != null and r.mount.charge_ready, r.grid_pos.distance_to(vic.grid_pos), vic.label()])
	await shot("riders_raider_charge")
	vic.at_home = true
	vic.set_process(true)
	# Round the village.
	for i in 1800:
		await get_tree().process_frame
		if rb.state == MountedBehavior.State.CIRCLE and r.path_index > 1:
			break
	g.camera.focus(Iso.to_world(Vector2(v.center)))
	g.camera.zoom = Vector2(0.9, 0.9)
	await _frames(6)
	print("circling: state %d at %s" % [rb.state, str(r.grid_pos.snapped(Vector2(0.1, 0.1)))])
	await shot("riders_raider_circling")
	# Unhorsed: the goblin by its wolf's corpse.
	r.speed = 0.0
	r.take_damage(1e9, null, Damage.Category.PROJECTILE)
	r.speed = 0.0
	r.base_speed = 0.0
	r.follow(PackedVector2Array([r.grid_pos]))
	g.camera.focus(Iso.to_world(r.grid_pos))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(20)
	print("unhorsed: %s (%s), corpses %s" % [r.label(), r.kind, str(g.corpses.corpses.map(func(c: Corpse) -> String: return c.kind))])
	await shot("riders_unhorsed")
	r.vanish()
	# Legion cavalry riding with its footmen.
	var col: Array[Enemy] = []
	for i in 4:
		col.append(spawn.call("legion_footman", far + Vector2(0.3 * i, 0.2 * i), true))
	for i in 2:
		col.append(spawn.call("legion_cavalry", far + Vector2(1.5 + 0.5 * i, -0.8), true))
	await _game_wait(4.0)
	g.camera.focus(Iso.to_world((col[1].grid_pos + col[4].grid_pos) / 2.0))
	await _frames(6)
	print("column: %s" % str(col.map(func(e: Enemy) -> String: return "%s state %s" % [e.label(), str((e.behavior as MountedBehavior).state) if e.behavior is MountedBehavior else "-"])))
	await shot("riders_cavalry_escort")
	for e in col:
		e.vanish()
	# The mounted captains and commanders, side by side; Torben's horse hurt.
	var line: Array[Enemy] = []
	var who := [["legion_captain", {"name": "Lysa", "art": "legion_captain_lysa"}], ["legion_captain", {"name": "Torben"}], ["legion_marshal", {"name": "Halvard"}], ["legion_king", {"name": "Rhodri"}]]
	for i in who.size():
		var extra: Dictionary = who[i][1].duplicate()
		extra["mount"] = "horse"
		extra["mount_hp"] = 100.0
		line.append(spawn.call(who[i][0], mid + Vector2(1.2 * i - 1.8, -1.2 * i + 1.8), false, extra))
		line.back().set_process(false)  # (they stand still for the picture)
	line[1].take_damage(40.0, null, Damage.Category.PROJECTILE)
	g.camera.focus(Iso.to_world(mid) + Vector2(80, 0))
	g.camera.zoom = Vector2(1.3, 1.3)
	await _frames(20)
	print("mounted: %s" % str(line.map(func(e: Enemy) -> String: return "%s %s horse %.0f" % [e.label(), e.look.unit_art(), e.mount_hp()])))
	await shot("riders_mounted_captains")
	# Rhodri's horse falls: on foot by its corpse.
	var king := line[3]
	king.take_damage(1e9, null, Damage.Category.PROJECTILE)
	king.speed = 0.0
	king.base_speed = 0.0
	for e in line.slice(0, 3):
		e.vanish()
	g.camera.focus(Iso.to_world(king.grid_pos))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(20)
	print("Rhodri: %s, mount '%s'" % [king.look.unit_art(), king.mount.animal if king.mount != null else &""])
	await shot("riders_rhodri_on_foot")
	king.vanish()
	# An undead horse bolting away.
	var horse: Corpse = null
	for c in g.corpses.corpses:
		if c.kind == HORSE:
			horse = c
	var nec: Enemy = spawn.call("necromancer", horse.grid_pos + Vector2(1.0, -1.0), false)
	var uh := g.waves.raise_corpse(horse, nec)
	var wolf_c: Corpse = null
	for c in g.corpses.corpses:
		if c.kind == WOLF:
			wolf_c = c
	var uw: Enemy = null
	if wolf_c:
		wolf_c.grid_pos = uh.grid_pos + Vector2(1.2, 0.8)
		wolf_c.position = Iso.to_world(wolf_c.grid_pos)
		uw = g.waves.raise_corpse(wolf_c, nec)
		uw.speed = 0.0
		uw.base_speed = 0.0
		uw.follow(PackedVector2Array([uw.grid_pos, uw.grid_pos + Vector2(0.001, 0.0)]))
	await _game_wait(1.2)
	g.camera.focus(Iso.to_world(uh.grid_pos))
	await _frames(4)
	print("undead horse: %s raised %s at %s; undead wolf: %s" % [uh.label(), uh.is_raised(), str(uh.grid_pos.snapped(Vector2(0.1, 0.1))), uw.label() + (" raised, unholy %s" % uw.is_unholy()) if uw else "none"])
	await shot("riders_undead_horse_and_wolf")
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		(node as Enemy).vanish()
	# The library: the raider and the halberdier.
	for pair in [["enemies", "Goblin Raider"], ["units", "Halberdier"]]:
		g.hud.open_library(pair[0])
		await _frames(10)
		var lib := g.hud.library
		await _scroll_to(lib, str(pair[1]))
		await _frames(6)
		await shot("riders_library_" + str(pair[1]).to_lower().replace(" ", "_"))
		lib.close()
		await _frames(3)
	g.queue_free()
	await _frames(3)


## A Death Priest's ray (docs/acolyte-design.md §8), the HUD hidden: from a wall
## tower over the land outside, step by step, with the unholy around the target
## (hurt, they heal from the late steps on), one too far off to be fed and a
## goblin, then on a sortie.
func _death_priest() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	g.hud.visible = false
	var v := g.player_village
	v.hero.set_grid_pos(Vector2(v.center))
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	await _frames(5)
	# The wall tower lowest on the screen: nothing stands in front of its foes.
	var tower: Tower = null
	for t in g.world.towers():
		if not (t is TownHall) and (tower == null or t.position.y > tower.position.y):
			tower = t
	var u := MilitaryUnit.new(&"death_priest")
	u.village = v
	u.level = Config.MAX_UNIT_LEVEL - 1
	u.state = MilitaryUnit.State.STATIONED
	u.post = tower
	var out := (Vector2(tower.tile) - Vector2(v.center)).normalized()
	var side := Vector2(-out.y, out.x)
	var at := tower.act_center() + out * 2.8 - side * 1.2
	# A clearing: no tree hides them.
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var t := Vector2i(at.round()) + Vector2i(dx, dy)
			if g.world.is_tree(t):
				g.world.remove_tree(t)
	var foes := _ray_group(g, at, out, side)
	tower.set_slot(0, u)
	g.camera.focus(Iso.to_world(tower.act_center() + out * 1.0))
	g.camera.zoom = Vector2(1.7, 1.7)
	var ray := u.behavior as DeathRayBehavior
	for step: int in [1, 7, 12, 13, 17, 20]:
		for i in 6000:
			if ray.step(u) >= step:
				break
			await get_tree().process_frame
		await _frames(20)
		print("step %d: %.0f damage/s, hp %s" % [ray.step(u), ray.dps(u), str(foes.map(func(e: Enemy) -> String: return "%s %.0f/%.0f" % [e.kind, e.hp, e.max_hp]))])
		await shot("death_priest_step_%02d" % step)
	g.camera.focus(Iso.to_world(at))
	g.camera.zoom = Vector2(2.6, 2.6)
	await _game_wait(0.5)
	await shot("death_priest_tithe_close")
	tower.set_slot(0, null)
	for e in foes:
		e.queue_free()
	await _frames(5)
	# On a sortie: he stands in front of them.
	foes = _ray_group(g, at, out, side)
	var body := Soldier.new()
	body.setup(g, u, Vector2i(at.round()))
	g.world.objects.add_child(body)
	body.set_grid_pos(at - side * 2.0 - out * 0.4)
	body.set_process(false)
	# His cooldown.
	await _game_wait(2.0)
	for i in 900:
		u.behavior.tick(body, u, 1.0 / 30.0)
		if i % 60 == 0:
			await get_tree().process_frame
		if ray.step(u) >= 18:
			break
	await _frames(5)
	await shot("death_priest_sortie")


## An orc at `at`, unholy around it (all hurt), a goblin beside it and a
## skeleton beyond the tithe's reach; none of them moves.
func _ray_group(g: Game, at: Vector2, out: Vector2, side: Vector2) -> Array[Enemy]:
	var foes: Array[Enemy] = []
	for p: Array in [["orc", Vector2.ZERO], ["skeleton", side * 1.3], ["ghoul", out * 1.5], ["vampire", side * -1.1 + out * 1.0], ["goblin", side * 1.4 + out * 1.2], ["skeleton", side * 3.0 + out * 1.2]]:
		g.waves._spawn({"kind": p[0], "spawn": g.map.land_spawns()[0], "hp_scale": 1.0, "village": g.player_village})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		e.set_process(false)
		e.set_grid_pos(at + p[1])
		e.visible = true
		e.max_hp = 20000.0 if p[0] == "orc" else 500.0
		e.hp = e.max_hp * (1.0 if p[0] == "orc" else 0.15)
		e.queue_redraw()
		foes.append(e)
	return foes


## A ghost (docs/enemies-design.md §10.13). Prints what it sees.
func _ghosts() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.disable_fog = true
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	var v := g.player_village
	for t in g.world.towers():
		if t.garrison:
			g.army.unstation(t.garrison)
	var road: Vector2i = v.gates[0]
	var seen := {road: true}
	for i in 9:
		for n in MapData.neighbors4(road):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				seen[n] = true
				road = n
				break
	var prey: Civilian = g.population.civilians.filter(func(c: Civilian) -> bool: return c is Forester)[0]
	prey.at_home = false
	prey.visible = true
	prey.set_grid_pos(Vector2(road))
	prey.set_process(false)
	# A real spawn: faded, on its road, hunting the forester.
	g.waves._spawn({"kind": "ghost", "spawn": g.map.land_spawns()[0], "hp_scale": 1.0, "village": v})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	var gb := e.behavior as GhostBehavior
	gb.target = prey
	e.set_grid_pos(Vector2(road) + Vector2(-6.0, -3.0))
	gb._picked = true
	gb.mode = GhostBehavior.Mode.SEARCH
	await _frames(40)
	g.camera.focus(Iso.to_world((e.grid_pos + Vector2(road)) / 2.0))
	g.camera.zoom = Vector2(1.6, 1.6)
	await _frames(5)
	print("faded far: faded %s alpha %.2f dist %.1f scares %s" % [(e.behavior as GhostBehavior).faded, e.modulate.a, e.grid_pos.distance_to(prey.grid_pos), e.scary()])
	await shot("ghost_faded")
	# Lit by a light stone.
	var spot := Vector2i((e.grid_pos + Vector2(2, 1)).round())
	var stone := g.construction.place("lightstone", spot)
	if stone != null:
		g.construction.complete(stone)
	await _game_wait(1.0)
	print("lit: faded %s alpha %.2f" % [(e.behavior as GhostBehavior).faded, e.modulate.a])
	await shot("ghost_lit")
	if stone != null:
		stone.devastated = true
		await _game_wait(1.0)
	# It closes in: solid, the villager runs.
	prey.set_process(true)
	Engine.time_scale = 2.0
	for i in 900:
		await get_tree().process_frame
		if not (e.behavior as GhostBehavior).faded and e.grid_pos.distance_to(prey.grid_pos) < 2.0:
			break
	Engine.time_scale = 1.0
	g.camera.focus(Iso.to_world(prey.grid_pos))
	await _frames(10)
	print("hunting: faded %s alpha %.2f dist %.1f prey evading %s hp %.0f/%.0f" % [(e.behavior as GhostBehavior).faded, e.modulate.a, e.grid_pos.distance_to(prey.grid_pos), prey.evading, prey.hp, prey.max_hp()])
	await shot("ghost_hunting")
	await _game_wait(2.0)
	g.camera.focus(Iso.to_world((e.grid_pos + prey.grid_pos) / 2.0))
	await _frames(5)
	print("chase: faded %s dist %.1f prey hp %.0f evading %s at home %s" % [(e.behavior as GhostBehavior).faded, e.grid_pos.distance_to(prey.grid_pos), prey.hp, prey.evading, prey.at_home])
	await shot("ghost_chase")
	# The forester reaches home: the ghost lurks, strolling about.
	Engine.time_scale = 2.0
	for i in 900:
		await get_tree().process_frame
		if gb.mode == GhostBehavior.Mode.LURK:
			break
	Engine.time_scale = 1.0
	print("lurk: mode %d retreats %d faded %s prey at home %s" % [gb.mode, gb.retreats, (e.behavior as GhostBehavior).faded, prey.at_home])
	g.camera.focus(Iso.to_world(e.grid_pos))
	var path := PackedStringArray()
	for k in 6:
		await _game_wait(1.5)
		path.append("%s (%s)" % [str(e.grid_pos.snapped(Vector2(0.1, 0.1))), "faded" if (e.behavior as GhostBehavior).faded else "solid"])
	print("lurk path: %s" % ", ".join(path))
	await shot("ghost_lurk")
	# Its victim retired: it roams faded, then vanishes.
	g.population.retire(prey)
	await _game_wait(1.0)
	print("roaming: mode %d faded %s alpha %.2f" % [gb.mode, (e.behavior as GhostBehavior).faded, e.modulate.a])
	await shot("ghost_roaming")
	for i in 400:
		await get_tree().process_frame
		if not is_instance_valid(e) or e.dead:
			break
	print("gone: %s" % str(not is_instance_valid(e) or e.dead))
	g.queue_free()
	await _frames(3)


# --- store pictures (--only=store) ----------------------------------------------------

const STORE_SIZE := Vector2i(2400, 1080)


func _store() -> void:
	await _size(STORE_SIZE)
	await _store_title()
	await _store_rebuild()
	await _store_battle()
	await _store_editor()
	await _store_calm()
	await _landscape()


func _store_title() -> void:
	var t: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await _frames(90)
	await shot("store_title")
	t.queue_free()
	await _frames(3)


## A game with the waves held and the map seen, for staging.
func _store_game(map_seed: int) -> Game:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = map_seed
	add_child(g)
	await _frames(60)
	g.waves.countdown = 74.0  # (held there: a believable clock on the bar)
	g.waves.hold = true
	g.fog.reveal_all()
	for k in Game.locked_kinds():
		g.unlocks[k] = true
	g.economy.add("gold", 50000)
	g.economy.add("materials", 5000)
	return g


## Before a picture: believable stock on the bar, the dock folded or open.
func _store_tidy(g: Game, gold: float, materials: float, dock: bool) -> void:
	g.economy.set_amounts({"gold": gold, "materials": materials})
	g.hud.set_dock_open(dock)
	await _frames(5)


## Runs the game fast for `frames` frames, or until `done` returns true.
func _store_fast(frames: int, speed: float, done: Callable = Callable()) -> void:
	Engine.time_scale = speed
	for i in frames:
		await get_tree().process_frame
		if done.is_valid() and done.call():
			break
	Engine.time_scale = 1.0


## The road from a gate outwards, `steps` tiles of it.
func _store_road_out(g: Game, gate: Vector2i, steps: int) -> Array[Vector2i]:
	var road: Array[Vector2i] = []
	var at := gate
	var seen := {at: true}
	for i in steps:
		var next := at
		for n in MapData.neighbors4(at):
			if g.map.road_at(n) and not seen.has(n) and not g.map.in_village(n):
				next = n
				break
		if next == at:
			break
		seen[next] = true
		road.append(next)
		at = next
	return road


## A hurt village: a wall broken, two huts burnt, a builder rebuilding one,
## corpses lying about.
func _store_rebuild() -> void:
	var g := await _store_game(4242)
	var v := g.player_village
	var huts: Array[Building] = v.huts()
	huts.sort_custom(func(a: Building, b: Building) -> bool: return (a.tile - v.center).length_squared() < (b.tile - v.center).length_squared())
	var burnt: Array[Hut] = []
	for b in huts:
		if burnt.size() < 2 and not (b as Hut).ruined:
			burnt.append(b as Hut)
	for h in burnt:
		h.destroy("goblin")
	var walls: Array[Building] = []
	walls.assign(v.buildings().filter(func(b: Building) -> bool: return b.kind == WALL))
	walls.sort_custom(func(a: Building, b: Building) -> bool: return (a.tile - burnt[0].tile).length_squared() < (b.tile - burnt[0].tile).length_squared())
	var broken: Building = walls[0]
	broken.take_damage(1e6)
	(walls[1] as Building).take_damage(broken.max_hp() * 0.5)
	g.command("rebuild_hut", {"building": burnt[0].nid})
	await _store_fast(1500, 6.0, func() -> bool: return burnt[0].progress > 0.25 * burnt[0].build_time)
	var kinds: Array[String] = ["goblin", "orc", "goblin", "wolf", "goblin"]
	for i in kinds.size():
		var off := Vector2(randf_range(-1.6, 1.6), randf_range(-1.6, 1.6))
		var out_dir := Vector2(broken.tile - v.center).normalized()
		g.corpses.spawn(kinds[i], 1, Vector2(broken.tile) + out_dir * (1.6 + 0.5 * i) + off * 0.5)
	await _store_tidy(g, 340, 85, false)
	g.camera.focus((Iso.tile_to_world(burnt[0].tile) + Iso.tile_to_world(broken.tile) * 2.0) / 3.0)
	g.camera.zoom = Vector2(1.4, 1.4)
	await _frames(15)
	await shot("store_rebuild")
	g.queue_free()
	await _frames(3)


## A unit of `kind`: recruited as its base kind and upgraded until it can
## branch into `kind` (or as far as it goes when it can't).
func _store_unit(g: Game, base: String, kind: String) -> MilitaryUnit:
	var u := g.army.recruit(base)
	for i in 6:
		if kind != base and g.army.upgrade_error(u, kind) == "":
			g.army.upgrade(u, kind)
			break
		if not g.army.upgrade(u):
			break
	return u


## A massive battle at a gate: every tower manned, two barracks of melee units
## out on the road, every sort of monster coming in at all kinds of health,
## walls and defenders hurt, and the hero fighting spiderlings with their
## mother behind them.
func _store_battle() -> void:
	var g := await _store_game(777)
	var v := g.player_village
	var gate: Vector2i = v.gates[0]
	var road: Array[Vector2i] = []
	for gt in v.gates:
		var r := _store_road_out(g, gt, 16)
		if r.size() > road.size():
			road = r
			gate = gt
	if road.size() < 10:
		printerr("store battle: no road out of the village")
		g.queue_free()
		await _frames(3)
		return
	var posts: Array[MilitaryPost] = []
	for b in v.buildings():
		if b is Tower and b.barrier != null:
			posts.append(b as MilitaryPost)
	for i: int in [3, 7]:
		var t := g.construction.place("watchtower", _free_spot_in(g, "watchtower", road[i] + Vector2i(2, 1)))
		t.progress = t.build_time
		g.construction.complete(t)
		posts.append(t as MilitaryPost)
	var ranged := [["archer", "crossbowman"], ["apprentice", "fire_mage"], ["archer", "swiftbowman"], ["apprentice", "ice_mage"]]
	for i in posts.size():
		var pick: Array = ranged[i % ranged.size()]
		g.army.station(_store_unit(g, pick[0], pick[1]), posts[i])
	var melee: Array[String] = ["warrior", "halberdier", "berserker", "shield_bearer"]
	var fighters: Array[MilitaryUnit] = []
	var spots: Array[Vector2i] = [gate + Vector2i((Vector2(v.center - gate) / 3.0).round()), road[1] + Vector2i(-2, 0)]
	for near in spots:
		var bar := g.construction.place("barracks", _free_spot_in(g, "barracks", near)) as Barracks
		bar.finish()
		for k in 2:
			bar.upgrading = true
			bar.finish_upgrade()
		for i in bar.capacity():
			var u := _store_unit(g, "shield_bearer", melee[(i + fighters.size()) % melee.size()])
			g.army.station(u, bar)
			fighters.append(u)
	var hero := v.hero
	hero.set_mode(Hero.Mode.REST)  # (home until his scene: the vanguard would strike him down)
	await _store_fast(1200, 8.0, func() -> bool: return posts.all(func(p: MilitaryPost) -> bool: return p.garrison != null))
	v.events.entries.clear()  # (the setup's "trained as" lines)
	v.events.changed.emit()
	# The vanguard, to draw the melee units out onto the road.
	var spawn := func(kind: String, at: Vector2i, strength: int) -> Enemy:
		var e := g.waves.spawn_at(kind, at, v, strength)
		e.set_grid_pos(Vector2(at) + Vector2(randf_range(-0.45, 0.45), randf_range(-0.45, 0.45)))
		return e
	for i in 6:
		spawn.call(["goblin", "orc", "skeleton"][i % 3], road[2 + i % 3], 3)
	await _store_fast(160, 2.0)
	# The main host, all along the road.
	var host: Array[String] = ["goblin", "orc", "goblin_raider", "skeleton", "goblin", "witch", "orc", "vampire",
		"gargoyle", "goblin", "necromancer", "wolf", "siren", "orc", "goblin_raider", "skeleton", "vampire",
		"goblin", "wolf", "orc", "skeleton", "goblin", "gargoyle", "goblin", "vampire", "orc"]
	var foes: Array[Enemy] = []
	for i in host.size():
		foes.append(spawn.call(host[i], road[mini(2 + floori(i / 3.0), road.size() - 1)], 4))
	# The hero beside the road, at grips with spiderlings; their mother behind.
	var lair := road[mini(10, road.size() - 1)]
	for d: Vector2i in [Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2)]:
		var ok := true
		for t: Vector2i in [lair + d, lair + d + d / 2, lair + d * 3 / 2]:
			ok = ok and g.map.is_passable(t) and not g.map.road_at(t)
		if ok:
			lair = lair + d
			break
	var mother: Enemy = spawn.call("spider_mother", lair + Vector2i(1, 1), 3)
	mother.speed = 0.0
	for i in 5:
		foes.append(spawn.call("spiderling", lair + Vector2i(i % 3 - 1, -1 + floori(i / 3.0)), 2))
	hero.set_mode(Hero.Mode.PROTECT)
	hero.hp = hero.max_hp()
	hero.set_grid_pos(Vector2(lair) + Vector2(-0.8, -0.8))
	await _store_fast(50, 1.0)
	# Everyone at a different point of the fight.
	for e in foes:
		if is_instance_valid(e) and not e.dead:
			e.hp = e.max_hp * randf_range(0.25, 1.0)
	for k in fighters.size():
		if k % 3 != 2:
			fighters[k].hp = fighters[k].max_hp() * randf_range(0.35, 0.8)
	hero.hp = hero.max_hp() * 0.65
	var walls: Array[Building] = []
	walls.assign(v.buildings().filter(func(b: Building) -> bool: return b.barrier != null))
	walls.sort_custom(func(x: Building, y: Building) -> bool: return (x.tile - gate).length_squared() < (y.tile - gate).length_squared())
	for k in mini(5, walls.size()):
		walls[k].take_damage(walls[k].max_hp() * [0.55, 0.3, 0.7, 0.2, 0.45][k])
	await _store_tidy(g, 1260, 140, false)
	g.camera.focus(Iso.tile_to_world(road[4]))
	g.camera.zoom = Vector2(1.05, 1.05)
	await _frames(8)
	await shot("store_battle")
	await _store_fast(40, 1.0)
	await shot("store_battle_later")
	g.camera.focus(Iso.tile_to_world(lair))
	g.camera.zoom = Vector2(1.4, 1.4)
	await _frames(5)
	await shot("store_battle_hero")
	g.queue_free()
	await _frames(3)


## A siren in a lake, standing still: as she spawned, after a dive and surfacing,
## and after a hit and another dive. Her sprite must sit at the same height each time.
func _siren_dive() -> void:
	var g: Game = null
	var lake := Vector2i.ZERO
	for s in [4242, 777, 1234, 31, 2026, 88, 5150, 909]:
		g = await _store_game(s)
		lake = _store_lake(g, 22)
		if g.map.is_deep(lake):
			break
		g.queue_free()
		await _frames(3)
		g = null
	if g == null:
		printerr("siren dive: no lake near a village")
		return
	var siren := g.waves.spawn_at("siren", lake, g.player_village, 1)
	siren.set_process(false)
	siren.speed = 0.0
	siren.set_grid_pos(Vector2(lake))
	# Not processing, so nobody decides the fog's say: she is in plain view.
	siren.visible = true
	g.camera.focus(siren.position)
	g.camera.zoom = Vector2(3.0, 3.0)
	await _frames(10)
	print("siren offset at spawn %s" % str(siren.sprite.offset))
	await shot("siren_dive_spawned")
	for dive in 2:
		siren.water.dive_down()
		siren.water.tick_dive(Config.AQUA_DIVE_TIME + 0.1)
		await _frames(3)
		siren.water.surface()
		siren.water.tick_dive(Config.AQUA_SURFACE_TIME + 0.1)
		await _frames(10)
		print("siren offset after dive %d: %s (state %d)" % [dive + 1, str(siren.sprite.offset), siren.water.state])
		await shot("siren_dive_surfaced_%d" % (dive + 1))
		siren.take_damage(1.0, null)
	g.queue_free()
	await _frames(3)


func _store_editor() -> void:
	_sample_map()
	var ed: MapEditor = load("res://scenes/map_editor.tscn").instantiate()
	add_child(ed)
	await _frames(10)
	var r := MapLibrary.load_file(MapLibrary.user_dir().path_join("shot-map.json"))
	ed.set_map(r["map"], MapLibrary.user_dir().path_join("shot-map.json"), false)
	ed.camera.zoom = Vector2(0.55, 0.55)
	ed.view_tile(ed.map.villages[0]["center"])
	ed.ui.set_tool("terrain")
	await _frames(10)
	await shot("store_editor")
	ed.toggle_view()
	ed.camera.zoom = Vector2(0.35, 0.35)
	await _frames(10)
	await shot("store_editor_plan")
	ed.queue_free()
	await _frames(3)


## Where the nearest lake (deep water) is from the village centre, or the
## centre itself when there is none within `radius`.
func _store_lake(g: Game, radius: int) -> Vector2i:
	var c := g.player_village.center
	var best := c
	var best_d := INF
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var t := c + Vector2i(dx, dy)
			var d := Vector2(dx, dy).length()
			if d < best_d and g.map.is_deep(t):
				best = t
				best_d = d
	return best


## A calm village by a lake: fields worked, trees felled, no monsters.
func _store_calm() -> void:
	var g: Game = null
	var lake := Vector2i.ZERO
	for s in [4242, 777, 1234, 31, 2026, 88, 5150, 909]:
		g = await _store_game(s)
		lake = _store_lake(g, 22)
		var d := Vector2(lake - g.player_village.center).length()
		print("store calm: seed %d, lake %.1f tiles away" % [s, d])
		if d >= 8.0:
			break
		g.queue_free()
		await _frames(3)
		g = null
	if g == null:
		printerr("store calm: no village near a lake")
		return
	var v := g.player_village
	var between := v.center + Vector2i((Vector2(lake - v.center) * 0.66).round())
	for k in 2:
		var f := g.construction.place("farm", _free_spot_in(g, "farm", between + Vector2i(k * 3, -k * 2)))
		f.progress = f.build_time
		g.construction.complete(f)
	for villager in ["farmer", "farmer", "forester", "forester", "gatherer"]:
		v.population.spawn(villager)
	await _store_fast(900, 6.0)
	await _store_tidy(g, 410, 120, true)
	g.camera.focus(Iso.tile_to_world(v.center + (lake - v.center) / 2))
	g.camera.zoom = Vector2(1.1, 1.1)
	await _frames(15)
	await shot("store_calm")
	await _store_fast(300, 6.0)
	await _frames(10)
	await shot("store_calm_later")
	g.queue_free()
	await _frames(3)


# --- banner cloth (docs/village-design.md §12) ---------------------------------------------

## Every material in crimson (one village), then eight villages in their colours
## (each a material), levels 1 to 5 spread round each village's pieces, a
## barracks and a watchtower by each. Cloth pixels on screen are compared with
## the colour the cloth should wear; the counts are printed as "banners".
func _banners() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	_banner_village(g.player_village, "stone")
	for mat: String in PieceMaterialData.keys():
		_banner_village(g.player_village, mat)
		await _banner_shot(g, g.player_village, "banners_crimson_%s" % mat)
	g.queue_free()
	await _frames(3)
	g = load("res://scenes/main.tscn").instantiate()
	g.map_seed = 4242
	g.test_villages = Config.VILLAGE_COLORS.size()
	add_child(g)
	await _frames(30)
	g.fog.reveal_all()
	g.waves.countdown = 99999.0
	g.waves.hold = true
	for v in g.villages:
		_banner_village(v, PieceMaterialData.keys()[v.id % PieceMaterialData.keys().size()])
	for v in g.villages:  # (playing as each in turn: the others' villages lie in the fog)
		g.player_village = v
		g.fog.set_local(v.id)
		g.fog.reveal_all()
		g.world.refresh_props()
		g.hud.bind_village(v)
		g.world.refresh_village_labels()
		await _banner_shot(g, v, "banners_c%d_%s" % [v.id, v.buildings()[0].made_of])
	g.queue_free()
	await _frames(3)


## `v` in `mat`, a barracks and a watchtower added (once), every piece at a level
## from 1 to its top in turn round the village.
func _banner_village(v: Village, mat: String) -> void:
	if v.buildings().filter(func(b: Building) -> bool: return b.kind == BARRACKS).is_empty():
		for kind: StringName in [BARRACKS, WATCHTOWER]:
			var t := v.center + (Vector2i(6, -2) if kind == BARRACKS else Vector2i(5, 3))
			var b := v.construction.place(kind, _free_spot_for(v, kind, t))
			if b:
				b.progress = b.build_time
				v.construction.complete(b)
	var i := 0
	for b in v.buildings():
		if BuildingData.placed_by_map(b.kind):
			b.made_of = mat
		if b is StaticPiece or b is Tower or b is Barracks:
			# (walls, gates and towers up to 5, as with the Fortifications advancements)
			var top: int = b.max_level() if b is TownHall or b is Barracks else 5
			b.level = 1 + i % top
			b.hp = b.max_hp()
			i += 1
		b.refresh()


func _free_spot_for(v: Village, kind: String, near: Vector2i) -> Vector2i:
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := near + Vector2i(dx, dy)
				if v.construction.placement_error(kind, t) == "":
					return t
	return near


func _banner_shot(g: Game, v: Village, name: String) -> void:
	g.camera.focus(Iso.tile_to_world(v.center + Vector2i(2, 0)))
	g.camera.zoom = Vector2(0.9, 0.9)
	await _frames(8)
	await shot(name)
	var img := get_viewport().get_texture().get_image()
	var want := Color("8c1c2b") if v.banner_tint().a <= 0.0 else v.banner_tint()
	var sampled := 0
	var matched := 0
	var worst := ""
	for b in v.buildings():
		for s: Sprite2D in [b.sprite, b.get("_front")]:
			var p := _cloth_point(s)
			if p.x < 0.0:
				continue
			var got := img.get_pixelv(Vector2i(p))
			var d := absf(got.r - want.r) + absf(got.g - want.g) + absf(got.b - want.b)
			sampled += 1
			if d < 0.12:
				matched += 1
			elif worst == "":
				worst = "%s %s got %s" % [b.kind, s.texture.resource_path.get_file(), got.to_html(false)]
	print("banners %s: %d of %d cloth pixels match %s %s" % [name, matched, sampled, want.to_html(false), worst])


## A screen point well inside the main face of `s`' cloth, or (-1, -1): none
## (no cloth, flipped, off screen, or under the HUD's sidebar).
func _cloth_point(s: Sprite2D) -> Vector2:
	if s == null or not s.is_visible_in_tree() or s.texture == null or s.flip_h:
		return Vector2(-1, -1)
	var art := s.texture.resource_path.get_file().get_basename()
	if not Art.has_flag(art):
		return Vector2(-1, -1)
	var img := Art.tex(art + "_flag").get_image()
	if img.is_compressed():
		img.decompress()
	var sz := img.get_size()
	var vp := get_viewport().get_visible_rect().size
	for y in range(2, sz.y - 2, 2):
		for x in range(2, sz.x - 2, 2):
			var ok := true
			for d: Vector2i in [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]:
				var c := img.get_pixel(x + d.x, y + d.y)
				ok = ok and c.a > 0.99 and c.r > 0.97
			if not ok:
				continue
			var local := s.offset - Vector2(sz) / 2.0 + Vector2(x, y) + Vector2(0.5, 0.5)
			var p := s.get_global_transform_with_canvas() * local
			if p.x > 10.0 and p.y > 60.0 and p.x < vp.x * 0.7 and p.y < vp.y - 10.0:
				return p
	return Vector2(-1, -1)
