class_name OrientationBox
extends BoxContainer
## A box that lays its children out as a row or a column depending on the
## screen's orientation (Layout.changed): by default a row in landscape and a
## column in portrait. Its separation can differ between the two as well.

## A column in portrait (else a row).
@export var vertical_in_portrait := true
## A column in landscape (else a row).
@export var vertical_in_landscape := false
## The separation in portrait and in landscape; -1: the theme's.
@export var portrait_separation := -1
@export var landscape_separation := -1


func _ready() -> void:
	Layout.changed.connect(_on_layout_changed)
	_on_layout_changed(Layout.portrait)


func _on_layout_changed(portrait: bool) -> void:
	vertical = vertical_in_portrait if portrait else vertical_in_landscape
	var sep := portrait_separation if portrait else landscape_separation
	if sep >= 0:
		add_theme_constant_override("separation", sep)
	else:
		remove_theme_constant_override("separation")
