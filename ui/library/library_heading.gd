class_name LibraryHeading
extends Label
## A section's title on a library page (an entry with "heading", Library.entries).


func set_data(e: Dictionary) -> void:
	text = str(e["heading"])
