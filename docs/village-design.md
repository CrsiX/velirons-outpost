# Veliron's Outpost: the village (design)

Status: **built; describes the current code**. Tested by tests/sim_bot.gd (also fleeing), tests/rat_bot.gd
(villager HP, tear-down), tests/hud_bot.gd (the warnings, the villager list), tests/build_bot.gd (placing)
and tests/siege_bot.gd (the town hall, the last stand, several builders on a site).
Scope: one player's village: resources, huts and villagers, the town hall, the buildings outside
the walls, the warnings and the villager list. Sections marked *(designed, not built)* describe
agreed design the code doesn't have yet; the rest describes the code. Every number lives in `data/` (the tables
named below: `data/buildings/`, `data/civilians/`, ...) or, for single values, in `scripts/core/config.gd`; this document says why they are shaped as they are. Military units, barracks
sorties and training are in docs/military-design.md. The map, special objects and mines are in
docs/world-design.md. Co-op transfers are in docs/multiplayer-design.md.

## 1. Summary

- **Three resources:** gold, food and building material. Food feeds and recruits villagers,
  material builds, gold buys soldiers (and material, at a poor rate, so gold never becomes
  a way around the foresters).
- **The village:** a walled 7×7 block of huts round a path cross, with a town hall, the village's
  heart (§3.1, §3a). Some campaign scenarios have none (§3c). One villager per intact hut, so the huts cap the population, and burning a hut
  is a real loss.
- **Villagers** work on their own. The player decides *where* buildings go, not who does what
  minute to minute. Farmers and foresters take free workplaces by themselves.
- **Defeat:** a village falls with no villagers, or when its town hall's last stand runs out (§3b);
  without a hall, only with no villagers (§3c).

## 2. Resources

Each resource has a clear source and sink (`START_GOLD` and the other starting amounts, `data/civilians/`, `data/buildings/`):

- **Gold:** earned from enemies (kills at once, corpses brought home), calling a wave early,
  treasures, lairs and mines. Spent on military units and upgrades, military buildings, buying
  material.
- **Food:** grown by farms (carried home by farmers), from corpses and some treasures. Spent
  on recruiting villagers and on upkeep of villagers and army.
- **Material:** chopped by foresters, bought, refunded by tear-down and cancel, found in
  treasures. Spent on buildings, upgrades, repairs and rebuilding huts.

- **Upkeep:** every villager eats (`FOOD_UPKEEP`), the miner too. The
  army eats as well (§2a); the hero never.
- **Emergency trading** (tap the food or the material counter, `EMERGENCY_TRADE_AMOUNT` / `_GOLD`): gold for
  food or material with no marketplace, at a deliberately poor rate, an emergency valve rather
  than an economy. It always costs more per unit than buying at a marketplace, or the
  marketplace would be pointless (market_bot checks it). Command `emergency_buy`.
- **Calling a wave early** pays gold per second left on the countdown (`EARLY_CALL_GOLD_PER_SECOND`)
  to every village: a reward for confidence, which also shortens the game.
- **Food flow** next to the food counter: worked farms' average output minus villagers' and
  army's upkeep (`Population.food_per_second`). Corpses and rats aren't counted: they are
  windfalls and losses the player can't plan with.
- Rats at a gate eat food, and thieves steal gold (enemy rules: docs/enemies-design.md).

## 2a. Feeding the army, hunger and starvation

**Why:** one farm feeds several villagers and the village has few huts, so two farms feed a
full village and, late in a game, food piles up and stops mattering. The army grows all game,
so it is what should eat: food becomes a late-game constraint that pushes the player to more
farms and defended farms.

### Army upkeep

- Every military unit of a village eats, scaled by level and more for a specialisation
  (`MILITARY_UPKEEP_*`, `MilitaryData.upkeep_at`, `Population.army_upkeep`). Tuned so a fresh unit eats
  well under a villager's share and a late specialisation nearly a villager's. Early on (a few
  level 1 archers) it hardly shows; the target for a late village (9 villagers, about 15
  units around level 6) is roughly two and a half worked farms, so a bigger army needs a
  third. Check the curve against the table when changing `MILITARY_UPKEEP_*`.
