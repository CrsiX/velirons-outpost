class_name StatsFormat
extends RefCounted
## What the statistics screen and its pieces share: the Timeline's metrics and
## how numbers and times are written.

## Timeline metrics: [name, series key ("army_hp" is computed), icon].
const METRICS: Array = [
	["Gold", "gold", "icon_gold"],
	["Food", "food", "icon_food"],
	["Material", "materials", "icon_materials"],
	["Villagers", "villagers", "icon_population"],
	["Huts", "huts", "hut"],
	["Army", "units", "icon_army"],
	["Army HP %", "army_hp", "icon_hp_army"],
	["Buildings", "buildings", "watchtower"],
	["Explored", "explored", "mode_explore"],
	["Enemies", "enemies", "icon_enemies"],
	["Corpses", "corpses", "mode_gather"],
	["Hero XP", "hero_xp", "icon_xp"],
	["Hero level", "hero_level", "icon_hero"],
	["Hero HP", "hero_hp", "icon_hp"],
]


static func number(v: float) -> String:
	if absf(v - roundf(v)) < 0.05 or absf(v) >= 100.0:
		return str(int(roundf(v)))
	return "%.1f" % v


## "1:05", "1:02:03".
static func time(seconds: float) -> String:
	var s := int(seconds)
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]
