extends "res://tests/bot_base.gd"
## Headless test of placing buildings with a mouse and with a finger: one
## building per pick (build mode ends once it's placed), the Build entry
## toggles, the big Cancel button, touch's preview with Build / Cancel beside
## it, dragging an entry onto the map (a finger's building shows above it),
## and Android's back button. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/build_bot.tscn
## Also the portrait bottom sheet: at most half the screen, its entries
## scroll by finger from anywhere (a scroll is no tap), and its handle drags.
## And the camera forgets its pointers when the window loses focus, the app is
## paused or the OS cancels a touch: no stale pinch, stuck drag or cancelled tap.
## And a phone's camera cutout: the HUD keeps clear of it (Layout.insets), and
## a freed registered control drops out of Layout's lists.
## And every building kind's data names a script that makes a Building
## (BuildingData.script_class), and only a kind that can't be ordered is placed by the map;
## the Build tab's kinds and places (BuildingData.dock_order) fit.
## And the village's barriers (gates, walls, wall towers) carry a BarrierPart, nothing else does.
## Exits 0 when every check passes.

var hud: Hud
var _touch := false


func _run() -> void:
	_script_classes()
	get_window().size = Vector2i(1280, 720)
	get_viewport().size = Vector2i(1280, 720)
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = 4242  # (the same map every run)
	add_child(game)
	await frames(3)
	hud = game.hud
	for r in ["gold", "materials", "food"]:
		game.economy.add(r, 5000)
	await _mouse()
	await _touch_preview()
	await _drag()
	await _back_button()
	await _camera_lost_pointers()
	hud.set_dock_open(true)
	await frames(12)
	await _wheel_over_dock("landscape")
	await _sheet()
	await _cutout()
	await _game_over_toggle()
	_barrier_parts()
	Layout.touch = false
	finish()


## Every kind's script_class loads and extends Building, and its building is of that kind's class.
## The Build tab offers only kinds the player can order, every one of a normal
## game among them, each at a place of its own.
func _script_classes() -> void:
	var places: Dictionary[int, StringName] = {}
	for id in BuildingData.ids():
		var d := BuildingData.find(id)
		check(d.script_class != null, "%s names no script_class" % id)
		if d.script_class == null:
			continue
		var b := d.new_building()
		check(b != null, "%s's script_class %s doesn't extend Building" % [id, d.script_class.resource_path])
		if b != null:
			b.free()
		check(not (d.buyable and d.piece), "%s is a village piece the player can buy" % id)
		check(not d.barrier or d.piece, "%s is a barrier but no village piece" % id)
		check(d.buyable or d.dock_order == 0, "%s is in the Build tab but can't be ordered" % id)
		check(not d.buyable or d.campaign or d.dock_order > 0, "%s can be ordered but isn't in the Build tab" % id)
		if d.dock_order > 0:
			var other: StringName = places.get(d.dock_order, &"")
			check(other == &"", "%s and %s have the same place in the Build tab" % [id, other])
			places[d.dock_order] = id


## Every building whose data says `barrier` has its BarrierPart, the rest none;
## each barrier kind stands in the village.
func _barrier_parts() -> void:
	var kinds: Dictionary[StringName, bool] = {}
	for b: Building in game.world.buildings:
		var d := b.building_data()
		var want := d != null and d.barrier
		check((b.barrier != null) == want, "%s %s a BarrierPart" % [b.label(), "lacks" if want else "has"])
		if b.barrier != null:
			kinds[b.kind] = true
	for id in BuildingData.ids():
		if BuildingData.find(id).barrier:
			check(kinds.has(id), "a %s in the village carries a BarrierPart" % id)


# --- input, as a mouse or as a finger (touch emulated as mouse, as Godot does) ---

func use_touch(on: bool) -> void:
	_touch = on
	if on:
		var t := InputEventScreenTouch.new()
		t.pressed = false
		t.position = Vector2(-50, -50)
		get_viewport().push_input(t)
	else:
		Layout.touch = false
	await frames(1)


func mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.device = InputEvent.DEVICE_ID_EMULATION if _touch else 0
	get_viewport().push_input(e, true)


