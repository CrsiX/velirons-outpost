class_name EditorToolsPanel
extends EditorSidePanel
## The map editor's tools (docs/map-editor-design.md §4.1), the left side
## panel: undo / redo and the view under the heading, the tabs (File and the
## tools), then the current one's options: the File tab's actions, or the
## tool's choices, brush and switches. Built for the current tool each time
## it or one of its options changes.

## A File tab action was pressed (EditorUi opens its dialog): "new", "open",
## "save", "save_as", "import", "export", "properties", "play", "exit".
signal file_action(action: String)
## The tool changed (EditorUi refreshes the rest).
signal tool_changed

const TOOL_NAMES := {
	"file": "File", "terrain": "Terrain", "zone": "Zone", "props": "Trees, peaks", "decor": "Decor",
	"beach": "Beach", "road": "Road", "volcano": "Volcano", "village": "Village", "piece": "Pieces",
	"spawn": "Spawn", "water": "Water spawn", "slice": "Slice", "object": "Objects",
}
const TOOL_HINTS := {
	"file": "While this tab is open the map isn't edited: click a tile, object or village to see it in the inspector, drag to pan.",
	"village": "Click open land: a new village (the standard layout). Drag a village to move it. Delete removes the selected one.",
	"piece": "Click a tile: the piece below goes there (for the selected or nearest village), of the material below. Flip turns a wall; Paint material gives a piece the material below; Erase removes a piece.",
	"spawn": "Click a road tile at the map's edge: a spawn (for the selected village, or the one of its slice). Click one again to remove it.",
	"water": "Click deep water: a water spawn, where water monsters come from (crabs, sirens, leviathans, octopuses). Its body of water must fit one of them. Click one again to remove it.",
	"object": "Click open land: a new object. Click one to select it, drag it to move it. Delete removes it.",
	"volcano": "Click: a volcano (3x3) there, or remove the one there.",
}
## What a right-click does with each tool (with a mouse; a right drag pans).
const RIGHT_HINTS := {
	"terrain": "Right-click: grass.", "zone": "Right-click: take the tile's zone.", "props": "", "decor": "Right-click: erase decor.",
	"beach": "Right-click: erase beach.", "road": "Right-click: erase road.", "volcano": "Right-click: remove a volcano.",
	"village": "Right-click: delete a village.", "piece": "Right-click: remove a piece.", "spawn": "Right-click: remove a spawn.", "water": "Right-click: remove a water spawn.",
	"slice": "Right-click: take the tile's slice.", "object": "Right-click: delete an object.",
}
## The words for each terrain (the Terrain tool's choices in this order, the inspector).
const TERRAIN_NAMES: Dictionary[MapData.Terrain, String] = {
	MapData.Terrain.GRASS: "Grass",
	MapData.Terrain.ROAD: "Road",
	MapData.Terrain.FOREST: "Forest",
	MapData.Terrain.DESERT: "Desert",
	MapData.Terrain.MOUNTAIN: "Mountain",
	MapData.Terrain.WATER: "Deep water",
	MapData.Terrain.SHALLOW: "Shallow water",
	MapData.Terrain.LAVA: "Lava",
}
## The File tab: [action, words, tooltip].
const FILE_ACTIONS := [
	["new", "New", "Generate a map, or start a blank one"],
	["open", "Open", "Your maps and the built-in ones"],
	["save", "Save", "Save to your maps (Ctrl+S)"],
	["save_as", "Save as", "Save under another name"],
	["import", "Import", "Read a map file from anywhere"],
	["export", "Export", "Write the map as a file anywhere (a download in the browser)"],
	["properties", "Properties", "Name, author, description, map type"],
	["play", "Play", "Try the map in a game"],
	["exit", "Exit", "Leave the map editor, back to the title screen"],
]
const ChoiceGridScene := preload("res://ui/editor/choice_grid.tscn")

var editor: MapEditor
## The File tab's Save (null while another tool is shown).
var save_button: Button

@onready var undo_button: Button = %UndoButton
@onready var redo_button: Button = %RedoButton
@onready var view_button: Button = %ViewButton
## The tabs: File and the tools.
@onready var tool_grid: ChoiceGrid = %ToolGrid
## The current tool's options.
@onready var options: VBoxContainer = %Options


func _ready() -> void:
	super()
	undo_button.pressed.connect(func() -> void: editor.undo())
	redo_button.pressed.connect(func() -> void: editor.redo())
	view_button.pressed.connect(func() -> void: editor.toggle_view())
	tool_grid.picked.connect(func(t: Variant) -> void: set_tool(str(t)))


