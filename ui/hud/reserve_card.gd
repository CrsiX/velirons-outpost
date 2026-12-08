class_name ReserveCard
extends Button
## A unit in the Army tab's reserve (ArmyPage): its picture and level; a hurt
## unit shows a heart and its HP under the level (the `Rich` line), a downed
## one (away from the barracks) is greyed out with its countdown. Drag it onto
## a tower or barracks, or tap it and then tap one.

## Pressed on a unit that can be stationed (the Dock follows the press).
signal pressed_down(unit: MilitaryUnit)

var unit: MilitaryUnit
## It shows the HP line.
var hurt := false

@onready var hp_line: RichTextLabel = %Rich


func _ready() -> void:
	button_down.connect(func() -> void:
		if unit != null and not unit.is_downed():
			pressed_down.emit(unit))


func set_data(u: MilitaryUnit, selected: bool) -> void:
	unit = u
	var level := "Lv %d" % (u.level + 1)
	text = level
	set_meta("plain_text", level)
	icon = Art.tex("unit_" + u.kind)
	hurt = false
	if u.is_downed():
		text = "%d s" % ceili(u.revive_left)
		disabled = true
		modulate = Color(1, 1, 1, 0.5)
		tooltip_text = "Downed: back in %d s" % ceili(u.revive_left)
	else:
		tooltip_text = "%s: drag onto a tower or barracks, or tap and then tap one" % u.display_name()
		if u.hp < u.max_hp() - 0.5:
			_show_hp(level, ceili(u.hp))
	hp_line.visible = hurt
	UiTheme.style_selected(self, selected)


## The level, and under it a heart and the HP: the card keeps an empty second
## line, the heart line is drawn over it.
func _show_hp(level: String, hp: int) -> void:
	hurt = true
	text = level + "\n "
	set_meta("plain_text", "%s\n%d HP" % [level, hp])
	var fs := hp_line.get_theme_font_size("normal_font_size")  # (the theme's size, larger than the card's own)
	hp_line.text = "[center]%s[/center]" % IconTokens.bbcode("{hp} %d" % hp, fs)
	var line := get_theme_font("font").get_height(fs)
	hp_line.offset_bottom = -get_theme_stylebox("normal").get_margin(SIDE_BOTTOM) + 2.0
	hp_line.offset_top = hp_line.offset_bottom - line - 3.0
