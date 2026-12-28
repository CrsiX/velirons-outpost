class_name MapPicker
extends Dialog
## Choosing a map file (docs/map-editor-design.md §7, §8): your maps and the
## built-in ones, with a preview, the file's problems, and Import. For playing
## (`for_play`) a map with errors can't be chosen. On the web, a map of
## Config.EDITOR_WEB_LARGE_SIZE or more asks first. Used by the map editor
## (Open), the title's Singleplayer page and the co-op lobby (Custom...).
## Sized to the screen, up to `max_size`, over a dim; Delete and the big map
## ask with the ConfirmDialog it is bound to (bind() before use: unbound,
## they refuse). A choice closes it (`closed`, but not the cancel callback),
## then `picked`. While open, each file is read and checked once while it is
## unchanged, so clicking through the list doesn't parse it again.

signal picked(map: LegacyMap, path: String)

const EntryScene := preload("res://ui/common/map_picker_entry.tscn")

## The largest it gets on a big screen.
@export var max_size := Vector2(1400, 900)

## Tests: behave as the web build does.
static var pretend_web := false

## Only maps without errors can be chosen (playing, not editing).
var for_play := true
var _entries: Array[Dictionary] = []
var _selected := -1
var _map: LegacyMap = null
## Called with (map, path) when one is chosen (see choose); besides `picked`.
var _callback := Callable()
var _on_cancel := Callable()
## Asks before Delete and before a big map (bind()).
var _confirm: ConfirmDialog
## How many map files it has read; one shown again while unchanged isn't
## read again (the editor bot counts with this).
var files_read := 0
## The files read since it opened, by path: {path: [MapLibrary.stamp,
## load_file's result, MapChecks' errors for playing or null until needed]}.
## Forgotten when it closes, so a chosen map is its new owner's alone.
var _loaded: Dictionary[String, Array] = {}

@onready var preview: MapPreview = %Preview
@onready var ok_button: Button = %OkButton
@onready var delete_button: Button = %DeleteButton
@onready var import_button: Button = %ImportButton
@onready var cancel_button: Button = %CancelButton
## What the selected map is.
@onready var info_label: Label = %Info
## Why it can't be read or played.
@onready var problems_label: Label = %Problems
@onready var _list: VBoxContainer = %List
@onready var _empty_label: Label = %EmptyLabel


func _ready() -> void:
	super()
	ok_button.pressed.connect(_choose)
	delete_button.pressed.connect(_ask_delete)
	import_button.pressed.connect(_import)
	cancel_button.pressed.connect(close)


## `confirm` asks before Delete and before opening a big map.
func bind(confirm: ConfirmDialog) -> void:
	_confirm = confirm


## Shows the maps for `cb` (map, path): the title screen's Singleplayer and
## the lobby. `cancelled` is called if the picker closes without a choice.
func choose(cb: Callable, cancelled: Callable = Callable(), title_text: String = "Play a map", ok_text: String = "Play this map") -> void:
	open(true, title_text, ok_text)
	_callback = cb
	_on_cancel = cancelled


## Shows the maps. `play`: only maps without errors can be chosen.
func open(play: bool = true, title_text: String = "Choose a map", ok_text: String = "Use this map") -> void:
	_callback = Callable()
	_on_cancel = Callable()
	for_play = play
	title.text = title_text
	ok_button.text = ok_text
	refresh()
	open_dialog()


func close() -> void:
	if not visible:
		return
	var cb := _on_cancel
	_on_cancel = Callable()
	_callback = Callable()
	_loaded.clear()
	super()
	if cb.is_valid():
		cb.call()


## Lists the map files again (keeps the selection by path).
func refresh(select_path: String = "") -> void:
	var keep := select_path if select_path != "" else selected_path()
	_entries = MapLibrary.list()
	for c in _list.get_children():
		if c != _empty_label:
			_list.remove_child(c)
			c.queue_free()
	_empty_label.visible = _entries.is_empty()
	var heading := ""
	_selected = -1
	for i in _entries.size():
		var e := _entries[i]
		var h := "Built-in maps" if e["builtin"] else "Your maps"
		if h != heading:
			heading = h
			var l := Label.new()
			l.theme_type_variation = &"SubheadingLabel"
			l.text = h
			_list.add_child(l)
		var b: MapPickerEntry = EntryScene.instantiate()
		_list.add_child(b)
		b.set_data(i, e)
		b.pressed.connect(select.bind(i))
		if e["path"] == keep:
			_selected = i
	if _selected < 0 and not _entries.is_empty():
		_selected = 0
	select(_selected)


