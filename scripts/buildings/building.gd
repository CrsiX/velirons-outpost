class_name Building
extends Node2D
## Base for everything placed on the tile grid. A building is either a
## construction site (complete == false, worked on by builders) or finished.

## Tear-down bars count down in this colour.
const TEARDOWN_COLOR := Color("a8553a")

## Number within its kind (see label()), given when it is added to the world.
var uid := 0
var game: Game
## Owner. Set before setup(); the village's systems handle everything for it.
var village: Village:
	set(v):
		if village != null:
			village.on_buildings_changed()
		village = v
		if village != null:
			village.on_buildings_changed()
## A piece of a village of the map nobody plays (MapData.abandoned): built
## with no owner, never rebuilt (docs/map-editor-design.md). Set before
## setup() by World, and on a co-op client by the Replicator; not saved (World
## builds those pieces from the map again on a load).
var abandoned := false
## Id that commands use to name this building (Game.register).
var nid := 0
var kind: StringName = &""
## Anchor tile. For odd-sized footprints this is the centre tile.
var tile := Vector2i.ZERO
var size := 1
var complete := true
var progress := 0.0
var build_time := 1.0
## What a village piece (wall, gate, wall tower, hut) is made of
## (a data/piece_materials/ id; material()): its look, and for walls, gates
## and wall towers its HP, costs and times. Everything else is "stone"
## (factor 1). Set before setup().
var made_of := &"stone"
## Its builder crew: the builders (and the hero) working on this job now
## (docs/village-design.md §5 Builder), instance id -> work speed (1: a
## builder; the hero builds more slowly). Their progress adds up
## (Construction.claim).
var builder_crew: Dictionary[int, float] = {}
## Its job in the build queue (Construction.claim): when it was queued
## (Game.clock), how often builders fled from it, and for how long no enemy
## has been near it since.
var queued_at := 0.0
var interrupts := 0
var calm := 0.0
## Until when (Game.clock) builders skip it: one found no way there
## (Construction.release). Not saved: after a load every job is tried anew.
var unreachable_until := -INF
## Share of the kind's listed price that was really paid for the construction
## under way.
var paid_share := 1.0
## Level (towers, barracks, gates and walls level up; the rest stay at 1).
var level := 1
## HP (docs/siege-design.md): enemies wear it down, it never heals by itself;
## at 0 the building is devastated and does nothing until it is repaired.
var hp := 1.0
var devastated := false
## A repair ordered (a builder's job, like an upgrade): the HP it gives back
## and what it cost (refunded in part when cancelled).
var repairing := false
var repair_progress := 0.0
var repair_time := 1.0
var repair_hp := 0.0
var repair_paid := Cost.new()
## Builder work on a finished building (e.g. a tower upgrade). The building
## keeps working normally meanwhile.
var upgrading := false
var upgrade_progress := 0.0
var upgrade_time := 1.0
## Marked for tear-down (a builder's job, see Construction.order_tear_down):
## the building stops working at once; when the work is done it is removed
## and a share of its building material comes back.
var tearing_down := false
var teardown_progress := 0.0
var sprite: Sprite2D
## In front of the selection and hiding it: drawn see-through, picked last.
var see_through := false
## Did the last draw show the HP bar (set by `_draw_bars`)?
var hp_bar_shown := false
## Its part of the village's defence ring (BarrierPart), made in setup() when
## its data says `barrier`; null for every other building.
var barrier: BarrierPart = null
## Heaps of rubble over a devastated building without ruin art of its own.
var _rubble: Sprite2D
## The hit flash still fading; a new hit replaces it rather than stacking tweens.
var _flash_tween: Tween


## Tiles covered by a `size` x `size` building anchored on `anchor`. Odd sizes
## are centred on the anchor; even sizes extend right/down from it.
static func footprint(anchor: Vector2i, p_size: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-(p_size - 1) / 2, p_size / 2 + 1):
		for dx in range(-(p_size - 1) / 2, p_size / 2 + 1):
			out.append(anchor + Vector2i(dx, dy))
	return out


## World position of a building's visual centre (between tiles for even sizes).
static func anchor_world(anchor: Vector2i, p_size: int) -> Vector2:
	var half := 0.5 if p_size % 2 == 0 else 0.0
	return Iso.to_world(Vector2(anchor) + Vector2(half, half))


