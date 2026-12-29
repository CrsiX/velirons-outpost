class_name ColourSwatch
extends Button
## One village colour to pick (VillageIdentity): the picked one with a white
## border; one another player in the lobby has is darkened and can't be picked.


## Shows colour `col`; `picked`: this player's; `taken`: another player's.
func set_data(col: Color, picked: bool, taken: bool) -> void:
	var c := col.darkened(0.6) if taken else col
	theme_type_variation = &"SwatchPicked" if picked else &"Swatch"
	UiTheme.tint(self, &"normal", c)
	UiTheme.tint(self, &"hover", c.lightened(0.15))
	UiTheme.tint(self, &"pressed", c)
	UiTheme.tint(self, &"disabled", c)
	disabled = taken
