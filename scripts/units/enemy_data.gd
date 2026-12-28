class_name EnemyData
extends Resource
## One enemy kind (Enemy; docs/enemies-design.md): goblin, orc, witch, the
## water monsters, the Dread Legion, ... The id ("goblin") is what saves, the
## co-op messages, scenarios (wave kinds, `rotate_kinds`), lair themes, the
## statistics and the library name, and its sprites are unit_<art> and
## corpse_<art>. A kind whose behaviour has numbers of its own is a subclass
## (scripts/units/enemies/*_data.gd: WitchData, GhoulData, SlimeData,
## MountedData, ...). Values in data/enemies/<id>.tres: the numbers of every
## table are in data/, single tunable values in config.gd (WAVE_*, LURK_*,
## AQUA_*, POISON_*, ...). Never written at runtime: per-enemy values live on
## the Enemy.
##
## Difficulty scales strength and loot only, never cooldowns or ranges: read
## those through the scaled_* getters (Settings.enemy_multiplier; a scenario's
## EnemyScale), every other field as it is.
##
## Any enemy that gets into the village burns the nearest intact hut, on every
## difficulty (the villager living there, if any, dies with it), except rats
## (they eat food), thieves (they steal gold), vampire bats (they turn back at
## the gate), kinds with a `raid` (maul), and kinds with a `raid_chance` roll
## for it. A held wall loses no hut to ground enemies
## (docs/enemies-design.md §9): only through a breach does anything on foot
## get in to burn one.

## How it gets into a village (`entry`).
enum Entry {
	## It breaks in: near the village it follows the siege field to the
	## cheapest way in and breaks barriers on the way.
	SIEGE,
	## An intact gate holds it a while, then it gets through
	## (docs/siege-design.md §5.1).
	SLIP,
	## It never moves into a village by itself.
	NONE,
}
## Where it can live (`habitat`).
enum Habitat {
	## Land only.
	LAND,
	## Roads and water: deep, shallow, fords, bridges; it leaves the water
	## only onto a road.
	AMPHIBIAN,
	## Deep water only.
	WATER,
}

## Ids that code means as that one kind: a battlefield's fallen are skeletons,
## a scripted wave's `rat_packs` are rats, and vultures come on top of a wave.
const RAT := &"rat"
const SKELETON := &"skeleton"
const VULTURE := &"vulture"

## What it does besides walking to a gate: the script of its behaviour
## (scripts/units/enemies/*_behavior.gd, an EnemyBehavior subclass: melee
## fights defenders in its way and villagers in reach, the rest are the
## kind's own). Every kind names one; the sim_bot checks it. No default here:
## the plain kinds would then leave it out, and a save in the editor would
## strip it from their files.
@export var behavior: Script = null
## What the player calls it ("Goblin").
@export var display_name := ""
## Its name for many ("Wolves"; "": display_name + "s").
@export var plural := ""
## Its library entry's name ("": display_name; the big slime's is "Slime").
@export var library_name := ""
## One line for the library.
@export_multiline var description := ""
## Its sprites: unit_<art>, corpse_<art>.
@export var art := ""
## Its place in the library (within its family) and in lists of every kind.
@export var order := 0
## Its family (data/enemy_families/<id>.tres: what the player is told to
## expect; never a number). library_bot checks it exists.
@export var family: StringName = &""
## false: no library entry of its own (the smaller slimes, an egg, an arm).
@export var library := true
## It stands back and makes the others stronger or more dangerous: manual
## targeting's "support first" goes for it (hand-kept, docs/enemies-design.md §12).
@export var support := false
## Only in the campaign (the Dread Legion): never in the normal waves.
@export var campaign := false
## Released when it falls (the pale colour fades, a breath goes out): a Legion soldier.
@export var release := false
## A Dread Legion soldier: banners and commanders lead it, a Legion rider keeps
## near it, and a camp of only such is a Legion camp.
@export var legion := false
## Logged at Info when the first one of the game comes ("": nothing).
@export var first := ""
## The log's words when it gets into a village and burns nothing.
@export var gone := "melted away"

