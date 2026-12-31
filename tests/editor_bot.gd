extends "res://tests/bot_base.gd"
## Headless test of the map editor (docs/map-editor-design.md): the title
## button, a map in both views, every tool's edit with its tidy-up and undo /
## redo, the pointer (a drag paints one undo step; one cut short by undo or
## Esc, a dialog or a save leaves nothing out of step), selection and the
## inspector, the checks, the layers, files (save, list, open, delete, and
## their safe writes), the map picker, Play's way into a game and back (the session), and the web's
## big-map warning. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/editor_bot.tscn

var ed: MapEditor


func _run() -> void:
	await _title_button()
	ed = load("res://scenes/map_editor.tscn").instantiate()
	add_child(ed)
	await frames(3)
	check(ed.map != null and ed.map.size == 75 and ed.map.villages.size() == 1, "the editor opens on a generated map (75x75, one village)")
	check(MapChecks.errors(ed.problems).is_empty(), "a generated map has no errors %s" % str(MapChecks.errors(ed.problems).map(func(p: Dictionary) -> String: return p["text"])))
	check(ed.iso.visible and not ed.plan.visible and ed.iso.things.get_child_count() > 100, "isometric view with its trees, village and objects")
	await _views()
	_keys_help()
	await _new_maps()
	_terrain_and_undo()
	_roads()
	_volcano()
	_villages()
	_objects()
	_stale_links()
	_edit_tools()
	_slices()
	await _pointer()
	await _mouse_buttons()
	await _drags_cut_short()
	await _dialogs_end_drags()
	await _save_during_stroke()
	await _unknown_pick()
	await _inspector_and_layers()
	_one_refresh_per_change()
	await _panels_scroll_by_finger()
	await _panels()
	await _portrait_sheet()
	await _files()
	await _session()
	await _play_flow()
	await _web_warning()
	MapPicker.pretend_web = false
	Settings.editor_session = {}
	Settings.custom_map = null
	finish()


func _title_button() -> void:
	var title: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	await frames(2)
	var b := title.editor_button
	check(b != null and b.text == "Map Editor" and b.visible and b.icon != null, "the title screen has a Map Editor button with an icon")
	check(b.get_index() == title.library_button.get_index() + 1, "right below Library")
	check(ResourceLoader.exists(SceneRouter.EDITOR_SCENE), "and the editor's scene is there")
	title.queue_free()
	await frames(2)


## An open, buildable tile near `from` with room around it (`r` tiles all buildable).
func _open_spot(from: Vector2i, r: int = 0, avoid_villages: int = 4) -> Vector2i:
	var m := ed.map
	var pieces := MapTidy.piece_tiles(m)
	var objects := MapTidy.object_tiles(m)
	for d in range(3, m.size):
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				var t := from + Vector2i(dx, dy)
				var ok := true
				for yy in range(-r, r + 1):
					for xx in range(-r, r + 1):
						var p := t + Vector2i(xx, yy)
						if not MapTidy.buildable(m, p, pieces, objects) or m.props.has(p) or m.is_edge(p):
							ok = false
				for v in m.villages:
					if Vector2(t).distance_to(Vector2(v["center"])) < avoid_villages + r:
						ok = false
				if ok:
					return t
	return Vector2i(-1, -1)


func _views() -> void:
	var g := ed._to_grid(ed.camera.position)
	ed.toggle_view()
	await frames(2)
	check(ed.plan_mode and ed.plan.visible and not ed.iso.visible, "Tab / 2D: the top-down view")
	check(ed._to_grid(ed.camera.position).distance_to(g) < 1.5, "the same tile stays in the middle")
	var px := Config.EDITOR_PLAN_TILE_PX
	check(ed.tile_at(Vector2(10.5, 20.5) * px) == Vector2i(10, 20), "a point in the plan is the tile under it")
	ed.toggle_view()
	await frames(2)
	check(not ed.plan_mode and ed.iso.visible and ed._to_grid(ed.camera.position).distance_to(g) < 1.5, "and back to isometric")
	check(ed.tile_at(Iso.tile_to_world(Vector2i(12, 7))) == Vector2i(12, 7), "a point in the isometric view is the tile under it")


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


## F1: the editor's own hotkeys (an InputMap help) in its dialog; F1 or Esc close it.
func _keys_help() -> void:
	ed._unhandled_input(_key(KEY_F1))
	check(ed.ui.has_popup() and ed.ui.keys_dialog.visible and ed.ui.keys_dialog.title.text == "Hotkeys", "F1 shows the editor's hotkeys")
	ed._unhandled_input(_key(KEY_F1))
	check(not ed.ui.has_popup(), "F1 again closes them")
	ed._unhandled_input(_key(KEY_F1))
	ed._unhandled_input(_key(KEY_ESCAPE))
	check(not ed.ui.has_popup(), "so does Esc")


func _new_maps() -> void:
	await ed.ui.generate({"size": 50, "type": "highlands", "seed": "77", "villages": 1, "blank": false})
	check(ed.map.size == 50 and ed.map.map_type == "highlands" and ed.dirty and ed.path == "", "New: a 50x50 highlands map, not saved yet")
	check(ed.map.meta["origin"]["generator_seed"] == 77, "it remembers its generator seed")
	await ed.ui.generate({"size": 100, "type": "temperate", "seed": "", "villages": 3, "blank": false})
	check(ed.map.size == 100 and ed.map.villages.size() == 3, "New: 100x100 with three villages")
	await ed.ui.generate({"size": 75, "type": "temperate", "seed": "", "villages": 1, "blank": true})
	var meadow := ed.map.count_terrain(LegacyMap.Terrain.GRASS) == 75 * 75
	check(ed.map.size == 75 and ed.map.villages.is_empty() and ed.map.objects.is_empty() and meadow,
			"New, blank: all meadow, nothing on it")
	check(ed.problems.any(func(p: Dictionary) -> bool: return p["text"] == "The map has no village"), "a blank map: 'no village' is an error")
	await ed.ui.generate({"size": 75, "type": "temperate", "seed": "38", "villages": 1, "blank": false})
	check(ed.map.size == 75 and not ed.can_undo(), "back to a 75x75 map; undo starts over")
	var type := ed.map.map_type
	ed.set_properties("Props bot", "", "", "desert")
	check(ed.map.map_type == "desert" and ed.map.meta["name"] == "Props bot" and ed.map.meta["origin"]["edited"] and ed.can_undo(), "Properties: an edit like any other (the map counts as edited, one undo step)")
	ed.undo()
	check(ed.map.map_type == type and ed.map.meta["name"] == "" and not ed.map.meta["origin"]["edited"] and not ed.can_undo(), "undo: the old name and type are back")
	ed.set_properties("", "", "", type)
	check(not ed.can_undo(), "properties left as they were: no undo step")


func _terrain_and_undo() -> void:
	var m := ed.map
	var t := _open_spot(m.villages[0]["center"], 1)
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.FOREST
	ed.opts["brush"] = 3
	ed.opts["round"] = false
	ed.opts["fill"] = false
	ed._press(t)
	ed._release(t)
	check(m.is_forest(t) and m.is_forest(t + Vector2i(1, 1)) and m.props.has(t) and str(m.props[t]).begins_with("tree"), "Terrain, forest, brush 3: 3x3 forest, with trees (tidy-up)")
	check(ed.can_undo() and ed.dirty, "one step to undo")
	ed.undo()
	m = ed.map
	check(not m.is_forest(t) and not m.props.has(t), "Undo: the meadow is back")
	ed.redo()
	m = ed.map
	check(m.is_forest(t) and m.props.has(t), "Redo: the forest again")
	ed.opts["terrain"] = LegacyMap.Terrain.GRASS
	ed.opts["fill"] = true
	ed._press(t)
	check(not ed.map.is_forest(t) and not ed.map.props.has(t), "Fill: the whole forest patch back to grass, its trees gone")
	ed.opts["fill"] = false
	ed.tool = "zone"
	ed.opts["zone"] = "swamp"
	ed.opts["brush"] = 1
	ed._press(t)
	ed._release(t)
	check(ed.map.zone(t) == "swamp", "Zone: swamp")
	ed.tool = "decor"
	ed.opts["decor"] = "auto"
	ed._press(t)
	ed._release(t)
	check(ed.map.decor.get(t, "") == "reeds", "Decor, auto: the swamp's reeds")
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.MOUNTAIN
	ed._press(t)
	ed._release(t)
	check(ed.map.is_mountain(t) and not ed.map.decor.has(t) and MapTidy.PEAK_ARTS.has(ed.map.props.get(t, "")), "Mountain: a peak, the decor gone")
	ed.tool = "props"
	ed.opts["prop"] = "mountain_2"
	ed._press(t)
	ed._release(t)
	check(ed.map.props.get(t, "") == "mountain_2", "Trees & peaks: the chosen peak")
	ed.tool = "beach"
	ed.opts["beach"] = true
	var land := _open_spot(t, 0)
	ed._press(land)
	ed._release(land)
	check(not ed.map.beaches.has(land), "a beach away from water is tidied away")


