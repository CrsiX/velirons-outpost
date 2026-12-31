class_name MapInspector
extends EditorSidePanel
## The map editor's inspector (docs/map-editor-design.md §4.1), the right side
## panel: the selection (a tile, an object with its fields, a village), the
## tile under the pointer (with a finger: the last one tapped), the layer
## switches and the map's problems. It follows the editor's selection
## itself; when the map changes, EditorUi has it show everything again.

## Something the player typed can't be used (a camp's monsters): the status line says why.
signal failed(text: String)

const ChoiceGridScene := preload("res://ui/editor/choice_grid.tscn")
const ProblemScene := preload("res://ui/editor/problem_button.tscn")
## The layer switches: [key of MapEditor.layers, words].
const LAYERS := [["zones", "Zones (isometric)"], ["slices", "Slices"], ["grid", "Grid"], ["passable", "Blocked / shallow"],
	["buildable", "Buildable land"], ["spawns", "Spawns"], ["water_spawns", "Water spawns"], ["villages", "Villages"], ["objects", "Objects"],
	["rings", "Camp rings, fronts"], ["problems", "Problem marks"]]

var editor: MapEditor
## The road steps from every tile to each village's gates (built when needed, dropped on a change).
var _road_fields: Array[PackedInt32Array] = []
## The map's bodies of deep water (Pathing.label_water), made when needed.
var _water: Dictionary = {}
## The layer switches by their key in MapEditor.layers.
var _layer_toggles: Dictionary[String, CheckBox] = {}
var _flow_button: Button
## The notes' labels under the hovered tile's words, reused from tile to tile (hidden: not needed for this one).
var _note_labels: Array[Label] = []

## The selection: what it is and its fields.
@onready var selection: VBoxContainer = %Selection
## The tile under the pointer.
@onready var tile_box: VBoxContainer = %TileBox
@onready var tile_title: Label = %TileTitle
@onready var tile_words: Label = %TileWords
@onready var layers: GridContainer = %Layers
@onready var problems_title: Label = %ProblemsTitle
@onready var problems: VBoxContainer = %Problems


func bind(p_editor: MapEditor) -> void:
	editor = p_editor
	editor.changed.connect(func() -> void:
		_road_fields.clear()
		_water = {})
	editor.selection_changed.connect(show_selection)


# --- layers and problems ---------------------------------------------------------------------

## Makes the layer switches (their columns follow the width).
func build_layers() -> void:
	clear(layers)
	layers.columns = cols(1, LAYERS.size() + 1, 210.0)
	for n: Array in LAYERS:
		var key: String = n[0]
		var c := make_toggle(n[1], false, func(on: bool) -> void:
			editor.layers[key] = on
			editor.redraw_layers())
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		layers.add_child(c)
		_layer_toggles[key] = c
	_flow_button = make_button("")
	_flow_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flow_button.tooltip_text = "How many road tiles from each road tile to a village's gates"
	_flow_button.pressed.connect(_on_flow_button_pressed)
	layers.add_child(_flow_button)
	refresh_layers()


## The layer switches as MapEditor.layers has them now.
func refresh_layers() -> void:
	for key in _layer_toggles:
		_layer_toggles[key].set_pressed_no_signal(bool(editor.layers.get(key, false)))
	var flow := int(editor.layers["flow"])
	_flow_button.text = "Road steps: %s" % ("off" if flow < 0 else "village %d" % (flow + 1))


func show_problems() -> void:
	if editor == null or editor.map == null:
		return
	clear(problems)
	var errors := MapChecks.errors(editor.problems).size()
	var warnings := editor.problems.size() - errors
	problems_title.text = "Problems (%d %s, %d %s)" % [errors, "error" if errors == 1 else "errors", warnings, "warning" if warnings == 1 else "warnings"]
	if editor.problems.is_empty():
		var l := make_label("None: the map can be played.", &"EditorSmallLabel")
		l.add_theme_color_override("font_color", UiTheme.GOOD)
		problems.add_child(l)
	for p in editor.problems:
		var b: ProblemButton = ProblemScene.instantiate()
		problems.add_child(b)
		b.set_data(p)
		var t: Vector2i = p["tile"]
		b.pressed.connect(func() -> void:
			editor.view_tile(t)
			editor.select({"type": "tile", "tile": t}))


# --- the selection ---------------------------------------------------------------------------

