# Glossary

Game terms as used in code, docs and tests. One line each, no numbers (the code has them: a table's in `data/<table>/`, a single value in `scripts/core/config.gd`). Longer reasoning is in the doc named at the end of a line.

## Village and economy
- **Outpost / village**: the walled block of huts, walls, gates, wall towers and (usually) the town hall a player runs. `village-design.md`
- **Village centre**: the path crossing in the middle of the village; enemies head for it, "nearest" in targeting means nearest to it, and the hero stands there when idle. Never a building. `village-design.md`
- **Standing / fallen**: a village stands while it has a villager and, if it has a town hall, that hall hasn't fallen; otherwise it has fallen (single player: defeat; co-op: it can stand again). `village-design.md`
- **Hut**: houses exactly one villager; intact huts cap the population (with Hall quarters, the town hall is one more home). A burned hut is a ruin and can be rebuilt.
- **Wall tower / watchtower**: towers hold one military unit. Wall towers are part of the village walls; watchtowers are built outside. In code every tower is a `Tower` (the town hall too); the wall tower is the plain `Tower` (with a `BarrierPart`), the watchtower a `Watchtower`, so "the player's towers" is `is Watchtower`.
- **Village piece**: a gate, wall, wall tower or town hall: placed by the map, never bought (`BuildingData.piece`); its price in its data counts only for repairs. `siege-design.md`
- **Barrier**: a gate, wall or wall tower: the village's defence ring, which enemies must break or slip through (not the town hall, though it is a village piece). In code a building whose data says `barrier`, carrying a `BarrierPart`. `siege-design.md`
- **Piece material**: what a village's walls, gates, wall towers and town hall are built of (stone, sandstone, basalt, limestone, granite, ice, wood); it sets their look and, through its factor, their cost and HP. Huts follow it in look only; watchtowers have one look. Not "art style". `siege-design.md`
- **Village colour**: the colour a co-op player picks in the lobby; their hero, carts, caravans and banner cloth wear it. A game with one village wears Veliron's crimson instead. `multiplayer-design.md`
- **Post**: a slot a military unit can be stationed in (tower, training grounds). Its **post kind** (`MilitaryPost.post_kind`: tower, barracks, grove) is what a unit's `MilitaryData.posts` list (`MilitaryUnit.fits`). **Bench**: a bench post's slot (barracks, the town hall's bench). **Reserve**: where bought or withdrawn units wait at home.
- **Bench post**: a post whose units sit on benches, turn out (sortie) when enemies come in range and heal and revive on their bench: the barracks (the druids' grove is one) and the town hall's bench. In code `BenchPost`; "the barracks the player builds" is `is Barracks`. `military-design.md` §5
- **Sortie**: a bench post's units turning out to fight when enemies come in range.
- **Downed**: at 0 HP a unit or the hero is out until it revives (in the reserve, on its bench, or in the village centre). A ghoul's body is downed while a living ghoul is near it: it twitches and will get up. `enemies-design.md` §10.17
- **Regen / heal**: *regen* is getting HP back on your own while resting (a villager at home, a unit on its bench or in the reserve, the hero at the hall or the centre, an idle summon); *heal* is HP given by someone else (a healing mage, an item). Players only ever see "heal". `village-design.md`, `military-design.md`
- **Fleeing / recovering**: a villager *flees* (evades) from an enemy near by, then goes back to work once it's clear; a villager *recovers* when a damage hit leaves them below a share of their max HP: home, regen to full, then back to work. Not an enemy's *retreat* (`Enemy.is_retreating`). `village-design.md`
- **Devastated**: a building at 0 HP. It does nothing and shows its ruin; repair brings it back. "Does its job" is `working()`. `siege-design.md`
- **Larder**: a building with a stock rats eat (farm, stall, marketplace); meant as food storage, though the stall's stock is goods. Not the warehouse.
- **Build queue**: how builders (and the hero in Build mode) choose the next job; a **bucket** (`BuildBucket`) is one rank of it, by job and building kind. `village-design.md`
- **Builder crew**: the builders (and the hero) working one site together; their work adds up, and a builder joins only if that saves more than its walk. `village-design.md`
- **Tear down**: a builder dismantles a building outside the walls for a partial refund.
- **Villager**: anyone in a village who is neither the hero nor in the army: the civilian roles and the named campaign villagers. In code, `Civilian`.
- **Gatherer / forester / farmer / builder / explorer / miner / trader**: civilian roles. **Merchant** (Pell), **guild master, resident**: named campaign villagers who can't be recruited; Pell keeps the campaign's trade stall.
- **Marketplace**: the trading building (`Market`), one per village by a road; buying works from the guild's **buying stock**, selling from the village's **for-sale pile** needs a trader. Pell's stall is a separate campaign building for now. `market-design.md`
- **Emergency trading**: buying food or building material with gold from the top bar's counters, no marketplace needed; always dearer than a marketplace. `village-design.md`
- **Trader**: the villager who works a marketplace and sells the goods, items and relics put up for sale. `market-design.md`
- **Asking price**: what a seller in co-op asks for an item or relic; the first other player to accept pays it, and at or below the guild's price the guild buys it after a short wait. `market-design.md`
- **Town hall**: a village's one building in its back quarter, placed by the map; every village has one except in campaign scenarios whose map leaves it out (no hall: no last stand, advancements or equipment); the hero's home, research, the armoury (items and relics), with Hall quarters one villager's home; level 2 adds a tower post, level 3 a barracks bench. `village-design.md`
- **Last stand**: the countdown after a town hall is devastated; it must be fully repaired before it runs out or the village falls. `village-design.md`
- **Salvage**: the cargo of a robbed or destroyed trade caravan; a gatherer or the hero carries it back to the marketplace. `market-design.md`
- **The guild**: the Silver Thread Guild as the outside trade partner: it fills a marketplace's buying stock by its caravans and buys what a village sells at the map edge, at its own fixed price, minus the **guild tax** (none between players). Not **Merchant** (Pell). `market-design.md`
- **Order book**: co-op trade; a purchase is filled from other players' goods for sale before the guild's stock. `market-design.md`
- **Caravan**: a cart. In co-op it carries help between villages; in the campaign a scripted guild cart; help caravans wear the sender's colour; a **trade caravan** carries a marketplace's goods to a buyer or the map edge, or brings stock in. `market-design.md`
- **Starvation / hunger**: villagers die one by one while food is out; military units slow down and take more damage.

## Combat
- **Damage category**: melee, projectile, magical, fire, holy, poison, pure or death (`Damage.Category`); enemies resist or are weak to categories. `enemies-design.md`
- **Resources**: gold, food and (building) material (`Economy.Res`); a **cost** is an amount of each (`Cost`). `village-design.md` §2
- **Resistances**: what something takes of each damage category, a factor per category (×1 unless set). `enemies-design.md` §3
- **Poison**: a damage category dealt as a decaying dose over time; buildings, the undead and aberrations are immune. `enemies-design.md` §4
- **Enemy family**: The Horde, Beasts, Undead, Aquatic, Humans, Aberrations; a description of what may come, never a number. `enemies-design.md` §5
- **Defence class**: stone defence, wood defence or civilian; how a building takes each damage category. `siege-design.md` §2b
- **Specialisation (branch)**: a base unit turns into a specialised kind from a minimum level and starts again at level 1. `military-design.md`
- **Splash**: the fire mage's fireball explodes; every other enemy within the splash radius takes a share of the hit's damage. `military-design.md`
- **Summon / elemental**: units a summoner creates (earth, fire, thornlings); they crumble with their summoner.
- **Better targeting / manual targeting**: two exclusive advancements; one rule per unit kind for every tower, or a targeting switch per tower. `advancements-design.md`
- **Camouflaged carts**: an advancement under which only thieves notice a village's own trade caravans; other enemies don't wait for them, block them or target them, though stray splash still hits. `advancements-design.md`
- **Drill**: advancements that make a unit's level-ups (never a specialisation) cheaper in gold and in training XP. `advancements-design.md`
- **Aura**: a High Priest's buff, strongest counts, no stacking. **War cry**: the Warrior's haste shout.
- **Holy / unholy**: holy is the acolyte line's damage; unholy are skeletons, ghouls, ghosts, necromancers, vampires and anything raised or undead. An enemy that isn't is "not unholy", never "living" (slimes, gargoyles and the Dread Legion are not unholy). `acolyte-design.md`
- **Death Priest**: the acolyte's dark specialisation; its **Death Ray**, a steady dark-red and black beam of death damage, can't hurt or target the unholy. `acolyte-design.md`
- **Raised / undead**: raised is an enemy a necromancer brings back; it is unholy and drains away (crumbles). In code "undead" (`Enemy.is_undead`) is only what was undead from the start, a raised spider mother's eggs and their spiderlings: unholy too, but no drain (`Enemy.Undeath`). `enemies-design.md` §10.7, §10.9
- **Held wall / lurking / leftovers**: no ground enemy burns a hut while the walls stand; enemies that can't break in roam outside (lurk) until a breach, or leave. `enemies-design.md` §9
- **Siege field**: the cost field enemies near a village follow to its cheapest way in. **Breached**: an enemy is inside. **Slip**: rats and thieves get through gates unharmed after a delay. `siege-design.md`
- **Mount / rider / charge / circling**: mounted enemies' rules (hits land on the mount first; they circle the village instead of breaking barriers until a breach). `enemies-design.md`
- **Dive**: water monsters going under on deep water, untargetable (`EnemyWater.state`). `aquatic-design.md`
- **Component (enemy)**: a child `Node` of an `Enemy` for a concern several kinds share (`EnemySiege`, `EnemyWater`, `EnemyMount`, `EnemyFlight`, `EnemyStatus`, `EnemyDecay`, `EnemyLegion`; `EnemyLook` is a `RefCounted`), made from the kind's data or on first use, null on enemies that lack it, with no `_process` of its own. **Behaviour** is the kind's own script and its one-kind state (`EnemyData.behavior`), not a component. `enemies-design.md` §13
- **Course**: what an enemy is doing about its road and village (`Enemy.Course`): on its road, breaking in, lurking, retreating or leaving. **Undeath**: whether it is raised, undead from the start or neither (`Enemy.Undeath`). `enemies-design.md` §9, §13
- **Wave**: a batch of enemies; the next one comes a fixed time after the last enemy is gone. **Wild** enemies (camp guards, wrathwood) count for no wave.
- **Wrathwood**: a tree that wakes up when a forester chops it. **Vulture**: carrion birds drawn by corpses left lying. **Fallen**: the campaign's corpses on the battlefield. `enemies-design.md`
- **Kill gold / corpse gold**: a kill pays twice: kill gold the moment the enemy dies, corpse gold (with food) when a gatherer or the hero brings its corpse home. Skilled looting raises the first, Tanning the second (Butchery the food).
- **Ghost**: a spirit hunting one villager, immune to melee and projectiles. **Faded / solid**: unseen and untouchable, or targetable; **revealed**: made solid by a light stone or a High Priest's aura. **Lurk**: waiting faded while its target hides at home. `enemies-design.md`

## World
- **Fog of war**: unexplored (black), explored (darkened), under surveillance (clear). Enemies are only visible when watched.
- **Map object**: treasure, monster camp, unit-unlock site, ruined watchtower, mine, monster lair; hidden until found. `world-objects-design.md`
- **Placement, near clause**: where a map object kind may stand: its grounds, levels and near clauses (all must hold, each one of several fixed surroundings such as a mountain foot or the sea), `ObjectPlacement`. `map-model-design.md §14.1`
- **Item**: a single thing a village has, sells or trades: equipment or a relic, never both. `items-design.md`
- **Relic**: an item whose static effect works just by the village having it, never worn: village-wide (for that village) or map-wide (for everyone while any standing village has one); a second copy adds nothing; relics take room in the armoury. `Relics`, `items-design.md` §7
- **Rumour** (tactical map): a "?" over a place the village hasn't found yet, shown by the Cartographer's chart; also the log line about an unlock site not found yet. `items-design.md` §7
- **Deed**: something done in the current game (kills by one unit kind, goods sold at the marketplace) that an advancement may need. `advancements-design.md`
- **Advancement**: a lasting upgrade researched at the town hall during one game; one village's unless it says it is for all players. Some are exclusive choices that can't be undone. `advancements-design.md`
- **Advancement category**: Arms, Stronghold, Hearth or Frontier; what an advancement improves, only a grouping (a tab in the research dialog, the tint of its badge), never a rule. `advancements-design.md` §8
- **Lair**: wakes late and adds a spawn point; the hero can clear it.
- **Spawn / water spawn**: where enemies enter at the map edge or from deep water.
- **Slice**: a co-op village's part of the map. **Ownerless village**: a village on a map file nobody plays; it is ruins.
- **Map type / zone**: Temperate, Highlands, Coast, Desert, Volcanic, Frozen (not in random yet) or Random; zones are meadow, woods, heath, steppe, swamp, ash land, city.
- **Ground type**: what a tile is made of (sand, grassland, ...), under whatever covers it; a fluid tile keeps it as its bed. `GroundData` (`data/grounds/`), `map-model-design.md` §4 (moving reads it already, the rest of the map not yet).
- **Fertility**: a ground type's factor for farming, from 0 to 1. `GroundData.fertility` (`data/grounds/`), `map-model-design.md` §4.1 (the map does not use it yet).
- **Fluid**: water, salt water, sulfur water, hot spring, lava or tar, lying on a tile's ground at one of two depths (shallow, deep); **fresh water** is the plain water kind; **water** means fresh or salt water. `FluidData` (`data/fluids/`), `map-model-design.md` §6 (moving reads it already, the rest of the map not yet).
- **Plant**: a tree species (oak, pine, ...) with a tree stage, or a low plant (meadow, scrub, cactus, ...), standing only on its listed grounds. `PlantData` (`data/plants/`), `map-model-design.md` §5 (moving reads it already, the rest of the map not yet).
- **Tree stage**: sapling, young, grown, ancient, gigantic, felled_gigantic, dead or felled; a sapling doesn't block the way, the giant stages need a species with giant sizes (the oak). `PlantData.STAGES`, `map-model-design.md` §5 (moving reads it already, the rest of the map not yet).
- **Structure / landmark**: a fixed piece of scenery on one tile or a block of tiles (a city's house, a volcano), with no HP; neither a building nor a map object. A **landmark** is only a word for a structure of several tiles. `StructureData` (`data/structures/`), `map-model-design.md` §4.2 (moving reads whether it blocks already, the rest of the map not yet).
- **Decoration**: a small, non-living, walkable thing on a tile (a boulder, bones); only a look, cleared by a building. `DecorationData` (`data/decorations/`), `map-model-design.md` §5.1 (the map does not use it yet).
- **Ford / bridge**: a road's unbroken run over fluid is a ford (waded, slow as shallow water) only where every tile of it is shallow, on a firm bed (`GroundData.firm_bed`) and not burning; any other road over fluid is a bridge (full speed; water monsters pass under it). `MapData.crossing_is_ford`, `map-model-design.md` §2.
- **Charred look**: how a ruined house, a stump or a dead or felled tree is drawn on a ground that chars things (ash); a look only, not a kind or a stage. `GroundData.chars`, the kinds' `charred_arts`, `map-model-design.md` §4.2, §5, §5.1 (not drawn yet).
- **Baked map**: a map saved beforehand for the title backdrop.

## Hero
- **Hero modes**: Protect, Build, Explore, Gather, Train, Rest, Support (co-op). **Attack a camp** is an order that overrides the mode. `hero-design.md`
- **Training grounds**: where the hero in Train mode passes her XP to a stationed unit.
- **Equipment / slot**: an item that works only while the hero wears it, in one of her four slots: weapon (how she attacks), armour (how she takes hits), accessory (the catch-all slot), movement (how she moves). The default items are the plain hero. `items-design.md`
- **Campaign item**: a story item only a scenario gives (`ItemData.campaign`: the First King's Hand), kept in `Village.items`; never worn, sold, traded or in the armoury. `items-design.md` §5
- **Armoury**: the town hall's store of the village's relics and of equipment not worn (`Armoury`, capped).
- **Carrier / glint**: an enemy carrying an item (`Enemy.carried_item`), marked by a drawn glint (`ItemDrops.draw_glint`; a dropped item's sack glints too); killed, it drops the item in a sack. `items-design.md`
- **Dropped item**: an item lying on the map in a sack (`"equipment"` in a dropped-loot reward) until a gatherer or the hero brings it to the armoury. `items-design.md`
- **Pin-proof**: an enemy kind the hero's net never holds (a boss; `pin_proof` in its `data/enemies/` file). `items-design.md`

## Campaign
- **Scenario**: one campaign level, one file; it has a baseline, waves, cards, objectives, cutscenes. `scenarios-design.md`
- **Card / hint**: the scenario's teaching text top left; a hint may point at something.
- **Journal**: a found page that pauses the game.
- **Prebuilt**: buildings and units a scenario starts with.
- **Brenna**: the hero. **Pell**: the merchant. **Fiona, Lothar, Rhodri, Anselm, Sigmund, Wenna, Lysa, Torben, Halvard, Rurik**: named characters. `story-design.md`
- **Wardline**: the ruined border towers along the north. **Dread Legion**: the campaign's human-led undead army. **Silver Thread Guild**: Pell's neutral merchant guild.
- **Stall, warehouse, graveyard, church, grove**: campaign-only buildings.
- **Trust locks** (scenario 7), **hero lives out** (tent outside the walls), **barred**: scenario rules that limit the player or the hero.

## Tools and tests
- **Bot**: a headless test scene under `tests/`. **Balancing bot**: plays whole games to measure balance. `balance-bot-design.md`
- **Movement trace**: the balancing bot's file of every movement decision (a new path, `Unit.follow`) of one game, with the units that got stuck (halted or replanning). `balance-bot-design.md` §9
- **Backdrop**: the live game behind the title menu.
- **Library**: in-game reference pages built from `Config`.
- **Tactical map**: the overview map opened with M.
- **Command category**: what kind of order a command is (`Commands.Category`: build, the villagers' work, calling work off, army, trade, research, hero, game); every command declares one in `Commands.CATEGORIES`, and a rule such as scenario 7's trust allow-lists categories. `scenarios-7-9-design.md`
- **Co-op / host / client**: LAN multiplayer; the host simulates, clients send commands. `multiplayer-design.md`
- **Autosave**: written after every wave; saves only happen between waves. `save-design.md`