func motion(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.device = InputEvent.DEVICE_ID_EMULATION if _touch else 0
	get_viewport().push_input(e, true)


func tap(pos: Vector2) -> void:
	mouse(pos, true)
	await frames(1)
	mouse(pos, false)
	await frames(2)


## Press `from`, move in steps to `to`, let go.
func drag(from: Vector2, to: Vector2) -> void:
	mouse(from, true)
	await frames(1)
	for i in range(1, 11):
		motion(from.lerp(to, i / 10.0))
		await frames(1)
	mouse(to, false)
	await frames(2)


func center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


## The screen position of tile `t` (its middle), the camera centred near it.
func on_screen(t: Vector2i) -> Vector2:
	return game.camera.world_to_screen(Iso.to_world(t))


func spot(kind: String, avoid: Array[Vector2i] = []) -> Vector2i:
	var c := game.player_village.center
	var best := Vector2i(-1, -1)
	var best_d := INF
	for dy in range(-10, 11):
		for dx in range(-10, 11):
			var t := c + Vector2i(dx, dy)
			var d := Vector2(t).distance_to(Vector2(c))
			if d >= best_d or game.construction.placement_error(kind, t) != "":
				continue
			var near := false
			for a in avoid:
				near = near or maxi(absi(a.x - t.x), absi(a.y - t.y)) <= 2
			if not near:
				best_d = d
				best = t
	return best


func built_at(kind: String, t: Vector2i) -> bool:
	return game.player_village.buildings().any(func(b: Building) -> bool: return b.kind == kind and b.tile == t)


func count(kind: String) -> int:
	return game.player_village.buildings().filter(func(b: Building) -> bool: return b.kind == kind).size()


func open_build_tab() -> void:
	hud.show_tab(Dock.Tab.BUILD)
	await frames(2)
	hud.scroll_to(hud.build_page.buttons["watchtower"])
	await frames(2)


# --- the parts -------------------------------------------------------------------

func _mouse() -> void:
	print("-- with a mouse")
	await use_touch(false)
	await open_build_tab()
	var button: Button = hud.build_page.buttons["watchtower"]
	await tap(center(button))
	check(game.mode == Game.Mode.BUILD and game.build_kind == "watchtower", "the Build entry picks the watchtower")
	var cb := hud.mode_controls.cancel_button
	var vp := get_viewport().get_visible_rect()
	var r := cb.get_global_rect()
	check(cb.is_visible_in_tree() and vp.encloses(r) and r.size.x >= 160.0 and r.size.y >= 60.0 and r.position.y > vp.size.y * 0.7, "a big Cancel button in the bottom corner (%s)" % str(r))
	check(not hud.dock.panel.get_global_rect().intersects(r), "beside the sidebar, not over it")
	await tap(center(button))
	check(game.mode == Game.Mode.NONE and not cb.visible, "tapping the entry again puts it away")
	await tap(center(button))
	await tap(center(cb))
	check(game.mode == Game.Mode.NONE, "Cancel puts it away")
	var t := spot("watchtower")
	game.camera.focus(Iso.to_world(t))
	await frames(2)
	await tap(center(button))
	await tap(on_screen(t))
	check(built_at("watchtower", t), "a click on the map builds it there at once %s" % str(t))
	check(game.mode == Game.Mode.NONE and game.build_kind == "", "and build mode ends: the next click builds nothing")
	var n := count("watchtower")
	await tap(on_screen(t + Vector2i(3, 0)))
	check(count("watchtower") == n, "a click afterwards just selects")


func _touch_preview() -> void:
	print("-- with a finger: preview, then Build")
	await use_touch(true)
	check(Layout.touch, "a touch is noticed")
	await open_build_tab()
	var button: Button = hud.build_page.buttons["watchtower"]
	var taken: Array[Vector2i] = []
	for b in game.player_village.buildings():
		taken.append(b.tile)
	var t1 := spot("watchtower", taken)
	taken.append(t1)
	var t2 := spot("watchtower", taken)
	game.camera.focus((Iso.to_world(t1) + Iso.to_world(t2)) / 2.0)
	await frames(2)
	await tap(center(button))
	var n := count("watchtower")
	await tap(on_screen(t1))
	check(count("watchtower") == n and game.pending_tile == t1 and game.mode == Game.Mode.BUILD, "the first tap only shows it there %s" % str(t1))
	var bar := hud.mode_controls.place_bar
	await frames(2)
	var vp := get_viewport().get_visible_rect()
	check(bar.is_visible_in_tree() and vp.encloses(bar.get_global_rect()) and not hud.mode_controls.build_button.disabled, "with Build / Cancel beside it, on screen")
	check(bar.get_global_rect().position.y > on_screen(t1).y, "under the building")
	await tap(on_screen(t2))
	check(game.pending_tile == t2 and count("watchtower") == n, "a tap elsewhere moves it %s" % str(t2))
	var before := bar.position
	game.camera.focus(game.camera.position + Vector2(60, 40))
	await frames(2)
	check(bar.position != before, "Build / Cancel follow it when the map moves")
	await tap(center(hud.mode_controls.build_button))
	check(built_at("watchtower", t2) and game.mode == Game.Mode.NONE and not bar.visible, "Build builds it, and build mode ends")
	taken.append(t2)
	var t3 := spot("watchtower", taken)
	game.camera.focus(Iso.to_world(t3))
	await frames(2)
	await tap(center(button))
	await tap(on_screen(t3))
	await tap(on_screen(t3))
	check(built_at("watchtower", t3) and game.mode == Game.Mode.NONE, "a second tap on the building builds it too")
	game.camera.focus(Iso.to_world(game.player_village.center))
	await frames(2)
	await tap(center(button))
	await tap(on_screen(game.player_village.center))
	check(game.pending_tile == game.player_village.center and hud.mode_controls.build_button.disabled and hud.mode_controls.hint_label.text != "", "a spot it can't go: Build is off, the hint says why (%s)" % hud.mode_controls.hint_label.text)
	await tap(on_screen(game.player_village.center))
	check(game.mode == Game.Mode.BUILD, "tapping it again builds nothing")
	await tap(center(hud.mode_controls.no_button))
	check(game.mode == Game.Mode.NONE and not bar.visible, "its ✕ cancels")


func _drag() -> void:
	print("-- dragging from the Build tab")
	for finger in [false, true]:
		await use_touch(finger)
		await open_build_tab()
		var taken: Array[Vector2i] = []
		for b in game.player_village.buildings():
			taken.append(b.tile)
		var t := spot("watchtower", taken)
		game.camera.focus(Iso.to_world(t))
		await frames(2)
		var to := on_screen(t) + (Vector2(0, Config.DRAG_LIFT) if finger else Vector2.ZERO)
		var n := count("watchtower")
		await drag(center(hud.build_page.buttons["watchtower"]), to)
		var how := "a finger (the building shows above it)" if finger else "a mouse"
		check(built_at("watchtower", t) and count("watchtower") == n + 1, "%s: dragged onto the map and let go, it's built there %s" % [how, str(t)])
		check(game.mode == Game.Mode.NONE and not game.build_drag, "%s: and build mode ends" % how)
	await use_touch(false)
	await open_build_tab()
	var n2 := count("watchtower")
	var b: Button = hud.build_page.buttons["watchtower"]
	var map_pos := Vector2(300, 400)
	mouse(center(b), true)
	await frames(1)
	for i in range(1, 6):
		motion(center(b).lerp(map_pos, i / 5.0))
		await frames(1)
	check(game.mode == Game.Mode.BUILD and game.build_drag, "while dragged, it's being placed")
	for i in range(1, 6):
		motion(map_pos.lerp(center(b), i / 5.0))
		await frames(1)
	mouse(center(b), false)
	await frames(2)
	check(count("watchtower") == n2 and game.mode == Game.Mode.NONE, "let go over the sidebar: put away")
	var inside := center(b) + Vector2(0, 30)
	await drag(center(b), inside)
	check(game.mode == Game.Mode.NONE and count("watchtower") == n2, "a drag inside the sidebar (scrolling) doesn't pick it")


func _back_button() -> void:
	print("-- Android's back button")
	game.begin_build("farm")
	check(not get_tree().quit_on_go_back, "while placing, back doesn't quit")
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.mode == Game.Mode.NONE, "back cancels placing")
	check(get_tree().quit_on_go_back, "and quits as before once nothing is being placed")


