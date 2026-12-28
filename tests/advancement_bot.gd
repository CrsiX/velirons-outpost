extends "res://tests/bot_base.gd"
## Headless test of the advancements (docs/advancements-design.md): research at
## the town hall (conditions, its price and time, a price in food, cancelling,
## a devastated hall pausing it, exclusive locks), each effect (Hall quarters'
## home and its resident's death too), both targeting advancements, the
## save, Murder holes, the hearth's tier 2, shared vision in a two-village game and Swift aid's passage between
## town halls in a three-village one. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/advancement_bot.tscn
## Exits 0 when every check passes.

const SEED := 778

var v: Village
var r: Research


func _run() -> void:
	_test_config()
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEED
	game.disable_fog = true
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	_bench_hero(true)
	v = game.player_village
	r = v.research
	game.economy.add("gold", 5000)
	game.economy.add("materials", 2000)
	Engine.time_scale = 6.0
	_test_unknown_names()
	_test_conditions()
	await _test_dialog()
	await _test_research()
	_test_effects()
	await _test_murder_holes()
	_test_hearth()
	await _test_targeting()
	await _test_save()
	await frames(3)
	await _test_shared_vision()
	await _test_swift_aid()
	finish()


## Researched at once (for the effect tests): what _finish does, without the wait.
func grant(id: String) -> void:
	r.current = id
	r._finish()


func _test_config() -> void:
	var ok := true
	var ids := AdvancementData.ids()
	for id in ids:
		var a := AdvancementData.find(id)
		ok = ok and a.display_name != "" and a.description != "" and a.tier in [1, 2] and a.cost.gold + a.cost.food + a.cost.materials > 0 and a.time > 0.0
		for n in a.needs:
			ok = ok and AdvancementData.exists(n)
		if a.excludes != "":
			ok = ok and AdvancementData.exists(a.excludes) and AdvancementData.find(a.excludes).excludes == id
	check(ok, "every advancement: a name, a tier, gold, time, a text; prerequisites exist; exclusive pairs point at each other")
	var orders := {}
	for id in ids:
		orders[AdvancementData.find(id).order] = true
	check(orders.size() == ids.size(), "every advancement has its own place in the order")
	check(not ids.any(func(id: String) -> bool: return AdvancementData.find(id).max_piece_level > 0 and AdvancementData.find(id).excludes != ""), "wall levels are never part of an exclusive pair")
	check(ids.all(func(id: String) -> bool: return ResourceLoader.exists("res://art/%s.svg" % Config.advancement_icon(id))), "every advancement has its icon")
	check(IconTokens.plain_text("Researching {adv:drill_1} Drill I") == "Researching Drill I", "an advancement's icon token reads as nothing in plain text")
	var blank := AdvancementData.new()
	check(AdvancementData.is_effect(&"food") and AdvancementData.is_effect(&"drill") and not AdvancementData.is_effect(&"caravans") and not AdvancementData.is_effect(&"time")
		and AdvancementData.is_field(&"camouflage") and not AdvancementData.is_field(&"no_such") and not blank.has_effect(&"walk") and AdvancementData.find(&"quick_feet").has_effect(&"walk"),
		"effects are read by field name: shares summed, the rest set or not")
	_test_tree_rules()


## A misspelt effect name is reported, not a silent 0 (nor a script error).
func _test_unknown_names() -> void:
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	var share := r.bonus(&"no_such")
	var found := r.first_with(&"no_such")
	OS.remove_logger(errors)
	check(share == 0.0 and found == null and errors.seen.size() == 2,
			"an unknown effect name is reported and gives nothing (%s)" % str(errors.seen))


## The tree's rules (docs/advancements-design.md §8.2), so every category's tree can be drawn.
func _test_tree_rules() -> void:
	var cats := true
	var up := true
	var same_cat := true
	var pairs := true
	var halves := true
	var filters := true
	var filter := func(id: String) -> String: return "market" if AdvancementData.find(id).is_market() else ("coop" if AdvancementData.find(id).coop else "")
	for id in AdvancementData.ids():
		var a := AdvancementData.find(id)
		cats = cats and Config.ADVANCEMENT_CATEGORIES.has(a.category)
		for n in a.needs:
			var b := AdvancementData.find(n)
			up = up and b.tier == 1 and a.tier == 2
			same_cat = same_cat and b.category == a.category
			filters = filters and filter.call(n) == filter.call(id)
			if b.excludes != "":
				halves = halves and a.needs.has(b.excludes)
		if a.excludes != "":
			var o := AdvancementData.find(a.excludes)
			var mine := a.needs.duplicate()
			var theirs := o.needs.duplicate()
			mine.sort()
			theirs.sort()
			pairs = pairs and o.tier == a.tier and o.category == a.category and mine == theirs
			filters = filters and filter.call(a.excludes) == filter.call(id)
	check(cats, "every advancement's category has a name")
	check(up, "a need runs from tier 1 to tier 2 only")
	check(same_cat, "a need stays within its category (one tree per tab)")
	check(pairs, "both halves of a pair: same tier, category and needs")
	check(halves, "a need names both halves of a pair or neither")
	check(filters, "a market or co-op advancement is linked only to its own kind")
	var linked := {}
	for id in AdvancementData.ids():
		var a := AdvancementData.find(id)
		if a.excludes != "" or not a.needs.is_empty():
			linked[id] = true
		for n in a.needs:
			linked[n] = true
	var lone := AdvancementData.ids().filter(func(id: String) -> bool: return not linked.has(id))
	check(lone.is_empty(), "every advancement has an edge (%s)" % str(lone))
	var needs: Array[StringName] = [&"better_targeting", &"drill_1", &"manual_targeting"]
	var groups := Research.needs_groups(needs)
	check(groups == [[&"better_targeting", &"manual_targeting"], [&"drill_1"]], "needing both halves of a pair is one group, met by either (%s)" % str(groups))
	var lay := ResearchTree.layout([&"better_targeting", &"manual_targeting", &"faster_attacks", &"more_damage", &"cheaper_specialising", &"cheaper_recruits"])
	var pos: Dictionary = lay["pos"]
	check(pos["better_targeting"].y == 0 and pos["more_damage"].y == 1 and pos["faster_attacks"].x == pos["more_damage"].x and absf(pos["better_targeting"].x - pos["manual_targeting"].x) == 1.0,
		"the tree's layout: tier 1 in row 0, a child over its parent, a pair's halves side by side (%s)" % str(pos))
	var spots := {}
	for cat: AdvancementData.Category in Config.ADVANCEMENT_CATEGORIES:
		var ids: Array[StringName] = []
		for id in AdvancementData.ids():
			if AdvancementData.find(id).category == cat:
				ids.append(id)
		var p: Dictionary = ResearchTree.layout(ids)["pos"]
		for id: StringName in p:
			spots["%s|%s" % [cat, p[id]]] = true
	check(spots.size() == AdvancementData.ids().size(), "every category's tree: no two nodes on one spot")


