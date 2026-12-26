class_name Construction
extends Node
## Construction orders: validation, placing paid sites, and the job queue
## that builders claim from (by priority: BuildQueueData, `claim`).

signal changed

var game: Game
## The village whose construction queue this is.
var village: Village
var queue: Array[Building] = []


func setup(p_village: Village) -> void:
	village = p_village
	game = village.game
	if not game.is_client:
		game.waves.wave_finished.connect(func(_n: int) -> void:
			for site in queue:
				site.interrupts = 0)


## A job joins the queue (its age counts from now).
func enqueue(b: Building) -> void:
	b.queued_at = game.clock
	b.interrupts = 0
	b.calm = 0.0
	queue.append(b)


## "" if `kind` can be placed with its anchor on `tile`, else the reason.
## `free`: a starting building, so no cost and no need for explored land.
func placement_error(kind: StringName, tile: Vector2i, free: bool = false) -> String:
	var spec := BuildingData.find(kind)
	var map := game.map
	for t in Building.footprint(tile, spec.size):
		if not map.in_bounds(t):
			return "Outside the map"
		if not free and not game.fog.is_explored_by(village.id, t):
			return "Unexplored land"
		if map.in_village(t) and not (game.scenario and game.scenario.spec.build_inside) and not (free and spec.inside):
			# Inside, only a 1x1 building the player orders, on a free tile
			# (docs/village-design.md §3.1).
			if spec.size != 1 or not spec.buyable or free:
				return "Must be outside the village walls"
			if map.is_village_path(t):
				return "Keep the village's paths free"
		if map.building_at(t) != null:
			return "Something is already built here"
		if game.scenario and game.scenario.kept_free.has(t):
			return "The %s stands here" % game.scenario.kept_free[t]
		if not map.buildable_at(t):
			return _unbuildable_reason(t)
		# The soil a farm needs is still the old zones' rule (desert terrain,
		# ZoneData.no_farms) until fertility decides it
		# (docs/TODO-map-model-plan.md 6e): beaches that farms may use today are
		# sand, which has no fertility.
		if spec.needs_soil and map.is_desert(t):
			return "Nothing grows in the desert"
		if spec.needs_soil and map.zone_data(t).no_farms:
			return "Nothing grows in the %s" % map.zone_data(t).display_name.to_lower()
		if map.near_crater(t):
			return "Too close to the volcano"
	if spec is MarketData:
		var err := _market_error(spec, tile)
		if err != "":
			return err
	if spec.solid and not _reachable_side(Building.footprint(tile, spec.size)):
		return "Nobody could get to it: keep a way free next to it"
	if not free and not village.economy.can_afford_cost(spec.cost):
		return "Not enough building material" if spec.cost.to_dict().keys() == ["materials"] else "Not enough resources"
	return ""


## Why `t` can't be built on (MapData.buildable_at is false there), for the
## player: what is in the way. Kept in step with MapData.buildable_at.
func _unbuildable_reason(t: Vector2i) -> String:
	var map := game.map
	if map.road_at(t):
		return "Can't build on the road"
	if map.has_blocking_tree(t):
		return "Trees are in the way"
	if map.level_at(t) >= 2:
		return "Mountains are in the way"
	if map.level_at(t) <= -2:
		return "A chasm is in the way"
	var structure := map.structure_at(t)
	if structure:
		return "The %s is in the way" % structure.display_name.to_lower()
	var fluid := map.fluid_at(t)
	if fluid:
		return "Water is in the way" if fluid.is_water() else "%s is in the way" % fluid.display_name
	return "Nothing can be built on %s" % map.ground_at(t).display_name.to_lower()


## The marketplace: one per village (its site counts), and a side of it on a road.
func _market_error(spec: BuildingData, tile: Vector2i) -> String:
	for b in village.buildings():
		if b.building_data() is MarketData:
			return "The village has a marketplace already"
	var foot := Building.footprint(tile, spec.size)
	for t in foot:
		for n in MapData.neighbors4(t):
			if not foot.has(n) and game.map.road_at(n):
				return ""
	return "A marketplace must touch a road"


func _reachable_side(footprint: Array[Vector2i]) -> bool:
	var pathing := game.world.pathing
	for t in footprint:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := t + Vector2i(dx, dy)
				if not footprint.has(n) and pathing.is_walkable(n) and pathing.can_reach(village.center, n):
					return true
	return false


