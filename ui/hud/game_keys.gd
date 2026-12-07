class_name GameKeys
extends Node
## The game's hotkeys: what each key does in a game, and when it does nothing.
## Every key is an InputMap action (ui/common/hotkeys.gd has the list and F1's
## help). Keys act on the game through commands, like the buttons they mirror,
## and open or close the HUD's panels and screens through the Hud's entry
## points, which know what may be open together. Keys a dialog or screen owns
## (its arrows and Enter, Esc in the library) are its own: the HUD's later
## nodes see a key before this one does.
##
## A node of the HUD's scene (`Hud.game_keys`); it does nothing until `bind`.

var game: Game
var hud: Hud
## H was pressed and is still held: the view stays on the hero every frame.
var follow_hero := false


func _ready() -> void:
	set_process(false)
	set_process_unhandled_key_input(false)


func bind(p_game: Game, p_hud: Hud) -> void:
	game = p_game
	hud = p_hud
	set_process(true)
	set_process_unhandled_key_input(true)


func _process(_delta: float) -> void:
	if follow_hero:
		follow_hero = Input.is_action_pressed(&"view_hero") and not hud.settings.visible
		if follow_hero and game.hero:
			game.camera.focus(game.hero.position)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	if _zoom_key(event) or event.is_echo():
		return
	if event.is_action_pressed(&"toggle_fullscreen"):
		toggle_fullscreen()
	elif event.is_action_pressed(&"ui_cancel"):
		hud.escape()
	elif event.is_action_pressed(&"toggle_pause"):
		hud.toggle_pause()
	elif event.is_action_pressed(&"open_stats"):
		if not hud.settings.visible and not hud.library.visible:
			hud.open_stats()
	elif event.is_action_pressed(&"toggle_map"):
		if not hud.pausing_screen_open():
			hud.toggle_map(not hud.tactical_map.visible)
	elif event.is_action_pressed(&"speed_1"):
		set_speed(1.0)
	elif event.is_action_pressed(&"speed_2"):
		set_speed(2.0)
	elif event.is_action_pressed(&"speed_3"):
		set_speed(4.0)
	elif event.is_action_pressed(&"view_hero"):
		if not hud.settings.visible:
			hud.close_map()
			hud.go_to_hero()
			follow_hero = true
	elif event.is_action_pressed(&"keys_help"):
		hud.toggle_keys_help(not hud.keys_dialog.visible)
	elif event.is_action_pressed(&"screenshot"):
		take_screenshot()
	elif event.is_action_pressed(&"cycle_log_level"):
		cycle_log_level()
	elif hud.settings.visible or hud.end_screen.visible or not _game_key(event):
		return
	get_viewport().set_input_as_handled()


## The keys that act on the game (not while the settings or the game-over
## screen are open). True if `event` was one of them. (Shift ones first: the
## plain action matches with Shift held too.)
func _game_key(event: InputEvent) -> bool:
	if hud.tactical_map.visible and Hotkeys.MAP_CLOSING.any(func(a: StringName) -> bool: return event.is_action_pressed(a)):
		hud.close_map()  # (they need the game's view)
	if event.is_action_pressed(&"view_village"):
		go_to_village()
	elif event.is_action_pressed(&"upgrade"):
		upgrade()
	elif event.is_action_pressed(&"repair_all"):
		repair_all()
	elif event.is_action_pressed(&"repair"):
		repair()
	elif event.is_action_pressed(&"toggle_people"):
		hud.toggle_people(not hud.people_panel.visible)
	elif event.is_action_pressed(&"toggle_market"):
		hud.toggle_market()
	elif event.is_action_pressed(&"next_idle_workplace"):
		next_idle_workplace()
	elif event.is_action_pressed(&"hero_level_up"):
		hero_level_up()
	elif event.is_action_pressed(&"toggle_hero_panel"):
		hud.toggle_hero_panel(not hud.hero_panel.visible)
	elif event.is_action_pressed(&"call_wave"):
		hud.top_bar.call_wave()  # (only while its Call now button is on)
	elif event.is_action_pressed(&"previous_unit"):
		cycle_units(-1)
	elif event.is_action_pressed(&"next_unit"):
		cycle_units(1)
	elif event.is_action_pressed(&"withdraw_unit") and game.selected_unit != null:
		if _do("withdraw_unit", {"unit": game.selected_unit.nid})["ok"]:
			game.deselect()
	else:
		for a: StringName in Hotkeys.HERO_MODES:
			if event.is_action_pressed(a):
				hero_mode(Hotkeys.HERO_MODES[a])
				return true
		return false
	return true


