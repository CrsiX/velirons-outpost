class_name EditorUi
extends CanvasLayer
## The map editor's panels (docs/map-editor-design.md §4.1): the tools on the
## left (EditorToolsPanel), the inspector on the right (MapInspector), a
## status line under them, and the dialogs (New, Properties / Save as, Play,
## the hotkeys, messages, questions; the map picker). In landscape each side
## panel folds to its edge (its heading stays, at the top); in portrait (or
## narrower than `narrow`) the two share a bottom sheet (EditorSheet) with two
## tabs that slides up and down as the game's dock does. Lays the panels out
## and does what the File tab's actions ask.

## Narrower than this (or in portrait) the side panels share the bottom sheet.
@export var narrow := 760.0
## The status line's height, under the panels.
@export var status_height := 26.0
## Room between the panels and the screen's edges.
@export var margin := 6.0
## Seconds a message stays on the status line.
@export var status_time := 3.5

var editor: MapEditor
## The side panels share the bottom sheet (portrait or narrow).
var portrait := false
var _hover_text := ""
## The content width the grids were last built for (their columns follow it).
var _built_w := -1.0
var _refit_queued := false

@onready var root: Control = %Root
@onready var tools_panel: EditorToolsPanel = %ToolsPanel
@onready var inspector: MapInspector = %Inspector
@onready var sheet: EditorSheet = %Sheet
@onready var status_label: Label = %Status
@onready var new_dialog: NewMapDialog = %NewMapDialog
@onready var properties_dialog: MapPropertiesDialog = %PropertiesDialog
@onready var play_dialog: PlayMapDialog = %PlayDialog
@onready var keys_dialog: KeysDialog = %KeysDialog
@onready var message_dialog: MessageDialog = %MessageDialog
@onready var picker: MapPicker = %MapPicker
@onready var confirm_dialog: ConfirmDialog = %ConfirmDialog
## Runs while a message is on the status line.
@onready var _status_timer: Timer = %StatusTimer


func _ready() -> void:
	Layout.inset(root)  # (clear of a phone's camera cutout)
	picker.bind(confirm_dialog)
	picker.picked.connect(_on_opened)
	tools_panel.heading_pressed.connect(func() -> void: set_panel_open(true, not tools_panel.open))
	inspector.heading_pressed.connect(func() -> void: set_panel_open(false, not inspector.open))
	tools_panel.tool_changed.connect(refresh)
	tools_panel.file_action.connect(_on_file_action)
	inspector.failed.connect(status.bind(true))
	_status_timer.timeout.connect(_refresh_status)
	for p: EditorSidePanel in [tools_panel, inspector]:
		p.content.minimum_size_changed.connect(_queue_refit)
	sheet.open_height = open_height
	sheet.moved.connect(_place_sheet)
	new_dialog.make_requested.connect(_on_make)
	properties_dialog.failed.connect(status.bind(true))
	properties_dialog.accepted.connect(_on_properties)
	play_dialog.play_requested.connect(func(village: int) -> void: editor.play(village))
	root.get_viewport().size_changed.connect(relayout, CONNECT_DEFERRED)  # (once the root has its new size)
	Layout.changed.connect(func(_p: bool) -> void: relayout(), CONNECT_DEFERRED)
	Layout.safe_area_changed.connect(relayout)


## Hands it the editor (after add_child): the panels follow it from now on.
func bind(p_editor: MapEditor) -> void:
	editor = p_editor
	tools_panel.bind(editor)
	inspector.bind(editor)
	editor.changed.connect(refresh)
	relayout()


# --- the tools -------------------------------------------------------------------------------

## Switches to tool `t` (File or a tool).
func set_tool(t: String) -> void:
	tools_panel.set_tool(t)


## Sets option `key` of the tools (a choice, or a right-click's pick) and shows it.
func set_option(key: String, value: Variant) -> void:
	tools_panel.set_option(key, value)


