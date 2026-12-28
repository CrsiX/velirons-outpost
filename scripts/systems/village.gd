class_name Village
extends Node
## One player's village and everything that belongs to it: economy, villagers,
## construction queue, army, hero and event log. Buildings, villagers, units
## and elementals know their village (`village`) and use its systems, never
## someone else's. Single player has one village; co-op has one per
## player (docs/multiplayer-design.md). The map, waves, corpses, fog and
## pathing are shared and stay on Game.


const HERO_SCRIPT := preload("res://scripts/units/hero.gd")

var game: Game
## 0-based player / village number.
var id := 0
var village_name := "Veliron's Outpost"
var color := Color("c9a24a")
## Village centre tile: the middle of the path cross (where villagers live,
## enemies head for and the hero waits).
var center := Config.VILLAGE_CENTER
## Its walled block, gates and the edge road tiles its own wave comes from (all
## from the map, see apply_map).
var rect := Rect2i(Config.VILLAGE_ORIGIN, Vector2i.ONE * (2 * Config.VILLAGE_HALF + 1))
var gates: Array[Vector2i] = []
var home_spawns: Array[Vector2i] = []

var economy: Economy
var population: Population
var construction: Construction
var army: Army
var research: Research
## Equipment the hero isn't wearing (docs/items-design.md §4).
var armoury: Armoury
var events: EventLog
var hero: Hero
## No villagers left, or its town hall has fallen (see update_fallen).
var fallen := false
## The last stand (docs/village-design.md §3b): game seconds left to repair the
## devastated town hall to full HP (-1: none running). `stand_retry`: it is a
## fallen co-op village's second chance (the longer countdown). `hall_lost`:
## the hall fell (a countdown ran out, or it was devastated with nobody
## left): the village has fallen until the hall is back at full HP.
## `no_more_stands`: a second chance failed: no new countdown until then.
var last_stand := -1.0
var stand_retry := false
var hall_lost := false
var no_more_stands := false
## Its hall has fallen and nobody was left at some point since: a villager
## coming back may start the second chance (§3b step 4). A village that fell
## with people alive gets none until it empties and fills again.
var stand_emptied := false
## The last stand's repair waits for building material (the warning says so).
var stand_unpaid := false
var _hall: TownHall
## The village-wide and map-wide relics it has (RelicData ids, duplicates kept:
## each counts once; docs/items-design.md §7). They take room in the armoury.
var relics: Array[StringName] = []
## Co-op client: the other players' items it can buy (Market.offers_for, from the host).
var net_offers: Array[Dictionary] = []
## Game.clock when this player last asked the others for goods (host; not
## saved: it only spaces the asks, MarketData.demand_cooldown).
var demand_at := -INF
## Campaign items it holds (items with ItemData.campaign: the First King's Hand),
## brought home as a treasure's "item" or given by the scenario
## (Scenario.campaign_items). Never in the armoury.
var items: Array[StringName] = []
## Corpses brought home so far (by gatherers or the hero).
var corpses_delivered := 0
## Its part of World.buildings, kept for buildings() until one comes, goes or
## changes owner.
var _buildings: Array[Building] = []
var _buildings_stale := true


## Creates the (not yet set up) systems as child nodes. Call before the world
## is built, so its buildings can be given this village as owner.
func create(p_game: Game, p_id: int, p_name: String, p_color: Color) -> void:
	game = p_game
	id = p_id
	village_name = p_name
	color = p_color
	name = "Village%d" % id
	events = EventLog.new()
	events.name = "Events"
	add_child(events)
	economy = Economy.new()
	economy.name = "Economy"
	add_child(economy)
	construction = Construction.new()
	construction.name = "Construction"
	add_child(construction)
	population = Population.new()
	population.name = "Population"
	add_child(population)
	army = Army.new()
	army.name = "Army"
	add_child(army)
	research = Research.new()
	research.name = "Research"
	add_child(research)
	armoury = Armoury.new()
	armoury.name = "Armoury"
	armoury.village = self
	add_child(armoury)


## Which of Config.VILLAGE_COLORS it wears (the art of its carts and wagons is
## drawn once per colour); a colour not in the list falls back to its number.
func color_slot() -> int:
	var i := Config.VILLAGE_COLORS.find(color)
	return i if i >= 0 else id % Config.VILLAGE_COLORS.size()


