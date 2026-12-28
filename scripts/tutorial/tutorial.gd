class_name Tutorial
extends Node
## The guided tutorial (docs/tutorial-design.md, part A): a first game on a
## fixed map, one instruction at a time. A card (top left) says what to do, a
## highlight points at it, and a step ends when the player has done it (checked
## every POLL real seconds; nothing is blocked meanwhile). Afterwards the same
## map goes on as a normal endless game.
##
## While it runs: waves wait to be called (wave 1 by the player in step 6,
## wave 2 by the tutorial after step 10, both from Config.TUTORIAL_WAVES), corpses
## don't rot, and the village starts small (Config.TUTORIAL_*).

signal step_started(index: int)
## The tutorial is over: `played_on` (a normal game goes on) or back to the title.
signal finished(played_on: bool)

## Real seconds between two looks at the step's goal.
const POLL := 0.25
const CardScene := preload("res://ui/tutorial/tutorial_card.tscn")
const SkipScene := preload("res://ui/tutorial/skip_dialog.tscn")
const HighlightScene := preload("res://ui/common/highlight.tscn")

var game: Game
## Running: steps are shown and checked (false once finished or skipped).
var active := false
## Index into `steps` (0-based; the card says "Step index + 1 of N").
var step := -1
var steps: Array[Dictionary] = []
## The spots the steps point at (picked by the road the waves take, RoadSpots).
var spots: RoadSpots
var tower_tile := Vector2i(-1, -1)
var farm_tile := Vector2i(-1, -1)
var barracks_tile := Vector2i(-1, -1)
## Where the tutorial waves appear (a road tile), and their road to the gate.
var spawn_tile := Vector2i(-1, -1)
var route: Array[Vector2i] = []

var _poll := 0.0
## Real seconds to the next card after a step is done (< 0: not done yet).
var _next_in := -1.0
## What step 8 noted when it began: the hero's XP and level.
var _mark_xp := 0.0
var _mark_level := 0
## What step 11 noted when it began: every unit's kind and level, by instance
## id (a unit may die and be freed meanwhile).
var _unit_marks: Dictionary[int, _UnitMark] = {}
var _tab := Dock.NO_TAB
var _corpses_placed := false
## The player's difficulty, put back when the tutorial goes (once prepare set its own).
var _old_difficulty := Settings.Difficulty.NORMAL
var _restore_difficulty := false

var highlight: TutorialHighlight
var card: TutorialCard
var skip_dialog: TutorialSkipDialog


## Idle until start.
func _ready() -> void:
	set_process(false)


## Before the world is made: the map, the difficulty, the small village.
func prepare(p_game: Game) -> void:
	game = p_game
	game.map_seed = Config.TUTORIAL_SEED
	game.map_type = Config.TUTORIAL_MAP_TYPE
	game.disable_fog = false
	game.start_resources = Config.tutorial_resources()
	game.start_civilians.assign(Config.TUTORIAL_CIVILIANS)
	game.start_buildings.assign(Config.TUTORIAL_BUILDINGS)
	_old_difficulty = Settings.difficulty
	_restore_difficulty = true
	Settings.difficulty = Settings.difficulty_of(Config.TUTORIAL_DIFFICULTY)


func _exit_tree() -> void:
	if _restore_difficulty:
		Settings.difficulty = _old_difficulty


## Once the game is set up (villages, HUD): waves wait, the hero rests, the card shows.
func start() -> void:
	active = true
	set_process(true)
	game.waves.hold = true
	game.corpses.rot = false
	game.hero.set_mode(Hero.Mode.REST)
	_pick_spots()
	for w in Config.TUTORIAL_WAVES:
		game.waves.scripted.append({"kinds": w, "spawn": spawn_tile})
	for t in [tower_tile, farm_tile, barracks_tile]:
		if t != Vector2i(-1, -1):
			game.fog.reveal(Vector2(t), 2.5, game.player_village.id)
	_build_steps()
	highlight = HighlightScene.instantiate()
	game.hud.add_layer(highlight, true)  # (before the skip dialog: it goes over it)
	highlight.bind(game)
	Layout.bleed(highlight)  # (it draws at screen positions: the whole screen)
	card = CardScene.instantiate()
	game.hud.add_layer(card, false)
	card.bind(game.hud)
	card.go_pressed.connect(_on_go)
	card.skip_pressed.connect(open_skip_dialog)
	card.finish_pressed.connect(finish)
	card.visible = true
	skip_dialog = SkipScene.instantiate()
	game.hud.add_layer(skip_dialog, true)
	skip_dialog.finish_pressed.connect(finish)
	game.hud.set_dock_open(false)  # (the first thing to tap: open it)
	game.events.debug("tutorial: tower %s, farm %s, barracks %s, waves from %s" % [tower_tile, farm_tile, barracks_tile, spawn_tile])
	_begin(0)


