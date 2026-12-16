class_name EnemyLegion
extends Node
## What the Dread Legion's leaders do to one of its soldiers (docs/enemies-design.md
## §10.16): a living banner-bearer's banner_radius hastes it, a commander's
## command_radius hastes it and shields it. A component of Enemy, like
## BarrierPart of a building: Enemy.setup makes one for a kind whose data says
## `legion`, and Enemy.legion is null on every other enemy (nobody leads it:
## Enemy.haste() and Enemy.guard() give 1.0). It also draws the rings round a
## banner-bearer and a commander, which go with the data (every kind with a
## banner_radius or a CommanderData is a `legion` kind), so a Legion camp guard
## shows them too, on a client as well.
## It has no _process: Enemy.haste and Enemy.guard ask it to look, at most
## every LOOK_EVERY, and Enemy._draw calls draw.

## How often it looks for its leaders (Game.clock seconds).
const LOOK_EVERY := 0.5

## The enemy it works on, given when it is made.
var enemy: Enemy
## How much faster its blows and shots come: 1 + the strongest banner's or
## commander's haste within reach, else 1.
var haste := 1.0
## The share of damage it takes: the strongest commander's command_guard
## within reach, else 1.
var guard := 1.0
var _looked_at := -INF


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemyLegion"


## Who leads it (banners, commanders): sets haste and guard, every LOOK_EVERY.
func look_for_leaders() -> void:
	if enemy.game.clock - _looked_at < LOOK_EVERY:
		return
	_looked_at = enemy.game.clock
	haste = 1.0
	guard = 1.0
	for e in enemy.get_tree().get_nodes_in_group("enemies"):
		var b := e as Enemy
		if b.dead or b.is_retreating():
			continue
		var sp := b.data()
		var d := b.grid_pos.distance_to(enemy.grid_pos)
		if sp.banner_haste > 0.0 and d <= sp.banner_radius:
			haste = maxf(haste, 1.0 + sp.banner_haste)
		var cd := sp as CommanderData
		if cd != null and d <= cd.command_radius:
			haste = maxf(haste, 1.0 + cd.command_haste)
			guard = minf(guard, cd.command_guard)


## Looks for its leaders afresh the next time haste or guard is asked for,
## not up to LOOK_EVERY later (the bots move leaders about).
func refresh() -> void:
	_looked_at = -INF


## The rings on the ground of a banner-bearer (as far as its banner reaches)
## and a commander (as far as its command reaches), from Enemy._draw.
func draw() -> void:
	if enemy.dead:
		return
	var d := enemy.data()
	if d.banner_radius > 0.0:
		# A banner-bearer: a faint pale ring on the ground, as far as its banner reaches.
		var r := d.banner_radius * Iso.HALF_W * 1.414
		enemy.draw_ring(Vector2.ZERO, r, r * 0.5, Color(0.86, 0.88, 0.95, 0.22), 2.0)
	if not enemy.is_retreating() and d is CommanderData:
		# A commander: a double ring, cold gold, as far as its command reaches.
		var r := (d as CommanderData).command_radius * Iso.HALF_W * 1.414
		enemy.draw_ring(Vector2.ZERO, r, r * 0.5, Color(0.92, 0.84, 0.6, 0.26), 2.0)
		enemy.draw_ring(Vector2.ZERO, r * 0.94, r * 0.47, Color(0.92, 0.84, 0.6, 0.14), 1.5)