## The colour its banner cloth wears (docs/village-design.md §12): transparent
## (the art's own crimson) in a game with one village, else its colour, as the
## hero's art does (Hero.art_name).
func banner_tint() -> Color:
	return color if game.villages.size() > 1 else Color.TRANSPARENT


## Sum of a bonus over the village-wide relics this village has, each kind once
## (a RelicData effect: "food", "revive"...; Relics.bonus).
func relic_bonus(effect: StringName) -> float:
	return Relics.bonus(self, effect)


# --- advancements (docs/advancements-design.md; Research) -----------------------------------

## The sum of advancement share `effect` this village has researched (an
## AdvancementData effect: "food", "drill"...; Research.bonus; 0: none).
func adv_bonus(effect: StringName) -> float:
	return research.bonus(effect) if research else 0.0


## The advancement it researched that has `effect` (an AdvancementData field
## set; Research.first_with), else null.
func adv_with(effect: StringName) -> AdvancementData:
	return research.first_with(effect) if research else null


## Its town hall while it is a home (the advancement Hall quarters, a working
## hall), else null.
func hall_home() -> TownHall:
	var h := town_hall()
	if h == null or not h.working() or adv_with(&"hall_home") == null:
		return null
	return h


## How much farther its towers reach (watchtowers, wall towers, the hall's
## post): relics and the advancement Raised platforms add up.
func tower_range_factor() -> float:
	return 1.0 + relic_bonus("tower_range") + adv_bonus("tower_range")


## The highest level its walls, gates, wall towers and watchtowers may reach.
func max_piece_level() -> int:
	var lv := Config.PIECE_BASE_MAX_LEVEL
	if research:
		for a in research.researched():
			lv = maxi(lv, a.max_piece_level)
	return lv


## How much faster villagers of `role` walk (Quick feet).
func walk_bonus(role: StringName) -> float:
	var sum := 0.0
	if research:
		for a in research.researched():
			sum += a.walk.get(role, 0.0)
	return sum


## "better", "manual" or "" (the default rule): its targeting advancement.
func targeting() -> String:
	var a := adv_with(&"targeting")
	return a.targeting if a else ""


## How many more trade caravans its marketplace may have on the road (Caravan rights).
func extra_caravans() -> int:
	var n := 0
	if research:
		for a in research.researched():
			n += a.caravans
	return n


## Gold for a kill worth `base` (Skilled looting and a Tithe box: a share
## more, at least 1 more).
func kill_gold(base: int) -> int:
	var b := adv_bonus("kill_gold") + relic_bonus("kill_gold")
	if base <= 0 or b <= 0.0:
		return base
	return base + maxi(1, roundi(base * b))


## A corpse's `base` gold or food brought home, with Tanning or Butchery
## (`key` "corpse_gold" or "corpse_food"): a share more, at least 1 more,
## nothing on a corpse that gives none.
func corpse_yield(key: StringName, base: int) -> int:
	var b := adv_bonus(key)
	if base <= 0 or b <= 0.0:
		return base
	return base + maxi(1, roundi(base * b))


## Does an enemy of `kind` notice this village's own trade caravans? Every
## kind does, except under Camouflaged carts: then only its `camouflage` kinds.
func caravans_noticed_by(kind: StringName) -> bool:
	var a := adv_with(&"camouflage")
	return a == null or a.camouflage.has(kind)


## Is its town hall open for Swift aid's passages: researched (`hall_passage`,
## the level from which it opens), at that level or higher, working, in a
## standing village (docs/advancements-design.md, Hero._walk_home).
func hall_open() -> bool:
	var a := adv_with(&"hall_passage")
	if a == null or not is_standing():
		return false
	var h := town_hall()
	return h != null and h.level >= a.hall_passage and h.working()


## Its critical hits (crit_chance, crit_factor; null: none): Eye for vital points.
func crit() -> AdvancementData:
	return adv_with(&"crit_chance")


## A military unit's recruiting price here (cheaper base units).
func recruit_cost(kind: StringName) -> Cost:
	return MilitaryData.find(kind).cost.scaled(1.0 - adv_bonus("recruit_cost"))


## Takes this village's place on the generated map (MapData.villages[id]).
func apply_map(d: Dictionary) -> void:
	center = d["center"]
	rect = d["rect"]
	gates.assign(d["gates"])
	home_spawns.assign(d["home_spawns"])