func _test_conditions() -> void:
	var hall := v.town_hall()
	var coop := AdvancementData.ids().filter(func(id: String) -> bool: return AdvancementData.find(id).coop)
	check(r.enabled() and r.offered().size() == AdvancementData.ids().size() - coop.size() and not r.offered().has("swift_aid"), "a free game offers every advancement but the co-op ones (%s)" % ", ".join(coop))
	check(r.error("quick_feet").contains("Town hall level 2"), "at hall level 1: nothing (%s)" % r.error("quick_feet"))
	check(r.possible_errors("quick_feet").has(r.error("quick_feet")), "the dialog keeps room for a condition's refusal")
	hall.level = 2
	hall.refresh()
	check(r.error("quick_feet") == "", "at level 2 tier 1 opens")
	check(r.error("fortifications_5").contains("Town hall level 3"), "tier 2 waits for level 3")
	check(r.error("faster_attacks").contains("Wave 10"), "a wave condition (%s)" % r.error("faster_attacks"))
	check(r.error("vital_points").contains("melee kills"), "a deed (%s)" % r.error("vital_points"))
	check(r.error("caravan_rights") == "", "Caravan rights: nothing but the tier")
	check(AdvancementData.find(&"caravan_rights").is_market() and AdvancementData.find(&"guild_partners").is_market() and AdvancementData.find(&"camouflaged_carts").is_market() and not AdvancementData.find(&"drill_1").is_market(), "the market's are known by their effects (offered only where a marketplace can be built)")
	game.stats.count(v, "kill_by.melee", 40.0)
	check(r.error("vital_points") == "", "40 melee kills: it opens")
	game.waves.wave = 10
	check(r.error("faster_attacks") == "", "wave 10: it opens")
	hall.level = 3
	hall.refresh()
	check(r.error("drill_2").contains("Wave 14"), "tier 2 at level 3, still its wave (%s)" % r.error("drill_2"))
	game.waves.wave = 14
	check(r.error("drill_2").contains("Drill I"), "and a prerequisite (%s)" % r.error("drill_2"))
	check(r.error("skilled_looting").contains("Butchery or Tanning"), "Skilled looting needs either half of the pair (%s)" % r.error("skilled_looting"))
	r.done.append("tanning")
	check(r.error("skilled_looting").contains("gold earned"), "then a deed: gold earned (%s)" % r.error("skilled_looting"))
	game.stats.count(v, "earn.gold", float(AdvancementData.find(&"skilled_looting").deed_count))
	check(r.error("skilled_looting") == "", "Tanning and the gold earned: it opens")
	r.done.erase("tanning")
	var deed := func() -> bool: return r.conditions("guild_partners").any(func(c: Array) -> bool: return str(c[0]).contains("sales delivered") and c[1])
	check(not deed.call(), "Guild partners: a deed of sales (%s)" % str(r.conditions("guild_partners")))
	game.stats.count(v, "trade.sold", 10.0)
	check(deed.call() and r.error("guild_partners").contains("Caravan rights") and r.error("camouflaged_carts").contains("Caravan rights"), "after 10 sales both halves still need Caravan rights (%s)" % r.error("guild_partners"))
	var died := func() -> bool: return r.conditions("fearless").any(func(c: Array) -> bool: return str(c[0]).contains("villager died") and c[1])
	check(not died.call(), "Fearless: a deed of a villager dead, none yet (%s)" % str(r.conditions("fearless")))
	game.waves.wave = 10
	_test_fortification_deeds()


## Fortifications IV / V need walls, gates or wall towers devastated this game
## (Construction.on_devastated counts them as devastated.barrier).
func _test_fortification_deeds() -> void:
	check(r.error("fortifications_4").contains("devastated"), "Fortifications IV: a deed, nothing devastated yet (%s)" % r.error("fortifications_4"))
	var wall: Building = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall")[0]
	v.construction.on_devastated(wall, null)
	check(game.stats.value(v.id, "devastated.barrier") == 1.0 and r.error("fortifications_4") == "", "a wall devastated: Fortifications IV opens (%s)" % r.error("fortifications_4"))
	wall.repair_hp = wall.max_hp()
	wall.finish_repair()
	v.construction.queue.erase(wall)
	check(not wall.devastated, "the wall is repaired")
	r.done.append("fortifications_4")
	check(r.conditions("fortifications_5").any(func(c: Array) -> bool: return str(c[0]).contains("devastated") and not c[1]), "Fortifications V wants 3 (%s)" % str(r.conditions("fortifications_5")))
	game.stats.count(v, "devastated.barrier", 2.0)
	check(r.conditions("fortifications_5").any(func(c: Array) -> bool: return str(c[0]).contains("devastated") and c[1]), "3 devastated: Fortifications V's deed is done (%s)" % str(r.conditions("fortifications_5")))
	r.done.erase("fortifications_4")


