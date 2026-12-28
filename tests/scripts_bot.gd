extends "res://tests/bot_base.gd"
## Headless test that every script of the project compiles, also those no other bot
## loads: gdlint doesn't check types, so a rename would break them unseen. In the
## editor's binary that includes the warnings project.godot makes errors. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/scripts_bot.tscn
## Exits 0 when every check passes.


func _run() -> void:
	for dir: String in ["res://scripts", "res://ui", "res://tools", "res://tests"]:
		var found := _compile(dir)
		check(found > 0, "%s has scripts (%d)" % [dir, found])
	finish()


## Loads every script under `dir` (Godot logs what is wrong in one that doesn't
## compile); how many there are.
func _compile(dir: String) -> int:
	var found := 0
	for f in ResourceLoader.list_directory(dir):
		var path := dir.path_join(f)
		if f.ends_with("/"):
			found += _compile(path)
		elif f.ends_with(".gd"):
			var script := load(path) as GDScript
			check(script != null and script.can_instantiate(), "the script %s compiles" % path)
			found += 1
	return found


## A script that doesn't compile is a script error too: its own check reports it,
## and the rest still get their turn.
func _on_script_error() -> void:
	get_tree().quit(1)
