class_name Waves
extends Node
## Endless enemy waves. The first wave starts FIRST_WAVE_DELAY seconds into the
## game; every later wave starts WAVE_BUFFER seconds after the previous one is
## completely gone. The countdown can be skipped for bonus gold.
## Co-op: one wave for the whole game. Every village gets its own share (the
## single-player wave) from its home edge, plus WAVE_EXTRA_PER_PLAYER x P of a
## village's wave from random edge spawns, for the standing village nearest to
## where they spawn. Shares of fallen villages go to the nearest standing one.
## Water monsters (docs/aquatic-design.md §9) join a village's share only
## where they can reach it (Aqua.eligibility), from its water spawns.

signal changed
signal wave_started(n: int)
## Emitted when the last enemy of wave `n` is gone.
signal wave_finished(n: int)

const ENEMY_SCRIPT := preload("res://scripts/units/enemy.gd")

var game: Game
var wave := 0
## Countdown to the next wave; negative while a wave is running.
var countdown := -1.0
## The countdown stands still (calling a wave still works): a scenario or the
## tutorial holding wave 1 back, or a test or debugging.
var hold := false
## The countdown stands still while a scenario's cutscene plays (set by
## ScenarioRunner._play). Its own flag, so the end of a scene leaves `hold` as
## the scenario set it meanwhile.
var cutscene_hold := false
## The tutorial: the player can't call a wave (the tutorial starts it).
var call_locked := false
## Scripted waves (the tutorial's, a scenario's), used up first:
## [{"kinds": {kind: count}, "spawn": tile}] (all from that road tile), or
## without "spawn": spread over "spawns" edge spawns (default: as many as a
## normal wave n uses), with "rat_packs": [sizes] (a pack from one spawn each);
## "lairs": true adds the awake lairs as spawn points (each sending its kinds);
## "spawn_shares": how the wave is split between groups of spawns (_split_shares).
var scripted: Array[Dictionary] = []
## Seconds from a wave's end to the next one (a scenario may set its own).
var buffer := Config.WAVE_BUFFER
## The last wave (a scenario's): after it no more waves come. 0: endless.
var last_wave := 0
## A scenario's rule: amphibians come from the water spawns only, never the edge.
var amphibians_from_water := false
## Vultures come for the corpses from this wave (VultureData.from_wave; a scenario's own).
var vultures_from := 0
## Co-op client: [wave, countdown, in progress, enemies left, can call].
var _net: Array = [0, 0.0, false, 0, true]
var _queue: Array[Dictionary] = []
var _spawn_timer := 0.0
var _alive := 0
var _rng := RandomNumberGenerator.new()
## Leftovers (docs/enemies-design.md §9): once all that is left of the wave
## can't get in (rats, lurkers that have lurked LURK_MIN_TIME), they get
## LURK_LINGER seconds; then `leftovers_leave` is set: rats vanish
## (RatBehavior), lurkers give up and walk away (Enemy.give_up).
var leftover_deadline := -1.0
var leftovers_leave := false
var _leftover_scan := 0.0
## Per village id: Aqua.eligibility (worked out at the first wave).
var _aqua: Dictionary = {}
## Water kinds (and kinds with a "first" line) whose first one was logged
## already (once per game).
var _aqua_logged := {}
## Seconds that only water monsters have been left in this wave, and whether
## that was announced (AQUA_WARN_AFTER; once per wave).
var _water_only := 0.0
var _water_warned := false
## Seconds that only water-bound ones (leviathan, octopus) have been left of
## this wave with none of them in a fight (AQUA_LEAVE_AFTER).
var _water_idle := 0.0
var _water_scan := 0.0


func setup(p_game: Game) -> void:
	game = p_game
	_rng.randomize()
	countdown = Config.FIRST_WAVE_DELAY
	vultures_from = (EnemyData.find(EnemyData.VULTURE) as VultureData).from_wave


func in_progress() -> bool:
	if game and game.is_client:
		return _net[2]
	return not _queue.is_empty() or _alive > 0


func can_call() -> bool:
	if game and game.is_client:
		return _net[4]
	return call_error() == ""


## "" if the next wave can be called now, else why not (host only: a client
## knows only whether it can).
func call_error() -> String:
	if in_progress():
		return "A wave is still on"
	if all_done():
		return "No more waves"
	if call_locked:
		return "Not yet"
	return ""


## A scenario's last wave is over: no more come.
func all_done() -> bool:
	return last_wave > 0 and wave >= last_wave and not in_progress()


## Enemies alive plus those of the current wave still to come.
func enemies_left() -> int:
	if game and game.is_client:
		return _net[3]
	return _alive + _queue.size()


## Co-op client: the wave as the host has it.
func set_net_state(p_wave: int, p_countdown: float, p_in_progress: bool, p_left: int, p_can_call: bool) -> void:
	var changed_now: bool = p_wave != wave or p_in_progress != _net[2] or p_left != _net[3]
	wave = p_wave
	countdown = p_countdown
	_net = [p_wave, p_countdown, p_in_progress, p_left, p_can_call]
	if changed_now:
		changed.emit()


func early_call_bonus() -> int:
	return int(maxf(countdown, 0.0) * Config.EARLY_CALL_GOLD_PER_SECOND)


## Starts the next wave now, skipping the countdown. Every village gets the
## early-call bonus; `caller` (the village that called) is named in the log.
func call_next(caller: Village = null) -> void:
	if not can_call():
		return
	var bonus := early_call_bonus()
	var who := caller.village_name if caller and game.villages.size() > 1 else ""
	for v in game.villages:
		if bonus > 0:
			v.economy.add("gold", bonus, "call")
			v.toast("Called early: +%d gold" % bonus, UiTheme.GOLD)
		if who != "":
			v.events.info("%s called wave %d early: +%d gold" % [who, wave + 1, bonus])
		else:
			v.events.debug("call wave %d early (+%d gold)" % [wave + 1, bonus])
	_start_wave()