## Starting state: resources, the free starting buildings, villagers, the hero.
func setup() -> void:
	economy.setup(game.start_resources)
	construction.setup(self)
	construction.build_starting()  # before the villagers, who then go to work there
	population.setup(self)
	army.setup(self)
	research.setup(self)
	hero = HERO_SCRIPT.new()
	hero.setup_hero(game, self)
	hero.nid = game.register(hero)
	game.world.objects.add_child(hero)


## A loaded game (docs/save-design.md): the systems empty and the hero made;
## SaveGame.restore_entities fills them in (and gives the hero her id).
func setup_restored() -> void:
	economy.setup(Cost.new())
	construction.setup(self)
	population.setup(self, false)
	army.setup(self)
	research.setup(self)
	hero = HERO_SCRIPT.new()
	hero.setup_hero(game, self)
	game.world.objects.add_child(hero)


## Co-op client: the same systems, but empty: villagers, buildings and the
## hero's state all come from the host (Replicator).
func setup_client() -> void:
	economy.setup(Config.start_resources())
	construction.setup(self)
	population.setup(self, false)
	army.setup(self)
	research.setup(self)
	hero = HERO_SCRIPT.new()
	hero.setup_hero(game, self)
	hero.visible = false
	game.world.objects.add_child(hero)


## The village the person at this device plays.
func is_local() -> bool:
	return self == game.player_village


## A sound for this village's player only (co-op host: sent to theirs).
## Game-wide sounds go through Game.sound_all.
func sound(sound_name: String, pitch_jitter: float = 0.08) -> void:
	if is_local():
		Sfx.play(sound_name, pitch_jitter)
	elif game.replicator and game.replicator.hosting:
		game.replicator.sound(id, sound_name, pitch_jitter)


## A HUD toast for this village's player (co-op host: sent to theirs).
func toast(text: String, col: Color = UiTheme.TEXT) -> void:
	if is_local() and game.hud:
		game.hud.toast(text, col)
	elif game.replicator and game.replicator.hosting:
		game.replicator.toast(id, text, col)


## Its buildings, in the order they were added to the world. The list is the
## caller's own: it may be sorted, and stays as it is when a building comes or goes.
func buildings() -> Array[Building]:
	if _buildings_stale:
		_buildings = game.world.buildings.filter(func(b: Building) -> bool: return b.village == self)
		_buildings_stale = false
	return _buildings.duplicate()


## One of its buildings came, went or changed owner: buildings() lists them anew.
func on_buildings_changed() -> void:
	_buildings_stale = true


func huts() -> Array[Building]:
	return buildings().filter(func(b: Building) -> bool: return b is Hut)


func intact_huts() -> Array[Building]:
	return buildings().filter(func(b: Building) -> bool: return b is Hut and b.is_intact())


## Its workplaces without their worker, nearest the centre first: finished,
## working buildings with a worker role and nobody in it, and the free mines
## it has found once miners are unlocked.
func idle_workplaces() -> Array[Building]:
	var list: Array[Building] = []
	for b in buildings():
		if b is Workplace and b.complete and b.working() and not b.tearing_down and (b as Workplace).worker_role() != &"" and not is_instance_valid((b as Workplace).worker):
			list.append(b)
	if game.is_unlocked(CivilianData.MINER):
		for o in game.world.map_objects:
			if o is Mine and (o as Mine).is_free() and o.is_found_by(self):
				list.append(o)
	var c := Vector2(center)
	list.sort_custom(func(a: Building, b: Building) -> bool: return Vector2(a.tile).distance_squared_to(c) < Vector2(b.tile).distance_squared_to(c))
	return list


## Everyone who can take on villager jobs here: villagers plus the hero.
func workers() -> Array[Civilian]:
	var out: Array[Civilian] = population.civilians.duplicate()
	if is_instance_valid(hero) and not hero.dead:
		out.append(hero)
	return out


## Its marketplace (finished or not), or null: one per village.
func market() -> Market:
	for b in buildings():
		if b is Market:
			return b
	return null


## Its town hall's name inside a sentence ("town hall", or its material's
## name for it: TownHall.name_in_text).
func hall_text() -> String:
	var h := town_hall()
	return h.name_in_text() if h != null else "town hall"