func show_selection() -> void:
	clear(selection)
	if editor == null or editor.map == null:
		return
	var m := editor.map
	var sel := editor.selected
	match str(sel.get("type", "")):
		"tile":
			var t: Vector2i = sel["tile"]
			selection.add_child(make_label(tile_text(t), &"EditorSmallLabel"))
			for note in _tile_notes(t):
				selection.add_child(make_label(note, &"SmallMutedLabel"))
		"object":
			_object_info(int(sel["index"]))
		"village":
			_village_info(int(sel["index"]))
		_:
			selection.add_child(make_label("%s\n%dx%d · %s · %d %s · %d objects" % [MapJson.map_name(m), m.size, m.size, Settings.map_type_name(m.map_type),
				m.villages.size(), "village" if m.villages.size() == 1 else "villages", m.objects.size()], &"EditorSmallLabel"))
			selection.add_child(make_label("Nothing selected: open the File tab and click a tile, object or village.", &"SmallMutedLabel"))


## The tile under the pointer (with a finger: the last one tapped); `words`:
## its tile_text (off the map: "", nothing is shown). Runs on every tile the
## pointer crosses, so it fills the labels that are there.
func show_tile(t: Vector2i, words: String) -> void:
	var on_map := words != ""
	tile_title.visible = on_map
	tile_title.text = "Last tapped" if Layout.touch else "Under the pointer"
	tile_words.visible = on_map
	tile_words.text = words
	var notes := _tile_notes(t) if on_map else PackedStringArray()
	while _note_labels.size() < notes.size():
		var l := make_label("", &"SmallMutedLabel")
		tile_box.add_child(l)
		_note_labels.append(l)
	for i in _note_labels.size():
		_note_labels[i].visible = i < notes.size()
		_note_labels[i].text = notes[i] if i < notes.size() else ""


## The lines under tile `t`'s words: its road steps to each village's gates and its body of water.
func _tile_notes(t: Vector2i) -> PackedStringArray:
	var notes := PackedStringArray()
	var m := editor.map
	if _road_fields.size() != m.villages.size():
		_road_fields.clear()
		for v in m.villages:
			_road_fields.append(GenChecks.road_field(m, v["gates"]) if not (v["gates"] as Array).is_empty() else PackedInt32Array())
	for i in m.villages.size():
		if _road_fields[i].is_empty():
			continue
		var d := _road_fields[i][m.index(t)]
		if d < Pathing.UNREACHABLE:
			notes.append("Road steps to village %d: %d" % [i + 1, d])
	var w := water_text(t)
	if w != "":
		notes.append(w)
	return notes


## What tile `t` is, in words (the inspector, the status line).
func tile_text(t: Vector2i) -> String:
	var m := editor.map
	if not m.in_bounds(t):
		return ""
	var parts := ["Tile %d, %d" % [t.x, t.y], EditorToolsPanel.TERRAIN_NAMES[m.get_terrain(t)], m.zone_data(t).display_name, "slice %d" % (m.slice_of[m.index(t)] + 1)]
	if m.props.has(t):
		parts.append(str(m.props[t]))
	if m.decor.has(t):
		parts.append(str(m.decor[t]))
	if m.is_crossing(t):
		parts.append(MapLooks.crossing_art(m, t))
	if m.beaches.has(t):
		parts.append("beach")
	for p in m.village_layout:
		if MapData.piece_footprint(p).has(t):
			parts.append("%s (%s)" % [str(p["kind"]).replace("_", " "), PieceMaterialData.find(StringName(str(p["material"]))).display_name.to_lower()])
	return " · ".join(parts)


## The body of deep water under `t` in words ("" if none): its size, its
## width and which water monsters fit in it.
func water_text(t: Vector2i) -> String:
	var m := editor.map
	if not m.terrain_deep(t):
		return ""
	if _water.is_empty() or (_water["of"] as PackedInt32Array).size() != m.size * m.size:
		_water = m.label_water()
	var b := int(_water["of"][m.index(t)])
	if b < 0:
		return ""
	var body: Dictionary = _water["bodies"][b]
	var fits := Pathing.kinds_fitting(body)
	var names := PackedStringArray()
	for k in fits:
		names.append(EnemyData.find(k).display_name.to_lower())
	return "Water body: %d deep tiles, %d wide · %s" % [int(body["deep"]), int(body["width"]), "fits " + ", ".join(names) if not names.is_empty() else "too small for water monsters"]


## A grid of choices in the selection; `pick` gets the chosen value.
func _choices(items: Array, current: Variant, pick: Callable, columns: int = 2) -> void:
	var g: ChoiceGrid = ChoiceGridScene.instantiate()
	selection.add_child(g)
	g.set_items(items, current, cols(columns, items.size()))
	g.picked.connect(pick)


