class_name EnemyLook
extends RefCounted
## What an enemy looks like (docs/enemies-design.md): the art it shows (its
## kind's, a named captain's own, the bat's, a landed bird's, a rider's), a
## slime's colour, a slime's squash and a snake's slither. Like HeroLook it is
## a RefCounted: every enemy has one (Enemy.look, made before anything else
## reads it) and it needs nothing from the tree. The sprite stays the
## enemy's child; Enemy._animate and _set_moving choose between this and the
## walking sway of Unit.

## The enemy it works on, given when it is made. It holds the enemy, the enemy
## holds it: no cycle, since a Node isn't counted.
var enemy: Enemy
## A slime's colour (one of SlimeData.colors), rolled at spawn; "" for the rest.
var color := ""
## Its art instead of its kind's (a named captain's own look), "" for none.
var art_override := ""

## Slithering (slithers()): tiles moved, and where it was last frame.
var _slither_dist := 0.0
var _slither_from := Vector2.INF


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy


## Its sprite: unit_<art>, or unit_<art>_<colour> for a slime.
func unit_art() -> String:
	return "unit_%s%s" % [art_base(), "_" + color if color != "" else ""]


## The art it shows now: its own, or the bat's; a rider its kind doesn't
## mount by itself (a captain on a horse): its art + "_mounted".
func art_base() -> String:
	var flight := enemy.flight
	if flight != null and flight.is_bat():
		return "vampire_bat"
	if flight != null and flight.is_landed() and enemy.data().landed_art != "":
		return enemy.data().landed_art
	var base := art_override if art_override != "" else enemy.data().art
	return base + "_mounted" if enemy.mount != null and not enemy.data() is MountedData else base


## Its sprite again (a new look: identity, colour, kind, mount), facing the same way.
func refresh() -> void:
	var flip := enemy.sprite.flip_h
	Art.apply(enemy.sprite, unit_art())
	enemy.sprite.flip_h = flip


## A look of its own (a named Legion captain's): "" keeps the one it has.
func set_art_override(p_art: String) -> void:
	if p_art != "" and p_art != art_override:
		art_override = p_art
		refresh()


## A slime's halves keep its colour.
func set_color(c: String) -> void:
	if c == "" or c == color:
		return
	color = c
	refresh()


## Shows the sprite `art` (unless it already does), keeping its facing and scale.
func show_art(art: String) -> void:
	var sprite := enemy.sprite
	if sprite.texture == Art.tex(art):
		return
	var flip := sprite.flip_h
	var sc := sprite.scale
	Art.apply(sprite, art)
	sprite.flip_h = flip
	sprite.scale = sc


## Jelly (slimes): squashes and stretches as it walks.
func is_jelly() -> bool:
	return enemy.data() is SlimeData


## One step of the squash.
func squash(delta: float) -> void:
	var q := sin(enemy.advance_bob(delta * 8.0)) * 0.1
	enemy.sprite.scale = Vector2(0.5 * (1.0 + q), 0.5 * (1.0 - q))


## Back to its resting shape when it stops.
func unsquash() -> void:
	enemy.sprite.scale = Vector2(0.5, 0.5)


## Slithers (a snake: its kind's "slither" frames) instead of walking.
func slithers() -> bool:
	return enemy.data().slither > 0


## The next slither frame: one every slither_step tiles it moved, so it never
## slides on the spot (slowed, rooted) and every speed looks right.
func slither() -> void:
	if _slither_from != Vector2.INF:
		_slither_dist += enemy.grid_pos.distance_to(_slither_from)
	_slither_from = enemy.grid_pos
	var f := int(_slither_dist / enemy.data().slither_step) % enemy.data().slither
	show_art("unit_%s_slither_%d" % [art_base(), f])


## It stops slithering: it coils.
func coil() -> void:
	_slither_from = Vector2.INF
	show_art(unit_art())