## Undo, redo, Save, the layers, the selection, the tile under the pointer and the status line as they are now.
func refresh() -> void:
	if editor == null or editor.map == null:
		return
	tools_panel.refresh()
	inspector.refresh_layers()
	inspector.show_selection()
	inspector.show_tile(editor.hover, tile_text(editor.hover))
	_refresh_status()


func show_problems() -> void:
	if inspector.editor != null:
		inspector.show_problems()


## The pointer is over tile `t` (the inspector and the status line show it).
func show_hover(t: Vector2i) -> void:
	_hover_text = inspector.tile_text(t)
	_refresh_status()
	inspector.show_tile(t, _hover_text)


## What tile `t` is, in words.
func tile_text(t: Vector2i) -> String:
	return inspector.tile_text(t)


# --- status ----------------------------------------------------------------------------------

func _refresh_status() -> void:
	if not _status_timer.is_stopped():
		return
	var m := editor.map
	if m == null:
		return
	var origin: Dictionary = m.meta.get("origin", {})
	status_label.add_theme_color_override("font_color", UiTheme.TEXT)
	status_label.text = "%s · %dx%d · %s%s · %d %s · %s%s" % [MapJson.map_name(m), m.size, m.size, Settings.map_type_name(m.map_type),
		(" (seed %d)" % int(origin["generator_seed"])) if origin.get("generator_seed") != null else "", m.villages.size(),
		"village" if m.villages.size() == 1 else "villages", "unsaved changes" if editor.dirty else ("saved" if editor.path != "" else "not saved yet"),
		("   |   " + _hover_text) if _hover_text != "" else ""]


## A message on the status line for `status_time` (red with `bad`).
func status(text: String, bad: bool = false) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", UiTheme.BAD if bad else UiTheme.GOLD)
	_status_timer.start(status_time)


# --- layout ----------------------------------------------------------------------------------

## Lays the panels out for the screen: side panels in landscape, the bottom sheet in portrait.
func relayout() -> void:
	if editor == null:
		return
	var vp := root.size
	portrait = Layout.portrait or vp.x < narrow
	var cw := (vp.x - margin * 2.0 if portrait else tools_panel.width) - 30.0  # (less the panel's padding and its scroll bar)
	for p: EditorSidePanel in [tools_panel, inspector]:
		p.in_sheet = portrait
		p.content_width = cw
	if not is_equal_approx(cw, _built_w):
		# (the grids' columns follow the width)
		_built_w = cw
		tools_panel.build()
		inspector.build_layers()
		refresh()
	sheet.visible = portrait
	if portrait:
		for p: EditorSidePanel in [tools_panel, inspector]:
			p.show_in_sheet()
		sheet.settle()
	else:
		var h := vp.y - status_height - margin * 2.0
		tools_panel.visible = true
		inspector.visible = true
		tools_panel.show_side(h)
		inspector.show_side(h)
		tools_panel.position = Vector2(margin, margin)
		inspector.position = Vector2(vp.x - inspector.size.x - margin, margin)
	status_label.position = Vector2(10, vp.y - status_height)
	status_label.size = Vector2(vp.x - 20, status_height)


## Opens or folds a side panel (landscape; `left`: the tools, else the inspector).
func set_panel_open(left: bool, open: bool) -> void:
	(tools_panel if left else inspector).open = open
	relayout()


## What Play keeps of the panels for coming back (the editor's session).
func panel_state() -> Dictionary:
	return {"left": tools_panel.open, "right": inspector.open, "tab": sheet.tab, "sheet": sheet.open}


func set_panel_state(st: Dictionary) -> void:
	tools_panel.open = bool(st.get("left", true))
	inspector.open = bool(st.get("right", true))
	sheet.tab = str(st.get("tab", "tools"))
	sheet.open = bool(st.get("sheet", false))
	relayout()


func _queue_refit() -> void:
	if not _refit_queued:
		_refit_queued = true
		_refit.call_deferred()


