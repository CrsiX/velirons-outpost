class_name Game
extends Node2D
## Composition root: creates the world, the shared systems (waves, corpses)
## and the villages, routes player input (select / build / station), and
## resolves enemy raids and defeat.
##
## Per-player state lives in Village nodes (economy, population, construction,
## army, hero, event log). `economy`, `population`, ... below are shortcuts to
## the local player's village, for the HUD and input handling; game logic uses
## the owning village of whatever it works on.

signal speed_changed(index: int)

enum Mode { NONE, BUILD, STATION }
## Why the game can't be saved now (`save_block`).
enum SaveBlock {
	NONE,  ## It can be saved now.
	NEVER,  ## Never: the tutorial, a scenario, the title backdrop or a co-op client.
	OVER,  ## The game is over.
	WAVE,  ## A wave is running (it saves between waves).
}

## Game speeds the speed button cycles through; 0 = paused.
const SPEEDS: Array[float] = [1.0, 2.0, 4.0, 0.0]
const NO_TILE := Vector2i(-1, -1)

## Tests: called instead of going back to the title when a start gives up.
static var give_up_for_test := Callable()

## Map type (data/map_types/) and seed; 0 = random seed.
@export var map_seed := 0  # 0 = random every game
var map_type := "temperate"
## No fog of war at all (every tile explored and watched): only for the
## title backdrop and tests, set before _ready; never in a game anyone plays.
var disable_fog := false
## Tests only: this many villages in one game without a network (co-op rules,
## played as village 0). Players get several villages only through LAN co-op.
var test_villages := 1
## Co-op client: the host simulates; this game only shows what it sends.
var is_client := false
## Seconds of game time since this game began (stops while paused, runs with the
## game speed). Timed effects (a war cry's haste) end at a clock time.
var clock := 0.0
## Raids' coin flips and raid_chance rolls (seeded from the map's seed).
var raid_rng := RandomNumberGenerator.new()
## Co-op (host or client): keeps clients in step (see Replicator).
var replicator: Replicator
## Networked game (host or client).
var networked := false
## The guided tutorial runs in this game (single player; tests may set it
## before _ready, the title screen asks via Settings.tutorial_next).
var tutorial_mode := false
var tutorial: Tutorial = null
## The campaign's scenario this game plays (Campaign; 0: none). Tests may set
## it before _ready, the title screen asks via Settings.scenario_next.
var scenario_number := 0
## Plays that scenario (docs/scenarios-design.md), or null.
var scenario: ScenarioRunner = null
## The title screen's background game plays in this game (set before _ready):
## its scene's map and setup, no input, no HUD, no sound, no raids, no defeat.
var backdrop: TitleBackdrop = null
## A map made beforehand (the backdrop's baked maps): used instead of generating one.
var preset_map: MapData = null
## This game's id (docs/save-design.md): kept through saves and loads, it
## names the game's autosave.
var game_id := ""
## While a loaded game is being built: the save's body (SaveGame). Empty otherwise.
var restoring: Dictionary = {}
## This game was loaded from a save (or resumed in the lobby).
var loaded := false
## The difficulty this game plays on, set once as it starts: the save's, the
## lobby's, the tutorial's or scenario's, else the player's own.
var difficulty := Settings.Difficulty.NORMAL
## How the villages start (Config.START_*; the tutorial's: Config.TUTORIAL_*).
var start_resources: Cost = Config.start_resources()
var start_civilians: Array[StringName] = Config.START_CIVILIANS.duplicate()
var start_buildings: Array[StringName] = Config.START_BUILDINGS.duplicate()

var mode := Mode.NONE
var build_kind: StringName = &""
## Touch: the tile the building to place is shown on, waiting for Build (NO_TILE: none yet).
var pending_tile := NO_TILE
## A Build entry is being dragged onto the map.
var build_drag := false
var station_unit: MilitaryUnit = null
var selected: Building = null
## A stationed military unit selected by tapping it on its post.
var selected_unit: MilitaryUnit = null
var game_over := false
## Every village in the game (one in single player).
var villages: Array[Village] = []
## The village the person at this device plays.
var player_village: Village
var economy: Economy:
	get: return player_village.economy
var population: Population:
	get: return player_village.population
var construction: Construction:
	get: return player_village.construction
var army: Army:
	get: return player_village.army
var hero: Hero:
	get: return player_village.hero
## The local player's event log (HUD log field).
var events: EventLog:
	get: return player_village.events
var map: MapData:
	get: return world.map
var fog: FogLayer:
	get: return world.fog

## All player actions go through here (see Commands and command()).
var commands: Commands
## Index into SPEEDS (set by the host only, see apply_speed).
var speed_index := 0
## The speed to go back to when toggle_pause ends a pause it started (-1: the
## pause was set otherwise, so toggle_pause goes to 1x).
var resume_index := -1
## The in-game statistics (docs/statistics-design.md).
var game_log: GameLog
var stats: Stats
## Enemies breaking into villages (docs/siege-design.md).
var siege: Siege
## Trees waking up as wrathwoods (docs/enemies-design.md §10.10).
var wrathwoods: Wrathwoods
## Unlocked unit kinds / villager roles (of locked_kinds()).
var unlocks: Dictionary[StringName, bool] = {}

var _slice_from := 0
## The player's own difficulty (Settings.Difficulty) while a loaded game plays on
## the save's or a co-op game on the lobby's (put back in _exit_tree, as the
## tutorial and a scenario do), or null.
var _old_difficulty = null
## The selection was tapped among several things at one spot (_tap_select):
## {"node", "at" (1: the front-most), "of", "list" (them in the order tapped
## through)}; its panel says so.
var _stack: Dictionary = {}
## Seconds until World.show_through measures again what hides the selection.
var _through_timer := 0.0
## Stationed unit being pressed / dragged off its post:
## {"unit", "from" (post), "start" (screen pos), "active" (dragging yet)}.
var _udrag: Dictionary = {}
var _info_timer := 0.0
## Entities commands can name: id -> Building / MilitaryUnit (see register).
var _entities: Dictionary = {}
var _next_nid := 1
## Per-kind counters behind the numbers in labels ("farmer 3", "goblin 4").
var _ids: Dictionary = {}

@onready var camera: CameraController = $Camera
@onready var world: World = $World
@onready var waves: Waves = $Systems/Waves
@onready var corpses: Corpses = $Systems/Corpses
@onready var hud: Hud = $HUD