## A claimed ruined watchtower becomes a devastated watchtower of ours, and
## its repair is ordered at once (`cost`: half a watchtower's price, as for
## any devastated one; docs/siege-design.md §4).
func restore_ruin(ruin: RuinedTower, cost: Cost) -> Building:
	if not village.economy.spend_cost(cost, "repairs"):
		return null
	var tile := ruin.tile
	var kind := ruin.building()
	var what := ruin.display_name().to_lower()
	game.world.remove_map_object(ruin)
	var b := _new_building(kind, tile, true)
	b.set_devastated(true)
	b.start_repair(cost)
	enqueue(b)
	village.events.info("A builder will restore the %s (%s)" % [what, cost.text()])
	village.sound("place")
	changed.emit()
	return b


## A new building of ours on the map: a site, or already `complete`.
func _new_building(kind: StringName, tile: Vector2i, complete: bool) -> Building:
	var b := BuildingData.find(kind).new_building()
	b.village = village
	b.setup(game, kind, tile, complete)
	game.world.add_building(b)
	return b


func place(kind: StringName, tile: Vector2i) -> Building:
	if placement_error(kind, tile) != "":
		return null
	var cost := BuildingData.find(kind).cost
	village.economy.spend_cost(cost, "buildings")
	var b := _new_building(kind, tile, false)
	enqueue(b)
	village.events.debug("place %s at %s for %s" % [b.label(), str(tile), cost.text()])
	village.sound("place")
	changed.emit()
	return b


## "" if the rebuilding of `hut` can be ordered now, else why not.
func rebuild_error(hut: Hut) -> String:
	if not hut.ruined or not hut.complete:
		return "Can't rebuild that now"
	if not village.economy.can_afford_cost(Hut.rebuild_cost()):
		return "Not enough building material"
	return ""


func order_rebuild(hut: Hut) -> bool:
	if rebuild_error(hut) != "":
		return false
	village.economy.spend_cost(Hut.rebuild_cost(), "buildings")
	hut.paid_share = Config.REPAIR_SHARE  # (a cancel refunds from what was paid)
	hut.start_rebuild()
	enqueue(hut)
	village.events.debug("order rebuilding %s" % hut.label())
	village.sound("place")
	changed.emit()
	return true


## Destroyed huts of this village not ordered for rebuilding yet, nearest to
## the centre first.
func ruined_huts() -> Array[Hut]:
	var out: Array[Hut] = []
	for b in village.huts():
		var h := b as Hut
		if h and h.ruined and h.complete:
			out.append(h)
	var c := Vector2(village.center)
	out.sort_custom(func(a: Hut, b: Hut) -> bool: return Vector2(a.tile).distance_to(c) < Vector2(b.tile).distance_to(c))
	return out


## Orders every destroyed hut rebuilt, as many as the building material pays
## for. Returns how many were queued.
func rebuild_all_huts() -> int:
	var n := 0
	for h in ruined_huts():
		if not order_rebuild(h):
			break
		n += 1
	return n


## Every repair the village could order now, most urgent first: damaged
## buildings (not the warehouse, which can't be repaired) and destroyed huts,
## by the build queue's bucket for a repair, then nearest the village centre.
func repair_jobs() -> Array[Building]:
	var out: Array[Building] = []
	for b in village.buildings():
		var h := b as Hut
		if h != null:
			if h.ruined and h.complete:
				out.append(b)
		elif not b is Warehouse and b.can_repair():
			out.append(b)
	var c := Vector2(village.center)
	var rank := {}
	for b in out:
		rank[b.get_instance_id()] = repair_bucket(b)
	out.sort_custom(func(a: Building, b: Building) -> bool:
		var ra: int = rank[a.get_instance_id()]
		var rb: int = rank[b.get_instance_id()]
		if ra != rb:
			return ra < rb
		return Vector2(a.tile).distance_to(c) < Vector2(b.tile).distance_to(c))
	return out


