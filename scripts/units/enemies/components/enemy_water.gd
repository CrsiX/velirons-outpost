class_name EnemyWater
extends Node
## How a water monster lives in the water (docs/aquatic-design.md): it dives
## and surfaces, rides the water instead of walking, and shows ripples, a
## song, a water column or arms (Enemy.fx). A component of Enemy, like
## BarrierPart of a building: Enemy.setup adds one as a child and keeps it in
## Enemy.water, null for every kind whose habitat is LAND (check for null).
## It has no _process: Enemy._process calls wade and tick_dive (on a co-op
## client tick_client) at their places in the frame, and Enemy._draw calls draw. What is shown comes from Enemy.fx,
## not from the behaviour, so a bare behaviour (aqua_bot) works too.

## Up, on its way down, under, or on its way up (docs/aquatic-design.md §2):
## nothing can target it in any of them but UP. Sent over the network as an
## int, so keep the order.
enum Dive { UP, DIVING, DOWN, SURFACING }

## The enemy that lives in the water, given when it is made.
var enemy: Enemy
var state := Dive.UP
## The deep-water body a water-bound monster lives in (Pathing.bodies).
var body := -1
var _dive_t := 0.0
var _splash_in := 0.0
# The sprite's height (offset.y) while up: what a dive sinks from and a rise returns to.
var _rest_y := NAN


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemyWater"


## Can it dive? Only a kind that submerges, never a raised one.
func can_submerge() -> bool:
	return enemy.data().submerges and not enemy.is_raised()


## Passing under a bridge at path waypoint `i`: a water-bound monster under
## any bridge on its way; an amphibian when it swims across under it (water
## before and after, not the road along it).
func _under_bridge_at(i: int) -> bool:
	if i < 0 or i >= enemy.path.size():
		return false
	var t := Vector2i((enemy.path[i] - enemy.jitter).round())
	if not enemy.game.map.is_bridge(t):
		return false
	if enemy.habitat() == EnemyData.Habitat.WATER:
		return true
	var a := Vector2i((enemy.path[i - 1] - enemy.jitter).round()) if i > 0 else t
	var b := Vector2i((enemy.path[i + 1] - enemy.jitter).round()) if i + 1 < enemy.path.size() else t
	return a != t and b != t and not enemy.game.map.road_at(a) and not enemy.game.map.road_at(b)


## Under a bridge, or about to go under one: it must be under water there (it
## can't come up beneath a bridge, nor get out of the water onto it).
func must_be_under() -> bool:
	if enemy.habitat() == EnemyData.Habitat.LAND:
		return false
	var t := enemy.current_tile()
	if enemy.game.map.is_bridge(t):
		if enemy.habitat() == EnemyData.Habitat.WATER:
			return true
		for i in [enemy.path_index - 1, enemy.path_index]:
			if (
					i >= 0 and i < enemy.path.size()
					and Vector2i((enemy.path[i] - enemy.jitter).round()) == t
					and _under_bridge_at(i)
			):
				return true
		return false
	return _under_bridge_at(enemy.path_index)


## Starts diving (only on deep water, or to pass under a bridge). Returns
## whether it does.
func dive_down() -> bool:
	if state == Dive.DOWN or state == Dive.DIVING or not can_submerge() or not (enemy.on_deep() or must_be_under()):
		return false
	_set_dive(Dive.DIVING)
	Combat.local_burst(enemy.game, "splash", enemy.position, 0.6)
	return true


## Starts coming up (never under a bridge).
func surface() -> void:
	if state == Dive.UP or state == Dive.SURFACING or must_be_under():
		return
	_set_dive(Dive.SURFACING)


## Up this moment, without surfacing first (the bots put a water monster where
## they need it).
func come_up_at_once() -> void:
	_set_dive(Dive.UP)


## Under water from the start, without diving or a splash (a leviathan arrives so).
func start_under() -> void:
	if state == Dive.UP:
		_rest_y = enemy.sprite.offset.y
	state = Dive.DOWN
	_show_dive()


## Co-op client: the host's dive state.
func net_dive(d: int) -> void:
	if d != state:
		_set_dive(d as Dive)


