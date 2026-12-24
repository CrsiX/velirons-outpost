class_name CampBehavior
extends EnemyBehavior
## A camp monster (docs/world-design.md §9.3): never walks a road. It stays
## by its camp, attacks any defender (the hero, soldiers, elementals) that
## comes within CAMP_AGGRO of the camp, never follows it farther than
## CAMP_LEASH, and walks back to its spot when nobody is left. It walks a
## found way (round water, buildings and walls; a flyer over what it can fly
## over), found again every CAMP_REPLAN seconds and when its goal's tile changes.

var camp: Node
var home := Vector2.ZERO
var _attack_timer := 0.0
var _scan_timer := 0.0
var _foe: Node = null
## The tile its way was found to, and the time until it finds it again.
var _goal := Vector2i(-1, -1)
var _plan := 0.0


func setup(p_camp: Node, p_home: Vector2) -> void:
	camp = p_camp
	home = p_home


func wild() -> bool:
	return true


## Always holds the enemy (it has no road to walk); moves it by hand.
func tick(enemy: Enemy, delta: float) -> bool:
	_attack_timer -= delta
	_scan_timer -= delta
	var centre := Vector2(camp.tile) if is_instance_valid(camp) else home
	if _scan_timer <= 0.0:
		_scan_timer = Config.CAMP_SCAN
		var before := _foe.get_instance_id() if is_instance_valid(_foe) else 0
		_foe = null
		var best := INF
		for node in _ours_in(enemy.get_tree()):
			if node.dead or _unseen(enemy, node) or node.grid_pos.distance_to(centre) > Config.CAMP_AGGRO:
				continue
			var d: float = node.grid_pos.distance_to(enemy.grid_pos)
			if d < best:
				best = d
				_foe = node
		var now := _foe.get_instance_id() if _foe != null else 0
		if now != before:
			if _foe != null:
				note(enemy, "%s at its camp goes for %s" % [enemy.label(), enemy.game.who(_foe)])
			elif before != 0:
				note(enemy, "%s has no one near its camp and goes back to the fire" % enemy.label())
	if is_instance_valid(_foe) and not _foe.dead:
		enemy.face(_foe.grid_pos)
		if not _in_reach(enemy, _foe):
			_walk_to(enemy, delta, 1.0, _foe.grid_pos, centre, Config.CAMP_LEASH)
		elif _attack_timer <= 0.0:
			_attack_timer = enemy.data().attack_cooldown / enemy.haste()
			var dmg := enemy.hit_damage() if enemy.data().damage > 0.0 else 0.0
			if dmg <= 0.0:  # (a witch at a camp hits with her spell)
				dmg = enemy.spell_damage()
			enemy.swing(_foe.grid_pos)
			cleave(enemy, _foe)
			enemy.blow(_foe, dmg)
		return true
	# Nobody around: back to its spot by the fire.
	if enemy.grid_pos.distance_to(home) > 0.05:
		_walk_to(enemy, delta, Config.CAMP_RETURN_PACE, home, centre, INF)
	return true


## Close enough to strike `foe`: within SUMMON_ATTACK_RANGE, or (on the
## ground) on a tile next to the foe's when that tile is one it can't stand on
## (deep water, forest: the hero in feather boots), where its way ends.
func _in_reach(enemy: Enemy, foe: Node) -> bool:
	if foe.grid_pos.distance_to(enemy.grid_pos) <= Config.SUMMON_ATTACK_RANGE:
		return true
	var at := Vector2i((foe.grid_pos as Vector2).round())
	if enemy.flies() or enemy.game.world.pathing.is_walkable(at):
		return false
	var off := enemy.current_tile() - at
	return maxi(absi(off.x), absi(off.y)) <= 1


## Walks its way towards `to` at `pace` of its speed (the way found again when
## due), up to `leash` from `centre`: where the way would take it farther, or
## there is none, it holds (Enemy._process stops its walk then). One already
## beyond the leash (pushed, or loaded there) may still step back towards it.
func _walk_to(enemy: Enemy, delta: float, pace: float, to: Vector2, centre: Vector2, leash: float) -> void:
	var pathing := enemy.game.world.pathing
	var flies := enemy.flies()
	var at := Vector2i(to.round())
	var goal := at if flies else pathing.stand_near(at, enemy.grid_pos)
	_plan -= delta
	if goal != _goal or _plan <= 0.0:
		_plan = Config.CAMP_REPLAN
		_goal = goal
		var p := PackedVector2Array()
		if goal.x >= 0:
			p = pathing.sky_path(enemy.current_tile(), goal) if flies else pathing.find_path(enemy.current_tile(), goal)
		if p.is_empty():
			enemy.follow(PackedVector2Array())
			return
		p[0] = enemy.grid_pos
		if goal == at:
			p[p.size() - 1] = to  # (the last bit to the spot itself, not its tile's middle)
		enemy.follow(p)
	if enemy.path_index >= enemy.path.size():
		return
	var before := enemy.grid_pos
	var before_index := enemy.path_index
	enemy.walk_own(delta * pace)
	var now := enemy.grid_pos.distance_to(centre)
	if now > leash and now > before.distance_to(centre):
		enemy.set_grid_pos(before)
		enemy.path_index = before_index
		enemy.self_moved = false