## Orders every repair of repair_jobs() the building material pays for, the
## most urgent first; one it can't afford is skipped, so what is left still
## pays for a cheaper one further down. Returns how many were queued and how
## many are left: Vector2i(queued, left).
func repair_all() -> Vector2i:
	var jobs := repair_jobs()
	var n := 0
	for b in jobs:
		var h := b as Hut
		var ordered := order_rebuild(h) if h != null else order_repair(b)
		if ordered:
			n += 1
	return Vector2i(n, jobs.size() - n)


## The best job for `builder` (Config.BUILD_QUEUE_*, BuildQueueData), claimed for it; or null.
## Only jobs within `max_dist` tiles of it (a builder going straight on from
## one job to the next). Only a builder (or the hero) picking a new job asks,
## also after fleeing; work under way is never taken away. `work_speed`: how
## fast it builds (the hero: slower). A job others already work on is joined
## only if that pays (worth_joining), except the last stand's: everyone goes.
func claim(builder: Civilian, max_dist := INF, work_speed := 1.0) -> Building:
	var from := Vector2(village.center) if builder.at_home else builder.grid_pos
	var me := builder.get_instance_id()
	var best: Building = null
	var best_key := []
	for site in queue:
		for k in site.builder_crew.keys():
			if not is_instance_id_valid(k):
				site.builder_crew.erase(k)  # (a builder gone without giving it back)
		if site.builder_crew.has(me) or site.unreachable_until > game.clock:
			continue
		var d := Vector2(site.tile).distance_to(from)
		if d > max_dist or in_danger(site) or not game.world.pathing.can_reach(village.center, site.work_tile()):
			continue
		var b := bucket(site)
		if site.has_builder() and not last_stand_job(site) and not worth_joining(site, d / maxf(builder.speed, 0.1), work_speed):
			continue
		var key := [b, 0 if site.work_fraction() > 0.0 else 1,
			d - (game.clock - site.queued_at) / 60.0 * Config.BUILD_QUEUE_AGE_TILES_PER_MIN]
		if best == null or key < best_key:
			best = site
			best_key = key
	if best != null:
		best.builder_crew[me] = work_speed
		village.events.debug("%s %s work on %s" % [builder.label(), "joins" if best.builder_crew.size() > 1 else "starts", best.label()])
		changed.emit()
	return best


## Does joining `site`'s builders save more time than the `walk` (seconds)
## there takes? What they leave undone by the time it arrives is shared from
## then on (docs/village-design.md §5 Builder).
static func worth_joining(site: Building, walk: float, work_speed: float) -> bool:
	var rate := maxf(site.builder_crew_speed(), 0.01)
	var left := site.work_left() - rate * walk
	if left <= 0.0:
		return false
	return left / rate - left / (rate + work_speed) > walk


## The town hall's repair during its last stand (the top bucket).
func last_stand_job(site: Building) -> bool:
	return site is TownHall and site.repairing and village.last_stand_left() >= 0.0


## A job's bucket (BuildQueueData.buckets; lower goes first), one lower
## while it is demoted (interrupted too often).
func bucket(site: Building) -> int:
	var stand := last_stand_job(site)
	var i := _bucket_of(job_type(site), site.kind, stand)
	if site.interrupts >= Config.BUILD_QUEUE_DEMOTE_AFTER and not stand:
		i = mini(i + 1, BuildQueueData.instance().buckets.size() - 1)
	return i


## The bucket `b`'s repair (a ruined hut's rebuild too) would go to if it were
## ordered now: how urgent it is.
func repair_bucket(b: Building) -> int:
	return _bucket_of("repair", b.kind, b is TownHall and village.last_stand_left() >= 0.0)


## What a job in the queue is: "teardown", "repair" (a ruined hut's rebuild
## too), "upgrade" or "build".
static func job_type(site: Building) -> String:
	if site.tearing_down:
		return "teardown"
	if site.repairing or (site is Hut and not site.complete):
		return "repair"
	if site.upgrading:
		return "upgrade"
	return "build"


## A visible enemy (one that scares villagers) near the job. Inside the walls
## is safe while no enemy has broken in (as for fleeing: Civilian.inside_walls).
func in_danger(site: Building) -> bool:
	var stand := site.work_tile()  # (where the builder works: a gate from inside)
	var vid := game.map.village_at(stand)
	if vid >= 0 and not game.siege.breached(vid):
		return false
	var r := Config.BUILD_QUEUE_DANGER_RADIUS
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or not e.scary() or e.grid_pos.distance_to(Vector2(stand)) > r:
			continue
		if game.fog.is_watched_by(village.id, e.current_tile()):
			return true
	return false