## The research dialog (docs/advancements-design.md §8.3): tabs, the tree, the
## details' button, where it opens, and the town hall's panel beside it.
func _test_dialog() -> void:
	var d: ResearchDialog = game.hud.research_dialog
	game.hud.open_research()
	await frames(2)
	check(d.visible and d.tab == AdvancementData.Category.ARMS and d.shown_tabs().size() == Config.ADVANCEMENT_CATEGORIES.size(), "it opens on Arms the first time, every category a tab in a free game (%s)" % str(d.shown_tabs()))
	check(d.selected == "better_targeting", "selected: the tab's first that can be researched (%s)" % d.selected)
	check(d.tree.nodes.size() == r.offered_in(AdvancementData.Category.ARMS).size(), "a node for each of the tab's advancements")
	check(d.tree.centres["faster_attacks"].y > d.tree.centres["more_damage"].y, "tier 1 is the bottom row")
	check(
			(
					d.tree.node_state("drill_2") == ResearchNode.State.NOT_YET
					and (d.tree.nodes["drill_2"].get_node("Icon") as CanvasItem).material != null
			),
			"a node whose conditions aren't met is grey",
	)
	var arrow_pans := await key_pans(KEY_UP)
	check(not arrow_pans and AdvancementData.find(d.selected).tier == 2, "while it is open an arrow key is the dialog's, not the view's (%s, %s)" % [arrow_pans, d.selected])
	check(await key_pans(KEY_A), "WASD still move the view")
	var before := d.selected
	game.hud.confirm_dialog.ask(ConfirmRequest.new("A question", "Over the dialog?", "Yes", func() -> void: pass))
	arrow_pans = await key_pans(KEY_DOWN)
	check(not arrow_pans and d.selected == before, "with a question over it an arrow key neither moves the view nor the selection (%s, %s)" % [arrow_pans, d.selected])
	game.hud.confirm_dialog.close()
	game.hud.toggle_keys_help(true)
	arrow_pans = await key_pans(KEY_DOWN)
	check(not arrow_pans and d.selected == before, "nor with F1's keys over it (%s, %s)" % [arrow_pans, d.selected])
	game.hud.toggle_keys_help(false)
	d.select("better_targeting")
	d.step(Vector2.UP)
	check(AdvancementData.find(d.selected).tier == 2, "an arrow up: to the tier above (%s)" % d.selected)
	d.show_tab(AdvancementData.Category.FRONTIER)
	d.select("caravan_rights")
	d.step(Vector2.RIGHT)
	var right := d.selected
	d.select("caravan_rights")
	d.step(Vector2.LEFT)
	check(AdvancementData.find(right).tier == 1 and AdvancementData.find(d.selected).tier == 1, "left and right stay in the tier (%s, %s)" % [right, d.selected])
	d.select("camouflaged_carts")
	d.step(Vector2.DOWN)
	check(d.selected == "caravan_rights", "down from a tier-2 half: what it needs, though not straight under it (%s)" % d.selected)
	d.select("guild_partners")
	d.step(Vector2.UP)
	check(d.selected == "guild_partners", "up from the top tier: nothing")
	var sizes := {}
	for id in r.offered():
		d.show_tab(AdvancementData.find(id).category)
		d.select(id)
		await frames(2)
		sizes[str(d.size)] = true
	check(sizes.size() == 1, "the dialog keeps its size through every advancement and tab (%s)" % str(sizes.keys()))
	d.show_tab(AdvancementData.Category.ARMS)
	d.next_tab(1)
	check(d.tab == AdvancementData.Category.STRONGHOLD, "Tab: the next category")
	d.next_tab(-1)
	d.next_tab(-1)
	check(d.tab == AdvancementData.Category.FRONTIER, "Shift+Tab from the first: the last")
	d.show_tab(AdvancementData.Category.HEARTH)
	d.select("quick_feet")
	d.press_button()
	await frames(2)
	check(
			r.current == "quick_feet" and d.tree.node_state("quick_feet") == ResearchNode.State.CURRENT and d.visible,
			"Research starts it; the dialog stays open",
	)
	check(d.details.progress.visible and d.details.action_button.plain_text.begins_with("Cancel"),
		"under way: its progress bar above Cancel")
	var info: Dictionary = v.town_hall().info()
	check((info["lines"] as Array).any(func(l: String) -> bool: return l.begins_with("Researching {adv:quick_feet}") and not l.contains(" s left"))
		and not (info["actions"] as Array).any(func(x: Dictionary) -> bool: return str(x["label"]).begins_with("Cancel")),
		"the hall's panel: the research under way as text, no Cancel there")
	d.close()
	check(await key_pans(KEY_LEFT), "closed: the arrows move the view again")
	d.last_tab = AdvancementData.Category.STRONGHOLD
	game.hud.open_research()
	check(d.tab == AdvancementData.Category.HEARTH and d.selected == "quick_feet", "it opens on the research under way")
	d.press_button()
	check(r.current == "", "Cancel calls it off")
	d.close()
	game.hud.open_research()
	check(d.tab == AdvancementData.Category.HEARTH, "with nothing under way: the tab last open")
	check(d.get_index() < game.hud.settings.get_index(), "opened, it stays under the pause menu (the settings), which is above every other menu")
	d.show_tab(AdvancementData.Category.ARMS)
	d.select("manual_targeting")
	d.press_button()
	await frames(1)
	check(r.current == "" and PopupStack.top() != d, "a final choice asks first")
	game.hud.confirm_dialog.close()
	d.close()


func _test_research() -> void:
	var gold := v.economy.amount("gold")
	var res := game.command("research", {"id": "quick_feet"})
	check(res["ok"] and r.current == "quick_feet" and v.economy.amount("gold") == gold - 100, "research starts and is paid in gold")
	check(not game.command("research", {"id": "drill_1"})["ok"], "one research at a time")
	check(r.cancel_refund().to_dict() == {"gold": 100}, "cancelled before any research: all of it back")
	r.progress = AdvancementData.find(&"quick_feet").time * 0.5
	check(r.cancel_refund().to_dict() == {"gold": 50}, "half done: half back")
	game.command("cancel_research")
	check(r.current == "" and v.economy.amount("gold") == gold - 50, "cancelled: the rest comes back")
	# A price in food too (Thick-skinned): paid together, the same share of each back.
	game.economy.add("food", 1000)
	var price: Dictionary = AdvancementData.find(&"thick_skinned").cost.to_dict()
	gold = v.economy.amount("gold")
	var food := v.economy.amount("food")
	check(int(price.get("food", 0)) > 0 and game.command("research", {"id": "thick_skinned"})["ok"]
		and is_equal_approx(v.economy.amount("gold"), gold - float(price["gold"])) and is_equal_approx(v.economy.amount("food"), food - float(price["food"])),
		"a research paid in gold and food (%s)" % Cost.dict_text(price))
	r.progress = AdvancementData.find(&"thick_skinned").time * 0.5
	var half := {"gold": floori(float(price["gold"]) * 0.5), "food": floori(float(price["food"]) * 0.5)}
	check(r.cancel_refund().to_dict() == half, "half done: half of each back (%s)" % r.cancel_refund().text())
	game.command("cancel_research")
	check(is_equal_approx(v.economy.amount("gold"), gold - float(price["gold"]) + half["gold"]) and is_equal_approx(v.economy.amount("food"), food - float(price["food"]) + half["food"]),
		"cancelled: gold and food come back")
	v.economy.set_amounts({"food": 1})
	check(r.error("thick_skinned") == "Not enough food", "too little food: it can't start (%s)" % r.error("thick_skinned"))
	check(r.possible_errors("thick_skinned").any(func(t: String) -> bool: return t.length() >= r.error("thick_skinned").length()),
		"the dialog keeps room for the price refusal (%s)" % str(r.possible_errors("thick_skinned")))
	game.economy.add("food", 1000)
	game.command("research", {"id": "quick_feet"})
	var hall := v.town_hall()
	hall.devastated = true
	var p0 := r.progress
	await wait(1.0)
	check(r.progress == p0, "a devastated town hall pauses the research")
	check(r.possible_errors("drill_1").has(r.error("drill_1")), "the dialog keeps room for 'already researching' (%s)" % r.error("drill_1"))
	r.current = &""
	check(r.possible_errors("drill_1").has(r.error("drill_1")), "and for the devastated hall (%s)" % r.error("drill_1"))
	r.current = &"quick_feet"
	hall.devastated = false
	var done := await wait_until(func() -> bool: return r.has("quick_feet"), 120.0)
	check(done and r.current == "", "and it finishes in its time")
	if not done:
		print("    research: current '%s', progress %.2f, hall working %s, processing %s, client %s, over %s" % [r.current, r.progress, hall.working(), r.is_processing(), game.is_client, game.game_over])
	# Exclusive: the other half locked for good.
	game.command("research", {"id": "manual_targeting"})
	await require_until(func() -> bool: return r.has("manual_targeting"), 120.0)
	check(r.locked.has("better_targeting") and r.error("better_targeting").begins_with("Locked"), "an exclusive choice locks the other for good")


