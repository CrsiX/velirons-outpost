class_name Config
extends RefCounted
## Every single tunable value of the game lives here, with small typed lookups
## over a fixed list (keyed by an enum where there is one). Tables of kinds
## (enemies, buildings, units, items, ...) are in data/<table>/, one .tres per
## kind, typed by its XxxData class; a cost there is a Cost.

# Grouped by topic on purpose: each lookup sits next to the constants it reads.
# gdlint: disable=class-definitions-order

## Map side length (tiles) of a one- or two-village game; map_size(players) grows it.
const MAP_SIZE := 75
# The middle tile: a whole tile, so the division rounds down on purpose.
@warning_ignore("integer_division")
const VILLAGE_CENTER := Vector2i(MAP_SIZE / 2, MAP_SIZE / 2)
const VILLAGE_HALF := 3  # tiles from the village centre to its walls (the 7x7 block)
const VILLAGE_ORIGIN := VILLAGE_CENTER - Vector2i(VILLAGE_HALF, VILLAGE_HALF)  # top-left tile of the walled village

# --- co-op (docs/multiplayer-design.md) ---------------------------------------------------
const MAX_PLAYERS := 8
## Real seconds a device that connected to the host has to introduce itself
## (Net._hello) before it is disconnected: it holds a player's place. An honest
## client does it at once, so this only has to outlast a slow phone's stutter.
const HELLO_TIMEOUT := 20.0
## Real seconds a refused device stays connected, for the reason to reach it.
const REFUSED_KICK_DELAY := 0.3
const WAVE_EXTRA_PER_PLAYER := 0.25  # extra enemies: this x one village's wave, per player
const CARAVAN_SPEED := 1.4  # tiles per second
const VILLAGE_NAMES: Array[String] = ["Veliron's Outpost", "Rivermoor", "Eastwatch", "Ashford", "Greyholt", "Thornvale", "Kestrel Keep", "Mirefield"]
const VILLAGE_COLORS: Array[Color] = [Color("e0b340"), Color("4f8fe0"), Color("d8573e"), Color("5fbf5a"), Color("b86fe0"), Color("46c3c0"), Color("e07fb4"), Color("e8e0cf")]
## Tiles map_size(players) adds to the map's side for each MAP_SIZE_STEP_PLAYERS
## villages beyond the first such group (matches MAP_SIZES' spacing).
const MAP_SIZE_STEP := 25
## How many villages share one MAP_SIZE_STEP of map side.
const MAP_SIZE_STEP_PLAYERS := 2
## Tax on resources sent to another village (help_tax), for each player beyond the first.
const HELP_TAX_PER_PLAYER := 0.1
## The highest help_tax, however many players.
const HELP_TAX_MAX := 0.5


## Map side length for `players` villages: MAP_SIZE, plus MAP_SIZE_STEP for each
## further MAP_SIZE_STEP_PLAYERS villages (a part group counts as a whole).
static func map_size(players: int) -> int:
	var groups := ceili(float(clampi(players, 1, MAX_PLAYERS)) / MAP_SIZE_STEP_PLAYERS)
	return MAP_SIZE + MAP_SIZE_STEP * (groups - 1)


## Map side lengths a map can have (docs/map-editor-design.md §3). Generated
## games use map_size(players); the map editor makes and loads any of these.
const MAP_SIZES: Array[int] = [50, 75, 100, 125, 150, 175, 200]
## How many villages a map of each size may hold.
const MAP_SIZE_SLOTS: Dictionary[int, int] = {50: 1, 75: 2, 100: 4, 125: 6, 150: 8, 175: 8, 200: 8}


## The generator's per-slice amounts (treasures, ruins, lairs, mines) are tuned
## for the slices of map_size(players); a map of another size scales them by
## its slices' area (1.0 at the usual size, so those maps stay as they were).
static func gen_area_scale(size: int, players: int) -> float:
	return pow(float(size) / map_size(players), 2.0)


## The same for amounts that go with the map's width (edge spawns, rivers).
static func gen_length_scale(size: int, players: int) -> float:
	return float(size) / map_size(players)


## Tax on resources sent to another village: HELP_TAX_PER_PLAYER for each
## player beyond the first, at most HELP_TAX_MAX.
static func help_tax(players: int) -> float:
	return minf(HELP_TAX_PER_PLAYER * (players - 1), HELP_TAX_MAX)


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
const VILLAGE_LAYOUT_KINDS: Dictionary[String, String] = {"T": "wall_tower", "W": "wall", "G": "gate", "H": "hut", "X": "town_hall"}

## What a game starts with (Config.start_resources; a scenario has its own).
const START_GOLD := 150
const START_FOOD := 120
const START_MATERIALS := 70
const START_CIVILIANS: Array[StringName] = [&"builder", &"farmer", &"forester", &"explorer"]
## Built for free near the village at the start (the camp close to the
## forest); the starting farmer and forester work them. Each goes on the
## nearest free spot within START_BUILDING_RADIUS of the centre that isn't
## within START_BUILDING_GATE_CLEARANCE of a gate; where none fits (a farm
## among ash, sand, swamp or trees), the village simply starts without it. The
## map makes no room for them.
const START_BUILDINGS: Array[StringName] = ["farm", "camp"]
## How far from the village centre (tiles, square) a starting building may stand.
const START_BUILDING_RADIUS := 9
## No starting building stands this close to a gate (tiles, square).
const START_BUILDING_GATE_CLEARANCE := 2
## What a starting building reveals around it, in tiles.
const START_BUILDING_REVEAL := 2.5
## A starting building by the forest (BuildingData.by_forest) needs
## START_FOREST_MIN_TREES trees within START_FOREST_RADIUS tiles (square). Of
## such spots it takes the one with the lowest score: tiles to the centre, less
## START_FOREST_TREE_BONUS for each of those trees (START_FOREST_MAX_TREES at
## most) and START_FOREST_EDGE_BONUS for each within START_FOREST_EDGE_RADIUS.
const START_FOREST_RADIUS := 5
const START_FOREST_MIN_TREES := 6
const START_FOREST_MAX_TREES := 20
const START_FOREST_TREE_BONUS := 0.25
const START_FOREST_EDGE_RADIUS := 2
const START_FOREST_EDGE_BONUS := 0.3
const START_REVEAL_RADIUS := 7.5
## How far from the village centre (tiles, square) RoadSpots.near_village
## looks for a spot to mark (the tutorial's farm field, a scenario's; also
## RoadSpots.by_road's fallback when its window has no free spot).
const ROAD_SPOTS_VILLAGE_RADIUS := 9
## How far (tiles, square) a scenario's prebuilt building may stand from the
## place it is meant for (Scenario.prebuilt's "offset" and "near_site").
const PREBUILT_SPOT_RADIUS := 6

## The guided tutorial (docs/tutorial-design.md): its map, the small starting
## village (no farm, no farmer, no explorer), enough resources for every step
## (Config.tutorial_resources), and its two waves.
const TUTORIAL_SEED := 1337
const TUTORIAL_MAP_TYPE := "highlands"
const TUTORIAL_DIFFICULTY := "easy"
const TUTORIAL_CIVILIANS: Array[StringName] = [&"builder", &"forester"]
const TUTORIAL_BUILDINGS: Array[StringName] = ["camp"]
const TUTORIAL_GOLD := 200
const TUTORIAL_FOOD := 150
const TUTORIAL_MATERIALS := 150
## The spots for the steps (watchtower, farm field, barracks) are picked on
## the road the tutorial waves take (Vector2i(-1, -1): pick; the farm field:
## the nearest free spot by the village).
const TUTORIAL_TOWER_TILE := Vector2i(-1, -1)
const TUTORIAL_FARM_TILE := Vector2i(-1, -1)
const TUTORIAL_BARRACKS_TILE := Vector2i(-1, -1)
const TUTORIAL_CAMP_TILE := Vector2i(35, 30)  # (north-west of the village, by the forest, in plain view; -1: the usual start spot)
## Where on that road the watchtower and the barracks are picked: lo to hi
## road tiles before the gate, both inclusive (RoadSpots.by_road), the tower
## nearer the gate.
const TUTORIAL_TOWER_ROAD := Vector2i(3, 7)
const TUTORIAL_BARRACKS_ROAD := Vector2i(8, 13)
## The gatherers' step's corpses, when wave 1 left none, lie this many road
## tiles before the gate (by the tower).
const TUTORIAL_CORPSE_ROAD := 5
## The tutorial's waves come down that road from this many road tiles before the gate.
const TUTORIAL_SPAWN_DISTANCE := 18
## Its waves, each {enemy kind: count}.
const TUTORIAL_WAVES: Array[Dictionary] = [{"goblin": 2}, {"goblin": 5, "orc": 1}]
## Real seconds between a finished step and the next card.
const TUTORIAL_STEP_PAUSE := 1.0

