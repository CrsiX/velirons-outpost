class_name SaveEntry
extends Button
## A saved game in the save list (docs/save-design.md §4.3): its name and
## summary, or (greyed out) its file and why it can't be loaded.

## Its place in the list (SaveList's entries).
var index := -1


## Shows entry `e` of SaveGame.list().
func set_data(i: int, e: Dictionary) -> void:
	index = i
	if e["error"] != "":
		text = "%s   (%s)" % [str(e["path"]).get_file().get_basename(), str(e["error"]).to_lower()]
		modulate = Color(1, 1, 1, 0.55)
	else:
		var h: Dictionary = e["header"]
		text = "%s   %s" % [str(h.get("name", "?")), SaveGame.summary(h)]


func set_selected(on: bool) -> void:
	theme_type_variation = &"SelectedButton" if on else &""
