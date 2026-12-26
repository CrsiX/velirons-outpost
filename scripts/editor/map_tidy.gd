class_name MapTidy
extends RefCounted
## The map editor's automatic tidy-up after an edit (docs/map-editor-design.md
## §5.3), so a hand-painted map stays what the game expects: crossings follow
## the roads, trees and peaks follow the terrain, decor stays off roads,
## pieces, objects and blocked tiles, beaches stay by the water, and tiles
## under village pieces are ground (gates: road). Choices it makes (which
## tree) depend only on the tile, so redoing an edit gives the same map.
## Also holds the tile rules that the tidy-up, the checks and the overlay
## share (piece_tiles, object_tiles, buildable).

const PEAK_ARTS: Array[String] = ["mountain_0", "mountain_1", "mountain_2", "mountain_3"]


## What stands on mountain tile `t`: its zone's peaks (the city's houses), else PEAK_ARTS.
static func peaks(m: MapData, t: Vector2i) -> Array[String]:
	var own := m.zone_data(t).peaks
	return own if not own.is_empty() else PEAK_ARTS


## Every mountain prop there is (peaks and every zone's own).
static func all_peaks() -> Array[String]:
	var out: Array[String] = PEAK_ARTS.duplicate()
	for z in ZoneData.ids():
		for a in ZoneData.find(z).peaks:
			if not out.has(a):
				out.append(a)
	return out


## The ground a zone's open tiles have (ZoneData.desert_ground: desert, else grass).
static func ground(m: MapData, t: Vector2i) -> int:
	return MapData.Terrain.DESERT if m.zone_data(t).desert_ground else MapData.Terrain.GRASS


## Tidies `tiles` and the ring around them.
static func tidy(m: MapData, tiles: Array) -> void:
	var seen := {}
	var pieces := piece_tiles(m)
	var objects := object_tiles(m)
	for t: Vector2i in tiles:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var p := t + Vector2i(dx, dy)
				if m.in_bounds(p) and not seen.has(p):
					seen[p] = true
					_tidy_tile(m, p, pieces, objects)


## Tidies every tile (after loading or a big change).
static func tidy_all(m: MapData) -> void:
	var pieces := piece_tiles(m)
	var objects := object_tiles(m)
	for y in m.size:
		for x in m.size:
			_tidy_tile(m, Vector2i(x, y), pieces, objects)


static func _tidy_tile(m: MapData, t: Vector2i, pieces: Dictionary, objects: Dictionary) -> void:
	var v := m.get_terrain(t)
	# Under a village piece: ground, a gate on road; nothing grows there.
	if pieces.has(t):
		if pieces[t] == BuildingData.GATE:
			m.set_terrain(t, MapData.Terrain.ROAD)
		elif v != MapData.Terrain.GRASS and v != MapData.Terrain.DESERT:
			m.set_terrain(t, ground(m, t))
		m.crossings.erase(t)
		m.props.erase(t)
		m.decor.erase(t)
		m.beaches.erase(t)
		return
	# Crossings only on road; road over water / lava keeps a crossing.
	if m.crossings.has(t) and v != MapData.Terrain.ROAD:
		m.crossings.erase(t)
	# Trees on forest, peaks on mountains (a volcano's tiles have only its crater).
	var prop: String = m.props.get(t, "")
	if v == MapData.Terrain.FOREST:
		if prop == "" or not _is_tree(prop):
			m.props[t] = tree_for(m, t)
	elif v == MapData.Terrain.MOUNTAIN:
		if in_volcano(m, t):
			if prop != "volcano":
				m.props.erase(t)
		elif prop == "" or not peaks(m, t).has(prop):
			var list := peaks(m, t)
			m.props[t] = list[_hash(t) % list.size()]
	elif prop != "":
		m.props.erase(t)
	# Decor only on open, walkable land, off roads and objects.
	var no_decor := (
		v == MapData.Terrain.ROAD or not m.terrain_passable(t) or v == MapData.Terrain.SHALLOW
		or objects.has(t)
	)
	if m.decor.has(t) and no_decor:
		m.decor.erase(t)
	# Beaches: land by water.
	var no_beach := (
		m.terrain_water(t) or v == MapData.Terrain.ROAD or v == MapData.Terrain.LAVA
		or not _by_water(m, t)
	)
	if m.beaches.has(t) and no_beach:
		m.beaches.erase(t)


## A crossing for road tile `t` if it lies on water or lava `under` (bridge
## style by zone, a ford on shallow water), as the generator makes them.
static func set_crossing(m: MapData, t: Vector2i, under: int) -> void:
	if under == MapData.Terrain.SHALLOW:
		m.crossings[t] = ["tile_ford", under]
		return
	var style := m.zone_data(t).bridge_style
	if under == MapData.Terrain.LAVA:
		style = Config.LAVA_BRIDGE_STYLE
	var along_x := m.is_road(t + Vector2i.LEFT) or m.is_road(t + Vector2i.RIGHT)
	var along_y := m.is_road(t + Vector2i.UP) or m.is_road(t + Vector2i.DOWN)
	m.crossings[t] = ["bridge_%s_%s" % [style, "y" if along_y and not along_x else "x"], under]


static func tree_for(m: MapData, t: Vector2i) -> String:
	var mix := m.zone_data(t).tree_mix
	if mix.is_empty():
		return ZoneData.find(ZoneData.STAND_IN).tree_arts()[0]
	var total := 0.0
	for a in mix:
		total += a.weight
	var r := float(_hash(t) % 10000) / 10000.0 * total
	for a in mix:
		r -= a.weight
		if r < 0.0:
			return a.art
	return mix[0].art


static func decor_for(m: MapData, t: Vector2i) -> String:
	var arts := m.zone_data(t).decor_arts()
	if arts.is_empty():
		return ZoneData.find(ZoneData.STAND_IN).decor_arts()[_hash(t) % 2]  # a boulder
	return arts[_hash(t) % arts.size()]


static func in_volcano(m: MapData, t: Vector2i) -> bool:
	for c in m.volcanoes:
		if absi(t.x - c.x) <= 1 and absi(t.y - c.y) <= 1:
			return true
	return false


## Village piece kinds by tile (every village).
static func piece_tiles(m: MapData) -> Dictionary:
	var out := {}
	for p in m.village_layout:
		for t in MapData.piece_footprint(p):
			out[t] = p["kind"]
	return out


## Tiles covered by map objects.
static func object_tiles(m: MapData) -> Dictionary:
	var out := {}
	for i in m.objects.size():
		for t in Building.footprint(m.objects[i]["tile"], int(m.objects[i].get("size", 1))):
			out[t] = i
	return out


## Land a player could build on: open, passable, not road, water or near a
## crater, with no piece or object on it (`pieces` / `objects`: piece_tiles,
## object_tiles).
static func buildable(m: MapData, t: Vector2i, pieces: Dictionary, objects: Dictionary) -> bool:
	if not m.in_bounds(t) or pieces.has(t) or objects.has(t) or m.near_crater(t):
		return false
	var v := m.get_terrain(t)
	return v == MapData.Terrain.GRASS or v == MapData.Terrain.DESERT


static func _is_tree(art: String) -> bool:
	for z in ZoneData.ids():
		if ZoneData.find(z).tree_arts().has(art):
			return true
	return art.begins_with("tree_") or art.begins_with("stump")


static func _by_water(m: MapData, t: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if m.terrain_water(t + Vector2i(dx, dy)):
				return true
	return false


static func _hash(t: Vector2i) -> int:
	return absi(hash(Vector2i(t.x * 7919 + 13, t.y * 104729 + 7)))
