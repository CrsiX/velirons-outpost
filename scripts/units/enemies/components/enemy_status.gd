class_name EnemyStatus
extends Node
## What has been done to an enemy that wears off (docs/military-design.md): an
## ice mage's slow, a thornling's roots, the hero's net, and the immunity after
## a spatial mage threw it back. A component of Enemy, like BarrierPart of a
## building: Enemy.slow, root, net and push_back make one the first time they
## change something, and every machine makes one when fx has Enemy.FX_NET (a client
## shows the net but never runs its timers). Enemy.status is null on an enemy
## nothing has touched: check for null, or ask Enemy.is_slowed(), is_rooted(),
## is_netted() and can_be_pushed().
## It has no _process: Enemy._process calls tick at its place in the frame.

## The enemy it works on, given when it is made.
var enemy: Enemy
## Walking speed factor of the strongest slow still running (1: none).
var slow_factor := 1.0
## Every slow running on it, each its own (x) speed factor and (y) seconds
## left (docs/military-design.md §3c): it walks at the strongest; when that
## one wears off, at the next.
var slows: Array[Vector2] = []
## Rooted: seconds left, and when it may be rooted again (Game.clock).
var root_left := 0.0
var root_free_at := -1.0
## Seconds before a spatial mage can throw it back again (counts down below 0).
var push_immune := 0.0
## Seconds left under the hero's net: it neither moves nor attacks.
var net_left := 0.0
var _net_sprite: Sprite2D = null


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemyStatus"


func is_slowed() -> bool:
	return not slows.is_empty()


func is_rooted() -> bool:
	return root_left > 0.0


func is_netted() -> bool:
	return net_left > 0.0


## Ice: walks at `factor` of its speed for `seconds` (the strongest slow
## running counts). Nothing changes if a slow as strong or stronger outlasts
## it; else it replaces every slow as weak or weaker that would run out
## before it.
func slow(factor: float, seconds: float) -> void:
	for s in slows:
		if s.x <= factor and s.y >= seconds:
			return
	if slows.is_empty():
		# Whatever it walks at now.
		enemy.base_speed = enemy.speed
	for i in range(slows.size() - 1, -1, -1):
		if slows[i].x >= factor and slows[i].y <= seconds:
			slows.remove_at(i)
	slows.append(Vector2(factor, seconds))
	_walk_slowed()
	enemy.sprite.self_modulate = Color(0.65, 0.85, 1.0)


## The frost is off: no slow left (the whole list), full speed and its tint
## gone. Wearing off ends it so, and so does a vampire turning into a bat or
## landing. Host only: a client never shows the frost.
func end_slow() -> void:
	slows.clear()
	slow_factor = 1.0
	enemy.speed = enemy.base_speed
	enemy.sprite.self_modulate = Color.WHITE


## Rooted for `seconds`, and not again until `immunity` seconds after it.
func root(seconds: float, immunity: float) -> void:
	root_left = seconds
	root_free_at = enemy.game.clock + seconds + immunity
	enemy.queue_redraw()


## Under the hero's net for `seconds`; Enemy.FX_NET shows it to everyone.
func net(seconds: float) -> void:
	net_left = seconds
	enemy.fx[Enemy.FX_NET] = true


## One frame of the timers, host only: the throw-back immunity, the roots, the
## slow, the net. Returns whether the net holds it (then the enemy waits).
func tick(delta: float) -> bool:
	push_immune -= delta
	if root_left > 0.0:
		root_left -= delta
		if root_left <= 0.0:
			# The roots let go.
			enemy.queue_redraw()
	if not slows.is_empty():
		var ran_out := false
		for i in range(slows.size() - 1, -1, -1):
			var left := slows[i].y - delta
			if left > 0.0:
				slows[i] = Vector2(slows[i].x, left)
			else:
				slows.remove_at(i)
				ran_out = true
		if slows.is_empty():
			end_slow()
		elif ran_out:
			# The strongest may be the one gone: the next one counts.
			_walk_slowed()
	if net_left > 0.0:
		net_left -= delta
		if net_left > 0.0:
			return true
		enemy.fx.erase(Enemy.FX_NET)
	return false


## The net over it while `on` (fx says so and it lives), on every machine.
func show_net(on: bool) -> void:
	if on and _net_sprite == null:
		_net_sprite = Art.sprite("net_pin")
		_net_sprite.name = "Net"
		enemy.add_child(_net_sprite)
	if _net_sprite != null:
		_net_sprite.visible = on


## Roots: green-brown tendrils curling up round its feet (called from Enemy._draw).
func draw_roots() -> void:
	for i in 5:
		var a := float(i) / 5.0 * TAU
		var base := Vector2(cos(a) * 9.0, sin(a) * 4.0)
		var tip := base * 0.4 + Vector2(0, -11.0 - 3.0 * float(i % 2))
		var mid := (base + tip) * 0.5 + Vector2(cos(a + 1.2) * 4.0, 0)
		enemy.draw_polyline(PackedVector2Array([base, mid, tip]), Color("15110d"), 3.2, true)
		var tint := Color("5a7a32") if i % 2 == 0 else Color("6a4a28")
		enemy.draw_polyline(PackedVector2Array([base, mid, tip]), tint, 1.8, true)


## Its speed under the strongest slow running.
func _walk_slowed() -> void:
	slow_factor = 1.0
	for s in slows:
		slow_factor = minf(slow_factor, s.x)
	enemy.speed = enemy.base_speed * slow_factor
