class_name DebugPick
extends Button
## One kind in a Debug list (DebugListDialog): its name and picture.


## `text` with `icon`; `clip`: a long name is cut at the button's width
## instead of widening it.
func set_data(p_text: String, p_icon: Texture2D, clip: bool) -> void:
	text = p_text
	icon = p_icon
	clip_text = clip
