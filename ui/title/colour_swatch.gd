class_name ColourSwatch
extends Button
## One village colour to pick (VillageIdentity): the picked one with a white
## border; one another player in the lobby has is darkened and can't be picked.


## Shows colour `col`; `picked`: this player's; `taken`: another player's.
func set_data(col: Color, picked: bool, taken: bool) -> void:
	var c := col.darkened(0.6) if taken else col
	add_theme_stylebox_override("normal", UiTheme.box(c, Color.WHITE if picked else UiTheme.INK, 4 if picked else 2, 6, 0))
	add_theme_stylebox_override("hover", UiTheme.box(c.lightened(0.15), UiTheme.GOLD, 3, 6, 0))
	add_theme_stylebox_override("pressed", UiTheme.box(c, UiTheme.GOLD, 3, 6, 0))
	disabled = taken