func screen_touch(index: int, pos: Vector2, pressed: bool, canceled := false) -> void:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = pos
	t.pressed = pressed
	t.canceled = canceled
	get_viewport().push_input(t, true)


## One finger drags from `from` to `to` (its touch, and the mouse Godot makes of it).
func finger_drag(from: Vector2, to: Vector2) -> void:
	screen_touch(0, from, true)
	await drag(from, to)
	screen_touch(0, to, false)
	await frames(1)


func _camera_lost_pointers() -> void:
	print("-- the camera after focus loss, a pause and a cancelled touch")
	var cam := game.camera
	var taps: Array[int] = [0]
	var count_tap := func(_w: Vector2) -> void: taps[0] += 1
	cam.tapped.connect(count_tap)
	var a := Vector2(560, 380)
	var b := Vector2(700, 300)
	for what: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED]:
		await use_touch(true)
		cam.focus(Iso.to_world(game.player_village.center))
		await frames(2)
		screen_touch(0, a, true)
		screen_touch(1, b, true)
		mouse(a, true)
		await frames(1)
		# Both releases are lost.
		cam.notification(what)
		var p0 := cam.position
		await finger_drag(a, b)
		check(cam.position.distance_to(p0 + (a - b) / cam.zoom) < 2.0, "notification %d: the stale fingers are forgotten, one finger pans" % what)
		await use_touch(false)
		mouse(a, true)
		await frames(1)
		# The release went elsewhere.
		cam.notification(what)
		p0 = cam.position
		for i in range(1, 6):
			var e := InputEventMouseMotion.new()
			e.position = a.lerp(b, i / 5.0)
			e.global_position = e.position
			get_viewport().push_input(e, true)
			await frames(1)
		check(cam.position == p0, "notification %d: a lost mouse release doesn't pan on hover" % what)
		mouse(b, false)
		await frames(1)
	await use_touch(true)
	# A finger whose release is lost.
	screen_touch(1, b, true)
	screen_touch(0, a, true)
	mouse(a, true)
	await frames(1)
	taps[0] = 0
	# Godot sends the mouse release it makes of a cancelled touch before the touch.
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = a
	e.global_position = a
	e.canceled = true
	e.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(e, true)
	screen_touch(0, a, false, true)
	await frames(2)
	check(taps[0] == 0, "a cancelled touch is no tap")
	var p1 := cam.position
	await finger_drag(a, b)
	check(cam.position.distance_to(p1 + (a - b) / cam.zoom) < 2.0, "after a cancelled touch one finger pans")
	cam.tapped.disconnect(count_tap)
	await use_touch(false)