func _roads() -> void:
	var m := ed.map
	var water := Vector2i(-1, -1)
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			var open_water := m.get_terrain(t) == LegacyMap.Terrain.WATER and not m.crossings.has(t)
			if water.x < 0 and open_water and not m.is_edge(t):
				water = t
	ed.tool = "road"
	ed.opts["road"] = "free"
	ed.opts["brush"] = 1
	if water.x >= 0:
		ed._press(water)
		ed._release(water)
		m = ed.map
		var bridged: bool = (
				m.crossings.has(water)
				and int(m.crossings[water][1]) == LegacyMap.Terrain.WATER
				and str(m.crossings[water][0]).begins_with("bridge_")
		)
		check(m.is_road(water) and bridged, "Road over deep water: a bridge")
		# The views draw the layers: the edit reaches them at once.
		var drawn := MapLooks.crossing_art(m, water)
		check(m.is_crossing(water) and drawn.begins_with("bridge_"), "and the layers the views draw show the bridge")
		ed.opts["road"] = "erase"
		ed._press(water)
		ed._release(water)
		check(ed.map.get_terrain(water) == LegacyMap.Terrain.WATER and not ed.map.crossings.has(water),
				"Erase: the water is back, no bridge")
		check(not ed.map.road_at(water) and ed.map.is_water(water), "and in the layers too")
		ed.undo()
		check(ed.map.is_crossing(water), "Undo: the bridge is back in the layers")
		ed.redo()
		check(not ed.map.road_at(water), "Redo: gone again")
	else:
		check(false, "a water tile to bridge")
	var a := _open_spot(ed.map.villages[0]["center"], 0, 8)
	var b := a + Vector2i(6, 3)
	ed.opts["road"] = "path"
	ed._press(a)
	check(ed._road_start == a, "Path: the first click marks the start")
	ed._on_hovered(Iso.tile_to_world(b))
	check(ed.path_preview.size() >= 9 and ed.path_preview[0] == a, "the road to the pointer shows (%d tiles)" % ed.path_preview.size())
	ed._press(b)
	check(ed.map.is_road(a) and ed.map.is_road(b) and ed._road_start == MapEditor.NO_TILE and ed.path_preview.is_empty(), "the second click lays it")
	ed.undo()


func _volcano() -> void:
	var t := _open_spot(ed.map.villages[0]["center"], 2, 10)
	ed.tool = "volcano"
	ed.opts["volcano"] = "add"
	ed.opts["ash"] = true
	ed._press(t)
	var m := ed.map
	check(m.volcanoes.has(t) and m.props.get(t, "") == "volcano" and m.is_mountain(t + Vector2i(1, 1)) and not m.props.has(t + Vector2i(1, 1)), "Volcano: 3x3 mountain, the crater in the middle")
	check(m.zone(t + Vector2i(4, 0)) == "ash", "with ash land around it")
	ed.opts["volcano"] = "remove"
	ed._press(t + Vector2i(1, 0))
	check(not ed.map.volcanoes.has(t) and ed.map.props.get(t, "") != "volcano", "Remove: no volcano (its rock stays)")
	ed.undo()
	ed.undo()
	check(not ed.map.volcanoes.has(t), "undone twice: as before")


func _villages() -> void:
	var t := _open_spot(ed.map.villages[0]["center"], 3, 14)
	ed.tool = "village"
	ed.opts["material"] = "basalt"
	ed._press(t)
	ed._release(t)
	var m := ed.map
	check(m.villages.size() == 2 and m.village_pieces(1).size() == _pieces() and MapChecks.standard_layout(m, 1), "Village: a second one, the standard pieces")
	check(ed.selected.get("type") == "village" and int(ed.selected["index"]) == 1, "and it's selected")
	check(m.village_pieces(1).all(func(p: Dictionary) -> bool: return p.get("material") == "basalt"), "all its pieces are of the material picked (basalt)")
	# A village's spawns are those in its slice: its centre gets a slice of its own.
	ed.tool = "slice"
	ed.opts["slice"] = 1
	ed._press(t)
	ed._release(t)
	ed._run_checks()
	check(ed.problems.any(func(p: Dictionary) -> bool: return p["level"] == "error" and "Village 2 has no spawn" in p["text"]), "it has no spawn yet (none in its slice): an error")
	ed.tool = "village"
	ed._press(t)
	ed._release(t + Vector2i(2, 0))
	var moved := ed.map.village_pieces(1)
	check(ed.map.villages[1]["center"] == t + Vector2i(2, 0) and moved.size() == _pieces() and moved.all(func(p: Dictionary) -> bool: return Vector2(p["tile"]).distance_to(Vector2(t + Vector2i(2, 0))) < 4.5), "drag a village: it moves, pieces and all")
	ed.tool = "piece"
	ed.opts["piece"] = "wall"
	var hut_tile: Vector2i = t + Vector2i(2, 0) + Vector2i(1, -2)  # (a hut of Config.VILLAGE_LAYOUT)
	ed._press(hut_tile)
	check(MapTidy.piece_tiles(ed.map).get(hut_tile, "") == "wall" and not MapChecks.standard_layout(ed.map, 1), "Pieces: a hut becomes a wall (not the standard layout)")
	var mat_at := func(tl: Vector2i) -> String:
		for p in ed.map.village_layout:
			if p["tile"] == tl:
				return str(p.get("material", ""))
		return ""
	check(mat_at.call(hut_tile) == "basalt", "of the material picked")
	ed.opts["material"] = "wood"
	ed.opts["piece"] = MapEditor.PIECE_PAINT_MATERIAL
	ed._press(hut_tile)
	check(mat_at.call(hut_tile) == "wood" and ed.map.village_pieces(1).filter(func(p: Dictionary) -> bool: return p.get("material") == "wood").size() == 1, "Paint material: that piece alone becomes wood")
	var a_hut: Vector2i = t + Vector2i(2, 0) + Vector2i(2, -2)
	ed._press(a_hut)
	var huts := ed.map.village_pieces(1).filter(func(p: Dictionary) -> bool: return p["kind"] == "hut")
	check(huts.size() == 8 and huts.filter(func(p: Dictionary) -> bool: return p["material"] == "wood").size() == 1 and mat_at.call(a_hut) == "wood", "on a hut: that hut alone")
	ed.set_village_material(1, "sandstone")
	check(ed.map.village_pieces(1).all(func(p: Dictionary) -> bool: return p.get("material") == "sandstone"), "the inspector's button: the whole village sandstone")
	ed.opts["material"] = "stone"
	ed.opts["piece"] = "wall"
	ed._run_checks()
	check(ed.problems.any(func(p: Dictionary) -> bool: return p["level"] == "warning" and "Village 2 doesn't have the standard layout" in p["text"]), "a warning, not an error")
	ed.opts["piece"] = MapEditor.PIECE_FLIP
	ed._press(hut_tile)
	check(ed.map.village_layout.any(func(p: Dictionary) -> bool: return p["tile"] == hut_tile and p["flip"]), "Flip turns it")
	ed.opts["piece"] = MapEditor.PIECE_ERASE
	ed._press(hut_tile)
	check(not MapTidy.piece_tiles(ed.map).has(hut_tile), "Erase removes it")
	# A spawn: an edge road tile.
	var edge := Vector2i(-1, -1)
	for s in ed.map.villages[0]["home_spawns"]:
		edge = s
	ed.tool = "spawn"
	ed.select({"type": "village", "index": 1})
	ed._press(edge)
	check(not (ed.map.villages[0]["home_spawns"] as Array).has(edge), "Spawn on an existing one: removed")
	ed._press(edge)
	var holder := ed.map.villages.find_custom(func(v: Dictionary) -> bool: return (v["home_spawns"] as Array).has(edge))
	var edge_slice := int(ed.map.slice_of[ed.map.index(edge)])
	var holder_slice := int(ed.map.slice_of[ed.map.index(ed.map.villages[holder]["center"])]) if holder >= 0 else -1
	check(holder >= 0 and holder_slice == edge_slice, "again: it belongs to the village of its slice, not the selected one")
	ed._press(edge)
	ed.map.slice_of[ed.map.index(edge)] = ed.map.villages.size()
	var undo_size := ed._undo.size()
	ed._press(edge)
	check(ed._undo.size() == undo_size and ed.ui.status_label.text.begins_with("No village has this tile's slice"), "in a slice no village has: refused, with why")
	ed.map.slice_of[ed.map.index(edge)] = edge_slice
	ed._press(edge)
	ed._press(Vector2i(5, 5))
	check(ed.ui.status_label.text.begins_with("A spawn goes on a road tile"), "off the edge road: refused, with why")
	ed.move_village_number(1, -1)
	check((ed.map.villages[1 - holder]["home_spawns"] as Array).has(edge) and ed.map.village_pieces(0).size() == _pieces() - 1, "Number -1: villages 1 and 2 swap")
	ed.select({"type": "village", "index": 0})
	ed.delete_selected()
	check(ed.map.villages.size() == 1 and ed.map.village_pieces(0).size() == _pieces() and ed.map.village_layout.size() == _pieces(), "Delete village: one left, its pieces gone")
	# Add, slices, move, wall, paint, paint a hut, village material, flip, erase, four spawns, swap, delete.
	for k in 15:
		ed.undo()
	check(ed.map.villages.size() == 1 and (ed.map.villages[0]["home_spawns"] as Array).has(edge), "everything undone")