func _ready() -> void:
	if backdrop == null:
		DataTable.every()  # (every table read now, behind the loading bar, never mid-game; the backdrop reads lazily)
	tutorial_mode = (
			backdrop == null
			and (Settings.take_tutorial() or tutorial_mode)
			and not (Net.in_game and Net.is_online())
			and test_villages <= 1
	)
	if tutorial_mode:
		tutorial = Tutorial.new()
		tutorial.name = "Tutorial"
		# The map, the difficulty and the small village.
		tutorial.prepare(self)
		# In the tree at once: it puts the difficulty back when it leaves, also if the start is given up.
		add_child(tutorial)
	var asked := Settings.take_scenario()
	if backdrop == null and not tutorial_mode and not (Net.in_game and Net.is_online()) and test_villages <= 1:
		scenario_number = asked if asked > 0 else scenario_number
		var spec := Campaign.scenario(scenario_number)
		if spec:
			scenario = ScenarioRunner.new()
			scenario.name = "Scenario"
			scenario.prepare(self, spec)  # (its map, village and enemy strength)
			add_child(scenario)
			if scenario.refusal != "":
				process_mode = Node.PROCESS_MODE_DISABLED
				refuse_start(scenario.refusal)
				return
	if scenario == null:
		scenario_number = 0
	if backdrop:
		backdrop.prepare(self)  # (its scene's map and village)
	var s := map_seed if map_seed != 0 else (Settings.map_seed if Settings.map_seed != 0 else randi())
	if map_seed == 0:
		map_type = Settings.resolve_map_type(Settings.map_type, s)
	commands = Commands.new()
	commands.name = "Commands"
	commands.setup(self)
	$Systems.add_child(commands)
	# Co-op over the network: the lobby decided the villages (Net.setup).
	networked = Net.in_game and Net.is_online() and backdrop == null
	is_client = networked and Net.is_client()
	game_id = "%08x%08x" % [randi(), randi()]
	if backdrop == null and not tutorial_mode and scenario == null and not is_client:
		restoring = Net.resume_body if networked else Settings.take_pending_save()
	if not restoring.is_empty():
		loaded = true
		var g: Dictionary = restoring["game"]
		game_id = str(g["game_id"])
		preset_map = SaveGame.saved_map(restoring)
		map_type = preset_map.map_type
		map_seed = preset_map.seed_value
		s = map_seed
	if networked or loaded:
		var game_difficulty := int(Net.setup["difficulty"] if networked else restoring["game"]["difficulty"])
		_old_difficulty = Settings.difficulty
		Settings.difficulty = clampi(game_difficulty, 0, Settings.Difficulty.size() - 1) as Settings.Difficulty
	difficulty = Settings.difficulty
	var names: Array = []
	var colors: Array = []
	if not restoring.is_empty() and not networked:
		for sv: Dictionary in restoring["villages"]:
			names.append(sv["name"])
			colors.append(Color(str(sv["color"])))
	elif networked:
		for pv in Net.setup["villages"]:
			names.append(pv["name"])
			colors.append(Config.VILLAGE_COLORS[int(pv["color"])])
		if restoring.is_empty():
			s = int(Net.setup.get("seed", s))
			map_type = str(Net.setup.get("map_type", map_type))
	else:
		for i in clampi(test_villages, 1, Config.MAX_PLAYERS):
			names.append(Config.VILLAGE_NAMES[i])
			colors.append(Config.VILLAGE_COLORS[i])
	raid_rng.seed = s  # (raids roll from the map's seed: bot runs repeat)
	# Villages first (empty), so the world can hand them their buildings.
	for i in names.size():
		var v := Village.new()
		v.create(self, i, names[i], colors[i])
		$Systems.add_child(v)
		villages.append(v)
	player_village = villages[int(Net.setup.get("local", 0)) if networked else 0]
	stats = Stats.new()
	stats.name = "Stats"
	stats.setup(self)
	$Systems.add_child(stats)
	siege = Siege.new()
	siege.name = "Siege"
	siege.setup(self)
	$Systems.add_child(siege)
	wrathwoods = Wrathwoods.new()
	wrathwoods.name = "Wrathwoods"
	wrathwoods.setup(self)
	$Systems.add_child(wrathwoods)
	_slice_from = Time.get_ticks_usec()
	_use_custom_map()
	if backdrop:
		hud.visible = false
	# Generated over frames under the start screen: nothing runs on the half-made level meanwhile.
	var held := start_bar()
	var old_mode := process_mode
	if held:
		process_mode = Node.PROCESS_MODE_DISABLED
	await world.setup(self, s)
	if held and world.map != null:
		process_mode = old_mode  # (a start given up stays still until it is gone)
	if world.map == null:
		give_up_start(s)
		return
	if not restoring.is_empty():
		SaveGame.restore_world(self, restoring)
	# What world.setup explored for this village (co-op client: not village 0)
	# becomes the drawn fog, and the trees and objects follow it.
	fog.set_local(player_village.id)
	world.refresh_props()
	for village in villages:
		village.apply_map(map.villages[village.id])
	waves.setup(self)
	waves.wave_started.connect(func(_n: int) -> void: siege.on_wave_started())
	corpses.setup(self)
	game_log = GameLog.new()
	game_log.name = "GameLog"
	$Systems.add_child(game_log)
	game_log.setup(self)
	await build_step()
	if scenario:
		scenario.apply_baseline()  # (ruins, before the villagers move in)
	for village in villages:
		if is_client:
			village.setup_client()
			continue
		if loaded:
			village.setup_restored()
		else:
			village.setup()
		village.population.civilian_lost.connect(func(_c: Civilian) -> void: check_defeat())
	if villages.size() > 1 and not is_client:
		# Co-op: a fallen village stands again once it has a villager (its
		# town hall's side calls check_defeat itself).
		for village in villages:
			village.population.changed.connect(check_defeat)
	if loaded:
		SaveGame.restore_entities(self, restoring)
		stats.load_state(restoring["stats"])
		_log_loaded(restoring["villages"], waves.wave)
		game_log.note_resumed()
		restoring = {}
	# Not when rejoining later.
	elif is_client and bool(Net.setup.get("resumed", false)) and not Net.resume.is_empty():
		_log_loaded(Net.resume.get("villages", []), int(Net.resume.get("wave", 0)))
	else:
		stats.start()
	waves.wave_finished.connect(func(_n: int) -> void: _autosave.call_deferred())
	await build_step()
	await hud.setup(self)
	if networked:
		replicator = Replicator.new()
		replicator.name = "Replicator"
		replicator.setup(self, not is_client)
		add_child(replicator)
		Net.session_ended.connect(_on_session_ended)
		Net.command_refused.connect(func(_t: String, err: String) -> void: hud.toast(err, UiTheme.BAD))
		if is_client:
			Net.client_game_ready(self)
		else:
			Net.host_game_ready(self)

	if tutorial:
		tutorial.start()
	if scenario:
		scenario.start()

	camera.process_mode = Node.PROCESS_MODE_ALWAYS  # pan and zoom while paused
	camera.bounds = world.world_rect().grow(-Config.CAMERA_BOUNDS_INSET)
	camera.focus(Iso.tile_to_world(player_village.center))
	camera.set_view_zoom(Config.CAMERA_START_ZOOM)
	camera.tapped.connect(_on_tapped)
	camera.press_filter = _claim_press
	camera.wheel_filter = func(screen_pos: Vector2) -> bool: return hud != null and hud.is_over_dock(screen_pos)
	camera.hovered.connect(_on_hovered)
	camera.cancelled.connect(cancel_mode)
	if backdrop:
		await build_step(true)  # (the last first draws, before it shows)
		@warning_ignore("missing_await")
		backdrop.start(self)
	elif Loading.active:
		await _fade_in()


# --- the start screen (docs/ui-design.md §2a) ------------------------------------------

## Whether this game's map is generated under the start screen's bar.
func start_bar() -> bool:
	return backdrop == null and not is_client and Loading.active and Loading.value() >= 0.0


## The generator's progress (0..1): the bar, and a co-op host's clients' bars.
func start_progress(f: float) -> void:
	Loading.progress(f)
	if networked and not is_client:
		Net.send_progress(f)


## Every try of the map failed its checks: back to the title (free play) or
## the lobby (co-op, everyone ready again), saying so.
func give_up_start(seed_value: int) -> void:
	refuse_start("Couldn't make a map from seed %d. Try another seed." % seed_value)


## The game can't start: back to the title (or a co-op lobby) with `text`.
func refuse_start(text: String) -> void:
	game_over = true
	Loading.notice = text
	if networked:
		Net.back_to_lobby(text)
	elif give_up_for_test.is_valid():
		give_up_for_test.call()
	else:
		SceneRouter.to_title(get_tree())


