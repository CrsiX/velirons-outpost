class_name ResearchTab
extends Button
## A category's tab in the research dialog: its emblem, and its name while
## the tabs have room for names.

var category := AdvancementData.Category.ARMS


func set_data(cat: AdvancementData.Category) -> void:
	category = cat
	name = "Tab_" + AdvancementData.category_id(cat)
	icon = Art.tex(Config.advancement_category_icon(cat))
	tooltip_text = Config.ADVANCEMENT_CATEGORIES[cat]


## Its name shown or the emblem alone; framed while it is the tab shown.
func show_state(with_name: bool, selected: bool) -> void:
	text = tooltip_text if with_name else ""
	UiTheme.style_selected(self, selected)
