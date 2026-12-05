class_name ResearchTree
extends Control
## The research dialog's tree of one category (docs/advancements-design.md
## §8.3): its advancements as ResearchNode buttons, tier 1 the bottom row and
## tier 2 the top one, a dotted line between them, lines going up from what is
## needed to what needs it, a pair's bar, and a golden pulse behind the
## research under way. The lines are drawn here; the layout is `layout`.

## A node was clicked.
signal node_pressed(id: String)

const NodeScene := preload("res://ui/dialogs/research_node.tscn")

## A node's badge at most and at least (finger-sized), and the room it takes
## across (its slot) at most (portrait, landscape) and at least.
@export var node_max := 72.0
@export var node_min := 48.0
@export var slot_max := 116.0
@export var slot_max_landscape := 100.0
@export var slot_min := 64.0
## Between two groups of the tree that share no line, in slots (less in
## landscape: the tree has the dialog's width there).
@export var group_gap := 0.25
@export var group_gap_landscape := 0.1
## Between the two rows (the dotted line in its middle), and around the tree.
@export var row_gap := 64.0
@export var pad := 14.0
## A line once its parent is researched, and before; the dotted line; the halo.
@export var line_on := Color("c9a24a")
@export var line_off := Color("5a4a30")
@export var divider := Color(0.6588, 0.6, 0.4863, 0.55)
@export var halo := Color("ffd27a")
## The halo's pulse (real seconds per beat).
@export var pulse := 1.6

## The research shown (a village's).
var research: Research
## The nodes shown: id -> its ResearchNode; and their centres in the tree.
var nodes: Dictionary = {}
var centres: Dictionary = {}
## A slot's width and a badge's side now (fit).
var slot := 116.0
var node_side := 72.0


func _process(_delta: float) -> void:
	if is_visible_in_tree() and research != null and centres.has(research.current):
		queue_redraw()  # (the halo's pulse)


## The gap between the groups: less in landscape.
func gap() -> float:
	return group_gap if Layout.portrait else group_gap_landscape


## Sizes the slots and badges for `slots` slots in `room` across.
func fit(room: float, slots: float) -> void:
	var most := slot_max if Layout.portrait else slot_max_landscape
	slot = clampf(room / slots, slot_min, most)
	node_side = clampf(slot - 16.0 - 12.0 * (slot - slot_min) / (slot_max - slot_min), node_min, node_max)


## The tree of `ids` (one category's), `slots` wide (the widest tab's, so
## switching tabs keeps the dialog still), `selected` framed.
func build(r: Research, ids: Array[String], slots: float, selected: String) -> void:
	research = r
	for c in get_children():
		if c is ResearchNode:
			remove_child(c)
			c.queue_free()
	nodes.clear()
	centres.clear()
	var lay := layout(ids, gap())
	var off := (slots - float(lay["width"])) * slot / 2.0  # (a narrower tab: centred)
	custom_minimum_size = Vector2(slots * slot + 2.0 * pad, 2.0 * node_side + row_gap + 2.0 * pad + 8.0)
	for id: String in lay["pos"]:
		var p: Vector2 = lay["pos"][id]
		var c := Vector2(pad + off + (p.x + 0.5) * slot, _row_y(int(p.y)))
		centres[id] = c
		var b: ResearchNode = NodeScene.instantiate()
		add_child(b)
		b.set_data(id, node_state(id), id == selected, node_side)
		b.position = c - b.custom_minimum_size / 2.0
		b.pressed.connect(func() -> void: node_pressed.emit(id))
		nodes[id] = b
	queue_redraw()


## How node `id` looks: "researched", "locked" (for good), "current" (under
## way), "ready" (can be researched, or only lacks the price), "not_yet".
func node_state(id: String) -> String:
	if research.has(id):
		return "researched"
	if research.locked.has(id):
		return "locked"
	if research.current == id:
		return "current"
	for c in research.conditions(id):
		if not c[1]:
			return "not_yet"
	return "ready"


