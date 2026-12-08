class_name IconTokens
extends RefCounted
## Icon tokens in texts: `{gold}`, `{food}`, `{materials}`, `{xp}`, `{hp}`,
## `{dmg}`, `{lvl}`, and an advancement's, an item's or a relic's icon
## (`{adv:<id>}`, `{item:<id>}`, `{relic:<id>}`). Texts hold the tokens; a
## RichTextLabel shows them as icons through `bbcode`, a RichButton by itself.
## Config.plain_text gives the words without icons.

## The fixed tokens and the art each one draws.
const ART := {"{gold}": "icon_gold", "{food}": "icon_food", "{materials}": "icon_materials", "{xp}": "icon_xp", "{hp}": "icon_hp", "{dmg}": "icon_dmg", "{lvl}": "icon_lvl"}
## Icons drawn bigger than the others: thin shapes that would be hard to see.
const SCALE := {"{dmg}": 1.5}


## BBCode for text with icon tokens, icons at about the font's height.
static func bbcode(text: String, font_size: int) -> String:
	var s := text.replace("[", "[lb]")
	var px := int(font_size * 1.15)
	for tok: String in ART:
		var tpx := int(px * float(SCALE.get(tok, 1.0)))
		s = s.replace(tok, "[img=%dx%d]res://art/%s.svg[/img]" % [tpx, tpx, ART[tok]])
	# An advancement's, an item's or a relic's icon: {adv:<id>}, {item:<id>}, {relic:<id>}.
	for pre: String in ["adv", "item", "relic"]:
		var tag := "{%s:" % pre
		var at := s.find(tag)
		while at >= 0:
			var end := s.find("}", at)
			if end < 0:
				break
			var id := s.substr(at + tag.length(), end - at - tag.length())
			var art := Config.advancement_icon(id) if pre == "adv" else (Config.item_icon(id) if pre == "item" else Config.relic_icon(id))
			s = s.substr(0, at) + "[img=%dx%d]res://art/%s.svg[/img]" % [px, px, art] + s.substr(end + 1)
			at = s.find(tag)
	return s


## A button's words, also when icons show them (a RichButton, or a button
## that keeps them in its `plain_text` meta, like ReserveCard).
static func plain(b: Button) -> String:
	if b is RichButton:
		return (b as RichButton).plain_text
	return str(b.get_meta("plain_text", b.text))
