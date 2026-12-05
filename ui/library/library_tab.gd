class_name LibraryTab
extends Button
## A page's tab in the library (Library.TABS); framed while it is the page shown.

## Its page (a key of Library.TABS).
var key := ""


func set_data(p_key: String) -> void:
	key = p_key
	name = "Tab_" + p_key
	text = str(Library.TAB_NAMES[p_key])


func set_selected(on: bool) -> void:
	UiTheme.style_selected(self, on)