## The next wave now, without the early-call bonus (the tutorial's wave 2).
func start_now() -> void:
	countdown = -1.0
	_start_wave()


func _start_wave() -> void:
	leftover_deadline = -1.0
	leftovers_leave = false
	_water_only = 0.0
	_water_warned = false
	_water_idle = 0.0
	wave += 1
	countdown = -1.0
	var n := wave
	var hp_scale := pow(Config.WAVE_HP_GROWTH, n - 1)
	game.world.wake_lairs(n)
	if not scripted.is_empty():
		_queue.append_array(_scripted_wave(scripted.pop_front(), n, hp_scale))
	elif game.villages.size() == 1:
		_queue.append_array(_share(n, hp_scale, game.map.edge_spawns, game.villages[0]))
	else:
		var shares: Array = []
		for v in game.villages:
			shares.append(_share(n, hp_scale, v.home_spawns, v))
		shares.append(_extra(n, hp_scale))
		# Interleaved, so every village's share arrives at the same time.
		var i := 0
		while shares.any(func(sh: Array) -> bool: return i < sh.size()):
			for sh in shares:
				if i < sh.size():
					_queue.append(sh[i])
			i += 1
	var vultures := _vulture_packs(n, hp_scale)  # (on top of the mix: first, they smell the dead)
	vultures.append_array(_queue)
	_queue.assign(vultures)
	_wave_carrier(n)
	_spawn_timer = Config.WAVE_FIRST_SPAWN_DELAY
	game.log_all(EventLog.Level.INFO, "Wave %d begins: %d enemies" % [n, _queue.size()])
	game.sound_all("horn", 0.0)
	wave_started.emit(wave)
	changed.emit()


## Late waves (docs/items-design.md §5): from ITEM_SOURCES_WAVE_FROM, with
## its "wave" chance one enemy of the wave's queue that can carry gets an
## item ("item" in its entry; _spawn gives it).
func _wave_carrier(n: int) -> void:
	if n < Config.ITEM_SOURCES_WAVE_FROM or not ItemDrops.carriers_on(game):
		return
	if _rng.randf() >= Config.ITEM_SOURCES_WAVE:
		return
	var able: Array[int] = []
	for i in _queue.size():
		var q := _queue[i]
		if not q.has("item") and ItemDrops.can_carry(StringName(str(q.get("kind", Config.WAVE_FILLER))), str(q.get("name", ""))):
			able.append(i)
	if able.is_empty():
		return
	var id := ItemDrops.random_item(game, _rng)
	if id != "":
		_queue[able[_rng.randi() % able.size()]]["item"] = id


## Vulture packs for wave `n` (docs/enemies-design.md §10.11), on top of the
## wave's mix: per village, one pack per VultureData.per_corpses edible corpses
## lying nearest it (at most max_packs), each pack with a target corpse of
## its own (while there are enough) and coming from the map's edge nearest it
## by flight, its birds `gap` s apart.
func _vulture_packs(n: int, hp_scale: float) -> Array:
	var out: Array = []
	var vc := EnemyData.find(EnemyData.VULTURE) as VultureData
	if n < vultures_from:
		return out
	var by_village := {}
	for c in game.corpses.corpses:
		if not VulturePack.edible(c, vc):
			continue
		var best: Village = null
		for v in game.villages:
			if best == null or c.grid_pos.distance_squared_to(Vector2(v.center)) < c.grid_pos.distance_squared_to(Vector2(best.center)):
				best = v
		var list: Array = by_village.get(best, [])
		list.append(c)
		by_village[best] = list
	for v: Village in by_village:
		var list: Array = by_village[v]
		for i in range(list.size() - 1, 0, -1):  # (shuffled with the waves' own dice)
			var j := _rng.randi_range(0, i)
			var t: Corpse = list[i]
			list[i] = list[j]
			list[j] = t
		var packs := mini(vc.max_packs, list.size() / vc.per_corpses)
		var sent := 0
		for i in packs:
			var target: Corpse = list[i % list.size()]
			var edge := game.world.pathing.sky_edge(target.tile())
			if edge == Vector2i(-1, -1):
				continue
			var pack := VulturePack.new(game, vc, target)
			for j in _rng.randi_range(vc.birds.x, vc.birds.y):
				var sp := _spec(EnemyData.VULTURE, edge, hp_scale, v)
				sp["pack"] = pack
				sp["gap"] = vc.bird_gap
				out.append(sp)
			sent += 1
		if sent > 0:
			v.events.info("Vultures are coming for the dead (%d pack%s)" % [sent, "" if sent == 1 else "s"])
	return out


## One village's share of wave `n`: Config.wave_composition, shuffled so the
## kinds arrive mixed, from up to wave_spawn_points(n) of `spawns` plus the
## awake lairs of its slice (each one more spawn point, sending its theme).
func _share(n: int, hp_scale: float, spawns: Array[Vector2i], target: Village) -> Array:
	var points := spawns.duplicate() if not spawns.is_empty() else game.map.edge_spawns.duplicate()
	points.shuffle()
	points = points.slice(0, mini(Config.wave_spawn_points(n), points.size()))
	var pool: Array = []  # (untyped: edge tiles and lairs)
	pool.append_array(points)
	var lairs: Array = game.world.awake_lairs(int(game.map.villages[target.id].get("slice", 0)))
	pool.append_array(lairs)
	var kinds := _kinds(n, target)
	kinds.shuffle()
	var out := []
	for i in kinds.size():
		out.append(_spec(kinds[i], pool[i % pool.size()], hp_scale, target))
	_theme_lairs(out, n)
	_pack_up(out, hp_scale, target)
	_water_spawns(out, target)
	# Packs (rats, ghouls): rolled per kind; whole packs, each from one spawn
	# (an edge spawn, or an awake lair whose theme sends that kind), a moment apart.
	for id in EnemyData.pack_ids():
		var kind := id
		var rp := EnemyData.find(id).packs
		if n < rp.from_wave or _rng.randf() >= rp.chance:
			continue
		var from: Array = []
		from.append_array(points)
		for l in lairs:
			if l.theme().kinds.has(kind):
				from.append(l)
		var packs := _rng.randi_range(rp.count.x, rp.count.y) + (n - rp.from_wave) / rp.more_every
		for p in packs:
			_insert_pack(out, from[_rng.randi() % from.size()], _rng.randi_range(rp.size.x, rp.size.y), hp_scale, target, kind)
	return out


