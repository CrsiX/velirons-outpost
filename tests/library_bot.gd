extends "res://tests/bot_base.gd"
## Headless test of the library (docs/tutorial-design.md, part B): every
## kind in Config has its entry with Config's numbers, the art exists, the
## book icon opens it in a game (pausing single player, back at the old speed
## after; co-op doesn't pause), on the title screen, and it fits on screen in
## landscape and portrait. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/library_bot.tscn
## Exits 0 when every check passes.


func _run() -> void:
	_pages()
	_unknown_art()
	await _in_game()
	await _title()
	await _first_open()
	Engine.time_scale = 1.0
	print("CHECKS %d  FAILURES %d" % [checks, failures.size()])
	for f in failures:
		print("  - " + f)
	get_tree().quit(0 if failures.is_empty() else 1)


## An art name that doesn't exist is reported by name at every lookup (never
## a null cached for it) and gives empty results, not an error deeper down; a
## caller with optional art asks Art.exists first, and an icon (art, not a
## sprite) has no cloth without an error.
func _unknown_art() -> void:
	var bad := "no_such_art_for_test"
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	var first := Art.tex(bad)
	var second := Art.tex(bad)
	var info := Art.info(bad)
	var r := Art.rect(bad)
	var s := Art.sprite(bad)
	var named := errors.seen.size()
	var probes := [Art.exists(bad), Art.exists(""), Art.has_flag("icon_gold"), Art.has_flag(bad)]
	OS.remove_logger(errors)
	var quiet := errors.seen.size() == named
	check(first == null and second == null and info.is_empty() and r == Rect2() and s.texture == null and s.offset == Vector2.ZERO, "unknown art gives empty results, not a crash")
	check(named == 6 and errors.seen.all(func(e: String) -> bool: return e.contains(bad)), "every lookup of unknown art is reported by name, the texture twice (no null cached) (%s)" % [errors.seen])
	check(quiet and probes == [false, false, false, false] and Art.exists("icon_gold") and Art.has_flag("barracks"), "Art.exists and Art.has_flag probe quietly (icons are art without cloth)")
	s.free()


func _names(tab: String) -> Array[String]:
	var out: Array[String] = []
	for e in Library.entries(tab):
		out.append(str(e["name"]))
	return out


func _entry(tab: String, name: String) -> Dictionary:
	for e in Library.entries(tab):
		if e["name"] == name:
			return e
	return {}


## What doesn't match between Damage.Category and Resistances: every category
## needs a field named by its id, read by factor() for that category alone, and
## no field may be left over.
func _resistances_match() -> Array[String]:
	return _by_category_match(func() -> Resource: return Resistances.new(), func(r: Resource, c: Damage.Category) -> float: return (r as Resistances).factor(c), 1.0)


## The same for BlockChances (chance(), 0 by default).
func _blocks_match() -> Array[String]:
	return _by_category_match(func() -> Resource: return BlockChances.new(), func(r: Resource, c: Damage.Category) -> float: return (r as BlockChances).chance(c), 0.0)


## What doesn't match between Damage.Category and a resource with one field per
## category (made by `make`, read by `read`, each field `none` by default).
func _by_category_match(make: Callable, read: Callable, none: float) -> Array[String]:
	var out: Array[String] = []
	var fields: Array[String] = []
	for p in (make.call() as Resource).get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			fields.append(p["name"])
	for c: Damage.Category in Damage.Category.values():
		var id := String(Damage.id(c))
		if not id in fields:
			out.append("no field %s" % id)
			continue
		fields.erase(id)
		var r: Resource = make.call()
		r.set(id, 0.5)
		for o: Damage.Category in Damage.Category.values():
			if not is_equal_approx(float(read.call(r, o)), 0.5 if o == c else none):
				out.append("read(%s) with %s set" % [Damage.id(o), id])
	for f in fields:
		out.append("field %s has no category" % f)
	return out