## The title screen's background (ui/title/title_backdrop.gd): real games
## that play themselves behind the menu in slow motion, one scene after the
## other, each a fresh game on its own fixed map with a fixed setup. No fog,
## no sound, no input; enemies at a gate just vanish and the village can't fall.
## The scenes (their map, road, village, posts, enemies and camera) are
## TitleSceneData in data/title_scenes/; what all of them share is here.
## Times are real seconds.
const TITLE_BACKDROP_DURATION := 40.0  # per scene
const TITLE_BACKDROP_FADE_IN := 2.5  # from black, once a scene is ready
const TITLE_BACKDROP_FADE_OUT := 1.5  # to black, before the next scene
const TITLE_BACKDROP_BLACK := 0.3  # at least this long black between two scenes
## A scene's game is made over several frames, at most about this long each
## (seconds), so the menu stays responsive.
const TITLE_BACKDROP_BUILD_SLICE := 0.05
const TITLE_BACKDROP_SHADE := 0.3  # darkens the game behind the menu, so it reads (0: none)
## Every new scene a random one, never the one just played (false: in order).
const TITLE_BACKDROP_RANDOM := true
## What a scene's village starts with (Config.title_backdrop_resources).
const TITLE_BACKDROP_GOLD := 0
const TITLE_BACKDROP_FOOD := 5000
const TITLE_BACKDROP_MATERIALS := 0

## In-game statistics (docs/statistics-design.md): the Statistics screen
## (top-bar button next to the library, key T, the game-over screen).
## The screen opens from this wave on (always at game over).
const STATS_FROM_WAVE := 2
## Game seconds between two samples for the Timeline graphs (game time:
## faster at 2x / 4x, nothing while paused).
const STATS_SAMPLE_INTERVAL := 15.0
## Co-op client: real seconds between two requests for fresh numbers while
## the screen is open.
const STATS_CLIENT_REFRESH := 5.0
## The "Best neighbour" award: a unit sent counts as much as this many
## resources sent by caravan.
const STATS_UNIT_SENT_VALUE := 50
## Enemy kinds with their own "killed" row (the rest: "Others"; raised dead
## have a row of their own).
const STATS_KILL_KINDS: Array[StringName] = [&"goblin", &"skeleton", &"ghoul", &"orc", &"witch", &"rat", &"wolf", &"goblin_raider", &"thief", &"gargoyle", &"necromancer", &"wrathwood"]

## Saving and loading games (docs/save-design.md): where the save files go,
const SAVE_DIR := "user://saves"
## how many games keep their autosave (older ones are deleted; manual saves
## never are),
const SAVE_KEEP_AUTOSAVES := 5
## the longest name a save can have,
const SAVE_NAME_MAX := 30
## and the largest body (uncompressed bytes) a save file may claim: a file
## claiming more is broken, never unpacked (a real save is a few MiB at most).
## A packed map (MapData.from_bytes: a save's, the co-op host's) has the same cap.
const SAVE_BODY_MAX := 64 * 1024 * 1024

## The game log file (GameLog): every event-log message of a game, at every
## level, written to one text file per game in GAME_LOG_DIR
## (<start date>_<start time>_<game id>.log). A game that is saved and loaded
## goes on in its file. Only the newest GAME_LOG_KEEP files are kept (older
## ones are deleted when a game starts). No file on the web (user:// is hidden
## in the browser's storage): a debug build keeps the lines in memory and the
## Debug page downloads them. Not kept for the tutorial, the title backdrop or
## a co-op client. The lines in memory are at most GAME_LOG_WEB_LINES: past
## that the older half is dropped. A co-op host also writes down the commands it
## refused other players, for each village at most one every
## GAME_LOG_REFUSED_PAUSE seconds (real time) and at most GAME_LOG_REFUSED_TEXT
## characters of its type and of the reason, so nobody can flood the file.
const GAME_LOG_DIR := "user://game_logs"
const GAME_LOG_KEEP := 20
const GAME_LOG_WEB_LINES := 50_000
const GAME_LOG_REFUSED_PAUSE := 2.0
const GAME_LOG_REFUSED_TEXT := 80

## F2 (Hud, Screenshot): the whole window as a PNG named
## <SCREENSHOT_PREFIX>_YYYY-MM-DD_HH-MM-SS.png, saved in the system's pictures
## folder (Pictures on Linux / Windows / Android) when it exists and can be
## written, else in SCREENSHOT_DIR; the web build downloads it instead.
const SCREENSHOT_PREFIX := "Velirons-Outpost"
const SCREENSHOT_DIR := "user://screenshots"