func _test_effects() -> void:
	# Fortifications.
	var wall: StaticPiece = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall")[0]
	var wt: Tower = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower")[0]
	check(wall.max_level() == 3 and wt.max_level() == 3, "walls and towers stop at level 3")
	grant("fortifications_4")
	check(wall.max_level() == 4 and wt.max_level() == 4 and v.town_hall().max_level() == 3, "Fortifications IV: level 4 (the hall keeps its own levels)")
	grant("fortifications_5")
	check(wall.max_level() == 5 and ResourceLoader.exists("res://art/wall_5.svg") and ResourceLoader.exists("res://art/wood_wall_tower_front_5.svg"), "Fortifications V: level 5, with its art")
	# Raised platforms: every tower and the hall's post reach a share farther.
	var hall := v.town_hall()
	var wt_range := wt.range_tiles()
	var hall_range := hall.range_tiles()
	grant("raised_platforms")
	var reach := 1.0 + AdvancementData.find(&"raised_platforms").tower_range
	check(is_equal_approx(wt.range_tiles(), wt_range * reach) and is_equal_approx(hall.range_tiles(), hall_range * reach),
		"Raised platforms: wall towers and the hall's post reach farther (%.2f -> %.2f)" % [wt_range, wt.range_tiles()])
	# Quick feet (researched above).
	var forester: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "forester")[0]
	check(is_equal_approx(forester.speed, CivilianData.find(&"forester").speed * 1.15), "Quick feet: foresters walk 15 % faster")
	# Faster attacks, more damage.
	var ar := game.army.recruit("archer")
	var rate0 := ar.rate(game)
	var dmg0 := ar.stat(MilitaryData.Stat.DAMAGE)
	grant("faster_attacks")
	grant("more_damage")
	check(is_equal_approx(ar.rate(game), rate0 * 1.1) and is_equal_approx(ar.stat(MilitaryData.Stat.DAMAGE), dmg0 * 1.1), "faster attacks +10 %, more damage +10 %")
	# Drill.
	var lvl_cost: int = MilitaryData.find(&"archer").upgrade_cost_at(0).gold
	grant("drill_1")
	check(ar.upgrade_cost().gold == roundi(lvl_cost * 0.9), "Drill I: a level-up 10 %% less (%d)" % ar.upgrade_cost().gold)
	grant("drill_2")
	check(ar.upgrade_cost().gold == roundi(lvl_cost * 0.75) and is_equal_approx(ar.drill_factor(), 0.75), "Drill II: 25 % less in all, XP too")
	# Skilled looting.
	grant("skilled_looting")
	check(v.kill_gold(4) == 5 and v.kill_gold(2) == 3 and v.kill_gold(12) == 15, "Skilled looting: +25 %, at least 1 more")
	# Butchery / Tanning: a corpse brought home (GatherJob, the hero's too).
	check(v.corpse_yield("corpse_food", 2) == 2, "no Butchery: a corpse's food as it is")
	var gats := game.population.civilians.filter(func(c: Civilian) -> bool: return c is Gatherer)
	var gat: Gatherer = gats[0] if not gats.is_empty() else game.population.spawn("gatherer") as Gatherer
	var deliver := func(kinds: Array[StringName]) -> Vector2i:
		var g0 := int(v.economy.amount("gold"))
		var f0 := int(v.economy.amount("food"))
		gat.job.carried = kinds.duplicate()
		gat.job._deliver()
		return Vector2i(int(v.economy.amount("gold")) - g0, int(v.economy.amount("food")) - f0)
	var plain: Vector2i = deliver.call([&"goblin", &"orc"] as Array[StringName])
	grant("butchery")
	var fed: Vector2i = deliver.call([&"goblin", &"orc"] as Array[StringName])
	var gf := EnemyData.find(&"goblin").scaled_collect().food
	var of := EnemyData.find(&"orc").scaled_collect().food
	check(fed.x == plain.x and fed.y == gf + maxi(1, roundi(gf * 0.5)) + of + maxi(1, roundi(of * 0.5)) and r.locked.has("tanning"),
		"Butchery: +50 %% food per corpse, at least 1, gold unchanged; Tanning locked (%s vs %s)" % [fed, plain])
	r.done.erase("butchery")
	r.done.append("tanning")
	var paid: Vector2i = deliver.call([&"goblin", &"orc"] as Array[StringName])
	var gg := EnemyData.find(&"goblin").scaled_collect().gold
	check(paid.y == plain.y and paid.x == gg + maxi(1, roundi(gg * 0.5)) and EnemyData.find(&"orc").scaled_collect().gold == 0,
		"Tanning: +50 %% corpse gold, at least 1, nothing on a corpse without gold (%s vs %s)" % [paid, plain])
	r.done.erase("tanning")
	# Master builders / cheaper repairs; cheaper recruits.
	var b: Builder = game.population.civilians.filter(func(c: Civilian) -> bool: return c is Builder)[0]
	var speed0 := b.job.work_speed()
	grant("master_builders")
	check(is_equal_approx(b.job.work_speed(), speed0 * 1.25) and r.locked.has("cheaper_repairs"), "Master builders: 25 % faster; cheaper repairs locked")
	wall.take_damage(50.0)
	var full := wall.repair_cost()
	r.done.erase("master_builders")
	r.done.append("cheaper_repairs")
	check(wall.repair_cost().materials < full.materials,
		"Cheaper repairs: less material (%s vs %s)" % [wall.repair_cost().text(), full.text()])
	r.done.erase("cheaper_repairs")
	grant("cheaper_recruits")
	check(v.recruit_cost("archer").gold == roundi(40 * 0.75), "cheaper base units: recruiting 25 % less")
	r.done.erase("cheaper_recruits")
	grant("cheaper_specialising")
	ar.level = Config.BRANCH_MIN_LEVEL - 1
	var opts := ar.upgrade_options().filter(func(o: Dictionary) -> bool: return o["to"] != "archer")
	check(not opts.is_empty() and (opts[0]["cost"] as Cost).gold == roundi(MilitaryData.find(StringName(opts[0]["to"])).branch_cost.gold * 0.8), "cheaper specialising: 20 % less")
	# The market's: more caravans, camouflage, a lower guild tax.
	var spot := find_spot("market", v.center)
	var mk := v.construction.place("market", spot) as Market if spot != Vector2i(-1, -1) else null
	check(mk != null, "a marketplace for the market's advancements")
	if mk != null:
		mk.finish()
		v.construction.queue.erase(mk)
		var cap0 := mk.caravan_cap()
		var tax0 := mk.tax()
		grant("caravan_rights")
		check(mk.caravan_cap() == cap0 + 1, "Caravan rights: one more caravan (%d)" % mk.caravan_cap())
		grant("camouflaged_carts")
		check(mk.caravan_cap() == cap0 + 1 and r.locked.has("guild_partners") and not v.caravans_noticed_by("goblin") and v.caravans_noticed_by("thief"),
			"Camouflaged carts: only thieves notice our carts, no caravan more; Guild partners locked")
		r.done.erase("camouflaged_carts")
		r.locked.erase("guild_partners")
		grant("guild_partners")
		check(is_equal_approx(mk.tax(), tax0 * 0.75) and mk.guild_price("hearth") > 0, "Guild partners: the guild tax a quarter lower (%.3f)" % mk.tax())
		v.relics.append("toll_charter")
		check(is_equal_approx(mk.tax(), tax0 * (1.0 - 0.25 - RelicData.find(&"toll_charter").tax)), "and it adds to a Toll charter")
		v.relics.erase("toll_charter")
	# Eye for vital points.
	grant("vital_points")
	var crits := 0
	for i in 2000:
		if Combat.critical(game, v, null) > 1.0:
			crits += 1
	check(crits > 120 and crits < 280 and game.hero.has_melee_weapon(), "Eye for vital points: about 10 %% of melee blows are critical (%d of 2000)" % crits)
	# Thick-skinned: villagers' max HP rises, their current HP stays; the hero and the army keep theirs.
	var tough := Config.CIVILIAN_HP * (1.0 + AdvancementData.find(&"thick_skinned").civilian_hp)
	var farmer: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "farmer")[0]
	farmer.hp = 12.0
	var hero_max := game.hero.max_hp()
	var unit_max := ar.max_hp()
	grant("thick_skinned")
	check(is_equal_approx(farmer.max_hp(), tough) and is_equal_approx(farmer.hp, 12.0), "Thick-skinned: a villager's max HP doubles, its HP stays (%.0f / %.0f)" % [farmer.hp, farmer.max_hp()])
	check(is_equal_approx(game.hero.max_hp(), hero_max) and is_equal_approx(ar.max_hp(), unit_max), "not the hero's, not the army's")
	var own := farmer.base_max_hp
	farmer.base_max_hp = own * 0.5
	check(is_equal_approx(farmer.base_max_hp, own * 0.5) and is_equal_approx(farmer.max_hp(), tough * 0.5),
		"a villager's own max HP reads back as written; Thick-skinned is added on top (%.0f of %.0f)" % [farmer.max_hp(), farmer.base_max_hp])
	farmer.base_max_hp = own
	var newborn := CivilianData.find(&"gatherer").new_civilian()
	newborn.village = v
	newborn.setup(game, "gatherer")
	check(is_equal_approx(newborn.hp, tough), "a new villager starts with the doubled HP (%.0f)" % newborn.hp)
	newborn.free()
	_test_hall_quarters()


