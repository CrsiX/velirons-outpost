class_name Unit
extends Node2D
## Anything that walks: position lives in grid space, movement follows a list
## of grid waypoints, and a little bob/sway sells the walk cycle.

## Called as `follow_watch.call(unit)` each time a unit is given a new path
## (`follow`): the balancing bot's movement trace (BalanceMoveTrace) listens
## here. Nothing in the game sets it.
static var follow_watch := Callable()

var game: Game
var grid_pos := Vector2.ZERO
var speed := 1.5  # tiles per second
var path := PackedVector2Array()
var path_index := 0
var moving := false
var sprite: Sprite2D
## The node between the unit and its sprite. Blows and recoils move it
## (`rig_tween`), while the walk bob moves the sprite itself, so the two never
## fight over one property. A water monster's dive (`EnemyWater`) and the
## hero's level-up glow colour it, while `flash` tints the sprite.
var rig: Node2D
## Network id (Game.register); co-op clients get their units by it.
var nid := 0
## Forced movement (docs/aquatic-design.md §7): a siren's song or an
## octopus's arm moves the unit itself; meanwhile its own walking (path,
## leash, flee, work) stands still. `forced_by` is the source.
var forced_by: Object = null
## The octopus arm holding it (its attacks go at the arm), or null.
var held_by: Node = null
## Out of the fight for good, or until it is revived. A kind that works it out
## from something else overrides `_is_dead` (Soldier).
var dead := false:
	get = _is_dead

var _bob := 0.0
var _net_to := Vector2.ZERO
var _net_has := false
var _forced_frame := -10
var _was_forced := false
var _flash_tween: Tween
var _rig_tween: Tween


func _init_sprite(art_name: String) -> void:
	rig = Node2D.new()
	rig.show_behind_parent = true
	add_child(rig)
	sprite = Art.sprite(art_name)
	rig.add_child(sprite)


## Tints the sprite `color` and fades it back to white (a hit; the
## colours are Config.HIT_FLASH_*). A new flash replaces one still fading, so
## quick hits (poison ticks, splash) don't stack tweens on the sprite's modulate.
func flash(color: Color) -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	sprite.modulate = color
	_flash_tween = create_tween()
	_flash_tween.tween_property(sprite, "modulate", Color.WHITE, Config.HIT_FLASH_TIME)


## A new tween for a move of `rig` (a lunge, a recoil), ending at rest. It
## replaces the one still running, which goes on from where that one left it.
func rig_tween() -> Tween:
	if _rig_tween != null:
		_rig_tween.kill()
	_rig_tween = create_tween()
	return _rig_tween


## Turns the sprite to look towards `grid_target`.
func face(grid_target: Vector2) -> void:
	sprite.flip_h = Iso.to_world(grid_target - grid_pos).x < 0.0


## A small HP bar over the unit (call from _draw): `w` wide and `h` high, its
## top at `y`, filled to `share`.
func _draw_hp_bar(w: float, y: float, h: float, share: float, back: Color, fill: Color) -> void:
	var r := Rect2(-w / 2.0, y, w, h)
	draw_rect(r.grow(1.5), Color("15110d"))
	draw_rect(r, back)
	draw_rect(Rect2(r.position, Vector2(w * clampf(share, 0.0, 1.0), r.size.y)), fill)


func set_grid_pos(p: Vector2) -> void:
	grid_pos = p
	position = Iso.to_world(p)


func current_tile() -> Vector2i:
	return Vector2i(grid_pos.round())


func follow(p_path: PackedVector2Array) -> void:
	path = p_path
	path_index = 0
	# Skip the first waypoint if we're already standing on it.
	if path.size() > 0 and path[0].distance_to(grid_pos) < 0.05:
		path_index = 1
	if follow_watch.is_valid():
		follow_watch.call(self)


## Forgets its path, so it has none to walk. Its walking look stays (`Enemy.stand_still`
## stops an enemy's), and `follow_watch` hears nothing: no new path was chosen.
func clear_path() -> void:
	path = PackedVector2Array()
	path_index = 0


## Swaps the path under it for `p_path` and keeps `path_index`, unlike `follow`,
## which starts at the new path's beginning.
func swap_path(p_path: PackedVector2Array) -> void:
	path = p_path


## Advance along the path; returns true when the end is reached. While a
## forced movement holds it, it doesn't get on (and never "arrives").
func step_path(delta: float) -> bool:
	if is_forced():
		_set_moving(true)
		_animate(delta)
		return false
	if _was_forced:
		_after_forced()
	if path_index >= path.size():
		_set_moving(false)
		return true
	var budget := speed * delta * _walk_factor()
	while budget > 0.0 and path_index < path.size():
		var target := path[path_index]
		var d := target - grid_pos
		var dist := d.length()
		if dist <= budget:
			grid_pos = target
			path_index += 1
			budget -= dist
		else:
			grid_pos += d / dist * budget
			budget = 0.0
		if dist > 0.001:
			var screen_dx := Iso.to_world(d).x
			if absf(screen_dx) > 0.5:
				sprite.flip_h = screen_dx < 0.0
	position = Iso.to_world(grid_pos)
	_set_moving(true)
	_animate(delta)
	return path_index >= path.size()


