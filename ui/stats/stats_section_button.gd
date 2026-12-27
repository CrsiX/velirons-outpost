class_name StatsSectionButton
extends Button
## A Summary section's title (StatsScreen.summary_sections): a tap folds or opens it.

## The section's title.
var section := ""


func set_data(title: String, folded: bool) -> void:
	section = title
	text = title
	# The chevron points right, or down.
	icon = Art.tex("icon_collapse" if folded else "icon_sheet_down")
