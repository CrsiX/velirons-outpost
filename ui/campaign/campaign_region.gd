class_name CampaignRegion
extends Label
## A region's name laid over the campaign map (one of Campaign.REGIONS): sharp at any zoom,
## growing with it.

## Where its middle is, as a share of the map, and its size at zoom 1.
var at := Vector2.ZERO
var font_size := 0


func set_data(region: Dictionary) -> void:
	text = str(region["text"])
	at = region["at"]
	font_size = int(region["size"])


## Sized and placed for `map`'s view.
func place(map: CampaignMap) -> void:
	add_theme_font_size_override("font_size", maxi(10, roundi(float(font_size) * map.zoom)))
	reset_size()
	position = map.to_screen(at * Campaign.map_size()) - size / 2.0