## Hall quarters: the hall is one more home, filled after the huts; devastated,
## it kills its resident and is no home until repaired.
func _test_hall_quarters() -> void:
	var hall := v.town_hall()
	var pop := v.population
	var cap0 := pop.cap()
	check(pop.free_homes().all(func(b: Building) -> bool: return b is Hut), "without Hall quarters the hall is no home")
	grant("hall_quarters")
	check(pop.cap() == cap0 + 1, "Hall quarters: one more home (%d -> %d)" % [cap0, pop.cap()])
	var homes := pop.free_homes()
	check(not homes.is_empty() and homes[-1] == hall and homes.slice(0, -1).all(func(b: Building) -> bool: return b is Hut), "huts first, the hall last")
	while pop.free_homes().size() > 1:
		pop.spawn("gatherer")
	var guest := pop.spawn("gatherer")
	check(guest != null and hall.resident == guest and guest.hut == null and guest.home_building() == hall and pop.free_homes().is_empty(),
		"the last one in lives in the hall; then every home is taken")
	check(str(hall.info()["lines"]).contains("Home of a gatherer"), "the hall's panel names its resident")
	check(int(SaveGame._civilian_state(guest)["hut"]) == hall.nid, "a save names the hall as its home")
	var lost0 := game.stats.value(v.id, "lost.hall")
	var barriers0 := game.stats.value(v.id, "devastated.barrier")
	v.construction.on_devastated(hall, null)
	check(game.stats.value(v.id, "devastated.barrier") == barriers0, "the hall is no barrier: no Fortifications deed")
	check(not pop.civilians.has(guest) and hall.resident == null and game.stats.value(v.id, "lost.hall") == lost0 + 1.0,
		"the hall devastated: its resident dies with it")
	check(pop.cap() == cap0 and pop.free_homes().is_empty(), "and it is no home while devastated")
	hall.repair_hp = hall.max_hp()
	hall.finish_repair()
	v.construction.queue.erase(hall)
	v._end_last_stand(true)
	var free := pop.free_homes()
	check(not hall.devastated and pop.cap() == cap0 + 1 and free.size() == 1 and free[0] == hall, "repaired: the room is free again")
	var again := pop.spawn("gatherer")
	check(again != null and hall.resident == again, "a new villager moves in")
	check(r.conditions("fearless").any(func(c: Array) -> bool: return str(c[0]).contains("villager died") and c[1]), "a villager died: Fearless's deed is done (%s)" % str(r.conditions("fearless")))