@export_group("Strength")
## Hit points (scaled_hp).
@export var hp := 0.0
## Tiles per second along the road (scaled_speed).
@export var speed := 0.0
## Close-combat damage per hit (scaled_damage; 0: never fights in melee).
@export var damage := 0.0
## Seconds between melee hits.
@export var attack_cooldown := 0.0
## What kind of damage its blows do.
@export var attack_category := Damage.Category.MELEE
## Its spells' damage (scaled_spell_damage): the witch's bolt, the
## leviathan's blast and the octopus's grip, per second for the last two.
@export var spell_damage := 0.0
## Damage taken by category (holy: docs/acolyte-design.md §3).
@export var resist: Resistances = Resistances.new()
## A poisoner's dose (a blow is a Poison dose; null: its blows aren't poison).
@export var poison: PoisonDose = null
## The hero's net never holds it: a boss (ItemData.net_cooldown).
@export var pin_proof := false
## Its hp is never scaled by difficulty or wave (the spider egg).
@export var fixed_hp := false

@export_group("Loot")
## Gold paid the moment it dies (scaled_gold_on_kill).
@export var gold_on_kill := 0
## What a gatherer gets for bringing its corpse home (scaled_collect).
@export var collect: Cost = Cost.new()

@export_group("Body")
## It leaves a corpse.
@export var corpse := true
## A necromancer can raise its corpse.
@export var revivable := true
## The Inquisitor hunts it, and holy damage hurts it more (everything a
## necromancer raises counts too).
@export var unholy := false
## Towers and fighters go for it only when nothing else is in reach.
@export var low_priority := false
## Villagers run from it.
@export var scares := true
## It flies: only ranged attacks and other flyers can go for it.
@export var flying := false
## It flies its own way, not along a road (Pathing.sky_path).
@export var own_way := false
## Its sprite while landed ("": its own).
@export var landed_art := ""
## No ground slows it.
@export var ethereal := false
## It floats, bobbing up and down over a shadow instead of walking.
@export var hover := false
## No warning light marks its road.
@export var no_warning := false
## It slithers: frames unit_<art>_slither_<n> (n < slither), one every
## slither_step tiles moved (0: it doesn't).
@export var slither := 0
@export var slither_step := 0.0
## Where its HP bar sits over its feet (pixels).
@export var hp_bar_y := -46.0

@export_group("Village")
## How it gets in (Entry).
@export var entry := Entry.SIEGE
## Damage factor against walls, gates and wall towers; 0: it can't hurt them
## and lurks outside until a breach (Config.LURK_*).
@export var siege := 0.0
## Lurking, it keeps out of the towers' reach.
@export var lurk_shy := false
## What it does inside instead of burning a hut: "maul" kills a villager in
## their hut ("": it burns one).
@export var raid := ""
## The chance it burns a hut at all once inside.
@export var raid_chance := 1.0

@export_group("Packs")
## It comes in packs of pack.x..pack.y (Waves groups a wave's ones, from one
## spawn, pack_gap s apart; zero: alone).
@export var pack := Vector2i.ZERO
@export var pack_gap := 0.0

@export_group("Mount")
## As a mount a scenario gives to a kind that doesn't ride by itself (a wave
## entry's "mount": a captain on a horse): its HP (unless the entry has
## "mount_hp") and its speed. How riders ride: the MOUNTED_* consts.
@export var ridden_hp := 0.0
@export var ridden_speed := 0.0
## Riding (MountedBehavior: a rider, or a captain or commander a scenario
## puts on a horse), it keeps within MOUNTED_ESCORT_RADIUS of the nearest
## Legion soldier on foot (while there is one).
@export var escort := false
## Running away (a captain, a downed king), its speed x this.
@export var retreat_speed := 1.0

@export_group("Legion")
## Every Legion soldier within banner_radius of it strikes and shoots
## 1 + banner_haste times as fast (Enemy.haste; several banners: one counts).
@export var banner_radius := 0.0
@export var banner_haste := 0.0
## Each blow also hits every other one of ours within cleave_radius of its
## target for cleave x the damage.
@export var cleave := 0.0
@export var cleave_radius := 0.0

