extends "res://tests/bot_base.gd"
## Headless test of the military expansion (docs/military-design.md): the
## config's tech tree and curves, barracks (benches, sorties, upgrades),
## unit HP, downing and reviving, healing, every attack effect, fire
## elementals, specialising, and the acolyte line
## (holy damage, the Inquisitor's hunt, the High Priest's aura, the Death
## Priest's ray; docs/acolyte-design.md),
## and the shield bearer's branches (the warrior's war cry, the berserker's
## rage and lifesteal, the halberdier against flyers; §3a). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/military_bot.tscn
## Exits 0 when every check passes.

const SEED := 20260928

var far := Vector2i.ZERO


## A real tap (press and release) on a control, as a player would.
func tap(c: Control) -> void:
	var pos := c.get_global_rect().get_center()
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		get_viewport().push_input(e, true)
		await frames(1)


func on_screen(c: Control) -> bool:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(c.get_global_rect())


func find_spot(kind: String, near: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			if game.construction.placement_error(kind, t) == "":
				var d := Vector2(t).distance_to(Vector2(near))
				if d < best_d:
					best_d = d
					best = t
	return best


## An enemy standing still at `at` (grid), with `hp_scale` x its HP.
func spawn_dummy(kind: String, at: Vector2, hp_scale: float) -> Enemy:
	game.waves._spawn({"kind": kind, "spawn": far, "hp_scale": hp_scale})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.speed = 0.0
	e.set_grid_pos(at)
	return e


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
		if e.behavior is GhostBehavior:
			e.vanish()  # (a faded ghost takes no damage)
		else:
			kill(e)
	await frames(2)


## A ghost (still, roaming, it hunts no one) is put at `at`: is it revealed
## (solid and targetable) half a second later?
func ghost_revealed(at: Vector2) -> bool:
	var e := spawn_dummy("ghost", at, 1000.0)
	var gb := e.behavior as GhostBehavior
	gb._picked = true
	gb.mode = GhostBehavior.Mode.ROAM
	gb._roam_left = 1000.0
	await wait(0.5)
	var lit := not gb.faded and e.targetable()
	e.vanish()
	return lit


## A finished building of `kind` near `near`.
func build(kind: String, near: Vector2i) -> Building:
	game.economy.add("materials", 500)
	game.economy.add("gold", 500)
	var b := game.construction.place(kind, find_spot(kind, near))
	b.progress = 1.0
	b.finish()
	await frames(2)
	return b


func _run() -> void:
	_test_config()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEED
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true  # (this test predates unit unlocks: tests/world_bot.gd)
	await frames(3)
	game.fog.reveal_all()  # (the whole map known, as the Debug page's Reveal does)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	# (Fed for good: a starving village's units are slower (HUNGER_PENALTY), and
	# how soon its food runs out depends on how long the checks take.)
	game.economy.add("food", 100000)
	far = game.map.land_spawns()[0]
	Engine.time_scale = 4.0
	await _test_barracks()
	await _test_downing()
	await _test_effects()
	await _test_frost_blast()
	await _test_branching()
	await _test_holy()
	await _test_death_priest()
	await _test_shield_branches()
	await _test_attack_rate()
	await _test_gone_shooters()
	finish()


# --- attack rate (docs/military-design.md §6b) ---------------------------------------------

## A unit shoots as often as its cooldown says at any game speed and frame rate,
## and gets no extra shots for the time it had nobody to shoot at.
func _test_attack_rate() -> void:
	await clear_enemies()
	var m: Array = await _manned("swiftbowman")
	var u: MilitaryUnit = m[0]
	var tw: Tower = m[1]
	await require_until(func() -> bool: return u.state == MilitaryUnit.State.STATIONED, 60.0)
	tw.set_process(false)
	var effects := game.world.effects
	var shoots := func(step: float) -> bool:
		var before := effects.get_child_count()
		u.behavior.tick(tw, u, step)
		return effects.get_child_count() > before
	var cooldown := u.stat(MilitaryData.Stat.COOLDOWN)
	# Nobody there for a while.
	for i in 100:
		shoots.call(0.1)
	spawn_dummy("orc", _near_tower(tw, 1.0), 10000.0)
	var step := 0.01
	var shots: Array[int] = []
	for i in ceili(cooldown * 2.5 / step):
		if shoots.call(step):
			shots.append(i)
	check(shots.size() == 3 and shots[0] == 0 and absf(shots[1] * step - cooldown) < step * 1.5,
		"after 10 s with nobody to shoot at: one shot at once, then a full cooldown (at %s x %.2f s)" % [shots, step])
	for s in FRAME_STEPS:
		var every := mean_interval(shoots, s)
		check(absf(every / cooldown - 1.0) < 0.01, "frames of %.3f s: a shot every %.4f s (cooldown %.2f)" % [s, every, cooldown])
	u.cry.refresh(game.clock, 0.5, 1000.0)
	var hasted := mean_interval(shoots, FRAME_STEPS[2])
	check(absf(hasted * 1.5 / cooldown - 1.0) < 0.01, "half as fast again by a war cry: a shot every %.4f s" % hasted)
	tw.set_process(true)
	await clear_enemies()


# --- shots whose shooter is gone ----------------------------------------------------------

## A shot that kills after its shooter was freed pays the shooter's village,
## once, and counts the kill for it.
func _test_gone_shooters() -> void:
	await clear_enemies()
	# A tower gone while its mage's fireball flies: the splash's kill counts too.
	var near := game.player_village.center + Vector2i(0, -6)
	var tower := await build("watchtower", near) as Tower
	var mage := MilitaryUnit.new(&"fire_mage")
	mage.village = game.player_village
	# Finished by its builder too, so the queue lets go of it.
	game.construction.complete(tower)
	var tower_gone := func() -> void:
		game.construction.order_tear_down(tower)
		game.construction.complete(tower)
	await _check_paid_when_gone(mage, tower, tower_gone, 2, "a tower torn down")
	# A soldier downed on the way to its post.
	var post := await build("watchtower", near) as Tower
	var archer := game.army.recruit("archer")
	game.army.station(archer, post)
	await frames(3)
	var body := archer.walker as Soldier
	await _check_paid_when_gone(archer, body, func() -> void: body.take_damage(1e9), 1, "a downed archer")


## `unit` shoots from `source` at the first of `n` weak goblins side by side,
## and `goes` has `source` freed while the shot flies.
func _check_paid_when_gone(unit: MilitaryUnit, source: Node2D, goes: Callable, n: int, what: String) -> void:
	var goblins: Array[Enemy] = []
	for i in n:
		goblins.append(spawn_dummy("goblin", Vector2(far) + Vector2(0.3 * i, 0.0), 0.01))
	var stats := game.stats
	var v := unit.village
	var worth := v.kill_gold(goblins[0].data().scaled_gold_on_kill()) * n
	var gold0 := stats.value(v.id, "earn.gold.kills")
	var kills0 := stats.value(v.id, "kills")
	var others0 := stats.value(v.id, "kill_by.other")
	Combat.attack(game, unit, source.position, goblins[0], source)
	var shot := game.world.effects.get_children().back() as Shot
	goes.call()
	await require_until(when_gone(source), 2.0)
	check(is_instance_valid(shot) and not goblins[0].dead, "%s is gone while its shot still flies" % what)
	await require_until(when_gone(shot), 3.0)
	var paid := stats.value(v.id, "earn.gold.kills") - gold0
	check(
			worth > 0 and paid == worth,
			"%s: the shot's kills pay its village once (%d of %d gold)" % [what, paid, worth])
	check(
			stats.value(v.id, "kills") == kills0 + n and stats.value(v.id, "kill_by.other") == others0 + n,
			"%s: they count for its village, by 'other'" % what)
	await clear_enemies()


# --- config ------------------------------------------------------------------------------

## Damage per second at `lv` (0-based); a Death Priest's: averaged over one full
## climb of its ray.
func _dps(kind: String, lv: int) -> float:
	var ray := MilitaryData.find(StringName(kind)) as DeathPriestData
	if ray != null:
		return ray.average_dps(ray.stat_at(MilitaryData.Stat.RAY_START, lv), ray.stat_at(MilitaryData.Stat.RAY_TOP, lv))
	return MilitaryData.find(StringName(kind)).stat_at(MilitaryData.Stat.DAMAGE, lv) / MilitaryData.find(StringName(kind)).stat_at(MilitaryData.Stat.COOLDOWN, lv)


## Elementals' damage per blow, all of them together: max_summons x
## summon_damage x the summon kind's damage factor.
func _summon_output(kind: String, lv: int) -> float:
	var f := SummonData.find((MilitaryData.find(StringName(kind)) as SummonerData).summon).damage
	return roundi(MilitaryData.find(StringName(kind)).stat_at(MilitaryData.Stat.MAX_SUMMONS, lv)) * MilitaryData.find(StringName(kind)).stat_at(MilitaryData.Stat.SUMMON_DAMAGE, lv) * f


## The specialisation rules (docs/military-design.md §3), as the list of what
## breaks them:
## - specialising never costs strength: level 1 at least as strong as the base
##   unit's level 3 (where it branches): HP; DPS if it attacks (ranged, melee);
##   summoners as many and as strong summons, no longer interval;
## - the ceiling is higher: level 10 stronger than the base unit's level 10:
##   more HP; more DPS if it attacks; summoners more summon output.
## The healing mage and the High Priest have no real attack: only HP counts.
func _spec_rule_breaks() -> Array[String]:
	var out: Array[String] = []
	var b3 := Config.BRANCH_MIN_LEVEL - 1
	var top := Config.MAX_UNIT_LEVEL - 1
	for id in MilitaryData.ids():
		var k := String(id)
		var sp := MilitaryData.find(id)
		if not sp.is_branch():
			continue
		var b := sp.branch_of
		var attacks := sp.role in [MilitaryData.Role.RANGED, MilitaryData.Role.MELEE]
		if MilitaryData.find(StringName(k)).stat_at(MilitaryData.Stat.HP, 0) < MilitaryData.find(StringName(b)).stat_at(MilitaryData.Stat.HP, b3) - 0.001:
			out.append("%s L1 HP" % k)
		if attacks and _dps(k, 0) < _dps(b, b3) - 0.001:
			out.append("%s L1 DPS" % k)
		if sp is SummonerData:
			for key in [MilitaryData.Stat.SUMMON_HP, MilitaryData.Stat.SUMMON_DAMAGE]:
				if sp.stat_at(key, 0) < MilitaryData.find(StringName(b)).stat_at(key, b3) - 0.001:
					out.append("%s L1 %s" % [k, MilitaryData.Stat.keys()[key]])
			if roundi(MilitaryData.find(StringName(k)).stat_at(MilitaryData.Stat.MAX_SUMMONS, 0)) < roundi(MilitaryData.find(StringName(b)).stat_at(MilitaryData.Stat.MAX_SUMMONS, b3)):
				out.append("%s L1 max_summons" % k)
			if MilitaryData.find(StringName(k)).stat_at(MilitaryData.Stat.INTERVAL, 0) > MilitaryData.find(StringName(b)).stat_at(MilitaryData.Stat.INTERVAL, b3) + 0.001:
				out.append("%s L1 interval" % k)
		if MilitaryData.find(StringName(k)).stat_at(MilitaryData.Stat.HP, top) <= MilitaryData.find(StringName(b)).stat_at(MilitaryData.Stat.HP, top):
			out.append("%s L10 HP" % k)
		if attacks and _dps(k, top) <= _dps(b, top):
			out.append("%s L10 DPS" % k)
		if sp is SummonerData and _summon_output(k, top) <= _summon_output(b, top):
			out.append("%s L10 summon output" % k)
	return out


## An idle elemental (every kind) heals its SummonData.regen share of its max
## HP per second, SUMMON_REGEN_DELAY after it was last hurt. Every kind's log
## name is its SummonData.display_name.
func _test_elemental_regen() -> void:
	var t := find_spot("lightstone", game.player_village.center + Vector2i(0, 9))
	var els: Array[Summon] = []
	var bad_labels: Array[String] = []
	for kind in SummonData.ids():
		var el: Summon = SummonerBehavior.SUMMON_SCRIPT.new()
		el.setup(game, t, t, 100.0, 1.0, String(kind))
		el.village = game.player_village
		el.uid = 7
		if el.label() != "%s 7" % SummonData.find(kind).display_name.to_lower():
			bad_labels.append(el.label())
		game.world.objects.add_child(el)
		el.take_damage(50.0)
		els.append(el)
	check(bad_labels.is_empty(), "every summon's log name is its kind's display name (%s)" % ", ".join(bad_labels))
	await wait(1.0)
	var waited := els.all(func(el: Summon) -> bool: return el.hp == 50.0)
	await wait(Config.SUMMON_REGEN_DELAY + 1.0)
	var ok := true
	for el in els:
		var rate := el.data().regen
		ok = ok and rate > 0.0 and el.hp > 50.0 and el.hp <= 50.0 + 100.0 * rate * 3.0
		el.crumble()
	check(waited and ok, "idle elementals (earth, fire, thornling) heal by their regen, %s s after they were hurt" % Config.SUMMON_REGEN_DELAY)


func _test_config() -> void:
	var min_tower := minf((BuildingData.find(&"watchtower") as TowerData).base_range, (BuildingData.find(&"wall_tower") as TowerData).base_range)
	var ranges_ok := true
	var tree_ok := true
	var curves_ok := true
	for id in MilitaryData.ids():
		var sp := MilitaryData.find(id)
		ranges_ok = ranges_ok and sp.field_range < min_tower
		if sp.is_branch():
			tree_ok = tree_ok and MilitaryData.exists(StringName(sp.branch_of)) and not MilitaryData.find(StringName(sp.branch_of)).is_branch() and not sp.recruit
		tree_ok = tree_ok and behaviors_have(sp.role) and sp.has_stat(MilitaryData.Stat.HP)
		tree_ok = tree_ok and (sp.attack == &"" or AttackData.exists(sp.attack)) and (sp.attack != &"") == (sp.role != MilitaryData.Role.SUMMONER)
		tree_ok = tree_ok and (sp is SummonerData) == (sp.role == MilitaryData.Role.SUMMONER) and (not sp is SummonerData or SummonData.exists((sp as SummonerData).summon))
		for key in sp.stats():
			var a := sp.stat_at(key, 0)
			var z := sp.stat_at(key, Config.MAX_UNIT_LEVEL - 1)
			var ends := sp.range_of(key)
			curves_ok = curves_ok and is_equal_approx(a, ends.x) and is_equal_approx(z, ends.y)
	check(Config.MAX_UNIT_LEVEL == 10, "units go up to level 10")
	check(ranges_ok, "every unit's own range is below the smallest tower range (%.1f)" % min_tower)
	check(tree_ok, "tech tree: every branch's base unit exists and is no branch itself, branches can't be recruited; roles, attacks and summons exist")
	# Which site unlocks which unit is said once (UnlockSiteData.unlocks); which units are locked too (MilitaryData.locked).
	var site_units: Array[String] = []
	for sid in UnlockSiteData.ids():
		site_units.append(UnlockSiteData.find(sid).unlocks)
	var locked_units: Array[String] = []
	for id in MilitaryData.ids():
		if MilitaryData.find(id).locked:
			locked_units.append(String(id))
	site_units.sort()
	locked_units.sort()
	check(site_units == locked_units, "every locked unit has an unlock site, and every site unlocks a locked unit (%s, %s)" % [site_units, locked_units])
	check(curves_ok, "stat curves run from their level 1 to their level 10 values")
	check(is_equal_approx(MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.DAMAGE, 3), 7.0 + 33.0 / 3.0), "every unit runs on its curves only (no pinned levels)")
	check(MilitaryData.find(&"swiftbowman").stat_at(MilitaryData.Stat.COOLDOWN, 0) * 2.0 <= MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.COOLDOWN, 2), "swiftbowman: at least twice the fire rate")
	var breaks := _spec_rule_breaks()
	check(breaks.is_empty(), "every specialisation: level 1 at least as strong as its base unit's level 3, level 10 stronger than its level 10 %s" % str(breaks))
	check(MilitaryData.find(&"crossbowman").stat_at(MilitaryData.Stat.COOLDOWN, 0) > 2.0 * MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.COOLDOWN, 2) and MilitaryData.find(&"crossbowman").field_range > MilitaryData.find(&"archer").field_range, "crossbowman: much slower fire, more range")
	check(MilitaryData.find(&"shield_bearer").stat_at(MilitaryData.Stat.HP, 0) >= 0.8 * EnemyData.find(&"orc").hp and MilitaryData.find(&"shield_bearer").stat_at(MilitaryData.Stat.HP, 0) > 1.5 * MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.HP, 0) and MilitaryData.find(&"shield_bearer").posts == [&"barracks"], "shield bearer: orc-like HP, barracks only")
	check(MilitaryData.find(&"apprentice").stat_at(MilitaryData.Stat.HP, 0) < MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.HP, 0), "HP: apprentice < archer")
	check(MilitaryData.find(&"ice_mage").stat_at(MilitaryData.Stat.SLOW, 9) < MilitaryData.find(&"ice_mage").stat_at(MilitaryData.Stat.SLOW, 0), "the ice mage's slow grows with its level")
	var top := 0
	for k in MilitaryData.ids():
		for lv in Config.MAX_UNIT_LEVEL - 1:
			top = maxi(top, MilitaryData.find(k).upgrade_cost_at(lv).gold)
	check(top <= 300 and MilitaryData.find(&"archer").upgrade_cost_at(Config.MAX_UNIT_LEVEL - 1).is_zero(), "upgrades cost at most 300 gold; none past level 10")
	check(Config.unit_revive_time(9) > Config.unit_revive_time(0), "revive time grows with the level (%.0f to %.0f s)" % [Config.unit_revive_time(0), Config.unit_revive_time(9)])
	check(BuildingData.find(&"barracks").level_table.levels.map(func(l: BarracksLevelData) -> int: return l.slots) == [1, 2, 3], "barracks: 1 / 2 / 3 benches")


