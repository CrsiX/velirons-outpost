# Glossary

Game terms as used in code, docs and tests. One line each, no numbers (the code has them: a table's in `data/<table>/`, a single value in `scripts/core/config.gd`).

An entry says what the word means, how it differs from the words it could be confused with, its code symbol, and the doc to read. What the thing *does* (when, how much, its exceptions, levels and effects) is behaviour: it goes in the doc named at the end of the line, never here.

## Village and economy
- **Outpost / village**: the walled block of huts, walls, gates, wall towers and (usually) the town hall a player runs. `village-design.md`
- **Village centre**: the path crossing in the middle of the village, where enemies head and what "nearest" in targeting measures from. Never a building. `village-design.md`
- **Standing / fallen**: whether a village is still in the game (it has a villager and its town hall, if any, hasn't fallen) or not. `village-design.md`
- **Hut**: a home for one villager. A burned hut is a **ruin**. `village-design.md` §3
- **Wall tower / watchtower**: towers hold one military unit. Wall towers are part of the village walls; watchtowers are built outside. In code every tower is a `Tower` (the town hall too); the wall tower is the plain `Tower` (with a `BarrierPart`), the watchtower a `Watchtower`, so "the player's towers" is `is Watchtower`.
- **Village piece**: a gate, wall, wall tower or town hall: placed by the map, never bought (`BuildingData.piece`). `siege-design.md`
- **Barrier**: a gate, wall or wall tower: the village's defence ring (not the town hall, though it is a village piece). In code a building whose data says `barrier`, carrying a `BarrierPart`. `siege-design.md`
- **Piece material**: what a village's pieces are built of (stone, sandstone, basalt, limestone, granite, ice, wood). Not "art style". `siege-design.md`
- **Village colour**: the colour a co-op player picks in the lobby, worn by their hero, carts and banners. `village-design.md` §12
- **Post**: a slot a military unit can be stationed in (tower, training grounds). Its **post kind** (`MilitaryPost.post_kind`: tower, barracks, grove) is what a unit's `MilitaryData.posts` lists (`MilitaryUnit.fits`). **Bench**: a bench post's slot. **Reserve**: where bought or withdrawn units wait at home.
- **Bench post**: a post whose units sit on benches and sortie: the barracks (the druids' grove is one) and the town hall's bench. In code `BenchPost`; "the barracks the player builds" is `is Barracks`. `military-design.md` §5
- **Sortie**: a bench post's units turning out to fight when enemies come in range. `military-design.md` §5
- **Downed**: a unit or the hero at 0 HP, out until it revives; not dead. A ghoul's body can be downed too. `military-design.md` §4, `enemies-design.md` §10.17
- **Regen / heal**: *regen* is getting HP back on your own while resting; *heal* is HP given by someone else (a healing mage, an item). Players only ever see "heal". `village-design.md`, `military-design.md`
- **Fleeing / recovering**: a villager *flees* from an enemy near by; a villager *recovers* (goes home to regen) after a hard hit. Not an enemy's *retreat* (`Enemy.is_retreating`). `village-design.md`
- **Devastated**: a building at 0 HP, showing its ruin until repaired. "Does its job" is `working()`. `siege-design.md`
- **Larder**: a building with a stock rats eat (farm, stall, marketplace). Not the warehouse.
- **Build queue**: how builders (and the hero in Build mode) choose the next job; a **bucket** (`BuildBucket`) is one rank of it, by job and building kind. `village-design.md`
- **Builder crew**: the builders (and the hero) working one site together (`Building.builder_crew`). `village-design.md`
- **Tear down**: a builder dismantling a building outside the walls for a partial refund. `village-design.md`
- **Villager**: anyone in a village who is neither the hero nor in the army: the civilian roles and the named campaign villagers. In code, `Civilian`.
- **Gatherer / forester / farmer / builder / explorer / miner / trader**: civilian roles. **Merchant** (Pell), **guild master, resident**: named campaign villagers who can't be recruited.
- **Marketplace**: the trading building (`Market`). **Buying stock**: what the guild offers there; **for-sale pile**: what the village has put up for sale. Pell's stall is a separate campaign building for now. `market-design.md`
- **Emergency trading**: buying food or building material with gold from the top bar's counters, with no marketplace. `village-design.md` §2
- **Trader**: the villager who works a marketplace. `market-design.md`
- **Asking price**: what a seller in co-op asks for an item or relic. `market-design.md` §8
- **Town hall**: a village's one central building, placed by the map: the hero's home, research and the armoury. Some campaign maps have none. `village-design.md` §3a
- **Last stand**: the countdown after a town hall is devastated, before the village falls. `village-design.md` §3b
- **Salvage**: the cargo of a robbed or destroyed trade caravan, left on the map. `market-design.md`
- **The guild**: the Silver Thread Guild as the outside trade partner, selling through a marketplace's buying stock and buying at the map edge. **Guild tax**: its share of a sale. Not **Merchant** (Pell). `market-design.md`
- **Order book**: co-op trade between players' marketplaces, ahead of the guild. `market-design.md`
- **Caravan**: a cart. A **help caravan** carries help between co-op villages; a **trade caravan** carries a marketplace's goods to a buyer or the map edge, or brings stock in; in the campaign, a scripted guild cart. `market-design.md`
- **Hunger / starvation**: the village's state while its food is at 0. `village-design.md` §2a

## Combat
- **Damage category**: melee, projectile, magical, fire, holy, poison, pure or death (`Damage.Category`). `enemies-design.md`
- **Resources**: gold, food and (building) material (`Economy.Res`); a **cost** is an amount of each (`Cost`). `village-design.md` §2
- **Resistances**: what something takes of each damage category, a factor per category. `enemies-design.md` §3
- **Poison**: a damage category dealt as a dose over time. `enemies-design.md` §4
- **Enemy family**: The Horde, Beasts, Undead, Aquatic, Humans, Aberrations; a description of what may come, never a number. `enemies-design.md` §5
- **Defence class**: stone defence, wood defence or civilian; how a building takes each damage category. `siege-design.md` §2b
- **Specialisation (branch)**: a base unit turning into a specialised kind. `military-design.md`
- **Splash**: the fire mage's fireball hitting the enemies around its target too. `military-design.md`
- **Summon / elemental**: units a summoner creates (earth, fire, thornlings). `military-design.md`
- **Better targeting / manual targeting**: two exclusive advancements; one rule per unit kind for every tower, or a targeting switch per tower. `advancements-design.md`
- **Camouflaged carts**: an advancement hiding a village's trade caravans from most enemies. `advancements-design.md`
- **Drill**: advancements that make a unit's level-ups cheaper. `advancements-design.md`
- **Aura**: a High Priest's buff to the units around it. **War cry**: the Warrior's haste shout. `acolyte-design.md`, `military-design.md`
- **Holy / unholy**: holy is the acolyte line's damage; unholy are skeletons, ghouls, ghosts, necromancers, vampires and anything raised or undead. An enemy that isn't is "not unholy", never "living" (slimes, gargoyles and the Dread Legion are not unholy). `acolyte-design.md`
- **Death Priest**: the acolyte's dark specialisation; its **Death Ray** is its beam of death damage. `acolyte-design.md`
- **Raised / undead**: raised is an enemy a necromancer brings back; it is unholy and drains away (crumbles). In code "undead" (`Enemy.is_undead`) is only what was undead from the start, a raised spider mother's eggs and their spiderlings: unholy too, but no drain (`Enemy.Undeath`). `enemies-design.md` §10.7, §10.9
- **Held wall / lurking / leftovers**: a village whose walls still keep ground enemies out; enemies roaming outside it (lurking); and those that give up and leave. `enemies-design.md` §9
- **Siege field**: the cost field enemies near a village follow to its cheapest way in. **Breached**: an enemy is inside. **Slip**: a rat or thief getting through a gate without breaking it. `siege-design.md`
- **Mount / rider / charge / circling**: mounted enemies, their riders, their charge and their riding around the village. `enemies-design.md`
- **Dive**: a water monster going under on deep water (`EnemyWater.state`). `aquatic-design.md`
- **Component (enemy)**: a child `Node` of an `Enemy` for a concern several kinds share (`EnemySiege`, `EnemyWater`, ...). **Behaviour** is the kind's own script and its one-kind state (`EnemyData.behavior`), not a component. `enemies-design.md` §13
- **Course**: what an enemy is doing about its road and village (`Enemy.Course`): on its road, breaking in, lurking, retreating or leaving. **Undeath**: whether it is raised, undead from the start or neither (`Enemy.Undeath`). `enemies-design.md` §9, §13
- **Wave**: a batch of enemies. **Wild** enemies (camp guards, wrathwood) belong to no wave. `enemies-design.md`
- **Wrathwood**: a tree that wakes up when a forester chops it. **Vulture**: carrion birds drawn by corpses left lying. **Fallen**: the campaign's corpses on the battlefield. `enemies-design.md`
- **Kill gold / corpse gold**: the two payments for a kill: kill gold the moment the enemy dies, to the village that killed it; corpse gold (with food) when its corpse is brought home. `advancements-design.md`
- **Ghost**: a spirit hunting one villager. **Faded / solid**: unseen and untouchable, or targetable; **revealed**: made solid. **Lurk**: waiting faded while its target hides at home. `enemies-design.md`

## World
- **Fog of war**: unexplored (black), explored (darkened), under surveillance (clear).
- **Map object**: treasure, monster camp, unit-unlock site, ruined watchtower, mine, monster lair; hidden until found. `world-objects-design.md`
- **Placement, near clause**: where a map object kind may stand: its grounds, levels and near clauses (all must hold, each one of several fixed surroundings such as a mountain foot or the sea), `ObjectPlacement`. `map-model-design.md §14.1`
- **Item**: a single thing a village has, sells or trades: equipment or a relic, never both. `items-design.md`
- **Relic**: an item that works just by the village having it, never worn; village-wide or map-wide. `Relics`, `items-design.md` §7
- **Rumour** (tactical map): a "?" over a place the village hasn't found yet, shown by the Cartographer's chart; also the log line about an unlock site not found yet. `items-design.md` §7
- **Deed**: something done in the current game (kills by one unit kind, goods sold at the marketplace) that an advancement may need. `advancements-design.md`
- **Advancement**: a lasting upgrade researched at the town hall during one game. `advancements-design.md`
- **Advancement category**: Arms, Stronghold, Hearth or Frontier; only a grouping (a tab in the research dialog, the tint of its badge), never a rule. `advancements-design.md` §8
- **Lair**: a map object that wakes and becomes a spawn point. `world-objects-design.md` §9.6
- **Spawn / water spawn**: where enemies enter at the map edge or from deep water.
- **Slice**: a co-op village's part of the map. **Ownerless village**: a village on a map file nobody plays; it is ruins.
- **Map type / zone**: Temperate, Highlands, Coast, Desert, Volcanic, Frozen (not in random yet) or Random; zones are pine forest, oak woods, meadow, heath, steppe, swamp, ash land, city.
- **Legacy map**: a map in the old fields (terrain, zones, props, ...) that the generator, map files of format 1-8, the map editor and the map tools work on; a game plays only a plain `MapData` made from it. `LegacyMap`, `LegacyMap.to_map`, `map-model-design.md` §15.2.
- **Ground type**: what a tile is made of (sand, grassland, ...), under whatever covers it; a fluid tile keeps it as its bed. `GroundData` (`data/grounds/`), `map-model-design.md` §4 (the game reads it and draws the map from it; the generator and the map editor still make a legacy map's old fields it is filled from).
- **Fertility**: a ground type's factor for farming; a farm yields by its tiles' mean. `GroundData.fertility` (`data/grounds/`), `Farm.fertility`, `map-model-design.md` §4.1.
- **Soil band**: good, fair or poor, a farm spot's mean fertility; the farm's placing highlight and what the free start farm prefers. `Farm.soil_band`, `village-design.md`.
- **Fluid**: water, salt water, sulfur water, hot spring, lava or tar, lying on a tile's ground at one of two depths (shallow, deep); **fresh water** is the plain water kind; **water** means fresh or salt water. `FluidData` (`data/fluids/`), `map-model-design.md` §6 (the game reads it and draws the map from it; the generator and the map editor still make a legacy map's old fields it is filled from).
- **Plant**: a tree species (oak, pine, ...) with a tree stage, or a low plant (meadow, scrub, cactus, ...). `PlantData` (`data/plants/`), `map-model-design.md` §5 (the game reads it and draws the map from it; the generator and the map editor still make a legacy map's old fields it is filled from).
- **Tree stage**: sapling, young, grown, ancient, gigantic, felled_gigantic, dead or felled. `PlantData.STAGES`, `map-model-design.md` §5 (the game reads it and draws the map from it).
- **Structure / landmark**: a fixed piece of scenery on one tile or a block of tiles (a city's house, a volcano); neither a building nor a map object. A **landmark** is only a word for a structure of several tiles. `StructureData` (`data/structures/`), `map-model-design.md` §4.2 (the game reads it and draws the map from it; the generator and the map editor still make a legacy map's old fields it is filled from).
- **Decoration**: a small, non-living thing on a tile (a boulder, bones); a look only, not a plant or a map object. `DecorationData` (`data/decorations/`), `map-model-design.md` §5.1 (the game reads it and draws the map from it; the generator and the map editor still make a legacy map's old fields it is filled from).
- **Ford / bridge**: a road's unbroken run over fluid: a ford (waded) where every tile of it may be forded, otherwise a bridge, drawn in the style of the ground at its ends. `MapData.crossing_is_ford`, `MapData.bridge_grounds`, `map-model-design.md` §2.
- **Charred look**: how a ruined house, a stump or a dead or felled tree is drawn on a ground that chars things (ash); a look only, not a kind or a stage. `GroundData.chars`, the kinds' `charred_arts`, `map-model-design.md` §4.2, §5, §5.1 (`MapLooks`).
- **Baked map**: a map saved beforehand for the title backdrop.

## Hero
- **Hero modes**: Protect, Build, Explore, Gather, Train, Rest, Support (co-op). **Attack a camp** is an order that overrides the mode. `hero-design.md`
- **Training grounds**: where the hero in Train mode passes her XP to a stationed unit. `hero-design.md`
- **Equipment / slot**: an item that works only while the hero wears it, in one of her four slots: weapon, armour, accessory, movement. The default items are the plain hero. `items-design.md`
- **Campaign item**: a story item only a scenario gives (`ItemData.campaign`: the First King's Hand), kept in `Village.items`; not equipment, not a relic. `items-design.md` §5
- **Armoury**: the town hall's store of the village's relics and of equipment not worn (`Armoury`). `items-design.md` §4
- **Carrier / glint**: an enemy carrying an item (`Enemy.carried_item`), and the drawn glint that marks it (`ItemDrops.draw_glint`). `items-design.md`
- **Dropped item**: an item lying on the map in a sack (`"equipment"` in a dropped-loot reward). `items-design.md`
- **Pin-proof**: an enemy kind the hero's net never holds (`pin_proof` in its `data/enemies/` file). `items-design.md`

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
- **Movement trace**: the balancing bot's file of every movement decision of one game. `balance-bot-design.md` §9
- **Backdrop**: the live game behind the title menu.
- **Library**: in-game reference pages built from `Config`.
- **Tactical map**: the overview map opened with M.
- **Command category**: what kind of order a command is (`Commands.Category`: build, the villagers' work, calling work off, army, trade, research, hero, game), declared in `Commands.CATEGORIES`. `scenarios-7-9-design.md`
- **Command reply**: the host's answer to a client's numbered command: applied or refused, with what the command returned (the `id` of what it made...). `multiplayer-design.md` §8.3
- **Co-op / host / client**: LAN multiplayer; the host is the game's server process, which runs the only simulation; clients send commands. `multiplayer-design.md`
- **Player**: anyone taking part in a game, playing one village, whether at the host or at a client; the host is not necessarily a player. `multiplayer-design.md`
- **Operator**: a player allowed to run the game itself (lobby settings, start, speed and pause, debug commands on a debug build). `server-design.md`
- **Dedicated server**: a host with no player, started from the command line without a screen. `server-design.md`
- **Management server / control channel**: the service outside the game that starts dedicated servers, and the WebSocket over which each server reports to it and takes its commands. `server-design.md`
- **Control protocol**: the version of the control channel's messages, apart from the game's version and the host–client protocol. `server-design.md` §7.5
- **Server run**: one dedicated-server process; a resumed game is the same game, in a new run. `server-design.md` §7.7
- **Server phase**: where a dedicated server is: setup, lobby, starting, game, ended. `server-design.md` §5
- **Ticket**: a player's one-time, short-lived pass to a dedicated server's game. `server-design.md` §8
- **Close code**: why a connection was refused or ended, from one fixed list shared by every transport. `server-design.md` §6.4
- **Autosave**: the save the game writes itself between waves. `save-design.md`