## Every control under `n` that isn't a button lets the mouse through; buttons pass it on.
func _blockers(n: Node, out: Array[String]) -> Array[String]:
	for k in n.get_children():
		if k is Control and k.is_visible_in_tree():
			var f: int = k.mouse_filter
			if (k is BaseButton and f != Control.MOUSE_FILTER_PASS) or (not k is BaseButton and f == Control.MOUSE_FILTER_STOP):
				out.append("%s %s" % [k.get_class(), k.name])
		_blockers(k, out)
	return out


func sheet_h() -> float:
	return -hud.dock.panel.offset_top


## Drags the handle (or `at`) by `dy` px in `steps` frames, then lets go.
func drag_handle(dy: float, steps: int, at := Vector2(-1, -1)) -> void:
	var from := center(hud.dock.handle) if at == Vector2(-1, -1) else at
	mouse(from, true)
	await frames(1)
	for i in range(1, steps + 1):
		motion(from + Vector2(0, dy * i / steps))
		await frames(1)
	mouse(from + Vector2(0, dy), false)
	await frames(12)  # (it glides into place)


func _sheet() -> void:
	print("-- the portrait sheet")
	game.cancel_mode()
	await use_touch(true)
	for sz in [Vector2i(400, 640), Vector2i(720, 1280), Vector2i(600, 800)]:
		get_window().size = sz
		get_viewport().size = sz
		await frames(4)
		hud.set_dock_open(true)
		for tab: Dock.Tab in hud.dock.pages:
			var tab_name: String = Dock.Tab.find_key(tab)
			hud.show_tab(tab)
			await frames(3)
			var vh := get_viewport().get_visible_rect().size.y
			check(
					hud.is_portrait() and sheet_h() <= vh * Dock.SHEET_MAX + 0.5,
					(
							"%dx%d %s: the open sheet takes at most half the screen (%.0f of %.0f px)"
							% [sz.x, sz.y, tab_name, sheet_h(), vh]
					),
			)
			var blocking := _blockers(hud.dock.scroll, [] as Array[String])
			check(
					blocking.is_empty(),
					(
							"%s: a finger scrolls it from anywhere (nothing stops the drag: %s)"
							% [tab_name, ", ".join(blocking)]
					),
			)
	hud.show_tab(Dock.Tab.BUILD)
	await _wheel_over_dock("portrait, the sheet open")
	hud.set_dock_open(false)
	await frames(12)
	await _wheel_over_dock("portrait, the sheet folded")
	hud.set_dock_open(true)
	await frames(12)
	# A page longer than the screen (e.g. many units in the reserve): capped, it scrolls.
	var filler := Control.new()
	filler.custom_minimum_size = Vector2(0, 1500)
	hud.dock.pages[Dock.Tab.BUILD].add_child(filler)
	await frames(4)
	var vh := get_viewport().get_visible_rect().size.y
	var sc := hud.dock.scroll
	var long: float = sc.get_child(0).get_combined_minimum_size().y
	check(absf(sheet_h() - vh * Dock.SHEET_MAX) < 1.0 and long > sc.size.y, "a page taller than that: the sheet stops at half the screen (%.0f px), its entries scroll (%.0f of %.0f px)" % [sheet_h(), sc.size.y, long])
	check(filler.mouse_filter == Control.MOUSE_FILTER_IGNORE, "what's added later lets the finger through too")
	sc.scroll_vertical = 10000
	await frames(2)
	check(sc.scroll_vertical > 0, "and it scrolls (%d px)" % sc.scroll_vertical)
	filler.queue_free()
	await frames(4)
	sc.scroll_vertical = 0
	# A press on an entry's button that turns into a scroll is no tap.
	var b: Button = hud.build_page.buttons["farm"]
	hud.scroll_to(b)
	await frames(2)
	var p := center(b)
	mouse(p, true)
	await frames(1)
	for i in range(1, 6):
		motion(p + Vector2(0, -6.0 * i))
		await frames(1)
	for i in range(1, 6):
		motion(p + Vector2(0, -30.0 + 6.0 * i))
		await frames(1)
	mouse(p, false)
	await frames(2)
	check(game.mode == Game.Mode.NONE, "scrolled on the farm's button and let go on it: it isn't picked")
	await tap(center(b))
	check(game.mode == Game.Mode.BUILD and game.build_kind == "farm", "a plain tap still picks it")
	game.cancel_mode()
	await frames(2)
	# The handle: the sheet follows the finger; a flick or the nearer end decides.
	hud.set_dock_open(false)
	await frames(3)
	var lo := sheet_h()
	var from := center(hud.dock.handle)
	mouse(from, true)
	await frames(1)
	for i in range(1, 11):
		motion(from + Vector2(0, -8.0 * i))
		await frames(1)
	check(absf(sheet_h() - (lo + 80.0)) < 2.0 and hud.dock.scroll.visible, "dragging the handle up, the sheet follows the finger (%.0f -> %.0f px)" % [lo, sheet_h()])
	for i in range(1, 11):
		motion(from + Vector2(0, -80.0 + 6.0 * i))
		await frames(1)
	mouse(from + Vector2(0, -20.0), false)
	await frames(12)
	check(not hud.dock_open() and absf(sheet_h() - lo) < 1.0, "let go slowly, not far up: it slides back closed")
	await drag_handle(-hud.dock.sheet_open_height() * 0.7, 40)
	check(hud.dock_open() and absf(sheet_h() - hud.dock.sheet_open_height()) < 1.0, "dragged most of the way up: it opens (%.0f px)" % sheet_h())
	await drag_handle(60.0, 3)
	check(not hud.dock_open(), "a quick flick down: it closes")
	await drag_handle(-60.0, 3)
	check(hud.dock_open(), "a quick flick up: it opens")
	await drag_handle(60.0, 3)
	hud.set_dock_open(true)  # (at once, while it's still gliding shut)
	await frames(12)
	check(hud.dock_open() and absf(sheet_h() - hud.dock.sheet_open_height()) < 1.0, "opened while gliding shut: it stays open")
	await tap(center(hud.dock.handle))
	check(not hud.dock_open(), "a tap on the handle still closes it")
	await tap(center(hud.dock.toggle_button))
	check(hud.dock_open(), "and the button beside the tabs still opens it")
	# The tabs, the gaps between them and that button drag it too; a tap stays a tap.
	hud.show_tab(Dock.Tab.BUILD)
	await frames(2)
	var village: Button = hud.dock.tab_buttons[Dock.Tab.VILLAGE]
	await drag_handle(hud.dock.sheet_open_height(), 30, center(village))
	check(
			not hud.dock_open() and hud.dock.current_tab == Dock.Tab.BUILD,
			"a tab dragged down closes it, and doesn't switch to Village",
	)
	await drag_handle(-hud.dock.sheet_open_height() * 0.7, 30, center(village))
	check(
			(
					hud.dock_open()
					and hud.dock.current_tab == Dock.Tab.BUILD
					and absf(sheet_h() - hud.dock.sheet_open_height()) < 1.0
			),
			"dragged up: it opens, still on Build",
	)
	await tap(center(village))
	check(hud.dock.current_tab == Dock.Tab.VILLAGE and hud.dock_open(), "a tap on a tab switches it")
	var b_rect := hud.dock.tab_buttons[Dock.Tab.BUILD].get_global_rect()
	var gap := Vector2(b_rect.end.x + 3.0, b_rect.get_center().y)
	check(not b_rect.has_point(gap) and not village.get_global_rect().has_point(gap) and hud.dock.tabs_row.get_global_rect().has_point(gap), "(a spot between two tabs)")
	await drag_handle(60.0, 3, gap)
	check(not hud.dock_open(), "the gap between the tabs: a flick down closes it")
	# Closed, the tabs sit lower.
	b_rect = hud.dock.tab_buttons[Dock.Tab.BUILD].get_global_rect()
	await drag_handle(-60.0, 3, Vector2(b_rect.end.x + 3.0, b_rect.get_center().y))
	check(hud.dock_open(), "and a flick up opens it")
	var toggle := center(hud.dock.toggle_button)
	await drag_handle(hud.dock.sheet_open_height() * 0.7, 30, toggle)
	check(not hud.dock_open(), "the open / close button dragged down: closed")
	await drag_handle(-hud.dock.sheet_open_height() * 0.2, 30, center(hud.dock.toggle_button))
	check(not hud.dock_open() and absf(sheet_h() - hud.dock.folded_height()) < 1.0, "dragged up only a little and slowly: back closed (not tapped open)")
	await tap(center(hud.dock.toggle_button))
	check(hud.dock_open(), "a tap on it opens at once")
	get_window().size = Vector2i(1280, 720)
	get_viewport().size = Vector2i(1280, 720)
	await use_touch(false)
	await frames(3)