# --- the spots ----------------------------------------------------------------------

## The waves' road: from the edge spawn nearest to the village (by road), the
## last Config.TUTORIAL_SPAWN_DISTANCE tiles before the gate. The watchtower
## and the barracks go by that road (Config.TUTORIAL_TOWER_ROAD,
## TUTORIAL_BARRACKS_ROAD), the farm on the nearest free spot by the village.
func _pick_spots() -> void:
	spots = RoadSpots.new(game)
	if not spots.pick_route(Config.TUTORIAL_SPAWN_DISTANCE, Config.TUTORIAL_SEED):
		return
	route = spots.route
	spawn_tile = spots.spawn_tile
	var tower_road := Config.TUTORIAL_TOWER_ROAD
	tower_tile = Config.TUTORIAL_TOWER_TILE if Config.TUTORIAL_TOWER_TILE != Vector2i(-1, -1) else spots.by_road("watchtower", tower_road.x, tower_road.y, [])
	var taken: Array[Vector2i] = [tower_tile]
	farm_tile = Config.TUTORIAL_FARM_TILE
	if farm_tile == Vector2i(-1, -1):
		farm_tile = spots.near_village("farm", taken)
	if farm_tile != Vector2i(-1, -1):
		taken.append_array(Building.footprint(farm_tile, BuildingData.find("farm").size))
	var barracks_road := Config.TUTORIAL_BARRACKS_ROAD
	barracks_tile = Config.TUTORIAL_BARRACKS_TILE if Config.TUTORIAL_BARRACKS_TILE != Vector2i(-1, -1) \
			else spots.by_road("barracks", barracks_road.x, barracks_road.y, taken)


## The spot to mark for `kind` (RoadSpots.spot).
func _spot(kind: StringName, picked: Vector2i) -> Vector2i:
	return spots.spot(kind, picked) if spots else picked


# --- the steps ----------------------------------------------------------------------