## A scripted wave's queue (see `scripted`), for village 0.
func _scripted_wave(sw: Dictionary, n: int, hp_scale: float) -> Array:
	var target := game.villages[0]
	var out := []
	if sw.has("spawn"):
		for kind in sw["kinds"]:
			for i in int(sw["kinds"][kind]):
				out.append(_spec(kind, sw["spawn"], hp_scale, target))
		return out
	var points: Array = game.map.edge_spawns.duplicate()
	points.shuffle()
	var count := clampi(int(sw.get("spawns", Config.wave_spawn_points(n))), 1, maxi(points.size(), 1))
	var kinds: Array[StringName] = []
	for kind in sw.get("kinds", {}):
		for i in int(sw["kinds"][kind]):
			kinds.append(kind)
	kinds.shuffle()
	var lairs: Array = game.world.awake_lairs() if sw.get("lairs", false) else []
	var groups: Array = sw.get("spawn_shares", [])
	var used := _split_shares(out, kinds, points, lairs, count, groups, hp_scale, target) if not groups.is_empty() else []
	if not used.is_empty():
		_theme_lairs(out, n)
		_pack_up(out, hp_scale, target)
		for size in sw.get("rat_packs", []):
			var tiles: Array = _pick_share(used)
			_insert_pack(out, tiles[_rng.randi() % tiles.size()], int(size), hp_scale, target)
		_water_spawns(out, target)
		return out
	points = points.slice(0, count)
	var pool: Array = []  # (untyped: edge tiles and lairs)
	pool.append_array(points)
	pool.append_array(lairs)
	for i in kinds.size():
		out.append(_spec(kinds[i], pool[i % pool.size()], hp_scale, target))
	_theme_lairs(out, n)
	_pack_up(out, hp_scale, target)
	for size in sw.get("rat_packs", []):
		_insert_pack(out, points[_rng.randi() % points.size()], int(size), hp_scale, target)
	_water_spawns(out, target)
	return out


## A scripted wave's "spawn_shares" ([{"spawns": [edge spawn tiles],
## "share": weight}]): the wave's enemies from the edge are split between the
## groups by their shares (weights, normalised), and each group's spread over
## its own spawns (as many as its share of the wave's "spawns", at least one);
## rat packs pick a group by the same odds. Awake lairs send their usual part
## of the wave on top. Tiles that are no edge spawn of this map are ignored.
## Returns the groups used, [[tiles, share]]; empty (nothing added) if none
## of the groups has a spawn on this map.
func _split_shares(out: Array, kinds: Array[StringName], points: Array, lairs: Array, count: int, groups: Array, hp_scale: float, target: Village) -> Array:
	var used: Array = []
	var total := 0.0
	for g: Dictionary in groups:
		var tiles: Array = points.filter(func(t: Vector2i) -> bool: return (g["spawns"] as Array).has(t))
		if not tiles.is_empty() and float(g["share"]) > 0.0:
			used.append([tiles, float(g["share"])])
			total += float(g["share"])
	if used.is_empty():
		return []
	for u: Array in used:
		u[1] = float(u[1]) / total
		u[0] = (u[0] as Array).slice(0, clampi(roundi(count * float(u[1])), 1, (u[0] as Array).size()))
	# Who sends whom: the lairs their usual part, the rest by share (largest remainder).
	var from: Array[int] = []  # (index into used; -1: a lair)
	var n_lair := roundi(kinds.size() * lairs.size() / float(count + lairs.size())) if not lairs.is_empty() else 0
	for i in n_lair:
		from.append(-1)
	var rest := kinds.size() - n_lair
	var counts: Array[int] = []
	var left := rest
	for u: Array in used:
		counts.append(floori(rest * float(u[1])))
		left -= counts[-1]
	var order := range(used.size())
	order.sort_custom(func(x: int, y: int) -> bool: return fposmod(rest * float(used[x][1]), 1.0) > fposmod(rest * float(used[y][1]), 1.0))
	for i in left:
		counts[order[i % order.size()]] += 1
	for gi in used.size():
		for i in counts[gi]:
			from.append(gi)
	from.shuffle()
	var next: Array[int] = []
	next.resize(used.size() + 1)
	for i in kinds.size():
		var pool: Array = lairs if from[i] < 0 else used[from[i]][0]
		var k := used.size() if from[i] < 0 else from[i]
		out.append(_spec(kinds[i], pool[next[k] % pool.size()], hp_scale, target))
		next[k] += 1
	return used


## A group of `used` (_split_shares), picked by its share; its spawn tiles.
func _pick_share(used: Array) -> Array:
	var r := _rng.randf()
	for u: Array in used:
		r -= float(u[1])
		if r < 0.0:
			return u[0]
	return used[-1][0]