# --- the mouse wheel over the dock --------------------------------------------------------

func wheel(pos: Vector2, button: MouseButton) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.factor = 1.0
		e.position = pos
		e.global_position = pos
		get_viewport().push_input(e, true)


## Over the dock the wheel scrolls its list (or nothing, at either end) and
## never zooms the map; beside it, it zooms.
func _wheel_over_dock(where: String) -> void:
	var was_touch := _touch
	await use_touch(false)
	game.cancel_mode()
	await frames(2)
	var cam := game.camera
	cam.zoom = Vector2.ONE
	var rect := hud.dock.panel.get_global_rect()
	var over := rect.get_center()
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		for i in 12:  # (on past either end of the list)
			wheel(over, button)
		await frames(1)
	check(hud.is_over_dock(over) and is_equal_approx(cam.zoom.x, 1.0), "%s: the wheel over the dock never zooms the map (zoom %.2f)" % [where, cam.zoom.x])
	var vp := get_viewport().get_visible_rect().size
	var beside := Vector2(vp.x * 0.25, vp.y * 0.4)
	check(not hud.is_over_dock(beside), "%s: (a spot beside the dock)" % where)
	wheel(beside, MOUSE_BUTTON_WHEEL_UP)
	await frames(1)
	check(cam.zoom.x > 1.0, "%s: beside it, the wheel zooms (%.2f)" % [where, cam.zoom.x])
	cam.zoom = Vector2.ONE
	await use_touch(was_touch)


