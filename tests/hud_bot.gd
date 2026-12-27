extends "res://tests/bot_base.gd"
## Headless test of the HUD: costs, XP and HP shown with their icons, the
## Army tab (a card's press ends when its unit leaves), a building dropped over
## a panel, the map above the scrolled portrait sheet, the hero's health bar,
## the villager list (View, Retire, Rebuild all huts), picking on the map
## (pixels, tapping through, see-through), floating icons, Space, the "no
## builder" and food-shortage warnings, every hotkey
## (docs/ui-design.md §10-11; F1 lists them) and the
## tactical map (M, §12); a HUD not yet set up doesn't process; a popup that
## leaves the tree and comes back is on the popup stack again.
## Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/hud_bot.tscn
## Exits 0 when every check passes.

const SEED := 777


func _run() -> void:
	_test_unset_hud()
	_test_popup_stack()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEED
	game.disable_fog = true
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	Engine.time_scale = 6.0
	check(game.hud.is_processing(), "once set up, the HUD processes")
	_bench_hero(true)
	await _test_ui()
	await _test_held_card()
	await _test_drop_over_ui()
	await _test_scrolled_sheet()
	await _test_picking()
	_test_hero_bar()
	await _test_hotkeys()  # (while the village is whole: the next ones kill and retire villagers)
	await _test_new_keys()
	await _test_map()
	await _test_people()
	await _test_hud_extras()
	finish()


## A HUD in the tree but not yet set up (the title backdrop makes its game
## over several frames) doesn't process: its `_process` needs the game and
## the pieces `Hud.setup` makes.
func _test_unset_hud() -> void:
	var bare: Hud = (load("res://ui/hud/hud.tscn") as PackedScene).instantiate()
	add_child(bare)
	check(not bare.is_processing(), "a HUD not yet set up doesn't process")
	bare.free()


## A registered popup that leaves the tree is off the stack, whatever happens
## to it out there, and one that comes back is a popup again.
func _test_popup_stack() -> void:
	var first := Control.new()
	var second := Control.new()
	for c: Control in [first, second]:
		add_child(c)
		PopupStack.register(c, c.hide)
	check(PopupStack.top() == second, "the popup registered last is the newest")
	remove_child(second)
	second.hide()
	second.show()
	check(PopupStack.top() == first, "a popup out of the tree is not on the stack")
	add_child(second)
	check(PopupStack.top() == second, "back in the tree, it is the newest popup again")
	check(PopupStack.close_top() and not second.visible, "and the stack closes it")
	second.show()
	check(PopupStack.close_top() and not second.visible, "shown again, the stack closes it again")
	check(PopupStack.close_top() and not first.visible, "then the one under it")
	check(not PopupStack.close_top(), "no popup open: nothing to close")
	second.show()
	second.free()
	first.free()
	check(PopupStack.top() == null, "a freed popup is off the stack")


# --- icons and the Army tab ---------------------------------------------------------------------