## A page's content changed size: the open sheet fits it again.
func _refit() -> void:
	_refit_queued = false
	if portrait:
		sheet.refit()


## The sheet's top at `h` above the status line: the handle and tabs there,
## the open tab's panel under them (hidden while folded).
func _place_sheet(h: float) -> void:
	var vp := root.size
	var top := vp.y - status_height - h
	var folded := sheet.folded_height()
	sheet.position = Vector2(margin, top)
	sheet.size = Vector2(vp.x - margin * 2.0, folded)
	var page: EditorSidePanel = tools_panel if sheet.tab == "tools" else inspector
	(inspector if sheet.tab == "tools" else tools_panel).visible = false
	page.visible = h - folded > 4.0
	page.position = Vector2(margin, top + folded)
	page.size = Vector2(vp.x - margin * 2.0, maxf(h - folded, 0.0))


## The open sheet's height: its page's entries, at most Dock.SHEET_MAX of the
## screen (but at least Dock.SHEET_MIN_CONTENT px of entries); the rest scrolls.
func open_height() -> float:
	var page: EditorSidePanel = tools_panel if sheet.tab == "tools" else inspector
	var folded := sheet.folded_height()
	return folded + minf(page.wanted_height(), maxf(root.size.y * Dock.SHEET_MAX - folded, Dock.SHEET_MIN_CONTENT))


## The dialogs, the picker and the question.
func _popups() -> Array[Control]:
	return [new_dialog, properties_dialog, play_dialog, keys_dialog, message_dialog, picker, confirm_dialog]


## Whether the pointer at `pos` is over a panel or a dialog (the map doesn't get it).
func is_over_panel(pos: Vector2) -> bool:
	for c: Control in [tools_panel, inspector, sheet]:
		if c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	for c in _popups():
		if c.visible and c.get_global_rect().has_point(pos):
			return true
	return picker.visible


func has_popup() -> bool:
	return _popups().any(func(c: Control) -> bool: return c.visible)


## Closes the newest open dialog (as its Close / Cancel would).
func close_dialog() -> void:
	PopupStack.close_top()


# --- dialogs ---------------------------------------------------------------------------------

func message(title_text: String, text: String) -> void:
	message_dialog.show_message(title_text, text)


## Asks `question`; `yes_text` runs `cb`.
func confirm(title_text: String, question: String, yes_text: String, cb: Callable) -> void:
	confirm_dialog.ask(ConfirmRequest.new(title_text, question, yes_text, func() -> void:
		confirm_dialog.close()
		cb.call()))


## F1: the editor's hotkeys (Hotkeys.EDITOR_HELP); F1 again, its X or Esc close them.
func toggle_keys_help() -> void:
	if keys_dialog.visible:
		keys_dialog.close()
	elif not has_popup():  # (another dialog is open: it stays on its own)
		keys_dialog.open_dialog()


func _on_file_action(action: String) -> void:
	match action:
		"new":
			show_new()
		"open":
			picker.open(false, "Open a map", "Open")
		"save":
			save()
		"save_as":
			show_properties(true)
		"import":
			import_file()
		"export":
			export_file()
		"properties":
			show_properties(false)
		"play":
			show_play()
		"exit":
			ask_leave()


## New: generate a map (size, type, seed, villages) or start a blank one.
func show_new() -> void:
	new_dialog.open()


func _on_make(st: Dictionary) -> void:
	var go := func() -> void:
		@warning_ignore("missing_await")
		generate(st)
	if MapPicker.warns_large(int(st["size"])):
		confirm("A big map", MapPicker.large_text(int(st["size"])), "Continue", go)
	elif editor.dirty:
		confirm("Unsaved changes", "Throw away the changes to this map?", "Make a new one", go)
	else:
		go.call()


