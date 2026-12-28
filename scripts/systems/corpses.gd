class_name Corpses
extends Node
## Registry of enemy corpses. Killing an enemy pays `gold_on_kill` at once and
## leaves a corpse; gatherers bring corpses home for `gold_on_collect` and
## `food_on_collect`. Corpses rot after CORPSE_LIFETIME, and all corpses of
## wave N disappear when wave N + 1 is finished.

signal changed

const CORPSE_SCRIPT := preload("res://scripts/units/corpse.gd")

var game: Game
var corpses: Array[Corpse] = []
## False while the tutorial runs: corpses lie until a gatherer comes.
var rot := true:
	set(on):
		rot = on
		# Each stops again by itself if it has nothing to do.
		for c in corpses:
			c.set_process(true)


func setup(p_game: Game) -> void:
	game = p_game
	game.waves.wave_finished.connect(func(n: int) -> void:
		clear_wave(n - 1)
		clear_salvage(n))


func spawn(kind: StringName, wave: int, at: Vector2) -> Corpse:
	var c: Corpse = CORPSE_SCRIPT.new()
	c.setup(game, kind, wave, at)
	c.uid = game.next_id("corpse")
	c.nid = game.register(c)
	game.log_all(EventLog.Level.DEBUG, "%s left behind (%s)" % [c.label(), kind])
	game.world.decals.add_child(c)  # flat on the ground, under walking units
	corpses.append(c)
	changed.emit()
	return c


func remove(c: Corpse) -> void:
	if not corpses.has(c):
		return
	corpses.erase(c)
	c.queue_free()
	changed.emit()


func clear_wave(wave: int) -> void:
	var n := 0
	for c in corpses.duplicate():
		if c.wave <= wave and not c.fallen:
			remove(c)
			n += 1
	if n > 0:
		game.log_all(EventLog.Level.DEBUG, "%d corpse%s of wave %d and older cleared away" % [n, "" if n == 1 else "s", wave])


## Salvage (TradeCaravan.drop_salvage) lies until the wave after the one it
## was dropped in (or after) is over: wave `n` just ended.
func clear_salvage(n: int) -> void:
	if game.is_client:
		return
	for o in game.world.map_objects.duplicate():
		var t := o as Treasure
		if t != null and t.reward().has("salvage") and int(t.reward()["salvage"].get("wave", 0)) < n and t.claimed_by == null:
			game.log_for(game.entity(int(t.reward()["salvage"].get("market", 0))), EventLog.Level.INFO, "Salvage of %s was left too long and is gone" % TradeCaravan.salvage_text(t.reward()["salvage"]))
			t.mark_looted()


## Whether a gatherer may go for `c` (is_safe_at).
func is_safe(c: Corpse) -> bool:
	return is_safe_at(c.grid_pos)


## Safe = no living enemy within CORPSE_SAFE_RADIUS of `at`. To test many
## places at once, take `enemies` (enemy_positions) once and pass it each time.
func is_safe_at(at: Vector2, enemies: PackedVector2Array = enemy_positions()) -> bool:
	for p in enemies:
		if p.distance_to(at) < Config.CORPSE_SAFE_RADIUS:
			return false
	return true


## Where the living enemies are now.
func enemy_positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var g := node as Enemy
		if not g.dead:
			out.append(g.grid_pos)
	return out


## Corpses a gatherer may go for: nobody's, safe, and not sinking in deep water.
## The living enemies' positions are gathered once for all corpses, and the
## cheap tests come before the distance test.
func available() -> Array[Corpse]:
	var unclaimed := corpses.filter(func(c: Corpse) -> bool: return c.claimed_by == null and not c.sinking)
	if unclaimed.is_empty():
		return unclaimed
	var enemies := enemy_positions()
	return unclaimed.filter(func(c: Corpse) -> bool: return is_safe_at(c.grid_pos, enemies))


## One of a battlefield's fallen at `at` (Corpse.make_fallen): it lies until
## it is buried or raised.
func spawn_fallen(at: Vector2) -> Corpse:
	var c := spawn(EnemyData.SKELETON, 0, at)
	c.make_fallen()
	return c


## The fallen still lying on the field.
func fallen() -> Array[Corpse]:
	return corpses.filter(func(c: Corpse) -> bool: return c.fallen)


func count() -> int:
	return corpses.size()