func bind(p_editor: MapEditor) -> void:
	editor = p_editor


## Undo, redo, the view and Save as they are now.
func refresh() -> void:
	undo_button.disabled = not editor.can_undo()
	redo_button.disabled = not editor.can_redo()
	view_button.text = "Isometric" if editor.plan_mode else "2D"
	if save_button:
		save_button.text = "Save*" if editor.dirty else "Save"


## Switches to tool `t` (a tab).
func set_tool(t: String) -> void:
	editor.tool = t
	editor.pick_mode = {}
	editor.path_preview.clear()
	build()
	tool_changed.emit()


## Sets option `key` of the tools (a choice, or a right-click's pick) and shows it.
func set_option(key: String, value: Variant) -> void:
	editor.opts[key] = value
	_build_options()
	editor._redraw_pointer()


## The tabs and the current tool's options again (its columns follow the width).
func build() -> void:
	var items := []
	for t in MapEditor.TOOLS:
		items.append([t, TOOL_NAMES[t]])
	tool_grid.set_items(items, editor.tool, cols(2, items.size()))
	_build_options()


func _build_options() -> void:
	clear(options)
	save_button = null
	var t := editor.tool
	options.add_child(make_label(TOOL_NAMES[t], &"SubheadingLabel"))
	if TOOL_HINTS.has(t):
		options.add_child(make_label(TOOL_HINTS[t], &"SmallMutedLabel"))
	if not Layout.touch and t != "file":
		options.add_child(make_label((str(RIGHT_HINTS[t]) + " A right drag pans.").strip_edges(), &"SmallMutedLabel"))
	var o := editor.opts
	match t:
		"file":
			_file_actions()
		"terrain":
			var items := []
			for k in TERRAIN_NAMES:
				items.append([k, TERRAIN_NAMES[k]])
			_choices(items, int(o["terrain"]), "terrain")
			_toggle("Fill an area", "fill")
		"zone":
			var items := []
			for z in ZoneData.keys():
				items.append([z, ZoneData.find(z).display_name])
			_choices(items, o["zone"], "zone")
		"props":
			var items := [["auto", "Auto (the zone's)"]]
			for a in _tree_arts() + MapTidy.all_peaks():
				items.append([a, a.replace("_", " ").capitalize()])
			_choices(items, o["prop"], "prop", 1)
			options.add_child(make_label("Trees grow on forest, peaks on mountains (houses on a city's).", &"SmallMutedLabel"))
		"decor":
			var items := [["auto", "Auto (the zone's)"], ["", "Erase"]]
			for a in _decor_arts():
				items.append([a, a.replace("_", " ").capitalize()])
			_choices(items, o["decor"], "decor", 1)
		"beach":
			_choices([[true, "Beach"], [false, "Erase"]], o["beach"], "beach")
		"road":
			_choices([["free", "Paint"], ["path", "Path (2 clicks)"], ["erase", "Erase"]], o["road"], "road", 1)
		"volcano":
			_choices([["add", "Add"], ["remove", "Remove"]], o["volcano"], "volcano")
			_toggle("Ash land around it", "ash")
		"piece":
			var items := []
			for k in MapJson.PIECE_KINDS:
				# "wall_tower": "Wall tower"
				items.append([k, k.left(1).to_upper() + k.substr(1).replace("_", " ")])
			items.append([MapEditor.PIECE_FLIP, "Flip"])
			items.append([MapEditor.PIECE_PAINT_MATERIAL, "Paint material"])
			items.append([MapEditor.PIECE_ERASE, "Erase"])
			_choices(items, o["piece"], "piece")
			_material_choices()
		"village":
			options.add_child(make_label("A new village is made of:", &"SmallMutedLabel"))
			_material_choices()
		"slice":
			_slice_choices(int(o["slice"]))
			var b := make_button("Recompute from the villages")
			b.pressed.connect(func() -> void: editor.recompute_slices())
			options.add_child(b)
		"object":
			var items := []
			for k in MapJson.OBJECT_KINDS:
				items.append([k, k.capitalize()])
			_choices(items, o["object"], "object")
			_choices([[1, "1x1"], [2, "2x2"]], int(o["object_size"]), "object_size")
	if t in MapEditor.STROKE_TOOLS and not (t == "road" and o["road"] == "path") and not (t == "terrain" and o["fill"]):
		options.add_child(make_label("Brush", &"MutedLabel"))
		var sizes := []
		for n in Config.EDITOR_BRUSH_SIZES:
			sizes.append([n, str(n)])
		_choices(sizes, int(o["brush"]), "brush", 4)
		_toggle("Round", "round")
	if Layout.touch and t != "file":
		_toggle("Paint by dragging (else a drag pans)", "paint")


