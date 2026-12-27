class_name IconTokens
extends RefCounted
## Icon tokens in texts: `{gold}`, `{food}`, `{materials}`, `{xp}`, `{hp}`,
## `{dmg}`, `{lvl}`, and an advancement's, an item's or a relic's icon
## (`{adv:<id>}`, `{item:<id>}`, `{relic:<id>}`). Texts hold the tokens; a
## RichTextLabel shows them as icons through `bbcode`, a RichButton by itself.
## `img` gives one token's icon, `plain_text` the words without icons,
## `text_width` the room they take.

## The fixed tokens and the art each one draws.
const ART: Dictionary[String, String] = {
	"{gold}": "icon_gold", "{food}": "icon_food", "{materials}": "icon_materials",
	"{xp}": "icon_xp", "{hp}": "icon_hp", "{dmg}": "icon_dmg", "{lvl}": "icon_lvl",
}
## The fixed tokens in plain words.
const WORDS: Dictionary[String, String] = {
	"{gold}": "gold", "{food}": "food", "{materials}": "materials",
	"{xp}": "XP", "{hp}": "HP", "{dmg}": "damage", "{lvl}": "level",
}
## How the tokens that name one thing by its id begin: an advancement's, an
## item's, a relic's.
const ID_TAGS: Array[String] = ["{adv:", "{item:", "{relic:"]
## Icons drawn bigger than the others: thin shapes that would be hard to see.
const SCALE: Dictionary[String, float] = {"{dmg}": 1.5}
## An icon's side, times the font size.
const FONT_RATIO := 1.15
## Room left beside an icon when measuring a text (px).
const ICON_GAP := 2


## The side (px) of the icon `token` draws in text of `font_size`.
static func icon_size(token: String, font_size: int) -> int:
	return int(int(font_size * FONT_RATIO) * float(SCALE.get(token, 1.0)))


## BBCode for text with icon tokens, icons at about the font's height.
static func bbcode(text: String, font_size: int) -> String:
	var s := text.replace("[", "[lb]")
	for tok in _tokens_in(s):
		s = s.replace(tok, img(tok, font_size))
	return s


## The `[img]` BBCode of the icon one token draws in text of `font_size`, for
## text that already holds BBCode of its own (`bbcode` would escape it).
static func img(token: String, font_size: int) -> String:
	assert(token in _tokens_in(token), "not an icon token: " + token)
	var px := icon_size(token, font_size)
	return "[img=%dx%d]res://art/%s.svg[/img]" % [px, px, _art(token)]


## Text with icon tokens as plain words. An advancement's, an item's or a
## relic's icon reads as nothing: its name stands beside it.
static func plain_text(text: String) -> String:
	var s := text
	for tok in _tokens_in(text):
		if WORDS.has(tok):
			s = s.replace(tok, WORDS[tok])
		else:
			s = s.replace(tok + " ", "").replace(tok, "")
	return s


## How wide one line of `text` is in `font`, its tokens drawn as icons.
static func text_width(text: String, font: Font, font_size: int) -> float:
	var words := text
	var icons := 0
	for tok in _tokens_in(text):
		icons += words.count(tok) * (icon_size(tok, font_size) + ICON_GAP)
		words = words.replace(tok, "")
	return icons + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## A button's words, also when icons show them (a RichButton, or a button
## that keeps them in its `plain_text` meta, like ReserveCard).
static func plain(b: Button) -> String:
	if b is RichButton:
		return (b as RichButton).plain_text
	return str(b.get_meta("plain_text", b.text))


## The different tokens `text` holds.
static func _tokens_in(text: String) -> Array[String]:
	var out: Array[String] = []
	for tok: String in ART:
		if tok in text:
			out.append(tok)
	for tag in ID_TAGS:
		var at := text.find(tag)
		while at >= 0:
			var end := text.find("}", at)
			if end < 0:
				break
			var tok := text.substr(at, end - at + 1)
			if not tok in out:
				out.append(tok)
			at = text.find(tag, end)
	return out


## The art (its name) a token draws.
static func _art(token: String) -> String:
	if ART.has(token):
		return ART[token]
	var id := token.get_slice(":", 1).trim_suffix("}")
	if token.begins_with("{adv:"):
		return Config.advancement_icon(id)
	return Config.item_icon(id) if token.begins_with("{item:") else Config.relic_icon(id)
