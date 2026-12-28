# Data refactor plan

A plan, not a design doc: how the game's balance tables move out of
`scripts/core/config.gd` into typed Godot Resources, and the refactors that
follow (string kind checks become types, `enemy.gd` is split, duck typing goes).
Each phase is done when every bot passes and lint is clean. When the plan is
finished, this file is deleted and what it leaves behind (the rules, the layout)
is described where it belongs (CLAUDE.md, `.claude/rules/`, the design docs).

## Why

`config.gd` holds the balance as nested string-keyed dictionaries, read through
thousands of `["key"]` and `.get("key", default)` lookups, often with a cast
(`float(Config.FLEE["clear_radius"])`). A typo in a key is a runtime error or a
silent `null`, there is no autocomplete, the same optional key is defaulted at
every call site (and not always to the same value), and finding "the goblin's
HP" means searching a file of over 3,000 lines.

Goal: **correctness, autocomplete and type safety**, in a layout a senior Godot
developer recognises without explanation. Speed is not a goal.

## Decisions

These are settled; the steps below follow them.

### Where the data lives

- **Tables of kinds become Resources.** One typed class per table,
  `class_name EnemyData extends Resource` with `@export` fields, and one `.tres`
  file per kind: the goblin's HP is in `data/enemies/goblin.tres`. The kind's id
  is its file name (`goblin.tres` is `&"goblin"`); ids in saves, on the network,
  in scenarios and in wave lists stay the same strings, so save and net formats
  don't change because of this.
- **Values in `data/`, code in `scripts/`.** The class lives next to the code that
  uses it (`scripts/units/enemy_data.gd`); its values live in `data/<table>/`,
  beside the existing `data/maps/`. This keeps the project's split by type and
  gives one rule as simple as the old one: every table's numbers are in `data/`,
  every single tunable value is still in `config.gd`. The Godot docs' own advice
  is to group by feature (a thing's files together); moving to feature folders is
  a separate, much larger move (all of `scripts/`), maybe later (phase 6). Each
  `XxxData` class's header comment names its folder and says this in one line.
- **Single tunable values stay in `config.gd`** (`FARM_RATE`, `WAVE_HP_GROWTH`, ...).
  They are already typed consts; a typo in one is a compile error.
- **Settings bags are flattened.** A dict that is one group of named values for a
  system, not a table of kinds (`FLEE`, `POISON`, `LOADING`, `SIEGE`, ...), becomes
  prefixed consts in `config.gd` (`FLEE_CLEAR_RADIUS`). A class with one instance
  would only be ceremony. A `[from, to]` pair becomes a `Vector2`
  (`LURK_STRETCH`). `variant.py` refuses an old bag path with the new name
  through its `FLATTENED` map (built in step 6; later bags are added there).
- **A thing that exists once but is a game thing** (the hero, the marketplace,
  the town hall) gets its data class and one `.tres` like any kind
  (`data/hero/hero.tres`; the marketplace and town hall as `BuildingData`
  subclasses in `data/buildings/`), so its numbers are found where the others are.
- **Side maps fold into their owner.** A dict keyed by the ids of one table
  (`TOWER_RANGE` by building, `LOCKED` and `TARGETING_BETTER` by military unit,
  `AQUA_FIRST` and `WAVE_MIX` and `PACKS` by enemy, `PIECE_MATERIAL_BY_MAP_TYPE`
  by map type, `BRIDGE_STYLES` by zone) becomes a field of that table's data
  class, in the owner's step. A settings bag used by exactly one kind (`GHOST`,
  `VULTURES`, `WRATHWOOD`) folds into that kind's data the same way. A map whose
  keys don't all belong to one table (`ROAD_COSTS`, `LAIRS`, `TREE_CHOP_TIME`)
  stays in `config.gd` as a typed dictionary const.
- **Level arrays** (`TOWER_LEVELS`, `BARRACKS_LEVELS`, `STALL_LEVELS`, the
  `"levels"` inside `MARKET`, `TOWN_HALL`, `PIECE_LEVELS`) become one `.tres` per
  table holding a typed array (`Array[TowerLevelData]`); there's no id to name
  files by.