func setup(p_game: Game, p_kind: StringName, p_tile: Vector2i, p_complete: bool) -> void:
	game = p_game
	kind = p_kind
	tile = p_tile
	complete = p_complete
	var d := building_data()
	if d:
		size = d.size
	build_time = (d.build_time if d else 1.0) * material_factor()
	hp = max_hp()
	if d and d.barrier:
		barrier = BarrierPart.new(self)
		add_child(barrier)
	position = Building.anchor_world(tile, size)
	add_to_group(Groups.OBSERVERS)
	_build_visuals()
	refresh()


func has_builder() -> bool:
	return not builder_crew.is_empty()


## The work its builders do together per second.
func builder_crew_speed() -> float:
	var sum := 0.0
	for k: int in builder_crew:
		sum += builder_crew[k]
	return sum


## Seconds of one builder's work left on the job under way.
func work_left() -> float:
	if not complete:
		return maxf(build_time - progress, 0.0)
	if tearing_down:
		return maxf(teardown_time() - teardown_progress, 0.0)
	if repairing:
		return maxf(repair_time - repair_progress, 0.0)
	return maxf(upgrade_time - upgrade_progress, 0.0)


func tiles() -> Array[Vector2i]:
	return Building.footprint(tile, size)


## Its kind's data (data/buildings/<kind>.tres); null for a kind without
## any (the town hall's bench, map objects).
func building_data() -> BuildingData:
	return BuildingData.find(kind)


## Sets the level read back from a save or given by a scenario, held to the
## levels its kind has (a table may have been shortened since): a warning when
## it is out of them.
func restore_level(lv: int) -> void:
	var d := building_data()
	var top := d.level_count() if d else 1
	level = clampi(lv, 1, top)
	if level != lv:
		push_warning("%s: level %d is out of its kind's 1-%d, set to %d" % [label(), lv, top, level])


func display_name() -> String:
	var d := building_data()
	return d.display_name if d else kind.capitalize()


## Its name in running text: "watchtower", "gate" (not "village gate").
func noun() -> String:
	return display_name().to_lower().trim_prefix("village ")


## Log name, numbered per kind: "watchtower 2", "farm 1", "hut 4".
func label() -> String:
	return "%s %d" % [noun(), uid]


## Blocks civilian movement? Sites never do, so builders can walk onto them,
## nor devastated buildings.
func is_solid() -> bool:
	return complete and not devastated and is_solid_when_complete()


## Tile a builder stands on while working (and units step on and off a
## tower from): the free tile next to it nearest the village that can be
## reached from there. Trees can cut off the nearest one.
func work_tile() -> Vector2i:
	if not is_solid_when_complete():
		return tile
	var pathing := game.world.pathing
	var home: Vector2i = village.center if village else Config.VILLAGE_CENTER
	var best := tile
	var best_d := INF
	var reached := false
	for t in neighbour_tiles():
		if not pathing.is_walkable(t):
			continue
		var ok := pathing.can_reach(home, t)
		var d := Vector2(t).distance_to(Vector2(home))
		if (ok and not reached) or (ok == reached and d < best_d):
			reached = ok
			best_d = d
			best = t
	return best


## Tiles around the footprint (8-connected), not in it.
func neighbour_tiles() -> Array[Vector2i]:
	var own := tiles()
	var out: Array[Vector2i] = []
	for t in own:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := t + Vector2i(dx, dy)
				if not own.has(n) and not out.has(n):
					out.append(n)
	return out


## Blocks its tiles once finished (its data's `solid`).
func is_solid_when_complete() -> bool:
	var d := building_data()
	return d != null and d.solid


# --- surveillance (Groups.OBSERVERS) -------------------------------------------

## Finished buildings watch BUILDING_SIGHT + size / 2 (whole tiles) around their anchor tile.
func sight_radius() -> float:
	return Config.BUILDING_SIGHT + size / 2 if complete and not devastated else 0.0


func sight_center() -> Vector2:
	return Vector2(tile)


## How far around explore_center() the building explores the fog (turns black
## into known land) besides watching: nothing, except a manned tower, a working
## light stone and a manned barracks (docs/village-design.md §9).
func explore_radius() -> float:
	return 0.0