## `builder` gives the job back: `unreachable` (it can't get there: skipped
## for a while), `interrupted` (it fled: counts towards demotion).
func release(site: Building, builder: Civilian, unreachable: bool, interrupted := false) -> void:
	site.builder_crew.erase(builder.get_instance_id())
	if unreachable:
		site.unreachable_until = game.clock + Config.BUILD_QUEUE_UNREACHABLE_RETRY
	if interrupted:
		site.interrupts += 1
		site.calm = 0.0
		village.events.debug("%s interrupted (%d)" % [site.label(), site.interrupts])
	changed.emit()


## Demoted jobs come back once no enemy has been near them for a while.
func _process(delta: float) -> void:
	if game == null or game.is_client:
		return
	for site in queue:
		if site.interrupts < Config.BUILD_QUEUE_DEMOTE_AFTER:
			continue
		if _enemy_near(site):
			site.calm = 0.0
			continue
		site.calm += delta
		if site.calm >= Config.BUILD_QUEUE_DEMOTE_CALM:
			site.interrupts = 0
			village.events.debug("%s back to its priority" % site.label())


func _enemy_near(site: Building) -> bool:
	var r := Config.BUILD_QUEUE_DANGER_RADIUS
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if not e.dead and e.grid_pos.distance_to(Vector2(site.tile)) <= r:
			return true
	return false


## A tower or barracks: its next level, for building material and a builder's time.
func order_upgrade(tower: Building) -> bool:
	if not tower.can_upgrade() or not village.economy.spend_cost(tower.upgrade_cost(), "upgrades"):
		return false
	village.events.debug("order upgrade of %s to level %d for %s" % [tower.label(), tower.level + 1, tower.upgrade_cost().text()])
	tower.start_upgrade()
	enqueue(tower)
	village.sound("place")
	changed.emit()
	return true


## A repair: building material for the missing HP (Building.repair_cost),
## and a builder's time.
func order_repair(b: Building) -> bool:
	if not b.can_repair():
		return false
	var cost := b.repair_cost()
	if not village.economy.spend_cost(cost, "repairs"):
		return false
	village.events.debug("order repair of %s for %s" % [b.label(), cost.text()])
	b.start_repair(cost)
	enqueue(b)
	village.sound("place")
	changed.emit()
	return true


## A building of ours at 0 HP (docs/siege-design.md §3): it stops working at
## once. Units walk home, its worker is freed, rats leave a farm, an ordered
## upgrade is refunded. A repair under way goes on; so does a tear-down.
func on_devastated(b: Building, source: Node) -> void:
	if b.devastated:
		return
	if b.upgrading:
		var back := b.cancel_refund()
		queue.erase(b)
		village.economy.refund_cost(back, "upgrades")
		b.builder_crew.clear()
		b.cancel_upgrade()
	b.set_devastated(true)
	village.army.eject(b)
	if b is TownHall and (b as TownHall).bench != null:
		village.army.eject((b as TownHall).bench)  # (its bench's unit too)
	if b is Workplace:
		village.population.free_workplace(b)
	if b is Larder:
		(b as Larder).rats.clear()
	game.stats.count(village, "devastated")
	if b.barrier != null:
		game.stats.count(village, "devastated.barrier")  # (the Fortifications deeds)
	game.siege.on_devastated(b)
	var by := game.who(source) if source != null else "enemies"
	village.events.important("%s devastated by %s" % [b.label().capitalize(), by])
	village.toast("%s devastated!" % b.display_name(), UiTheme.THREAT)
	if b is TownHall:
		village.on_hall_devastated()
	if source is Enemy:
		(source as Enemy).on_devastated_target(b)  # (a raider's target: it goes on, or is gone)
	if village.is_local() and game.selected == b:
		game.select(b)  # (its panel changes)
	changed.emit()


