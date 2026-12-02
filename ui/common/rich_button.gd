class_name RichButton
extends Button
## A button whose words may hold icon tokens ({gold}, {food}, {lvl}, ...; see
## Hud.ICON_ART): its `Rich` label draws them as icons, and the button sizes
## itself as its own text would have, icons instead of words. Without tokens
## it shows plain button text and the label is hidden.

## The words, with icon tokens.
@export var rich_text := "":
	set(value):
		rich_text = value
		if is_node_ready():
			_apply()

## The words without icons (Config.plain_text), what the player reads.
var plain_text := ""

var _base_min := Vector2.ZERO

@onready var _rich: RichTextLabel = %Rich


func _ready() -> void:
	_base_min = custom_minimum_size
	_apply()


## The words red (a price the village can't pay) or back to normal.
func set_bad(bad: bool) -> void:
	if bad:
		_rich.add_theme_color_override("default_color", UiTheme.BAD)
		add_theme_color_override("font_disabled_color", UiTheme.BAD)
	else:
		_rich.remove_theme_color_override("default_color")
		remove_theme_color_override("font_disabled_color")


## The colour the icon words are drawn in now.
func text_color() -> Color:
	return _rich.get_theme_color("default_color")


func _draw() -> void:
	_rich.modulate.a = 0.45 if disabled else 1.0


func _apply() -> void:
	plain_text = Config.plain_text(rich_text)
	if not "{" in rich_text:
		text = rich_text
		_rich.visible = false
		custom_minimum_size = _base_min
		return
	text = ""
	_rich.visible = true
	var fs := get_theme_font_size("font_size")
	_rich.add_theme_font_size_override("normal_font_size", fs)
	# (a button with its own icon: the words go to the right of it)
	var icon_w := get_theme_constant("icon_max_width") + get_theme_constant("h_separation") if icon else 0
	_rich.offset_left = 6 + icon_w
	_rich.text = "[center]%s[/center]" % Hud.icon_bbcode(rich_text, fs)
	# The size the button's own text would have given it, icons instead of words.
	var words := rich_text
	var icons := 0
	for tok: String in Hud.ICON_ART:
		icons += words.count(tok)
		words = words.replace(tok, "")
	var font := get_theme_font("font")
	var style := get_theme_stylebox("normal")
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + icons * (int(fs * 1.15) + 2) + icon_w + 12 + style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	var h := font.get_height(fs) + style.get_margin(SIDE_TOP) + style.get_margin(SIDE_BOTTOM)
	custom_minimum_size = Vector2(maxf(_base_min.x, ceilf(w)), maxf(_base_min.y, ceilf(h)))