## Every kind of icon token: its plain words, and the room it is given.
func _test_icon_tokens() -> void:
	check(IconTokens.plain_text("{item:great_axe} Great axe, {relic:hawkeye} Hawk-eye, 5 {dmg}") == "Great axe, Hawk-eye, 5 damage", "an item's and a relic's icon read as nothing in plain text")
	check(IconTokens.ART.keys() == IconTokens.WORDS.keys(), "every fixed icon token has its plain word")
	var font := ThemeDB.fallback_font
	var words := font.get_string_size("5 ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	for tok: String in ["{gold}", "{dmg}", "{adv:drill_1}", "{item:great_axe}", "{relic:hawkeye}"]:
		var px := IconTokens.icon_size(tok, 16)
		check("[img=%dx%d]" % [px, px] in IconTokens.bbcode("5 " + tok, 16) and is_equal_approx(IconTokens.text_width("5 " + tok, font, 16), words + px + IconTokens.ICON_GAP), "%s is measured as wide as it is drawn (%d px)" % [tok, px])


## A RichButton given only an icon makes room for it, and gives it back.
func _test_button_icon() -> void:
	var b: RichButton = (load("res://ui/common/rich_button.tscn") as PackedScene).instantiate()
	b.rich_text = "{gold} 5"
	add_child(b)
	await frames(2)
	var words: RichTextLabel = b.get_node("Rich")
	var width := b.custom_minimum_size.x
	var left := words.offset_left
	var room := float(b.get_theme_constant("icon_max_width") + b.get_theme_constant("h_separation"))
	b.icon = Art.tex("icon_hero")
	await frames(2)
	check(
			is_equal_approx(b.custom_minimum_size.x, width + room) and is_equal_approx(words.offset_left, left + room),
			"given an icon, a button with icon tokens grows by its room and its words move right (%.0f px, %.0f px)"
			% [b.custom_minimum_size.x - width, words.offset_left - left])
	b.icon = null
	await frames(2)
	check(
			is_equal_approx(b.custom_minimum_size.x, width) and is_equal_approx(words.offset_left, left),
			"its icon cleared, it shrinks back")
	b.free()



func _test_ui() -> void:
	var hud := game.hud
	hud.build_page.refresh()
	hud.army_page.refresh()
	var place: Button = hud.build_page.buttons["watchtower"]
	var rich: RichTextLabel = place.get_node_or_null("Rich")
	check(rich != null and "icon_materials.svg" in rich.text and IconTokens.plain(place).contains("materials"), "costs show their icon (%s)" % IconTokens.plain(place))
	check(place.text == "" and place.get_combined_minimum_size().x >= 100.0, "under the icons the button has no text of its own, and still its size (%.0f px)" % place.get_combined_minimum_size().x)
	var recruit: Button = hud.army_page.recruit_buttons["archer"]
	check(recruit.get_node_or_null("Rich") != null and "icon_gold.svg" in (recruit.get_node("Rich") as RichTextLabel).text, "gold costs show the gold icon")
	_test_icon_tokens()
	await _test_button_icon()
	hud.top_bar.hero_button.refresh()
	check(hud.top_bar.hero_button.get_node_or_null("Rich") != null and "icon_xp.svg" in (hud.top_bar.hero_button.get_node("Rich") as RichTextLabel).text and IconTokens.plain(hud.top_bar.hero_button).begins_with("XP "), "the hero's XP shows the XP icon")
	hud.hero_panel.visible = true
	hud.hero_panel.refresh()
	check("icon_hp.svg" in hud.hero_panel.stats.text and not "HP" in hud.hero_panel.stats.text, "the hero panel shows her HP with a heart")
	var stats: RichTextLabel = hud.hero_panel.stats
	var stats_size := stats.get_theme_font_size("normal_font_size")
	stats.add_theme_font_size_override("normal_font_size", stats_size * 2)
	hud.hero_panel.refresh()
	check(IconTokens.img("{hp}", stats_size * 2) in stats.text, "the hero panel's icons follow its text's font size")
	stats.add_theme_font_size_override("normal_font_size", stats_size)
	hud.hero_panel.refresh()
	hud.hero_panel.visible = false
	var hurt := game.army.recruit("archer")
	hurt.hp = hurt.max_hp() * 0.5
	hud.army_page.rebuild_cards()
	var cards := hud.army_page.cards.filter(func(c: ReserveCard) -> bool: return c.hurt)
	check(not cards.is_empty() and "icon_hp.svg" in (cards[0].get_node("Rich") as RichTextLabel).text and IconTokens.plain(cards[0]).ends_with("HP"), "a hurt unit's card shows a heart and its HP")
	var page: Control = hud.army_page.reserve_grid.get_parent()
	var grid_i := -1
	for c in page.get_children():
		if c is GridContainer and c != hud.army_page.reserve_grid:
			grid_i = c.get_index()
	check(hud.army_page.reserve_grid.get_index() < grid_i, "the Army tab shows the units in stock above the recruiting")
	check(ResourceLoader.exists("res://art/icon_xp.svg") and ResourceLoader.exists("res://art/unit_rat.svg"), "the XP icon and the rat have their art")


## A reserve card's press or drag ends when its unit leaves the reserve or the
## game ends: no marks, no tap, no drop, and the cards are made again.
func _test_held_card() -> void:
	var hud := game.hud
	var page := hud.army_page
	hud.set_dock_open(true)
	hud.show_tab(Dock.Tab.ARMY)
	var over_map := get_viewport().get_visible_rect().get_center()
	var u := game.army.reserve()[0]
	for how: String in ["tapped", "dragged"]:
		await _hold_card(u)
		if how == "dragged":
			_mouse_motion(over_map)
		var marked := hud.drag_feedback.ghost.visible
		check(page.held == u and marked == (how == "dragged"), "a reserve card is held (%s)" % how)
		# Another village's army takes it: gone from this one.
		game.army.units.erase(u)
		game.army.changed.emit()
		await frames(2)
		marked = hud.drag_feedback.ghost.visible
		check(page.held == null and not marked, "its unit left the reserve: the press ends (%s)" % how)
		check(page.cards.all(func(c: ReserveCard) -> bool: return c.unit != u), "and its card is gone (%s)" % how)
		_mouse_motion(over_map + Vector2(20, 0))
		check(not hud.drag_feedback.ghost.visible, "moving on shows no drag (%s)" % how)
		_mouse_button(over_map, false)
		await frames(2)
		check(game.mode == Game.Mode.NONE and page.selected_unit == null, "letting go stations nothing (%s)" % how)
		game.begin_station(u)
		check(game.mode == Game.Mode.NONE, "a unit not in the reserve can't be picked to station (%s)" % how)
		game.cancel_mode()
		game.army.units.append(u)
		game.army.changed.emit()
	await _hold_card(u)
	_mouse_motion(over_map)
	hud.dock.frozen = true
	check(page.held == null and not hud.drag_feedback.ghost.visible, "the game's end ends a drag")
	hud.dock.frozen = false
	_mouse_button(over_map, false)
	await _hold_card(u)
	_mouse_button(get_viewport().get_mouse_position(), false)
	await frames(2)
	check(game.station_unit == u and page.selected_unit == u, "a tap on a card still picks its unit to station")
	game.cancel_mode()
	hud.show_tab(Dock.Tab.BUILD)


## Whatever is open in the HUD covers the map: a Build entry let go over it
## is put away; the same drop with nothing there builds.
func _test_drop_over_ui() -> void:
	var hud := game.hud
	var cam := game.camera
	var view := cam.position
	hud.set_dock_open(false)
	var spot := find_spot("watchtower", game.player_village.center + Vector2i(-6, 6))
	var card := PanelContainer.new()
	card.position = Vector2(200, 200)
	card.custom_minimum_size = Vector2(200, 100)
	card.visible = false
	hud.add_layer(card, false)
	var covers: Dictionary[String, Control] = {
		"the villager list": hud.people_panel,
		"the armoury": hud.armoury_dialog,
		"the hotkeys": hud.keys_dialog,
		"a guided card": card,
	}
	var built := game.player_village.buildings().size()
	var at := Vector2.ZERO
	for what: String in covers:
		var c := covers[what]
		c.visible = true
		await frames(2)
		at = c.get_global_rect().get_center()
		cam.focus(cam.position + Iso.tile_to_world(spot) - cam.screen_to_world(at))
		await frames(2)
		check(game.drag_build_tile(at) == spot, "(a free spot lies under %s)" % what)
		game.drag_build(&"watchtower", at)
		game.drop_build(at)
		var after := game.player_village.buildings().size()
		check(after == built and game.mode == Game.Mode.NONE, "a building let go over %s is put away" % what)
		built = after
		c.visible = false
	check(not hud.is_over_ui(at), "with it closed the map is free there")
	# A Build entry's drag closes the tactical map, a unit's doesn't.
	hud.toggle_map(true)
	check(hud.is_over_ui(at), "the tactical map covers it")
	hud.close_map()
	game.drag_build(&"watchtower", at)
	var hint_at := hud.mode_controls.hint_panel.get_global_rect().get_center()
	check(hud.is_over_ui(hint_at), "the placing hint covers the map too")
	game.drop_build(at)
	var site := game.map.building_at(spot) as Building
	check(site != null, "and the same drop builds there")
	if site != null:
		game.construction.cancel(site)
	card.queue_free()
	cam.focus(view)
	hud.set_dock_open(true)
	await frames(2)


## Portrait: a finger scrolls the sheet from anywhere, also from cards added
## later, and what is scrolled out of its view doesn't cover the map above it.
func _test_scrolled_sheet() -> void:
	var hud := game.hud
	var army := game.army
	var win := get_window()
	var land_size := win.size
	var kept := army.units.duplicate()
	win.size = Vector2i(720, 1280)
	for i in 20:
		var u := MilitaryUnit.new(&"archer")
		u.village = game.player_village
		army.units.append(u)
	army.changed.emit()
	await frames(4)
	hud.set_dock_open(true)
	hud.show_tab(Dock.Tab.ARMY)
	await frames(4)
	var scroll := hud.dock.scroll
	check(scroll.clip_contents, "the dock's scroll area clips its page")
	var stuck := drag_stoppers(scroll)
	check(stuck.is_empty(), "a finger scrolls the dock from every entry (stopped by: %s)" % ", ".join(stuck))
	var watchers := get_tree().node_added.get_connections().filter(func(c: Dictionary) -> bool:
		return (c["callable"] as Callable).get_object() is Dock)
	check(watchers.is_empty(), "and the dock is not called for every node added to the scene tree")
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	await frames(2)
	var sheet := hud.dock.panel.get_global_rect()
	var at := hud.army_page.cards.back().get_global_rect().get_center() as Vector2
	check(
			hud.is_portrait() and at.y < sheet.position.y and at.y > hud.top_bar.get_global_rect().end.y,
			"(portrait, scrolled to the end: the last reserve card is above the sheet)")
	check(not hud.is_over_ui(at), "the map above the sheet is free, whatever is scrolled out of view there")
	check(hud.is_over_ui(sheet.get_center()), "the sheet itself covers it")
	army.units.assign(kept)
	army.changed.emit()
	scroll.scroll_vertical = 0
	hud.show_tab(Dock.Tab.BUILD)
	win.size = land_size
	await frames(4)
	check(not hud.is_portrait() and hud.dock_open(), "(back to landscape, the sidebar open)")


## Presses the reserve card of `u`.
func _hold_card(u: MilitaryUnit) -> void:
	var page := game.hud.army_page
	page.rebuild_cards()
	await frames(2)
	for c in page.cards:
		if c.unit == u:
			game.hud.scroll_to(c)
			await frames(2)
			var at := c.get_global_rect().get_center()
			_mouse_motion(at)
			_mouse_button(at, true)
	await frames(1)


func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	get_viewport().push_input(e, true)


func _mouse_motion(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	get_viewport().push_input(e, true)


# --- picking on the map (Config.PICK_*) -------------------------------------------------------

## A real tap (press and release) at `world_pos`, with the view centred there.
func _tap_at(world_pos: Vector2) -> void:
	game.camera.position = world_pos
	await frames(2)
	var pos := game.camera.world_to_screen(world_pos)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		get_viewport().push_input(e, true)
		await frames(1)
	await frames(1)


func _test_picking() -> void:
	var w := game.world
	game.deselect()
	# Pixels, not boxes: a point in a hut's picture rect that its art leaves
	# empty (and off its footprint) doesn't pick it.
	var hut: Building = game.player_village.buildings().filter(func(b: Building) -> bool: return b is Hut)[0]
	var r := hut.art_rect()
	var empty := Vector2.INF
	for p in [r.position + Vector2(2, 2), Vector2(r.end.x - 2, r.position.y + 2)]:
		if not hut.covers(p) and w.map.building_at(Iso.to_tile(p)) != hut:
			empty = p
	check(empty != Vector2.INF and hut not in w.pick_all(empty) and hut in w.pick_all(r.get_center()), "a tap picks a building by the pixels of its art, not by a box round it")
	# A building hidden in part by one in front: taps go through, front to back, then deselect.
	var back: Building = null
	var front: Building = null
	for b in w.buildings:
		var occ: Array[int] = w._occluders(b)
		if not occ.is_empty():
			back = b
			front = instance_from_id(occ[0]) as Building
			break
	check(back != null, "the village has a building partly hidden behind another one")
	if back == null:
		return
	var spot := Vector2.INF
	var ar := back.art_rect()
	for i in 400:
		var p := ar.position + Vector2(fmod(i * 7.3, ar.size.x), fmod(i * 13.7, ar.size.y))
		if back.covers(p) and front.covers(p):
			spot = p
			break
	var stack := w.pick_all(spot)
	check(stack.size() >= 2 and stack[0] == front and back in stack, "both are under a spot where one hides the other, the front one first (%s)" % [stack])
	await _tap_at(spot)
	check(game.selected == front and game.hud.info_panel.visible, "the first tap selects the front one")
	var line := game._stack_line(front)
	check(line.begins_with("1 of %d here" % stack.size()), "its panel says more is behind it (%s)" % line)
	check(not front.see_through and is_equal_approx(front.modulate.a, 1.0), "nothing is see-through while the front one is selected")
	var seen: Array = [front]
	for i in stack.size() - 1:
		await _tap_at(spot)
		var cur: Object = game.selected_unit if game.selected_unit != null else game.selected
		seen.append(cur)
	check(seen == stack, "taps on the same spot go through to what is behind, one by one (%s)" % [seen])
	game.select(back)
	await frames(1)
	check(front.see_through and front.modulate.a < 0.5, "with the one behind selected, the one in front is see-through")
	check(w.pick_all(spot)[-1] == front, "what is see-through is picked last")
	game.deselect()
	check(not front.see_through and is_equal_approx(front.modulate.a, 1.0), "deselected, it is solid again")
	for i in stack.size() + 1:
		await _tap_at(spot)
	check(game.selected == null and game.selected_unit == null and not game.hud.info_panel.visible, "a tap after the last one deselects (what turned see-through on the way keeps its place)")
	# A unit's figure on a tower comes before its tower.
	var tower: Tower = game.player_village.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower" and (b as Tower).free_slot() >= 0)[0]
	var a := game.army.recruit("archer")
	game.army.station(a, tower)
	game.army._on_arrived(a.walker)
	await frames(2)
	var fig := tower.position + tower.unit_rect(a).get_center()
	var at_fig := w.pick_all(fig)
	check(at_fig[0] == a and at_fig[1] == tower, "a unit's figure is picked before its tower")
	await _tap_at(fig)
	check(game.selected_unit == a, "a tap on the figure selects the unit")
	await _tap_at(fig)
	check(game.selected == tower and game.selected_unit == null, "a second tap there selects its tower")
	game.deselect()
	game.army.unstation(a)
	# A selected map object taken off the map (a sack picked up) is no longer selected.
	var objs: Array = w.map_objects.filter(func(o: MapObject) -> bool: return o.visible)
	check(not objs.is_empty(), "the map has a map object to select")
	if objs.is_empty():
		return
	var obj: MapObject = objs[0]
	var obj_at := obj.position
	game.select(obj)
	w.remove_map_object(obj)
	check(game.selected == null and not game.hud.info_panel.visible, "a selected map object that is removed is deselected")
	await _tap_at(obj_at)  # (no freed selection behind the tap)
	game.deselect()


func _test_hero_bar() -> void:
	var hud := game.hud
	check(hud.top_bar.hero_button.get_node_or_null("HealthBar") != null and hud.top_bar.hero_button.health_bar.size.y >= 6.0, "the hero button has a health bar along its bottom (%.0f px)" % hud.top_bar.hero_button.health_bar.size.y)
	check(HeroButton.hp_color(1.0) == HeroButton.hp_color(0.5) and HeroButton.hp_color(0.49) == HeroButton.hp_color(0.2) and HeroButton.hp_color(0.19) != HeroButton.hp_color(0.2) and HeroButton.hp_color(0.5) != HeroButton.hp_color(0.49), "green from 50 %, yellow from 20 %, red below")
	var h := game.hero
	h.hp = h.max_hp() * 0.3
	check(is_equal_approx(hud.top_bar.hero_button.hp_share(), 0.3), "it shows her share of HP")
	h.hp = h.max_hp()


func _test_people() -> void:
	var hud := game.hud
	check(hud.top_bar.people_button.icon == Art.tex("icon_population") and hud.top_bar.people_button.text == "%d / %d" % [game.population.count(), game.population.cap()], "the people button shows civilians / huts (%s)" % hud.top_bar.people_button.text)
	hud.hero_panel.visible = true
	hud.top_bar.people_button.pressed.emit()
	var pp := hud.people_panel
	var list := pp.people()
	check(pp.visible and not hud.hero_panel.visible, "tapping it opens the villager list (and closes the hero panel)")
	check(pp.list.get_child_count() == list.size() and list.size() == game.population.count(), "one row per villager (%d)" % list.size())
	var c: Civilian = list[0]
	check(
			pp.rows[c].status_text == c.status_text(),
			"each row says what the villager does (%s: %s)" % [c.label(), c.status_text()],
	)
	var orders := list.map(func(x: Civilian) -> int: return CivilianData.find(x.role).order)
	var sorted := orders.duplicate()
	sorted.sort()
	check(orders == sorted, "sorted by role")
	# Go to: the camera moves to the villager (outside) or the village centre (at home).
	var out: Civilian = null
	for x in list:
		if not x.at_home:
			out = x
	if out == null:
		out = list[-1]
		out.at_home = false
		out.visible = true
		out.set_grid_pos(Vector2(game.player_village.center + Vector2i(5, 5)))
	var go: Button = pp.rows[out].view_button
	go.pressed.emit()
	check(IconTokens.plain(go) == "View" and game.camera.position.distance_to(out.position) < 2.0, "Go to moves the view to %s" % out.label())
	var home: Civilian = null
	for x in list:
		if x.at_home:
			home = x
	if home:
		pp.go_to_person(home)
		check(game.camera.position.distance_to(Iso.tile_to_world(game.player_village.center)) < 2.0, "for one at home: the village centre")
	# A new villager shows up in the list.
	var n := list.size()
	game.economy.add("food", 100)
	if game.population.free_homes().is_empty():
		game.population.kill(list[-1])
	game.population.recruit("builder")
	pp.refresh()
	check(pp.list.get_child_count() == pp.people().size(), "the list follows new villagers (%d -> %d)" % [n, pp.people().size()])
	await _test_retire()
	# Destroyed huts: "Rebuild all huts" at the top queues them all.
	check(not pp.rebuild_huts_button.visible, "no destroyed hut: no rebuild button")
	var empty := game.player_village.intact_huts().filter(func(h: Building) -> bool: return not is_instance_valid((h as Hut).resident))
	for h in empty.slice(0, 3):
		(h as Hut).destroy("test")
	pp.refresh()
	var ruined := game.construction.ruined_huts().size()
	check(ruined == 3 and pp.rebuild_huts_button.visible and IconTokens.plain(pp.rebuild_huts_button).begins_with("Rebuild all huts (3)") and pp.rebuild_huts_button.get_index() < pp.scroll.get_index(), "3 destroyed huts: \"%s\" at the top of the list" % IconTokens.plain(pp.rebuild_huts_button))
	var per := Hut.rebuild_cost().materials
	game.economy.add("materials", per * 2 - game.economy.amount("materials"))
	pp.rebuild_huts_button.pressed.emit()
	check(game.construction.ruined_huts().size() == 1 and game.construction.queue.filter(func(x: Building) -> bool: return x is Hut).size() == 2, "it queues as many as the material pays for (2 of 3)")
	game.economy.add("materials", per)
	pp.rebuild_huts_button.pressed.emit()
	pp.refresh()
	check(game.construction.ruined_huts().is_empty() and not pp.rebuild_huts_button.visible, "then the rest; the button goes away")
	hud.toggle_people(false)
	check(not pp.visible, "and closes again")


## Retire, next to View: asks first, then the villager leaves and the hut is free.
func _test_retire() -> void:
	var hud := game.hud
	var pp := hud.people_panel
	var c: Civilian = pp.people()[-1]
	var row := pp.rows[c]
	var retire := row.retire_button
	check(retire != null and retire.get_index() == row.view_button.get_index() + 1, "a Retire button next to View")
	if retire == null:
		return
	await frames(2)
	var heights := {}
	for x: Civilian in pp.rows:
		var rw := pp.rows[x]
		for b: Button in [rw.view_button, rw.retire_button]:
			var nm := IconTokens.plain(b)
			heights[b.size.y] = true
			check(absf(b.get_global_rect().get_center().y - rw.get_global_rect().get_center().y) < 1.5, "%s's %s button is centred in its row" % [x.label(), nm])
	check(heights.size() == 1, "every View / Retire button has the same height %s" % str(heights.keys()))
	var hut := c.hut
	var n := game.population.count()
	var label := c.label()
	retire.pressed.emit()
	await frames(2)
	check(hud.confirm_dialog.visible and c.label() in hud.confirm_dialog.title.text and game.population.count() == n, "Retire asks first (%s), nobody leaves yet" % hud.confirm_dialog.title.text)
	check(get_viewport().get_visible_rect().encloses(hud.confirm_dialog.get_global_rect()), "the question fits on screen")
	for b in hud.confirm_dialog.body.get_children():
		if b is Button and IconTokens.plain(b) == "Cancel":
			b.pressed.emit()
	check(not hud.confirm_dialog.visible and game.population.count() == n and not c.dead, "Cancel: they stay")
	await _test_second_question(c)
	retire.pressed.emit()
	var cancels: Array[bool] = []
	hud.confirm_dialog.request.cancelled = func() -> void: cancels.append(true)
	hud.confirm_dialog.yes_button.pressed.emit()
	await frames(2)
	check(cancels.is_empty(), "a confirmed question isn't cancelled")
	check(not hud.confirm_dialog.visible and game.population.count() == n - 1 and game.population.civilians.all(func(x: Civilian) -> bool: return x.label() != label), "confirmed: %s leaves the village" % label)
	check(is_instance_valid(hut) and hut.resident == null and game.population.free_homes().has(hut), "and their hut is free again")
	check(game.player_village.events.entries.any(func(e: Dictionary) -> bool: return e["text"] == "%s retired and left the village" % label), "and it's logged")
	check(pp.list.get_child_count() == pp.people().size() and pp.rows.keys().all(func(x: Object) -> bool: return is_instance_valid(x)), "the list drops them")
	check(not game.player_village.fallen, "the village stands")
	# The last villager stays.
	var keep: Civilian = game.population.civilians[0]
	var roles: Array[String] = []
	for x in game.population.civilians.duplicate():
		if x != keep:
			roles.append(x.role)
			if roles.size() == 1:
				check(game.command("retire_villager", {"civilian": x.nid})["ok"], "the command retires %s" % x.label())
			else:
				game.population.retire(x)
	var r: Dictionary = game.command("retire_villager", {"civilian": keep.nid})
	check(not r["ok"] and game.population.count() == 1 and not game.player_village.fallen, "the last villager can't retire (%s)" % r.get("error", ""))
	check(not game.command("retire_villager", {"civilian": 0})["ok"], "nobody named: refused")
	game.economy.add("food", 500)
	for role in roles:
		game.population.recruit(role)
	pp.refresh()


## The list stays in reach beside the retire question for `first`: a click on
## another villager's Retire asks about them instead, and the first question is
## told it was cancelled.
func _test_second_question(first: Civilian) -> void:
	var dialog := game.hud.confirm_dialog
	var pp := game.hud.people_panel
	check(not dialog.is_processing(), "the closed confirmation doesn't process")
	pp.ask_retire(first)
	var cancels: Array[bool] = []
	dialog.request.cancelled = func() -> void: cancels.append(true)
	await frames(2)
	check(dialog.is_processing(), "the open one does")
	var other: Civilian = null
	var at := Vector2.ZERO
	for x: Civilian in pp.rows:
		at = pp.rows[x].retire_button.get_global_rect().get_center()
		if (
				x != first and game.population.retire_error(x) == ""
				and pp.scroll.get_global_rect().has_point(at) and not dialog.get_global_rect().has_point(at)
		):
			other = x
			break
	check(other != null, "another villager's Retire is in reach beside the question")
	if other == null:
		dialog.close()
		return
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		get_viewport().push_input(click, true)
	await frames(2)
	check(
			dialog.visible and dialog.title.text == "Retire %s?" % other.label(),
			"a click on it asks about them instead (%s)" % dialog.title.text)
	check(cancels.size() == 1, "the first question is told it was cancelled, once")
	dialog.request.cancelled = func() -> void: cancels.append(true)
	dialog.close()
	check(
			cancels.size() == 2 and not dialog.visible and not first.dead and not other.dead,
			"Cancel tells the second; both stay")
	# A yes whose command is answered later, as on a co-op client.
	var pending := ConfirmRequest.new("First?", "", "Yes", func() -> void: pass)
	pending.cancelled = func() -> void: cancels.append(true)
	dialog.ask(pending)
	dialog.yes_button.pressed.emit()
	check(dialog.visible and dialog.yes_button.disabled, "waiting for the answer: the confirm button is greyed out")
	dialog.answered(pending, false)
	check(dialog.visible and not dialog.yes_button.disabled, "refused: it can be pressed again")
	dialog.yes_button.pressed.emit()
	dialog.ask(ConfirmRequest.new("Second?", "", "Yes", func() -> void: pass))
	dialog.answered(pending, true)
	check(
			dialog.visible and dialog.title.text == "Second?" and not dialog.yes_button.disabled,
			"a late answer to the first question leaves the second open")
	check(cancels.size() == 2, "a question already confirmed isn't cancelled by the next")
	dialog.close()


func _test_hud_extras() -> void:
	var hud := game.hud
	game.world.float_text("+3 {gold}  +8 {food}", Vector2(100, 100), UiTheme.GOLD)
	var ft = game.world.effects.get_child(game.world.effects.get_child_count() - 1)
	check(ft is RichTextLabel and "icon_gold.svg" in ft.text and "icon_food.svg" in ft.text, "floating \"+3 gold +8 food\" texts show the icons")
	# Back to title from the settings: the question shows over them.
	hud.open_settings()
	hud.settings.ask_back_to_title()
	var over := hud.confirm_dialog.visible and hud.confirm_dialog.get_index() > hud.settings.get_index()
	hud.escape()
	check(over and not hud.confirm_dialog.visible and hud.settings.visible, "Back to title asks over the settings, not behind them; Esc answers no")
	hud.close_settings()
	# Space: pause and back to the speed before; paused with the button, Space goes to 1x.
	var scale := Engine.time_scale
	var pause := Game.SPEEDS.find(0.0)
	hud.set_speed_index(Game.SPEEDS.find(2.0))
	hud.toggle_pause()
	var paused := hud.game.speed_index == pause
	hud.toggle_pause()
	check(paused and Game.SPEEDS[hud.game.speed_index] == 2.0, "Space pauses, and Space again goes back to 2x")
	hud.set_speed_index(Game.SPEEDS.find(4.0))
	hud.set_speed_index(pause)
	hud.toggle_pause()
	check(Game.SPEEDS[hud.game.speed_index] == 1.0, "paused with the speed button, Space goes to 1x")
	Engine.time_scale = scale
	_villager_texts_check()
	# No builder, the hero not building, something queued: after 5 s a warning.
	for c in game.population.civilians.duplicate():
		if c.role == "builder":
			game.population.kill(c)
	game.hero.set_mode(Hero.Mode.REST)
	game.economy.add("materials", 100)
	var site := game.construction.place("watchtower", find_spot("watchtower", game.player_village.center + Vector2i(-6, 6)))
	hud.warnings.no_builder_for = 0.0
	hud.warnings.refresh(3.0)
	var early := hud.warnings.builder_warning.visible
	hud.warnings.refresh(2.5)
	check(site != null and not early and hud.warnings.builder_warning.visible, "no builder, the hero not building: after 5 s a warning says nothing will be built")
	game.hero.set_mode(Hero.Mode.BUILD)
	hud.warnings.refresh(0.25)
	check(not hud.warnings.builder_warning.visible, "the hero in Build mode: no warning")
	game.hero.set_mode(Hero.Mode.REST)
	game.construction.cancel(site)
	hud.warnings.refresh(0.25)
	check(not hud.warnings.builder_warning.visible, "nothing queued: no warning")
	await _food_warning_check()


## The Village tab's entries say what their role's villagers are doing.
func _villager_texts_check() -> void:
	var page := game.hud.village_page
	var pop := game.population
	page.refresh()
	var miners_idle := pop.free_workers("miner").size()
	var expected: Dictionary[StringName, String] = {
		&"farmer": "\nWithout a farm: %d" % pop.free_workers("farmer").size(),
		&"forester": "\nWithout a camp: %d" % pop.free_workers("forester").size(),
		&"miner": "\nIdle: %d, working: %d" % [miners_idle, pop.count("miner") - miners_idle],
		&"gatherer": "\nCorpses lying around: %d" % game.corpses.count(),
	}
	for role: StringName in page.entries:
		var text: String = CivilianData.find(role).description + expected.get(role, "")
		var shown := page.entries[role].desc_label.text
		check(shown == text, "the Village tab says what the %s is doing (%s)" % [role, shown])


## Food at 0: a countdown over the last STARVATION_WARNING s before a villager
## starves, with a tip by what is missing.
func _food_warning_check() -> void:
	var hud := game.hud
	var pop := game.population
	var farm := game.construction.place("farm", find_spot("farm", game.player_village.center + Vector2i(8, -8)))
	game.construction.complete(farm)
	await frames(2)
	for f in game.world.buildings.filter(func(b: Building) -> bool: return b is Farm and b.village == game.player_village and b != farm):
		game.construction.order_tear_down(f)  # only our farm works; its farmer is freed
	if pop.count("farmer") == 0:
		game.economy.add("food", 1000)
		pop.recruit("farmer")
	await frames(2)
	if farm.worker != null:
		pop.unassign_farmer(farm)
	game.economy.set_amounts({"food": 0})
	await frames(2)
	pop.starve_timer = 0.0
	hud.warnings.refresh()
	var early := hud.warnings.food_warning.visible
	pop.starve_timer = Config.STARVATION_INTERVAL - Config.STARVATION_WARNING + 0.5
	hud.warnings.refresh()
	check(pop.starving and not early and hud.warnings.food_warning.visible and "Food shortage: a villager starves in 5." in hud.warnings.food_warning.text, "food at 0: no warning at first, then a countdown over the last 5 s (%s)" % hud.warnings.food_warning.text)
	pop.starve_timer = Config.STARVATION_INTERVAL - 0.2
	check("starves in 1." in hud.warnings.food_warning_text(), "the countdown ends at 1")
	pop.starve_timer = Config.STARVATION_INTERVAL - Config.STARVATION_WARNING + 0.5
	check("Assign a farmer" in hud.warnings.food_warning.text, "a free farm and a farmer without one: assign them (%s)" % hud.warnings.food_warning.text)
	pop.assign_farmer(farm)
	for c in pop.civilians.duplicate():
		if c.role == "farmer" and c != farm.worker:
			pop.kill(c)
	var tip := hud.warnings.food_warning_text()
	check(tip.begins_with("Food shortage") and tip.ends_with("starves in 5."), "every farm worked: just the warning, no tip (%s)" % tip)
	pop.kill(farm.worker)
	check("Recruit a farmer" in hud.warnings.food_warning_text(), "a farm but no farmer: recruit one")
	game.construction.order_tear_down(farm)
	check("Build a farm" in hud.warnings.food_warning_text(), "no farm: build one")
	game.economy.add("food", 10)
	await frames(2)
	hud.warnings.refresh()
	check(not hud.warnings.food_warning.visible, "food in store: no warning (starving %s, timer %.1f, food %.1f, paused %s)" % [pop.starving, pop.starve_timer, game.economy.amount("food"), get_tree().paused])
	game.economy.set_amounts({"food": 500})
	# Toasts arriving in one frame: no more than the cap show.
	for i in 6:
		hud.toast("Toast %d" % i)
	await frames(2)
	check(hud.toasts.get_child_count() == hud.toasts.max_shown, "six toasts in one frame: %d show (%d)" % [hud.toasts.max_shown, hud.toasts.get_child_count()])
	# A toast stays in real time: at a high game speed, longer in game time than it lasts, it still shows.
	var scale := Engine.time_scale
	Engine.time_scale = 6.0
	var toast: Toast = hud.toasts.get_child(hud.toasts.get_child_count() - 1)
	var game_secs := (toast.stay + toast.fade) * 1.2
	var span := ceili(game_secs / Engine.time_scale * 60.0)  # (frames: the bots run at --fixed-fps 60)
	await frames(span)
	check(is_instance_valid(toast) and toast.modulate.a == 1.0, "a toast fades in real time: still shown after %.1f s of game time at speed %.0f" % [game_secs, Engine.time_scale])
	Engine.time_scale = scale


func _press(key: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	return e


## Tab / Shift+Tab through the posted units; U and R on a unit, U on a reserve
## card; Q, V, N and F1.
func _test_unit_keys() -> void:
	var hud := game.hud
	var v := game.player_village
	game.economy.add("gold", 500)
	var corners: Array = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower" and (b as Tower).free_slot() >= 0)
	var a1 := game.army.recruit("archer")
	var a2 := game.army.recruit("archer")
	for pair in [[a1, corners[0]], [a2, corners[1]]]:
		game.army.station(pair[0], pair[1])
		game.army._on_arrived((pair[0] as MilitaryUnit).walker)
	var order := game.army.posted()
	hud.game_keys._unhandled_key_input(_press(KEY_TAB))
	var first := game.selected_unit
	var cam_ok := game.camera.position.distance_to(first.seen_position()) < 2.0
	hud.game_keys._unhandled_key_input(_press(KEY_TAB))
	var second := game.selected_unit
	var back := _press(KEY_TAB)
	back.shift_pressed = true
	hud.game_keys._unhandled_key_input(back)
	check(order.size() >= 2 and first == order[0] and second == order[1] and game.selected_unit == first and cam_ok, "Tab selects the next posted unit and centres the view on it; Shift+Tab goes back")
	hud.game_keys._unhandled_key_input(_press(KEY_U))
	check(hud.upgrade_dialog.visible and hud.upgrade_dialog.unit == first, "U on a selected unit opens its upgrade dialog")
	hud.upgrade_dialog.close()
	var mode: int = game.hero.mode
	hud.game_keys._unhandled_key_input(_press(KEY_R))
	check(first.state != MilitaryUnit.State.STATIONED and game.selected_unit == null and game.hero.mode == mode, "R withdraws the selected unit (and leaves the hero's mode alone)")
	var a3 := game.army.recruit("archer")
	hud.army_page.selected_unit = a3
	game.deselect()
	hud.game_keys._unhandled_key_input(_press(KEY_U))
	check(hud.upgrade_dialog.visible and hud.upgrade_dialog.unit == a3, "U on a reserve card picked in the Army tab opens its upgrade dialog")
	hud.upgrade_dialog.close()
	hud.army_page.selected_unit = null
	for u: MilitaryUnit in [a1, a2]:
		game.army.unstation(u)
	# Q: repair the selected building.
	var corner: Building = corners[2]
	game.economy.add("materials", 500)
	corner.hp = corner.max_hp() * 0.5
	game.select(corner)
	hud.game_keys._unhandled_key_input(_press(KEY_Q))
	check(corner.repairing, "Q orders the selected building's repair")
	game.command("cancel_site", {"building": corner.nid})
	corner.hp = corner.max_hp()
	game.economy.add("materials", -500)
	game.deselect()
	# Shift+Q: every damaged building, nearest the centre first in the queue.
	var near_b: Building = corners[0]
	var far_b: Building = corners[1]
	var centre := Vector2(game.player_village.center)
	if Vector2(near_b.tile).distance_to(centre) > Vector2(far_b.tile).distance_to(centre):
		var swap := near_b
		near_b = far_b
		far_b = swap
	game.economy.add("materials", 1000)
	near_b.hp = near_b.max_hp() * 0.5
	far_b.hp = far_b.max_hp() * 0.5
	var shift_q := _press(KEY_Q)
	shift_q.shift_pressed = true
	hud.game_keys._unhandled_key_input(shift_q)
	check(near_b.repairing and far_b.repairing, "Shift+Q orders every damaged building's repair")
	check(game.construction.queue.find(near_b) < game.construction.queue.find(far_b), "nearest the village centre first in the queue")
	game.command("cancel_site", {"building": near_b.nid})
	game.command("cancel_site", {"building": far_b.nid})
	near_b.hp = near_b.max_hp()
	far_b.hp = far_b.max_hp()
	hud.game_keys._unhandled_key_input(shift_q)
	check(not near_b.repairing and not far_b.repairing, "Shift+Q with nothing damaged does nothing")
	game.economy.add("materials", -1000)
	await _repair_all_short(near_b, shift_q)
	# V: the villager list.
	hud.game_keys._unhandled_key_input(_press(KEY_V))
	var opened := hud.people_panel.visible
	hud.game_keys._unhandled_key_input(_press(KEY_V))
	check(opened and not hud.people_panel.visible, "V opens and closes the villager list")
	# X: the hero's panel.
	hud.game_keys._unhandled_key_input(_press(KEY_X))
	var hero_opened := hud.hero_panel.visible
	hud.game_keys._unhandled_key_input(_press(KEY_X))
	check(hero_opened and not hud.hero_panel.visible, "X shows and hides the hero panel")
	# Shift+X: the hero levels up at once with the XP for it, else nothing happens.
	var lv_key := _press(KEY_X)
	lv_key.shift_pressed = true
	var hero_lv: int = game.hero.level
	game.hero.xp = 0
	hud.game_keys._unhandled_key_input(lv_key)
	check(game.hero.level == hero_lv and not hud.hero_panel.visible, "Shift+X without the XP does nothing")
	game.hero.xp = game.hero.level_up_cost()
	hud.game_keys._unhandled_key_input(lv_key)
	check(game.hero.level == hero_lv + 1 and game.hero.xp == 0 and not hud.hero_panel.visible, "Shift+X with the XP levels the hero up (and doesn't open her panel)")
	# N: a workplace without its worker (whatever the earlier tests left: idle ones come first).
	var idle_before := game.player_village.idle_workplaces()
	hud.game_keys._unhandled_key_input(_press(KEY_N))
	var first_ok := game.selected == (idle_before[0] if not idle_before.is_empty() else null)
	game.deselect()
	var w: Workplace = null
	for b in v.buildings():
		if b is Workplace and b.working() and (b as Workplace).worker_role() != "" and is_instance_valid((b as Workplace).worker):
			w = b
			break
	var reached := false
	if w:
		game.command("unassign_worker", {"building": w.nid})
		for i in game.player_village.idle_workplaces().size():
			hud.game_keys._unhandled_key_input(_press(KEY_N))
			if game.selected == w:
				reached = game.camera.position.distance_to(w.position) < 2.0
				break
		game.command("assign_worker", {"building": w.nid})
	check(first_ok and w != null and reached, "N picks the nearest workplace without its worker (none: nothing), and steps on to the next")
	game.deselect()
	# F1: the list of hotkeys.
	hud.game_keys._unhandled_key_input(_press(KEY_F1))
	var shown := hud.keys_dialog.visible and PopupStack.top() == hud.keys_dialog
	var win := get_window()
	var old_size := win.size
	win.size = Vector2i(1280, 720)
	await frames(3)
	var keys := hud.keys_dialog.scroll
	var bar := keys.get_v_scroll_bar()
	check(
			bar.visible and bar.size.x > 0.0 and hud.keys_dialog.grid.size.x <= keys.size.x - bar.size.x,
			"a list too tall for the screen shows its scroll bar (%.0f px wide), beside its text" % bar.size.x)
	win.size = old_size
	await frames(3)
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	check(shown and not hud.keys_dialog.visible, "F1 shows the hotkeys; Esc closes them")


## F2 (a screenshot), F3 (the log level) and . (call the wave).
func _test_new_keys() -> void:
	var hud := game.hud
	var name_ok := RegEx.create_from_string("^Velirons-Outpost_\\d{4}-\\d{2}-\\d{2}_\\d{2}-\\d{2}-\\d{2}\\.png$").search(Screenshot.file_name()) != null
	var dirs := Screenshot.dirs()
	check(name_ok and not dirs.is_empty() and dirs[-1] == Config.SCREENSHOT_DIR, "F2's screenshot is named Velirons-Outpost_<date>_<time>.png (%s); last resort: %s (%s)" % [Screenshot.file_name(), Config.SCREENSHOT_DIR, dirs])
	hud.game_keys._unhandled_key_input(_press(KEY_F2))  # (headless: nothing drawn, so nothing saved, but no harm)
	check(game.events.entries.any(func(e: Dictionary) -> bool: return (e["text"] as String).begins_with("screenshot: ")), "F2 takes a screenshot (logged)")
	var names: Array[String] = []
	for i in 4:
		hud.game_keys._unhandled_key_input(_press(KEY_F3))
		names.append(game.events.level_name())
	check(names == ["Important", "None", "Debug", "Info"], "F3 cycles the log: Info -> Important -> None -> Debug -> Info (%s)" % [names])
	game.events.cycle_level()
	game.events.cycle_level()
	hud.log_view.refresh()
	check(game.events.shown_level == EventLog.Level.NONE and hud.log_view.lines().is_empty(), "log level None: the log field is empty")
	# An empty log, so that no older line ends meanwhile and moves this one up.
	game.events.entries.clear()
	game.events.shown_level = EventLog.Level.INFO
	game.events.info("fading line")
	var entry := game.events.entries[-1]
	await frames(2)
	var line := hud.log_view.get_child(0) as Label
	check(
			line.visible and line.text == "fading line" and is_equal_approx(line.self_modulate.a, 1.0),
			"back at Info the log shows a new line, unfaded"
	)
	var restyled: Array[bool] = []
	line.theme_changed.connect(func() -> void: restyled.append(true))
	entry["time"] = game.events.now() - EventLog.LIFETIME + LogView.FADE / 2.0
	await frames(3)
	check(
			line.self_modulate.a > 0.0 and line.self_modulate.a < 0.51 and restyled.is_empty(),
			"a line fades at the end of its life without its theme being worked out again each frame"
	)
	game.waves.call_locked = true
	hud.top_bar.refresh()
	hud.game_keys._unhandled_key_input(_press(KEY_PERIOD))
	var held := not game.waves.in_progress()
	game.waves.call_locked = false
	hud.top_bar.refresh()
	hud.game_keys._unhandled_key_input(_press(KEY_PERIOD))
	check(held and game.waves.in_progress(), ". calls the next wave like Call now, only while that button is on")
	game.waves._queue.clear()  # (and that wave is over again, for the tests after this one)
	await clear_enemies()
	await require_until(func() -> bool: return not game.waves.in_progress(), 5.0)
	game.waves.countdown = 99999.0
	game.waves.hold = true


# --- the tactical map (M; docs/ui-design.md §12) -------------------------------------------

func _map_click(m: TacticalMap, local: Vector2, shift := false) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = local
		e.shift_pressed = shift
		m._gui_input(e)


func _test_map() -> void:
	var hud := game.hud
	var m := hud.tactical_map
	var cam := game.camera
	var top := hud.top_bar.map_button.get_parent()
	check(hud.top_bar.map_button.get_index() + 1 == hud.top_bar.book_button.get_index() and top == hud.top_bar.book_button.get_parent(), "the map icon sits left of the library")
	check("M" in Hotkeys.help_lines(Hotkeys.GAME_HELP).map(func(l: PackedStringArray) -> String: return l[0]), "F1's list has M")
	var layers := Settings.map_layers.duplicate()
	hud.set_dock_open(true)
	await frames(2)
	var beside := hud.toasts.get_global_rect().end.x
	hud.game_keys._unhandled_key_input(_press(KEY_M))
	await frames(2)
	check(not hud._portrait and beside < hud._root.size.x - 1.0 and is_equal_approx(hud.toasts.get_global_rect().end.x, hud._root.get_global_rect().end.x) and is_equal_approx(hud.warnings.offset_right, -20.0), "the map covers the sidebar: toasts and warnings centre over it (%.0f, %.0f)" % [beside, hud.toasts.get_global_rect().end.x])
	check(m.visible and PopupStack.top() == m, "M opens the map, a popup")
	check(not cam.is_processing_unhandled_input() and not cam.is_processing(), "the camera takes no input while the map is open")
	check(m.offset_top >= hud._top_h - 0.5, "the map stays under the top bar (%.0f, %.0f)" % [m.offset_top, hud._top_h])
	var clock := game.clock
	await wait(0.5)
	check(game.clock > clock and not get_tree().paused, "the game runs on under the map")
	# Keys that don't need the view work with the map open.
	hud.game_keys._unhandled_key_input(_press(KEY_2))
	var speed_ok := Game.SPEEDS[hud.game.speed_index] == 2.0
	var was_mode: int = game.hero.mode
	hud.game_keys._unhandled_key_input(_press(KEY_B))
	check(speed_ok and game.hero.mode == Hero.Mode.BUILD and m.visible, "2 and B work with the map open, and it stays open")
	game.command("hero_mode", {"mode": was_mode})
	hud.game_keys._unhandled_key_input(_press(KEY_3))
	var cam_zoom := cam.zoom
	var z := m._zoom
	hud.game_keys._unhandled_key_input(_press(KEY_PLUS))
	check(m._zoom > z and cam.zoom == cam_zoom, "+ zooms the map, not the game's view")
	hud.game_keys._unhandled_key_input(_press(KEY_MINUS))
	await _check_map_pan_keys()
	# A drag pans and doesn't pick.
	var c0 := m._center
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = m.size / 2.0
	m._gui_input(e)
	var mm := InputEventMouseMotion.new()
	mm.position = m.size / 2.0 + Vector2(60, 30)
	m._gui_input(mm)
	e = e.duplicate() as InputEventMouseButton
	e.pressed = false
	e.position = mm.position
	m._gui_input(e)
	check(m.visible and m._center != c0, "a drag pans the map and doesn't pick")
	# Shift+click: the view goes there, the map stays.
	var far := game.player_village.center + Vector2i(8, -6)
	cam.focus(Iso.tile_to_world(game.player_village.center))
	_map_click(m, m.to_screen(Iso.tile_to_world(far)), true)
	check(m.visible and cam.position.distance_to(Iso.tile_to_world(far)) < 40.0, "Shift+click centres the view there and keeps the map open (%s)" % str(Iso.to_tile(cam.position)))
	# A click: the view goes there and the map closes.
	var spot := game.player_village.center + Vector2i(-5, 4)
	_map_click(m, m.to_screen(Iso.tile_to_world(spot)))
	check(not m.visible and cam.position.distance_to(Iso.tile_to_world(spot)) < 40.0, "a click centres the view there and closes the map")
	await frames(2)
	check(is_equal_approx(hud.toasts.get_global_rect().end.x, beside), "closed: toasts leave the open sidebar free again")
	# A click on a building selects it too; Shift+click only moves the view.
	var corner: Building = game.player_village.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower")[0]
	game.deselect()
	hud.toggle_map(true)
	_map_click(m, m.to_screen(Iso.tile_to_world(corner.tile)), true)
	var none := game.selected == null and m.visible
	_map_click(m, m.to_screen(Iso.tile_to_world(corner.tile)))
	check(none and not m.visible and game.selected == corner and hud.info_panel.visible, "a click on a tower selects it (its panel open); Shift+click selects nothing")
	game.deselect()
	check(cam.is_processing_unhandled_input() and cam.is_processing(), "closed: the camera takes input again")
	# A cancelled site leaves the building lists before it is freed: the open map draws on.
	hud.toggle_map(true)
	var stock := {}
	for res in Economy.RESOURCES:
		stock[res] = game.economy.amount(res)
	game.economy.add("materials", 100)
	var gone := game.construction.place("watchtower", find_spot("watchtower", game.player_village.center + Vector2i(6, 6)))
	check(gone != null, "a watchtower site to cancel on the open map")
	if gone == null:
		return
	var gone_tile := gone.tile
	game.construction.cancel(gone)
	game.economy.set_amounts(stock)  # (the refund is short of the cost: later checks place sites of their own)
	var left := not game.world.buildings.has(gone) and game.map.building_at(gone_tile) == null and m.building_on(gone_tile) == null
	await frames(3)
	check(left and m.building_on(gone_tile) == null and m.visible, "a cancelled site leaves the building lists at once; the map draws on")
	hud.toggle_map(false)
	# Esc, M, other popups and the view keys close it.
	hud.toggle_map(true)
	hud.escape()
	var esc_ok := not m.visible
	hud.toggle_map(true)
	hud.game_keys._unhandled_key_input(_press(KEY_M))
	check(esc_ok and not m.visible, "Esc and M close the map")
	hud.toggle_map(true)
	hud.toggle_people(true)
	check(not m.visible and hud.people_panel.visible, "another popup (the villager list) closes the map")
	hud.toggle_people(false)
	hud.toggle_map(true)
	cam.focus(Vector2.ZERO)
	hud.game_keys._unhandled_key_input(_press(KEY_Z))
	check(not m.visible and cam.position.distance_to(Iso.tile_to_world(game.player_village.center)) < 2.0, "Z closes the map and moves the view to the village")
	hud.toggle_map(true)
	hud.open_library()
	check(not m.visible, "the library closes the map")
	hud.library.close()
	await frames(2)
	# Placing a building ends when the map opens.
	game.begin_build("watchtower")
	hud.toggle_map(true)
	check(game.mode == Game.Mode.NONE and m.visible, "opening the map ends placing a building")
	# The toggles, remembered.
	(m.buttons["enemies"] as Button).button_pressed = false
	check(not Settings.map_layers["enemies"] and m.buttons["enemies"].modulate.a < 1.0, "a toggle turns its layer off (dimmed)")
	var saved := Settings.save_player()
	var cf := ConfigFile.new()
	cf.load(Settings.PLAYER_FILE)
	check(cf.get_value("ui", "map_layers", {}).get("enemies", true) == false, "the toggles are remembered on the device")
	check(saved == "" and cf.get_value("ui", "language", "") == Settings.language, "the settings save without error, the language with them")
	m.set_layer("enemies", true)
	check(m.buttons["enemies"].button_pressed and m.buttons["enemies"].modulate.a == 1.0, "and back on")
	# Enemies only on watched land.
	var g := game.waves.spawn_at("goblin", game.map.land_spawns(game.player_village.id)[0], game.player_village, 1)
	await frames(2)
	var fog := game.fog
	var i := game.map.index(g.current_tile())
	var seen_all := m.shown_enemies().has(g)
	fog.disabled = false
	var was: Array[int] = [fog.explored_of[fog.local][i], fog.watched_of[fog.local][i]]
	fog.explored_of[fog.local][i] = 1
	fog.watched_of[fog.local][i] = 0
	var hidden := not m.shown_enemies().has(g)
	fog.watched_of[fog.local][i] = 1
	var watched := m.shown_enemies().has(g)
	fog.explored_of[fog.local][i] = was[0]
	fog.watched_of[fog.local][i] = was[1]
	fog.disabled = true
	check(seen_all and hidden and watched, "an enemy shows on the map only where the village watches the land")
	# A post's slot: filled while its unit sits there, a ring while it is away.
	var post: MilitaryPost = null
	for b in game.player_village.buildings():
		if b.kind == "wall_tower" and (b as MilitaryPost).free_slot() == 0:
			post = b
			break
	var archer := game.army.recruit("archer")
	game.army.station(archer, post)
	await require_until(func() -> bool: return archer.state == MilitaryUnit.State.STATIONED, 20.0)
	var sat := m._seated(post, 0)
	archer.out = true  # (as if out on a sortie)
	var away := not m._seated(post, 0)
	archer.out = false
	check(sat and away, "a post's slot shows its unit while it sits there, not while it is away")
	game.command("withdraw_unit", {"unit": archer.nid})
	await frames(2)  # (drawn with every layer on, no errors)
	await clear_enemies()
	hud.close_map()
	Settings.map_layers = layers
	Settings.save_player()


## The open tactical map pans while a pan key is held, but not for one a text
## field took or one already held when the map opened. Leaves the map open.
func _check_map_pan_keys() -> void:
	var m := game.hud.tactical_map
	var moves: Array[Vector2] = []
	for key: Key in [KEY_D, KEY_RIGHT, KEY_W, KEY_UP]:
		moves.append(await _map_pan(key))
	check(
			moves[0].x > 0.0 and moves[1].x > 0.0 and moves[2].y < 0.0 and moves[3].y < 0.0,
			"D, Right, W and Up pan the open map their way (%s)" % [moves],
	)
	var field := LineEdit.new()
	game.hud.add_child(field)
	field.edit()
	var typed := await _map_pan(KEY_W)
	check(typed == Vector2.ZERO and field.text == "w", "W typed into a text field doesn't pan the map (%s)" % typed)
	field.free()
	game.hud.toggle_map(false)
	var held := await _map_pan(KEY_D, true)
	check(m.visible and held == Vector2.ZERO, "D held since before the map opened doesn't pan it (%s)" % held)


## Holds `key` for a few frames through Input: how far the tactical map moved.
## With `open_after` the map is opened once the key is down.
func _map_pan(key: Key, open_after := false) -> Vector2:
	var m := game.hud.tactical_map
	var down := _press(key)
	# A letter types itself.
	down.unicode = key + 32 if key >= KEY_A and key <= KEY_Z else 0
	Input.parse_input_event(down)
	if open_after:
		await frames(2)
		game.hud.toggle_map(true)
	var middle := m.size / 2.0
	var from := m.to_world(middle)
	await frames(3)
	var moved := m.to_world(middle) - from
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)
	return moved


func _test_hotkeys() -> void:
	var hud := game.hud
	var scale := Engine.time_scale
	var speeds_ok := true
	for pair in [[KEY_1, 1.0], [KEY_2, 2.0], [KEY_3, 4.0]]:
		hud.game_keys._unhandled_key_input(_press(pair[0]))
		speeds_ok = speeds_ok and Game.SPEEDS[hud.game.speed_index] == pair[1]
	check(speeds_ok, "1 / 2 / 3 set the speed to 1x / 2x / 4x")
	hud.game_keys._unhandled_key_input(_press(KEY_SPACE))
	var paused := Game.SPEEDS[hud.game.speed_index] == 0.0
	hud.game_keys._unhandled_key_input(_press(KEY_SPACE))
	check(paused and Game.SPEEDS[hud.game.speed_index] == 4.0, "Space pauses, and Space again goes back to 4x")
	# The hero's modes: P / B / E / G / Y / R.
	var was_mode: int = game.hero.mode
	var modes_ok := true
	for pair in [[KEY_B, Hero.Mode.BUILD], [KEY_E, Hero.Mode.EXPLORE], [KEY_G, Hero.Mode.GATHER], [KEY_R, Hero.Mode.REST], [KEY_P, Hero.Mode.PROTECT]]:
		hud.game_keys._unhandled_key_input(_press(pair[0]))
		modes_ok = modes_ok and game.hero.mode == pair[1]
	check(modes_ok and Game.SPEEDS[hud.game.speed_index] == 4.0, "B / E / G / R / P switch the hero to Build / Explore / Gather / Rest / Protect (P no longer pauses)")
	game.command("hero_mode", {"mode": was_mode})
	# U: the selected wall tower is upgraded (queued for a builder).
	var corner: Building = game.player_village.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower" and b.can_upgrade())[0]
	game.economy.add("materials", 500)
	game.select(corner)
	hud.game_keys._unhandled_key_input(_press(KEY_U))
	check(corner.upgrading and game.player_village.construction.queue.has(corner), "U orders the selected tower's upgrade")
	hud.game_keys._unhandled_key_input(_press(KEY_U))
	var refused: Toast = hud.toasts.get_child(hud.toasts.get_child_count() - 1)
	check(refused.text == "Upgrade already ordered", "U again: the upgrade command's refusal shows as a toast (%s)" % refused.text)
	game.command("cancel_site", {"building": corner.nid})
	game.economy.add("materials", -500)
	game.deselect()
	_check_upgrade_key_market()
	# Zoom.
	var cam := game.camera
	cam.zoom = Vector2.ONE
	hud.game_keys._unhandled_key_input(_press(KEY_PLUS))
	var zin := cam.zoom.x
	hud.game_keys._unhandled_key_input(_press(KEY_MINUS))
	hud.game_keys._unhandled_key_input(_press(KEY_MINUS))
	check(zin > 1.0 and cam.zoom.x < 1.0, "+ zooms in, - zooms out")
	for i in 40:
		hud.game_keys._unhandled_key_input(_press(KEY_MINUS))
	check(is_equal_approx(cam.zoom.x, Config.CAMERA_MIN_ZOOM) and Config.CAMERA_MIN_ZOOM < 0.3, "zooming out stops at %.2f" % Config.CAMERA_MIN_ZOOM)
	cam.zoom = Vector2.ONE
	# H: to the hero.
	cam.focus(Iso.tile_to_world(game.player_village.center + Vector2i(15, 15)))
	hud.game_keys._unhandled_key_input(_press(KEY_H))
	check(cam.position.distance_to(game.hero.position) < 2.0, "H centres the view on the hero")
	hud.game_keys._unhandled_key_input(_press(KEY_Z))
	check(cam.position.distance_to(Iso.tile_to_world(game.player_village.center)) < 2.0, "Z centres the view on the village")
	# H held: the view follows her; let go, it stays where it is.
	var key := _press(KEY_H)
	Input.parse_input_event(key)
	game.hero.position += Vector2(200, 100)
	await frames(2)
	check(hud.game_keys.follow_hero and cam.position.distance_to(game.hero.position) < 2.0, "H held keeps the view on the hero")
	var up := key.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)
	var left_at := cam.position
	game.hero.position += Vector2(-200, -100)
	await frames(2)
	check(not hud.game_keys.follow_hero and cam.position == left_at, "H let go: the view stops following")
	await _test_unit_keys()
	# A key typed into a text field is the field's, never the view's.
	var save_dialog := hud.settings.save_dialog
	hud.open_settings()
	hud.settings.save_button.pressed.emit()
	save_dialog.name_edit.text = ""
	save_dialog.name_edit.edit()
	check(not await key_pans(KEY_W) and save_dialog.name_edit.text == "w", "W typed into the save name types it and doesn't pan the view (%s)" % save_dialog.name_edit.text)
	save_dialog.close()
	hud.settings.close()
	check(await key_pans(KEY_W), "the field closed: W pans the view")
	# Esc: the newest popup first, as its Cancel / Close; then the settings.
	for i in 10:
		if PopupStack.top() == null:
			break
		hud.escape()
	game.cancel_mode()
	await frames(1)
	var civ: Civilian = null
	for c in game.population.civilians:
		if game.population.retire_error(c) == "":
			civ = c
			break
	var count := game.population.civilians.size()
	hud.toggle_people(true)
	hud.people_panel.ask_retire(civ)
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	check(civ != null and not hud.confirm_dialog.visible and hud.people_panel.visible and game.population.civilians.size() == count, "Esc closes the newest popup first: the retire question, as Cancel")
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	check(not hud.people_panel.visible and not hud.settings.visible, "Esc again closes the one opened before it")
	hud.set_speed_index(Game.SPEEDS.find(2.0))
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	check(hud.settings.visible and get_tree().paused and hud.settings.gray.visible, "with no popup open, Esc pauses and opens the settings")
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	await frames(1)
	check(not hud.settings.visible and not get_tree().paused and Game.SPEEDS[hud.game.speed_index] == 2.0, "Esc again closes them, and the game goes on at 2x")
	hud.set_speed_index(Game.SPEEDS.find(0.0))
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	hud.game_keys._unhandled_key_input(_press(KEY_ESCAPE))
	await frames(1)
	check(not hud.settings.visible and Game.SPEEDS[hud.game.speed_index] == 0.0, "paused before the settings: still paused after")
	hud.set_speed_index(Game.SPEEDS.find(1.0))
	Engine.time_scale = scale


## U with the marketplace selected: it levels up (Building.is_upgradable), so
## U sends its upgrade like any upgradable building; without the price, the
## command's refusal is the toast. The market is removed again afterwards.
func _check_upgrade_key_market() -> void:
	var hud: Hud = game.hud
	var v := game.player_village
	var had: Dictionary[String, float] = {}
	for res: String in ["food", "materials", "gold"]:
		had[res] = game.economy.amount(res)
		game.economy.add(res, 5000.0)
	var t := find_spot("market", v.center)
	var m: Market = v.construction.place("market", t) as Market if t != Vector2i(-1, -1) else null
	check(m != null, "a marketplace for the U key (%s)" % str(t))
	if m == null:
		return
	m.finish()
	v.construction.queue.erase(m)
	for res: String in had:
		game.economy.add(res, -game.economy.amount(res))
	game.select(m)
	hud.game_keys._unhandled_key_input(_press(KEY_U))
	var last: Toast = hud.toasts.get_child(hud.toasts.get_child_count() - 1)
	var cost := m.upgrade_cost()
	check(not m.upgrading and last.text == "Not enough for the upgrade (%s)" % cost.text(), "U on the marketplace without the price: the command's refusal (%s)" % last.text)
	for res: String in ["food", "materials", "gold"]:
		game.economy.add(res, 5000.0)
	hud.game_keys._unhandled_key_input(_press(KEY_U))
	check(m.upgrading and v.construction.queue.has(m), "U on the marketplace orders its upgrade")
	game.command("cancel_site", {"building": m.nid})
	game.deselect()
	game.world.remove_building(m)
	for res: String in had:
		game.economy.add(res, had[res] - game.economy.amount(res))


## Shift+Q with too little building material (Construction.repair_all): the
## build queue's most urgent bucket first, however near the rest is (a wall
## before a nearer destroyed hut), and a job it can't afford is skipped for a
## cheaper one further down (a wall tower after a badly damaged wall).
func _repair_all_short(tower: Building, shift_q: InputEventKey) -> void:
	var hud: Hud = game.hud
	var v := game.player_village
	var centre := Vector2(v.center)
	var wall: Building = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall")[0]
	var empty := v.huts().filter(func(b: Building) -> bool: return not is_instance_valid((b as Hut).resident) and not (b as Hut).ruined)
	check(not empty.is_empty(), "an empty hut to burn")
	if empty.is_empty():
		return
	var hut: Hut = empty[0]
	var stock := game.economy.amount("materials")
	hut.destroy()
	wall.hp = wall.max_hp() * 0.5
	var wall_cost := wall.repair_cost().materials
	game.economy.add("materials", wall_cost - game.economy.amount("materials"))
	check(Vector2(hut.tile).distance_to(centre) < Vector2(wall.tile).distance_to(centre), "the destroyed hut is nearer the centre than the wall")
	hud.game_keys._unhandled_key_input(shift_q)
	var last: Toast = hud.toasts.get_child(hud.toasts.get_child_count() - 1)
	check(wall.repairing and hut.ruined and hut.complete, "too little material: the wall's repair (a more urgent bucket) goes before the nearer hut's rebuild")
	check(last.text == "Repairing 1 (1 left: not enough material)", "the toast counts what was queued and what is left (%s)" % last.text)
	game.command("cancel_site", {"building": wall.nid})
	hut.ruined = false
	hut.refresh()
	wall.hp = wall.max_hp() * 0.05
	tower.hp = tower.max_hp() * 0.95
	var tower_cost := tower.repair_cost().materials
	game.economy.add("materials", tower_cost - game.economy.amount("materials"))
	check(tower_cost < wall.repair_cost().materials, "the badly damaged wall costs more to mend than the wall tower")
	hud.game_keys._unhandled_key_input(shift_q)
	check(not wall.repairing and tower.repairing, "a repair it can't afford is skipped: the cheaper wall tower after it is still repaired")
	game.command("cancel_site", {"building": tower.nid})
	wall.hp = wall.max_hp()
	tower.hp = tower.max_hp()
	game.economy.add("materials", stock - game.economy.amount("materials"))
	await get_tree().process_frame
