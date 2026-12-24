class_name EnemyMount
extends Node
## An enemy riding an animal (docs/enemies-design.md §10.12): the animal (an
## enemy kind: its corpse and resist), its HP, the charge and the halt. A
## component of Enemy, like BarrierPart of a building: Enemy.give_mount makes
## one and keeps it in Enemy.mount, null on foot (check for null, or ask
## Enemy.is_mounted()); Enemy.dismount frees it. While it lives every hit lands
## on the mount (Enemy.take_damage, hurt), none on the rider.
## It has no _process: Enemy._process calls charge_look and tick at their place
## in the frame.

## The enemy it carries, given when it is made.
var enemy: Enemy
## The animal it rides ("wolf", "horse": an enemy kind).
var animal := &""
var hp := 0.0
var max_hp := 0.0
## Ridden MOUNTED_CHARGE_DISTANCE tiles without a fight: its next blow is a
## charge (MountedBehavior).
var charge_ready := false
## Seconds a halberdier's blow still halts its mount.
var halt_left := 0.0
## Mounted, it rides into its village through an open breach (MountedBehavior
## sets it): it may break in like anyone on foot, but hits no barrier.
var ride_in := false
var _ridden := 0.0
var _ride_from := Vector2.ZERO
var _dust_in := 0.0


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemyMount"


## On `p_animal` with `p_max_hp` HP and no ground ridden yet (also when it
## already rode: charge, halt and ride_in go on as they were).
func reset(p_animal: StringName, p_max_hp: float) -> void:
	animal = p_animal
	max_hp = p_max_hp
	hp = max_hp
	_ridden = 0.0
	_ride_from = enemy.grid_pos


## A halberdier's blow: the mount stops for `seconds`.
func halt(seconds: float) -> void:
	halt_left = maxf(halt_left, seconds)


## Its charge is used up (a blow, or a halberdier broke it): it has to ride
## charge_distance tiles again.
func spend_charge() -> void:
	charge_ready = false
	_ridden = 0.0
	_ride_from = enemy.grid_pos


## Counts the ground it rides: far enough without a fight, it charges (never
## while a scenario's errand leads it: scenario 9's Lysa).
func tick(delta: float) -> void:
	if halt_left > 0.0:
		halt_left -= delta
	_ridden += enemy.grid_pos.distance_to(_ride_from)
	_ride_from = enemy.grid_pos
	if not charge_ready and enemy.errand == null and _ridden >= Config.MOUNTED_CHARGE_DISTANCE:
		charge_ready = true


## Charging (every machine, for looks): dust under the hooves (and leaning
## into it, see Enemy._animate).
func charge_look(delta: float) -> void:
	if not (charge_ready and enemy.moving):
		return
	_dust_in -= delta
	if _dust_in <= 0.0:
		_dust_in = 0.22
		var behind := Vector2(-10.0 if not enemy.sprite.flip_h else 10.0, 0.0)
		Combat.local_burst(enemy.game, "dust", enemy.position + behind, 0.35)


## A hit on the mount (the animal's "resist"; a commander's guard): none of it
## reaches the rider, also when it kills the mount (Enemy.dismount frees this).
func hurt(amount: float, source: Node, category: Damage.Category) -> void:
	amount *= EnemyData.find(animal).resist.factor(category)
	if category != Damage.Category.PURE:
		amount *= enemy.guard()
	hp -= amount
	enemy.hurt_at = enemy.game.clock
	enemy.queue_redraw()
	enemy.sprite.modulate = Color(1.0, 0.45, 0.45)
	enemy.create_tween().tween_property(enemy.sprite, "modulate", Color.WHITE, 0.15)
	if hp <= 0.0:
		enemy.dismount(source, true)
		return
	if source != null:
		enemy.behavior.on_damaged(enemy, source)