## Kinds that come in packs (EnemyData.pack: the wolf, docs/enemies-design.md
## §10.12): a share's ones (not a lair's) are taken out of `out` and put back
## as packs of pack.x..pack.y (a lone one gets a second), each from the
## spawn point of one of them.
func _pack_up(out: Array, hp_scale: float, target: Village) -> void:
	var groups: Dictionary[StringName, Array] = {}  # kind -> [spawn points]
	for i in range(out.size() - 1, -1, -1):
		var kind: StringName = out[i]["kind"]
		if EnemyData.find(kind).pack == Vector2i.ZERO or out[i].has("lair"):
			continue
		var at: Array = groups.get(kind, [])
		at.append(out[i]["spawn"])
		groups[kind] = at
		out.remove_at(i)
	for kind: StringName in groups:
		var at: Array = groups[kind]
		var size := EnemyData.find(kind).pack
		var left := maxi(at.size(), size.x)
		var p := 0
		while left > 0:
			var n := mini(_rng.randi_range(size.x, size.y), left)
			if left - n < size.x:
				n = left  # (no pack smaller than the smallest)
			_insert_pack(out, at[p % at.size()], n, hp_scale, target, kind)
			left -= n
			p += 1


## A pack of `size` of `kind` (rats, ghouls, wolves) from `at` into `out`, at a
## random place (never into the middle of another pack), a moment apart. `at` is
## a Variant as for _spec.
func _insert_pack(
		out: Array, at: Variant, size: int, hp_scale: float, target: Village, kind := EnemyData.RAT
) -> void:
	var pack := []
	var ed := EnemyData.find(kind)
	var gap := ed.packs.gap if ed.packs != null else ed.pack_gap
	for k in size:
		var spec := _spec(kind, at, hp_scale, target)
		if k > 0:
			spec["gap"] = gap
		pack.append(spec)
	var pos := _rng.randi_range(0, out.size())
	while pos < out.size() and out[pos].has("gap"):
		pos += 1
	for k in pack.size():
		out.insert(pos + k, pack[k])


## A queue entry: `at` is a spawn tile or a lair (its door), so a Variant.
func _spec(kind: StringName, at: Variant, hp_scale: float, target: Village) -> Dictionary:
	var spec := {"kind": kind, "spawn": at, "hp_scale": hp_scale, "village": target}
	if at is MonsterLair:
		spec["spawn"] = (at as MonsterLair).door()
		spec["lair"] = at
	return spec


## Lairs send only their theme's kinds: a lair's entry with another kind
## swaps it with an edge entry of a fitting kind, else becomes one.
func _theme_lairs(out: Array, n: int) -> void:
	for spec in out:
		if not spec.has("lair"):
			continue
		var fits: Array[StringName] = (spec["lair"] as MonsterLair).kinds_for(n)
		if fits.has(spec["kind"]):
			continue
		var swap: Dictionary = {}
		for other: Dictionary in out:
			if not other.has("lair") and fits.has(other["kind"]):
				swap = other
				break
		if not swap.is_empty():
			var k: StringName = swap["kind"]
			swap["kind"] = spec["kind"]
			spec["kind"] = k
		else:
			spec["kind"] = fits[_rng.randi() % fits.size()]


## Co-op extra: WAVE_EXTRA_PER_PLAYER x P of one village's wave, spawning at
## random edge roads; the target is picked when each one spawns.
func _extra(n: int, hp_scale: float) -> Array:
	var count := roundi(Config.wave_size(n) * Config.WAVE_EXTRA_PER_PLAYER * game.villages.size())
	var kinds := _kinds(n)
	var spawns := game.map.edge_spawns
	var out := []
	for i in count:
		out.append({"kind": kinds[_rng.randi() % kinds.size()], "spawn": spawns[_rng.randi() % spawns.size()], "hp_scale": hp_scale, "village": null})
	return out


## The kinds of village `target`'s share of wave `n` (null: the co-op extra,
## no water monsters). Water kinds only if they can reach the village; then
## each kind's "chance" is rolled and its max count (Config.wave_max_count) applied (the rest go to
## the filler).
func _kinds(n: int, target: Village = null) -> Array[StringName]:
	var kinds: Array[StringName] = []
	var elig := aqua(target)
	var comp := Config.wave_composition(n, not elig.is_empty(), elig.keys())
	for kind: StringName in comp.keys():
		var mix := EnemyData.find(kind).wave_mix
		var keep := int(comp[kind])
		if mix != null and mix.chance < 1.0 and _rng.randf() >= mix.chance:
			keep = 0
		if mix != null and mix.max_count > 0:
			keep = mini(keep, Config.wave_max_count(kind, n))
		if keep < int(comp[kind]):
			comp[Config.WAVE_FILLER] = comp.get(Config.WAVE_FILLER, 0) + comp[kind] - keep
			if keep > 0:
				comp[kind] = keep
			else:
				comp.erase(kind)
	for kind in comp:
		for i in comp[kind]:
			kinds.append(kind)
	return kinds


func _process(delta: float) -> void:
	if game.is_client:
		return
	if countdown > 0.0:
		if hold or cutscene_hold:
			return
		countdown -= delta
		if countdown <= 0.0:
			_start_wave()
		return
	_check_leftovers(delta)
	_check_water(delta)
	if _queue.is_empty():
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn(_queue.pop_front())
		# Each village at its own pace; the rats of a pack follow each other closely.
		var next: Dictionary = _queue[0] if not _queue.is_empty() else {}
		_spawn_timer = float(next["gap"]) if next.has("gap") else Config.WAVE_SPAWN_GAP / game.villages.size()


