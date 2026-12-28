class_name MapLibrary
extends RefCounted
## Map files (docs/map-editor-design.md §7): your maps in
## Config.EDITOR_LIBRARY_DIR (user://maps), the built-in ones in
## Config.EDITOR_BUILTIN_DIR (read-only), and import / export of a file
## anywhere: a file dialog on desktop and Android, the browser's file picker
## and a download on the web.

## The browser's file picker (import_text on the web): it hands
## window.veliron_map_picked the file's name and text, or two empty strings
## when the person cancels it (its `cancel` event), picks nothing, or the
## file can't be read.
const WEB_PICKER_JS := """(function () {
	var input = document.createElement('input');
	input.type = 'file';
	input.accept = '.json,application/json';
	input.addEventListener('cancel', function () { window.veliron_map_picked('', ''); });
	input.onchange = function () {
		var f = input.files[0];
		if (!f) { window.veliron_map_picked('', ''); return; }
		var r = new FileReader();
		r.onload = function () { window.veliron_map_picked(f.name, r.result); };
		r.onerror = function () { window.veliron_map_picked('', ''); };
		r.readAsText(f);
	};
	input.click();
})();"""

## How many map files `summary` has read and parsed; the map list reads a
## file again only once it has changed (the editor bot counts with this).
static var files_read := 0

## The browser's file picker calls back through this (kept alive here).
static var _web_callback: JavaScriptObject = null
## The map list's summaries by path: {path: [stamp, summary]}, the stamp
## being the file on disk with its modified time and size when it was read.
static var _summaries: Dictionary[String, Array] = {}


static func user_dir() -> String:
	return Config.EDITOR_LIBRARY_DIR


static func builtin_dir() -> String:
	return Config.EDITOR_BUILTIN_DIR


## Every map file: [{"path", "name", "size", "villages", "map_type",
## "builtin", "modified"}], yours first (newest first), then the built-in
## ones by name. A file that isn't a map at all is listed with "error".
## Each file is read once: until it changes, its summary is remembered.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[String, Array] = {}
	for builtin in [false, true]:
		var dir := builtin_dir() if builtin else user_dir()
		var found: Array[Dictionary] = []
		for f in _json_files(dir):
			found.append(_listed(dir.path_join(f), builtin, seen))
		if builtin:
			found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]).naturalnocasecmp_to(b["name"]) < 0)
		else:
			found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["modified"]) > int(b["modified"]))
		out.append_array(found)
	_summaries = seen
	return out


## The summary of the file at `path`, remembered in `seen`: the one `list`
## remembered last time while the file is unchanged, else read anew.
static func _listed(path: String, builtin: bool, seen: Dictionary[String, Array]) -> Dictionary:
	var now := stamp(path)
	var known: Array = _summaries.get(path, [])
	var e: Dictionary = known[1] if not known.is_empty() and known[0] == now else summary(path, builtin)
	seen[path] = [now, e]
	return e.duplicate()


## The file at `path` as it is on disk now: [file, modified time, size], or
## [] when there is none. Equal stamps: the file is unchanged (to the second).
static func stamp(path: String) -> Array:
	var file := AtomicFile.on_disk(path)
	return [file, FileAccess.get_modified_time(file), FileAccess.get_size(file)] if file != "" else []


## The map files in `dir`; one left only as its .bak (AtomicFile) once, under its own name.
static func _json_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var files := DirAccess.get_files_at(dir)
	for f in files:
		var map_file := f.trim_suffix(AtomicFile.BAK_SUFFIX)
		if map_file.get_extension().to_lower() == "json" and (map_file == f or not files.has(map_file)):
			out.append(map_file)
	return out


## What the map list shows about a file, without checking it all.
static func summary(path: String, builtin: bool = false) -> Dictionary:
	var file := AtomicFile.on_disk(path)
	var e := {"path": path, "name": path.get_file().get_basename(), "size": 0, "villages": 0, "map_type": "", "builtin": builtin,
		"modified": FileAccess.get_modified_time(file) if file != "" else 0, "error": ""}
	files_read += 1
	# Not JSON.parse_string: that prints an engine error for every file that isn't JSON.
	var json := JSON.new()
	var d = json.data if json.parse(MapJson.without_bom(AtomicFile.read_text(path))) == OK else null
	if not (d is Dictionary) or not (d.get("format") is String and d["format"] == MapJson.FORMAT):
		e["error"] = "not a map file"
		return e
	e["name"] = str(d.get("name", e["name"]))
	e["size"] = int(d.get("size", 0)) if (d.get("size") is float or d.get("size") is int) else 0
	e["villages"] = (d.get("villages", []) as Array).size() if d.get("villages") is Array else 0
	e["map_type"] = str(d.get("map_type", ""))
	return e


## Reads and checks a map file: {"map": LegacyMap or null, "errors": [...]}.
static func load_file(path: String) -> Dictionary:
	if AtomicFile.on_disk(path) == "":
		return {"map": null, "errors": ["%s: no such file" % path]}
	return MapJson.read(AtomicFile.read_text(path))


