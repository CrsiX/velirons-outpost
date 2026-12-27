class_name ThrowawayUserDir
extends RefCounted
## An empty user:// folder for a bot or tool that plays the game: the player's own saves,
## campaign progress, maps, logs and device settings are neither read nor changed.
## Called first in the scene's `_ready`:
##   if not ThrowawayUserDir.use(get_tree()):
##       return
## A path from the command line that may be a user:// one is globalized before that.

## The folder; deletes itself with everything in it when the program ends.
static var _dir: DirAccess


## Moves user:// to a new temporary folder and puts the device settings the autoloads read
## at start back to their defaults. False, and the program ends as failed, if user:// can't be moved.
static func use(tree: SceneTree) -> bool:
	_dir = DirAccess.create_temp("velirons_outpost")
	if _dir != null:
		var path := _dir.get_current_dir()
		# Godot looks the folder up anew for every user:// path: here on Linux, in APPDATA on Windows.
		OS.set_environment("XDG_DATA_HOME", path)
		OS.set_environment("APPDATA", path)
		if OS.get_user_data_dir().begins_with(path):
			DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
			Settings.load_player()
			Layout.refresh()
			return true
	printerr("can't move user:// to a temporary folder")
	tree.quit(1)
	return false