## What doesn't match between HeroData.XpAction and the hero's XP fields: every
## action needs a field xp_<id>, read by xp_for() for that action alone, and no
## xp_ field may be left over.
func _hero_xp_match() -> Array[String]:
	var out: Array[String] = []
	var fields: Array[String] = []
	for p in HeroData.new().get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and str(p["name"]).begins_with("xp_"):
			fields.append(p["name"])
	for a: HeroData.XpAction in HeroData.XpAction.values():
		var field := "xp_" + HeroData.xp_id(a)
		if not field in fields:
			out.append("no field %s" % field)
			continue
		fields.erase(field)
		var d := HeroData.new()
		d.set(field, 7.0)
		for o: HeroData.XpAction in HeroData.XpAction.values():
			if not is_equal_approx(d.xp_for(o), 7.0 if o == a else 0.0):
				out.append("xp_for(%s) with %s set" % [HeroData.xp_id(o), field])
	for f in fields:
		out.append("field %s has no action" % f)
	return out

func _facts(tab: String, name: String) -> String:
	var e := _entry(tab, name)
	return "\n".join(e.get("facts", PackedStringArray()))


func _all_in(names: Array[String], wanted: Array, what: String) -> void:
	var missing: Array = wanted.filter(func(n: String) -> bool: return not n in names)
	check(missing.is_empty(), "%s: every one has an entry (missing %s)" % [what, str(missing)])