## The level is built: fade into it once its first frame is drawn. A co-op
## host first waits, paused, until every client has built it too (at most
## Config.LOADING_WAIT_CLIENTS real seconds), then all start together.
func _fade_in() -> void:
	await get_tree().process_frame  # (the level's first frame has been drawn)
	await get_tree().process_frame
	if networked and not is_client:
		var was := get_tree().paused
		get_tree().paused = true
		var until := Time.get_ticks_msec() + int(Config.LOADING_WAIT_CLIENTS * 1000.0)
		Loading.set_waiting(not Net.clients_loaded())
		while not Net.clients_loaded() and Time.get_ticks_msec() < until:
			await get_tree().process_frame
		Net.send_go()
		get_tree().paused = was
	elif is_client and not Net.go_received:
		Loading.set_waiting(true)
		await Net.go
	Loading.finish()


## A map from a file (docs/map-editor-design.md §8): single player plays
## Settings.custom_map's chosen village; a co-op host the map picked in the
## lobby, each player on the village assigned to them (clients get the host's
## map). The other villages are built as ownerless ruins.
func _use_custom_map() -> void:
	if backdrop or tutorial_mode or scenario or is_client or preset_map != null:
		return
	if networked:
		if Net.custom_map == null:
			return
		var played: Array = []
		for pv in Net.setup["villages"]:
			played.append(int(pv.get("slot", played.size())))
		preset_map = Net.custom_map.for_game(played)
	elif Settings.custom_map != null and test_villages <= 1:
		var last := Settings.custom_map.villages.size() - 1
		preset_map = Settings.custom_map.for_game([clampi(Settings.custom_village, 0, last)])
	if preset_map:
		map_type = preset_map.map_type
		map_seed = preset_map.seed_value


## The title backdrop builds its game over several frames, so the menu over it
## stays responsive: once the current frame has spent
## Config.TITLE_BACKDROP_BUILD_SLICE seconds on it (or with `force`), this
## waits for the next frame. Any other game is made at once (it returns
## straight away).
func build_step(force := false) -> void:
	if backdrop == null:
		return
	if not force and Time.get_ticks_usec() - _slice_from < int(Config.TITLE_BACKDROP_BUILD_SLICE * 1000000.0):
		return
	await get_tree().process_frame
	_slice_from = Time.get_ticks_usec()


func _process(delta: float) -> void:
	clock += delta
	_info_timer -= delta
	if _info_timer <= 0.0:
		_info_timer = Config.UI_REFRESH
		_refresh_info()
	_through_timer -= delta / maxf(Engine.time_scale, 0.001)
	if _through_timer <= 0.0 and (selected != null or selected_unit != null):
		_show_through()


## The info panel of the selection, again (it changes as the game goes on).
func _refresh_info() -> void:
	if selected_unit != null:
		if is_instance_valid(selected_unit) and selected_unit.state == MilitaryUnit.State.STATIONED \
				and is_instance_valid(selected_unit.post):
			hud.show_info(unit_info(selected_unit))
		else:
			deselect()  # it left its post
	elif selected != null:
		if is_instance_valid(selected) and selected.is_inside_tree():
			hud.show_info(building_info(selected))
		else:
			deselect()


## What hides the selection (a unit: its post) is drawn see-through.
func _show_through() -> void:
	_through_timer = Config.PICK_SEE_THROUGH_REFRESH
	var target: Building = selected if is_instance_valid(selected) else null
	if is_instance_valid(selected_unit) and is_instance_valid(selected_unit.post):
		target = selected_unit.post
	world.show_through(target)


# --- modes ------------------------------------------------------------------------

func begin_build(kind: StringName) -> void:
	if game_over:
		return
	deselect()
	mode = Mode.BUILD
	build_kind = kind
	station_unit = null
	pending_tile = NO_TILE
	hud.hide_place_confirm()
	hud.set_mode_hint("Tap explored grass to place a %s" % BuildingData.find(kind).display_name)
	get_tree().quit_on_go_back = false  # (Android's back button cancels instead)


## The Build entry: picks `kind`, or (picked already) puts it away again.
func toggle_build(kind: StringName) -> void:
	if mode == Mode.BUILD and build_kind == kind:
		cancel_mode()
	else:
		begin_build(kind)


## Picks reserve `unit` to be sent to the post tapped next.
func begin_station(unit: MilitaryUnit) -> void:
	if game_over or not army.reserve().has(unit):
		return
	deselect()
	mode = Mode.STATION
	station_unit = unit
	build_kind = &""
	hud.set_mode_hint("Tap a finished tower or training grounds to station the %s" % unit.display_name().to_lower())
	_highlight_towers()
	get_tree().quit_on_go_back = false


func cancel_mode() -> void:
	mode = Mode.NONE
	build_kind = &""
	station_unit = null
	pending_tile = NO_TILE
	build_drag = false
	hud.hide_place_confirm()
	get_tree().quit_on_go_back = true
	world.overlay.clear()
	hud.set_mode_hint("")
	deselect()


# --- selection ----------------------------------------------------------------------

func select(b: Building) -> void:
	selected_unit = null
	selected = b
	_stack = {}
	if b == null:
		deselect()
		return
	events.debug("select %s" % b.label())
	if b is Tower and b.complete:
		world.overlay.show_selection(b.tiles(), (b as Tower).act_center(), b.range_tiles())
	elif b is BenchPost and b.complete:
		world.overlay.show_selection(b.tiles(), b.act_center(), b.activation_range())
	else:
		world.overlay.show_selection(b.tiles())
	hud.show_info(building_info(b))
	_info_timer = Config.UI_REFRESH
	_show_through()


func deselect() -> void:
	selected = null
	selected_unit = null
	_stack = {}
	if mode == Mode.NONE:
		world.overlay.clear()
	world.show_through(null)
	hud.hide_info()


## A tap on the map (not placing or stationing): selects the front-most thing
## there; a tap on the selection selects the next one behind it there, and
## after the last one nothing (Config.PICK_*, World.pick_all).
func _tap_select(world_pos: Vector2) -> void:
	var stack := world.pick_all(world_pos)
	var cycle: Array = _stack.get("list", [])
	if cycle.size() == stack.size() and stack.all(func(o: Object) -> bool: return cycle.has(o)):
		stack = cycle  # (the same things: keep the order, though what was in front may be see-through now)
	var n := _next_pick(stack)
	if n == null:
		deselect()
		return
	if n is MilitaryUnit:
		select_unit(n as MilitaryUnit)
	else:
		select(n as Building)
	if stack.size() > 1:
		_stack = {"node": n, "at": stack.find(n) + 1, "of": stack.size(), "list": stack}
		_refresh_info()


## What a tap on `stack` (World.pick_all) selects: the one behind the
## selection, or the front-most when the selection isn't there; null after
## the last one.
func _next_pick(stack: Array) -> Object:
	var cur: Object = null  # (a freed selection isn't cleared until _refresh_info)
	if is_instance_valid(selected_unit):
		cur = selected_unit
	elif is_instance_valid(selected):
		cur = selected
	var i := stack.find(cur) if cur != null else -1
	return stack[i + 1] if i + 1 < stack.size() else null


## The panel's line under a selection tapped among several things.
func _stack_line(n: Object) -> String:
	if _stack.get("node") != n:
		return ""
	var tap := "tap" if Layout.touch else "click"
	var at: int = _stack["at"]
	var of: int = _stack["of"]
	if at < of:
		return "%d of %d here: %s again for the one behind it." % [at, of, tap]
	return "%d of %d here: %s again to close." % [at, of, tap]


# --- input from the camera ---------------------------------------------------------

