class_name EggBehavior
extends EnemyBehavior
## A spider mother's egg (data/enemies/spider_egg.tres, laid by
## Waves.lay_eggs): it never moves, and after hatch_time s it hatches into
## its hatch_into (Waves.hatch). For the last wobble_time s it wobbles; then
## its broken shell stays a while (hatch_out).

var age := 0.0
## Hatched: only its broken shell is left, out of everyone's reach.
var shell := false
var _phase := randf() * TAU


func tick(enemy: Enemy, delta: float) -> bool:
	age += delta
	if age >= _egg(enemy).hatch_time:
		enemy.game.waves.hatch(enemy)
	return true


func on_path_end(_enemy: Enemy) -> bool:
	return true


func stays_when_dead() -> bool:
	return shell


## An egg hatched (Waves.hatch): its broken shell stays shell_time s, out of
## everyone's reach, then fades (on a co-op client the host removes it).
func hatch_out(enemy: Enemy) -> void:
	if enemy.dead:
		return
	enemy.dead = true
	shell = true
	enemy.remove_from_group(Groups.ENEMIES)
	on_death(enemy)
	_show_shell(enemy)
	if enemy.game.is_client:
		return
	enemy.vanished.emit(enemy)
	var tw := enemy.create_tween()
	tw.tween_interval(_egg(enemy).shell_time)
	tw.tween_property(enemy, "modulate:a", 0.0, 0.6)
	tw.tween_callback(enemy.queue_free)


## Co-op client: the host's egg hatched.
func net_shell(enemy: Enemy) -> void:
	if not shell:
		enemy.dead = true
		_show_shell(enemy)


func _show_shell(enemy: Enemy) -> void:
	shell = true
	Art.apply(enemy.sprite, "unit_%s_shell" % enemy.data().art)
	enemy.sprite.rotation = 0.0
	enemy.sprite.scale = Vector2(0.5, 0.5)
	enemy.queue_redraw()


## Every frame, on every machine (a co-op client counts its own age): it
## wobbles faster and harder the nearer it is to hatching.
func animate(enemy: Enemy, delta: float) -> void:
	if enemy.game.is_client:
		age += delta
	var spec := _egg(enemy)
	var k := 1.0 - (spec.hatch_time - age) / maxf(spec.wobble_time, 0.01)
	if k <= 0.0:
		return
	k = minf(k, 1.0)
	var t := age * (12.0 + 10.0 * k) + _phase
	enemy.sprite.rotation = sin(t) * (0.06 + 0.22 * k)
	var q := sin(t * 1.7) * 0.07 * k
	enemy.sprite.scale = Vector2(0.5 * (1.0 + q), 0.5 * (1.0 - q))


## Its kind's data.
static func _egg(e: Enemy) -> EggData:
	return e.data() as EggData