func _pages() -> void:
	print("-- the pages")
	_all_in(_names("enemies"), EnemyData.ids().filter(func(k: StringName) -> bool: return EnemyData.find(k).library).map(func(k: StringName) -> String: return EnemyData.find(k).library_title()), "enemies")
	_all_in(_names("units"), MilitaryData.ids().map(func(k: StringName) -> String: return MilitaryData.find(k).display_name), "units, specialisations too")
	_all_in(_names("units"), SummonData.ids().map(func(k: StringName) -> String: return SummonData.find(k).display_name), "summoned elementals")
	_all_in(_names("buildings"), BuildingData.buildings().map(func(k: StringName) -> String: return BuildingData.find(k).display_name) + ["Wall Tower"], "buildings")
	_all_in(_names("villagers"), CivilianData.ids().map(func(k: StringName) -> String: return CivilianData.find(k).display_name), "villagers, locked ones too")
	var modes: Array = []
	for m: Hero.Mode in Hero.Mode.values():
		modes.append("Mode: %s" % HeroModeData.of(m).display_name + (" (co-op)" if m == Hero.Mode.SUPPORT else ""))
	_all_in(_names("hero"), ["Hero", "Earning XP"] + modes, "the hero and her modes")
	_all_in(_names("places"), TreasureData.ids().map(func(id: StringName) -> TreasureData: return TreasureData.find(id)).filter(func(t: TreasureData) -> bool: return not t.campaign).map(func(t: TreasureData) -> String: return t.display_name) + ["Relics", "Monster camp", "Monster lair", "Mine", "Ruined watchtower"], "treasures and places")
	var relic_names: Array = RelicData.ids().map(func(id: StringName) -> String: return RelicData.find(id).display_name)
	_all_in(_names("relics"), relic_names, "every relic: village-wide and map-wide")
	check(not _names("relics").any(func(n: String) -> bool: return ItemData.ids().any(func(id: String) -> bool: return ItemData.find(id).display_name == n)), "the Relics page lists no equipment")
	check("Co-op games only" in _facts("relics", "Peace ribbon"), "the peace ribbon: co-op only")
	_all_in(_names("places"), UnlockSiteData.ids().map(func(id: StringName) -> String: return UnlockSiteData.find(id).display_name), "unit-unlock sites")
	# The numbers are Config's.
	var gob := _facts("enemies", "Goblin")
	check(("HP %s" % Library._n(EnemyData.find(&"goblin").scaled_hp())) in gob and "from wave 1" in gob, "goblin: HP and first wave from Config\n%s" % gob)
	check("from wave %d" % EnemyData.find(&"vampire").wave_mix.from_wave in _facts("enemies", "Vampire") and "magical" in _facts("enemies", "Vampire"), "vampire: its wave and its resistance")
	check("leaves no corpse" in _facts("enemies", "Rat") and "in packs" in _facts("enemies", "Rat"), "rats: packs, no corpse")
	check("Flies" in _facts("enemies", "Gargoyle"), "gargoyles fly")
	var arch := _facts("units", "Archer")
	check(("Recruit: %s" % MilitaryData.find(&"archer").cost.text()) in arch and "Crossbowman, Swiftbowman" in arch, "archer: cost and specialisations\n%s" % arch)
	check("Barracks only" in _facts("units", "Shield Bearer"), "shield bearers: barracks only")
	check("found first" in _facts("units", "Summoner") and "stone circle" in _facts("units", "Summoner"), "summoner: found at the stone circle")
	check("specialisation of the Apprentice" in _facts("units", "Fire Mage"), "fire mage: an apprentice's specialisation")
	check(("%s tiles" % Library._n((BuildingData.find(&"watchtower") as TowerData).base_range)) in _facts("buildings", "Watchtower"), "watchtower: its range")
	check("3 benches" in _facts("buildings", "Barracks"), "barracks: its levels")
	check("found first" in _facts("villagers", "Miner"), "miner locked")
	check(("%d XP for level 2" % HeroData.instance().level_cost(0)) in _facts("hero", "Hero"), "hero: level cost")
	check(HeroModeData.ids().size() == Hero.Mode.size() and Hero.Mode.values().all(func(m: Hero.Mode) -> bool:
		var md := HeroModeData.of(m)
		return md != null and md.display_name != "" and md.word != "" and md.hint != "" and Art.exists(md.icon)), "hero modes: an entry for every Hero.Mode (data/hero_modes/, none more), each with a name, word, hint and icon")
	check(_hero_xp_match().is_empty(), "HeroData: one xp_ field per XP action, each read by xp_for() (%s)" % [", ".join(_hero_xp_match())])
	var lair := _facts("places", "Monster lair")
	check(("wave %d" % Config.LAIR_FROM_WAVE) in lair and "Crypt" in lair, "lairs: their wave and kinds\n%s" % lair)
	# The Damage page: an entry per category, who deals it and who resists it, all from Config.
	check(Damage.Category.values().all(func(c: Damage.Category) -> bool: return DamageCategoryData.of(c) != null) and DamageCategoryData.ids().size() == Damage.Category.size() and _names("damage").size() == Damage.Category.size() + DefenseClassData.ids().size(), "damage: an entry for every category (data/damage_categories/, none more) and every defence class")
	check(_resistances_match().is_empty(), "Resistances: one field per damage category, each read by factor() (%s)" % [", ".join(_resistances_match())])
	check(_blocks_match().is_empty(), "BlockChances: one field per damage category, each read by chance() (%s)" % [", ".join(_blocks_match())])
	var poison := _facts("damage", "Poison")
	check("spider mother" in poison and "snake" in poison and "Skeleton x0" in poison and "Slime x0" in poison and "take x0 of it" in poison, "poison: the spider mother and the snake; the undead, slimes and the raised immune\n%s" % poison)
	var wood := _facts("damage", "Wood defence")
	check("fire x1.5" in wood and "projectile x0.5" in wood and "poison x0" in wood and "barracks" in wood and "wood" in wood, "wood defence: its factors, the barracks and wooden pieces\n%s" % wood)
	check("Defence: stone defence" in _facts("buildings", "Light Stone") and "Defence: civilian" in _facts("buildings", "Village Hut"), "buildings name their defence class")
	var snake := _facts("enemies", "Snake")
	check("Beasts:" in snake and "Poisons:" in snake and "lurks outside" in snake and "kills a villager" in snake, "snake: a beast, poisons, lurks, mauls\n%s" % snake)
	# Enemies come family by family.
	var fams: Array[StringName] = []
	for e in Library.entries("enemies"):
		var kind: StringName = EnemyData.ids().filter(func(k: StringName) -> bool: return EnemyData.find(k).library_title() == e["name"])[0]
		var fam := EnemyData.find(kind).family
		if fams.is_empty() or fams[-1] != fam:
			fams.append(fam)
	check(fams == EnemyFamilyData.ids(), "enemies are listed family by family %s" % str(fams))
	check(EnemyData.ids().all(func(k: StringName) -> bool: return EnemyFamilyData.exists(EnemyData.find(k).family)), "every enemy kind has a family")
	check(Config.LAIRS.values().all(func(t: String) -> bool: return LairThemeData.exists(StringName(t))), "every zone's lair has a theme")
	for t in LairThemeData.ids():
		var th := LairThemeData.find(t)
		check((th.kinds + th.guards).all(func(k: String) -> bool: return EnemyData.exists(k)), "lair theme %s names enemy kinds" % t)
	check(BuildingData.buildings().all(func(k: StringName) -> bool: return DefenseClassData.exists(StringName(BuildingData.find(k).defense))) and PieceMaterialData.ids().all(func(m: StringName) -> bool: return DefenseClassData.exists(StringName(PieceMaterialData.find(m).defense))), "every building kind and wall material has a defence class")
	check(CivilianData.ids().all(func(r: StringName) -> bool: return CivilianData.find(r).works_at == "" or BuildingData.is_building(StringName(CivilianData.find(r).works_at))), "every villager's workplace is a building kind")
	var fire := _facts("damage", "Fire")
	check("fire mage" in fire and "fire elementals" in fire and "Wrathwood x2" in fire and "Crab x0.5" in fire and "Vampire x0.67" in fire, "fire: the fire mage and fire elementals; the wrathwood x2, water monsters and the vampire less\n%s" % fire)
	var proj := _facts("damage", "Projectile")
	check("legion archer" in proj and not ("legion archer" in _facts("damage", "Melee")), "projectile: the Legion archer's arrows (not a melee exception)\n%s" % proj)
	var melee := _facts("damage", "Melee")
	check("the hero's sword" in melee and "shield bearer" in melee and "earth elementals" in melee and "every blow (not the witch's or leviathan's spells)" in melee and "Siren x1.5" in melee, "melee: the hero, the shield bearer line, earth elementals, enemy blows; the siren x1.5\n%s" % melee)
	var holy := _facts("damage", "Holy")
	check("acolyte" in holy and "inquisitor" in holy and not "healing mage" in holy and "Necromancer x1.5" in holy and "Goblin x0.75" in holy and "x2 more on top" in holy, "holy: the acolyte line (not the healer); the undead more, the wilderness less, the raised x2\n%s" % holy)
	check("Enemies: the witch, the leviathan" in _facts("damage", "Magical") and "archer" in _facts("damage", "Projectile") and "Nothing resists it" in _facts("damage", "Pure"), "magical: the witch's and leviathan's spells; projectile: archers; pure: unresisted")
	var death := _facts("damage", "Death")
	check("Ours: death priest" in death and ["Skeleton x0", "Ghoul x0", "Necromancer x0", "Vampire x0", "Ghost x0", "take x0 of it"].all(func(t: String) -> bool: return t in death) and not "Legion" in death, "death: the Death Priest; the unholy immune, the Legion not\n%s" % death)
	var priest := _facts("units", "Death Priest")
	check("specialisation of the Acolyte" in priest and "up to step 20" in priest and "goes to the unholy" in priest and "High Priest's aura does nothing" in priest, "the Death Priest: its ray, the tithe, no blessing\n%s" % priest)
	# Advancements: a section per tier, by category within it.
	var adv := Library.entries("advancements")
	var heads := adv.filter(func(e: Dictionary) -> bool: return e.has("heading"))
	var cats: Array = Config.ADVANCEMENT_CATEGORIES.keys()
	var in_order := true
	var last := [0, 0]
	for e in adv:
		if e.has("heading"):
			continue
		var id: String = AdvancementData.ids().filter(func(x: String) -> bool: return AdvancementData.find(x).display_name == e["name"])[0]
		var a := AdvancementData.find(id)
		var at := [a.tier, cats.find(a.category)]
		in_order = in_order and (at[0] > last[0] or (at[0] == last[0] and at[1] >= last[1]))
		last = at
	check(heads.size() == 2 and in_order and adv.size() == AdvancementData.ids().size() + 2, "advancements: a section per tier, by category within it")
	# Every entry has text or facts, and its art exists.
	var bad: Array[String] = []
	var empty: Array[String] = []
	for tab in Library.TABS:
		for e in Library.entries(tab):
			if e.has("heading"):
				continue  # (a section's title)
			if not ResourceLoader.exists("res://art/%s.svg" % e["art"]):
				bad.append("%s (%s)" % [e["name"], e["art"]])
			if str(e.get("text", "")) == "" and (e["facts"] as PackedStringArray).is_empty():
				empty.append(str(e["name"]))
	check(bad.is_empty(), "every entry's art exists %s" % str(bad))
	check(empty.is_empty(), "every entry says something %s" % str(empty))


