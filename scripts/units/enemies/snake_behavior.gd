class_name SnakeBehavior
extends MeleeBehavior
## The snake (data/enemies/snake.tres; docs/enemies-design.md §10.14): bites
## like a melee kind, but its bite is a poison dose (Enemy.blow). It can't
## break anything, so at a village without a breach it lurks (Enemy.lurker):
## out of the towers' reach ("lurk_shy") it goes for the nearest of ours
## outside within hunt_radius tiles. Through a breach it mauls ("raid").


## Who it went for last time it looked (for the log: only changes are told).
var _quarry_id := 0


## Lurking: the nearest of ours outside within hunt_radius (a villager out
## of the walls, the hero, a soldier or an elemental) that it has a way to,
## else it roams. (One across woods or water it can't get to is let be: it
## would only lie there and stare.)
func lurk_goal(enemy: Enemy) -> Vector2:
	var r := _snake(enemy).hunt_radius
	var near: Array = []  # [distance, node], nearest first
	var tree := enemy.get_tree()
	for node in tree.get_nodes_in_group("melee_defenders") + tree.get_nodes_in_group("villagers"):
		if node.dead or _sheltered(node) or node is TradeCaravan:
			continue  # (a trade caravan is hit in reach, never hunted)
		var d: float = (node.grid_pos as Vector2).distance_to(enemy.grid_pos)
		if d <= r:
			near.append([d, node])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var here := enemy.current_tile()
	var best: Node = null
	for pair: Array in near:
		var t := Vector2i((pair[1].grid_pos as Vector2).round())
		if t == here or enemy.siege.lurk_way(enemy.target_village, here, t).size() >= 2:
			best = pair[1]
			break
	var id := best.get_instance_id() if best != null else 0
	if id != _quarry_id:
		_quarry_id = id
		if best != null:
			note(enemy, "%s, lurking, slithers after %s" % [enemy.label(), enemy.game.who(best)])
		else:
			note(enemy, "%s, lurking, finds no one to bite and roams" % enemy.label())
	return best.grid_pos if best != null else Vector2.INF


## Its kind's data.
static func _snake(e: Enemy) -> SnakeData:
	return e.data() as SnakeData
