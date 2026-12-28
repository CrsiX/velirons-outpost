class_name World
extends Node2D
## Owns the map data, navigation and all layers; spawns terrain objects and the
## starting village; keeps the tile -> building registry in sync with pathing.

## A tree fell (the tile is meadow now); the co-op host sends it to the clients.
signal tree_felled(t: Vector2i)
## A tree woke up as a wrathwood (gone from its tile without falling).
signal tree_woke(t: Vector2i)

const OBJECT_SCRIPTS := {
	"treasure": preload("res://scripts/world/objects/treasure.gd"),
	"camp": preload("res://scripts/world/objects/monster_camp.gd"),
	"unlock": preload("res://scripts/world/objects/unlock_site.gd"),
	"ruin": preload("res://scripts/world/objects/ruined_tower.gd"),
	"lair": preload("res://scripts/world/objects/monster_lair.gd"),
	"mine": preload("res://scripts/world/objects/mine.gd"),
}
## Map objects' ids: this + their index in MapData.objects (the same on every side).
const OBJECT_NID_BASE := 1 << 24
## Font size of a floating text, and what its icons are sized from. Fixed: the
## text lies in the world and scales with the camera, not with the UI.
const FLOAT_TEXT_SIZE := 20
## Width of a floating text with icons (centred in it).
const FLOAT_TEXT_W := 320.0

var game: Game
var map: MapData
## Special objects (docs/world-design.md §9), by index.
var map_objects: Array[MapObject] = []
var _objects_by_index: Dictionary = {}
## While the level is being set up, finding objects isn't announced.
var _quiet := true
var _mine_timer := 0.0
var pathing: Pathing
## Every building in the world. Never holds a freed one: remove_building is
## the only way a building leaves the world, and it takes it out of here first.
## Changed only by add_building and remove_building, which tell its village
## (Village.buildings keeps its share of this list).
var buildings: Array[Building] = []
## Instance ids of what is drawn see-through now (show_through).
var _see_through: Array[int] = []

## Tile -> Sprite2D: trees, peaks and structures (MapLooks.Sprite.Kind TREE,
## SCENERY; a landmark at its centre tile).
var _props: Dictionary = {}
## Tile -> Array of Sprite2D: what a building clears (decorations, low plants
## drawn as sprites: reeds, cacti; MapLooks.Sprite.Kind.SMALL).
var _decor: Dictionary = {}
## Water, lava and the layer over them (fords, bridges, foam); after Ground.
var water: WaterLayer
var lava: WaterLayer
var ground_top: GroundLayer
## Walking distance from each village centre (id -> field), rebuilt when the
## pathing's version moves on (every change of a tile's walkability bumps it,
## whatever made it: a building, a map object, a felled tree).
var _village_dist: Dictionary = {}
var _village_dist_version := -1
var _village_order: Dictionary = {}  # village id -> village_order
## Name labels floating over the villages (co-op), id -> Label.
var _village_labels: Dictionary = {}

@onready var ground: GroundLayer = $Ground
@onready var decals: Node2D = $Decals
@onready var fog: FogLayer = $Fog
@onready var warnings: WarningLights = $Warnings
@onready var objects: Node2D = $Objects
@onready var effects: Node2D = $Effects
@onready var overlay: WorldOverlay = $Overlay