func _in_game() -> void:
	print("-- in a game")
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await frames(3)
	var hud := game.hud
	var lib := hud.library
	check(hud.top_bar.book_button.get_index() < hud.top_bar.settings_button.get_index(), "the book icon sits left of the settings icon")
	hud.set_speed_index(Game.SPEEDS.find(2.0))
	await frames(1)
	hud.top_bar.book_button.pressed.emit()
	await frames(2)
	check(lib.visible and get_tree().paused, "the book icon opens it and pauses the game")
	check(hud.library.gray.visible and hud.library.gray.get_index() == 0, "paused: the game behind it turns grey, as behind the settings")
	for tab in Library.TABS:
		(lib.tab_buttons[tab] as Button).pressed.emit()
		await frames(1)
		check(lib.tab == tab and lib.shown_names() == _names(tab), "tab %s shows its %d entries" % [tab, _names(tab).size()])
	hud.toggle_pause()
	check(get_tree().paused and lib.visible, "Space does nothing while it's open")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	lib._unhandled_key_input(esc)
	await frames(2)
	check(not lib.visible and not get_tree().paused and Game.SPEEDS[hud.game.speed_index] == 2.0, "Escape closes it; the game goes on at 2x")
	hud.open_library()
	check(lib.tab == Library.TABS.back(), "it opens on the tab shown last")
	lib.close()
	await frames(1)
	hud.set_speed_index(Game.SPEEDS.find(0.0))
	hud.open_library("units")
	check(lib.tab == "units", "it can open on a given tab")
	check(hud.library.gray.visible, "opened while paused, the game behind it turns grey too")
	lib.close()
	await frames(1)
	check(get_tree().paused and Game.SPEEDS[hud.game.speed_index] == 0.0, "paused before: still paused after")
	hud.set_speed_index(Game.SPEEDS.find(1.0))
	await frames(1)
	game.networked = true  # (as in co-op)
	hud.open_library()
	check(lib.visible and not get_tree().paused, "co-op: it doesn't pause")
	lib.close()
	game.networked = false
	await frames(1)
	for sz in [Vector2i(1280, 720), Vector2i(720, 1280)]:
		get_window().size = sz
		get_viewport().size = sz
		await frames(4)
		var vp := Rect2(Vector2.ZERO, Vector2(sz))
		check(vp.encloses(hud.top_bar.get_global_rect().grow(-0.5)) and hud.top_bar.settings_button.is_visible_in_tree(), "%dx%d: the top bar with the book icon fits" % [sz.x, sz.y])
		var wave_y: float = hud.top_bar.right_row.get_global_rect().position.y
		var res_y: float = hud.top_bar.left_row.get_global_rect().position.y
		if sz.y > sz.x:
			check(wave_y < res_y, "portrait: the wave, speed, book and settings row is above the resources and hero")
		else:
			check(is_equal_approx(wave_y, res_y) and hud.top_bar.left_row.get_global_rect().position.x < hud.top_bar.right_row.get_global_rect().position.x, "landscape: one row, resources on the left")
		hud.open_library("units")
		await frames(3)
		var r: Rect2 = lib.panel.get_global_rect()
		check(vp.encloses(r) and r.size.x >= minf(sz.x - 24.0, 900.0) - 1.0, "%dx%d: the library fits on screen (%s)" % [sz.x, sz.y, str(r)])
		lib.close()
		await frames(1)
	game.queue_free()
	await frames(3)