func behaviors_have(role: MilitaryData.Role) -> bool:
	return MilitaryUnit.BEHAVIORS.has(role)


# --- barracks ------------------------------------------------------------------------------

var barracks: Barracks


func _test_barracks() -> void:
	var gate: Vector2i = game.player_village.gates.filter(func(g: Vector2i) -> bool: return game.map.is_road(g + (g - game.player_village.center).sign() * 2))[0]
	var out_dir := (gate - game.player_village.center).sign()
	barracks = await build("barracks", gate + out_dir * 3)
	check(barracks is Barracks and barracks.tiles().size() == 4, "barracks: a 2x2 building")
	check(barracks.capacity() == 1 and barracks.slots.size() == 1, "level 1 has one bench")
	var tower: Tower = game.world.buildings.filter(func(b: Building) -> bool: return b is Tower and b.complete)[0]
	var sb := game.army.recruit("shield_bearer")
	check(sb != null, "shield bearer recruited")
	check(game.army.station_error(sb, tower) == "A shield bearer can't serve on towers", "shield bearers are refused on towers")
	check(game.army.station(sb, barracks), "a shield bearer is sent to the barracks")
	await require_until(func() -> bool: return barracks.slots[0] == sb, 60.0)
	check(barracks.slots[0] == sb and barracks._bench_sprites[0].visible, "it sits on the bench")
	var ar := game.army.recruit("archer")
	check(game.army.station_error(ar, barracks) == "Already manned: withdraw its unit first", "a full barracks takes no one else")
	# The panel: one line per bench, per-bench actions.
	var inf := barracks.info()
	var labels: Array = inf["actions"].map(func(a: Dictionary) -> String: return a["label"])
	check(labels.any(func(l: String) -> bool: return "Withdraw shield bearer (bench 1)" == l) and labels.any(func(l: String) -> bool: return l.begins_with("Upgrade barracks")), "barracks panel: withdraw per bench and upgrade the barracks")
	# Upgrade: two benches, more range.
	var r0 := barracks.activation_range()
	check(game.construction.order_upgrade(barracks), "barracks upgrade ordered")
	barracks.upgrade_progress = barracks.upgrade_time
	barracks.finish_upgrade()
	await frames(2)
	check(barracks.level == 2 and barracks.capacity() == 2 and barracks.slots.size() == 2 and barracks.activation_range() > r0, "level 2: two benches and more range")
	check(game.army.station(ar, barracks), "an archer takes the second bench")
	await require_until(func() -> bool: return barracks.slots[1] == ar, 60.0)
	check(barracks.units().size() == 2, "both benches are taken")
	# Sortie: an enemy in range brings everyone out; they come back after.
	var c := barracks.act_center()
	var foe := spawn_dummy("goblin", c + Vector2(out_dir) * (barracks.activation_range() - 0.5), 2.0)
	var went := await wait_until(func() -> bool: return sb.out and ar.out, 5.0)
	check(went and is_instance_valid(sb.walker) and is_instance_valid(ar.walker), "an enemy within range: everyone turns out")
	if went:
		check(sb.walker.grid_pos.distance_to(barracks.bench_point(sb)) < 0.3 and sb.walker.mode in [Soldier.Mode.LEAVE, Soldier.Mode.SORTIE], "it steps down from its bench (%s, bench %s)" % [sb.walker.grid_pos, barracks.bench_point(sb)])
	var killed := await wait_until(func() -> bool: return foe.dead, 60.0)
	check(killed, "they kill it (hp %.0f, sb %s at %s, ar %s, foe at %s)" % [foe.hp, sb.state_text(), sb.walker.grid_pos if is_instance_valid(sb.walker) else Vector2.ZERO, ar.state_text(), foe.grid_pos])
	var seat := {}
	var back := await wait_until(func() -> bool:
		if is_instance_valid(sb.walker) and sb.walker.mode == Soldier.Mode.SEAT:
			seat["seen"] = true
			seat["last"] = sb.walker.grid_pos
		return not sb.out and not ar.out, 60.0)
	check(back and sb.state == MilitaryUnit.State.STATIONED and barracks._bench_sprites[0].visible, "no enemy left: they walk back to their benches")
	check(seat.get("seen", false) and Vector2(seat["last"]).distance_to(barracks.bench_point(sb)) < 0.2, "up onto the bench itself before it sits there (%s)" % str(seat))
	# Swapping posts (one unit dragged onto another): only when each fits the other's post.
	var tw_ar: MilitaryUnit = tower.garrison
	if tw_ar == null:
		tw_ar = game.army.recruit("archer")
		game.army.station(tw_ar, tower)
		await require_until(func() -> bool: return tower.garrison == tw_ar, 60.0)
	check(game.army.swap_error(sb, tw_ar) == "A shield bearer can't serve on towers", "a shield bearer in barracks and an archer on a tower can't swap")
	check(game.army.swap_error(ar, sb) == "They're on the same post" and not game.command("swap_units", {"unit": sb.nid, "other": tw_ar.nid})["ok"], "nor can two units on the same post, and the command refuses what doesn't fit")
	ar.out = true
	check(game.army.swap_error(tw_ar, ar) == "It's out fighting: wait until it's back on its bench", "a unit out on a sortie can't swap")
	ar.out = false
	check(game.command("swap_units", {"unit": tw_ar.nid, "other": ar.nid})["ok"], "an archer on a tower and one in the barracks swap posts")
	check(tw_ar.state == MilitaryUnit.State.MARCHING and ar.state == MilitaryUnit.State.MARCHING and tower.garrison == null and barracks.slots[1] == null, "both leave their posts at once")
	check(not tower.is_processing(), "the tower left unmanned doesn't process")
	check(tower.incoming == ar and barracks.incoming_slots[1] == tw_ar and tw_ar.slot == 1 and ar.slot == 0, "each heads for the other's slot")
	var swapped := await wait_until(func() -> bool: return tower.garrison == ar and barracks.slots[1] == tw_ar, 60.0)
	check(swapped and ar.state == MilitaryUnit.State.STATIONED and tw_ar.state == MilitaryUnit.State.STATIONED and barracks.slots[0] == sb, "they take up each other's posts")
	check(tower.is_processing(), "manned again, the tower processes")
	await _test_client_glow(tower)
	check(game.army.swap(ar, tw_ar), "and swap back")
	await require_until(func() -> bool: return tower.garrison == tw_ar and barracks.slots[1] == ar, 60.0)
	# Out of range: nobody moves.
	var distant := spawn_dummy("goblin", c + Vector2(out_dir) * (barracks.activation_range() + Config.SORTIE_LEASH + 3.0), 1.0)
	await wait(2.0)
	check(not sb.out and not ar.out, "an enemy beyond the range doesn't bring anyone out")
	distant.take_damage(1e9)
	# Withdraw one bench; the other stays.
	game.army.unstation(ar)
	check(barracks.slots[1] == null and barracks.slots[0] == sb, "withdrawing frees just that bench")
	await require_until(func() -> bool: return ar.state == MilitaryUnit.State.RESERVE, 60.0)


## On a co-op client, where snapshots write the tower's state and refresh it:
## the witch's glow shows while its unit is bewitched, and goes when that leaves.
func _test_client_glow(tower: Tower) -> void:
	var unit := tower.garrison
	var plain := tower.pick_sprites().size()
	game.is_client = true
	tower.enchanted = 1.0
	tower.refresh()
	await frames(2)
	var lit := tower.pick_sprites().size()
	tower.enchanted = 0.0
	tower.garrison = null
	tower.refresh()
	await frames(2)
	# Its unit's figure is gone too.
	var left := tower.pick_sprites().size()
	tower.garrison = unit
	tower.refresh()
	game.is_client = false
	await frames(2)
	check(
			lit == plain + 1 and left == plain - 1 and tower.pick_sprites().size() == plain,
			"a co-op client's tower glows while bewitched, not once its unit left (%d, %d, %d)" % [plain, lit, left],
	)


# --- HP, downing, reviving, healing -------------------------------------------------------

