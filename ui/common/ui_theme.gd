class_name UiTheme
extends RefCounted
## The colours code needs for states (good / bad, ...) and the theme's boxes in
## colours from the data (`tint`). The theme itself (dark iron and leather) is
## the project theme, ui/common/outpost_theme.tres (gui/theme/custom).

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

# The boxes `tint` has made: [variation, state, background, border] -> box.
static var _tinted: Dictionary[Array, StyleBoxFlat] = {}


## Shows `b`'s `state` box, as its theme variation shapes it, in a colour that
## comes from the data: the background `bg` and, unless it is transparent, the
## border `border` (else the theme's). The variation itself has a box for that
## state. Each colour's box is made once and shared.
static func tint(b: Button, state: StringName, bg: Color, border := Color.TRANSPARENT) -> void:
	var key := [b.theme_type_variation, state, bg, border]
	if not _tinted.has(key):
		var themed := ThemeDB.get_project_theme().get_stylebox(state, b.theme_type_variation)
		var sb := themed.duplicate() as StyleBoxFlat
		sb.bg_color = bg
		if border != Color.TRANSPARENT:
			sb.border_color = border
		_tinted[key] = sb
	b.add_theme_stylebox_override(state, _tinted[key])


## Selection is a state that comes and goes: the theme's `SelectedButton` look
## as an override, so a button keeps whatever variation it has.
static func style_selected(b: Button, on: bool) -> void:
	if on:
		b.add_theme_stylebox_override("normal", ThemeDB.get_project_theme().get_stylebox("normal", "SelectedButton"))
	else:
		b.remove_theme_stylebox_override("normal")