func explore_center() -> Vector2:
	return sight_center()


## Finished, standing and not being torn down: the building does its job.
func working() -> bool:
	return complete and not tearing_down and not devastated


func has_work() -> bool:
	return not complete or upgrading or tearing_down or repairing


func work_fraction() -> float:
	if not complete:
		return clampf(progress / build_time, 0.0, 1.0)
	if tearing_down:
		return clampf(teardown_progress / teardown_time(), 0.0, 1.0)
	if repairing:
		return clampf(repair_progress / repair_time, 0.0, 1.0)
	return clampf(upgrade_progress / upgrade_time, 0.0, 1.0)


## Advance construction (or a tear-down, a repair or an upgrade). Returns true once done.
func add_progress(dt: float) -> bool:
	queue_redraw()
	if not complete:
		progress += dt
		return progress >= build_time
	if tearing_down:
		teardown_progress += dt
		return teardown_progress >= teardown_time()
	if repairing:
		repair_progress += dt
		return repair_progress >= repair_time
	upgrade_progress += dt
	return upgrade_progress >= upgrade_time


# --- HP, devastation and repairs (docs/siege-design.md) -------------------------------------

## Max HP at its level (its data's hp, times its material's factor).
func max_hp() -> float:
	return hp_at(level)


## Max HP at level `lv`.
func hp_at(lv: int) -> float:
	var d := building_data()
	return (d.hp_at(lv) if d else 1.0) * material_factor()


## What it is made of (made_of's data).
func material() -> PieceMaterialData:
	return PieceMaterialData.find(made_of)


## Its material's factor on HP, costs and times.
func material_factor() -> float:
	var d := building_data()
	return material().factor if d and d.material_scaled else 1.0


## The colour its banner cloth wears (Village.banner_tint; Art.apply's `tint`).
func banner_tint() -> Color:
	return village.banner_tint() if village else Color.TRANSPARENT


## Its art name `art` in its material: "wall_2" -> "wood_wall_2".
func material_art(art: String) -> String:
	return material().art_name(art)


func hp_share() -> float:
	return clampf(hp / max_hp(), 0.0, 1.0)


## Can enemies hurt it now? Finished, standing, owned (not a ruin nobody
## plays), and not in the title backdrop; the co-op host decides.
func can_be_hurt() -> bool:
	return complete and not devastated and village != null and not game.backdrop and not game.is_client


## Its defence class's id (data/defense_classes/): walls, gates and wall
## towers by their material, everything else by its kind.
func defense() -> StringName:
	var d := building_data()
	if d and d.material_scaled:
		return material().defense
	return d.defense if d and d.defense != &"" else &"civilian"


## Its defence class (defense()).
func defense_class() -> DefenseClassData:
	return DefenseClassData.find(defense())


## Damage from an enemy (`source`), scaled by its defence class for the
## blow's `category` (docs/siege-design.md §2b). At 0 HP the building is
## devastated (Construction.on_devastated).
func take_damage(amount: float, source: Node = null, category := Damage.Category.PURE) -> void:
	amount *= defense_class().resist.factor(category)
	if amount <= 0.0 or not can_be_hurt():
		return
	var before := hp
	hp = maxf(hp - amount, 0.0)
	game.siege.on_damaged(self, source, before - hp)
	if category == Damage.Category.MELEE and barrier != null:
		barrier.strike_back(source)
	queue_redraw()
	if sprite:
		if _flash_tween != null:
			_flash_tween.kill()
		_flash_tween = create_tween().set_parallel()
		for s: Sprite2D in [sprite, Art.flag_of(sprite)]:
			if s:
				s.self_modulate = Config.HIT_FLASH_BUILDING
				_flash_tween.tween_property(s, "self_modulate", Color.WHITE, Config.HIT_FLASH_BUILDING_TIME)
	if hp <= 0.0:
		village.construction.on_devastated(self, source)


## Devastated or standing again: its look, its solidity, and the siege field.
func set_devastated(on: bool) -> void:
	devastated = on
	if on:
		hp = 0.0
	refresh()
	_update_ruin_look()
	if game.world:
		game.world.refresh_building(self)