func setup(p_game: Game, seed_value: int) -> void:
	game = p_game
	# Co-op clients use the map the host generated and sent (Net.map); the
	# title backdrop brings a baked one (Game.preset_map).
	if game.preset_map:
		map = game.preset_map
	elif game.is_client and Net.map:
		map = Net.map
	elif game.start_bar():
		# The start screen's bar follows the generator (docs/ui-design.md §2a);
		# no map after every try: the start gives up (Game.give_up_start).
		map = await MapGenerator.generate_async(seed_value, game.villages.size(), game.map_type, game.start_progress)
		if map == null:
			return
	else:
		map = MapGenerator.generate(seed_value, game.villages.size(), game.map_type).to_map()
	await game.build_step()
	pathing = Pathing.new(map)
	await game.build_step()
	await ground.setup(map, false, game)
	await game.build_step(true)  # (its first draw comes at the end of the frame)
	water = WaterLayer.new()
	water.name = "Water"
	lava = WaterLayer.new()
	lava.name = "Lava"
	ground_top = GroundLayer.new()
	ground_top.name = "GroundTop"
	for layer in [ground_top, lava, water]:
		add_child(layer)
		move_child(layer, ground.get_index() + 1)
	water.setup(map, false)
	lava.setup(map, true)
	await game.build_step(true)
	await ground_top.setup(map, true, game)
	await game.build_step(true)
	var rim := MapEdgeFade.new()
	rim.name = "EdgeFade"
	add_child(rim)
	move_child(rim, decals.get_index() + 1)  # (over the ground and decals, under the overlay and objects)
	rim.setup(map)
	fog.setup(map, game.villages.size())
	fog.units_explore = not game.is_client
	fog.revealed.connect(_on_revealed)
	fog.explored_changed.connect(_on_explored)
	warnings.setup(game)
	await game.build_step()
	await _spawn_props()
	if not game.is_client:  # (clients get every building from the host)
		_spawn_village()
	await game.build_step()
	_spawn_map_objects()
	await game.build_step()
	game.waves.wave_started.connect(_on_wave_started)
	# Each village knows its own surroundings, and every village's walls
	# (docs/multiplayer-design.md §6).
	for i in map.villages.size():
		var v: Dictionary = map.villages[i]
		if not map.is_abandoned(i):
			fog.reveal(Vector2(v["center"]), Config.START_REVEAL_RADIUS, i)
		# Everyone knows where the ruined villages are, too.
		for j in map.played:
			fog.explore_tiles(MapData.rect_tiles(v["rect"]), j)
	if map.played > 1:
		_spawn_village_labels()
	if game.disable_fog:
		fog.set_disabled(true)


## Every sprite standing on the map (MapLooks.sprites), hidden until explored.
func _spawn_props() -> void:
	for y in map.size:
		for x in map.size:
			for look in MapLooks.sprites(map, Vector2i(x, y)):
				var s := look.node()
				if Art.info(look.art).has("crater"):
					_add_smoke(s, look.art)
				s.visible = false
				objects.add_child(s)
				if look.kind == MapLooks.Sprite.Kind.SMALL:
					if not _decor.has(look.tile):
						_decor[look.tile] = []
					(_decor[look.tile] as Array).append(s)
				else:
					_props[look.tile] = s
				await game.build_step()


# --- special objects (docs/world-design.md §9) -------------------------------------------

func _spawn_map_objects() -> void:
	for i in map.objects.size():
		_add_map_object(i, map.objects[i])
	if not game.is_client and game.restoring.is_empty():  # (a loaded game brings its own guards)
		for o in map_objects:
			if o is MonsterCamp:
				(o as MonsterCamp).spawn_monsters()
		_schedule_lairs()
	(func() -> void: _quiet = false).call_deferred()


## Host: when each lair first wakes up. Per slice, in an order fixed by the
## map's seed: the first at LAIR_FROM_WAVE, each further one LAIR_EVERY later.
func _schedule_lairs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map.seed_value * 13 + 5
	var by_slice := {}
	for o in map_objects:
		if o is MonsterLair:
			var s := int(o.data.get("slice", 0))
			if not by_slice.has(s):
				by_slice[s] = []
			by_slice[s].append(o)
	for s in by_slice:
		var list: Array = by_slice[s]
		for i in range(list.size() - 1, 0, -1):  # (shuffled with the seeded rng)
			var j := rng.randi_range(0, i)
			var tmp = list[i]
			list[i] = list[j]
			list[j] = tmp
		for k in list.size():
			(list[k] as MonsterLair).wake_wave = Config.LAIR_FROM_WAVE + k * Config.LAIR_EVERY