## Writes `m` as JSON to `path` (made under your maps if empty: from its
## name). Returns the path, or "" when it couldn't be written; through
## AtomicFile, so a failed write keeps the file that was there. A map
## MapJson can't write (MapJson.palette_error) isn't written at all.
static func save(m: LegacyMap, path: String = "") -> String:
	if path == "":
		path = free_path(MapJson.map_name(m))
	var text := MapJson.write(m)
	if text == "":
		return ""
	_summaries.erase(path)
	var err := AtomicFile.write_text(path, text)
	if err != "":
		push_warning("MapLibrary: can't write %s: %s" % [path, err])
		return ""
	return path


## A file name under your maps for a map called `name` that isn't taken.
static func free_path(name: String) -> String:
	var slug := ""
	for ch in name.to_lower():
		slug += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	while "--" in slug:
		slug = slug.replace("--", "-")
	slug = slug.strip_edges().trim_prefix("-").trim_suffix("-")
	if slug == "":
		slug = "map"
	var path := user_dir().path_join(slug + ".json")
	var k := 2
	while AtomicFile.on_disk(path) != "":
		path = user_dir().path_join("%s-%d.json" % [slug, k])
		k += 1
	return path


static func is_builtin(path: String) -> bool:
	return path.begins_with(builtin_dir())


## Deletes your map file at `path` with its side files (.bak, .tmp); false if
## it is built in or there was none.
static func delete(path: String) -> bool:
	if is_builtin(path) or AtomicFile.on_disk(path) == "":
		return false
	AtomicFile.remove(path)
	return AtomicFile.on_disk(path) == ""


# --- files anywhere (import / export) ------------------------------------------------------

## Exports `m` as a file the person chooses: a download on the web, a save
## dialog elsewhere (`host` holds the dialog). `done` gets (the path, "") once
## written, ("", why) when it couldn't be, or ("", "") if cancelled.
static func export_map(m: LegacyMap, host: Node, done: Callable) -> void:
	var text := MapJson.write(m)
	if text == "":
		done.call("", MapJson.palette_error(m))
		return
	var file_name := free_path(MapJson.map_name(m)).get_file()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), file_name, "application/json")
		done.call(file_name, "")
		return
	var dlg := _dialog(host, FileDialog.FILE_MODE_SAVE_FILE)
	dlg.current_file = file_name
	dlg.file_selected.connect(func(p: String) -> void:
		var err := write_export(p, text)
		done.call(p if err == "" else "", err)
		dlg.queue_free())
	dlg.canceled.connect(func() -> void:
		done.call("", "")
		dlg.queue_free())
	dlg.popup_centered_ratio(0.7)


## Writes an exported map's `text` to `path`, a file the person picked; ""
## or why it failed. Through AtomicFile, except for a content:// URI (how
## Android's dialog may hand over the choice), which has no folder for the
## temporary file: that is written in place, its errors checked.
static func write_export(path: String, text: String) -> String:
	# `path` is the dialog's (an OS path, not the list's user:// one): forget them all.
	_summaries.clear()
	var err := ""
	if path.begins_with("content://"):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			err = error_string(FileAccess.get_open_error())
		else:
			f.store_string(text)
			var e := f.get_error()
			f.close()
			err = error_string(e) if e != OK else ""
	else:
		err = AtomicFile.write_text(path, text)
	if err != "":
		push_warning("MapLibrary: can't export to %s: %s" % [path, err])
	return err


## Lets the person pick a map file anywhere: `done` gets (file name, text),
## or ("", "") if cancelled.
static func import_text(host: Node, done: Callable) -> void:
	if OS.has_feature("web"):
		_web_callback = JavaScriptBridge.create_callback(web_picked(done))
		var window := JavaScriptBridge.get_interface("window")
		window.veliron_map_picked = _web_callback
		JavaScriptBridge.eval(WEB_PICKER_JS, true)
		return
	var dlg := _dialog(host, FileDialog.FILE_MODE_OPEN_FILE)
	dlg.file_selected.connect(func(p: String) -> void:
		done.call(p.get_file(), FileAccess.get_file_as_string(p))
		dlg.queue_free())
	dlg.canceled.connect(func() -> void:
		done.call("", "")
		dlg.queue_free())
	dlg.popup_centered_ratio(0.7)


## What the browser's file picker (WEB_PICKER_JS) calls with its arguments:
## hands `done` the (file name, text) picked, ("", "") for a cancel.
static func web_picked(done: Callable) -> Callable:
	return func(args: Array) -> void:
		done.call(str(args[0]) if args.size() > 0 else "", str(args[1]) if args.size() > 1 else "")


static func _dialog(host: Node, mode: FileDialog.FileMode) -> FileDialog:
	var dlg := FileDialog.new()
	dlg.file_mode = mode
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(["*.json ; Map files"])
	dlg.use_native_dialog = true
	dlg.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(dlg)
	return dlg