## Kinds with ruin art of their own (towers, walls, gates) show it in refresh();
## the rest are darkened, with rubble on top.
func has_ruin_art() -> bool:
	return false


func _update_ruin_look() -> void:
	var show := devastated and not has_ruin_art()
	if show and _rubble == null:
		_rubble = Art.sprite("rubble")
		_rubble.scale *= 0.7 + 0.45 * (size - 1)
		add_child(_rubble)
	if _rubble:
		_rubble.visible = show
	_update_tint()


func _update_tint() -> void:
	modulate = tint()


## The colour it is drawn in: dimmed while torn down, darkened while
## devastated (without ruin art), see-through while it hides the selection.
func tint() -> Color:
	var c := Color.WHITE
	if devastated and not has_ruin_art():
		c = Color(0.5, 0.46, 0.43)
	if tearing_down:
		c.a = 0.6
	if see_through:
		c.a *= Config.PICK_SEE_THROUGH_ALPHA
	return c


## Missing share of its HP (0: whole).
func missing_share() -> float:
	return 1.0 - hp_share()


## Can a repair be ordered? Finished, hurt, nothing else under way.
func can_repair() -> bool:
	return complete and village != null and not repairing and not upgrading and not tearing_down and missing_share() > 0.0


## Building material for a repair: REPAIR_SHARE of what was spent on it,
## times the missing share of its HP (rounded up, at least 1).
func repair_cost() -> Cost:
	if missing_share() <= 0.0:
		return Cost.new()
	var off := minf(0.9, village.adv_bonus("repair_cost") + village.relic_bonus("repair_cost")) if village else 0.0  # (Cheaper repairs, a Mason's seal)
	var full := materials_spent() * Config.REPAIR_SHARE * missing_share()
	return Cost.make(0, 0, maxi(1, ceili(full * (1.0 - off) - 0.0001)))


func start_repair(cost: Cost) -> void:
	repairing = true
	repair_progress = 0.0
	repair_hp = max_hp() - hp
	repair_time = maxf(build_time * Config.REPAIR_TIME_SHARE * missing_share(), 0.5)
	repair_paid = cost
	queue_redraw()


## The repair is done: back the HP that was paid for; standing again.
func finish_repair() -> void:
	repairing = false
	hp = minf(max_hp(), hp + repair_hp)
	repair_hp = 0.0
	repair_paid = Cost.new()
	if devastated and hp > 0.0:
		set_devastated(false)
	refresh()
	queue_redraw()


func cancel_repair() -> void:
	repairing = false
	repair_progress = 0.0
	repair_hp = 0.0
	repair_paid = Cost.new()
	queue_redraw()


## One level up (an upgrade finished): the max HP grows, and so does its HP.
func gain_level() -> void:
	var before := max_hp()
	level += 1
	if not devastated:
		hp += max_hp() - before


## Does it level up by an ordered upgrade (the `upgrade_tower` command; a
## builder's job)? Those that do override this and have `max_level`,
## `can_upgrade` and `upgrade_cost`.
func is_upgradable() -> bool:
	return false


## Nothing else under way: an upgrade can be ordered (with levels left).
func free_for_work() -> bool:
	return working() and not upgrading and not repairing


# --- cancelling a site or an ordered upgrade ----------------------------------------------

## What was paid for the construction under way.
func paid_cost() -> Cost:
	if not BuildingData.is_building(kind):
		return Cost.new()
	return building_data().cost.share_up(paid_share)


## Share of what was paid that cancelling gives back, for a site and for an
## ordered upgrade alike: all of it while no builder has worked on it, falling
## off evenly with the work done, and none of it by the time it is finished.
func refund_share() -> float:
	if tearing_down or (complete and not upgrading and not repairing):
		return 0.0
	return 1.0 - work_fraction()


## Resources cancelling gives back right now: what is left of the site's
## price, or of the ordered upgrade's.
func cancel_refund() -> Cost:
	var paid := paid_cost()
	if complete:
		paid = repair_paid if repairing else pending_upgrade_cost()
	return paid.share_down(refund_share())


# --- tear-down ---------------------------------------------------------------------------