## Host, at the start of wave `n`: lairs whose time has come wake up.
func wake_lairs(n: int) -> void:
	for o in map_objects:
		if o is MonsterLair:
			(o as MonsterLair).on_wave(n)


## The awake lairs in slice `s` (-1: all).
func awake_lairs(s: int = -1) -> Array[MonsterLair]:
	var out: Array[MonsterLair] = []
	for o in map_objects:
		if o is MonsterLair and (o as MonsterLair).awake and (s < 0 or int(o.data.get("slice", 0)) == s):
			out.append(o)
	return out


func _add_map_object(i: int, d: Dictionary) -> MapObject:
	var o: MapObject = OBJECT_SCRIPTS[d["kind"]].new()
	o.setup_object(game, i, d)
	o.nid = OBJECT_NID_BASE + i
	game.register_fixed(o, o.nid)
	objects.add_child(o)
	map_objects.append(o)
	_objects_by_index[i] = o
	for t in o.tiles():
		map.buildings[t] = o
		if o.is_solid():
			pathing.set_solid(t, true)
	if o.is_solid():
		_siege_tiles_changed(o.tiles())
	return o


func map_object(i: int) -> MapObject:
	return _objects_by_index.get(i)


## Co-op client: the sacks the host has, [[index, tile, holds an item], ...];
## others go.
func sync_net_sacks(list: Array) -> void:
	var keep := {}
	for e in list:
		keep[int(e[0])] = true
		if map_object(int(e[0])) == null:
			add_dropped_loot(e[1], {"equipment": ""} if (e as Array).size() > 2 and bool(e[2]) else {}, int(e[0]))
	for o in map_objects.duplicate():
		if o.data.get("sack", false) and not keep.has(o.index):
			remove_map_object(o)


func remove_map_object(o: MapObject) -> void:
	map_objects.erase(o)
	_objects_by_index.erase(o.index)
	for t in o.tiles():
		if map.buildings.get(t) == o:
			map.buildings.erase(t)
			pathing.set_solid(t, false)
	if o.is_solid():
		_siege_tiles_changed(o.tiles())
	game.unregister(o.nid)
	_unselect(o)
	o.queue_free()


## A downed looter's loot, where she fell: anyone can pick it up (the hero or
## a gatherer). The host makes it; co-op clients get it through the snapshots
## (add_net_sack).
func add_dropped_loot(t: Vector2i, reward: Dictionary, index: int = -1) -> Treasure:
	var d := {
		"id": map.next_map_id(), "kind": "treasure", "treasure": "chest", "sack": true, "art": "sack", "position": t,
		"size": 1, "slice": map.slice_of[map.index(t)], "tier": 1, "guard": -1, "reward": reward,
	}
	if index < 0:
		map.objects.append(d)
		index = map.objects.size() - 1
	var o := _add_map_object(index, d) as Treasure
	for v in game.villages:
		if fog.is_explored_by(v.id, t):
			o.on_found(v.id, true)
	o.update_visibility()
	return o


func _on_explored(vid: int, tiles: Array[Vector2i]) -> void:
	for t in tiles:
		var b = map.buildings.get(t)
		if b is MapObject:
			(b as MapObject).on_found(vid, _quiet)