func _test_downing() -> void:
	var sb: MilitaryUnit = barracks.slots[0]
	# Regen on the bench.
	sb.hp = sb.max_hp() * 0.5
	var h0 := sb.hp
	await wait(2.0)
	check(sb.hp > h0, "units heal on the bench (%.1f -> %.1f, %s)" % [h0, sb.hp, sb.state_text()])
	await frames(2)
	check(barracks._bars_shown, "a hurt unit on its bench shows its HP bar")
	sb.hp = sb.max_hp()
	await frames(3)
	check(not barracks._bars_shown, "healed: the bar is gone")
	# Downed during a sortie: back on its bench after the revive time.
	sb.hp = sb.max_hp()
	var c := barracks.act_center()
	var foe := spawn_dummy("orc", c + Vector2(1.5, 0), 50.0)
	await require_until(func() -> bool: return sb.out, 5.0)
	(sb.walker as Soldier).take_damage(1e9, foe)
	check(sb.is_downed() and sb.revive_at_post and barracks.slots[0] == sb and sb.walker == null, "0 HP: downed, keeps its bench")
	check(is_equal_approx(sb.revive_left, Config.unit_revive_time(sb.level)), "revives after its level's revive time")
	check(game.army.upgrade_error(sb) != "" and game.army.station_error(sb, barracks) != "", "nothing can be done with a downed unit")
	await wait(1.5)
	check(not sb.out and barracks.slots[0] == sb and sb.is_downed(), "it doesn't turn out while downed")
	foe.take_damage(1e9)
	sb.revive_left = 0.2
	await wait(0.5)
	check(sb.state == MilitaryUnit.State.STATIONED and is_equal_approx(sb.hp, sb.max_hp()), "revived on its bench with full HP")
	# Downed while walking: revives in the reserve.
	var ar: MilitaryUnit = game.army.reserve().filter(func(u: MilitaryUnit) -> bool: return u.kind == "archer")[0]
	var tower: Tower = game.world.buildings.filter(func(b: Building) -> bool: return b is Tower and b.can_garrison() and b.garrison == null and b.incoming == null)[0]
	check(game.army.station(ar, tower), "an archer marches to a tower")
	await frames(3)
	# It looses an arrow and is downed while the arrow flies: the arrow lands
	# all the same, without an engine error (its body is freed meanwhile).
	# The arrow's own hit is measured (`hurt`: the mark's HP before and after
	# it), so a tower shooting the mark too can't pass the check.
	var walker := ar.walker as Soldier
	var mark := spawn_dummy("orc", walker.grid_pos + Vector2(8, 0), 50.0)
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	Combat.attack(game, ar, walker.muzzle_position(), mark, walker)
	var arrow: Shot = null
	for n in game.world.effects.get_children():
		if n is Shot and (n as Shot).target == mark:
			arrow = n as Shot
	var hurt: Array[float] = []
	if arrow != null:
		var lands := arrow.on_hit
		arrow.on_hit = func(t, at: Vector2) -> void:
			hurt.append(mark.hp)
			lands.call(t, at)
			hurt.append(mark.hp)
	var body: Unit = walker
	Poison.give(body, 1.0, null)
	check(not body.dead and Poison.of(body) != null, "a soldier on his way can be poisoned")
	body.take_damage(1e9)
	check(body.dead and not Poison.can_poison(body), "downed, he counts as dead: no more poison")
	check(ar.is_downed() and not ar.revive_at_post and ar.post == null and tower.incoming == null, "downed on the way: the tower is free again")
	await require_until(when_gone(walker), 2.0)
	var in_flight := is_instance_valid(arrow)
	await require_until(when_gone(arrow), 3.0)
	OS.remove_logger(errors)
	check(in_flight and not is_instance_valid(arrow) and hurt.size() == 2 and hurt[1] < hurt[0] and errors.seen.is_empty(),
			"an arrow still flying when its archer's body is gone lands (in flight: %s, hp before and after it %s, errors: %s)"
			% [in_flight, hurt, errors.seen])
	if is_instance_valid(arrow):
		arrow.queue_free()  # (timed out: it mustn't land later)
	kill(mark)
	var hud := game.hud
	hud.army_page.refresh()
	await frames(2)
	check(game.army.downed().has(ar), "the downed unit waits (dimmed) in the reserve list")
	ar.revive_left = 0.1
	await wait(0.4)
	check(ar.state == MilitaryUnit.State.RESERVE, "revived in the reserve")
	# Regen in the reserve, same speed as the bench.
	ar.hp = 1.0
	await wait(2.0)
	check(ar.hp > 1.0, "unused units heal in the reserve too")
	# Tower units can't be hurt (no body outside).
	check(game.army.station(ar, tower), "back to the tower")
	await require_until(func() -> bool: return tower.garrison == ar, 60.0)
	check(ar.walker == null, "on a tower it has no body to hit")


# --- attack effects -----------------------------------------------------------------------

## A unit of `kind` at level `lv`, stationed on a free tower; returns [unit, tower].
func _manned(kind: String, near_gate := false) -> Array:
	var tower: Tower = null
	if near_gate:  # (the wall tower nearest a gate: its road runs within reach)
		var g: Vector2i = game.player_village.gates[0]
		for b in game.world.buildings:
			if b.kind == "wall_tower" and (tower == null or Vector2(b.tile).distance_to(Vector2(g)) < Vector2(tower.tile).distance_to(Vector2(g))):
				tower = b
		for u in [tower.garrison, tower.incoming]:
			if u != null:
				game.army.unstation(u)
		await require_until(func() -> bool: return tower.garrison == null and tower.incoming == null, 30.0)
	for b in game.world.buildings:
		if tower != null:
			break
		if b is Tower and b.can_garrison() and b.garrison == null and b.incoming == null:
			tower = b
			break
	if tower == null:
		tower = await build("watchtower", game.player_village.center + Vector2i(0, -6))
	var base: StringName = MilitaryData.find(StringName(kind)).branch_of if MilitaryData.find(StringName(kind)).is_branch() else StringName(kind)
	game.economy.add("gold", 2000)
	var u := game.army.recruit(base)
	if kind != base:
		u.level = Config.BRANCH_MIN_LEVEL - 1
		check(game.army.upgrade(u, kind), "a level %d %s becomes a %s" % [Config.BRANCH_MIN_LEVEL, base, kind])
	game.army.station(u, tower)
	await require_until(func() -> bool: return tower.garrison == u, 60.0)
	return [u, tower]


func _near_tower(tower: Tower, d: float) -> Vector2:
	var c: Vector2 = tower.act_center()
	var dir := (Vector2(tower.tile) - Vector2(game.player_village.center)).normalized()
	return c + dir * d


## The speed factor a frost blast leaves `d` tiles from the enemy hit, worked
## out here from the design (docs/military-design.md §3c), not by Combat.
func _frost_at(full: float, edge_share: float, r: float, d: float) -> float:
	return 1.0 - (1.0 - full) * (1.0 - (1.0 - edge_share) * d / r)


## A still dummy walking at 1 tile/s (it doesn't move: its process is off).
func _frozen(kind: String, at: Vector2) -> Enemy:
	var e := spawn_dummy(kind, at, 20.0)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.speed = 1.0
	e.base_speed = 1.0
	return e


## The ice mage's frost blast (docs/military-design.md §3c): who it slows, how
## much by distance, how long, no damage; and how slows stack on one enemy.
func _test_frost_blast() -> void:
	await clear_enemies()
	var im := MilitaryData.find(&"ice_mage")
	var fire := MilitaryData.find(&"fire_mage")
	var frost := AttackData.find(&"frost")
	check(im.splash == fire.splash and frost.splash_share == 0.0 and frost.slow_edge_share > 0.0 and frost.slow_edge_share < 1.0,
		"the frost blast: the fire mage's radius, no splash damage, weaker at the edge (x%.2f)" % frost.slow_edge_share)
	check(AttackData.find(&"fireball").splash_share > 0.0 and AttackData.find(&"fireball").splash_share < 1.0, "a fireball splashes a share of its hit")
	var u := MilitaryUnit.new("ice_mage")
	u.village = game.player_village
	u.level = 0
	var r := u.stat(MilitaryData.Stat.SPLASH)
	var full := u.stat(MilitaryData.Stat.SLOW)
	var secs := u.stat(MilitaryData.Stat.SLOW_TIME)
	var at := Vector2(game.player_village.center) + Vector2(0, 9)
	var t := _frozen("goblin", at)
	var near := _frozen("goblin", at + Vector2(0.5, 0.0))
	var edge := _frozen("goblin", at + Vector2(0.0, r - 0.05))
	var out := _frozen("goblin", at + Vector2(-(r + 0.3), 0.0))
	var hp_t := t.hp
	var hp_near := near.hp
	var hp_edge := edge.hp
	Combat.hit(game, u, t, 10.0, null, t.hit_point())
	check(t.hp < hp_t and is_equal_approx(t.speed, full), "the enemy hit takes the damage and the full slow (x%.2f)" % t.speed)
	check(near.hp == hp_near and edge.hp == hp_edge, "the blast deals no damage")
	check(near.is_slowed() and is_equal_approx(near.speed, _frost_at(full, frost.slow_edge_share, r, 0.5)), "half a tile off: x%.3f (expected x%.3f)" % [near.speed, _frost_at(full, frost.slow_edge_share, r, 0.5)])
	check(edge.is_slowed() and is_equal_approx(edge.speed, _frost_at(full, frost.slow_edge_share, r, r - 0.05)) and edge.speed > near.speed,
		"by the edge: x%.3f, weaker (expected x%.3f)" % [edge.speed, _frost_at(full, frost.slow_edge_share, r, r - 0.05)])
	check(is_equal_approx(Combat.frost_factor(u, r), 1.0 - (1.0 - full) * frost.slow_edge_share) and Combat.frost_factor(u, r + 0.01) == 1.0, "Combat.frost_factor: the edge share at the radius, nothing beyond")
	check(not out.is_slowed() and out.speed == 1.0, "beyond the radius: not slowed")
	check(is_equal_approx(near.status.slows[0].y, secs) and is_equal_approx(edge.status.slows[0].y, secs), "everyone in the blast gets the full time (%.1f s)" % secs)
	# The top level: the centre's slowdown grows with the level, and the radius too.
	u.level = Config.MAX_UNIT_LEVEL - 1
	check(u.stat(MilitaryData.Stat.SLOW) < full and u.stat(MilitaryData.Stat.SPLASH) > r, "at the top level: a stronger slow, a wider blast")
	# Where the orb landed, if the enemy hit is gone.
	var a := _frozen("goblin", at + Vector2(3.0, 0.0))
	u.level = 0
	Combat.hit(game, u, null, 10.0, null, Iso.to_world(a.grid_pos + Vector2(0.4, 0.0)))
	check(a.is_slowed() and a.speed > full, "an orb whose target is gone still slows around where it landed (x%.2f)" % a.speed)
	# A ghost in the blast: slowed only while solid, never while faded.
	var faded := _frozen("ghost", at + Vector2(0.0, -3.0))
	var solid := _frozen("ghost", at + Vector2(0.4, -3.0))
	var hit := _frozen("goblin", at + Vector2(0.0, -3.4))
	(faded.behavior as GhostBehavior).set_faded(faded, true)
	(solid.behavior as GhostBehavior).set_faded(solid, false)
	Combat.hit(game, u, hit, 10.0, null, hit.hit_point())
	check(faded.is_faded() and not faded.is_slowed() and is_equal_approx(faded.speed, 1.0), "a faded ghost in the blast isn't slowed")
	check(not solid.is_faded() and solid.is_slowed() and solid.speed < 1.0, "a solid ghost in it is (x%.2f)" % solid.speed)
	# Slows stack by strength, each with its own time.
	var s := _frozen("goblin", at + Vector2(-3.0, 0.0))
	s.slow(0.4, 1.0)
	s.slow(0.8, 3.0)
	check(is_equal_approx(s.speed, 0.4) and s.status.slows.size() == 2, "it walks at the strongest slow; a weaker, longer one waits")
	s.status.tick(1.2)
	check(s.is_slowed() and is_equal_approx(s.speed, 0.8), "the strong one wears off: the weaker one counts")
	s.status.tick(2.0)
	check(not s.is_slowed() and is_equal_approx(s.speed, 1.0), "then none: full speed")
	s.slow(0.8, 1.0)
	s.slow(0.4, 2.0)
	check(s.status.slows.size() == 1 and is_equal_approx(s.speed, 0.4), "a stronger slow replaces a weaker one that would run out before it")
	s.slow(0.8, 1.0)
	check(s.status.slows.size() == 1, "a weaker, shorter slow adds nothing")
	s.slow(0.4, 3.0)
	check(s.status.slows.size() == 1 and is_equal_approx(s.status.slows[0].y, 3.0), "the same strength again: its time renewed")
	s.slow(0.2, 1.0)
	s.status.tick(1.5)
	check(is_equal_approx(s.speed, 0.4), "a weaker slow that outlasts a stronger one isn't lost")
	s.status.end_slow()
	check(not s.is_slowed() and s.status.slows.is_empty() and is_equal_approx(s.speed, 1.0), "shaking off the frost clears every slow")
	s.slow(0.4, 2.0)
	s.status.tick(1.0)
	s.slow(0.7, 2.0)
	s.status.tick(1.1)
	check(s.is_slowed() and is_equal_approx(s.speed, 0.7), "an edge hit never lengthens a centre hit's strong slow")
	for e in [t, near, edge, out, a, s, faded, solid, hit]:
		(e as Enemy).process_mode = Node.PROCESS_MODE_INHERIT
	await clear_enemies()