## Murder holes: walls, gates and wall towers sometimes strike back at melee blows.
func _test_murder_holes() -> void:
	var wall: StaticPiece = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall" and not b.devastated)[0]
	var wt: Tower = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower" and not b.devastated)[0]
	var g := game.waves.spawn_at("goblin", game.map.land_spawns()[0], v, 1)
	var share := AdvancementData.find(&"murder_holes").spikes_share
	var hits := func(b: Building, category: Damage.Category, n: int) -> int:
		var k := 0
		for i in n:
			g.hp = g.max_hp
			b.hp = b.max_hp()
			b.take_damage(0.01, g, category)
			if g.hp < g.max_hp:
				k += 1
		return k
	check(hits.call(wall, Damage.Category.MELEE, 200) == 0, "without Murder holes a wall never strikes back")
	grant("murder_holes")
	var n: int = hits.call(wall, Damage.Category.MELEE, 2000)
	check(n > 50 and n < 160, "Murder holes: about 5 %% of melee blows on a wall strike back (%d of 2000)" % n)
	g.hp = g.max_hp
	while is_equal_approx(g.hp, g.max_hp):
		wall.take_damage(0.01, g, Damage.Category.MELEE)
	check(is_equal_approx(g.max_hp - g.hp, g.max_hp * share), "it costs the attacker %.0f %% of its max HP" % (share * 100.0))
	check(hits.call(wall, Damage.Category.PROJECTILE, 400) == 0, "never for arrows")
	var n_wt: int = hits.call(wt, Damage.Category.MELEE, 2000)
	check(n_wt > 50 and n_wt < 160, "a wall tower strikes back too (%d of 2000)" % n_wt)
	var kills0 := game.stats.value(v.id, "kill_by.fortifications")
	while not g.dead:
		g.hp = minf(g.hp, 0.01)
		wall.take_damage(0.01, g, Damage.Category.MELEE)
	var rat := game.waves.spawn_at("rat", game.map.land_spawns()[0], v, 1)
	var rider := game.waves.spawn_at("legion_cavalry", game.map.land_spawns()[0], v, 1)
	check(BarrierPart.spikes_radius(rat) < BarrierPart.spikes_radius(g) and BarrierPart.spikes_radius(g) < BarrierPart.spikes_radius(rider)
		and BarrierPart.spikes_radius(rat) >= Config.SPIKES_FX_RADIUS * Config.SPIKES_FX_MIN and BarrierPart.spikes_radius(rider) <= Config.SPIKES_FX_RADIUS * Config.SPIKES_FX_MAX,
		"the stakes fit the enemy: a rat's %.2f < a goblin's %.2f < a rider's %.2f" % [BarrierPart.spikes_radius(rat), BarrierPart.spikes_radius(g), BarrierPart.spikes_radius(rider)])
	kill(rat)
	kill(rider)
	check(g.killer == wall and game.stats.value(v.id, "kill_by.fortifications") == kills0 + 1.0, "a kill counts for the fortifications")
	await frames(3)


## Clean woodcutting or Crop rotation; Fearless.
func _test_hearth() -> void:
	var forester: Forester = game.population.civilians.filter(func(c: Civilian) -> bool: return c is Forester)[0]
	var farm: Farm = v.buildings().filter(func(b: Building) -> bool: return b is Farm)[0]
	var rate0 := farm.rate()
	check(forester._extra_wood() == 0, "no extra wood without Clean woodcutting")
	grant("clean_woodcutting")
	var extra := 0
	for i in 2000:
		extra += forester._extra_wood()
	check(extra > 1100 and extra < 1300 and r.locked.has("crop_rotation"), "Clean woodcutting: 1 more material on about 60 %% of trips (%d of 2000); Crop rotation locked" % extra)
	r.done.erase("clean_woodcutting")
	grant("crop_rotation")
	var base := Config.FARM_RATE * Farm.fertility(game.map, farm.tiles())
	check(
			is_equal_approx(farm.rate(), rate0 + base * 0.2),
			"Crop rotation: farms +20 %% of their ground's rate (%.3f -> %.3f)" % [rate0, farm.rate()]
	)
	r.done.erase("crop_rotation")
	var farmer: Civilian = game.population.civilians.filter(func(c: Civilian) -> bool: return c.role == "farmer")[0]
	check(is_equal_approx(farmer.flee_radius(), Config.EVADE_RADIUS), "villagers flee at EVADE_RADIUS")
	grant("fearless")
	var f := AdvancementData.find(&"fearless").flee_radius
	check(is_equal_approx(farmer.flee_radius(), Config.EVADE_RADIUS * f) and is_equal_approx(farmer.clear_radius(), Config.FLEE_CLEAR_RADIUS * f)
		and is_equal_approx(game.hero.flee_radius(), Config.EVADE_RADIUS * f), "Fearless: villagers and the hero flee only from enemies this close, and are clear sooner")
	r.done.erase("fearless")


## Better targeting by unit kind, manual by the tower's switch.
func _test_targeting() -> void:
	var wt: Tower = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower")[0]
	check(v.targeting() == "manual", "(manual targeting researched above)")
	check(Targeting.rule(v, wt, MilitaryData.find(&"archer").targeting_better) == "default", "a tower starts at nearest the centre")
	check(game.command("set_targeting", {"building": wt.nid, "mode": "strongest"})["ok"] and Targeting.rule(v, wt, MilitaryData.find(&"archer").targeting_better) == "strongest", "its switch: strongest first")
	var info := game.building_info(wt)
	check(str(info["lines"]).contains("Targets: Strongest first") and info["actions"].any(func(a: Dictionary) -> bool: return str(a["label"]).begins_with("Target:")), "the tower's panel shows the switch")
	var ar := game.army.recruit("archer")
	ar.level = 0
	var near_strong: Array = _two_foes(wt)
	var order := MilitaryBehavior.enemies_near(wt, 3.0, ar)  # (only the two by it: camp guards stand elsewhere)
	check(order.size() >= 2 and order[0] == near_strong[1], "strongest first: the orc before the goblin nearer the centre")
	game.command("set_targeting", {"building": wt.nid, "mode": "weakest"})
	order = MilitaryBehavior.enemies_near(wt, 3.0, ar)  # (only the two by it: camp guards stand elsewhere)
	check(order[0] == near_strong[0], "weakest first: the goblin")
	# Better targeting: by kind.
	r.done.erase("manual_targeting")
	r.done.append("better_targeting")
	check(Targeting.rule(v, wt, MilitaryData.find(&"crossbowman").targeting_better) == "strongest" and Targeting.rule(v, wt, MilitaryData.find(&"ice_mage").targeting_better) == "frost" and Targeting.rule(v, wt, MilitaryData.find(&"archer").targeting_better) == "default", "better targeting: by the unit's kind")
	check(Targeting.rule(v, null, MilitaryData.find(&"crossbowman").targeting_better) == "default", "out of a barracks (no tower): the default")
	check(SummonData.find(&"thorn").targeting_better == "fastest", "thornlings keep fastest first")
	await clear_enemies()
	await _test_frost_targeting(wt)
	await _test_frost_scope(wt)