## Buildings a player places can be torn down (not village huts: the data's
## `can_tear_down`).
func can_tear_down() -> bool:
	var d := building_data()
	return complete and not tearing_down and d != null and d.can_tear_down


## A builder's time to tear it down: a share of its build time.
func teardown_time() -> float:
	return build_time * Config.TEARDOWN_TIME_SHARE


## Building material spent on it: its price plus paid upgrades (override).
## The village's pieces count their price too (data/buildings/), never paid.
func materials_spent() -> int:
	var d := building_data()
	return material().scaled_cost(d.cost).materials if d else 0


## What a finished tear-down gives back: a share of the material spent on
## it, scaled by its HP (a devastated building gives nothing back).
func teardown_refund() -> int:
	return floori(materials_spent() * Config.TEARDOWN_REFUND * hp_share() + 0.0001)


## Marked for / spared from tear-down: subclasses stop their work here (the
## units and workers are sent away by Construction).
func set_tearing_down(on: bool) -> void:
	tearing_down = on
	teardown_progress = 0.0
	_update_tint()
	refresh()


## Override: apply a finished upgrade.
func finish_upgrade() -> void:
	upgrading = false
	queue_redraw()


## Override: undo an ordered upgrade (the cost is refunded by Construction).
func cancel_upgrade() -> void:
	upgrading = false
	upgrade_progress = 0.0
	queue_redraw()


## Override: cost refunded when an ordered upgrade is cancelled (nothing: zero).
func pending_upgrade_cost() -> Cost:
	return Cost.new()


func finish() -> void:
	complete = true
	progress = build_time
	hp = max_hp()
	refresh()
	var tw := create_tween()
	scale = Vector2(1.08, 0.92)
	tw.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Override: create sprites.
func _build_visuals() -> void:
	pass


## Override: update sprites for the current state.
func refresh() -> void:
	queue_redraw()


## Override: info panel content. Returns {title, lines: Array[String], actions: Array[Dictionary]}.
func info() -> Dictionary:
	var lines: Array[String] = []
	var actions: Array[Dictionary] = []
	if not complete:
		lines.append("Construction site: %d%%" % int(100.0 * progress / build_time))
		lines.append(_builder_crew_text())
		add_cancel_action(lines, actions, "Cancel")
	elif tearing_down:
		lines.append("Tearing down: %d%%" % int(100.0 * work_fraction()))
		lines.append(_builder_crew_text())
		lines.append(Cost.dict_icons({"materials": teardown_refund()}) + " back when it's done")
		actions.append({"label": "Stop tear-down", "action": func() -> void: game.command("stop_tear_down", {"building": nid})})
	var title := display_name()
	if complete and devastated:
		title = "Devastated %s" % display_name()
	return {"title": title, "lines": lines, "actions": actions}


## The HP line and the repair (or its progress) for a finished building's
## panel, at the top of its lines; a devastated one says so instead of its HP.
func add_hp_info(lines: Array[String], actions: Array[Dictionary]) -> void:
	if not complete or village == null:
		return
	var top: Array[String] = []
	if devastated:
		top.append(_devastated_line())
	else:
		top.append("{hp} %d / %d" % [ceili(hp), roundi(max_hp())])
	if repairing:
		top.append("Repairing: %d%% (%s)" % [int(100.0 * work_fraction()), _builder_crew_text().to_lower()])
		if can_cancel_repair():
			add_cancel_action(top, actions, "Cancel repair")
	elif can_repair() and not tearing_down:
		var cost := repair_cost()
		actions.append({
			"label": "Repair (%s)" % cost.icons(),
			"disabled": not village.economy.can_afford_cost(cost),
			"action": func() -> void: game.command("repair", {"building": nid}),
		})
	for i in top.size():
		lines.insert(i, top[i])


## Override: what its panel says in place of the HP while it is devastated.
func _devastated_line() -> String:
	return "Devastated: it does nothing until it is repaired."


## Override: whether its panel offers to call off a repair under way.
func can_cancel_repair() -> bool:
	return true


## Who works on its job: "Builder at work", "3 builders at work", "Waiting for a builder".
func _builder_crew_text() -> String:
	match builder_crew.size():
		0: return "Waiting for a builder"
		1: return "Builder at work"
	return "%d builders at work" % builder_crew.size()