func _on_tapped(world_pos: Vector2) -> void:
	if game_over:
		return
	var tile := Iso.to_tile(world_pos)
	match mode:
		Mode.BUILD:
			if Layout.touch:
				_touch_place(tile)
			else:
				_try_place(tile)
		Mode.STATION:
			var unit := station_unit
			var p := post_for(unit, world.pick_post(world_pos)) as MilitaryPost
			var err := army.station_error(unit, p)
			if err != "":
				hud.toast(err, UiTheme.BAD)
			else:
				cancel_mode()
				_order_station(unit, p)
		_:
			_tap_select(world_pos)


func _on_hovered(world_pos: Vector2) -> void:
	if mode == Mode.BUILD and not build_drag and not Layout.touch:
		_preview(Iso.to_tile(world_pos))


## Places the building being picked at `tile`. Checked here first (the same
## check as the ghost), so the mode stays open on a refusal and closes at once
## on a co-op client too; a refusal only the host sees comes back as a toast.
func _try_place(tile: Vector2i) -> bool:
	var err := construction.placement_error(build_kind, tile)
	var r: Dictionary
	if err != "":
		r = Commands.fail(err)
	else:
		r = command("place_building", {"kind": String(build_kind), "tile": tile}, _on_place_answered)
	_preview(tile)
	if not r["ok"]:
		if err != "":
			hud.toast(err, UiTheme.BAD)
		return false
	# One building per pick: no stray second one with the next tap.
	cancel_mode()
	return true


## Touch (no hover to see where it goes): the first tap shows the building
## there with Build / Cancel beside it; a tap on that building, or Build,
## places it; a tap elsewhere moves it.
func _touch_place(tile: Vector2i) -> void:
	if pending_tile != NO_TILE and tile in Building.footprint(pending_tile, BuildingData.find(build_kind).size):
		confirm_place()
	else:
		show_pending(tile)


func show_pending(tile: Vector2i) -> void:
	pending_tile = tile
	_preview(tile)
	var err := construction.placement_error(build_kind, tile)
	hud.show_place_confirm(err)
	if err != "":
		hud.set_mode_hint(err)
	else:
		var building_name := BuildingData.find(build_kind).display_name.to_lower()
		hud.set_mode_hint("Tap Build (or the %s) to build it here, or tap elsewhere to move it" % building_name)


## The Build button beside the previewed building.
func confirm_place() -> void:
	if mode == Mode.BUILD and pending_tile != NO_TILE:
		_try_place(pending_tile)


## Where the previewed building stands on screen (Build / Cancel go below it).
func pending_screen_pos() -> Vector2:
	var size: int = BuildingData.find(build_kind).size
	return camera.world_to_screen(Building.anchor_world(pending_tile, size))


# --- dragging a building from the Build tab -------------------------------------------

## Over the map while a Build entry is dragged: the building shows where it
## would go. A finger hides what's under it, so then it goes a bit above.
func drag_build_tile(screen_pos: Vector2) -> Vector2i:
	var lift := Vector2(0, -Config.DRAG_LIFT) if Layout.touch else Vector2.ZERO
	return Iso.to_tile(camera.screen_to_world(screen_pos + lift))


func drag_build(kind: StringName, screen_pos: Vector2) -> void:
	if mode != Mode.BUILD or build_kind != kind:
		begin_build(kind)
	build_drag = true
	pending_tile = NO_TILE
	hud.hide_place_confirm()
	_preview(drag_build_tile(screen_pos))


## Let go: built there; over the HUD: put away. Can't be built there: it
## stays picked (on touch shown there with Build / Cancel, to move it).
func drop_build(screen_pos: Vector2) -> void:
	if mode != Mode.BUILD:
		return
	build_drag = false
	if hud.is_over_ui(screen_pos):
		cancel_mode()
		return
	var tile := drag_build_tile(screen_pos)
	if not _try_place(tile) and Layout.touch:
		show_pending(tile)


func _preview(tile: Vector2i) -> void:
	var bd := BuildingData.find(build_kind)
	var size := bd.size
	var tiles := Building.footprint(tile, size)
	var color := WorldOverlay.OK_COLOR
	if construction.placement_error(build_kind, tile) != "":
		color = WorldOverlay.BAD_COLOR
	elif bd.needs_soil:
		color = WorldOverlay.farm_color(Farm.fertility(map, tiles))
	var art := bd.art
	var rng := (bd as TowerData).base_range if bd is TowerData else bd.sight
	var anchor := Building.anchor_world(tile, size)
	world.overlay.show_ghost(art, anchor, tiles, color, Vector2(tile), rng, player_village.banner_tint())


func _highlight_towers() -> void:
	var tiles: Array[Vector2i] = []
	for t in world.military_posts():
		if t.complete and not t.abandoned:
			tiles.append_array(t.tiles())
	world.overlay.show_selection(tiles)


# --- stationed units: select, drag & drop -------------------------------------------

## A stationed unit, selected by tapping its figure on the tower.
func select_unit(unit: MilitaryUnit) -> void:
	deselect()
	selected_unit = unit
	var p := unit.post
	if p is Tower:
		world.overlay.show_selection(p.tiles(), (p as Tower).act_center(), (p as Tower).range_tiles())
	elif p is BenchPost:
		world.overlay.show_selection(post_tiles(p), (p as BenchPost).act_center(), (p as BenchPost).activation_range())
	else:
		world.overlay.show_selection(p.tiles())
	events.debug("select %s on %s" % [unit.label(), p.label()])
	hud.show_info(unit_info(unit))
	_info_timer = Config.UI_REFRESH
	_show_through()


func unit_info(unit: MilitaryUnit) -> Dictionary:
	var lines: Array[String] = ["Level %d, on %s" % [unit.level + 1, unit.post.display_name()]]
	if not (unit.post is Tower):
		lines.append("{hp} %d / %d" % [ceili(unit.hp), ceili(unit.max_hp())])
	lines.append_array(unit.behavior.info_lines(unit))
	lines.append_array(unit.food_lines())
	var dock_name := "panel below" if Layout.portrait else "sidebar"
	lines.append(
			"Drag it onto another tower or barracks to move it there, onto another unit to swap places, "
			+ "or onto the %s to withdraw it." % dock_name
	)
	var actions: Array[Dictionary] = []
	if not unit.upgrade_options().is_empty():
		actions.append({"label": "Upgrade...", "action": func() -> void: hud.open_upgrade(unit)})
	actions.append({"label": "Withdraw", "action": func() -> void:
		command("withdraw_unit", {"unit": unit.nid})
		deselect()})
	if _stack_line(unit) != "":
		lines.append(_stack_line(unit))
	return {"title": unit.display_name(), "lines": lines, "actions": actions}


## Camera hook: a press on a stationed unit's figure starts a (possible) drag.
func _claim_press(screen_pos: Vector2) -> bool:
	if mode != Mode.NONE or game_over:
		return false
	var wp := camera.screen_to_world(screen_pos)
	var u := world.pick_unit(wp)
	if u == null:
		return false
	var stack := world.pick_all(wp)
	if u != stack[0] and u != selected_unit and u != _next_pick(stack):
		return false  # (hidden behind something: a tap there selects that, see _tap_select)
	_udrag = {"unit": u, "from": u.post, "start": screen_pos, "active": false}
	return true


## Android's back button while placing or stationing: cancels it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and mode != Mode.NONE:
		cancel_mode()


func _exit_tree() -> void:
	get_tree().quit_on_go_back = true
	# However the game ends, its speed and pause end with it. The scene that replaces it enters the
	# tree only after this. The title backdrop sets the speed of its own games.
	if backdrop == null:
		SceneRouter.reset_time(get_tree())
	if _old_difficulty != null:
		Settings.difficulty = _old_difficulty