## Better targeting for the ice mage (docs/advancements-design.md §5): the
## enemy whose frost blast adds the most slow first.
func _test_frost_targeting(wt: Tower) -> void:
	var im := MilitaryUnit.new(&"ice_mage")
	im.village = v
	im.level = 0
	var c := Vector2(wt.tile)
	# One goblin alone; three more together, further from it than the blast reaches.
	var lone := _still_foe(c + Vector2(-1.6, 0.4))
	var group: Array[Enemy] = [_still_foe(c + Vector2(0.4, -1.6)), _still_foe(c + Vector2(0.7, -1.6)), _still_foe(c + Vector2(0.4, -1.3))]
	check(lone.grid_pos.distance_to(group[0].grid_pos) > im.stat(MilitaryData.Stat.SPLASH) + 0.5, "(the lone one is out of the group's blast)")
	var order := MilitaryBehavior.enemies_near(wt, 3.0, im)
	check(order.size() >= 4 and group.has(order[0]), "most slow gained: into the group first")
	for e in group:
		e.slow(0.05, 100.0)
	order = MilitaryBehavior.enemies_near(wt, 3.0, im)
	check(order.size() >= 4 and order[0] == lone, "the group slowed harder than the blast would: the lone, unslowed one first")
	for e in group:
		e.status.end_slow()
	# The dead count for nothing: not in a blast, not as a target.
	var whole := Targeting.slow_gained(im, group[0], group)
	var rest: Array[Enemy] = [group[0], group[2]]
	var without := Targeting.slow_gained(im, group[0], rest)
	group[1].take_damage(1e9)
	check(group[1].dead and is_equal_approx(Targeting.slow_gained(im, group[0], group), without) and without < whole, "a dead enemy in the blast adds nothing (%.2f, alive %.2f)" % [without, whole])
	check(Targeting.slow_gained(im, group[1], group) == 0.0, "a dead enemy is no candidate")
	# Nor a faded ghost, in a blast or as a target.
	var ghost := _still_foe(group[0].grid_pos + Vector2(0.0, 0.3), "ghost")
	(ghost.behavior as GhostBehavior).set_faded(ghost, true)
	var with_ghost: Array[Enemy] = [group[0], group[2], ghost]
	check(is_equal_approx(Targeting.slow_gained(im, group[0], with_ghost), without) and Targeting.slow_gained(im, ghost, with_ghost) == 0.0, "a faded ghost adds nothing and is no candidate")
	(ghost.behavior as GhostBehavior).set_faded(ghost, false)
	check(Targeting.slow_gained(im, group[0], with_ghost) > without, "a solid ghost counts")
	lone.base_speed = 0.2
	lone.speed = 0.2
	var just_lone: Array[Enemy] = [lone]
	var just_one: Array[Enemy] = [group[0]]
	check(Targeting.slow_gained(im, lone, just_lone) < Targeting.slow_gained(im, group[0], just_one), "slowing a faster enemy counts for more")
	await clear_enemies()


## The "frost" sum looks at the post's range plus the blast's radius, and the
## rule is worked out only when the mage shoots.
func _test_frost_scope(wt: Tower) -> void:
	var im := MilitaryUnit.new(&"ice_mage")
	im.village = v
	im.level = 0
	var reach := 3.0
	var r := im.stat(MilitaryData.Stat.SPLASH)
	var ac: Vector2 = wt.act_center()
	# X by the edge of the range with Y just outside it; Z with W, a little further apart, inside.
	var x := _still_foe(ac + Vector2(reach - 0.2, 0.0))
	var y := _still_foe(ac + Vector2(reach + 0.5, 0.0))
	var z := _still_foe(ac + Vector2(-2.0, 0.0))
	var w := _still_foe(ac + Vector2(-1.0, 0.0))
	var far := _still_foe(ac + Vector2(reach + r + 0.3, 0.0))
	var order := MilitaryBehavior.enemies_near(wt, reach, im)
	check(not order.has(y) and order.size() >= 3 and order[0] == x, "an enemy beyond the range but within the blast's radius of it counts: X (with Y) first")
	check(not order.has(far), "(one beyond range + radius is no target)")
	y.take_damage(1e9)
	far.set_grid_pos(ac + Vector2(reach + r + 0.05, 0.0))
	order = MilitaryBehavior.enemies_near(wt, reach, im)
	check(order.size() >= 3 and (order[0] == z or order[0] == w), "one beyond range + radius counts for nothing: Z and W first")
	check(Targeting.picks_on_shot("frost") and not Targeting.picks_on_shot("strongest") and not Targeting.picks_on_shot("default"), "only the frost rule is worked out when the mage shoots, not every frame")
	await clear_enemies()


## A `kind` (a goblin) standing still at `at` (its process off) that would walk at 1 tile/s.
func _still_foe(at: Vector2, kind := "goblin") -> Enemy:
	game.waves._spawn({"kind": kind, "spawn": game.map.land_spawns()[0], "hp_scale": 1.0, "village": v})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_grid_pos(at)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.speed = 1.0
	e.base_speed = 1.0
	return e


