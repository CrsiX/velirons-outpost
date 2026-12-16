class_name EnemyFlight
extends Node
## How an enemy keeps itself in the air (docs/enemies-design.md §10.4, §10.11,
## §10.13): the wings beating and the bobbing of a flyer (a gargoyle, a
## vulture), a vampire's bat form, a vulture landed at its meal, a ghost
## floating, and the shadow they all cast on the ground. A component of Enemy,
## like BarrierPart of a building: Enemy.setup makes one for a kind whose data
## says `flying` or `hover`, and Enemy.set_airborne makes one the first time a
## vampire turns into a bat (it has no data flag for that). Enemy.flight is
## null on every other enemy: check for null, or ask Enemy.flies() and
## Enemy.hovers().
## It has no _process: Enemy._process calls tick at its place in the frame.

## What it does about the air now. They exclude each other: a kind is a
## vampire, a vulture, another flyer, a ghost, or none of these.
enum State {
	## On its feet: a vampire that is no bat (any more).
	GROUND,
	## Floats instead of walking (a ghost).
	HOVERING,
	## Flies by its kind (gargoyle, vulture).
	FLYING,
	## A vampire in bat form (Enemy.set_airborne).
	BAT,
	## A flyer on the ground for now (a vulture eating).
	LANDED,
}

## Its shadow on the ground while it flies or hovers; null until it first does.
## A child of the enemy (child 0), not of this node.
var shadow: Polygon2D
var state := State.GROUND
## The enemy it carries, given when it is made.
var enemy: Enemy
var _fly_t := 0.0
var _fly_base := Vector2.ZERO


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemyFlight"
	var d := enemy.data()
	if d.flying:
		state = State.FLYING
	elif d.hover:
		state = State.HOVERING


## In the air: flies by its kind, or as a bat (not while landed).
func flies() -> bool:
	return state == State.FLYING or state == State.BAT


func hovers() -> bool:
	return state == State.HOVERING


## A vampire in bat form (not a gargoyle: that is flies() only).
func is_bat() -> bool:
	return state == State.BAT


func is_landed() -> bool:
	return state == State.LANDED


## Wings beating or bobbing, at its place in Enemy._process.
func tick(delta: float) -> void:
	if flies():
		_fly(delta)
	elif hovers():
		_hover(delta)


## Into the air (`on`) as a bat, or back on its feet: a puff of dark smoke,
## shrinking into it and growing out again in the new shape.
func set_bat(on: bool) -> void:
	if is_bat() == on:
		return
	state = State.BAT if on else _resting_state()
	Combat.local_burst(enemy.game, "smoke", enemy.position + Vector2(0, -20), 0.9)
	var sprite := enemy.sprite
	var tw := enemy.create_tween()
	tw.tween_property(sprite, "scale", Vector2(0.15, 0.15), 0.15)
	tw.tween_callback(func() -> void:
		var flip := sprite.flip_h
		Art.apply(sprite, "unit_" + enemy.look.art_base())
		sprite.flip_h = flip
		if is_bat():
			take_off()
		else:
			_land()
		sprite.scale = Vector2(0.15, 0.15))
	tw.tween_property(sprite, "scale", Vector2(0.5, 0.5), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A flyer comes down (`on`: a vulture landing at its meal, a ground target
## then) or takes off again.
func set_landed(on: bool) -> void:
	if is_landed() == on:
		return
	state = State.LANDED if on else _resting_state()
	var sprite := enemy.sprite
	var flip := sprite.flip_h
	Art.apply(sprite, "unit_" + enemy.look.art_base())
	sprite.flip_h = flip
	if is_landed():
		_land()
	else:
		take_off()
	# Art.apply resets the size.
	enemy.set_fed(enemy.fed)


## Starts flying: a shadow on the ground under it (drawn first), bobbing.
func take_off() -> void:
	if shadow == null:
		shadow = Polygon2D.new()
		var ring := PackedVector2Array()
		for i in 16:
			var a := TAU * i / 16.0
			ring.append(Vector2(cos(a) * 13.0, 2.0 + sin(a) * 5.0))
		shadow.polygon = ring
		shadow.color = Color(0, 0, 0, 0.28)
		shadow.show_behind_parent = true
		enemy.add_child(shadow)
		enemy.move_child(shadow, 0)
	shadow.visible = true
	_fly_base = enemy.sprite.offset
	_fly_t = randf() * TAU


## What it goes back to when the bat form or the landing is over: its kind's own.
func _resting_state() -> State:
	var d := enemy.data()
	if d.flying:
		return State.FLYING
	if d.hover:
		return State.HOVERING
	return State.GROUND


## Off the wing: no shadow under it.
func _land() -> void:
	if shadow:
		shadow.visible = false
	_fly_base = enemy.sprite.offset


## Wings beating, rising and sinking a little: it flies. (Its shadow stays
## on the ground.)
func _fly(delta: float) -> void:
	var sprite := enemy.sprite
	_fly_t += delta
	# A bat beats its wings faster than a gargoyle and flutters from side to side.
	var bat := is_bat()
	var flap := int(_fly_t * (14.0 if bat else 7.0)) % 2 == 0
	var art := "unit_%s%s" % [enemy.look.art_base(), "" if flap else "_flap"]
	if sprite.texture != Art.tex(art):
		var flip := sprite.flip_h
		var sc := sprite.scale
		Art.apply(sprite, art)
		sprite.flip_h = flip
		sprite.scale = sc
		_fly_base = sprite.offset
	# Offset is in texture pixels: the sprite is drawn at half size.
	var side := sin(_fly_t * 5.3) * 5.0 if bat else 0.0
	sprite.offset = _fly_base + Vector2(side, (-16.0 - 4.0 * sin(_fly_t * (5.0 if bat else 3.2))) * 2.0)
	# A vampire gets its shadow a moment after it starts to change.
	if shadow:
		# Smaller while higher.
		shadow.scale = Vector2.ONE * (1.0 - 0.12 * sin(_fly_t * 3.2))


func _hover(delta: float) -> void:
	_fly_t += delta
	var bob := sin(_fly_t * 2.4)
	# Offset is in texture pixels: the sprite is drawn at half size.
	enemy.sprite.offset = _fly_base + Vector2(0.0, (-7.0 - 3.0 * bob) * 2.0)
	if shadow:
		# Smaller while higher.
		shadow.scale = Vector2.ONE * (1.0 - 0.1 * bob)