## Unit-unlock sites awaken at their wave (every copy at once); each player
## hears about it: where it is if they found a copy, a rumour otherwise.
func _on_wave_started(n: int) -> void:
	for kind in UnlockSiteData.ids():
		var spec := UnlockSiteData.find(kind)
		var from := spec.wave
		if game.scenario and game.scenario.spec.sites.has(kind):
			from = int(game.scenario.spec.sites[kind])  # (< 0: only when the scenario says)
		if n < from or from < 0:
			continue
		var sites: Array = map_objects.filter(func(o: MapObject) -> bool: return o is UnlockSite and o.data["site"] == kind and not o.awake)
		if sites.is_empty():
			continue
		for s in sites:
			(s as UnlockSite).awaken()
		if game.is_client or game.is_unlocked(spec.unlocks):
			continue
		for v in game.villages:
			var known := map_objects.any(func(o: MapObject) -> bool: return o is UnlockSite and o.data["site"] == kind and o.is_found_by(v))
			v.events.info(spec.awake_text if known else spec.rumour)


## Everything unlocked: the unlock sites for that unit have nothing left to give.
func on_unlocked(key: StringName) -> void:
	for o in map_objects:
		if o is UnlockSite and o.unlocks() == key:
			(o as UnlockSite).mark_used()


func _process(delta: float) -> void:
	if game == null or game.is_client or game.is_unlocked("miner"):
		return
	_mine_timer -= delta
	if _mine_timer > 0.0:
		return
	_mine_timer = 0.5
	# The first to walk up to a mine unlocks the miner for everyone.
	var mines: Array = map_objects.filter(func(o: MapObject) -> bool: return o is Mine)
	for node in get_tree().get_nodes_in_group(Groups.OBSERVERS):
		if not (node is Unit) or node.get("dead") == true or (node is Civilian and node.at_home):
			continue
		for m in mines:
			if node.grid_pos.distance_to(Vector2((m as Mine).visit_tile())) <= Config.MINE_REACH:
				game.unlock("miner", game.village_of(node), node)
				return


## Smoke puffs rising from the crater of `volcano` (drawn with `art`, whose
## manifest entry says where its crater is), looping.
func _add_smoke(volcano: Sprite2D, art: String) -> void:
	var crater: float = Art.info(art)["crater"]
	for k in 2:
		var puff := Art.sprite("volcano_smoke")
		puff.position = Vector2(0, -crater * 2.0)  # (in the volcano's unscaled space)
		puff.scale = Vector2.ONE
		volcano.add_child(puff)
		var tw := puff.create_tween().set_loops()
		tw.tween_interval(k * 2.2)
		tw.tween_property(puff, "position:y", -crater * 2.0 - 90.0, 4.4).from(-crater * 2.0)
		tw.parallel().tween_property(puff, "modulate:a", 0.0, 4.4).from(0.9)


## Removes the decoration and the low plant drawn as a sprite on `t` (a
## building goes there); a low plant drawn as a tile (the meadow) stays.
func clear_decor(t: Vector2i) -> void:
	for s: Sprite2D in _decor.get(t, []):
		s.queue_free()
	_decor.erase(t)
	var k := map.index(t)
	map.decorations[k] = MapData.EMPTY
	map.decoration_variants[k] = 0
	var plant := map.plant_at(t)
	if plant and not plant.is_tree and not plant.drawn_as_tile:
		_clear_plant(k)


## The villages' buildings (MapData.villages' `buildings`). Villages of the
## map nobody plays: ownerless, every hut and the town hall a ruin for good.
func _spawn_village() -> void:
	for i in map.villages.size():
		var owner: Village = null if map.is_abandoned(i) else game.villages[i]
		for piece: Dictionary in map.villages[i].get("buildings", []):
			_spawn_piece(piece, owner)


## Building `piece` of a village's `buildings` (at its top-left `position`),
## for `owner` (null: a ruin).
func _spawn_piece(piece: Dictionary, owner: Village) -> void:
	var kind := StringName(str(piece["kind"]))
	var data := BuildingData.find(kind)
	var b := data.new_building()
	if b is StaticPiece:
		b.flip = piece["flip"]
	b.made_of = StringName(str(piece.get("material", "stone")))
	b.village = owner
	if owner == null:
		b.abandoned = true
		if b is Hut:
			(b as Hut).ruined = true
	b.setup(game, kind, MapData.anchor_of(piece["position"], data.size), true)
	if owner == null and b is TownHall:
		b.set_devastated(true)  # (a ruin too: no last stand runs for it)
	add_building(b)