func _set_dive(d: Dive) -> void:
	if state == d:
		return
	if d == Dive.SURFACING and state != Dive.DOWN:
		Combat.local_burst(enemy.game, "splash", enemy.position, 0.6)
	if state == Dive.UP:
		_rest_y = enemy.sprite.offset.y
	state = d
	_dive_t = 0.0
	_show_dive()
	enemy.queue_redraw()


## Diving and surfacing take their time (Config.AQUA_DIVE_TIME); a crab dives and surfaces by
## itself on deep water and off it; every kind dives to pass under a bridge.
func tick_dive(delta: float) -> void:
	if can_submerge() and must_be_under() and (state == Dive.UP or state == Dive.SURFACING):
		dive_down()
	if enemy.data().auto_submerge and can_submerge():
		if enemy.on_deep() or must_be_under():
			if state == Dive.UP or state == Dive.SURFACING:
				dive_down()
		elif state == Dive.DOWN or state == Dive.DIVING:
			surface()
	elif state != Dive.UP and not can_submerge():
		# Raised: never under again.
		_set_dive(Dive.UP)
	if state == Dive.DIVING or state == Dive.SURFACING:
		_dive_t += delta
		var need := Config.AQUA_DIVE_TIME if state == Dive.DIVING else Config.AQUA_SURFACE_TIME
		if _dive_t >= need:
			_set_dive(Dive.DOWN if state == Dive.DIVING else Dive.UP)
		else:
			_show_dive()


## A co-op client's dive runs on by itself between the host's updates.
func tick_client(delta: float) -> void:
	if state == Dive.DIVING or state == Dive.SURFACING:
		_dive_t += delta
		_show_dive()


## The sprite sinks under the surface and fades, or rises out of it.
func _show_dive() -> void:
	var k := 1.0
	match state:
		Dive.DOWN:
			k = 0.0
		Dive.DIVING:
			k = 1.0 - clampf(_dive_t / Config.AQUA_DIVE_TIME, 0.0, 1.0)
		Dive.SURFACING:
			k = clampf(_dive_t / Config.AQUA_SURFACE_TIME, 0.0, 1.0)
	enemy.sprite.visible = k > 0.01
	# On the rig: the sprite's own modulate belongs to Unit.flash.
	enemy.rig.modulate.a = k
	# Sunk by how far under it is, from the height it had when up.
	enemy.sprite.offset.y = _rest_y + (1.0 - k) * 24.0


## In the water it rides it instead of walking (see wade): a water-bound
## monster (leviathan, octopus; not an arm) always, an amphibian (crab, siren)
## while in water (deep, shallow or a ford; on roads and land it walks).
func wades() -> bool:
	if enemy.habitat() == EnemyData.Habitat.WATER:
		return not (enemy.behavior is ArmBehavior)
	return enemy.habitat() == EnemyData.Habitat.AMPHIBIAN and enemy.game.map != null and enemy.game.map.in_water(enemy.current_tile())


## Up in the water: a slow rise and fall (no walking sway), and while it
## moves, splashes now and then round its body (this machine only: a co-op
## client plays its own).
func wade(delta: float) -> void:
	var bob := enemy.advance_bob(delta * (1.6 if enemy.moving else 1.0))
	enemy.sprite.rotation = 0.0
	enemy.sprite.position.y = (-3.0 - 3.0 * sin(bob)) if enemy.habitat() == EnemyData.Habitat.WATER else (-1.5 - 1.5 * sin(bob))
	_splash_in -= delta
	if enemy.moving and state == Dive.UP and _splash_in <= 0.0:
		_splash_in = randf_range(0.7, 1.3)
		var big := enemy.habitat() == EnemyData.Habitat.WATER
		var side := Vector2(randf_range(-1.0, 1.0), randf_range(0.0, 0.5)).normalized() * (26.0 if big else 10.0)
		Combat.local_burst(enemy.game, "splash", enemy.position + Vector2(side.x, side.y * 0.5), 0.45 if big else 0.25)