func _objects() -> void:
	var m := ed.map
	var n := m.objects.size()
	var t := _open_spot(m.villages[0]["center"], 1, 6)
	ed.tool = "object"
	ed.opts["object"] = "treasure"
	ed.opts["object_size"] = 1
	ed._press(t)
	ed._release(t)
	check(ed.map.objects.size() == n + 1 and ed.map.objects[n]["kind"] == "treasure" and ed.map.objects[n]["art"] == "chest", "Objects: a treasure (a chest)")
	ed.set_object_field("treasure", "shrine")
	check(ed.map.objects[n]["treasure"] == "shrine" and ed.map.objects[n]["art"] == "shrine", "its kind changes, and its art with it")
	var c := _open_spot(t, 0, 6)
	ed.opts["object"] = "camp"
	ed._press(c)
	ed._release(c)
	check(ed.map.objects.size() == n + 2 and int(ed.map.objects[n + 1]["guards"]) == n and int(ed.map.objects[n]["guard"]) == n + 1, "a camp guards the nearest unguarded treasure")
	ed.tool = "object"
	ed._press(t)
	ed._release(t + Vector2i(1, 0))
	check(ed.map.objects[n]["position"] == t + Vector2i(1, 0), "drag an object: it moves")
	ed.select({"type": "object", "index": n})
	ed.delete_selected()
	check(ed.map.objects.size() == n, "deleting a treasure takes its camp along")
	ed.undo()
	check(ed.map.objects.size() == n + 2 and int(ed.map.objects[n + 1]["guards"]) == n, "undo: both back, still linked")
	var r := MapJson.read(MapJson.write(ed.map))
	check(r["map"] != null, "the edited map writes and reads back")


## The tools on links no editor edit makes (a tool- or script-made map): they
## put the camp and treasure links right instead of failing.
func _stale_links() -> void:
	var spot := func(k: int) -> Vector2i: return Vector2i(5 + 3 * k, 5)
	# Treasures 0-2 and two camps: camp 3 guards treasure 0, but the treasure
	# doesn't name it; treasure 1 names treasure 2 as its camp; camp 4 names
	# an object past the end.
	var stale := func() -> LegacyMap:
		var s := ed.map.copy()
		s.objects.clear()
		for k in 3:
			s.objects.append({"kind": "treasure", "position": spot.call(k), "size": 1, "tier": 1, "guard": 2 if k == 1 else -1, "reward": {"gold": 50}})
		s.objects.append({"kind": "camp", "position": spot.call(3), "size": 1, "tier": 1, "guards": 0, "monsters": []})
		s.objects.append({"kind": "camp", "position": spot.call(4), "size": 1, "tier": 1, "guards": 99, "monsters": []})
		return s
	var m: MapData = stale.call()
	EditorTools.delete_object(m, 0)
	check(m.objects.size() == 3 and m.objects.all(func(o: Dictionary) -> bool: return o["position"] != spot.call(3)), "a stale treasure link: deleting the treasure still takes the camp naming it along")
	m = stale.call()
	EditorTools.delete_object(m, 1)
	check(m.objects.size() == 4 and m.objects.any(func(o: Dictionary) -> bool: return o["position"] == spot.call(2)), "a treasure naming a non-camp: deleting it leaves that object")
	m = stale.call()
	EditorTools.delete_object(m, 2)
	check(m.objects.size() == 4 and int(m.objects[2]["guards"]) == 0 and int(m.objects[0]["guard"]) == 2 and int(m.objects[3]["guards"]) == -1, "delete with stale camp links: no error, the links put right")
	EditorTools.delete_object(m, 0)
	check(m.objects.size() == 2 and m.objects.all(func(o: Dictionary) -> bool: return o["position"] != spot.call(3)), "deleting a treasure its camp named takes that camp along")
	EditorTools.set_object_field(m, 1, "guards", 0)
	check(int(m.objects[1]["guards"]) == 0 and int(m.objects[0]["guard"]) == 1, "a camp picks a treasure")
	EditorTools.set_object_field(m, 1, "guards", m.objects.size() + 3)
	check(int(m.objects[1]["guards"]) == -1 and int(m.objects[0]["guard"]) == -1, "a guard index past the end: no error, the camp guards nothing")
	check(MapChecks.run(m).any(func(p: Dictionary) -> bool: return p["level"] == "error" and "guards no treasure" in p["text"]), "and the checks say so")
	# A piece without "flip" (a tool-made layout): Flip turns it.
	var piece: Dictionary = m.village_layout[0]
	piece.erase("flip")
	EditorTools.flip_piece(m, piece["tile"])
	check(piece.get("flip") == true, "Flip on a piece without \"flip\": it turns")


## The Terrain and Pieces tools offer every terrain and every piece a map can hold.
func _tables_match() -> void:
	var terrains := EditorToolsPanel.TERRAIN_NAMES.keys()
	check(terrains == LegacyMap.Terrain.values(), "every terrain has its words, in the enum's order %s" % str(terrains))
	var placed := DataTable.plain(BuildingData.ids().filter(BuildingData.placed_by_map))
	var kinds := MapJson.PIECE_KINDS.duplicate()
	placed.sort()
	kinds.sort()
	check(kinds == placed, "a map file's pieces are the building kinds a map places %s" % str(placed))
	ed.ui.set_tool("piece")
	var words := _texts(ed.ui.tools_panel.options)
	var first := words.find("Wall")
	var want := ["Wall", "Gate", "Wall tower", "Hut", "Town hall", "Flip", "Paint material", "Erase"]
	var shown := words.slice(maxi(first, 0), first + want.size())
	check(shown == want, "the Pieces tool offers each piece, then its edits %s" % str(shown))


## The edit functions by themselves, on a copy of the map: the piece edits
## refuse a tile without a piece, a piece placed on one of its size changes
## its kind, a new object of every kind and size gets its defaults, and each
## zone's open ground is what its data says.
func _edit_tools() -> void:
	var m := ed.map.copy()
	var t := _open_spot(m.villages[0]["center"], 1, 6)
	var refused: Array = [EditorTools.erase_piece(m, t), EditorTools.flip_piece(m, t), EditorTools.set_piece_material(m, t, "wood")]
	check(refused.all(func(r: Variant) -> bool: return r is String and r == "No village piece there"), "Erase, Flip and Paint material where no piece is: refused %s" % str(refused))
	var outside: Variant = EditorTools.erase_piece(m, Vector2i(-1, -1))
	check(outside is String and outside == "Outside the map", "a piece edit outside the map: refused")
	var hut: Dictionary = m.village_layout.filter(func(p: Dictionary) -> bool: return p["kind"] == "hut")[0]
	var material: Variant = hut.get("material")
	var pieces := m.village_layout.size()
	var placed: Variant = EditorTools.place_piece(m, hut["tile"], "wall", 0, "wood")
	check(placed is Array and hut["kind"] == "wall" and hut.get("material") == material and m.village_layout.size() == pieces, "a wall placed on a hut: the hut becomes a wall of its own material")
	check(EditorTools.place_piece(m, hut["tile"], "town_hall", 0, "wood") is String, "a piece of another size on it: refused")
	EditorTools.set_piece_material(m, hut["tile"], "wood")
	check(hut["material"] == "wood", "Paint material on it: it becomes wood")
	EditorTools.erase_piece(m, hut["tile"])
	check(m.village_layout.size() == pieces - 1, "Erase on it: it is gone")
	var made: Dictionary[String, Dictionary] = {}
	for kind in MapJson.OBJECT_KINDS:
		for size in [1, 2]:
			var i: Variant = _add_somewhere(m, kind, size)
			made["%s %d" % [kind, size]] = m.objects[int(i)] if i is int else {}
	var tr := made["treasure 1"]
	check(tr.get("treasure") is String and tr.get("treasure") == Config.EDITOR_NEW_TREASURE and tr.get("tier") == Config.EDITOR_NEW_TREASURE_TIER and tr.get("reward") == Config.EDITOR_NEW_TREASURE_REWARD, "a new treasure: the editor's default kind, tier and reward %s" % str(tr))
	check(int(made["camp 1"].get("guards", -1)) >= 0 and int(made["camp 2"].get("guards", -1)) >= 0, "a new camp guards a treasure")
	check(made["unlock 1"].get("site") == Config.EDITOR_NEW_UNLOCK_SITE, "a new unlock site: the editor's default site")
	var lairs: Array[Dictionary] = [made["lair 1"], made["lair 2"]]
	var lairs_ok := lairs.all(func(o: Dictionary) -> bool:
		return (
				o.get("theme") == Config.EDITOR_NEW_LAIR and not o.has("art")
				and ArtManifest.SPRITES.has(MapJson.object_art(o))
		))
	check(lairs_ok and made["lair 1"]["size"] == 1 and made["lair 2"]["size"] == 2,
			"a new lair: the default theme at the size placed, drawn with its art at that size")
	var unlisted := 1
	while LairThemeData.find(Config.EDITOR_NEW_LAIR).sizes.has(unlisted):
		unlisted += 1
	# Where a treasure of that size fits, taken away again.
	var spot := int(_add_somewhere(m, MapJson.TREASURE, unlisted))
	var at: Vector2i = m.objects[spot]["position"]
	EditorTools.delete_object(m, spot)
	var why: Variant = EditorTools.add_object(m, MapJson.LAIR, at, unlisted)
	var named: bool = why is String and LairThemeData.find(Config.EDITOR_NEW_LAIR).display_name in why
	check(named, "a lair of a size its theme doesn't come in: refused, with why (%s)" % str(why))
	check(made["ruin 1"].get("building") == "watchtower" and made["ruin 2"].get("building") == "barracks", "a new ruin: a watchtower, a barracks for 2x2")
	check(MapJson.read(MapJson.write(m))["map"] != null, "a map with new objects of every kind writes and reads back")
	var wrong: Array[String] = []
	for z in ZoneData.ids():
		m.set_zone(t, z)
		var desert := MapTidy.ground(m, t) == LegacyMap.Terrain.DESERT
		if desert != (z == &"steppe"):
			wrong.append(String(z))
	check(wrong.is_empty(), "the steppe's open ground is desert, every other zone's grass %s" % str(wrong))


