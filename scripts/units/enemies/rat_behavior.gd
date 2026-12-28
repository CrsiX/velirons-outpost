class_name RatBehavior
extends EnemyBehavior
## Rats (data/enemies/rat.tres): they don't burn huts, they go for farms.
## "Farm" here is any Larder: a farm, the merchant's stall or the
## marketplace, whose stock (`stored`) they eat.
##   ROAD     - walking the road like any enemy, looking out for a farm within
##              `farm_search`, and for villagers or units within `bite_range`;
##   TO_FARM  - off the road to the farm (walking where villagers can walk);
##   ON_FARM  - wandering about the field, nibbling: the farm grows nothing
##              and each rat eats `farm_eat` of its stored food per second;
##              after `vanish_after` s without being attacked the rat is gone;
##              once the farm is empty and grew nothing for `give_up_after` s,
##              each rat may give it up for good (`give_up_chance` every
##              `give_up_check` s) and walk on to the next farm or the gate;
##   CHASE    - biting a villager or unit within `bite_range` (very little
##              damage); when it's gone or away, back to the farm or the road.
## Leftover rats all vanish once the wave says so (Waves.leftovers_leave). A rat
## that gets through a gate eats some of the village's food (Game).

enum State { ROAD, TO_FARM, ON_FARM, CHASE }

## Where it looks for someone to bite.
const VICTIM_GROUPS: Array[StringName] = [Groups.VILLAGERS, Groups.MELEE_DEFENDERS]

var state := State.ROAD
var me: Enemy = null
var farm: Larder = null
var foe: Node = null
var _scan := 0.0
var _bite := Cooldown.new()
var _idle := 0.0
var _nibble := 0.0
var _repath := 0.0
var _give_up := 0.0
## Farms this rat gave up on (empty and barren): it never goes back. Keyed by
## instance id (a farm may be torn down meanwhile); `ignore` prunes the freed.
var ignored: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func tick(enemy: Enemy, delta: float) -> bool:
	me = enemy
	if enemy.game.waves.leftovers_leave:
		note(enemy, "%s leaves with the wave's leftovers" % enemy.label())
		_leave_farm()
		enemy.vanish()
		return true
	_bite.tick(delta)
	_scan -= delta
	if _scan <= 0.0:
		_scan = _rat(enemy).think_every
		_think(enemy)
	match state:
		State.CHASE:
			return _chase(enemy, delta)
		State.TO_FARM:
			if not _farm_ok():
				_to_road(enemy, "its farm is gone")
				return false
			if enemy.walk_own(delta):
				state = State.ON_FARM
				farm.add_rat(enemy)
				enemy.game.log_for(farm, EventLog.Level.DEBUG, "%s gets to %s and eats" % [enemy.label(), farm.label()])
				_idle = 0.0
				_nibble = _rng.randf_range(0.6, 1.6)
			return true
		State.ON_FARM:
			return _on_farm(enemy, delta)
	return false


## Something to bite first; otherwise, on the road, a farm to go for.
func _think(enemy: Enemy) -> void:
	if state == State.CHASE:
		return
	var victim := _nearest_victim(enemy, _rat(enemy).bite_range)
	if victim:
		if state == State.ON_FARM and is_instance_valid(farm):
			farm.remove_rat(enemy)  # (off the field while it bites; it comes back)
		foe = victim
		state = State.CHASE
		_repath = 0.0
		enemy.game.log_for(victim, EventLog.Level.DEBUG, "%s goes for %s" % [enemy.label(), enemy.game.who(victim)])
		return
	if state == State.ROAD:
		var f := _nearest_farm(enemy, _rat(enemy).farm_search, ignored)
		if f:
			_go_farm(enemy, f)


func _on_farm(enemy: Enemy, delta: float) -> bool:
	if not _farm_ok():
		_to_road(enemy, "its farm is gone")
		return false
	_idle += delta
	if _idle >= _rat(enemy).vanish_after:
		enemy.game.log_for(farm, EventLog.Level.DEBUG, "%s had its fill and is gone" % enemy.label())
		_leave_farm()
		enemy.vanish()
		return true
	var eaten := minf(farm.stored, _rat(enemy).farm_eat * delta)
	farm.stored -= eaten
	enemy.game.stats.count(farm.village, Stats.RAT_FOOD_FARM, eaten)
	_give_up -= delta
	if _give_up <= 0.0:
		_give_up = _rat(enemy).give_up_check
		if farm.barren(_rat(enemy).give_up_after) and _rng.randf() < _rat(enemy).give_up_chance:
			var msg := "%s finds nothing left on %s and moves on" % [enemy.label(), farm.label()]
			enemy.game.log_for(farm, EventLog.Level.DEBUG, msg)
			ignore(farm)
			_to_road(enemy, "nothing left to eat")
			return false
	if _nibble > 0.0:
		# Eating the crops: a quick bob and a wiggle of the head.
		_nibble -= delta
		enemy.sprite.position.y = -absf(sin(Time.get_ticks_msec() / 70.0)) * 2.0
		enemy.sprite.rotation = sin(Time.get_ticks_msec() / 45.0) * 0.12
		if _nibble <= 0.0:
			enemy.sprite.position.y = 0.0
			enemy.sprite.rotation = 0.0
			var tiles := farm.tiles()
			var spot := Vector2(tiles[_rng.randi() % tiles.size()])
			var to := spot + Vector2(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.4, 0.4))
			enemy.follow(PackedVector2Array([enemy.grid_pos, to]))
		return true
	if enemy.walk_own(delta):
		_nibble = _rng.randf_range(0.8, 2.0)
	return true


