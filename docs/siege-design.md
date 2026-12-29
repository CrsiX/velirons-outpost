# Veliron's Outpost: building HP and sieges (design)

Status: **built; describes the current code**. Tested by tests/siege_bot.gd.
Scope: why buildings have HP, devastation, repairs, gate and wall levels, and how enemies
break into a village. Every number lives in the buildings' data (`data/buildings/`: HP per
level, prices, also the pieces'; upgrade levels in `data/building_levels/`), in
`scripts/core/config.gd` (`REPAIR_SHARE`, `REPAIR_TIME_SHARE`, the `SIEGE_*` constants, each enemy's
`siege` and `entry`); the mechanics are in `scripts/systems/siege.gd`. The village is in
docs/village-design.md, enemies in docs/enemies-design.md.

## 1. Summary

- **Every building has HP**, huts too (a hut is all-or-nothing: one blow burns it).
- **Damage stays.** Buildings never heal on their own, so a siege has lasting cost: the
  player must spend building material and builder time afterwards. This ties raids to the
  material economy instead of only to huts and lives.
- **At 0 HP a building is devastated:** a ruin that does nothing until repaired.
- **Enemies break in.** Walls and gates hold them back; an intact gate is no longer the end
  of an enemy's road. Once inside, an enemy burns a hut or goes for the town hall (§5.3).
- **Flyers** ignore walls; rats and thieves slip through a gate after a short hold, so a
  wall is never an answer to them.
- **Gates and walls** upgrade like towers, so the player can decide where the village is
  strong.

## 2. HP

A kind's data (`BuildingData.hp`) gives its max HP per level (index = level − 1).

- A finished building starts at full HP; construction sites have none and take no damage.
- **Upgrades** raise the max HP and add the difference to current HP, so a damaged piece
  keeps the HP it was missing: an upgrade is not a free repair. A devastated building, or
  one being repaired, can't be upgraded.
- **Damage:** by category, through the building's defence class (§2b); the title backdrop's
  buildings take none.

## 2b. Defence classes