@export_group("Water")
## Where it lives (Habitat).
@export var habitat := Habitat.LAND
## It can dive on deep tiles, untargetable while diving, down or surfacing.
@export var submerges := false
## Submerged whenever on deep water, surfaced everywhere else (the crab).
@export var auto_submerge := false
## The smallest water body it lives in: deep tiles, and its widest point in
## tiles (a one-tile river is 1).
@export var min_deep_tiles := 0
@export var min_width := 0
## How far from its water it threatens the land (wave eligibility,
## Config.AQUA_THREAT_RADIUS). 0 is no default: every kind whose wave mix
## needs water or whose behaviour is an AquaBehavior sets it (aqua_bot).
@export var reach := 0.0
## The log's line for the first one in a game ("": "A <name> comes out of
## the water!").
@export var aqua_first := ""
## The log level of that line (the octopus's is Important).
@export var aqua_first_level := EventLog.Level.INFO
## It dives for dive_time s after losing dive_loss of its max HP within dive_window s.
@export var dive_loss := 0.0
@export var dive_window := 0.0
@export var dive_time := 0.0
## Melee can't touch it while it stands in water (deep or shallow, a ford),
## except from inside a High Priest's aura.
@export var melee_proof_in_water := false

@export_group("Waves")
## Its share of the normal waves (null: none).
@export var wave_mix: WaveMix = null
## Packs of it that join a wave besides the mix (null: none).
@export var packs: PackSpawn = null

static var _table: DataTable


## The table of every enemy kind (data/enemies/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/enemies")
	return _table


## Kind `id`'s data, null if there is no such kind.
static func find(id: StringName) -> EnemyData:
	return table().find(id) as EnemyData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every kind's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()


## The kinds with a wave mix, in its order (WaveMix.order: the order the
## mix is worked out in).
static func wave_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in ids():
		if find(id).wave_mix != null:
			out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return find(a).wave_mix.order < find(b).wave_mix.order)
	return out


## The kinds that come in packs of their own (PackSpawn), in their order
## (PackSpawn.order: the order they are rolled in).
static func pack_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in ids():
		if find(id).packs != null:
			out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return find(a).packs.order < find(b).packs.order)
	return out


## A new behaviour of this kind (its enemy's `behavior`).
func make_behavior() -> EnemyBehavior:
	return behavior.new() as EnemyBehavior


## Its name for many ("Wolves").
func plural_name() -> String:
	return plural if plural != "" else display_name + "s"


## A kind that lurks: breaks in by the siege field but can't hurt a barrier,
## and isn't a flyer or a fleeing raised horse (Enemy.lurker adds "on foot now").
func is_lurker() -> bool:
	return entry == Entry.SIEGE and siege <= 0.0 and not flying and behavior != FleeBehavior


## Its library entry's name.
func library_title() -> String:
	return library_name if library_name != "" else display_name


## Its hit points on this difficulty (before the wave's growth).
func scaled_hp() -> float:
	return hp * Settings.enemy_multiplier(&"hp")


func scaled_speed() -> float:
	return speed * Settings.enemy_multiplier(&"speed")


func scaled_damage() -> float:
	return damage * Settings.enemy_multiplier(&"damage")


func scaled_spell_damage() -> float:
	return spell_damage * Settings.enemy_multiplier(&"spell_damage")


## Gold on kill on this difficulty: rounded, never below 1 unless it is 0.
func scaled_gold_on_kill() -> int:
	return scaled_loot(gold_on_kill, &"gold_on_kill")


## What its corpse brings on this difficulty: each amount rounded, never
## below 1 unless it is 0. A new Cost.
func scaled_collect() -> Cost:
	return Cost.make(scaled_loot(collect.gold, &"collect"), scaled_loot(collect.food, &"collect"), scaled_loot(collect.materials, &"collect"))


## A loot amount `v` scaled by the difficulty's factor for `field`.
static func scaled_loot(v: int, field: StringName) -> int:
	return 0 if v == 0 else maxi(1, roundi(v * Settings.enemy_multiplier(field)))
