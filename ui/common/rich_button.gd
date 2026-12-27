class_name RichButton
extends Button
## A button whose words may hold icon tokens ({gold}, {food}, {lvl}, ...; see
## IconTokens): its `Rich` label draws them as icons, and the button sizes
## itself as its own text would have, icons instead of words. Without tokens
## it shows plain button text and the label is hidden. It measures again when
## the words, its icon or its theme change (a later `theme_type_variation` too).

## The words, with icon tokens.
@export var rich_text := "":
	set(value):
		if value == rich_text:
			return
		rich_text = value
		if is_node_ready():
			_apply()

## The words without icons (IconTokens.plain_text), what the player reads.
var plain_text := ""

var _base_min := Vector2.ZERO
var _bad := false
var _dimmed := false
## The icon `_apply` last measured with.
var _measured_icon: Texture2D

@onready var _rich: RichTextLabel = %Rich


func _ready() -> void:
	_base_min = custom_minimum_size
	_apply()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_apply()


# A Button has no signal or overridable setter for `disabled` and `icon`, but
# redraws when they change: the label's dimming and the icon's room are checked
# here and set after the draw (the same frame's deferred calls, before anything
# is shown), not during it.
func _draw() -> void:
	if disabled != _dimmed:
		_dim_rich.call_deferred()
	if icon != _measured_icon:
		_apply.call_deferred()


## The words red (a price the village can't pay) or back to normal.
func set_bad(bad: bool) -> void:
	if bad == _bad:
		return
	_bad = bad
	if bad:
		_rich.add_theme_color_override("default_color", UiTheme.BAD)
		add_theme_color_override("font_disabled_color", UiTheme.BAD)
	else:
		_rich.remove_theme_color_override("default_color")
		remove_theme_color_override("font_disabled_color")


func _dim_rich() -> void:
	_dimmed = disabled
	_rich.modulate = get_theme_color("rich_disabled_modulate") if _dimmed else Color.WHITE


func _apply() -> void:
	_measured_icon = icon
	plain_text = IconTokens.plain_text(rich_text)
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
	_rich.text = "[center]%s[/center]" % IconTokens.bbcode(rich_text, fs)
	# The size the button's own text would have given it, icons instead of words.
	var font := get_theme_font("font")
	var style := get_theme_stylebox("normal")
	var w := IconTokens.text_width(rich_text, font, fs) + icon_w + 12 + style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	var h := font.get_height(fs) + style.get_margin(SIDE_TOP) + style.get_margin(SIDE_BOTTOM)
	custom_minimum_size = Vector2(maxf(_base_min.x, ceilf(w)), maxf(_base_min.y, ceilf(h)))
