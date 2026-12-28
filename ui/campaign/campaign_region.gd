class_name CampaignRegion
extends Label
## A region's name laid over the campaign map (one of Campaign.REGIONS): sharp at any zoom,
## growing with it.

## Where its middle is, as a share of the map, and its size at zoom 1.
var at := Vector2.ZERO
var font_size := 0

## The font size it is shaped at now (0: not yet placed).
var _shaped_size := 0


func set_data(region: Dictionary) -> void:
	text = str(region["text"])
	at = region["at"]
	font_size = int(region["size"])


## Sized and placed for `map`'s view. The text is shaped again only when the zoom reaches another
## whole font size, so a drag just moves it; scaling the label instead would blur it.
func place(map: CampaignMap) -> void:
	var wanted := maxi(10, roundi(float(font_size) * map.zoom))
	if wanted != _shaped_size:
		_shaped_size = wanted
		add_theme_font_size_override("font_size", wanted)
		# reset_size() would still use the old font's size here.
		size = get_minimum_size()
	position = map.to_screen(at * Campaign.map_size()) - size / 2.0
