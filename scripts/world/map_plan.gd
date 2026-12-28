class_name MapPlan
extends RefCounted
## The top-down plan of a map, from its layers: one colour per tile (its
## ground's, GroundData.plan_color; trees darker; fluids at their depth,
## FluidData's plan colours; mountains, structures, a volcano's crater, roads,
## bridges and fords, village pieces), as an Image with one pixel per tile.
## Used by the map editor's 2D view, the tactical map, the map previews (map
## picker, lobby) and tools/map_shot's plans.

## The map editor's zone overlay (it paints zones until
## docs/TODO-map-model-plan.md 5a).
const ZONE_COLORS := {
	"meadow": Color("8fbf5a"), "oak": Color("6f9a48"), "pine": Color("4f7a3a"), "heath": Color("8a7a52"),
	"steppe": Color("cdb27a"), "swamp": Color("5d6b3c"), "ash": Color("77736d"),
	"city": Color("8c8478"),
}
const OBJECT_COLORS := {
	"treasure": Color("f2c230"), "camp": Color("b0381f"), "unlock": Color("b777ff"), "ruin": Color("f4f0e6"),
	"lair": Color("1b1411"), "mine": Color("ff8a1f"),
}
const ROAD := Color("f2e2b0")
## A mountain's tiles, and any structure's (a city's houses, a volcano's flanks).
const MOUNTAIN := Color("8a837c")
const FORD := Color("9ad0e8")
const BRIDGE := Color("8a5a2b")
const CRATER := Color("ff7a1a")
const SPAWN := Color("e0303a")


## The ground colour of tile `t` (no pieces, objects or spawns).
static func ground_color(m: MapData, t: Vector2i) -> Color:
	var c := m.ground_at(t).plan_color
	var fluid := m.fluid_at(t)
	var structure := m.structure_at(t)
	if m.has_blocking_tree(t):
		c = c.darkened(0.45)
	if m.road_at(t):
		c = ROAD
	if m.level_at(t) >= 2:
		c = MOUNTAIN
	if fluid:
		c = fluid.plan_color(m.fluid_depth_at(t))
	if m.is_crossing(t):
		c = FORD if m.crossing_is_ford(t) else BRIDGE
	if structure:
		c = CRATER if _is_crater(m, t, structure) else MOUNTAIN
	var plant := m.plant_at(t)
	if m.decoration_at(t) or (plant and not plant.is_tree and not plant.drawn_as_tile):
		c = c.darkened(0.15)
	return c


## The colour of tile `t` in the plan: its ground, or the village piece on it
## (`pieces`: piece_tiles; a piece's BuildingData.plan_color).
static func tile_color(m: MapData, t: Vector2i, pieces: Dictionary) -> Color:
	if pieces.has(t):
		var d := BuildingData.find(StringName(str(pieces[t])))
		return d.plan_color if d else Color.MAGENTA
	return ground_color(m, t)


## The whole plan, one pixel per tile.
static func image(m: MapData) -> Image:
	var img := Image.create(m.size, m.size, false, Image.FORMAT_RGBA8)
	var pieces := piece_tiles(m)
	for y in m.size:
		for x in m.size:
			img.set_pixel(x, y, tile_color(m, Vector2i(x, y), pieces))
	return img


## The villages' buildings' kinds by tile (MapData.all_buildings, every tile
## of each footprint).
static func piece_tiles(m: MapData) -> Dictionary:
	var out := {}
	for b in m.all_buildings():
		for t in MapData.building_footprint(b):
			out[t] = b["kind"]
	return out


## Tiles nobody has explored, in a preview with fog (a saved game's).
const FOG := Color(0.03, 0.03, 0.03)


## A small preview: the plan with objects, spawns and each village's number
## marked, scaled to `px` pixels per tile. With `explored` (1 per explored
## tile, MapData.index order: a saved game's fog), the rest is black and
## nothing hidden there is marked.
static func preview(m: MapData, px: int, explored: PackedByteArray = PackedByteArray()) -> Image:
	var img := image(m)
	var fog := explored.size() == m.size * m.size
	var seen := func(t: Vector2i) -> bool: return not fog or explored[m.index(t)] == 1
	for o in m.objects:
		for t in MapData.object_footprint(o):
			if m.in_bounds(t) and seen.call(t):
				img.set_pixelv(t, OBJECT_COLORS.get(o["kind"], Color.MAGENTA))
	for s in m.land_spawns():
		if seen.call(s):
			img.set_pixelv(s, SPAWN)
	if fog:
		for i in explored.size():
			if explored[i] == 0:
				img.set_pixel(i % m.size, i / m.size, FOG)
	if px > 1:
		img.resize(m.size * px, m.size * px, Image.INTERPOLATE_NEAREST)
	return img


## Whether `t` is the centre tile of a structure whose art has a crater (a
## volcano's, its manifest's `crater`).
static func _is_crater(m: MapData, t: Vector2i, structure: StructureData) -> bool:
	var centre := MapLooks.structure_origin(m, t) + (structure.footprint - Vector2i.ONE) / 2
	return t == centre and Art.info(structure.art(m.structure_variant_at(t))).has("crater")
