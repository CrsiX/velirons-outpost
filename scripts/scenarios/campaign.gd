class_name Campaign
extends RefCounted
## The campaign (docs/scenarios-design.md): its scenarios in order, each one
## file. Add a scenario by writing scenario_<n>.gd and listing it here.
##
## The player's progress (which scenarios are completed) is kept on this device
## in PROGRESS_FILE, each scenario by its title, so adding, removing or
## reordering scenarios keeps it: the file also records the campaign it was
## written for ("campaign", the titles in order) and its format. It is written
## through AtomicFile, so a crash while writing never loses it.

const SCENARIOS: Array[Script] = [
	preload("res://scripts/scenarios/scenario_1.gd"),
	preload("res://scripts/scenarios/scenario_2.gd"),
	preload("res://scripts/scenarios/scenario_3.gd"),
	preload("res://scripts/scenarios/scenario_4.gd"),
	preload("res://scripts/scenarios/scenario_5.gd"),
	preload("res://scripts/scenarios/scenario_6.gd"),
	preload("res://scripts/scenarios/scenario_7.gd"),
	preload("res://scripts/scenarios/scenario_8.gd"),
	preload("res://scripts/scenarios/scenario_9.gd"),
	preload("res://scripts/scenarios/scenario_10.gd"),
	preload("res://scripts/scenarios/scenario_11.gd"),
]

## How many the campaign will have (the map says the rest are to come).
const PLANNED := 11

## The campaign map's layout (docs/ui-design.md): its size, the places on it
## (each scenario names one, Scenario.place; scenarios on the same map share
## one), the road crossings and the roads, in the picture's units. The same
## file draws the picture (tools/art/campaign_map.py, art "campaign_map").
const MAP_FILE := "res://data/campaign_map.json"

## The map's region names, laid over the picture: their text, where (a share of
## the map) and font size (map units).
const REGIONS: Array[Dictionary] = [
	{"text": "VELIRON", "at": Vector2(0.6, 0.64), "size": 34},
	{"text": "THE WILDERNESS", "at": Vector2(0.6, 0.06), "size": 18},
	{"text": "THE WARDLINE", "at": Vector2(0.62, 0.128), "size": 11},
	{"text": "KINGDOM OF\nKARMERE", "at": Vector2(0.91, 0.27), "size": 16},
	{"text": "REPUBLIC OF\nLYRENNE", "at": Vector2(0.91, 0.62), "size": 16},
	{"text": "THE HOLY DOMINION OF AURELITH", "at": Vector2(0.55, 0.94), "size": 18},
	{"text": "THE\nWESTERN\nOCEAN", "at": Vector2(0.045, 0.455), "size": 13},
]
const PROGRESS_FILE := "user://campaign.json"
## The progress file's layout; a file of another format is ignored (read as no progress).
const PROGRESS_FORMAT := 1

## MAP_FILE, read once (layout()).
static var _layout := {}
## layout()'s places (as places() gives them) and road graph (_road_graph), made with it.
static var _places := {}
static var _edges := {}


static func count() -> int:
	return SCENARIOS.size()


## Scenario `n` (1-based), made fresh, or null if there is none.
static func scenario(n: int) -> Scenario:
	if n < 1 or n > SCENARIOS.size():
		return null
	return SCENARIOS[n - 1].new() as Scenario


## The scenarios' titles in order.
static func titles() -> Array[String]:
	var out: Array[String] = []
	for n in range(1, count() + 1):
		out.append(scenario(n).title)
	return out


# --- the map -------------------------------------------------------------------------------

## MAP_FILE, read and checked once (read_layout). A file that breaks the layout
## is reported (push_error, every problem) and an empty map of the picture's
## size stands in, so the campaign still opens.
static func layout() -> Dictionary:
	if _layout.is_empty():
		var r := read_layout(FileAccess.get_file_as_string(MAP_FILE))
		for e: String in r["errors"]:
			push_error("Campaign: %s: %s" % [MAP_FILE, e])
		_use_layout(r["layout"])
	return _layout


## For the bots only: the campaign map uses the layout read from `text`
## (read_layout; a broken text: the empty map that stands in) instead of
## MAP_FILE's, until forget_layout_for_test.
static func use_layout_for_test(text: String) -> void:
	_use_layout(read_layout(text)["layout"])


## For the bots only: drops the layout in use, so the next layout() reads MAP_FILE again.
static func forget_layout_for_test() -> void:
	_layout = {}


## Takes `lay` (a checked layout) as the map's, with its places and road graph.
static func _use_layout(lay: Dictionary) -> void:
	_layout = lay
	_places = {}
	var ps: Dictionary = _layout["places"]
	for id: String in ps:
		var p: Dictionary = ps[id]
		_places[id] = {"name": str(p["name"]), "at": _vec(p["at"]), "pin": str(p["pin"])}
	_edges = _road_graph(_layout)


