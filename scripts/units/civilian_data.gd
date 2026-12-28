class_name CivilianData
extends Resource
## One villager role (Civilian.role; docs/village-design.md): what it costs,
## how fast it walks, where it works. The id ("farmer") is what saves,
## commands, scenarios and the statistics name, and its art (unit_<id>).
## Values in data/civilians/<id>.tres: the numbers of every table are in
## data/, single tunable values in config.gd (the role's rests and work times,
## CIVILIAN_HP). Never written at runtime.
## Each role names the script its villager is made of (`script_class`), so
## adding a role is adding a file.

## The roles code means as that one: the HUD warns when nobody is there to
## build or to farm, and the miner works a mine, a map object and not a
## building, so its `works_at` is empty.
const BUILDER := &"builder"
const FARMER := &"farmer"
const MINER := &"miner"

## What the player calls it ("Farmer").
@export var display_name := ""
## The line in the dock and the library.
@export_multiline var description := ""
## The line under it in the dock: what the village's villagers of this role
## are doing ("": none). {idle} and {working} are how many of them are
## without and with a workplace, {corpses} how many corpses lie around
## (VillagePage fills them in).
@export var dock_status := ""
## The script its villager is made of (a Civilian subclass; farmer.tres names
## farmer.gd). Roles that only live at home share Resident. world_bot checks
## every role's.
@export var script_class: Script = null
## What recruiting one costs.
@export var cost: Cost = Cost.new()
## Walking speed, in tiles per second.
@export var speed := 0.0
## Whether the player can recruit it; story roles (Pell, Wenna, the priests,
## Fiona) only come with their scenarios.
@export var recruitable := false
## At most this many per village (0: no limit).
@export var max_count := 0
## The building kind it works at (a BuildingData id in data/buildings/; "" none): new ones
## go straight to a vacant one (Population, Workplace).
@export var works_at := &""
## A Resident's status at home ("praying for the dead"; "" for "at home").
@export var stays_home := ""
## It has to be found first (docs/village-design.md): the miner, unlocked
## for every village when someone first walks up to a mine.
@export var locked := false
## Why a locked role can't be recruited yet: what the player has to do first.
## Never empty for a locked role (world_bot checks it): "" means no refusal
## (Population.recruit_error).
@export var locked_hint := ""
## Its work needs the fog (the explorer): a game without fog
## (Game.disable_fog) starts without this role's starting villagers.
@export var needs_fog := false
## Its place in lists (the dock, the library, the villager list).
@export var order := 0

static var _table: DataTable


## The table of every role (data/civilians/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/civilians")
	return _table


## Role `id`'s data, null if there is no such role.
static func find(id: StringName) -> CivilianData:
	return table().find(id) as CivilianData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every role's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## The role that works at buildings of `kind` ("" if none).
static func worker_role(kind: StringName) -> StringName:
	for id in ids():
		if find(id).works_at == kind and kind != &"":
			return id
	return &""


## A new villager of this role (not yet set up).
func new_civilian() -> Civilian:
	return script_class.new() as Civilian