## Trees and peaks show on explored tiles of the local village's fog.
func refresh_props() -> void:
	for o in map_objects:
		o.update_visibility()
	for t: Vector2i in _props:
		_props[t].visible = map.is_explored(t)
	for t: Vector2i in _decor:
		for s: Sprite2D in _decor[t]:
			s.visible = map.is_explored(t)


func _on_revealed(tiles: Array[Vector2i]) -> void:
	for t in tiles:
		var b = map.buildings.get(t)
		if b is MapObject:
			(b as MapObject).update_visibility()
		if _props.has(t):
			_props[t].visible = true
		for s: Sprite2D in _decor.get(t, []):
			s.visible = true


# --- building registry -------------------------------------------------------------

func add_building(b: Building) -> void:
	if b.uid == 0:
		b.uid = game.next_id(b.kind)
	if b.nid == 0:
		b.nid = game.register(b)
	if b.get_parent() == null:
		objects.add_child(b)
	buildings.append(b)
	if b.village != null:
		b.village.on_buildings_changed()
	for t in b.tiles():
		map.buildings[t] = b
		if _decor.has(t):
			clear_decor(t)
	refresh_building(b)


func remove_building(b: Building) -> void:
	game.unregister(b.nid)
	buildings.erase(b)
	if b.village != null:
		b.village.on_buildings_changed()
	for t in b.tiles():
		if map.buildings.get(t) == b:
			map.buildings.erase(t)
			pathing.set_solid(t, false)
	_siege_tiles_changed(b.tiles())
	_unselect(b)
	b.queue_free()


## A building or map object about to be freed stops being the selection.
func _unselect(b: Building) -> void:
	if game.selected == b:
		game.deselect()


## Re-syncs pathing after a building changes state (e.g. a tower is finished).
func refresh_building(b: Building) -> void:
	for t in b.tiles():
		pathing.set_solid(t, b.is_solid())
	_siege_tiles_changed(b.tiles())


## Something on `tiles` came, went or changed state: the villages' siege
## fields there are rebuilt at once (the walking distances follow the
## pathing's version by themselves, village_distance).
func _siege_tiles_changed(tiles: Array[Vector2i]) -> void:
	if game.siege:
		game.siege.tiles_changed(tiles)


func towers() -> Array[Building]:
	return buildings.filter(func(b: Building) -> bool: return b is Tower)


## Towers and every other building that can hold a military unit.
func military_posts() -> Array[Building]:
	return buildings.filter(func(b: Building) -> bool: return b is MilitaryPost)


## Walking distance from a village's centre to every tile (cached); the local
## player's village when none is given.
func village_distance(v: Village = null) -> PackedInt32Array:
	if v == null:
		v = game.player_village
	if _village_dist_version != pathing.version:
		_village_dist.clear()
		_village_order.clear()
		_village_dist_version = pathing.version
	if not _village_dist.has(v.id):
		var order := PackedInt32Array()
		_village_dist[v.id] = pathing.distance_field(v.center, order)
		_village_order[v.id] = order
	return _village_dist[v.id]


## The tiles a village's centre can walk to, nearest first (cached with
## village_distance).
func village_order(v: Village = null) -> PackedInt32Array:
	if v == null:
		v = game.player_village
	village_distance(v)
	return _village_order[v.id]


## Co-op: every village's name floats over its centre in its colour. The
## local player's own village doesn't need one.
func _spawn_village_labels() -> void:
	for v in game.villages:
		var l := Label.new()
		l.text = v.village_name
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 30)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 8)
		l.size = Vector2(400, 40)
		l.position = Iso.tile_to_world(map.villages[v.id]["center"]) + Vector2(-200, -150)
		l.z_index = 50
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		effects.add_child(l)
		_village_labels[v.id] = l
	refresh_village_labels()