## Once nothing but water monsters is left of the wave (nothing more to
## come), the villages they came for hear about it after AQUA_WARN_AFTER
## seconds, once per wave: the wave ends only when those are dead (or gone,
## _check_leave).
func _check_water(delta: float) -> void:
	if wave <= 0:
		return
	_water_scan -= delta
	if _water_scan > 0.0:
		return
	var step := 0.5 - _water_scan
	_water_scan = 0.5
	var left := _water_left()
	if left.is_empty() or not _queue.is_empty():
		_water_only = 0.0
		_water_idle = 0.0
		return
	_water_only += step
	if _check_leave(left, step) or _water_warned or _water_only < Config.AQUA_WARN_AFTER:
		return
	_water_warned = true
	var per: Dictionary = {}  # village -> kind names
	for e: Enemy in left:
		var v: Village = e.target_village if is_instance_valid(e.target_village) else game.villages[0]
		var names: Array = per.get(v, [])
		var n := e.data().display_name.to_lower()
		if not names.has(n):
			names.append(n)
		per[v] = names
	for v: Village in per:
		var what := ", ".join(per[v])
		v.events.important("Water monsters are still out there (%s). The wave ends only when they are dead: build towers by the water" % what)
		v.toast("Water monsters remain: %s" % what, UiTheme.WATER)


## When the wave's last ones (`left`) are all water-bound (habitat WATER:
## leviathan, octopus; no amphibian), none named (a scenario's boss) or on a
## post, and none of them has been in a fight (AquaBehavior.engaged) for
## AQUA_LEAVE_AFTER s, they go back into the deep (Enemy.vanish: no corpse, no
## gold) and the wave can end. True when they went.
func _check_leave(left: Array[Enemy], step: float) -> bool:
	for e in left:
		var ab := e.behavior as AquaBehavior
		if e.habitat() != EnemyData.Habitat.WATER or e.given_name != "" or ab == null or ab.post.x >= 0 or ab.engaged(e):
			_water_idle = 0.0
			return false
	_water_idle += step
	if _water_idle < Config.AQUA_LEAVE_AFTER:
		return false
	_water_idle = 0.0
	for e in left:
		var v: Village = e.target_village if is_instance_valid(e.target_village) else game.villages[0]
		v.events.info("%s goes back into the deep" % e.label())
		e.vanish()
	return true


## The wave's living enemies if every one of them is a water monster (crab,
## siren, leviathan, octopus; not an arm, a camp guard, a wrathwood or a
## debug one), else [].
func _water_left() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or e.wild() or e.behavior is ArmBehavior or _uncounted.has(e):
			continue
		if e.habitat() == EnemyData.Habitat.LAND:
			return [] as Array[Enemy]
		out.append(e)
	return out


## Once no enemy is left but those that can't get in (rats, and lurkers that
## have lurked LURK_MIN_TIME; only those still to come), they get LURK_LINGER
## seconds; then they leave: rats vanish, lurkers give up (Enemy.give_up).
func _check_leftovers(delta: float) -> void:
	if leftovers_leave:
		return
	if leftover_deadline >= 0.0:
		leftover_deadline -= delta
		if leftover_deadline <= 0.0:
			leftovers_leave = true
			for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
				var e := node as Enemy
				if not e.dead and not e.wild() and e.lurker() and not _uncounted.has(e):
					e.give_up()
		return
	_leftover_scan -= delta
	if _leftover_scan > 0.0 or _alive <= 0:
		return
	_leftover_scan = 0.5
	if _queue.any(func(sp: Dictionary) -> bool: return not _leftover_kind(StringName(str(sp.get("kind", ""))))):
		return
	var any := false
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or e.wild() or e.behavior is ArmBehavior or _uncounted.has(e):
			continue
		if e.is_leaving() or e.behavior is RatBehavior or (e.lurker() and e.is_lurking() and e.siege != null and e.siege.lurked >= Config.LURK_MIN_TIME):
			any = true
		else:
			return
	if any:
		leftover_deadline = Config.LURK_LINGER


## A kind that can't get into a held village: rats (RatData: RatBehavior
## vanishes once the leftovers leave), and lurkers (Enemy.lurker).
static func _leftover_kind(kind: StringName) -> bool:
	return EnemyData.exists(kind) and (EnemyData.find(kind) is RatData or EnemyData.find(kind).is_lurker())


func _spawn(spec: Dictionary) -> Enemy:
	var target: Village = spec.get("village")
	var coop := game.villages.size() > 1
	if target == null or (coop and target.fallen):
		target = game.nearest_standing_village(spec["spawn"])
	if target == null:
		target = game.villages[0]
	var kind: StringName = spec.get("kind", Config.WAVE_FILLER)
	var ed := EnemyData.find(kind)
	var habitat := ed.habitat
	var amph := habitat == EnemyData.Habitat.AMPHIBIAN
	var route: Array[Vector2i] = [spec["spawn"]]
	if habitat != EnemyData.Habitat.WATER and not ed.own_way:  # (water-bound monsters and vultures have no route: their behavior moves them)
		# Single player: the nearest gate, as ever. Co-op: the target village's gates.
		var field := target.id if coop and game.world.pathing.enemy_distance(spec["spawn"], target.id, amph) < Pathing.UNREACHABLE else -1
		route = game.world.pathing.enemy_route(spec["spawn"], _rng, field, amph)
	var g: Enemy = ENEMY_SCRIPT.new()
	g.setup(game, route, spec["hp_scale"], kind)
	if spec.has("name") or spec.has("art"):
		g.set_identity(str(spec.get("name", "")), str(spec.get("art", "")))
	if spec.has("hp_x"):  # (a scenario's boss)
		g.max_hp *= float(spec["hp_x"])
		g.hp = g.max_hp
	g.power = float(spec.get("power", 1.0))
	if spec.has("mount"):  # (a scenario's rider: a captain on a horse)
		var animal := StringName(str(spec["mount"]))
		g.give_mount(animal, float(spec.get("mount_hp", EnemyData.find(animal).ridden_hp)))
	if spec.has("pack") and g.behavior is VultureBehavior:
		(g.behavior as VultureBehavior).pack = spec["pack"]
		(spec["pack"] as VulturePack).add(g)
	if ed.first != "" and not _aqua_logged.has(kind) and not _uncounted_next:
		_aqua_logged[kind] = true  # (a kind's own first words: the wolf's, the raider's)
		target.events.info(ed.first)
	elif habitat != EnemyData.Habitat.LAND and not _aqua_logged.has(kind) and not _uncounted_next:
		_aqua_logged[kind] = true
		target.events.add(ed.aqua_first_level, ed.aqua_first if ed.aqua_first != "" else "A %s comes out of the water!" % ed.display_name.to_lower())
	g.wave = wave
	# A Variant: a typed variable can't take a freed lair.
	var lair: Variant = spec.get("lair")
	g.from_lair = is_instance_valid(lair) and (lair as MonsterLair).woke_at == wave
	_add(g, target)
	g.log_event(EventLog.Level.DEBUG, "%s appears at %s" % [g.label(), str(route[0])])
	if spec.has("item"):  # (a carrier: a late wave's, or a scenario's)
		ItemDrops.give(g, StringName(str(spec["item"])))
		g.log_event(EventLog.Level.DEBUG, "%s carries an item (%s)" % [g.label(), g.carried_item])
	if spec.has("on_spawn"):  # (a scenario's: scenario 9's Legion company signs it up)
		(spec["on_spawn"] as Callable).call(g)
	return g