- **Who eats:** every unit the village owns wherever it is (post, bench, walking, sortie,
  reserve, downed), so a unit can't be "parked" to save food. Scenario units that take no
  orders (druids, Fiona's mages) eat too. A unit sent to another village (co-op) eats from its
  sender until it joins the other army.
- **Who doesn't:** the hero (it would punish playing her), summons, caravans.
- **Shown:** in the Army tab's recruit entries, the unit's, tower's and reserve's panels
  (`MilitaryUnit.food_lines`), each upgrade option and the library, so the cost of an upgrade
  is visible before it is paid.
- **Scenarios:** `Scenario.army_upkeep` scales it per scenario (default 1.0). Some scenarios
  set it to 0 for now: their food is tight by design and the texts then don't mention upkeep.

### Hunger (food at 0)

- The village is **hungry** while its food is at 0 and something is due (`Population.starving`;
  it ends the moment any food comes in). One number, `HUNGER_PENALTY`, sets all three effects.
  Every military unit of that village then:
  - **moves** slower (`Soldier._walk_factor`);
  - **takes** more damage, from every source and category (`Soldier.take_damage`);
  - **acts** slower: every timer of its attack, shot, cast, summon and heal (`MilitaryUnit.rate`
    × `hunger_rate`; it multiplies with a war cry's haste, a siren's song and a berserker's
    rage) and a warrior's war-cry interval.
- Not affected: the hero, summons already out (their summoner just summons more slowly),
  revive and regeneration times, range. The penalty hits tempo, not reach, so a hungry army is
  worse but never useless.
- **Showing it:** an empty bowl beside the head (`UnitFx.add_hunger_mark`; a co-op client sees it
  for its own village from the replicated `starving`), the unit's panel says so, and the
  food counter turns red.

### Starvation

- While the village stays hungry, a villager starves every `STARVATION_INTERVAL`, counted up in
  `Population.starve_timer` (replicated to co-op clients). Any food coming in resets the timer.
  The death is logged (Important) with a toast.
- **Who starves first** (`Population.starve_victim`): the lowest tier present, at random
  within it:
  1. ordinary villagers (no `given_name`), the miner included;
  2. named villagers no objective needs;
  3. villagers the scenario needs (`Scenario.must_live`). One of them starving loses the
     scenario.

  So named villagers are spared as long as anyone else is left: a story character dying of
  hunger while a nameless farmer lives would feel arbitrary. In a free game nobody is named, so
  it stays random.
- **Warning:** the food-shortage banner (§10) shows only in the last `STARVATION_WARNING` seconds
  of each period, as a countdown, so it signals "now" without being on screen all the time. It
  follows the starvation timer (game seconds): faster at higher speed, stopped while paused.

## 3. Village, huts, raids and defeat

- **Layout** (`VILLAGE_LAYOUT`, §3.1): a 7×7 block, walls round it, a gate in the middle of each
  side, a wall tower at each corner, huts and the town hall inside. Walls, gates, wall towers and
  the hall come in several materials (docs/siege-design.md §2a).
  - Wall towers take units like watchtowers, with their own range (`data/buildings/wall_tower.tres`, `base_range`).
  - Walls, gates and wall towers have HP and hold enemies back until broken; gates and walls
    level up for more HP (docs/siege-design.md).
- **Inside the walls is safe** while no enemy is in there. Villagers there don't flee and
  can't be hurt (`Civilian.inside_walls`), so builders rebuild huts during an attack: the
  player's fix for a burnt hut shouldn't stop because a wave is on. Once an enemy has broken
  in (`Siege.breached`), villagers walking inside are exposed until it is gone; those at home
  stay safe, so the cap on losses is the hut, not the household.
- **Huts:** every villager lives in exactly one intact hut (`Hut.resident`). Recruiting needs a
  free hut, so `Population.cap()` is the number of intact huts.
  - With the advancement **Hall quarters** the town hall is one more
    home (§3a): the cap is the intact huts plus one while the hall isn't devastated. Huts are
    filled first, the hall last.
- **Raids:** an enemy that breaks in goes for the nearest intact hut or the nearest other target
  (the town hall, a building inside) by a coin flip (docs/siege-design.md §5.3), on every
  difficulty. A hut it reaches burns (`Game.on_enemy_reached_gate`): only that hut's resident
  dies; an empty hut costs no life. Exceptions belong to the enemies (rats eat food, thieves
  steal gold, small slimes burn only sometimes, a vampire bat does nothing).
- **Rebuilding:** a ruined hut can be rebuilt on its lot for a share of its price
  (`REPAIR_SHARE`, `Hut.rebuild_cost`, `Construction.order_rebuild`), all or nothing. Builders
  take hut rebuilds before nearly any other job (§5): a hut is the population cap, and every
  empty one is a villager the player can't have. Cancelling (§7) turns it back into a ruin and
  refunds the unbuilt share.
  - The villager list has **Rebuild all huts (n)**: it queues as many ruined huts as the
    material pays for, nearest the centre first, and says how many are left over.
- **Defeat:** a village falls when it has no villagers or its town hall has fallen
  (`Village.is_standing`, §3b; a village without a hall, §3c, only by the first). Burning every hut no longer ends it: the town hall took over the
  job of "the village still exists". In single player a fall ends the game. In co-op a fallen
  village can stand again and the game is lost when all have fallen (docs/multiplayer-design.md).

### 3.1 The 7×7 layout

The village is a 7×7 block (`VILLAGE_LAYOUT`, `VILLAGE_HALF`, `MapData.standard_pieces`):

```
TWWGWWT
WXXPHHW
WXXP HW
GPPPPPG
WH P HW
WHHPHHW
TWWGWWT
```

T wall tower, W wall, G gate, P path, H hut, X town hall, blank a free tile.

- **Nine huts**, as many as the earlier 5×5 village had, so the population cap stayed the same.
- **The path cross** joins the four gates. Its middle tile is the **village centre**: where
  enemies head for (the siege field's goal), what "nearest" means in the default targeting
  (`Enemy.remaining`, docs/military-design.md), and the hero's idle post. It is never a building,
  so the centre and the town hall are two different things on purpose: one is where things go,
  the other is a building that can fall. The path tiles are grass underneath, drawn as a
  flagstone path, and nothing is built on them (`MapData.is_village_path`).
- **The town hall** takes the back quadrant (grid top-left, the top of the screen), so a building
  taller than a hut hides nothing behind it.
- **Three free tiles** are grass. Any 1×1 building the player can order goes there (watchtower,
  light stone, worker camp; `Construction.placement_error`), never a hut: huts are only ever
  rebuilt, not built new (§7). A camp inside is allowed though seldom wise: its forester walks
  out to the nearest tree. The free starting buildings always go outside.
- **The ring doubles** (16 walls instead of 8). Wall prices stay as they are until a balance
  sweep says otherwise: a guessed discount is less reliable than a measured one.
- Inside the walls, an enemy that broke in flips a coin between the nearest hut and the nearest
  other target (the town hall or a building inside), so a breach spreads over several targets
  (docs/siege-design.md §5.3).

## 3a. The town hall

Every village has exactly one (`TownHall`, a village piece like the walls), except in a campaign
scenario that leaves it out (§3c). It is placed by the map
generator or the map editor (docs/world-design.md, docs/map-editor-design.md). The player can't
build, tear down or move it: it is the village, not something in it. Numbers are in
`data/buildings/town_hall.tres` (`TownHallData`) and its levels in `data/building_levels/town_hall.tres`. It gathers the jobs that had no building:

- **The hero's home:** in Rest mode she goes inside and heals fast, out of reach (`Hero.hall_regen`);
  idle in the centre beside it she heals slowly (`data/hero/hero.tres` `rest_regen`). While it is devastated she
  rests in the centre (docs/hero-design.md §4.7, §5). She changes equipment there, only
  while idle at her post (docs/items-design.md §3).
- **The armoury** (`Armoury`, one per village): the equipment the hero isn't wearing
  (docs/items-design.md §4) and the relics the village holds (§7), together up to its cap.
- **Research** of advancements, one at a time (`Research`, docs/advancements-design.md).
- **A home for one villager** once the village has researched **Hall
  quarters** (any hall material, the Field Command too). A new villager moves in only when every
  intact hut is taken. The resident lives there like a hut's: rests and heals at home, hides there
  from an enemy, and the hall's panel names them. **Devastated**, the hall kills its resident
  wherever they are (as a burning hut does: the home and the household go together) and the cap
  drops by one; repaired, the room is free again for the next recruit. Enemies inside the walls
  already go for the hall by the coin flip (§3), so nothing about raids changes; a wolf that
  mauls a villager at home (docs/enemies-design.md §10.12) only looks in huts.
  - **How it is built:** `TownHall.resident`, `Village.hall_home` (the hall while it is a home),
    `Population.free_homes` (huts, then the hall) and `cap`; a hall resident's `Civilian.hut` is
    null and `home_building` names the hall (saves and co-op snapshots use it). Its death counts
    as `lost.hall` in the statistics.

**A wood hall is the Field Command:** an improvised war tent (a commander's long tent with rounded
ends, as in medieval army camps, in patched canvas; from level 2 a lashed wooden lookout stands in
its back half, its deck lower but further back, so it shows where any hall's tower post does),
named so wherever the village's own hall is named (`hall_name` in `data/piece_materials/wood.tres`,
`TownHall.display_name`, `Village.hall_text`). Rules text about halls in general still says
"town hall". **Why:** wood is the forward outpost's material, meant for scenarios, and a timber
hall with a clock reads as a settled town; the tent tells the player the place is a camp. Its
deck and bench stand where any hall's do, so units on it stand in the same spots.

**Levels** (1 to 3, `data/building_levels/town_hall.tres`), upgraded like towers with building material and a
builder's time (the *Upgrade* command towers use):

- **Level 1:** no advancements at all.
- **Level 2:** opens advancement tier 1 and adds a **tower post** on the
  hall's centre (`TownHall` is a `Tower`: `post_from`). For the game the post is exactly the middle
  of the 2×2 (`TownHall.act_center`): every range, aura, target and range circle counts from there.
  The picture puts the tower a little back along the view axis (`HALL_TOWER_BACK` in
  tools/art/buildings.py), so its unit is drawn centred over the hall but a bit in the background. It takes the same units as every tower
  (ranged, summoner, healer, support), with the range of a level-3 watchtower
  (the watchtower's `base_range` plus the range bonus of level `post_range_level`, `TownHall.post_range`; the Hawk-eye
  relic adds as everywhere, and the advancement Raised platforms). It has no upgrades of its own: the hall's level is its level.
- **Level 3:** opens tier 2 and adds one **barracks bench** on the front
  (bottom-right) tile (`bench_from`). Its unit sorties with the activation range of a barracks at
  level `bench_range_level` (`data/building_levels/barracks.tres`): the last line of defence against a breach and
  what stands just outside the gates.
  - **How it is built:** the bench is a post of its own for the army (`HallBench`, a one-bench
    `BenchPost`, the barracks' base class), so every sortie, revive, aura and upkeep rule of
    barracks applies unchanged, while code about the barracks building (`is Barracks`) never
    sees it. It
    belongs to the hall otherwise: no tiles or HP of its own, never a raid target, no panel (the
    hall's panel shows it), and the hall carries it in saves and co-op snapshots (its id). One
    building with two kinds of post was the alternative; it would have meant teaching the army
    code posts with mixed slots.
  - **Putting a unit there:** dropped on the hall, a unit goes to the tower post if it can serve
    there and the post is free, else to the bench (`TownHall.post_for`): barracks-only units always
    land on the bench, an archer on the bench once the tower post is taken.
  - Devastated, the hall sends the bench's unit to the reserve as well; it works again once the
    hall is repaired.
- What else levels 2 and 3 do is still open.

**Look:** larger than a hut and not as plain: a long hall with a hip roof, arched lit windows, a
gabled porch with a large front door and a clock in its gable (`tools/art/buildings.py`, `town_hall`). It
follows the village's piece material like the walls (docs/siege-design.md §2a); level 2 adds a low
parapeted podium built into the roof's ridge for the tower post (no tower of its own: the hall stays
a hall, apart from the corner tower behind it), level 3 banners, gilding, a brazier on the podium,
and the bench along its side wall on the front tile.

**Devastated** (0 HP, docs/siege-design.md): the hero can't rest inside (she rests in the centre, at
the slow rate) until it is repaired, its post and bench units walk back to the reserve, research
pauses, the armoury is closed (no swaps), and the last stand starts (§3b). Relics keep
working: losing all of them to one raid would be too harsh.

## 3b. The last stand

**Why:** the town hall gives a defeat a face. Losing it at once would end long games on one bad
breach; ignoring it would make it unimportant. The last stand is the middle: a countdown in
which the village can still save itself.

1. **Damaged above 0:** nothing special; repaired like any building.
2. **At 0 HP while villagers live:** the last stand starts. The hall must be back at **full HP**
   before the countdown ends, or the village falls (single player: defeat).
   - The countdown is a value per difficulty (`TownHallData` `last_stand_*` in `data/buildings/town_hall.tres`): the one stated
     exception to "difficulty scales enemy strength and loot only". It counts game seconds
     (`Village.last_stand`, ticked by the host).
   - The repair is ordered by itself (`Village._order_hall_repair`) and goes into the build
     queue's **top bucket** (a bucket marked `last_stand`): every builder and the hero in Build
     mode go for it, ignoring the worth-it test, and their progress adds up (several builders on
     one site, §5 Builder). It can't be called off (`Construction.cancel` refuses it): it would only
     be ordered again.
   - Material is charged as usual. If the village can't pay, the warning says so: the emergency
     material trade (§2) is the way out, which is the valve's real reason to exist.
   - Builders still flee, so a breach still in the walls stalls the repair. That is the drama.
   - The hall's full repair time (its `build_time` in `data/buildings/town_hall.tres`) is short enough that one builder
     makes it on Hard with no enemy around and time to spare for the walk; two make it easily.
   - A constant warning, like starvation's, shows the seconds left (§10). In co-op the other
     players get an Important log line, "Town <name> falls in x s", so they can send help.
   - Done in time, it stands; if not, the hall has **fallen** (`Village.hall_lost`) and so has the
     village.
3. **All villagers dead:** the village falls, whatever the hall's state. With no villagers the
   hall doesn't matter.
4. **Co-op, a fallen village gets a villager again** while its hall is devastated: a last stand
   with the countdown times `TownHallData.retry_factor` (`Village.stand_retry`). Done in time, it
   stands; if not, it falls again. A hall devastated while nobody lives there has fallen at once.
   A village whose first stand ran out with people still alive gets no second chance from that:
   only once it has had nobody and gets a villager again (`Village.stand_emptied`), as written,
   or it would chain straight into a longer countdown.
5. After a failed step 4 it **stays fallen with no new countdown** (`Village.no_more_stands`) until
   its hall is at full HP and it has a villager: the next villager recruited doesn't start another
   timer, which could otherwise loop for ever.

**Standing** is then: at least one villager, and a town hall that hasn't fallen (with no hall,
just the villager: §3c).

## 3c. Villages without a town hall (campaign only)

**Why:** the scenarios tell of outposts and forts that have no hall (for now every scenario
switches it off), and their maps are drawn by hand, some in the old 5×5 layout. Forcing a hall
into them would change the story and the maps; the hall's jobs are all ones those scenarios
leave out anyway.

- **Only a scenario** may have a village without one, and it says so: `Scenario.town_hall`
  (on unless the scenario switches it off). Free play, co-op and maps from files still need
  exactly one per village (docs/map-editor-design.md).
- **The switch and the map must agree.** At start-up the runner checks both ways: switched off
  with a hall on the map, or on without exactly one, is a programmer's mistake and the scenario
  won't start (the same error path as an unreadable map). The rest of the map checks only go to
  the event log at Debug level (docs/scenario-system-design.md).
- **Without a hall:** no last stand; the village falls only when its last villager is gone
  (the scenario's own defeat rules still apply). The hero rests by the village centre at the slow
  rate and snores there (docs/hero-design.md §4.7). No tower post, no bench.
- **Research and the armoury** each need the hall switched on **and** their own scenario flag
  (`Scenario.advancements`, `Scenario.items`): either one off means no research, or no
  equipment and no armoury swaps. Relics don't depend on it (docs/items-design.md §8).
- The map alone decides: no hall appears during a scenario.

## 4. The start

- **Villagers** (`START_CIVILIANS`): builder, farmer, forester, explorer. There is no explorer
  without fog (`Game.disable_fog`: only the title backdrop and tests): a role whose work is the
  fog says so in its data (`CivilianData.needs_fog`), so the start skips it rather than naming it.
- **Free buildings** (`START_BUILDINGS`): a farm and a worker camp, finished
  (`Construction.build_starting`), so the first minutes are about defence and growth rather than
  waiting on foundations.
  - They are placed on the finished map, which keeps no room for them: each goes on the
    nearest free spot within `START_BUILDING_RADIUS` of the centre that keeps clear of the gates,
    isn't hidden behind walls or trees on screen and is reachable on foot
    (`Construction.start_spot`). A farm needs fertile ground and takes the best soil band
    (`Farm.soil_band`, the placing highlight's good / fair / poor) before the nearest spot, so a
    poor free farm by the gate never wins over good soil a little farther out; a camp needs trees
    nearby and prefers the forest's edge (its data's `by_forest`, `START_FOREST_*`; the tutorial
    pins it: `TUTORIAL_CAMP_TILE`).
  - Where no spot fits, the village starts without that building (logged). On a harsh map (ash,
    desert, dense forest) that is a harder start on purpose: the farmer waits for a farm.
  - The starting farmer and forester take them at once (§6).
- `START_REVEAL_RADIUS` around the centre starts explored, and each starting building reveals a
  little around it (`START_BUILDING_REVEAL`).
- The tutorial starts smaller (docs/tutorial-design.md).

## 5. Villagers

Roles, costs and speeds are in `data/civilians/` (one `CivilianData` per role), rests and work
times in the `*_REST` / `*_TIME` constants. The **trader** works the marketplace and sells what the player puts up for sale;
at most one per village (`max_count`), and without a marketplace he idles like a farmer without a
farm (docs/market-design.md). Roles that don't work from a recruit button: the **merchant**, **guild master**,
**priest** and **princess** exist only in the campaign (docs/scenarios-4-6-design.md, scenarios-7-9-design.md; the last
three are `Resident`s who stay home), and the **miner** is locked until anyone walks up to a mine
(`CivilianData.locked`; its `locked_hint` tells the player what to do first).

- **Every villager** has HP (`CIVILIAN_HP`) and regens at home (`CIVILIAN_REGEN`; see Recovering below). The advancement
  Thick-skinned raises every villager's max HP, never the hero's (docs/advancements-design.md §6).
  - Outside, any enemy that gets at them hurts them; they never fight back. At 0 HP they die
    (Important, with the cause).
  - **Fleeing:** outside the walls, a villager looks several times a second for an enemy within
    `EVADE_RADIUS`. If there is one, they shout, drop or pause the job, run home and rest
    `EVADE_REST`. The advancement Fearless shrinks this distance and the "clear" one below
    (`Civilian.flee_radius`, `clear_radius`; docs/advancements-design.md §6).
  - **Setting off** (`Civilian.head_out`): a path out starts from where the villager stands, not
    from the tile's centre, so a new target never makes it step back first.
  - **Coming back** (`Config.FLEE_*`, `Civilian._back_to_work`): while running, they periodically
    check whether any enemy that scares villagers is still within `clear_radius`. If none is, they
    go back to work from where they stand (`resume_work`, as after a load): no walk home, no
    rest, so a single enemy killed at the far edge doesn't cost the economy a full trip. A campaign
    resident with nothing to do out there runs on home.
  - **Running away** (`Civilian.flees_away`: the explorer, and the hero in Explore mode): going home
    would waste the exploring done, so they run `Config.FLEE_AWAY_DISTANCE` off in a direction that doesn't
    lead towards the enemies, onto explored land the village can reach, as far from the nearest
    enemy as can be (`Civilian._away_tile`). Meeting another enemy, they pick again. Once there:
    back to work if the coast is clear, else away again. Home only when no such place exists.
  - **Recovering** (`Config.CIVILIAN_RECOVER_SHARE`): every damage hit (a blow, a ghost, a bite,
    each poison tick) that leaves a villager below that share of their max HP sends them home to
    recover. They drop the job as when fleeing (it is free for others), keep what they carry (it is
    delivered later, never lost), and walk home; if they are fleeing, the flee runs as usual but ends
    at home instead of back at work. At home they regen to full HP, then go back to work. Only
    damage starts it: a max HP rise (Thick-skinned) leaves a villager working until the next hit,
    and the check looks at current HP alone, not at poison still to come. Above the share nothing
    changes (back to work after a flee, explorers too). It covers every villager, the named
    campaign ones included; it shows only as a DEBUG event-log line. *Why:* villagers otherwise
    regen only when a job happens to bring them home and went back out half dead after a flee;
    villagers get no heal from anyone (healing mages leave them out, docs/military-design.md D7),
    so going home is the one way they get their HP back.
- **Builder** (`BuildJob`, shared with the hero at half speed): claims the best job in the
  build queue (`Construction.claim`, `BUILD_QUEUE_*`), walks there and builds; one second of work
  is one second of the building's build time. A site left halfway keeps its progress. The same
  job does upgrades, ruined-tower restorations, hut rebuilds, repairs and tear-downs.

  **Several builders on one site.** Any number of builders (and the hero) work one site as its
  **builder crew** (`Building.builder_crew`) and their progress adds up, so two build twice as fast, on every kind of job.
  Whoever's work finishes it completes it; the others go straight on to the next job near by.
  Two rules keep them from crowding:
  - **Buckets still rule.** The top bucket is the town hall's repair during a last stand (§3b); a
    hall damaged but not devastated is repaired in the gate-and-wall bucket. Builders empty a
    bucket before turning to the next: a *free* site in a higher bucket beats nearby work.
  - **The worth-it test** (`Construction.worth_joining`) decides only whether to *join* a site
    that already has builders: a builder joins only if the time its help saves there is more than
    its walk (what the others leave undone by the time it arrives, shared from then on).
    Otherwise it takes the best job it can reach by the usual order (bucket, then distance), even
    from a lower bucket. Example: builder A repairs a wall; builder B, far away by two farm sites,
    builds the farms rather than walking over to halve A's last seconds. The last stand's bucket
    ignores the test: everyone goes.

  **Why the queue ranks the way it does.** Only picking a *new* job looks at the queue (also after
  fleeing, which gives the job back); work under way is never taken away, or builders would
  thrash between sites. The rules:
  - **Only jobs it can do now:** one it can walk to (`Pathing.can_reach`; one it can't is given
    back and skipped for `unreachable_retry`), and none with a visible enemy near it
    (`Construction.in_danger`, `danger_radius`). Jobs inside the walls count as safe while
    nobody has broken in, as for fleeing. Otherwise a builder would walk to a site it cannot
    reach, or into the enemy.
  - **Buckets** (`data/build_queue/build_queue.tres`, `Construction.bucket`) rank by what matters for
    survival, by job type (repair, upgrade, build, teardown) and kind: first restoring what holds
    the enemy off or houses people (gate and wall repairs, hut rebuilds, wall tower repairs), then
    strengthening it (gate, wall and wall tower upgrades), then the army's buildings (repair,
    then new, then upgrade: a standing watchtower comes before a better one), and
    everything else (farms, camps, light stones, tear-downs) last. A player who queues a farm
    during a siege still sees the walls repaired first.
  - **Repair-all pays in the same order** (`Construction.repair_all`, Shift+Q): when the
    material doesn't cover every damaged building, it goes to the most urgent bucket first
    (`repair_bucket`), then the nearest, and a job it can't afford is skipped for a cheaper one
    further down. Ordering by distance alone would mend a nearby barracks while the gate stays
    broken.
  - **Within a bucket:** started jobs first (finishing beats starting), then the lowest score:
    distance from the builder (from the village centre while at home) minus a credit for age
    (`age_tiles_per_min`, `Building.queued_at`), so the nearest goes first (little walking) but
    an old job wins in the end (nothing starves).
  - **Demotion:** a job the builder fled from (`BuildJob.on_evade`, `Building.interrupts`) enough
    times (`demote_after`) drops one bucket, so builders don't keep running back to a spot that
    is still under fire. It returns when its wave is over, or after `demote_calm` without an enemy
    near. The queue time and the count are saved.
  - **Chaining:** done with a job, the builder takes the best next one within `chain_radius` and
    walks straight there, otherwise home to rest (`BuildJob._take_next`): a cluster of sites is
    built without a round trip to the village each time.
- **Farmer:** walks to their farm, takes its stored food (whole units), carries it home and rests;
  fleeing, they still deliver the food they carry. The farm grows food only while it has a farmer
  and no rats are on it (§7). Its rate (`Farm.rate`) adds up good ground, a Harvest idol and
  Crop rotation.
- **Forester:** camp → nearest tree within `FORESTER_SEARCH_RADIUS` → chops a session → walks back
  and drops a little material (so material trickles in even while a tree takes long) → rests →
  the same tree again; a tree falls after its total chop time (its species' `PlantData.chop_time`
  scaled by its stage, `Config.TREE_STAGE_WOOD`: oaks take longer than pines, dead trees are quick)
  and its tile becomes meadow. Fleeing, he keeps his load and
  delivers it at home (`Forester._deliver`). Clean woodcutting gives a trip a chance of more
  material; a Woodcutter's axe chops faster, which fells trees sooner but adds little to the
  load.
- **Explorer** (`ExploreJob`, shared with the hero's Explore mode; tunables `Config.EXPLORE_*`):
  - **Where to go** (`ExploreJob._best_within`): every walkable tile within reach scores the fog it
    would uncover from there per tile walked, with a bonus for keeping the heading
    (`momentum`) and a penalty near another scout's target. A tile whose whole view is fog
    scores highest, so targets lie about a sight radius into the fog and sweeps are a sight
    width apart: no overlap, no gaps. Walking distance counts a diagonal step as √2
    (`Pathing.octile_within`): counted as 1, diagonal targets looked cheaper and the scout
    walked straight 45° rays out from the village.
  - **Sticks to its target:** it picks again only on arriving, or once the target has lost most
    of the fog it was picked for (looked at every `think_every`), not as soon as the target tile
    itself is seen. This stops dithering.
  - **Finishes the fog within reach first, on a soft leash:** the leash is a multiple of how far
    the village's nearest fog worth a trip lies (`EXPLORER_WANDER_FACTOR`, `EXPLORER_WANDER_SLACK`;
    "worth a trip": enough of the view still fog, `home_min_share`, so a few stray fog tiles
    by the village don't pin it short). Fog past the leash scores less the farther past it lies
    (`leash_pull`), so at the leash the scout turns sideways and back through fog: it sweeps
    rings round the village that widen as the land nearer home gets explored. It goes
    straight for the village's fog only with nothing within reach or when the best is far
    past the leash (`leash_hard`). A hard leash (turn back as soon as the best fog lies past
    it) sent it home along the ray it had walked out on, revealing nothing.
  - **The village's walking distances** (`World.village_distance`, `World.village_order`) are
    cached and rebuilt when `Pathing.version` moves on, which every change of a tile's
    walkability bumps (a building, a solid map object such as a lair, a felled tree). Keying
    the cache on that one counter, not on a flag each caller must remember to set, keeps it
    right for every path that adds or removes something solid.
  - **Doesn't come back the way it went:** its route (`Pathing.scout_path`) costs more over explored land
    (`explored_cost`) and much more over its own trail this trip (`trail_cost`, tiles by where
    it walked), so a long way back detours through fog when that isn't much longer. The trail
    is cleared when it sets out from home and isn't saved.
  - Avoids fog another explorer is heading for (`EXPLORER_CLAIM_RADIUS`).
  - Keeps away from monster camp guards: fog by a camp waits until the camp is cleared. When it
    flees from guards on its way to some fog, it sets that fog aside while they live
    (`EXPLORER_BLOCKED_RADIUS`); otherwise it would walk into them again and again.
  - Fog over forest, rock or water it can't enter is looked into from the nearest walkable edge.
- **Gatherer** (`GatherJob`, shared with the hero's Gather mode, who carries less):
  - stays home until there are corpses, and only goes for **safe** ones (no living enemy within
    `CORPSE_SAFE_RADIUS`, on land its village has explored): the job is to be a risk the player
    manages, not a suicide the player has to micro-manage;
  - carries up to `GATHERER_CAPACITY` per trip; at home each corpse pays its kind's `collect`
    (gold and food) (a thief's also pays what it stole; more with Tanning or Butchery,
    docs/advancements-design.md §6);
  - a sack of dropped loot is picked up first;
  - killed or retired on the way, they leave the loot from such a sack on the spot, to be picked
    up again, while corpses and the stolen gold found on them are lost (docs/hero-design.md §4.4);
  - corpses rot after `CORPSE_LIFETIME`, and a wave's corpses go once the next wave is over, so
    gathering is a race against the clock and the next wave.
- **Miner** (docs/world-design.md): walks to the nearest free mine their village has found and
  stays inside, safe (no fleeing); one miner per mine, the first to arrive; still lives in a hut
  and dies with it. Income is `MINE_GOLD_RATE`. Safe from everything but a ghost hunting him: it
  drives him out (`Miner.drive_out`), he runs home unassigned (docs/enemies-design.md §10.13).
- **Code:** `Unit` → `Civilian` (evasion, HP, home); one class per role in scripts/units/; the
  shared jobs in scripts/units/jobs/.

## 6. Automatic worker assignment

A role with a `works_at` in its `data/civilians/` file (farmer, forester) is a worker
(`CivilianData.worker_role`).
The player's decisions are about *where*, so *who* is automatic:

- A new worker, or one freed by a tear-down, takes the vacant finished workplace of its kind
  nearest the village (`Population.vacant_workplaces`). The recruit toast says where it went.
- A newly finished farm or camp takes an idle worker of its role.
- The building panel can still **unassign** and **assign** by hand. One unassigned by hand
  stays idle until a workplace takes him.
- A workplace being torn down frees its worker (`Population.free_workplace`).
- Miners aren't `works_at` workers: they pick a free mine themselves (`Population.free_mine`).

## 7. Buildings outside the walls

Every building has HP (its data's `hp`, per level). Enemies can wear it down; at 0 it is devastated and does
nothing until a builder repairs it for material (docs/siege-design.md). Which enemies go for
buildings outside the walls is in docs/siege-design.md (so far the octopus's arms, the
wrathwood and, in the campaign, the guild warehouse).

Costs, sizes and build times are in `data/buildings/` (`BuildingData`). What each is for:

- **Watchtower:** holds one military unit; the cheap, flexible way to extend the defence.
- **Farm:** one farmer; grows food.
- **Worker camp:** one forester.
- **Barracks:** benches for units that turn out (docs/military-design.md §5).
- **Training grounds:** one unit and the hero, who trains it with XP.
- **Light stone:** gives sight, nobody inside (its data's `sight`, which the placing preview rings).
- **Hut:** only rebuilt on its ruined lot (§3; its data's `rebuilt`).
- **Marketplace:** 3×3, at most one per village, touching a road; outside the walls like
  every building bigger than a tile (the 7×7 village has no room for it). Buying, selling
  through the trader, trade caravans (docs/market-design.md). Pell's trade stall is meant to
  become its campaign form; for now it is still its own building.
- **Campaign-only buildings** (`"campaign": true`: trade stall, guild warehouse, graveyard,
  druids' grove) are placed by their scenario or only where it lists them; they are prebuilt or
  not torn down: docs/scenario-system-design.md and docs/military-design.md §6.

- **Farm output** (`Farm.rate`, `FARM_RATE`): while it has a farmer and no rats. `FARM_RATE`
  times the mean fertility of its nine tiles (`Farm.fertility`, `GroundData.fertility`;
  docs/map-model-design.md §4.1), so grassland grows the full rate and poorer soil less, plus a
  bonus when a tile borders fresh water (`Farm.water_bonus`, `FARM_WATER_BONUS`; only
  `FluidData.fresh` water, a bridge or ford over it included), so *where* the player puts a farm
  matters. Relics and Crop rotation can add more (`relic_bonus("food")`, `adv_bonus("food")`).
  Its panel shows the soil's fertility. It stores up to `FARM_CAPACITY`, which is what rats eat
  and what a farmer lost to a raid costs. One farm on grassland feeds fewer villagers than the
  village has huts, so a full village needs a bonus or a second farm.
- **Watchtower and wall-tower levels** (`data/building_levels/tower.tres`): a builder does the work while the tower
  keeps fighting. Levels add range (and HP, decorations), not new abilities.
- **Barracks levels** (`data/building_levels/barracks.tres`): the level adds benches and turn-out range.
- **Placing** (`Construction.placement_error`, first failing rule wins): every tile must be on the
  map and explored by this village, outside the walls, free of other buildings and objects, and
  buildable terrain (not road, trees, mountains, water, lava, nor a structure such as a
  volcano's own tiles: `MapData.buildable_at`; a kind whose data `needs_soil`, the farm, also
  needs at least `FARM_FERTILE_TILES_MIN` of its tiles on fertile ground, `Farm.soil_error`;
  inside the walls only a 1x1 kind the player orders, so never
  the hut; the marketplace, a `MarketData`, one per village and touching a road). Towers and
  light stones block their tile (their data's `solid`, `Building.is_solid`), so one neighbouring tile must be walkable and
  reachable from the village ("Nobody could get to it"): else a unit could never take its
  post. The price must be affordable. The player can't place a building for free; only the
  start's buildings and ruin restorations skip the checks. The preview is red where the
  building can't go; a farm that can is green, yellow or orange by its soil band
  (`Farm.soil_band`: `FARM_FERTILITY_GOOD`, `FARM_FERTILITY_POOR`; `WorldOverlay.farm_color`),
  so the player sees the yield before building.
- **Cancelling** (command `cancel_site`, `Construction.cancel`): a site's panel has *Cancel*, an
  ordered upgrade *Cancel upgrade*, an ordered repair *Cancel repair*.
  - The refund is the price paid × the share of work still undone, rounded down per resource
    (`Building.cancel_refund`, `refund_share`): all of it before a builder starts, nothing near
    the end, so a cancel is a real choice rather than a free undo. A hut rebuild refunds from
    its half price.
  - The panel says what comes back, or that it is too far along.
  - A cancelled site disappears; a cancelled hut rebuild turns back into a ruin; a cancelled
    upgrade leaves the building at its level.
- **Placing controls** (one building per pick, mouse / touch preview / dragging from the Build
  tab) are in docs/ui-design.md §5 and tested by build_bot.
- **Code:** `Building` (site / complete base, tear-down); `Workplace` → `Larder` (a stock rats
  eat) → `Farm`, `Stall`, `Market`, and `Workplace` → `WorkerCamp`;
  `MilitaryPost` → `Tower` (the wall tower; → `Watchtower`, `TownHall`), `BenchPost` (→ `Barracks` → `Grove`, and `HallBench`), `TrainingGrounds`; `LightStone`, `Hut`, `StaticPiece` (the wall) → `Gate`, all
  in scripts/buildings/. Each kind's data names its class (`BuildingData.script_class`), so a new
  kind is a new data file and no list in code; what a kind is answers questions about it (data
  fields, `is` checks), never its id compared with a quoted name (tests/lint.sh). `Construction` (scripts/systems/construction.gd) validates, places, keeps
  the job queue, handles upgrades, repairs, devastation, rebuilds and tear-downs.

## 8. Tear-down

Lets the player undo a placement (a farm in the wrong spot) and get part of the cost back,
without making building free.

- **Which buildings:** every building whose data allows it (`BuildingData.can_tear_down`), also
  the free starting farm and camp. Huts, walls, gates and wall towers can't be torn down (they
  are the village).
- **Ordering it** (*Tear down*, the last action in the panel; `order_tear_down`) stops the
  building at once: units on it or marching to it walk back to the reserve (downed ones revive
  there); its worker is freed and takes another vacant workplace; an ordered upgrade or repair
  is cancelled and refunded like a cancel (§7).
- **The work:** a builder (or the hero in Build mode) comes as to a site and works a share of the
  build time (`TEARDOWN_TIME_SHARE`). The bar counts down and the building shows see-through.
- **The refund:** `TEARDOWN_REFUND` of the material spent, scaled by the building's HP share, rounded
  down. Material spent is the price plus paid upgrades (`materials_spent`); gold is never
  refunded. A damaged building gives back less, a devastated one nothing (docs/siege-design.md §3),
  so tearing down isn't a way to cash out a wreck.
  - The free starting buildings refund a share of their list price too.
  - A restored ruined watchtower counts its full list price (`materials_spent`), so it refunds
    more than was paid for it: accepted, because restoring is rare and the amount small.
- ***Stop tear-down*** spares it; units stay in the reserve.

## 9. Sight and fog

The fog has three states: unexplored (black), explored (terrain known, enemies hidden), and
under surveillance (clear). The rendering is `FogLayer`; the observers are anything in the
"observers" group. Shared sight radii are constants in config.gd (`BUILDING_SIGHT`, `TOWER_SIGHT_BONUS`,
`UNIT_SIGHT`); a kind with its own (the light stone, the hut, the gate) has it in its data's
`sight`; a manned tower sees a
little beyond its range, so a unit is never shot at from the dark.

- Building sight is measured from the anchor tile (`Building.sight_radius`, `sight_center`), not
  the footprint's edge.
- Every unit of ours outside also **explores** the fog close around it (`UNIT_REVEAL`): villagers,
  the hero, soldiers, summons and caravans, so the map opens up wherever the player's people go.
- Explorers reveal a wider radius (`EXPLORER_REVEAL`).
- Most buildings only **watch**: a farm, camp or hut never turns black land into known land. Three
  explore as well (`Building.explore_radius`), because their job is to look out: a **manned
  tower** explores all it watches (its range plus `TOWER_SIGHT_BONUS`), so its archer never shoots
  into black land nobody can see; a **working light stone** explores what it lights; a **barracks
  with a unit on its benches** explores its turn-out area (`turn_out_range`), so the player
  sees the land the turn-out covers. It doesn't watch that area (only as a building); the units
  watch for themselves once they turn out.
- Placing needs explored land, so a manned tower opens room for the next one further out; that is
  accepted.
- Only explorers and the hero in Explore mode *go looking* for fog.

## 10. Warnings

All are red banners under the top bar, checked a few times a second by the HUD's `Warnings`. Their timing is in
config.gd and counts game seconds; paused time doesn't count. They exist because both situations
are silent failures: nothing visibly breaks, the village just stops progressing or starves.

- **No builder** (`NO_BUILDER_DELAY`, `Warnings.nobody_builds`): shown when something waits in the build
  queue, the village has no builder, and the hero is alive but not in Build mode. While the hero is
  downed it doesn't show (she'll be back). It says what to do.
- **Food shortage** (`STARVATION_WARNING`, `Warnings.food_warning_due`, `Warnings.food_warning_text`): shown
  only in the last seconds before a villager starves (§2a), as a countdown. It sits under the
  builder warning when both show. A tip says what is missing (no working farm; farms but no
  farmer; a farm without a farmer and a farmer without a farm), or nothing when every farm is
  worked (say, farmers kept home by enemies: nothing the player can fix by building).
- **Last stand** (`Warnings.stand_warning_text`): shown for the whole of a town hall's last stand (§3b)
  as a countdown, above the other two; it says when the village can't pay for the repair
  (`Village.stand_unpaid`).

## 11. Villager list and Retire

- **Opening it:** the people button in the top bar (villagers / huts). On top **Rebuild all huts
  (n)** with its cost (§3), then every villager by role (`CivilianData.order`), with what they are
  doing now and their HP when hurt.
- **View** moves the camera to the villager, or to the village centre for those at home.
- **Retire** asks for confirmation. The villager leaves for good; their hut and workplace are free
  again, and nothing is refunded. It exists so a villager with nothing left to do (an explorer
  with all fog seen) doesn't block a hut.
  - The last villager can't retire (`Population.retire_error`), or the village would fall.
  - The campaign's merchant and residents never retire.


## 12. Banners and the village colour

**What.** Every piece of cloth on a village's fortifications and its two civic buildings shows whose
village it is: walls, gates and wall towers (with their front sprites) in every piece material and
level, the watchtower, the town hall and the barracks. In a game with one village (single player,
the campaign, the tutorial, the title backdrop, a co-op lobby with one player) that cloth is
Veliron's crimson; with two or more villages it is each village's colour (`Config.VILLAGE_COLORS`).
This is the hero's rule (`Hero.art_name`), so one test decides both.

**Why.** In co-op the walls of neighbouring villages look alike unless they are of different
materials, and a player scrolling the map can't tell whose tower is whose. Cloth is the classic
heraldic marker and is already on most pieces, so colouring it costs no new shapes on the map. In
single player there is nothing to tell apart, so the cloth is the outpost's own colour everywhere.

**Decisions:**
- **Crimson is the one base colour.** The materials used to colour their banners themselves
  (sandstone and ice blue, granite a tartan check); they don't any more. A material shows in its
  stone, timber and trim, never in the cloth. Granite's banners are plain crimson.
- **Emblems are never tinted** (gold, or the material's metal on ice and the town hall). The gold
  village's banners then carry a faint emblem; accepted, since a second tinted layer for the
  emblem isn't worth it.
- **Cloth only.** Shields (the town hall's at level 3, those of walls at levels 4 and 5) keep the
  material's accent colour. A heraldic shield in the village colour may come with a later redesign
  of levels 4 and 5.
- **Ruins keep their torn crimson rag**, untinted: a ruin is also a neutral map object
  (`watchtower_ruin`). A grey rag may replace it later.
- **Huts get no flag.** A hut is only ever inside a village whose other pieces already carry its
  colour. Nor do pieces whose art has no cloth (level 1 walls of most materials, basalt and wood
  walls, level 1 wall towers, wood wall towers): their gates and other pieces carry it.
- **New cloth:** the barracks shows its back hut's pennant from level 1 (smaller at level 1), and
  the town hall gets a small pennant on its ridge at level 1. The barracks pennant is drawn before
  any other banner change.
- **Outside the live map:** the placement preview, the build dock and the library show the
  viewer's own colour (crimson when opened from the title), the stats screen's "Deadliest tower"
  its village's colour, the map editor crimson (its village slots have no colour).

**How (a tint overlay).** The art isn't drawn once per colour, as the co-op hero and carts are:
the pieces have about 150 sprites, and eight coloured copies of each would roughly double the
art and add tens of MB to every export. Recolouring the SVG at load was also rejected: exports
carry only the imported textures, rasterising at runtime stalls the threadless web build, and the
crimson codes are shared with details that aren't cloth.
- **Generator.** Cloth is drawn only through the banner helper in `tools/art/core.py`, which marks
  it. `Art.save()` writes each sprite that has cloth twice: the sprite itself with crimson cloth, and
  a companion `<name>_flag` with the same viewBox (so the same size and anchor) holding only the
  cloth in shades of grey: the main face white, the folds the same darker share the hero's cape uses. An SVG
  mask hides every part of the cloth that something drawn after it covers (a merlon, a torch, the
  level 4 and 5 `fort_marks`), so the companion never paints over what stands in front of the cloth.
  The manifest marks such a sprite (`"flag"`). A redesign of any level keeps this for free as long
  as its cloth goes through the helper (`Art.cloth`; `hanging_banner` uses it). The generator stops
  when a companion doesn't line up with its sprite and removes one whose sprite lost its cloth.
- **Runtime.** `Art.apply` takes an optional tint. With one, and when the art has a companion,
  the sprite gets a child sprite holding the companion with `modulate` set to the tint; without
  one, that child is hidden. `modulate` multiplies, so white gives the village colour exactly,
  the grey folds a darker shade of it, and the black outline stays black. Being a child, it is drawn
  right after its sprite (before a tower's unit and front sprite), inherits the sprite's damage
  flash, fog and visibility, and follows every art swap (an upgrade, devastation: a ruin has no
  companion, so it hides). The hit flash flashes the cloth too. A building asks its village for its
  banner tint (`Building.banner_tint`, `Village.banner_tint`): none with one village. UI icons
  (`TextureRect`) get the same through `Art.tint_rect`.
- **Where it can go wrong.** A place that forgets the tint shows crimson, which still looks right;
  a pixel of crimson may show at the cloth's soft edge, under the black outline.

**Tests.** coop_bot checks that every piece with cloth flies its village's colour, and so do the
placement preview and the build dock (`banner_flags` in tests/bot_base.gd); sim_bot that a
single-player building flies none. A ui-screenshots pass shows every
one of the nine colours (crimson and the eight village colours) at least once, over every
material at levels 1 to 5, and compares sampled cloth pixels with the expected colour; the same
shots show any cloth drawn over what should cover it.