## Label colours and visibility: hidden over the local village, grey while fallen.
func refresh_village_labels() -> void:
	for v in game.villages:
		var l: Label = _village_labels.get(v.id)
		if l == null:
			continue
		l.visible = not v.is_local()
		l.text = v.village_name + ("  (fallen)" if v.fallen else "")
		l.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6) if v.fallen else v.color)


## The stationed unit whose figure (on a tower, a barracks bench...) is under
## `world_pos`, or null. Its post is `unit.post`.
func pick_unit(world_pos: Vector2) -> MilitaryUnit:
	var best: MilitaryUnit = null
	var best_y := -INF
	for p in military_posts():
		var u: MilitaryUnit = p.unit_at(world_pos - p.position)
		if u != null and p.position.y > best_y:
			best = u
			best_y = p.position.y
	return best


## Everything selectable under `world_pos`, front to back (Config.PICK_*): the
## figures of stationed units (each just before its post), and the buildings
## and found map objects whose picture (an opaque pixel) or footprint is
## there. What is drawn see-through comes last.
func pick_all(world_pos: Vector2) -> Array:
	var on_tile := map.building_at(Iso.to_tile(world_pos))
	var hits: Array[Array] = []  # [depth, node]
	for b in buildings:
		if b == on_tile or b.covers(world_pos):
			hits.append([_pick_depth(b), b])
	for o in map_objects:
		if o.visible and (o == on_tile or Iso.to_tile(world_pos) in o.tiles() or o.covers(world_pos)):
			hits.append([_pick_depth(o), o])
	for p in military_posts():
		var u: MilitaryUnit = p.unit_at(world_pos - p.position)
		if u != null:
			hits.append([_pick_depth(p) + 0.5, u])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array = []  # (buildings, and units: RefCounted)
	for h in hits:
		if not out.has(h[1]):
			out.append(h[1])
	return out


## Drawing order (y-sorted), see-through things behind everything else.
func _pick_depth(b: Building) -> float:
	return b.position.y - (1.0e7 if b.see_through else 0.0)


## Front-most building or map object under `world_pos` (see pick_all), or null.
func pick_building(world_pos: Vector2) -> Building:
	for n in pick_all(world_pos):
		if n is Building:
			return n
	return null


## Front-most tower, barracks or training grounds under `world_pos`, else
## whatever pick_building finds there.
func pick_post(world_pos: Vector2) -> Building:
	var all := pick_all(world_pos)
	for n in all:
		if n is MilitaryPost:
			return n
	for n in all:
		if n is Building:
			return n
	return null


# --- see-through (Config.PICK_*) ------------------------------------------------------------

## Draws see-through every building or map object in front of `target` that
## hides enough of it (Config.PICK_*); with `target` null, nothing.
func show_through(target: Building) -> void:
	var fade: Array[int] = []
	if target != null and is_instance_valid(target):
		fade = _occluders(target)
	for id in _see_through:
		var b := instance_from_id(id) as Building
		if b != null and id not in fade:
			b.set_see_through(false)
	for id in fade:
		(instance_from_id(id) as Building).set_see_through(true)
	_see_through = fade


## What hides at least PICK_SEE_THROUGH_SHARE of `target`'s picture: its
## picture sampled on a grid, and for each building or found object drawn in
## front of it the share of those points it covers.
func _occluders(target: Building) -> Array[int]:
	var out: Array[int] = []
	var area := target.art_rect()
	if not area.has_area():
		return out
	var step: float = Config.PICK_SEE_THROUGH_STEP
	var points: Array[Vector2] = []
	var y := area.position.y + step / 2.0
	while y < area.end.y:
		var x := area.position.x + step / 2.0
		while x < area.end.x:
			if target.covers(Vector2(x, y)):
				points.append(Vector2(x, y))
			x += step
		y += step
	if points.is_empty():
		return out
	var cands: Array[Building] = buildings.duplicate()
	for o in map_objects:
		if o.visible:
			cands.append(o)
	var need := Config.PICK_SEE_THROUGH_SHARE * points.size()
	for c in cands:
		if c == target or c.position.y <= target.position.y or not c.art_rect().intersects(area):
			continue
		var n := 0
		for p in points:
			if c.covers(p):
				n += 1
		if n >= need:
			out.append(c.get_instance_id())
	return out