## The arrows from `from_id`: left and right step through its tier (the next
## one that way, nothing past the end); up and down go to the other tier, to
## the one nearest across (straight over or under it if there is one). "": none.
func step_from(from_id: String, dir: Vector2) -> String:
	if not centres.has(from_id):
		return ""
	var from: Vector2 = centres[from_id]
	var best := ""
	var best_score := INF
	for id: String in centres:
		var d: Vector2 = (centres[id] as Vector2) - from
		var same_row := absf(d.y) < 1.0
		var score := INF
		if dir.y == 0.0 and same_row and d.x * dir.x > 0.0:
			score = absf(d.x)
		elif dir.y != 0.0 and not same_row and d.y * dir.y > 0.0:
			score = absf(d.x)
		if score < best_score:
			best_score = score
			best = id
	return best


## A row's centre: tier 1 (row 0) at the bottom.
func _row_y(row: int) -> float:
	var top := pad + 4.0 + node_side / 2.0
	return top if row == 1 else top + node_side + row_gap


## The lines (behind the nodes), the dotted line between the tiers, the halo.
func _draw() -> void:
	if research == null:
		return
	var r := research
	var y_mid := (_row_y(0) + _row_y(1)) / 2.0
	draw_dashed_line(Vector2(pad * 0.5, y_mid), Vector2(size.x - pad * 0.5, y_mid), divider, 2.0, 3.0)
	var half := node_side / 2.0
	var drawn_pairs := {}
	for id: String in centres:
		var a: Dictionary = Config.ADVANCEMENTS[id]
		var partner := str(a.get("excludes", ""))
		var paired := centres.has(partner)
		# A pair's bar, once for the pair.
		if paired and not drawn_pairs.has(partner):
			drawn_pairs[id] = true
			var p: Vector2 = centres[id]
			var q: Vector2 = centres[partner]
			var lit := r.has(id) or r.has(partner)
			draw_line(Vector2(minf(p.x, q.x) + half, p.y), Vector2(maxf(p.x, q.x) - half, p.y), line_on if lit else line_off, 4.0)
		# Its needs: from each group's top (a pair's: the bar's middle) to its
		# bottom (a pair's halves needing the same: one stem to their bar).
		var to: Vector2 = centres[id] + Vector2(0.0, half)
		if paired:
			if drawn_pairs.has(id) and _same_needs(id, partner):
				to = ((centres[id] as Vector2) + (centres[partner] as Vector2)) / 2.0
			elif _same_needs(id, partner):
				continue  # (the partner drew the stem)
		for g in Research.needs_groups(a.get("needs", [])):
			if not centres.has(g[0]):
				continue
			var from: Vector2 = centres[g[0]] - Vector2(0.0, half)
			if g.size() == 2 and centres.has(g[1]):
				from = ((centres[g[0]] as Vector2) + (centres[g[1]] as Vector2)) / 2.0
			var lit := g.any(func(n: String) -> bool: return r.has(n))
			draw_line(from, to, line_on if lit else line_off, 3.0, true)
	# The research under way: a golden pulse behind it.
	if centres.has(r.current):
		var c: Vector2 = centres[r.current]
		var t := fmod(Time.get_ticks_msec() / 1000.0, pulse) / pulse
		var glow := 0.5 + 0.5 * sin(t * TAU)
		for i in 8:
			var k := float(i) / 8.0
			draw_circle(c, half + 2.0 + (12.0 + 10.0 * glow) * (1.0 - k), Color(halo, (0.1 + 0.12 * glow) * (0.3 + k)))


# --- the layout ------------------------------------------------------------------------------

## Where each of `ids` (one category's) stands: {"pos": {id: Vector2(slot, row)},
## "width": slots}; row 0 is tier 1 (drawn at the bottom), row 1 tier 2. Each
## group of advancements joined by lines gets its own columns, in Config order;
## its wider row takes one slot per node (a pair's halves side by side), the
## other row stands over or under what it is joined to.
static func layout(ids: Array[String], gap := 0.25) -> Dictionary:
	var order: Array = Config.ADVANCEMENTS.keys()
	var sorted: Array[String] = ids.duplicate()
	sorted.sort_custom(func(a: String, b: String) -> bool: return order.find(a) < order.find(b))
	# The groups: joined by a need or an exclusion.
	var group := {}
	for id in sorted:
		group[id] = id
	var find := func(x: String) -> String:
		while group[x] != x:
			x = group[x]
		return x
	for id in sorted:
		var links: Array = Config.ADVANCEMENTS[id].get("needs", []).duplicate()
		if Config.ADVANCEMENTS[id].has("excludes"):
			links.append(Config.ADVANCEMENTS[id]["excludes"])
		for n: String in links:
			if group.has(n):
				group[find.call(n)] = find.call(id)
	var groups: Array[Array] = []
	var index := {}
	for id in sorted:
		var root: String = find.call(id)
		if not index.has(root):
			index[root] = groups.size()
			groups.append([])
		groups[index[root]].append(id)
	var pos := {}
	var x0 := 0.0
	for g in groups:
		var w := _layout_group(g, pos, x0)
		x0 += w + gap
	return {"pos": pos, "width": maxf(x0 - gap, 1.0)}