# --- the view ------------------------------------------------------------------------------

## + / -: zoom around the middle of the screen (held down, it goes on); the
## tactical map's view while it is open. True if it was one of them.
func _zoom_key(event: InputEvent) -> bool:
	var f := 0.0
	if event.is_action_pressed(&"zoom_in", true):
		f = Config.CAMERA_KEY_ZOOM
	elif event.is_action_pressed(&"zoom_out", true):
		f = 1.0 / Config.CAMERA_KEY_ZOOM
	if f == 0.0:
		return false
	if hud.tactical_map.visible:
		var step := float(Config.TACTICAL_MAP["key_zoom"])
		hud.tactical_map.zoom_key(step if f > 1.0 else 1.0 / step)
	elif not hud.settings.visible:
		game.camera.zoom_at(get_viewport().get_visible_rect().size / 2.0, f)
	get_viewport().set_input_as_handled()
	return true


## Z: the view moves to the village centre.
func go_to_village() -> void:
	game.events.debug("camera: go to the village")
	game.camera.focus(Iso.tile_to_world(game.player_village.center))


## Tab / Shift+Tab: the next (previous) unit on a post (towers, barracks,
## training grounds), clockwise round the village from the north, is
## selected and the view centred on it. Units walking, downed or in the
## reserve have no post and are left out.
func cycle_units(step: int) -> void:
	var units := posted_units()
	if units.is_empty():
		return
	var i := units.find(game.selected_unit)
	i = (0 if step > 0 else units.size() - 1) if i < 0 else posmod(i + step, units.size())
	var u := units[i]
	game.select_unit(u)
	game.camera.focus(unit_position(u))


## The player's units on a post, clockwise round the village centre (on the
## screen) from the north; units on one post by their number.
func posted_units() -> Array[MilitaryUnit]:
	var units: Array[MilitaryUnit] = game.army.stationed().filter(func(u: MilitaryUnit) -> bool: return is_instance_valid(u.post))
	var c := Iso.tile_to_world(game.player_village.center)
	var angle := func(u: MilitaryUnit) -> float:
		var d := u.post.position - c
		return fposmod(atan2(d.y, d.x) + PI / 2.0, TAU)
	units.sort_custom(func(a: MilitaryUnit, b: MilitaryUnit) -> bool:
		if a.post != b.post:
			return angle.call(a) < angle.call(b)
		return a.id < b.id)
	return units


## Where a unit is seen: its body while it is out (a sortie), else its figure
## on its post.
func unit_position(u: MilitaryUnit) -> Vector2:
	if u.out and is_instance_valid(u.walker) and u.walker is Node2D:
		return (u.walker as Node2D).position
	var r := u.post.unit_rect(u)
	return u.post.position + (r.get_center() if r.has_area() else Vector2.ZERO)


## N: the next workplace without its worker (a farm without a farmer, a camp
## without a forester, a free mine once miners are known), nearest the village
## first, is selected and the view moved there. Nothing if there is none.
func next_idle_workplace() -> void:
	var list := idle_workplaces()
	if list.is_empty():
		return
	var b: Building = list[(list.find(game.selected) + 1) % list.size()]
	game.select(b)
	game.camera.focus(b.position)


func idle_workplaces() -> Array[Building]:
	var v := game.player_village
	var list: Array[Building] = []
	for b in v.buildings():
		if b is Workplace and b.complete and b.working() and not b.tearing_down and (b as Workplace).worker_role() != "" and not is_instance_valid((b as Workplace).worker):
			list.append(b)
	if game.is_unlocked("miner"):
		for o in game.world.map_objects:
			if o is Mine and (o as Mine).is_free() and o.is_found_by(v):
				list.append(o)
	var c := Vector2(v.center)
	list.sort_custom(func(a: Building, b: Building) -> bool: return Vector2(a.tile).distance_squared_to(c) < Vector2(b.tile).distance_squared_to(c))
	return list


# --- the selection ---------------------------------------------------------------------------

