class_name EnemyBehavior
extends RefCounted
## What an enemy does besides walking to a gate. One instance per enemy.


## A villager enemies can't get at (at home, in a mine, inside the walls).
## The hero is a Civilian too, but never counts as sheltered.
static func _sheltered(node) -> bool:
	return node is Civilian and not (node is Hero) and not (node as Civilian).is_exposed()


## Nothing `enemy` goes for or fights: a sheltered villager, or a trade
## caravan it doesn't notice (Camouflaged carts: TradeCaravan.noticed_by).
## Accidental harm (cleave, splash, blasts) checks `_sheltered` only.
static func _unseen(enemy: Enemy, node) -> bool:
	return _sheltered(node) or (node is TradeCaravan and not (node as TradeCaravan).noticed_by(enemy.kind))


## Everyone of ours an enemy may go for or hit: the melee defenders, then the
## villagers, each node once even if it is in both groups (a blow or a count
## must not take anyone twice).
static func _ours_in(tree: SceneTree) -> Array[Node]:
	var out: Array[Node] = tree.get_nodes_in_group(&"melee_defenders")
	for node in tree.get_nodes_in_group(&"villagers"):
		if not node.is_in_group(&"melee_defenders"):
			out.append(node)
	return out


## A debug line about what `enemy` does now (a change of its behavior's
## state), for its village's log (every village's without one). Not on a
## co-op client: the host logs it.
static func note(enemy: Enemy, text: String) -> void:
	if enemy.game.is_client:
		return
	if is_instance_valid(enemy.target_village):
		enemy.target_village.events.debug(text)
	else:
		enemy.game.log_all(EventLog.Level.DEBUG, text)


## Not part of any wave, and never goes for a village by road (camp guards,
## wrathwoods, a water monster with a post): the wave's checks, warning lights and the timeline skip it.
func wild() -> bool:
	return false


## A blow that cleaves (the court champion's: "cleave", "cleave_radius"):
## everyone else of ours within cleave_radius of `foe` takes cleave x its
## damage (soldiers, summons, the hero, villagers outside).
static func cleave(enemy: Enemy, foe: Node) -> void:
	var share := enemy.data().cleave
	if share <= 0.0 or not is_instance_valid(foe):
		return
	var r := enemy.data().cleave_radius
	var at: Vector2 = foe.grid_pos
	var tree := enemy.get_tree()
	for node in _ours_in(tree):
		if node == foe or node.dead or _sheltered(node) or (node.grid_pos as Vector2).distance_to(at) > r:
			continue
		enemy.blow(node, enemy.hit_damage() * share)


## Called every frame. Return true to hold the enemy in place this frame
## (e.g. while fighting or casting), false to let it keep walking.
func tick(_enemy: Enemy, _delta: float) -> bool:
	return false


## Breaking in (docs/siege-design.md §5.3): one blow at the barrier `b` in
## its way, `damage` x the kind's `siege`. Returns the seconds until the next
## (0: it can't hurt it, and waits).
func siege_attack(enemy: Enemy, b: Building) -> float:
	var dmg := enemy.hit_damage() * enemy.data().siege
	if dmg <= 0.0:
		return 0.0
	enemy.swing(Vector2(b.tile))
	b.take_damage(dmg, enemy, enemy.attack_category())
	return enemy.data().attack_cooldown / enemy.haste()


## Lurking outside walls it can't break (Enemy.lurker, Config.LURK_LEASH): where it
## wants to go next (grid position; Vector2.INF: anywhere, it roams). Only a
## goal within the leash counts (EnemySiege.in_lurk_range).
func lurk_goal(_enemy: Enemy) -> Vector2:
	return Vector2.INF


## Called when the enemy is hurt by `source` (a Tower, or a melee defender).
func on_damaged(_enemy: Enemy, _source: Node) -> void:
	pass


## Called when the enemy's walk ends (normally: at a gate). Return true when
## the behavior took care of it (a thief turns back with its loot); false and
## it has reached the gate.
func on_path_end(_enemy: Enemy) -> bool:
	return false


## Called right after the enemy lost HP, before it may die (a vampire saves
## itself as a bat here).
func on_hurt(_enemy: Enemy) -> void:
	pass


## Called when its mount is gone (Enemy.dismount): `slain`, or it got off.
## (A kind with a "rider" has its rider's behavior by then.)
func on_dismount(_enemy: Enemy, _slain: bool) -> void:
	pass


## Called once when the enemy dies or vanishes.
func on_death(_enemy: Enemy) -> void:
	pass


## Called every frame on every machine (a co-op client too), for looks only.
func animate(_enemy: Enemy, _delta: float) -> void:
	pass


## What this behavior draws over the enemy, called from `Enemy._draw` for a
## living enemy after the roots and rings (a necromancer's beam). A behavior that
## draws asks for its own redraw in `animate`.
func draw(_enemy: Enemy) -> void:
	pass


## Does the enemy stay on the map after it died, still drawn and seen like any
## enemy (a hatched egg's shell)? A co-op host goes on sending such a one.
func stays_when_dead() -> bool:
	return false


## Is the enemy out of sight and out of reach (a faded ghost)? Untargetable,
## harmless, no villager runs from it: ask Enemy.is_faded.
func is_hidden() -> bool:
	return false


## How much bigger its sprite is drawn than its kind's size, as a factor (a
## vulture grows with each meal). Enemy.apply_look_scale applies it.
func look_scale(_enemy: Enemy) -> float:
	return 1.0


## A fighter of any village near `enemy`: the hero, a soldier or an elemental
## within `r` tiles, or a manned tower that has it in range. Units that can't
## hurt it (a Healing Mage, a High Priest, a Death Priest against the unholy) don't count.
static func _fighter_near(enemy: Enemy, r: float) -> bool:
	for node in enemy.get_tree().get_nodes_in_group("melee_defenders"):
		if not node.dead and not (node is Soldier and not node.unit.can_hurt(enemy)) and node.grid_pos.distance_to(enemy.grid_pos) <= r:
			return true
	for b in enemy.game.world.towers():
		var t := b as Tower
		if t and t.garrison != null and t.garrison.state == MilitaryUnit.State.STATIONED and t.garrison.can_hurt(enemy) \
				and t.act_center().distance_to(enemy.grid_pos) <= t.range_tiles():
			return true
	return false