## Marks a finished building for tear-down: it stops working at once (its
## units walk home, its worker is freed, a pending upgrade is refunded) and a
## builder comes to take it apart. Stoppable until then (stop_tear_down).
func order_tear_down(b: Building) -> bool:
	if not b.can_tear_down():
		return false
	if b.upgrading or b.repairing:
		cancel(b)
	village.events.debug("order tear-down of %s" % b.label())
	b.set_tearing_down(true)
	village.army.eject(b)
	if b is Workplace:
		village.population.free_workplace(b)
	if b is Larder:
		(b as Larder).rats.clear()
	enqueue(b)
	village.sound("place")
	changed.emit()
	return true


## Spares a building marked for tear-down: it works again as before. (Units
## that were sent away stay in the reserve; a free worker takes it up.)
func stop_tear_down(b: Building) -> void:
	if not b.tearing_down:
		return
	village.events.debug("stop tearing down %s" % b.label())
	queue.erase(b)
	b.builder_crew.clear()
	b.set_tearing_down(false)
	if b is Workplace:
		village.population.assign_worker(b, true)
	changed.emit()


func _torn_down(b: Building) -> void:
	if b is Market:
		(b as Market).clear_out()
	var back := b.teardown_refund()
	village.economy.add("materials", back, "teardown")
	game.stats.count(village, "torn_down")
	village.events.info("%s torn down: +%d materials" % [b.label().capitalize(), back])
	if village.is_local() and game.selected == b:
		game.deselect()
	game.world.remove_building(b)
	village.sound("build")
	changed.emit()


func complete(site: Building) -> void:
	queue.erase(site)
	site.builder_crew.clear()
	if site.complete and site.tearing_down:
		_torn_down(site)
		return
	if site.complete and site.repairing:
		var was_down := site.devastated
		site.finish_repair()
		game.stats.count(village, "repairs")
		game.siege.on_repaired(site)
		village.events.info("%s repaired" % site.label().capitalize())
		if was_down and site is Workplace:
			village.population.assign_worker(site, true)  # an idle farmer / forester takes it
		village.sound("build")
		changed.emit()
		return
	if site.complete and site.upgrading:
		site.finish_upgrade()
		village.events.info("%s upgraded to level %d" % [site.label(), site.level])
		village.sound("build")
		changed.emit()
		return
	site.finish()
	game.stats.count(village, "huts_rebuilt" if site is Hut else "built")
	game.world.refresh_building(site)
	village.events.info("%s %s" % [site.label(), "rebuilt" if site is Hut else "finished"])
	if site is Workplace:
		village.population.assign_worker(site, true)  # an idle farmer / forester takes it
	village.sound("build")
	changed.emit()


## After a load: everything it shows is back in place (SaveGame).
func notify_restored() -> void:
	changed.emit()


# --- starting buildings -----------------------------------------------------------------

## The free, finished buildings the level starts with (Game.start_buildings,
## normally Config.START_BUILDINGS):
## the farm and the worker camp (by the forest) on the nearest free spots
## near the village, or not at all where none fits (no room is kept for them
## on the map). Run before the villagers move in, who then take them.
func build_starting() -> void:
	for kind in game.start_buildings:
		var spot := _start_spot(kind)
		if spot == Vector2i(-1, -1):
			village.events.info("No room for a %s near the village: it starts without one" % BuildingData.find(kind).display_name.to_lower())
			continue
		var b := _new_building(kind, spot, true)
		village.events.debug("%s stands ready at %s (free at the start)" % [b.label(), str(spot)])
		game.fog.reveal(Vector2(spot), Config.START_BUILDING_REVEAL, village.id)


func _start_spot(kind: StringName) -> Vector2i:
	var fixed := Config.TUTORIAL_CAMP_TILE
	if kind == BuildingData.CAMP and game.tutorial_mode and fixed != Vector2i(-1, -1) and placement_error(kind, fixed, true) == "":
		return fixed
	# Anywhere near the village, not crowding a gate; a camp wants trees close by.
	var centre := village.center
	var candidates: Array = []
	var r := Config.START_BUILDING_RADIUS
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t := centre + Vector2i(dx, dy)
			if placement_error(kind, t, true) != "" or _next_to_gate(t) or _hidden(t):
				continue
			var score := Vector2(t).distance_to(Vector2(centre))
			if BuildingData.find(kind).by_forest:
				var trees := _trees_near(t, Config.START_FOREST_RADIUS)
				if trees < Config.START_FOREST_MIN_TREES:
					continue
				var edge_trees := _trees_near(t, Config.START_FOREST_EDGE_RADIUS)
				score -= (
					minf(trees, Config.START_FOREST_MAX_TREES) * Config.START_FOREST_TREE_BONUS
					+ edge_trees * Config.START_FOREST_EDGE_BONUS
				)
			candidates.append([score, t])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for c in candidates:  # (farms and camps don't block walking; just be reachable)
		if not game.world.pathing.find_path(centre, c[1]).is_empty():
			return c[1]
	return Vector2i(-1, -1)