## Shows entry `i`: its preview, what it is and its problems.
func select(i: int) -> void:
	_selected = i
	_map = null
	for c in _list.get_children():
		if c is MapPickerEntry:
			(c as MapPickerEntry).set_selected((c as MapPickerEntry).index == i)
	if i < 0 or i >= _entries.size():
		preview.show_map(null)
		info_label.text = ""
		problems_label.text = ""
		ok_button.disabled = true
		delete_button.visible = false
		return
	var e := _entries[i]
	delete_button.visible = not e["builtin"]
	var known := _file(e["path"])
	var r: Dictionary = known[1]
	_map = r["map"]
	preview.show_map(_map)
	if _map == null:
		info_label.text = str(e["name"])
		var errs: Array = r["errors"]
		problems_label.text = "This file can't be read:\n" + "\n".join(errs.slice(0, 6)) + ("\n..." if errs.size() > 6 else "")
		ok_button.disabled = true
		return
	var meta := _map.meta
	info_label.text = "%s\n%dx%d · %d %s · %s%s%s" % [MapJson.map_name(_map), _map.size, _map.size, _map.villages.size(),
		"village" if _map.villages.size() == 1 else "villages", Settings.map_type_name(_map.map_type),
		("\nby " + str(meta["author"])) if str(meta.get("author", "")) != "" else "",
		("\n" + str(meta["description"])) if str(meta.get("description", "")) != "" else ""]
	problems_label.text = ""
	ok_button.disabled = false
	if for_play:
		var errs := _errors_for_play(known)
		if not errs.is_empty():
			problems_label.text = "It can't be played yet:\n" + "\n".join(errs.slice(0, 5).map(func(p: Dictionary) -> String: return str(p["text"]))) + ("\n..." if errs.size() > 5 else "")
			ok_button.disabled = true


func selected_path() -> String:
	return str(_entries[_selected]["path"]) if _selected >= 0 and _selected < _entries.size() else ""


## Adds the map file `file_name` holding `text` to your maps and selects it;
## if it can't be read or written, the problems line says why. Returns the
## new file's path or "".
func import_file(file_name: String, text: String) -> String:
	var r := MapJson.read(text)
	if r["map"] == null:
		var errs: Array = r["errors"]
		problems_label.text = "%s can't be read:\n%s%s" % [file_name, "\n".join(errs.slice(0, 6)), "\n..." if errs.size() > 6 else ""]
		return ""
	var m: LegacyMap = r["map"]
	var p := MapLibrary.save(m, MapLibrary.free_path(MapJson.map_name(m)))
	if p == "":
		problems_label.text = "%s couldn't be added to your maps: the file can't be written." % file_name
		return ""
	_loaded.erase(p)
	refresh(p)
	return p


## The web build warns before opening a map of web_large_size or more (§3).
static func warns_large(map_size: int) -> bool:
	return (OS.has_feature("web") or pretend_web) and map_size >= Config.EDITOR_WEB_LARGE_SIZE


static func large_text(map_size: int) -> String:
	return "This map is %dx%d. Maps this big may run slowly in the browser." % [map_size, map_size]


## As big as the screen allows, up to `max_size`.
func _fit() -> void:
	custom_minimum_size = room().min(max_size)
	super()


## The file at `path` as `_loaded` holds it: read again only if it changed.
func _file(path: String) -> Array:
	var now := MapLibrary.stamp(path)
	var known: Array = _loaded.get(path, [])
	if known.is_empty() or known[0] != now:
		files_read += 1
		known = [now, MapLibrary.load_file(path), null]
		_loaded[path] = known
	return known


## MapChecks' errors in the map of `known` (a `_loaded` entry), checked once.
func _errors_for_play(known: Array) -> Array[Dictionary]:
	if known[2] == null:
		known[2] = MapChecks.errors(MapChecks.run(known[1]["map"]))
	var errs: Array[Dictionary] = []
	errs.assign(known[2])
	return errs


func _choose() -> void:
	if _map == null:
		return
	var m := _map
	var p := selected_path()
	if MapPicker.warns_large(m.size):
		_ask("A big map", MapPicker.large_text(m.size), "Continue", false, func() -> void: _emit(m, p))
		return
	_emit(m, p)


## Closes (`closed` fires, not `_on_cancel`; the files read are forgotten, so
## its new owner may change `m`), then hands `m` to the callback and `picked`.
func _emit(m: LegacyMap, p: String) -> void:
	var cb := _callback
	_on_cancel = Callable()
	close()
	if cb.is_valid():
		cb.call(m, p)
	picked.emit(m, p)


func _ask_delete() -> void:
	var p := selected_path()
	if p == "" or MapLibrary.is_builtin(p):
		return
	_ask("Delete \"%s\"?" % _entries[_selected]["name"], "This can't be undone.", "Delete", true, func() -> void:
		MapLibrary.delete(p)
		_loaded.erase(p)
		refresh())


func _import() -> void:
	MapLibrary.import_text(self, func(file_name: String, text: String) -> void:
		if file_name != "":
			import_file(file_name, text))


## Asks `question` under `title_text`; `yes` runs on `yes_text` (red with `danger`).
func _ask(title_text: String, question: String, yes_text: String, danger: bool, yes: Callable) -> void:
	if _confirm == null:
		push_error("MapPicker: not bound to a ConfirmDialog (bind()); \"%s\" refused" % title_text)
		return
	var request := ConfirmRequest.new(title_text, question, yes_text, func() -> void:
		_confirm.close()
		yes.call())
	request.title_color = UiTheme.BAD if danger else UiTheme.GOLD
	request.danger = danger
	_confirm.ask(request)