# --- trees (foresters) -----------------------------------------------------------

## Seconds a tree has already been chopped: tile -> float.
var _chopped: Dictionary = {}
## Tree reservations so two foresters don't work the same tree: tile -> the
## claimant's instance id, as it may be freed while its claim stands.
var _tree_claims: Dictionary[Vector2i, int] = {}


## A tree of any stage stands on `t` (MapData.has_tree).
func is_tree(t: Vector2i) -> bool:
	return map.has_tree(t)


## Seconds of chopping the tree on `t` takes: its species' chop time at its
## stage (PlantData.stage_chop_time); 0 where there is no tree.
func tree_chop_time(t: Vector2i) -> float:
	if not map.has_tree(t):
		return 0.0
	return map.plant_at(t).stage_chop_time(map.plant_stage_at(t))


## How far the tree on `t` has been chopped, 0 to 1 (0 where there is no tree).
func tree_progress(t: Vector2i) -> float:
	var total := tree_chop_time(t)
	return _chopped.get(t, 0.0) / total if total > 0.0 else 0.0


func claim_tree(t: Vector2i, who: Node) -> void:
	_tree_claims[t] = who.get_instance_id()


func release_tree(t: Vector2i, who: Node) -> void:
	if _tree_claims.get(t, 0) == who.get_instance_id():
		_tree_claims.erase(t)


## Closest explored, unclaimed tree to `from` within `radius` tiles that has a
## walkable tile next to it. Returns {tree, stand} or {} if none.
func find_tree(from: Vector2i, radius: float, who: Node) -> Dictionary:
	var village_id := maxi(0, FogLayer.observer_village(who))
	# Every tile to chop from (`stands`, marked in `goals`) and, at the same
	# index, its tree.
	var trees: Array[Vector2i] = []
	var stands: Array[Vector2i] = []
	var goals := PackedByteArray()
	goals.resize(map.size * map.size)
	var r := int(ceil(radius))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t := from + Vector2i(dx, dy)
			if (
					not is_tree(t) or not fog.is_explored_by(village_id, t)
					or Vector2(t).distance_to(Vector2(from)) > radius
			):
				continue
			var claimant_id: int = _tree_claims.get(t, 0)
			if is_instance_id_valid(claimant_id) and claimant_id != who.get_instance_id():
				continue
			for ny in range(-1, 2):
				for nx in range(-1, 2):
					var st := t + Vector2i(nx, ny)
					if st == t or not pathing.is_walkable(st):
						continue
					trees.append(t)
					stands.append(st)
					goals[map.index(st)] = 1
	if stands.is_empty():
		return {}
	# Walks no farther than the nearest stand, however long the way round to it.
	var dist := pathing.distance_field(from, PackedInt32Array(), goals)
	var best := {}
	var best_d := Pathing.UNREACHABLE
	for i in stands.size():
		var d := dist[map.index(stands[i])]
		if d < best_d:
			best_d = d
			best = {"tree": trees[i], "stand": stands[i]}
	return best


## Log name of the tree on `t`, numbered by its tile: "tree 482".
func tree_label(t: Vector2i) -> String:
	return "tree %d" % map.index(t)