func _test_effects() -> void:
	await clear_enemies()
	# Fire mage: splash + explosion.
	var fm: Array = await _manned("fire_mage")
	var p := _near_tower(fm[1], 2.0)
	var a := spawn_dummy("orc", p, 20.0)
	var b := spawn_dummy("orc", p + Vector2(0.4, 0.3), 20.0)
	var bhp := b.hp
	var ahp := a.hp
	var exploded := await wait_until(func() -> bool: return game.world.effects.get_children().any(func(n: Node) -> bool: return n.get_script() == Combat.BURST_SCRIPT and n.kind == "explosion"), 10.0)
	await wait(0.3)
	check(exploded, "fireballs explode")
	check(a.hp < ahp and b.hp < bhp, "the explosion also hurts enemies next to the one hit")
	await clear_enemies()
	game.army.unstation(fm[0])
	# Ice mage: slow.
	var im: Array = await _manned("ice_mage")
	var e := spawn_dummy("goblin", _near_tower(im[1], 2.0), 20.0)
	e.speed = 1.0
	e.base_speed = 1.0
	var slowed := await wait_until(func() -> bool: return e.is_slowed(), 10.0)
	check(slowed and e.speed < 1.0 and is_equal_approx(e.speed, MilitaryData.find(&"ice_mage").stat_at(MilitaryData.Stat.SLOW, 0)), "frost orbs slow the enemy hit (x%.2f)" % e.speed)
	var blasted := game.world.effects.get_children().any(func(n: Node) -> bool: return n.get_script() == Combat.BURST_SCRIPT and n.kind == "frost")
	check(blasted, "a frost orb bursts in a frost blast")
	e.speed = 0.0
	await clear_enemies()
	game.army.unstation(im[0])
	# Spatial mage: pushed back along its road, then immune for a while.
	var sm: Array = await _manned("spatial_mage", true)
	# An enemy on its own road, as close to the tower as the road comes (within range).
	var w := spawn_dummy("goblin", _near_tower(sm[1], 2.0), 20.0)
	var best := -1
	var best_d := INF
	for i in range(1, w.path.size()):
		var d: float = w.path[i].distance_to(sm[1].act_center())
		if d < best_d:
			best_d = d
			best = i
	w.path_index = best
	w.set_grid_pos(w.path[best])
	# (By its distance from the village centre: by the gate it lays siege, and then remaining() counts that, not road steps.)
	var mid := Vector2(game.player_village.center)
	var away0 := w.grid_pos.distance_to(mid)
	var pushed := await wait_until(func() -> bool: return w.grid_pos.distance_to(mid) > away0 + 0.5, 10.0)
	check(pushed and best_d < sm[1].act_range(), "warp orbs throw the enemy back along its road, away from the village (%.1f -> %.1f tiles from the centre)" % [away0, w.grid_pos.distance_to(mid)])
	check(w.status != null and w.status.push_immune > 0.0, "after a push it's immune to pushes for a while")
	if not pushed:
		print("    push: tower %s at %s (range %.1f), unit %s state %d, enemy at %s sieging %s inside %s dead %s, best_d %.1f" % [sm[1].label(), sm[1].tile, sm[1].act_range(),
			sm[0].label(), sm[0].state, w.current_tile(), w.is_sieging(), game.player_village.rect.grow(-1).has_point(w.current_tile()), w.dead, best_d])
	await clear_enemies()
	game.army.unstation(sm[0])
	# Healing mage: heals units and heroes of every village, not summons.
	var hm: Array = await _manned("healing_mage")
	var tw: Tower = hm[1]
	check(is_equal_approx(HealerBehavior.heal_radius(tw, hm[0]), tw.act_range()) and not is_equal_approx(tw.act_range(), hm[0].stat(MilitaryData.Stat.RADIUS)), "in a tower it heals as far as the tower reaches (%.1f tiles, not its own %.1f)" % [tw.act_range(), hm[0].stat(MilitaryData.Stat.RADIUS)])
	var hurt := game.army.recruit("archer")
	var far: Soldier = game.army._spawn_walker(hurt, tw.outer_tile())
	far.set_process(false)
	hurt.state = MilitaryUnit.State.MARCHING
	far.set_grid_pos(tw.act_center() + Vector2(tw.act_range() - 0.15, 0.0))
	hurt.hp = 5.0
	check(await wait_until(func() -> bool: return hurt.hp > 5.0, 10.0), "a unit near the edge of the tower's range gets healed")
	far.set_grid_pos(tw.act_center() + Vector2(tw.act_range() + 0.6, 0.0))
	await frames(2)
	var hp1 := hurt.hp
	await wait(MilitaryData.find(&"healing_mage").stat_at(MilitaryData.Stat.COOLDOWN, hm[0].level) * 2.0 + 0.5)
	check(is_equal_approx(hurt.hp, hp1), "one just outside it doesn't")
	far.queue_free()
	hurt.walker = null
	hurt.state = MilitaryUnit.State.RESERVE
	var field: Soldier = game.army._spawn_walker(hurt, tw.outer_tile())
	field.set_process(false)
	check(is_equal_approx(HealerBehavior.heal_radius(field, hm[0]), hm[0].stat(MilitaryData.Stat.RADIUS)), "out of a tower (in the field): its own radius (%.1f tiles)" % hm[0].stat(MilitaryData.Stat.RADIUS))
	field.queue_free()
	hurt.walker = null
	var hero := game.hero
	hero.hp = hero.max_hp() * 0.4
	var hero_home := hero.grid_pos
	hero.set_grid_pos(hm[1].act_center() + Vector2(0.5, 0.5))
	var el: Summon = SummonerBehavior.SUMMON_SCRIPT.new()
	el.setup(game, hm[1].outer_tile(), hm[1].outer_tile(), 50.0, 1.0)
	el.village = game.player_village
	game.world.objects.add_child(el)
	el.hp = 10.0
	el._busy_left = 1e9  # (no regen of its own meanwhile)
	var h0 := hero.hp
	var healed := await wait_until(func() -> bool: return hero.hp > h0, 10.0)
	check(healed, "the healing mage heals the hero nearby")
	check(el.hp == 10.0, "summons aren't healed")
	el.crumble()
	await _test_elemental_regen()
	# A walking unit nearby of this village gets healed too.
	var ar := game.army.recruit("archer")
	var s: Soldier = game.army._spawn_walker(ar, hm[1].outer_tile())
	s.set_grid_pos(hm[1].act_center() + Vector2(0.4, 0.4))
	s.set_process(false)  # (it just stands there)
	ar.state = MilitaryUnit.State.MARCHING  # (no reserve regen)
	ar.hp = 5.0
	var got := await wait_until(func() -> bool: return ar.hp > 5.0, 10.0)
	check(got, "it heals allied units out in the field")
	ar.state = MilitaryUnit.State.RESERVE
	s.queue_free()
	ar.walker = null
	hero.set_grid_pos(hero_home)
	game.army.unstation(hm[0])
	# Fire summoner: fire elementals hover, hit hard, explode when killed.
	await clear_enemies()
	var fs: Array = await _manned("fire_summoner")
	var foe := spawn_dummy("orc", _near_tower(fs[1], 2.5), 50.0)
	var beh: SummonerBehavior = fs[0].behavior
	var summoned := await wait_until(func() -> bool: return not beh.summons.is_empty(), 20.0)
	check(summoned and beh.summons[0].summon == "fire", "the fire summoner summons fire elementals")
	if summoned:
		var fe: Summon = beh.summons[0]
		var expected := MilitaryData.find(&"fire_summoner").stat_at(MilitaryData.Stat.SUMMON_HP, 0) * SummonData.find(&"fire").hp
		check(is_equal_approx(fe.max_hp, expected), "less HP (%.0f), more damage (%.1f)" % [fe.max_hp, fe.damage])
		check(MilitaryData.find(&"fire_summoner").stat_at(MilitaryData.Stat.INTERVAL, 0) < MilitaryData.find(&"summoner").stat_at(MilitaryData.Stat.INTERVAL, 0), "it summons faster than a summoner")
		var r := SummonData.find(&"fire").explode_radius
		var close := await wait_until(when_gone(fe, func(x: Object) -> bool: return not x.dead and x.grid_pos.distance_to(foe.grid_pos) <= r), 20.0)
		check(close, "the fire elemental reaches the orc")
		if close:
			var before := foe.hp
			fe.take_damage(fe.hp + 1.0)
			var blast: float = fe.damage * SummonData.find(&"fire").explode * (1.0 + Combat.holy_bonus(game, fe.grid_pos))
			check(fe.dead and is_equal_approx(before - foe.hp, blast), "killed, it explodes: %.1f fire damage to the orc (%.1f)" % [before - foe.hp, blast])
	var fresh := await wait_until(func() -> bool: return not beh.summons.is_empty(), 20.0)
	if fresh:
		var fe2: Summon = beh.summons[0]
		var full := fe2.max_hp
		var burned := await wait_until(when_gone(fe2, func(x: Object) -> bool: return x.dead or x.hp < full), 20.0)
		check(burned, "hitting burns the fire elemental itself")
	await require_until(func() -> bool: return not beh.summons.is_empty(), 20.0)
	var left := foe.hp
	game.army.unstation(fs[0])
	await frames(2)
	check(is_equal_approx(foe.hp, left), "dismissed, fire elementals don't explode")
	foe.take_damage(1e9)
	await clear_enemies()
	# Druid: thornlings, slow and tough; every blow roots (docs/military-design.md §3b).
	var dr: Array = await _manned("druid")
	var dbeh: SummonerBehavior = dr[0].behavior
	var dfoe := spawn_dummy("orc", _near_tower(dr[1], 2.5), 50.0)
	var grown := await wait_until(func() -> bool: return not dbeh.summons.is_empty(), 20.0)
	check(grown and dbeh.summons[0].summon == "thorn" and dbeh.summons[0].label().begins_with("thornling"), "the druid calls up thornlings")
	if grown:
		var th: Summon = dbeh.summons[0]
		check(is_equal_approx(th.max_hp, MilitaryData.find(&"druid").stat_at(MilitaryData.Stat.SUMMON_HP, 0) * SummonData.find(&"thorn").hp) and is_equal_approx(th.root_time, MilitaryData.find(&"druid").stat_at(MilitaryData.Stat.ROOT, 0)), "more HP (%.0f), roots for %.1f s" % [th.max_hp, th.root_time])
		check(th.speed < SummonData.find(&"earth").speed, "slower than an earth elemental")
		check(await wait_until(func() -> bool: return dfoe.is_rooted(), 20.0), "its blow roots the enemy")
	dfoe.take_damage(1e9)
	game.army.unstation(dr[0])
	await clear_enemies()
	var walker := game.waves.spawn_at("goblin", game.map.land_spawns()[0], game.player_village, 1)
	walker.max_hp = 1e9  # (nothing near may kill it meanwhile)
	walker.hp = walker.max_hp
	await wait(0.5)
	var immunity := SummonData.find(&"thorn").root_immunity
	check(walker.root(1.0, immunity) and walker.is_rooted(), "rooted")
	var at := walker.grid_pos
	await wait(0.7)
	check(walker.grid_pos.distance_to(at) < 0.01, "a rooted enemy doesn't walk")
	check(not walker.root(1.0, immunity), "no root on top of a root")
	await wait(0.6)
	check(not walker.is_rooted() and walker.grid_pos.distance_to(at) > 0.05, "the roots let go: it walks on")
	check(not walker.root(1.0, immunity), "then it is immune for a while")
	await wait(immunity + 0.2)
	check(walker.root(0.5, immunity), "and can be rooted again after it")
	var gar := game.waves.spawn_at("gargoyle", game.map.land_spawns()[0], game.player_village, 1)
	check(not gar.root(1.0, immunity), "flyers can't be rooted")
	await clear_enemies()
	# A summoner in the barracks steps outside and summons there; it can be hit.
	var su := game.army.recruit("summoner")
	for u in barracks.units():
		game.army.unstation(u)
	await frames(2)
	check(game.army.station(su, barracks), "a summoner can sit in the barracks")
	await require_until(func() -> bool: return barracks.slots[0] == su, 60.0)
	var sfoe := spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((barracks.act_center() + Vector2(2.5, 0)).round()))), 50.0)
	var sbeh: SummonerBehavior = su.behavior
	var summoned_out := await wait_until(func() -> bool: return su.out and not sbeh.summons.is_empty(), 30.0)
	check(summoned_out, "an enemy near: it goes out and summons")
	check(
			is_instance_valid(su.walker) and su.walker.is_in_group(Groups.MELEE_DEFENDERS)
			and not su.has_stat(MilitaryData.Stat.DAMAGE),
			"out there enemies can attack it; it has no attack of its own")
	# A witch goes for it too, though it never attacks her (no manned tower near).
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	var witch := spawn_dummy("witch", su.walker.grid_pos + Vector2(2.0, 0.5), 50.0)
	var wb: WitchBehavior = witch.behavior
	var aimed := await wait_until(func() -> bool: return is_instance_valid(su.walker) and wb.target == su.walker, 10.0)
	check(aimed, "a witch casts at a summoner out of its barracks, though it never attacks her")
	witch.take_damage(1e9)
	sfoe.take_damage(1e9)
	var home := await wait_until(func() -> bool: return not su.out, 60.0)
	check(home and sbeh.summons.is_empty(), "back on its bench, its summons are dismissed")


# --- specialising, the upgrade dialog -----------------------------------------------------