func _add(g: Enemy, target: Village) -> void:
	g.uid = game.next_id(g.kind)
	g.nid = game.register(g)
	g.target_village = target
	g.killed.connect(_on_enemy_killed)
	g.reached_gate.connect(_on_enemy_reached_gate)
	g.vanished.connect(func(e: Enemy) -> void: _enemy_gone(e))
	game.world.objects.add_child(g)
	_alive += 1


## `g`, which enemy `parent` brought onto the map (raised, risen, laid, hatched
## or split from it), goes on the map like _add; it counts for the wave as
## `parent` does: not at all for a debug one's (spawn_at).
func _add_child_of(parent: Enemy, g: Enemy, target: Village) -> void:
	_add(g, target)
	if _uncounted.has(parent):
		_alive -= 1
		_uncounted[g] = true


## A scenario's extra enemies for the wave under way (they count for it):
## `count` of `kind` from road tile `tile`, at the end of its queue (`front`:
## at its head, next to come); `extra` goes into each one's queue entry
## ("name", "art": Enemy.set_identity; "hp_x": its HP times that, "power": its
## damage, Enemy.power; "on_spawn": a Callable(Enemy) called once it is on the
## map; "gap": seconds before the next one comes; "item": an item id (data/items/)
## it carries, ItemDrops).
func add_to_wave(kind: StringName, tile: Vector2i, count: int = 1, extra: Dictionary = {}, front := false) -> void:
	var hp_scale := pow(Config.WAVE_HP_GROWTH, maxi(wave, 1) - 1)
	for i in count:
		var sp := _spec(kind, tile, hp_scale, game.villages[0])
		sp.merge(extra)
		if front:
			_queue.insert(0, sp)
		else:
			_queue.append(sp)
	changed.emit()


## Debug (Commands._debug): an enemy of `kind` at a random edge spawn of
## `target`, now, wave or no wave (a water monster: at one of its water
## spawns, or any water spawn or deep tile its kind can live in). It doesn't
## count for the wave.
func debug_spawn(kind: StringName, target: Village) -> Enemy:
	if EnemyData.find(kind).habitat == EnemyData.Habitat.WATER:
		var water: Array = aqua(target).get(kind, [])
		if water.is_empty():
			for t in game.map.water_spawns:
				if game.world.pathing.body_fits(game.world.pathing.body_of(t), kind):
					water.append(t)
		if water.is_empty():
			for b in game.world.pathing.bodies.size():
				if game.world.pathing.body_fits(b, kind):
					water.append(game.world.pathing.nearest_deep(b, Vector2(target.center)))
		if water.is_empty():
			return null
		return spawn_at(kind, water[_rng.randi() % water.size()], target, wave)
	var points: Array = target.home_spawns if game.villages.size() > 1 and not target.home_spawns.is_empty() else game.map.edge_spawns
	if points.is_empty():
		return null
	return spawn_at(kind, points[_rng.randi() % points.size()], target, wave)


## An enemy of `kind` at `tile` (on a road; a water monster: on deep water),
## as strong as in wave `strength`, now; it doesn't count for the wave
## (debug_spawn, the title backdrop, tests).
func spawn_at(kind: StringName, tile: Vector2i, target: Village, strength: int) -> Enemy:
	_uncounted_next = true
	var g := _spawn(_spec(kind, tile, pow(Config.WAVE_HP_GROWTH, maxi(strength, 1) - 1), target))
	_uncounted_next = false
	_alive -= 1
	_uncounted[g] = true
	return g


## Village `v`'s Aqua.eligibility ({} for null), worked out once.
func aqua(v: Village) -> Dictionary:
	if v == null or game.world == null or game.world.pathing == null:
		return {}
	if not _aqua.has(v.id):
		_aqua[v.id] = Aqua.eligibility(game, v.id)
	return _aqua[v.id]


## Water monsters in a share come from the village's water spawns (water-bound
## ones always; amphibians unless AQUA_AMPHIBIAN_EDGE_CHANCE sends them from the edge;
## always with `amphibians_from_water`, a scenario's rule).
func _water_spawns(out: Array, target: Village) -> void:
	var elig := aqua(target)
	for spec in out:
		var kind: StringName = spec["kind"]
		if not elig.has(kind):
			continue
		var spawns: Array = elig[kind]
		var water_bound := EnemyData.find(kind).habitat == EnemyData.Habitat.WATER
		if spawns.is_empty():
			continue
		if not water_bound and not amphibians_from_water and _rng.randf() < Config.AQUA_AMPHIBIAN_EDGE_CHANCE:
			continue
		spec["spawn"] = spawns[_rng.randi() % spawns.size()]
		spec.erase("lair")


