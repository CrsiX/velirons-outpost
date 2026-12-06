class_name Library
extends Control
## The library (docs/tutorial-design.md §4): reference pages in tabs
## (enemies, units, buildings, villagers, hero, places, damage). Every entry is built
## from Config when its tab opens, so the numbers never go out of date. Used
## by the HUD (book icon in the top bar) and the title screen; whoever opens
## it pauses the game if it should (Hud.open_library). It shows
## everything, also what hasn't been found yet.

signal closed

const TABS: Array[String] = ["enemies", "units", "buildings", "villagers", "hero", "weapons", "armour", "accessories", "movement", "relics", "places", "advancements", "damage"]
const TAB_NAMES := {"enemies": "Enemies", "units": "Units", "buildings": "Buildings", "villagers": "Villagers", "hero": "Hero",
	"weapons": "Weapons", "armour": "Armour", "accessories": "Accessories", "movement": "Movement", "relics": "Relics",
	"places": "Places", "advancements": "Advancements", "damage": "Damage"}
## The hero's equipment pages, one per slot (ItemData.Slot).
const SLOT_TABS: Dictionary[String, ItemData.Slot] = {"weapons": ItemData.Slot.WEAPON, "armour": ItemData.Slot.ARMOUR, "accessories": ItemData.Slot.ACCESSORY, "movement": ItemData.Slot.MOVEMENT}
## Unit stats (MilitaryData.Stat) in words.
const STAT_NAMES: Dictionary[MilitaryData.Stat, String] = {
	MilitaryData.Stat.HP: "HP", MilitaryData.Stat.DAMAGE: "Damage per hit", MilitaryData.Stat.COOLDOWN: "Seconds between attacks",
	MilitaryData.Stat.INTERVAL: "Seconds between summons", MilitaryData.Stat.MAX_SUMMONS: "Elementals at once",
	MilitaryData.Stat.SUMMON_HP: "Elemental HP", MilitaryData.Stat.SUMMON_DAMAGE: "Elemental damage per hit",
	MilitaryData.Stat.HEAL: "Heals per pulse", MilitaryData.Stat.RADIUS: "Heal radius out of a tower (tiles)", MilitaryData.Stat.SPLASH: "Splash radius (tiles)",
	MilitaryData.Stat.SLOW: "Slowed to (x speed)", MilitaryData.Stat.SLOW_TIME: "Slow lasts (s)", MilitaryData.Stat.PUSH: "Throws back (tiles)",
	MilitaryData.Stat.AURA: "Allies deal more damage",
	MilitaryData.Stat.CRY: "War cry: allies attack faster", MilitaryData.Stat.CRY_TIME: "War cry lasts (s)",
	MilitaryData.Stat.RAGE: "Rage (strikes faster as HP drops)", MilitaryData.Stat.LIFESTEAL: "Lifesteal when low",
	MilitaryData.Stat.ROOT: "Each thornling blow roots for (s)",
}
const XP_WORDS: Dictionary[HeroData.XpAction, String] = {
	HeroData.XpAction.HIT: "per hit in a fight", HeroData.XpAction.BUILD_SECOND: "per second of building",
	HeroData.XpAction.EXPLORE: "per exploring step that uncovers land", HeroData.XpAction.CORPSE: "per corpse picked up",
	HeroData.XpAction.KILL: "more for the blow that kills an enemy", HeroData.XpAction.LOOT: "per treasure looted",
}
const LAIR_ZONE_WORDS := {"mountain": "in the mountains", "pine": "in the pine forest", "swamp": "in the swamp", "ash": "in the ash land", "steppe": "in the steppe"}

## The tab shown last (kept for the next time it opens, also on the title screen).
static var _last_tab := "enemies"

var tab := ""
## What the pictures' banner cloth wears (Art.tint_rect): the viewer's village
## colour in a game with several villages, else transparent (the art's crimson).
var banner_tint := Color.TRANSPARENT
var _panel: PanelContainer
var _tab_buttons := {}
var _note: Label
var _scroll: ScrollContainer
var _list: VBoxContainer


func _init() -> void:
	name = "Library"
	theme = UiTheme.build()
	process_mode = Node.PROCESS_MODE_ALWAYS  # (open while the game is paused)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Layout.bleed(dim)  # (in a game it sits in the HUD's safe area: dim the whole screen)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Color("2a1a14"), UiTheme.GOLD, 4, 14, 16))
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(_icon("icon_book", 40))
	var title := _label("Library", 30, UiTheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	var close_button := _button("Close", Vector2(110, 48))
	UiTheme.style_good(close_button)
	close_button.pressed.connect(close)
	head.add_child(close_button)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	v.add_child(tabs)
	for key in TABS:
		var b := _button(TAB_NAMES[key], Vector2(0, 44))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: show_tab(key))
		tabs.add_child(b)
		_tab_buttons[key] = b
	_note = _label("", 15, UiTheme.MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_note)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	visible = false


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	# Wrapped text is tall before it knows its width (the first open): fit
	# again once it has, so the panel doesn't stay too tall.
	_panel.minimum_size_changed.connect(func() -> void: _fit.call_deferred())
	_fit()


## Shows the dialog on `p_tab` (empty: the tab shown last), the pictures'
## banner cloth in `tint` (banner_tint).
func open(p_tab := "", tint := Color.TRANSPARENT) -> void:
	banner_tint = tint
	visible = true
	show_tab(p_tab if p_tab in TABS else _last_tab)
	_fit()
	_fit.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func show_tab(key: String) -> void:
	tab = key
	_last_tab = key
	for k: String in _tab_buttons:
		UiTheme.style_selected(_tab_buttons[k], k == key)
	_note.text = tab_note(key)
	_note.visible = _note.text != ""
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for e in entries(key):
		_list.add_child(_entry(e))
	_scroll.scroll_vertical = 0


## The names on the tab shown (for the tests).
func shown_names() -> Array[String]:
	var out: Array[String] = []
	for c in _list.get_children():
		out.append(str(c.get_meta("entry_name", "")))
	return out


## Up to 900 x 780, a 12 px margin on small screens; centred.
func _fit() -> void:
	var vp := size if size.x > 0.0 else get_viewport_rect().size  # (in a game: the safe area)
	var s := Vector2(minf(vp.x - 24.0, 900.0), minf(vp.y - 24.0, 780.0))
	_panel.size = s
	_panel.position = ((vp - s) / 2.0).floor()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_F11:
		return  # (fullscreen still works)
	if key == KEY_ESCAPE and not event.is_echo():
		close()
	get_viewport().set_input_as_handled()  # (modal: no Space, Tab, Enter behind it)


# --- one entry -------------------------------------------------------------------

## (Nothing in an entry takes the mouse: a drag anywhere scrolls the list.)
## An entry with "heading" is a section's title instead (its "name" is "").
func _entry(e: Dictionary) -> Control:
	if e.has("heading"):
		var head := _label(str(e["heading"]), 20, UiTheme.GOLD)
		head.set_meta("entry_name", "")
		return head
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiTheme.box(Color("1f1611"), Color("4a3a26"), 1, 8, 10))
	box.set_meta("entry_name", e["name"])
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 12)
	box.add_child(h)
	var art := str(e.get("art", ""))
	var pic := _icon(art, 72)
	Art.tint_rect(pic, art, banner_tint)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(_label(e["name"], 22, UiTheme.GOLD))
	if str(e.get("text", "")) != "":
		var t := _label(e["text"], 17)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(t)
	var facts: PackedStringArray = e.get("facts", PackedStringArray())
	if not facts.is_empty():
		var f := _label("• " + "\n• ".join(facts), 15, Color("cdbf9f"))
		f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(f)
	return box


