class_name CampaignRoute
extends Control
## Brenna's route on the campaign map, along the roads from each scenario's place to the next
## one's (where both are shown): a red dotted trail where the later scenario is completed, red
## dashes ahead (fainter beyond the next); the stretch to the next one draws itself in
## (`draw_in`, which the map tweens). Drawn in code over the map's view (CampaignMap.to_screen).

## The travelled route (a red dotted trail) and the way ahead (red dashes).
const TRAIL := Color("8a2a1c")

## The free length left at each end, in px (half a pin: the pins stand there).
@export var gap := 24.0

## The map it is drawn over (CampaignMap sets it).
var map: CampaignMap
## The stretches shown: `points` (map units), `done` (the later scenario completed), `next`
## (the stretch to the next scenario to play).
var stretches: Array[Dictionary] = []
## 0..1: how much of the stretch to the next scenario is drawn.
var draw_in := 1.0


func _process(_delta: float) -> void:
	if draw_in < 1.0 and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if map == null:
		return
	for s in stretches:
		var pts := PackedVector2Array()
		for p: Vector2 in s["points"]:
			pts.append(map.to_screen(p))
		if pts.size() < 2:
			continue
		var share := draw_in if s["next"] else 1.0
		pts = _cut(_trim(pts, gap), share)
		if pts.size() < 2:
			continue
		if s["done"]:
			_dots(pts, 9.0, 2.6, TRAIL)
		else:
			_dots(pts, 13.0, 2.6, Color(TRAIL, 0.8 if s["next"] else 0.45), 7.0)


## Dots (or short dashes, `dash` > 0) every `step` px along `pts`.
func _dots(pts: PackedVector2Array, step: float, r: float, col: Color, dash := 0.0) -> void:
	var left := 0.0
	for k in pts.size() - 1:
		var p0 := pts[k]
		var p1 := pts[k + 1]
		var ln := p0.distance_to(p1)
		var dir := (p1 - p0) / maxf(ln, 0.001)
		var t := left
		while t < ln:
			var c := p0 + dir * t
			if dash > 0.0:
				draw_line(c - dir * dash / 2.0, c + dir * dash / 2.0, col, r, true)
			else:
				draw_circle(c, r, col)
			t += step
		left = t - ln


## `pts` without its first and last `cut_len` px.
func _trim(pts: PackedVector2Array, cut_len: float) -> PackedVector2Array:
	var out := pts
	for _end in 2:
		out.reverse()
		var cut := cut_len
		while out.size() > 1 and out[0].distance_to(out[1]) <= cut:
			cut -= out[0].distance_to(out[1])
			out.remove_at(0)
		if out.size() > 1:
			out[0] = out[0].move_toward(out[1], cut)
	return out


## The first `share` (0..1) of `pts`, by length.
func _cut(pts: PackedVector2Array, share: float) -> PackedVector2Array:
	if share >= 1.0:
		return pts
	var total := 0.0
	for k in pts.size() - 1:
		total += pts[k].distance_to(pts[k + 1])
	var want := total * share
	var out := PackedVector2Array([pts[0]])
	for k in pts.size() - 1:
		var ln := pts[k].distance_to(pts[k + 1])
		if ln >= want:
			out.append(pts[k].move_toward(pts[k + 1], want))
			return out
		want -= ln
		out.append(pts[k + 1])
	return out