func _input(event: InputEvent) -> void:
	if _udrag.is_empty():
		return
	var unit: MilitaryUnit = _udrag["unit"]
	if unit.state != MilitaryUnit.State.STATIONED:
		_end_unit_drag()  # it was withdrawn meanwhile
		return
	if event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		if not _udrag["active"] and pos.distance_to(_udrag["start"]) > Config.DRAG_THRESHOLD:
			_udrag["active"] = true
			(_udrag["from"] as MilitaryPost).set_unit_ghosted(true, unit)
		if _udrag["active"]:
			preview_drag(unit, pos)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if _udrag["active"]:
			_drop_stationed(unit, event.position)
		else:
			_tap_select(camera.screen_to_world(event.position))  # a tap
		_end_unit_drag()


func _end_unit_drag() -> void:
	if is_instance_valid(_udrag.get("from")):
		(_udrag["from"] as MilitaryPost).set_unit_ghosted(false)
	_udrag = {}
	end_drag_preview()


## Moves the dragged unit if it was dropped on a free post (or the dock, to
## withdraw it), or swaps it with the unit it was dropped on. Anywhere else
## nothing happens.
func _drop_stationed(unit: MilitaryUnit, screen_pos: Vector2) -> void:
	var from: MilitaryPost = _udrag["from"]
	if hud.is_over_dock(screen_pos):
		events.debug("drag %s from %s to the reserve (withdraw)" % [unit.label(), from.label()])
		command("withdraw_unit", {"unit": unit.nid})
		deselect()
		return
	var drop := _drop_at(unit, screen_pos)
	var partner := drop.partner
	if partner != null:
		events.debug("drag %s from %s onto %s on %s (swap)" % [
			unit.label(), from.label(), partner.label(), partner.post.label(),
		])
		var swapped := "The %s and the %s swap places" % [
			unit.display_name().to_lower(), partner.display_name().to_lower(),
		]
		deselect()
		command("swap_units", {"unit": unit.nid, "other": partner.nid}, func(r: Dictionary) -> void:
			hud.toast(swapped if r["ok"] else str(r["error"]), UiTheme.GOLD if r["ok"] else UiTheme.BAD))
		return
	var target := drop.target
	if target != null:
		events.debug("drag %s from %s to %s" % [unit.label(), from.label(), target.label()])
		var moving := "The %s is on the move" % unit.display_name().to_lower()
		var post_id := target.nid
		deselect()
		command("move_unit", {"unit": unit.nid, "post": post_id}, func(r: Dictionary) -> void:
			if not r["ok"]:
				hud.toast(str(r["error"]), UiTheme.BAD)
				return
			hud.toast(moving, UiTheme.GOLD)
			_select_after_order(post_id))
	else:
		events.debug("drag %s from %s dropped on nothing: stays put" % [unit.label(), from.label()])


## What dropping `unit` at `screen_pos` would do right now. A stationed unit swaps
## with the one whose figure is under the pointer; else `unit` goes to the post
## there (a reserve unit is stationed, a stationed one transferred); else, with
## no free slot for it there, a stationed unit swaps with one on that post.
func _drop_at(unit: MilitaryUnit, screen_pos: Vector2) -> DropResult:
	var drop := DropResult.new()
	if hud.is_over_ui(screen_pos):
		return drop
	var stationed := unit.state == MilitaryUnit.State.STATIONED
	var wp := camera.screen_to_world(screen_pos)
	if stationed:
		var under := world.pick_unit(wp)
		if under != null and army.swap_error(unit, under) == "":
			drop.partner = under
			return drop
	var p := world.pick_post(wp) as MilitaryPost
	if p == null:
		return drop
	# The town hall: its tower post, else its bench.
	var target := post_for(unit, p) as MilitaryPost
	if _drop_error(unit, target) == "":
		drop.target = target
	elif stationed:
		drop.partner = _nearest_partner(unit, p, wp)
	return drop


func _drop_error(unit: MilitaryUnit, p: MilitaryPost) -> String:
	return army.transfer_error(unit, p) if unit.state == MilitaryUnit.State.STATIONED else army.station_error(unit, p)


## The unit on `p` that the stationed `unit` could swap posts with whose figure
## is nearest `world_pos`, or null.
func _nearest_partner(unit: MilitaryUnit, p: MilitaryPost, world_pos: Vector2) -> MilitaryUnit:
	var best: MilitaryUnit = null
	var best_d := INF
	for o in p.units():
		var r := p.unit_rect(o)
		if r.has_area() and army.swap_error(unit, o) == "":
			var d := (p.position + r.get_center()).distance_to(world_pos)
			if d < best_d:
				best = o
				best_d = d
	return best


## Where `unit` goes when put on `b`: `b` itself, or for the town hall its
## tower post or its bench, whichever takes the unit (TownHall.post_for).
func post_for(unit: MilitaryUnit, b: Building) -> Building:
	if b is TownHall and unit != null:
		return (b as TownHall).post_for(unit, _drop_error)
	return b


## What to select for post `b`: the hall for its bench (the bench has no panel of its own).
static func _shown(b: Building) -> Building:
	return (b as HallBench).hall if b is HallBench and is_instance_valid((b as HallBench).hall) else b


## The tiles that show a post while dragging: its own (the hall's bench: the hall's).
static func post_tiles(p: Building) -> Array[Vector2i]:
	return (p as HallBench).hall.tiles() if p is HallBench and is_instance_valid((p as HallBench).hall) else p.tiles()


## Where a stationed unit's figure is, in world coordinates.
func _figure_pos(unit: MilitaryUnit) -> Vector2:
	var r := unit.post.unit_rect(unit)
	return unit.post.position + (r.get_center() if r.has_area() else Config.POST_FIGURE_FALLBACK)


## While dragging `unit`: mark every post it could go to (or swap with a unit
## on), the one under the pointer, and (for a stationed unit) an arrow from
## its post to the pointer, or two curved arrows back and forth when dropping
## it would swap it with the unit there.
func preview_drag(unit: MilitaryUnit, screen_pos: Vector2) -> void:
	var stationed := unit.state == MilitaryUnit.State.STATIONED
	var targets: Array[Vector2i] = []
	var can_swap := func(o: MilitaryUnit) -> bool: return army.swap_error(unit, o) == ""
	# Worked out anew each time: slots, sorties, buildings and paths all change during a drag.
	for p in world.military_posts():
		if _drop_error(unit, p) == "" or (stationed and p.units().any(can_swap)):
			targets.append_array(post_tiles(p))
	var hover: Array[Vector2i] = []
	var drop := _drop_at(unit, screen_pos)
	var partner := drop.partner
	var t := drop.target
	if partner:
		hover = post_tiles(partner.post)
	elif t:
		hover = post_tiles(t)
	var from := _figure_pos(unit) if stationed else Vector2.ZERO
	var to := _figure_pos(partner) if partner else camera.screen_to_world(screen_pos)
	world.overlay.show_drag(targets, hover, from, to, stationed, partner != null)
	var tex := Art.tex("unit_" + unit.kind)
	var state := DragFeedback.State.NONE
	if partner:
		state = DragFeedback.State.SWAP
	elif t:
		state = DragFeedback.State.MOVE
	elif stationed and hud.is_over_dock(screen_pos):
		state = DragFeedback.State.WITHDRAW
	hud.show_drag_feedback(tex, screen_pos, state)


func end_drag_preview() -> void:
	world.overlay.clear_drag()
	hud.hide_drag_feedback()


