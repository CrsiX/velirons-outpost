class_name MapObject
extends Building
## A special object on the map (docs/world-design.md §9): treasures, monster
## camps, unit-unlock sites, ruined watchtowers, lairs and mines. Spawned by
## World from MapData.objects (on the host and on co-op clients alike; only
## their state is replicated). Neutral (`village` null) unless claimed.
## Hidden in the fog until explored; each village logs (Info) when it finds one.

## Index into MapData.objects, and that entry.
var index := -1
var data: Dictionary = {}
## Village ids that have found (explored) it.
var found_by: Dictionary = {}
## Who is on the way to it or at it right now (a hero, or a gatherer fetching
## salvage or a dropped find), so two don't go for the same one.
var claimed_by: Node = null


func setup_object(p_game: Game, p_index: int, p_data: Dictionary) -> void:
	index = p_index
	data = p_data
	size = int(data.get("size", 1))
	setup(p_game, "obj_" + str(data["kind"]), MapData.anchor_of(data["position"], size), true)
	remove_from_group(Groups.OBSERVERS)  # (objects don't watch anything)
	visible = false


func _build_visuals() -> void:
	sprite = Art.sprite(art())
	sprite.show_behind_parent = true
	add_child(sprite)


func refresh() -> void:
	if sprite:
		Art.apply(sprite, art())
	queue_redraw()


## Current art (looted / awake / cleared versions override).
func art() -> String:
	return data["art"]


func display_name() -> String:
	return str(data["kind"]).capitalize()


func label() -> String:
	return "%s at %d,%d" % [display_name().to_lower(), tile.x, tile.y]


func is_solid() -> bool:
	return false


## Tile the hero (or a villager) of `v` (null: the local player's village) walks
## to: its own, or, where nobody from the village can walk to that one, the one
## around it with the shortest way from there. Its own too if none can be reached.
func visit_tile(v: Village = null) -> Vector2i:
	var dist := game.world.village_distance(v)
	if dist[game.map.index(tile)] < Pathing.UNREACHABLE:
		return tile
	var best := tile
	var best_d := Pathing.UNREACHABLE
	for t in tiles():
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var p := t + Vector2i(dx, dy)
				if game.map.in_bounds(p) and dist[game.map.index(p)] < best_d:
					best_d = dist[game.map.index(p)]
					best = p
	return best


func is_found_by(v: Village) -> bool:
	return v != null and found_by.has(v.id)


## Village `vid` explored it: remember, and tell that player (Info).
func on_found(vid: int, quiet: bool) -> void:
	if found_by.has(vid):
		return
	found_by[vid] = true
	if not quiet and not game.is_client and not data.get("sack", false):
		game.stats.count(game.villages[vid], "found." + str(data["kind"]))
	if not quiet and not game.is_client:
		var line := found_message(game.villages[vid])
		if line != "":
			game.villages[vid].events.info(line)


## "Explorer found a ... ." (empty: say nothing).
func found_message(_v: Village) -> String:
	return ""


## Shown while the local village has explored its tile.
func update_visibility() -> void:
	var seen := false
	for t in tiles():
		seen = seen or game.map.is_explored(t)
	visible = seen


## Co-op: the host's word on its state ([kind-specific values]).
func net_state() -> Array:
	return []


func apply_net_state(_s: Array) -> void:
	pass


func info() -> Dictionary:
	return {"title": display_name(), "lines": [] as Array[String], "actions": [] as Array[Dictionary]}


func _draw() -> void:
	pass