func _test_branching() -> void:
	var hud := game.hud
	game.economy.add("gold", 3000)
	var ap := game.army.recruit("apprentice")
	check(ap.upgrade_options().size() == 1, "a level 1 apprentice can only level up")
	var dlg: UpgradeDialog = hud.upgrade_dialog
	hud.open_upgrade(ap)
	await frames(2)
	var locked: Array = dlg.cards.filter(func(c: UpgradeCard) -> bool: return c.locked)
	check(dlg.visible and dlg.cards.size() == 5 and locked.size() == 4 and dlg.title.text == "Apprentice 1", "level 1: the level-up and the four mages, greyed out under a lock (%s)" % dlg.title.text)
	check(locked.all(func(c: UpgradeCard) -> bool: return c.buy.disabled and c.picture.disabled and IconTokens.plain(c.buy) == "After level %d" % Config.BRANCH_MIN_LEVEL), "their buttons say \"After level %d\" and do nothing" % Config.BRANCH_MIN_LEVEL)
	check(IconTokens.plain(dlg.cards[0].buy).begins_with("+1 level  -") and not dlg.cards[0].buy.disabled, "the level-up comes first: \"%s\"" % IconTokens.plain(dlg.cards[0].buy))
	var lvl_facts := UpgradeDialog.fact_lines(UpgradeDialog.facts("apprentice", 0, ap.upgrade_options()[0]))
	check(lvl_facts.size() >= 2 and lvl_facts.all(func(t: String) -> bool: return t.begins_with("+")), "a level-up shows what it adds (%s)" % ", ".join(lvl_facts))
	var fire_facts := UpgradeDialog.fact_lines(UpgradeDialog.facts("apprentice", 0, {"to": "fire_mage", "level": 0, "cost": Cost.new()}))
	check(fire_facts[0].ends_with("{dmg}/hit") and fire_facts[1].ends_with("{dmg}/s"), "an attacker shows its damage per hit, then per second (%s)" % ", ".join(fire_facts))
	check(not fire_facts[0].begins_with("+") and "deals fire AoE" in fire_facts,"a specialisation shows its own level 1 and its short description (%s)" % ", ".join(fire_facts))
	var heal_facts := UpgradeDialog.fact_lines(UpgradeDialog.facts("apprentice", 2, {"to": "healing_mage", "level": 0, "cost": Cost.new()}))
	var priest_facts := UpgradeDialog.fact_lines(UpgradeDialog.facts("acolyte", 2, {"to": "high_priest", "level": 0, "cost": Cost.new()}))
	check(heal_facts[0].begins_with("heals allies ") and heal_facts[0].ends_with("{hp}/s") and not "heals allies" in MilitaryData.find(&"healing_mage").short_description, "the healing mage: \"heals allies N {hp}/s\" first, above its HP (%s)" % ", ".join(heal_facts))
	check(priest_facts[0].begins_with("buffs allies +") and priest_facts[0].ends_with("% {dmg}"), "the High Priest: \"%s\"" % priest_facts[0])
	ap.level = Config.BRANCH_MIN_LEVEL - 1
	var kinds: Array = ap.upgrade_options().map(func(o: Dictionary) -> String: return o["to"])
	check(kinds == ["apprentice", "fire_mage", "ice_mage", "healing_mage", "spatial_mage"], "from level %d: level up or one of four mages" % Config.BRANCH_MIN_LEVEL)
	await require_until(func() -> bool: return not dlg.cards[1].locked, 2.0)  # (it follows the unit every quarter second)
	check(dlg.cards.size() == 5 and dlg.cards.all(func(c: UpgradeCard) -> bool: return not c.locked) and dlg.title.text == "Apprentice %d" % Config.BRANCH_MIN_LEVEL, "reaching level %d while it's open unlocks them" % Config.BRANCH_MIN_LEVEL)
	check(on_screen(dlg), "the dialog fits on screen (%s)" % dlg.get_global_rect())
	var ice: UpgradeCard = (dlg.cards.filter(func(c: UpgradeCard) -> bool: return c.to == "ice_mage")[0] as UpgradeCard)
	# Too poor while it's open: greyed out, the price red; gold earned meanwhile turns it on (also the trade dialog's buttons).
	var gold_had := game.economy.amount("gold")
	var ice_cost := ice.cost.gold
	game.economy.set_amounts({"gold": ice_cost - 1})
	await frames(2)
	var ice_btn: Button = ice.buy
	var ice_words := ice_btn.get_node("Rich") as RichTextLabel
	var poor := ice_btn.disabled and ice.picture.disabled and ice_words.get_theme_color("default_color") == UiTheme.BAD
	var dimmed := ice_words.modulate.a < 1.0
	game.economy.add("gold", 1, "kills")
	await frames(2)
	check(poor and not ice_btn.disabled and dlg.visible, "too little gold: the option is greyed out, its price red; gold earned while the dialog is open turns it on")
	check(dimmed and ice_words.modulate == Color.WHITE, "its words are dimmed only while it is greyed out")
	var five: int = Config.EMERGENCY_TRADE_GOLD[Economy.Res.MATERIALS] * 5
	game.economy.set_amounts({"gold": five - 1})
	await frames(2)
	var trade_off := not hud.trade_dialog.bundle_buttons[0].disabled and hud.trade_dialog.bundle_buttons[1].disabled
	game.economy.add("gold", 1, "kills")
	await frames(2)
	check(trade_off and not hud.trade_dialog.bundle_buttons[1].disabled, "the trade dialog's buttons follow the gold too")
	game.economy.add("gold", gold_had - game.economy.amount("gold"))
	await frames(2)
	# "?": the library on its units tab, the dialog still open behind it.
	await tap(ice.help)
	await frames(2)
	check(hud.library.visible and hud.library.tab == "units" and dlg.visible, "\"?\" opens the library on the units tab, the dialog stays open")
	hud.library.close()
	await frames(2)
	# A level-up with gold for more: it stays open, now for the next level.
	var lv := ap.level
	await tap(dlg.cards[0].buy)
	await frames(2)
	check(ap.level == lv + 1 and dlg.visible and dlg.title.text == "Apprentice %d" % (lv + 2), "a level-up with gold left for more: the dialog stays, now for level %d" % (lv + 2))
	await tap((dlg.cards.filter(func(c: UpgradeCard) -> bool: return c.to == "ice_mage")[0] as UpgradeCard).picture)
	await frames(2)
	check(ap.kind == "ice_mage" and ap.level == 0 and dlg.visible and dlg.cards.size() == 1 and dlg.title.text == "Ice Mage 1", "its picture upgrades too: an ice mage 1, and the dialog offers its level 2")
	# Only enough for one: it closes after it.
	game.economy.set_amounts({"gold": ap.upgrade_cost().gold})
	await tap(dlg.cards[0].picture)
	await frames(2)
	check(ap.level == 1 and not dlg.visible, "with no gold left for another, it closes after the upgrade")
	game.economy.add("gold", 3000)
	# Downed: everything greyed out, the title says why.
	hud.open_upgrade(ap)
	game.army.down(ap)
	await require_until(func() -> bool: return dlg.title.text.begins_with("Downed"), 2.0)
	check(dlg.title.text == "Downed: Ice Mage 2" and dlg.cards.all(func(c: UpgradeCard) -> bool: return c.buy.disabled), "downed: \"%s\", and nothing can be bought" % dlg.title.text)
	ap.revive_left = 0.0
	await require_until(func() -> bool: return not dlg.title.text.begins_with("Downed"), 2.0)
	check(dlg.title.text == "Ice Mage 2" and not dlg.cards[0].buy.disabled, "back on its feet: it can be upgraded again")
	ap.train_xp = ap.train_xp_needed() * 0.5
	await require_until(func() -> bool: return dlg.cards[0].bar.visible, 2.0)
	var bar: ProgressBar = dlg.cards[0].bar
	check(bar.visible and is_equal_approx(bar.value, 0.5), "a unit trained halfway: a bar under its level-up")
	# Portrait: the cards stacked; too many for the screen, they scroll.
	var ap2 := game.army.recruit("apprentice")
	ap2.level = Config.BRANCH_MIN_LEVEL - 1
	hud.open_upgrade(ap2)
	await frames(2)
	check(not dlg.scroll.get_h_scroll_bar().visible, "landscape, room for all: no scrollbar")
	for sz: Vector2i in [Vector2i(720, 1280), Vector2i(1280, 720)]:
		get_window().size = sz
		get_viewport().size = sz
		await frames(6)
		var tall := sz.y > sz.x
		var sb: ScrollBar = dlg.scroll.get_v_scroll_bar() if tall else dlg.scroll.get_h_scroll_bar()
		var axis := 1 if tall else 0
		var needed := dlg.list.get_combined_minimum_size()[axis] > dlg.scroll.size[axis] + 0.5
		var stacked := dlg.cards[1].content.get_global_rect().position.y > dlg.cards[0].content.get_global_rect().end.y - 1.0
		var first_size := dlg.cards[0].content.size
		check(dlg.cards.all(func(c: UpgradeCard) -> bool: return c.content.size.is_equal_approx(first_size)), "%dx%d: every card the same size (%s)" % [sz.x, sz.y, first_size])
		check(on_screen(dlg) and stacked == tall and sb.visible == needed, "%dx%d: it fits, %s%s (%s in %s)" % [sz.x, sz.y, "stacked" if tall else "side by side", ", with a scrollbar" if sb.visible else ", no scrollbar", dlg.get_global_rect(), get_viewport().get_visible_rect().size])
		# Less room than all of them need (a large UI size, a phone's cutout): they scroll.
		var room: Vector2 = hud._root.size
		hud._root.size = Vector2(minf(room.x, 900.0), minf(room.y, 900.0))
		dlg.refit()
		await frames(3)
		needed = dlg.list.get_combined_minimum_size()[axis] > dlg.scroll.size[axis] + 0.5
		check(needed and sb.visible and Rect2(hud._root.get_global_rect()).encloses(dlg.get_global_rect()), "%dx%d with less room: it still fits, and scrolls (%s)" % [sz.x, sz.y, dlg.get_global_rect()])
		check(sb.size[1 - axis] >= 12.0, "%dx%d: the scrollbar is thick enough for a finger (%.0f px; the theme's Finger*ScrollBar)" % [sz.x, sz.y, sb.size[1 - axis]])
		hud._root.size = room
	dlg.refit()
	await frames(3)
	var x_rect := dlg.close_button.get_global_rect()
	check(x_rect.size.x == x_rect.size.y and absf(x_rect.get_center().y - dlg.title.get_global_rect().get_center().y) < 2.0 and absf(x_rect.end.x - dlg.scroll.get_global_rect().end.x) < 2.0, "a square X beside the title, on the right (%s)" % x_rect)
	await tap(dlg.close_button)
	await frames(2)
	check(not dlg.visible, "the X closes it")
	dlg.close()
	# Training progress takes its share off the next level's gold, 1:1; specialising stays full price.
	var tr := game.army.recruit("archer")
	tr.level = Config.BRANCH_MIN_LEVEL - 1
	var full := MilitaryData.find(&"archer").upgrade_cost_at(tr.level).gold
	tr.train_xp = tr.train_xp_needed() * 0.6
	var part := tr.upgrade_cost().gold
	var branch_full: bool = tr.upgrade_options().filter(func(o: Dictionary) -> bool: return o["to"] == "crossbowman")[0]["cost"] == MilitaryData.find(&"crossbowman").branch_cost
	check(part == roundi(full * 0.4) and branch_full, "60 %% trained leaves 40 %% of the level's gold (%d of %d); a specialisation costs its full price" % [part, full])
	game.economy.add("gold", 1000)
	var gold_before := game.economy.amount("gold")
	game.army.upgrade(tr)
	check(gold_before - game.economy.amount("gold") == part and tr.train_xp == 0.0 and tr.upgrade_cost().gold == MilitaryData.find(&"archer").upgrade_cost_at(tr.level).gold, "the upgrade charges the rest and resets the training")


# --- the acolyte line: holy damage, the Inquisitor, the High Priest ---------------------------

