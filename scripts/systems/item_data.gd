class_name ItemData
extends Resource
## One piece of the hero's equipment (docs/items-design.md §3, §6; Hero's
## equipment section, Armoury). Values in data/items/<id>.tres: the numbers of
## every table are in data/, single tunable values in config.gd. Never written
## at runtime. Item ids stay strings in saves, commands, the network, the
## market and scenarios. Equipment works only while worn; it is never a relic
## (docs/items-design.md §2).
## Effects are modifiers, never flat stats, so they hold at every level. Every
## effect is read through the hero by its field name (Hero.eq, eq_flag,
## worn_with, eq_resist, eq_block), never by checking an item's id; a field at
## its default is no effect.

## The hero's four slots, one item in each (Config.ITEM_SLOT_NAMES).
enum Slot { WEAPON, ARMOUR, ACCESSORY, MOVEMENT }

@export var display_name := ""
## The library's and the armoury's text; no numbers.
@export var description := ""
@export var slot := Slot.WEAPON
## Its place in lists (the library, the armoury, the pick pool of ItemDrops).
@export var order := 0
## Its slot's default: what an empty slot holds, exactly the plain hero. It has
## no effect and is never an item in the armoury, given or sold.
@export var slot_default := false
## A campaign item (docs/items-design.md §5): only a scenario gives it, kept in
## Village.items; never worn, never in the armoury, a random source, a market,
## a sale or a map file (ItemData.ordinary).
@export var campaign := false
## The small effect a weapon's blow leaves where it lands (a Burst kind;
## HeroLook.blow_fx); "": none (the plain longsword, as no soldier's strike).
@export var blow_fx := ""

@export_group("Factors")
## Factors (x; worn items' factors multiply, and with every other source; 1: no change).
## Her blows' damage.
@export var damage := 1.0
## Time between her blows.
@export var cooldown := 1.0
## Her blade's reach.
@export var reach := 1.0
## Her walking speed.
@export var speed := 1.0
## Damage she takes.
@export var taken := 1.0
## Damage flyers deal her.
@export var flyer_taken := 1.0
## What she carries gathering.
@export var gather := 1.0
## Her building speed.
@export var build := 1.0
## XP she earns.
@export var xp := 1.0
## How far she sees exploring.
@export var explore := 1.0

@export_group("Effects")
## Damage taken by category; null: as without it.
@export var resist: Resistances = null
## The chance a hit of a category is blocked whole; null: none.
@export var block: BlockChances = null
## A weapon's attack (an AttackData id in data/attacks/): its category replaces
## her sword's, a projectile makes her a thrower (from `throw_range` tiles); "": her sword's.
@export var attack: StringName = &""
## Tiles she throws from (a weapon whose attack has a projectile).
@export var throw_range := 0.0
## Her blade reaches flyers (as the halberdier's).
@export var hits_flyers := false
## A burning blade: reaches a siren in water (Enemy.melee_ok).
@export var flame := false
## A poison dose with each blow, its first tick this share of the hit.
@export var poison := 0.0
## Heals her this share of the damage dealt.
@export var lifesteal := 0.0
## The enemy behind the target (on the line from her through it, within
## `behind_reach` of the spot a tile beyond) takes this share of the blow too.
@export var behind_share := 0.0
@export var behind_reach := 0.0
## Every enemy within this many tiles takes `circle_share` x her blow (the
## target too); she still picks where to stand.
@export var circle_radius := 0.0
@export var circle_share := 0.0
## Her blade keeps its own reach against one on deep water (no
## AQUA_MELEE_REACH from the shore): such a one is no target unless in that
## reach (feather boots: she walks out to it).
@export var no_shore_reach := false
## Share of a melee hit's damage dealt back to the attacker (pure).
@export var thorns := 0.0
## A net thrown at her target on its own, every `net_cooldown` s, at up to
## `net_range` tiles: it can't move or attack for `net_time` s (Enemy.net);
## never at water-only kinds, "pin_proof" ones or named ones. 0: no net.
@export var net_cooldown := 0.0
@export var net_range := 0.0
@export var net_time := 0.0
## Ghosts within this many tiles of her are revealed.
@export var ghost_light := 0.0
## Crosses forest, deep water and walls (Pathing.free_path), no ground slows
## her, deep water doesn't drown her.
@export var free_walk := false
## Nothing moves or holds her (Unit.immovable): songs, grapples, roots, nets;
## terrain still slows her.
@export var immovable := false

static var _table: DataTable
static var _blank: ItemData
static var _defaults: Dictionary[Slot, String] = {}


## The table of every item (data/items/), in `order`.
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/items")
	return _table


## Item `id`'s data, null if there is no such item.
static func find(id: StringName) -> ItemData:
	return table().find(id) as ItemData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every item's id, in order (defaults and campaign items too).
static func ids() -> Array[String]:
	var out: Array[String] = []
	for id in table().ids():
		out.append(String(id))
	return out


## The default item of `slot` (slot_default): what an empty slot holds.
static func default_id(s: Slot) -> String:
	if _defaults.is_empty():
		for id in ids():
			var it := find(id)
			if it.slot_default:
				assert(not _defaults.has(it.slot), "ItemData: two defaults for slot %d" % it.slot)
				_defaults[it.slot] = id
	return _defaults[s]


## Can a game hand `id` out, sell or trade it: an item that is neither a
## slot's default nor a campaign item.
static func ordinary(id: String) -> bool:
	var it := find(id)
	return it != null and not it.slot_default and not it.campaign


## Is `id` a campaign item (the First King's Hand)?
static func is_campaign(id: String) -> bool:
	var it := find(id)
	return it != null and it.campaign


## Item `id`'s name, or the id itself if there is no such item.
static func name_of(id: String) -> String:
	var it := find(id)
	return it.display_name if it != null else id


## A slot's id ("weapon"): its colour ring's name in the art, the library's tab.
static func slot_id(s: Slot) -> String:
	return String(Slot.keys()[s]).to_lower()


## The default (neutral) value of field `field`: no effect.
static func neutral(field: StringName) -> Variant:
	if _blank == null:
		_blank = ItemData.new()
	assert(field in _blank, "ItemData has no field %s" % field)
	return _blank.get(field)


## Does it have effect `field` (that field set to anything but its default)?
func has_effect(field: StringName) -> bool:
	return get(field) != neutral(field)
