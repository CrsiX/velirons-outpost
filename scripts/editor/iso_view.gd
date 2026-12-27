class_name IsoView
extends Node2D
## The map editor's isometric view: the game's own ground, water, lava and
## top layers (GroundLayer, WaterLayer) and sprites for what stands on the
## tiles (MapLooks.sprites), village pieces and map objects, as the game draws
## them (no fog), all from the map's layers, which the editor fills again after
## every edit (LegacyMap.fill). After an edit the tiles whose looks may have
## changed are drawn again (`refresh_tiles`, MapLooks.changed_tiles); village
## pieces and objects are rebuilt (`refresh_things`), and when pieces change
## the whole ground is looked over (`refresh_ground`: a village's path cross).

var map: MapData
var ground: GroundLayer
var water: WaterLayer
var lava: WaterLayer
var ground_top: GroundLayer
var edge: MapEdgeFade
## Trees, peaks, decor, pieces and objects, sorted by their feet.
var things: Node2D
## Tile -> Array of Sprite2D: what MapLooks.sprites stands on it.
var _sprites: Dictionary = {}
var _built: Array[Node] = []  # pieces and objects


func setup(m: MapData, overlays: Array) -> void:
	map = m
	for c in get_children():
		remove_child(c)
		if not overlays.has(c):
			c.queue_free()
	_sprites.clear()
	_built.clear()
	ground = GroundLayer.new()
	ground.name = "Ground"
	add_child(ground)
	@warning_ignore("missing_await")
	ground.setup(map, false)
	water = WaterLayer.new()
	lava = WaterLayer.new()
	ground_top = GroundLayer.new()
	for layer in [lava, water, ground_top]:
		add_child(layer)
	water.setup(map, false)
	lava.setup(map, true)
	@warning_ignore("missing_await")
	ground_top.setup(map, true)
	edge = MapEdgeFade.new()
	add_child(edge)
	edge.setup(map)
	things = Node2D.new()
	things.y_sort_enabled = true
	add_child(things)
	for o in overlays:
		add_child(o)  # (over everything: markers stay visible behind trees)
	for y in map.size:
		for x in map.size:
			_refresh_sprites(Vector2i(x, y))
	refresh_things()


## `tiles` (MapLooks.changed_tiles: where the looks may differ after an edit)
## drawn again: their ground chunks and sprites.
func refresh_tiles(tiles: Array[Vector2i]) -> void:
	ground.refresh_tiles(tiles)
	ground_top.refresh_tiles(tiles)
	for t in tiles:
		_refresh_sprites(t)
	water.queue_redraw()
	lava.queue_redraw()


## The whole ground again where it differs: a village's path cross
## (MapData.is_village_path), which follows its pieces.
func refresh_ground() -> void:
	ground.refresh()


## Village pieces and map objects again.
func refresh_things() -> void:
	for n in _built:
		n.queue_free()
	_built.clear()
	for p in map.village_layout:
		_add_piece(p, false)
	for a in map.abandoned:
		for p in a["pieces"]:
			_add_piece(p, true)
	for o in map.objects:
		var art := str(o.get("art", MapJson.object_art(o)))
		if not Art.is_sprite(art):
			continue
		var s := Art.sprite(art)
		s.position = Building.anchor_world(o["tile"], int(o.get("size", 1)))
		things.add_child(s)
		_built.append(s)


func _add_piece(p: Dictionary, ruined: bool) -> void:
	var kind: String = p["kind"]
	var mat: String = p.get("material", "stone")
	var pm := PieceMaterialData.find(StringName(mat))
	var data := BuildingData.find(StringName(kind))
	var s := Art.sprite(pm.art_name(data.art + "_ruin" if ruined else kind))
	s.position = Building.anchor_world(p["tile"], data.size)
	if data.flips:
		s.flip_h = p["flip"]
	things.add_child(s)
	_built.append(s)
	# A tower's front (the platform's rim before its unit) is a sprite of its own.
	if data is TowerData:
		var f := Art.sprite(pm.art_name(data.art + "_front"))
		f.position = Vector2(0, 0.01)
		s.add_child(f)


## `t`'s sprites again, if what stands there changed.
func _refresh_sprites(t: Vector2i) -> void:
	var looks := MapLooks.sprites(map, t)
	var arts := PackedStringArray()
	for look in looks:
		arts.append(look.art)
	var had: Array = _sprites.get(t, [])
	var had_arts := PackedStringArray()
	for s: Sprite2D in had:
		had_arts.append(str(s.get_meta("art")))
	if arts == had_arts:
		return
	for s: Sprite2D in had:
		s.queue_free()
	_sprites.erase(t)
	if looks.is_empty():
		return
	var made: Array[Sprite2D] = []
	for look in looks:
		var s := look.node()
		s.set_meta("art", look.art)
		things.add_child(s)
		made.append(s)
	_sprites[t] = made


## Another map of the same size (undo / redo): `changed`
## (MapLooks.changed_tiles) drawn again, and the whole ground where it differs
## (the village pieces may differ too). Every layer that reads the map gets the
## new one; the edge fade keeps no map, only its size, which undo never changes.
func set_map(m: MapData, changed: Array[Vector2i]) -> void:
	map = m
	for layer in [ground, ground_top, water, lava]:
		layer.map = m
	refresh_tiles(changed)
	refresh_ground()
	refresh_things()