func _icon(art: String, px: float) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if HeroLook.is_body(art):
		HeroLook.dress_rect(r, art)  # (put together from her pieces)
	elif art != "" and ResourceLoader.exists("res://art/%s.svg" % art):
		r.texture = Art.tex(art)
	r.custom_minimum_size = Vector2(px, px)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _label(text: String, px: int, color: Color = UiTheme.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	return b


# --- the pages, from Config ------------------------------------------------------------

## A line over the entries of `key` ("" for none).
static func tab_note(key: String) -> String:
	match key:
		"enemies":
			return "Numbers for %s difficulty, in wave 1. Enemies get %s %% more HP with every wave." % [Settings.difficulty_name(), _n((Config.WAVE_HP_GROWTH - 1.0) * 100.0)]
		"units":
			return "Values go from level 1 to level %d. On a tower a unit shoots as far as the tower reaches." % Config.MAX_UNIT_LEVEL
		"weapons", "armour", "accessories", "movement":
			return "The hero's %s slot: one item at a time. She changes it in her panel, from the town hall's armoury, while idle at her post. What she wears in different slots adds up (x times x)." % Config.ITEM_SLOT_NAMES[SLOT_TABS[key]].to_lower()
		"relics":
			return "A relic works just by your village having it; it is never worn. Village-wide ones work for their village, map-wide ones for everyone while any village has one. A second of the same does nothing more. Relics take room in the armoury (%d with the items)." % Config.ARMOURY_CAP
		"damage":
			return "Every hit is one kind of damage. Some enemies take more or less of a kind (x the damage); buildings take it by their defence class (at the end)."
	return ""


## The entries of tab `key`: {"name", "art", "text", "facts": PackedStringArray}.
static func entries(key: String) -> Array[Dictionary]:
	match key:
		"enemies":
			return _enemies()
		"units":
			return _units()
		"buildings":
			return _buildings()
		"villagers":
			return _villagers()
		"hero":
			return _hero()
		"places":
			return _places()
		"advancements":
			return _advancements()
		"weapons", "armour", "accessories", "movement":
			return _items(SLOT_TABS[key])
		"relics":
			return _relics()
		"damage":
			return _damage()
	return []


## The hero's equipment for `slot` (data/items/): the default first, then the
## rest, each with what it does in numbers (item_facts). Never a campaign item:
## no game can give one but its scenario.
static func _items(slot: ItemData.Slot) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array[String] = [ItemData.default_id(slot)]
	for id in ItemData.ids():
		if ItemData.find(id).slot == slot and not ids.has(id) and not ItemData.is_campaign(id):
			ids.append(id)
	for id in ids:
		var it := ItemData.find(id)
		var name := it.display_name + (" (default)" if it.slot_default else "")
		out.append({"name": name, "art": Config.item_icon(id), "text": it.description, "facts": item_facts(id)})
	return out


## Every relic (docs/items-design.md §7): village-wide, then map-wide.
static func _relics() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var text := {RelicData.Reach.VILLAGE: "A village-wide relic: it works for the village that has it, from the armoury.",
		RelicData.Reach.MAP: "A map-wide relic: it works for every village while any one has it, once however many have it."}
	for reach: RelicData.Reach in [RelicData.Reach.VILLAGE, RelicData.Reach.MAP]:
		for id in Relics.pool_for(Config.MAX_PLAYERS):
			var r := RelicData.find(id)
			if r.reach != reach:
				continue
			var f := PackedStringArray([r.description.substr(0, 1).to_upper() + r.description.substr(1)])
			if r.coop:
				f.append("Co-op games only")
			f.append("From relic treasures, lairs, and the marketplace: its trader brings a new one every %s min (%d gold)" % [_n(float(Config.MARKET["relic_after"]) / 60.0), int(Config.MARKET["relic_gold"])])
			out.append({"name": r.display_name, "art": Config.relic_icon(id), "text": text[reach], "facts": f})
	return out


## What item `id` does, in numbers, one line per effect.
static func item_facts(id: String) -> PackedStringArray:
	var it := ItemData.find(id)
	var f := PackedStringArray()
	var factors := {&"damage": "Damage", &"cooldown": "Time between blows", &"reach": "Reach", &"speed": "Walking speed",
		&"taken": "Damage taken", &"flyer_taken": "Damage taken from flyers", &"gather": "Carried when gathering",
		&"build": "Building speed", &"xp": "XP earned", &"explore": "Sight when exploring"}
	for k: StringName in factors:
		if it.has_effect(k):
			f.append("%s x%s" % [factors[k], _n(it.get(k))])
	if it.attack != &"":
		var a := AttackData.find(it.attack)
		f.append("%s damage" % DamageCategoryData.of(a.category).display_name)
		if a.projectile != "":
			f.append("Thrown up to %s tiles, at flyers too" % _n(it.throw_range))
	if it.hits_flyers:
		f.append("Reaches flyers")
	if it.poison > 0.0:
		f.append("Poison dose: its first tick %s %% of the blow" % _n(it.poison * 100.0))
	if it.lifesteal > 0.0:
		f.append("Heals %s %% of the damage dealt" % _n(it.lifesteal * 100.0))
	if it.behind_share > 0.0:
		f.append("The enemy behind takes %s %%" % _n(it.behind_share * 100.0))
	if it.circle_radius > 0.0:
		f.append("Every enemy within %s tiles takes %s %% of a blow" % [_n(it.circle_radius), _n(it.circle_share * 100.0)])
	if it.block != null:
		for cat: Damage.Category in Damage.Category.values():
			if it.block.chance(cat) != 0.0:
				f.append("Blocks %s %% of %s hits" % [_n(it.block.chance(cat) * 100.0), DamageCategoryData.of(cat).display_name.to_lower()])
	if it.resist != null:
		for cat: Damage.Category in Damage.Category.values():
			if it.resist.factor(cat) != 1.0:
				f.append("%s damage taken x%s" % [DamageCategoryData.of(cat).display_name, _n(it.resist.factor(cat))])
	if it.thorns > 0.0:
		f.append("Deals %s %% of a melee hit back" % _n(it.thorns * 100.0))
	if it.net_cooldown > 0.0:
		f.append("Every %s s, at up to %s tiles: held %s s" % [_n(it.net_cooldown), _n(it.net_range), _n(it.net_time)])
	if it.ghost_light > 0.0:
		f.append("Reveals ghosts within %s tiles" % _n(it.ghost_light))
	if it.free_walk:
		f.append("Crosses forest, deep water and walls")
	if it.immovable:
		f.append("Nothing moves or holds her")
	if f.is_empty():
		f.append("No effect: the plain hero")
	return f


## Every advancement (data/advancements/), a section per tier, by category
## within it (Config.ADVANCEMENT_CATEGORIES' order): what it does, what it costs
## and takes, its conditions, and the other half of an exclusive pair.
static func _advancements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tier in [1, 2]:
		out.append({"name": "", "heading": "Tier %d: town hall level %d" % [tier, Config.ADVANCEMENT_TIERS[tier]]})
		for cat: AdvancementData.Category in Config.ADVANCEMENT_CATEGORIES:
			for id in AdvancementData.ids():
				var a := AdvancementData.find(id)
				if a.tier == tier and a.category == cat:
					out.append(_advancement(id))
	return out


static func _advancement(id: String) -> Dictionary:
	var a := AdvancementData.find(id)
	var f := PackedStringArray()
	f.append("%s, tier %d" % [Config.ADVANCEMENT_CATEGORIES[a.category], a.tier])
	f.append("Research: %s, %s s" % [a.cost.text(), _n(a.time)])
	if a.wave > 0:
		f.append("From wave %d" % a.wave)
	for group in Research.needs_groups(a.needs):
		f.append("Needs %s" % " or ".join(group.map(func(n: String) -> String: return AdvancementData.find(n).display_name)))
	if a.deed_stat != "":
		f.append("Deed: %d %s this game" % [a.deed_count, a.deed_text])
	if a.excludes != "":
		f.append("Exclusive with %s: one locks the other for good" % AdvancementData.find(a.excludes).display_name)
	if a.coop:
		f.append("Only with other villages (co-op)")
	return {"name": a.display_name, "art": Config.advancement_icon(id), "text": a.description, "facts": f}


## Every enemy kind with an entry, family by family (EnemyFamilyData's order).
static func _enemies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fam in EnemyFamilyData.ids():
		for kind: String in Config.ENEMIES:
			var e: Dictionary = Config.ENEMIES[kind]
			if e.get("library", true) and e["family"] == fam:  # (not the smaller slimes: part of the slime's entry)
				out.append(_enemy(kind))
	return out


static func _enemy(kind: String) -> Dictionary:
	var e: Dictionary = Config.ENEMIES[kind]
	var fam := EnemyFamilyData.find(StringName(e["family"]))
	var f := PackedStringArray(["%s: %s" % [fam.display_name, fam.description]])
	var from := _enemy_from_wave(kind)
	if from > 0:
		f.append("In the waves from wave %d%s" % [from, " (in packs)" if Config.PACKS.has(kind) or e.has("pack") else ""])
	f.append("HP %s · speed %s tiles/s" % [_n(Config.enemy_stat(kind, "hp")), _n(Config.enemy_stat(kind, "speed"))])
	f.append_array(_mounted_facts(kind))
	if kind == Wrathwoods.KIND:
		var lt := Config.WRATHWOOD
		var ch: Dictionary = lt["chance"]
		f.append("Never in a wave: from wave %d, a tree may wake up when a forester starts on it (oaks %s %%, pines %s %%; %s %% more for every tree the village has felled, at most %s %%)" % [int(lt["from_wave"]), _n(float(ch["tree_oak"]) * 100.0), _n(float(ch["tree_pine_0"]) * 100.0), _n(float(lt["remember"]) * 100.0), _n(float(lt["max_chance"]) * 100.0)])
		f.append("Walks through forest. Chases its forester, smashes his camp, then guards its old spot (attacks within %s tiles)" % _n(e["territory"]))
		f.append("Heals %s %% of its HP per second near trees; now and then its roots hold everyone close by in place for %s s" % [_n(float(e["regrow"]) * 100.0), _n(e["grip_time"])])
		f.append("Blows on buildings x%s" % _n(e["siege"]))
	if kind == "vulture":
		var vc := Config.VULTURES
		f.append("From wave %d, for the corpses left lying at a wave's start: a pack of %d-%d for every %d corpses, at most %d packs (on top of the wave)" % [int(vc["from_wave"]), int(vc["pack"][0]), int(vc["pack"][1]), int(vc["per_corpses"]), int(vc["max_packs"])])
		f.append("Flies its own way, over open land and water, never over forest or mountains. Lands to eat: on the ground melee reaches it")
		f.append("A meal takes %s s; after each one the corpse is gone with a %d %% chance. Each meal: +%d %% HP and damage, at most %d meals" % [_n(vc["eat_time"]), roundi(100.0 * float(vc["vanish_chance"])), roundi(100.0 * float(vc["grow"])), int(vc["max_meals"])])
		f.append("Fights only for itself and its corpse; shot at by a tower it flies off for %s s. With nothing left to eat it leaves the map" % _n(vc["flee_time"]))
	if kind == "ghost":
		var gc := Config.GHOST
		f.append("Hunts one villager of the village, picked when it appears: it follows the road for %d %% of the way, then flies straight over land, forest, water and walls to them" % roundi(100.0 * float(gc["road_share"])))
		f.append("Faded (no one can hit it, it can't hit, villagers don't see it) unless lit by a light stone or a High Priest's aura, or close to its target (within %s tiles of reach); then it is solid and the villager runs" % _n(Config.SUMMON_ATTACK_RANGE + float(gc["solid_margin"])))
		f.append("A solid ghost inside the walls counts as a breach. A miner is driven out of his mine when it stands next to it")
		f.append("Floats, never walks. When its target runs home and hides it lurks faded, strolling about, until they come out again; after %d such escapes it gives up" % int(gc["retreats"]))
		f.append("After %s s of hunting it moves %sx as fast. Its target gone (dead, retired or given up), it roams faded and vanishes after %s s: no gold" % [_n(gc["enrage_after"]), _n(gc["enrage_speed"]), _n(gc["roam_time"])])
		f.append("Lit and hurt, it fights back at whoever hurt it that it can reach, never at towers")
	if e.has("rise_hp"):
		var j: Array = e["wake_jitter"]
		f.append("Slain, its body twitches while another living ghoul stays within %s tiles of it, and after %s-%s s it gets up again; the timer starts afresh when no ghoul is near. A High Priest's aura makes it take longer" % [_n(e["wake_range"]), _n(float(e["wake_time"]) * float(j[0])), _n(float(e["wake_time"]) * float(j[1]))])
		f.append("Each new life has %d %% of the max HP of the one before; below %s HP it stays dead. Killed by holy damage, it is laid to rest for good" % [roundi(100.0 * float(e["rise_hp"])), _n(e["min_hp"])])
		f.append("Pays its kill gold every time it dies; its body can be gathered also while it twitches. A necromancer can't raise it")
	if e.has("lays"):
		var egg: Dictionary = Config.ENEMIES[e["lays"]]
		f.append("Lays %d-%d eggs as she walks, the first time within %s tiles of a manned tower or barracks, then every %s s, %d clutches at most; each has %s HP and hatches into a %s after %s s" % [e["clutch"][0], e["clutch"][1], _n(e["lay_near"]), _n(e["lay_every"]), e["max_clutches"], _n(egg["hp"]), str(Config.ENEMIES[egg["hatch_into"]]["name"]).to_lower(), _n(egg["hatch_time"])])
		f.append("Threatened (a fighter of ours within %s tiles, a tower, or a hit) while fewer than %d of her young are around her, she stops, lays a clutch and waits for it to hatch" % [_n(e["alarm_range"]), int(e["guard_count"])])
		f.append("Raised by a necromancer she lays undead eggs at once: unholy, and holy damage hurts them twice as much")
	if e.get("habitat", "land") == "land" and Config.WAVE_MIX.get(kind, {}).has("max_count"):
		f.append(_max_count_text(kind))
	if kind == "spiderling":
		f.append("Hatches from a spider mother's eggs; hatched from undead eggs it is undead (unholy, x2 holy damage)")
	if e.get("raid_chance", 1.0) <= 0.0:
		f.append("Breaks gates and walls, but burns no huts")
	if e.has("split_into"):
		f.append("Slain, it splits into %d smaller slimes, and each of those into %d more" % [e["split_count"], Config.ENEMIES[e["split_into"]]["split_count"]])
	if float(e["damage"]) > 0.0:
		f.append("Hits for %s every %s s" % [_n(Config.enemy_stat(kind, "damage")), _n(e["attack_cooldown"])])
	else:
		f.append("Doesn't fight in close combat")
	if e.get("attack_category", "") == "poison":
		f.append(_poison_fact(kind))
	elif e.has("attack_category"):
		f.append("Does %s damage" % e["attack_category"])
	if Enemy.lurker_kind(e):
		f.append("Can't break walls or gates: at a village it lurks outside them%s until there is a breach, then goes in" % (", out of the towers' reach," if e.get("lurk_shy", false) else ""))
	if e.get("flying", false):
		f.append("Flies: only ranged attacks and fire elementals reach it")
	for cat: String in e.get("resist", {}):
		f.append("Takes %s x %s damage" % [_n(e["resist"][cat]), cat])
	if e.get("unholy", false):
		f.append("Unholy: the inquisitor hunts it")
	f.append_array(_water_facts(kind))
	if e.get("campaign", false):
		f.append("The Dread Legion: people, bound to Rhodri. Only in the campaign")
	if e.has("retreat_below"):
		f.append("Never killed: below %d %% of its HP it falls back and leaves" % roundi(100.0 * float(e["retreat_below"])))
	var loot := "Killed: %d gold" % Config.enemy_stat_int(kind, "gold_on_kill")
	if e.has("mount"):
		loot = "Its %s slain: %d gold and a corpse (%s)" % [str(Config.ENEMIES[e["mount"]]["name"]).to_lower(), Config.enemy_stat_int(kind, "gold_on_kill"), _corpse_text(str(e["mount"]))]
	elif e.get("corpse", true):
		var c := PackedStringArray()
		for res in ["gold", "food", "materials"]:
			var v := Config.enemy_stat_int(kind, res + "_on_collect") if e.has(res + "_on_collect") else 0
			if v > 0:
				c.append("%d %s" % [v, "building material" if res == "materials" else res])
		loot += "; its corpse, brought home: %s" % (", ".join(c) if not c.is_empty() else "nothing")
	elif e.get("release", false):
		loot += "; released, it leaves no corpse"
	else:
		loot += "; leaves no corpse"
	f.append(loot)
	var lairs := PackedStringArray()
	for id in LairThemeData.ids():
		var th := LairThemeData.find(id)
		if kind in th.kinds:
			lairs.append(th.display_name)
	if not lairs.is_empty():
		f.append("Comes out of monster lairs: %s" % ", ".join(lairs))
	return {"name": e.get("library_name", e["name"]), "art": "unit_" + str(e["art"]), "text": e.get("desc", ""), "facts": f}


## A poisoner's dose (Config.POISON_DECAY ..., its "poison"): "Poisons: 11 at once, then
## x0.65 every 1.4 s while 0.5 or more (about 30 in all)".
static func _poison_fact(kind: String) -> String:
	var p := Poison.params(Config.ENEMIES[kind])
	var first := Config.enemy_stat(kind, "damage")
	var all := Poison.total(first, float(p["decay"]), float(p["cutoff"]))
	return "Poisons: %s at once, then x%s every %s s while %s or more (about %s in all); the undead, slimes and gargoyles can't be poisoned, nor can buildings" % [_n(first), _n(p["decay"]), _n(p["interval"]), _n(p["cutoff"]), _n(roundf(all))]


## What a water monster does (docs/aquatic-design.md), from Config.
static func _water_facts(kind: String) -> PackedStringArray:
	var e: Dictionary = Config.ENEMIES[kind]
	var f := PackedStringArray()
	match str(e.get("habitat", "land")):
		"amphibian":
			f.append("Swims: comes along the roads and through rivers, lakes and the sea, and leaves the water only onto a road")
		"water":
			f.append("Lives in deep water and never leaves it")
		_:
			return f
	if e.get("submerges", false):
		f.append("Dives under deep water, where nothing can hit it")
	var mix: Dictionary = Config.WAVE_MIX.get(kind, {})
	if mix.get("needs", "") == "water":
		f.append("Comes only to villages by water it can live in (%d+ deep tiles, %d+ wide)" % [int(e.get("min_deep_tiles", 1)), int(e.get("min_width", 1))])
	if mix.has("chance"):
		f.append("Rare: in %d %% of the waves, at most %d" % [roundi(100.0 * float(mix["chance"])), int(mix.get("max_count", 1))])
	elif mix.has("max_count"):
		f.append(_max_count_text(kind))
	match kind:
		"leviathan":
			f.append("Water blast: %s damage per second for %s s, range %s tiles, every %s s" % [_n(Config.enemy_stat(kind, "spell_damage")), _n(e["blast_time"]), _n(e["blast_range"]), _n(e["blast_cooldown"])])
			f.append("Out of reach of level 1 and 2 watchtowers: a level 3 one or a wall tower reaches it")
		"siren":
			f.append("Song (%s tiles): pulls our people towards her and slows every unit's attacks, by up to %d %%" % [_n(e["song_radius"]), roundi(100.0 * float(e["song_slow"]))])
			f.append("In the water only ranged attacks reach her; a High Priest's aura shields from the song and lets melee strike her")
			f.append("Holds back while she lures our people; after %s s without luring anyone, or %s s in all, she walks to the gate" % [_n(e["patience"]), _n(e["max_hold"])])
		"octopus":
			f.append("%d arms reaching %s tiles: each grabs one of ours and drags them into the deep (%s damage per second)" % [int(e["arms"]), _n(e["arm_range"]), _n(Config.enemy_stat(kind, "spell_damage"))])
			f.append("Cut an arm (%s HP) to free whoever it holds; it grows back after %s s" % [_n(Config.enemy_stat("octopus_arm", "hp")), _n(e["arm_respawn"])])
	if e.get("corpse", true):
		f.append("Its corpse sinks in deep water")
	return f


## The first wave `kind` marches in (0: only from lairs and camps).
## "At most 2 in a wave" (and how the cap grows), from WAVE_MIX.
static func _max_count_text(kind: String) -> String:
	var mix: Dictionary = Config.WAVE_MIX[kind]
	var t := "At most %d in a wave" % int(mix["max_count"])
	if int(mix.get("max_count_every", 0)) > 0:
		t += ", one more every %d waves" % int(mix["max_count_every"])
	return t


## A rider's, a wolf's and the undead horse's lines (docs/enemies-design.md §10.12).
static func _mounted_facts(kind: String) -> PackedStringArray:
	var e: Dictionary = Config.ENEMIES[kind]
	var m := Config.MOUNTED
	var f := PackedStringArray()
	if e.has("mount"):
		var rider: String = e["rider"]
		f.append("Rides a %s with %s HP: every hit lands on it, and none carries over to the rider; then it fights on as a %s (%s HP)" % [str(Config.ENEMIES[e["mount"]]["name"]).to_lower(), _n(float(e["mount_hp"]) * Settings.enemy_multiplier("hp")), str(Config.ENEMIES[rider]["name"]).to_lower(), _n(Config.enemy_stat(rider, "hp"))])
		if str(e.get("hunts", "melee")) == "all":
			f.append("Mounted it never hits a gate or wall: it rides round the village and runs down anyone of ours outside within %s tiles, villagers too" % _n(m["hunt_radius"]))
		else:
			f.append("Mounted it never hits a gate or wall: it keeps with the Legion's soldiers on foot and rides down our melee fighters within %s tiles" % _n(m["hunt_radius"]))
		f.append("Through a broken gate or wall it rides in like anyone and burns a hut")
		f.append("After %s s at the village without a fight it gets off at a gate and breaks in on foot" % _n(m["circle_time"]))
		f.append("Charges: after riding %s tiles without a fight its next blow does x%s (not on a halberdier, who also halts its mount)" % [_n(m["charge_distance"]), _n(m["charge_x"])])
	if str(e.get("raid", "")) == "maul":
		f.append("Once in, it kills a villager in their hut and is gone; it burns no hut")
	if e.has("mount") or kind == "wolf":
		f.append("A halberdier does x%s damage to a mount" % _n(MilitaryData.find(&"halberdier").vs_mounted))
	if str(e["behavior"]) == "flee":
		f.append("There is no living one: only a fallen mount's corpse. Raised by a necromancer it never fights: it bolts away from our people and falls apart")
	return f


## What a corpse of `kind` brings home ("3 food"; "nothing").
static func _corpse_text(kind: String) -> String:
	var c := PackedStringArray()
	for res in ["gold", "food", "materials"]:
		var v := Config.enemy_stat_int(kind, res + "_on_collect") if Config.ENEMIES[kind].has(res + "_on_collect") else 0
		if v > 0:
			c.append("%d %s" % [v, "building material" if res == "materials" else res])
	return ", ".join(c) if not c.is_empty() else "nothing"


static func _enemy_from_wave(kind: String) -> int:
	if kind == Config.WAVE_FILLER:
		return 1
	if Config.WAVE_MIX.has(kind):
		return int(Config.WAVE_MIX[kind]["from_wave"])
	if Config.PACKS.has(kind):
		return int(Config.PACKS[kind]["from_wave"])
	return 0


static func _units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var top := Config.MAX_UNIT_LEVEL - 1
	for id in MilitaryData.ids():
		var kind := String(id)
		var m := MilitaryData.find(id)
		var f := PackedStringArray()
		f.append("On towers and in the barracks" if "tower" in m.posts else "Barracks only")
		if m.is_branch():
			f.append("A specialisation of the %s: from level %d, for %s" % [MilitaryData.find(StringName(m.branch_of)).display_name, Config.BRANCH_MIN_LEVEL, m.branch_cost.text()])
		else:
			f.append("Recruit: %s" % m.cost.text())
		if m.locked:
			for site_id in UnlockSiteData.ids():
				var site := UnlockSiteData.find(site_id)
				if site.unlocks == kind:
					f.append("Has to be found first: the hero unlocks it at a %s (from wave %d)" % [site.display_name.to_lower(), site.wave])
		for stat in m.stats():
			var stat_name: String = "Seconds between heals" if stat == MilitaryData.Stat.COOLDOWN and m.role == MilitaryData.Role.HEALER else STAT_NAMES.get(stat, String(MilitaryData.Stat.keys()[stat]).to_lower())
			if m.role == MilitaryData.Role.SUPPORT and stat in [MilitaryData.Stat.DAMAGE, MilitaryData.Stat.COOLDOWN]:
				stat_name = "Counter-strike: " + stat_name.to_lower()
			var lo := m.stat_at(stat, 0)
			var hi := m.stat_at(stat, top)
			if stat == MilitaryData.Stat.AURA:
				f.append("%s: +%d %% to +%d %% (the strongest aura counts)" % [stat_name, roundi(lo * 100.0), roundi(hi * 100.0)])
			elif stat in [MilitaryData.Stat.CRY, MilitaryData.Stat.LIFESTEAL]:
				f.append("%s: +%d %% to +%d %%" % [stat_name, roundi(lo * 100.0), roundi(hi * 100.0)])
			else:
				f.append("%s: %s" % [stat_name, _span(lo, hi)])
		if m is WarriorData:
			f.append("Shouts on a sortie, every %s s: every ally within %s tiles (also on towers) is hasted; cries don't stack" % [_n((m as WarriorData).cry_interval), _n((m as WarriorData).cry_radius)])
		if m is BerserkerData:
			f.append("The more HP he has lost, the faster he strikes (time between blows x (1 - rage x share of HP lost)); below %d %% HP his blows heal him" % roundi((m as BerserkerData).lifesteal_below * 100.0))
		if m.hits_flyers:
			f.append("Reaches flyers")
		if m.vs_mounted != 1.0:
			f.append("The bane of riders: x%s damage to a mount (never to the rider on foot)%s" % [_n(m.vs_mounted), "; breaks their charges and halts the mount for %s s" % _n(Config.MOUNTED["halt_time"]) if m.breaks_charge else ""])
		if m.field_range > 0.0:
			if m.role == MilitaryData.Role.MELEE:
				f.append("Reach: %s tiles" % _n(m.field_range))
			elif m.role == MilitaryData.Role.SUPPORT:
				f.append("Aura: as far as its tower reaches; out on a barracks sortie %s tiles" % _n(m.field_range))
			else:
				f.append("Range out of the barracks: %s tiles" % _n(m.field_range))
		if m is SupportData:
			f.append("Necromancers in its aura raise %s x slower" % _n((m as SupportData).necro_slow))
		if m is InquisitorData:
			f.append("Hunts witches (up to %s tiles away) before the unholy (up to %s), then anything else" % [_n((m as InquisitorData).hunt_witch.y), _n((m as InquisitorData).hunt_unholy.y)])
		if m.attack != &"":
			f.append("Damage type: %s" % Damage.id(AttackData.find(m.attack).category))
		if m is SummonerData:
			f.append("Summons: %s" % SummonData.find((m as SummonerData).summon).display_name)
		f.append("Speed %s tiles/s" % _n(m.speed))
		f.append("Eats %s to %s food a minute (level 1 to %d); while the food is at 0 it is hungry: %d %% slower, %d %% more damage taken" % [_n(snappedf(m.upkeep_at(0) * 60.0, 0.1)), _n(snappedf(m.upkeep_at(top) * 60.0, 0.1)), Config.MAX_UNIT_LEVEL, roundi(Config.HUNGER_PENALTY * 100.0), roundi(Config.HUNGER_PENALTY * 100.0)])
		f.append("Level 2 costs %s, or %d hero XP at the training grounds" % [m.upgrade_cost_at(0).text(), int(m.train_xp_at(0))])
		var branches := MilitaryData.branches_of(id)
		if not branches.is_empty():
			var names := PackedStringArray()
			for b in branches:
				names.append(MilitaryData.find(b).display_name)
			f.append("From level %d it can become: %s" % [Config.BRANCH_MIN_LEVEL, ", ".join(names)])
		out.append({"name": m.display_name, "art": "unit_" + kind, "text": m.description, "facts": f})
	for s in SummonData.ids():
		var sp := SummonData.find(s)
		var f := PackedStringArray()
		f.append("HP and damage come from the summoner's level (x%s HP, x%s damage)" % [_n(sp.hp), _n(sp.damage)])
		f.append("Speed %s tiles/s" % _n(sp.speed))
		if sp.hover:
			f.append("Hovers: it can fight flyers")
		if sp.root_immunity > 0.0:
			f.append("Every blow roots the enemy in place (it still fights); then it can't be rooted for %s s. Flyers can't be rooted" % _n(sp.root_immunity))
		if sp.regen > 0.0:
			f.append("Heals %s %% of its HP per second while idle (%s s after its last fight)" % [_n(sp.regen * 100.0), _n(Config.SUMMON_REGEN_DELAY)])
		if sp.self_damage > 0.0:
			f.append("Burns itself up: loses %s %% of the damage it deals as HP" % _n(sp.self_damage * 100.0))
		if sp.explode > 0.0:
			f.append("Explodes when killed: %s x its blow's damage (%s) to every enemy within %s tiles" % [_n(sp.explode), Damage.id(sp.category), _n(sp.explode_radius)])
		var by := ""
		for kind in MilitaryData.ids():
			var md := MilitaryData.find(kind)
			if md is SummonerData and (md as SummonerData).summon == s:
				by = md.display_name
		out.append({"name": sp.display_name, "art": sp.art, "text": "Summoned by the %s while enemies are near. It fights close by its post." % by, "facts": f})
	return out


static func _buildings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: String in Config.BUILDINGS:
		var b: Dictionary = Config.BUILDINGS[kind]
		var f := PackedStringArray()
		if kind == "hut":
			f.append("Rebuild: %s · %s s" % [Config.cost_text(Hut.rebuild_cost()), _n(b["build_time"])])
		else:
			f.append("Cost: %s · built in %s s · %dx%d" % [Config.cost_text(b["cost"]), _n(b["build_time"]), b["size"], b["size"]])
		f.append(_hp_fact(kind))
		f.append("Defence: %s" % DefenseClassData.find(b["defense"]).display_name.to_lower())
		match kind:
			"hut":
				f.append("Looks like its village: a timber cabin (stone), a flat-roofed sandstone house (sandstone), a dark stone house (basalt), a fisher's hut on stilts (limestone), a turf-roofed blackhouse (granite), an igloo (ice) or a tent (wood)")
			"tower":
				f.append_array(_tower_facts("tower"))
			"farm":
				f.append("%s food per second while a farmer works it; stores up to %d" % [_n(Config.FARM_RATE), int(Config.FARM_CAPACITY)])
				f.append("Next to water: +%s %%" % _n(Config.FARM_WATER_BONUS * 100.0))
			"camp":
				f.append("A forester brings %d building material per trip" % Config.FORESTER_MATERIAL_PER_TRIP)
			"barracks":
				for i in Config.BARRACKS_LEVELS.size():
					var l: Dictionary = Config.BARRACKS_LEVELS[i]
					var cost := " (%s)" % Config.cost_text(l["cost"]) if l.has("cost") else ""
					f.append("Level %d%s: %d bench%s, turns out at %s tiles" % [i + 1, cost, l["slots"], "" if int(l["slots"]) == 1 else "es", _n(l["range"])])
			"training":
				f.append("The hero passes on %s XP per second" % _n(HeroData.instance().train_rate))
			"lightstone":
				f.append("Lights up %s tiles around it" % _n(Config.LIGHTSTONE_SIGHT))
			"market":
				f.append_array(_market_facts())
			"warehouse":
				f.append("Each enemy that gets to it takes %s HP; it can't be torn down" % _n(Config.WAREHOUSE["raid_damage"]))
		if b.get("campaign", false):
			f.append("Only in the campaign")
		out.append({"name": b["name"], "art": b["art"], "text": b["desc"], "facts": f})
	out.append({
		"name": "Wall Tower", "art": "wall_tower",
		"text": "The towers at the corners of the village walls. They come with the village; station a unit on them and upgrade them like watchtowers.",
		"facts": PackedStringArray([_hp_fact("wall_tower"), _material_fact()]) + _tower_facts("wall_tower"),
	})
	var th: Dictionary = Config.TOWN_HALL
	var hf := PackedStringArray([_hp_fact("town_hall"), _material_fact()])
	var tl: Array = th["levels"]
	for i in range(1, tl.size()):
		var adds := ""
		if i + 1 == int(th["post_from"]):
			adds = ", a tower post (range %s tiles)" % _n(Config.TOWER_RANGE["tower"] + Config.TOWER_LEVELS[int(th["post_range_level"]) - 1]["range_bonus"])
		elif i + 1 == int(th["bench_from"]):
			adds = ", a barracks bench by its door (turns out at %s tiles)" % _n(Config.BARRACKS_LEVELS[int(th["bench_range_level"]) - 1]["range"])
		hf.append("Level %d: %s%s" % [i + 1, Config.cost_text(tl[i]["cost"]), adds])
	var ls: Dictionary = th["last_stand"]
	hf.append("Last stand: %s / %s / %s s (easy / normal / hard) to repair it once devastated, or the village falls" % [_n(ls["easy"]), _n(ls["normal"]), _n(ls["hard"])])
	hf.append("Repairs count it as %s, a full repair takes a builder %s s" % [Config.cost_text(Config.PIECE_PRICES["town_hall"]["cost"]), _n(Config.PIECE_PRICES["town_hall"]["build_time"])])
	for m in PieceMaterialData.ids():
		var pm := PieceMaterialData.find(m)
		if pm.hall_name != "":
			hf.append("A %s hall is the %s, a war tent: a town hall in all but its look and name" % [pm.display_name.to_lower(), pm.hall_name])
	out.append({
		"name": "Town Hall", "art": "town_hall",
		"text": "The heart of the village, 2x2 in its back quarter; the hero rests there. Enemies inside the walls may go for it instead of a hut. Devastated, it must be repaired to full HP before the last stand runs out, or the village falls.",
		"facts": hf,
	})
	for kind: String in Config.PIECE_LEVELS:
		var f := PackedStringArray([_hp_fact(kind)])
		var levels: Array = Config.PIECE_LEVELS[kind]
		for i in range(1, levels.size()):
			f.append("Level %d: %s%s" % [i + 1, Config.cost_text(levels[i]["cost"]), _fort_note(i + 1)])
		f.append("Repairs count it as %s" % Config.cost_text(Config.PIECE_PRICES[kind]["cost"]))
		f.append(_material_fact())
		out.append({
			"name": "Village Gate" if kind == "gate" else "Village Wall", "art": kind,
			"text": "Holds enemies back until they break it; the cheapest way in is the gate unless a wall is weaker. Upgrade it for more HP."
				if kind == "gate" else "Holds enemies back. Enemies break through where it's weakest; a broken wall lets them in past the gate.",
			"facts": f,
		})
	return out


## "HP 100 / 200 / 400" (per level) and what a repair costs.
static func _hp_fact(kind: String) -> String:
	var hp: Array = Config.BUILDING_HP.get(kind, [1.0])
	var parts := PackedStringArray()
	for v in hp:
		parts.append(_n(v))
	if kind == "hut":
		return "HP 1: any enemy that gets to it burns it"
	return "HP %s · repairs cost up to %s %% of the material spent on it" % [" / ".join(parts), _n(Config.REPAIR_SHARE * 100.0)]


## What walls, gates and wall towers are made of (data/piece_materials/): "Stone,
## sandstone, basalt, limestone, granite or ice, all alike; wood (a palisade): 60 % of their HP, costs and build times".
static func _material_fact() -> String:
	var alike := PackedStringArray()
	var other := PackedStringArray()
	for k in PieceMaterialData.ids():
		var m := PieceMaterialData.find(k)
		if m.factor == 1.0:
			alike.append(m.display_name.to_lower())
		else:
			other.append("%s: %s %% of their HP, costs and build times" % [m.display_name.to_lower(), _n(m.factor * 100.0)])
	var a := ", ".join(alike.slice(0, -1)) + " or " + alike[-1] if alike.size() > 1 else ", ".join(alike)
	return "Made of %s, all alike; %s" % [a, "; ".join(other)]


## " (with Fortifications IV)" for a level only an advancement opens, else "".
static func _fort_note(lv: int) -> String:
	if lv <= Config.PIECE_BASE_MAX_LEVEL:
		return ""
	for id in AdvancementData.ids():
		if AdvancementData.find(id).max_piece_level == lv:
			return " (with %s)" % AdvancementData.find(id).display_name
	return ""


static func _tower_facts(kind: String) -> PackedStringArray:
	var f := PackedStringArray()
	f.append("Range %s tiles" % _n(Config.TOWER_RANGE[kind]))
	for i in range(1, Config.TOWER_LEVELS.size()):
		var l: Dictionary = Config.TOWER_LEVELS[i]
		f.append("Level %d (%s): +%s range%s" % [i + 1, Config.cost_text(l["cost"]), _n(l["range_bonus"]), _fort_note(i + 1)])
	return f


## The marketplace (Config.MARKET): prices, levels, caravans, salvage.
static func _market_facts() -> PackedStringArray:
	var mk: Dictionary = Config.MARKET
	var f := PackedStringArray()
	for good: String in mk["buy"]:
		var word := "building material" if good == "materials" else good
		f.append("Buy %d %s for %d gold; sold to the guild at the map edge %d fetch %d gold before the guild tax" % [int(mk["buy"][good]["amount"]), word, int(mk["buy"][good]["gold"]), int(mk["lot"]), int(mk["sell"][good])])
	var lv: Array = mk["levels"]
	for i in lv.size():
		var l: Dictionary = lv[i]
		var cost := " (%s)" % Config.cost_text(l["cost"]) if l.has("cost") else ""
		f.append("Level %d%s: stock %d, %d trade caravan%s on the road, guild tax %d %%" % [i + 1, cost, int(l["stock"]), int(l["caravans"]), "" if int(l["caravans"]) == 1 else "s", roundi(float(l["tax"]) * 100.0)])
	f.append("The guild (the Silver Thread Guild) sends a caravan every %s s to refill the stock; trade caravans have %d HP and turn back from enemies on the road" % [_n(mk["restock_every"]), int(mk["hp"])])
	f.append("Co-op: purchases come from other players' for-sale piles first, by caravan, with no tax")
	f.append("Items and relics from the armoury sell to the guild for %d %% of their price, minus the guild tax; each one is a load of its own (a trader needed)" % roundi(float(mk["item_sell"]) * 100.0))
	f.append("Co-op: an item has an asking price (0 or more); at or below the guild's, the others have %s s to buy it before the guild does" % _n(mk["edge_delay"]))
	f.append("Lost cargo lies as salvage: gatherers carry it back (finder's fee %d %% for the guild's goods)" % roundi(float(mk["finder_fee"]) * 100.0))
	return f


static func _villagers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in CivilianData.ids():
		var role := String(id)
		var c := CivilianData.find(id)
		var f := PackedStringArray()
		f.append("Recruit: %s" % c.cost.text() if c.recruitable else "Can't be recruited")
		if c.locked:
			f.append("Has to be found first: unlocked when someone first walks up to a mine")
		f.append("HP %d, heals %s per second at home · speed %s tiles/s" % [int(Config.CIVILIAN_HP), _n(Config.CIVILIAN_REGEN), _n(c.speed)])
		f.append("Eats %s food per minute" % _n(Config.FOOD_UPKEEP * 60.0))
		match role:
			"farmer":
				f.append("A farm makes %s food per second while worked" % _n(Config.FARM_RATE))
			"forester":
				f.append("%d building material per trip" % Config.FORESTER_MATERIAL_PER_TRIP)
			"gatherer":
				f.append("Carries up to %d corpses per trip" % Config.GATHERER_CAPACITY)
			"explorer":
				f.append("Uncovers %s tiles around them" % _n(Config.EXPLORER_REVEAL))
			"miner":
				f.append("A mine gives %s gold per second" % _n(Config.MINE_GOLD_RATE))
			"trader":
				f.append("Packs %s goods per second into loads of up to %d for the trade caravans" % [_n(Config.MARKET["pack_rate"]), int(Config.MARKET["load"])])
				f.append("Without one the market only sells to you")
				f.append("Every %s min of his time there he brings a new relic for sale (%d gold); one not bought by then is gone" % [_n(float(Config.MARKET["relic_after"]) / 60.0), int(Config.MARKET["relic_gold"])])
		out.append({"name": c.display_name, "art": "unit_" + role, "text": c.description, "facts": f})
	return out


static func _hero() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var h := HeroData.instance()
	var top := h.max_level - 1
	var f := PackedStringArray()
	f.append("HP %s · sword damage %s (level 1 to %d)" % [_span(h.hp_at(0), h.hp_at(top)), _span(h.damage_at(0), h.damage_at(top)), h.max_level])
	f.append("A blow every %s s · speed %s tiles/s" % [_n(h.attack_cooldown), _n(h.speed)])
	f.append("Levels are bought with her own XP: %d XP for level 2, up to %d for level %d" % [h.level_cost(0), h.level_cost(top - 1), h.max_level])
	f.append("Idle in the village centre she heals %s HP per second" % _n(h.rest_regen))
	f.append("Resting in the town hall (Rest mode): %s %% of her max HP per second, at least %s (not while it is devastated)" % [_n(h.hall_regen_share * 100.0), _n(h.hall_regen_min)])
	f.append("Downed: she loses her unspent XP (never her levels) and is back when the wave is over")
	out.append({"name": h.display_name, "art": "unit_hero",
		"text": "Your champion: she fights with a sword and can do a little of every villager's job. She eats nothing and needs no hut. Tap her in the top bar to give her orders.",
		"facts": f})
	for i in Hero.MODE_NAMES.size():
		var name := "Mode: %s" % Hero.MODE_NAMES[i]
		if i == Hero.Mode.SUPPORT:
			name += " (co-op)"
		out.append({"name": name, "art": Hero.MODE_ICONS[i], "text": Hud.HERO_MODE_HINTS[i], "facts": PackedStringArray()})
	var xp := PackedStringArray()
	for a: HeroData.XpAction in HeroData.XpAction.values():
		xp.append("%s XP %s" % [_n(h.xp_for(a)), XP_WORDS.get(a, HeroData.xp_id(a))])
	xp.append("Below %d %% of her HP, a fight's XP grows, up to %s times as much near death" % [roundi(h.low_hp_xp_below * 100.0), str(h.low_hp_xp_top)])
	xp.append("A shrine's blessing: %s XP" % _range(TreasureData.find(&"shrine").loot_range(TreasureLoot.Kind.HERO_XP)))
	xp.append("Training a unit earns nothing: she passes her XP on")
	out.append({"name": "Earning XP", "art": "icon_xp", "text": "Everything the hero does earns XP, except training.", "facts": xp})
	return out


static func _places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var scale_top: float = Config.TREASURE_TIER_SCALE[-1]
	for kind in TreasureData.ids():
		var t := TreasureData.find(kind)
		if t.campaign:
			continue
		var f := PackedStringArray()
		f.append("Found %s" % _zones_text(t.zones))
		var r := PackedStringArray()
		for l in t.loot:
			r.append("%s %s" % [_range(l.amount), "XP for the hero" if l.kind == TreasureLoot.Kind.HERO_XP else l.key()])
		f.append("Holds %s (farther from the village: up to x%s)" % [", ".join(r), _n(scale_top)])
		if t.may_hold_relic:
			f.append("May hold a relic instead")
		f.append("The hero loots it in Explore mode: %s s, and the reward is paid when she's home" % _n(t.loot_time))
		out.append({"name": t.display_name, "art": String(kind), "text": t.description, "facts": f})
	out.append({"name": "Relics", "art": Config.relic_icon(RelicData.ids()[0]),
		"text": "Rare finds in some treasures and lairs, and at the marketplace. Every relic is on the Relics page.",
		"facts": PackedStringArray(["At most %d in a map's treasures" % Config.RELIC_MAX, "A cleared lair's loot: a relic %d %% of the time" % roundi(Config.LAIR_RELIC_CHANCE * 100.0)])})
	var camp := PackedStringArray()
	for i in Config.CAMP_MONSTERS.size():
		if Config.CAMP_CHANCE[i] <= 0.0:
			continue
		camp.append("Tier %d treasures (%d %% of them): %s" % [i + 1, roundi(Config.CAMP_CHANCE[i] * 100.0), _kind_names(Config.CAMP_MONSTERS[i])])
	camp.append("Its monsters have %d %% more HP than wave enemies" % roundi((Config.CAMP_HP_SCALE - 1.0) * 100.0))
	camp.append("Killed monsters stay dead, so a failed attack isn't wasted")
	out.append({"name": "Monster camp", "art": "camp",
		"text": "Neutral monsters guarding a far treasure. They fight whoever comes within %s tiles and never follow farther than %s. Cleared only on your order: Attack with the hero, from the camp's panel." % [_n(Config.CAMP_AGGRO), _n(Config.CAMP_LEASH)],
		"facts": camp})
	var lair := PackedStringArray()
	lair.append("The first wakes at wave %d, then one more every %d waves" % [Config.LAIR_FROM_WAVE, Config.LAIR_EVERY])
	for zone: String in Config.LAIRS:
		var th := LairThemeData.find(StringName(Config.LAIRS[zone]))
		lair.append("%s, %s: sends %s" % [th.display_name.capitalize(), LAIR_ZONE_WORDS.get(zone, zone), _kinds_plural(th.kinds)])
	var loot := PackedStringArray()
	for res: Economy.Res in Config.LAIR_LOOT:
		var r: Vector2i = Config.LAIR_LOOT[res]
		loot.append("%s %s" % [_span(r.x, r.y), Economy.id(res)])
	lair.append("Cleared: %s (more in later waves), sometimes a relic; then it sleeps %d waves" % [", ".join(loot), Config.LAIR_QUIET_WAVES])
	out.append({"name": "Monster lair", "art": "lair_cave",
		"text": "A den of monsters. Awake, it sends enemies out with every wave, and guards stand by it. The hero can clear it (Attack with the hero).",
		"facts": lair})
	out.append({"name": "Mine", "art": "mine",
		"text": "A gold mine at the edge of the mountains, with a road to it. Whoever walks up to one first unlocks the miner for every village. One miner works it at a time.",
		"facts": PackedStringArray(["%s gold per second while a miner works it" % _n(Config.MINE_GOLD_RATE)])})
	var tower_cost: Dictionary = Config.BUILDINGS["tower"]["cost"]
	var restore := {}
	for res: String in tower_cost:
		restore[res] = roundi(tower_cost[res] * Config.REPAIR_SHARE)
	out.append({"name": "Ruined watchtower", "art": "watchtower_ruin",
		"text": "An old watchtower, fallen apart. Only the hero can claim it (Explore mode); then a builder restores it, and it's yours.",
		"facts": PackedStringArray(["Claiming takes %s s" % _n(Config.RUIN_CLAIM_TIME), "Restoring costs %s (half a watchtower)" % Config.cost_text(restore)])})
	for id in UnlockSiteData.ids():
		var kind := String(id)
		var s := UnlockSiteData.find(id)
		var art := kind if ResourceLoader.exists("res://art/%s.svg" % kind) else kind + "_ruin"
		out.append({"name": s.display_name, "art": art, "text": s.rumour,
			"facts": PackedStringArray([
				"Awakens at wave %d" % s.wave,
				"The hero unlocks the %s there for every village (Explore mode, %s s)" % [Game.kind_name(s.unlocks).to_lower(), _n(s.visit_time)],
			])})
	return out


## One entry per damage category (DamageCategoryData): who deals it (units,
## elementals, the hero, enemies) and which enemies take more or less of it.
static func _damage() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Damage.Category in Damage.Category.values():
		var info := DamageCategoryData.of(c)
		var f := PackedStringArray()
		var ours := PackedStringArray()
		if HeroData.instance().category == c:
			ours.append("the hero's sword")
		for kind in MilitaryData.ids():
			var m := MilitaryData.find(kind)
			if m.role != MilitaryData.Role.HEALER and m.attack != &"" and AttackData.find(m.attack).category == c:
				ours.append(m.display_name.to_lower() + (" (counter-strike)" if m.role == MilitaryData.Role.SUPPORT else ""))
		for s in SummonData.ids():
			if SummonData.find(s).category == c:
				ours.append(_plural(SummonData.find(s).display_name.to_lower()))
		if not ours.is_empty():
			f.append("Ours: " + ", ".join(ours))
		var theirs := PackedStringArray()
		var others := PackedStringArray()
		for kind: String in Config.ENEMIES:
			var e: Dictionary = Config.ENEMIES[kind]
			if not e.get("library", true):
				continue
			var theirs_c := Damage.legacy(e.get("attack_category", "melee"))
			var hurts := float(e["damage"]) > 0.0 or e.has("attack_category")
			if theirs_c == c and hurts:
				theirs.append(str(e.get("library_name", e["name"])).to_lower())
			elif theirs_c == Damage.Category.MAGICAL and c == Damage.Category.MELEE:  # (the spells; an archer's arrows are under Projectile)
				others.append(str(e.get("library_name", e["name"])).to_lower() + "'s")
		if c == Damage.Category.MELEE and not theirs.is_empty():
			f.append("Enemies: every blow%s" % (" (not the %s spells)" % " or ".join(others) if not others.is_empty() else ""))
		elif not theirs.is_empty():
			f.append("Enemies: the " + ", the ".join(theirs))
		var more := PackedStringArray()
		var less := PackedStringArray()
		for kind: String in Config.ENEMIES:
			var e: Dictionary = Config.ENEMIES[kind]
			var k := float(e.get("resist", {}).get(Damage.id(c), 1.0))
			if not e.get("library", true) or is_equal_approx(k, 1.0):
				continue
			var line := "%s x%s" % [e.get("library_name", e["name"]), _n(k)]
			if k > 1.0:
				more.append(line)
			else:
				less.append(line)
		if not more.is_empty():
			f.append("Hurts more: " + ", ".join(more))
		if not less.is_empty():
			f.append("Hurts less: " + ", ".join(less))
		if c == Damage.Category.HOLY:
			f.append("Whatever a necromancer raised, and undead spiders, take x%s more on top" % _n(Config.ENEMIES["necromancer"]["raised_holy"]))
		if c == Damage.Category.POISON:
			f.append("Whatever a necromancer raised, and undead spiders, take x%s of it" % _n(Config.ENEMIES["necromancer"]["raised_poison"]))
		if c == Damage.Category.PURE:
			f.append("Nothing resists it")
		elif more.is_empty() and less.is_empty() and c != Damage.Category.HOLY:
			f.append("Every enemy takes it in full")
		out.append({"name": info.display_name, "art": info.art, "text": info.description, "facts": f})
	out.append_array(_defenses())
	return out


## The defence classes (DefenseClassData): what each building takes of
## each damage category, and which buildings are in it.
static func _defenses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in DefenseClassData.ids():
		var c := DefenseClassData.find(d)
		var takes := PackedStringArray()
		for cat: Damage.Category in Damage.Category.values():
			var k := c.resist.factor(cat)
			if not is_equal_approx(k, 1.0):
				takes.append("%s x%s" % [DamageCategoryData.of(cat).display_name.to_lower(), _n(k)])
		var names := PackedStringArray()
		for kind: String in Config.BUILDINGS:
			if Config.BUILDINGS[kind]["defense"] == d:
				names.append(str(Config.BUILDINGS[kind]["name"]).to_lower())
		var mats := PackedStringArray()
		for m in PieceMaterialData.ids():
			if PieceMaterialData.find(m).defense == d:
				mats.append(PieceMaterialData.find(m).display_name.to_lower())
		var f := PackedStringArray(["Takes %s; everything else in full" % ", ".join(takes)])
		if not mats.is_empty():
			f.append("Walls, gates and wall towers of %s" % ", ".join(mats))
		if not names.is_empty():
			f.append("Buildings: %s" % ", ".join(names))
		f.append("Multiplies an enemy's own strength against buildings")
		out.append({"name": c.display_name, "art": c.art, "text": c.description, "facts": f})
	return out


static func _zones_text(zones: Array) -> String:
	if zones.is_empty():
		return "anywhere"
	var w := PackedStringArray()
	for z: String in zones:
		match z:
			"beach":
				w.append("on beaches")
			"hills":
				w.append("in the hills")
			_:
				w.append("in the " + ZoneData.find(z).display_name.to_lower() if ZoneData.exists(z) else z)
	return ", ".join(w)


## Kinds as words: ["goblin", "goblin", "orc"] -> "2 goblins, orc".
static func _kind_names(kinds: Array) -> String:
	var counts := {}
	var order: Array[String] = []
	for k: String in kinds:
		if not counts.has(k):
			order.append(k)
		counts[k] = counts.get(k, 0) + 1
	var w := PackedStringArray()
	for k in order:
		var n: int = counts[k]
		var name := str(Config.ENEMIES[k]["name"]).to_lower()
		w.append(name if n == 1 else "%d %s" % [n, _plural(name)])
	return ", ".join(w)


## Kinds in general: ["orc", "gargoyle"] -> "orcs and gargoyles".
static func _kinds_plural(kinds: Array) -> String:
	var w := PackedStringArray()
	for k: String in kinds:
		w.append(_plural(str(Config.ENEMIES[k]["name"]).to_lower()))
	if w.size() < 2:
		return ", ".join(w)
	return ", ".join(w.slice(0, -1)) + " and " + w[-1]


static func _plural(word: String) -> String:
	return word + ("es" if word.ends_with("ch") else "s")


## A number without needless decimals: 1, 0.45, 2.5.
static func _n(v: float) -> String:
	var s := "%.2f" % v
	return s.rstrip("0").rstrip(".")


static func _span(a: float, b: float) -> String:
	return _n(a) if is_equal_approx(a, b) else "%s to %s" % [_n(a), _n(b)]


static func _range(r: Vector2i) -> String:
	return _span(float(r.x), float(r.y))
