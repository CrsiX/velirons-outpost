class_name MapLooks
extends RefCounted
## How a map's layers look (docs/map-model-design.md §2, §3.1, §4.2, §5,
## §5.1, §6): the tile arts the ground is drawn with, the fluids', the fords'
## and bridges', and the sprites standing on each tile (trees, peaks,
## structures, decorations). Only from the layers and their kinds' data, so the
## game (GroundLayer, WaterLayer, World), the map editor (IsoView) and
## tools/map_shot draw a map alike.
##
## The ground is drawn in passes (ground_arts): first the grounds, then the
## grounds with a soft rim (GroundData.soft_rim) whose rim reaches over their
## neighbours, then the roads. A low plant drawn as a tile (the meadow) covers
## its ground's art. A mountain (+2) is rock under peaks (§3.1: its ground's
## mountain art, or bare rock's). A road takes its ground's road art, or the
## pass's through mountains; a bridge its ends' bridge style (MapData.bridge_grounds).

## The art of a ford (a road through shallow fluid on a firm bed).
const FORD_ART := "tile_ford"
## The art of a road between mountains: at least Config.PASS_MOUNTAINS of its
## four sides are mountains.
const PASS_ART := "tile_road_pass"
## The art of a village's path cross inside its walls (MapData.is_village_path).
const VILLAGE_PATH_ART := "tile_village_path"
## The ground arts' passes (ground_arts): base, soft rim, road.
const PASSES := 3
## The MapData layers the looks are worked out from (all but the village
## pieces' path cross, MapData.is_village_path: whoever moves pieces draws the
## whole map again).
const LAYERS: Array[StringName] = [
	&"levels", &"grounds", &"ground_variants", &"plants", &"plant_stages", &"plant_variants", &"fluids",
	&"fluid_depths", &"structures", &"structure_variants", &"roads", &"decorations", &"decoration_variants",
	&"fords", &"bridge_grounds",
]


## A copy of `m`'s LAYERS, to compare with once they are made again
## (changed_tiles).
static func snapshot(m: MapData) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	for f in LAYERS:
		out.append((m.get(f) as PackedByteArray).duplicate())
	return out


## The tiles of `m` whose looks may differ from those `before` (snapshot of a
## map of the same size): where a layer changed and the ring around them, as a
## tile's looks read its neighbours (a pass's mountains, a shore's water, a
## bridge's road, a landmark's first tile and centre). A ford or bridge whose
## whole run changed is in `fords` / `bridge_grounds` on all its tiles.
static func changed_tiles(m: MapData, before: Array[PackedByteArray]) -> Array[Vector2i]:
	var hit := {}
	for i in LAYERS.size():
		var was := before[i]
		var now: PackedByteArray = m.get(LAYERS[i])
		if was == now:
			continue
		for k in now.size():
			if was[k] != now[k]:
				hit[k] = true
	var seen := {}
	for k: int in hit:
		var t := Vector2i(k % m.size, k / m.size)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var p := t + Vector2i(dx, dy)
				if m.in_bounds(p):
					seen[p] = true
	var out: Array[Vector2i] = []
	out.assign(seen.keys())
	return out


## What each ground pass (see PASSES) draws on `t`: base, soft rim, road
## ("" for nothing).
static func ground_arts(m: MapData, t: Vector2i) -> PackedStringArray:
	var ground := m.ground_at(t)
	var base := ""
	var rim := ""
	if m.level_at(t) >= 2:
		base = _mountain_rock(m, t)
	else:
		var art := ground.art(m.ground_variant_at(t))
		var plant := m.plant_at(t)
		if plant and plant.drawn_as_tile:
			art = plant.art(m.plant_variant_at(t), 0)
		# Under fluid the bed lies in the base pass: no rim over the shore.
		if ground.soft_rim and m.fluid_at(t) == null:
			rim = art
		else:
			base = art
	var road := ""
	if m.road_at(t) and m.fluid_at(t) == null:
		road = PASS_ART if _mountains_beside(m, t) >= Config.PASS_MOUNTAINS else ground.road_art
	elif m.is_village_path(t):
		road = VILLAGE_PATH_ART
	return PackedStringArray([base, rim, road])


## The fluid art on `t` (its kind's at its depth, picked by the tile); "" for
## no fluid.
static func fluid_art(m: MapData, t: Vector2i) -> String:
	var fluid := m.fluid_at(t)
	if fluid == null:
		return ""
	var arts := fluid.arts(m.fluid_depth_at(t))
	return arts[(t.x * 3 + t.y) % arts.size()]


## The art of the ford or bridge on `t` ("bridge_<style>_x" / "_y" or
## FORD_ART); "" for none. A bridge runs along y where its road goes on only
## up or down, else along x.
static func crossing_art(m: MapData, t: Vector2i) -> String:
	if not m.is_crossing(t):
		return ""
	if m.crossing_is_ford(t):
		return FORD_ART
	var along_x := m.road_at(t + Vector2i.LEFT) or m.road_at(t + Vector2i.RIGHT)
	var along_y := m.road_at(t + Vector2i.UP) or m.road_at(t + Vector2i.DOWN)
	return "bridge_%s_%s" % [m.bridge_ground_at(t).bridge_style, "y" if along_y and not along_x else "x"]


## Dry land with open water (MapData.is_water) on one of its four sides: a
## shore, drawn with foam along it (GroundLayer.foam_edges).
static func is_shore(m: MapData, t: Vector2i) -> bool:
	if m.fluid_at(t) != null:
		return false
	for nb in MapData.neighbors4(t):
		if m.is_water(nb):
			return true
	return false


