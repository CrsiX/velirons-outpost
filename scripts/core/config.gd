class_name Config
extends RefCounted
## Every tunable number lives here so balancing is one-file work.
## Costs are dictionaries of resource -> amount ("gold", "food", "materials").

const MAP_SIZE := 75
const VILLAGE_CENTER := Vector2i(MAP_SIZE / 2, MAP_SIZE / 2)
const VILLAGE_HALF := 3  # tiles from the village centre to its walls (the 7x7 block)
const VILLAGE_ORIGIN := VILLAGE_CENTER - Vector2i(VILLAGE_HALF, VILLAGE_HALF)  # top-left tile of the walled village

# --- co-op (docs/multiplayer-design.md) ---------------------------------------------------
const MAX_PLAYERS := 8
const WAVE_EXTRA_PER_PLAYER := 0.25  # extra enemies: this x one village's wave, per player
const CARAVAN_SPEED := 1.4  # tiles per second
const VILLAGE_NAMES: Array[String] = ["Veliron's Outpost", "Rivermoor", "Eastwatch", "Ashford", "Greyholt", "Thornvale", "Kestrel Keep", "Mirefield"]
const VILLAGE_COLORS: Array[Color] = [Color("e0b340"), Color("4f8fe0"), Color("d8573e"), Color("5fbf5a"), Color("b86fe0"), Color("46c3c0"), Color("e07fb4"), Color("e8e0cf")]


## Map side length for `players` villages: +25 for every 2 players beyond the second.
static func map_size(players: int) -> int:
	return MAP_SIZE + 25 * (ceili(clampi(players, 1, MAX_PLAYERS) / 2.0) - 1)


## Map side lengths a map can have (docs/map-editor-design.md §3). Generated
## games use map_size(players); the map editor makes and loads any of these.
const MAP_SIZES: Array[int] = [50, 75, 100, 125, 150, 175, 200]
## How many villages a map of each size may hold.
const MAP_SIZE_SLOTS := {50: 1, 75: 2, 100: 4, 125: 6, 150: 8, 175: 8, 200: 8}


## The generator's per-slice amounts (treasures, ruins, lairs, mines) are tuned
## for the slices of map_size(players); a map of another size scales them by
## its slices' area (1.0 at the usual size, so those maps stay as they were).
static func gen_area_scale(size: int, players: int) -> float:
	return pow(float(size) / map_size(players), 2.0)


## The same for amounts that go with the map's width (edge spawns, rivers).
static func gen_length_scale(size: int, players: int) -> float:
	return float(size) / map_size(players)


## Tax on resources sent to another village: 10 % per extra player, at most 50 %.
static func help_tax(players: int) -> float:
	return minf(0.1 * (players - 1), 0.5)
## Village layout (docs/village-design.md §3.1): T wall tower, W wall, G gate,
## H hut, X the town hall (2x2, its anchor the top-left X), P the path cross
## joining the gates (its middle is the village centre), blank a free tile a
## 1x1 building may go on. Rows run along the grid's x axis.
const VILLAGE_LAYOUT: Array[String] = [
	"TWWGWWT",
	"WXXPHHW",
	"WXXP HW",
	"GPPPPPG",
	"WH P HW",
	"WHHPHHW",
	"TWWGWWT",
]
## The pieces VILLAGE_LAYOUT's letters stand for ("" for the town hall's other tiles).
const VILLAGE_LAYOUT_KINDS := {"T": "wall_tower", "W": "wall", "G": "gate", "H": "hut", "X": "town_hall"}

const START_RESOURCES := {"gold": 150, "food": 120, "materials": 70}
const START_CIVILIANS: Array[String] = ["builder", "farmer", "forester", "explorer"]
## Built for free near the village at the start (the camp close to the
## forest); the starting farmer and forester work them. Each goes on the
## nearest free spot within START_BUILDING_RADIUS of the centre that isn't
## next to a gate; where none fits (a farm among ash, sand, swamp or trees),
## the village simply starts without it. The map makes no room for them.
const START_BUILDINGS: Array[String] = ["farm", "camp"]
## How far from the village centre (tiles, square) a starting building may stand.
const START_BUILDING_RADIUS := 9
const START_REVEAL_RADIUS := 7.5

## The guided tutorial (docs/tutorial-design.md): its map, the small starting
## village (no farm, no farmer, no explorer), enough resources for every step,
## and its two waves. The spots for the steps (watchtower, farm field,
## barracks) are picked on the road the tutorial waves take (Vector2i(-1, -1):
## pick; the farm field: the nearest free spot by the village). Its waves come
## down that road from `spawn_distance` road tiles before the gate.
const TUTORIAL := {
	"seed": 1337, "map_type": "highlands", "difficulty": "easy",
	"civilians": ["builder", "forester"], "buildings": ["camp"],
	"resources": {"gold": 200, "food": 150, "materials": 150},
	"tower_tile": Vector2i(-1, -1), "farm_tile": Vector2i(-1, -1), "barracks_tile": Vector2i(-1, -1),
	"camp_tile": Vector2i(35, 30),  # (north-west of the village, by the forest, in plain view; -1: the usual start spot)
	"spawn_distance": 18,
	"waves": [{"goblin": 2}, {"goblin": 5, "orc": 1}],
	"step_pause": 1.0,  # seconds between a finished step and the next card
}

## The title screen's background (scripts/ui/title_backdrop.gd): real games
## that play themselves behind the menu in slow motion, one scene after the
## other, each a fresh game on its own fixed map with a fixed setup. No fog,
## no sound, no input; enemies at a gate just vanish and the village can't fall.
## Times are real seconds, except a scene's enemy "at" / "every" (game time).
## Every key of the defaults below can be set per scene too.
## The maps ("map_type", "seed") are baked beforehand into data/title_maps/:
## rerun tools/bake_title_maps.gd after changing them or the map generator
## (tests/title_bot.gd says when they are stale; a missing one is generated).
## Scene keys:
##   "name":    for the log and the tests.
##   "road":    which road the scene is on: 0 = the shortest from the map edge
##              to a gate, 1 = the next, ... (several can share their last stretch).
##   "posts":   what stands there, ready, before it starts. Each one: "kind" (a
##              BUILDINGS key, or "wall_tower": the village's corner tower
##              nearest the road's gate), "at" [lo, hi] (by the road, lo to hi
##              road tiles before the gate; where woods close in there, a
##              little further along or a few tiles off it) or "shore": true (by the water
##              nearest the village), "level" (towers, barracks),
##              "units" [{"kind": a MILITARY key, specialisations too, "level"}]
##              (barracks: one per bench), "site": true (a construction site
##              the builders work on instead).
##   "enemies": groups coming down the road: "kinds" {kind: count}, "from" (road
##              tiles before the gate), "at" (first, game seconds after the
##              start), "every" (again and again; 0: once), "gap" (seconds
##              between two of a group), "wave" (their strength, as in that wave),
##              "water": true (water monsters: from the deep water nearest the
##              village in the body of its nearest water spawn, Aqua.eligibility;
##              without one, down the road).
##   "camera":  "from" and "to", where it drifts in the scene's time: a number is
##              the road tile that far before the gate, [x, y] a tile offset from
##              the village centre, "water" the deep water nearest the village;
##              "zoom".
const TITLE_BACKDROP := {
	"speed": 0.33,  # game speed behind the menu (1.0: normal): slow motion
	"duration": 40.0,  # per scene
	"fade_in": 2.5,  # from black, once a scene is ready
	"fade_out": 1.5,  # to black, before the next scene
	"black": 0.3,  # at least this long black between two scenes (real seconds)
	"build_slice": 0.05,  # a scene's game is made over several frames, at most about this long each (seconds), so the menu stays responsive
	"shade": 0.3,  # darkens the game behind the menu, so it reads (0: none)
	"random": true,  # every new scene a random one, never the one just played (false: as listed)
	"map_type": "temperate", "seed": 38,
	"resources": {"gold": 0, "food": 5000, "materials": 0},
	"civilians": ["builder", "farmer", "forester", "gatherer"],
	"buildings": ["farm", "camp"],
	"hero": "defend",  # her mode (Hero.MODE_NAMES, lower case)
	"scenes": [
		{
			"name": "Archers hold the gate", "road": 1,
			"posts": [
				{"kind": "wall_tower", "units": [{"kind": "archer", "level": 4}]},
				{"kind": "tower", "at": [3, 6], "level": 3, "units": [{"kind": "crossbowman", "level": 3}]},
				{"kind": "tower", "at": [8, 11], "level": 2, "units": [{"kind": "swiftbowman", "level": 2}]},
			],
			"enemies": [{"kinds": {"goblin": 5, "orc": 1}, "from": 18, "at": 0.0, "every": 14.0, "gap": 1.2, "wave": 4}],
			"camera": {"from": 13, "to": 3, "zoom": 1.1},
		},
		{
			"name": "Fire on the farm", "road": 1,
			"posts": [
				{"kind": "farm", "at": [14, 19]},
				{"kind": "tower", "at": [12, 17], "level": 2, "units": [{"kind": "fire_mage", "level": 4}]},
			],
			"enemies": [{"kinds": {"rat": 6}, "from": 26, "at": 0.0, "every": 16.0, "gap": 0.4, "wave": 4}],
			"camera": {"from": 20, "to": 14, "zoom": 1.2},
		},
		{
			"name": "The barracks turn out", "road": 2,
			"posts": [
				{"kind": "barracks", "at": [7, 11], "level": 3, "units": [
					{"kind": "shield_bearer", "level": 4}, {"kind": "shield_bearer", "level": 4}, {"kind": "shield_bearer", "level": 3}]},
				{"kind": "tower", "at": [3, 6], "level": 2, "units": [{"kind": "archer", "level": 3}]},
			],
			"enemies": [{"kinds": {"orc": 3, "goblin": 2}, "from": 20, "at": 0.0, "every": 16.0, "gap": 1.5, "wave": 4}],
			"camera": {"from": 15, "to": 6, "zoom": 1.1},
		},
		{
			"name": "Summoner and witch", "road": 2,
			"posts": [
				{"kind": "tower", "at": [5, 8], "level": 3, "units": [{"kind": "summoner", "level": 5}]},
				{"kind": "tower", "at": [10, 13], "level": 2, "units": [{"kind": "archer", "level": 3}]},
			],
			"enemies": [{"kinds": {"witch": 1, "goblin": 4}, "from": 20, "at": 0.0, "every": 16.0, "gap": 1.2, "wave": 5}],
			"camera": {"from": 15, "to": 5, "zoom": 1.1},
		},
		{
			"name": "Flyers over the swamp", "road": 0,
			"posts": [
				{"kind": "tower", "at": [21, 24], "level": 3, "units": [{"kind": "ice_mage", "level": 4}]},
				{"kind": "tower", "at": [25, 28], "level": 3, "units": [{"kind": "crossbowman", "level": 4}]},
				{"kind": "tower", "at": [17, 20], "level": 2, "units": [{"kind": "fire_summoner", "level": 3}]},
			],
			"enemies": [{"kinds": {"gargoyle": 3, "vampire": 2}, "from": 34, "at": 0.0, "every": 16.0, "gap": 1.6, "wave": 10}],
			"camera": {"from": 30, "to": 18, "zoom": 1.1},
		},
		{
			"name": "Slimes split", "road": 0,
			"posts": [
				{"kind": "tower", "at": [4, 7], "level": 3, "units": [{"kind": "swiftbowman", "level": 4}]},
				{"kind": "tower", "at": [8, 11], "level": 2, "units": [{"kind": "apprentice", "level": 4}]},
			],
			"enemies": [{"kinds": {"slime3": 2, "goblin": 2}, "from": 16, "at": 0.0, "every": 15.0, "gap": 2.0, "wave": 4}],
			"camera": {"from": 12, "to": 4, "zoom": 1.2},
		},
		{
			"name": "Raiders in the dunes", "map_type": "desert", "seed": 7, "road": 0,
			"posts": [
				{"kind": "barracks", "at": [6, 10], "level": 3, "units": [
					{"kind": "halberdier", "level": 4}, {"kind": "halberdier", "level": 3}, {"kind": "warrior", "level": 3}]},
				{"kind": "tower", "at": [3, 6], "level": 3, "units": [{"kind": "crossbowman", "level": 4}]},
			],
			"enemies": [{"kinds": {"goblin_raider": 3, "wolf": 2}, "from": 24, "at": 0.0, "every": 18.0, "gap": 1.4, "wave": 8}],
			"camera": {"from": 18, "to": 4, "zoom": 1.1},
		},
		{
			"name": "Thieves in the heat", "map_type": "desert", "seed": 7, "road": 1,
			"posts": [
				{"kind": "tower", "at": [4, 7], "level": 3, "units": [{"kind": "swiftbowman", "level": 4}]},
				{"kind": "tower", "at": [9, 12], "level": 2, "units": [{"kind": "ice_mage", "level": 3}]},
			],
			"enemies": [{"kinds": {"thief": 3, "goblin": 3}, "from": 20, "at": 0.0, "every": 16.0, "gap": 1.2, "wave": 8}],
			"camera": {"from": 15, "to": 3, "zoom": 1.1},
		},
		{
			"name": "The spider brood", "map_type": "volcanic", "seed": 5, "road": 0,
			"posts": [
				{"kind": "tower", "at": [5, 8], "level": 3, "units": [{"kind": "fire_mage", "level": 5}]},
				{"kind": "barracks", "at": [10, 14], "level": 2, "units": [{"kind": "berserker", "level": 4}, {"kind": "shield_bearer", "level": 4}]},
			],
			"enemies": [{"kinds": {"spider_mother": 1, "goblin": 2}, "from": 22, "at": 0.0, "every": 22.0, "gap": 2.0, "wave": 10}],
			"camera": {"from": 20, "to": 8, "zoom": 1.15},
		},
		{
			"name": "Ash and bone", "map_type": "volcanic", "seed": 5, "road": 1,
			"posts": [
				{"kind": "barracks", "at": [6, 10], "level": 3, "units": [{"kind": "inquisitor", "level": 4}, {"kind": "inquisitor", "level": 3}]},
				{"kind": "tower", "at": [2, 5], "level": 3, "units": [{"kind": "high_priest", "level": 3}]},
				{"kind": "tower", "at": [12, 16], "level": 2, "units": [{"kind": "acolyte", "level": 4}]},
			],
			"enemies": [{"kinds": {"skeleton": 4, "necromancer": 1}, "from": 22, "at": 0.0, "every": 18.0, "gap": 1.3, "wave": 13}],
			"camera": {"from": 17, "to": 5, "zoom": 1.1},
		},
		{
			"name": "Crabs on the shore", "map_type": "coast", "seed": 4, "road": 0,
			"posts": [
				{"kind": "tower", "shore": true, "level": 2, "units": [{"kind": "archer", "level": 4}]},
				{"kind": "tower", "shore": true, "level": 3, "units": [{"kind": "fire_mage", "level": 3}]},
			],
			"enemies": [{"kinds": {"crab": 5}, "water": true, "at": 0.0, "every": 16.0, "gap": 1.0, "wave": 6}],
			"camera": {"from": "water", "to": [0, 0], "zoom": 1.1},
		},
		{
			"name": "The leviathan", "map_type": "coast", "seed": 4, "road": 0, "speed": 0.5,
			"buildings": ["camp"],  # (the farmer works the shore farm, where the leviathan comes up for him)
			"posts": [
				{"kind": "farm", "shore": true},
				{"kind": "tower", "shore": true, "level": 3, "units": [{"kind": "crossbowman", "level": 5}]},
				{"kind": "tower", "shore": true, "level": 3, "units": [{"kind": "ice_mage", "level": 4}]},
			],
			"enemies": [{"kinds": {"leviathan": 1, "crab": 2}, "water": true, "at": 0.0, "every": 30.0, "gap": 1.5, "wave": 12}],
			"camera": {"from": [0, 0], "to": "water", "zoom": 1.0},
		},
		{
			"name": "A quiet day", "road": 1, "hero": "build",
			"civilians": ["builder", "farmer", "farmer", "forester", "forester", "gatherer"],
			"buildings": ["farm", "farm", "camp", "camp"],
			"posts": [{"kind": "tower", "at": [4, 7], "site": true}],
			"enemies": [],
			"camera": {"from": [-5, 4], "to": [3, -3], "zoom": 1.0},
		},
	],
}

## In-game statistics (docs/statistics-design.md): the Statistics screen
## (top-bar button next to the library, key T, the game-over screen).
##   "from_wave":       the screen opens from this wave on (always at game over);
##   "sample_interval": game seconds between two samples for the Timeline graphs
##                      (game time: faster at 2x / 4x, nothing while paused);
##   "client_refresh":  co-op client: real seconds between two requests for
##                      fresh numbers while the screen is open;
##   "unit_sent_value": the "Best neighbour" award: a unit sent counts as much
##                      as this many resources sent by caravan;
##   "kill_kinds":      enemy kinds with their own "killed" row (the rest:
##                      "Others"; raised dead have a row of their own).
const STATS := {
	"from_wave": 2,
	"sample_interval": 15.0,
	"client_refresh": 5.0,
	"unit_sent_value": 50,
	"kill_kinds": ["goblin", "skeleton", "ghoul", "orc", "witch", "rat", "wolf", "goblin_raider", "thief", "gargoyle", "necromancer", "wrathwood"],
}

## Saving and loading games (docs/save-design.md): where the save files go,
## how many games keep their autosave (older ones are deleted; manual saves
## never are), and the longest name a save can have.
const SAVE := {
	"dir": "user://saves",
	"keep_autosaves": 5,
	"name_max": 30,
}

## The game log file (GameLog): every event-log message of a game, at every
## level, written to one text file per game in `dir`
## (<start date>_<start time>_<game id>.log). A game that is saved and loaded
## goes on in its file. Only the newest `keep` files are kept (older ones are
## deleted when a game starts). No file on the web (user:// is hidden in the
## browser's storage): a debug build keeps the lines in memory and the Debug
## page downloads them. Not kept for the tutorial, the title backdrop or a
## co-op client.
const GAME_LOG := {
	"dir": "user://game_logs",
	"keep": 20,
}

## F2 (Hud, Screenshot): the whole window as a PNG named
## <prefix>_YYYY-MM-DD_HH-MM-SS.png, saved in the system's pictures folder
## (Pictures on Linux / Windows / Android) when it exists and can be written,
## else in `dir`; the web build downloads it instead.
const SCREENSHOT := {
	"prefix": "Velirons-Outpost",
	"dir": "user://screenshots",
}

## The balancing bot (tools/balance_bot.gd, docs/balance-bot-design.md): it
## plays whole single-player games the way a player would and records how far
## it got. Everything it decides on its own (how often, how far it looks, when
## it gives up) is here, the player's choices are in BALANCE_PROFILES.
##   "think_interval":  game seconds between two rounds of decisions;
##   "speed":           Engine.time_scale while it plays (the game's own
##                      fastest speed is 4; higher is quicker but coarser);
##   "max_waves":       a run that survives this many waves stops, "censored"
##                      (the true answer is higher). 0 = never stop;
##   "max_game_seconds", "max_real_seconds": the same, by game / wall clock;
##   "max_wave_seconds": a wave that has run this long without ending (an
##                      enemy that can't be reached, say) ends the run, "stalled";
##   "scan_radius":     tiles around the village centre where it looks for
##                      building spots;
##   "tower_spacing":   towers (and barracks) keep this far from each other;
##   "approach_steps":  road steps from a gate that count as "the approach"
##                      a tower should cover;
##   "queue_slack":     unfinished sites allowed per builder before it stops
##                      placing new ones;
##   "farm_road_gap":   a farm keeps this many tiles from any road (rats)
##                      where it can: a spot closer to one scores
##                      "farm_road_penalty" less (the same as that many tiles
##                      farther from home), so it is used only when no other fits;
##   "min_food":        villagers are only recruited while this much food is left;
##   "gold_reserve":    gold it keeps back from upgrades (it still buys
##                      units for empty posts);
##   "sample_interval": game seconds between the army / economy snapshots of
##                      the timeline in the record (the game's own Stats
##                      samples are in the record as well);
##   "track_interval":  game seconds between looks at the enemies on the map;
##   "unit_dps_summon_life": seconds a summoner's elementals count as fighting
##                      in its nominal DPS;
##   "repair_below":    a building of ours below this share of its HP (or
##                      devastated) is repaired, before anything else;
##   "material_window": game seconds over which the foresters' material rate
##                      is measured (a profile's "material_rate");
##   "farm_efficiency": the share of a farm's nominal food rate (FARM_RATE) it
##                      really brings in (harvest and carrying time): farms
##                      are built until they feed the villagers and the army
##                      at this share;
##   "economy_site_patience": game seconds a farm or camp site that is not built
##                      yet holds back the military's new buildings and upgrades
##                      (the game's build queue builds economy sites last);
##   "stuck_site_after": game seconds after which a construction site that no
##                      builder has started is cancelled and its tile avoided
##                      (the building is placed again elsewhere);
##   "farm_patience":  game seconds the bot goes without a farm (no spot) before
##                      it stops holding everything else back for one;
##   "barracks_support": towers and barracks work together: a barracks goes
##                      where towers (the higher the better) shoot over its
##                      fighting ground, towers don't shun a barracks' road,
##                      and towers over a barracks are upgraded first, the
##                      barracks only once every tower has its level (false:
##                      each sort covers the road the other doesn't).
const BALANCE_BOT := {
	"think_interval": 2.0,
	"speed": 4.0,
	"max_waves": 40,
	"max_game_seconds": 14400.0,
	"max_real_seconds": 3000.0,
	"max_wave_seconds": 900.0,
	"scan_radius": 18,
	"tower_spacing": 2.5,
	"approach_steps": 18,
	"queue_slack": 2,
	"farm_road_gap": 2,
	"farm_road_penalty": 30.0,
	"repair_below": 0.9,
	"material_window": 180.0,
	"min_food": 20.0,
	"gold_reserve": 0.0,
	"sample_interval": 15.0,
	"track_interval": 0.25,
	"unit_dps_summon_life": 12.0,
	"barracks_support": true,
	"farm_efficiency": 0.75,
	"farm_patience": 240.0,
	"economy_site_patience": 150.0,
	"stuck_site_after": 240.0,
}

## The economy of the balancing bot's player: the same for every policy
## (tools/balance/balance_economy.gd). In this order of priority: repairs of
## gates, walls and wall towers, a working farm (one that stands, with a farmer
## on it), ruined huts rebuilt, every other repair, villagers, farms and camps.
##   "villagers":      role -> how many it wants (it recruits in "villager_order",
##                      a role's n-th entry is its n-th villager, and only once
##                      there is a workplace for them);
##   "farms":          [[from wave, farms], ...]: farms to build (more while
##                      the food runs out or upkeep outgrows them, see
##                      BALANCE_BOT "farm_efficiency"). There is always one:
##                      with none standing the farm comes before everything
##                      but the walls, and gold buys its material. A farm
##                      without its farmer gets one before any other recruit
##                      (a full village retires its explorer or a second
##                      gatherer to make room);
##   "camps":          [[from wave, camps], ...]: worker camps to build (one
##                      forester each); before wave 1 the camps the schedule
##                      wants come before any new defence building;
##   "material_rate", "max_camps": from wave 1, one more camp while the
##                      foresters bring in less than this much building
##                      material per minute, up to max_camps;
##   "retire_explorer_wave": from this wave the explorer retires, to free a hut
##                      (0 = never);
##   "buy_materials":  buys building material with gold, only for what
##                      can't wait: a repair, a ruined hut, the farm; and food
##                      below "buy_food_below" while the food runs out. At the
##                      marketplace when it sells and is cheaper, else by
##                      emergency trading (EMERGENCY_TRADE);
##   "market":         builds a marketplace once the economy is steady: every
##                      farm and camp the schedule wants by now stands and is
##                      worked, nothing waits for material, the food has grown
##                      for "market_steady" s, and wave "market_from_wave" has
##                      come (false: never);
##   "keep_food_s", "keep_materials": what is never sold: this many seconds of
##                      food upkeep (at least "min_food"), this much material
##                      (plus what waits for it); the rest is sold in MARKET
##                      "lot"s while a trader works the market;
##   "relic_spare":    a relic on offer is bought with gold beyond this much
##                      (over BALANCE_BOT "gold_reserve" and the next unit);
##                      spare gold is also a reason to keep a trader (he brings
##                      the relics);
##   "trader_swap":    roles a full village lets go (first that has more than
##                      its "trader_keep") to make room for a trader; a trader
##                      with nothing to do for "trader_idle" s is let go again,
##                      and the economy recruits the missing role back.
## A second forester and farm in the first waves, a third forester soon after:
## the economy is what the late game is built on.
const BALANCE_ECONOMY := {
	"villagers": {"builder": 2, "farmer": 3, "forester": 4, "explorer": 1, "gatherer": 2, "miner": 1},
	"villager_order": ["builder", "builder", "forester", "forester", "farmer", "farmer", "gatherer", "forester", "gatherer", "forester", "miner", "farmer"],
	"farms": [[0, 1], [1, 2], [6, 3]],
	"camps": [[0, 1], [1, 2], [3, 3]],
	"max_camps": 4,
	"material_rate": 20.0,
	"retire_explorer_wave": 6,
	"buy_materials": true,
	"buy_food_below": 15.0,
	"market": true,
	"market_from_wave": 3,
	"market_steady": 60.0,
	"keep_food_s": 120.0,
	"keep_materials": 150,
	"relic_spare": 100.0,
	"trader_swap": ["gatherer", "explorer", "forester", "farmer"],
	"trader_keep": {"gatherer": 1, "explorer": 0, "forester": 2, "farmer": 2},
	"trader_idle": 60.0,
}

## The hero of the balancing bot's player: the same for every policy
## (tools/balance/balance_hero.gd). She spends her XP on levels at once.
##   "explore_waves": until this wave she explores between waves, and during
##                      them while no enemy is near the walls (then she trains,
##                      or defends); an awake unlock site a policy's units need
##                      draws her too;
##   "attack_camps":  from this hero level she is sent against known monster
##                      camps (0 = never);
##   "rest_below", "rest_until": below this share of her HP she is sent to rest
##                      (whatever her mode) until she has "rest_until" again;
##   "careful_xp", "careful_rest_below": with this much XP or more she would
##                      lose a lot by being downed (she loses all of it), so she
##                      rests below this higher share instead;
##   "bank_xp_from_level": from this hero level (as shown, 1-20) on, while there
##                      are training grounds and a unit that can still level
##                      up, she stops buying levels and keeps her XP for
##                      training; 0 = she always buys levels. A unit level from
##                      XP is worth more than one more hero level late in the
##                      game, the thought;
##   "train_levels":  a unit goes to the training grounds only when her XP
##                      covers this many of its levels completely (1: one
##                      whole level is enough; 2 is better: fewer trips). She
##                      trains only between waves, only once the unit stands
##                      there, and goes back to her earlier mode when the unit
##                      has gained that many levels (or her XP no longer covers
##                      the next one); the unit goes back to its post.
const BALANCE_HERO := {
	"explore_waves": 4,
	"attack_camps": 0,
	"rest_below": 0.15,
	"rest_until": 0.9,
	"careful_xp": 60,
	"careful_rest_below": 0.4,
	"bank_xp_from_level": 6,
	"train_levels": 2,
}