## Drop from the HUD's reserve card at a screen position (drag & drop).
func drop_unit(unit: MilitaryUnit, screen_pos: Vector2) -> bool:
	var p := post_for(unit, world.pick_post(camera.screen_to_world(screen_pos))) as MilitaryPost
	if army.station_error(unit, p) == "":
		events.debug("drag %s from the reserve to %s" % [unit.label(), p.label()])
	return _order_station(unit, p)


## Orders reserve `unit` to post `p`; false (with a toast) if it can't go.
## Checked here first, so a co-op client never sends what the host would
## refuse (and `p` may be null: a tap beside every post). The success toast
## and selecting the post wait for the host's answer (command's `done`).
func _order_station(unit: MilitaryUnit, p: MilitaryPost) -> bool:
	var err := army.station_error(unit, p)
	if err != "":
		hud.toast(err, UiTheme.BAD)
		return false
	var unit_name := unit.display_name().to_lower()
	var post_id := id_of(p)
	command("station_unit", {"unit": id_of(unit), "post": post_id}, func(r: Dictionary) -> void:
		if not r["ok"]:
			hud.toast(str(r["error"]), UiTheme.BAD)
			return
		hud.toast("The %s is marching out" % unit_name, UiTheme.GOLD)
		_select_after_order(post_id))
	return true


## Selects the post with id `post_id` once the host has confirmed an order
## to it; not if the player is placing or ordering something else by now.
func _select_after_order(post_id: int) -> void:
	var b := entity(post_id) as Building
	if b != null and mode == Mode.NONE:
		select(_shown(b))


# --- raids and defeat -----------------------------------------------------------------

## A thief at a gate (or, `store`, at the guild warehouse it plundered)
## steals max(a random whole number from wave to 2 x wave, steal_share of
## the gold), never more than the village has. Returns the amount (it
## carries it away, see ThiefBehavior).
func thief_steals(g: Enemy, store: Building = null) -> int:
	var v: Village = g.target_village if is_instance_valid(g.target_village) else player_village
	var gold := int(v.economy.amount("gold"))
	var w := maxi(1, waves.wave)
	var n := maxi(maxi(randi_range(w, 2 * w), roundi(gold * (g.data() as ThiefData).steal_share)), 0)
	n = mini(n, gold)
	v.economy.add("gold", -n)
	stats.count(v, "stolen", n)
	if store != null:
		v.events.info("%s ran off from %s with %d gold" % [g.label().capitalize(), store.label(), n])
	else:
		v.events.info("%s got into the village and stole %d gold" % [g.label().capitalize(), n])
	v.toast("A thief stole %d gold!" % n, UiTheme.LOSS)
	return n


## Whether `g`, getting in, raids at all: always, or with its kind's
## raid_chance (the small slimes). Rolled once per enemy (EnemySiege.raid).
func raid_roll(g: Enemy) -> bool:
	return raid_rng.randf() < g.data().raid_chance


func on_enemy_reached_gate(g: Enemy) -> void:
	if game_over or backdrop:
		return
	# Exactly one hut of the village it attacked, on every difficulty.
	# Only a villager who happens to live in that hut dies; nobody else is killed.
	var v: Village = g.target_village if is_instance_valid(g.target_village) else player_village
	stats.count(v, "gate")
	if g.is_raised():
		stats.count(v, Stats.NECRO_RAISED_GATE)
	var rat := g.data() as RatData
	if rat != null:
		# Rats burn nothing: they eat food and are gone.
		var eat := maxi(rat.gate_eat, roundi(v.economy.amount("food") * rat.gate_eat_share))
		eat = mini(eat, int(v.economy.amount("food")))
		v.economy.add("food", -eat)
		stats.count(v, Stats.RAT_FOOD_GATE, eat)
		v.events.info("%s got into the village and ate %d food" % [g.label().capitalize(), eat])
		v.toast("A rat ate %d food!" % eat, UiTheme.LOSS)
		return
	if g.data().raid == "maul":
		_maul(g, v)
		return
	var raid := g.siege.raid if g.siege != null else EnemySiege.Raid.UNDECIDED
	if raid == EnemySiege.Raid.DONE:
		return  # (it devastated the town hall: that was its raid)
	if raid == EnemySiege.Raid.SPARES or (raid == EnemySiege.Raid.UNDECIDED and not raid_roll(g)):
		v.events.debug("%s got into the village and %s" % [g.label().capitalize(), g.data().gone])
		return
	v.events.debug("%s broke into the village" % g.label())
	# The hut it got to (docs/siege-design.md §5.3); one at random if it came
	# in some other way.
	var hut: Hut = g.siege.raid_hut if g.siege != null else null
	if not is_instance_valid(hut) or not hut.is_intact() or hut.village != v:
		var intact := v.intact_huts()
		hut = null if intact.is_empty() else intact.pick_random() as Hut
	if hut != null:
		stats.count(v, "burned_by." + g.kind)
		hut.destroy(g.label())
	v.sound("raid")
	v.toast("Enemies broke into the village!", UiTheme.ALARM)
	v.population.changed.emit()
	check_defeat()


## A wolf got in ("raid": "maul"; docs/enemies-design.md §10.12): it kills the
## villager living in the hut it got to (or in the lived-in intact hut
## nearest it); the hut stands. Then it is gone.
func _maul(g: Enemy, v: Village) -> void:
	var hut: Hut = g.siege.raid_hut if g.siege != null else null
	if not (is_instance_valid(hut) and hut.is_intact() and hut.village == v and is_instance_valid(hut.resident)):
		hut = null
		var best := INF
		for b in v.intact_huts():
			var h := b as Hut
			var d := Vector2(h.tile).distance_to(g.grid_pos)
			if is_instance_valid(h.resident) and d < best:
				best = d
				hut = h
	if hut == null:
		v.events.info("%s got into the village and found nobody" % g.label().capitalize())
		return
	v.population.kill(hut.resident, "when %s got into their hut" % g.label(), "enemies")
	v.sound("raid")
	v.toast("A %s got into the village and killed a villager!" % g.data().display_name.to_lower(), UiTheme.ALARM)
	check_defeat()


## A village falls with no villagers or when its town hall has fallen (its
## last stand ran out); the game is lost when every village has fallen.
func check_defeat() -> void:
	if game_over or backdrop:
		return
	for v in villages:
		if not v.update_fallen():
			continue
		if v.fallen:
			stats.on_village_fell(v)
		if villages.size() > 1:
			if v.fallen:
				log_all(EventLog.Level.IMPORTANT, "%s has fallen" % v.village_name)
				sound_all("fallen", 0.0, v)
				_reroute_from(v)
			else:
				log_all(EventLog.Level.INFO, "%s stands again" % v.village_name)
			world.refresh_village_labels()
	if not villages.all(func(v: Village) -> bool: return v.fallen):
		return
	var no_people := population.count() == 0
	var hall := player_village.hall_text()
	var why := "No villagers are left." if no_people else "The %s wasn't repaired in time." % hall
	events.important("Veliron's Outpost has fallen: %s" % (why.left(1).to_lower() + why.substr(1)).trim_suffix("."))
	if scenario:
		scenario.lose(why.trim_suffix("."))
		return
	var held_waves := maxi(waves.wave - 1, 0)
	var plural := "" if waves.wave == 2 else "s"
	end_game("Veliron's Outpost has fallen", "%s\nYou held out for %d wave%s." % [why, held_waves, plural])


## The game is over: lost, or (a scenario) `won`. The overlay says `title`
## and `sub` and offers what comes next.
func end_game(title: String, sub: String, won := false) -> void:
	if game_over:
		return
	game_over = true
	cancel_mode()
	Engine.time_scale = 1.0
	Sfx.play("win" if won else "lose", 0.0)
	stats.finish()
	hud.show_game_over(title, sub, won)


