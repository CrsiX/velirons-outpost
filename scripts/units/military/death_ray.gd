class_name DeathRay
extends Node2D
## A Death Priest's ray (docs/acolyte-design.md §8): a steady, burning beam of
## dark red in black from his staff to the enemy he is on, thicker and brighter
## with every step, and small red bubbles to the unholy it feeds. Only a look: the
## damage is DeathRayBehavior's. The host's behavior owns its ray; a co-op
## client keeps one per post from the host's news (show_net). A player sees it
## while their village watches both its ends, host or not.

const BLACK := Color(0.05, 0.01, 0.02, 0.92)
const DARK_RED := Color(0.42, 0.03, 0.05)
const CORE := Color(0.68, 0.07, 0.06)
## The beam's width in pixels at the first and at the top step.
const WIDTH := Vector2(5.0, 15.0)
const EMBERS := 7
## Bubbles on their way to each of the unholy it feeds, and the share of the way they go in a second.
const BUBBLES := 5
const BUBBLE_SPEED := 0.7
## The staff's stone, from the muzzle position, for a figure facing right (art unit_death_priest).
const STAFF_TIP := Vector2(11.0, -27.0)

const _META := &"death_ray"

## How far up its steps it is (0 .. 1).
var strength := 0.0

var _post: Node2D = null
var _target: Enemy = null
# The unholy it feeds; any of them may be freed meanwhile.
var _fed: Array = []
var _t := 0.0
var _game: Game = null
# A co-op client's ray only: whom it is on and feeds, by nid. The client may
# learn of them later than of the ray, or lose sight of them and get them anew.
var _from_host := false
var _target_nid := 0
var _fed_ids: Array[int] = []


## Co-op client: the ray of `unit` on `post` as the host says (DeathRayBehavior.net_state).
static func show_net(game: Game, post: Node2D, unit: MilitaryUnit, state: Array) -> void:
	var held: Variant = post.get_meta(_META) if post.has_meta(_META) else null
	var ray: DeathRay = held if is_instance_valid(held) else null
	if state.is_empty():
		if ray != null:
			ray.queue_free()
		if post.has_meta(_META):
			post.remove_meta(_META)
		return
	if ray == null:
		ray = DeathRay.new()
		game.world.effects.add_child(ray)
		post.set_meta(_META, ray)
	ray._post = post
	ray._game = game
	ray._from_host = true
	ray._target_nid = int(state[0])
	ray.strength = float(state[1])
	ray._fed_ids.assign(state[2])
	ray._find_net()
	ray.update_visibility()
	var behavior := unit.behavior as DeathRayBehavior if unit != null else null
	if behavior != null:
		behavior.ray = ray


## `post`: a Tower or a Soldier (see MilitaryBehavior).
func setup(game: Game, post: Node2D, target: Enemy) -> void:
	_game = game
	_post = post
	_target = target
	update_visibility()


func show_step(p_strength: float, fed: Array[Enemy]) -> void:
	strength = p_strength
	_fed.assign(fed)


## The enemy it is on; null when gone, or unknown to this co-op client.
func target() -> Enemy:
	return _target if is_instance_valid(_target) else null


func fed_nids() -> Array:
	return _fed.filter(func(e: Variant) -> bool: return is_instance_valid(e)).map(func(e: Enemy) -> int: return e.nid)


## Those it feeds that the player sees it feed: not a faded ghost, whom the
## bubbles would give away.
func bubbles_to() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for held: Variant in _fed:
		if is_instance_valid(held) and (held as Enemy).visible and not (held as Enemy).is_faded():
			out.append(held)
	return out


func _process(delta: float) -> void:
	if not is_instance_valid(_post):
		queue_free()
		return
	if _from_host:
		_find_net()
	_t += delta
	update_visibility()
	queue_redraw()


## Shown only while the local player's village watches both its ends. Asked
## before its first frame too, or it would flash from an unwatched post.
func update_visibility() -> void:
	visible = is_instance_valid(_target) and _target.visible and _game.fog.is_watched(_post_tile())


func _post_tile() -> Vector2i:
	return (_post as Tower).tile if _post is Tower else (_post as Soldier).current_tile()


## Co-op client: the enemies behind the nids, as far as it knows them now.
func _find_net() -> void:
	_target = _game.entity(_target_nid) as Enemy
	_fed.clear()
	for nid in _fed_ids:
		var e := _game.entity(nid) as Enemy
		if e != null:
			_fed.append(e)
	# The host turns a soldier's figure with its state, but not a tower's unit.
	if _target != null and _post is Tower:
		(_post as Tower).face(_target.grid_pos)


func _draw() -> void:
	if not is_instance_valid(_post) or not is_instance_valid(_target):
		return
	var to := to_local(_target.hit_point())
	var side_x := -1.0 if _target.global_position.x < _post.global_position.x else 1.0
	var from := to_local(_post.call(&"muzzle_position")) + STAFF_TIP * Vector2(side_x, 1.0)
	var w := lerpf(WIDTH.x, WIDTH.y, strength)
	draw_line(from, to, Color(DARK_RED, 0.22), w * 2.2, true)
	draw_line(from, to, BLACK, w, true)
	draw_line(from, to, DARK_RED, w * 0.58, true)
	draw_line(from, to, CORE.darkened(0.45 * (1.0 - strength)), w * 0.2, true)
	# Where it starts and where it burns.
	draw_circle(from, w * 0.6, BLACK)
	draw_circle(from, w * 0.36, CORE)
	draw_circle(to, w * 1.5, Color(DARK_RED, 0.35))
	draw_circle(to, w * 0.8, BLACK)
	draw_circle(to, w * 0.5, CORE)
	for i in EMBERS:
		var k := fposmod(_t * 0.9 + float(i) / EMBERS, 1.0)
		var side := sin(i * 2.4 + _t * 2.0) * (4.0 + w * 0.7)
		draw_circle(to + Vector2(side, -k * (14.0 + w)), (1.0 - k) * (1.2 + w * 0.12), Color(CORE, 1.0 - k))
	for e in bubbles_to():
		_draw_bubbles(to, to_local(e.hit_point()))


## Small bubbles drifting straight from the target (`from`) to one it feeds (`to`).
func _draw_bubbles(from: Vector2, to: Vector2) -> void:
	for i in BUBBLES:
		var k := fposmod(_t * BUBBLE_SPEED + float(i) / BUBBLES, 1.0)
		# They swell as they leave and fade as they arrive.
		var size := minf(k * 6.0, 1.0) * (2.4 + 0.9 * sin(i * 2.4))
		var at := from.lerp(to, k)
		var alpha := minf((1.0 - k) * 5.0, 1.0)
		draw_circle(at, size + 1.2, Color(BLACK, 0.6 * alpha))
		draw_circle(at, size, Color(CORE, alpha))