## Each step: "title", "text", "start" (optional), "ready" (optional: the
## card waits for it, showing "wait_text"), "done" -> bool and "point"
## -> {"hud": [ControlRefs, the first visible one is outlined], "tab": the
## Dock.Tab to open, "tiles": map tiles to mark, "explore": true to explore
## them (a spot to build on)}. "point" is polled and changes nothing itself
## (_point does). See docs/tutorial-design.md §3.3.
func _build_steps() -> void:
	steps = [
		{"title": "Welcome!",
			"text": "This is your village. Enemies come in waves: keep them out. A few short steps show you how.",
			"button": "Let's go",
			"done": func() -> bool: return false,  # (the button goes on)
			"point": func() -> Dictionary: return {}},
		{"title": "Build a watchtower",
			"text": "Enemies come along the roads. Build a watchtower on the marked spot by the road: open the menu, Build tab, Watchtower, then tap the spot.",
			"done": func() -> bool: return not _towers().is_empty(),
			"point": func() -> Dictionary: return _place_point("watchtower", _spot("watchtower", tower_tile))},
		{"title": "Your builder at work",
			"text": "Your builder walks there and builds it. Villagers do their work on their own.",
			"done": func() -> bool: return _towers().any(func(t: Tower) -> bool: return t.complete),
			"point": func() -> Dictionary: return {"tiles": _first_tiles(_towers())}},
		{"title": "Man the tower",
			"text": "Recruit an archer (Army tab) and drag it onto the tower.",
			"done": func() -> bool: return _towers(true).any(func(t: Tower) -> bool: return t.garrison != null and t.garrison.state == MilitaryUnit.State.STATIONED),
			"point": func() -> Dictionary: return _unit_point("archer", _towers())},
		{"title": "Food",
			"text": "Villagers need to eat. Place a farm on the marked field, then recruit a farmer to work it. The top bar shows your food and how it changes per minute.",
			"done": func() -> bool: return _farms().any(func(f: Farm) -> bool: return f.complete and f.worker != null),
			"point": _farm_point},
		{"title": "The first wave",
			"text": "Ready? Start the first wave now with Call now: calling early pays bonus gold.",
			"done": func() -> bool: return game.waves.wave >= 1,
			"point": func() -> Dictionary: return {"hud": [ControlRef.new(ControlRef.Kind.CALL)]}},
		{"title": "Gatherers", "id": "gatherers",
			"ready": func() -> bool: return game.corpses.count() > 0 or game.player_village.corpses_delivered > 0,
			"wait_text": "Here they come! Watch your archer on the tower.",
			"text": "Enemies leave corpses. A gatherer brings them home for gold and food. Recruit one in the Village tab.",
			"done": func() -> bool: return game.population.count("gatherer") > 0 and game.player_village.corpses_delivered > 0,
			"point": func() -> Dictionary:
				if game.population.count("gatherer") > 0:
					return {}
				return {
					"hud": ControlRef.in_dock(Dock.Tab.VILLAGE, ControlRef.new(ControlRef.Kind.VILLAGER, &"gatherer")),
					"tab": Dock.Tab.VILLAGE,
				}},
		{"title": "Your hero",
			"text": "This is your hero. Tap her in the top bar and send her exploring: she uncovers the fog and earns XP.",
			"start": _mark_hero,
			"done": func() -> bool: return game.hero.mode == Hero.Mode.EXPLORE and (game.hero.xp > _mark_xp or game.hero.level > _mark_level),
			"point": func() -> Dictionary:
				if game.hero.mode == Hero.Mode.EXPLORE:
					return {}
				return {"hud": ControlRef.in_hero_panel(Hero.Mode.EXPLORE)}},
		{"title": "Hero levels",
			"text": "She has enough XP for a level: more HP and a harder sword. Level her up.",
			"start": _keep_xp_topped_up,
			"done": func() -> bool: return game.hero.level >= 1,
			"point": func() -> Dictionary:
				return {"hud": [ControlRef.new(ControlRef.Kind.HERO_LEVEL), ControlRef.new(ControlRef.Kind.HERO)]}},
		{"title": "Barracks", "id": "barracks",
			"text": "Barracks send their units out to fight what comes near. Build one by the road and station a shield bearer.",
			"done": func() -> bool: return game.army.units.any(func(u: MilitaryUnit) -> bool: return u.post is Barracks and u.state == MilitaryUnit.State.STATIONED),
			"point": _barracks_point},
		{"title": "Unit levels",
			"text": "Units get better with levels. Tap one and promote it with gold. (Later, training grounds let the hero pass on her XP to a unit instead.)",
			"start": _mark_units,
			"done": _unit_promoted,
			"point": _promote_point},
		{"title": "Tower upgrades",
			"text": "Towers can be upgraded too: tap the watchtower and upgrade it. Your builder does the work.",
			"done": func() -> bool: return _towers(true).any(func(t: Tower) -> bool: return t.level >= 2),
			"point": func() -> Dictionary: return {"tiles": _first_tiles(_towers())}},
		{"title": "Well done!",
			"text": "That's all you need. Waves get bigger and new enemies show up. Survive as long as you can!",
			"done": func() -> bool: return false,
			"point": func() -> Dictionary: return {}},
	]


## Placing a `kind`: its Build entry (until placing), and the footprint at
## `anchor` marked and explored; none when no spot was picked.
func _place_point(kind: StringName, anchor: Vector2i) -> Dictionary:
	var tiles: Array[Vector2i] = []
	if anchor != Vector2i(-1, -1):
		tiles = Building.footprint(anchor, BuildingData.find(kind).size)
	var placing := game.mode == Game.Mode.BUILD and game.build_kind == kind
	return {
		"hud": [] if placing else ControlRef.in_dock(Dock.Tab.BUILD, ControlRef.new(ControlRef.Kind.BUILDING, kind)),
		"tab": Dock.Tab.BUILD,
		"tiles": tiles,
		"explore": true,
	}