- **The balancing bot's tables** (`BALANCE_BOT`, `BALANCE_ECONOMY`,
  `BALANCE_HERO`, `BALANCE_PROFILES`) tune a tool, not the game, and their
  `"like"` inheritance has no clean Resource form (a Resource has no "unset, take
  the parent's"). They move to `tools/balance/` and stay dicts.
- **Small maps over a fixed list** (by difficulty, by item slot, by advancement
  category or tier: `TRAIN_XP_DIFFICULTY`, `DIFFICULTY_MULTIPLIERS`,
  `ITEM_SLOT_NAMES`, `ADVANCEMENT_TIERS`, ...) stay in `config.gd` with typed
  dictionary types; where the list has become an enum, the enum is the key.

### The data classes

- **Inheritance for kind-specific fields.** A base class holds what every kind
  has; a kind with fields of its own gets a subclass (`GhoulData extends
  EnemyData` for `wake_range`, `rise_hp`, ...; `SlimeData`, `MountedData`, ...).
  The inspector's "New ..." offers the subclasses. If a kind ever needs two
  subclasses' fields at once, that part moves to a sub-resource then.
- **Defaults are in the field declarations**, so every `.get(k, default)` goes
  away and callers read `data.habitat`. A default is only ever a neutral value
  (0, 1.0, false, "land", none): a real balance number always appears in a
  `.tres` (or a `config.gd` const), so tuning never means editing a class. Values
  shared by every kind of a table (`SUMMON`'s for all summons) are not class
  defaults; they are flattened consts. Where two call sites used different
  defaults for the same key, the step reports it as a bug and asks.
- **Maps keyed by another list become typed resources.** Resistances become a
  `Resistances` resource with one field per damage category (default 1.0; a
  `.tres` only stores the ones that differ, so a new category touches no data
  file), with `factor(category)` matching over the categories; a bot check makes
  sure the match covers every field. Costs become a `Cost` resource (`gold`,
  `food`, `materials`). For this, **damage categories and resources become
  enums** instead of strings.
  Built in step 3: `Damage.Category` (`scripts/core/damage.gd`), `Damage.id(c)`
  (the id: data file name, `Resistances` field, key of the old string tables)
  and `Resistances.factor(c)`; `library_bot` checks the match. Tables still
  naming a category as a string convert it through `Damage.legacy(s)`, the one
  bridge that step 24 deletes.
  Built in step 4: `Economy.Res`, `Economy.id(r)` (the economy's string id,
  `"gold"`, which saves, commands and the statistics keep using),
  `Economy.res_of(id)`, and `Cost` (`scripts/core/cost.gd`; `Cost.make(gold,
  food, materials)`, `amount(r)`; `market_bot` checks the match). Tables still
  holding a cost dict converted it through a `Cost.from_dict(d)` bridge, which
  step 24 deleted; no table converts through it now. `Cost.from_dict` exists
  only as the inverse of `to_dict`, for amounts kept by resource id
  (`Building.repair_paid` in a save, a cargo). The economy takes only `Cost`s
  (`can_afford_cost`, `spend_cost`, `refund_cost`).
- **Difficulty scaling is explicit.** `DIFFICULTY_SCALED`'s list of field names
  becomes typed getters on the data (`scaled_hp()`, ...), and a scenario's
  `enemy_scale` dict becomes `var enemy_scale: EnemyScale = null` (`hp`,
  `damage`, `spell_damage`, each 1.0 by default): null means "use the
  difficulty". GDScript has no optional float; a null object is the typed way.
- **One registry per table** maps an id to its data and lists every kind. It
  finds its kinds by listing `data/<table>/` with `ResourceLoader.list_directory`
  (which handles the `.remap` names exported builds use), so adding a kind is
  adding a file. Where order matters (the library, the family order), the data
  has an `order` field. Without the registry every call site would build a path
  and `load()` it, and every list of all kinds would scan the folder itself.
  Built in the pilot: `DataTable` (`scripts/core/data_table.gd`) lists and
  loads one folder; `DataTable.of(dir)` keeps one per folder, and each data
  class gives typed static access to its own (`RelicData.find(id)`,
  `exists(id)`, `ids()`, `table()`; GDScript has no generics, so these typed
  wrappers stay per class, each keeping its table in a static so a lookup
  doesn't hash the folder's path). A real game reads every table as it starts,
  behind the loading bar (`DataTable.every()`), so no table is read mid-game;
  the title backdrop has no bar and reads its tables when first asked, and the
  title's own table (`TitleSceneData`) is left out, since core names no UI
  class. A file
  that doesn't load is left out with an error rather than an assert, since
  release builds strip asserts. `ids()` hands out the table's own read-only
  list, not a copy.
- **Data is never written at runtime.** Loaded Resources are shared and cached:
  `data.hp *= scale` would change every goblin. Per-unit values live on the unit.
  The rule goes into `.claude/rules/gdscript-gotchas.md`, and `sim_bot` checks
  after a game that every data resource is unchanged.

### Scenarios

Scenarios keep their own numbers in their own file (`scenario_<n>.gd`). No
scenario overwrites a table entry today (the tables are consts). What touches
the tables, and how it changes:

- `enemy_scale` in all eleven scenarios (applied through
  `Settings.enemy_multiplier`): becomes the typed `EnemyScale` above.
- The scenario's own settings (`pieces_hp`, `piece_levels`, `army_upkeep`,
  `resources`, `hero_level`, waves): stay as they are; `resources` becomes a `Cost`.
- Ids pointing into tables (`campaign_items`, `units`, `build`, wave kinds,
  `rotate_kinds`, `sites`, `unlocked`): stay strings; `scenario_bot` checks that
  every id names an existing kind.
- Read-only lookups (`scenario_3`, `scenario_9`, `scenario_runner`): switch to
  the typed data in the step of their table.

### Tools that read config.gd as text

They change in the step of the table they read:

- `tools/balance/variant.py` (`--set` paths): migrated tables take a new path,
  the data file plus the property, `enemies/goblin.hp`; an old path to a
  migrated table fails with a message naming the new one. Flattened bags take
  the new const name.
- The art generator: `tools/art/icons.py` (`ADVANCEMENTS`, `RELICS`, both now read from `data/`),
  `tools/art/hero_look.py` (`HERO_LOOK`, now `data/hero/hero.tres`), `tools/art/unit_cards.py`
  (`MILITARY`), `tools/art/units.py` (`VILLAGE_COLORS`, which stays in
  `config.gd`). After a step that changes what they read, `gen_art.py` must give
  the same art as before (compare the output).

### Saves

Old saves may stop loading at any point during the refactor; no migration.
After the whole plan, `SaveGame.FORMAT` is bumped once **if** the save layout
actually changed (phase 3 is the likely cause), and not otherwise. Phase 1
already changed it once (step 20: the hero's `"eq"` is keyed by the
`ItemData.Slot` value, no longer the slot's name; an older save loads with the
hero's equipment dropped), so the bump is due.

## Phase 1: tables become Resources

Status: **done** (steps 1 to 24 are committed; the bridges `Damage.legacy` and
`Cost.from_dict` are gone; `Cost.from_dict` is back only as `to_dict`'s
inverse, not as a bridge for tables, see step 4).

### Every step

One table (or one batch of settings bags, see below) per step:

1. Write the data class(es) and the registry; import once (`--import`) for the
   new `class_name`s.
2. Write a one-off converter (headless script) that reads the `Config` dict and
   writes the `.tres` files with `ResourceSaver.save`. Nothing is typed by hand.
3. Write a one-off check that loads every new resource and compares every field
   with the old dict; it must pass before anything else changes.
4. Switch every reader (scripts, tools, tests, scenarios) to the typed data;
   fold in the side maps and bags this table owns.
5. Delete the old dict, the converter and the check. The old and new forms never
   both stay in the tree.
6. Update what names the old dict: docs (`Config.ENEMIES.goblin` becomes
   `data/enemies/goblin.tres`), rules, skills, `variant.py`, the art tools,
   `docs/GLOSSARY.md` if a term changes.
7. Run every bot (one at a time) and lint. If anything fails, fix it in the
   same step.
8. When the check, every bot and lint passed: say so, and commit the step with
   exactly `git commit -m "Data refactor: table <name>"` (for example
   `git commit -m "Data refactor: table enemies"`), one line, no co-author
   line. Then go on to the next step without asking. This is the user's
   exception to "never commit", for this plan only.

### Order

After the pilot and three foundation steps (2 to 4, which later steps build on),
smallest first (reads, side maps included), so the pattern settles on small
tables before the big ones; a step never comes before one it builds on. Settings
bags are flattened in batches by area (one commit each, named after the batch),
since they're mechanical and running every bot per bag would cost too much. The
read counts were measured when the plan was written and only explain the order.

| # | Step (commit name) | What moves | Reads |
|---|---|---|---|
| 1 | `relics` (pilot) | `RELICS` to `data/relics/`; the registry, the `sim_bot` unchanged-data check, `variant.py` paths, the art tool's reader, an export check that `data/` ends up in a build | 35 |
| 2 | `balance-bot` | `BALANCE_*` move to `tools/balance/` (still dicts) | 35 |
| 3 | `damage-categories` | damage category enum, `Resistances`, `DAMAGE_INFO` and `DEFENSE_CLASSES` to data; old string-category tables convert through one function, deleted in the last step | 15 |
| 4 | `resources` | resource enum (`Economy.Res`), `Cost`; `START_RESOURCES` flattened (`START_GOLD`, ...; `Config.start_resources()` makes the `Cost`), `LAIR_LOOT` and `EMERGENCY_TRADE` (small maps over the resources) stay in `config.gd` as typed dictionaries keyed by `Economy.Res` | 28 |
| 5 | `enemy-families` | `ENEMY_FAMILIES` | 2 |
| 6 | `bags-world` | flatten `ZONE_FAIR_WOODS`, `LOADING`, `LURK`, `AQUA`, `EXPLORE`, `FLEE`, `POISON`, `FALLEN`, `SPIKES_FX`, `ARMOURY`, `MILITARY_UPKEEP`, `SIEGE`, `BUILD_QUEUE` (its bucket list becomes `BuildBucket`s in `data/build_queue/build_queue.tres`); `MAP_STAGE_WEIGHTS` is a map over the generator's stages, so it stays a typed dictionary | |
| 7 | `bags-ui` | flatten `UI_SCALE`, `PICK`, `TACTICAL_MAP`, `EDITOR`, `SCREENSHOT`, `SAVE`, `GAME_LOG`, `STATS`, `TUTORIAL`, `TITLE_BACKDROP` (its scenes become `TitleSceneData` in `data/title_scenes/`, with `TitlePost`, `TitlePostUnit`, `TitleEnemyGroup` and `TitleCameraSpot` sub-resources; the keys a scene could override (map, speed, hero, village) are each scene's own; the start stock of both is a `Cost` from `Config.tutorial_resources()` / `title_backdrop_resources()`) | |
| 8 | `lair-themes` | `LAIR_THEMES` | 8 |
| 9 | `map-types` | `MAP_TYPES` + `PIECE_MATERIAL_BY_MAP_TYPE` | 11 |
| 10 | `treasures` | `TREASURES` | 15 |
| 11 | `attacks` | `ATTACKS` | 19 |
| 12 | `piece-materials` | `PIECE_MATERIALS` | 19 |
| 13 | `zones` | `ZONES` + `BRIDGE_STYLES`, `ZONE_ORDER` (the `order` field; tree and decoration mixes are ordered `ZoneArt` lists) | 30 |
| 14 | `unlock-sites` | `UNLOCK_SITES` | 34 |
| 15 | `civilians` | `CIVILIANS` + `CIVILIAN_ORDER` (the `order` field), `Config.worker_role` (`CivilianData.worker_role`); `LOCKED` names the miner too but stays for step 19 | 39 |
| 16 | `summons` | `SUMMONS`; `SUMMON` flattened | 61 |
| 17 | `hero` | `HERO` + `HERO_LEVELS`, `HERO_MAX_LEVEL`, `HERO_XP_PER_ACTION`, `HERO_LOOK` to `data/hero/hero.tres` (`HeroData`, look a `HeroLookData` sub-resource; level ranges are `Vector2`s, XP actions the enum `HeroData.XpAction`) | ~90 |
| 18 | `advancements` | `ADVANCEMENTS` (`AdvancementData`: categories the enum `AdvancementData.Category`, `ADVANCEMENT_CATEGORIES` and `ADVANCEMENT_TIERS` typed lookups; effects are typed fields, shares summed by field name through `Village.adv_bonus` as relics through `relic_bonus`, the rest through `Village.adv_with`) | 101 |
| 19 | `military` | `MILITARY` + `LOCKED`, `TARGETING_BETTER` | ~110 |
| 20 | `items` | `ITEMS` + `ITEM_DEFAULTS`, `ITEM_SOURCES` | ~120 |
| 21 | `buildings` | `BUILDINGS` + `TOWER_RANGE`, `BUILDING_HP`, `PIECE_PRICES`, `PIECE_LEVELS`, `WAREHOUSE`, `TOWN_HALL`, `STALL_LEVELS`, `TOWER_LEVELS`, `BARRACKS_LEVELS` | ~190 |
| 22 | `market` | `MARKET` as `MarketData` (a `BuildingData` subclass; its goods `MarketGood`s, its levels `MarketLevelData` in `data/building_levels/market.tres`); the market dialog's `price_steps` and `dialog_items` flattened (`MARKET_PRICE_STEPS`, `MARKET_DIALOG_ITEMS`); the buildings' upgrade, rebuild and restore prices become `Cost`s (needs step 21) | 91 |
| 23 | `enemies` | `ENEMIES` + `WAVE_MIX` (`EnemyData.wave_mix`), `PACKS` (`.packs`), `AQUA_FIRST`, `GHOST`, `VULTURES`, `WRATHWOOD` (the behaviour subclasses), `SLIME_COLORS`; `MOUNTED` flattened into `MOUNTED_*` (captains and commanders ride too, so it is no one subclass's), its `mounts` the horse's `ridden_hp`/`ridden_speed`; `DIFFICULTY_SCALED` becomes typed getters, `Scenario.enemy_scale` an `EnemyScale` | ~270 |
| 24 | `typed-lookups` | every dict left in `config.gd` gets a typed dictionary type, with enum keys where they exist (`TRAIN_XP_DIFFICULTY` and `DIFFICULTY_MULTIPLIERS` by `Settings.Difficulty`; the latter's per-field override split into `DIFFICULTY_SPEED_MULTIPLIERS`); `ZONE_FAIR_MIN`, a settings bag, flattened; delete the string-category bridge from step 3 and `Cost.from_dict` from step 4 (it is back only as `to_dict`'s inverse for amounts kept by resource id, not for tables) | |

A step may find that a dict belongs elsewhere than this table says (a side map
with a second owner, a bag that is really a table); it follows the rules above
and fixes this table in the same commit.

### Done when

No `const X := {` table is left in `config.gd` beyond the small typed lookups;
no `Config.X["key"]` read into a former table is left (a typed lookup may still
be read by a fixed key, such as `ROAD_COSTS["road"]`); CLAUDE.md says "tables in `data/<table>/`,
single values in `config.gd`" (the "one config.gd" rule is gone); the design
docs point at data files; every bot passes and lint is clean.

## Phase 2: kind checks become types

Status: **done** (steps 0 to 13 and 1b are committed).

About 100 checks compare a kind with a quoted id (`b.kind == "gate"`,
`kind in ["wall", "gate"]`, `Siege.BARRIERS.has(b.kind)`). Each one is a
question about a kind that the code answers by its name, so a new kind has to
be added to every such place by hand, and a typo there is silently false. After
this phase, a game object's type and its data answer these questions; a quoted
id is only left where story or tool code really means that one kind.

### Rules for every check

Apply the first that fits:

1. **The data already has the answer**: read it (`display_name`, `art`, `size`,
   `piece`, ...). `"Wall Tower" if kind == "wall_tower" else "Watchtower"` is
   `building_data().display_name`.
2. **It is a property of the kind**: add a data field named for the property,
   never for the kind (`BuildingData.barrier`, `buyable`; not `is_wall_tower`).
   Its default is the neutral value (phase 1's rule); the kinds that differ say
   so in their `.tres`.
3. **Behaviour differs**: a subclass, checked with `is` (`is Gate`), or a
   component, checked by its typed field (`b.barrier != null`).
4. **Story or tool code means one particular id** (a scenario's own enemy, a
   bot looking for the town hall): a `StringName` const. An id checked from
   several files is a const on its data class (`EnemyData.RAT := &"rat"`); an
   id only one scenario uses is a const in that scenario's file.
5. **None of these fits**: stop and ask the user.

Also:

- **`is X` means exactly X and its specialisations.** Where a subclass is not
  an X in game terms, the hierarchy is fixed (see `Larder`, `Watchtower` below),
  never patched with a kind check. `b is Farm and b.kind == "farm"` is not
  allowed: an `is` check and a kind compare together mean the hierarchy is
  wrong.
- **Ids are `StringName`s, not an enum.** Kinds are an open list owned by data
  (phase 1: adding a kind is adding a file); an enum would make every new kind
  a code change too and need a string conversion at every edge (saves, net,
  map JSON, scenarios, `variant.py`). Closed lists owned by code (damage
  categories, resources, item slots) are enums already.
- **Empty checks stay.** `kind == &""` ("no kind") is not a kind check.

### Scope

In scope:

- checks on game objects: `.kind ==`, `!=`, `in [...]` on buildings, enemies,
  military units, corpses;
- const kind lists, which name a property nobody has named yet:
  `Siege.BARRIERS` and `Pathing.FREE_WALK_KINDS` (both "the defence ring"),
  `MapPlan.PIECE_COLORS` (a `BuildingData` field);
- map pieces (the village layout's dicts, `{"kind": "gate", ...}`) where the
  check asks a question about the building: `MapData.piece_size` becomes
  `BuildingData.find(kind).size`, `iso_view.gd`'s `in ["wall", "gate"]` a data
  field;
- tools: `tools/ui_shots.gd`, the balancing bot (`tools/balance/`),
  `tools/map_shot.gd`;
- the kind-to-class maps `Construction.KIND_SCRIPTS` and `World.PIECE_SCRIPTS`,
  which also answer hidden questions (`KIND_SCRIPTS.has(kind)` is "can it be
  bought" in `commands.gd` and "can it be torn down" in `building.gd`;
  `PIECE_SCRIPTS.has` is "the map places it" in saves, the replicator and
  `ui_shots`).

Out of scope:

- parsing a format: `map_json.gd`'s `match str(o["kind"])` and the like;
- enum compares (`TreasureLoot.Kind`, `UnitFx.Kind`, `burst.gd`);
- two variables compared (`army.gd`'s `kind == unit.kind`, the replicator,
  `enemy.gd`'s `p_kind != kind`);
- `MilitaryUnit.BEHAVIORS` (see "Wanted later"; the enemies' went into the data).

### Design

- **`Gate extends StaticPiece`** (`scripts/buildings/gate.gd`): the gate keeps
  watch (`sight_radius`), has its own info text, and is what `enemy.gd` waits
  at (`is Gate`). There is no `Wall` class: the wall is the plain
  `StaticPiece`, and a class with nothing in it would be ceremony. Solidity
  (`is_solid`, `is_solid_when_complete`) becomes a data field (`solid` in
  `wall.tres`); the display name is the data's.
- **`BarrierPart`, the barrier component** (glossary: *Barrier*, a gate, wall
  or wall tower). GDScript has no interfaces and the three don't share a base
  class (the wall tower is a `Tower`), so "every piece of the defence ring" is
  a component: `BuildingData.barrier := false`, true in `wall.tres`,
  `gate.tres` and `wall_tower.tres`; a building whose data says so gets a
  `BarrierPart` child node when it is set up, held in the typed field
  `Building.barrier: BarrierPart` (null for every other building). It takes
  over what is the ring's: murder holes (`Building._spikes`), the "under
  attack" toast (`siege.gd`), and the siege and pathing questions
  (`Siege.BARRIERS` and `Pathing.FREE_WALK_KINDS` go). **Balance change:**
  murder holes now work on wall towers too (they were walls and gates only);
  say so in `docs/advancements-design.md` and `docs/siege-design.md`.
- **`Watchtower extends Tower`** (`scripts/buildings/watchtower.gd`): what the
  `towers()` helpers (`scenario_runner.gd`, `tutorial.gd`) and the balancing
  bot mean by "a tower, not a wall tower or the town hall". The wall tower is
  the plain `Tower` with a `BarrierPart`; `TownHall` stays a `Tower` (it holds
  a unit and shoots). Every tower's art and name come from its data
  (`art` with its `_<level>`, `_front` and `_ruin` forms, `display_name`).
- **`Larder`** (`scripts/buildings/larder.gd`, `extends Workplace`): a building
  with a stock rats eat. `Farm`, `Stall` and `Market` extend it; today `Stall`
  and `Market` extend `Farm` only for that stock (`stored`, `rats`, `barren`,
  `take_food`, ...), which is why `is Farm` needs a kind check. After the move
  `is Farm` means a farm, and the rats, the barracks and the replicator ask
  `is Larder`. Its class comment explains the word: a larder is a food store
  (the stall's stock is goods, but it is the same idea to the rats). What
  stays with the farm (growing, the field, the shed, the farmer) stays in
  `Farm`. `balance_recorder.gd`'s `is Farm and not (b is Stall)` becomes
  `is Farm`.
- **`BenchPost`** (`scripts/buildings/bench_post.gd`, `extends MilitaryPost`):
  a post whose units sit on benches, turn out when enemies come in range
  (sortie) and revive on their bench. `Barracks` and `HallBench` extend it;
  today `HallBench` (the town hall's bench) extends `Barracks`, so the
  barracks helpers (`tutorial.gd`, `scenario_2.gd`) need
  `and not b is HallBench`. What every bench post shares (benches and their
  sitters, turn-out range, `act_center`, reviving at the post) moves to
  `BenchPost`; the 2x2 yard, its art and the barracks level table stay in
  `Barracks`. `Grove` stays under `Barracks` (its data calls it the druids'
  own barracks, and it uses the barracks levels). Every `is Barracks` is
  reviewed: the army, combat, sortie, tactical map and spider mother checks
  mean any bench post and become `is BenchPost`; the barracks helpers, the
  balancing bot's barracks wants and the tests keep `is Barracks`, and the
  `not b is HallBench` exclusions go. Glossary: *Bench post*.
- **`BuildingData.script_class: Script`** replaces `Construction.KIND_SCRIPTS`
  and `World.PIECE_SCRIPTS`: each `.tres` names the script its building is made
  of (`gate.tres` names `gate.gd`), so adding a building is adding a file. The
  hidden questions become fields: `buyable` (was `KIND_SCRIPTS.has`; false for
  the hut and the village pieces), `can_tear_down` (was
  `building.gd`'s `KIND_SCRIPTS.has`); "placed by the map" is
  `not buyable` (the hut is neither buyable nor a village piece: `piece` stays
  what the glossary says). **Not the usual Godot style:** a Godot project
  normally gives each kind a scene whose root carries the script. The comment
  on `script_class` (and in `building_data.gd`'s header) says so, and that one
  `.tscn` per kind is the wanted form, for a later refactor (phase 6); here the
  buildings build their sprites in code, so scenes would be a much bigger move.
  A wrong path shows only at load: `build_bot` (or the step's check) loads
  every building's `script_class` and checks it extends `Building`.

### Wanted later (not in this phase)

- **`MilitaryUnit.BEHAVIORS` moves into the data**, as `script_class` does for
  buildings: a military unit's behaviour (`MilitaryUnit.BEHAVIORS`, by
  `role()`) becomes a field of `MilitaryData`. Enemies are done: `EnemyData.behavior`
  is a `Script` and `EnemyData.make_behavior()` makes it.
- **One `.tscn` per kind** (buildings, enemies, military units), the data
  naming its scene instead of a script: phase 6, with the feature folders.

### Every step

As phase 1's "Every step", without the converter and the comparison check (no
data is moved):

1. Read this phase's rules, the step's row below, and the rules files for the
   area (`.claude/rules/`). Find the step's checks with
   `grep -rnE 'kind (==|!=|in) ' scripts ui tools` and the area's const kind
   lists; the row's file list is a start, not the whole.
2. Make the change. A new `class_name`: import once (`--import`).
3. Update what describes it, in the same step: the design doc of the area,
   `.claude/rules/`, `docs/GLOSSARY.md`, CLAUDE.md if a global fact changed,
   and this plan's table if the step found something belongs elsewhere.
4. Run every bot (one at a time) and lint; fix anything that fails in the
   same step.
5. When every bot and lint passed: say so, and commit the step with exactly
   the commit message in the table (one line, no co-author line). This is the
   user's exception to "never commit", for this plan only.

**Subagents:** one subagent per step, strictly one after another, never in
parallel (the steps touch the same files and the bots must run one at a
time). Each starts by reading this plan's Decisions, this phase, and its own
row. A check that fits none of the rules, or a step that turns out bigger than
its row, is a reason to stop and ask, not to guess.

Saves: the kinds' ids stay what they are (except step 0), and a building is
restored through its data's `script_class`, so this phase adds no reason to bump
`SaveGame.FORMAT` (see Saves above). Old saves holding `"tower"` stop loading
after step 0, which the plan allows.

### Order

| # | Step | Commit message | What |
|---|---|---|---|
| 0 | rename | `Data refactor: rename tower to watchtower` | The watchtower's id `"tower"` becomes `"watchtower"` (`data/buildings/tower.tres` becomes `watchtower.tres`), and nothing else changes in this commit, for a clean history. About 240 places in about 80 files: scripts, tools, tests, docs, rules, scenarios, `variant.py` paths (`buildings/watchtower.hp`), map files. The three hand-edited scenario maps (`homecoming`, `drowned_abbey`, `wardline`) are edited only by the edit-handmade-map skill's checklist, never regenerated. Only the id: `data/building_levels/tower.tres` (the level table both towers share), the `upgrade_tower` command, the `Tower` class and the `TowerData` class keep their names; so does art already called `watchtower`. Rebake the title maps if a baked map holds the id. |
| 1 | string-names | `Data refactor: string-names` | `kind` becomes a `StringName` on `Building`, `Enemy`, `MilitaryUnit` and `Corpse` (and `Game.build_kind`), matching the registries' ids; the `StringName(kind)` conversions go. Check the edges: saves and the network still write plain strings; `Array[String]` fields holding kinds (`LairThemeData.kinds`, `MonsterLair.kinds_any`, ...) become `Array[StringName]`; Dictionary keys holding kinds are looked up with the same type they were stored with. |
| 1b | string-names-rest | `Data refactor: string-names rest` | Done after step 3 (added after step 1 was committed). The ids step 1 left as `String` become `StringName` too: id fields of the data classes (`MilitaryData.branch_of` and `posts`, `EnemyData.mount` and `rider`, and any other `String` or `Array[String]` field holding a kind or a post kind, with their `.tres` files and the conversions around them); the ids of the other tables (map types, piece materials, unlock sites, treasures, ...) where code holds them; the keys that mix units and roles (`Game.locked_kinds`, `kind_name`, the unlocks); `Config.STATS_KILL_KINDS` and the wave mix's keys (`wave_composition`); the UI places that still pass ids as plain strings to commands (`army_page`, the debug list). The edges stay as step 1 left them: saves, snapshots, command arguments and map JSON hold plain strings, converted where they are read (`map_json.gd`'s parsing included); a list of ids goes out through `DataTable.plain`. Left `String` on purpose: the map's stored form (`MapData`: its type, its pieces' and objects' dicts), the map type in `Settings`, the lobby, `Game` and the generator (it may be "random", and it is the map's), market sale and order records, and names that are no table's ids (commands, fx kinds, art names, a mode, objective ids). |
| 2 | building-scripts | `Data refactor: building-scripts` | `BuildingData.script_class`, `buyable`, `can_tear_down` (see Design); `KIND_SCRIPTS` and `PIECE_SCRIPTS` go, with their users: `construction.gd`, `world.gd`, `commands.gd`, `building.gd`, `save_game.gd`, `replicator.gd`, `ui_shots.gd`. The comments on the script-in-`.tres` style and the later one-`.tscn`-per-kind refactor. A check that every `script_class` loads and extends `Building`. |
| 3 | barrier | `Data refactor: barrier kinds` | `Gate`, `BarrierPart`, `BuildingData.barrier` and `solid`: `static_piece.gd`, `building.gd` (`_spikes`), `siege.gd`, `pathing.gd`, `construction.gd` (`Siege.BARRIERS`), `enemy.gd` (waiting at a gate, raid targets), `mounted_behavior.gd`. Murder holes on wall towers (balance change, docs). Glossary: *Barrier*, already added. Done: `solid` is read by `Building.is_solid` for every kind (walls, both towers, the light stone), so the solidity overrides of `Tower`, `TownHall` and `LightStone` and `Construction.SOLID_KINDS` went too. |
| 4 | tower | `Data refactor: tower kinds` | `Watchtower`: `tower.gd`, the `towers()` helpers in `scenario_runner.gd` and `tutorial.gd`, `title_backdrop.gd`, `map_shot.gd`, the balancing bot's tower checks (`balance_military.gd`). Done: every `is Tower` reviewed (only `scenario_2.gd`'s restored ruin meant a watchtower); a tower's front in `map_shot.gd` and `iso_view.gd` is `BuildingData.find(kind) is TowerData`; the title backdrop's and `scenario_runner.gd`'s prebuilt wall towers are any village piece (`BuildingData.piece`), taken instead of built; the bot's post sort asks `barrier`. Left for step 11: `balance_military.gd`'s compares of the kind it is about to build (`"watchtower"`, `"barracks"`). |
| 5 | larder | `Data refactor: larder kinds` | `Larder` under `Farm`, `Stall`, `Market`; every `is Farm` reviewed (rats: `rat_behavior.gd`, `barracks.gd`, `scenario_2.gd`; saves and the replicator; `population.gd`), the `farms()` helpers (`scenario_runner.gd`, `tutorial.gd`), `warnings.gd`, `balance_recorder.gd`. Glossary: *Larder*, already added. Done: `Larder` holds the stock, the rats and the panel's `info` (each kind its `_work_info`); the stall and market lose their `rate()` and the farmer alias (the stall's merchant is its `worker`). Larders: the rats (`rat_behavior.gd`, its `farm` names kept: "farm" is any larder there), the barracks' and soldiers' sorties (`barracks.gd`, `army.gd`, `soldier.gd`), the hero's rat hunt, `construction.gd`'s rat clearing, saves, the replicator, `scenario_2.gd`'s rat card. Farms: `population.gd`, the `farms()` helpers, `warnings.gd`, `balance_recorder.gd`, `ui_shots.gd`. Left for step 7: `construction.gd`'s placement compares of `"farm"` and `"market"`. |
| 6 | bench | `Data refactor: bench kinds` | `BenchPost` between `MilitaryPost` and `Barracks`, `HallBench` moved under it (see Design); every `is Barracks` / `as Barracks` reviewed (`army.gd`, `combat.gd`, `game.gd`, `tactical_map.gd`, `spider_mother_behavior.gd`, `game_keys.gd`, `commands.gd`, `tutorial.gd`, `scenario_2.gd`, the balancing bot, `ui_shots.gd`, tests). Docs: `military-design.md`, `village-design.md` (the hall's bench). Glossary: *Bench post*. Done: `BenchPost` holds the benches' sprites and sitters, turn-out range (`activation_range`, from `act_center`, the post's tile unless the barracks' yard middle), sorties (with the rats on a larder), `yard_distance`, `bench_point`, picking, the HP bars and revive clocks, and `post_kind` (`barracks`; the grove its own); `Barracks` keeps the yard, its art, levels, upgrades and panel. Bench posts: `army.gd`, `combat.gd` (auras, `revive_rate`), `soldier.gd` (its `barracks` field is `bench_post`), `game.gd`'s range on selecting, `tactical_map.gd`, `spider_mother_behavior.gd`, the balancing bot's post class (`_post_class`, so the hall's bench still gets bench units). Barracks: upgrades (`commands.gd`, `game_keys.gd`), the `_barracks()` helpers (`tutorial.gd`, `scenario_2.gd`; their `not b is HallBench` went), the tutorial's and scenario 2's "station a unit in barracks" steps, the balancing bot's barracks levels and records (`balance_recorder.gd` no longer counts the hall's bench as barracks), `ui_shots.gd`, the tests. `is HallBench` stays where it means the hall's own bench (saves, the replicator, raid targets, selection, the bot's hall posts). |
| 7 | building | `Data refactor: building kinds` | The rest of the buildings: `construction.gd` (the hut's size rule, farms and deserts or barren zones, one marketplace by a road, the tutorial's camp), `game.gd` (lightstone, market), `library.gd` (hut), `ruined_tower.gd`'s ruin art (`building() == "barracks"`), the map pieces (`map_data.gd`, `editor_tools.gd`'s town hall and camp, `iso_view.gd`'s `in ["wall", "gate"]` and ruins, `MapPlan.PIECE_COLORS` as a `BuildingData` field; also `map_checks.gd`, `map_tidy.gd`, `gen_villages.gd`, `inspector_panel.gd`), and two world-object kinds: `gen_objects.gd`'s shipwreck and stone circle. Done: new `BuildingData` fields `rebuilt` (hut: the library's rebuild and HP facts), `needs_soil` (farm: desert and `no_farms`), `by_forest` (camp: its starting spot), `sight` (light stone: `Config.LIGHTSTONE_SIGHT` folded into `lightstone.tres`, read by `LightStone`, the ghost's reveal, the library, the placing preview and the tests), `flips` (wall, gate: `iso_view.gd`), `plan_color` (the pieces and the hut; `PIECE_COLORS` went). Inside the walls only a buyable 1x1 kind (was "not the hut"). The marketplace is `is MarketData` (`construction.gd`, `game.gd`). Ruin art is the building's `art` + `_ruin` (`RuinedTower.art_of`, used by `map_json.gd` too; `iso_view.gd`'s abandoned pieces likewise, so a wall there is a wall ruin, no longer a hut ruin). `MapData.piece_size` and `standard_pieces` go by the data's size (same output). The map's own rules that mean one kind are consts on `BuildingData` (`GATE`, `HUT`, `TOWN_HALL`; `CAMP` for the tutorial's fixed camp tile); the map checks' "walls block walking" is `solid`; the editor replaces a piece only by one of the same size. `UnlockSiteData.art` (its dormant art; `unlock_site.gd`, `gen_objects.gd`, `map_json.gd`, the library); the shipwreck's beach check went (its `zones`, only "beach", already say it). The editor's `kind == "camp"` (a map object, not a building) moved into its `match`. Left: the library's per-kind facts (`match kind`, library text) and the map objects' `o["kind"] == "camp"` (the map's object format). |
| 8 | enemy | `Data refactor: enemy kinds` | Rat (`game.gd`, `waves.gd`), octopus (`waves.gd`'s log level, a data field), witch (`soldier.gd`), wolf and spiderling (`library.gd`), `Config.WAVE_FILLER` in `library.gd`, `corpse.gd`. Done: rats are `RatData` / `RatBehavior` (rule 3: the gate's food eating in `game.gd`, the leftovers in `waves.gd`, whose rats vanish in `RatBehavior`); the witch the Inquisitor hunts is `WitchData` (`soldier.gd`); new `EnemyData` fields `aqua_first_level` (the first one's log level, Important in `octopus.tres`) and `legion` (every `legion_*.tres`: banners and commanders lead it, Legion riders escort it, a camp of only such is a Legion camp; was `kind.begins_with("legion_")` in `enemy.gd`, `mounted_behavior.gd`, `monster_camp.gd`). The library asks the data: a spiderling's line goes to any kind some `EggData` hatches into, the halberdier's mount line to any kind some `MountedData` rides (so the horse's page has it too now). `corpse.gd`'s default kind is `&""`, no longer the goblin. `Config.WAVE_FILLER` stays a single value in `config.gd` (one kind fills every wave; a field would allow several), so the library's and `monster_lair.gd`'s compares with it stay. Left: `Wrathwoods.KIND` (already a const of the one system about that kind), `Waves`' own `&"vulture"` (the kind its packs send), `corpses.gd`'s raised skeleton, `Config.STATS_KILL_KINDS` (step 1b), and the tests' `begins_with("legion_")`. |
| 9 | military | `Data refactor: military kinds` | Military units: `military_unit.gd` (the grove takes only druids: a field of `MilitaryData` or of the grove's data), `military_data.gd`, the hero's look (`hero_look.gd`) if it compares ids, the unit checks the scenarios share. The `BEHAVIORS` map stays (see Wanted later). Done: the grove's only check (`fits`: `"grove"` meant `kind == "druid"`) is the posts mechanism: `druid.tres`'s `posts` lists `"grove"`; `fits` takes the post (was its kind) and asks `MilitaryPost.takes_anyone` (true for `TrainingGrounds`, was `post_kind == "training"`); `army.gd`'s refusal text (`"on towers" if post_kind() == "tower" else "in barracks"`) is the post's `where_text` (the grove says "in a grove", was "in barracks"). Callers moved to `fits(post)`: `army.gd`, `save_game.gd`, `balance_military.gd`, `scenario_bot.gd`. Nothing to change: `military_data.gd` (`kind != &""` is an empty check), `hero_look.gd` (item and art names, no unit ids), `unit_fx.gd` (its `Kind` enum and a compare of two variables), the shared scenario helpers (`unit_point`, the marks: ids from the scenario, step 10). Left: the library's `MilitaryData.find(&"halberdier")` (one kind's own number), the tool's `_branch_fits` (step 11). |
| 10 | story | `Data refactor: story kinds` | What is left in story code becomes named `StringName` consts in its own file: `scenario_3.gd` (archer), `scenario_7.gd` (druid), `scenario_9.gd` (vampire), `scenario_11.gd` (camp), `legion_company.gd` (legion captain), `tutorial.gd`, `scenario_runner.gd`'s generic id lookups (`must_stand`, sites; these take ids from the scenario and are not kind checks). Done: rule 3 where the check asks what a thing is: `scenario_3.gd`'s restored barracks site is `r.restored(site) is Barracks` (was `site["building"] == "barracks"`), `scenario_11.gd`'s worker camp `is WorkerCamp`, `legion_company.gd`'s captain `e.data() is CaptainData`, `scenario_9.gd`'s abbot the first `e.data() is VampireData` (each data class is that one kind's today). Rule 4 consts in their scenario's file: `scenario_3.gd`'s `ARCHER` (the Specialise card), `scenario_7.gd`'s `DRUID` (the grove's druids). `scenario_runner.gd`'s `hall_error` compares map pieces with `BuildingData.TOWN_HALL`; its generic lookups (`must_stand`, `pieces`, `restored`, the baseline's piece levels) already compare with ids from the scenario. Nothing to change in `tutorial.gd` (its compares are of two variables; its `"watchtower"`, `"farm"`, `"barracks"`, `"archer"` are the steps' content, as are the scenarios' `place_point`, `unit_point`, `enemy_about` and `placement_error` ids). Left: civilian role compares (`c.role == "builder"` in `scenario_5.gd`, `"priest"` in `scenario_9.gd`): roles, step 13. |
| 11 | tools | `Data refactor: tools` | `tools/ui_shots.gd` (about 23 checks), the rest of the balancing bot (`balance_military.gd`, `balance_economy.gd`, `balance_part.gd`), `tools/map_shot.gd`. Tool consts are local to the tool. Done: the balancing bot's economy repairs the defence ring first by `b.barrier != null` (its `PIECES` list of gate, wall and wall tower went); the kinds it places and scores its own way are consts of the part that places them (`BalanceEconomy.FARM`, the worker camp `BuildingData.CAMP`; `BalanceMilitary.WATCHTOWER`, `BARRACKS`, `TRAINING`, also used by `balance_hero.gd`), its `match kind` in `_score` included; `_branch_fits` asks whether a standing barracks' `post_kind` is in the branch's `posts` (was `posts.has("barracks")`). Its own post classes (`"tower"`, `"wall"`, `"barracks"`: the profile's unit lists) and its post kinds are not building ids and stay. `ui_shots.gd`: a wall tower is `is Tower and barrier != null`, the ring (`is StaticPiece or` wall tower, `in ["wall", "gate", "wall_tower"]`) `barrier != null`, the gate `is Gate`; the one wall, barracks, enemy or corpse a picture is about a const at the top (`WALL`, `BARRACKS`, `WATCHTOWER`, `GHOUL`, `HORSE`, ...). `abbey_map.gd` and `make_scenario_map.gd`: a ruin's size is `MapData.piece_size` (was `2 if barracks`). Nothing to change in `map_shot.gd` (step 4 did it). Left: roles (`c.role == "builder"`, `"explorer"`; step 13), map objects' kinds (`o["kind"] == "camp"`, the map's format), loops over ids to spawn (`for kind in ["archer", ...]`), lookups of one kind's own numbers (`EnemyData.find(&"goblin")` in the bot's record), and empty checks (`kind == ""` in the bot, `map_data.gd`, `population.gd`, `hero_look.gd`), which step 12's lint must let through. |
| 12 | linting | `Data refactor: linting` | A check in `tests/lint.sh` that fails on a kind compared with a quoted literal (`kind ==`, `!=`, `in` followed by `"` or `&"`) in the `.gd` files of `scripts/`, `ui/` and `tools/` (only GDScript: the Python art tools compare their own style names, not game kinds); `.claude/rules/gdscript-gotchas.md` says why and points at this phase's rules (moved there when this plan is deleted). Done: the check matches the identifier `kind` (so `b.kind`, `e.kind` too) followed by `==` or `!=` and a quoted id, or by `in` and a quoted id or a list opening with one (`&"` included); it skips `kind == ""` / `&""` (no kind), comment lines, a map dict's `"kind"` key (`o["kind"] == "camp"`, the map's format), other names ending in `kind` (`post_kind`, `unit_kind`), `match kind` and lists spread over several lines. It names file and line and points at gdscript-gotchas. It found, beside `ui_shots.gd`'s three spawn loops (their variable is `unit_kind` now), the map editor's `kind in ["erase", "flip", "material"]` (edits, not kinds: each is its own function now, `EditorTools.erase_piece`, `flip_piece`, `set_piece_material`); the editor's unused `PIECE_SOLID` list went. `village-design.md`'s code line names `Watchtower`, `TownHall` and `script_class`. |
| 13 | roles | `Data refactor: civilian roles` | Civilian roles (`Civilian.role`, the ids of `data/civilians/`, `CivilianData`) are table ids like kinds, so their compares with a quoted id get this phase's rules: `scenario_5.gd`, `scenario_9.gd`, `population.gd`, the balancing bot (`balance_economy.gd`, `balance_market.gd`), `ui_shots.gd`; step 12's lint check covers `role` too. Done: each working role has its own class (`Population.ROLE_SCRIPTS`; the priest and the princess share `Resident`, which `GuildMaster` extends), so `is Builder` (`scenario_5.gd`, `ui_shots.gd`), `is Explorer` (`balance_economy.gd`), `is Trader` (`balance_market.gd`), `is Forester` / `is Farmer` (`ui_shots.gd`) and `is Miner` (`population.gd`'s free mine for a new miner). New `CivilianData.needs_fog` (true in `explorer.tres`): a game without fog skips such starting roles (was `role == "explorer" and game.disable_fog`). `scenario_9.gd`'s priests are its const `PRIEST` (rule 4; the `is Resident` beside it went). The bot's `_make_room` names the roles it retires by its consts `EXPLORER`, `GATHERER`; `ui_shots.gd`'s spawn loop's variable is `villager`. The lint check matches the identifiers `kind` and `role` as whole words (`start_role` and a map dict's `"role"` key pass). `Config.FLEE_AWAY_ROLES` (a const list of `explorer` and `hero`, read as `role in` it; the hero has no `CivilianData`) went to a virtual `Civilian.flees_away` (rule 3), true in `Explorer` and in `Hero` while in Explore mode. Left: the role-keyed `Population.ROLE_SCRIPTS`, and role ids as content (`START_CIVILIANS`, a scenario's `civilians`, `spawn("farmer")`, the bot's role lists from `BalanceConfig`). |

A step may find that a check belongs to another step; it does it where it
fits best and fixes this table in the same commit.

### Done when

No kind or civilian role compared with a quoted literal is left outside story
consts (the lint check of steps 12 and 13 passes); `KIND_SCRIPTS`, `PIECE_SCRIPTS`, `Siege.BARRIERS`
and `Pathing.FREE_WALK_KINDS` are gone; `is Farm`, `is Tower` and `is Barracks` need no kind
or class check beside them; the design docs, `.claude/rules/` and the glossary describe
`Gate`, `Watchtower`, `Larder`, `BenchPost`, `BarrierPart` and `script_class`; every bot
passes and lint is clean.

## Phase 3: split `enemy.gd`

Status: **done**. How an enemy is built now is `docs/enemies-design.md` §13, its rules are in
`.claude/rules/enemies.md`.

`enemy.gd` was about 2,000 lines with about 80 member variables, many used by one
kind only (ghoul rises, vulture meals, slime colour, vampire flight, ghost
hiding, thief loot). Three moves:

- state and logic of one kind went into its behaviour (`scripts/units/enemies/*_behavior.gd`);
- concerns several kinds share became child-node components
  (`scripts/units/enemies/components/`): breaking in, diving, riding, flying,
  status effects, raised-undead decay, the Legion's leaders, the look;
- the enemies' behaviours moved into the data (`EnemyData.behavior`; the military
  units' `BEHAVIORS` stay, see phase 2, "Wanted later").

`Enemy` keeps movement, HP, death and targeting. The game did not change and no
save format bump was needed.

## Phase 4: no duck typing (outline)

What enemies ask of one of ours is typed: virtual methods on `Unit` (`label`,
`flies`, `is_exposed`, `counter_strike`), and a scenario's `Errand` base class.
The `has_method` calls left (`tending`, `label` in `Game.who`, `act_center`) become
virtual methods on a shared base class or typed `is` checks (`worker is Trader`).
A lint step fails on any new `has_method` in `scripts/`.

## Not decided

- Phase 5: moving the single values out of `config.gd` into their areas.
- Phase 6: feature folders (`enemies/` holding code and data together), and one
  `.tscn` per kind instead of a script named in its `.tres` (phase 2, "Wanted
  later").