## A relic in the treasure's picker: its name, and what kind of relic it is
## unless village-wide ("map-wide", "co-op only": a game that can't use it
## gets a village-wide one instead, Relics.usable).
static func relic_choice_name(id: String) -> String:
	var tags: Array[String] = []
	if Relics.reach(id) == RelicData.Reach.MAP:
		tags.append("map-wide")
	if RelicData.exists(id) and RelicData.find(id).coop:
		tags.append("co-op only")
	return Relics.name_of(id) + (" (%s)" % ", ".join(tags) if not tags.is_empty() else "")


func _object_info(i: int) -> void:
	var m := editor.map
	if i >= m.objects.size():
		return
	var o := m.objects[i]
	var t: Vector2i = o["position"]
	selection.add_child(make_label("%s %d at %d, %d (%dx%d, slice %d)" % [str(o["kind"]).capitalize(), i + 1, t.x, t.y, int(o.get("size", 1)), int(o.get("size", 1)), int(o.get("slice", 0)) + 1], &"EditorLabel"))
	var set_field := func(key: String, value: Variant) -> void: editor.set_object_field(key, value)
	match str(o["kind"]):
		MapJson.TREASURE:
			selection.add_child(make_label("Kind", &"SmallMutedLabel"))
			var kinds := []
			for k in TreasureData.ids():
				kinds.append([String(k), TreasureData.find(k).display_name])
			_choices(kinds, o["treasure"], func(v: Variant) -> void: set_field.call("treasure", v))
			_tier_row(o, set_field)
			selection.add_child(make_label("Reward", &"SmallMutedLabel"))
			var reward: Dictionary = (o.get("reward", {}) as Dictionary).duplicate()
			for k in ["gold", "food", "materials", "hero_xp", "heal_units"]:
				var key: String = k
				_spin_row(k.replace("_", " ").capitalize(), 0, 9999, int(reward.get(k, 0)), func(v: float) -> void:
					var r: Dictionary = (editor.map.objects[i].get("reward", {}) as Dictionary).duplicate()
					if int(v) > 0:
						r[key] = int(v)
					else:
						r.erase(key)
					set_field.call("reward", r))
			selection.add_child(make_label("Relic (instead of the rest; docs/items-design.md §7)", &"SmallMutedLabel"))
			var relics := [["", "No relic"]]
			for r in Relics.pool_for(Config.MAX_PLAYERS):
				relics.append([r, relic_choice_name(r)])
			_choices(relics, str(reward.get("relic", "")), func(v: Variant) -> void:
				var r: Dictionary = (editor.map.objects[i].get("reward", {}) as Dictionary).duplicate()
				if str(v) == "":
					r.erase("relic")
				else:
					r = {"relic": v}
				set_field.call("reward", r), 1)
			selection.add_child(make_label("Item (instead of the rest; docs/items-design.md §5)", &"SmallMutedLabel"))
			var items := [["", "No item"]]
			for id: String in ItemDrops.pool(null):
				items.append([id, ItemData.find(id).display_name])
			_choices(items, str(reward.get("equipment", "")), func(v: Variant) -> void:
				var r: Dictionary = (editor.map.objects[i].get("reward", {}) as Dictionary).duplicate()
				if str(v) == "":
					r.erase("equipment")
				else:
					r = {"equipment": v}
				set_field.call("reward", r))
		MapJson.CAMP:
			_tier_row(o, set_field)
			var g := int(o.get("guards", -1))
			selection.add_child(make_label("Guards treasure %d" % (g + 1) if g >= 0 else "Guards nothing", &"EditorSmallLabel"))
			var pick := make_button("Pick its treasure")
			pick.pressed.connect(func() -> void: editor.start_pick(MapEditor.PickWhat.GUARDS, i))
			selection.add_child(pick)
			selection.add_child(make_label("Monsters (comma-separated enemy kinds)", &"SmallMutedLabel"))
			var le := LineEdit.new()
			le.text = ", ".join(o.get("monsters", []))
			le.text_submitted.connect(func(text: String) -> void: _set_monsters(text, set_field))
			le.focus_exited.connect(func() -> void: _set_monsters(le.text, set_field))
			selection.add_child(le)
		MapJson.UNLOCK:
			var sites := []
			for k in UnlockSiteData.ids():
				sites.append([String(k), UnlockSiteData.find(k).display_name])
			_choices(sites, o["site"], func(v: Variant) -> void: set_field.call("site", v), 1)
			_spin_row("Awakens at wave", 1, 200, int(o.get("wave", 1)), func(v: float) -> void: set_field.call("wave", int(v)), false)
		MapJson.LAIR:
			var themes := []
			for k in LairThemeData.ids():
				var th := LairThemeData.find(k)
				if th.sizes.has(int(o["size"])):
					themes.append([String(k), th.display_name])
			_choices(themes, o["theme"], func(v: Variant) -> void: set_field.call("theme", v))
		MapJson.RUIN:
			var bk := str(o.get("building", "watchtower"))
			selection.add_child(make_label("A ruined %s: restored, it becomes one again (placed as 1x1: a watchtower, 2x2: barracks)" % BuildingData.find(StringName(bk)).display_name.to_lower(), &"EditorSmallLabel"))
	if o.has("front"):
		var f: Vector2i = o["front"]
		selection.add_child(make_label("Front: %d, %d" % [f.x, f.y], &"EditorSmallLabel"))
		var pick := make_button("Pick its front tile")
		pick.pressed.connect(func() -> void: editor.start_pick(MapEditor.PickWhat.FRONT, i))
		selection.add_child(pick)
	var del := make_button("Delete")
	del.theme_type_variation = &"EditorDangerButton"
	del.pressed.connect(func() -> void: editor.delete_selected())
	selection.add_child(del)