# --- a phone's camera cutout ----------------------------------------------------------------------

## The screen less the faked cutout, in canvas units.
func safe_rect() -> Rect2:
	var vp := get_viewport().get_visible_rect().size
	var ins := Layout.insets
	return Rect2(ins.x, ins.y, vp.x - ins.x - ins.z, vp.y - ins.y - ins.w).grow(0.5)


## Visible buttons of `n` on the screen (not scrolled out of it) that reach
## into the cutout.
func outside_safe(n: Node) -> Array[String]:
	var out: Array[String] = []
	var safe := safe_rect()
	var screen := get_viewport().get_visible_rect()
	for c in n.find_children("*", "BaseButton", true, false):
		var b := c as Control
		if b.is_visible_in_tree() and b.get_global_rect().intersects(screen) and not safe.encloses(b.get_global_rect().intersection(screen)):
			out.append("%s %s" % [b.name, b.get_global_rect()])
	return out


func _cutout() -> void:
	print("-- a camera cutout")
	for case in [[Vector2i(1280, 720), Vector4(90, 0, 0, 0), "landscape, cutout left"], [Vector2i(1280, 720), Vector4(0, 0, 90, 0), "landscape, cutout right"], [Vector2i(720, 1280), Vector4(0, 90, 0, 0), "portrait, cutout on top"]]:
		get_window().size = case[0]
		get_viewport().size = case[0]
		Layout.force_insets(case[1])
		await frames(4)
		hud.set_dock_open(true)
		await frames(4)
		var bad := outside_safe(hud.top_bar) + outside_safe(hud.dock.panel)
		check(bad.is_empty() and safe_rect().encloses(hud.top_bar.get_global_rect()), "%s: the top bar and the dock stay clear of it %s" % [case[2], bad])
		hud.open_settings()
		await frames(3)
		var full := get_viewport().get_visible_rect()
		check(hud.settings.gray.get_global_rect().encloses(full) and safe_rect().encloses(hud.settings.panel.get_global_rect()), "%s: the settings grey the whole screen, their box stays clear" % case[2])
		hud.close_settings()
		await frames(2)
	# A registered screen that is freed drops out (the inset change after it,
	# a phone's turn, must not hand the freed one to a typed parameter).
	var before := Layout.registered()
	var gone := Control.new()
	hud.add_child(gone)
	Layout.inset(gone)
	Layout.bleed(gone)
	# Registered after the freed one, it must still move.
	var kept: Control = Control.new()
	hud.add_child(kept)
	Layout.inset(kept)
	check(Layout.registered() == before + Vector2i(2, 1), "a registered control is counted %s" % Layout.registered())
	gone.free()
	Layout.force_insets(Vector4(0, 0, 0, 40))
	check(Layout.registered() == before + Vector2i(1, 0) and kept.offset_bottom == -40.0, "a freed control drops out, the live ones still move %s" % Layout.registered())
	kept.free()
	Layout.clear_forced_insets()
	get_window().size = Vector2i(1280, 720)
	get_viewport().size = Vector2i(1280, 720)
	await frames(4)
	check(Layout.insets == Vector4.ZERO and hud._root.get_global_rect().size == get_viewport().get_visible_rect().size, "no cutout: the HUD has the whole screen again")


## Game over (landscape, after a turn to portrait and back): the sidebar's
## collapse button lies under the game-over screen, a tap on it does nothing.
func _game_over_toggle() -> void:
	print("-- game over")
	await use_touch(false)
	hud.show_game_over("Defeat", "Every hut lies in ruins.")
	await frames(4)
	var open: bool = hud.dock.side_open
	await tap(center(hud.dock.toggle_button))
	await frames(4)
	check(hud.dock.get_index() < hud.end_screen.get_index() and hud.dock.side_open == open, "game over: the sidebar's button lies under the end screen and does nothing")
	hud.end_screen.visible = false