## On screen right behind the village's walls (one row), its corner towers
## (two rows) or a tree, so they would hide it.
func _hidden(t: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		if game.world.is_tree(t + d):
			return true
	var r := village.rect
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var corner := (x == r.position.x or x == r.end.x - 1) and (y == r.position.y or y == r.end.y - 1)
			var ahead := (x + y) - (t.x + t.y)  # (half-tile rows in front of it)
			if absi((x - y) - (t.x - t.y)) <= 1 and ahead > 0 and ahead <= (4 if corner else 2):
				return true
	return false


func _next_to_gate(t: Vector2i) -> bool:
	for g in game.map.gates:
		if maxi(absi(g.x - t.x), absi(g.y - t.y)) <= Config.START_BUILDING_GATE_CLEARANCE:
			return true
	return false


func _trees_near(t: Vector2i, r: int) -> int:
	var n := 0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if game.world.is_tree(t + Vector2i(dx, dy)):
				n += 1
	return n


## "" if the work on `site` can be called off, else why not.
func cancel_error(site: Building) -> String:
	if not site.has_work():
		return "Nothing to cancel"
	# It would be ordered again at once (Village._order_hall_repair).
	if last_stand_job(site):
		return "The last stand's repair can't be called off"
	return ""


## Calls off a site, an ordered upgrade, a repair or a tear-down. Both a site
## and an upgrade give back what is left of what they cost: all of it while no
## builder has worked on it, nothing once it is nearly done
## (Building.refund_share).
func cancel(site: Building) -> void:
	if cancel_error(site) != "":
		return
	if site.tearing_down:
		stop_tear_down(site)
		return
	if site.complete and site.repairing:
		var repair_back := site.cancel_refund()  # (before cancel_repair clears the progress)
		queue.erase(site)
		village.economy.refund_cost(repair_back, "repairs")
		site.builder_crew.clear()
		site.cancel_repair()
		village.events.info("Repair of %s called off: %s" % [site.label(), _back_text(repair_back)])
		changed.emit()
		return
	if site.complete and site.upgrading:
		var upgrade_back := site.cancel_refund()  # (before cancel_upgrade clears the progress)
		queue.erase(site)
		village.economy.refund_cost(upgrade_back, "upgrades")
		site.builder_crew.clear()
		site.cancel_upgrade()
		village.events.info("Upgrade of %s called off: %s" % [site.label(), _back_text(upgrade_back)])
		changed.emit()
		return
	queue.erase(site)
	site.builder_crew.clear()  # (a cancelled hut stays on the map: it must be claimable again)
	var back := site.cancel_refund()
	village.economy.refund_cost(back, "buildings")
	village.events.info("%s cancelled: %s" % [site.label().capitalize(), _back_text(back)])
	if site is Hut:
		(site as Hut).cancel_rebuild()
		if village.is_local() and game.selected == site:
			game.select(site)  # (a ruin again: its panel changes)
	else:
		game.world.remove_building(site)  # (which deselects it, if it was the selection)
	changed.emit()


## What a cancel gave back, for the log.
func _back_text(back: Cost) -> String:
	return "%s back" % back.text() if not back.is_zero() else "too far along, nothing back"


## The first bucket that takes `job` on a building of `kind` (the last one,
## which takes anything, if none does); `stand`: the town hall's repair
## during its last stand.
func _bucket_of(job: String, kind: StringName, stand: bool) -> int:
	var buckets := BuildQueueData.instance().buckets
	for j in buckets.size():
		var b := buckets[j]
		if b.last_stand and not stand:
			continue
		if b.takes(job, kind):
			return j
	return buckets.size() - 1