## A number field: its name (taking the room with `fill`) and a spin box.
func _spin_row(text: String, lo: int, hi: int, value: int, cb: Callable, fill: bool = true) -> void:
	var row := HBoxContainer.new()
	var l := make_label(text, &"EditorSmallLabel")
	if fill:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.value = value
	sb.value_changed.connect(cb)
	row.add_child(sb)
	selection.add_child(row)


func _tier_row(o: Dictionary, set_field: Callable) -> void:
	selection.add_child(make_label("Tier", &"SmallMutedLabel"))
	_choices([[1, "1 (near)"], [2, "2"], [3, "3 (far)"]], int(o.get("tier", 1)), func(v: Variant) -> void: set_field.call("tier", v), 3)


func _set_monsters(text: String, set_field: Callable) -> void:
	var list: Array = []
	for part in text.split(","):
		var k := part.strip_edges().to_lower()
		if k == "":
			continue
		if not EnemyData.exists(k):
			failed.emit("Unknown enemy \"%s\"" % k)
			return
		list.append(k)
	set_field.call("monsters", list)


func _village_info(i: int) -> void:
	var m := editor.map
	if i >= m.villages.size():
		return
	var v: Dictionary = m.villages[i]
	var c: Vector2i = v["center"]
	var head := make_label("Village %d, centre %d, %d" % [i + 1, c.x, c.y], &"EditorLabel")
	head.add_theme_color_override("font_color", Config.VILLAGE_COLORS[i % Config.VILLAGE_COLORS.size()])  # (its village colour, from the data)
	selection.add_child(head)
	var pieces := m.village_pieces(i)
	var huts := pieces.filter(func(p: Dictionary) -> bool: return p["kind"] == BuildingData.HUT).size()
	selection.add_child(make_label("%d pieces (%d huts), %d gates, %d spawns, slice %d%s" % [pieces.size(), huts, (v["gates"] as Array).size(),
		MapChecks.slice_spawns(m, i).size(), int(v.get("slice", 0)) + 1, "" if MapChecks.standard_layout(m, i) else "\nNot the standard layout"], &"EditorSmallLabel"))
	var row := HBoxContainer.new()
	selection.add_child(row)
	for d in [[-1, "Number -1"], [1, "Number +1"]]:
		var b := make_button(d[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var by: int = d[0]
		b.pressed.connect(func() -> void: editor.move_village_number(i, by))
		row.add_child(b)
	var mats := {}
	for p in pieces:
		mats[p["material"]] = true
	var names := []
	for k in PieceMaterialData.keys():
		if mats.has(k):
			names.append(PieceMaterialData.find(k).display_name.to_lower())
	selection.add_child(make_label("Made of %s. Make it all:" % (", ".join(names) if not names.is_empty() else "nothing"), &"EditorSmallLabel"))
	var items := []
	for k in PieceMaterialData.keys():
		items.append([k, PieceMaterialData.find(k).display_name])
	var all_of := str(mats.keys()[0]) if names.size() == 1 else ""
	_choices(items, all_of, func(v: Variant) -> void: editor.set_village_material(i, str(v)))
	var centre := make_button("Pick its centre")
	centre.pressed.connect(func() -> void: editor.start_pick(MapEditor.PickWhat.CENTER, i))
	selection.add_child(centre)
	var del := make_button("Delete village")
	del.theme_type_variation = &"EditorDangerButton"
	del.pressed.connect(func() -> void: editor.delete_selected())
	selection.add_child(del)


## The next village's road steps; after the last one, off.
func _on_flow_button_pressed() -> void:
	var next := int(editor.layers["flow"]) + 1
	editor.layers["flow"] = next if next < editor.map.villages.size() else -1
	editor.redraw_layers()
	refresh_layers()