## A new one opened the first time, on a phone screen: it fits at once, and a
## drag on an entry (not only between them) reaches the scroll list.
func _first_open() -> void:
	print("-- first open, portrait")
	var sz := Vector2i(720, 1280)
	get_window().size = sz
	get_viewport().size = sz
	await frames(3)
	var layer := CanvasLayer.new()
	add_child(layer)
	var lib: Library = load("res://ui/library/library.tscn").instantiate()
	layer.add_child(lib)
	await frames(1)
	lib.open("enemies")
	var vp := Rect2(Vector2.ZERO, Vector2(sz))
	await frames(3)
	check(vp.encloses(lib.panel.get_global_rect()), "the first open fits on screen (%s)" % str(lib.panel.get_global_rect()))
	var stops: Array[String] = []
	for c in lib.list.find_children("*", "Control", true, false):
		if (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			stops.append(str(c.get_class()))
	check(stops.is_empty(), "nothing in the entries catches the mouse, so they scroll %s" % str(stops))
	check(lib.scroll.get_v_scroll_bar().max_value > lib.scroll.size.y, "the list is longer than the view: it scrolls")
	var first: Control = lib.list.get_child(0)
	var at := first.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	down.pressed = true
	down.position = at
	down.global_position = at
	get_viewport().push_input(down)
	await frames(2)
	check(lib.scroll.scroll_vertical > 0, "the wheel over an entry scrolls (%d)" % lib.scroll.scroll_vertical)
	layer.queue_free()
	await frames(1)


func _title() -> void:
	print("-- title screen")
	var t = load("res://ui/title/title.tscn").instantiate()
	add_child(t)
	await frames(3)
	var bb: Button = t.library_button
	var order: Array = t.singleplayer_button.get_parent().get_children().map(func(n: Button) -> String: return n.text)
	check(order == ["Campaign", "Singleplayer", "Multiplayer", "Tutorial", "Library", "Map Editor", "Exit"], "the main menu: Campaign, Singleplayer, Multiplayer, Tutorial, Library, Map Editor, Exit (no Help) %s" % [order])
	check(t.singleplayer_button.get_theme_stylebox("normal") == t.multiplayer_button.get_theme_stylebox("normal"), "Singleplayer isn't highlighted: it looks like the others")
	var icons := {t.tutorial_button: "icon_tutorial", t.singleplayer_button: "icon_singleplayer", t.multiplayer_button: "icon_multiplayer", bb: "icon_book", t.exit_button: "icon_exit"}
	var wrong := []
	for b: Button in icons:
		if b.icon != Art.tex(icons[b]) or b.get_theme_constant("icon_max_width") != 34:
			wrong.append(b.text)
	check(wrong.is_empty(), "every main-menu button has its own icon at the same size %s" % [wrong])
	bb.pressed.emit()
	await frames(2)
	var lib: Library = t.library
	check(lib.visible and lib.shown_names().size() > 0, "it opens the library")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	lib._unhandled_key_input(esc)
	await frames(1)
	check(not lib.visible and t.main_page.visible, "Escape closes it, the menu stays")
	t.queue_free()
	await frames(1)
