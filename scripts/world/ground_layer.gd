class_name GroundLayer
extends Node2D
## Draws every tile's ground from the map's layers, as MapLooks.ground_arts
## says (grounds, then the grounds with soft rims that overlap their neighbours,
## then roads). Fluids are drawn by WaterLayer on top; fords, bridges and shore
## foam by the top layer (`top = true`).
##
## The map is cut into CHUNK x CHUNK tile chunks, one set per drawing pass
## (base, soft rim, roads; or the top layer's one pass), each its own canvas item
## (its draw list is cached). When a tile changes (a tree falls) only its
## chunks are redrawn. Tiles are drawn back to front within a chunk, and the
## chunks back to front, so overlapping rims stay consistent.
##
## Under its tiles the base pass lays each tile's exact diamond in the average
## colour of its art (`_underlay`). Zoomed far out, the mipmaps blur the
## tiles' transparent edges wider than their overlap; the underlay then shows
## through instead of the black under the map (grid lines). A tile drawn
## only by the soft-rim pass (sand) gets that art's colour.

const CHUNK := 16

var map: MapData
## The top layer: fords, bridges and shore foam (over the water).
var top := false
var _tex_cache: Dictionary = {}
## Art name -> its average colour (the underlay).
var _avg_cache: Dictionary = {}
## What each pass draws on each tile ("" = nothing), cached: pass `p`'s on
## tile index `k` at `p * map.size * map.size + k`.
var _art := PackedStringArray()
## Chunk nodes per pass: Vector2i(chunk x, chunk y) -> Chunk.
var _chunks: Array[Dictionary] = []


class Chunk:
	extends Node2D
	var layer: GroundLayer
	var pass_i := 0
	var origin := Vector2i.ZERO

	func _draw() -> void:
		layer._draw_chunk(self)


## Pass `step` (Game.build_step) to wait for it between the passes, so
## their first draws come in different frames (the title backdrop).
func setup(p_map: MapData, p_top: bool = false, step: Game = null) -> void:
	map = p_map
	top = p_top
	var passes := 1 if top else MapLooks.PASSES
	_chunks.clear()
	for p in passes:
		_chunks.append({})
	_art.resize(map.size * map.size * passes)
	_art.fill("")
	refresh()
	# Chunks back to front (by their diagonal), pass by pass.
	var nc := ceili(float(map.size) / CHUNK)
	for p in passes:
		if step:
			await step.build_step(true)
		for s in range(0, nc * 2 - 1):
			for cx in range(maxi(0, s - nc + 1), mini(s, nc - 1) + 1):
				var c := Chunk.new()
				c.layer = self
				c.pass_i = p
				c.origin = Vector2i(cx, s - cx) * CHUNK
				add_child(c)
				_chunks[p][Vector2i(cx, s - cx)] = c


## A tile changed (a tree fell): redraw the chunks it's in.
func redraw_tile(t: Vector2i) -> void:
	if map != null and map.in_bounds(t):
		refresh_tiles([t])


## Any tiles may have changed (setup, the map editor's undo, its village pieces):
## refresh_tiles on every tile.
func refresh() -> void:
	if map == null:
		return
	var all: Array[Vector2i] = []
	for k in map.size * map.size:
		all.append(Vector2i(k % map.size, k / map.size))
	refresh_tiles(all)


## `tiles` may have changed (the map editor's edits: MapLooks.changed_tiles):
## their arts again, and the chunks where they differ redrawn. A changed
## soft-rim art redraws its base chunk too, whose underlay takes that art's
## colour where there is no base.
func refresh_tiles(tiles: Array) -> void:
	var nn := map.size * map.size
	var redraw := {}  # Vector3i(pass, chunk x, chunk y)
	for t: Vector2i in tiles:
		var k := map.index(t)
		var arts := _arts_at(t)
		var key := t / CHUNK
		for p in arts.size():
			if arts[p] == _art[p * nn + k]:
				continue
			_art[p * nn + k] = arts[p]
			redraw[Vector3i(p, key.x, key.y)] = true
			if p == 1:
				redraw[Vector3i(0, key.x, key.y)] = true
	for r: Vector3i in redraw:
		var c: Chunk = _chunks[r.x].get(Vector2i(r.y, r.z))
		if c:
			c.queue_redraw()


func _tex(art_name: String) -> Texture2D:
	if not _tex_cache.has(art_name):
		_tex_cache[art_name] = Art.tex(art_name)
	return _tex_cache[art_name]


## What each pass draws on `t`.
func _arts_at(t: Vector2i) -> PackedStringArray:
	return PackedStringArray([_top_art(t)]) if top else MapLooks.ground_arts(map, t)