func _test_holy() -> void:
	await clear_enemies()
	for t in game.world.towers():
		if t.garrison:
			game.army.unstation(t.garrison)
	for u in barracks.units():
		game.army.unstation(u)
	await frames(2)
	# Config: the factors and flags of docs/acolyte-design.md, the chapel.
	var want := {"goblin": 0.75, "skeleton": 1.25, "ghoul": 1.25, "orc": 0.75, "witch": 1.0, "rat": 1.0, "thief": 0.75, "gargoyle": 0.75, "necromancer": 1.5, "vampire": 1.5}
	var factors_ok := true
	for k in want:
		factors_ok = factors_ok and is_equal_approx(EnemyData.find(k).resist.holy, want[k])
	check(factors_ok, "holy factors per enemy kind as designed")
	check(EnemyData.ids().filter(func(k: StringName) -> bool: return EnemyData.find(k).unholy) == [&"skeleton", &"ghoul", &"necromancer", &"vampire", &"ghost"], "skeletons, ghouls, necromancers, vampires and ghosts are unholy")
	check(MilitaryData.find(&"acolyte").locked and UnlockSiteData.find(&"chapel").unlocks == "acolyte" and UnlockSiteData.find(&"chapel").wave == 6 and UnlockSiteData.find(&"chapel").distance == Vector2(16, 24), "the acolyte is unlocked at the ruined chapel, from wave 6, 16-24 tiles out")
	check(MilitaryData.find(&"acolyte").cost.to_dict() == {"gold": 50} and MilitaryData.find(&"acolyte").field_range < MilitaryData.find(&"archer").field_range, "acolyte: 50 gold, shorter field range than the archer")
	check(absf(MilitaryData.find(&"acolyte").stat_at(MilitaryData.Stat.HP, 0) - MilitaryData.find(&"archer").stat_at(MilitaryData.Stat.HP, 0)) < 0.01 and _dps("acolyte", 9) <= _dps("archer", 9) and _dps("acolyte", 9) > 0.7 * _dps("archer", 9), "acolyte: archer HP, a little less DPS")
	check(MilitaryData.find(&"inquisitor").posts == [&"barracks"], "the inquisitor never goes on towers")
	# Damage taken.
	var gob := spawn_dummy("goblin", Vector2(far), 50.0)
	var h0 := gob.hp
	gob.take_damage(10.0, null, Damage.Category.HOLY)
	check(is_equal_approx(h0 - gob.hp, 7.5), "a goblin takes x0.75 holy damage")
	var sk := spawn_dummy("skeleton", Vector2(far), 50.0)
	h0 = sk.hp
	sk.take_damage(10.0, null, Damage.Category.HOLY)
	check(is_equal_approx(h0 - sk.hp, 12.5), "a skeleton takes x1.25")
	sk.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 1.0, 1000.0)
	h0 = sk.hp
	sk.take_damage(10.0, null, Damage.Category.HOLY)
	check(is_equal_approx(h0 - sk.hp, 25.0), "raised by a necromancer: twice that again")
	h0 = sk.hp
	sk.take_damage(10.0, null, Damage.Category.MELEE)
	check(is_equal_approx(h0 - sk.hp, 10.0), "other damage isn't changed")
	await clear_enemies()
	# The acolyte: a beam from above, holy damage.
	var ac: Array = await _manned("acolyte")
	var tw: Tower = ac[1]
	var foe := spawn_dummy("skeleton", _near_tower(tw, 1.5), 50.0)
	var fh := foe.hp
	var beamed := await wait_until(func() -> bool: return game.world.effects.get_children().any(func(n: Node) -> bool: return n.get_script() == Combat.BURST_SCRIPT and n.kind == "holy_beam"), 15.0)
	check(beamed and foe.hp < fh, "an acolyte on a tower strikes with a beam of light from above")
	check(tw._unit_sprite.get_node_or_null("Glow") != null, "it glows on its tower")
	await clear_enemies()
	# Turning into an inquisitor on a tower: it walks back into the reserve.
	var acu: MilitaryUnit = ac[0]
	await require_until(func() -> bool: return acu.state == MilitaryUnit.State.STATIONED, 60.0)
	acu.level = Config.BRANCH_MIN_LEVEL - 1
	game.economy.add("gold", 500)
	check(game.army.upgrade(acu, "inquisitor"), "an acolyte on a tower can still become an inquisitor")
	check(tw.garrison == null and tw._unit_sprite.get_node_or_null("Glow") == null, "it leaves the tower at once")
	check(await wait_until(func() -> bool: return acu.state == MilitaryUnit.State.RESERVE, 90.0), "and walks back into the reserve")
	# The hunt: witches, then the unholy, then the rest, by effective distance.
	var hunt := MilitaryData.find(&"inquisitor") as InquisitorData
	var w := spawn_dummy("witch", Vector2(far), 50.0)
	var s2 := spawn_dummy("skeleton", Vector2(far), 50.0)
	var g2 := spawn_dummy("goblin", Vector2(far), 50.0)
	check(Soldier._hunt_distance(w, 6.0, hunt) < Soldier._hunt_distance(g2, 2.5, hunt), "a witch 6 tiles away beats a goblin 2.5 tiles away")
	check(Soldier._hunt_distance(s2, 3.0, hunt) < Soldier._hunt_distance(g2, 1.5, hunt), "a skeleton 3 tiles away beats a goblin 1.5 tiles away")
	check(is_equal_approx(Soldier._hunt_distance(w, 8.0, hunt), 8.0) and is_equal_approx(Soldier._hunt_distance(s2, 5.5, hunt), 5.5), "beyond their caps they count like anyone")
	await clear_enemies()
	# In the barracks it goes for the witch first.
	game.army.station(acu, barracks)
	await require_until(func() -> bool: return barracks.slots[0] == acu, 60.0)
	var bc := barracks.act_center()
	var near_gob := spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(1.5, 0)).round()))), 200.0)
	var far_witch := spawn_dummy("witch", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(-3.5, 0)).round()))), 200.0)
	var went := await wait_until(func() -> bool: return acu.out and is_instance_valid(acu.walker) and acu.walker.target == far_witch, 20.0)
	check(went, "out on a sortie the inquisitor goes for the witch, not the nearer goblin")
	near_gob.take_damage(1e9)
	far_witch.take_damage(1e9)
	await require_until(func() -> bool: return not acu.out, 60.0)
	game.army.unstation(acu)
	await clear_enemies()
	# An acolyte out of the barracks becomes an inquisitor: the one out there looks (and walks) like one.
	game.economy.add("gold", 500)
	var ac2 := game.army.recruit("acolyte")
	ac2.level = Config.BRANCH_MIN_LEVEL - 1
	game.army.station(ac2, barracks)
	await require_until(func() -> bool: return ac2.state == MilitaryUnit.State.STATIONED, 60.0)
	var bait := spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(1.5, 0)).round()))), 200.0)
	var ac2_out := await wait_until(func() -> bool: return ac2.out and is_instance_valid(ac2.walker), 20.0)
	var body := ac2.walker as Soldier
	var glowed := ac2_out and body.sprite.get_node_or_null("Glow") != null
	check(ac2_out and game.army.upgrade(ac2, "inquisitor") and ac2.walker == body, "an acolyte out on a sortie becomes an inquisitor")
	check(glowed and body.sprite.get_meta("unit_kind", "") == "inquisitor" and body.sprite.get_node_or_null("Glow") == null and is_equal_approx(body.speed, MilitaryData.find(&"inquisitor").speed),
		"the one out there turns into an inquisitor at once: its look (no acolyte glow) and its speed")
	bait.take_damage(1e9)
	await require_until(func() -> bool: return not ac2.out, 60.0)
	game.army.unstation(ac2)
	await clear_enemies()
	# The High Priest's aura.
	var hp1: Array = await _manned("high_priest")
	var pt: Tower = hp1[1]
	var pu: MilitaryUnit = hp1[0]
	await require_until(func() -> bool: return pu.state == MilitaryUnit.State.STATIONED, 60.0)
	await frames(2)
	var edge := pt.act_center() + Vector2(pt.act_range() - 0.1, 0.0)
	var out := pt.act_center() + Vector2(pt.act_range() + 0.3, 0.0)
	check(is_equal_approx(Combat.holy_bonus(game, edge), MilitaryData.find(&"high_priest").stat_at(MilitaryData.Stat.AURA, 0)) and Combat.holy_bonus(game, out) == 0.0, "a High Priest on a tower: +%d %% damage as far as the tower reaches" % roundi(MilitaryData.find(&"high_priest").stat_at(MilitaryData.Stat.AURA, 0) * 100))
	check(is_equal_approx(Combat.necro_slow(game, edge), 2.0) and Combat.necro_slow(game, out) == 1.0, "necromancers in it raise twice as slowly")
	pu.level = Config.MAX_UNIT_LEVEL - 1
	await frames(1)
	check(is_equal_approx(Combat.holy_bonus(game, edge), 0.2), "+20 %% at level 10")
	var lit_in := await ghost_revealed(edge)
	var lit_out := await ghost_revealed(out)
	check(lit_in and not lit_out, "a High Priest on a tower reveals a ghost as far as the tower reaches, not beyond")
	# A second, weaker priest next to it: the stronger aura counts, they don't stack.
	var t2: Tower = await build("watchtower", pt.tile + Vector2i(1, 1))
	game.economy.add("gold", 2000)
	var pu2 := game.army.recruit("acolyte")
	pu2.level = Config.BRANCH_MIN_LEVEL - 1
	game.army.upgrade(pu2, "high_priest")
	game.army.station(pu2, t2)
	await require_until(func() -> bool: return pu2.state == MilitaryUnit.State.STATIONED, 60.0)
	await frames(1)
	check(is_equal_approx(Combat.holy_bonus(game, pt.act_center()), 0.2), "two auras don't stack: the strongest counts")
	# Who it boosts: tower units' attacks, the hero (with a halo), summons.
	var dummy := spawn_dummy("goblin", Vector2(far), 200.0)
	var probe := game.army.recruit("acolyte")
	h0 = dummy.hp
	Combat.attack(game, probe, Vector2.ZERO, dummy, pt)
	var boosted := h0 - dummy.hp
	h0 = dummy.hp
	Combat.attack(game, probe, Vector2.ZERO, dummy, null)
	var plain := h0 - dummy.hp
	check(is_equal_approx(boosted, plain * 1.2), "attacks from inside it deal +20 %% (%.2f vs %.2f)" % [boosted, plain])
	var hero := game.hero
	var hero_home := hero.grid_pos
	hero.set_grid_pos(pt.act_center() + Vector2(0.5, 0.5))
	var halo := hero.sprite.get_node("Halo") as CanvasItem
	check(await wait_until(func() -> bool: return halo.visible, 2.0), "the hero inside shows a little halo")
	hero.set_grid_pos(Vector2(far))
	check(await wait_until(func() -> bool: return not halo.visible, 2.0), "outside it's gone")
	hero.set_grid_pos(hero_home)
	var el: Summon = SummonerBehavior.SUMMON_SCRIPT.new()
	el.setup(game, pt.outer_tile(), pt.outer_tile(), 50.0, 4.0)
	el.village = game.player_village
	game.world.objects.add_child(el)
	el.set_process(false)
	el.set_grid_pos(pt.act_center() + Vector2(0.3, 0.3))
	await frames(1)
	check(Combat.holy_bonus(game, el.grid_pos) > 0.0, "summons inside are boosted too")
	el.crumble()
	await clear_enemies()
	game.army.unstation(pu)
	game.army.unstation(pu2)
	await frames(2)
	# From the barracks only while out on a sortie, and it strikes back in melee.
	await require_until(func() -> bool: return pu.state == MilitaryUnit.State.RESERVE, 90.0)
	check(game.army.station(pu, barracks), "a High Priest can sit in the barracks (%s)" % game.army.station_error(pu, barracks))
	await require_until(func() -> bool: return barracks.slots[0] == pu, 60.0)
	await frames(1)
	var reach := pu.field_range()
	check(is_equal_approx(Combat.holy_bonus(game, barracks.act_center()), 0.2) and Combat.holy_bonus(game, barracks.act_center() + Vector2(reach + 0.3, 0.0)) == 0.0, "on its bench its aura works too, within its own %.1f tiles" % reach)
	check(await ghost_revealed(barracks.act_center()), "and it reveals a ghost by the barracks")
	# Units downed on a bench in it come back faster (x3 at level 10).
	var x := MilitaryData.find(&"high_priest").stat_at(MilitaryData.Stat.REVIVE, pu.level)
	check(is_equal_approx(x, 3.0) and is_equal_approx(MilitaryData.find(&"high_priest").stat_at(MilitaryData.Stat.REVIVE, 0), 1.25), "revive speed-up: x1.25 at level 1, x3 at level 10")
	check(is_equal_approx(Combat.revive_rate(game, barracks), x), "its own barracks is in it")
	check(is_equal_approx(barracks.yard_distance(barracks.act_center()), 0.0) and is_equal_approx(barracks.yard_distance(Vector2(barracks.tile) + Vector2(-1.5, 0.5)), 1.0), "a barracks counts by the nearest point of its yard")
	var mate: MilitaryUnit = barracks.slots[1] if barracks.slots.size() > 1 else null
	if mate == null:
		mate = game.army.recruit("shield_bearer")
		game.army.station(mate, barracks)
		await require_until(func() -> bool: return barracks.slots[1] == mate and mate.state == MilitaryUnit.State.STATIONED, 60.0)
	game.army.down(mate)
	var rl0 := mate.revive_left
	await wait(1.0)
	var sped := rl0 - mate.revive_left
	check(mate.is_downed() and sped > 2.5 and sped < 3.5, "a unit downed on a bench in it counts down %.1f s per second" % sped)
	await frames(2)
	check(barracks._bars_shown, "the downed unit shows its clock on the bench")
	game.army.revive(mate)
	await frames(2)
	var bg := spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(2.0, 0)).round()))), 200.0)
	var sortie := await wait_until(func() -> bool: return pu.out and is_instance_valid(pu.walker), 20.0)
	await frames(1)
	check(sortie and Combat.holy_bonus(game, pu.walker.grid_pos) > 0.0, "out on a sortie it is (its own %.1f tiles)" % MilitaryData.find(&"high_priest").field_range)
	if sortie:
		var out_reach: float = MilitaryData.find(&"high_priest").field_range
		var at: Vector2 = pu.walker.grid_pos
		var near_ok := await ghost_revealed(at + Vector2(out_reach * 0.4, 0.0))
		var far_ok := not await ghost_revealed(at + Vector2(out_reach + 2.5, 0.0))
		check(near_ok and far_ok, "out on a sortie he reveals a ghost within his own %.1f tiles, not beyond" % out_reach)
	if sortie:
		var bh := bg.hp
		pu.walker._strike_cd = Cooldown.new()
		pu.walker.take_damage(1.0, bg, Damage.Category.MELEE)
		check(bg.hp < bh, "hit in melee, it strikes back")
	bg.take_damage(1e9)
	await require_until(func() -> bool: return not pu.out, 60.0)
	game.army.unstation(pu)
	await frames(2)
	check(Combat.revive_rate(game, barracks) == 1.0, "without a priest: the normal revive time")
	await clear_enemies()