## Back to the map editor whose Play started this game (its map and state wait in Settings.editor_session).
func go_to_editor() -> void:
	Settings.editor_play = false
	Settings.custom_map = null
	SceneRouter.to_editor(get_tree())


func go_to_title() -> void:
	if Net.is_online():
		Net.leave()
	SceneRouter.to_title(get_tree())


## A won scenario's next step: the next scenario of the campaign (completed
## or not), or after the last one the title screen's campaign map.
func play_next_scenario() -> void:
	if Campaign.scenario(scenario_number + 1) == null:
		Settings.campaign_next = true
		go_to_title()
		return
	Settings.scenario_next = scenario_number + 1
	SceneRouter.to_game(get_tree())


# --- commands, entity ids, speed ---------------------------------------------------------

## Runs a player action for the local player's village; see Commands for the
## types and arguments. Returns {"ok": bool, "error": String, ...} at once.
## `done` gets that result too: here straight away, on a co-op client once
## the host's answer has come and the world shows the command's effect
## (docs/multiplayer-design.md §8.3). A client's own return value is only the pending
## marker {"ok": true, "sent": true}; without a `done`, a refusal comes back
## as a toast (Net.command_refused). `done` must not capture objects that may
## be freed before the reply: capture their ids (entity).
func command(type: String, args: Dictionary = {}, done: Callable = Callable()) -> Dictionary:
	if is_client:
		Net.send_command(type, args, done)
		return {"ok": true, "sent": true}
	var r := commands.submit(player_village, type, args)
	if done.is_valid():
		done.call(r)
	return r


## Gives `o` (a Building, unit, corpse or MilitaryUnit) an id that commands and
## the co-op Replicator use to refer to it.
func register(o: Object) -> int:
	var id := _next_nid
	_next_nid += 1
	register_as(o, id)
	return id


## An id both sides know without being told (map objects: OBJECT_NID_BASE +
## their index in MapData.objects). Not replicated as an entity.
func register_fixed(o: Object, id: int) -> void:
	_entities[id] = o


## Co-op client: `o` takes the id the host gave it.
func register_as(o: Object, id: int) -> void:
	_entities[id] = o
	_next_nid = maxi(_next_nid, id + 1)
	if o is Node:
		var n := o as Node
		if not n.is_in_group(Groups.REPLICATED):
			n.add_to_group(Groups.REPLICATED)
		# Freed nodes (dead enemies, collected corpses, ...) drop out of the registry,
		# so it doesn't grow all game long. (Only when freed, not when reparented,
		# and only if the id still means this node.)
		n.tree_exited.connect(func() -> void:
			if n.is_queued_for_deletion() and _entities.get(id) == n:
				_entities.erase(id))


## The person at this device controls the game speed (single player, or the co-op host).
func is_host_player() -> bool:
	return player_village == host_village() and not is_client


func _on_session_ended(reason: String) -> void:
	game_over = true
	hud.show_session_ended(reason)


func unregister(id: int) -> void:
	_entities.erase(id)


## The entity with id `id`, or null (unknown, or freed meanwhile).
func entity(id: int) -> Object:
	var o: Variant = _entities.get(id)
	return o if is_instance_valid(o) else null


## Id to put into a command for `o` (0 = none).
func id_of(o: Variant) -> int:
	return o.nid if o != null and is_instance_valid(o) and "nid" in o else 0


## The village that controls the game speed (the host; single player: the only one).
func host_village() -> Village:
	return villages[clampi(int(Net.setup.get("host", 0)), 0, villages.size() - 1)] if networked else villages[0]


## Sets game speed SPEEDS[i] (0 = paused). Use the "set_speed" command.
func apply_speed(i: int) -> void:
	speed_index = i
	var speed := SPEEDS[i]
	get_tree().paused = speed == 0.0
	if speed > 0.0:
		Engine.time_scale = speed
		resume_index = -1
	if player_village and player_village.events:
		player_village.events.debug("game speed: %s" % speed_name(speed))
	speed_changed.emit(i)


## Pauses, remembering the speed; again: back to that speed (or to 1x if the
## game was paused some other way). Through the "set_speed" command (Space).
func toggle_pause() -> Dictionary:
	var pause := SPEEDS.find(0.0)
	if speed_index == pause:
		return command("set_speed", {"index": resume_index if resume_index >= 0 else SPEEDS.find(1.0)})
	var was := speed_index
	var r := command("set_speed", {"index": pause})
	if speed_index == pause:
		resume_index = was
	return r


## "paused", "1x", "2x", ...
static func speed_name(speed: float) -> String:
	return "paused" if speed == 0.0 else "%dx" % int(speed)


## A building's panel; another village's buildings can be looked at, not ordered.
func building_info(b: Building) -> Dictionary:
	if b.abandoned:  # (a village of the map nobody plays: its fixed panel; Hut.info() needs a village)
		var title := "Ruined Hut" if b is Hut else ("Ruined " + b.display_name() if b is TownHall else b.display_name())
		return {
			"title": title,
			"lines": ["An abandoned village: nobody lives here,", "and its ruins can't be rebuilt."],
			"actions": [] as Array[Dictionary],
		}
	var d := b.info()
	if not (b is Hut) and not b.tearing_down:
		var lines: Array[String] = d["lines"]
		var actions: Array[Dictionary] = d["actions"]
		b.add_hp_info(lines, actions)
	b.add_tear_down_action(d)
	if b.village and b.village != player_village:
		d["actions"] = [] as Array[Dictionary]
		(d["lines"] as Array).push_front("Belongs to %s." % b.village.village_name)
	if _stack_line(b) != "":
		(d["lines"] as Array).append(_stack_line(b))
	return d


# --- unlocks (docs/world-design.md §9.4): global, for every village --------------------

## Every unit kind and villager role that has to be unlocked first
## (MilitaryData.locked, CivilianData.locked).
static func locked_kinds() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in MilitaryData.ids():
		if MilitaryData.find(id).locked:
			out.append(id)
	for id in CivilianData.ids():
		if CivilianData.find(id).locked:
			out.append(id)
	return out


## What the player calls unit kind or villager role `key` ("Summoner").
static func kind_name(key: StringName) -> String:
	var m := MilitaryData.find(key)
	if m != null:
		return m.display_name
	var c := CivilianData.find(key)
	return c.display_name if c != null else String(key)


static func is_locked(key: StringName) -> bool:
	var m := MilitaryData.find(key)
	if m != null:
		return m.locked
	var c := CivilianData.find(key)
	return c != null and c.locked


func is_unlocked(key: StringName) -> bool:
	return not is_locked(key) or unlocks.has(key)


## Can the village have `key` (a unit kind or villager role) now: unlocked,
## and a scenario's rules allow it.
func available(key: StringName) -> bool:
	if key == "trader" and not market_enabled():
		return false
	return is_unlocked(key) and (scenario == null or scenario.allows(key))


## Is there trade at all (docs/market-design.md §9): the marketplace and the
## trader. Not in the title backdrop or the tutorial; in the campaign only
## where the scenario switches it on (Scenario.market).
func market_enabled() -> bool:
	return backdrop == null and not tutorial_mode and (scenario == null or scenario.spec.market)


## Hero equipment and the armoury (docs/items-design.md §8): not in the
## title backdrop or the tutorial; in the campaign only where the scenario
## switches it on (Scenario.items) and has a town hall (Scenario.town_hall).
func items_enabled() -> bool:
	return (
			backdrop == null
			and not tutorial_mode
			and (scenario == null or (scenario.spec.items and scenario.spec.town_hall))
	)


