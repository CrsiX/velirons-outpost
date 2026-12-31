class_name EditorTools
extends RefCounted
## The map editor's edits (docs/map-editor-design.md §4.3), on a MapData and
## nothing else: each returns the tiles it changed (for the tidy-up and the
## views), or an error text for edits that can't be done. MapEditor wraps
## them with undo, tidy-up, derive() and the checks.


## The tiles of a brush of width `width` around `t` (square, or round).
static func brush(t: Vector2i, width: int, round_brush: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := (width - 1) / 2
	for dy in range(-r, width - r):
		for dx in range(-r, width - r):
			if round_brush and width > 2 and Vector2(dx, dy).length() > width / 2.0:
				continue
			out.append(t + Vector2i(dx, dy))
	return out


# --- ground ----------------------------------------------------------------------------------

static func paint_terrain(m: LegacyMap, tiles: Array, terrain: int) -> Array[Vector2i]:
	var pieces := MapTidy.piece_tiles(m)
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if not m.in_bounds(t) or pieces.has(t) or m.get_terrain(t) == terrain:
			continue
		if MapTidy.in_volcano(m, t):
			out.append_array(remove_volcano(m, t))
		m.crossings.erase(t)
		m.set_terrain(t, terrain)
		out.append(t)
	return out


## Flood-fills the area of `t`'s terrain (4 directions) with `terrain`.
static func fill_terrain(m: LegacyMap, t: Vector2i, terrain: int) -> Array[Vector2i]:
	if not m.in_bounds(t):
		return []
	var from := m.get_terrain(t)
	if from == terrain:
		return []
	var area: Array[Vector2i] = [t]
	var seen := {t: true}
	var head := 0
	while head < area.size():
		var p := area[head]
		head += 1
		for n in MapData.neighbors4(p):
			if m.in_bounds(n) and not seen.has(n) and m.get_terrain(n) == from:
				seen[n] = true
				area.append(n)
	return paint_terrain(m, area, terrain)


static func paint_zone(m: LegacyMap, tiles: Array, zone: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if m.in_bounds(t) and m.zone(t) != zone:
			m.set_zone(t, zone)
			out.append(t)
	return out


## Trees on forest, peaks on mountains: `art`, or "auto" (the zone's mix).
static func paint_prop(m: LegacyMap, tiles: Array, art: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if not m.in_bounds(t) or MapTidy.in_volcano(m, t):
			continue
		var want := ""
		if m.is_forest(t):
			want = MapTidy.tree_for(m, t) if art == "auto" or MapTidy.all_peaks().has(art) else art
		elif m.is_mountain(t):
			var list := MapTidy.peaks(m, t)
			want = list[absi(hash(t)) % list.size()] if art == "auto" or not list.has(art) else art
		if want != "" and m.props.get(t, "") != want:
			m.props[t] = want
			out.append(t)
	return out


## Decor on open land: `art`, "auto" (the zone's), or "" to clear it.
static func paint_decor(m: LegacyMap, tiles: Array, art: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if not m.in_bounds(t):
			continue
		if art == "":
			if m.decor.erase(t):
				out.append(t)
			continue
		if m.is_road(t) or not m.terrain_passable(t) or m.get_terrain(t) == LegacyMap.Terrain.SHALLOW:
			continue
		var want := MapTidy.decor_for(m, t) if art == "auto" else art
		if m.decor.get(t, "") != want:
			m.decor[t] = want
			out.append(t)
	return out


static func paint_beach(m: LegacyMap, tiles: Array, on: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if not m.in_bounds(t):
			continue
		if on and not m.beaches.has(t) and not m.terrain_water(t) and not m.is_road(t):
			m.beaches[t] = true
			out.append(t)
		elif not on and m.beaches.erase(t):
			out.append(t)
	return out


static func paint_slice(m: LegacyMap, tiles: Array, s: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if m.in_bounds(t) and m.slice_of[m.index(t)] != s:
			m.slice_of[m.index(t)] = s
			out.append(t)
	return out


## Every tile to its nearest village (in steps; ties to the lower id). No
## village: slice 0 everywhere.
static func recompute_slices(m: LegacyMap) -> Array[Vector2i]:
	var n := m.size * m.size
	var owner := PackedInt32Array()
	owner.resize(n)
	owner.fill(-1)
	var queue: Array[Vector2i] = []
	for i in m.villages.size():
		var c: Vector2i = m.villages[i]["center"]
		if m.in_bounds(c) and owner[m.index(c)] < 0:
			owner[m.index(c)] = i
			queue.append(c)
	var head := 0
	while head < queue.size():
		var t := queue[head]
		head += 1
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var p := t + Vector2i(dx, dy)
				if m.in_bounds(p) and owner[m.index(p)] < 0:
					owner[m.index(p)] = owner[m.index(t)]
					queue.append(p)
	var out: Array[Vector2i] = []
	for i in n:
		var s := maxi(owner[i], 0)
		if m.slice_of[i] != s:
			m.slice_of[i] = s
			out.append(Vector2i(i % m.size, i / m.size))
	return out


# --- roads -----------------------------------------------------------------------------------

## Road on `tiles` (over water and lava: a crossing), or back to the zone's
## ground with `erase` (a crossing: back to its water or lava).
static func paint_road(m: LegacyMap, tiles: Array, erase: bool) -> Array[Vector2i]:
	var pieces := MapTidy.piece_tiles(m)
	var out: Array[Vector2i] = []
	for t: Vector2i in tiles:
		if not m.in_bounds(t) or (pieces.has(t) and pieces[t] != BuildingData.GATE):
			continue
		var v := m.get_terrain(t)
		if erase:
			if v != LegacyMap.Terrain.ROAD or pieces.has(t):
				continue
			if m.crossings.has(t):
				m.set_terrain(t, int(m.crossings[t][1]))
				m.crossings.erase(t)
			else:
				m.set_terrain(t, MapTidy.ground(m, t))
			out.append(t)
			continue
		if v == LegacyMap.Terrain.ROAD or MapTidy.in_volcano(m, t):
			continue
		if v in [LegacyMap.Terrain.WATER, LegacyMap.Terrain.SHALLOW, LegacyMap.Terrain.LAVA]:
			MapTidy.set_crossing(m, t, v)
		m.set_terrain(t, LegacyMap.Terrain.ROAD)
		m.props.erase(t)
		m.decor.erase(t)
		out.append(t)
	# Bridges turn with the road.
	for t in out.duplicate():
		for n in [t] + MapData.neighbors4(t):
			if m.crossings.has(n) and m.is_road(n) and str(m.crossings[n][0]).begins_with("bridge_"):
				MapTidy.set_crossing(m, n, int(m.crossings[n][1]))
	return out


## The cheapest way for a road from `a` to `b` (over open land first, then
## forest, water, mountains; never through walls, huts or objects).
static func road_path(m: LegacyMap, a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not m.in_bounds(a) or not m.in_bounds(b):
		return out
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, m.size, m.size)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()
	var pieces := MapTidy.piece_tiles(m)
	var objects := MapTidy.object_tiles(m)
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			if (pieces.has(t) and pieces[t] != BuildingData.GATE) or objects.has(t) or MapTidy.in_volcano(m, t):
				astar.set_point_solid(t, true)
				continue
			var cost := 1.0
			match m.get_terrain(t):
				LegacyMap.Terrain.ROAD: cost = 0.4
				LegacyMap.Terrain.FOREST: cost = 3.0
				LegacyMap.Terrain.MOUNTAIN: cost = 6.0
				LegacyMap.Terrain.WATER, LegacyMap.Terrain.LAVA: cost = 5.0
				LegacyMap.Terrain.SHALLOW: cost = 3.0
			astar.set_point_weight_scale(t, cost)
	if astar.is_point_solid(a) or astar.is_point_solid(b):
		return out
	out.assign(astar.get_id_path(a, b))
	return out


# --- volcanoes -------------------------------------------------------------------------------

## A volcano on `t` (3x3 mountain, its crater in the middle) and, with `ash`,
## ash land around it.
static func add_volcano(m: LegacyMap, t: Vector2i, ash: bool) -> Variant:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p := t + Vector2i(dx, dy)
			if not m.in_bounds(p) or MapTidy.piece_tiles(m).has(p) or MapTidy.object_tiles(m).has(p) or MapTidy.in_volcano(m, p):
				return "A volcano needs 3x3 free tiles inside the map"
	var out: Array[Vector2i] = []
	m.volcanoes.append(t)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p := t + Vector2i(dx, dy)
			m.crossings.erase(p)
			m.set_terrain(p, LegacyMap.Terrain.MOUNTAIN)
			m.props.erase(p)
			out.append(p)
	m.props[t] = "volcano"
	if ash:
		var r := int(Config.VOLCANO_ASH_RADIUS)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := t + Vector2i(dx, dy)
				if m.in_bounds(p) and Vector2(dx, dy).length() <= Config.VOLCANO_ASH_RADIUS and m.zone(p) != ZoneData.ASH:
					m.set_zone(p, ZoneData.ASH)
					out.append(p)
	return out


## Removes the volcano covering `t` (its tiles stay mountains).
static func remove_volcano(m: LegacyMap, t: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in m.volcanoes.duplicate():
		if absi(t.x - c.x) <= 1 and absi(t.y - c.y) <= 1:
			m.volcanoes.erase(c)
			m.props.erase(c)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					out.append(c + Vector2i(dx, dy))
	return out


# --- villages --------------------------------------------------------------------------------

## A standard village (Config.VILLAGE_LAYOUT) around `center`, its walls, gates
## and wall towers of `material`: its index, or why not.
static func add_village(m: LegacyMap, center: Vector2i, material := "stone") -> Variant:
	var slots := int(Config.MAP_SIZE_SLOTS.get(m.size, Config.MAX_PLAYERS))
	if m.villages.size() >= slots:
		return "A %dx%d map holds at most %d villages" % [m.size, m.size, slots]
	var pieces := MapCheckFree.new(m)
	var want := MapChecks.standard_pieces(center, material)
	for p in want:
		for t in MapData.piece_footprint(p):
			var why := pieces.why_not(t)
			if why != "":
				return why
	var i := m.villages.size()
	m.villages.append({"center": center, "home_spawns": [] as Array[Vector2i]})
	for p in want:
		p["owner"] = i
		m.village_layout.append(p)
	return i


## Moves village `i` so its centre is on `center` (pieces, centre; not its spawns).
static func move_village(m: LegacyMap, i: int, center: Vector2i) -> Variant:
	var d: Vector2i = center - (m.villages[i]["center"] as Vector2i)
	if d == Vector2i.ZERO:
		return [] as Array[Vector2i]
	var free := MapCheckFree.new(m, i)
	for p in m.village_pieces(i):
		for t in MapData.piece_footprint(p):
			var why := free.why_not(t + d)
			if why != "":
				return why
	var out: Array[Vector2i] = []
	for p in m.village_layout:
		if int(p["owner"]) == i:
			out.append_array(MapData.piece_footprint(p))
			p["tile"] = (p["tile"] as Vector2i) + d
			out.append_array(MapData.piece_footprint(p))
	m.villages[i]["center"] = center
	return out


static func delete_village(m: LegacyMap, i: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var keep: Array[Dictionary] = []
	for p in m.village_layout:
		var o := int(p["owner"])
		if o == i:
			out.append_array(MapData.piece_footprint(p))
			continue
		if o > i:
			p["owner"] = o - 1
		keep.append(p)
	m.village_layout = keep
	m.villages.remove_at(i)
	var links: Array[Vector2i] = []
	for l in m.village_links:
		if l.x != i and l.y != i:
			links.append(Vector2i(l.x - (1 if l.x > i else 0), l.y - (1 if l.y > i else 0)))
	m.village_links = links
	return out


## Swaps villages `i` and `j` (their numbers; slots in co-op).
static func swap_villages(m: LegacyMap, i: int, j: int) -> void:
	if i == j or i < 0 or j < 0 or i >= m.villages.size() or j >= m.villages.size():
		return
	var tmp := m.villages[i]
	m.villages[i] = m.villages[j]
	m.villages[j] = tmp
	for p in m.village_layout:
		var o := int(p["owner"])
		p["owner"] = j if o == i else (i if o == j else o)
	var links: Array[Vector2i] = []
	for l in m.village_links:
		var a := j if l.x == i else (i if l.x == j else l.x)
		var b := j if l.y == i else (i if l.y == j else l.y)
		links.append(Vector2i(mini(a, b), maxi(a, b)))
	m.village_links = links
	m.village_layout.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["owner"]) < int(b["owner"]) or (int(a["owner"]) == int(b["owner"]) and MapData.row_order(a["tile"], b["tile"])))


## Places a village piece of `kind` on `t` ("wall", "gate", "wall_tower",
## "hut", "town_hall": 2x2, `t` its top-left, one per village), for village
## `owner` and of `material`; on a piece of the same size it changes that
## piece's kind (its owner and material stay).
static func place_piece(m: LegacyMap, t: Vector2i, kind: String, owner: int, material: String) -> Variant:
	if not m.in_bounds(t):
		return "Outside the map"
	var k := _piece_at(m, t)
	if k >= 0:
		var p := m.village_layout[k]
		if MapData.piece_size(kind) != MapData.piece_size(p["kind"]):
			return "Erase it first: the two pieces differ in size"
		p["kind"] = kind
		return MapData.piece_footprint(p)
	if owner < 0 or owner >= m.villages.size():
		return "Place or pick a village first"
	if kind == BuildingData.TOWN_HALL and m.village_pieces(owner).any(func(p: Dictionary) -> bool: return p["kind"] == BuildingData.TOWN_HALL):
		return "Village %d has its town hall already: erase that one first" % (owner + 1)
	var piece := {"kind": kind, "tile": t, "flip": false, "owner": owner, "material": material}
	var free := MapCheckFree.new(m)
	for q in MapData.piece_footprint(piece):
		var why := free.why_not(q)
		if why != "":
			return why
	m.village_layout.append(piece)
	m.village_layout.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["owner"]) < int(b["owner"]) or (int(a["owner"]) == int(b["owner"]) and MapData.row_order(a["tile"], b["tile"])))
	return MapData.piece_footprint(piece)


## Erases the village piece covering `t`.
static func erase_piece(m: LegacyMap, t: Vector2i) -> Variant:
	var k := _piece_at(m, t)
	if k < 0:
		return _no_piece(m, t)
	var foot := MapData.piece_footprint(m.village_layout[k])
	m.village_layout.remove_at(k)
	return foot


## Turns the village piece covering `t` to its other side (a wall's side).
static func flip_piece(m: LegacyMap, t: Vector2i) -> Variant:
	var k := _piece_at(m, t)
	if k < 0:
		return _no_piece(m, t)
	var p := m.village_layout[k]
	p["flip"] = not p.get("flip", false)
	return MapData.piece_footprint(p)


## Makes the village piece covering `t` of `material` (data/piece_materials/).
static func set_piece_material(m: LegacyMap, t: Vector2i, material: String) -> Variant:
	var k := _piece_at(m, t)
	if k < 0:
		return _no_piece(m, t)
	var p := m.village_layout[k]
	p["material"] = material
	return MapData.piece_footprint(p)


## Adds or removes a spawn on edge road tile `t`. A land spawn belongs to the
## village of its slice (docs/map-model-design.md §15.1): refused where no
## village has the tile's slice.
static func toggle_spawn(m: LegacyMap, t: Vector2i) -> Variant:
	for v in m.villages:
		var hs: Array = v["home_spawns"]
		if hs.has(t):
			hs.erase(t)
			return [t] as Array[Vector2i]
	if m.villages.is_empty():
		return "Place a village first"
	if not m.is_edge(t) or not m.is_road(t):
		return "A spawn goes on a road tile at the map's edge"
	var vi := MapChecks.village_of_slice(m, int(m.slice_of[m.index(t)]))
	if vi < 0:
		return "No village has this tile's slice: a spawn sends to the village of its slice"
	(m.villages[vi]["home_spawns"] as Array).append(t)
	return [t] as Array[Vector2i]


## Adds or removes a water spawn (docs/aquatic-design.md §9) on deep-water tile `t`.
static func toggle_water_spawn(m: LegacyMap, t: Vector2i) -> Variant:
	if m.water_spawns.has(t):
		m.water_spawns.erase(t)
		return [t] as Array[Vector2i]
	if not m.terrain_deep(t):
		return "A water spawn goes on deep water"
	m.water_spawns.append(t)
	m.water_spawns.sort_custom(MapData.row_order)
	return [t] as Array[Vector2i]


# --- objects ---------------------------------------------------------------------------------

## A new object of `kind` on `t` with its default fields: its index, or why not.
static func add_object(m: LegacyMap, kind: String, t: Vector2i, size: int = 1) -> Variant:
	var free := MapCheckFree.new(m)
	for p in MapData.footprint(t, size):
		var why := free.why_not(p)
		if why != "":
			return why
	var o := {"kind": kind, "position": t, "size": size}
	match kind:
		MapJson.TREASURE:
			o.merge({"treasure": String(Config.EDITOR_NEW_TREASURE), "tier": Config.EDITOR_NEW_TREASURE_TIER, "guard": -1, "reward": Config.EDITOR_NEW_TREASURE_REWARD.duplicate()})
		MapJson.CAMP:
			var g := _unguarded_treasure(m, t)
			if g < 0:
				return "A camp guards a treasure: place one first (one without a camp)"
			o.merge({"tier": int(m.objects[g]["tier"]), "guards": g, "monsters": MapTypeData.camp_roster(m.map_type, int(m.objects[g]["tier"]))})
			# The treasure it guards names it: the camp's index once it is added.
			m.objects[g]["guard"] = m.objects.size()
		MapJson.UNLOCK:
			var sd := UnlockSiteData.find(Config.EDITOR_NEW_UNLOCK_SITE)
			o.merge({"site": String(Config.EDITOR_NEW_UNLOCK_SITE), "unlocks": String(sd.unlocks), "wave": sd.wave})
		MapJson.LAIR:
			var why := LairThemeData.find(Config.EDITOR_NEW_LAIR).size_refusal(size)
			if why != "":
				return why.left(1).to_upper() + why.substr(1)
			o["theme"] = String(Config.EDITOR_NEW_LAIR)
			o["front"] = _front(m, t, size)
		MapJson.MINE:
			o["front"] = _front(m, t, size)
		MapJson.RUIN:
			o["building"] = MapJson.ruin_building(size)
	if kind != MapJson.LAIR:
		o["art"] = MapJson.object_art(o)
	m.objects.append(o)
	return m.objects.size() - 1


## Moves object `i` to `t`.
static func move_object(m: LegacyMap, i: int, t: Vector2i) -> Variant:
	var o := m.objects[i]
	var free := MapCheckFree.new(m, -1, i)
	for p in MapData.footprint(t, int(o.get("size", 1))):
		var why := free.why_not(p)
		if why != "":
			return why
	var out: Array[Vector2i] = MapData.object_footprint(o)
	var d: Vector2i = t - (o["position"] as Vector2i)
	o["position"] = t
	if o.has("front") and m.in_bounds((o["front"] as Vector2i) + d):
		o["front"] = (o["front"] as Vector2i) + d
	out.append_array(MapData.footprint(t, int(o.get("size", 1))))
	return out


## Deletes object `i` (a treasure's camp goes with it; a camp's treasure stays).
static func delete_object(m: LegacyMap, i: int) -> Array[Vector2i]:
	relink_camps(m)
	var gone := {i: true}
	if m.objects[i]["kind"] == MapJson.TREASURE and int(m.objects[i]["guard"]) >= 0:
		gone[int(m.objects[i]["guard"])] = true
	var out: Array[Vector2i] = []
	var keep: Array[Dictionary] = []
	var new_index := {}
	for k in m.objects.size():
		if gone.has(k):
			out.append_array(MapData.object_footprint(m.objects[k]))
		else:
			new_index[k] = keep.size()
			keep.append(m.objects[k])
	for o in keep:
		if o["kind"] == MapJson.CAMP:
			o["guards"] = new_index.get(int(o["guards"]), -1)
	m.objects = keep
	relink_camps(m)
	return out


## Changes field `key` of object `i` to `value` (keeps the art and the camp
## link right; a lair has no art of its own, MapJson.object_art).
static func set_object_field(m: LegacyMap, i: int, key: String, value: Variant) -> void:
	var o := m.objects[i]
	if key == "guards":
		o["guards"] = int(value)
		relink_camps(m)
		return
	o[key] = value
	if key == "site":
		var sd := UnlockSiteData.find(StringName(str(value)))
		o["unlocks"] = String(sd.unlocks)
		o["wave"] = sd.wave
	if key == "tier" and o["kind"] == MapJson.CAMP:
		o["monsters"] = MapTypeData.camp_roster(m.map_type, int(value))
	if o["kind"] != MapJson.LAIR:
		o["art"] = MapJson.object_art(o)


## Makes the camp and treasure links agree: each treasure's `guard` names the
## camp whose `guards` names it. A camp naming no treasure (out of range, not a
## treasure, or one an earlier camp guards already) gets -1, which the checks
## report (MapChecks).
static func relink_camps(m: LegacyMap) -> void:
	for o in m.objects:
		if o["kind"] == MapJson.TREASURE:
			o["guard"] = -1
	for k in m.objects.size():
		var o := m.objects[k]
		if o["kind"] != MapJson.CAMP:
			continue
		var g := int(o.get("guards", -1))
		if g >= 0 and g < m.objects.size() and m.objects[g]["kind"] == MapJson.TREASURE and int(m.objects[g]["guard"]) < 0:
			m.objects[g]["guard"] = k
		else:
			o["guards"] = -1


## The index in `m.village_layout` of the piece covering `t` (-1: none, or
## `t` is outside the map).
static func _piece_at(m: LegacyMap, t: Vector2i) -> int:
	if not m.in_bounds(t):
		return -1
	for k in m.village_layout.size():
		if MapData.piece_footprint(m.village_layout[k]).has(t):
			return k
	return -1


## Why an edit of the piece on `t` can't be done when there is none.
static func _no_piece(m: LegacyMap, t: Vector2i) -> String:
	return "No village piece there" if m.in_bounds(t) else "Outside the map"


## The nearest treasure to `t` that no camp guards yet (-1: none).
static func _unguarded_treasure(m: LegacyMap, t: Vector2i) -> int:
	var best := -1
	var best_d := INF
	for k in m.objects.size():
		var o := m.objects[k]
		if o["kind"] == MapJson.TREASURE and int(o.get("guard", -1)) < 0:
			var d := Vector2(o["position"]).distance_to(Vector2(t))
			if d < best_d:
				best_d = d
				best = k
	return best


## The tile in front of an object at `t`: a road next to it if there is one,
## else the first walkable one (the tile below it otherwise).
static func _front(m: LegacyMap, t: Vector2i, size: int) -> Vector2i:
	var foot := MapData.footprint(t, size)
	var ring: Array[Vector2i] = []
	for p in foot:
		for n in MapData.neighbors4(p):
			if m.in_bounds(n) and not foot.has(n) and not ring.has(n):
				ring.append(n)
	for n in ring:
		if m.is_road(n):
			return n
	for n in ring:
		if m.terrain_passable(n):
			return n
	return foot[0] + Vector2i(0, size)


## Which tiles can take a new piece or object (`skip_village` / `skip_object`:
## the one being moved doesn't count).
class MapCheckFree:
	var m: LegacyMap
	var pieces := {}
	var objects := {}

	func _init(p_m: LegacyMap, skip_village: int = -1, skip_object: int = -1) -> void:
		m = p_m
		for p in m.village_layout:
			if int(p["owner"]) != skip_village:
				for t in MapData.piece_footprint(p):
					pieces[t] = true
		for k in m.objects.size():
			if k != skip_object:
				for t in MapData.object_footprint(m.objects[k]):
					objects[t] = true

	func why_not(t: Vector2i) -> String:
		if not m.in_bounds(t):
			return "Outside the map"
		if pieces.has(t):
			return "A village stands there"
		if objects.has(t):
			return "Something stands there already"
		if MapTidy.in_volcano(m, t):
			return "A volcano is there"
		return ""