## Villages whose first raised dead are logged already (at Info; later: Debug).
var _raise_logged := {}


## A necromancer's spell is done: the corpse rises as its old kind, with a
## share of its HP draining away (Enemy.make_raised), and walks the roads to
## the necromancer's village. It counts as alive for the wave (or not, like a
## debug necromancer).
func raise_corpse(c: Corpse, by: Enemy) -> Enemy:
	if not game.corpses.corpses.has(c):
		return null
	var target: Village = by.target_village if is_instance_valid(by.target_village) else game.villages[0]
	var g := _walker(c.kind, c.grid_pos, c.hp_scale, target)
	g.wave = c.wave
	var spec := by.data() as NecromancerData
	g.make_raised(spec, spec.raise_hp, spec.raise_decay)
	game.corpses.remove(c)
	_add_child_of(by, g, target)
	game.stats.count(target, Stats.NECRO_RAISES)
	game.stats.count(target, Stats.NECRO_RAISED_HP, g.max_hp)
	game.stats.count(target, Stats.NECRO_RAISED + c.kind)
	var first := not _raise_logged.has(target.id)
	_raise_logged[target.id] = true
	target.events.add(EventLog.Level.INFO if first else EventLog.Level.DEBUG, "A necromancer raised a dead %s!" % g.data().display_name.to_lower() if first else "%s raised %s from the dead" % [by.label(), g.label()])
	Combat.burst(game, "warp", g.position + Vector2(0, -16), 0.8)
	return g


## Villages whose first risen ghoul is logged already (at Info; later: Debug).
var _rise_logged := {}


## A ghoul's corpse rises (Corpse, docs/enemies-design.md §10.17): a ghoul
## again where it lay, with the corpse's next max HP (`rise_max`) at full HP,
## joining the wave and village of `waker` (the living ghoul that kept it
## downed); it counts for that wave (or for none, like a debug waker).
func rise_ghoul(c: Corpse, waker: Enemy) -> Enemy:
	if not game.corpses.corpses.has(c):
		return null
	var target: Village = waker.target_village if is_instance_valid(waker.target_village) else game.villages[0]
	var g := _walker(c.kind, c.grid_pos, c.hp_scale, target)
	g.max_hp = c.rise_max
	g.hp = g.max_hp
	g.rises = c.rises + 1
	g.wave = waker.wave
	game.corpses.remove(c)
	_add_child_of(waker, g, target)
	game.stats.count(target, "ghoul.rises")
	var first := not _rise_logged.has(target.id)
	_rise_logged[target.id] = true
	target.events.add(EventLog.Level.INFO if first else EventLog.Level.DEBUG, "A slain ghoul gets up again!" if first else "%s gets up again (%d HP)" % [g.label(), roundi(g.max_hp)])
	Combat.burst(game, "warp", g.position + Vector2(0, -16), 0.5)
	g.pop_in()
	return g


## An enemy of `kind` standing at `pos` (grid), not yet added: its road from
## the nearest road tile (an amphibian in water: from there) to `target`.
func _walker(kind: StringName, pos: Vector2, hp_scale: float, target: Village) -> Enemy:
	var pathing := game.world.pathing
	var tile := Vector2i(pos.round())
	var amph := EnemyData.find(kind).habitat == EnemyData.Habitat.AMPHIBIAN  # (a raised crab swims on, but never dives)
	var road := tile if amph and game.map.is_wet(tile) else pathing.nearest_road(tile)
	var field := target.id if game.villages.size() > 1 and pathing.enemy_distance(road, target.id, amph) < Pathing.UNREACHABLE else -1
	var route := pathing.enemy_route(road, _rng, field, amph)
	var g: Enemy = ENEMY_SCRIPT.new()
	g.setup(game, route, hp_scale, kind)
	var pts := PackedVector2Array([pos])
	pts.append_array(g.path)
	g.set_grid_pos(pos)
	g.follow(pts)
	return g


## A spider mother lays a clutch: clutch.x..clutch.y eggs of her `lays`
## kind around her (lay_spread tiles, on ground one can walk), with her HP
## scale; undead if she was raised or is undead. They count for the wave
## (or not, like a debug mother).
func lay_eggs(m: Enemy) -> Array[Enemy]:
	var spec := m.data() as SpiderMotherData
	var kind := spec.lays
	var target: Village = m.target_village if is_instance_valid(m.target_village) else game.villages[0]
	var n := _rng.randi_range(spec.clutch.x, spec.clutch.y)
	var out: Array[Enemy] = []
	var turn := _rng.randf() * TAU
	for i in n:
		var a := turn + TAU * (float(i) + _rng.randf() * 0.5) / float(n)
		var pos := m.grid_pos + Vector2(cos(a), sin(a)) * spec.lay_spread * _rng.randf_range(0.5, 1.0)
		if not game.world.pathing.is_walkable(Vector2i(pos.round())):
			pos = m.grid_pos + Vector2(cos(a), sin(a)) * 0.15
		var e: Enemy = ENEMY_SCRIPT.new()
		e.setup(game, [Vector2i(pos.round())] as Array[Vector2i], m.hp_scale, kind)
		e.set_grid_pos(pos)
		e.follow(PackedVector2Array([pos]))
		e.wave = m.wave
		if m.is_raised() or m.is_undead():
			e.make_undead(m.raiser)
		_add_child_of(m, e, target)
		e.pop_in()
		out.append(e)
	target.events.debug("%s lays %d eggs" % [m.label(), n])
	return out


