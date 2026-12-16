class_name EnemyDecay
extends Node
## The drain on an enemy a necromancer raised (docs/enemies-design.md §10.7):
## its HP runs out bit by bit until it crumbles to dust. A component of Enemy,
## like BarrierPart of a building: Enemy.make_raised adds it as a child and
## keeps it in Enemy.decay, null for everyone who doesn't drain (one undead
## from the start, and on a co-op client the raised too: there the host drains
## them). It has no _process: the enemy calls tick at its place in the frame.

## The enemy it drains, given when it is made.
var enemy: Enemy
## HP lost per second (0: none for now).
var rate := 0.0
## Dying or dead of the drain, not killed: no gold (ask Enemy.has_decayed).
var is_crumbling := false


func _init(p_enemy: Enemy) -> void:
	enemy = p_enemy
	name = "EnemyDecay"


## One frame's drain. It may kill the enemy: the caller checks `dead` after it.
func tick(delta: float) -> void:
	if rate <= 0.0:
		return
	enemy.hp -= rate * delta
	enemy.queue_redraw()
	if enemy.hp > 0.0:
		return
	# Set before the blow: Waves and Stats ask for it inside the killed signal.
	is_crumbling = true
	enemy.take_damage(1.0, null)
	# Not if a vampire saved itself as a bat.
	is_crumbling = enemy.dead