## Manning `posts`: the recruit entry for `kind`, the reserve while a unit
## waits there, nothing in the dock while one walks to its post.
func _unit_point(kind: StringName, posts: Array) -> Dictionary:
	var tiles := _first_tiles(posts)
	if not game.army.reserve().is_empty():
		return {
			"hud": ControlRef.in_dock(Dock.Tab.ARMY, ControlRef.new(ControlRef.Kind.RESERVE)),
			"tab": Dock.Tab.ARMY,
			"tiles": tiles,
		}
	if not game.army.walking().is_empty():
		return {"tiles": tiles}
	return {
		"hud": ControlRef.in_dock(Dock.Tab.ARMY, ControlRef.new(ControlRef.Kind.RECRUIT, kind)),
		"tab": Dock.Tab.ARMY,
		"tiles": tiles,
	}


func _farm_point() -> Dictionary:
	var farms := _farms()
	if farms.is_empty():
		return _place_point("farm", _spot("farm", farm_tile))
	if game.population.count("farmer") == 0:
		return {
			"hud": ControlRef.in_dock(Dock.Tab.VILLAGE, ControlRef.new(ControlRef.Kind.VILLAGER, &"farmer")),
			"tab": Dock.Tab.VILLAGE,
			"tiles": _first_tiles(farms),
		}
	return {"tiles": _first_tiles(farms)}


func _barracks_point() -> Dictionary:
	var bs := _barracks()
	if bs.is_empty():
		return _place_point("barracks", _spot("barracks", barracks_tile))
	return _unit_point("shield_bearer", bs)


## Step 11: every unit stationed on a post (its figure, not the post); with
## none, the reserve while a unit waits there; with no unit at all, the Army tab.
func _promote_point() -> Dictionary:
	var on_posts := game.army.stationed().filter(func(u: MilitaryUnit) -> bool:
		return is_instance_valid(u.post) and u.post.unit_rect(u).has_area())
	if not on_posts.is_empty():
		return {"units": on_posts}
	if not game.army.reserve().is_empty():
		return {"hud": ControlRef.in_dock(Dock.Tab.ARMY, ControlRef.new(ControlRef.Kind.RESERVE)), "tab": Dock.Tab.ARMY}
	return {"hud": ControlRef.in_dock(Dock.Tab.ARMY)}


## Step 11: every unit's kind and level now; done when one has gone up.
func _mark_units() -> void:
	_unit_marks.clear()
	for u in game.army.units:
		_unit_marks[u.get_instance_id()] = _UnitMark.new(u)


func _unit_promoted() -> bool:
	for u in game.army.units:
		var m: _UnitMark = _unit_marks.get(u.get_instance_id())
		if m != null and (u.kind != m.kind or u.level > m.level):
			return true
	return false


## The player's watchtowers; `walls`: the wall towers too (they can be
## manned and upgraded the same way).
func _towers(walls := false) -> Array:
	return game.player_village.buildings().filter(func(b: Building) -> bool: return b is Watchtower or (walls and b is Tower and b.barrier != null))


func _farms() -> Array:
	return game.player_village.buildings().filter(func(b: Building) -> bool: return b is Farm)


func _barracks() -> Array:
	return game.player_village.buildings().filter(func(b: Building) -> bool: return b is Barracks)


func _first_tiles(list: Array) -> Array[Vector2i]:
	return (list[0] as Building).tiles() if not list.is_empty() else [] as Array[Vector2i]


## Step 8: the hero's XP and level now; done when either has gone up.
func _mark_hero() -> void:
	_mark_xp = game.hero.xp
	_mark_level = game.hero.level


## Step 9: tops her XP up now and again whenever she changes: she may be down
## when the step begins, or lose or spend her XP before she levels up.
func _keep_xp_topped_up() -> void:
	game.hero.changed.connect(_top_up_xp)
	_top_up_xp()


## The hero gets the XP her first level costs, if she has less.
func _top_up_xp() -> void:
	var h := game.hero
	if active and h.level == 0 and not h.dead and h.xp < h.level_up_cost():
		h.xp = h.level_up_cost()
		h.changed.emit()


func _begin(i: int) -> void:
	step = i
	_next_in = -1.0
	_tab = Dock.NO_TAB
	var s: Dictionary = steps[i]
	if s.has("start"):
		(s["start"] as Callable).call()
	card.show_step(i, steps.size(), s["title"], s["text"], str(s.get("button", "")))
	game.events.debug("tutorial step %d: %s" % [i + 1, s["title"]])
	_poll = 0.0
	_point()
	step_started.emit(i)


