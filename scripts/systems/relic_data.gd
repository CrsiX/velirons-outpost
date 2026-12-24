class_name RelicData
extends Resource
## One kind of relic (docs/items-design.md §7; Relics). Values in
## data/relics/<id>.tres: the numbers of every table are in data/, single
## tunable values in config.gd. Never written at runtime.
## An effect is a share; 0 for none. Every effect is read by its field name
## through Relics.bonus (village-wide) or Relics.map_bonus (map-wide), never by
## checking a relic's id.

## Village-wide: for the village that has it; map-wide: for every village or
## every enemy on the map while any standing village has one.
enum Reach { VILLAGE, MAP }

@export var display_name := ""
## A lower-case phrase without a full stop ("Found the X: ...!"); rows and
## facts show it through Relics.capitalised / Relics.sentence.
@export var description := ""
@export var reach := Reach.VILLAGE
## Only comes in games of two villages or more.
@export var coop := false
## Its place in lists (the library, the pick pool).
@export var order := 0

@export_group("Effects")
## Towers (and the town hall) reach this share farther.
@export var tower_range := 0.0
## Downed units come back this share sooner (negative: less time).
@export var revive := 0.0
## HP per second more for the hero healing at home (centre or hall).
@export var hero_rest := 0.0
## Farms yield this share more.
@export var food := 0.0
## Foresters chop this share faster (they carry no more).
@export var chop := 0.0
## Repairs cost this share less (with Cheaper repairs).
@export var repair_cost := 0.0
## Gold per kill this share more, at least 1 (with Skilled looting).
@export var kill_gold := 0.0
## Units in a tower (the town hall's post too) attack this share faster.
@export var tower_attack := 0.0
## Above 0: places not found yet show as a rumour ("?") on the tactical map.
@export var chart := 0.0
## The marketplace's tax is this share lower.
@export var tax := 0.0
## Corpses nearest this village rot this share later.
@export var corpse_life := 0.0
## (Map-wide) undead enemies take this share more holy damage.
@export var sun_holy := 0.0
## (Map-wide) the tax on help sent between villages is this share lower.
@export var help_tax := 0.0
## (Map-wide) a siren's and an octopus's dive when hurt is this share shorter.
@export var dive := 0.0

static var _table: DataTable
static var _blank: RelicData


## The table of every relic (data/relics/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/relics")
	return _table


## Relic `id`'s data, null if there is no such relic.
static func find(id: StringName) -> RelicData:
	return table().find(id) as RelicData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every relic's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## Is `effect` one of the effect fields? (Relics.bonus checks the names it gets.)
static func is_effect(effect: StringName) -> bool:
	if _blank == null:
		_blank = RelicData.new()
	return _blank.get(effect) is float