## The sprites standing on `t`, back to front: a structure (a landmark only on
## its first tile, drawn over its whole footprint) or a mountain's peak, a
## tree, a low plant drawn as a sprite (reeds), a decoration. Charred looks on
## a ground that chars (GroundData.chars). Each is nudged and sized a little by
## the tile, so woods and ranges don't look like a grid.
static func sprites(m: MapData, t: Vector2i) -> Array[Sprite]:
	var out: Array[Sprite] = []
	var ground := m.ground_at(t)
	var h := absi(hash(t))
	var structure := m.structure_at(t)
	if structure and structure.is_landmark():
		if structure_origin(m, t) == t:
			var centre := Vector2(t) + Vector2(structure.footprint - Vector2i.ONE) / 2.0
			var art := _structure_art(structure, m.structure_variant_at(t), ground)
			out.append(_sprite(art, Vector2i(centre.floor()), Iso.to_world(centre), 1.0, false, Sprite.Kind.SCENERY))
	elif structure or m.level_at(t) >= 2:
		var art := ""
		if structure:
			art = _structure_art(structure, m.structure_variant_at(t), ground)
		else:
			var peaks := ground.mountain_arts if ground.has_mountain_art() else GroundData.mountain_rock().mountain_arts
			art = peaks[h % peaks.size()]
		var at := Iso.tile_to_world(t) + Vector2((h % 9) - 4, 0)
		out.append(_sprite(art, t, at, 0.95 + ((h / 9) % 4) * 0.08, false, Sprite.Kind.SCENERY))
	var plant := m.plant_at(t)
	if plant and plant.is_tree:
		var at := Iso.tile_to_world(t) + Vector2((h % 11) - 5, ((h / 11) % 7) - 3)
		var art := _tree_art(plant, m.plant_variant_at(t), m.plant_stage_at(t), ground)
		out.append(_sprite(art, t, at, 0.9 + ((h / 77) % 5) * 0.05, false, Sprite.Kind.TREE))
	elif plant and not plant.drawn_as_tile:
		out.append(_small(plant.art(m.plant_variant_at(t), 0), t, h))
	var decoration := m.decoration_at(t)
	if decoration:
		var v := m.decoration_variant_at(t)
		var charred := ground.chars and not decoration.charred_arts.is_empty()
		out.append(_small(decoration.charred_art(v) if charred else decoration.art(v), t, h))
	return out


## The first tile (top-left) of the structure piece on `t`: two pieces of one
## landmark kind never touch on a side (§4.2), so its kind ends left and above.
static func structure_origin(m: MapData, t: Vector2i) -> Vector2i:
	var kind := m.structure_at(t)
	var at := t
	while m.structure_at(at + Vector2i.LEFT) == kind:
		at += Vector2i.LEFT
	while m.structure_at(at + Vector2i.UP) == kind:
		at += Vector2i.UP
	return at


## The rock under a mountain's peaks: its own ground's art where that is the
## mountain rock, else the mountain rock's plain look.
static func _mountain_rock(m: MapData, t: Vector2i) -> String:
	var rock := GroundData.mountain_rock()
	var ground := m.ground_at(t)
	return rock.art(m.ground_variant_at(t)) if ground == rock else rock.art(rock.plain_variants()[0])


static func _mountains_beside(m: MapData, t: Vector2i) -> int:
	var n := 0
	for nb in MapData.neighbors4(t):
		if m.in_bounds(nb) and m.level_at(nb) >= 2:
			n += 1
	return n


static func _structure_art(structure: StructureData, v: int, ground: GroundData) -> String:
	var charred := ground.chars and not structure.charred_arts.is_empty()
	return structure.charred_art(v) if charred else structure.art(v)


## A tree's art at its stage, charred where its ground chars and the stage
## has a charred look (§5 "Burnt"; a felled giant never).
static func _tree_art(plant: PlantData, v: int, stage: int, ground: GroundData) -> String:
	var charred := ground.chars and plant.charred_arts.has(PlantData.STAGES[stage])
	return plant.charred_art(v, stage) if charred else plant.art(v, stage)


## A small thing on tile `t` (hash `h`): nudged, sized and mirrored by the tile.
static func _small(art: String, t: Vector2i, h: int) -> Sprite:
	var at := Iso.tile_to_world(t) + Vector2((h % 13) - 6, ((h / 13) % 9) - 4)
	return _sprite(art, t, at, 0.85 + ((h / 117) % 4) * 0.08, h % 2 == 0, Sprite.Kind.SMALL)


static func _sprite(art: String, tile: Vector2i, at: Vector2, scale: float, flip: bool, kind: Sprite.Kind) -> Sprite:
	var s := Sprite.new()
	s.art = art
	s.tile = tile
	s.position = at
	s.scale = scale
	s.flip = flip
	s.kind = kind
	return s


## A sprite standing on a tile (sprites).
class Sprite:
	enum Kind { TREE, SCENERY, SMALL }
	## The art's name.
	var art := ""
	## The tile it stands for: its own, a landmark's centre.
	var tile := Vector2i.ZERO
	## Where its anchor goes (world position).
	var position := Vector2.ZERO
	## Its size relative to the art's.
	var scale := 1.0
	var flip := false
	## A tree (felled, chopped), scenery (peaks, structures: never change in
	## play) or a small thing a building clears (decorations, low plants).
	var kind := Kind.SMALL

	## A new Sprite2D drawing it.
	func node() -> Sprite2D:
		var s := Art.sprite(art)
		s.position = position
		s.scale *= scale
		s.flip_h = flip
		return s