## Adds an object of `kind` and `size` on the first tile of `m` that takes it:
## its index, or the last refusal.
func _add_somewhere(m: MapData, kind: String, size: int) -> Variant:
	var why: Variant = "no tile"
	var pieces := MapTidy.piece_tiles(m)
	var objects := MapTidy.object_tiles(m)
	for y in range(2, m.size - 2):
		for x in range(2, m.size - 2):
			if not MapTidy.buildable(m, Vector2i(x, y), pieces, objects):
				continue
			why = EditorTools.add_object(m, kind, Vector2i(x, y), size)
			if why is int:
				return why
	return why


func _slices() -> void:
	ed.tool = "slice"
	ed.opts["slice"] = 3
	ed.opts["brush"] = 1
	ed._press(Vector2i(2, 2))
	ed._release(Vector2i(2, 2))
	check(ed.map.slice_of[ed.map.index(Vector2i(2, 2))] == 3, "Slice: painted")
	ed.recompute_slices()
	var m := ed.map
	check(m.slice_of.count(0) == m.size * m.size, "Recompute from the villages: one village, one slice")


## The pointer: a press, a drag over tiles and a release paint one undo step.
func _pointer() -> void:
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.DESERT
	ed.opts["brush"] = 1
	ed.opts["fill"] = false
	var a := _open_spot(ed.map.villages[0]["center"], 1, 8)
	var b := a + Vector2i(4, 0)
	var undo0 := ed._undo.size()
	ed.view_tile(a + Vector2i(2, 0))
	await frames(2)
	Layout.touch = false
	await _mouse(a, true)
	for k in range(1, 5):
		await _move(a + Vector2i(k, 0))
	await _mouse(b, false)
	var all_desert := true
	for k in 5:
		all_desert = all_desert and ed.map.get_terrain(a + Vector2i(k, 0)) == LegacyMap.Terrain.DESERT
	check(all_desert, "a drag paints every tile along it")
	check(ed._undo.size() == undo0 + 1, "one undo step for the whole stroke")
	var cam := ed.camera.position
	ed.tool = "file"
	await _mouse(a + Vector2i(0, 3), true)
	await _move(a + Vector2i(6, 6))
	await _mouse(a + Vector2i(6, 6), false)
	check(ed.camera.position != cam, "with the File tab open a drag pans the map")
	ed.view_tile(a)
	await frames(2)
	ed.select({})
	await _mouse(a, true)
	await _mouse(a, false)
	check(ed.selected.get("type") == "tile" and ed.selected.get("tile") == a and ed._undo.size() == undo0 + 1, "and a click selects the tile, editing nothing")


## The right button: let go where it was pressed, it's the tool's opposite
## there (erase; Zone and Slice take the tile's); dragged, it pans.
func _mouse_buttons() -> void:
	Layout.touch = false
	var m := ed.map
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.DESERT
	ed.opts["brush"] = 1
	ed.opts["fill"] = false
	var a := _open_spot(m.villages[0]["center"], 1, 8)
	ed.view_tile(a)
	await frames(2)
	await _mouse(a, true)
	await _mouse(a, false)
	check(m.get_terrain(a) == LegacyMap.Terrain.DESERT, "Terrain: a left click paints")
	var undo0 := ed._undo.size()
	await _mouse(a, true, MOUSE_BUTTON_RIGHT)
	await _mouse(a, false, MOUSE_BUTTON_RIGHT)
	check(m.get_terrain(a) == LegacyMap.Terrain.GRASS and ed._undo.size() == undo0 + 1,
			"a right-click puts grass back (one undo step)")
	var cam := ed.camera.position
	var before := m.to_bytes()
	await _mouse(a, true, MOUSE_BUTTON_RIGHT)
	await _move(a + Vector2i(4, 4), MOUSE_BUTTON_MASK_RIGHT)
	await _move(a + Vector2i(8, 8), MOUSE_BUTTON_MASK_RIGHT)
	await _mouse(a + Vector2i(8, 8), false, MOUSE_BUTTON_RIGHT)
	check(ed.camera.position != cam and m.to_bytes() == before and ed._undo.size() == undo0 + 1, "a right drag pans and edits nothing")
	ed.tool = "decor"
	ed.opts["decor"] = "auto"
	ed._press(a)
	ed._release(a)
	var had := m.decor.has(a)
	ed._erase(a)
	check(had and not m.decor.has(a), "Decor: a right-click erases it")
	ed.tool = "road"
	ed.opts["road"] = "free"
	ed._press(a)
	ed._release(a)
	had = m.is_road(a)
	ed._erase(a)
	check(had and not m.is_road(a), "Road: a right-click erases it")
	ed.opts["road"] = "path"
	ed._press(a)
	ed._erase(a + Vector2i(3, 0))
	check(ed._road_start == MapEditor.NO_TILE and ed.path_preview.is_empty() and not m.is_road(a), "a road being laid: a right-click cancels it")
	ed.opts["road"] = "free"
	ed.tool = "zone"
	ed.opts["zone"] = "meadow"
	m.set_zone(a, "swamp")
	ed._erase(a)
	check(ed.opts["zone"] == "swamp", "Zone: a right-click takes the tile's zone")
	ed.tool = "slice"
	ed.opts["slice"] = 5
	ed._erase(a)
	check(int(ed.opts["slice"]) == int(m.slice_of[m.index(a)]), "Slice: and its slice")
	var forest := -1
	for i in m.terrain.size():
		if m.terrain[i] == LegacyMap.Terrain.FOREST:
			forest = i
			break
	ed.tool = "props"
	var n := ed._undo.size()
	ed._erase(Vector2i(forest % m.size, forest / m.size))
	check(ed._undo.size() == n and m.terrain[forest] == LegacyMap.Terrain.FOREST,
			"Trees, peaks: a right-click does nothing")
	ed.tool = "volcano"
	ed._erase(a)
	check(ed._undo.size() == n and ed.ui.status_label.text == "No volcano there", "Volcano: nothing to remove, it says so")
	ed.tool = "spawn"
	ed._erase(a)
	check(ed._undo.size() == n and ed.ui.status_label.text == "No spawn there", "Spawn: nothing to remove, it says so")
	await wait(ed.ui.status_time - 0.5)
	var kept := ed.ui.status_label.text == "No spawn there"
	await wait(0.6)
	check(kept and ed.ui.status_label.text.begins_with(MapJson.map_name(m)), "the message goes after its time")
	var spawns: Array = m.villages[0]["home_spawns"]
	var sp: Vector2i = spawns[0]
	var count := spawns.size()
	ed._erase(sp)
	check((ed.map.villages[0]["home_spawns"] as Array).size() == count - 1, "and a spawn goes")
	ed.undo()
	m = ed.map
	ed.tool = "piece"
	var wall: Vector2i = m.village_pieces(0).filter(func(p: Dictionary) -> bool: return p["kind"] == "wall")[0]["tile"]
	ed._erase(wall)
	check(not MapTidy.piece_tiles(ed.map).has(wall), "Pieces: a right-click removes one")
	ed.undo()
	ed.tool = "object"
	ed.opts["object"] = "treasure"
	ed.opts["object_size"] = 1
	var objects := ed.map.objects.size()
	ed._press(a)
	ed._release(a)
	ed._erase(a)
	check(ed.map.objects.size() == objects and ed.selected.is_empty(), "Objects: a right-click deletes the one there")
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.FOREST