## The policies the balancing bot plays (--policy=<name>): the military
## differs, and what a policy adds on top of it (research, equipment); the
## economy and the hero are the same for all (see above), but for the hero
## keys a policy overrides. All counts are targets it works towards as
## resources allow:
##   "desc":           what the policy is;
##   "like":           another policy whose keys it takes, overriding some;
##   "research":       researches advancements (tools/balance/balance_research.gd):
##                      "hall_levels" [[from wave, level], ...] the town hall
##                      is upgraded to (once the economy is steady, as for
##                      the marketplace); it picks one of the advancements it
##                      can take now at random, waits until the gold covers it
##                      and "reserve" more (over BALANCE_BOT "gold_reserve" and
##                      the next unit), and picks again after each one and
##                      after each town hall level. Without it the town hall
##                      stays at level 1;
##   "equipment":      equips the hero (tools/balance/balance_items.gd): the
##                      first item for a slot still on its default goes on,
##                      then she keeps what she wears; equipment on offer at
##                      the marketplace for such a slot is bought with gold
##                      beyond "reserve";
##   "hero":           BALANCE_HERO keys this policy plays differently;
##   "towers":         [at start, more per wave, at most] watchtowers;
##   "tower_levels":   [[from wave, level], ...] the level every tower is
##                      upgraded to (wall towers too);
##   "barracks":       [[from wave, count], ...] barracks wanted;
##   "barracks_levels": [[from wave, level], ...] the same for their upgrades;
##   "training":       from this wave on: one training grounds (0 = never);
##   "tower_units":    unit kinds for the towers, in turn (kinds not unlocked
##                      yet are skipped; the first one is the fallback);
##   "wall_units":     the same for the wall towers (they take what the
##                      watchtowers take if empty);
##   "barracks_units": the same for the barracks' benches;
##   "branch":         unit kind -> specialisation it takes as soon as it can
##                      (BRANCH_MIN_LEVEL); a kind not listed keeps levelling;
##   "upgrade_order":  which units get gold first: "lowest" level first;
##   "call_early":     calls the next wave as soon as everything is bought and
##                      manned (for the bonus gold; faster games);
##   "cheats":         debug commands run at the start ("unlock": every
##                      unit and role that has to be found, "gold": +1000...).
const BALANCE_PROFILES := {
	"balanced": {
		"desc": "Watchtowers with archers and (once the hero unlocks them) apprentices in turn, then barracks with shield bearers and archers, training grounds and upgrades; crossbowmen, fire mages, warriors. The default player.",
		"towers": [2, 1.0, 12], "tower_levels": [[3, 2], [8, 3]],
		"barracks": [[2, 1], [8, 2]], "barracks_levels": [[4, 2], [9, 3]],
		"training": 3,
		"tower_units": ["archer", "apprentice"], "wall_units": [], "barracks_units": ["shield_bearer", "archer"],
		"branch": {"archer": "crossbowman", "shield_bearer": "warrior", "apprentice": "fire_mage"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"archers": {
		"desc": "Towers only: every wall tower and watchtower gets an archer, tower upgrades, no barracks.",
		"towers": [3, 1.5, 16], "tower_levels": [[2, 2], [6, 3]],
		"barracks": [], "barracks_levels": [],
		"training": 3,
		"tower_units": ["archer"], "wall_units": ["archer"], "barracks_units": [],
		"branch": {"archer": "crossbowman"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"swift": {
		"desc": "Like archers, but every archer becomes a swiftbowman.",
		"towers": [3, 1.5, 16], "tower_levels": [[2, 2], [6, 3]],
		"barracks": [], "barracks_levels": [],
		"training": 3,
		"tower_units": ["archer"], "wall_units": ["archer"], "barracks_units": [],
		"branch": {"archer": "swiftbowman"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"melee": {
		"desc": "Archers on the first towers (the efficient start), then barracks with shield bearers who turn into warriors: tanks that stall enemies inside the towers' ranges (the towers do the damage).",
		"towers": [2, 0.8, 10], "tower_levels": [[3, 2], [8, 3]],
		"barracks": [[2, 1], [5, 2], [9, 3]], "barracks_levels": [[4, 2], [9, 3]],
		"training": 3,
		"tower_units": ["archer"], "wall_units": [], "barracks_units": ["shield_bearer"],
		"branch": {"archer": "crossbowman", "shield_bearer": "warrior"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"mages": {
		"desc": "Apprentices and summoners on the towers (everything unlocked at the start), fire mages and fire summoners.",
		"towers": [3, 1.5, 16], "tower_levels": [[2, 2], [6, 3]],
		"barracks": [], "barracks_levels": [],
		"training": 3,
		"tower_units": ["apprentice", "summoner"], "wall_units": ["apprentice", "summoner"], "barracks_units": [],
		"branch": {"apprentice": "fire_mage", "summoner": "fire_summoner"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": ["unlock"],
	},
	"holy": {
		"desc": "Acolytes in the barracks and on the towers (unlocked at the start), inquisitors and high priests.",
		"towers": [2, 1.0, 12], "tower_levels": [[3, 2], [8, 3]],
		"barracks": [[1, 1], [6, 2]], "barracks_levels": [[3, 2], [8, 3]],
		"training": 3,
		"tower_units": ["acolyte"], "wall_units": [], "barracks_units": ["acolyte"],
		"branch": {"acolyte": "inquisitor"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": ["unlock"],
	},
	"research": {
		"desc": "The balanced military, and research at the town hall: it upgrades the hall and takes advancements picked at random.",
		"like": "balanced",
		"research": {"hall_levels": [[3, 2], [7, 3]], "reserve": 40.0},
	},
	"equipment": {
		"desc": "The balanced military, and a better-equipped hero who goes after monster camps for their items and buys equipment at the marketplace.",
		"like": "balanced",
		"equipment": {"reserve": 60.0},
		"hero": {"attack_camps": 5},
	},
}


## Policy `name` with what it takes from the one it is "like" filled in.
static func balance_profile(name: String) -> Dictionary:
	var own: Dictionary = BALANCE_PROFILES[name]
	if not own.has("like"):
		return own
	var out: Dictionary = balance_profile(str(own["like"])).duplicate(true)
	out.merge(own, true)
	return out

## World generation (docs/world-design.md). The map is cut into one equal-area
## slice per player around its centre; each village sits near its slice's
## centre. Zones come from height x moisture; ash land only around volcanoes.
const MAP_TYPE_ORDER: Array[String] = ["temperate", "highlands", "coast", "desert", "volcanic"]
## Per type: shifts of the height / moisture fields, sea edges, multipliers for
## lakes, rivers, mountains and mines, the volcano count range, lava rivers,
## the chance of a lagoon by each village (LAGOON_SIZE).
const MAP_TYPES := {
	"temperate": {"name": "Temperate", "height": 0.0, "moisture": 0.0, "coast_edges": [0, 0], "lakes": 1.0, "rivers": 1.0, "mountains": 1.0, "volcanoes": [0, 1], "mines": 1.0, "lagoon": 0.3},
	"highlands": {"name": "Highlands", "height": 0.15, "moisture": -0.05, "coast_edges": [0, 0], "lakes": 0.5, "rivers": 1.5, "mountains": 1.6, "volcanoes": [0, 1], "mines": 1.5, "lagoon": 0.2},
	"coast": {"name": "Coast", "height": -0.05, "moisture": 0.08, "coast_edges": [1, 2], "lakes": 0.7, "rivers": 1.0, "mountains": 0.8, "volcanoes": [0, 0], "mines": 1.0, "lagoon": 0.0},
	"desert": {"name": "Desert", "height": 0.0, "moisture": -0.22, "coast_edges": [0, 0], "lakes": 0.3, "rivers": 0.3, "mountains": 1.0, "volcanoes": [0, 1], "mines": 1.0, "steppe_max": 0.4, "lagoon": 0.1},
	"volcanic": {"name": "Volcanic", "height": 0.1, "moisture": -0.1, "coast_edges": [0, 0], "lakes": 0.5, "rivers": 0.0, "mountains": 1.2, "volcanoes": [1, 3], "mines": 1.0, "lava_rivers": true, "lagoon": 0.0},
}
## Zones: ground art (variants), tree share and tree mix (weights), decoration
## props (not trees; walkable; cleared by buildings) and rules. "peaks": what
## stands on the zone's mountain tiles instead of peaks (the city's houses),
## drawn on the zone's own ground. The city is never generated: only map files
## (the campaign's capital) have it.
## Decorations no zone scatters, for hand-made maps (the map editor offers
## them with the zones' own): the dried-up well in scenario 5's fort.
const EXTRA_DECOR: Array[String] = ["well_dry"]
const ZONE_ORDER: Array[String] = ["meadow", "oak", "pine", "heath", "steppe", "swamp", "ash", "city"]
const ZONES := {
	"meadow": {"name": "Meadow", "ground": ["tile_meadow_0", "tile_meadow_1", "tile_meadow_2"], "trees": 0.06, "mix": {"tree_oak": 1, "tree_oak_1": 1, "tree_oak_2": 1}, "decor": 0.0, "decor_mix": {}, "farm_bonus": 0.2},
	"oak": {"name": "Oak woods", "ground": ["tile_grass_0", "tile_grass_1", "tile_grass_2"], "forest_floor": "tile_forest_oak", "trees": 0.45, "mix": {"tree_oak": 2, "tree_oak_1": 2, "tree_oak_2": 2, "tree_pine_0": 1}, "decor": 0.01, "decor_mix": {"boulder": 1, "boulder_1": 1}},
	"pine": {"name": "Pine forest", "ground": ["tile_grass_dark_0", "tile_grass_dark_1"], "forest_floor": "tile_forest", "trees": 0.85, "mix": {"tree_pine_0": 3, "tree_pine_1": 3, "tree_pine_2": 2, "tree_dead": 0.5, "tree_dead_1": 0.5}, "decor": 0.0, "decor_mix": {}},
	"heath": {"name": "Heath", "ground": ["tile_heath_0", "tile_heath_1"], "trees": 0.15, "mix": {"tree_dead": 1, "tree_dead_1": 1}, "decor": 0.06, "decor_mix": {"boulder": 1, "boulder_1": 1}},
	"steppe": {"name": "Steppe", "ground": ["tile_desert_0", "tile_desert_1"], "trees": 0.03, "mix": {"tree_dead": 1, "tree_dead_1": 1}, "decor": 0.03, "decor_mix": {"cactus": 1}, "no_farms": true},
	"swamp": {"name": "Swamp", "ground": ["tile_swamp_0", "tile_swamp_1"], "trees": 0.2, "mix": {"tree_dead": 1, "tree_dead_1": 1}, "decor": 0.18, "decor_mix": {"reeds": 1}, "no_farms": true, "walk": 0.7},
	"ash": {"name": "Ash land", "ground": ["tile_ash_0", "tile_ash_1"], "trees": 0.05, "mix": {"stump_charred": 1}, "decor": 0.05, "decor_mix": {"lava_rock": 1}, "no_farms": true},
	"city": {"name": "City", "ground": ["tile_cobble_0", "tile_cobble_1", "tile_cobble_2"], "trees": 0.0, "mix": {}, "decor": 0.05, "decor_mix": {"city_rubble": 1}, "no_farms": true,
		"peaks": ["house_0", "house_1", "house_2", "house_3", "house_ruin_0", "house_ruin_1", "house_ruin_2"]},
}
## Land shares of the zones from height x moisture (before map-type shifts);
## ash comes on top, around volcanoes.
const ZONE_SIZE := 22.0  # typical zone diameter, tiles
const ZONE_BLEND := 0.06  # field noise at zone borders (share of the 0..1 range)
const DESERT_MAX_SHARE := 0.2  # steppe at most this share of the map (Desert type: its "steppe_max")
const VILLAGE_NEAR_RING := 4  # tiles from a village centre (Chebyshev) where no woods are planted and no object goes
const ZONE_FAIR_RADIUS := 12.0  # around every village: enough meadow and trees
const ZONE_FAIR_MIN := {"meadow": 0.25, "trees": 0.25}
const ZONE_FAIR_CLEAR := 8.0  # no steppe, swamp or ash this close to a village
const ZONE_FAIR_SPREAD := 0.15  # max difference in zone shares between slices
## Trees planted when a village has too few (ZONE_FAIR_MIN["trees"]): they grow
## as woods of zone "zone" (its ground and tree mix), one tile at a time, on the
## open tile scoring best. Score = "grow" x forest tiles among its 8 neighbours
## + "clump" x a noise value (0..1; "noise" is its frequency, so groves form
## in patches) + "far" x distance from the centre / ZONE_FAIR_RADIUS
## - "meadow" if it is meadow (kept for farms where possible). "grove": trees
## in the grove planted when no spot near a village suits the worker camp
## (nearest its middle first there, the same scoring otherwise).
const ZONE_FAIR_WOODS := {"zone": "oak", "grow": 1.0, "clump": 2.0, "noise": 0.15, "far": 0.6, "meadow": 1.5, "grove": 14}
## Villages: within this of their slice's centre, on dry flat land.
const VILLAGE_CENTER_RADIUS := 12.0
const VILLAGE_BORDER_GAP := 8.0  # tiles from the slice's border
const VILLAGE_MAP_MARGIN := 9  # village centres stay this far from the map edge
const VILLAGE_VOLCANO_DIST := 20.0
const VILLAGE_SEA_DIST := 10.0
## Roads (A*, 4 directions, on a cost map by zone; see docs/world-design.md §5).
const VILLAGE_MIN_LINKS := 2  # road links per village with 3+ players (1 with 2)
const ROAD_DETOUR_MAX := 2.5  # a link longer than this x the straight distance is dropped
const ROAD_COSTS := {"road": 0.3, "meadow": 1.0, "steppe": 1.0, "heath": 1.6, "oak": 1.6, "pine": 2.5, "swamp": 2.5, "ash": 2.0, "city": 1.0, "crossing": 4.0, "pass": 15.0}
const ROAD_COST_NOISE := 0.3
const ROAD_BESIDE_COST := 2.0  # extra cost next to an existing road: merge or keep away
const SP_SPAWNS := Vector2i(3, 5)  # single player: edge spawns
const COOP_SPAWNS := Vector2i(2, 3)  # co-op: edge spawns per village, on its slice's edge
## Water.
const SHALLOW_WALK := 0.5  # walking speed factor in shallow water and fords
const LAKE_COUNT := Vector2i(1, 3)  # per 75x75 of map area
const LAKE_SIZE := Vector2i(12, 60)
const LAKE_VILLAGE_DIST := 6.0
const RIVER_COUNT := Vector2i(0, 2)
## Rivers wind: a river heads for a random edge / water tile within
## RIVER_GOAL_SLACK x the nearest one's distance (the nearest is usually in
## line with its source: only a straight path would be shortest). A ridged
## noise (zero lines every ~1/freq tiles) adds up to RIVER_MEANDER to a tile's
## routing cost, so it follows winding channels, and a little per-tile
## jitter breaks the remaining ties.
const RIVER_MEANDER := 10.0
const RIVER_MEANDER_FREQ := 0.1
const RIVER_JITTER := 0.4
const RIVER_GOAL_SLACK := 1.3
const COAST_SHARE := Vector2(0.15, 0.3)
## Water for the water monsters (docs/world-design.md §9.8). Coast maps: every
## village gets an inlet from the sea, a channel COAST_INLET_WIDTH wide (a
## deep core with a shallow rim), dead-ending within COAST_INLET_DIST of its
## walls; the sea keeps the rest of VILLAGE_SEA_DIST. Other map types: with
## the type's "lagoon" chance a village gets a lagoon, a lake of LAGOON_SIZE
## tiles whose shore comes within LAGOON_DIST of its walls (deep core at least
## LAGOON_MIN_WIDTH wide). WATER_SPAWNS: deep tiles per water body water
## monsters can live in, where they come from.
const COAST_INLET_DIST := 8.0
const COAST_INLET_WIDTH := 5
const LAGOON_SIZE := Vector2i(60, 110)
const LAGOON_DIST := 6.0
const LAGOON_MIN_WIDTH := 3
const WATER_SPAWNS := Vector2i(1, 2)
## Bridge look by the zone around it (the look only).
const BRIDGE_STYLES := {"meadow": "stone", "oak": "stone", "pine": "timber", "heath": "timber", "steppe": "rope", "swamp": "stilts", "ash": "charred", "city": "stone"}
## Mountains and volcanoes.
const MOUNTAIN_SHARE := Vector2(0.05, 0.08)  # of the map, x the type's "mountains"
const VOLCANO_ASH_RADIUS := 6.0
const VOLCANO_NO_BUILD := 3.0  # tiles from the crater's centre tile
const VOLCANO_SLICE_DIST := 26.0  # from every slice centre (villages keep VILLAGE_VOLCANO_DIST)
## Tries with the next seed when a generated map fails its checks.
const MAP_TRIES := 5
## The start screen (docs/ui-design.md §2a, LoadingScreen): how long it stays
## plain black (bar gone) once the game is ready, its fade into the game after
## that (real seconds), and how long a co-op host waits for every client to
## have built the level before all start together, and how long the title shows
## why a start gave up (real seconds).
const LOADING := {"black": 0.1, "fade": 1.0, "wait_clients": 10.0, "notice_time": 4.0}
## How long each generator stage takes, relative (measured with GEN_PROFILE):
## the start screen's bar moves by these (docs/ui-design.md §2a).
const MAP_STAGE_WEIGHTS := {
	"slices": 1.0, "fields": 2.0, "water": 10.0, "relief": 10.0, "zones": 15.0, "villages": 9.0,
	"aqua": 1.0, "roads": 10.0, "fixes": 1.0, "objects": 32.0, "checks": 9.0,
}

## Special objects (docs/world-design.md §9). Treasures: per slice (the same
## number and tiers for every slice), looted by the hero in Explore mode.
const TREASURE_COUNT := Vector2i(3, 5)
const TREASURE_DISTANCE := Vector2(10.0, 35.0)  # from the slice's village
const TREASURE_TIER_DIST: Array[float] = [18.0, 26.0]  # tier 1 closer than 18, tier 2 than 26, else 3
const TREASURE_TIER_SCALE: Array[float] = [1.0, 1.5, 2.0]  # rewards x this per tier
const OBJECT_SPACING := 6.0  # objects at least this far apart
## Per kind: zones it appears in ([] = any; "beach" / "hills" are special),
## pick weight, loot time and reward (ranges, x the tier scale). "relic": may
## hold a relic instead; "heal_units" / "hero_xp": the shrine's blessings.
const TREASURES := {
	"chest": {"name": "Buried chest", "zones": [], "weight": 3.0, "loot_time": 4.0, "reward": {"gold": [40, 80]}},
	"ruins": {"name": "Overgrown ruins", "zones": ["oak", "pine", "heath"], "weight": 2.0, "loot_time": 8.0, "reward": {"materials": [30, 60], "gold": [20, 40]}},
	"shrine": {"name": "Shrine", "zones": ["meadow", "heath"], "weight": 2.0, "loot_time": 6.0, "reward": {"hero_xp": [80, 120]}, "alt_reward": {"heal_units": [1, 1]}},
	"standing_stones": {"name": "Standing stones", "zones": ["heath", "hills"], "weight": 1.5, "loot_time": 6.0, "reward": {"gold": [50, 90]}, "relic": true},
	"shipwreck": {"name": "Shipwreck", "zones": ["beach"], "weight": 5.0, "loot_time": 8.0, "reward": {"gold": [60, 120], "food": [20, 40]}},
	"dragon_bones": {"name": "Dragon bones", "zones": ["ash"], "weight": 5.0, "loot_time": 10.0, "reward": {"gold": [100, 150]}, "relic": true},
	# The campaign's drowned abbey (scenario 9), placed by its map file: never
	# generated, not in the library. Its reward is an item (the relic sword).
	"abbey": {"name": "Drowned abbey", "zones": [], "weight": 0.0, "loot_time": 8.0, "reward": {}, "campaign": true},
	# The capital's throne hall (scenario 11), 3x3: a landmark, never looted
	# ("landmark": what its panel says instead).
	"throne_hall": {"name": "Throne hall", "zones": [], "weight": 0.0, "loot_time": 1.0, "reward": {}, "campaign": true,
		"landmark": "The throne hall of Veliron. Rhodri sits within, with what is left of his court."},
}
const RELIC_MAX := 2  # per map
## Relics (docs/items-design.md §7; Relics): special finds with a static
## effect that works just by a village having one; never worn. "reach":
## "village" (village-wide: for the village that has it) or "map" (for every
## village or every enemy on the map while any standing village has one).
## A duplicate counts once (two Sun discs on the map: one Sun disc). Relics
## take room in the armoury (ARMOURY "cap").
## "coop": only comes in games of two villages or more. Effects (shares):
##   tower_range .. towers (and the town hall) reach this share farther
##   revive ....... downed units come back this share sooner (negative: less time)
##   hero_rest .... HP per second more for the hero healing at home (centre or hall)
##   food ......... farms yield this share more
##   chop ......... foresters chop this share faster (they carry no more)
##   repair_cost .. repairs cost this share less (with Cheaper repairs)
##   kill_gold .... gold per kill this share more, at least 1 (with Skilled looting)
##   tower_attack . units in a tower (the town hall's post too) attack this share faster
##   chart ........ places not found yet show as a rumour ("?") on the tactical map
##   tax .......... the marketplace's tax is this share lower
##   corpse_life .. corpses nearest this village rot this share later
##   sun_holy ..... (map) undead enemies take this share more holy damage
##   help_tax ..... (map) the tax on help sent between villages is this share lower
##   dive ......... (map) a siren's and an octopus's dive when hurt is this share shorter
const RELICS := {
	# Owned.
	"hawkeye": {"reach": "village", "name": "Hawk-eye relic", "desc": "+10 % tower range", "tower_range": 0.1},
	"phoenix": {"reach": "village", "name": "Phoenix feather", "desc": "units revive 20 % faster", "revive": -0.2},
	"hearth": {"reach": "village", "name": "Hearth stone", "desc": "+1 hero HP per second while resting at home", "hero_rest": 1.0},
	"harvest": {"reach": "village", "name": "Harvest idol", "desc": "+10 % food from farms", "food": 0.1},
	"woodcutters_axe": {"reach": "village", "name": "Woodcutter's axe", "desc": "foresters chop 25 % faster", "chop": 0.25},
	"masons_seal": {"reach": "village", "name": "Mason's seal", "desc": "repairs cost 20 % less", "repair_cost": 0.2},
	"tithe_box": {"reach": "village", "name": "Tithe box", "desc": "15 % more gold per kill", "kill_gold": 0.15},
	"kings_banner": {"reach": "village", "name": "Old kings' banner", "desc": "units in towers attack 10 % faster", "tower_attack": 0.1},
	"cartographers_chart": {"reach": "village", "name": "Cartographer's chart", "desc": "places not found yet show as rumours on the tactical map", "chart": 1.0},
	"toll_charter": {"reach": "village", "name": "Toll charter", "desc": "the marketplace's tax is a third lower", "tax": 0.34},
	"grave_salt": {"reach": "village", "name": "Grave salt", "desc": "corpses near the village rot 50 % later", "corpse_life": 0.5},
	# Map-wide.
	"sun_disc": {"reach": "map", "name": "Sun disc", "desc": "for everyone: the undead take 25 % more holy damage", "sun_holy": 0.25},
	"peace_ribbon": {"reach": "map", "coop": true, "name": "Peace ribbon", "desc": "for everyone: the tax on help between villages is halved", "help_tax": 0.5},
	"stormglass": {"reach": "map", "name": "Stormglass", "desc": "for everyone: sirens and octopuses stay under half as long when hurt", "dive": 0.5},
}
## Monster camps guard some far treasures: neutral monsters that stay by the
## camp and fight whoever comes close. Cleared only on the player's order.
const CAMP_CHANCE: Array[float] = [0.0, 0.5, 1.0]  # a camp guards a treasure of tier 1/2/3 (every slice has one tier-3 camp)
const CAMP_MONSTERS: Array = [["goblin", "goblin"], ["goblin", "goblin", "orc"], ["goblin", "orc", "orc", "witch"]]
const CAMP_AGGRO := 3.5  # monsters attack what comes this close to the camp
const CAMP_LEASH := 5.0  # and never follow it farther from the camp
const CAMP_HP_SCALE := 1.5  # camp monsters are a bit tougher than wave enemies
## Unit-unlock sites: dormant until their wave, then the hero unlocks the unit
## there for every player. Copies: max(1, floor(players x UNLOCK_SITE_SHARE)).
## When new units are added later: ask how each one is unlocked.
const UNLOCK_SITES := {
	"stone_circle": {"name": "Stone circle", "unlocks": "summoner", "wave": 3, "distance": [12.0, 18.0], "visit_time": 5.0,
		"rumour": "Travellers speak of an old stone circle somewhere in the wilderness. Whoever finds it can call forth summoners.",
		"awake": "The stone circle has awakened. The hero can unlock the summoner there (Explore mode)."},
	"mage_tower": {"name": "Mage's tower", "unlocks": "apprentice", "wave": 5, "distance": [15.0, 22.0], "visit_time": 5.0,
		"rumour": "Travellers speak of a mage's tower lost in the wilderness. Whoever finds it can train apprentices.",
		"awake": "A light shines in the mage's tower. The hero can unlock the apprentice there (Explore mode)."},
	"chapel": {"name": "Ruined chapel", "unlocks": "acolyte", "wave": 6, "distance": [16.0, 24.0], "visit_time": 5.0,
		"rumour": "Travellers speak of a ruined chapel where a light still burns. Whoever finds it can ordain acolytes.",
		"awake": "Light falls through the roof of the ruined chapel. The hero can unlock the acolyte there (Explore mode)."},
}
const UNLOCK_SITE_SHARE := 0.5
## Ruined watchtowers: claimed by the hero (Explore mode), restored by a builder.
const RUINED_TOWERS := Vector2i(0, 2)  # per slice
const RUIN_DISTANCE := Vector2(12.0, 40.0)
const RUIN_CLAIM_TIME := 5.0
## Monster lairs: their look by zone (1x1 or 2x2).
const LAIRS := {"mountain": "lair_cave", "pine": "lair_tree", "swamp": "lair_ruin", "ash": "lair_pit", "steppe": "lair_crypt"}
const LAIRS_PER_SLICE := Vector2i(0, 2)
const LAIR_DISTANCE := 25.0
## Every lair gets a winding road to the network: bent through one or two
## waypoints pushed this share of its length off the straight line (at least
## LAIR_ROAD_BEND_MIN tiles; one bend from LAIR_ROAD_BENDS.x tiles long, two
## from .y), over extra cost noise.
const LAIR_ROAD_BEND := Vector2(0.25, 0.4)
const LAIR_ROAD_BEND_MIN := 2.0
const LAIR_ROAD_BENDS := Vector2(5.0, 16.0)
const LAIR_ROAD_NOISE := 0.8
## Lairs wake up (docs/world-design.md §9.6): per slice, the first at
## LAIR_FROM_WAVE, each further one LAIR_EVERY waves later (in random order).
## An awake lair is one more spawn point for its slice's share of the wave,
## sending only its theme's kinds (those whose wave has come; goblins
## otherwise), and has guards (wave-strength). The hero can clear it: it drops
## loot and sleeps LAIR_QUIET_WAVES waves, then wakes again.
const LAIR_FROM_WAVE := 10
const LAIR_EVERY := 3
const LAIR_QUIET_WAVES := 3
const LAIR_THEMES := {
	"lair_cave": {"name": "cave", "kinds": ["orc", "gargoyle"], "guards": ["orc", "orc", "goblin"]},
	"lair_tree": {"name": "hollow tree", "kinds": ["goblin", "rat", "spider_mother"], "guards": ["goblin", "goblin", "goblin"]},
	"lair_ruin": {"name": "sunken ruin", "kinds": ["skeleton", "witch"], "guards": ["skeleton", "skeleton", "witch"]},
	"lair_pit": {"name": "smoking pit", "kinds": ["orc", "gargoyle"], "guards": ["orc", "orc", "goblin"]},
	"lair_crypt": {"name": "crypt", "kinds": ["skeleton", "necromancer", "vampire"], "guards": ["skeleton", "skeleton", "skeleton"]},
}
## A cleared lair's loot (a sack at its door): x (1 + LAIR_LOOT_GROWTH per
## wave past LAIR_FROM_WAVE); sometimes a relic instead (one the clearing
## village doesn't have yet).
const LAIR_LOOT := {"gold": [60, 100], "materials": [20, 40]}
const LAIR_LOOT_GROWTH := 0.1
const LAIR_RELIC_CHANCE := 0.25
## Mines on the outer edge of mountain ranges, linked to the roads, worked
## by one miner (first to arrive). Walking up to one unlocks the miner for all.
const MINES_PER_SLICE := 1.0  # x the map type's "mines"
const MINE_DISTANCE := 10.0  # from any village
const MINE_GOLD_RATE := 0.25  # gold per second
const MINE_REACH := 2.0

## Sight: explored tiles are only "under surveillance" (enemies visible) near
## observers. Building sight is BUILDING_SIGHT + size / 2 (whole tiles) around the anchor tile.
const UNIT_SIGHT := 4.0  # villagers and soldiers outside the walls
## Every unit of ours outside (villagers, the hero, soldiers, summons,
## caravans) also explores the fog this close around it, whatever it's doing.
## The hero earns XP for it like for exploring. Explorers see further.
const UNIT_REVEAL := 1.8
const HUT_SIGHT := 4.0  # every intact hut
const GATE_SIGHT := 3.0  # every gate, manned or not
const LIGHTSTONE_SIGHT := 5.0  # light stones watch this far, entirely passively
const BUILDING_SIGHT := 3.0  # every other finished building
const TOWER_SIGHT_BONUS := 0.7  # manned towers see this far beyond their range

## Buildings the player can order. "size" is the square footprint in tiles;
## "defense" its defence class (DEFENSE_CLASSES).
const BUILDINGS := {
	"tower": {
		"name": "Watchtower", "cost": {"materials": 30}, "build_time": 8.0, "size": 1, "art": "watchtower", "defense": "stone_defense",
		"desc": "Built in the wilderness by a builder. Station an archer on it.",
	},
	"farm": {
		"name": "Farm", "cost": {"materials": 50}, "build_time": 12.0, "size": 3, "art": "farm_field", "defense": "civilian",
		"desc": "3x3, outside the walls. Produces food while a farmer works it.",
	},
	"hut": {
		# (Never built new: a ruined hut is rebuilt for REPAIR_SHARE of this, i.e. 40.)
		"name": "Village Hut", "cost": {"materials": 80}, "build_time": 10.0, "size": 1, "art": "hut", "defense": "civilian",
		"desc": "Houses one civilian. Can only be rebuilt on a ruined lot.",
	},
	"camp": {
		"name": "Worker Camp", "cost": {"materials": 25}, "build_time": 6.0, "size": 1, "art": "worker_camp", "defense": "civilian",
		"desc": "Base for one forester, who cuts nearby trees for building material.",
	},
	"barracks": {
		"name": "Barracks", "cost": {"materials": 20, "gold": 30}, "build_time": 16.0, "size": 2, "art": "barracks", "defense": "wood_defense",
		"desc": "2x2. Units wait on its benches (1 per level, up to 3) and turn out when enemies come near. Upgrade for more benches and range.",
	},
	"training": {
		"name": "Training Grounds", "cost": {"materials": 40, "gold": 40}, "build_time": 14.0, "size": 2, "art": "training_grounds", "defense": "wood_defense",
		"desc": "2x2. Station a military unit here; the hero (in Train mode) passes on her XP to level it up for free.",
	},
	"lightstone": {
		"name": "Light Stone", "cost": {"materials": 20}, "build_time": 10.0, "size": 1, "art": "light_stone", "defense": "stone_defense",
		"desc": "Rune pillar that lights up the land around it. Needs no one to man it.",
	},
	# One per village, on a road (MARKET; docs/market-design.md). Off in the
	# campaign unless a scenario switches it on (Scenario.market).
	"market": {
		"name": "Marketplace", "cost": {"materials": 90, "gold": 30}, "build_time": 20.0, "size": 3, "art": "market", "defense": "civilian",
		"desc": "3x3, by a road; one per village. Buy food and material for gold; a trader sells your surplus by trade caravan. Rats eat its food.",
	},
	# The merchant's trade stall (docs/scenarios-design.md §7.4): only in the
	# campaign's scenarios that allow it ("campaign": never in a normal game).
	# Its level is its stage (STALL_LEVELS); the merchant works it.
	"stall": {
		"name": "Trade Stall", "cost": {"materials": 30}, "build_time": 12.0, "size": 2, "art": "stall", "defense": "civilian",
		"campaign": true,
		"desc": "2x2. The merchant's stall: while he tends it, gold buys building material and food from his stock. Rats eat his goods.",
	},
	# The guild's warehouse (scenario 4: it must not fall); prebuilt by a
	# scenario, never placed by the player. Enemies breaking in go for it as
	# for a hut and plunder it (WAREHOUSE).
	"warehouse": {
		"name": "Guild Warehouse", "cost": {"materials": 80}, "build_time": 20.0, "size": 2, "art": "warehouse", "defense": "civilian",
		"campaign": true,
		"desc": "2x2. The guild's stock. Enemies that break in go for it as for a hut and plunder it.",
	},
	# The battlefield's graveyard by the chapel (scenario 6); prebuilt by the
	# scenario. Gatherers carry the fallen (Corpse.fallen) here to be buried.
	"graveyard": {
		"name": "Graveyard", "cost": {"materials": 40}, "build_time": 16.0, "size": 3, "art": "graveyard", "defense": "civilian",
		"campaign": true,
		"desc": "3x3. Gatherers carry the fallen of the battlefield here and bury them, so no necromancer can raise them again.",
	},
	# The druids' grove by their stone circle (scenario 7): barracks whose
	# benches only druids sit on; prebuilt by the scenario at level 3.
	"grove": {
		"name": "Druids' Grove", "cost": {"materials": 40}, "build_time": 16.0, "size": 2, "art": "grove", "defense": "wood_defense",
		"campaign": true,
		"desc": "2x2. The druids' own barracks by their stone circle. They turn out for enemies near it, but take no orders.",
	},
	# The harbour village's church (scenario 9): prebuilt by the scenario in
	# its place inside the walls ("inside": a prebuilt one may stand there).
	# The priests keep the First King's Hand there once it is home (Church).
	"church": {
		"name": "Church", "cost": {"materials": 120}, "build_time": 30.0, "size": 3, "art": "church", "defense": "civilian",
		"campaign": true, "inside": true,
		"desc": "3x3, inside the walls. The priests' church, where they keep the First King's Hand once it is home.",
	},
}

## The guild warehouse (Warehouse; docs/scenarios-design.md §7.7):
## raid_damage: HP an enemy that gets to it takes (it is gone then, as after
## burning a hut).
const WAREHOUSE := {"raid_damage": 50.0}

## The battlefield's fallen (scenario 6; Corpse.fallen, Graveyard): a
## gatherer carries "carry" of them per trip (the dead are heavy), and lays
## each in its grave in "bury_time" seconds.
const FALLEN := {"carry": 1, "bury_time": 4.0}

## The trade stall's stages (Building.level 1-3): peddler, stall, guild market.
## "stock": goods it holds at most (a lot sold takes its "amount" of goods);
## "refill": goods per minute while the merchant tends it; "lots": what gold
## buys, {good: {"amount", "gold"}}.
const STALL_LEVELS: Array[Dictionary] = [
	{"name": "Peddler's Stall", "stock": 30, "refill": 6.0,
		"lots": {"materials": {"amount": 10, "gold": 15}, "food": {"amount": 10, "gold": 12}}},
	{"name": "Trade Stall", "stock": 60, "refill": 12.0,
		"lots": {"materials": {"amount": 15, "gold": 20}, "food": {"amount": 15, "gold": 15}}},
	{"name": "Guild Market", "stock": 120, "refill": 24.0,
		"lots": {"materials": {"amount": 25, "gold": 30}, "food": {"amount": 25, "gold": 22}}},
]

## The marketplace (Market; docs/market-design.md): one per village, 3x3,
## touching a road. Gold is the only currency. "levels" (index = level - 1):
## the upgrade's "cost" and "work_time" (like towers), "stock": goods of each
## kind the guild's buying stock and the for-sale pile hold at most,
## "caravans": the village's own trade caravans on the road at once, "tax":
## the guild tax: the share taken from sales to the guild at the map edge (none
## between players). "buy": a lot bought for gold ({good: {"amount", "gold"}},
## filled from other players' for-sale piles first, then the guild's stock);
## "sell": gold one lot of a good fetches at the edge before the tax; "lot": goods put up for
## sale (or taken back) per order. "start_stock": share of "stock" a new market
## has. The trader packs "pack_rate" goods per second into a load of at most
## "load"; a load leaves when full or when the pile is empty. The guild's
## caravans: one at a time, every "restock_every" seconds while the stock has
## room, carrying "restock" x that level's "stock" of each good. Trade caravans
## have "hp" and walk at "speed"; out on the road they turn back when a
## visible enemy is within "blocked_radius" of the way ahead (looking
## "look_ahead" waypoints on); none sets off while one is that close to its
## route. "finder_fee": gold for salvage of the guild's goods brought back,
## as a share of what the goods cost to buy. Equipment (docs/market-design.md
## §8, only where Game.items_enabled): "item_offer" random items on offer,
## rolled anew by each guild caravan that arrives, each for "item_gold";
## buying one needs no trader, only room in the armoury. Relics
## (docs/market-design.md §8): every "relic_after" seconds of a trader tending
## the market (his stationed time; it pauses while he is away) he brings a new
## relic for sale (Relics.pool), for "relic_gold": one not bought by then is
## gone, one bought leaves the offer empty until then. Selling an item or a
## relic (§8.1, a trader needed): the guild pays "item_sell" x its buying
## price ("item_gold" / "relic_gold"), minus the guild tax, on arrival. In
## co-op an asking price at or below that waits "edge_delay" seconds of the
## trader's time for another player, then the guild buys it; "price_steps":
## the market dialog's buttons for the asking price. An item is a load of its
## own, packed in "item_pack_time" seconds. Co-op demands (*Ask the others*):
## for "demand_lots" lots of a good, at most one per player every
## "demand_cooldown" seconds of game time (another ask meanwhile does nothing,
## and nothing says so: it only keeps the other players' logs readable). The
## market dialog shows at most "dialog_items" of the village's items and relics
## to sell (most copies first, then the newest), the rest behind a button to the
## armoury.
const MARKET := {
	"levels": [
		{"stock": 120, "caravans": 1, "tax": 0.3},
		{"cost": {"materials": 80, "gold": 20}, "work_time": 20.0, "stock": 200, "caravans": 2, "tax": 0.2},
		{"cost": {"materials": 140, "gold": 40}, "work_time": 30.0, "stock": 320, "caravans": 3, "tax": 0.1},
	],
	"buy": {"food": {"amount": 20, "gold": 24}, "materials": {"amount": 20, "gold": 30}},
	"sell": {"food": 14, "materials": 18},
	"lot": 20,
	"start_stock": 0.5,
	"pack_rate": 2.0,
	"load": 60,
	"restock_every": 90.0,
	"restock": 0.4,
	"hp": 60.0,
	"speed": 1.2,
	"blocked_radius": 4.0,
	"look_ahead": 12,
	"finder_fee": 0.15,
	"item_offer": 3,
	"item_gold": 160,
	"relic_after": 300.0,
	"relic_gold": 320,
	"item_sell": 0.6,
	"edge_delay": 15.0,
	"price_steps": [-50, -10, 10, 50],
	"item_pack_time": 6.0,
	"demand_lots": 5,
	"demand_cooldown": 3.0,
	"dialog_items": 3,
}

## Tower range in tiles. Towers own the range; units own damage and speed.
const TOWER_RANGE := {"tower": 3.6, "wall_tower": 4.8}
## Tower levels (wall towers and watchtowers alike start at 1). Levels only add
## range for the stationed unit. Upgrading costs building material and a
## builder's time; the tower keeps fighting meanwhile.
## Levels 4 and 5 only with the Fortifications IV / V advancements
## (ADVANCEMENTS "max_piece_level"; Village.max_piece_level).
const TOWER_LEVELS: Array[Dictionary] = [
	{"range_bonus": 0.0},
	{"range_bonus": 0.8, "cost": {"materials": 30}, "work_time": 8.0},
	{"range_bonus": 1.6, "cost": {"materials": 55}, "work_time": 12.0},
	{"range_bonus": 2.2, "cost": {"materials": 90}, "work_time": 16.0},
	{"range_bonus": 2.8, "cost": {"materials": 130}, "work_time": 20.0},
]
## Without the Fortifications advancements, walls, gates and towers stop at this level.
const PIECE_BASE_MAX_LEVEL := 3

## Building HP (docs/siege-design.md §2): max HP per kind and level (index =
## level - 1; kinds without levels have one entry). Huts have 1: any enemy
## that reaches one burns it. Upgrades add the difference to the current HP.
const BUILDING_HP := {
	"gate": [80.0, 160.0, 320.0, 480.0, 640.0],
	"wall": [100.0, 200.0, 400.0, 600.0, 800.0],
	"wall_tower": [200.0, 400.0, 800.0, 1200.0, 1600.0],
	"tower": [100.0, 200.0, 400.0, 600.0, 800.0],
	"barracks": [150.0, 250.0, 400.0],
	"farm": [100.0],
	"camp": [50.0],
	"lightstone": [80.0],
	"training": [150.0],
	"stall": [100.0, 150.0, 200.0],
	"market": [150.0, 250.0, 400.0],
	"warehouse": [500.0],  # (10 thieves' plunder: WAREHOUSE.raid_damage)
	"graveyard": [150.0],
	"grove": [400.0, 400.0, 400.0],
	"church": [400.0],
	"hut": [1.0],
	"town_hall": [400.0, 600.0, 800.0],
}
## The village's pieces were never bought: their price and build time count
## for repairs (and tear-down shares, should they ever be torn down).
const PIECE_PRICES := {
	"gate": {"cost": {"materials": 40}, "build_time": 10.0},
	"wall": {"cost": {"materials": 30}, "build_time": 10.0},
	"wall_tower": {"cost": {"materials": 60}, "build_time": 14.0},
	# (Its build time is the repair time from devastated: one builder makes it
	# well inside the last stand on Hard, TOWN_HALL "last_stand".)
	"town_hall": {"cost": {"materials": 120}, "build_time": 30.0},
}
## Gate and wall levels (all start at 1): only more HP (BUILDING_HP) and a
## look. Like tower upgrades: building material and a builder's time.
const PIECE_LEVELS := {
	"gate": [{}, {"cost": {"materials": 30}, "work_time": 8.0}, {"cost": {"materials": 60}, "work_time": 12.0},
		{"cost": {"materials": 100}, "work_time": 16.0}, {"cost": {"materials": 150}, "work_time": 20.0}],
	"wall": [{}, {"cost": {"materials": 35}, "work_time": 8.0}, {"cost": {"materials": 70}, "work_time": 12.0},
		{"cost": {"materials": 110}, "work_time": 16.0}, {"cost": {"materials": 160}, "work_time": 20.0}],
}
## What a village's pieces are made of (docs/siege-design.md §2a). "art" prefixes
## their art names (stone: the plain names: "wall_2", "sandstone_wall_2", "wood_hut":
## a tent); "factor" scales the HP (BUILDING_HP), prices and upgrade costs
## (PIECE_PRICES, PIECE_LEVELS, TOWER_LEVELS: each amount rounded, at least 1) and
## build and upgrade times of walls, gates and wall towers (PIECE_MATERIAL_SCALED;
## a hut only looks the part). Every piece has its own (map files, format 5); the
## generator gives a village one material, by map type (PIECE_MATERIAL_BY_MAP_TYPE,
## else stone): sandstone in the desert, basalt by volcanoes, sea-worn pale
## limestone on the coast, rough dry-stone granite (round
## brochs for towers) in the highlands. Ice (blocks of glacier ice under
## snow, icicles, igloos for huts) has no map type: only hand-made maps have it. Wood is an improvised
## palisade with tents for forward outposts: only hand-made maps have it.
## "hall": the name its town hall goes by instead (wood's is the Field Command,
## a war tent; TownHall.display_name).
const PIECE_MATERIALS := {
	"stone": {"name": "Stone", "art": "", "factor": 1.0, "defense": "stone_defense"},
	"sandstone": {"name": "Sandstone", "art": "sandstone_", "factor": 1.0, "defense": "stone_defense"},
	"basalt": {"name": "Basalt", "art": "basalt_", "factor": 1.0, "defense": "stone_defense"},
	"limestone": {"name": "Limestone", "art": "limestone_", "factor": 1.0, "defense": "stone_defense"},
	"granite": {"name": "Granite", "art": "granite_", "factor": 1.0, "defense": "stone_defense"},
	"ice": {"name": "Ice", "art": "ice_", "factor": 1.0, "defense": "stone_defense"},
	"wood": {"name": "Wood", "art": "wood_", "factor": 0.6, "defense": "wood_defense", "hall": "Field Command"},
}
const PIECE_MATERIAL_ORDER: Array[String] = ["stone", "sandstone", "basalt", "limestone", "granite", "ice", "wood"]
## The pieces whose HP, costs and times the material's factor scales.
const PIECE_MATERIAL_SCALED: Array[String] = ["wall", "gate", "wall_tower", "town_hall"]
## The town hall (docs/village-design.md §3a, §3b): one per village, 2x2, placed
## by the map. "levels": upgrades like towers (index = level - 1). From level
## "post_from" it holds a tower post with a watchtower's range at level
## "post_range_level" (TOWER_RANGE.tower + that TOWER_LEVELS range_bonus).
## From level "bench_from" one barracks bench on its front tile (HallBench),
## turning out with the range of a barracks at level "bench_range_level".
## "last_stand": seconds to repair it to full HP once devastated, per difficulty
## (the one value difficulty scales besides enemy strength and loot);
## "retry_factor": that times this for a co-op village that gets a villager
## again while its hall is devastated.
const TOWN_HALL := {
	"size": 2,
	"levels": [{}, {"cost": {"materials": 80}, "work_time": 20.0}, {"cost": {"materials": 140}, "work_time": 30.0}],
	"post_from": 2,
	"post_range_level": 3,
	"bench_from": 3,
	"bench_range_level": 1,
	"last_stand": {"easy": 150.0, "normal": 110.0, "hard": 75.0},
	"retry_factor": 1.5,
}
const PIECE_MATERIAL_BY_MAP_TYPE := {"volcanic": "basalt", "desert": "sandstone", "coast": "limestone", "highlands": "granite"}


## Art name `art` ("wall_2", "gate_ruin", "wall_tower_front") in `material`: "wood_wall_2".
static func piece_art(material: String, art: String) -> String:
	return str(PIECE_MATERIALS[material]["art"]) + art


## `cost` with every amount times `factor`, rounded, at least 1 (advancements' discounts).
static func scaled_cost(cost: Dictionary, factor: float) -> Dictionary:
	if is_equal_approx(factor, 1.0):
		return cost.duplicate()
	var out := {}
	for k in cost:
		out[k] = maxi(1, roundi(float(cost[k]) * factor)) if int(cost[k]) > 0 else cost[k]
	return out


## `cost` for a piece of `material`: every amount times its factor, rounded, at least 1.
static func material_cost(cost: Dictionary, material: String) -> Dictionary:
	var f := float(PIECE_MATERIALS[material]["factor"])
	var out := {}
	for k in cost:
		out[k] = maxi(1, roundi(float(cost[k]) * f)) if int(cost[k]) > 0 else cost[k]
	return out


## Repairs (docs/siege-design.md §4): building material only, REPAIR_SHARE of
## the material spent on the building (price plus paid upgrades) times the
## missing share of its HP (rounded up); a builder's REPAIR_TIME_SHARE of its
## build time times that share. A devastated building costs half of what went
## into it; a ruined watchtower is restored the same way, a ruined hut rebuilt.
const REPAIR_SHARE := 0.5
const REPAIR_TIME_SHARE := 1.0
## Enemies at the village (docs/siege-design.md §5).
const SIEGE := {
	"approach": 3,  # tiles around the village's pieces where enemies leave their road
	"hp_per_step": 10.0,  # an intact barrier counts one step's detour per this much HP
	"switch_margin": 3.0,  # steps cheaper before an enemy leaves the barrier it hits
	"rescan": 0.5,  # s between an enemy's second thoughts at a barrier
	"rebuild_interval": 0.4,  # s: a stale field is rebuilt at most this often
	"slip_time": 4.0,  # s an intact gate holds a rat or thief ("entry": "slip")
	"slow_cost": 20,  # field cost of a step on shallow water or swamp (ground: 10)
	# Inside, a raider takes the nearest intact hut with this chance, else the
	# nearest other target (the town hall, a building inside; §5.3).
	"raid_hut_weight": 0.5,
}
## Lurkers (docs/enemies-design.md §9): kinds on foot that can't break
## anything ("siege" 0: necromancer, siren, spider mother, snake). At a
## village with no breach they roam outside its walls, never further from
## them than SIEGE.approach + leash tiles, a stretch of `stretch` tiles at a
## time with a rest of `rest` s between, each kind going for what it wants
## (EnemyBehavior.lurk_goal); kinds with "lurk_shy" keep tower_margin tiles
## beyond the reach of manned towers. A breach and they go in. Once only
## enemies that can't get in are left of a wave (lurkers, rats) and every
## lurker has lurked min_time s, after `linger` s they leave: rats vanish,
## lurkers walk back the way they came and vanish at the map edge, no loot.
const LURK := {
	"leash": 4.0,
	"stretch": [2.0, 5.0],
	"rest": [1.0, 3.0],
	"tower_margin": 1.0,
	"min_time": 20.0,
	"linger": 30.0,
}

const CIVILIANS := {
	"builder": {
		"name": "Builder", "cost": {"food": 30}, "speed": 1.7,
		"desc": "Walks to construction sites and builds them.",
	},
	"farmer": {
		"name": "Farmer", "cost": {"food": 25}, "speed": 1.5,
		"desc": "Works one farm and carries its food home.",
		"works_at": "farm",  # new farmers go straight to a farm without one
	},
	"explorer": {
		"name": "Explorer", "cost": {"food": 25}, "speed": 2.0,
		"desc": "Scouts the fog on their own. Flees from enemies.",
	},
	"gatherer": {
		"name": "Gatherer", "cost": {"food": 30}, "speed": 1.6,
		"desc": "Collects enemy corpses once it's safe, for gold and a little food.",
	},
	"forester": {
		"name": "Forester", "cost": {"food": 25}, "speed": 1.5,
		"desc": "Works from a worker camp, chopping nearby trees for building material.",
		"works_at": "camp",
	},
	"miner": {
		"name": "Miner", "cost": {"food": 30}, "speed": 1.5,
		"desc": "Works a mine in the mountains for gold. Stays at the mine, safe inside; one miner per mine.",
	},
	# One per village ("max"); works at the marketplace (MARKET).
	"trader": {
		"name": "Trader", "cost": {"food": 30}, "speed": 1.5, "max": 1,
		"desc": "Works at the marketplace: packs the goods you put up for sale and sends them off by trade caravan. One per village.",
		"works_at": "market",
	},
	# Can't be recruited: only a campaign scenario has one (Pell; docs/scenarios-design.md §7.4).
	"merchant": {
		"name": "Merchant", "cost": {}, "speed": 1.5, "recruit": false,
		"desc": "Tends the trade stall: while he is there, gold buys his goods. Flees from enemies.",
		"works_at": "stall",
	},
	# Can't be recruited: only a campaign scenario has one (Wenna, scenario 4;
	# docs/scenarios-design.md §7.7). Stays in her hut, the guild house.
	"guildmaster": {
		"name": "Guild Master", "cost": {}, "speed": 1.2, "recruit": false,
		"desc": "Keeps the guild's books in the guild house and never leaves it. She dies if it burns.",
		"stays_home": "keeping the guild's books",
	},
	# Can't be recruited: Anselm, the battlefield's priest (scenario 6), and
	# scenario 9's priests. At home ("stays_home": what he does there);
	# Anselm walks his rounds too (Resident.rounds: the chapel, the graveyard).
	"priest": {
		"name": "Priest", "cost": {}, "speed": 1.1, "recruit": false,
		"desc": "Prays for the dead, in his house or at the graves. He runs home from enemies, and dies if his house burns.",
		"stays_home": "praying for the dead",
	},
	# Can't be recruited: Fiona, the old king's daughter (scenario 7). Stays in
	# her house.
	"princess": {
		"name": "Princess", "cost": {}, "speed": 1.2, "recruit": false,
		"desc": "The old king's daughter holds her court in her house and never leaves it. She dies if it burns.",
		"stays_home": "holding her court",
	},
}
## The role that works at buildings of `kind` ("" if none), from "works_at".
static func worker_role(kind: String) -> String:
	for role in CIVILIANS:
		if CIVILIANS[role].get("works_at", "") == kind:
			return role
	return ""


const CIVILIAN_ORDER: Array[String] = ["builder", "farmer", "forester", "explorer", "gatherer", "miner", "trader", "merchant", "guildmaster", "priest", "princess"]
## Unit kinds and villager roles that have to be unlocked first, and how
## (docs/world-design.md §9.4, §9.6). Unlocks are global: for every village.
const LOCKED := {"summoner": "stone_circle", "apprentice": "mage_tower", "acolyte": "chapel", "miner": "mine"}

## Villagers have HP: any enemy can hurt them (they flee, never fight); at 0
## they die. At home they heal CIVILIAN_REGEN per second. Thick-skinned
## (ADVANCEMENTS "civilian_hp") raises the max HP, never the regen.
const CIVILIAN_HP := 20.0
const CIVILIAN_REGEN := 2.0
const FOOD_UPKEEP := 0.05  # food per civilian per second
## Every military unit eats too (docs/village-design.md §2a), wherever it is
## (post, bench, reserve, walking, downed); the hero and summons never do.
## Food per second: base x (1 + per_level x (level - 1)), x spec for a
## specialisation (a "branch_of" kind). Scenario.army_upkeep scales it.
const MILITARY_UPKEEP := {"base": 0.02, "per_level": 0.1, "spec": 1.2}
## While a village's food is at 0 (hungry), every military unit of it moves
## this share slower, takes this share more damage, and its attack, shot,
## cast, summon, heal and war-cry timers run this share slower.
const HUNGER_PENALTY := 0.2
## While food stays at 0, a villager starves every STARVATION_INTERVAL game
## seconds (named villagers last: Population.starve_victim); the HUD's
## food-shortage warning counts down the last STARVATION_WARNING seconds.
const STARVATION_INTERVAL := 15.0
const STARVATION_WARNING := 5.0
## HUD warning "nobody can build" once the build queue has waited this long
## (game seconds; paused time doesn't count) with no builder (and the hero
## not building).
const NO_BUILDER_DELAY := 5.0

const BUILDER_REST := 3.0
## How builders (and the hero in Build mode) pick their next job from the
## build queue (Construction.claim; docs/village-design.md):
## - only jobs they can walk to from the village, and none with a visible
##   enemy within "danger_radius" tiles;
## - by bucket: the first bucket that lists both the job ("build", "repair":
##   a hut rebuild too, "upgrade", "teardown"; Construction.job_type) and the
##   building's kind ("*": any), earlier buckets first; a bucket marked
##   "last_stand" only takes the town hall's repair during its last stand;
## - any number of builders (and the hero) work one site, their progress
##   adding up: a free job goes by the order above; one that already has
##   builders is joined only if the time the help saves there is more than the
##   walk to it (the last stand's bucket skips that test: everyone goes);
## - within a bucket, jobs already started first, then the lowest score:
##   tiles from the builder minus "age_tiles_per_min" per minute in the queue;
## - a job interrupted "demote_after" times (builders fled from it) drops one
##   bucket, until its wave is over or no enemy has been near it for
##   "demote_calm" seconds;
## - a job found unreachable is skipped for "unreachable_retry" seconds;
## - a builder who finishes a job walks straight on to the next one if it is
##   within "chain_radius" tiles, instead of going home to rest first.
const BUILD_QUEUE := {
	"buckets": [
		{"jobs": ["repair"], "kinds": ["town_hall"], "last_stand": true},  # (only during its last stand: everyone goes)
		{"jobs": ["repair"], "kinds": ["gate", "wall", "town_hall"]},
		{"jobs": ["repair"], "kinds": ["hut"]},
		{"jobs": ["repair"], "kinds": ["wall_tower"]},
		{"jobs": ["upgrade"], "kinds": ["gate", "wall"]},
		{"jobs": ["upgrade"], "kinds": ["wall_tower"]},
		{"jobs": ["repair"], "kinds": ["tower", "barracks", "training", "grove"]},  # (restoring a ruined watchtower too)
		{"jobs": ["build"], "kinds": ["tower", "barracks", "training", "grove"]},
		{"jobs": ["upgrade"], "kinds": ["tower", "barracks", "training", "grove"]},
		{"jobs": ["*"], "kinds": ["*"]},
	],
	"age_tiles_per_min": 10.0,
	"danger_radius": 5.0,  # (a little more than EVADE_RADIUS)
	"demote_after": 2,
	"demote_calm": 30.0,
	"unreachable_retry": 5.0,
	"chain_radius": 12.0,
}
## Tearing down a placed building (not huts): a builder takes this share of
## its build time, and this share of the building material spent on it
## (price plus paid upgrades, rounded down) comes back.
const TEARDOWN_TIME_SHARE := 0.5
const TEARDOWN_REFUND := 0.33
const FARMER_REST := 4.0
const HARVEST_TIME := 2.5
const FARM_RATE := 0.4  # food per second while a farmer is assigned
const FARM_WATER_BONUS := 0.1  # a farm next to water (meadow: ZONES.meadow.farm_bonus)
const FARM_CAPACITY := 40.0
const EXPLORER_REVEAL := 2.6
const EVADE_RADIUS := 4.5  # civilians run home when an enemy gets this close
## A villager (or the hero) fleeing from a monster camp's guards uncovers the
## camp this far round its tile (Civilian._reveal_camps), so it can be attacked.
const CAMP_REVEAL := 1.5
const EVADE_REST := 6.0
## Fleeing (Civilian._evade; docs/village-design.md): while running, a
## villager (or the hero) looks every "check_every" seconds whether any enemy
## that scares villagers is still within "clear_radius"; none, it stops and
## goes back to work from where it stands (resume_work), no walk home.
## "away_roles" (the hero: only in Explore mode) don't run home at all: they
## run "away_distance" tiles to explored land that leads away from the
## enemies (at least "clear_radius" from each), and home only when there is
## no such place.
const FLEE := {
	"check_every": 3.0,
	"clear_radius": 6.0,  # (more than EVADE_RADIUS, so they don't turn straight back)
	"away_roles": ["explorer", "hero"],
	"away_distance": 8.0,
}
const FORESTER_CHOP_SESSION := 4.0  # seconds of chopping per trip
const FORESTER_REST := 3.0  # rest at the camp between trips
const FORESTER_MATERIAL_PER_TRIP := 3  # paid every time the forester is back at camp
const FORESTER_SEARCH_RADIUS := 10.0  # trees farther than this from the camp are ignored
## Total chopping time (seconds) before a tree falls and its tile turns to
## meadow, per tree art/flavour.
const TREE_CHOP_TIME := {"tree_pine_0": 20.0, "tree_pine_1": 28.0, "tree_pine_2": 24.0, "tree_oak": 36.0, "tree_oak_1": 36.0, "tree_oak_2": 36.0,
	"tree_dead": 10.0, "tree_dead_1": 10.0, "stump_charred": 8.0}
const GATHERER_CAPACITY := 6  # corpses carried per trip
const GATHERER_LOOT_TIME := 1.0  # seconds per corpse
const GATHERER_REST := 3.0
## A corpse is "safe" when no living enemy is this close to it.
const CORPSE_SAFE_RADIUS := 6.0
const CORPSE_LIFETIME := 240.0  # seconds before an uncollected corpse rots away
## The leash on a scout (ExploreJob, docs/village-design.md): the village's
## nearest fog worth a trip (a fog tile with at least EXPLORE.home_min_share
## of the scout's view still fog) is d steps from the village; fog more than
## d x EXPLORER_WANDER_FACTOR + EXPLORER_WANDER_SLACK steps out is past the
## leash.
const EXPLORER_WANDER_FACTOR := 3.0
const EXPLORER_WANDER_SLACK := 8
const EXPLORER_CLAIM_RADIUS := 7.0
const EXPLORER_CLAIM_PENALTY := 30
## How a scout (explorer, the hero exploring; ExploreJob, docs/village-design.md)
## picks where to go: every walkable tile it can walk to within "search_reach"
## tiles (a diagonal step counts √2) scores the fog it would uncover there
## (unexplored tiles within its sight radius) / (walk + "dist_offset"),
## x (1 + "momentum" x cos(the angle off its heading)), x "claim_factor" near
## another scout's target (EXPLORER_CLAIM_RADIUS), / (1 + "leash_pull" x the
## steps it lies past the leash), x (hero) up to 1 + "site_near_bonus" near a
## site she had to flee from (within "site_near_radius"). The best is its
## target; it walks there and picks again on arriving, or once the target has
## lost all but "replan_share" of the fog it was picked for (looked at every
## "think_every" seconds). Nothing within reach, or the best more than
## "leash_hard" steps past the leash: the village's nearest fog. The hero, fled
## from monsters at a site (claim, loot), sets it aside and looks again after
## "site_retry" seconds: back to it once the monsters she fled from are dead or
## gone from it.
## A scout's way there (Pathing.scout_path) prefers fog: a step onto
## explored land costs "explored_cost", one onto its own trail this trip
## (every tile within "trail_radius" of where it walked) "trail_cost", a step
## into fog 1.
const EXPLORE := {
	"search_reach": 40.0,
	"dist_offset": 3.0,
	"momentum": 0.6,
	"claim_factor": 0.3,
	"replan_share": 0.3,
	"think_every": 0.5,
	"home_min_share": 0.4,
	"leash_pull": 0.25,
	"leash_hard": 12,
	"explored_cost": 1.5,
	"trail_cost": 4.0,
	"trail_radius": 1,
	"site_retry": 15.0,
	"site_near_radius": 12.0,
	"site_near_bonus": 2.0,
}
## A scout (explorer, the hero exploring) that fled from a monster camp's guards
## on its way to some fog sets that fog aside, and all fog this close to it,
## while those guards live: the way there runs past them (ExploreJob).
const EXPLORER_BLOCKED_RADIUS := 4.0

## --- Advancements (docs/advancements-design.md) -------------------------------------------
## Researched at the town hall, one at a time, for a price and research time;
## one village's own, for this game only. Tier 1 needs the hall at level
## ADVANCEMENT_TIERS[1], tier 2 at ADVANCEMENT_TIERS[2]. Per advancement:
## "name", "tier", "category" (an ADVANCEMENT_CATEGORIES key), "cost" (any of gold, food and materials: paid when the
## research starts, the same share of each back on cancelling), "time"
## (research seconds), "desc"; conditions (all
## must hold): "wave" (reached), "needs" [advancements; naming both halves of an
## exclusive pair needs either of them], "deed" {"stat": a statistics
## key of this game (a key ending in ".*": the sum of every key under it, e.g.
## "lost.*" for villagers died of any cause), "count", "text"}, "coop" (only with several villages);
## "excludes": the other half of an exclusive pair (researching one locks the
## other for good). Effects (Village.adv_bonus sums them over what was researched):
##   max_piece_level  walls, gates, wall towers and watchtowers go to this level
##   targeting        "better" (a rule per unit kind: TARGETING_BETTER) or "manual" (a switch per tower)
##   attack_rate      every unit's attack, cast, summon and heal timers this share faster
##   walk             {role: share}: these villagers walk this share faster
##   civilian_hp      every villager's max HP this share more (1.0 = +100 %, double);
##                    never the hero's. Current HP stays: they heal the rest at home
##   drill            unit level-ups cost this share less gold and training XP
##   kill_gold        gold per kill this share more (at least +1)
##   corpse_gold      corpse gold (a corpse brought home, GatherJob) this share more,
##                    at least +1 where the corpse gives any
##   corpse_food      the same for a corpse's food
##   shared_vision    see the other villages' surveillance (one way)
##   crit             {"chance", "factor"}: melee units' and the hero's sword blows
##   damage           every unit's damage this share more
##   build_speed      builders and the hero build this share faster
##   repair_cost      repairs cost this share less building material
##   branch_cost      specialising costs this share less gold
##   recruit_cost     recruiting military units costs this share less gold
##   caravans         the marketplace may have this many more trade caravans on the road
##   tax              the guild tax this share lower (adds to a Toll charter)
##   camouflage       [enemy kinds]: only these notice the village's own trade
##                    caravans (TradeCaravan.noticed_by); the rest don't hold them
##                    at the market, turn them back or go for them. Accidental
##                    harm (cleave, splash, blasts) still hits them
##   tower_range      towers (watchtowers, wall towers, the town hall's post) reach
##                    this share farther; adds to the relics' tower_range
##   hall_home        the town hall houses one villager (huts are filled first);
##                    a devastated hall kills its resident and houses nobody
##   hall_passage     (co-op) the town hall's level from which it is open: the
##                    hero takes the shortest way between villages through two
##                    open halls (Village.hall_open, Hero._walk_home); a hall is
##                    open at this level or higher, not devastated, in a standing
##                    village that researched it, and only while her own village's is
##   spikes           {"chance", "share"}: a melee blow (category melee) on a standing
##                    wall or gate (not a wall tower) has this chance to cost its
##                    attacker this share of its max HP (pure; Building._spikes). A
##                    kill counts for the village under kill_by.fortifications
##   extra_wood       {"chance", "amount"}: each forester trip has this chance to
##                    carry this much more building material
##   food             farms yield this share more (adds to the ground's bonus and
##                    a Harvest idol: Farm.rate)
##   flee_radius      everyone who flees (Civilian.flee_radius, clear_radius) runs from
##                    enemies only this close (EVADE_RADIUS x this) and is clear at
##                    FLEE.clear_radius x this; planning around camps keeps EVADE_RADIUS
## An advancement with a "caravans", "tax" or "camouflage" effect is the market's: offered only
## where a marketplace can be built (Research.offered).
const ADVANCEMENT_TIERS := {1: 2, 2: 3}
## Murder holes' stakes (Building.spikes_radius): "radius" (tiles) for an enemy
## the size of "ref_size" (world px, the larger of its sprite's width and height:
## an orc's), scaled by size within "min".."max", so a rat gets small stakes and a
## mounted knight or a wrathwood big ones.
const SPIKES_FX := {"radius": 0.8, "ref_size": 57.5, "min": 0.6, "max": 2.2}
## The categories, in the research dialog's tab order: only a grouping, never a
## rule (docs/advancements-design.md §8). Each has an emblem (advancement_category_icon)
## and tints its advancements' badges (tools/art/icons.py, ADV_CATEGORY_TINTS).
const ADVANCEMENT_CATEGORIES := {"arms": "Arms", "stronghold": "Stronghold", "hearth": "Hearth", "frontier": "Frontier"}
const ADVANCEMENTS := {
	"fortifications_4": {"name": "Fortifications IV", "tier": 1, "category": "stronghold", "cost": {"gold": 150, "materials": 30}, "time": 60.0, "wave": 6, "max_piece_level": 4,
		"deed": {"stat": "devastated.barrier", "count": 1, "text": "wall, gate or wall tower devastated"},
		"desc": "Walls, gates, wall towers and watchtowers can be upgraded to level 4."},
	"better_targeting": {"name": "Better targeting", "tier": 1, "category": "arms", "cost": {"gold": 120}, "time": 45.0, "excludes": "manual_targeting", "targeting": "better",
		"desc": "Every tower's unit picks its targets by what it is good at attacking."},
	"manual_targeting": {"name": "Manual targeting", "tier": 1, "category": "arms", "cost": {"gold": 120}, "time": 45.0, "excludes": "better_targeting", "targeting": "manual",
		"desc": "Every tower gets a switch to choose which enemies that tower's unit focuses on."},
	"faster_attacks": {"name": "Faster attacks", "tier": 1, "category": "arms", "cost": {"gold": 180}, "time": 75.0, "wave": 10, "attack_rate": 0.1,
		"desc": "Every unit attacks 10 % faster."},
	"quick_feet": {"name": "Quick feet", "tier": 1, "category": "hearth", "cost": {"gold": 100}, "time": 45.0,
		"walk": {"forester": 0.15, "farmer": 0.15, "gatherer": 0.15, "builder": 0.15},
		"desc": "Foresters, farmers, gatherers and builders walk 15 % faster."},
	"thick_skinned": {"name": "Thick-skinned", "tier": 1, "category": "hearth", "cost": {"gold": 120, "food": 50}, "time": 60.0, "wave": 5, "civilian_hp": 1.0,
		"desc": "Double every villager's max HP."},
	"raised_platforms": {"name": "Raised platforms", "tier": 1, "category": "stronghold", "cost": {"gold": 200, "materials": 40}, "time": 75.0, "wave": 10, "tower_range": 0.1,
		"desc": "Watchtowers, wall towers and the town hall's tower reach and see 10 % farther."},
	"drill_1": {"name": "Drill I", "tier": 1, "category": "arms", "cost": {"gold": 150}, "time": 60.0, "wave": 7, "drill": 0.1,
		"desc": "A unit's level-up costs 10 % less gold and training XP."},
	"butchery": {"name": "Butchery", "tier": 1, "category": "frontier", "cost": {"gold": 100}, "time": 60.0, "excludes": "tanning", "corpse_food": 0.5,
		"desc": "A corpse brought home gives 50 % more food (at least 1 more, if it gives any)."},
	"tanning": {"name": "Tanning", "tier": 1, "category": "frontier", "cost": {"gold": 100}, "time": 60.0, "excludes": "butchery", "corpse_gold": 0.5,
		"desc": "A corpse brought home gives 50 % more gold (at least 1 more, if it gives any)."},
	"shared_vision": {"name": "Shared vision", "tier": 1, "category": "frontier", "cost": {"gold": 100}, "time": 45.0, "coop": true, "shared_vision": true,
		"desc": "You see what the other villages see (they don't see yours)."},
	"vital_points": {"name": "Eye for vital points", "tier": 1, "category": "arms", "cost": {"gold": 160}, "time": 60.0,
		"deed": {"stat": "kill_by.melee", "count": 40, "text": "melee kills (the hero's too)"}, "crit": {"chance": 0.1, "factor": 2.0},
		"desc": "Melee units and the hero's melee weapons have a 10 % chance of a critical hit for double damage."},
	"fortifications_5": {"name": "Fortifications V", "tier": 2, "category": "stronghold", "cost": {"gold": 250, "materials": 50}, "time": 90.0, "wave": 20, "needs": ["fortifications_4"], "max_piece_level": 5,
		"deed": {"stat": "devastated.barrier", "count": 3, "text": "walls, gates or wall towers devastated"},
		"desc": "Walls, gates, wall towers and watchtowers can be upgraded to level 5."},
	"more_damage": {"name": "More damage", "tier": 2, "category": "arms", "cost": {"gold": 280}, "time": 100.0, "needs": ["faster_attacks", "vital_points"], "damage": 0.1,
		"desc": "Every unit deals 10 % more damage."},
	"drill_2": {"name": "Drill II", "tier": 2, "category": "arms", "cost": {"gold": 240}, "time": 90.0, "wave": 14, "needs": ["drill_1"], "drill": 0.15,
		"desc": "A unit's level-up costs another 15 % less gold and training XP."},
	"murder_holes": {"name": "Murder holes", "tier": 2, "category": "stronghold", "cost": {"gold": 250, "materials": 50}, "time": 90.0, "needs": ["raised_platforms"],
		"spikes": {"chance": 0.05, "share": 0.05},
		"desc": "Walls and gates have a 5 % chance to deal 5 % of an enemy's max HP when it strikes them in melee."},
	"master_builders": {"name": "Master builders", "tier": 2, "category": "stronghold", "cost": {"gold": 220, "materials": 40}, "time": 75.0, "excludes": "cheaper_repairs", "build_speed": 0.25,
		"desc": "Builders and the hero build 25 % faster."},
	"cheaper_repairs": {"name": "Cheaper repairs", "tier": 2, "category": "stronghold", "cost": {"gold": 220, "materials": 40}, "time": 75.0, "excludes": "master_builders", "repair_cost": 0.25,
		"desc": "Repairs cost 25 % less building material."},
	"cheaper_specialising": {"name": "Cheaper specialising", "tier": 2, "category": "arms", "cost": {"gold": 240, "food": 80}, "time": 75.0, "excludes": "cheaper_recruits", "branch_cost": 0.2,
		"desc": "Specialising a unit costs 20 % less gold."},
	"cheaper_recruits": {"name": "Cheaper base units", "tier": 2, "category": "arms", "cost": {"gold": 240, "food": 80}, "time": 75.0, "excludes": "cheaper_specialising", "recruit_cost": 0.25,
		"desc": "Recruiting military units costs 25 % less gold."},
	"hall_quarters": {"name": "Hall quarters", "tier": 2, "category": "hearth", "cost": {"gold": 150, "food": 300}, "time": 90.0, "needs": ["thick_skinned"], "hall_home": true,
		"desc": "One villager can live in the town hall like in a hut (huts are filled first)."},
	"fearless": {"name": "Fearless", "tier": 2, "category": "hearth", "cost": {"gold": 200}, "time": 90.0, "needs": ["thick_skinned"], "flee_radius": 0.3,
		"deed": {"stat": "lost.*", "count": 1, "text": "villager died"},
		"desc": "Villagers (and the hero while building, exploring or gathering) flee only from enemies right next to them, and go back to work sooner."},
	"clean_woodcutting": {"name": "Clean woodcutting", "tier": 2, "category": "hearth", "cost": {"gold": 220, "materials": 50}, "time": 75.0, "needs": ["quick_feet"], "excludes": "crop_rotation",
		"extra_wood": {"chance": 0.6, "amount": 1},
		"desc": "Foresters bring 20 % more building material home per trip."},
	"crop_rotation": {"name": "Crop rotation", "tier": 2, "category": "hearth", "cost": {"gold": 220, "food": 50}, "time": 75.0, "needs": ["quick_feet"], "excludes": "clean_woodcutting", "food": 0.2,
		"desc": "Farms yield 20 % more food (adds to good ground and a Harvest idol)."},
	"caravan_rights": {"name": "Caravan rights", "tier": 1, "category": "frontier", "cost": {"gold": 120}, "time": 60.0, "caravans": 1,
		"desc": "Your marketplace may have one more trade caravan on the road."},
	"guild_partners": {"name": "Guild partners", "tier": 2, "category": "frontier", "cost": {"gold": 200}, "time": 75.0, "needs": ["caravan_rights"], "excludes": "camouflaged_carts", "tax": 0.25,
		"deed": {"stat": "trade.sold", "count": 10, "text": "sales delivered"},
		"desc": "The guild tax is a quarter lower (adds to a Toll charter)."},
	"camouflaged_carts": {"name": "Camouflaged carts", "tier": 2, "category": "frontier", "cost": {"gold": 200}, "time": 75.0, "excludes": "guild_partners", "needs": ["caravan_rights"], "camouflage": ["thief"],
		"deed": {"stat": "trade.sold", "count": 10, "text": "sales delivered"},
		"desc": "Your trade caravans travel almost unseen: only thieves wait for them, block them or go after them."},
	"skilled_looting": {"name": "Skilled looting", "tier": 2, "category": "frontier", "cost": {"gold": 200}, "time": 75.0, "needs": ["butchery", "tanning"], "kill_gold": 0.25,
		"deed": {"stat": "earn.gold", "count": 1000, "text": "gold earned"},
		"desc": "Earn 25 % more gold per kill (at least 1 more)."},
	"swift_aid": {"name": "Swift aid", "tier": 2, "category": "frontier", "cost": {"gold": 200, "food": 100}, "time": 75.0, "coop": true, "needs": ["shared_vision"], "hall_passage": 3,
		"desc": "The hero may quickly travel between villages' town halls. Both halls must be level 3 or higher and not devastated, and both villages must have Swift aid."},
}
## Better targeting (docs/advancements-design.md §5): the rule per unit kind
## (and summon kind); anyone not listed keeps the default. Rules: "default"
## (nearest the village centre), "weakest", "strongest", "fastest", "group"
## (most enemies around it), "pushable" (what a throw-back moves first),
## "unholy" (unholy first), "support" (the support flag first).
const TARGETING_BETTER := {
	"swiftbowman": "weakest", "crossbowman": "strongest", "apprentice": "weakest",
	"fire_mage": "group", "ice_mage": "fastest", "spatial_mage": "pushable",
	"acolyte": "unholy", "inquisitor": "unholy",
	"earth": "strongest", "fire": "group", "thorn": "fastest",
}
## Manual targeting: the switch every tower gets, in its order (the first is the default).
const TARGETING_MANUAL: Array[String] = ["default", "weakest", "strongest", "fastest", "support"]
const TARGETING_NAMES := {"default": "Nearest the centre", "weakest": "Weakest first", "strongest": "Strongest first",
	"fastest": "Fastest first", "support": "Support first", "group": "Biggest group", "pushable": "What it can throw back", "unholy": "Unholy first"}
## "group": enemies within this many tiles of a target count as its group.
const TARGETING_GROUP_RADIUS := 1.5


## --- Military (docs/military-design.md) ------------------------------------------------
## Every unit goes up to MAX_UNIT_LEVEL. Stats are given for level 1 and level 10
## ("stats": key -> [level 1, level 10]); levels in between follow the curve
## (t = 0 at level 1 .. 1 at level 10, value = a + (b - a) * t^curve; "curve"
## for all of a unit's stats, "curves": stat -> its own exponent).
## "upgrade_cost" / "train_xp": gold / hero XP to reach level 2 and level 10
## (along the same curve), "branch_cost": gold to turn into this specialisation.
## A specialisation's level 1 is never weaker than its base unit's level 3
## (where it branches: HP, DPS, summons), and its level 10 is stronger than
## the base unit's level 10 (tests/military_bot.gd).
## Roles: "ranged" (towers or barracks; own "range" in the field, never upgraded,
## always below the smallest tower range), "melee" (barracks only), "summoner"
## (summons elementals; no attack of its own), "healer" (heals allies around it),
## "support" (High Priest: an aura, see docs/acolyte-design.md).
## Optional: "glow" (a soft pulsing light behind the figure: its colour),
## "cast_art" (sprite shown for a moment on every attack), "hunt" (melee
## target priorities, see "inquisitor"), "aura" stat and "necro_slow" (see
## "high_priest"), "range" on a melee unit (its reach, else UNIT_MELEE_RANGE),
## "hits_flyers" (a melee unit that can go for flyers), "vs_mounted" (its
## damage factor against a mount, never the rider: docs/enemies-design.md
## §10.12) and "breaks_charge" (a charge on it gives no bonus; its blow halts a
## mount for MOUNTED halt_time s and spends its charge), the war cry (see
## "warrior") and rage and lifesteal (see "berserker").
## "short_desc": a specialisation's few words on its upgrade dialog card (what
## it does; written by hand, the behaviour itself is code).
const MAX_UNIT_LEVEL := 10
## From this level a base unit can also turn into level 1 of a specialisation.
const BRANCH_MIN_LEVEL := 3
## Seconds a downed unit needs to come back: level 1 / level 10 (linear between).
const UNIT_REVIVE_TIME := [30.0, 45.0]
## HP per second a unit heals on a barracks bench, or unused in the reserve.
const UNIT_REGEN := 1.0
## Field combat (barracks sorties): melee reach, and how far beyond the
## barracks' range units chase before turning back.
const UNIT_MELEE_RANGE := 0.8
const SORTIE_LEASH := 2.0

const MILITARY := {
	"archer": {
		"name": "Archer", "role": "ranged", "posts": ["tower", "barracks"], "recruit": true,
		"cost": {"gold": 40}, "speed": 1.8, "attack": "arrow", "range": 2.6,
		"desc": "Shoots arrows, from a tower or out of the barracks.",
		"stats": {"hp": [30.0, 90.0], "damage": [7.0, 40.0], "cooldown": [1.0, 0.45]},
		"upgrade_cost": [45, 300], "train_xp": [30, 400],
		"branches": ["crossbowman", "swiftbowman"],
	},
	"crossbowman": {
		"name": "Crossbowman", "role": "ranged", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "archer", "branch_cost": {"gold": 100},
		"speed": 1.6, "attack": "bolt", "range": 3.2, "pierce": true,  # (piercing: for shielded enemies, later)
		"desc": "Slow, heavy crossbow bolts; reaches further than an archer in the field.",
		"short_desc": ["slow, heavy bolts", "longer reach"],
		"stats": {"hp": [44.0, 100.0], "damage": [60.0, 240.0], "cooldown": [2.25, 1.7]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"swiftbowman": {
		"name": "Swiftbowman", "role": "ranged", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "archer", "branch_cost": {"gold": 100},
		"speed": 2.0, "attack": "swift_arrow", "range": 2.6,
		"desc": "A hail of light arrows: tiny hits, very fast.",
		"short_desc": ["very fast, light arrows"],
		"stats": {"hp": [44.0, 95.0], "damage": [7.5, 18.0], "cooldown": [0.3, 0.18]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"shield_bearer": {
		"name": "Shield Bearer", "role": "melee", "posts": ["barracks"], "recruit": true,
		"cost": {"gold": 50}, "speed": 1.3, "attack": "strike",
		"desc": "Barracks only. Huge shield, lots of HP, little damage: holds enemies up.",
		"stats": {"hp": [55.0, 180.0], "damage": [3.0, 12.0], "cooldown": [1.2, 0.9]},
		"upgrade_cost": [40, 250], "train_xp": [30, 350],
		"branches": ["warrior", "berserker", "halberdier"],
	},
	# War cry: out on a sortie, at once and then every cry_interval s, every ally
	# within cry_radius tiles (units out, tower units, summons, heroes, himself)
	# is hasted by "cry" for "cry_time" s: all its attack, summon and heal timers
	# run 1 + cry times as fast. One haste per unit, never stacked: an equal or
	# stronger cry refills it, a weaker one counts once it has run out.
	"warrior": {
		"name": "Warrior", "role": "melee", "posts": ["barracks"], "recruit": false,
		"branch_of": "shield_bearer", "branch_cost": {"gold": 100},
		"speed": 1.4, "attack": "strike", "cry_interval": 10.0, "cry_radius": 2.5,
		"desc": "Barracks only. Mail, shield and sword, the most HP of all; his war cry makes allies near him attack faster.",
		"short_desc": ["the most HP of all"],
		"stats": {"hp": [90.0, 300.0], "damage": [6.0, 30.0], "cooldown": [1.15, 0.85], "cry": [0.1, 0.5], "cry_time": [3.0, 5.0]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	# Rage: his strike interval x (1 - rage x share of HP missing). Lifesteal:
	# while below lifesteal_below of his max HP, he gets back "lifesteal" x the
	# HP his blows really take (never above his max).
	"berserker": {
		"name": "Berserker", "role": "melee", "posts": ["barracks"], "recruit": false,
		"branch_of": "shield_bearer", "branch_cost": {"gold": 100},
		"speed": 1.6, "attack": "strike", "lifesteal_below": 0.5,
		"desc": "Barracks only. A great axe and no armour: the more HP he has lost, the faster he strikes, and when low he heals from his blows.",
		"short_desc": ["heals on hits when low"],
		"stats": {"hp": [85.0, 200.0], "damage": [8.0, 71.0], "cooldown": [1.15, 0.8], "rage": [0.3, 0.8], "lifesteal": [0.1, 0.25]},
		"curves": {"lifesteal": 1.5},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"halberdier": {
		"name": "Halberdier", "role": "melee", "posts": ["barracks"], "recruit": false,
		"branch_of": "shield_bearer", "branch_cost": {"gold": 100},
		"speed": 1.3, "attack": "strike", "range": 1.2, "hits_flyers": true,
		"vs_mounted": 2.5, "breaks_charge": true,
		"desc": "Barracks only. A long halberd reaches farther than other blades, up to flyers, and is the bane of riders.",
		"short_desc": ["hits flyers", "bane of riders"],
		"stats": {"hp": [85.0, 200.0], "damage": [9.0, 76.0], "cooldown": [1.25, 0.85]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"summoner": {
		"name": "Summoner", "role": "summoner", "posts": ["tower", "barracks"], "recruit": true,
		"cost": {"gold": 60}, "speed": 1.4, "summon": "earth",
		"desc": "Summons earth elementals while enemies are near. Fragile, no attack of its own.",
		"stats": {"hp": [18.0, 50.0], "interval": [6.0, 2.5], "max_summons": [2.0, 8.0], "summon_hp": [20.0, 90.0], "summon_damage": [4.0, 18.0]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
		"branches": ["fire_summoner", "druid"],
	},
	"fire_summoner": {
		"name": "Fire Summoner", "role": "summoner", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "summoner", "branch_cost": {"gold": 100},
		"speed": 1.4, "summon": "fire",
		"desc": "Summons fire elementals, fast: quick and frail, they burn themselves up and explode when they die.",
		"short_desc": ["fast, exploding fire elementals"],
		"stats": {"hp": [26.0, 55.0], "interval": [3.0, 1.6], "max_summons": [4.0, 8.0], "summon_hp": [36.0, 95.0], "summon_damage": [7.5, 20.0]},
		"upgrade_cost": [70, 300], "train_xp": [45, 400],
	},
	"apprentice": {
		"name": "Apprentice", "role": "ranged", "posts": ["tower", "barracks"], "recruit": true,
		"cost": {"gold": 55}, "speed": 1.6, "attack": "orb", "range": 2.8,
		"desc": "A young mage: whirling dark-blue orbs. Grows into a specialised mage.",
		"stats": {"hp": [20.0, 60.0], "damage": [8.0, 40.0], "cooldown": [1.0, 0.55]},
		"upgrade_cost": [50, 300], "train_xp": [35, 400],
		"branches": ["fire_mage", "ice_mage", "healing_mage", "spatial_mage"],
	},
	"fire_mage": {
		"name": "Fire Mage", "role": "ranged", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "apprentice", "branch_cost": {"gold": 120},
		"speed": 1.6, "attack": "fireball", "range": 2.8,
		"desc": "Fireballs that explode: an apprentice's damage, splashed over whole groups.",
		"short_desc": ["deals fire AoE"],
		"stats": {"hp": [29.0, 65.0], "damage": [16.0, 42.0], "cooldown": [0.95, 0.55], "splash": [1.2, 1.8]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"ice_mage": {
		"name": "Ice Mage", "role": "ranged", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "apprentice", "branch_cost": {"gold": 120},
		"speed": 1.6, "attack": "frost", "range": 2.8,
		"desc": "Frost orbs: a bit more damage, and the enemy hit is slowed for a while.",
		"short_desc": ["slows enemies"],
		"stats": {"hp": [29.0, 65.0], "damage": [16.0, 44.0], "cooldown": [0.95, 0.55], "slow": [0.7, 0.4], "slow_time": [2.0, 3.5]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"healing_mage": {
		"name": "Healing Mage", "role": "healer", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "apprentice", "branch_cost": {"gold": 120},
		"speed": 1.6, "attack": "heal",
		"desc": "No damage. Heals every allied unit and hero around it (not summons): in a tower as far as the tower reaches, elsewhere within its own radius.",
		"short_desc": ["no damage"],
		"stats": {"hp": [29.0, 65.0], "heal": [6.0, 30.0], "cooldown": [3.0, 1.4], "radius": [2.5, 3.5]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"spatial_mage": {
		"name": "Spatial Mage", "role": "ranged", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "apprentice", "branch_cost": {"gold": 120},
		"speed": 1.6, "attack": "warp", "range": 2.8,
		"desc": "An apprentice's damage, and the enemy hit is thrown back along its road.",
		"short_desc": ["teleports enemies back"],
		"stats": {"hp": [29.0, 65.0], "damage": [16.0, 42.0], "cooldown": [0.95, 0.55], "push": [1.5, 4.0]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	"acolyte": {
		"name": "Acolyte", "role": "ranged", "posts": ["tower", "barracks"], "recruit": true,
		"cost": {"gold": 50}, "speed": 1.7, "attack": "holy_beam", "range": 1.6,
		"glow": "#ffe9a0", "cast_art": "unit_acolyte_cast",
		"desc": "Prays, and a beam of holy light falls on the enemy from above. Short reach out of the barracks; holy damage hurts the undead most.",
		"stats": {"hp": [30.0, 90.0], "damage": [6.5, 36.0], "cooldown": [1.0, 0.48]},
		"upgrade_cost": [50, 300], "train_xp": [35, 400],
		"branches": ["inquisitor", "high_priest"],
	},
	# Holy melee. Target: the lowest "effective distance" (real distance minus
	# the bonus of the enemy's class) among enemies within the barracks' reach;
	# a class's enemies farther than its max are ignored. Classes: "witch"
	# (the witch), "unholy" (ENEMIES "unholy", or raised). It drops its fight
	# only for an enemy at least hunt_switch tiles better.
	"inquisitor": {
		"name": "Inquisitor", "role": "melee", "posts": ["barracks"], "recruit": false,
		"branch_of": "acolyte", "branch_cost": {"gold": 100},
		"speed": 1.6, "attack": "smite",
		"hunt": {"witch": {"bonus": 4.0, "max": 7.0}, "unholy": {"bonus": 2.0, "max": 5.0}}, "hunt_switch": 1.0,
		"desc": "Holy cross and warhammer. Hunts witches first, then the undead, then anything else. Barracks only.",
		"short_desc": ["holy melee, barracks only", "hunts witches and undead"],
		"stats": {"hp": [45.0, 140.0], "damage": [17.0, 57.0], "cooldown": [1.1, 0.75]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	# No attack: a weak melee counter-strike (damage / cooldown) when hit in
	# melee. Aura: allies within reach (on a tower the tower's range, out of
	# the barracks on a sortie its own "range") deal +aura x damage (the
	# strongest aura counts, never stacked); necromancers in it, or raising a
	# corpse in it, take necro_slow x as long.
	"high_priest": {
		"name": "High Priest", "role": "support", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "acolyte", "branch_cost": {"gold": 100},
		"speed": 1.5, "attack": "strike", "range": 2.6, "glow": "#fff2c0", "necro_slow": 2.0,
		"desc": "Blesses every ally around it: more damage for units, towers, the hero and summons. Units downed on a barracks bench in it get back on their feet sooner. Necromancers raise slower near it.",
		"short_desc": ["faster revives on benches", "slows necromancy"],
		"stats": {"hp": [44.0, 95.0], "aura": [0.02, 0.2], "revive": [1.25, 3.0], "damage": [3.0, 10.0], "cooldown": [1.4, 1.0]},
		"upgrade_cost": [60, 300], "train_xp": [40, 400],
	},
	# The summoner's plant branch (docs/military-design.md §3b): thornlings,
	# slow and sturdy, whose every blow roots the enemy in place for "root"
	# seconds (then it is immune for a while: SUMMONS.thorn.root_immunity).
	# Scenario 7's grove druids are druids that take no orders
	# (MilitaryUnit.bound).
	"druid": {
		"name": "Druid", "role": "summoner", "posts": ["tower", "barracks"], "recruit": false,
		"branch_of": "summoner", "branch_cost": {"gold": 100},
		"speed": 1.3, "summon": "thorn",
		"desc": "Calls up thornlings: slow and tough, and every blow roots the enemy in place for a moment.",
		"short_desc": ["thornlings root enemies"],
		"stats": {"hp": [26.0, 56.0], "interval": [5.0, 2.5], "max_summons": [3.0, 8.0], "summon_hp": [36.0, 100.0], "summon_damage": [7.2, 23.0], "root": [0.6, 1.2]},
		"upgrade_cost": [70, 300], "train_xp": [45, 400],
	},
}
## Recruitable units in the Army tab (specialisations come from upgrades).
const MILITARY_ORDER: Array[String] = ["archer", "shield_bearer", "summoner", "apprentice", "acolyte"]
## Kinds in tech-tree order (base unit, then its specialisations).
const MILITARY_TREE: Array[String] = ["archer", "crossbowman", "swiftbowman", "shield_bearer", "warrior", "berserker", "halberdier", "summoner", "fire_summoner", "druid", "apprentice", "fire_mage", "ice_mage", "healing_mage", "spatial_mage", "acolyte", "inquisitor", "high_priest"]

## What a unit's attack looks like and does. "projectile": art of the shot
## ("" = no shot); "whirl": the shot spins; "arc": arrows fly on an arc.
## Effects: "splash" (damage to others within the unit's "splash" radius,
## times splash_share), "slow" (the unit's "slow" speed factor for "slow_time"
## s), "push" (thrown back "push" tiles along its road, once per push_immunity s),
## "heal" (heals allies within the unit's "radius"); "burst": an effect played
## on the target with every hit (Burst kinds).
const ATTACKS := {
	"arrow": {"projectile": "arrow", "arc": true, "sound": "shoot", "category": "projectile"},
	"swift_arrow": {"projectile": "swift_arrow", "arc": true, "sound": "shoot", "category": "projectile"},
	"bolt": {"projectile": "crossbow_bolt", "arc": false, "speed": 900.0, "sound": "shoot", "category": "projectile"},
	"orb": {"projectile": "arcane_orb", "whirl": true, "speed": 420.0, "sound": "hit", "category": "magical"},
	"fireball": {"projectile": "fireball", "whirl": true, "speed": 380.0, "splash_share": 0.6, "explode": true, "sound": "hit", "category": "fire"},
	"frost": {"projectile": "frost_orb", "whirl": true, "speed": 420.0, "sound": "hit", "category": "magical"},
	"warp": {"projectile": "warp_orb", "whirl": true, "speed": 460.0, "push_immunity": 4.0, "sound": "hit", "category": "magical"},
	"heal": {"projectile": "", "sound": "recruit", "category": "holy"},
	"strike": {"projectile": "", "sound": "hit", "category": "melee"},
	# The hero's weapons (ITEMS "attack"): a burning blade, a holy blade, thrown axes.
	"flame_blade": {"projectile": "", "sound": "hit", "category": "fire"},
	"blessed_blade": {"projectile": "", "sound": "hit", "category": "holy"},
	"throwing_axe": {"projectile": "throwing_axe", "whirl": true, "speed": 620.0, "sound": "shoot", "category": "projectile"},
	"holy_beam": {"projectile": "", "burst": "holy_beam", "sound": "recruit", "category": "holy"},
	"smite": {"projectile": "", "burst": "holy_flash", "sound": "hit", "category": "holy"},
}

## What kind of damage a hit does (ATTACKS "category"; enemies: "attack_category",
## melee if not given). An enemy's "resist" table scales what it takes by
## category (a vampire takes 0.67 x magical damage). The hero's sword, earth
## elementals and soldiers' strikes are melee; fireballs (and their splash)
## and fire elementals are fire, a category of its own (a wrathwood takes
## x2, water monsters x0.5). Every hit has exactly one category.
## "pure" (a raised enemy's drain, a flame burning itself up) is never scaled.
## "poison" comes as a dose over time (POISON, Poison): every tick is a poison hit.
const DAMAGE_CATEGORIES: Array[String] = ["melee", "projectile", "magical", "fire", "holy", "poison", "pure"]
## The library's Damage page (Library._damage), one entry per category: its
## name, picture and a short text. Who deals it and who resists it are read
## from ATTACKS, SUMMONS, HERO and ENEMIES, so only a new category needs a line here.
const DAMAGE_INFO := {
	"melee": {"name": "Melee", "art": "unit_shield_bearer", "text": "Close combat: blades, hammers, fists, claws and teeth."},
	"projectile": {"name": "Projectile", "art": "unit_archer", "text": "Arrows and bolts."},
	"magical": {"name": "Magical", "art": "unit_apprentice", "text": "Spells: arcane orbs, frost and warp, a witch's bolt, a leviathan's water."},
	"fire": {"name": "Fire", "art": "unit_fire_mage", "text": "Fireballs and living flame. Wood burns well; what lives in the water hardly at all."},
	"holy": {"name": "Holy", "art": "unit_acolyte", "text": "The light of the acolyte line. It sears the undead."},
	"poison": {"name": "Poison", "art": "unit_spider_mother", "text": "A dose that hurts again and again, a little less each time, until it wears off. No building takes it; the undead and the unnatural have no blood to poison."},
	"pure": {"name": "Pure", "art": "unit_necromancer", "text": "Nothing makes it stronger or weaker: a raised enemy draining away, a fire elemental burning itself up."},
}
## A poison dose (docs/enemies-design.md §4; Poison): the first tick is the
## blow's damage, at once; every `interval` s the next, `decay` x the one
## before, until a tick would be below `cutoff` HP. The poisoner's own
## "poison" entry overrides any of these. A new dose replaces the running one
## only if it deals more in total than what that one has left.
const POISON := {"decay": 0.7, "interval": 1.0, "cutoff": 0.5}

## How buildings take each damage category (docs/siege-design.md §2b): one
## class per building ("defense" in BUILDINGS; walls, gates and wall towers by
## their material, PIECE_MATERIALS "defense"). "factors": damage taken by
## category (missing: x1). It multiplies an enemy's "siege" factor.
const DEFENSE_CLASSES := {
	"stone_defense": {"name": "Stone defence", "art": "wall_2", "text": "Stone walls, gates and towers, light stones. Arrows hardly scratch them.",
		"factors": {"poison": 0.0, "projectile": 0.5}},
	"wood_defense": {"name": "Wood defence", "art": "barracks", "text": "Palisades, barracks and training grounds. Arrows hardly scratch them, but wood burns.",
		"factors": {"poison": 0.0, "projectile": 0.5, "fire": 1.5}},
	"civilian": {"name": "Civilian", "art": "hut", "text": "Every other building. Only poison does nothing to it.",
		"factors": {"poison": 0.0}},
}
const DEFENSE_ORDER: Array[String] = ["stone_defense", "wood_defense", "civilian"]


## The factor on damage of `category` to a building of defence class `defense`.
static func defense_factor(defense: String, category: String) -> float:
	return float(DEFENSE_CLASSES[defense]["factors"].get(category, 1.0))

## Summoned elementals: "hp" and "damage" multiply the summoner's summon_hp
## and summon_damage; "speed" is in tiles per second; "category": what their
## blows do (DAMAGE_CATEGORIES).
## "regen" (optional): share of its max HP it heals per second while idle
## (no target, and SUMMON.regen_delay seconds since its last blow or hurt).
## "self_damage": share of the damage it deals that it loses itself, as HP.
## "explode" (optional): killed, it bursts: "explode" x its blow's damage, of its
## own category, to every enemy within "explode_radius" tiles (flyers too, not
## divers). Dismissed (its summoner withdrawn, downed, specialised) it doesn't.
const SUMMONS := {
	"earth": {"name": "Earth Elemental", "art": "unit_earth_elemental", "hp": 1.0, "damage": 1.0, "speed": 1.1, "self_damage": 0.0, "hover": false, "category": "melee", "regen": 0.04},
	# Fire elementals hover and flicker; frail and quick, they burn themselves with
	# every blow (self_damage) and explode when they die.
	"fire": {"name": "Fire Elemental", "art": "unit_fire_elemental", "hp": 0.5, "damage": 2.5, "speed": 1.8, "self_damage": 0.25, "hover": true, "category": "fire", "regen": 0.04, "explode": 2.5, "explode_radius": 1.2},
	# The druid's thornlings: slow and tough; each blow roots the enemy (the
	# druid's "root" seconds); a rooted enemy is then immune to roots for
	# root_immunity seconds. Flyers can't be rooted (nor reached).
	"thorn": {"name": "Thornling", "art": "unit_thornling", "hp": 1.5, "damage": 0.8, "speed": 0.8, "self_damage": 0.0, "hover": false, "category": "melee", "root_immunity": 2.0, "regen": 0.04},
}

## Barracks levels: benches (unit slots) and how near enemies must come before
## everyone on the benches turns out. Upgrades cost material and a builder's time.
const BARRACKS_LEVELS: Array[Dictionary] = [
	{"slots": 1, "range": 4.0},
	{"slots": 2, "range": 5.0, "cost": {"materials": 60}, "work_time": 10.0},
	{"slots": 3, "range": 6.0, "cost": {"materials": 90}, "work_time": 14.0},
]


## A unit's stat at `level` (0-based: 0 = level 1), from the curve (see MILITARY).
static func unit_stat(kind: String, key: String, level: int) -> float:
	var spec: Dictionary = MILITARY[kind]
	var ends: Array = spec["stats"][key]
	var curve: float = spec.get("curves", {}).get(key, spec.get("curve", 1.0))
	return _curve(ends[0], ends[1], clampi(level, 0, MAX_UNIT_LEVEL - 1), MAX_UNIT_LEVEL, curve)


## Food per second a unit of `kind` at `level` (0-based) eats (MILITARY_UPKEEP).
static func unit_upkeep(kind: String, level: int) -> float:
	var u: Dictionary = MILITARY_UPKEEP
	var spec_x: float = u["spec"] if MILITARY[kind].has("branch_of") else 1.0
	return float(u["base"]) * (1.0 + float(u["per_level"]) * level) * spec_x


## Gold to go from `level` to the next one (0-based), or {} at the top.
static func unit_upgrade_cost(kind: String, level: int) -> Dictionary:
	if level >= MAX_UNIT_LEVEL - 1:
		return {}
	var spec: Dictionary = MILITARY[kind]
	var ends: Array = spec["upgrade_cost"]
	var v := _curve(ends[0], ends[1], level, MAX_UNIT_LEVEL - 1, spec.get("curve", 1.0))
	return {"gold": roundi(v / 5.0) * 5}


## Hero XP for the next level at the training grounds (before the difficulty factor).
static func unit_train_xp(kind: String, level: int) -> float:
	if level >= MAX_UNIT_LEVEL - 1:
		return 0.0
	var spec: Dictionary = MILITARY[kind]
	var ends: Array = spec["train_xp"]
	return roundf(_curve(ends[0], ends[1], level, MAX_UNIT_LEVEL - 1, spec.get("curve", 1.0)))


## Seconds a downed unit of `level` needs to revive.
static func unit_revive_time(level: int) -> float:
	return lerpf(UNIT_REVIVE_TIME[0], UNIT_REVIVE_TIME[1], float(clampi(level, 0, MAX_UNIT_LEVEL - 1)) / (MAX_UNIT_LEVEL - 1))


## Value `i` of `n` steps from `first` to `last` (t^curve; 1 = linear).
static func _curve(first: float, last: float, i: int, n: int, curve: float) -> float:
	if n <= 1:
		return last
	return lerpf(first, last, pow(float(i) / float(n - 1), curve))
## Training XP needed is multiplied by this per difficulty (see Settings).
const TRAIN_XP_DIFFICULTY := {"easy": 0.8, "normal": 1.0, "hard": 1.5}
## Training and gold mix: a unit's training progress towards its next level
## takes this share of it off that level's gold price (1.0: 1:1, so 60 % trained
## leaves 40 % of the gold to pay). Never off a specialisation.
const TRAIN_GOLD_DISCOUNT := 1.0

## The hero: a fighter who can also do a little of every villager job.
## She has no hut, eats nothing and doesn't count as a villager.
const HERO := {
	"name": "Hero", "hp": 60.0, "speed": 1.8,
	# Train: after a unit levels up she waits this many real seconds (whatever the
	# game speed) before training on, so her mode can be changed to keep her XP.
	"train_pause": 4.0,
	"damage": 8.0, "attack_cooldown": 0.9, "attack_range": 0.8,
	"category": "melee",  # his sword's damage (DAMAGE_CATEGORIES)
	"sight": 4.0,  # surveillance while outside
	"alert_radius": 6.0,  # Defend: enemies this close to the village's walls (the whole wall ring, measured from its rect) draw her out
	"leash": 14.0,  # Defend: she won't chase farther than this from the centre
	"build_efficiency": 0.5,  # "a little" of each job: half a builder's speed
	"explore_reveal": 1.8,  # explorers see 2.6
	"gather_capacity": 2,  # gatherers carry 6
	"train_rate": 10.0,  # XP per second passed on at the training grounds
	"rest_regen": 3.0,  # HP per second while idle in the village centre
	# Resting (Rest mode) inside the town hall: max(max HP x hall_regen_share,
	# hall_regen_min) per second; a devastated hall: the centre's rate.
	"hall_regen_share": 0.04,
	"hall_regen_min": 8.0,
	"rest_delay": 3.0,  # seconds of idling there before the HP starts coming back
	"camp_give_up": 3.0,  # seconds with none of an ordered camp's monsters she can get to: she gives the order up
	# Fighting hurt: below this share of her max HP her "hit" and "kill" XP is
	# multiplied, rising in a straight line from x1 at the share to
	# "low_hp_xp_top" at 0 HP (her HP as the blow lands, before any healing from it).
	"low_hp_xp_below": 0.5,
	"low_hp_xp_top": 3.0,
}
## How the hero looks as she walks, fights and builds (HeroLook; docs/items-design.md
## §6.1): a shadow, an armless body and an arm holding what she wields, one
## arm picture per frame (tools/art/hero_look.py reads the frame counts here).
## Only a picture: it reads her blows, it never times them.
const HERO_LOOK := {
	"walk_frames": 3,  # hero_arm_<weapon>_walk_<n>; frame 0 is the resting pose
	"walk_step": 0.2,  # tiles walked per walking frame
	"swing_frames": 6,  # hero_arm_<weapon>_swing_<n>
	"strike_frame": 2,  # the swing frame her blow lands on, the same for every weapon
	# A swing's seconds at haste x1 (haste speeds a swing up as it does her
	# cooldown): the frames before the strike frame, the strike frame, the frames
	# after it. Together shorter than HERO "attack_cooldown".
	"wind_up": 0.12, "strike": 0.08, "recover": 0.24,
	"hammer_frames": 4,  # hero_arm_hammer_<n>: building and repairing
	"hammer_frame_time": 0.11,
	"lunge": 3.0,  # px her body leans towards her foe on a blow
	# Still pictures of her (library, statistics): the part of her pieces' canvas
	# shown, [x, y, w, h] in 1x units from her feet.
	"still_crop": [-24, -56, 52, 62],
}
## XP the hero earns per action (training earns none). Her XP is a float:
## fractions add up, and it is always shown as whole XP rounded down.
## The hero spends her own XP on levels (the level-up button in her panel).
## HP and sword damage run from level 1 (HERO "hp" / "damage") to
## HERO_MAX_LEVEL; "xp_cost" is the XP from level 1 to 2 ... up to the last
## level. Being downed loses her unspent XP, never her levels.
const HERO_MAX_LEVEL := 20
const HERO_LEVELS := {"hp": [60.0, 320.0], "damage": [8.0, 64.0], "xp_cost": [50.0, 400.0]}


## A hero stat ("hp", "damage") at `level` (0-based).
static func hero_stat(key: String, level: int) -> float:
	var r: Array = HERO_LEVELS[key]
	return lerpf(r[0], r[1], float(clampi(level, 0, HERO_MAX_LEVEL - 1)) / (HERO_MAX_LEVEL - 1))


## XP to go from `level` (0-based) to the next one, or 0 at the top.
static func hero_level_cost(level: int) -> int:
	if level >= HERO_MAX_LEVEL - 1:
		return 0
	var r: Array = HERO_LEVELS["xp_cost"]
	return roundi(lerpf(r[0], r[1], float(level) / maxf(HERO_MAX_LEVEL - 2, 1)))


const HERO_XP_PER_ACTION := {
	"hit": 2,  # a hit in combat (more when she is hurt: HERO "low_hp_xp_below")
	"kill": 10,  # extra, for the blow that kills the enemy (on top of its "hit")
	"build_second": 1.5,  # each second of building work (construction, upgrade, tear-down, repair)
	"explore": 1,  # each exploring step that uncovers new tiles
	"corpse": 4,  # each corpse picked up
	"loot": 10,  # each treasure looted (not for picking up dropped loot)
	"salvage": 8,  # each load of salvage brought back to the market
}

## The hero's equipment (docs/items-design.md §3, §6). Four slots; an empty
## slot is its default item (ITEM_DEFAULTS), which is exactly the plain hero:
## a default has no effect keys and is never an item in the armoury.
## Every equipment item works while worn. Effect keys (all optional; numbers
## are modifiers, never flat stats, so they hold at every level):
##   Factors (x; worn items' factors multiply, and with every other source):
##     damage ...... her blows' damage        cooldown .... time between blows
##     reach ....... her blade's reach        speed ....... walking speed
##     taken ....... damage she takes          flyer_taken . damage flyers deal her
##     gather ...... what she carries gathering   build ... her building speed
##     xp .......... XP she earns              explore ..... how far she sees exploring
##   resist ...... {category: x damage taken of that category}
##   block ....... {category: chance a hit of that category is blocked whole}
##   attack ...... weapon: an ATTACKS key; its "category" replaces her sword's,
##                 a "projectile" makes her a thrower (range: "range" tiles)
##   hits_flyers . her blade reaches flyers (as the halberdier's)
##   flame ....... a burning blade: reaches a siren in water (Enemy.melee_ok)
##   poison ...... a dose with each blow, its first tick this share of the hit
##   lifesteal ... heals her this share of the damage dealt
##   behind ...... [share, reach]: the enemy behind the target (on the line from
##                 her through it, within reach of the spot a tile beyond) takes
##                 the share too
##   circle ...... [radius, share]: every enemy within radius takes share x her blow
##                 (the target too); she still picks where to stand
##   no_shore_reach  her blade keeps its own reach against one on deep water
##                 (no AQUA melee_reach from the shore): such a one is no target
##                 unless in that reach (feather boots: she walks out to it)
##   thorns ...... share of a melee hit's damage dealt back to the attacker (pure)
##   net ......... [cooldown, range, seconds]: thrown at her target on its own:
##                 it can't move or attack (Enemy.net); never at water-only
##                 kinds, "pin_proof" ones or named ones
##   ghost_light . ghosts within this many tiles of her are revealed
##   free_walk ... crosses forest, deep water and walls (Pathing.free_path), no
##                 ground slows her, deep water doesn't drown her
##   immovable ... nothing moves or holds her (Unit.immovable): songs, grapples,
##                 roots, nets; terrain still slows her
## "name", "desc" (the library's and the armoury's text; no numbers), "slot".
## Equipment works only while worn; it is never a relic (docs/items-design.md §2).
## "campaign": a campaign item (docs/items-design.md §5): only a scenario gives
## it, kept in Village.items; never worn, never in the armoury, a random
## source, a market, a sale or a map file (Config.ordinary_item).
const ITEM_SLOTS: Array[String] = ["weapon", "armour", "accessory", "movement"]
const ITEM_SLOT_NAMES := {"weapon": "Weapon", "armour": "Armour", "accessory": "Accessory", "movement": "Movement"}
const ITEM_DEFAULTS := {"weapon": "longsword", "armour": "leather_armour", "accessory": "soldiers_helmet", "movement": "soldiers_boots"}
## The town hall's armoury: equipment not worn and the village's relics, at most "cap" together.
const ARMOURY := {"cap": 12}
## Where items come from (docs/items-design.md §5; ItemDrops). Every item that
## isn't a default can come from any source, all equally likely (a scenario
## may narrow that, Scenario.item_pool). Only where Game.items_enabled.
##   camp .......... chance per monster camp that one of its guards carries an item
##   lair .......... chance, each time a lair wakes, that one of its guards carries one
##   lair_loot ..... chance a cleared lair's sack holds an item (after LAIR_RELIC_CHANCE)
##   wave_from ..... late-wave carriers only from this wave on
##   wave .......... chance per wave (from wave_from) that one wave enemy carries one
##   treasure ...... chance a generated treasure of tier 2 or 3 that holds
##                   gold holds an item instead (never a shrine; a relic first)
##   treasure_max .. items in treasures per village slice at most
##   treasure_gold . gold a treasure holding an item pays where items are off
##   drop_radius ... tiles around a fallen carrier searched for a free spot
##                   for the sack (none: the item is lost)
## A carrier is never a water-only, flying, "pin_proof" or named enemy.
const ITEM_SOURCES := {
	"camp": 0.35,
	"lair": 0.5,
	"lair_loot": 0.15,
	"wave_from": 8,
	"wave": 0.3,
	"treasure": 0.35,
	"treasure_max": 2,
	"treasure_gold": 120,
	"drop_radius": 6,
}
## "blow_fx": the small effect a weapon's blow leaves where it lands (a Burst
## kind; HeroLook.blow_fx). The plain longsword has none, as no soldier's strike does.
const ITEMS := {
	# Weapons.
	"longsword": {"slot": "weapon", "name": "Longsword", "desc": "Her own sword: plain melee."},
	"flame_sword": {"slot": "weapon", "name": "Flame sword", "attack": "flame_blade", "flame": true, "blow_fx": "blow_flame",
		"desc": "A burning blade: fire instead of melee. Wood burns, ghosts feel it, water monsters hardly do."},
	"poison_sword": {"slot": "weapon", "name": "Poison-coated sword", "poison": 0.4, "blow_fx": "blow_poison",
		"desc": "Melee, and every blow leaves a poison dose. The undead, aberrations and buildings ignore it."},
	"cleaver": {"slot": "weapon", "name": "Cleaver", "lifesteal": 0.25, "blow_fx": "blow_cleave",
		"desc": "A butcher's blade: what she deals heals her."},
	"mace": {"slot": "weapon", "name": "Mace", "behind": [0.5, 0.9], "blow_fx": "blow_thud",
		"desc": "Hits through: the enemy behind her target takes part of the blow."},
	"lance": {"slot": "weapon", "name": "Lance", "reach": 1.75, "hits_flyers": true, "blow_fx": "blow_thrust",
		"desc": "A longer reach, up to flyers, as the halberdier's."},
	"great_axe": {"slot": "weapon", "name": "Great axe", "circle": [1.4, 0.6], "no_shore_reach": true, "blow_fx": "blow_sweep",
		"desc": "A full circle of blows: every enemy around her, each for less. Too unwieldy to strike from the shore at what is out on deep water."},
	"blessed_blade": {"slot": "weapon", "name": "Blessed blade", "attack": "blessed_blade", "blow_fx": "blow_holy",
		"desc": "Holy damage: it sears the undead and reaches ghosts."},
	"throwing_axes": {"slot": "weapon", "name": "Throwing axes", "attack": "throwing_axe", "range": 3.2, "damage": 0.8, "blow_fx": "blow_chips",
		"desc": "A short ranged attack: she throws from a few tiles away, at flyers too. No blade, so no critical hits."},
	# Armour.
	"leather_armour": {"slot": "armour", "name": "Leather armour", "desc": "Her own leathers: no effect."},
	"full_plate": {"slot": "armour", "name": "Full plate", "speed": 0.8, "taken": 0.7,
		"desc": "Slower, but she takes less damage."},
	"bearskin": {"slot": "armour", "name": "Bearskin", "speed": 1.1, "damage": 1.2, "taken": 1.25,
		"desc": "Wild: faster, harder blows, but she takes more damage."},
	"buckler": {"slot": "armour", "name": "Buckler", "block": {"melee": 0.25, "projectile": 0.25},
		"desc": "Blocks some melee and projectile hits entirely."},
	"magical_shield": {"slot": "armour", "name": "Magical shield", "block": {"magical": 0.5},
		"desc": "Negates some magical hits entirely."},
	"thorn_mail": {"slot": "armour", "name": "Thorn mail", "thorns": 0.3,
		"desc": "Whoever strikes her in melee is cut by the thorns."},
	# Accessories.
	"soldiers_helmet": {"slot": "accessory", "name": "Soldier's helmet", "desc": "Her own helmet: no effect."},
	"net": {"slot": "accessory", "name": "Net", "net": [12.0, 3.0, 3.0],
		"desc": "Thrown on its own now and then: her target is pinned and can't attack for a few seconds. Never water-only enemies or the mightiest foes."},
	"rose_necklace": {"slot": "accessory", "name": "Rose necklace", "resist": {"poison": 0.4},
		"desc": "Poison hurts her far less."},
	"ring_of_might": {"slot": "accessory", "name": "Ring of might", "damage": 1.2,
		"desc": "Harder blows."},
	"lantern": {"slot": "accessory", "name": "Lantern", "ghost_light": 3.5,
		"desc": "Ghosts near her show themselves: solid, they can be fought."},
	"gatherers_satchel": {"slot": "accessory", "name": "Gatherer's satchel", "gather": 2.0,
		"desc": "She carries more when gathering."},
	"builders_gloves": {"slot": "accessory", "name": "Builder's gloves", "build": 1.6,
		"desc": "She builds faster."},
	"scholars_tome": {"slot": "accessory", "name": "Scholar's tome", "xp": 1.25,
		"desc": "She earns more XP."},
	# Movement.
	"soldiers_boots": {"slot": "movement", "name": "Soldier's boots", "desc": "Her own boots: no effect."},
	"swift_boots": {"slot": "movement", "name": "Swift boots", "speed": 1.25,
		"desc": "She walks faster."},
	"feather_boots": {"slot": "movement", "name": "Feather boots", "free_walk": true, "cooldown": 1.3, "flyer_taken": 2.0,
		"desc": "Free movement: she crosses forest, deep water and walls, and nothing slows her. Her blows come slower, and flyers hit her much harder. Deep water can't drown her."},
	"heavy_boots": {"slot": "movement", "name": "Heavy steel boots", "speed": 0.85, "immovable": true,
		"desc": "Slower, but nothing moves or holds her: no song, grapple, roots or net. Swamp and shallow water still slow her."},
	"pathfinders_boots": {"slot": "movement", "name": "Pathfinder's boots", "explore": 1.5,
		"desc": "She sees a wider area when exploring."},
	# Campaign items.
	"first_kings_hand": {"slot": "weapon", "name": "First King's Hand", "campaign": true,
		"desc": "The sword of the first king, who founded the Wardline: a relic, not a weapon for battle. Only House Aldmoor wields it."},
}
## Can a game hand `id` out, sell or trade it: an ITEMS key that is neither a
## slot's default nor a campaign item.
static func ordinary_item(id: String) -> bool:
	return ITEMS.has(id) and not ITEM_DEFAULTS.values().has(id) and not ITEMS[id].get("campaign", false)


## Is `id` a campaign item (ITEMS "campaign": the First King's Hand)?
static func campaign_item(id: String) -> bool:
	return bool(ITEMS.get(id, {}).get("campaign", false))


## An item's icon (art name; tools/art/icons.py, ITEM_ICONS, draws one for each).
static func item_icon(id: String) -> String:
	return "item_" + id


## A relic's icon (art/relic_<id>.svg, tools/art/icons.py, RELIC_ICONS: a gold-rimmed badge).
static func relic_icon(id: String) -> String:
	return "relic_" + id


## What every summoned elemental shares (their own numbers are in SUMMONS).
## HP and damage come from the summoner's level; at level 1 an earth elemental
## is as strong as a Normal goblin.
const SUMMON := {
	"attack_cooldown": 1.0,
	"attack_range": 0.8,  # close combat
	"sight": 3.5,  # notices enemies this close
	"leash": 4.0,  # wanders and chases within this distance of its tower
	"regen_delay": 2.0,  # seconds after its last blow or hurt before it heals (SUMMONS "regen")
}

## Emergency trading (docs/village-design.md §2): gold for food or building
## material from the top bar, no marketplace needed, `amount` for `gold` a
## bundle, bought `bundles` at a time. Always dearer per unit than the
## marketplace's buying (MARKET "buy"), or the marketplace would be pointless:
## market_bot checks it.
const EMERGENCY_TRADE := {
	"food": {"amount": 10, "gold": 17},
	"materials": {"amount": 10, "gold": 20},
	"bundles": [1, 5],
}

## Phones: how often (seconds) the screen's safe area (a camera cutout or
## notch the UI keeps clear of, see Layout.insets) is read again.
const SAFE_AREA_POLL := 0.5

## How big the UI is drawn (Layout, docs/ui-design.md). Phones and tablets
## (and mobile browsers) stretch the 1280x720 canvas over the screen, so the
## UI fills it at finger size. A desktop screen sizes it as if its short side
## had `desktop_rows` canvas rows (Full HD: 1x, 4K: 2x, a 1440p screen 1.33x),
## never below `min_scale` (a small laptop screen) and never larger than the
## plain stretch (the canvas never gets smaller than 1280x720). The player's
## "UI size" (Settings.ui_scale, one of `choices`, 1 = auto) multiplies this.
const UI_SCALE := {
	"desktop_rows": 1080,
	"min_scale": 0.85,
	"choices": [0.7, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5],
}

## The map view: zoom limits (1 = the art's own size; smaller sees more of the
## map) and the factor of one + / - key press (the mouse wheel uses its own).
const CAMERA_MIN_ZOOM := 0.22
const CAMERA_MAX_ZOOM := 1.6

## Picking on the map (docs/ui-design.md §7): a tap selects the front-most
## thing whose picture (an opaque pixel of its art) or footprint is under it;
## a tap on the selection there selects the next one behind it, and after the
## last one nothing. A building or map object in front of the selection that
## hides at least `see_through_share` of its picture is drawn see-through
## (alpha `see_through_alpha`) and picked after everything else there.
## `see_through_step`: world pixels between the points sampled to measure
## that; `see_through_refresh`: seconds between measuring it again while the
## selection stays.
const PICK := {
	"see_through_share": 0.15,
	"see_through_alpha": 0.45,
	"see_through_step": 10.0,
	"see_through_refresh": 1.0,
}

# --- the tactical map (M; docs/ui-design.md §12) ------------------------------------------
const TACTICAL_MAP := {
	"margin": 24.0,  # px left free round the fitted map
	"open_pad": 4.0,  # tiles round the explored land it opens on
	"min_zoom": 1.0, "max_zoom": 8.0,  # times the fitted size
	"key_zoom": 1.25,  # + / - step
	"key_pan": 700.0,  # WASD / arrows, px per real second
	"long_press": 0.5,  # s: a finger held this long centres the view and keeps the map open
	"fog_refresh": 0.5,  # s between redraws of the fog while open
	"fog_dim": 0.55,  # alpha of the dark over explored land that isn't watched
	"background": Color("14100c"),
	"site_alpha": 0.55,  # a building site's colour
	"colors": {
		"hut": Color("c0783a"), "wall": Color("4a3f36"), "gate": Color("e0bc72"), "wall_tower": Color("1a1411"),
		"tower": Color("3d342d"), "barracks": Color("7a2a1f"), "farm": Color("d8c060"), "camp": Color("8a6a3a"),
		"lightstone": Color("9fd8ff"), "other": Color("b09a7a"),
	},
	"devastated": Color("5a1810"),
	"slot": Color("f6f2e6"),  # a post's slot (tower, bench): filled while its unit sits there, a ring while free or away
	"ring": Color(0.95, 0.85, 0.5, 0.55),  # range rings
	"unit": Color("4f8fe0"), "villager": Color("7fd36b"), "hero": Color("e0b340"), "downed": Color("8a8a8a"),  # ours out in the field
	"ally_unit": Color("9a6cf0"), "ally_villager": Color("d2b8ff"),  # co-op: other villages' units (heroes, posts too) and villagers
	"enemy": Color("e0303a"), "flyer": Color("ff8a7a"), "named": Color("f2c230"), "warning": Color("ff4030"),
	"dot": 3.0,  # px radius of a unit or enemy at the fitted size (grows a little with the zoom)
	"hp_bar": Vector2(18, 4),  # px, at the fitted size
	"rumour": Color("f0d890"), "rumour_size": 20,  # a Cartographer's chart: "?" over a place not found yet (font px at the fitted size)
}


# --- the map editor (docs/map-editor-design.md) --------------------------------------------
const EDITOR := {
	"undo_steps": 100,  # edits kept for undo
	"brush_sizes": [1, 3, 5, 9],  # brush widths (tiles)
	"min_zoom": 0.05, "max_zoom": 1.6,  # isometric view (the game: CAMERA_MIN_ZOOM)
	"plan_tile_px": 16.0,  # top-down view: pixels per tile at zoom 1
	"plan_min_zoom": 0.15, "plan_max_zoom": 6.0,
	"web_large_size": 150,  # web build: maps this big or bigger warn when opened
	"name_max": 60, "author_max": 60, "description_max": 1000, "map_type_max": 40,  # file text limits
	"library_dir": "user://maps",  # your maps
	"builtin_dir": "res://data/maps",  # maps shipped with the game
}
const CAMERA_KEY_ZOOM := 1.12

# --- enemies ------------------------------------------------------------------------
## Every enemy kind in one place. Keys (all required):
##   name, art ........ display name; sprites are unit_<art> and corpse_<art>
##   desc ............. one line for the library
##   behavior ......... what it does besides walking to a gate (scripts/units/enemies/):
##                      "melee" (fights defenders in its way and villagers in reach),
##                      "witch", "rat", "thief", "necromancer", "vampire",
##                      "spider_mother", "egg" (a spider egg),
##                      "mounted" (a rider: goblin raider, Legion cavalry), "flee" (the undead horse),
##                      "ghost" (a haunting, see GHOST),
##                      "leviathan", "siren", "octopus" or "arm" (an octopus's arm)
##   hp, speed ........ hit points; tiles per second along the road
##   damage ........... close-combat damage per hit (0 = never fights in melee)
##   attack_cooldown .. seconds between melee hits
##   gold_on_kill ..... paid the moment it dies
##   gold_on_collect, food_on_collect .. paid when a gatherer brings the corpse home
##   (optional: materials_on_collect, building material, see "wrathwood")
## Behaviours may add their own keys (see "witch").
## Optional: support (true: it stands back and makes the others stronger or more
## dangerous: manual targeting's "support first" goes for it; hand-kept,
## docs/enemies-design.md §12), corpse (false: none), raid_chance (of burning a hut at the gate; 1),
## raid ("maul": kills a villager in their hut instead of burning it, see "wolf"),
## plural (its name for many, "Wolves"; default: name + "s"), first (logged
## at Info when the first one of the game comes),
## pack / pack_gap (comes in packs, see "wolf"), mount and the other mounted keys (see "goblin_raider"),
## gone (the log's words when it doesn't: "melted away"),
## split_into / split_count, colors, level, hp_bar_y (see "slime3"),
## resist (damage taken by category, see DAMAGE_CATEGORIES; holy: docs/acolyte-design.md §3),
## unholy (true: the Inquisitor hunts it; everything a necromancer raises counts too),
## library (false: no library entry of its own), library_name (its name there),
## habitat, submerges and the other water keys (see "crab" and AQUA),
## revivable (false: a necromancer can't raise its corpse),
## wake_range, wake_time, wake_jitter, rise_hp, min_hp (its corpse rises again, see "ghoul"),
## pin_proof (true: a boss; the hero's net never holds it, see ITEMS),
## fixed_hp (true: its hp is never scaled by difficulty or wave, see "spider_egg"),
## low_priority (true: towers and fighters go for it only when nothing else is in reach),
## scares (false: villagers don't run from it, see "spider_egg"),
## ethereal (true: no ground slows it, see "ghost"), hover (true: it floats, bobbing up and
## down over a shadow instead of walking), no_warning (true: no warning light
## marks its road),
## entry ("siege", the default: breaks into the village; "slip": held a while
## by an intact gate, then through it; docs/siege-design.md §5.1; "none":
## never moves, see "spider_egg"),
## siege (damage factor against walls, gates and wall towers; 0 or missing:
## it can't hurt them and lurks outside until a breach, see LURK),
## family (ENEMY_FAMILIES: what the player is told to expect; never a number),
## poison (a poisoner's dose: "decay", "interval", "cutoff"; see POISON).
## Any enemy that gets into the village burns the nearest intact hut, on every
## difficulty (the villager living there, if any, dies with it). Except
## rats (they eat food), thieves (they steal gold), vampire bats (they turn
## back at the gate), kinds with a raid (maul), and kinds with a raid_chance roll for it.
## A held wall loses no hut to ground enemies (docs/enemies-design.md §9):
## only through a breach does anything on foot get in to burn one.
## Enemy families (docs/enemies-design.md §5): a description of what may come,
## for the library and scenario texts. Nothing in the simulation reads them.
const ENEMY_FAMILIES := {
	"horde": {"name": "The Horde", "text": "Thinking monsters in warbands: numbers, wolves to ride, raids on the huts."},
	"beasts": {"name": "Beasts", "text": "Packs, speed, poison, flyers, and things that come off the road."},
	"undead": {"name": "Undead", "text": "Holy light hurts them, poison doesn't; corpses left lying rise again."},
	"aquatic": {"name": "Aquatic", "text": "They come by water and dive; fire does little to them."},
	"humans": {"name": "Humans", "text": "Thieves, witches and soldiers: tricks, ranged attacks and commanders."},
	"aberrations": {"name": "Aberrations", "text": "Unnatural things: slimes that split, stone that flies. No blood to poison."},
}
const ENEMY_FAMILY_ORDER: Array[String] = ["horde", "beasts", "undead", "aquatic", "humans", "aberrations"]
## The pastel colours a slime can roll (equal chances), see "slime3".
const SLIME_COLORS: Array[String] = ["red", "blue", "yellow", "green", "pink"]
const ENEMIES := {
	"goblin": {
		"name": "Goblin", "art": "goblin", "behavior": "melee", "family": "horde",
		"siege": 1.0,
		"desc": "The most common foe: walks the road to a gate and fights whatever blocks its way.",
		"hp": 20.0, "speed": 1.1,
		"damage": 4.0, "attack_cooldown": 1.0,
		"gold_on_kill": 3, "gold_on_collect": 1, "food_on_collect": 2,
		"resist": {"holy": 0.75},
	},
	# Same as goblins, but bones give no food.
	"skeleton": {
		"name": "Skeleton", "art": "skeleton", "behavior": "melee", "family": "undead",
		"siege": 1.0,
		"desc": "A goblin's strength in bones. Its corpse gives gold, but no food.",
		"hp": 20.0, "speed": 1.1,
		"damage": 4.0, "attack_cooldown": 1.0,
		"gold_on_kill": 3, "gold_on_collect": 3, "food_on_collect": 0,
		"resist": {"poison": 0.0, "holy": 1.25}, "unholy": true,
	},
	# A goblin's strength, undead, in packs (PACKS.ghoul; docs/enemies-design.md
	# §10.17). Its corpse rises again while a living ghoul stays within
	# wake_range for wake_time x a random wake_jitter factor (rolled anew each
	# time; x Combat.necro_slow in a High Priest's aura), with rise_hp x its
	# max HP of before, at full HP; it joins the waker's wave. A ghoul killed by
	# holy damage, or whose next max HP would be below min_hp (not scaled by
	# difficulty), is laid to rest: its corpse never rises. Gold only on kill
	# (each time), food only as a corpse.
	"ghoul": {
		"name": "Ghoul", "art": "ghoul", "behavior": "melee", "family": "undead",
		"siege": 1.0,
		"desc": "Weak, but it won't stay dead: its body gets up again while another ghoul is near, a little weaker each time. Kill the pack together, or use holy light.",
		"hp": 18.0, "speed": 1.1,
		"damage": 3.5, "attack_cooldown": 1.0,
		"gold_on_kill": 3, "gold_on_collect": 0, "food_on_collect": 2,
		"resist": {"poison": 0.0, "holy": 1.25}, "unholy": true, "revivable": false,
		"wake_range": 2.5, "wake_time": 6.0, "wake_jitter": [0.8, 1.2], "rise_hp": 0.5, "min_hp": 4.0,
	},
	# Slower and much tougher; hits hard. Gold only on kill, lots of food as a corpse.
	"orc": {
		"name": "Orc", "art": "orc", "behavior": "melee", "family": "horde",
		"siege": 1.0,
		"desc": "Slow and very tough, and it hits hard. A good meal as a corpse.",
		"hp": 55.0, "speed": 0.8,
		"damage": 11.0, "attack_cooldown": 1.2,
		"gold_on_kill": 6, "gold_on_collect": 0, "food_on_collect": 6,
		"resist": {"holy": 0.75},
	},
	# Slimes come in 3 levels, each its own kind: a slime that dies splits
	# into `split_count` of `split_into` (level 3 -> 2 x level 2 -> 2 x level 1
	# each); level 1 just dies. Each level has twice the HP and damage of the
	# one below. A spawned slime rolls one of `colors` (Enemy.color, sprite
	# unit_<art>_<color>); its halves keep it. No corpses, so nothing for the
	# necromancer. At the gate a big slime burns a hut like any enemy; the
	# smaller ones only with `raid_chance`, else they just melt away.
	"slime3": {
		"name": "Big slime", "art": "slime3", "behavior": "melee", "corpse": false, "level": 3, "family": "aberrations",
		"siege": 1.0,
		"desc": "Slain, it splits into two smaller slimes, and each of those into two more.",
		"library_name": "Slime",
		"hp": 40.0, "speed": 0.8,
		"damage": 11.0, "attack_cooldown": 1.2,
		"gold_on_kill": 3, "gold_on_collect": 0, "food_on_collect": 0,
		"split_into": "slime2", "split_count": 2,
		"resist": {"poison": 0.0},
		"colors": SLIME_COLORS, "hp_bar_y": -33.0,
	},
	"slime2": {
		"name": "Slime", "art": "slime2", "behavior": "melee", "corpse": false, "level": 2, "raid_chance": 0.25, "library": false, "family": "aberrations",
		"siege": 1.0,
		"desc": "Half of a big slime. Slain, it splits into two small slimes. In the village, it burns a hut only half of the time.",
		"hp": 20.0, "speed": 1.1,
		"damage": 5.5, "attack_cooldown": 1.2,
		"gold_on_kill": 2, "gold_on_collect": 0, "food_on_collect": 0,
		"split_into": "slime1", "split_count": 2,
		"resist": {"poison": 0.0},
		"colors": SLIME_COLORS, "hp_bar_y": -25.0,
	},
	"slime1": {
		"name": "Small slime", "art": "slime1", "behavior": "melee", "corpse": false, "level": 1, "raid_chance": 0.1, "library": false, "family": "aberrations",
		"siege": 1.0,
		"desc": "The smallest and quickest slime. It just dies. In the village, it burns a hut only a quarter of the time.",
		"hp": 10.0, "speed": 1.4,
		"damage": 2.75, "attack_cooldown": 1.2,
		"gold_on_kill": 1, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"poison": 0.0},
		"colors": SLIME_COLORS, "hp_bar_y": -19.0,
	},
	# Fragile spell-caster: no melee. Stops at manned towers in range and
	# enchants their unit (it stops shooting/summoning for a while). Spells hurt
	# earth elementals. Whoever attacks her becomes her first target.
	"witch": {
		"support": true, "name": "Witch", "art": "witch", "behavior": "witch", "attack_category": "magical", "family": "humans",
		"siege": 1.0,
		"desc": "No close combat: she stops at manned towers in range and bewitches their unit, which then stops shooting for a moment.",
		"hp": 12.0, "speed": 1.0,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 12, "gold_on_collect": 3, "food_on_collect": 1,
		"spell_range": 3.6,  # tiles: no farther than a level 1 watchtower shoots (TOWER_RANGE)
		"spell_cooldown": 2.0,
		"enchant_ratio": 0.45,  # a bewitched unit stops for 45 % of her spell cooldown (0.9 s)
		"spell_damage": 5.0,  # to elementals, the hero, units and villagers outside (tower units take none)
		"spell_speed": 5.0,  # tiles per second of the pink bolt
		# After this many casts at the same target she ignores it, unless that
		# target attacks her again (which resets its count). Stops endless stalls.
		"spell_ignore_after": 20,
	},
	# Rats come in packs (PACKS.rat), faster than anything, frail but growing
	# with the waves like the rest. They don't burn huts: they go for farms.
	# On the road they look out for a farm within farm_search; there they eat
	# (the farm grows nothing, and each rat eats farm_eat stored food per
	# second) and wander about the field. Villagers and units within
	# bite_range get bitten (very little damage). A rat that got through a gate
	# eats max(gate_eat, gate_eat_share x the village's food) and is gone. A rat
	# on a farm vanishes after vanish_after seconds without being attacked (no
	# corpse, no gold); left over when the rest of the wave is gone, they all
	# vanish within LURK.linger seconds. Killed: a little gold, no corpse.
	"rat": {
		"name": "Rat", "art": "rat", "behavior": "rat", "corpse": false, "family": "beasts",
		"entry": "slip",
		"desc": "Comes in fast packs and goes for the farms, eating their food. Rats that get through a gate eat from the stores.",
		"hp": 7.0, "speed": 2.4,
		"damage": 0.6, "attack_cooldown": 0.8,
		"gold_on_kill": 1, "gold_on_collect": 0, "food_on_collect": 0,
		"farm_search": 6.0, "bite_range": 2.5,
		"farm_eat": 0.2, "gate_eat": 5, "gate_eat_share": 0.05,
		"vanish_after": 30.0,
		# An empty farm that grew nothing for give_up_after s: every
		# give_up_check s each rat on it gives it up for good with give_up_chance.
		"give_up_after": 15.0, "give_up_check": 1.0, "give_up_chance": 0.5,
	},
	# A goblin's strength, quicker on its feet. At a gate it burns nothing: it
	# steals max(a random whole number from wave to 2 x wave, steal_share of
	# the gold), never more than there is, and runs back to where it came
	# from. Killed with the loot, its corpse holds the stolen gold as well.
	"thief": {
		"name": "Thief", "art": "thief", "behavior": "thief", "family": "humans",
		"entry": "slip",
		"desc": "Quick on its feet. At a gate it burns nothing: it steals gold and runs back. It robs trade caravans too. Kill it to get the loot back.",
		"hp": 20.0, "speed": 1.5,
		"damage": 4.0, "attack_cooldown": 1.0,
		"gold_on_kill": 2, "gold_on_collect": 3, "food_on_collect": 0,
		"steal_share": 0.04,
		"rob_reach": 4.0,  # a trade caravan this close is robbed instead (MARKET; ThiefBehavior)
		"resist": {"holy": 0.75},
	},
	# The first flyer: it keeps to the roads, but no ground slows it (swamps,
	# fords). Fights like a goblin. Only ranged attacks (towers, archers,
	# mages) and fire elementals (flyers too) can go for it; ground melee
	# units (the hero, shield bearers, earth elementals) only hit back when it
	# hits them and their own blow is ready (a counter-strike).
	"gargoyle": {
		"name": "Gargoyle", "art": "gargoyle", "behavior": "melee", "flying": true, "family": "aberrations",
		"siege": 1.0,
		"desc": "Flies along the roads: only ranged attacks and fire elementals can go for it.",
		"hp": 40.0, "speed": 0.8,
		"damage": 7.0, "attack_cooldown": 1.2,
		"gold_on_kill": 8, "gold_on_collect": 1, "food_on_collect": 4,
		"resist": {"poison": 0.0, "holy": 0.75},
	},
	# No attack: it raises the dead. When a corpse of another enemy lies within
	# raise_range it stops and channels on it for cast_time seconds; then the
	# corpse rises again as its old kind with raise_hp of its max HP, which
	# drains to 0 over raise_decay seconds. After a raise it walks for at least
	# cast_time before the next one. Killed, a raised enemy pays raise_gold of
	# its kind's kill gold (rounded down); decayed, nothing. A raised enemy's
	# corpse, and a necromancer's own, can never be raised.
	"necromancer": {
		"support": true, "name": "Necromancer", "art": "necromancer", "behavior": "necromancer", "revivable": false, "family": "undead",
		"siege": 0.0,
		"desc": "No attack: it stops by the corpses of other enemies and raises them again for a while.",
		"hp": 20.0, "speed": 0.95,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 25, "gold_on_collect": 0, "food_on_collect": 0,
		"cast_time": 5.0, "raise_range": 3.0, "raise_hp": 0.5, "raise_decay": 20.0, "raise_gold": 0.5,
		"resist": {"poison": 0.0, "holy": 1.5}, "unholy": true,  # holy damage hurts it more
		"raised_holy": 2.0,  # what it raises takes 2 x holy damage (on top of its kind's own factor)
		"raised_poison": 0.0,  # and no poison: the undead have no blood
	},
	# Slower than a goblin, twice its HP, a goblin's blows. Takes resist x the
	# damage of a category (magic: 0.67). Of the HP it really takes from
	# whatever it hits it gets `drain` back (never over its max). Once, the
	# moment its HP would drop below bat_below of its max (even to 0: it is
	# never killed in one blow), it keeps that much HP and turns into a bat
	# for bat_time s: it flies (only ranged attacks and fire elementals reach
	# it) over every ground unit, at bat_speed, and can't attack. A bat that
	# reaches a gate does no harm: it gains bat_gate_heal of its max HP (never
	# over its max) and flies back the way it came. Landed, it walks to the
	# village again as a vampire. (Flying allied units, if they ever come,
	# would be the bat's to fight.)
	"vampire": {
		"name": "Vampire", "art": "vampire", "behavior": "vampire", "family": "undead",
		"siege": 1.0,
		"desc": "Drains life with its bites. Almost beaten, it turns into a bat once and flies away to heal.",
		"hp": 40.0, "speed": 0.9,
		"damage": 4.0, "attack_cooldown": 1.0,
		"gold_on_kill": 6, "gold_on_collect": 8, "food_on_collect": 0,
		"resist": {"poison": 0.0, "magical": 0.67, "fire": 0.67, "holy": 1.5}, "unholy": true,
		"drain": 0.67,
		"bat_below": 0.33, "bat_time": 10.0, "bat_speed": 1.8, "bat_gate_heal": 0.33,
	},
	# --- spiders (Wilderness; docs/enemies-design.md §10.9) ---
	# A huge, slow spider that fights like an orc and lays eggs (`lays`, a kind
	# of its own): a clutch of clutch[0]..clutch[1] eggs around her
	# (lay_spread tiles) as she walks, without stopping: the first once she is
	# within lay_near tiles of a manned tower or barracks of ours whose units
	# fight (lay_near: a little more than a level 3 wall tower's range,
	# TOWER_RANGE + TOWER_LEVELS: 6.4), or when she is first alarmed; then
	# every lay_every s. She lays at most max_clutches clutches (timed and
	# alarmed together; raised, she counts afresh); then she just fights.
	# Alarmed (one of ours who fights within alarm_range, or a manned tower
	# with her in range, or she is hurt) while fewer than guard_count of her
	# spiderlings and eggs are within guard_radius, she stops, lays a clutch
	# and waits until it has hatched (or is gone), still fighting whoever
	# comes close; then not again for alarm_cooldown s. Raised by a
	# necromancer she lays too, at once when she rises and then every
	# lay_every s (she drains away in the necromancer's raise_decay):
	# those eggs and their spiderlings are undead (unholy, raised_holy x holy
	# damage), but they don't drain away. Laying takes no time. Every bite is
	# poison, so she can't break walls (siege 0): at intact walls she lurks
	# (LURK), laying as she roams, until her young or anyone else make a breach.
	"spider_mother": {
		"support": true, "name": "Spider mother", "art": "spider_mother", "behavior": "spider_mother", "family": "beasts",
		"siege": 0.0, "attack_category": "poison",
		"desc": "A huge, slow spider with a poisoned bite. Now and then she lays a clutch of eggs; threatened while few of her young are around her, she stops and lays more, and waits for them to hatch. She can't break walls: she waits outside for a breach.",
		"hp": 90.0, "speed": 0.6,
		# Her bite is a dose (POISON): its first tick hurts as her old blow did,
		# and with an interval longer than her cooldown no tick falls between
		# two bites, so a fight with her costs what it did; the rest lingers.
		"damage": 9.0, "attack_cooldown": 1.3, "poison": {"decay": 0.6, "interval": 1.5},
		"gold_on_kill": 10, "gold_on_collect": 8, "food_on_collect": 0,
		"resist": {"holy": 0.75},
		"hp_bar_y": -50.0,
		"lays": "spider_egg", "clutch": [4, 6], "lay_spread": 0.6, "lay_near": 7.0, "lay_every": 15.0, "max_clutches": 5,
		"alarm_range": 4.0, "guard_radius": 2.5, "guard_count": 3, "alarm_cooldown": 12.0,
	},
	# One egg of a clutch: always 1 HP (fixed_hp: no difficulty or wave
	# scaling), never moves. After hatch_time s it hatches into `hatch_into`
	# (as strong as its mother's wave); it wobbles for the last wobble_time s.
	# The broken shell stays shell_time s (nothing can hit it). Towers and
	# fighters go for eggs only when no other enemy is in reach
	# (low_priority). Villagers don't run from eggs (scares false), only from
	# what hatches. It counts for the wave; hatching or killed, no corpse.
	"spider_egg": {
		"name": "Spider egg", "art": "spider_egg", "behavior": "egg", "corpse": false, "library": false, "family": "beasts",
		"entry": "none", "fixed_hp": true, "low_priority": true, "scares": false,
		"desc": "A spider mother's egg. Smash it before it hatches.",
		"hp": 1.0, "speed": 0.0,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 0, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"holy": 0.75},
		"hp_bar_y": -18.0,
		"hatch_into": "spiderling", "hatch_time": 6.0, "wobble_time": 2.5, "shell_time": 4.0,
	},
	# Hatched from a spider mother's egg: about a rat's strength, fights like
	# a goblin and breaks walls and gates, but burns no huts (raid_chance 0:
	# inside the walls it scuttles off).
	"spiderling": {
		"name": "Spiderling", "art": "spiderling", "behavior": "melee", "corpse": false, "raid_chance": 0.0, "gone": "scuttled off", "family": "beasts",
		"siege": 1.0,
		"desc": "Hatched from a spider mother's eggs. Weak and quick; it gnaws at gates and walls, but burns no huts.",
		"hp": 8.0, "speed": 1.8,
		"damage": 1.5, "attack_cooldown": 1.0,
		"gold_on_kill": 1, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"holy": 0.75},
		"hp_bar_y": -20.0,
	},
	# --- the wrathwood (Wilderness; docs/enemies-design.md §10.10) ---
	# Never in a wave: a tree a forester starts on may wake up as one
	# (WRATHWOOD). It walks over forest too (Pathing.wood_path), never takes
	# a road or breaks into a village (entry "none"). After its forester
	# (chase), then his worker camp, then it wanders wander_time s within
	# wander_radius, walks home to its old tile and guards it for good:
	# anyone of ours within territory tiles is attacked, chased no farther
	# than leash tiles from home. Whoever hurts it is its foe (while
	# wandering, going home or guarding; within leash). In every state but
	# guarding, a ready blow goes at what is within reach as it passes
	# (its target first, then one of ours, then a building that isn't a hut),
	# without stopping. Blows on buildings do damage x siege.
	# Within regrow_radius of a tree it heals regrow x its max HP per s, x
	# home_boost for home_boost_time s once back home. Root grip: every
	# grip_every s (the first that long after waking), with one of ours on
	# the ground within grip_radius, it stops grip_cast s and holds them all
	# in place for grip_time s (they still fight). It wakes over wake_time s
	# (still looking like its tree; it can be hit). Its corpse is a log of
	# living wood: materials_on_collect building material, nothing else.
	"wrathwood": {
		"pin_proof": true,  # (a boss: the hero's net never holds it; ITEMS net)
		"name": "Wrathwood", "art": "wrathwood", "behavior": "wrathwood", "revivable": false, "family": "beasts",
		"entry": "none", "siege": 3.0,
		"desc": "A tree that woke up under a forester's axe. It goes after him, then smashes his camp, and guards its old spot for good. Fire hurts it twice as much; arrows barely scratch it.",
		"hp": 220.0, "speed": 0.45,
		"damage": 22.0, "attack_cooldown": 2.5,
		"gold_on_kill": 35, "gold_on_collect": 0, "food_on_collect": 0, "materials_on_collect": 40,
		"resist": {"projectile": 0.5, "fire": 2.0, "holy": 0.75},
		"hp_bar_y": -84.0,
		"wake_time": 3.0, "reach": 1.0,
		"regrow": 0.04, "regrow_radius": 2.5, "home_boost": 2.0, "home_boost_time": 10.0,
		"wander_time": 20.0, "wander_radius": 3.0, "territory": 4.0, "leash": 6.0,
		"grip_every": 8.0, "grip_radius": 1.6, "grip_cast": 0.6, "grip_time": 2.0,
	},
	# Carrion birds (Wilderness, animals; docs/enemies-design.md §10.11): in packs
	# for the corpses left lying (VULTURES: how many, eating, leaving). It flies
	# its own way (`own_way`: no road; Pathing.sky_path) and lands to eat
	# (`landed_art` while on the ground: melee can hit it then). It fights only
	# for itself and its corpse; hurt by a tower it flees. Never at a gate.
	# Each meal makes it stronger (VULTURES grow / max_meals).
	"vulture": {
		"name": "Vulture", "art": "vulture", "behavior": "vulture", "flying": true, "own_way": true, "family": "beasts",
		"landed_art": "vulture_landed", "entry": "none", "siege": 0.0,
		"desc": "Carrion birds that come for the dead left on the field. Every corpse they eat is loot lost, and each meal makes them stronger. They leave once nothing is left to eat.",
		"hp": 18.0, "speed": 1.6,
		"damage": 3.0, "attack_cooldown": 1.0,
		"gold_on_kill": 2, "gold_on_collect": 0, "food_on_collect": 3,
		"resist": {"projectile": 1.25, "fire": 1.25, "holy": 0.75},
	},
	# A goblin's strength and speed, but a spirit: melee and projectile damage do
	# nothing to it (resist 0: towers, archers, shield bearers, the hero's sword and
	# earth elementals can't even target it), fire hurts it less, holy twice as much.
	# It hunts one villager (GHOST) and is faded (untargetable, harmless, unseen by
	# villagers) unless a light stone or a High Priest reveals it or it closes in on
	# its target. No corpse. It never breaks in: GhostBehavior moves it itself.
	"ghost": {
		"name": "Ghost", "art": "ghost", "behavior": "ghost", "entry": "none", "siege": 0.0, "family": "undead",
		"ethereal": true, "hover": true, "no_warning": true, "corpse": false, "revivable": false, "unholy": true,
		"first": "A ghost is abroad: it has come for one of our people.",
		"desc": "A restless spirit that hunts a single villager. Unseen unless lit by a light stone or a High Priest, and no blade or arrow can hurt it.",
		"hp": 20.0, "speed": 1.1,
		"damage": 4.0, "attack_cooldown": 1.0,
		"gold_on_kill": 3, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"poison": 0.0, "melee": 0.0, "projectile": 0.0, "fire": 0.75, "holy": 2.0},
	},
	# --- water monsters (docs/aquatic-design.md; the shared rules are in AQUA) ---
	# Every kind has a "habitat": "land" (the default), "amphibian" (roads and
	# water: deep, shallow, fords, bridges; it leaves the water only onto a
	# road) or "water" (deep water only). "submerges": it can dive on deep
	# tiles, and is untargetable while diving, down or surfacing.
	# "min_deep_tiles" / "min_width": the smallest water body it lives in (deep
	# tiles; widest point in tiles, a one-tile river is 1). "reach": how far
	# from its water it threatens the land (wave eligibility, AQUA).
	# A goblin that can swim: submerged while on deep water, surfaced
	# everywhere else (never by choice). Fights like a goblin.
	"crab": {
		"name": "Crab", "art": "crab", "behavior": "melee", "family": "aquatic",
		"siege": 1.0,
		"desc": "A goblin that swims: it comes up rivers and lakes, out of sight under deep water, and climbs out onto the roads.",
		"hp": 20.0, "speed": 1.1,
		"damage": 4.0, "attack_cooldown": 1.0,
		"gold_on_kill": 3, "gold_on_collect": 3, "food_on_collect": 2,
		"resist": {"fire": 0.5},
		"habitat": "amphibian", "submerges": true, "auto_submerge": true,
		"min_deep_tiles": 6, "min_width": 1, "reach": 2.0,
	},
	# A sea serpent that never leaves deep water and never moves while up. It
	# lurks submerged (swim speed "speed"), surfaces near our people for
	# surface_min..surface_max s and channels a water blast (blast_windup s,
	# then spell_damage per s for blast_time s, magical) at someone within
	# blast_range: villagers, units and the hero outside, elementals; never a
	# tower's unit, nobody inside the walls. A blast every blast_cooldown s
	# (from one's start to the next: just past a blast's length, so it blasts
	# almost without a break while up).
	# Losing flee_share of its max HP in one surfacing makes it dive early;
	# then it stays up at least flee_min_up s the next time. It moves on at
	# least move_on tiles after each dive. With nobody to blast it still comes
	# up every idle_surface s at the deep tile nearest the village.
	"leviathan": {
		"name": "Leviathan", "art": "leviathan", "behavior": "leviathan", "attack_category": "magical", "revivable": false, "family": "aquatic",
		"desc": "A sea serpent of the deep. It surfaces near the shore and blasts whoever is out there with a column of water, then dives and moves on.",
		"hp": 220.0, "speed": 1.3,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 40, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"fire": 0.5},
		"habitat": "water", "submerges": true,
		"min_deep_tiles": 30, "min_width": 2, "reach": 5.6,
		"blast_range": 4.6,  # below a level 3 watchtower's reach (5.2), above a level 2's (4.4)
		"spell_damage": 30.0, "blast_windup": 0.8, "blast_time": 4.0, "blast_cooldown": 5.0,
		"surface_min": 5.0, "surface_max": 9.0, "idle_surface": 20.0,
		"flee_share": 0.25, "flee_min_up": 3.0, "move_on": 6.0,
	},
	# A support monster: she keeps hold_range from the nearest of ours (a
	# unit, building or villager) and sings (song_radius). At distance d her
	# song's strength is s = 1 - d / song_radius: mobile units of ours (the
	# hero, soldiers on a sortie, elementals, villagers outside) are pulled
	# towards her at song_pull x s tiles/s (never into deep water), and every
	# unit's attack, cast, summon and heal timers run 1 - song_slow x s as
	# fast (tower units too). A High Priest's aura makes a unit immune. Melee
	# can't touch her while she stands in water (deep or shallow, a ford;
	# a bridge is land), except from inside a High Priest's aura. After
	# patience s without luring anyone, or max_hold s of holding in all
	# (luring or not: our people passing by can't keep her there for good),
	# she walks to the gate and stops for nothing. Submerged while
	# travelling in deep water; up when one of ours is within song_radius;
	# dives for dive_time s after losing dive_loss of her max HP within
	# dive_window s.
	"siren": {
		"support": true, "name": "Siren", "art": "siren", "behavior": "siren", "family": "aquatic",
		"siege": 0.0,
		"desc": "She sings from the water: our people are drawn towards her and fight slower. Melee can't reach her in the water, unless a High Priest blesses them.",
		"hp": 24.0, "speed": 0.9,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 14, "gold_on_collect": 0, "food_on_collect": 1,
		"resist": {"melee": 1.5, "magical": 0.67, "fire": 0.5},
		"habitat": "amphibian", "submerges": true,
		"min_deep_tiles": 6, "min_width": 1, "reach": 5.5,
		"song_radius": 4.5, "song_pull": 0.9, "song_slow": 0.6,
		"hold_range": 4.0, "patience": 30.0, "max_hold": 60.0,
		"dive_loss": 0.3, "dive_window": 6.0, "dive_time": 5.0,
		"melee_proof_in_water": true,
	},
	# The strongest water monster, rare (WAVE_MIX: chance, max_count). Never
	# leaves deep water; moves at "speed" towards our people (else to the deep
	# tile nearest the village). Its `arms` arms each reach arm_range, one
	# target each (never two on one): villagers outside, the hero, soldiers on
	# a sortie, elementals. A hooked unit is pulled towards it at arm_pull
	# tiles/s (into deep water too: it drowns; the hero is downed; flyers
	# don't drown) and takes spell_damage per s; it fights the arm, which is
	# a target of its own while reaching or holding ("octopus_arm": its HP is
	# arm_hp, scaled like enemy HP by difficulty and the wave). An arm at 0 HP
	# frees its unit and is gone for arm_respawn s. After a grapple an arm
	# waits arm_cooldown s; the arms start arm_stagger s apart. It dives
	# (arms let go) for dive_time s after losing dive_loss of its max HP
	# within dive_window s, then can't dive again for dive_lockout s.
	"octopus": {
		"name": "Gigantic octopus", "art": "octopus", "behavior": "octopus", "revivable": false, "family": "aquatic",
		"desc": "Rare and huge. Its eight arms grab people near the shore and drag them into the deep. Cut an arm to free whoever it holds.",
		"hp": 1200.0, "speed": 0.5,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 250, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"fire": 0.5},
		"habitat": "water", "submerges": true, "hp_bar_y": -70.0,
		"min_deep_tiles": 80, "min_width": 3, "reach": 5.5,
		"arms": 8, "arm_range": 4.5, "arm_cooldown": 6.0, "arm_stagger": 0.75,
		"arm_reach_speed": 8.0,  # tiles per second of a reaching arm's tip
		"spell_damage": 3.0, "arm_pull": 0.6, "arm_respawn": 30.0,
		# With nobody in reach, an arm smashes a building of ours within
		# arm_range instead: arm_smash HP every smash_cooldown s (docs/siege-design.md §5.5).
		"arm_smash": 8.0, "smash_cooldown": 2.0,
		"dive_loss": 0.15, "dive_window": 6.0, "dive_time": 6.0, "dive_lockout": 20.0,
	},
	# One of the octopus's arms while it reaches or holds: a target like any
	# enemy, but not a wave member (no gold, no corpse, not counted).
	"octopus_arm": {
		"name": "Tentacle", "art": "octopus_arm", "behavior": "arm", "corpse": false, "library": false, "family": "aquatic",
		"desc": "An arm of the gigantic octopus.",
		"hp": 30.0, "speed": 0.0,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 0, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"fire": 0.5},
		"habitat": "water", "hp_bar_y": -30.0,
	},
	# A snake (docs/enemies-design.md §10.14): about a big slime's strength, but
	# only poison (its own dose: "poison"), so it can't break anything (siege 0):
	# at a village with no breach it lurks outside the walls (LURK), out of the
	# towers' reach ("lurk_shy"), and goes for anyone of ours outside within
	# hunt_radius tiles. Through a breach it kills a villager in their hut
	# ("raid": "maul") and is gone; it never burns a hut. It slithers: frames
	# unit_<art>_slither_<n> (n < "slither"), one every slither_step tiles moved
	# (Enemy._slither); coiled (unit_<art>) when it stands.
	"snake": {
		"name": "Snake", "art": "snake", "behavior": "snake", "family": "beasts",
		"siege": 0.0, "attack_category": "poison", "raid": "maul", "lurk_shy": true,
		"desc": "Poisons whoever it bites. It can't break walls: it lurks outside them, out of the towers' reach, and goes for anyone working outside. Through a breach it kills a villager in their hut.",
		"hp": 40.0, "speed": 0.8,
		"damage": 11.0, "attack_cooldown": 1.2, "poison": {"decay": 0.65, "interval": 1.4},
		"gold_on_kill": 3, "gold_on_collect": 0, "food_on_collect": 4,
		"hunt_radius": 6.0, "slither": 6, "slither_step": 0.12, "hp_bar_y": -36.0,
		"first": "A snake! It can't break the walls; it lurks outside them and poisons whoever works out there.",
	},
	# --- wolves and riders (docs/enemies-design.md §10.12; MOUNTED) ---
	# An animal (holy x1) that hunts in packs of pack[0]..pack[1] (Waves
	# groups a wave's wolves, from one spawn, pack_gap s apart). It breaks
	# gates weakly. Through ("raid": "maul") it kills the villager of the hut
	# it got to (or of the nearest lived-in one), leaves the hut standing and
	# is gone. Its corpse is also a fallen raider's mount's. Raised: an undead wolf.
	"wolf": {
		"name": "Wolf", "plural": "Wolves", "art": "wolf", "behavior": "melee", "family": "beasts",
		"siege": 0.5, "raid": "maul",
		"desc": "Hunts in packs. Through a gate it kills a villager in their hut and is gone.",
		"hp": 13.0, "speed": 1.4,
		"damage": 4.0, "attack_cooldown": 0.8,
		"gold_on_kill": 2, "gold_on_collect": 0, "food_on_collect": 3,
		"pack": [2, 3], "pack_gap": 0.3,
		"first": "Wolves! They hunt in packs, and a wolf through the gate kills a villager in their hut.",
	},
	# A goblin on a wolf (MountedBehavior), alone. Mounted keys:
	#   mount ..... the animal it rides (an ENEMIES kind: its corpse and resist)
	#   mount_hp .. the mount's HP (scaled like hp); every hit lands on it
	#               while it lives, and none carries over to the rider
	#   rider ..... what it is once the mount falls (its hp is the rider's)
	#   hunts ..... "all" (anything of ours outside) or "melee" (melee fighters only)
	#   escort .... true: keeps near the Legion's soldiers on foot (MOUNTED)
	# speed is the mounted speed, siege its blows on walls while mounted,
	# gold_on_kill is paid when the mount falls (the rider pays its own).
	"goblin_raider": {
		"name": "Goblin Raider", "art": "goblin_raider", "behavior": "mounted", "corpse": false, "family": "horde",
		"siege": 0.3,
		"desc": "A goblin on a wolf: fast, it rides round the village and runs down anyone outside. When the wolf falls, the goblin fights on.",
		"hp": 20.0, "speed": 1.6,
		"damage": 5.0, "attack_cooldown": 1.0,
		"gold_on_kill": 2, "gold_on_collect": 0, "food_on_collect": 0,
		"mount": "wolf", "mount_hp": 18.0, "rider": "goblin", "hunts": "all",
		"first": "A goblin raider! It rides round the village and runs down anyone outside. Halberdiers are the bane of riders.",
		"hp_bar_y": -54.0,
	},
	# There is no living horse: only a fallen mount's corpse, and raised by a
	# necromancer an undead horse (FleeBehavior) that never fights: it bolts
	# to the quietest spot within flee_search tiles (again every flee_every s)
	# and dies of the drain; an unraised one vanishes after flee_time s.
	"horse": {
		"name": "Horse", "plural": "Horses", "art": "horse", "behavior": "flee", "family": "beasts",
		"siege": 0.0, "scares": false,
		"desc": "A Legion rider's mount. Its corpse feeds a village; raised by a necromancer it bolts as an undead horse and soon falls apart.",
		"hp": 45.0, "speed": 1.5,
		"damage": 0.0, "attack_cooldown": 1.0,
		"gold_on_kill": 2, "gold_on_collect": 0, "food_on_collect": 8,
		"flee_search": 8.0, "flee_every": 3.0, "flee_time": 20.0,
		"hp_bar_y": -50.0,
	},
	# The Dread Legion (docs/story-design.md §5): Rhodri's soldiers, people
	# bound by the crown's ritual, not monsters. Only in the campaign
	# ("campaign": never in the normal waves). A fallen one is released
	# ("release": the pale colour fades, a breath goes out) and leaves no corpse.
	"legion_footman": {
		"name": "Legion Footman", "art": "legion_footman", "behavior": "melee", "corpse": false, "family": "humans",
		"siege": 1.0, "campaign": true, "release": true,
		"desc": "A soldier of the Dread Legion, bound to Rhodri: pale, silent, and marching in step. A person, not a monster.",
		"hp": 38.0, "speed": 0.95,
		"damage": 7.0, "attack_cooldown": 1.1,
		"gold_on_kill": 5, "gold_on_collect": 0, "food_on_collect": 0,
	},
	# A Legion captain (the campaign's Lysa and Torben, named by the scenario):
	# a tougher footman that is never killed. Below retreat_below of its HP it
	# falls back (CaptainBehavior): untargetable, retreat_speed x as fast, back
	# the way it came and off the map. ("Commanding abilities": open.)
	"legion_captain": {
		"pin_proof": true,  # (a boss: the hero's net never holds it; ITEMS net)
		"name": "Legion Captain", "art": "legion_captain", "behavior": "captain", "corpse": false, "family": "humans",
		"siege": 1.0, "campaign": true, "release": true,
		"desc": "Leads the Dread Legion's soldiers: plumed helm, a captain's cloak. It falls back when beaten instead of falling.",
		"hp": 140.0, "speed": 0.95,
		"damage": 12.0, "attack_cooldown": 1.2,
		"gold_on_kill": 0, "gold_on_collect": 0, "food_on_collect": 0,
		"retreat_below": 0.3, "retreat_speed": 1.4, "hp_bar_y": -52.0,
	},
	# A Legion archer: stops on its road to shoot our people out in the open
	# (the hero, soldiers out, summons, villagers outside) within shoot_range,
	# a little less than a level 1 watchtower's range, so towers outrange it;
	# never a tower's unit. Its arrows are projectiles. At a barrier it shoots
	# that (damage x siege). LegionArcherBehavior.
	"legion_archer": {
		"name": "Legion Archer", "art": "legion_archer", "behavior": "legion_archer", "corpse": false, "family": "humans",
		"siege": 0.6, "campaign": true, "release": true, "attack_category": "projectile",
		"desc": "A bowman of the Dread Legion. It stops to shoot whoever of ours is out in the open, from a little less than a watchtower's range.",
		"hp": 26.0, "speed": 0.95,
		"damage": 5.0, "attack_cooldown": 1.6,
		"gold_on_kill": 6, "gold_on_collect": 0, "food_on_collect": 0,
		"shoot_range": 3.2, "arrow_speed": 9.0,
	},
	# A Legion guardsman behind a tower shield: slow and tough, and arrows and
	# bolts (projectile damage) do half to it. Breaks gates and walls well.
	"legion_guard": {
		"name": "Legion Guardsman", "art": "legion_guard", "behavior": "melee", "corpse": false, "family": "humans",
		"siege": 1.5, "campaign": true, "release": true,
		"desc": "A Legion soldier behind a tall tower shield. Slow, tough, and arrows and bolts do only half to it.",
		"hp": 70.0, "speed": 0.75,
		"damage": 6.0, "attack_cooldown": 1.3,
		"gold_on_kill": 7, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"projectile": 0.5},
	},
	# A Legion banner-bearer: weak with its spear, but every Legion soldier
	# within banner_radius of its banner (itself too) strikes and shoots
	# 1 + banner_haste times as fast (Enemy.haste; several banners: one counts).
	"legion_banner": {
		"support": true, "name": "Legion Banner-bearer", "art": "legion_banner", "behavior": "melee", "corpse": false, "family": "humans",
		"siege": 0.5, "campaign": true, "release": true,
		"desc": "Carries the Legion's pale banner. Legion soldiers near it strike and shoot faster: kill it first.",
		"hp": 45.0, "speed": 0.9,
		"damage": 3.0, "attack_cooldown": 1.2,
		"gold_on_kill": 8, "gold_on_collect": 0, "food_on_collect": 0,
		"banner_radius": 2.5, "banner_haste": 0.25, "hp_bar_y": -58.0,
	},
	# The Pale Court's champion (the campaign's Rurik, named by the scenario):
	# a boss. Each blow also hits every other one of ours within cleave_radius
	# of its target for cleave x the damage (MeleeBehavior, CampBehavior).
	"legion_champion": {
		"pin_proof": true,  # (a boss: the hero's net never holds it; ITEMS net)
		"name": "Court Champion", "art": "legion_champion", "behavior": "melee", "corpse": false, "family": "humans",
		"siege": 2.0, "campaign": true, "release": true,
		"desc": "The Pale Court's champion in pale plate, with a greatsword whose blows cleave through everyone around its target.",
		"hp": 520.0, "speed": 0.8,
		"damage": 15.0, "attack_cooldown": 1.5,
		"gold_on_kill": 60, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"projectile": 0.75},
		"cleave": 0.6, "cleave_radius": 1.3, "hp_bar_y": -62.0,
	},
	# A Legion commander (CommanderBehavior): a boss that fights like a
	# champion and leads. Every Legion soldier within command_radius (itself
	# too) strikes and shoots 1 + command_haste times as fast and takes
	# command_guard x the damage (Enemy.haste, Enemy.guard; the strongest
	# commander counts, a banner's haste doesn't add to it). Every rally_every
	# seconds while it lives it sends `rally` (kind: count) more for the wave
	# from an edge spawn (the first after first_rally). "downed": at 0 HP it
	# isn't killed: it keeps 1 HP, can't be targeted, and falls back the way
	# it came (faster by retreat_speed) and is gone.
	# The marshal: scenario 10's Halvard; can be killed.
	"legion_marshal": {
		"pin_proof": true,  # (a boss: the hero's net never holds it; ITEMS net)
		"support": true, "name": "Legion Marshal", "art": "legion_marshal", "behavior": "commander", "corpse": false, "family": "humans",
		"siege": 2.0, "campaign": true, "release": true,
		"desc": "The Dread Legion's marshal: he leads its soldiers in the field. Those near him strike faster and take less harm, and while he lives fresh soldiers keep coming down the roads.",
		"hp": 760.0, "speed": 0.8,
		"damage": 16.0, "attack_cooldown": 1.4,
		"gold_on_kill": 80, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"projectile": 0.75},
		"command_radius": 3.0, "command_haste": 0.3, "command_guard": 0.75,
		"rally_every": 30.0, "first_rally": 20.0, "rally": {"legion_footman": 2},
		"hp_bar_y": -64.0,
	},
	# The king (scenario 11's Rhodri): a commander whose blows cleave, downed
	# at 0 HP instead of killed.
	"legion_king": {
		"pin_proof": true,  # (a boss: the hero's net never holds it; ITEMS net)
		"support": true, "name": "The Crowned King", "art": "legion_king", "behavior": "commander", "corpse": false, "family": "humans",
		"siege": 2.0, "campaign": true, "release": false,
		"desc": "Rhodri on the field, the reworked crown on his head. His blows cleave, his soldiers fight harder near him, and he is not so easily killed.",
		"hp": 1000.0, "speed": 0.85,
		"damage": 18.0, "attack_cooldown": 1.4,
		"gold_on_kill": 0, "gold_on_collect": 0, "food_on_collect": 0,
		"resist": {"projectile": 0.75},
		"cleave": 0.6, "cleave_radius": 1.3,
		"command_radius": 3.5, "command_haste": 0.35, "command_guard": 0.7,
		"rally_every": 25.0, "first_rally": 15.0, "rally": {"legion_footman": 2, "legion_guard": 1},
		"downed": true, "retreat_speed": 1.4, "hp_bar_y": -66.0,
	},
	# A Legion rider (MountedBehavior; mounted keys: see "goblin_raider"):
	# keeps with the soldiers on foot and rides down our melee fighters. When
	# its horse falls it is a footman.
	"legion_cavalry": {
		"name": "Legion Cavalry", "art": "legion_cavalry", "behavior": "mounted", "corpse": false, "family": "humans",
		"siege": 0.3, "campaign": true, "release": true,
		"desc": "A Legion soldier on a pale horse. It rides with the column and runs down our fighters; unhorsed, it fights on as a footman.",
		"hp": 38.0, "speed": 1.5,
		"damage": 8.0, "attack_cooldown": 1.1,
		"gold_on_kill": 2, "gold_on_collect": 0, "food_on_collect": 0,
		"mount": "horse", "mount_hp": 45.0, "rider": "legion_footman", "hunts": "melee", "escort": true,
		"hp_bar_y": -62.0,
	},
}
## Mounted enemies (docs/enemies-design.md §10.12; Enemy.mount, MountedBehavior):
##   approach ......... tiles from its village's walls at which a rider stops
##                      following the road and starts circling the village
##   ring ............. tiles outside the walls it circles at
##   circle_time ...... seconds at the village without a blow; then it rides
##                      to the nearest gate, gets off (the mount runs away)
##                      and breaks in on foot
##   hunt_radius ...... it rides at a target of ours within this many tiles
##   chase ............ and gives up beyond this many tiles from it
##   escort_radius .... a Legion rider keeps within this of the nearest Legion
##                      soldier on foot (while there is one)
##   charge_distance .. tiles ridden without a fight: its next blow is a charge,
##   charge_x ......... doing this many times its damage
##   halt_time ........ seconds a halberdier's blow halts a mount
##   mounts ........... a mount a scenario gives (a queue entry's "mount"):
##                      its HP (unless the entry has "mount_hp") and speed
const MOUNTED := {
	"approach": 5.0, "ring": 3.0, "circle_time": 40.0,
	"hunt_radius": 5.0, "chase": 8.0, "escort_radius": 2.5,
	"charge_distance": 3.0, "charge_x": 2.0, "halt_time": 0.5,
	"mounts": {"horse": {"hp": 60.0, "speed": 1.5}},
}
## When a tree wakes up as a wrathwood (docs/enemies-design.md §10.10;
## Wrathwoods). Rolled once per tree, at a forester's first blow on it:
##   chance ........ by tree kind (a prop in TREE_CHOP_TIME); missing or 0: never
##   remember ...... added for every tree that village's foresters felled so far
##                   ("the forest remembers"; only for kinds with a chance)
##   max_chance .... the chance never goes above this
##   from_wave ..... none before this wave has begun
##   quiet_waves ... none for this many waves after the village's last one died
## A village has one at most at a time. Never in the tutorial or the title
## backdrop (Game.wrathwoods).
const WRATHWOOD := {
	"chance": {"tree_oak": 0.015, "tree_oak_1": 0.015, "tree_oak_2": 0.015, "tree_pine_0": 0.003, "tree_pine_1": 0.003, "tree_pine_2": 0.003},
	"remember": 0.0005,
	"max_chance": 0.03,
	"from_wave": 8,
	"quiet_waves": 3,
}

## Vulture packs (docs/enemies-design.md §10.11; Waves._vulture_packs,
## VulturePack, VultureBehavior). At a wave's start, after its mix:
##   from_wave ...... none before this wave (a scenario may set its own:
##                    Scenario.vultures_from_wave)
##   per_corpses .... one pack per this many edible corpses lying nearest the
##                    village (rounded down) ...
##   max_packs ...... ... at most this many
##   pack ........... vultures per pack (from, to)
##   gap ............ seconds between a pack's birds spawning
##   never_eats ..... corpse kinds they leave alone (sinking ones too)
##   eat_time ....... seconds a meal takes (landed on the corpse)
##   vanish_chance .. after a finished meal the corpse is gone with this chance
##   grow ........... each meal adds this share of its starting max HP (and as
##                    much HP) and damage ...
##   max_meals ...... ... for at most this many meals (4 x 25 %: twice as strong)
##   search_time .... no corpse left: the pack searches this long ...
##   search_spread .. ... spreading out this far, then leaves for the map's edge
##   hidden_time .... leaving, a bird is gone after this long out of every
##                    village's sight (or this long at the edge)
##   chase .......... it fights back at one of ours in the field until that one
##                    is this far from the pack's corpse
##   flee_time ...... hurt by a tower it flees out of its range (+ flee_margin)
##                    and comes back this long after the last hit
const VULTURES := {
	"from_wave": 6, "per_corpses": 5, "max_packs": 3, "pack": [2, 4], "gap": 0.4,
	"never_eats": ["vulture", "wrathwood"],
	"eat_time": 4.0, "vanish_chance": 0.5, "grow": 0.25, "max_meals": 4,
	"search_time": 10.0, "search_spread": 3.0, "hidden_time": 3.0,
	"chase": 6.0, "flee_time": 8.0, "flee_margin": 1.0,
}

## Ghosts (docs/enemies-design.md §10.13; GhostBehavior, Pathing.ghost_path). At its
## spawn a ghost picks one living villager of its village and hunts it:
##   road_share ..... it follows its road until it has covered this share of it,
##                    then flies (ghost_path: over everything but mountains, lava
##                    and solid objects) towards where its target is now
##   replan ......... seconds between plotting that flight again
##   detour_chance .. per replan, the flight may take a detour first ...
##   detour_length .. ... to a point this many tiles off (flavour)
##   solid_margin ... hunting, it turns solid within melee range (SUMMON
##                    attack_range) plus this many tiles of its target, else faded
##   faded_alpha .... how it is drawn faded (its opacity)
##   phase_time ..... seconds its look takes to change between faded and solid
##   enrage_after ... hunting for this long in all, its speed is multiplied by ...
##   enrage_speed ... ... this for good, so a hunt can't stall
##   retreats ....... each time its target flees home (and is hidden in the village)
##                    it lurks faded and strolls (lurk_step: each leg is this many
##                    tiles (from, to) from where it stands, within lurk_leash tiles of
##                    its target) until they come out again; after this many retreats
##                    it gives up: the target counts as gone (below)
##   lurk_max ....... ... and after lurking this many seconds in all (over all its
##                    lurks) it gives up too, so a target who stays home (never
##                    fleeing, so no escape counts) can't hold it there for ever
##   roam_time ...... its target gone (dead, retired or given up), it roams faded
##                    this long and then vanishes: its maximum lifetime from then on
##   roam_leg ....... each leg of its roaming is about this many tiles
const GHOST := {
	"road_share": 0.9, "replan": 1.5, "detour_chance": 0.2, "detour_length": 5.0,
	"solid_margin": 1.0, "faded_alpha": 0.2, "phase_time": 0.4,
	"enrage_after": 60.0, "enrage_speed": 2.0,
	"retreats": 3, "lurk_max": 60.0, "lurk_step": [3.0, 6.0], "lurk_leash": 12.0,
	"roam_time": 20.0, "roam_leg": 8.0,
}

## The water monsters' shared rules (docs/aquatic-design.md):
##   dive_time / surface_time .. seconds of diving and of coming up (untargetable)
##   sink_time ....... a corpse on deep water sinks (fades) over this and is gone
##   threat_radius ... the land and shallow tiles within this of a village centre
##                     are what water monsters threaten (wave eligibility)
##   spawn_shore ..... a water spawn picked by the game keeps this far from them
##   melee_reach ..... melee reaches a mob on deep water from the tile next to it
##   warn_after ...... once only water monsters are left in a wave (the rest of it
##                     dead, nothing more to come), after this many seconds the log
##                     (Important) and a toast say so, once per wave: the wave ends
##                     only when they are dead, so towers by the water are needed
##   leave_after ..... once only water-bound ones (leviathan, octopus: habitat
##                     "water") are left in a wave, none named or on a post, and
##                     none in a fight (hurt within 1 s, blasting, an arm out) for
##                     this many seconds, they go back into the deep (no corpse,
##                     no gold) and the wave can end
const AQUA := {
	"dive_time": 0.5, "surface_time": 0.5, "sink_time": 6.0,
	"threat_radius": 12.0, "spawn_shore": 8.0, "melee_reach": 1.5,
	"warn_after": 15.0, "leave_after": 3.0,
}
## The log's line for the first of each water kind in a game (Info; the octopus: Important).
const AQUA_FIRST := {
	"crab": "Crabs crawl up out of the water!",
	"siren": "A siren sings from the water!",
	"leviathan": "A leviathan rises from the deep!",
	"octopus": "A gigantic octopus rises from the deep!",
}
## Packs by kind (docs/enemies-design.md §1; not in WAVE_MIX): from
## `from_wave`, a wave gets packs of that kind with chance `chance` (rolled per
## kind): `packs` of them (more every `more_every` waves), `size` each, all of
## a pack from one spawn, `gap` seconds apart (a little space between them).
## Rats go for the farms; ghouls (see "ghoul") need each other to rise again.
const PACKS := {
	"rat": {"from_wave": 3, "chance": 0.6, "packs": [1, 2], "more_every": 5, "size": [4, 7], "gap": 0.25},
	"ghoul": {"from_wave": 6, "chance": 0.5, "packs": [1, 1], "more_every": 6, "size": [3, 5], "gap": 0.6},
}
## Barracks also guard their village's farms against rats: within this x their
## range (level 3: 12 tiles), when no other enemy is in their normal range.
## Units out for a farm stay within FARM_DEFENSE_LEASH of it.
const BARRACKS_FARM_RANGE_FACTOR := 2.0
const FARM_DEFENSE_LEASH := 4.0

## Values scaled by the difficulty multiplier. Timings and ranges are not
## scaled (a bigger cooldown would make "hard" enemies weaker).
const DIFFICULTY_SCALED: Array[String] = [
	"hp", "speed", "damage", "spell_damage",
	"gold_on_kill", "gold_on_collect", "food_on_collect", "materials_on_collect",
]
## What each DIFFICULTY_SCALED value is multiplied by, per difficulty: a value
## listed by name takes its own factor, every other one "all". (Hard's enemies
## are only a little faster: speed and HP together decide how long they stay
## in a tower's range.) A scenario may set its own (Settings.enemy_scale).
const DIFFICULTY_MULTIPLIERS := {
	"easy": {"all": 0.67},
	"normal": {"all": 1.0},
	"hard": {"all": 1.5, "speed": 1.2},
}


## The DIFFICULTY_MULTIPLIERS factor of value `key` on `difficulty` ("easy" ...).
static func difficulty_multiplier(difficulty: String, key: String) -> float:
	var row: Dictionary = DIFFICULTY_MULTIPLIERS[difficulty]
	return float(row.get(key, row["all"]))

## Which enemies march in wave n. Each kind joins from `from_wave`; its share of
## the wave starts at `share` and grows by `growth` per wave, up to `max_share`.
## WAVE_FILLER makes up the rest. Optional: "needs": "water" (only for a
## village its water monsters can reach, see Aqua; elsewhere the filler takes
## its share), "max_count" (at most this many per wave and village; the rest
## go to the filler; with "max_count_every" it grows by 1 every that many
## waves after from_wave) and "chance" (it comes in a wave only with this chance,
## rolled per wave and village by Waves).
const WAVE_MIX := {
	"skeleton": {"from_wave": 2, "share": 0.12, "growth": 0.06, "max_share": 0.35},
	"orc": {"from_wave": 3, "share": 0.10, "growth": 0.03, "max_share": 0.25},
	"slime3": {"from_wave": 4, "share": 0.06, "growth": 0.02, "max_share": 0.15},
	"witch": {"from_wave": 5, "share": 0.10, "growth": 0.02, "max_share": 0.2},
	"wolf": {"from_wave": 5, "share": 0.06, "growth": 0.02, "max_share": 0.15},
	"snake": {"from_wave": 6, "share": 0.05, "growth": 0.01, "max_share": 0.12},
	"goblin_raider": {"from_wave": 7, "share": 0.05, "growth": 0.015, "max_share": 0.125},
	"thief": {"from_wave": 7, "share": 0.08, "growth": 0.01, "max_share": 0.15},
	"gargoyle": {"from_wave": 10, "share": 0.06, "growth": 0.01, "max_share": 0.15},
	"necromancer": {"from_wave": 13, "share": 0.04, "growth": 0.005, "max_share": 0.08},
	"vampire": {"from_wave": 13, "share": 0.05, "growth": 0.01, "max_share": 0.12},
	"ghost": {"from_wave": 12, "share": 0.03, "growth": 0.005, "max_share": 0.06, "max_count": 1},
	"spider_mother": {"from_wave": 9, "share": 0.04, "growth": 0.005, "max_share": 0.08, "max_count": 2, "max_count_every": 5},
	"crab": {"from_wave": 6, "share": 0.08, "growth": 0.01, "max_share": 0.15, "needs": "water"},
	"siren": {"from_wave": 8, "share": 0.06, "growth": 0.005, "max_share": 0.1, "needs": "water"},
	"leviathan": {"from_wave": 10, "share": 0.03, "growth": 0.0, "max_share": 0.03, "needs": "water", "max_count": 2},
	"octopus": {"from_wave": 20, "share": 0.01, "growth": 0.0, "max_share": 0.01, "needs": "water", "max_count": 1, "chance": 0.25},
}
const WAVE_FILLER := "goblin"
## The special kinds together never take more than this share of a wave
## (scaled down evenly beyond it), so late waves keep some of everything.
const WAVE_MIX_CAP := 0.85


## Kind -> count for wave n (counts add up to wave_size(n)). The kinds that
## need water only with `water` (a village water monsters can reach), and of
## those only the ones in `only` if it isn't empty.
static func wave_composition(n: int, water := false, only: Array = []) -> Dictionary:
	var total := wave_size(n)
	var out := {}
	var used := 0
	var shares := {}
	var sum := 0.0
	for kind in WAVE_MIX:
		var mix: Dictionary = WAVE_MIX[kind]
		if n < mix["from_wave"]:
			continue
		if mix.get("needs", "") == "water" and (not water or (not only.is_empty() and not only.has(kind))):
			continue
		shares[kind] = minf(mix["share"] + mix["growth"] * (n - mix["from_wave"]), mix["max_share"])
		sum += shares[kind]
	var k := WAVE_MIX_CAP / sum if sum > WAVE_MIX_CAP else 1.0
	for kind in shares:
		var share: float = shares[kind] * k
		var c := maxi(1, roundi(total * share))
		c = mini(c, total - used)
		if c > 0:
			out[kind] = c
			used += c
	out[WAVE_FILLER] = out.get(WAVE_FILLER, 0) + total - used
	return out


## The most of `kind` in wave `n` (per village): WAVE_MIX "max_count", plus 1
## every "max_count_every" waves after its from_wave; -1 without a cap.
static func wave_max_count(kind: String, n: int) -> int:
	var mix: Dictionary = WAVE_MIX.get(kind, {})
	if not mix.has("max_count"):
		return -1
	var every := int(mix.get("max_count_every", 0))
	var more := maxi(n - int(mix["from_wave"]), 0) / every if every > 0 else 0
	return int(mix["max_count"]) + more


## Warning lights (easy/normal only) show where hidden enemies will emerge.
const WARNING_LIGHT_WAVES := 5  # only during the first N waves
## An enemy value, scaled by the chosen difficulty if it is in DIFFICULTY_SCALED
## (see Settings; a scenario may set its own scale per value). Whole-number
## values (loot) are rounded and never drop below 1, except values
## that are 0 to begin with (e.g. skeletons give no food).
static func enemy_stat(kind: String, key: String) -> float:
	var base: float = ENEMIES[kind][key]
	return base * Settings.enemy_multiplier(key) if key in DIFFICULTY_SCALED else base


static func enemy_stat_int(kind: String, key: String) -> int:
	if ENEMIES[kind][key] == 0:
		return 0
	return maxi(1, roundi(enemy_stat(kind, key)))


const FIRST_WAVE_DELAY := 90.0  # seconds from game start to the first wave
const WAVE_BUFFER := 30.0  # seconds after the previous wave is gone
const WAVE_SPAWN_GAP := 1.1
const WAVE_HP_GROWTH := 1.12
const EARLY_CALL_GOLD_PER_SECOND := 0.5


static func wave_size(n: int) -> int:
	return 4 + n * 2


static func wave_spawn_points(n: int) -> int:
	return mini(1 + n / 2, 4)


## A cost for the UI, with icons: "60 {gold}, 30 {materials}" (Hud.set_rich_text
## draws the tokens as icons). For the log use cost_text.
static func cost_icons(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for res in ["gold", "food", "materials"]:
		if cost.has(res):
			parts.append("%d {%s}" % [cost[res], res])
	return "  ".join(parts)


## Text with icon tokens ({gold} {food} {materials} {xp}, an advancement's
## {adv:<id>}) as plain words (an advancement's icon: nothing).
static func plain_text(text: String) -> String:
	var s := text.replace("{gold}", "gold").replace("{food}", "food").replace("{materials}", "materials").replace("{xp}", "XP").replace("{hp}", "HP").replace("{dmg}", "damage").replace("{lvl}", "level")
	var at := s.find("{adv:")
	while at >= 0:
		var end := s.find("}", at)
		if end < 0:
			break
		s = s.substr(0, at) + s.substr(end + 1).lstrip(" ")
		at = s.find("{adv:")
	return s


## An advancement's icon (art name; tools/art/icons.py, ADV_ICONS, draws one for each).
static func advancement_icon(id: String) -> String:
	return "adv_" + id


## An advancement category's emblem (art name; tools/art/icons.py, ADV_CATEGORY_EMBLEMS).
static func advancement_category_icon(category: String) -> String:
	return "adv_cat_" + category


static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for res in ["gold", "food", "materials"]:
		if cost.has(res):
			parts.append("%d %s" % [cost[res], res])
	return ", ".join(parts)