## Makes the map New asked for: {"size", "type", "seed", "villages", "blank"}.
func generate(st: Dictionary) -> void:
	new_dialog.close()
	status("Making the map...")
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	var m: MapData
	var seed_value := Settings.parse_seed(str(st["seed"]))
	if seed_value == 0:
		seed_value = randi() % Config.EDITOR_NEW_SEED_MAX + 1
	if st["blank"]:
		m = MapData.new(int(st["size"]))
		m.map_type = Config.EDITOR_NEW_MAP_TYPE
		m.meta = {"name": "", "origin": {"generator_seed": null, "edited": true, "game_version": MapJson.game_version()}}
		m.derive()
		LegacyMap.fill(m)
	else:
		var type := Settings.resolve_map_type(str(st["type"]), seed_value)
		m = MapGenerator.generate(seed_value, int(st["villages"]), type, int(st["size"]))
		m.meta = {"name": "", "origin": {"generator_seed": seed_value, "edited": false, "game_version": MapJson.game_version()}}
	editor.set_map(m, "", true)
	status("A new %dx%d map" % [m.size, m.size])


## The map's name, author, description and type; with `save_after`, saves to a new file then.
func show_properties(save_after: bool) -> void:
	properties_dialog.open(editor.map, save_after)


func _on_properties(map_name: String, author: String, description: String, map_type: String, save_after: bool) -> void:
	editor.set_properties(map_name, author, description, map_type)
	if save_after:
		editor.path = ""
		_save_now()


func save() -> void:
	if str(editor.map.meta.get("name", "")).strip_edges() == "":
		show_properties(true)
		return
	_save_now()


func _save_now() -> void:
	var p := editor.save_file()
	if p == "":
		var why := MapJson.palette_error(editor.map)
		status("Couldn't write the file" + (": " + why if why != "" else ""), true)
	else:
		status("Saved as %s" % p.get_file())


func _on_opened(m: MapData, p: String) -> void:
	var go := func() -> void:
		editor.set_map(m, "" if MapLibrary.is_builtin(p) else p, false)
		status("Opened %s" % MapJson.map_name(m))
	if editor.dirty:
		confirm("Unsaved changes", "Throw away the changes to this map?", "Open it", go)
	else:
		go.call()


func import_file() -> void:
	MapLibrary.import_text(root, func(file_name: String, text: String) -> void:
		if file_name == "":
			return
		var r := MapJson.read(text)
		if r["map"] == null:
			var errs: Array = r["errors"]
			message("%s can't be read" % file_name, "\n".join(errs.slice(0, 12)) + ("\n... (%d problems)" % errs.size() if errs.size() > 12 else ""))
			return
		var m: MapData = r["map"]
		var go := func() -> void:
			editor.set_map(m, "", true)
			status("Imported %s" % file_name)
		if MapPicker.warns_large(m.size):
			confirm("A big map", MapPicker.large_text(m.size), "Continue", go)
		elif editor.dirty:
			confirm("Unsaved changes", "Throw away the changes to this map?", "Import it", go)
		else:
			go.call())


func export_file() -> void:
	MapLibrary.export_map(editor.map, root, func(p: String, err: String) -> void:
		if err != "":
			status("Couldn't write the file: %s" % err, true)
		elif p != "":
			status("Exported %s" % p.get_file()))


## Play: the map's errors, or which village and difficulty.
func show_play() -> void:
	var errs := MapChecks.errors(editor.problems)
	if not errs.is_empty():
		message("It can't be played yet", "\n".join(errs.slice(0, 10).map(func(p: Dictionary) -> String: return "Error: " + str(p["text"]))))
		return
	play_dialog.open(editor.map.villages.size())


## Exit (and Esc with nothing else to drop): leaves, after asking if the map
## has unsaved changes. With a dialog open it closes that instead.
func ask_leave() -> void:
	if has_popup():
		close_dialog()
		return
	if editor.dirty:
		confirm("Leave the editor?", "The changes to this map aren't saved.", "Leave", func() -> void: editor.leave())
	else:
		editor.leave()