## The top layer on `t`: a ford's or bridge's art, FOAM_MARK for a shore,
## else "".
func _top_art(t: Vector2i) -> String:
	var art := MapLooks.crossing_art(map, t)
	if art == "" and MapLooks.is_shore(map, t):
		return FOAM_MARK
	return art


func _draw_chunk(c: Chunk) -> void:
	var at := c.pass_i * map.size * map.size
	var x1 := mini(c.origin.x + CHUNK, map.size)
	var y1 := mini(c.origin.y + CHUNK, map.size)
	if not top and c.pass_i == 0:
		_underlay(c, x1, y1)
	# (the top layer: the chunk's foam in one go, under its fords and bridges)
	var foam := PackedVector2Array()
	var crossings: Array[Vector2i] = []
	# Back to front within the chunk: by diagonal.
	for s in range(c.origin.x + c.origin.y, x1 + y1 - 1):
		for x in range(maxi(c.origin.x, s - y1 + 1), mini(s - c.origin.y, x1 - 1) + 1):
			var t := Vector2i(x, s - x)
			var art := _art[at + t.y * map.size + t.x]
			if art == "":
				continue
			if art == FOAM_MARK:
				for e in foam_edges(map, t):
					foam.append(e[0])
					foam.append(e[1])
			elif top:
				crossings.append(t)
			else:
				_blit(c, _tex(art), t)
	if not foam.is_empty():
		c.draw_multiline(foam, FOAM, 2.4, true)
	for t in crossings:
		_draw_crossing(c, t, _art[at + t.y * map.size + t.x])


## Every tile of the chunk as its plain diamond in its art's average colour
## (its soft-rim art's where it has no base), in one go. (Untextured, so no
## mipmap thins it: neighbours meet exactly.)
func _underlay(c: Chunk, x1: int, y1: int) -> void:
	var rims := map.size * map.size
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for y in range(c.origin.y, y1):
		for x in range(c.origin.x, x1):
			var art := _art[y * map.size + x]
			if art == "":
				art = _art[rims + y * map.size + x]
			if art == "":
				continue
			var col := _avg(art)
			var g := Vector2(x, y)
			var k := points.size()
			for corner in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
				points.append(Iso.to_world(g + corner))
				colors.append(col)
			indices.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), indices, points, colors)


## The average colour of a tile's art, weighted by alpha (from a small copy).
func _avg(art_name: String) -> Color:
	if _avg_cache.has(art_name):
		return _avg_cache[art_name]
	var img := _tex(art_name).get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.resize(32, 16, Image.INTERPOLATE_BILINEAR)
	var sum := Color(0, 0, 0, 0)
	var weight := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			sum += Color(p.r * p.a, p.g * p.a, p.b * p.a, 0.0)
			weight += p.a
	var col := Color(sum.r / weight, sum.g / weight, sum.b / weight) if weight > 0.0 else Color.BLACK
	_avg_cache[art_name] = col
	return col


## Fords and bridges over the water layer.
func _draw_crossing(c: Chunk, t: Vector2i, art: String) -> void:
	if art == MapLooks.FORD_ART:
		_blit(c, _tex(art), t)
		return
	var tex := _tex(art)
	var m := Art.info(art)
	var size := tex.get_size() * 0.5
	var anchor := Vector2(m.get("ax", size.x / 2.0), m.get("ay", size.y / 2.0))
	c.draw_texture_rect(tex, Rect2(Iso.tile_to_world(t) - anchor, size), false)


const FOAM := Color(0.9, 0.95, 0.92, 0.4)
## The top layer's mark for land with foam along it.
const FOAM_MARK := "~"


## Short broken lines (world positions) along the edges of land tile `t`
## that touch open water: the shore's foam.
static func foam_edges(m: MapData, t: Vector2i) -> Array:
	var out: Array = []
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var nb: Vector2i = t + d
		if not m.is_water(nb):
			continue
		var dv := Vector2(d)
		var side := Vector2(-dv.y, dv.x)
		var mid := Vector2(t) + dv * 0.44  # just inside the land tile
		var h := absi(hash(t * 3 + d))
		# Two dashes with a gap that moves from tile to tile.
		var gap := 0.1 + (h % 5) * 0.06
		out.append([Iso.to_world(mid - side * 0.46), Iso.to_world(mid + side * (gap - 0.5 + 0.04))])
		out.append([Iso.to_world(mid + side * (gap - 0.5 + 0.16)), Iso.to_world(mid + side * 0.46)])
	return out


func _blit(c: Chunk, tex: Texture2D, t: Vector2i) -> void:
	var size := tex.get_size() * 0.5
	c.draw_texture_rect(tex, Rect2(Iso.tile_to_world(t) - size / 2.0, size), false)