## A grid of choices for option `key`.
func _choices(items: Array, current: Variant, key: String, columns: int = 2) -> void:
	var g: ChoiceGrid = ChoiceGridScene.instantiate()
	options.add_child(g)
	g.set_items(items, current, cols(columns, items.size()))
	g.picked.connect(func(v: Variant) -> void: set_option(key, v))


## A switch for option `key`.
func _toggle(text: String, key: String) -> void:
	options.add_child(make_toggle(text, bool(editor.opts[key]), func(on: bool) -> void: set_option(key, on)))


## The materials of walls, gates and wall towers (data/piece_materials/) as choices for option "material".
func _material_choices() -> void:
	var items := []
	for k in PieceMaterialData.keys():
		items.append([k, PieceMaterialData.find(k).display_name])
	_choices(items, editor.opts["material"], "material")


## The File tab: the map's files, its properties, Play and Exit.
func _file_actions() -> void:
	var g: ChoiceGrid = ChoiceGridScene.instantiate()
	options.add_child(g)
	var items := []
	for a: Array in FILE_ACTIONS:
		items.append([a[0], a[1]])
	g.set_items(items, null, cols(2, items.size()))
	g.picked.connect(func(v: Variant) -> void: file_action.emit(str(v)))
	for i in FILE_ACTIONS.size():
		var b := g.buttons[i]
		b.tooltip_text = FILE_ACTIONS[i][2]
		match str(FILE_ACTIONS[i][0]):
			"save":
				save_button = b
				b.text = "Save*" if editor.dirty else "Save"
			"play":
				b.theme_type_variation = &"EditorGoodButton"
			"exit":
				b.theme_type_variation = &"EditorDangerButton"


## The Slice tool's slices, 1-8 (stored 0-7), each in its colour (the lobby's
## village colours, as the Slices layer draws them).
func _slice_choices(current: int) -> void:
	var g: ChoiceGrid = ChoiceGridScene.instantiate()
	options.add_child(g)
	var columns := cols(4, Config.MAX_PLAYERS, 100.0)
	var font := get_theme_font("font", "EditorButton")
	var font_size := get_theme_font_size("font_size", "EditorButton")
	var cell := (content_width - 4.0 * (columns - 1)) / columns
	var long := font.get_string_size("Slice 8", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 18.0 <= cell
	var items := []
	for s in Config.MAX_PLAYERS:
		items.append([s, ("Slice %d" if long else "S%d") % (s + 1)])
	g.set_items(items, current, columns)
	g.picked.connect(func(v: Variant) -> void: set_option("slice", v))
	for s in Config.MAX_PLAYERS:
		var b := g.buttons[s]
		var vi := -1
		for i in editor.map.villages.size():
			if int(editor.map.villages[i].get("slice", -1)) == s:
				vi = i
		b.tooltip_text = "Slice %d%s" % [s + 1, (": village %d's area" % (vi + 1)) if vi >= 0 else ""]
		# The colours are the slices' own, from the data; the theme has the boxes' shape.
		var col := slice_color(s)
		var on := s == current
		b.theme_type_variation = &"SliceButtonPicked" if on else &"SliceButton"
		UiTheme.tint(b, &"normal", col.darkened(0.35 if on else 0.62), UiTheme.GOLD if on else col.darkened(0.15))
		UiTheme.tint(b, &"hover", col.darkened(0.45), col)
		b.add_theme_color_override("font_color", Color.WHITE if on else col.lightened(0.45))


## Slice `s`'s colour (the village colours of the co-op lobby).
static func slice_color(s: int) -> Color:
	return Config.VILLAGE_COLORS[s % Config.VILLAGE_COLORS.size()]


func _tree_arts() -> Array:
	var out := []
	for z in ZoneData.ids():
		for a in ZoneData.find(z).tree_arts():
			if not out.has(a):
				out.append(a)
	return out


func _decor_arts() -> Array:
	var out := []
	for z in ZoneData.ids():
		for a in ZoneData.find(z).decor_arts():
			if not out.has(a):
				out.append(a)
	out.append_array(Config.EXTRA_DECOR)
	return out