# --- the Death Priest (docs/acolyte-design.md §8) ----------------------------------------------

## Runs the tower's unit for `seconds` by hand (its tower doesn't process), in
## steps small enough that every hit and every step of the ray comes on time.
func _drive(tw: Tower, u: MilitaryUnit, seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		u.behavior.tick(tw, u, 0.05)


## Puts a dummy at the end of its path: by default the first to be picked.
func _nearly_there(e: Enemy) -> void:
	e.path_index = e.path.size() - 1


## Waits (game time) until the priest may pick again.
func _cool(u: MilitaryUnit) -> void:
	await wait(u.stat(MilitaryData.Stat.COOLDOWN) * 1.3 + 0.2)


func _test_death_priest() -> void:
	await clear_enemies()
	var d := MilitaryData.find(&"death_priest") as DeathPriestData
	check(MilitaryData.branches_of(&"acolyte") == [&"inquisitor", &"high_priest", &"death_priest"] and d.branch_cost.to_dict() == {"gold": 100} and d.posts == [&"tower", &"barracks"], "the acolyte's third branch: 100 gold, towers and barracks")
	check(d.climb(0) == 0.0 and is_equal_approx(d.climb(d.steps), 1.0) and d.step_at(1000.0) == d.steps and d.tithe_from() == 13, "the ray climbs to its cap at step %d and feeds the unholy from step %d" % [d.steps, d.tithe_from()])
	var immune := EnemyData.ids().filter(func(k: StringName) -> bool: return EnemyData.find(k).resist.death == 0.0)
	var unholy := EnemyData.ids().filter(func(k: StringName) -> bool: return EnemyData.find(k).unholy)
	check(immune == unholy and EnemyData.ids().all(func(k: StringName) -> bool: return EnemyData.find(k).resist.death in [0.0, 1.0]), "death damage: none to exactly the unholy kinds %s, in full to all others" % str(immune))
	var facts := UpgradeDialog.fact_lines(UpgradeDialog.facts("acolyte", 2, {"to": "death_priest", "level": 0, "cost": Cost.new()}))
	check(facts[0] == "ray from 7 {dmg}/s" and facts[1] == "ray up to 110 {dmg}/s", "its card: the ray's first and top damage (%s)" % ", ".join(facts))
	var m: Array = await _manned("death_priest")
	var u: MilitaryUnit = m[0]
	var tw: Tower = m[1]
	await require_until(func() -> bool: return u.state == MilitaryUnit.State.STATIONED, 60.0)
	tw.set_process(false)
	var ray := u.behavior as DeathRayBehavior
	check(ray != null and tw._unit_sprite.get_node_or_null("Glow") != null, "a Death Priest stands on its tower, in a dark red glow")
	# The unholy: no target, no damage, also when raised.
	var sk := spawn_dummy("skeleton", _near_tower(tw, 1.0), 50.0)
	var risen := spawn_dummy("goblin", _near_tower(tw, 1.2), 50.0)
	risen.make_raised(EnemyData.find(&"necromancer") as NecromancerData, 1.0, 1000.0)
	_drive(tw, u, 1.0)
	check(not ray.is_focused() and not u.can_face(sk) and not u.can_face(risen) and not u.can_hurt(sk), "it ignores a skeleton and a raised goblin")
	var h0 := sk.hp
	sk.take_damage(10.0, null, Damage.Category.DEATH)
	check(sk.hp == h0, "death damage does nothing to a skeleton")
	await clear_enemies()
	# The climb.
	var orc := spawn_dummy("orc", _near_tower(tw, 1.0), 500.0)
	h0 = orc.hp
	_drive(tw, u, 1.0)
	check(ray.is_focused() and ray.target == orc and is_equal_approx(snappedf(h0 - orc.hp, 0.01), 7.0), "the first second: %.2f damage" % (h0 - orc.hp))
	_drive(tw, u, 7.0)
	h0 = orc.hp
	_drive(tw, u, 1.0)
	var at8 := h0 - orc.hp
	check(absf(at8 - _dps("crossbowman", 0)) < 1.0, "after 8 s it burns as hard as a crossbowman shoots (%.1f)" % at8)
	# A stronger enemy doesn't draw it off, and attack speed doesn't touch the ray.
	var big := spawn_dummy("orc", _near_tower(tw, 1.4), 900.0)
	_nearly_there(big)
	check(MilitaryBehavior.enemies_near(tw, tw.act_range(), u)[0] == big, "a second orc, nearer the village, would be its pick now")
	u.cry.bonus = 1.0
	u.cry.until = game.clock + 1000.0
	_drive(tw, u, 12.0)
	h0 = orc.hp
	_drive(tw, u, 1.0)
	check(ray.target == orc and ray.step(u) == d.steps and absf(h0 - orc.hp - 110.0) < 0.5, "it stays on its enemy, up to the cap; a war cry doesn't speed the ray up (%.1f)" % (h0 - orc.hp))
	u.cry.until = -1.0
	# The tithe: half of what it takes, split among all the unholy near the target.
	sk = spawn_dummy("skeleton", orc.grid_pos + Vector2(1.0, 0.0), 500.0)
	var sk2 := spawn_dummy("skeleton", orc.grid_pos + Vector2(0.0, 1.0), 500.0)
	var away := spawn_dummy("skeleton", orc.grid_pos + Vector2(d.tithe_radius + 1.0, 0.0), 500.0)
	for e: Enemy in [sk, away]:
		e.hp = 1000.0
	h0 = orc.hp
	_drive(tw, u, 1.0)
	var took := h0 - orc.hp
	check(absf(sk.hp - 1000.0 - took * 0.25) < 0.1 and sk2.hp == sk2.max_hp and away.hp == 1000.0, "the top steps feed the unholy: a hurt one near gets its half of 50 %% (%.1f of %.1f), a healthy one wastes its part, one farther off gets none" % [sk.hp - 1000.0, took])
	# What a co-op client is told, and shows.
	var news := ray.net_state()
	# Seen only while both ends are watched, on every player's machine.
	var look := ray.ray
	await frames(2)
	look.update_visibility()
	var both := look.visible
	var ti := game.map.index(tw.tile)
	game.map.watched[ti] = 0
	look.update_visibility()
	check(both and orc.visible and not look.visible, "the ray shows while its tower is watched too, not only its target")
	game.map.watched[ti] = 1
	check(news.size() == 3 and news[0] == orc.nid and news[1] == 1.0 and (news[2] as Array).size() == 2, "a co-op client learns the target, the strength and whom it feeds %s" % str(news))
	var shown := DeathRay.show_net(null, game, tw, null, news)
	await frames(2)
	check(is_instance_valid(shown) and shown.strength == 1.0 and shown.fed_nids() == news[2], "and shows the ray")
	# The client may not know the enemy yet: the ray waits for it.
	DeathRay.show_net(shown, game, tw, null, [0, 1.0, []])
	await frames(2)
	var blind := not shown.visible
	var again := DeathRay.show_net(shown, game, tw, null, news)
	await frames(2)
	check(
			blind and again == shown and shown.visible,
			"an enemy the client doesn't know hides the ray, the same one shows again once it does",
	)
	var ended := DeathRay.show_net(shown, game, tw, null, [])
	await frames(2)
	check(ended == null and not is_instance_valid(shown), "until it ends")
	# A faded ghost is fed as well, but no bubbles give it away.
	var ghost := spawn_dummy("ghost", orc.grid_pos + Vector2(-1.0, 0.0), 500.0)
	ghost.set_process(false)
	(ghost.behavior as GhostBehavior).set_faded(ghost, true)
	ghost.visible = true
	ghost.hp = 1000.0
	_drive(tw, u, 0.5)
	check(ghost.hp > 1000.0 and ray.ray.fed_nids().has(ghost.nid) and not ray.ray.bubbles_to().has(ghost) and ray.ray.bubbles_to().has(sk), "a faded ghost is healed too, without bubbles to it")
	kill(ghost)
	ghost.vanish()
	# Its own healing, capped.
	u.hp = 10.0
	_drive(tw, u, 1.0)
	check(absf(u.hp - 10.0 - u.max_hp() * d.self_heal_cap) < 0.05, "hurt, it heals itself, at most %d %% of its HP a second (%.2f)" % [roundi(d.self_heal_cap * 100.0), u.hp - 10.0])
	u.hp = u.max_hp()
	# Out of range: the focus ends, then the cooldown, then the next enemy from the first step.
	for e: Enemy in [sk, sk2, away]:
		kill(e)
	orc.set_grid_pos(_near_tower(tw, tw.act_range() + 1.0))
	_drive(tw, u, 0.1)
	check(not ray.is_focused() and ray.net_state().is_empty(), "its enemy out of range: the ray ends, and it doesn't pick the next one at once")
	var cd := u.stat(MilitaryData.Stat.COOLDOWN)
	await wait(cd * 0.8)
	_drive(tw, u, 0.1)
	var early := ray.is_focused()
	await wait(cd * 0.3)
	_drive(tw, u, 0.1)
	check(not early and ray.target == big and ray.step(u) == 0, "after its cooldown of %.1f s, not before, it takes the next one, from the first step" % cd)
	# Leaving its post costs the cooldown too; a war cry shortens it.
	ray.on_leave(tw, u)
	u.cry.bonus = 1.0
	u.cry.until = game.clock + 1000.0
	var fast := cd / u.rate(game, tw.act_center())
	await wait(fast * 0.8)
	_drive(tw, u, 0.1)
	early = ray.is_focused()
	await wait(fast * 0.3)
	_drive(tw, u, 0.1)
	check(fast < cd * 0.9 and not early and ray.is_focused(), "a war cry shortens the cooldown to %.1f s, also after it left its post" % fast)
	u.cry.until = -1.0
	# A witch's spell.
	tw.enchant(0.1)
	check(not ray.is_focused(), "bewitched, it loses its focus")
	tw.enchanted = 0.0
	kill(big)
	kill(orc)
	await _cool(u)
	# A rider that loses its mount is a new target.
	var rider := spawn_dummy("goblin_raider", _near_tower(tw, 1.0), 50.0)
	_drive(tw, u, 2.0)
	var on_mount := ray.target == rider and rider.is_mounted()
	rider.mount.hp = 0.5
	var rider_hp := rider.hp
	_drive(tw, u, 0.5)
	check(on_mount and is_instance_valid(rider) and not rider.dead and not rider.is_mounted() and rider.hp == rider_hp and not ray.is_focused(), "its mount burnt away, the rider is unhurt and the ray starts over")
	await clear_enemies()
	# Better targeting: the strongest first.
	await _cool(u)
	var weak := spawn_dummy("goblin", _near_tower(tw, 0.5), 10.0)
	var strong := spawn_dummy("orc", _near_tower(tw, 2.0), 100.0)
	_nearly_there(weak)
	var by_default := MilitaryBehavior.enemies_near(tw, tw.act_range(), u)[0] == weak
	game.player_village.research.done.append("better_targeting")
	_drive(tw, u, 0.1)
	game.player_village.research.done.erase("better_targeting")
	check(by_default and ray.target == strong, "Better targeting: it picks the strongest, not the one nearest the village")
	await clear_enemies()
	# No blessing from a High Priest: damage, reviving, his halo.
	tw.set_process(true)
	var hp: Array = await _manned("high_priest")
	var pu: MilitaryUnit = hp[0]
	await require_until(func() -> bool: return pu.state == MilitaryUnit.State.STATIONED, 60.0)
	pu.level = Config.MAX_UNIT_LEVEL - 1
	tw.set_process(false)
	var hpt: Tower = hp[1]
	# So that its aura surely covers the Death Priest's tower.
	hpt.tile = tw.tile
	await frames(2)
	orc = spawn_dummy("orc", _near_tower(tw, 1.0), 500.0)
	await _cool(u)
	h0 = orc.hp
	_drive(tw, u, 1.0)
	check(Combat.holy_bonus(game, tw.act_center()) > 0.0 and absf(h0 - orc.hp - 7.0) < 0.01, "in a High Priest's aura its ray is no stronger (%.2f)" % (h0 - orc.hp))
	await wait(0.5)
	check(not (tw._unit_sprite.get_node("Halo") as CanvasItem).visible, "and it wears no halo")
	var siren := spawn_dummy("siren", tw.act_center() + Vector2(1.0, 0.0), 500.0)
	siren.set_process(false)
	siren.fx[Enemy.FX_SONG] = 4.0
	await frames(2)
	var at := tw.act_center()
	check(
			Combat.song_at(game, at) == null and Combat.song_at(game, at, false) != null and u.rate(game, at) < 1.0,
			"the aura doesn't shield it from a siren's song",
	)
	siren.fx.erase(Enemy.FX_SONG)
	await clear_enemies()
	tw.set_process(true)
	game.army.unstation(u)
	await require_until(func() -> bool: return u.state == MilitaryUnit.State.RESERVE, 90.0)
	game.army.unstation(pu)
	await require_until(func() -> bool: return pu.state == MilitaryUnit.State.RESERVE, 90.0)
	for x in barracks.units():
		game.army.unstation(x)
	await frames(2)
	# Out on a sortie: it goes for the goblin, stands still and keeps its ray on it.
	check(game.army.station(u, barracks), "a Death Priest can sit in the barracks")
	await require_until(func() -> bool: return barracks.slots.has(u) and u.state == MilitaryUnit.State.STATIONED, 60.0)
	var bc := barracks.act_center()
	var dead_foe := spawn_dummy("skeleton", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(2.0, 0)).round()))), 200.0)
	await wait(1.5)
	check(not u.out, "barracks with only a Death Priest don't turn out for the unholy")
	kill(dead_foe)
	await frames(2)
	var foe := spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(3.0, 0)).round()))), 2000.0)
	var out := await wait_until(func() -> bool: return u.out and is_instance_valid(u.walker) and u.behavior.is_focused(), 30.0)
	check(out and (u.behavior as DeathRayBehavior).target == foe, "out on a sortie it burns the goblin")
	if out:
		var body := u.walker as Soldier
		check(body.grid_pos.distance_to(foe.grid_pos) <= d.field_range, "from within its own range")
		var stood := body.grid_pos
		var nearer := spawn_dummy("goblin", stood + Vector2(0.4, 0.0), 2000.0)
		_nearly_there(nearer)
		check(MilitaryBehavior.enemies_near(body, body.act_range(), u)[0] == nearer, "a second goblin, nearer to it and to the village, would be its pick now")
		await wait(2.0)
		check(is_instance_valid(u.walker) and (u.behavior as DeathRayBehavior).target == foe and body.grid_pos.distance_to(stood) < 0.05, "a nearer goblin doesn't draw it off, and it stands its ground")
		kill(nearer)
	kill(foe)
	await require_until(func() -> bool: return not u.out, 60.0)
	check(not u.behavior.is_focused(), "back on its bench the ray is gone")
	# An octopus's arm grabs it: the ray goes to the arm. Downed, it ends.
	foe = spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(3.0, 0)).round()))), 2000.0)
	out = await wait_until(func() -> bool: return u.out and is_instance_valid(u.walker) and u.behavior.is_focused(), 30.0)
	if out:
		var caught := u.walker as Soldier
		# Any enemy can stand in for the arm.
		var arm := spawn_dummy("goblin", caught.grid_pos + Vector2(0.5, 0.0), 2000.0)
		caught.held_by = arm
		var turned := await wait_until(func() -> bool: return (u.behavior as DeathRayBehavior).target == arm, 10.0)
		check(turned, "grabbed by an octopus's arm, it turns its ray on the arm")
		caught.held_by = null
		game.army.down(u)
		check(u.is_downed() and not u.behavior.is_focused(), "downed, its ray ends")
		kill(arm)
	else:
		check(false, "it turns out a second time")
	kill(foe)
	# In the barracks a High Priest's aura speeds up everyone's reviving but its own.
	check(game.army.station(pu, barracks), "a High Priest joins the barracks")
	await require_until(func() -> bool: return barracks.slots.has(pu) and pu.state == MilitaryUnit.State.STATIONED, 60.0)
	await frames(2)
	check(Combat.revive_rate(game, barracks) > 1.0 and Combat.revive_rate(game, barracks, u) == 1.0, "a High Priest's aura doesn't speed up its reviving")
	game.army.unstation(pu)
	game.army.revive(u)
	game.army.unstation(u)
	await clear_enemies()