Since more enemies are going to hit with categories other than melee (the Legion's arrows, the
spider mother's poison), buildings take damage by category. To keep that readable, there are
no per-building resist tables, only three **defence classes**, each with one `Resistances` in
its data file (`data/defense_classes/`), shown in the library's Damage tab:

- **Stone defence:** walls, gates and wall towers of every material except wood (ice is stone
  with other art), watchtowers, light stones. Projectiles do half: arrows don't break stone.
- **Wood defence:** walls, gates and wall towers of wood, barracks, training grounds. As stone,
  but fire does more: this is what makes a palisade outpost (scenarios) a different fight.
- **Civilian:** every other building (huts, farms, worker camps, warehouses, stalls, church,
  graveyard, grove, ...). Normal damage.
- **Poison does nothing to any building.** A poisoner threatens people, not walls (enemies
  §4a).
- **Who decides:** a building kind names its class in its data (`defense`); walls, gates
  and wall towers take theirs from their material (§2a, its `defense` in `data/piece_materials/`), because a village's
  pieces share one kind each (`Building.defense`). The druids' grove is a barracks, so wood.
- **The factor multiplies the blow's `siege` factor.** `siege` is how good the enemy is at
  breaking things, the class is what the building is made of; they are independent.
- **Huts** still burn on any blow, but only one that does damage after the factor: a poison
  blow does nothing to a hut. Raids are not blows: an enemy that gets in burns a hut whatever
  it deals. The kinds that never burn huts (spiderlings, small slimes' `raid_chance`) keep their
  rules.
- **Hits on a tower land on the tower**, not on the unit inside.
- Units, the hero and villagers have no class: they take every category ×1.

## 2a. Materials of walls, gates and wall towers

Every wall, gate and wall tower is made of one material (`Building.made_of`, from the map's
village layout; `data/piece_materials/`, `Building.material`). Materials are mostly about identity: a Highlands
village should look like a Highlands village.

- Stone, sandstone, basalt, limestone, granite and ice are alike in play. Wood is the one with a
  gameplay meaning: an improvised palisade for forward outposts, cheaper and weaker by one
  factor that scales HP, price, upgrade costs and build / repair / upgrade times together
  (`BuildingData.material_scaled`, `PieceMaterialData.scaled_cost`), so it stays internally consistent
  instead of needing its own tables. Its town hall is the Field Command, a tent
  (docs/village-design.md §3a), the same in play.
- Each material has its own art for every level and its ruin; the name is the stone name
  with a prefix (`PieceMaterialData.art_name`). Look descriptions live in `tools/art/village/` (a module per material).
- Huts have a material for their look only; the factor never touches them. The generator
  gives a village's huts its material, the editor can paint each. A scenario's special
  homes (`Hut.look`) keep their own art.
- **Where it comes from:** the generator gives a village one material by map type
  (its `piece_material`, `data/map_types/`), never mixed. Ice (no map type of its own yet), wood and mixed
  villages come only from map files (docs/map-editor-design.md §4); older files get their map
  type's material. Watchtowers have none.

## 3. Devastation

At 0 HP the building is **devastated** (`Building.devastated`). It is logged as Important
and a toast says so.

- **What stops** (`Building.working()` is false): stationed or marching units walk back to
  the reserve (as on tear-down), its worker is freed, rats leave a devastated farm, an
  ordered upgrade is cancelled and refunded, and its sight is gone (a devastated gate keeps
  no watch). "Does its job" is always `working()`, never `complete`.
- **Its look:** the piece's ruin art; the ruined watchtower for watchtowers; other kinds are
  drawn darkened with rubble.
- **Walls, wall towers, watchtowers and light stones** stop blocking their tile, so
  villagers (and enemies, §5) can walk through a broken wall.
- **Huts** keep their own ruin: any enemy reaching an intact hut burns it, and whoever lives
  there dies.
- **Tear-down** works on a devastated building too; its refund scales with the HP share, so
  a devastated building gives nothing back. Tearing down a wreck must not be a way to
  launder damage into material.

## 4. Repairs and upgrades

- **Repair** is an order in the building's panel (`repair` command,
  `Construction.order_repair`), not offered under construction, upgrade or tear-down, or at
  full HP.
- **Cost:** building material only, never gold: gold buys the army, material is the village's
  fabric. It is a share (`REPAIR_SHARE`) of the material spent on the building (price plus
  paid upgrades) times the missing HP share, rounded up. Repair is deliberately cheaper than
  rebuilding, but a devastated building still costs real material.
- **Time:** scaled by the missing share (`REPAIR_TIME_SHARE`); a builder walks over as to a
  site. The building gets back the HP paid for. Damage taken during a repair isn't added to
  it: order another afterwards (no moving target).
- **Cancelling** refunds like a site.
- **The village pieces were never bought**, so their data gives them a price (and build
  time) for the repair formula; a restored ruin counts its full list price.
- **Huts** are repaired all or nothing (*Rebuild*, half the price); *Rebuild all huts* queues
  every ruin.
- **The ruined watchtower** (docs/world-objects-design.md §9.5) is claimed by the hero; *Restore*
  turns it into a devastated watchtower of the claimer and orders its repair at once, for
  half a watchtower's price: cheaper than building new, as the reward for claiming it.
- **Gate and wall levels** (`data/building_levels/gate.tres`, `wall.tres`): for material and a builder's time,
  like towers; the levels above the first few need the Fortifications advancements
  (docs/advancements-design.md §6, `Village.max_piece_level`). They only add HP and look. Wall towers use the towers' levels (`data/building_levels/tower.tres`) and also gain HP.

## 5. Enemies at the village

### 5.1 How an enemy gets in

Each enemy kind has an `entry` (`EnemyData.Entry`):

- **`SIEGE`** (default for anything walking): it breaks in (§5.2).
- **`SLIP`** (rats and thieves): stays on its road to the gate; an intact gate holds it
  briefly (`SIEGE_SLIP_TIME`), then it passes unharmed and does what it always did at a
  gate. The hold keeps a gate meaningful without making small raiders chew through walls
  (which would also make thieves and rats an HP sponge instead of a nuisance). A devastated
  gate doesn't hold it.
- **Flyers** (`"flying"`) keep to the roads until close, then fly over to the nearest hut.
  A vampire bat still turns back at a gate (docs/enemies-design.md).
- **Water-bound monsters** never come ashore and don't break in.
- **A held wall loses no hut to ground enemies** (docs/enemies-design.md §9).
  Whatever gets in without a breach (rats, thieves, a ghost) burns nothing; a gate is never
  open to enemies; only flyers (the gargoyle) burn a hut over intact walls.

### 5.2 The siege field

`Siege` (one per village, rebuilt on demand) is a 4-connected Dijkstra field over the village
and a band (`SIEGE_APPROACH`) round its pieces, towards the **village centre** (the path
crossing, docs/village-design.md §3.1; a village without a free centre, from an odd map file:
towards its intact huts). Inside the walls the enemy picks its own target (§5.3). The guild
warehouse is never a target (only thieves go for it, docs/scenarios-4-6-design.md).

- **Costs:** open ground is cheap; a ruined hut, or a devastated or unfinished piece, counts as
  ground; an intact gate, wall or wall tower costs a detour proportional to its HP
  (`SIEGE_HP_PER_STEP`); what an enemy can't walk on is out.
- **Which pieces are barriers** is their data's `barrier` (`data/buildings/`): such a building
  carries a `BarrierPart` (`Building.barrier`), which the field, the raiders' choice of target,
  feather boots, Murder holes and the "under attack" toast go by. A component rather than a
  base class, because the wall tower is a `Tower`; the gate is a `Gate`, the wall the plain
  `StaticPiece`, and whether a piece blocks villagers is its data's `solid`.
- **Why a cost field instead of "attack the gate":** enemies should take the cheapest way in
  *as the player built it*. A level 1 gate is weaker than the walls beside it, so it draws
  them; upgrading it sends them to a wall instead, if the detour is shorter than the HP
  difference; a devastated wall pulls them round an intact gate. A damaged piece gets cheaper
  as it loses HP, so they keep at the weakest. Upgrades and repairs therefore shape where
  the fight happens.
- Movement is 4-connected on purpose: a devastated corner tower leads nowhere while both
  its walls stand, because the hut beside it is only diagonal.
- **Flyers** use the same field with every tile as ground.
- **Rebuilding:** marked stale whenever anything it depends on changes, rebuilt when next
  needed, rate-limited (`SIEGE_REBUILD_INTERVAL`) except at once after a devastation or
  repair, so the player sees the effect of a fix immediately.

### 5.3 An enemy breaking in

- **Leaving the road:** an enemy follows its road until it is within `SIEGE_APPROACH` of the
  village's pieces on a tile the field reaches, then is *sieging* (`Enemy.is_sieging`) and
  follows the field.
- **At a barrier** it stops and attacks it (`EnemySiege.breach`):
  - **Fighting comes first.** Its behaviour still picks melee foes first; a barrier is the
    least important target. Shot at by a tower, a goblin keeps hitting the gate; walked up to
    by a shield bearer, it turns and fights. Defenders in front of a wall are thus worth
    something.
  - **Blows:** `damage` × the kind's `siege` factor; a witch casts at it instead, when
    nothing better is in range.
  - **Changing its mind:** it rescans periodically but leaves its barrier only for a way
    clearly cheaper (`SIEGE_SWITCH_MARGIN`), so it doesn't run back and forth.
- **Enemies that can't hurt a barrier** (`siege` 0: necromancer, siren, spider mother, snake)
  lurk outside the walls until a breach, and leave once only those who can't get in are left
  (docs/enemies-design.md §9, `Config.LURK_*`): a held wall really holds, and a wave can't stall
  at a gate nobody guards. They follow the "open" layer of the field, in which intact
  barriers block (`Siege.open_way`, `open_next_step`).
- **A road that ends short of the village:** the enemy starts its siege (or lurks) from there,
  walking to the nearest tile of the field first (`Siege.field_entry`). If it can't go on at all
  it leaves, logged at Important with the full state at Debug (`Enemy._log_unbroken_entry`);
  it never burns a hut it didn't reach.
- **Inside** (`EnemySiege._raid_tick`, on its first tile inside the walls), an enemy whose raid is
  "burn" picks its target by a **coin flip**, which spreads a breach over several targets at once:
  - **Targets:** huts, the town hall, and buildings standing inside the walls (watchtower, light
    stone, camp). Never wall pieces from the inside. Only kinds that can hurt buildings (`siege` >
    0) go for anything but huts.
  - **The roll** (`EnemySiege._pick_raid_target`): whenever it needs a target it takes the **nearest
    intact hut** and the **nearest other target** and flips between them (`SIEGE_RAID_HUT_WEIGHT`,
    starting even). With only one kind left there is no roll. It keeps its target until that is
    burnt, devastated or torn down; with nothing left it waits inside for the defenders. A building
    it walks up to and hits from a tile beside it, like a wall.
  - **Burning a hut** ends its raid: it is gone, as now (whoever lives there dies). **The enemy
    whose blow devastates the town hall** is gone too, and the last stand starts
    (docs/village-design.md §3b). **Devastating any other building** is no raid: it rolls again
    and goes on. A watchtower must not be a sponge that sends attackers home; a devastated one
    sends its unit to the reserve (§3).
  - **Order with `raid_chance`:** `raid_chance` comes first and decides *whether* it raids, once,
    on getting in (a small slime that fails melts away at once; a spiderling never raids). Only
    a raider flips the coin, each time it needs a target; `raid_chance` is never rolled again.
  - **Not for the special raiders:** rats (food), thieves (gold, trade caravans), wolves and
    snakes (one villager in a hut: they get in at once and maul) and ghosts (their one villager)
    keep their own rules.
  - **Randomness:** the coin and `Game.raid_roll` share one source seeded from the map's seed
    (`Game.raid_rng`), so bot runs repeat. Only the host rolls, so co-op is fine.
  - **Balance:** breaches burn fewer huts than today, as part of a group spends itself on big HP
    pools; the balance sweep after the layout change checks it.
- **While any enemy is inside** (`Siege.breached(village)`), villagers walking in there are
  exposed; at home they stay safe. A breach is therefore a real escalation, not just a
  cosmetic one. A faded ghost inside doesn't count, a solid one does
  (docs/enemies-design.md §10.13): what can't be seen can't be run from.
- **Remaining distance** (`Enemy.remaining()`, what units use to find the most dangerous enemy):
  the distance to the village centre (for one still on its road, the road to the gate plus the
  way in), so an enemy inside comes before one at a gate (docs/military-design.md §6a).
- **Spatial magic** throws a sieging enemy back up the field, away from the huts.
- **Co-op:** each village has its own field; an enemy whose village falls turns to another
  and leaves its siege.

### 5.4 Who attacks barriers

Per kind, `entry` and `siege` in the kind's file (`data/enemies/<id>.tres`) decide: walking melee kinds break in;
the witch casts at barriers; necromancer, siren, spider mother and snake lurk until a breach,
then go in (docs/enemies-design.md §9); gargoyles fly over; rats and thieves slip; leviathan
and octopus stay in the water. Raised enemies keep their kind's values.

With the advancement Murder holes a standing barrier (wall, gate or wall tower) may strike back
at a melee blow, costing the attacker a share of its max HP (`BarrierPart.strike_back`;
docs/advancements-design.md §6). Wall towers strike back too: they are part of the ring, and
enemies hack them like the walls beside them. An octopus smashing a wall with an arm is a melee blow too.

### 5.5 Other buildings

Farms, camps, light stones, barracks, training grounds and watchtowers can be devastated the
same way, but no enemy goes for them yet (thieves and the guild warehouse aside), except the
octopus (an arm with nobody in reach smashes a building within reach) and the wrathwood (its camp,
a tower that shot it, and swing-by blows: docs/enemies-design.md §10.10). This is the hook for
scenario tactics later.

### 5.6 The town hall

- **HP and defence:** HP per level (`data/buildings/town_hall.tres`); its defence class and HP
  follow the village's piece material like the walls' (stone, wood for the Field Command) (§2a, `material_scaled`, docs/village-design.md
  §3a). Its repair price and time are its data's `cost` and `build_time` (it was never bought). Like a hut it never
  blocks its tiles: villagers go in and out, and the corner tower behind it can always be
  reached across it, even with trees right outside the walls.
- **A raid target:** an enemy inside picks it by the coin flip (§5.3) as "the nearest other
  target" and hits it like a wall; the enemy whose blow devastates it is gone, as after
  burning a hut.
- **At 0 HP** it is devastated like any building, and the village's last stand starts
  (docs/village-design.md §3b): the repair has to bring it back to full HP before the
  countdown ends. An ownerless village's hall is a ruin with no last stand
  (docs/map-editor-design.md §8.2).
- **Heavy siege enemies** (a `siege` factor above 1, the Legion's heavy kinds) pick the town
  hall like any other raid target and deal their extra damage to it. They are meant as a real
  danger to the last stand: kill them before they reach the hall.

## 6. The hero

In Protect mode she watches the whole wall ring, not just the gates, so a breach anywhere
draws her. Enemies inside the walls come first, then the nearest, a group a little before a lone
one (docs/hero-design.md §4.1). In
Build mode she repairs like a builder.

## 7. UI

- A damaged building shows a thin HP bar (colour by share); a full or devastated one none.
- Every panel has an HP line; damaged buildings offer *Repair (+cost)* and, while repairing,
  progress and *Cancel repair*; a devastated building's title says so. Gates and walls have
  panels with level, HP, upgrade and repair.
- Log: devastation Important; repairs and level-ups Info; repair orders Debug. The first
  blow at a village piece per wave toasts a warning, so the player looks up.
- The library lists HP per level, gates and walls get their own entries; statistics count
  buildings devastated, repairs done and HP damage taken (repair material under Economy,
  purpose "repairs").

## 8. Saving and co-op

- **Saving:** a save holds each building's HP, `devastated`, level and repair state
  (see `SaveGame.capture`).
- **Co-op:** clients get HP, devastation and repair progress in the building snapshots.
