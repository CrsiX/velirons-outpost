class_name Art
extends RefCounted
## Sprite factory for the generated SVG art (see tools/gen_art.py).
## SVGs are rasterised at 2x, so sprites are drawn at half scale.
## An art name that doesn't exist is a bug: every lookup reports it by name
## (push_error) and gives an empty result instead of failing somewhere deeper.
## Code that may ask for optional art checks first (`exists`, `is_sprite`).

const FLAG_NODE := "Flag"

## The dice for looks alone (sparks, a corpse's twitch): the global random
## sequence is the game's (critical hits, blocks), and no effect may shift it.
static var fx_rng := RandomNumberGenerator.new()
static var _textures: Dictionary = {}


## The texture of `art_name` (any SVG in art/, icons and portraits too), loaded
## once; null, reported, when there is no such art (never cached, so a later
## lookup reports it again).
static func tex(art_name: String) -> Texture2D:
	var t: Texture2D = _textures.get(art_name)
	if t != null:
		return t
	if not exists(art_name):
		push_error("Art: no art named \"%s\" (res://art/%s.svg)" % [art_name, art_name])
		return null
	t = load(path(art_name))
	if t == null:
		push_error("Art: \"%s\" didn't load as a texture" % art_name)
		return null
	_textures[art_name] = t
	return t


## The file of `art_name`.
static func path(art_name: String) -> String:
	return "res://art/%s.svg" % art_name


## Whether there is art named `art_name` (any SVG in art/), for callers whose
## art is optional.
static func exists(art_name: String) -> bool:
	return art_name != "" and ResourceLoader.exists(path(art_name))


## Whether `art_name` is a sprite: in the manifest, with an anchor and a size
## (icons and portraits are art but not sprites).
static func is_sprite(art_name: String) -> bool:
	return ArtManifest.SPRITES.has(art_name)


## The manifest entry of sprite `art_name` (anchor, size, extra keys); empty,
## reported, when it isn't a sprite.
static func info(art_name: String) -> Dictionary:
	if not is_sprite(art_name):
		push_error("Art: \"%s\" is not a sprite in ArtManifest (tools/gen_art.py writes it)" % art_name)
		return {}
	return ArtManifest.SPRITES[art_name]


## A Sprite2D whose origin sits on the art's anchor (tile centre or feet).
static func sprite(art_name: String) -> Sprite2D:
	var s := Sprite2D.new()
	apply(s, art_name)
	return s


## The sprite offset that puts the art's anchor on the origin (what `apply` sets).
static func anchor_offset(art_name: String) -> Vector2:
	var m := info(art_name)
	if m.is_empty():
		return Vector2.ZERO
	return Vector2(m["w"] - 2.0 * m["ax"], m["h"] - 2.0 * m["ay"])


## Shows `art_name` on `s`. `tint`: the village colour its banner cloth wears
## (docs/village-design.md §12); transparent (the default) keeps the art's crimson.
## Set `s.flip_h` before calling: the cloth copies it.
static func apply(s: Sprite2D, art_name: String, tint := Color.TRANSPARENT) -> void:
	s.texture = tex(art_name)
	s.scale = Vector2(0.5, 0.5)
	s.centered = true
	s.offset = anchor_offset(art_name)
	var f := flag_of(s)
	if tint.a <= 0.0 or not has_flag(art_name):
		if f:
			f.visible = false
		return
	if f == null:
		f = Sprite2D.new()
		f.name = FLAG_NODE
		f.use_parent_material = true
		s.add_child(f)
	f.texture = tex(art_name + "_flag")
	f.centered = true
	f.offset = s.offset
	f.flip_h = s.flip_h
	f.modulate = tint
	f.visible = true


## Whether `art_name` has banner cloth, so a grey `<art_name>_flag` companion to
## tint. Quiet for art that isn't a sprite (an icon has no cloth).
static func has_flag(art_name: String) -> bool:
	return bool((ArtManifest.SPRITES.get(art_name, {}) as Dictionary).get("flag", false))


## The tinted cloth Art.apply put on `s` (null when it never had any).
static func flag_of(s: Node) -> Sprite2D:
	return s.get_node_or_null(FLAG_NODE) as Sprite2D


## Art.apply's tinted cloth for a UI icon: lays `art_name`'s companion over `r`
## (same stretch) in `tint`, or hides it (transparent tint, no cloth).
static func tint_rect(r: TextureRect, art_name: String, tint: Color) -> void:
	var f := r.get_node_or_null(FLAG_NODE) as TextureRect
	if tint.a <= 0.0 or not has_flag(art_name):
		if f:
			f.visible = false
		return
	if f == null:
		f = TextureRect.new()
		f.name = FLAG_NODE
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		r.add_child(f)
	f.texture = tex(art_name + "_flag")
	f.expand_mode = r.expand_mode
	f.stretch_mode = r.stretch_mode
	f.flip_h = r.flip_h
	f.modulate = tint
	f.visible = true


## Local rect (1x units, relative to the anchor) covered by an art piece.
static func rect(art_name: String) -> Rect2:
	var m := info(art_name)
	if m.is_empty():
		return Rect2()
	return Rect2(-m["ax"], -m["ay"], m["w"], m["h"])