## A drag keeps the map's derived data true while it goes on, and one cut
## short (undo, Esc, Delete) leaves nothing out of step: a stroke is its own
## undo step (Esc takes it back instead), a village or object being moved is
## dropped, a pick waiting for a click ends.
func _drags_cut_short() -> void:
	Layout.touch = false
	var brush := int(ed.opts["brush"])
	var a := _open_spot(ed.map.villages[0]["center"], 2, 8)
	ed.view_tile(a + Vector2i(2, 0))
	await frames(2)
	ed.tool = "slice"
	var s := ed.map.slices.size()
	ed.opts["slice"] = s
	ed.opts["brush"] = 1
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	check(ed.map.slices.size() == s + 1 and int(ed.map.slices[s]["tiles"]) == 2, "a Slice stroke: the slices' centres and sizes follow while it is dragged")
	await _mouse(a + Vector2i(1, 0), false)
	ed.undo()
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.FOREST
	ed.opts["fill"] = false
	var before := ed.map.to_bytes()
	check(ed.map.slices.size() == s, "and its undo takes the new slice away")
	var third := ed.map.get_terrain(a + Vector2i(2, 0))
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	var painted := ed.map.get_terrain(a + Vector2i(1, 0)) == LegacyMap.Terrain.FOREST
	ed.undo()
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	check(painted and ed.map.to_bytes() == before and ed.can_redo(), "undo during a stroke takes back the stroke so far, and the rest of the drag paints nothing")
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	var esc_painted := ed.map.get_terrain(a + Vector2i(1, 0)) == LegacyMap.Terrain.FOREST
	get_viewport().push_input(_key(KEY_ESCAPE), true)
	await frames(1)
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	check(esc_painted and ed.map.to_bytes() == before and ed.can_redo(), "Esc during a stroke takes it back: the map is as before and no undo step was added (redo, cleared by any new one, is untouched)")
	# A map back at its saved state by a new edit still counts as unsaved; Esc
	# taking back a stroke on it leaves that so (the stacks start over here).
	ed.set_map(ed.map, ed.path, false)
	ed.view_tile(a + Vector2i(2, 0))
	await frames(2)
	var saved := ed.map.to_bytes()
	var ground := ed.map.get_terrain(a)
	await _mouse(a, true)
	await _mouse(a, false)
	ed.opts["terrain"] = ground
	await _mouse(a, true)
	await _mouse(a, false)
	ed.opts["terrain"] = LegacyMap.Terrain.FOREST
	var back := ed.map.to_bytes() == saved and ed.dirty
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	get_viewport().push_input(_key(KEY_ESCAPE), true)
	await frames(1)
	await _mouse(a + Vector2i(1, 0), false)
	check(back and ed.map.to_bytes() == saved and ed.dirty, "and Esc leaves unsaved changes as they were, even on a map edited back to its saved state")
	var objects := ed.map.objects.size()
	ed.select({"type": "object", "index": 0})
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	get_viewport().push_input(_key(KEY_DELETE), true)
	await frames(1)
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	var deleted := ed.map.objects.size() == objects - 1
	ed.undo()
	var stroke_kept := (
			ed.map.objects.size() == objects
			and ed.map.get_terrain(a) == LegacyMap.Terrain.FOREST
			and ed.map.get_terrain(a + Vector2i(2, 0)) == third
	)
	ed.undo()
	check(deleted and stroke_kept and ed.map.to_bytes() == before, "Delete during a stroke: the stroke so far is one undo step, the delete the next")
	ed.tool = "object"
	ed.opts["object"] = "treasure"
	ed.opts["object_size"] = 1
	await _mouse(a, true)
	await _mouse(a, false)
	var added := ed.map.objects.size() == objects + 1
	await _mouse(a, true)
	ed.undo()
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	OS.remove_logger(errors)
	check(added and ed.map.objects.size() == objects and errors.seen.is_empty(), "an object being moved when undo takes it away: the move is dropped (%s)" % str(errors.seen))
	await _mouse(a, true)
	await _mouse(a, false)
	await _mouse(a, true)
	get_viewport().push_input(_key(KEY_DELETE), true)
	await frames(1)
	errors = ErrorLog.new()
	OS.add_logger(errors)
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	OS.remove_logger(errors)
	check(ed.map.objects.size() == objects and errors.seen.is_empty(), "and when Delete takes it away (%s)" % str(errors.seen))
	ed.undo()
	ed.undo()
	await _mouse(a, true)
	await _mouse(a, false)
	ed.start_pick(MapEditor.PickWhat.FRONT, ed.map.objects.size() - 1)
	ed.undo()
	check(ed.pick_mode.is_empty() and ed.map.objects.size() == objects and ed.map.to_bytes() == before, "and a pick for an object ends with undo")
	ed.tool = "village"
	var c: Vector2i = ed.map.villages[0]["center"]
	ed.view_tile(c)
	await frames(2)
	await _mouse(c, true)
	var picked: bool = ed.selected.get("type") == "village"
	get_viewport().push_input(_key(KEY_DELETE), true)
	await frames(1)
	errors = ErrorLog.new()
	OS.add_logger(errors)
	await _move(c + Vector2i(2, 0))
	await _mouse(c + Vector2i(2, 0), false)
	OS.remove_logger(errors)
	var gone := ed.map.villages.is_empty()
	ed.undo()
	check(picked and gone and errors.seen.is_empty() and ed.map.to_bytes() == before, "a village being moved when Delete takes it away: the move is dropped (%s)" % str(errors.seen))
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.FOREST
	ed.opts["brush"] = brush


func _press_key(code: Key, ctrl: bool = false) -> void:
	var e := _key(code)
	e.command_or_control_autoremap = ctrl
	get_viewport().push_input(e, true)
	await frames(1)


## A dialog opened by a key during a drag ends it: a stroke is its own undo
## step, an object being moved stays, and one Esc leaves only the map.
func _dialogs_end_drags() -> void:
	var brush := int(ed.opts["brush"])
	ed.opts["brush"] = 1
	var a := _open_spot(ed.map.villages[0]["center"], 2, 8)
	# Room on the screen beside the dialogs, which open in its middle.
	ed.view_tile(a + Vector2i(9, 9))
	await frames(2)
	var before := ed.map.to_bytes()
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	await _press_key(KEY_F1)
	await _check_drag_ended(ed.ui.keys_dialog, a, before, "F1 during a stroke")
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	await _press_key(KEY_S, true)
	await _check_drag_ended(ed.ui.properties_dialog, a, before, "Ctrl+S on a map with no name during a stroke")
	ed.tool = "object"
	ed.opts["object"] = "treasure"
	ed.opts["object_size"] = 1
	await _mouse(a, true)
	await _mouse(a, false)
	var placed := ed.map.to_bytes()
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	await _press_key(KEY_F1)
	await _press_key(KEY_ESCAPE)
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	check(
			placed != before and not ed.ui.has_popup() and ed.map.to_bytes() == placed,
			"F1 while an object is moved: the move is dropped")
	ed.undo()
	ed.tool = "terrain"
	ed.opts["brush"] = brush


## `dialog` was opened during a stroke from `a` to the tile right of it, on the map `before`.
func _check_drag_ended(dialog: Dialog, a: Vector2i, before: PackedByteArray, what: String) -> void:
	var stroke := ed.map.to_bytes()
	# Beside the dialog, clear of the side panels.
	var behind := a + Vector2i(4, -2)
	check(dialog.visible and stroke != before and ed.can_undo(), "%s opens its dialog, the stroke so far stays" % what)
	await _move(behind)
	check(
			not ed.ui.is_over_panel(_screen(behind)) and ed.map.to_bytes() == stroke,
			"%s: motion behind the dialog paints nothing" % what)
	await _press_key(KEY_ESCAPE)
	await _move(a + Vector2i(2, 1))
	check(
			not ed.ui.has_popup() and ed.map.to_bytes() == stroke,
			"%s: one Esc closes the dialog, and motion after it paints nothing" % what)
	await _mouse(a + Vector2i(2, 1), false)
	ed.undo()
	check(ed.map.to_bytes() == before, "%s: the stroke so far is one undo step" % what)


## Ctrl+S on a map with a name during a stroke saves what its undo step holds;
## held, it doesn't pan the view as S alone does.
func _save_during_stroke() -> void:
	var brush := int(ed.opts["brush"])
	ed.opts["brush"] = 1
	ed.set_properties("Stroke bot map", "", "", ed.map.map_type)
	var a := _open_spot(ed.map.villages[0]["center"], 2, 8)
	ed.view_tile(a)
	await frames(2)
	var before := ed.map.to_bytes()
	await _mouse(a, true)
	await _move(a + Vector2i(1, 0))
	await _press_key(KEY_S, true)
	var p := ed.path
	var stroke := ed.map.to_bytes()
	await _move(a + Vector2i(2, 0))
	await _mouse(a + Vector2i(2, 0), false)
	check(
			p != "" and stroke != before and ed.map.to_bytes() == stroke and not ed.dirty,
			"Ctrl+S during a stroke saves it and ends it: no unsaved changes, the rest of the drag paints nothing")
	ed.undo()
	var undone := ed.map.to_bytes() == before and ed.dirty
	ed.redo()
	var file: MapData = MapLibrary.load_file(p)["map"]
	check(
			undone and not ed.dirty and file != null and MapJson.write(file) == MapJson.write(ed.map),
			"the file holds what the stroke's undo step does")
	var saves := [0]
	var count := func() -> void: saves[0] += 1
	ed.changed.connect(count)
	var panned := await key_pans(KEY_S, ed.camera, true)
	ed.changed.disconnect(count)
	check(not panned and saves[0] == 1, "Ctrl+S held saves once (%d) and doesn't pan the view" % saves[0])
	check(await key_pans(KEY_S, ed.camera), "S alone pans it")
	check(await key_pans(KEY_W, ed.camera, false, true), "and so does Shift+W")
	MapLibrary.delete(p)
	ed.path = ""
	ed.undo()
	ed.undo()
	ed.opts["brush"] = brush


func _screen(t: Vector2i) -> Vector2:
	return ed.camera.world_to_screen(ed.to_world(Vector2(t)))