## Its town hall, or null: only a campaign scenario may have none
## (Scenario.town_hall, docs/village-design.md §3c).
func town_hall() -> TownHall:
	if not is_instance_valid(_hall):
		_hall = null
		for b in buildings():
			if b is TownHall:
				_hall = b
				break
	return _hall


## Standing needs at least one villager and a town hall that hasn't fallen
## (without a hall, just the villager).
func is_standing() -> bool:
	return population.count() > 0 and not hall_lost


## Every village in the game but this one, in village order (co-op: where it
## can send resources, units or its hero to).
func others() -> Array[Village]:
	var out: Array[Village] = []
	for v in game.villages:
		if v != self:
			out.append(v)
	return out


## The id of the village after `other_id` among the others (wraps round; the
## first one if `other_id` is not one of them); -1 if there are none.
func next_other(other_id: int) -> int:
	var list := others()
	if list.is_empty():
		return -1
	for i in list.size():
		if list[i].id == other_id:
			return list[(i + 1) % list.size()].id
	return list[0].id


# --- the last stand (docs/village-design.md §3b) ------------------------------------------

## Seconds left of a running last stand, or -1.
func last_stand_left() -> float:
	return last_stand


## Its town hall was devastated (Construction.on_devastated): whoever lived in
## it dies (Hall quarters, as with a burning hut); the last stand starts while
## anyone lives here; with nobody left the hall has fallen.
func on_hall_devastated() -> void:
	if game.backdrop or game.is_client:
		return
	var h := town_hall()
	if h != null and is_instance_valid(h.resident):
		population.kill(h.resident, "when the %s, their home, was devastated" % hall_text(), "hall")
	if population.count() == 0:
		hall_lost = true
		stand_emptied = true
		return
	_start_last_stand(false)


func _start_last_stand(retry: bool) -> void:
	var secs := TownHallData.instance().last_stand(Settings.difficulty)
	if retry:
		secs *= TownHallData.instance().retry_factor
	last_stand = secs
	stand_retry = retry
	stand_emptied = false
	_order_hall_repair()
	events.important("The %s has fallen: repair it to full HP within %d s, or %s falls" % [hall_text(), ceili(secs), village_name])
	sound("raid")
	for v in game.villages:
		if v != self:
			v.events.important("Town %s falls in %d s" % [village_name, ceili(secs)])


## Orders the hall's repair if it isn't ordered yet and the material is there.
func _order_hall_repair() -> void:
	var h := town_hall()
	stand_unpaid = false
	if h == null or h.repairing or not h.can_repair():
		return
	if not construction.order_repair(h):
		stand_unpaid = true


## The town hall is whole again (or, nobody left: no stand at all).
func _end_last_stand(saved: bool) -> void:
	last_stand = -1.0
	stand_unpaid = false
	if saved:
		hall_lost = false
		no_more_stands = false
		stand_emptied = false
		events.important("The %s is repaired: %s stands" % [hall_text(), village_name])
		toast("The %s stands again!" % hall_text(), UiTheme.RELIEF)
	else:
		hall_lost = true
		if stand_retry:
			no_more_stands = true
	stand_retry = false
	game.check_defeat()


## The countdown, the repair order, and a fallen hall back at full HP (host only).
func _process(delta: float) -> void:
	if game == null or game.is_client or game.backdrop or game.game_over:
		return
	var h := town_hall()
	if h == null:
		return
	var whole := h.complete and not h.devastated and h.hp >= h.max_hp() - 0.01
	if last_stand >= 0.0:
		if whole:
			_end_last_stand(true)
		elif population.count() == 0:
			_end_last_stand(false)
		else:
			_order_hall_repair()
			last_stand -= delta
			if last_stand <= 0.0:
				events.important("The %s wasn't repaired in time: %s has fallen" % [hall_text(), village_name])
				_end_last_stand(false)
		return
	if hall_lost and whole:
		hall_lost = false
		no_more_stands = false
		stand_emptied = false
		game.check_defeat()
	elif hall_lost and population.count() == 0:
		stand_emptied = true
	elif hall_lost and stand_emptied and h.devastated and not no_more_stands:
		_start_last_stand(true)  # (co-op: a fallen village got a villager again)


## Re-checks standing / fallen; returns true if it changed.
func update_fallen() -> bool:
	var now_fallen := not is_standing()
	if now_fallen == fallen:
		return false
	fallen = now_fallen
	return true