# --- the shield bearer's branches: warrior, berserker, halberdier (§3a) -----------------------

## A barracks unit of `kind` (a shield bearer branch), on the barracks' first bench.
func _benched(kind: String) -> MilitaryUnit:
	for u in barracks.units():
		game.army.unstation(u)
	await frames(2)
	game.economy.add("gold", 2000)
	var u := game.army.recruit("shield_bearer")
	u.level = Config.BRANCH_MIN_LEVEL - 1
	check(game.army.upgrade(u, kind), "a level %d shield bearer becomes a %s" % [Config.BRANCH_MIN_LEVEL, kind])
	game.army.station(u, barracks)
	await require_until(func() -> bool: return barracks.slots[0] == u and u.state == MilitaryUnit.State.STATIONED, 60.0)
	return u


func _test_shield_branches() -> void:
	await clear_enemies()
	# The config: three barracks-only branches, never weaker than a level 3 shield bearer.
	var sb_hp := MilitaryData.find(&"shield_bearer").stat_at(MilitaryData.Stat.HP, Config.BRANCH_MIN_LEVEL - 1)
	var sb_dps := _dps("shield_bearer", Config.BRANCH_MIN_LEVEL - 1)
	check(MilitaryData.branches_of(&"shield_bearer") == [&"warrior", &"berserker", &"halberdier"], "the shield bearer branches into warrior, berserker and halberdier")
	var ok := true
	for k in ["warrior", "berserker", "halberdier"]:
		var sp := MilitaryData.find(StringName(k))
		ok = ok and sp.posts == [&"barracks"] and sp.branch_cost.to_dict() == {"gold": 100} and sp.role == MilitaryData.Role.MELEE
		ok = ok and MilitaryData.find(StringName(k)).stat_at(MilitaryData.Stat.HP, 0) >= sb_hp and _dps(k, 0) >= sb_dps
	check(ok, "all three: barracks only, 100 gold, and level 1 at least as strong as a level %d shield bearer (%.0f HP, %.1f DPS)" % [Config.BRANCH_MIN_LEVEL, sb_hp, sb_dps])
	var top := Config.MAX_UNIT_LEVEL - 1
	check(absf(_dps("berserker", top) - _dps("archer", top)) < 1.5 and absf(_dps("halberdier", top) - _dps("archer", top)) < 1.5, "berserker and halberdier at level 10 deal an archer's DPS (%.0f / %.0f / %.0f)" % [_dps("berserker", top), _dps("halberdier", top), _dps("archer", top)])
	var ls5 := MilitaryData.find(&"berserker").stat_at(MilitaryData.Stat.LIFESTEAL, 4)
	check(is_equal_approx(ls5, 0.1 + 0.15 * pow(4.0 / 9.0, 1.5)) and is_equal_approx(MilitaryData.find(&"berserker").stat_at(MilitaryData.Stat.LIFESTEAL, top), 0.25), "the berserker's lifesteal follows its own curve (%.3f at level 5, 0.25 at 10)" % ls5)
	check(is_equal_approx(MilitaryData.find(&"berserker").stat_at(MilitaryData.Stat.RAGE, 0), 0.3) and is_equal_approx(MilitaryData.find(&"berserker").stat_at(MilitaryData.Stat.DAMAGE, 4), 8.0 + 63.0 * 4.0 / 9.0), "its other stats stay linear")

	# Haste: one per unit, refilled by an equal or stronger cry, never stacked.
	var probe := game.army.recruit("archer")
	var now := game.clock
	probe.cry.refresh(game.clock, 0.3, 3.0)
	check(
			is_equal_approx(Combat.haste(game, probe.cry), 1.3) and is_equal_approx(probe.rate(game), 1.3),
			"a war cry of +30 %: its timers run 1.3x as fast",
	)
	probe.cry.refresh(game.clock, 0.1, 10.0)
	check(
			is_equal_approx(probe.cry.bonus, 0.3) and is_equal_approx(probe.cry.until, now + 3.0),
			"a weaker cry meanwhile changes nothing",
	)
	probe.cry.refresh(game.clock, 0.3, 5.0)
	check(
			is_equal_approx(probe.cry.bonus, 0.3) and is_equal_approx(probe.cry.until, now + 5.0),
			"an equal cry refills it (no stacking: still +30 %)",
	)
	probe.cry.refresh(game.clock, 0.5, 1.0)
	check(
			is_equal_approx(probe.cry.bonus, 0.5) and is_equal_approx(probe.cry.until, now + 1.0),
			"a stronger one takes over",
	)
	game.clock = now + 2.0
	check(is_equal_approx(Combat.haste(game, probe.cry), 1.0), "and when it runs out the timers are back to normal")
	probe.cry.refresh(game.clock, 0.1, 3.0)
	check(is_equal_approx(probe.cry.bonus, 0.1), "then a weaker cry counts again")
	probe.cry.until = -1.0
	game.army.units.erase(probe)

	# Rage and lifesteal.
	game.economy.add("gold", 500)
	var bz := game.army.recruit("shield_bearer")
	bz.level = Config.BRANCH_MIN_LEVEL - 1
	game.army.upgrade(bz, "berserker")
	bz.level = top
	bz.hp = bz.max_hp()
	check(is_equal_approx(bz.rate(game), 1.0), "a berserker at full HP strikes at its normal pace")
	bz.hp = bz.max_hp() * 0.1
	var want := 1.0 / (1.0 - MilitaryData.find(&"berserker").stat_at(MilitaryData.Stat.RAGE, top) * 0.9)
	check(is_equal_approx(bz.rate(game), want), "at 10 %% HP %.1fx as fast" % want)
	var dummy := spawn_dummy("goblin", Vector2(far), 200.0)
	bz.hp = bz.max_hp() * 0.4
	var hb := bz.hp
	var eh := dummy.hp
	Combat.attack(game, bz, Vector2.ZERO, dummy, null)
	var dealt := eh - dummy.hp
	check(dealt > 0.0 and is_equal_approx(bz.hp - hb, dealt * MilitaryData.find(&"berserker").stat_at(MilitaryData.Stat.LIFESTEAL, top)), "below half HP its blow heals it by 25 %% of the damage dealt (+%.1f HP)" % (bz.hp - hb))
	bz.hp = bz.max_hp() * 0.6
	hb = bz.hp
	Combat.attack(game, bz, Vector2.ZERO, dummy, null)
	check(is_equal_approx(bz.hp, hb), "above half HP no lifesteal")
	game.army.units.erase(bz)
	await clear_enemies()

	# The war cry's reach: a tower unit within 2.5 tiles, the hero, not beyond.
	var tw: Array = await _manned("archer")
	var tu: MilitaryUnit = tw[0]
	var tt: Tower = tw[1]
	var hero := game.hero
	var hero_home := hero.grid_pos
	var spot := tt.act_center() + Vector2(2.0, 0.0)
	hero.set_grid_pos(spot + Vector2(0.0, 0.5))
	var n := Combat.war_cry(game, game.player_village, spot, (MilitaryData.find(&"warrior") as WarriorData).cry_radius, 0.4, 4.0)
	check(
			n >= 2 and Combat.haste(game, tu.cry) > 1.0 and Combat.haste(game, hero.cry) > 1.0,
			"a war cry reaches the unit on a tower 2 tiles away and the hero (%d hasted)" % n,
	)
	var mark := tt._unit_sprite.get_node("CryMark") as CanvasItem
	check(await wait_until(func() -> bool: return mark.visible, 1.0), "the tower's unit shows the war cry's chevrons")
	tu.cry.until = -1.0
	hero.cry.until = -1.0
	Combat.war_cry(game, game.player_village, tt.act_center() + Vector2(3.0, 0.0), (MilitaryData.find(&"warrior") as WarriorData).cry_radius, 0.4, 4.0)
	check(is_equal_approx(Combat.haste(game, tu.cry), 1.0), "not from 3 tiles away")
	check(await wait_until(func() -> bool: return not mark.visible, 1.0), "the chevrons go when the haste is over")
	hero.set_grid_pos(hero_home)
	game.army.unstation(tu)

	# The warrior out on a sortie shouts at once; it hastes himself too.
	var wr: MilitaryUnit = await _benched("warrior")
	var bc := barracks.act_center()
	var foe := spawn_dummy("goblin", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(2.0, 0)).round()))), 200.0)
	var cried := await wait_until(func() -> bool: return wr.out and Combat.haste(game, wr.cry) > 1.0, 20.0)
	check(
			cried and is_equal_approx(Combat.haste(game, wr.cry), 1.0 + wr.stat(MilitaryData.Stat.CRY)),
			"out on a sortie the warrior shouts at once: +%d %% attack speed, himself included"
					% roundi(wr.stat(MilitaryData.Stat.CRY) * 100.0),
	)
	foe.take_damage(1e9)
	await require_until(func() -> bool: return not wr.out, 60.0)

	# The halberdier: barracks with him turn out for a gargoyle, and he goes for it.
	var hb_unit: MilitaryUnit = await _benched("halberdier")
	check(is_equal_approx(hb_unit.field_range(), 1.2) and hb_unit.hits_flyers(), "the halberdier reaches 1.2 tiles, and up to flyers")
	var garg := spawn_dummy("gargoyle", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(2.0, 0)).round()))), 200.0)
	check(garg.flies(), "(a flyer)")
	var g0 := garg.hp
	var hits := await wait_until(func() -> bool: return hb_unit.out and is_instance_valid(hb_unit.walker) and hb_unit.walker.target == garg and garg.hp < g0, 30.0)
	check(hits, "barracks with a halberdier turn out for a gargoyle, and he strikes it")
	garg.take_damage(1e9)
	await require_until(func() -> bool: return not hb_unit.out, 60.0)
	# A shield bearer alone doesn't.
	game.army.unstation(hb_unit)
	await frames(2)
	game.economy.add("gold", 500)
	var sb2 := game.army.recruit("shield_bearer")
	game.army.station(sb2, barracks)
	await require_until(func() -> bool: return barracks.slots[0] == sb2 and sb2.state == MilitaryUnit.State.STATIONED, 60.0)
	var garg2 := spawn_dummy("gargoyle", Vector2(game.world.pathing.nearest_walkable(Vector2i((bc + Vector2(2.0, 0)).round()))), 200.0)
	await wait(2.0)
	check(not sb2.out, "a bench of only shield bearers doesn't turn out for it")
	garg2.take_damage(1e9)
	game.army.unstation(sb2)
	await clear_enemies()

