class_name MapPickerEntry
extends Button
## A map file in the map picker: its name, size and villages, or that it
## isn't a map file.

## Its place in the list (MapPicker's entries).
var index := -1
## Its file.
var path := ""


## Shows entry `e` of MapLibrary.list().
func set_data(i: int, e: Dictionary) -> void:
	index = i
	path = str(e["path"])
	text = str(e["name"]) + ("   (not a map file)" if e["error"] != "" else "   %dx%d · %d %s" % [e["size"], e["size"], e["villages"], "village" if e["villages"] == 1 else "villages"])


func set_selected(on: bool) -> void:
	UiTheme.style_selected(self, on)
