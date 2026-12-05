class_name LibraryEntry
extends PanelContainer
## One entry on a library page (Library.entries): its picture, name, words and
## facts. Nothing in it takes the mouse, so a drag anywhere scrolls the list.

## Its name (Library.shown_names).
var entry_name := ""

@onready var picture: TextureRect = %Picture
@onready var name_label: Label = %EntryName
@onready var text_label: Label = %Text
@onready var facts_label: Label = %Facts


## Shows entry `e` ({"name", "art", "text", "facts"}), the picture's banner
## cloth in `tint` (Library.banner_tint).
func set_data(e: Dictionary, tint: Color) -> void:
	entry_name = str(e["name"])
	name_label.text = entry_name
	var art := str(e.get("art", ""))
	picture.texture = null
	if HeroLook.is_body(art):
		HeroLook.dress_rect(picture, art)  # (put together from her pieces)
	elif art != "" and ResourceLoader.exists("res://art/%s.svg" % art):
		picture.texture = Art.tex(art)
	Art.tint_rect(picture, art, tint)
	text_label.text = str(e.get("text", ""))
	text_label.visible = text_label.text != ""
	var facts: PackedStringArray = e.get("facts", PackedStringArray())
	facts_label.text = "• " + "\n• ".join(facts)
	facts_label.visible = not facts.is_empty()