## Can `kind` be built (a scenario may allow only some buildings; the
## campaign's own kinds, the stall, only where a scenario lists them)?
func allows_building(kind: StringName) -> bool:
	if BuildingData.find(kind) is MarketData and not market_enabled():
		return false
	if scenario == null:
		return not (BuildingData.exists(kind) and BuildingData.find(kind).campaign)
	return scenario.allows_building(kind)


## Can units specialise (a scenario may forbid it)?
func allows_branches() -> bool:
	return scenario == null or scenario.allows_branches()


## Unlocks `key` for everyone; `v` / `by_node` did it (for the log).
func unlock(key: StringName, v: Village = null, by_node: Node = null) -> void:
	if is_unlocked(key):
		return
	unlocks[key] = true
	var what := kind_name(key)
	var by := ""
	if v:
		if villages.size() > 1:
			by = "%s's %s" % [v.village_name, by_node.label() if by_node else "people"]
		else:
			by = by_node.label().capitalize() if by_node else "Your people"
	var finder := by if by != "" else "Someone"
	if key == "miner":
		log_all(EventLog.Level.INFO, "%s reached a mine: every village can recruit miners now." % finder)
	else:
		var unlocked := what.to_lower()
		log_all(EventLog.Level.INFO, "%s unlocked the %s: every village can recruit it now." % [finder, unlocked])
	for vil in villages:
		vil.toast("%s unlocked!" % what, UiTheme.GOLD)
	world.on_unlocked(key)
	hud.refresh_soon()


## Next number for `key` (a kind or role), counting from 1 per game.
func next_id(key: String) -> int:
	_ids[key] = _ids.get(key, 0) + 1
	return _ids[key]


## Log name of whoever caused something: "archer 5 on watchtower 2",
## "earth elemental 3", "the hero", "goblin 4"; a village by its name.
func who(n: Variant) -> String:
	if not is_instance_valid(n):
		return "something"
	if n is Tower:
		return "%s on %s" % [n.garrison.label(), n.label()] if n.garrison else n.label()
	if n is Soldier:
		return n.unit.label()
	if n is Village:
		return n.village_name
	if n.has_method("label"):
		return n.label()
	return str(n.name)


## The local player's workers: villagers plus the hero (see Village.workers).
func workers() -> Array[Civilian]:
	return player_village.workers()


## The village something belongs to (buildings, villagers, the hero, military
## units, elementals), or null for enemies, corpses and the like. A village is
## its own: it stands in for a shooter that is gone (Combat.hit).
func village_of(n: Variant) -> Village:
	if not is_instance_valid(n):
		return null
	if n is Village:
		return n
	if n is MilitaryUnit:
		return n.village
	if n is Tower and n.garrison:
		return n.garrison.village
	var v: Variant = n.get("village")
	return v if v is Village else null


## The standing village whose centre is nearest to `t`, or null if all fell.
func nearest_standing_village(t: Vector2i) -> Village:
	var best: Village = null
	var best_d := INF
	for v in villages:
		var d := Vector2(t).distance_squared_to(Vector2(v.center))
		if not v.fallen and d < best_d:
			best_d = d
			best = v
	return best


## Enemies on their way to a village that just fell turn to the nearest standing one.
func _reroute_from(v: Village) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or e.target_village != v:
			continue
		if e.behavior is ThiefBehavior and (e.behavior as ThiefBehavior).escaping:
			continue  # (running off with its loot)
		var nv := nearest_standing_village(e.current_tile())
		if nv:
			e.retarget(nv, rng)


## A sound for every player (co-op: on each device), but not for `except`'s
## player. Everything else a village does sounds for its own player only
## (Village.sound; docs/multiplayer-design.md §6, Sounds).
func sound_all(sound_name: String, pitch_jitter: float = 0.08, except: Village = null) -> void:
	if player_village != except:
		Sfx.play(sound_name, pitch_jitter)
	if replicator and replicator.hosting:
		replicator.sound_all(sound_name, pitch_jitter, except.id if except else -1)


## Logs to every village (waves, enemies: things everyone may hear about).
func log_all(level: EventLog.Level, text: String) -> void:
	if game_log:
		game_log.begin_all(level, text)
	for v in villages:
		v.events.add(level, text)
	if game_log:
		game_log.end_all()


## Logs to the village `about` belongs to, or to every village if none.
func log_for(about, level: EventLog.Level, text: String) -> void:
	var v := village_of(about)
	if v:
		v.events.add(level, text)
	else:
		log_all(level, text)


## `again_tutorial`: start the guided tutorial again. A scenario starts over.
func restart(again_tutorial := false) -> void:
	Settings.tutorial_next = again_tutorial
	Settings.scenario_next = scenario_number if scenario else 0
	SceneRouter.to_game(get_tree())


# --- saving and loading (docs/save-design.md) ----------------------------------------------

## A loaded game says so in the log; a resumed co-op village that has a new
## player says that too (it takes the player's name and keeps its colour).
## (A co-op client says it too, from the save's header.)
func _log_loaded(saved: Array, wave: int) -> void:
	for v in villages:
		var old := str(saved[v.id]["name"]) if v.id < saved.size() else v.village_name
		if old != v.village_name:
			log_all(EventLog.Level.INFO, "Village %s is now played as %s" % [old, v.village_name])
	log_all(EventLog.Level.INFO, "Game loaded: wave %d" % wave)


## What keeps the game from being saved now (`NONE`: it can be): only between
## waves, never in the tutorial, a scenario, the title backdrop or on a co-op
## client. Code that decides by the reason asks this, never `save_error`'s words.
func save_block() -> SaveBlock:
	if backdrop != null or tutorial_mode or scenario != null or is_client:
		return SaveBlock.NEVER
	if game_over:
		return SaveBlock.OVER
	if waves.in_progress():
		return SaveBlock.WAVE
	return SaveBlock.NONE


## "" if the game can be saved now, else why not, for the player (`save_block`).
func save_error() -> String:
	match save_block():
		SaveBlock.NEVER:
			return "This game can't be saved"
		SaveBlock.OVER:
			return "The game is over"
		SaveBlock.WAVE:
			return "You can save between waves"
	return ""


## Saves the game under `save_name` (Save... in the settings); "" or why not.
func save_named(save_name: String) -> String:
	var err := save_error()
	if err == "":
		err = SaveGame.save_named(self, save_name)
	if err == "":
		events.debug("game saved as '%s'" % save_name)
		_tell_clients_saved()
	return err


## After each wave (on the next frame: the wave's last enemy is still going):
## the game's autosave. Not in the map editor's test game.
func _autosave() -> void:
	if save_error() != "" or Settings.editor_play or not is_inside_tree():
		return
	var err := SaveGame.autosave(self)
	if err != "":
		hud.toast("Couldn't autosave: %s" % err, UiTheme.BAD)
		return
	hud.toast("Autosaved", UiTheme.MUTED)
	_tell_clients_saved()


func _tell_clients_saved() -> void:
	if networked:
		for v in villages:
			if v != player_village:
				v.toast("The host saved the game", UiTheme.MUTED)


## Leaves this game and loads the save at `path` (single player); "" or why not.
func load_save(path: String) -> String:
	if networked:
		return "A co-op game is resumed from the lobby"
	return SaveGame.start(path)


## The host's answer to placing a building (_try_place): a refusal is told.
func _on_place_answered(r: Dictionary) -> void:
	if not r["ok"]:
		hud.toast(str(r["error"]), UiTheme.BAD)


## What letting a dragged unit go would do (_drop_at): swap posts with
## `partner`, or go to `target`; with neither, nothing.
class DropResult:
	var partner: MilitaryUnit
	var target: MilitaryPost