func _process(delta: float) -> void:
	var over := game.game_over
	card.visible = not over
	highlight.visible = not over
	if over:
		return
	game.waves.call_locked = game.waves.wave >= 1  # (the tutorial starts wave 2)
	var real := delta / maxf(Engine.time_scale, 0.001)
	if _next_in >= 0.0:
		_next_in -= real
		if _next_in < 0.0:
			var next: Dictionary = steps[step + 1]
			if next.has("ready") and not (next["ready"] as Callable).call():
				_next_in = 0.0  # (keeps waiting: step 7 comes with the first corpse)
				card.text_label.text = str(next.get("wait_text", card.text_label.text))
				if next.get("id") == "gatherers":
					_corpse_fallback()
			else:
				_begin(step + 1)
		return
	_poll -= real
	if _poll > 0.0:
		return
	_poll = POLL
	if steps[step].get("id") == "gatherers":
		_corpse_fallback()
	if (steps[step]["done"] as Callable).call():
		_step_done()
	else:
		_point()


func _step_done() -> void:
	card.show_done()
	highlight.clear()
	Sfx.play("chime", 0.0)
	game.events.debug("tutorial step %d done" % (step + 1))
	if steps[step].get("id") == "barracks":
		game.waves.start_now()  # wave 2, for the barracks
	_next_in = Config.TUTORIAL_STEP_PAUSE


## Updates the highlight; opens the dock on the step's tab when that changes
## (folded, the tab is picked and the highlight points at the dock's button);
## explores a spot to build on once, when its mark appears or moves there.
func _point() -> void:
	var p: Dictionary = (steps[step]["point"] as Callable).call()
	var tab: int = p.get("tab", Dock.NO_TAB)
	if tab != Dock.NO_TAB and tab != _tab:
		game.hud.show_tab(tab as Dock.Tab, game.hud.dock_open())
	_tab = tab
	var target: Control = null
	for ref: ControlRef in p.get("hud", []):
		var c := game.hud.control_for(ref)
		if c and c.is_visible_in_tree():
			target = c
			break
	if target and target != highlight.target:
		game.hud.scroll_to(target)  # (once: the player may scroll away)
	var tiles: Array[Vector2i] = []
	tiles.assign(p.get("tiles", []))
	if p.get("explore", false) and tiles != highlight.tiles:
		RoadSpots.reveal(game, tiles)
	var units: Array[MilitaryUnit] = []
	units.assign(p.get("units", []))
	highlight.point_at(target, game.hud.dock_clip(target), tiles, units)


## The gatherers' step needs corpses: if wave 1 is over and left none (the goblins got
## through), two goblin corpses lie by the tower.
func _corpse_fallback() -> void:
	var w := game.waves
	if _corpses_placed or w.in_progress() or w.wave < 1 or game.corpses.count() > 0 or game.player_village.corpses_delivered > 0:
		return
	_corpses_placed = true
	var at := Vector2(tower_tile if not route.is_empty() else game.player_village.center)
	if not route.is_empty():
		at = Vector2(route[maxi(0, route.size() - 1 - Config.TUTORIAL_CORPSE_ROAD)])
	for k in 2:
		game.corpses.spawn("goblin", w.wave, at + Vector2(0.3 * k, -0.2 * k))


# --- the card ---------------------------------------------------------------------

## A step's button (the welcome's "Let's go"): straight on to the next step.
func _on_go() -> void:
	if active and step + 1 < steps.size() and steps[step].has("button"):
		_begin(step + 1)


func open_skip_dialog() -> void:
	skip_dialog.open_dialog()


# --- the end --------------------------------------------------------------------------

## Over, finished or skipped: a normal game goes on from the next wave
## (`play_on`), or back to the title.
func finish(play_on: bool) -> void:
	if not active:
		return
	active = false
	set_process(false)
	game.tutorial_mode = false
	game.waves.hold = false
	game.waves.call_locked = false
	game.waves.scripted.clear()
	game.corpses.rot = true
	for c in [card, highlight, skip_dialog]:
		if is_instance_valid(c):
			c.queue_free()
	game.events.debug("tutorial over (%s)" % ("play on" if play_on else "back to title"))
	finished.emit(play_on)
	if not play_on:
		game.go_to_title()


## A unit's kind and level when step 11 began.
class _UnitMark:
	var kind: StringName
	var level: int

	func _init(u: MilitaryUnit) -> void:
		kind = u.kind
		level = u.level