## A spider egg hatches: its hatch_into comes out where it lay, as strong as
## the egg's wave (undead from an undead egg), and takes the road to the
## egg's village; the egg is a broken shell for a while (EggBehavior.hatch_out).
## The spiderling counts for the wave (or not, like the egg).
func hatch(egg: Enemy) -> Enemy:
	if egg.dead:
		return null
	var target: Village = egg.target_village if is_instance_valid(egg.target_village) else game.villages[0]
	var g := _walker((egg.data() as EggData).hatch_into, egg.grid_pos, egg.hp_scale, target)
	g.wave = egg.wave
	if egg.is_undead():
		g.make_undead(egg.raiser)
	_add_child_of(egg, g, target)
	g.pop_in()
	target.events.debug("%s hatches: %s" % [egg.label(), g.label()])
	# After the spiderling counts: the wave can't end in between.
	(egg.behavior as EggBehavior).hatch_out(egg)
	return g


func _on_enemy_killed(g: Enemy) -> void:
	game.stats.on_kill(g, g.killer)
	var gold := g.data().scaled_gold_on_kill()
	if g.is_raised():
		# Its gold was paid once already; drained away: nothing.
		gold = 0 if g.has_decayed() else floori(gold * g.raiser.raise_gold)
	var v := KillRewards.payee(game, g, g.killer)
	if g.has_decayed():
		v.events.debug("%s crumbles to dust" % g.label())
	else:
		KillRewards.pay(game, g, v, gold, g.killer, "killed %s" % g.label())
	var thief := g.behavior as ThiefBehavior
	# The raised leave none.
	if g.data().corpse and not g.is_raised():
		var c := game.corpses.spawn(g.kind, g.wave, g.grid_pos)
		c.extra_gold = thief.loot_gold if thief != null else 0
		c.hp_scale = g.hp_scale
		if g.data() is GhoulData:
			_ghoul_corpse(g, c, v)
	ItemDrops.drop_carried(game, g, v)
	# A thief's haul from a trade caravan.
	if thief != null and thief.loot_cargo != null:
		var haul := thief.loot_cargo
		var market := game.entity(haul.market_id) as Market
		TradeCaravan.drop_salvage(game, g.current_tile(), market, haul.goods, haul.guild, haul.item, haul.price)
		thief.loot_cargo = null
	_split(g)
	_enemy_gone(g)


## A slain ghoul's corpse `c`: its next life (rise_hp x its max HP), or laid
## to rest (a holy kill, or a next life below min_hp; counted for `v`, the payee).
func _ghoul_corpse(g: Enemy, c: Corpse, v: Village) -> void:
	c.rises = g.rises
	var gd := g.data() as GhoulData
	c.rise_max = g.max_hp * gd.rise_hp
	if g.killed_by == Damage.Category.HOLY or c.rise_max < gd.min_hp:
		c.at_rest = true
		if g.killed_by == Damage.Category.HOLY:
			game.stats.count(v, "ghoul.laid_to_rest")
			v.events.debug("%s is laid to rest by holy light" % g.label())


## `g`'s mount (`animal`) was slain by `by` (Enemy.dismount; docs/enemies-design.md
## §10.12): a kill of `g`'s kind credited to `by`, its kill gold (a raised
## one's: none), and the animal's corpse where it fell. `by` is a Variant: it
## may be freed already.
func mount_fell(g: Enemy, animal: StringName, by: Variant) -> void:
	game.stats.on_kill(g, by)
	KillRewards.pay(game, g, KillRewards.payee(game, g, by), 0 if g.is_raised() else g.data().scaled_gold_on_kill(), by, "%s's %s falls" % [g.label(), animal])
	if not g.is_raised():
		var c := game.corpses.spawn(animal, g.wave, g.grid_pos)
		c.hp_scale = g.hp_scale


## A slain slime splits into split_count smaller ones (SlimeData.split_into),
## side by side where it died, in its colour; they walk on along its road.
## They count for the wave (or not, like a debug slime).
func _split(g: Enemy) -> void:
	var sd := g.data() as SlimeData
	var into := sd.split_into if sd != null else &""
	if into == &"" or g.is_raised():
		return
	var target: Village = g.target_village if is_instance_valid(g.target_village) else game.villages[0]
	var rest := g.path.slice(mini(g.path_index, g.path.size()))
	var ahead := (rest[0] - g.grid_pos) if not rest.is_empty() else Vector2.RIGHT
	var side := Vector2(-ahead.y, ahead.x).normalized() if ahead.length() > 0.01 else Vector2(0.7, -0.7)
	var n := sd.split_count
	var names := PackedStringArray()
	for i in n:
		var c: Enemy = ENEMY_SCRIPT.new()
		c.setup(game, [g.current_tile()] as Array[Vector2i], g.hp_scale, into)
		c.wave = g.wave
		c.look.set_color(g.look.color)
		var start := g.grid_pos + side * 0.25 * (float(i) - (n - 1) / 2.0) * 2.0
		var pts := PackedVector2Array([start])
		for p in rest:
			pts.append(p - g.jitter + c.jitter)
		c.set_grid_pos(start)
		c.follow(pts)
		_add_child_of(g, c, target)
		c.pop_in()
		names.append(c.label())
	target.events.debug("%s splits into %s" % [g.label(), " and ".join(names)])


func _on_enemy_reached_gate(g: Enemy) -> void:
	game.on_enemy_reached_gate(g)
	_enemy_gone(g)


## Debug enemies (debug_spawn), which don't count for the wave.
var _uncounted := {}
## spawn_at is making one of those (no "first one" log for it).
var _uncounted_next := false


func _enemy_gone(g: Enemy = null) -> void:
	if _uncounted.erase(g):
		changed.emit()
		return
	_alive -= 1
	if not in_progress() and wave > 0:
		leftover_deadline = -1.0
		leftovers_leave = false
		countdown = buffer if last_wave <= 0 or wave < last_wave else -1.0
		game.log_all(EventLog.Level.INFO, "Wave %d is over" % wave)
		wave_finished.emit(wave)
	changed.emit()
