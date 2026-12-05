class_name KeysDialog
extends Dialog
## F1: every hotkey of the game (Hotkeys.GAME_HELP, the key text read from the
## InputMap), a row each: the keys and what they do. F1 again, its X or Esc
## close it. It scrolls when the screen is too small for it.

@onready var scroll: ScrollContainer = %Scroll
@onready var grid: GridContainer = %Grid


func _ready() -> void:
	super()
	for line in Hotkeys.help_lines(Hotkeys.GAME_HELP):
		for part: int in 2:
			var l := Label.new()
			l.theme_type_variation = &"HotkeyLabel" if part == 0 else &"BodyLabel"
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.text = line[part]
			grid.add_child(l)


## Opens it, or closes it with `on` false.
func toggle(on: bool) -> void:
	if on:
		open_dialog()
	else:
		close()


## The list as big as it is, at most the room the screen leaves (it scrolls then).
func _fit() -> void:
	var want := grid.get_combined_minimum_size()
	var head := size.y - scroll.size.y if scroll.size.y > 0.0 else 80.0
	var r := room()
	scroll.custom_minimum_size = Vector2(minf(want.x, r.x - 40.0), minf(want.y, r.y - head))
	super()