## Chops `seconds` off a tree. Returns true when it falls (tile becomes meadow).
func chop_tree(t: Vector2i, seconds: float) -> bool:
	if not is_tree(t):
		return true
	_chopped[t] = _chopped.get(t, 0.0) + seconds
	var s: Sprite2D = _props.get(t)
	if s:
		s.rotation = sin(Time.get_ticks_msec() / 60.0) * 0.03  # shudders under the axe
		s.modulate = Color.WHITE.lerp(Color(0.75, 0.65, 0.55), tree_progress(t))
	if _chopped[t] >= tree_chop_time(t):
		remove_tree(t)
		return true
	return false


## A loaded game: how far each tree was chopped (tile -> seconds), its tint too.
func restore_chopped(d: Dictionary) -> void:
	_chopped.clear()
	for t: Vector2i in d:
		if not is_tree(t):
			continue
		_chopped[t] = float(d[t])
		var s: Sprite2D = _props.get(t)
		if s:
			s.modulate = Color.WHITE.lerp(Color(0.75, 0.65, 0.55), tree_progress(t))


## The tree on `t` is gone (felled; `fall` false: it woke up as a living
## tree and is just not there any more, see Wrathwoods).
func remove_tree(t: Vector2i, fall := true) -> void:
	var s: Sprite2D = _props.get(t)
	if s and not fall:
		s.queue_free()
	elif s:
		var tw := s.create_tween()
		tw.tween_property(s, "rotation", 1.3, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(s, "modulate:a", 0.0, 0.6)
		tw.tween_callback(s.queue_free)
	_props.erase(t)
	_chopped.erase(t)
	_tree_claims.erase(t)
	_clear_plant(map.index(t))
	pathing.set_solid(t, false)
	ground.redraw_tile(t)
	if fall:
		tree_felled.emit(t)
	else:
		tree_woke.emit(t)


## Nothing grows on tile index `k` any more: its plant layers emptied (the
## ground and its variant stay).
func _clear_plant(k: int) -> void:
	map.plants[k] = MapData.EMPTY
	map.plant_stages[k] = MapData.EMPTY
	map.plant_variants[k] = 0


## A short text rising from `at` (world position) and fading. Icon tokens
## ({gold} {food} {materials} {xp} {hp}) are drawn as their icons.
func float_text(text: String, at: Vector2, color: Color) -> void:
	if game.replicator and game.replicator.hosting:
		game.replicator.float_text(text, at, color)
	var l: Control
	if "{" in text:
		var rt := RichTextLabel.new()
		rt.bbcode_enabled = true
		rt.scroll_active = false
		rt.fit_content = true
		rt.autowrap_mode = TextServer.AUTOWRAP_OFF
		rt.add_theme_font_size_override("normal_font_size", FLOAT_TEXT_SIZE)
		rt.add_theme_color_override("default_color", color)
		rt.add_theme_color_override("font_outline_color", UiTheme.INK)
		rt.add_theme_constant_override("outline_size", 6)
		rt.text = "[center]%s[/center]" % IconTokens.bbcode(text, FLOAT_TEXT_SIZE)
		rt.custom_minimum_size = Vector2(FLOAT_TEXT_W, 0)
		l = rt
	else:
		var lb := Label.new()
		lb.text = text
		lb.add_theme_font_size_override("font_size", FLOAT_TEXT_SIZE)
		lb.add_theme_color_override("font_color", color)
		lb.add_theme_color_override("font_outline_color", UiTheme.INK)
		lb.add_theme_constant_override("outline_size", 6)
		l = lb
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.add_child(l)
	var sz := l.get_minimum_size()
	if l is RichTextLabel:
		sz = Vector2(FLOAT_TEXT_W, 26.0)
	l.position = at - sz / 2.0
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 36.0, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


func world_rect() -> Rect2:
	var s := float(map.size) - 0.5
	var r := Rect2(Iso.to_world(Vector2(-0.5, -0.5)), Vector2.ZERO)
	for p in [Vector2(s, -0.5), Vector2(-0.5, s), Vector2(s, s)]:
		r = r.expand(Iso.to_world(p))
	return r
