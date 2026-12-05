class_name CampaignRow
extends Button
## A scenario on the campaign's scroll: its number and title (or "Locked"), a check once
## completed; the chosen one stands out. The scroll connects `pressed`.

## Its scenario's number in the campaign.
var number := 0


func set_data(n: int, title: String, open: bool, done: bool, chosen: bool) -> void:
	number = n
	name = "Scenario_%d" % n
	text = "%d. %s" % [n, title] if open else "%d. Locked" % n
	disabled = not open
	icon = Art.tex("icon_check") if done else null
	theme_type_variation = &"PrimaryButton" if chosen else &""