## Reads a campaign map layout's text: {"layout": the layout, "errors": []} or,
## when the text breaks the layout, {"layout": an empty map, "errors": [every
## problem, with where]}. The layout is as data/campaign_map.json's "_about" says.
static func read_layout(text: String) -> Dictionary:
	var errors: Array[String] = []
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("not valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()])
	elif not json.data is Dictionary:
		errors.append("the file must hold a JSON object")
	else:
		_check_layout(json.data, errors)
	if not errors.is_empty():
		var pic := Art.info("campaign_map")
		var empty := {"size": [pic.get("w", 1), pic.get("h", 1)], "places": {}, "towns": {}, "junctions": {}, "roads": []}
		return {"layout": empty, "errors": errors}
	return {"layout": json.data, "errors": errors}


static func _check_layout(d: Dictionary, errors: Array[String]) -> void:
	_check_keys(d, ["_about", "size", "places", "towns", "junctions", "roads"], ["size", "places", "junctions", "roads"], "", errors)
	if d.has("size") and not (_is_point(d["size"]) and float(d["size"][0]) > 0.0 and float(d["size"][1]) > 0.0):
		errors.append("size: must be [width, height], both above 0")
	var nodes := {}
	for key: String in ["places", "towns", "junctions"]:
		var group: Variant = d.get(key, {})
		if not group is Dictionary:
			errors.append("%s: must be an object" % key)
			continue
		for id: String in group:
			var where := "%s.%s" % [key, id]
			if nodes.has(id):
				errors.append("%s: the id is also in %s" % [where, nodes[id]])
			nodes[id] = key
			var v: Variant = group[id]
			if key != "places":
				if not _is_point(v):
					errors.append("%s: must be a point [x, y]" % where)
				continue
			if not v is Dictionary:
				errors.append("%s: must be an object" % where)
				continue
			var p: Dictionary = v
			_check_keys(p, ["name", "at", "pin"], ["name", "at", "pin"], where, errors)
			for k: String in ["name", "pin"]:
				if p.has(k) and not (p[k] is String and str(p[k]) != ""):
					errors.append("%s.%s: must be a text, not empty" % [where, k])
			if p.has("at") and not _is_point(p["at"]):
				errors.append("%s.at: must be a point [x, y]" % where)
	var roads: Variant = d.get("roads", [])
	if not roads is Array:
		errors.append("roads: must be a list")
		return
	for i in (roads as Array).size():
		var where := "roads[%d]" % i
		var r: Variant = roads[i]
		if not r is Dictionary:
			errors.append("%s: must be an object" % where)
			continue
		_check_keys(r, ["a", "b", "via"], ["a", "b", "via"], where, errors)
		for k: String in ["a", "b"]:
			if (r as Dictionary).has(k) and not (r[k] is String and nodes.has(r[k])):
				errors.append("%s.%s: must name a place, town or junction (%s isn't one)" % [where, k, str(r[k])])
		if r.get("a") is String and r.get("b") is String and r.get("a") == r.get("b"):
			errors.append("%s: a road must lead from one node to another" % where)
		if (r as Dictionary).has("via") and not (r["via"] is Array and (r["via"] as Array).all(_is_point)):
			errors.append("%s.via: must be a list of points [x, y]" % where)


static func _check_keys(d: Dictionary, allowed: Array, required: Array, where: String, errors: Array[String]) -> void:
	var at := func(k: String) -> String: return k if where == "" else "%s.%s" % [where, k]
	for k: Variant in d:
		if not allowed.has(k):
			errors.append("%s: unknown key" % at.call(str(k)))
	for k: String in required:
		if not d.has(k):
			errors.append("%s: missing" % at.call(k))


static func _is_point(v: Variant) -> bool:
	if not (v is Array and (v as Array).size() == 2):
		return false
	return (v as Array).all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(float(x)))


static func map_size() -> Vector2:
	var sz: Array = layout()["size"]
	return Vector2(float(sz[0]), float(sz[1]))


## Place id -> {"name", "at": Vector2 (map units), "pin": its symbol (art "pin_<pin>")}.
static func places() -> Dictionary:
	layout()
	return _places.duplicate(true)


