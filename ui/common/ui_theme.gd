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


## The game's buttons. The look itself is in the project theme
## (ui/common/outpost_theme.tres); these pick its variations for buttons built
## in code. A scene sets `theme_type_variation` in the inspector instead.

## Crimson "the main thing to do here" button (Play, Buy).
static func style_primary(b: Button) -> void:
	b.theme_type_variation = &"PrimaryButton"


## Green "go ahead" button (Continue).
static func style_good(b: Button) -> void:
	b.theme_type_variation = &"GoodButton"


## Bright red button for leaving the game (Back to title).
static func style_danger(b: Button) -> void:
	b.theme_type_variation = &"DangerButton"


## Selection is a state that comes and goes: the theme's `SelectedButton` look
## as an override, so a button keeps whatever variation it has.
static func style_selected(b: Button, on: bool) -> void:
	if on:
		b.add_theme_stylebox_override("normal", ThemeDB.get_project_theme().get_stylebox("normal", "SelectedButton"))
	else:
		b.remove_theme_stylebox_override("normal")


## A thin rule across, for dividers built in code (the theme's `Rule`; scenes
## use an HSeparator with that variation).
static func rule() -> HSeparator:
	var r := HSeparator.new()
	r.theme_type_variation = &"Rule"
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