## Ripples and a trail of bubbles while under; a siren's song ring; a
## leviathan's water column; an octopus's arms (see Enemy.fx). Called from
## Enemy._draw, so it draws on the enemy.
func draw() -> void:
	var fx := enemy.fx
	var ms := Time.get_ticks_msec() / 1000.0
	var big := 1.8 if enemy.habitat() == EnemyData.Habitat.WATER else 1.0
	if state != Dive.UP:
		for i in 3:
			var k := fmod(ms * 0.7 + i / 3.0, 1.0)
			var rx := (8.0 + 22.0 * k) * big
			enemy.draw_ring(Vector2.ZERO, rx, rx * 0.45, Color(0.8, 0.92, 1.0, 0.55 * (1.0 - k)), 2.0)
		for i in 4:
			var k := fmod(ms * 1.1 + i * 0.27, 1.0)
			var bx := sin(ms * 3.0 + i * 1.7) * 6.0 * big
			enemy.draw_circle(Vector2(bx, -2.0 - 10.0 * k), 1.5 + 1.5 * k, Color(0.9, 0.97, 1.0, 0.7 * (1.0 - k)))
	if fx.has(Enemy.FX_SONG):
		var r := float(fx[Enemy.FX_SONG]) * Iso.HALF_W
		var pulse := 0.5 + 0.5 * sin(ms * 4.0)
		enemy.draw_ring(Vector2.ZERO, r, r * 0.5, Color(0.55, 0.95, 0.9, 0.35 + 0.15 * pulse), 3.0)
		enemy.draw_ring(Vector2.ZERO, r * 0.66, r * 0.33, Color(0.55, 0.95, 0.9, 0.18 + 0.1 * pulse), 2.0)
		# Notes drifting up.
		for i in 3:
			var k := fmod(ms * 0.5 + i / 3.0, 1.0)
			var at := Vector2(-14.0 + 14.0 * i, -50.0 - 26.0 * k)
			var col := Color(0.7, 1.0, 0.95, 1.0 - k)
			enemy.draw_circle(at, 3.0, col)
			enemy.draw_line(at + Vector2(2.5, 0), at + Vector2(2.5, -10), col, 1.5)
			enemy.draw_line(at + Vector2(2.5, -10), at + Vector2(6.5, -7), col, 1.5)
	if fx.has(Enemy.FX_JET):
		var to := Iso.to_world(Vector2(fx[Enemy.FX_JET])) - enemy.position
		var wind := float(fx.get(Enemy.FX_WIND, 1.0))
		var from := Vector2(0, -40)
		# Winding up: a ring tightening on the target.
		if wind < 1.0:
			var ring := 26.0 * (1.0 - wind) + 8.0
			enemy.draw_ring(to, ring, ring * 0.5, Color(0.6, 0.85, 1.0, 0.4 + 0.5 * wind), 3.0)
		else:
			var w := 9.0 + 3.0 * sin(ms * 25.0)
			enemy.draw_line(from, to, Color(0.35, 0.6, 0.95, 0.5), w * 1.8)
			enemy.draw_line(from, to, Color(0.75, 0.9, 1.0, 0.9), w * 0.7)
			enemy.draw_circle(to, 10.0 + 3.0 * sin(ms * 20.0), Color(0.85, 0.95, 1.0, 0.6))
	if fx.has(Enemy.FX_ARMS):
		for tip in fx[Enemy.FX_ARMS]:
			_tentacle(Iso.to_world(Vector2(tip)) - enemy.position, ms)


## A tentacle from the body to `to` (local), curling a little.
func _tentacle(to: Vector2, ms: float) -> void:
	var from := Vector2(0, -12)
	var pts := PackedVector2Array()
	var side := (to - from).orthogonal().normalized()
	for i in 13:
		var k := i / 12.0
		var wave := sin(k * PI * 2.0 + ms * 4.0) * 7.0 * sin(k * PI)
		pts.append(from.lerp(to, k) + side * wave)
	for i in pts.size() - 1:
		var k := i / 12.0
		enemy.draw_line(pts[i], pts[i + 1], Color("15110d"), 11.0 * (1.0 - k * 0.7) + 2.0)
	for i in pts.size() - 1:
		var k := i / 12.0
		enemy.draw_line(pts[i], pts[i + 1], Color("8a3a5a"), 11.0 * (1.0 - k * 0.7))
	for i in range(2, 12, 2):
		enemy.draw_circle(pts[i] - side * 2.0, 1.8 * (1.0 - i / 14.0) + 0.6, Color("e0b8c8"))
