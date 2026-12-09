class_name AdvancementData
extends Resource
## One advancement, researched at the town hall (docs/advancements-design.md;
## Research). Values in data/advancements/<id>.tres: the numbers of every table
## are in data/, single tunable values in config.gd. Never written at runtime.
## Conditions must all hold; effects are read where they apply through Village's
## helpers: a summed share by its field name (Village.adv_bonus, as
## Village.relic_bonus for relics), the rest through Research.first_with. Never
## by checking an advancement's id.

## The categories, in the research dialog's tab order: only a grouping, never a
## rule (docs/advancements-design.md §8); names in Config.ADVANCEMENT_CATEGORIES,
## ids (category_id) name their emblems (tools/art/icons.py).
enum Category { ARMS, STRONGHOLD, HEARTH, FRONTIER }

@export var display_name := ""
@export var description := ""
## 1 or 2: the town hall level it needs is Config.ADVANCEMENT_TIERS[tier].
@export var tier := 0
@export var category := Category.ARMS
## Paid when the research starts; the same share of each back on cancelling.
@export var cost: Cost = Cost.new()
## Research seconds.
@export var time := 0.0
## Its place in lists (the library, the dialog's tree, Research.offered).
@export var order := 0

@export_group("Conditions")
## The wave reached (0: none).
@export var wave := 0
## Advancement ids it needs; naming both halves of an exclusive pair needs either.
@export var needs: Array[String] = []
## A statistics key of this game (one ending in ".*": the sum of every key under
## it, "lost.*"), how much of it and the text shown; "": no deed.
@export var deed_stat := ""
@export var deed_count := 0
@export var deed_text := ""
## Only with several villages.
@export var coop := false
## The other half of an exclusive pair (researching one locks the other for
## good); "": none.
@export var excludes := ""

@export_group("Effects")
## Walls, gates, wall towers and watchtowers go to this level (0: no change).
@export var max_piece_level := 0
## "better" (a rule per unit kind: MilitaryData.targeting_better) or "manual" (a switch per tower).
@export var targeting := ""
## Every unit's attack, cast, summon and heal timers this share faster.
@export var attack_rate := 0.0
## Villagers of these roles (civilian ids) walk this share faster.
@export var walk: Dictionary[String, float] = {}
## Every villager's max HP this share more (1.0: double); never the hero's.
## Current HP stays: they heal the rest at home.
@export var civilian_hp := 0.0
## Unit level-ups cost this share less gold and training XP.
@export var drill := 0.0
## Gold per kill this share more (at least +1).
@export var kill_gold := 0.0
## A corpse brought home (GatherJob) gives this share more gold / food, at
## least 1 more where it gives any.
@export var corpse_gold := 0.0
@export var corpse_food := 0.0
## See the other villages' surveillance (one way).
@export var shared_vision := false
## Melee units' and the hero's sword blows: this chance of a blow this many
## times as strong.
@export var crit_chance := 0.0
@export var crit_factor := 0.0
## Every unit's damage this share more.
@export var damage := 0.0
## Builders and the hero build this share faster.
@export var build_speed := 0.0
## Repairs cost this share less building material.
@export var repair_cost := 0.0
## Specialising costs this share less gold.
@export var branch_cost := 0.0
## Recruiting military units costs this share less gold.
@export var recruit_cost := 0.0
## The marketplace may have this many more trade caravans on the road.
@export var caravans := 0
## The guild tax this share lower (adds to a Toll charter).
@export var tax := 0.0
## Enemy kinds: only these notice the village's own trade caravans
## (TradeCaravan.noticed_by); the rest don't hold them at the market, turn them
## back or go for them. Accidental harm (cleave, splash, blasts) still hits them.
@export var camouflage: Array[StringName] = []
## Towers (watchtowers, wall towers, the town hall's post) reach this share
## farther; adds to the relics' tower_range.
@export var tower_range := 0.0
## The town hall houses one villager (huts are filled first); a devastated hall
## kills its resident and houses nobody.
@export var hall_home := false
## (Co-op) the town hall's level from which it is open (0: never): the hero
## takes the shortest way between villages through two open halls
## (Village.hall_open, Hero._walk_home); a hall is open at this level or higher,
## not devastated, in a standing village that researched it, and only while her
## own village's is.
@export var hall_passage := 0
## A melee blow (category melee) on a standing barrier (wall, gate or wall
## tower) has this chance to cost its attacker this share of its max HP (pure;
## BarrierPart.strike_back). A kill counts for the village under kill_by.fortifications.
@export var spikes_chance := 0.0
@export var spikes_share := 0.0
## Each forester trip has this chance to carry this much more building material.
@export var extra_wood_chance := 0.0
@export var extra_wood_amount := 0
## Farms yield this share more (adds to the ground's bonus and a Harvest idol:
## Farm.rate).
@export var food := 0.0
## Everyone who flees (Civilian.flee_radius, clear_radius) runs from enemies
## only this close (EVADE_RADIUS x this) and is clear at FLEE_CLEAR_RADIUS x
## this (0: no change); planning around camps keeps EVADE_RADIUS.
@export var flee_radius := 0.0

static var _table: DataTable
static var _blank: AdvancementData


## The table of every advancement (data/advancements/), in `order`.
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/advancements")
	return _table


## Advancement `id`'s data, null if there is no such advancement.
static func find(id: StringName) -> AdvancementData:
	return table().find(id) as AdvancementData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every advancement's id, in order.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for id in table().ids():
		out.append(String(id))
	return out


## A category's id ("arms"): its emblem's name (Config.advancement_category_icon).
static func category_id(c: Category) -> String:
	return String(Category.keys()[c]).to_lower()


## Is `effect` a summed share (a float field of the Effects group)?
## (Research.bonus checks the names it gets.)
static func is_effect(effect: StringName) -> bool:
	return _default(effect) is float and effect != &"time"


## Is `effect` one of its fields? (Research.first_with checks the names it gets.)
static func is_field(effect: StringName) -> bool:
	return effect in _blank_data()


## Does it have effect `effect` (its field set to anything but the default)?
func has_effect(effect: StringName) -> bool:
	return get(effect) != _default(effect)


## Is it the marketplace's (a caravans, tax or camouflage effect)? Offered only
## where a marketplace can be built (Research.offered).
func is_market() -> bool:
	return caravans != 0 or tax != 0.0 or not camouflage.is_empty()


static func _default(field: StringName) -> Variant:
	return _blank_data().get(field)


static func _blank_data() -> AdvancementData:
	if _blank == null:
		_blank = AdvancementData.new()
	return _blank
