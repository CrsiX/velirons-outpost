class_name AtomicFile
extends RefCounted
## Writing a file so that a crash, a kill or a full disk at any point keeps
## the old one (docs/save-design.md §8.1): saves, campaign progress, map files, the device settings.
## The new file is written beside it (`.tmp`) and renamed over it. Where a
## rename doesn't replace in one step, the old file is set aside (`.bak`)
## meanwhile; a write cut off then leaves only the `.bak`, which `on_disk`
## and `read_text` fall back to.

## Suffixes of a file's side files: the new file being written, and the old one
## kept aside while it replaces it (only where a rename doesn't replace in one step).
const TMP_SUFFIX := ".tmp"
const BAK_SUFFIX := ".bak"

## A rename replaces an existing file in one step (POSIX rename: Linux, Android,
## the web's file system). Godot on Windows deletes the target first and then
## moves, so there the old file is renamed aside to its .bak instead. Tests set
## it false to run Windows' way.
static var rename_replaces := not OS.has_feature("windows")


## Writes the file at `path` with what `fill` (given the open FileAccess)
## stores; returns "" or why it failed. Into a temporary file first, then
## renamed over the old one, so a failure at any point keeps the old file (as
## the file itself or, while it is set aside, its .bak).
static func write(path: String, fill: Callable) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + TMP_SUFFIX
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	fill.call(f)
	var err := f.get_error()
	f.close()
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return error_string(err)
	var bak := path + BAK_SUFFIX
	var set_aside := not rename_replaces and FileAccess.file_exists(path)
	if set_aside:
		err = DirAccess.rename_absolute(path, bak)
		if err != OK:
			DirAccess.remove_absolute(tmp)
			return error_string(err)
	err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		if set_aside:
			DirAccess.rename_absolute(bak, path)
		DirAccess.remove_absolute(tmp)
		return error_string(err)
	# This write's .bak, or one left by an earlier write that was cut off.
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(bak)
	return ""


## `write` with `text` as the file's contents (UTF-8).
static func write_text(path: String, text: String) -> String:
	return write(path, func(f: FileAccess) -> void: f.store_string(text))


## The file holding what was written to `path`: the file itself, or its .bak
## when a write was cut off while the old file was set aside ("" if neither exists).
static func on_disk(path: String) -> String:
	if FileAccess.file_exists(path):
		return path
	return path + BAK_SUFFIX if FileAccess.file_exists(path + BAK_SUFFIX) else ""


## The text of the file at `path` (or of its .bak, see `on_disk`); "" if neither exists.
static func read_text(path: String) -> String:
	var file := on_disk(path)
	return FileAccess.get_file_as_string(file) if file != "" else ""


## Deletes the file at `path` with its side files (.bak, .tmp).
static func remove(path: String) -> void:
	for file: String in [path, path + BAK_SUFFIX, path + TMP_SUFFIX]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