## Lays out one group from slot `x0`; returns its width in slots.
static func _layout_group(g: Array, pos: Dictionary, x0: float) -> float:
	var rows: Array[Array] = [[], []]
	for id: String in g:
		rows[int(Config.ADVANCEMENTS[id]["tier"]) - 1].append(id)
	var wide := 0 if rows[0].size() >= rows[1].size() else 1
	var other := 1 - wide
	var n := rows[wide].size()
	# The wide row: one slot each, a pair's halves together; tier 2 in the order
	# of what it needs.
	var units := _units(rows[wide])
	if wide == 1:
		var order: Array = Config.ADVANCEMENTS.keys()
		units.sort_custom(func(a: Array, b: Array) -> bool: return _mean_index(a, order) < _mean_index(b, order))
	var x := 0.0
	for u: Array in units:
		for id: String in u:
			pos[id] = Vector2(x0 + x, wide)
			x += 1.0
	# The other row: over or under its links in the wide row, kept apart.
	var others := _units(rows[other])
	var want := {}
	for u: Array in others:
		var xs: Array[float] = []
		for id: String in u:
			for link in _links(id, rows[wide]):
				xs.append((pos[link] as Vector2).x - x0)
		var mid := float(n)
		if not xs.is_empty():
			var sum := 0.0
			for v in xs:
				sum += v
			mid = sum / xs.size()
		want[u] = mid - (u.size() - 1) / 2.0
	others.sort_custom(func(a: Array, b: Array) -> bool: return float(want[a]) < float(want[b]))
	var left := -INF
	var placed: Array[float] = []
	for u: Array in others:
		var start := maxf(float(want[u]), left + 1.0)
		placed.append(start)
		left = start + u.size() - 1
	var width := float(n)
	if not others.is_empty():
		var over := left - (n - 1)
		var shift := minf(maxf(over, 0.0), maxf(placed[0], 0.0))
		for i in others.size():
			var u: Array = others[i]
			for k in u.size():
				pos[u[k]] = Vector2(x0 + placed[i] - shift + k, other)
		width = maxf(width, left - shift + 1.0)
	return width


## `row`'s advancements as units: a pair's halves together, the rest alone.
static func _units(row: Array) -> Array[Array]:
	var out: Array[Array] = []
	var seen := {}
	for id: String in row:
		if seen.has(id):
			continue
		seen[id] = true
		var partner := str(Config.ADVANCEMENTS[id].get("excludes", ""))
		if partner != "" and row.has(partner):
			seen[partner] = true
			out.append([id, partner])
		else:
			out.append([id])
	return out


## What `id` is joined to in `row` (the other tier): what it needs, or what needs it.
static func _links(id: String, row: Array) -> Array[String]:
	var out: Array[String] = []
	for other: String in row:
		if (Config.ADVANCEMENTS[id].get("needs", []) as Array).has(other) or (Config.ADVANCEMENTS[other].get("needs", []) as Array).has(id):
			out.append(other)
	return out


## The mean Config index of what a unit of tier 2 needs (its own, if nothing).
static func _mean_index(u: Array, order: Array) -> float:
	var sum := 0.0
	var count := 0
	for id: String in u:
		for n: String in Config.ADVANCEMENTS[id].get("needs", []):
			sum += order.find(n)
			count += 1
	return sum / count if count > 0 else float(order.find(u[0])) + order.size()


static func _same_needs(a: String, b: String) -> bool:
	var x: Array = Config.ADVANCEMENTS[a].get("needs", []).duplicate()
	var y: Array = Config.ADVANCEMENTS[b].get("needs", []).duplicate()
	x.sort()
	y.sort()
	return x == y