## U: the selected unit (on its post, or the reserve card picked in the Army
## tab) gets its upgrade dialog; a selected tower, barracks, gate or wall is
## upgraded (a builder's job in the build queue), like the *Upgrade* button in
## its panel.
func upgrade() -> void:
	var b := game.selected
	var u := game.selected_unit
	if u == null and not (b is Tower or b is Barracks or b is StaticPiece):
		u = hud.army_page.selected_unit
	if u != null:
		if u.upgrade_options().is_empty():
			hud.toast("%s is at its highest level" % u.display_name(), UiTheme.BAD)
		else:
			hud.open_upgrade(u)
		return
	if not (b is Tower or b is Barracks or b is StaticPiece) or b.village != game.player_village:
		return
	if b.level >= b.max_level():
		hud.toast("Already at its highest level", UiTheme.BAD)
		return
	if b.upgrading:
		hud.toast("Upgrade already ordered", UiTheme.BAD)
		return
	if not b.can_upgrade():
		hud.toast("Can't upgrade that now", UiTheme.BAD)
		return
	if not game.economy.can_afford(b.upgrade_cost()):
		hud.toast("Not enough for the upgrade (%s)" % Config.cost_text(b.upgrade_cost()), UiTheme.BAD)
		return
	if _do("upgrade_tower", {"building": b.nid})["ok"]:
		_refresh_selected()


## Q: the selected building is repaired (a ruined hut rebuilt), like the
## *Repair* button in its panel.
func repair() -> void:
	var b := game.selected
	if b == null or b is MapObject or b.village != game.player_village:
		return
	if _do("rebuild_hut" if b is Hut and (b as Hut).ruined else "repair", {"building": b.nid})["ok"]:
		_refresh_selected()


## Shift+Q: Q for every damaged building and destroyed hut of the village, one
## `repair` / `rebuild_hut` command each, nearest to the village centre first (so
## the build queue's age favours the nearest), until the building material runs out.
func repair_all() -> void:
	var v := game.player_village
	var centre := Vector2(v.center)
	var jobs: Array[Building] = []
	for b in v.buildings():
		var h := b as Hut
		if h != null:
			if h.ruined and h.complete:
				jobs.append(b)
		elif not b is Warehouse and b.can_repair():
			jobs.append(b)
	if jobs.is_empty():
		return
	jobs.sort_custom(func(a: Building, b: Building) -> bool: return Vector2(a.tile).distance_to(centre) < Vector2(b.tile).distance_to(centre))
	var n := 0
	for b in jobs:
		var r := game.command("rebuild_hut" if b is Hut else "repair", {"building": b.nid})
		if not r["ok"]:
			if n == 0:
				hud.toast(r["error"], UiTheme.BAD)  # (a scenario's lock, or no material)
				return
			break
		n += 1
	hud.toast("Repairing %d" % n + (" (%d left: not enough material)" % (jobs.size() - n) if n < jobs.size() else ""))
	_refresh_selected()


func _refresh_selected() -> void:
	if game.selected:
		hud.info_panel.reshow()


# --- the hero --------------------------------------------------------------------------------

## Shift+X: the hero's next level at once when she has the XP for it (like the
## *Level up* button in her panel); otherwise nothing happens.
func hero_level_up() -> void:
	var h: Hero = game.hero
	if h == null or h.village != game.player_village or not h.can_level_up():
		return
	if _do("hero_level_up")["ok"]:
		hud.toast("Hero: level %d" % (h.level + 1))


## P / B / E / G / Y / R: the hero switches to that mode now (like her panel's
## mode buttons; a toast says so, since the panel may be closed).
func hero_mode(mode: int) -> void:
	if game.hero == null:
		return
	if _do("hero_mode", {"mode": mode})["ok"]:
		hud.toast("Hero: %s" % Hero.MODE_WORDS[mode])


# --- the game and the window -----------------------------------------------------------------

## 1 / 2 / 3: that game speed (not while a screen that pauses or the game-over
## screen is open).
func set_speed(speed: float) -> void:
	if hud.pausing_screen_open() or hud.end_screen.visible:
		return
	hud.set_speed_index(Game.SPEEDS.find(speed))


## F11: full screen or back.
func toggle_fullscreen() -> void:
	var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)


## F2: a screenshot of the whole window (Screenshot); a toast says where it went.
func take_screenshot() -> void:
	var where := Screenshot.take(get_viewport())
	game.events.debug("screenshot: %s" % (where if where != "" else "failed"))
	if where == "":
		hud.toast("No screenshot: it could not be saved", UiTheme.BAD)
	else:
		hud.toast(("Screenshot downloaded: %s" if OS.has_feature("web") else "Screenshot saved: %s") % where)


## F3: the log level steps on (like the settings' Log level button).
func cycle_log_level() -> void:
	game.events.cycle_level()
	game.events.debug("log level: %s" % game.events.level_name())
	hud.toast("Log: %s" % game.events.level_name())


## Runs a command for the player's village; a refusal shows as a toast.
func _do(type: String, args: Dictionary = {}) -> Dictionary:
	var r := game.command(type, args)
	if not r["ok"]:
		hud.toast(r["error"], UiTheme.BAD)
	return r