## Calling off the work under way (a site, or an ordered upgrade: `what` names
## it on the button), saying what is left of its price to come back.
func add_cancel_action(lines: Array[String], actions: Array[Dictionary], what: String) -> void:
	var back := cancel_refund()
	var press := func() -> void: game.command("cancel_site", {"building": nid})
	if back.is_zero():
		lines.append("Too far along to get anything back")
		actions.append({"label": what, "action": press})
		return
	lines.append("%s back if you cancel now" % back.icons())
	actions.append({"label": "%s (+%s)" % [what, back.icons()], "action": press})


## The panel's last action: tearing it down (after the building's own ones).
func add_tear_down_action(d: Dictionary) -> void:
	if not can_tear_down():
		return
	var actions: Array[Dictionary] = d["actions"]
	actions.append({
		"label": "Tear down (+%s)" % Cost.dict_icons({"materials": teardown_refund()}),
		"action": func() -> void: game.command("tear_down", {"building": nid}),
	})


# --- picking (Config.PICK_*) ----------------------------------------------------------------

## The sprites that make up its picture on the map: its shown child sprites.
func pick_sprites() -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for c in get_children():
		if c is Sprite2D and (c as Sprite2D).visible and (c as Sprite2D).texture != null:
			out.append(c)
	return out


## Whether an opaque pixel of its picture is at `world_pos`.
func covers(world_pos: Vector2) -> bool:
	for s in pick_sprites():
		if s.is_pixel_opaque((transform * s.transform).affine_inverse() * world_pos):
			return true
	return false


## The world rect its picture fills (empty without one).
func art_rect() -> Rect2:
	var r := Rect2()
	for s in pick_sprites():
		var sr: Rect2 = (transform * s.transform) * s.get_rect()
		r = sr if not r.has_area() else r.merge(sr)
	return r


## Drawn see-through: it hides what is selected (World.show_through).
func set_see_through(on: bool) -> void:
	if see_through != on:
		see_through = on
		_update_tint()


func _draw() -> void:
	_draw_bars()


## The work progress bar, a kind's own bar (`own_bar_fraction`: the town
## hall's research) and the HP bar (hurt), stacked downwards from `_bar_y` in
## that order, each only when it shows (a kind that draws itself differently,
## like the stall, still calls it).
func _draw_bars() -> void:
	var y := _bar_y()
	hp_bar_shown = false
	if has_work():
		_draw_bar(y, 7.0, bar_fraction(), work_color())
		y += 11.0
	var own := own_bar_fraction()
	if own >= 0.0:
		_draw_bar(y, 7.0, own, own_bar_color())
		y += 11.0
	if complete and not devastated and hp < max_hp() and village != null:
		var share := hp_share()
		hp_bar_shown = true
		_draw_bar(y, 5.0, share, Color("5fbf4a") if share >= 0.5 else (Color("e0c040") if share >= 0.25 else Color("d04a3a")))


## One bar over the building: framed, `fraction` of it filled with `col`.
func _draw_bar(y: float, height: float, fraction: float, col: Color) -> void:
	var w := 60.0
	var r := Rect2(-w / 2.0, y, w, height)
	draw_rect(r.grow(2.0), Color("15110d"))
	draw_rect(r, Color("3a2e22"))
	draw_rect(Rect2(r.position, Vector2(w * clampf(fraction, 0.0, 1.0), height)), col)


## A bar of the kind's own between the work bar and the HP bar: its fill
## (0..1), or below 0 for none. The town hall shows its research here.
func own_bar_fraction() -> float:
	return -1.0


## The colour of that bar.
func own_bar_color() -> Color:
	return Color.WHITE


## Progress bar fill: a tear-down empties it.
func bar_fraction() -> float:
	return 1.0 - work_fraction() if tearing_down else work_fraction()


## Progress bar colour: construction, upgrade, or (counting down) tear-down.
func work_color() -> Color:
	if not complete:
		return Color("c9a24a")
	if repairing and not tearing_down:
		return Color("6fc2a8")
	return TEARDOWN_COLOR if tearing_down else Color("8fb8e0")


## Height of the work progress bar above the anchor.
func _bar_y() -> float:
	return -78.0