# --- forced movement (docs/aquatic-design.md §7) --------------------------------------------

## Moved by `source` this frame (or the last).
func is_forced() -> bool:
	return Engine.get_process_frames() - _forced_frame <= 1


## Nothing moves or holds it (the hero in heavy steel boots): force_move
## does nothing, and an octopus doesn't grab it.
func immovable() -> bool:
	return false


## Deep water doesn't drown it (the hero in feather boots).
func drown_proof() -> bool:
	return false


## Moves the unit by `step` (grid) for `source`, over ground it can walk
## (sliding along a shore or a wall); `into_deep`: deep water too (an
## octopus's grapple). Never onto a solid tile. Not an immovable one.
func force_move(step: Vector2, source: Object, into_deep := false) -> void:
	if immovable():
		return
	_forced_frame = Engine.get_process_frames()
	_was_forced = true
	forced_by = source
	for s in [step, Vector2(step.x, 0.0), Vector2(0.0, step.y)]:
		if s.length() < 0.0001:
			continue
		var to: Vector2 = grid_pos + s
		if _can_be_forced_onto(Vector2i(to.round()), into_deep):
			set_grid_pos(to)
			if absf(Iso.to_world(s).x) > 0.01:
				sprite.flip_h = Iso.to_world(s).x < 0.0
			return


func _can_be_forced_onto(t: Vector2i, into_deep: bool) -> bool:
	if t == current_tile():
		return true
	var pathing := game.world.pathing
	if pathing.is_walkable(t):
		return true
	return into_deep and game.map.is_deep(t) and game.map.building_at(t) == null


## Let go: whoever was walking somewhere finds a new way there from here.
func _after_forced() -> void:
	_was_forced = false
	forced_by = null
	if path_index >= path.size() or game == null or game.world == null:
		return
	var goal := path[path.size() - 1]
	var p := find_way(current_tile(), Vector2i(goal.round()))
	if p.is_empty():
		return
	p[0] = grid_pos
	p[p.size() - 1] = goal
	follow(p)


## A way from `from` to `to` for this unit (Civilian and Hero have their own:
## the hero keeps out of where she is barred).
func find_way(from: Vector2i, to: Vector2i) -> PackedVector2Array:
	return game.world.pathing.find_path(from, to)


## Shallow water and fords x0.5, swamp off the road x0.7 (MapData.walk_factor).
func _walk_factor() -> float:
	if game == null or game.world == null or game.world.map == null:
		return 1.0
	return game.world.map.walk_factor(current_tile())


func _set_moving(v: bool) -> void:
	if moving == v:
		return
	moving = v
	if not moving:
		sprite.position.y = 0.0
		sprite.rotation = 0.0


func _animate(delta: float) -> void:
	_bob += delta * 11.0
	sprite.position.y = -absf(sin(_bob)) * 2.5
	sprite.rotation = sin(_bob) * 0.06


## Co-op client: the host says the unit is at `p` now; glide there.
func net_move(p: Vector2, snap: bool = false) -> void:
	_net_to = p
	_net_has = true
	if snap or p.distance_to(grid_pos) > 3.0:
		set_grid_pos(p)


## Co-op client: one frame of gliding towards the last position the host sent.
func net_follow(delta: float) -> void:
	if not _net_has:
		return
	var d := _net_to - grid_pos
	var dist := d.length()
	if dist < 0.01:
		_set_moving(false)
		return
	grid_pos = grid_pos.move_toward(_net_to, maxf(speed, dist * 8.0) * delta)
	position = Iso.to_world(grid_pos)
	_set_moving(true)
	_animate(delta)


## Its name in the log ("goblin 4").
func label() -> String:
	return String(name)


## In the air: out of a ground fighter's reach, and no deep water drowns it.
func flies() -> bool:
	return false


## Out where enemies can get at it.
func is_exposed() -> bool:
	return not dead


## The flyer `_e` hit it: a melee fighter whose blow is ready strikes back.
func counter_strike(_e: Enemy) -> void:
	pass


## Hurt for `amount` by `source` (whoever dealt it, or null). A kind that can be
## hurt overrides it; by default nothing happens (the co-op help caravan).
func take_damage(_amount: float, _source: Node = null, _category := Damage.Category.PURE) -> void:
	pass


func float_text(text: String, color: Color) -> void:
	game.world.float_text(text, position + Vector2(0, -50), color)


func _is_dead() -> bool:
	return dead