func _chase(enemy: Enemy, delta: float) -> bool:
	var reach := _rat(enemy).bite_range
	var lost: bool = (
			not is_instance_valid(foe) or foe.dead or _unseen(enemy, foe)
			or foe.grid_pos.distance_to(enemy.grid_pos) > reach * 1.6
	)
	if lost:
		note(enemy, "%s lets %s be" % [enemy.label(), enemy.game.who(foe)])
		foe = null
		if _farm_ok() and not ignores(farm):
			_go_farm(enemy, farm)
			return true
		var f := _nearest_farm(enemy, _rat(enemy).farm_search, ignored)
		if f:
			_go_farm(enemy, f)
			return true
		_to_road(enemy, "no farm near")
		return false
	var d: float = foe.grid_pos.distance_to(enemy.grid_pos)
	if d <= Config.SUMMON_ATTACK_RANGE:
		enemy.face(foe.grid_pos)
		if _bite.is_ready():
			_bite.restart(enemy.data().attack_cooldown)
			enemy.swing(foe.grid_pos)
			enemy.blow(foe, enemy.hit_damage())
		return true
	_repath -= delta
	if _repath <= 0.0:
		_repath = _rat(enemy).repath
		var p := enemy.game.world.pathing.find_path(enemy.current_tile(), Vector2i(foe.grid_pos.round()))
		if p.is_empty():
			p = PackedVector2Array([enemy.grid_pos, foe.grid_pos])
		p[0] = enemy.grid_pos
		enemy.follow(p)
	enemy.walk_own(delta)
	return true


## Gives up on `f` for good (and forgets the farms freed meanwhile).
func ignore(f: Larder) -> void:
	for id: int in ignored.keys():
		if not is_instance_id_valid(id):
			ignored.erase(id)
	ignored[f.get_instance_id()] = true


func ignores(f: Larder) -> bool:
	return ignored.has(f.get_instance_id())


func on_damaged(_enemy: Enemy, _source: Node) -> void:
	_idle = 0.0  # (someone is after it: it stays)


## Villagers outside and units (the hero, soldiers, elementals) within `r`.
static func _nearest_victim(enemy: Enemy, r: float) -> Node:
	var best: Node = null
	var best_d := r
	for group in VICTIM_GROUPS:
		for node in enemy.get_tree().get_nodes_in_group(group):
			if node.dead or _unseen(enemy, node):
				continue
			var d: float = node.grid_pos.distance_to(enemy.grid_pos)
			if d <= best_d:
				best_d = d
				best = node
	return best


static func _nearest_farm(enemy: Enemy, r: float, skip: Dictionary = {}) -> Larder:
	var best: Larder = null
	var best_d := r
	for b in enemy.game.world.buildings:
		if b is Larder and b.working() and not skip.has(b.get_instance_id()):
			var d := Vector2(b.tile).distance_to(enemy.grid_pos)
			if d <= best_d:
				best_d = d
				best = b
	return best


func _farm_ok() -> bool:
	return is_instance_valid(farm) and farm.working() and farm.is_inside_tree()


func _go_farm(enemy: Enemy, f: Larder) -> void:
	var tiles := f.tiles()
	var to := tiles[_rng.randi() % tiles.size()]
	var p := enemy.game.world.pathing.find_path(enemy.current_tile(), to)
	if p.is_empty():
		return
	p[0] = enemy.grid_pos
	if farm != f:
		_leave_farm()
	farm = f
	enemy.follow(p)
	state = State.TO_FARM
	enemy.game.log_for(f, EventLog.Level.DEBUG, "%s runs for %s" % [enemy.label(), f.label()])


func _leave_farm() -> void:
	if is_instance_valid(farm) and me:
		farm.remove_rat(me)
	farm = null


## Back to the road and on towards its village's gates (`why`: for the log).
func _to_road(enemy: Enemy, why := "") -> void:
	_leave_farm()
	if state != State.ROAD and why != "":
		note(enemy, "%s goes back to the road (%s)" % [enemy.label(), why])
	state = State.ROAD
	enemy.sprite.position.y = 0.0
	enemy.sprite.rotation = 0.0
	var pathing := enemy.game.world.pathing
	var road := pathing.nearest_road(enemy.current_tile())
	var v := enemy.target_village
	var own_field: bool = (
			v and enemy.game.villages.size() > 1
			and pathing.enemy_distance(road, v.id) < Pathing.UNREACHABLE
	)
	var field := v.id if own_field else -1
	var route := pathing.enemy_route(road, _rng, field)
	var pts := pathing.find_path(enemy.current_tile(), road)
	if pts.is_empty():
		pts = PackedVector2Array([enemy.grid_pos])
	pts[0] = enemy.grid_pos
	for t in route.slice(1):
		pts.append(Vector2(t))
	enemy.follow(pts)


## Its kind's data.
static func _rat(e: Enemy) -> RatData:
	return e.data() as RatData
