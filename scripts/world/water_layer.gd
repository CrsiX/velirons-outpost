class_name WaterLayer
extends Node2D
## The map's fluids at their depths (MapLooks.fluid_art), drawn once over the
## ground (docs/world-design.md §6.5): those that glow (FluidData.glows: lava)
## with `lava = true`, the others without. A small shader (`water.gdshader`) makes it
## shimmer: a slow wave of brightness across the surface (lava: a stronger,
## slower glow). Each look is a shared material file whose parameters are its
## tunables, so every layer uses one compiled shader.
## Tiles under bridges and fords are drawn too; the top layer covers them.
## Art.tex caches its textures, so a redraw loads nothing.

const WATER_MATERIAL := preload("res://scripts/world/water_material.tres")
const LAVA_MATERIAL := preload("res://scripts/world/lava_material.tres")

var map: MapData
var lava := false


func setup(p_map: MapData, p_lava: bool) -> void:
	map = p_map
	lava = p_lava
	material = LAVA_MATERIAL if lava else WATER_MATERIAL
	queue_redraw()


func _draw() -> void:
	if map == null:
		return
	for s in range(0, map.size * 2 - 1):
		for x in range(maxi(0, s - map.size + 1), mini(s, map.size - 1) + 1):
			var t := Vector2i(x, s - x)
			var fluid := map.fluid_at(t)
			if fluid == null or fluid.glows != lava:
				continue
			var tex := Art.tex(MapLooks.fluid_art(map, t))
			var size := tex.get_size() * 0.5
			draw_texture_rect(tex, Rect2(Iso.tile_to_world(t) - size / 2.0, size), false)