## A goblin nearer the centre and an orc a little further out (both standing), near `t`.
func _two_foes(t: Tower) -> Array:
	var out: Array = []
	for kind in ["goblin", "orc"]:
		game.waves._spawn({"kind": kind, "spawn": game.map.land_spawns()[0], "hp_scale": 1.0, "village": v})
		var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
		var at := Vector2(t.tile) + (Vector2(-1.0, -1.0) if kind == "goblin" else Vector2(-1.5, -1.5))
		e.set_grid_pos(at)
		e.speed = 0.0
		e.process_mode = Node.PROCESS_MODE_DISABLED
		out.append(e)
	return out


func _test_save() -> void:
	var wt: Tower = v.buildings().filter(func(b: Building) -> bool: return b.kind == "wall_tower")[0]
	wt.targeting = "fastest"
	r.current = "shared_vision"
	r.progress = 12.0
	var body := SaveGame.capture(game)
	var res: Dictionary = body["villages"][0]["res"]
	var saved: Array = body["buildings"].filter(func(d: Dictionary) -> bool: return d["n"] == wt.nid)
	check(res["done"].size() == r.done.size() and res["cur"] == "shared_vision" and is_equal_approx(float(res["p"]), 12.0) and res["locked"] == DataTable.plain(r.locked), "a save holds what was researched, the research under way and the locks")
	check(saved.size() == 1 and saved[0].get("tg", "") == "fastest", "and each tower's targeting")
	r.current = ""
	# Loaded, a villager hurt less than Thick-skinned's extra keeps its HP above the base max.
	var civ: Civilian = v.population.civilians[0]
	civ.hp = Config.CIVILIAN_HP * 1.5
	r.current = "shared_vision"
	r.paid = Cost.make(7, 3)
	var civ_id := civ.nid
	body = SaveGame.capture(game)
	(body["villages"][0]["res"]["locked"] as Array).append("extra_caravan")  # (an old save: it was renamed)
	game.queue_free()
	await frames(3)
	Settings.pending_save = body
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	get_tree().paused = true
	await frames(3)
	var loaded := game.entity(civ_id) as Civilian
	check(loaded != null and is_equal_approx(loaded.hp, Config.CIVILIAN_HP * 1.5), "loaded: Thick-skinned's villager keeps its HP (%s)" % (str(loaded.hp) if loaded else "missing"))
	var lhall := game.player_village.town_hall()
	check(lhall != null and is_instance_valid(lhall.resident) and lhall.resident.home_building() == lhall, "loaded: the hall's resident lives there still")
	check(game.player_village.research.paid.to_dict() == {"gold": 7, "food": 3},
		"loaded: what the research under way was paid with (%s)" % game.player_village.research.paid.text())
	check(game.player_village.research.locked.has("camouflaged_carts") and not game.player_village.research.locked.has("extra_caravan"), "an old save's One more caravan loads as Camouflaged carts")
	get_tree().paused = false
	game.queue_free()


## Shared vision (co-op, one way): the researcher sees what the others watch.
func _test_shared_vision() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = 12
	game.test_villages = 2
	add_child(game)
	await frames(5)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	var a := game.villages[0]
	var b := game.villages[1]
	check(a.research.offered().has("shared_vision"), "with two villages shared vision is offered")
	a.research.current = "shared_vision"
	a.research._finish()
	game.fog.update_surveillance()
	var t: Vector2i = b.center
	check(game.fog.is_watched_by(a.id, t) and game.fog.is_explored_by(a.id, t), "village 1 watches village 2's centre now")
	check(not game.fog.is_watched_by(b.id, a.center), "one way: village 2 doesn't see village 1's")
	game.queue_free()
	await frames(3)


## Swift aid: open halls (Village.hall_open) and the hero's passage between them.
func _test_swift_aid() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = 12
	game.test_villages = 3
	game.disable_fog = true
	add_child(game)
	await frames(5)
	Engine.time_scale = 6.0
	game.waves.countdown = 99999.0
	game.waves.hold = true
	await clear_enemies()
	var a := game.villages[0]
	var b := game.villages[1]
	var c := game.villages[2]
	var vision_met := func() -> bool:
		return a.research.conditions("swift_aid").any(func(cond: Array) -> bool: return "Shared vision" in str(cond[0]) and cond[1])
	check(a.research.offered().has("swift_aid") and not vision_met.call(), "with three villages Swift aid is offered; it needs Shared vision first")
	for vil in [a, b, c]:
		vil.research.current = "shared_vision"
		vil.research._finish()
	check(vision_met.call(), "Shared vision researched: that condition is met")
	var level := AdvancementData.find(&"swift_aid").hall_passage
	for vil in [a, b, c]:
		vil.town_hall().level = level
	check(not a.hall_open(), "a hall isn't open without the research")
	for vil in [a, b, c]:
		vil.research.current = "swift_aid"
		vil.research._finish()
	check(a.hall_open() and b.hall_open() and c.hall_open(), "researched, at its level: every hall is open")
	var ha := a.town_hall()
	ha.level = level - 1
	check(not a.hall_open(), "below its level a hall is closed")
	ha.level = level
	ha.devastated = true
	check(not a.hall_open(), "a devastated hall is closed")
	ha.devastated = false

	# Support: she walks to her own hall's door and comes out of the other's at once.
	var hero := a.hero
	var jump := {"max": 0.0, "last": hero.grid_pos}
	check(game.command("hero_mode", {"mode": Hero.Mode.SUPPORT})["ok"], "(Support mode)")
	hero.set_support_target(b)
	var there := await wait_until(func() -> bool:
		jump["max"] = maxf(jump["max"], hero.grid_pos.distance_to(jump["last"]))
		jump["last"] = hero.grid_pos
		return hero.at_home and hero.grid_pos.distance_to(Vector2(b.center)) < 0.3, 120.0)
	var logged := a.events.entries.any(func(e: Dictionary) -> bool: return "takes the passage" in str(e["text"]))
	check(there and jump["max"] > 5.0 and logged, "she reaches %s through the halls (one step of %.1f tiles, logged)" % [b.village_name, jump["max"]])

	# The network: from b on to c, through b's hall and c's, only while her own village's hall is open.
	hero.set_support_target(c)
	ha.level = level - 1
	hero._walk_home()
	check(hero._passage.is_empty(), "her own village's hall closed: no passage, even between two open halls")
	ha.level = level
	hero._walk_home()
	check(hero._passage.size() == 2 and hero._passage[1] == c.town_hall(), "her own hall open: a passage to %s's hall" % c.village_name)
	hero._returning = true
	c.town_hall().devastated = true
	await frames(3)
	check(hero._passage.is_empty(), "a hall closing on her way to the door: she plans again and walks")
	c.town_hall().devastated = false
	game.queue_free()
	await frames(3)