func _mouse(t: Vector2i, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = _screen(t)
	e.global_position = e.position
	get_viewport().push_input(e, true)
	await frames(1)


func _move(t: Vector2i, mask: MouseButtonMask = MOUSE_BUTTON_MASK_LEFT) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _screen(t)
	e.global_position = e.position
	e.button_mask = mask
	get_viewport().push_input(e, true)
	await frames(1)


## start_pick with a value outside PickWhat changes nothing: the pick waiting
## for a click stays as it was (Esc then ends it).
func _unknown_pick() -> void:
	ed.start_pick(MapEditor.PickWhat.FRONT, 0)
	var waiting := ed.pick_mode.duplicate()
	var unknown: int = MapEditor.PickWhat.size()
	ed.start_pick(unknown as MapEditor.PickWhat, 0)
	check(ed.pick_mode == waiting, "a pick for an unknown value changes nothing (%s)" % str(ed.pick_mode))
	get_viewport().push_input(_key(KEY_ESCAPE), true)
	await frames(1)
	check(ed.pick_mode.is_empty(), "and Esc ends the pick still waiting")


func _inspector_and_layers() -> void:
	var ui := ed.ui
	ed.select({"type": "object", "index": 0})
	await frames(1)
	check(ui.inspector.selection.get_child_count() > 2 and (ui.inspector.selection.get_child(0) as Label).text.begins_with(str(ed.map.objects[0]["kind"]).capitalize()), "Inspector: the selected object, with its fields")
	ed.select({"type": "village", "index": 0})
	await frames(1)
	check((ui.inspector.selection.get_child(0) as Label).text.begins_with("Village 1"), "the selected village")
	ed.select({"type": "tile", "tile": Vector2i(3, 4)})
	await frames(1)
	check((ui.inspector.selection.get_child(0) as Label).text.begins_with("Tile 3, 4"), "a tile")
	for k in ed.layers:
		if k != "flow":
			ed.layers[k] = true
	ed.layers["flow"] = 0
	ed.redraw_layers()
	await frames(2)
	ed.toggle_view()
	await frames(2)
	ed.toggle_view()
	check(true, "every layer drawn in both views")
	for k in ["zones", "slices", "grid", "passable", "buildable", "rings"]:
		ed.layers[k] = false
	ed.layers["flow"] = -1
	ed.redraw_layers()
	check(ui.inspector.problems.get_child_count() >= 1, "the problems list is filled")
	for t in MapEditor.TOOLS:
		ui.set_tool(t)
		await frames(1)
	check(ed.tool == MapEditor.TOOLS[-1] and ui.tools_panel.options.get_child_count() > 1, "every tool has its options")
	_tables_match()
	ui.set_tool("file")
	ed.select({})
	ed.hover = Vector2i(5, 6)
	ui.show_hover(ed.hover)
	await frames(1)
	check(
			ui.inspector.tile_words.is_visible_in_tree() and ui.inspector.tile_words.text.begins_with("Tile 5, 6"),
			"the inspector shows the tile under the pointer")
	var v0: Vector2i = ed.map.villages[0]["center"]
	ui.show_hover(v0 + Vector2i(0, 4))
	check(_texts(ui.inspector.tile_box).any(func(t: String) -> bool: return t.begins_with("Road steps to village 1")), "with its road steps to each village")
	var labels := ui.inspector.tile_box.get_children()
	ui.show_hover(ed.hover)
	ui.show_hover(Vector2i(-1, -1))
	check(
			ui.inspector.tile_box.get_children() == labels
			and labels.all(func(l: Label) -> bool: return not l.visible),
			"off the map it shows nothing, and the labels stay for the next tile")
	ui.show_hover(v0 + Vector2i(0, 4))
	check(
			ui.inspector.tile_box.get_children() == labels
			and labels.all(func(l: Label) -> bool: return l.visible and l.text != ""),
			"back on the road, the same labels show it again")


## One change shows the selection's entries once, right away, and leaves the
## layer switches standing (they follow in place).
func _one_refresh_per_change() -> void:
	var inspector := ed.ui.inspector
	var before := ed.map.to_bytes()
	var switches := inspector.layers.get_children()
	ed.select({"type": "village", "index": 0})
	check(
			_shown_once(ed.set_village_material.bind(0, "wood")) and _shown_once(ed.undo) and _shown_once(ed.redo),
			"an edit, undo and redo each show the selection once")
	var spot := _open_spot(ed.map.villages[0]["center"], 2, 12)
	ed.tool = "object"
	ed.opts["object"] = String(MapJson.CAMP)
	ed.opts["object_size"] = 1
	check(
			_shown_once(ed._press.bind(spot)) and ed.selected == {"type": "object", "index": ed.object_at(spot)},
			"placing an object shows it once, selected")
	ed.select({})
	check(_shown_once(ed._erase.bind(spot)) and ed.object_at(spot) < 0, "a right-click takes it away in one go too")
	ed.undo()
	var camp := ed.object_at(spot)
	ed.select({"type": "object", "index": camp})
	check(_shown_once(ed.set_object_field.bind("tier", 2)), "so does a field of an object")
	check(
			_shown_once(ed.delete_selected) and _texts(inspector.selection)[-1].begins_with("Nothing selected"),
			"deleting it shows once that nothing is selected")
	check(inspector.layers.get_children() == switches, "the layer switches stay through all of it")
	var grid: CheckBox = switches[2]
	var flow: Button = switches[-1]
	ed.layers["grid"] = true
	ed.ui.refresh()
	var on := grid.button_pressed
	grid.button_pressed = false
	flow.pressed.emit()
	var shown := flow.text
	for i in ed.map.villages.size():
		flow.pressed.emit()
	check(
			on and not ed.layers["grid"] and shown == "Road steps: village 1"
			and flow.text == "Road steps: off" and int(ed.layers["flow"]) == -1,
			"they show the layers as they are, and Road steps goes through the villages to off")
	while ed.can_undo() and ed.map.to_bytes() != before:
		ed.undo()
	check(ed.map.to_bytes() == before, "undone, the map is as it was")
	ed.select({})


## Whether `change` filled the inspector's selection exactly once: every entry added is still there after it.
func _shown_once(change: Callable) -> bool:
	var box := ed.ui.inspector.selection
	var added: Array[int] = [0]
	var count := func(_n: Node) -> void: added[0] += 1
	box.child_entered_tree.connect(count)
	change.call()
	box.child_entered_tree.disconnect(count)
	return added[0] > 0 and added[0] == box.get_child_count()


## A finger scrolls the side panels from anywhere: whatever they show, also
## entries added later, none keeps the drag but the fields that need it. The
## panels watch their own boxes for new entries, not the whole scene tree.
func _panels_scroll_by_finger() -> void:
	var ui := ed.ui
	var stuck: Array[String] = []
	for t in MapEditor.TOOLS:
		ui.set_tool(t)
		await frames(1)
		stuck.append_array(drag_stoppers(ui.tools_panel.content))
	ui.set_tool("file")
	var picks: Array[Dictionary] = [{"type": "village", "index": 0}, {"type": "tile", "tile": Vector2i(3, 4)}]
	for i in ed.map.objects.size():
		picks.append({"type": "object", "index": i})
	for pick in picks:
		ed.select(pick)
		await frames(1)
		stuck.append_array(drag_stoppers(ui.inspector.content))
	ed.select({})
	check(stuck.is_empty(), "a finger scrolls the side panels from every entry (stopped by: %s)" % ", ".join(stuck))
	var watchers := get_tree().node_added.get_connections().filter(func(c: Dictionary) -> bool:
		return (c["callable"] as Callable).get_object() is EditorSidePanel)
	check(watchers.is_empty(), "and no side panel is called for every node added to the scene tree")


func _texts(n: Node) -> Array[String]:
	var out: Array[String] = []
	for k in n.get_children():
		if k is Label or k is Button:
			out.append(str(k.text))
		out.append_array(_texts(k))
	return out


func _buttons(n: Node) -> Array[Button]:
	var out: Array[Button] = []
	for k in n.get_children():
		if k is Button:
			out.append(k)
		out.append_array(_buttons(k))
	return out


## Landscape: no top bar; the File tab; undo / redo as icons; each side panel
## folds to its edge (its heading left at the top); the slices in their colours.
func _panels() -> void:
	var ui := ed.ui
	await frames(2)
	var vw := ui.root.size.x
	check(ui.tools_panel.position.y <= 8.0 and ui.inspector.position.y <= 8.0 and absf(ui.tools_panel.size.x - ui.tools_panel.width) < 1.0, "landscape: the tools and the inspector reach the top (no top bar)")
	check(not MapEditor.TOOLS.has("look") and MapEditor.TOOLS[0] == "file", "no Look tool; the File tab comes first")
	ui.set_tool("file")
	await frames(1)
	var names := _texts(ui.tools_panel.options)
	check(["New", "Open", "Save", "Save as", "Import", "Export", "Properties", "Play", "Exit"].all(func(t: String) -> bool: return names.has(t) or names.has(t + "*")) and not names.has("Back"), "the File tab: New, Open, Save, Save as, Import, Export, Properties, Play, Exit")
	check(ui.tools_panel.undo_button.text == "" and ui.tools_panel.undo_button.icon != null and ui.tools_panel.redo_button.icon != null and ui.tools_panel.view_button.text in ["2D", "Isometric"], "undo and redo are icons, by the view toggle")
	ui.tools_panel.heading.pressed.emit()
	await frames(2)
	check(not ui.tools_panel.open and not ui.tools_panel.scroll.visible and ui.tools_panel.size.x < 160.0 and ui.tools_panel.position == Vector2(6, 6) and ui.tools_panel.heading.visible, "Tools folded: only its heading, at the top left (%.0f x %.0f px)" % [ui.tools_panel.size.x, ui.tools_panel.size.y])
	check(not ui.is_over_panel(Vector2(150, 300)), "the map gets the room")
	ui.set_panel_open(false, false)
	await frames(2)
	check(not ui.inspector.scroll.visible and ui.inspector.size.x < 200.0 and absf(ui.inspector.position.x + ui.inspector.size.x - (vw - 6.0)) < 1.5 and ui.inspector.position.y <= 8.0, "the inspector folds to the right edge, at the top")
	check(ui.tools_panel.heading.icon != ui.inspector.heading.icon, "each with the chevron the other way")
	ui.tools_panel.heading.pressed.emit()
	ui.inspector.heading.pressed.emit()
	await frames(2)
	check(ui.tools_panel.open and ui.inspector.open and absf(ui.tools_panel.size.x - ui.tools_panel.width) < 1.0 and absf(ui.inspector.size.x - ui.inspector.width) < 1.0, "and both open again")
	ed.tool = "slice"
	ui.set_tool("slice")
	await frames(2)
	var sb: Array[Button] = []
	sb.assign(_buttons(ui.tools_panel.options).filter(func(b: Button) -> bool: return b.tooltip_text.begins_with("Slice")))
	check(sb.size() == Config.MAX_PLAYERS and sb[0].text == "Slice 1" and sb[7].text == "Slice 8", "Slice: 8 buttons, Slice 1 to Slice 8 (%s)" % ", ".join(sb.map(func(b: Button) -> String: return b.text)))
	var font := sb[0].get_theme_font("font")
	check(font.get_string_size("Slice 8", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x <= sb[7].size.x - 8.0, "the whole name fits (%.0f px wide buttons)" % sb[7].size.x)
	var c0 := (sb[0].get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	var c1 := (sb[1].get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	check(c0 != c1 and sb[2].get_theme_color("font_color").is_equal_approx(EditorToolsPanel.slice_color(2).lightened(0.45)), "each in its village colour")
	var slice_box := sb[0].get_theme_stylebox("normal")
	ui.set_tool("slice")
	var again := _buttons(ui.tools_panel.options).filter(
			func(b: Button) -> bool: return b.tooltip_text.begins_with("Slice"))
	check((again[0] as Button).get_theme_stylebox("normal") == slice_box, "showing them again makes no new style boxes")
	ui.set_tool("file")


## Portrait: a bottom sheet with a handle over the two tabs; a tab opens it,
## the open tab folds it, the handle drags it; the grids get more columns.
func _portrait_sheet() -> void:
	var ui := ed.ui
	get_window().size = Vector2i(720, 1280)
	get_viewport().size = Vector2i(720, 1280)
	await frames(4)
	check(ui.portrait and ui.sheet.visible and not ui.tools_panel.heading.visible and not ui.tools_panel.visible and not ui.inspector.visible, "portrait: a folded bottom sheet, the handle over the two tabs")
	var vh := ui.root.size.y
	ui.sheet.press_tab("tools")
	await frames(3)
	check(ui.sheet.open and ui.tools_panel.visible and not ui.inspector.visible and ui.sheet.h <= vh * Dock.SHEET_MAX + 0.5, "Tools opens it, at most half the screen (%.0f of %.0f px)" % [ui.sheet.h, vh])
	var grid := ui.tools_panel.tool_grid
	check(grid.columns >= 4, "the tools sit in %d columns" % grid.columns)
	ui.sheet.press_tab("info")
	await frames(3)
	check(ui.inspector.visible and not ui.tools_panel.visible and ui.inspector.layers.columns >= 2, "Inspector: its page, the layers in %d columns" % ui.inspector.layers.columns)
	ui.sheet.press_tab("info")
	await frames(3)
	check(not ui.sheet.open and not ui.inspector.visible, "the open tab folds it")
	var from := ui.sheet.handle.get_global_rect().get_center()
	_gui_mouse(from, true)
	await frames(1)
	for i in range(1, 7):
		_gui_motion(from - Vector2(0, 60 * i))
		await frames(1)
	_gui_mouse(from - Vector2(0, 360), false)
	await frames(15)
	check(ui.sheet.open and ui.inspector.visible and absf(ui.sheet.h - ui.open_height()) < 1.0, "dragging the handle up opens it")
	_gui_mouse(ui.sheet.handle.get_global_rect().get_center(), true)
	_gui_mouse(ui.sheet.handle.get_global_rect().get_center(), false)
	await frames(3)
	check(not ui.sheet.open, "a tap on the handle folds it")
	get_window().size = Vector2i(1280, 720)
	get_viewport().size = Vector2i(1280, 720)
	await frames(4)
	check(not ui.portrait and ui.tools_panel.visible and ui.inspector.visible and not ui.sheet.visible, "back to landscape: the side panels")


func _gui_mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	get_viewport().push_input(e, true)


func _gui_motion(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(e, true)


## The map list reads a file only when it has changed: listing again reads
## none, and the saved map `p` saved again is read again and shows its new
## name. That save comes in the same second, with a name as long as the old
## one, so the file's modified time and size are the same and only the save
## forgetting its summary shows it. A file that isn't JSON is listed as no map
## without an engine error. `p` is left as it was.
func _list_reads(p: String) -> void:
	var again := -1
	var same := false
	var read := -1
	var listed: Array[Dictionary] = []
	# A slow machine may cross into the next second between the saves: then try again.
	for attempt in 3:
		var tick := int(Time.get_unix_time_from_system())
		while int(Time.get_unix_time_from_system()) == tick:
			OS.delay_msec(5)
		MapLibrary.save(ed.map, p)
		var stamp := [FileAccess.get_modified_time(p), FileAccess.get_size(p)]
		MapLibrary.list()
		var before := MapLibrary.files_read
		MapLibrary.list()
		again = MapLibrary.files_read - before
		var renamed := ed.map.copy()
		renamed.meta["name"] = "Editor bot MAP"
		MapLibrary.save(renamed, p)
		same = stamp == [FileAccess.get_modified_time(p), FileAccess.get_size(p)]
		listed = MapLibrary.list().filter(func(e: Dictionary) -> bool: return e["path"] == p)
		read = MapLibrary.files_read - before
		if same:
			break
	check(again == 0, "listing the maps again reads no file again (%d read)" % again)
	check(same and listed.size() == 1 and listed[0]["name"] == "Editor bot MAP" and read == 1,
		"a map saved again, its time and size unchanged (%s), is read again, alone, and listed with its new name (%d read)" % [same, read])
	MapLibrary.save(ed.map, p)
	var junk := MapLibrary.user_dir().path_join("zz-not-json-bot.json")
	var f := FileAccess.open(junk, FileAccess.WRITE)
	f.store_string("not JSON {")
	f.close()
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	listed = MapLibrary.list().filter(func(e: Dictionary) -> bool: return e["path"] == junk)
	OS.remove_logger(errors)
	DirAccess.remove_absolute(junk)
	check(listed.size() == 1 and listed[0]["error"] == "not a map file" and errors.seen.is_empty(),
		"a file that isn't JSON is listed as no map, without an engine error (%s)" % str(errors.seen))


## The web's Import: the browser's picker reports a cancel (its `cancel`
## event, or no file picked) as ("", ""), and a picked file as (name, text).
func _web_import_cancel() -> void:
	var got := []
	var done := func(file_name: String, text: String) -> void: got.append([file_name, text])
	MapLibrary.web_picked(done).call(["", ""])
	MapLibrary.web_picked(done).call([])
	MapLibrary.web_picked(done).call(["a.json", "{}"])
	check(got == [["", ""], ["", ""], ["a.json", "{}"]] and "'cancel'" in MapLibrary.WEB_PICKER_JS and "onerror" in MapLibrary.WEB_PICKER_JS,
		"the web's Import tells its caller of a cancel as (\"\", \"\") and of a pick as (name, text) (%s)" % str(got))


## Map files are written through AtomicFile: a save, an export or an import
## that fails says so, with one warning in the log, and keeps the file as it
## was; a map left only as its .bak (a write cut off Windows' way) is listed
## once under its own name, loads and keeps
## its name taken; saving it again Windows' way leaves only the file; Delete
## takes the side files too. `p` is a saved map, left as it was.
func _safe_writes(p: String) -> void:
	var before := FileAccess.get_file_as_string(p)
	var edited := ed.map.copy()
	edited.meta["name"] = "Edited by the editor bot"
	var why := error_string(ERR_FILE_CANT_OPEN)
	# A folder in the temporary file's place makes the write fail.
	DirAccess.make_dir_absolute(p + AtomicFile.TMP_SUFFIX)
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	var failed := MapLibrary.save(edited, p)
	var export_failed := MapLibrary.write_export(p, MapJson.write(edited))
	OS.remove_logger(errors)
	DirAccess.remove_absolute(p + AtomicFile.TMP_SUFFIX)
	check(failed == "" and export_failed != "" and FileAccess.get_file_as_string(p) == before,
		"a save or an export that can't be written says so and keeps the file as it was")
	check(errors.seen == [
		"MapLibrary: can't write %s: %s" % [p, why],
		"MapLibrary: can't export to %s: %s" % [p, why],
	], "each of the two logs its one warning (%s)" % str(errors.seen))
	DirAccess.rename_absolute(p, p + AtomicFile.BAK_SUFFIX)
	var listed := MapLibrary.list().filter(func(e: Dictionary) -> bool: return str(e["path"]).begins_with(p))
	check(listed.size() == 1 and listed[0]["path"] == p and listed[0]["error"] == "", "a map left only as its .bak is listed once, as itself")
	check(MapLibrary.load_file(p)["map"] != null and MapLibrary.free_path(MapJson.map_name(ed.map)) != p, "it loads, and its name stays taken")
	var native := AtomicFile.rename_replaces
	AtomicFile.rename_replaces = false
	var exported := MapLibrary.write_export(p, before)
	AtomicFile.rename_replaces = native
	var side := [p + AtomicFile.TMP_SUFFIX, p + AtomicFile.BAK_SUFFIX].filter(func(f: String) -> bool: return FileAccess.file_exists(f))
	check(exported == "" and FileAccess.get_file_as_string(p) == before and side.is_empty(),
		"writing it again Windows' way (an export over it) leaves only the file (%s)" % str(side))
	var target := MapLibrary.free_path(MapJson.map_name(edited))
	DirAccess.make_dir_absolute(target + AtomicFile.TMP_SUFFIX)
	errors = ErrorLog.new()
	OS.add_logger(errors)
	var imported := ed.ui.picker.import_file("edited.json", MapJson.write(edited))
	OS.remove_logger(errors)
	DirAccess.remove_absolute(target + AtomicFile.TMP_SUFFIX)
	check(imported == "" and AtomicFile.on_disk(target) == "" and "can't be written" in ed.ui.picker.problems_label.text,
		"an import that can't be written to your maps says so (%s)" % ed.ui.picker.problems_label.text)
	check(errors.seen == ["MapLibrary: can't write %s: %s" % [target, why]],
		"an import that can't be written logs its one warning (%s)" % str(errors.seen))
	var spare := MapLibrary.save(edited, target)
	DirAccess.copy_absolute(spare, spare + AtomicFile.BAK_SUFFIX)
	check(spare != "" and MapLibrary.delete(spare) and AtomicFile.on_disk(spare) == "", "Delete removes a map's .bak too")


func _files() -> void:
	ed.set_properties("Editor bot map", "bot", "Made by the editor bot.", "desert")
	var p := ed.save_file()
	check(p != "" and FileAccess.file_exists(p) and p.begins_with(MapLibrary.user_dir()) and not ed.dirty, "Save: a file under your maps (%s)" % p)
	_dirty_after_undo()
	var listed := MapLibrary.list().filter(func(e: Dictionary) -> bool: return e["path"] == p)
	check(listed.size() == 1 and listed[0]["name"] == "Editor bot map" and listed[0]["size"] == 75 and listed[0]["map_type"] == "desert", "the map list shows it with its name, size and type")
	var r := MapLibrary.load_file(p)
	check(r["map"] != null and MapJson.write(r["map"]) == MapJson.write(ed.map), "it reads back as it was saved")
	_list_reads(p)
	_web_import_cancel()
	_safe_writes(p)
	ed.ui.picker.open(false, "Open a map", "Open")
	ed.ui.picker.refresh(p)
	await frames(2)
	check(ed.ui.picker.visible and ed.ui.picker.selected_path() == p and not ed.ui.picker.ok_button.disabled, "Open: the picker lists it, ready to open")
	var reads := ed.ui.picker.files_read
	ed.ui.picker.refresh(p)
	check(ed.ui.picker.files_read == reads and ed.ui.picker.selected_path() == p, "the picker shows an unchanged file again without reading it again (%d read)" % (ed.ui.picker.files_read - reads))
	var opened := []
	var closes := [0]
	ed.ui.picker.picked.connect(func(_m: MapData, path: String) -> void: opened.append(path), CONNECT_ONE_SHOT)
	ed.ui.picker.closed.connect(func() -> void: closes[0] += 1, CONNECT_ONE_SHOT)
	ed.ui.picker.ok_button.pressed.emit()
	await frames(2)
	check(opened == [p] and ed.path == p and not ed.dirty, "opening it: the editor has that file")
	check(closes[0] == 1 and not ed.ui.picker.visible, "a choice closes the picker as a dialog: it emits closed (%d)" % closes[0])
	ed.ui.picker.open(false, "Open a map", "Open")
	ed.ui.picker.refresh(p)
	check(ed.ui.picker.files_read > reads, "the opened map is the editor's own: the picker, opened again, reads the file anew")
	ed.ui.picker.close()
	# A broken file is listed, and can't be opened.
	var bad := MapLibrary.user_dir().path_join("zz-broken-bot.json")
	var f := FileAccess.open(bad, FileAccess.WRITE)
	f.store_string("{\"format\": \"velirons-outpost-map\", \"format_version\": 1, \"size\": 60}")
	f.close()
	ed.ui.picker.open(false)
	ed.ui.picker.refresh(bad)
	await frames(1)
	check(ed.ui.picker.ok_button.disabled and "can't be read" in ed.ui.picker.problems_label.text, "a broken file: listed, its problems shown, it can't be opened")
	ed.ui.picker.close()
	DirAccess.remove_absolute(bad)
	ed.path = p
	await _singleplayer_custom(p)


## Unsaved changes follow undo / redo: back to the saved state, there are none.
func _dirty_after_undo() -> void:
	var t := _open_spot(ed.map.villages[0]["center"], 0, 6)
	ed.edit(func() -> Variant: return EditorTools.paint_terrain(ed.map, [t], LegacyMap.Terrain.FOREST))
	check(ed.dirty, "an edit after saving: unsaved changes")
	ed.undo()
	check(not ed.dirty, "undo back to the saved map: no unsaved changes")
	ed.redo()
	check(ed.dirty, "redo: unsaved changes again")
	ed.undo()
	check(not ed.dirty, "and undo once more: none")
	ed.set_properties("Renamed by the bot", "bot", "Made by the editor bot.", "desert")
	check(ed.dirty, "a new name: unsaved changes")
	ed.undo()
	check(not ed.dirty and MapJson.map_name(ed.map) == "Editor bot map", "its undo: the saved name, no unsaved changes")


## The title's Singleplayer page: Map goes on from Random to Custom... (the picker), then back.
func _singleplayer_custom(p: String) -> void:
	var title: TitleScreen = load("res://ui/title/title.tscn").instantiate()
	add_child(title)
	await frames(2)
	Settings.custom_map = null
	Settings.map_type = "random"
	title.update_sp_buttons()
	title.cycle_map()
	await frames(1)
	check(title.picker.visible and title.picker.for_play, "Singleplayer: after Random, Map opens the map picker (for playing)")
	title.picker.refresh(p)
	title.picker.ok_button.pressed.emit()
	await frames(1)
	check(Settings.custom_map != null and MapJson.map_name(Settings.custom_map) == "Editor bot map" and "Editor bot map" in title.map_button.text, "the chosen map is the next game's, its name on the Map button")
	check(Settings.map_type == "random" and not title.picker.visible, "a choice isn't a cancel: the map type stays Random until Map is pressed again")
	check(not title.seed_edit.visible and not title.village_button.visible, "no seed for a map file; one village: no village choice")
	title.cycle_map()
	check(Settings.custom_map == null and Settings.map_type == MapTypeData.first() and title.seed_edit.visible, "Map again: back to the first map type")
	title.queue_free()
	await frames(2)


func _session() -> void:
	var t := _open_spot(ed.map.villages[0]["center"], 0, 6)
	ed.tool = "terrain"
	ed.opts["terrain"] = LegacyMap.Terrain.FOREST
	ed.opts["brush"] = 1
	ed._press(t)
	ed._release(t)
	ed.toggle_view()
	var undo_n := ed._undo.size()
	Settings.editor_session = ed.session()
	var path := ed.path
	ed.queue_free()
	await frames(2)
	ed = load("res://scenes/map_editor.tscn").instantiate()
	add_child(ed)
	await frames(3)
	check(ed.map.is_forest(t) and ed.path == path and ed.dirty and ed.plan_mode and ed._undo.size() == undo_n, "Back from Play: the same map, file, unsaved changes, view and undo")
	ed.undo()
	check(not ed.dirty, "it still knows the saved map: undo there leaves no unsaved changes")
	ed.redo()
	check(ed.dirty and ed.map.is_forest(t), "and redo brings the unsaved edit back")
	check(Settings.editor_session.is_empty(), "the session is taken")


func _play_flow() -> void:
	Settings.custom_map = ed.map.to_map()
	Settings.custom_village = 0
	Settings.editor_play = true
	Settings.editor_session = ed.session()
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await require_until(func() -> bool: return game.hud != null and game.stats != null and game.player_village.hero != null, 60.0)
	await frames(3)
	check(game.map.meta.get("name") == "Editor bot map", "Play: the game runs on the editor's map")
	game.hud.open_settings()
	await frames(1)
	check(game.hud.settings.editor_button.visible and "Editor bot map" in game.hud.settings.map_label.text, "its settings offer Back to editor and name the map")
	game.hud.close_settings()
	Settings.editor_play = false
	game.queue_free()
	await frames(3)
	game = null
	get_tree().paused = false
	Engine.time_scale = 1.0
	MapLibrary.delete(ed.path)


func _web_warning() -> void:
	MapPicker.pretend_web = true
	check(MapPicker.warns_large(150) and MapPicker.warns_large(200) and not MapPicker.warns_large(125), "web: maps of 150 and more warn, smaller ones don't")
	MapPicker.pretend_web = false
	check(not MapPicker.warns_large(200), "elsewhere: no warning")
	MapPicker.pretend_web = true
	ed.ui.show_new()
	await frames(1)
	_press_text(ed.ui.new_dialog, "150")
	await frames(1)
	_press_text(ed.ui.new_dialog, "Make it")
	await frames(1)
	check(ed.ui.confirm_dialog.visible and ed.ui.confirm_dialog.title.text == "A big map" and "may run slowly in the browser" in ed.ui.confirm_dialog.text.text, "web, New 150x150: it asks first")
	ed.ui.close_dialog()
	check(ed.map.size == 75, "and nothing is made until it's confirmed")


## Presses the first button under `n` whose text is `text`.
func _press_text(n: Node, text: String) -> bool:
	for c in n.get_children():
		if c is Button and (c as Button).text == text:
			(c as Button).pressed.emit()
			return true
		if _press_text(c, text):
			return true
	return false


## How many pieces the standard village has (the town hall is one).
func _pieces() -> int:
	return MapData.standard_pieces(Vector2i.ZERO).size()