## World generation (docs/world-design.md). The map is cut into one equal-area
## slice per player around its centre; each village sits near its slice's
## centre. Zones come from height x moisture; ash land only around volcanoes.
## Map types (docs/world-design.md §8) are in data/map_types/ (MapTypeData).
## Zones (their ground, trees, decoration, rules and bridge look) are in
## data/zones/ (ZoneData).
## Decorations no zone scatters, for hand-made maps (the map editor offers
## them with the zones' own): the dried-up well in scenario 5's fort.
const EXTRA_DECOR: Array[String] = ["well_dry"]
## Land shares of the zones from height x moisture (before map-type shifts);
## ash comes on top, around volcanoes.
const ZONE_SIZE := 22.0  # typical zone diameter, tiles
const ZONE_BLEND := 0.06  # field noise at zone borders (share of the 0..1 range)
const DESERT_MAX_SHARE := 0.2  # steppe at most this share of the map (a map type may set its own steppe_max)
const VILLAGE_NEAR_RING := 4  # tiles from a village centre (Chebyshev) where no woods are planted and no object goes
const ZONE_FAIR_RADIUS := 12.0  # around every village: enough meadow and trees
## Least share of meadow and of forest tiles among the land within ZONE_FAIR_RADIUS.
const ZONE_FAIR_MIN_MEADOW := 0.25
const ZONE_FAIR_MIN_TREES := 0.25
const ZONE_FAIR_CLEAR := 8.0  # no steppe, swamp or ash this close to a village
const ZONE_FAIR_SPREAD := 0.15  # max difference in zone shares between slices
## Trees planted when a village has too few (ZONE_FAIR_MIN_TREES): they grow
## as woods, one tile at a time, on the open tile scoring best. Score =
## ZONE_FAIR_WOODS_GROW x forest tiles among its 8 neighbours
## + ZONE_FAIR_WOODS_CLUMP x a noise value (0..1, so groves form in patches)
## + ZONE_FAIR_WOODS_FAR x distance from the centre / ZONE_FAIR_RADIUS
## - ZONE_FAIR_WOODS_MEADOW if it is meadow (kept for farms where possible).
const ZONE_FAIR_WOODS_ZONE := "oak"  # the woods' zone (its ground and tree mix)
const ZONE_FAIR_WOODS_GROW := 1.0
const ZONE_FAIR_WOODS_CLUMP := 2.0
const ZONE_FAIR_WOODS_NOISE := 0.15  # the clump noise's frequency
const ZONE_FAIR_WOODS_FAR := 0.6
const ZONE_FAIR_WOODS_MEADOW := 1.5
## Trees in the grove planted when no spot near a village suits the worker
## camp (nearest its middle first there, the same scoring otherwise).
const ZONE_FAIR_WOODS_GROVE := 14
## Villages: within this of their slice's centre, on dry flat land.
const VILLAGE_CENTER_RADIUS := 12.0
const VILLAGE_BORDER_GAP := 8.0  # tiles from the slice's border
const VILLAGE_MAP_MARGIN := 9  # village centres stay this far from the map edge
const VILLAGE_VOLCANO_DIST := 20.0
const VILLAGE_SEA_DIST := 10.0
## Roads (A*, 4 directions, on a cost map by zone; see docs/world-design.md §5).
const VILLAGE_MIN_LINKS := 2  # road links per village with 3+ players (1 with 2)
const ROAD_DETOUR_MAX := 2.5  # a link longer than this x the straight distance is dropped
const ROAD_COSTS: Dictionary[String, float] = {"road": 0.3, "meadow": 1.0, "steppe": 1.0, "heath": 1.6, "oak": 1.6, "pine": 2.5, "swamp": 2.5, "ash": 2.0, "city": 1.0, "crossing": 4.0, "pass": 15.0}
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
## Mountains and volcanoes.
const MOUNTAIN_SHARE := Vector2(0.05, 0.08)  # of the map, x the type's "mountains"
const VOLCANO_ASH_RADIUS := 6.0
const VOLCANO_NO_BUILD := 3.0  # tiles from the crater's centre tile
const VOLCANO_SLICE_DIST := 26.0  # from every slice centre (villages keep VILLAGE_VOLCANO_DIST)
## Look of a bridge over lava, whatever the zone (a zone's own is ZoneData.bridge_style).
const LAVA_BRIDGE_STYLE := "charred"
## Tries with the next seed when a generated map fails its checks.
const MAP_TRIES := 5
## The start screen (docs/ui-design.md §2a, LoadingScreen), in real seconds:
## how long it stays plain black (bar gone) once the game is ready,
const LOADING_BLACK := 0.1
## its fade into the game after that,
const LOADING_FADE := 1.0
## how long a co-op host waits for every client to have built the level
## before all start together,
const LOADING_WAIT_CLIENTS := 10.0
## and how long the title shows why a start gave up.
const LOADING_NOTICE_TIME := 4.0
## How long each generator stage takes, relative (measured with GEN_PROFILE),
## by stage (MapGenerator's stage names): the start screen's bar moves by
## these (docs/ui-design.md §2a).
const MAP_STAGE_WEIGHTS: Dictionary[String, float] = {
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
## The kinds of treasure are in data/treasures/ (TreasureData).
## The kinds of relic are in data/relics/ (RelicData).
const RELIC_MAX := 2  # relics per map
## Monster camps guard some far treasures: neutral monsters that stay by the
## camp and fight whoever comes close. Cleared only on the player's order.
## Their monsters are the map type's, by tier (MapTypeData.camp_rosters).
const CAMP_CHANCE: Array[float] = [0.0, 0.5, 1.0]  # a camp guards a treasure of tier 1/2/3 (every slice has one tier-3 camp)
const CAMP_AGGRO := 3.5  # monsters attack what comes this close to the camp
const CAMP_LEASH := 5.0  # and never follow it farther from the camp
const CAMP_REPLAN := 0.4  # seconds between finding a guard's way again (to its foe, or home)
const CAMP_SCAN := 0.25  # seconds between a guard's looks for a foe near its camp
const CAMP_RETURN_PACE := 0.6  # share of its speed a guard walks back to its spot at
const CAMP_HP_SCALE := 1.5  # camp monsters are a bit tougher than wave enemies
## Unit-unlock sites: dormant until their wave, then the hero unlocks the unit
## there for every player. Copies: max(1, floor(players x UNLOCK_SITE_SHARE)).
## When new units are added later: ask how each one is unlocked.
## The kinds of site are in data/unlock_sites/ (UnlockSiteData).
const UNLOCK_SITE_SHARE := 0.5
## Ruined watchtowers: claimed by the hero (Explore mode), restored by a builder.
const RUINED_TOWERS := Vector2i(0, 2)  # per slice
const RUIN_DISTANCE := Vector2(12.0, 40.0)
const RUIN_CLAIM_TIME := 5.0
## Monster lairs: their look by zone (1x1 or 2x2), which is also their theme
## (data/lair_themes/<look>.tres: name, kinds it sends, guards).
const LAIRS: Dictionary[String, String] = {"mountain": "lair_cave", "pine": "lair_tree", "swamp": "lair_ruin", "ash": "lair_pit", "steppe": "lair_crypt"}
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
## sending only its theme's kinds (data/lair_themes/; those whose wave has
## come; goblins otherwise), and has guards (wave-strength). The hero can
## clear it: it drops loot and sleeps LAIR_QUIET_WAVES waves, then wakes again.
const LAIR_FROM_WAVE := 10
const LAIR_EVERY := 3
const LAIR_QUIET_WAVES := 3
## A cleared lair's loot (a sack at its door): x (1 + LAIR_LOOT_GROWTH per
## wave past LAIR_FROM_WAVE); sometimes a relic instead (one the clearing
## village doesn't have yet).
## Ranges by resource, from x to y.
const LAIR_LOOT: Dictionary[Economy.Res, Vector2i] = {Economy.Res.GOLD: Vector2i(60, 100), Economy.Res.MATERIALS: Vector2i(20, 40)}
const LAIR_LOOT_GROWTH := 0.1
const LAIR_RELIC_CHANCE := 0.25
## Mines on the outer edge of mountain ranges, linked to the roads, worked
## by one miner (first to arrive). Walking up to one unlocks the miner for all.
const MINES_PER_SLICE := 1.0  # x the map type's "mines"
const MINE_DISTANCE := 10.0  # from any village
const MINE_GOLD_RATE := 0.25  # gold per second
const MINE_REACH := 2.0

## Sight: explored tiles are only "under surveillance" (enemies visible) near
## observers. Building sight is BUILDING_SIGHT + size / 2 (whole tiles) around the anchor tile;
## a kind that sees its own distance has it in its data's `sight` (BuildingData).
const UNIT_SIGHT := 4.0  # villagers and soldiers outside the walls
## Every unit of ours outside (villagers, the hero, soldiers, summons,
## caravans) also explores the fog this close around it, whatever it's doing.
## The hero earns XP for it like for exploring. Explorers see further.
const UNIT_REVEAL := 1.8
const BUILDING_SIGHT := 3.0  # every other finished building
const TOWER_SIGHT_BONUS := 0.7  # manned towers see this far beyond their range
## The coming map model's levels (docs/map-model-design.md §3.5): a watcher sees
## this many tiles further for each level it looks down, and this many less for
## each level it looks up (a tower still sees at least its range). Small, so a
## watcher on the upland gains a little, not a new view. Not used yet.
const SIGHT_STEP_PER_LEVEL := 0.5

## Every building kind, the village's pieces too, is a BuildingData (or a
## subclass: TowerData, TownHallData, WarehouseData) in data/buildings/: its
## price, build time, size, HP per level, defence class and the like; its
## upgrade levels are in data/building_levels/ (BuildingLevels).

## The battlefield's fallen (scenario 6; Corpse.fallen, Graveyard): a
## gatherer carries this many of them per trip (the dead are heavy),
const FALLEN_CARRY := 1
## and lays each in its grave in this many seconds.
const FALLEN_BURY_TIME := 4.0

## The marketplace's numbers (prices, levels, caravans, equipment and
## relics on offer) are data: MarketData in data/buildings/market.tres, its
## levels in data/building_levels/market.tres.
## The market dialog (MarketDialog): the steps of its asking-price buttons
## (co-op), and how many of the village's items and relics it shows to sell
## (most copies first, then the newest; the rest behind a tile that opens the
## armoury).
const MARKET_PRICE_STEPS: Array[int] = [-50, -10, 10, 50]
const MARKET_DIALOG_ITEMS := 3

## Without the Fortifications advancements, walls, gates and towers stop at this level.
const PIECE_BASE_MAX_LEVEL := 3

## Repairs (docs/siege-design.md §4): building material only, REPAIR_SHARE of
## the material spent on the building (price plus paid upgrades) times the
## missing share of its HP (rounded up); a builder's REPAIR_TIME_SHARE of its
## build time times that share. A devastated building costs half of what went
## into it; a ruined watchtower is restored the same way, a ruined hut rebuilt.
const REPAIR_SHARE := 0.5
const REPAIR_TIME_SHARE := 1.0
## Enemies at the village (docs/siege-design.md §5).
const SIEGE_BREACH_SCAN := 0.25  # s between the looks for enemies inside a village's walls
const SIEGE_APPROACH := 3  # tiles around the village's pieces where enemies leave their road
const SIEGE_HP_PER_STEP := 10.0  # an intact barrier counts one step's detour per this much HP
const SIEGE_SWITCH_MARGIN := 3.0  # steps cheaper before an enemy leaves the barrier it hits
const SIEGE_RESCAN := 0.5  # s between an enemy's second thoughts at a barrier
const SIEGE_REBUILD_INTERVAL := 0.4  # s: a stale field is rebuilt at most this often
const SIEGE_SLIP_TIME := 4.0  # s an intact gate holds a rat or thief (entry SLIP)
const SIEGE_SLOW_COST := 20  # field cost of a step on shallow water or swamp (ground: 10)
## Inside, a raider takes the nearest intact hut with this chance, else the
## nearest other target (the town hall, a building inside; §5.3).
const SIEGE_RAID_HUT_WEIGHT := 0.5
## Lurkers (docs/enemies-design.md §9): kinds on foot that can't break
## anything ("siege" 0: necromancer, siren, spider mother, snake). At a
## village with no breach they roam outside its walls, each kind going for
## what it wants (EnemyBehavior.lurk_goal). A breach and they go in. Once only
## enemies that can't get in are left of a wave (lurkers, rats) and every
## lurker has lurked LURK_MIN_TIME, after LURK_LINGER they leave: rats vanish,
## lurkers walk back the way they came and vanish at the map edge, no loot.
## Never further from the walls than SIEGE_APPROACH + this many tiles,
const LURK_LEASH := 4.0
## a stretch of this many tiles (from, to) at a time,
const LURK_STRETCH := Vector2(2.0, 5.0)
## with a rest of this many seconds (from, to) between.
const LURK_REST := Vector2(1.0, 3.0)
## Kinds with "lurk_shy" keep this many tiles beyond the reach of manned towers.
const LURK_TOWER_MARGIN := 1.0
const LURK_MIN_TIME := 20.0  # s
const LURK_LINGER := 30.0  # s

## Villager roles (what each costs, its speed, where it works) are data:
## CivilianData in data/civilians/.
## Unit kinds and villager roles that have to be unlocked first are data
## (MilitaryData.locked, CivilianData.locked; Game.locked_kinds); unlocks are
## global, for every village (docs/world-design.md §9.4, §9.6).

## Villagers have HP: any enemy can hurt them (they flee, never fight); at 0
## they die. At home they regen CIVILIAN_REGEN per second; nobody else heals
## them, so a hit that leaves them hurt badly sends them home to recover
## (CIVILIAN_RECOVER_SHARE). Thick-skinned (AdvancementData civilian_hp)
## raises the max HP, never the regen.
const CIVILIAN_HP := 20.0
const CIVILIAN_REGEN := 2.0
## Recovering (Civilian.recovering; docs/village-design.md): a damage hit that
## leaves a villager below this share of their max HP sends them home, where
## they stay until their HP is full again, then go back to work.
const CIVILIAN_RECOVER_SHARE := 0.5
const FOOD_UPKEEP := 0.05  # food per civilian per second
## Every military unit eats too (docs/village-design.md §2a), wherever it is
## (post, bench, reserve, walking, downed); the hero and summons never do.
## Food per second: MILITARY_UPKEEP_BASE x (1 + MILITARY_UPKEEP_PER_LEVEL x
## (level - 1)), x MILITARY_UPKEEP_SPEC for a specialisation (MilitaryData.branch_of set;
## MilitaryData.upkeep_at). Scenario.army_upkeep scales it.
const MILITARY_UPKEEP_BASE := 0.02
const MILITARY_UPKEEP_PER_LEVEL := 0.1
const MILITARY_UPKEEP_SPEC := 1.2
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
##   enemy within BUILD_QUEUE_DANGER_RADIUS tiles;
## - by bucket (BuildBucket, in data/build_queue/build_queue.tres): the first
##   bucket that lists both the job ("build", "repair": a hut rebuild and
##   restoring a ruined watchtower too, "upgrade", "teardown";
##   Construction.job_type) and the building's kind
##   ("*": any), earlier buckets first; a bucket marked last_stand only takes
##   the town hall's repair during its last stand;
## - any number of builders (and the hero) work one site, their progress
##   adding up: a free job goes by the order above; one that already has
##   builders is joined only if the time the help saves there is more than the
##   walk to it (the last stand's bucket skips that test: everyone goes);
## - within a bucket, jobs already started first, then the lowest score:
##   tiles from the builder minus BUILD_QUEUE_AGE_TILES_PER_MIN per minute in
##   the queue;
## - a job interrupted BUILD_QUEUE_DEMOTE_AFTER times (builders fled from it)
##   drops one bucket, until its wave is over or no enemy has been near it for
##   BUILD_QUEUE_DEMOTE_CALM seconds;
## - a job found unreachable is skipped for BUILD_QUEUE_UNREACHABLE_RETRY seconds;
## - a builder who finishes a job walks straight on to the next one if it is
##   within BUILD_QUEUE_CHAIN_RADIUS tiles, instead of going home to rest first.
const BUILD_QUEUE_AGE_TILES_PER_MIN := 10.0
const BUILD_QUEUE_DANGER_RADIUS := 5.0  # (a little more than EVADE_RADIUS)
const BUILD_QUEUE_DEMOTE_AFTER := 2
const BUILD_QUEUE_DEMOTE_CALM := 30.0
const BUILD_QUEUE_UNREACHABLE_RETRY := 5.0
const BUILD_QUEUE_CHAIN_RADIUS := 12.0
## Tearing down a placed building (not huts): a builder takes this share of
## its build time, and this share of the building material spent on it
## (price plus paid upgrades, rounded down) comes back.
const TEARDOWN_TIME_SHARE := 0.5
const TEARDOWN_REFUND := 0.33
const FARMER_REST := 4.0
const HARVEST_TIME := 2.5
const FARM_RATE := 0.4  # food per second while a farmer is assigned
const FARM_WATER_BONUS := 0.1  # a farm next to water (meadow: data/zones/meadow.tres farm_bonus)
const FARM_CAPACITY := 40.0
## The coming map model's farms (docs/map-model-design.md §4.1): while placing a
## farm, its highlight by the mean fertility of its nine tiles: good (green) at
## FARM_FERTILITY_GOOD or more, fair (yellow) below it, poor (orange, still
## buildable) below FARM_FERTILITY_POOR. Not used yet.
const FARM_FERTILITY_GOOD := 0.6
const FARM_FERTILITY_POOR := 0.4
const EXPLORER_REVEAL := 2.6
const EVADE_RADIUS := 4.5  # civilians run home when an enemy gets this close
## A villager (or the hero) fleeing from a monster camp's guards uncovers the
## camp this far round its tile (Civilian._reveal_camps), so it can be attacked.
const CAMP_REVEAL := 1.5
const EVADE_REST := 6.0
## Fleeing (Civilian._evade; docs/village-design.md): while running, a
## villager (or the hero) looks every FLEE_CHECK_EVERY seconds whether any
## enemy that scares villagers is still within FLEE_CLEAR_RADIUS; none, it
## stops and goes back to work from where it stands (resume_work), no walk home.
const FLEE_CHECK_EVERY := 3.0
const FLEE_CLEAR_RADIUS := 6.0  # (more than EVADE_RADIUS, so they don't turn straight back)
## Those that flee away (Civilian.flees_away: the explorer, the hero in
## Explore mode) don't run home at all: they run FLEE_AWAY_DISTANCE tiles to
## explored land that leads away from the enemies (at least FLEE_CLEAR_RADIUS
## from each), and home only when there is no such place.
const FLEE_AWAY_DISTANCE := 8.0
const FORESTER_CHOP_SESSION := 4.0  # seconds of chopping per trip
const FORESTER_REST := 3.0  # rest at the camp between trips
const FORESTER_MATERIAL_PER_TRIP := 3  # paid every time the forester is back at camp
const FORESTER_SEARCH_RADIUS := 10.0  # trees farther than this from the camp are ignored
## Total chopping time (seconds) before a tree falls and its tile turns to
## meadow, per tree art/flavour.
const TREE_CHOP_TIME: Dictionary[String, float] = {"tree_pine_0": 20.0, "tree_pine_1": 28.0, "tree_pine_2": 24.0, "tree_oak": 36.0, "tree_oak_1": 36.0, "tree_oak_2": 36.0,
	"tree_dead": 10.0, "tree_dead_1": 10.0, "stump_charred": 8.0}
## The coming map model's trees (PlantData, docs/map-model-design.md §5): each
## tree stage's share of its species' PlantData.chop_time, and so of its wood
## (grown is today's tree). Giant stages per tile of the giant, so a giant's wood
## scales with its size. The felled stages are what is left after the fall (a
## tree falls at the first stroke, which takes a little of it), so a generated
## map's untouched fallen log holds that much. Not used by the map yet.
const TREE_STAGE_WOOD: Dictionary[StringName, float] = {
	&"sapling": 0.0, &"young": 0.5, &"grown": 1.0, &"ancient": 2.0,
	&"gigantic": 2.0, &"felled_gigantic": 1.8, &"dead": 0.4, &"felled": 0.9,
}
## The coming map model's chasm bridges (docs/map-model-design.md §3.4): a
## bridge spans at most this many chasm tiles, end to end; a map with a longer
## one is refused on load. Not used yet.
const CHASM_BRIDGE_MAX_SPAN := 2
## The map model's variants are painted in patches from noise, not tile by tile
## (docs/map-model-design.md §2): the noise's frequency, in 1 / tiles, so a
## patch is some 1 / this tiles across (LegacyMap).
const VARIANT_NOISE_FREQUENCY := 0.15
const GATHERER_CAPACITY := 6  # corpses carried per trip
const GATHERER_LOOT_TIME := 1.0  # seconds per corpse
const GATHERER_REST := 3.0
## A corpse is "safe" when no living enemy is this close to it.
const CORPSE_SAFE_RADIUS := 6.0
const CORPSE_LIFETIME := 240.0  # seconds before an uncollected corpse rots away
## The leash on a scout (ExploreJob, docs/village-design.md): the village's
## nearest fog worth a trip (a fog tile with at least EXPLORE_HOME_MIN_SHARE
## of the scout's view still fog) is d steps from the village; fog more than
## d x EXPLORER_WANDER_FACTOR + EXPLORER_WANDER_SLACK steps out is past the
## leash.
const EXPLORER_WANDER_FACTOR := 3.0
const EXPLORER_WANDER_SLACK := 8
const EXPLORER_CLAIM_RADIUS := 7.0
const EXPLORER_CLAIM_PENALTY := 30
## How a scout (explorer, the hero exploring; ExploreJob, docs/village-design.md)
## picks where to go: every walkable tile it can walk to within
## EXPLORE_SEARCH_REACH tiles (a diagonal step counts √2) scores the fog it
## would uncover there (unexplored tiles within its sight radius) / (walk +
## EXPLORE_DIST_OFFSET), x (1 + EXPLORE_MOMENTUM x cos(the angle off its
## heading)), x EXPLORE_CLAIM_FACTOR near another scout's target
## (EXPLORER_CLAIM_RADIUS), / (1 + EXPLORE_LEASH_PULL x the steps it lies past
## the leash), x (hero) up to 1 + EXPLORE_SITE_NEAR_BONUS near a site she had
## to flee from (within EXPLORE_SITE_NEAR_RADIUS). The best is its target; it
## walks there and picks again on arriving, or once the target has lost all
## but EXPLORE_REPLAN_SHARE of the fog it was picked for (looked at every
## EXPLORE_THINK_EVERY seconds). Nothing within reach, or the best more than
## EXPLORE_LEASH_HARD steps past the leash: the village's nearest fog. The
## hero, fled from monsters at a site (claim, loot), sets it aside and looks
## again after EXPLORE_SITE_RETRY seconds: back to it once the monsters she
## fled from are dead or gone from it.
const EXPLORE_SEARCH_REACH := 40.0
const EXPLORE_DIST_OFFSET := 3.0
const EXPLORE_MOMENTUM := 0.6
const EXPLORE_CLAIM_FACTOR := 0.3
const EXPLORE_REPLAN_SHARE := 0.3
const EXPLORE_THINK_EVERY := 0.5
## The leash's nearest fog worth a trip: a fog tile with at least this share
## of the scout's view still fog (see EXPLORER_WANDER_FACTOR).
const EXPLORE_HOME_MIN_SHARE := 0.4
const EXPLORE_LEASH_PULL := 0.25
const EXPLORE_LEASH_HARD := 12
const EXPLORE_SITE_RETRY := 15.0
const EXPLORE_SITE_NEAR_RADIUS := 12.0
const EXPLORE_SITE_NEAR_BONUS := 2.0
## A scout's way there (Pathing.scout_path) prefers fog: a step onto
## explored land costs EXPLORE_EXPLORED_COST, one onto its own trail this trip
## (every tile within EXPLORE_TRAIL_RADIUS of where it walked)
## EXPLORE_TRAIL_COST, a step into fog 1.
const EXPLORE_EXPLORED_COST := 1.5
const EXPLORE_TRAIL_COST := 4.0
const EXPLORE_TRAIL_RADIUS := 1
## A scout (explorer, the hero exploring) that fled from a monster camp's guards
## on its way to some fog sets that fog aside, and all fog this close to it,
## while those guards live: the way there runs past them (ExploreJob).
const EXPLORER_BLOCKED_RADIUS := 4.0

## --- Advancements (docs/advancements-design.md) -------------------------------------------
## Researched at the town hall, one at a time, for a price and research time;
## one village's own, for this game only. Each is an AdvancementData in
## data/advancements/ (its conditions and effects are documented there). Tier 1
## needs the hall at level ADVANCEMENT_TIERS[1], tier 2 at ADVANCEMENT_TIERS[2].
const ADVANCEMENT_TIERS: Dictionary[int, int] = {1: 2, 2: 3}
## Murder holes' stakes (BarrierPart.spikes_radius): SPIKES_FX_RADIUS (tiles) for
## an enemy the size of SPIKES_FX_REF_SIZE (world px, the larger of its
## sprite's width and height: an orc's), scaled by size within
## SPIKES_FX_MIN..SPIKES_FX_MAX, so a rat gets small stakes and a mounted
## knight or a wrathwood big ones.
const SPIKES_FX_RADIUS := 0.8
const SPIKES_FX_REF_SIZE := 57.5
const SPIKES_FX_MIN := 0.6
const SPIKES_FX_MAX := 2.2
## The categories' names (AdvancementData.Category, in the research dialog's
## tab order): only a grouping, never a rule (docs/advancements-design.md §8).
## Each has an emblem (advancement_category_icon) and tints its advancements'
## badges (tools/art/icons.py, ADV_CATEGORY_TINTS).
const ADVANCEMENT_CATEGORIES: Dictionary[AdvancementData.Category, String] = {
	AdvancementData.Category.ARMS: "Arms", AdvancementData.Category.STRONGHOLD: "Stronghold",
	AdvancementData.Category.HEARTH: "Hearth", AdvancementData.Category.FRONTIER: "Frontier",
}
## Better targeting (docs/advancements-design.md §5): the rule per unit kind
## and summon kind is data (MilitaryData.targeting_better,
## SummonData.targeting_better); anyone else keeps the default. Rules:
## "default" (nearest the village centre), "weakest", "strongest", "fastest",
## "group" (most enemies around it), "pushable" (what a throw-back moves
## first), "unholy" (unholy first), "support" (the support flag first),
## "frost" (where the frost blast adds the most slow: Targeting.slow_gained).
## Manual targeting: the switch every tower gets, in its order (the first is the default).
const TARGETING_MANUAL: Array[String] = ["default", "weakest", "strongest", "fastest", "support"]
const TARGETING_NAMES: Dictionary[String, String] = {"default": "Nearest the centre", "weakest": "Weakest first", "strongest": "Strongest first",
	"fastest": "Fastest first", "support": "Support first", "group": "Biggest group", "pushable": "What it can throw back", "unholy": "Unholy first",
	"frost": "Most slow gained"}
## "group": enemies within this many tiles of a target count as its group.
const TARGETING_GROUP_RADIUS := 1.5


## --- Military (docs/military-design.md) ------------------------------------------------
## Every unit kind is a MilitaryData (or a subclass) in data/military/: its
## stats for level 1 and level MAX_UNIT_LEVEL, the curve between them, its
## costs, role and posts (documented there).
const MAX_UNIT_LEVEL := 10
## From this level a base unit can also turn into level 1 of a specialisation.
const BRANCH_MIN_LEVEL := 3
## Seconds a downed unit needs to come back: level 1 / level 10 (linear between).
const UNIT_REVIVE_TIME := [30.0, 45.0]
## Relics never cut that below this share of it.
const UNIT_REVIVE_MIN_SHARE := 0.2
## HP per second a unit heals on a barracks bench, or unused in the reserve.
const UNIT_REGEN := 1.0
## Field combat (barracks sorties): melee reach, and how far beyond the
## barracks' range units chase before turning back.
const UNIT_MELEE_RANGE := 0.8
const SORTIE_LEASH := 2.0

## A poison dose (docs/enemies-design.md §4; Poison): the first tick is the
## blow's damage, at once; every POISON_INTERVAL s the next, POISON_DECAY x
## the one before, until a tick would be below POISON_CUTOFF HP. The
## poisoner's own "poison" entry ("decay", "interval", "cutoff") overrides any
## of these. A new dose replaces the running one only if it deals more in
## total than what that one has left.
const POISON_DECAY := 0.7
const POISON_INTERVAL := 1.0
const POISON_CUTOFF := 0.5


## Seconds a downed unit of `level` needs to revive.
static func unit_revive_time(level: int) -> float:
	return lerpf(UNIT_REVIVE_TIME[0], UNIT_REVIVE_TIME[1], float(clampi(level, 0, MAX_UNIT_LEVEL - 1)) / (MAX_UNIT_LEVEL - 1))


## Training XP needed is multiplied by this per difficulty (see Settings).
const TRAIN_XP_DIFFICULTY: Dictionary[Settings.Difficulty, float] = {Settings.Difficulty.EASY: 0.8, Settings.Difficulty.NORMAL: 1.0, Settings.Difficulty.HARD: 1.5}
## Training and gold mix: a unit's training progress towards its next level
## takes this share of it off that level's gold price (1.0: 1:1, so 60 % trained
## leaves 40 % of the gold to pay). Never off a specialisation.
const TRAIN_GOLD_DISCOUNT := 1.0

## The hero's equipment (docs/items-design.md §3, §6): one item per slot
## (ItemData.Slot), each item's values in data/items/<id>.tres (ItemData).
## The slots' names, for the hero panel, the armoury and the library.
const ITEM_SLOT_NAMES: Dictionary[ItemData.Slot, String] = {ItemData.Slot.WEAPON: "Weapon", ItemData.Slot.ARMOUR: "Armour", ItemData.Slot.ACCESSORY: "Accessory", ItemData.Slot.MOVEMENT: "Movement"}
## The town hall's armoury: equipment not worn and the village's relics, at most this many together.
const ARMOURY_CAP := 12
## Where items come from (docs/items-design.md §5; ItemDrops). Every ordinary
## item (ItemData.ordinary) can come from any source, all equally likely (a
## scenario may narrow that, Scenario.item_pool). Only where Game.items_enabled.
## A carrier is never a water-only, flying, "pin_proof" or named enemy.
## The chance per monster camp that one of its guards carries an item.
const ITEM_SOURCES_CAMP := 0.35
## The chance, each time a lair wakes, that one of its guards carries one.
const ITEM_SOURCES_LAIR := 0.5
## The chance a cleared lair's sack holds an item (after LAIR_RELIC_CHANCE).
const ITEM_SOURCES_LAIR_LOOT := 0.15
## Late-wave carriers only from this wave on.
const ITEM_SOURCES_WAVE_FROM := 8
## The chance per wave (from ITEM_SOURCES_WAVE_FROM) that one wave enemy carries one.
const ITEM_SOURCES_WAVE := 0.3
## The chance a generated treasure of tier 2 or 3 that holds gold holds an
## item instead (never a shrine; a relic first).
const ITEM_SOURCES_TREASURE := 0.35
## Items in treasures per village slice at most.
const ITEM_SOURCES_TREASURE_MAX := 2
## Gold a treasure holding an item pays where items are off.
const ITEM_SOURCES_TREASURE_GOLD := 120
## Tiles around a fallen carrier searched for a free spot for the sack (none: the item is lost).
const ITEM_SOURCES_DROP_RADIUS := 6


## An item's icon (art name; tools/art/icons.py, ITEM_ICONS, draws one for each).
static func item_icon(id: StringName) -> String:
	return "item_" + String(id)


## A relic's icon (art/relic_<id>.svg, tools/art/icons.py, RELIC_ICONS: a gold-rimmed badge).
static func relic_icon(id: StringName) -> String:
	return "relic_" + String(id)


## What every summoned elemental shares (each kind's own numbers are in
## data/summons/, SummonData). HP and damage come from the summoner's level; at
## level 1 an earth elemental is as strong as a Normal goblin.
## Seconds between its blows.
const SUMMON_ATTACK_COOLDOWN := 1.0
## Close combat: how near its foe must be.
const SUMMON_ATTACK_RANGE := 0.8
## It notices enemies this close.
const SUMMON_SIGHT := 3.5
## It wanders and chases within this distance of its tower.
const SUMMON_LEASH := 4.0
## Seconds after its last blow or hurt before it heals (SummonData.regen).
const SUMMON_REGEN_DELAY := 2.0

## Emergency trading (docs/village-design.md §2): gold for food or building
## material from the top bar, no marketplace needed: a bundle is
## EMERGENCY_TRADE_AMOUNT of the resource for EMERGENCY_TRADE_GOLD gold, bought
## so many bundles at a time as the buttons EMERGENCY_TRADE_BUNDLES offer.
## Always dearer per unit than the marketplace's buying (MarketData.goods, data/buildings/market.tres), or the
## marketplace would be pointless: market_bot checks it.
const EMERGENCY_TRADE_AMOUNT: Dictionary[Economy.Res, int] = {Economy.Res.FOOD: 10, Economy.Res.MATERIALS: 10}
const EMERGENCY_TRADE_GOLD: Dictionary[Economy.Res, int] = {Economy.Res.FOOD: 17, Economy.Res.MATERIALS: 20}
const EMERGENCY_TRADE_BUNDLES: Array[int] = [1, 5]
## The most bundles one emergency_buy command may ask for.
const EMERGENCY_TRADE_MAX_BUNDLES := 100

## Phones: how often (seconds) the screen's safe area (a camera cutout or
## notch the UI keeps clear of, see Layout.insets) is read again.
const SAFE_AREA_POLL := 0.5

## How big the UI is drawn (Layout, docs/ui-design.md). Phones and tablets
## (and mobile browsers) stretch the 1280x720 canvas over the screen, so the
## UI fills it at finger size. A desktop screen sizes it as if its short side
## had UI_SCALE_DESKTOP_ROWS canvas rows (Full HD: 1x, 4K: 2x, a 1440p screen
## 1.33x), never below UI_SCALE_MIN_SCALE (a small laptop screen) and never
## larger than the plain stretch (the canvas never gets smaller than
## 1280x720). The player's "UI size" (Settings.ui_scale, one of
## UI_SCALE_CHOICES, 1 = auto) multiplies this.
const UI_SCALE_DESKTOP_ROWS := 1080
const UI_SCALE_MIN_SCALE := 0.85
const UI_SCALE_CHOICES: Array[float] = [0.7, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5]

## The map view (CameraController): zoom limits (1 = the art's own size;
## smaller sees more of the map),
const CAMERA_MIN_ZOOM := 0.22
const CAMERA_MAX_ZOOM := 1.6
## the zoom a game opens at (like the limits, times Layout.world_scale),
const CAMERA_START_ZOOM := 0.75
## the factor of one + / - key press (towards the middle of the screen)
const CAMERA_KEY_ZOOM := 1.12
## and of one mouse-wheel notch (towards the pointer).
const CAMERA_WHEEL_ZOOM := 1.12
## Keyboard panning, in screen px per real second (game speed never changes it).
const CAMERA_KEY_PAN := 900.0
## Trackpad panning: screen px per unit of the pan gesture's delta.
const CAMERA_PAN_GESTURE := 12.0
## How far (world px) the view's bounds lie inside the map's edge on every
## side, so the view never shows much past the map.
const CAMERA_BOUNDS_INSET := 200.0
## Screen px a press must move before it counts as a drag (panning the map,
## dragging a unit off its post) rather than a tap.
const DRAG_THRESHOLD := 12.0
## Where a drag's arrow starts on a post whose unit's figure isn't shown
## (world px from the post's position; Game.preview_drag).
const POST_FIGURE_FALLBACK := Vector2(0, -40)
## Seconds between the HUD's and dialogs' looks at what nothing signals (the
## info panel, the top bar, the dialogs and panels while open, ...), each in its
## own clock (game seconds; the market dialog's real seconds).
const UI_REFRESH := 0.25
## Dragging a building with a finger, it shows this far above it (screen px).
const DRAG_LIFT := 70.0

## Picking on the map (docs/ui-design.md §7): a tap selects the front-most
## thing whose picture (an opaque pixel of its art) or footprint is under it;
## a tap on the selection there selects the next one behind it, and after the
## last one nothing. A building or map object in front of the selection that
## hides at least PICK_SEE_THROUGH_SHARE of its picture is drawn see-through
## (alpha PICK_SEE_THROUGH_ALPHA) and picked after everything else there.
const PICK_SEE_THROUGH_SHARE := 0.15
const PICK_SEE_THROUGH_ALPHA := 0.45
## World pixels between the points sampled to measure that,
const PICK_SEE_THROUGH_STEP := 10.0
## and seconds between measuring it again while the selection stays.
const PICK_SEE_THROUGH_REFRESH := 1.0

# --- hit flashes and the level-up glow ----------------------------------------------------
## Whatever is hit (a unit, an enemy or its mount, a building with its flag)
## takes on this tint and fades back to white.
const HIT_FLASH := Color(1.0, 0.5, 0.45)
## Seconds the fade takes, for units and enemies (Unit.flash) and for buildings.
const HIT_FLASH_TIME := 0.15
const HIT_FLASH_BUILDING_TIME := 0.2
## The hero lights up like this (brighter than white) when she levels up, and
## fades back over this many seconds.
const LEVEL_UP_GLOW := Color(1.6, 1.6, 1.2)
const LEVEL_UP_GLOW_TIME := 0.6

# --- the tactical map (M; docs/ui-design.md §12) ------------------------------------------
const TACTICAL_MAP_MARGIN := 24.0  # px left free round the fitted map
const TACTICAL_MAP_OPEN_PAD := 4.0  # tiles round the explored land it opens on
const TACTICAL_MAP_MIN_ZOOM := 1.0  # times the fitted size
const TACTICAL_MAP_MAX_ZOOM := 8.0
const TACTICAL_MAP_KEY_ZOOM := 1.25  # + / - step
const TACTICAL_MAP_WHEEL_ZOOM := 1.12  # one mouse-wheel notch (towards the pointer)
const TACTICAL_MAP_KEY_PAN := 700.0  # WASD / arrows, px per real second
const TACTICAL_MAP_LONG_PRESS := 0.5  # s: a finger held this long centres the view and keeps the map open
const TACTICAL_MAP_FOG_REFRESH := 0.5  # s between redraws of the fog while open
const TACTICAL_MAP_FOG_DIM := 0.55  # alpha of the dark over explored land that isn't watched
const TACTICAL_MAP_SITE_ALPHA := 0.55  # a building site's colour
## By building kind; "other" for the rest.
const TACTICAL_MAP_COLORS: Dictionary[String, Color] = {
	"hut": Color("c0783a"), "wall": Color("4a3f36"), "gate": Color("e0bc72"), "wall_tower": Color("1a1411"),
	"watchtower": Color("3d342d"), "barracks": Color("7a2a1f"), "farm": Color("d8c060"), "camp": Color("8a6a3a"),
	"lightstone": Color("9fd8ff"), "other": Color("b09a7a"),
}
const TACTICAL_MAP_DEVASTATED := Color("5a1810")
const TACTICAL_MAP_SLOT := Color("f6f2e6")  # a post's slot (tower, bench): filled while its unit sits there, a ring while free or away
const TACTICAL_MAP_RING := Color(0.95, 0.85, 0.5, 0.55)  # range rings
# Ours out in the field:
const TACTICAL_MAP_UNIT := Color("4f8fe0")
const TACTICAL_MAP_VILLAGER := Color("7fd36b")
const TACTICAL_MAP_HERO := Color("e0b340")
const TACTICAL_MAP_DOWNED := Color("8a8a8a")
# Co-op: other villages' units (heroes, posts too) and villagers:
const TACTICAL_MAP_ALLY_UNIT := Color("9a6cf0")
const TACTICAL_MAP_ALLY_VILLAGER := Color("d2b8ff")
const TACTICAL_MAP_ENEMY := Color("e0303a")
const TACTICAL_MAP_FLYER := Color("ff8a7a")
const TACTICAL_MAP_NAMED := Color("f2c230")
const TACTICAL_MAP_WARNING := Color("ff4030")
const TACTICAL_MAP_DOT := 3.0  # px radius of a unit or enemy at the fitted size (grows a little with the zoom)
const TACTICAL_MAP_HP_BAR := Vector2(18, 4)  # px, at the fitted size
## A Cartographer's chart: "?" over a place not found yet, in this colour
## and font size (px at the fitted size).
const TACTICAL_MAP_RUMOUR := Color("f0d890")
const TACTICAL_MAP_RUMOUR_SIZE := 20


# --- the map editor (docs/map-editor-design.md) --------------------------------------------
const EDITOR_UNDO_STEPS := 100  # edits kept for undo
const EDITOR_BRUSH_SIZES: Array[int] = [1, 3, 5, 9]  # brush widths (tiles)
## Isometric view (the game: CAMERA_MIN_ZOOM).
const EDITOR_MIN_ZOOM := 0.05
const EDITOR_MAX_ZOOM := 1.6
const EDITOR_PLAN_TILE_PX := 16.0  # top-down view: pixels per tile at zoom 1
const EDITOR_PLAN_MIN_ZOOM := 0.15
const EDITOR_PLAN_MAX_ZOOM := 6.0
const EDITOR_WEB_LARGE_SIZE := 150  # web build: maps this big or bigger warn when opened
# File text limits:
const EDITOR_NAME_MAX := 60
const EDITOR_AUTHOR_MAX := 60
const EDITOR_DESCRIPTION_MAX := 1000
const EDITOR_MAP_TYPE_MAX := 40
const EDITOR_LIBRARY_DIR := "user://maps"  # your maps
const EDITOR_BUILTIN_DIR := "res://data/maps"  # maps shipped with the game
## What the New dialog starts with: the map's side length (one of MAP_SIZES) and
## its type (data/map_types/), which a blank map gets too.
const EDITOR_NEW_MAP_SIZE := MAP_SIZE
const EDITOR_NEW_MAP_TYPE := "temperate"
## Without a typed-in seed, a new map's is picked from 1 to this.
const EDITOR_NEW_SEED_MAX := 1_000_000
## A new object's fields (EditorTools.add_object) until they are changed: a
## treasure's kind (data/treasures/), tier and reward (MapJson.REWARD_KEYS),
## an unlock site's kind (data/unlock_sites/) and a lair's theme
## (data/lair_themes/; a 2x2 lair has its "_big" art).
const EDITOR_NEW_TREASURE := &"chest"
const EDITOR_NEW_TREASURE_TIER := 1
const EDITOR_NEW_TREASURE_REWARD := {"gold": 50}
const EDITOR_NEW_UNLOCK_SITE := &"stone_circle"
const EDITOR_NEW_LAIR := &"lair_cave"

# --- enemies ------------------------------------------------------------------------
## Every enemy kind is a file in data/enemies/ (EnemyData and its subclasses:
## its numbers, its wave mix and packs, its behaviour's own values). What every
## kind shares is here.
## An enemy's walking speed is its kind's x a factor rolled between these (at
## spawn, and again when its kind or its mount changes), so a group spreads out.
## Two floats, not a Vector2: a Vector2 holds 32-bit floats and would change
## the rolled speeds.
const ENEMY_SPEED_JITTER_MIN := 0.92
const ENEMY_SPEED_JITTER_MAX := 1.08
## A land enemy walks its road shifted sideways by up to this many tiles each
## way (rolled at spawn), so a group doesn't walk in single file.
const ENEMY_PATH_JITTER := 0.18
## Seconds between a melee enemy's looks for a foe in reach (MeleeBehavior);
## it lets go of one farther than SUMMON_ATTACK_RANGE x MELEE_LOSE_X.
const MELEE_SCAN_EVERY := 0.2
const MELEE_LOSE_X := 1.5
## Seconds between a Legion soldier's looks for its leaders (EnemyLegion:
## banner-bearers and commanders about it).
const LEGION_LOOK_EVERY := 0.5
## Mounted enemies, how every rider rides (MountedBehavior, also a captain or
## commander a scenario puts on a horse):
const MOUNTED_APPROACH := 5.0  # tiles from its village's walls at which a rider stops following the road and starts circling the village
const MOUNTED_RING := 3.0  # tiles outside the walls it circles at
## Seconds at the village without a blow; then it rides to the nearest gate,
## gets off (the mount runs away) and breaks in on foot.
const MOUNTED_CIRCLE_TIME := 40.0
const MOUNTED_HUNT_RADIUS := 5.0  # it rides at a target of ours within this many tiles ...
const MOUNTED_CHASE := 8.0  # ... and gives up beyond this many tiles from it
## A Legion rider keeps within this of the nearest Legion soldier on foot (while there is one).
const MOUNTED_ESCORT_RADIUS := 2.5
## Tiles ridden without a fight: its next blow is a charge, doing
## MOUNTED_CHARGE_X times its damage.
const MOUNTED_CHARGE_DISTANCE := 3.0
const MOUNTED_CHARGE_X := 2.0
const MOUNTED_HALT_TIME := 0.5  # seconds a halberdier's blow halts a mount
## Seconds between a rider's choices (hunt, escort, circle), between its
## new ways while it rides somewhere, and between its looks for an open way
## into its village.
const MOUNTED_THINK_EVERY := 0.25
const MOUNTED_REPATH := 0.4
const MOUNTED_BREACH_LOOK_EVERY := 1.0
## Seconds it believes there is no way in after a barrier stood in its way
## (it circles again), and that it leaves a target be that it can't get at
## without riding through a village.
const MOUNTED_CLOSED_TIME := 5.0
const MOUNTED_LEAVE_BE := 5.0
## On its way to the gate it gets off after this many seconds, there or not.
const MOUNTED_GATE_TIMEOUT := 20.0
## Escorting, it waits while within MOUNTED_ESCORT_NEAR x MOUNTED_ESCORT_RADIUS
## of its soldier, else rides to its side: its path jitter x MOUNTED_ESCORT_SPREAD
## away, so riders don't stand on one spot.
const MOUNTED_ESCORT_NEAR := 0.5
const MOUNTED_ESCORT_SPREAD := 5.0

## The water monsters' shared rules (docs/aquatic-design.md).
## Seconds of diving and of coming up (untargetable).
const AQUA_DIVE_TIME := 0.5
const AQUA_SURFACE_TIME := 0.5
## A corpse on deep water sinks (fades) over this many seconds and is gone.
const AQUA_SINK_TIME := 6.0
## The land and shallow tiles within this of a village centre are what water
## monsters threaten (wave eligibility).
const AQUA_THREAT_RADIUS := 12.0
## A water spawn picked by the game keeps this far from the threatened tiles.
const AQUA_SPAWN_SHORE := 8.0
## The chance that a wave's amphibian comes from the map edge like the rest of
## the wave, though its village has water spawns for it (Waves).
const AQUA_AMPHIBIAN_EDGE_CHANCE := 0.5
## Melee reaches a mob on deep water from the tile next to it.
const AQUA_MELEE_REACH := 1.5
## Once only water monsters are left in a wave (the rest of it dead, nothing
## more to come), after this many seconds the log (Important) and a toast say
## so, once per wave: the wave ends only when they are dead, so towers by the
## water are needed.
const AQUA_WARN_AFTER := 15.0
## Once only water-bound ones (leviathan, octopus: habitat WATER) are left
## in a wave, none named or on a post, and none in a fight (hurt within
## AQUA_ENGAGED_TIME, blasting, an arm out) for this many seconds, they go back
## into the deep (no corpse, no gold) and the wave can end.
const AQUA_LEAVE_AFTER := 3.0
## A water monster counts as in a fight this many seconds after it was hurt
## (AquaBehavior.engaged).
const AQUA_ENGAGED_TIME := 1.0
## Barracks also guard their village's farms against rats: within this x their
## range (level 3: 12 tiles), when no other enemy is in their normal range.
## Units out for a farm stay within FARM_DEFENSE_LEASH of it.
const BARRACKS_FARM_RANGE_FACTOR := 2.0
const FARM_DEFENSE_LEASH := 4.0

## What the difficulty multiplies an enemy's strength and loot by (EnemyData's
## scaled_* getters: hp, speed, damage, spell_damage, gold_on_kill, and
## collect for what its corpse brings): DIFFICULTY_SPEED_MULTIPLIERS for its
## speed, DIFFICULTY_MULTIPLIERS for everything else. Timings and ranges are
## not scaled (a bigger cooldown would make "hard" enemies weaker). (Hard's
## enemies are only a little faster: speed and HP together decide how long
## they stay in a tower's range.) A scenario may set its own
## (Scenario.enemy_scale, an EnemyScale).
const DIFFICULTY_MULTIPLIERS: Dictionary[Settings.Difficulty, float] = {Settings.Difficulty.EASY: 0.67, Settings.Difficulty.NORMAL: 1.0, Settings.Difficulty.HARD: 1.5}
const DIFFICULTY_SPEED_MULTIPLIERS: Dictionary[Settings.Difficulty, float] = {Settings.Difficulty.EASY: 0.67, Settings.Difficulty.NORMAL: 1.0, Settings.Difficulty.HARD: 1.2}


## What `difficulty` multiplies enemy field `field` (&"hp", &"speed", ...) by.
static func difficulty_multiplier(difficulty: Settings.Difficulty, field: StringName) -> float:
	return DIFFICULTY_SPEED_MULTIPLIERS[difficulty] if field == &"speed" else DIFFICULTY_MULTIPLIERS[difficulty]


## Which enemies march in wave n: each kind with a wave mix (EnemyData.wave_mix,
## WaveMix) joins from its from_wave with its share; WAVE_FILLER makes up the
## rest.
const WAVE_FILLER := &"goblin"
## The special kinds together never take more than this share of a wave
## (scaled down evenly beyond it), so late waves keep some of everything.
const WAVE_MIX_CAP := 0.85


## Kind -> count for wave n (counts add up to wave_size(n)). The kinds that
## need water only with `water` (a village water monsters can reach), and of
## those only the ones in `only` if it isn't empty.
static func wave_composition(n: int, water := false, only: Array = []) -> Dictionary[StringName, int]:
	var total := wave_size(n)
	var out: Dictionary[StringName, int] = {}
	var used := 0
	var shares: Dictionary[StringName, float] = {}
	var sum := 0.0
	for kind in EnemyData.wave_ids():
		var mix := EnemyData.find(kind).wave_mix
		if n < mix.from_wave:
			continue
		if mix.needs_water and (not water or (not only.is_empty() and not only.has(kind))):
			continue
		shares[kind] = minf(mix.share + mix.growth * (n - mix.from_wave), mix.max_share)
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


## The most of `kind` in wave `n` (per village): WaveMix.max_count_at; -1
## without a cap.
static func wave_max_count(kind: StringName, n: int) -> int:
	var d := EnemyData.find(kind)
	return d.wave_mix.max_count_at(n) if d != null and d.wave_mix != null else -1


## Warning lights (easy/normal only) show where hidden enemies will emerge.
const WARNING_LIGHT_WAVES := 5  # only during the first N waves
const FIRST_WAVE_DELAY := 90.0  # seconds from game start to the first wave
const WAVE_BUFFER := 30.0  # seconds after the previous wave is gone
const WAVE_FIRST_SPAWN_DELAY := 0.5  # seconds from a wave's start to its first enemy
const WAVE_SPAWN_GAP := 1.1
const WAVE_HP_GROWTH := 1.12
const EARLY_CALL_GOLD_PER_SECOND := 0.5
## Enemies in a wave (wave_size): WAVE_SIZE_BASE plus WAVE_SIZE_PER_WAVE for each wave number.
const WAVE_SIZE_BASE := 4
## See WAVE_SIZE_BASE.
const WAVE_SIZE_PER_WAVE := 2
## Map-edge spawn points a wave comes from (wave_spawn_points): WAVE_SPAWN_POINTS_BASE,
## one more every WAVE_SPAWN_POINTS_EVERY waves, at most WAVE_SPAWN_POINTS_MAX.
const WAVE_SPAWN_POINTS_BASE := 1
## See WAVE_SPAWN_POINTS_BASE.
const WAVE_SPAWN_POINTS_EVERY := 2
## See WAVE_SPAWN_POINTS_BASE.
const WAVE_SPAWN_POINTS_MAX := 4


## What a game starts with (START_GOLD, START_FOOD, START_MATERIALS).
static func start_resources() -> Cost:
	return Cost.make(START_GOLD, START_FOOD, START_MATERIALS)


## What the tutorial's village starts with (TUTORIAL_GOLD, ...).
static func tutorial_resources() -> Cost:
	return Cost.make(TUTORIAL_GOLD, TUTORIAL_FOOD, TUTORIAL_MATERIALS)


## What a title backdrop scene's village starts with (TITLE_BACKDROP_GOLD, ...).
static func title_backdrop_resources() -> Cost:
	return Cost.make(TITLE_BACKDROP_GOLD, TITLE_BACKDROP_FOOD, TITLE_BACKDROP_MATERIALS)


## How many enemies wave n brings to one village (WAVE_SIZE_BASE, ...).
static func wave_size(n: int) -> int:
	return WAVE_SIZE_BASE + n * WAVE_SIZE_PER_WAVE


## From how many map-edge spawn points wave n comes (WAVE_SPAWN_POINTS_BASE, ...).
static func wave_spawn_points(n: int) -> int:
	# Whole steps only: the division rounds down on purpose.
	@warning_ignore("integer_division")
	var steps := n / WAVE_SPAWN_POINTS_EVERY
	return mini(WAVE_SPAWN_POINTS_BASE + steps, WAVE_SPAWN_POINTS_MAX)


## An advancement's icon (art name; tools/art/icons.py, ADV_ICONS, draws one for each).
static func advancement_icon(id: StringName) -> String:
	return "adv_" + String(id)


## An advancement category's emblem (art name; tools/art/icons.py, ADV_CATEGORY_EMBLEMS).
static func advancement_category_icon(category: AdvancementData.Category) -> String:
	return "adv_cat_" + AdvancementData.category_id(category)
