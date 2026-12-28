class_name GenContext
extends RefCounted
## Everything the map generator's stages share while one map is being made
## (docs/world-design.md §3): the map, the seeded random numbers, the noise
## fields and bookkeeping between stages. Only `rng` and noise seeded from
## `seed_value` are used, so a seed always gives the same map.

var m: LegacyMap
var rng := RandomNumberGenerator.new()
var seed_value := 0
var players := 1
var type_key := "temperate"
var type: MapTypeData
## 0..1 fields (height and moisture are rank-normalised, then shifted by the
## map type), and a -1..1 detail noise for ragged borders.
var height := PackedFloat32Array()
var moisture := PackedFloat32Array()
var detail := PackedFloat32Array()
## River tiles (water or lava) that roads may cross on a bridge.
var rivers: Dictionary = {}
## Sea tiles (coast maps).
var sea: Dictionary = {}
## Land tiles next to the sea (drawn as sand).
var beaches: Dictionary = {}
## Tiles painted as ash land around volcanoes.
var ash: Dictionary = {}
## Water near villages for the water monsters (GenWater.near_villages): per
## inlet or lagoon {"village": id, "tip": the water tile nearest the village}.
var aqua_sites: Array[Dictionary] = []
## Per tile: steps to the nearest tile of another slice (large with one slice).
var border_dist := PackedInt32Array()
## Why the map failed its checks (empty: fine).
var failures: Array[String] = []
## Softer shortfalls (slice fairness): retried less, the best try is kept.
var soft: Array[String] = []


## Per-slice amounts x this, and edge / width amounts x length_scale
## (Config.gen_area_scale: 1.0 at the usual size for the player count).
var area_scale := 1.0
var length_scale := 1.0


## `p_size` 0: the usual size for the player count (Config.map_size).
func _init(p_seed: int, p_players: int, p_type: String, p_size: int = 0) -> void:
	seed_value = p_seed
	rng.seed = p_seed
	players = clampi(p_players, 1, Config.MAX_PLAYERS)
	# One rule with Settings: "random" picks a type by the seed, an unknown type is the default.
	type_key = MapTypeData.resolve(p_type, p_seed)
	type = MapTypeData.find(StringName(type_key))
	var n := p_size if p_size > 0 else Config.map_size(players)
	area_scale = Config.gen_area_scale(n, players)
	length_scale = Config.gen_length_scale(n, players)
	m = LegacyMap.new(n)
	m.map_type = type_key


func i(t: Vector2i) -> int:
	return m.index(t)


func h(t: Vector2i) -> float:
	return height[m.index(t)]


func is_land(t: Vector2i) -> bool:
	if not m.in_bounds(t):
		return false
	var v := m.get_terrain(t)
	return (
			v != LegacyMap.Terrain.WATER and v != LegacyMap.Terrain.SHALLOW
			and v != LegacyMap.Terrain.LAVA and v != LegacyMap.Terrain.MOUNTAIN
	)


## Within Config.VOLCANO_CLEARANCE of a volcano's centre tile: kept free of
## villages and their water.
func near_crater(t: Vector2i) -> bool:
	for c in m.volcanoes:
		if Vector2(t).distance_to(Vector2(c)) <= Config.VOLCANO_CLEARANCE + 1.0:
			return true
	return false


## Within `r` of any slice's centre (where a village goes)?
func near_slice_centre(t: Vector2i, r: float) -> bool:
	for s in m.slices:
		if Vector2(t).distance_to(s["center"]) < r:
			return true
	return false


## Shuffles `arr` in place with the seeded RNG (Fisher-Yates, from the end
## down), so a seed always gives the same order.
func shuffle(arr: Array) -> void:
	for k in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp = arr[k]
		arr[k] = arr[j]
		arr[j] = tmp


## An art from a zone's mix (ZoneData.tree_mix, decor_mix) by weight, "" from an empty one.
func pick_art(mix: Array[ZoneArt]) -> String:
	var total := 0.0
	for a in mix:
		total += a.weight
	var r := rng.randf() * total
	for a in mix:
		r -= a.weight
		if r <= 0.0:
			return a.art
	return mix[0].art if not mix.is_empty() else ""


## Weighted pick from {name: weight}.
func pick(weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var r := rng.randf() * total
	for k in weights:
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return weights.keys()[0] if not weights.is_empty() else ""


## Integer in [range.x, range.y] times `scale`, rounded (at least 0).
func count_in(range_v: Vector2i, scale: float = 1.0) -> int:
	return maxi(0, roundi(rng.randf_range(range_v.x, range_v.y + 0.999) * scale - 0.499))


## Breadth-first steps (4 directions, or 8 with `diagonal`) from every tile to the nearest tile for
## which `is_source` is true, over the whole map. Returns large values where none.
func distance_to(is_source: Callable, diagonal: bool = false) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(m.size * m.size)
	dist.fill(1 << 20)
	var queue: Array[Vector2i] = []
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			if is_source.call(t):
				dist[m.index(t)] = 0
				queue.append(t)
	var head := 0
	var steps: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	if diagonal:
		steps.append_array([Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)])
	while head < queue.size():
		var t := queue[head]
		head += 1
		var d := dist[m.index(t)] + 1
		for s in steps:
			var n := t + s
			if m.in_bounds(n) and dist[m.index(n)] > d:
				dist[m.index(n)] = d
				queue.append(n)
	return dist


func fail(why: String) -> void:
	failures.append(why)


func warn(why: String) -> void:
	soft.append(why)
