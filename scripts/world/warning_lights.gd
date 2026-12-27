class_name WarningLights
extends Node2D
## Beginner help: during the first WARNING_LIGHT_WAVES waves on easy and normal,
## a soft red light marks where each hidden enemy will come out of the dark,
## i.e. where its road first enters land under surveillance. Drawn above the fog.
## Later, only for enemies from a lair that woke up this wave (a new road in).

const UPDATE_INTERVAL := 0.3
const MERGE_DISTANCE := 2.5  # lights closer than this (tiles) are merged

var game: Game
var _pool: Array[Sprite2D] = []
var _active := 0
var _timer := 0.0
var _t := 0.0
## Current light positions in grid space (for tests and debugging).
var spots: Array[Vector2] = []


func setup(p_game: Game) -> void:
	game = p_game


func enabled() -> bool:
	var w := game.waves
	return Settings.difficulty != Settings.Difficulty.HARD and w.wave >= 1 and w.in_progress() and (_early() or not game.world.awake_lairs().filter(func(l: MonsterLair) -> bool: return l.woke_at == w.wave).is_empty())


## The first waves: every hidden enemy gets a light.
func _early() -> bool:
	return game.waves.wave <= Config.WARNING_LIGHT_WAVES


func _process(delta: float) -> void:
	if game == null:
		return
	_t += delta
	_timer -= delta
	if game.is_client:
		pass  # the host sends the spots (show_net)
	elif _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		spots.clear()
		if enabled():
			spots = compute_spots()
		_show(spots)
	var pulse := 0.55 + 0.25 * sin(_t * 4.0)
	for i in _active:
		_pool[i].modulate.a = pulse


## For every enemy hidden from view, the point where its route crosses from
## unwatched into watched land (the edge of the fog). With `vid`: for that
## village, the enemies coming for it, as its fog shows them (co-op host).
func compute_spots(vid: int = -1) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var early := _early()
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or e.wild() or e.data().no_warning or e.habitat() == EnemyData.Habitat.WATER or not (early or e.from_lair):
			continue
		if vid < 0:
			if e.visible:
				continue
		elif (e.target_village and e.target_village.id != vid) or game.fog.is_watched_by(vid, e.current_tile()):
			continue
		var prev := e.grid_pos
		for i in range(e.path_index, e.path.size()):
			var p := e.path[i]
			if (game.fog.is_watched(Vector2i(p.round())) if vid < 0 else game.fog.is_watched_by(vid, Vector2i(p.round()))):
				var edge := (prev + p) / 2.0
				if not out.any(func(o: Vector2) -> bool: return o.distance_to(edge) < MERGE_DISTANCE):
					out.append(edge)
				break
			prev = p
	return out


## Co-op client: the spots the host worked out for us.
func show_net(points: Array) -> void:
	var pts: Array[Vector2] = []
	pts.assign(points)
	spots = pts
	_show(pts)


func _show(points: Array[Vector2]) -> void:
	while _pool.size() < points.size():
		var s := Art.sprite("warning_light")
		add_child(s)
		_pool.append(s)
	for i in _pool.size():
		_pool[i].visible = i < points.size()
		if i < points.size():
			_pool[i].position = Iso.to_world(points[i])
	_active = points.size()
