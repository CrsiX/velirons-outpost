class_name SummonData
extends Resource
## One kind of summon (Summon; docs/military-design.md):
## earth, fire, a druid's thornling. A summoner names it by its id
## (SummonerData.summon), and saves and the co-op messages do too. What every kind shares
## is in config.gd (SUMMON_*). Values in data/summons/<id>.tres: the numbers of
## every table are in data/, single tunable values in config.gd. Never written
## at runtime.

## What the player calls it ("Earth Elemental").
@export var display_name := ""
## Its art.
@export var art := ""
## Its max HP, times its summoner's summon_hp.
@export var hp := 0.0
## Its blow's damage, times its summoner's summon_damage.
@export var damage := 0.0
## Walking speed, in tiles per second.
@export var speed := 0.0
## Share of the damage it deals that it loses itself, as HP.
@export var self_damage := 0.0
## It hovers: it can reach flyers, and is drawn flickering above the ground.
@export var hover := false
## What its blows do.
@export var category := Damage.Category.PURE
## Share of its max HP it heals per second while idle (no target, and
## SUMMON_REGEN_DELAY seconds since its last blow or hurt); 0: none.
@export var regen := 0.0
## Killed, it bursts: this x its blow's damage, of its own category, to every
## enemy within explode_radius tiles (flyers too, not divers); 0: it doesn't.
## Dismissed (its summoner withdrawn, downed, specialised) it doesn't.
@export var explode := 0.0
## Tiles its burst reaches.
@export var explode_radius := 0.0
## Its blows root (the summoner's "root" seconds); a rooted enemy then can't
## be rooted again for this many seconds (Summon._strike passes it to Enemy.root).
@export var root_immunity := 0.0
## Its rule under Better targeting (Targeting; docs/advancements-design.md §5).
@export_enum("default", "weakest", "strongest", "fastest", "group", "pushable", "unholy", "support") var targeting_better := "default"

static var _table: DataTable


## The table of every summon (data/summons/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/summons")
	return _table


## Summon `id`'s data, null if there is no such summon.
static func find(id: StringName) -> SummonData:
	return table().find(id) as SummonData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every summon's id, by id.
static func ids() -> Array[StringName]:
	return table().ids()
