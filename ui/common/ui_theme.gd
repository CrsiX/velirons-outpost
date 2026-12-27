class_name UiTheme
extends RefCounted
## The colours code needs for states (good / bad, ...) and a style-box maker for
## the boxes still built in code. The theme itself (dark iron and leather) is the
## project theme, ui/common/outpost_theme.tres (gui/theme/custom).

const INK := Color("15110d")
const TEXT := Color("efe3c8")
const MUTED := Color("a8997c")
const GOLD := Color("c9a24a")
const BAD := Color("ff8a7a")
const GOOD := Color("9ad07a")
## A warning, not an error (the map editor's problems).
const WARN := Color("f2c230")
## Danger inside the village (enemies broke in, a villager killed): a
## stronger red than BAD.
const ALARM := Color("ff7a6a")
## Something of the village's was taken (a thief's gold, a rat's food).
const LOSS := Color("ffb07a")
## A threat to the village's buildings or goods (under attack, devastated,
## enemies ahead of a caravan): orange, between ALARM and LOSS.
const THREAT := Color("ff9a6a")
## Relief after danger (the town hall stands again): a brighter green than GOOD.
const RELIEF := Color("9fe07a")
## News about water (water monsters still in the water).
const WATER := Color("7ac8ff")
## A monster lair has woken up: a darker red than ALARM.
const LAIR := Color("e06a5a")
## Food a farmer brings in.
const FOOD := Color("e0b070")
## Materials a forester brings in.
const MATERIALS := Color("c9b98f")
## A blow that did nothing (the hero's shield caught it).
const BLOCKED := Color("cfd8e0")
## A critical hit.
const CRITICAL := Color("ffd27a")
## HP an enemy drains from its victims (a vampire's bite).
const DRAIN := Color("e05050")
## What an enemy is busy with (a legion captain searching for the relic).
const SEARCH := Color("e0d4b8")


static func box(bg: Color, border: Color, border_w: int = 2, radius: int = 8, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	return sb


## Selection is a state that comes and goes: the theme's `SelectedButton` look
## as an override, so a button keeps whatever variation it has.
static func style_selected(b: Button, on: bool) -> void:
	if on:
		b.add_theme_stylebox_override("normal", ThemeDB.get_project_theme().get_stylebox("normal", "SelectedButton"))
	else:
		b.remove_theme_stylebox_override("normal")