## The way along the roads from place `from` to place `to` (the fewest miles),
## each road smoothed as the picture draws it; [] if no road leads there.
static func route(from: String, to: String) -> PackedVector2Array:
	layout()
	var dist := {from: 0.0}
	var prev := {}
	var open := {from: true}
	var closed := {}
	while not open.is_empty():
		var n := ""
		for k: String in open:
			if n == "" or float(dist[k]) < float(dist[n]):
				n = k
		open.erase(n)
		closed[n] = true
		if n == to:
			break
		for e: Array in _edges.get(n, []):
			if closed.has(e[0]):
				continue
			var d := float(dist[n]) + _length(e[1])
			if d < float(dist.get(e[0], INF)):
				dist[e[0]] = d
				prev[e[0]] = [n, e[1]]
				open[e[0]] = true
	if not prev.has(to):
		return PackedVector2Array()
	var legs: Array = []
	var at := to
	while at != from:
		legs.push_front(prev[at][1])
		at = prev[at][0]
	var out := PackedVector2Array()
	for leg: PackedVector2Array in legs:
		var sm := smooth(leg)
		if not out.is_empty():
			sm = sm.slice(1)
		out.append_array(sm)
	return out


## Node (place, town or junction) -> [[next node, the road's points from here]], both ways.
static func _road_graph(lay: Dictionary) -> Dictionary:
	var nodes := {}
	for key: String in ["places", "towns", "junctions"]:
		var group: Dictionary = lay.get(key, {})
		for id: String in group:
			nodes[id] = _vec(group[id]["at"] if key == "places" else group[id])
	var edges := {}
	for r: Dictionary in lay["roads"]:
		var pts := PackedVector2Array([nodes[r["a"]]])
		for q: Array in r["via"]:
			pts.append(_vec(q))
		pts.append(nodes[r["b"]])
		var back := pts.duplicate()
		back.reverse()
		for pair: Array in [[str(r["a"]), str(r["b"]), pts], [str(r["b"]), str(r["a"]), back]]:
			if not edges.has(pair[0]):
				edges[pair[0]] = []
			(edges[pair[0]] as Array).append([pair[1], pair[2]])
	return edges


## Corner-cutting smoothing, the ends kept (tools/art/campaign_map.py, chaikin, does the same).
static func smooth(pts: PackedVector2Array, times := 3) -> PackedVector2Array:
	for _i in times:
		var out := PackedVector2Array([pts[0]])
		for k in pts.size() - 1:
			out.append(pts[k] * 0.75 + pts[k + 1] * 0.25)
			out.append(pts[k] * 0.25 + pts[k + 1] * 0.75)
		out.append(pts[pts.size() - 1])
		pts = out
	return pts


static func _length(pts: PackedVector2Array) -> float:
	var n := 0.0
	for k in pts.size() - 1:
		n += pts[k].distance_to(pts[k + 1])
	return n


static func _vec(v: Variant) -> Vector2:
	return Vector2(float((v as Array)[0]), float((v as Array)[1]))


# --- progress ---------------------------------------------------------------------------------

## The titles of the completed scenarios (also ones no longer in the campaign).
static func completed() -> Array[String]:
	var out: Array[String] = []
	if AtomicFile.on_disk(PROGRESS_FILE) == "":
		return out
	var data: Variant = JSON.parse_string(AtomicFile.read_text(PROGRESS_FILE))
	if not data is Dictionary or int((data as Dictionary).get("format", 0)) != PROGRESS_FORMAT:
		return out
	var list: Variant = (data as Dictionary).get("completed", [])
	if list is Array:
		for t: Variant in list:
			if t is String and not out.has(t):
				out.append(t)
	return out


## Scenario `n` is won: remembered as completed.
static func complete(n: int) -> void:
	var done := completed()
	var t := scenario(n).title
	if done.has(t):
		return
	done.append(t)
	var text := JSON.stringify({"format": PROGRESS_FORMAT, "campaign": titles(), "completed": done}, "\t")
	var err := AtomicFile.write_text(PROGRESS_FILE, text)
	if err != "":
		push_warning("Campaign: can't write %s: %s" % [PROGRESS_FILE, err])


## Forgets all progress (tests).
static func reset_progress() -> void:
	AtomicFile.remove(PROGRESS_FILE)


static func is_completed(n: int, done: Array[String]) -> bool:
	return n >= 1 and n <= count() and done.has(scenario(n).title)


## Scenario `n` can be played: the first one, one after a completed one, or
## one before a completed one (so a scenario added later never locks out the
## ones already played). `all` (debug builds): every one.
static func unlocked(n: int, done: Array[String], all := OS.is_debug_build()) -> bool:
	if n < 1 or n > count():
		return false
	if all or n == 1 or is_completed(n - 1, done):
		return true
	for m in range(n, count() + 1):
		if is_completed(m, done):
			return true
	return false


## The scenario to play next: the one after the highest completed (1 if none),
## 0 when the last is completed.
static func next_to_play(done: Array[String]) -> int:
	var n := 1
	for m in range(1, count() + 1):
		if is_completed(m, done):
			n = m + 1
	return n if n <= count() else 0
