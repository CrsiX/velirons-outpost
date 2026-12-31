# Map model: levels, layers and map types (design)

**Status: agreed, not built.** Until it is, the map works as
docs/world-design.md and docs/world-terrain-design.md say. This spec says what a map can
consist of; the generator that makes such maps is a second spec, written after this one.
Scope: the model for every map type, the **Desert** in full (§8), the **Volcanic** (§9), the **Coast** (§10), the **Highlands** (§11), the **Frozen** (§12), the **Temperate** (§13), the map
objects of every type (§14) and the map file format (§15).

The numbers below (shares, radii, fertility values) are targets agreed in design. When the model
is built they move into `data/` and `config.gd` as usual, and this doc keeps only the reasons.

## 1. Terms

- **Level**: a tile's height, separate from what covers it.
  - **Mountain** (+2): not walkable, not buildable. Possible on every map type.
  - **Upland** (+1), **plain** (0), **lowland** (-1): walkable and buildable.
  - **Chasm** (-2): a void inside the map. Nobody walks into it or across it except over a
    chasm bridge (§3.4); monsters only come out of one.
- **Slope**: where two neighbouring walkable tiles differ by one level. Walkable and
  buildable on both sides.
- **Cliff**: where two neighbouring tiles differ by more than one level. Nobody walks across;
  flyers do (§3.3).
- **Ground type**: what a tile is made of (sand, grassland, ...). **Barren** means ground
  without plants; it is not a type of its own.
- **Fertility**: a ground type's factor for farming, from 0 to 1.
- **Plant**: a low plant (scrub, meadow, ...) or a tree. **Scrubland** is what dry soil
  densely covered by scrub looks like: a ground and a plant, not a type of its own.
- **Tree stage**: sapling, young, grown, ancient, gigantic, felled_gigantic, dead, felled.
- **Fluid**: water, lava and the like, with a depth. **Fresh water** is the plain water kind.
- **Structure**: a fixed piece of scenery a map puts on one tile or a block of tiles (a city's
  houses, a volcano). It has no HP and does nothing. It is not a **building** (players build
  those) and not a **map object** (those you claim, loot or fight at).
- **Decoration**: a small, non-living, walkable thing on a tile (a boulder, bones). Only a
  look; a building clears it.
- **Variant**: one of several looks of the same ground, plant or structure kind (sand drawn
  three ways). It never changes how the tile behaves.
- **Island**: land connected without crossing any fluid; shallow water separates islands too,
  and a road over fluid doesn't join them. A **home island** is the one a village stands on
  (Coast).
- **Landmark**: a structure of several tiles drawn as one piece, such as a volcano. Only a
  word for the large structures, not a kind of thing of its own (§4.2).
- **Map type**: Temperate, Highlands, Coast, Desert, Volcanic, Frozen.

These go into docs/GLOSSARY.md when the model is built, since the glossary describes the game
as it is.

## 2. Layers

A tile has seven layers instead of today's terrain and zone (a map file also stores each
tile's slice beside them, §15.1; the file calls the decoration layer `decor`). Whether it can be walked on or
built on follows from them.

| Layer | Holds |
|---|---|
| Level | -2 to +2 |
| Ground | exactly one ground type (§4) |
| Plants | nothing, a low plant, or a tree species with its stage (§5) |
| Fluid | nothing, or a kind with a depth (§6) |
| Structure | nothing, or a structure kind (§4.2) |
| Road | yes or no |
| Decoration | nothing, or a decoration kind (§5.1) |

- **Plants, fluid and structure exclude each other**: a tile has at most one of them.
- **A fluid tile keeps its ground** as the bed, seen through shallow fluid. So every tile has a
  ground, and everything drawn by the ground (roads, bridges) works the same on every tile.
- **A road is only yes or no; its look comes from the ground** (a sand track, a cobbled street).
  Road styles vary through the grounds, not a setting of their own.
- **Bridges and fords are road over fluid**, no longer a special case. Over deep fluid a road
  is always a bridge; over shallow fluid it is a ford only where the bed is firm (sand, gravel,
  bare rock) and the fluid isn't lava, a bridge otherwise, so most crossings become bridges. **A crossing is one piece**:
  the road's unbroken run over fluid is a ford only if every tile of it qualifies, otherwise a
  bridge all the way (land, shallow, deep never shows as path, ford, bridge). A bridge may span
  several tiles.
- **Structures** block the way unless their kind says otherwise. A road may share a tile only
  with a one-tile structure that doesn't block (a market stall, a cart); never with a blocking
  structure, never with a structure of several tiles (§15.1).
- **Decorations** never lie on a road, a fluid (water lilies excepted, §5.1), a structure or a tree, but may share a tile
  with a low plant (a boulder in scrub).
- **Variants.** The ground, plants, structure and decoration layers each carry a variant number besides
  their kind, so a tile can be sand variant 2 with a palm variant 1. Each kind's data says how
  many variants it has; a number too high for the kind wraps round, so repainting a tile with
  another kind always leaves a valid look. The variant is only a look. The generator paints
  variants in patches from noise (darker sand in dune valleys), not tile by tile; the editor
  can paint them by hand; the map file stores them. Fluids have no variant: their depth varies
  them. (Today the look is picked from a hash of the tile's position, and maps can't say it.)

**Loading checks every rule.** A map whose tiles break any rule of this model is refused when it
loads (a map file, an edited or a converted map), never fixed or loaded with a warning. That
covers, among others: chasm bridges (§3.4); every fixed piece of several tiles, such as a giant
oak (§5), a structure or a map object, whose tiles must be complete, fit together
and stand on one level where the piece requires it; plants, decorations and structures only on
their listed grounds; plants, fluid and structure excluding each other; a road on a structure
only if it is a one-tile kind that doesn't block; no fluid at +2 or -2; no
plant, decoration or road on a mountain (+2) or a chasm (-2), except a chasm bridge's road
(§3.4); no two road tiles sharing a side across a cliff (levels more than one apart), except
along a chasm bridge; no fluid on ice (§12.3); buildings and map objects wholly on the map, never
two on one tile, buildings only on buildable ground. The generator and
the editor only make maps that pass; the conversion of old maps (§15) must too.

Why layers: today one zone bundles ground, trees and rules, so "scrub on sand" or "a sandy
upland" can't be said. Separate layers give each map type its own mix from shared pieces, and
the rules (what grows where, what can be built) come from the pieces rather than from the type.

## 3. Levels

### 3.1 Looks

- Levels are really raised and lowered on screen. Units move up and down with the ground, and
  buildings stand at their level. The simulation stays on the flat grid.
- Cliffs must be easy to see, since they block the way.
- **A mountain's or chasm's edge is always drawn sheer**, even next to a tile one level away.
  So a slope always means "you can walk here".
- **A chasm is drawn as a void**, not as rock. It may border any level. A chasm tile's ground
  colours its walls: bare rock gives rock walls, ice the Frozen's crevasse walls (a crevasse is
  a chasm on ice).
- A mountain rises as sheer rock with peaks on top, **drawn by its ground**: each ground kind's
  data says whether it has mountain art of its own (heath mountains, snow mountains...). Those
  that do: bare rock, grassland, heath, tundra, snow, ice, cooled lava, molten rock, red earth,
  dry soil, salt flat. Loose grounds have none, and a mountain on one is drawn as bare rock:
  sand, gravel, mud, peat, ash, cinder, river soil, volcanic soil, sulfur crust, cracked
  clay, packed earth, cobbles, flagstones. A mountain counts toward the share of the ground it
  stands on.
- **Lone peaks** (single mountains scattered over the land) are common on the Highlands and
  the Volcanic, rare on the Desert, the Coast and the Frozen, and never on the Temperate.
  Otherwise mountains come as ranges.

### 3.2 What follows from the rule

- Cliffs between walkable tiles only exist where **lowland meets upland**. A mesa with sheer
  sides therefore has lowland at its foot. A plain beside an upland is always a slope.
- **Buildings** of several tiles need all their tiles on one level, the town hall included.
  Only a farm may lie across a slope, each of its tiles drawn on its own level.
- **Villages** may stand on any mix of lowland, plain and upland. There may be no cliff inside
  the 7×7 block, and the town hall's tiles must be on one level. A cliff right outside a wall
  is fine. The town hall is the one mandatory building of several tiles, so the generator
  has to find it level ground.

### 3.3 Moving

- Nobody crosses a chasm except over a chasm bridge (§3.4).
- **Slopes don't change speed**: units walk up and down at their plain speed.
- **Neighbours:** slopes and cliffs lie between tiles that share a side. A diagonal step is
  allowed only where both side steps it cuts past are allowed (as the pathing does today), so
  a diagonal never cuts the corner of a cliff.
- Flyers (vultures, ghosts, the hero in feather boots) cross cliffs. Mountains stay closed to
  all of them, as today.
- **Roads** follow slopes and never cross a cliff, nor a chasm except by a chasm bridge. A mountain pass is a strip cut
  down to a walkable level between sheer walls.
- **Chasm spawns.** Monsters come out of a chasm onto a road tile beside it. That tile is
  lowland, is a spawn, and knows which chasm it belongs to, so the monsters can be shown
  crawling out. When and what spawns there is not part of this spec.
- The pathfinder must block the border between two walkable tiles at a cliff. Today it can
  only block whole tiles: this needs changing when the model is built.

### 3.4 Chasm bridges

On every map type a road may cross a narrow chasm.

- **Data:** no new layer. A chasm tile with road on it *is* a bridge tile.
- **Shape:** straight and one tile wide, over **one or two** chasm tiles (the longest span is a
  tunable, `Config.CHASM_BRIDGE_MAX_SPAN`; a longer bridge is a load error). The road tiles at
  both ends lie on that straight line, on the **same walkable level** and the **same ground
  type**: `[+1][-2][-2][+1]` is a bridge two tiles long. The bridge is drawn at the ends' level,
  in the bridge look of their ground; the chasm tiles' own ground doesn't matter.
- **No two bridges side by side.**
- **Moving:** a bridge tile is walkable only along the bridge, end to end: no diagonal steps on
  or off, no stepping sideways into the void, no building on it. The pathfinder blocks those
  borders as it does at cliffs. Flyers, too, cross a chasm only along a bridge.
- **Forced movement** (pushes, pulls, knock-backs) never moves a unit onto a chasm tile,
  bridges included, so nobody falls. Falling, if ever, is a spec of its own.
- **Spawns:** a chasm spawn is never on a bridge's end tile.
- **Roads:** wave routes, caravans and lair roads may use chasm bridges. The generator builds
  one only where the way round the chasm would be long.
- **Enforced twice:** the generator only makes bridges that meet these rules, and loading a map
  refuses one whose bridges break them (§2, loading checks).

### 3.5 Sight

For now, and possibly changed later:

- A watcher sees a small step further for each level it looks down, and a step less for each
  level it looks up.
- Attack range doesn't change, and a tower always sees at least as far as it shoots. (Today a
  manned tower sees only a little beyond its range.)
- Line of sight blocked by high ground or large objects is a spec of its own.

## 4. Ground types

| Ground | Fertility | What it is | Map types |
|---|---|---|---|
| Grassland | 1 | the green ground; gardens and parks in a city; its forest floors (under woods) are variants | Temperate, Highlands, Coast, city |
| River soil | 1 | dark soil, only along fresh water in otherwise barren land | any |
| Dry soil | 0.4 | hard, dusty earth; scrubland where scrub covers it | Desert, Highlands |
| Heath | 0.3 | | Highlands, Temperate |
| Mud | 0.2 | slows walking (today's swamp) | Temperate, Coast, Highlands |
| Peat | 0.3 | dark, wet moorland, among water and reeds | Highlands |
| Tundra | 0.2 | | Frozen |
| Packed earth | 0.2 | poor lanes and yards | city |
| Red earth | 0.7 | tropical inland soil | Coast |
| Sand | 0 | dunes and beaches alike | Desert, Coast; Temperate as an optional beach by fresh water |
| Gravel | 0 | shingle (a pebble beach) is one of its variants | Desert, Highlands, Coast, Temperate, Frozen |
| Bare rock | 0 | also around and under mountains; limestone, mossy rock and sandstone are variants | any |
| Coral | 0 | only under shallow salt water: a reef | Coast |
| Salt flat | 0 | flat, white | Desert |
| Cracked clay | 0 | a dried-up lake bed | Desert |
| Ash | 0 | | Volcanic |
| Cooled lava | 0 | obsidian is one of its variants | Volcanic |
| Molten rock | 0 | glows faintly; walkable, not buildable | Volcanic |
| Volcanic soil | 0.5 | dark, weathered old ash; the Volcanic's farmland | Volcanic |
| Cinder | 0 | loose black gravel, on volcano flanks | Volcanic |
| Sulfur crust | 0 | yellow, round sulfur water and fumaroles | Volcanic |
| Snow | 0 | | Frozen |
| Ice | 0 | a frozen lake or river, or pack ice at sea: ground, not fluid; walkable, not buildable | Frozen |
| Cobbles | 0 | streets | city |
| Flagstones | 0 | squares and courtyards | city |

### 4.1 Fertility and farms

- Fertility is a factor of the ground type. It replaces today's meadow bonus. The small bonus
  for a farm beside water stays on every map type, but only beside **fresh** water.
- A farm needs at least five fertile tiles out of its nine (`Config.FARM_FERTILE_TILES_MIN`),
  with a heavy penalty below nine. The size of the penalty is still to be specified (§16).
- River soil is the only fertility in barren land. Only fresh water makes it: no river soil
  beside tar, salt water, sulfur water or hot springs, except on the Frozen, where hot springs
  thaw the ground (§12.4).

### 4.2 Structures

All fixed scenery, from a house to a volcano, is one kind of thing: a structure, held in the
structure layer. More kinds can be added at any time. Each kind's data gives its footprint, the
grounds it may stand on (checked on load, as for plants), the levels it needs, whether it blocks
the way, and its number of variants.

- **One tile or a block.** A kind of one tile may stand beside others of its kind (a row of
  houses, a city wall). A kind of several tiles (a **landmark**) fills its whole footprint in the
  layer; its tiles stand on one level and carry one variant, and two pieces of the same such kind
  never touch on a side, so the pieces are never ambiguous (the giant oak's rule, §5). It is
  drawn as one piece.
- **Blocking:** structures block the way unless their kind says otherwise. A road may cross a
  tile of a one-tile structure that doesn't block (a market stall, a cart), never one that
  blocks, never a structure of several tiles.
- **Levels:** a kind stands on any walkable level (-1 to +1) unless the table ties it to one.
- **No turning:** a non-square kind (the ice-locked ship) always lies as its footprint is
  written, never turned.
- **Charred:** a kind the table draws charred (the ruined house on ash) has a charred look of
  its own in its data; it is drawn charred on a ground that chars things (ash,
  `GroundData.chars`), with its plain look everywhere else.

| Structure | Footprint | Blocks | Grounds | Where |
|---|---|---|---|---|
| House, ruined house | 1×1 | yes | cobbles, packed earth, flagstones, grassland; ruined also ash (charred) | city; charred ruins on the Volcanic (§9.6) |
| City wall section | 1×1 | yes | cobbles, packed earth, flagstones, grassland, bare rock | city; not a player's wall |
| Well, statue | 1×1 | yes | cobbles, packed earth, flagstones, grassland | city |
| Fountain | 1×1 | yes | cobbles, flagstones | city; its water is drawn in its own basin: the tile holds no fluid (no farm bonus, no lilies) |
| Market stall, cart | 1×1 | no | cobbles, packed earth, flagstones (cart also grassland) | city; small and walkable |
| Ruined fishing hut | 1×1 | yes | sand | Coast (§10.5) |
| Ruined croft | 1×1 | yes | grassland, heath | Highlands (§11.6) |
| Ruined stone hut | 1×1 | yes | snow, tundra, gravel | Frozen (§12.6) |
| Ruined farmstead | 1×1 | yes | grassland | Temperate (§13.6) |
| Abandoned stable | 1×1 | yes | grassland | open grassland and meadows; its tile itself holds no plant (structures and plants exclude each other) |
| Volcano | 3×3 | yes | cinder, bare rock; level +2 only | Volcanic (§9.4) |
| Lighthouse ruin | 2×2 | yes | bare rock, gravel, sand, grassland | Coast, on a headland (§10.5) |
| Hill-fort ruin | 3×3 | yes | grassland, heath, bare rock; upland only | Highlands (§11.6) |
| Ruined watermill | 2×2 | yes | grassland, heath, river soil; any walkable level | Temperate, Highlands, on a river bank (§13.6) |
| Ice-locked ship | 3×2 | yes | ice | Frozen, in pack ice (§12.6) |

A ruined **site** in §7's counts is a cluster of one-tile ruins.

## 5. Plants

- **Each plant type lists the ground types it may stand on, explicitly.** The editor and the
  generator both follow the list, so odd mixes can't happen. For example, a dead tree never
  stands on lava, molten rock or bare rock.
- **Low plants** each have their own effect, still to be defined one by one: meadow and flower
  field for farming, scrub slows walking a little, cactus is only a look. Building on them clears
  them; only trees block the way and give wood.
- **Trees** are a species with a stage:

| Stage | Blocks | Wood |
|---|---|---|
| Sapling | no; can be built over | none |
| Young | yes | little |
| Grown | yes | as a tree today |
| Ancient | yes | a lot; slowest to chop |
| Gigantic | yes | the most, scaled by its size; chopped as one |
| Felled gigantic | yes | what is left of a giant; a huge fallen trunk |
| Dead | yes | little; quick to chop |
| Felled | yes | what is left |

- Any species can be dead; there is no separate dead-tree kind.
- **Gigantic** is the stage of a giant plant covering a square of tiles. Gigantic tiles of one
  species that touch on a side form one plant, which must be a full n×n square with n at least
  2 (a gigantic 1×1 is an error), so two giants of one species never touch on a side;
  corner to corner, or beside another species, is fine. Each species lists the sizes it may
  have as a giant; for now only the **giant oak** (oak, 2×2), other giants later. All its tiles
  lie on one level and are blocked. It is chopped as one plant, by a forester beside any of its
  tiles, and its wood scales with its size. A felled giant is stage **`felled_gigantic`**, with
  the same square rule (a huge fallen trunk; the wood left is in the save). A giant's tiles
  are all of one giant stage, and giants of one species never touch on a side, whatever their
  giant stage (a gigantic beside a felled one is an error). No dead giants for
  now. Giant oaks: Temperate (a few) and Highlands (rarely).
- **Felled**: a tree falls at a forester's first stroke and lies there, blocking the way, until
  it is used up. The map stores only "felled". How much wood is left is in the save, as
  chopping progress is today. A generated map may hold felled trees nobody has touched
  (fallen logs, with all their wood). (Today a tree stays standing until its last stroke.)
- **Foresters** avoid young trees and prefer felled ones.
- **A used-up tree leaves its ground as it was**, with a stump on it (§5.1). (Today the tile
  turns into meadow.)
- **Burnt** is a look, not a species or a stage: a dead or felled tree on ash is drawn charred.
  The ground's data says it chars things (ash); a species that may stand on such a ground has
  charred looks for its dead and felled stages. A felled giant (`felled_gigantic`) is not drawn
  charred.
- **A generated map never has saplings**, on any map type: they come only from planting.
- Planting trees (reforestation, by foresters) comes later. The stages are part of this
  model so that it can.
- **No more automatic planting** round villages: the generator's oak woods go, on every map type.

### 5.1 Decorations

Small, non-living, walkable things. They block neither walking nor building; a building clears
them. Each kind lists its grounds, like plants, and has variants. Cactus and reeds are plants,
not decorations. (Today decorations are one list of props, cacti and reeds among them.)

| Decoration | Grounds | Mostly on |
|---|---|---|
| Boulder | any | every map type |
| Pebbles | gravel, river soil | Desert, Highlands |
| Bones, animal skull | sand, salt flat, cracked clay, ash | Desert, Volcanic |
| Lava rock | cooled lava, ash, cinder | Volcanic |
| Fumarole (steaming vent) | sulfur crust | Volcanic |
| Stump | any a tree may stand on | where trees were; charred on ash |
| Large stump | as stump | where a giant was (§5); tiles touching on a side form one n×n stump, n at least 2, of a size its giants may have (2×2 for now); also as scenery |
| Rubble | cobbles, packed earth, flagstones, ash | city, ruins; the burnt city (ash) |
| Dry well | heath, grassland, cobbles, packed earth, flagstones | old maps (a dried-up well; walkable) |
| Shells, driftwood | sand | Coast |
| Coconuts | sand, red earth, grassland | under palms (Coast) |
| Starfish | sand | by the sea (Coast) |
| Wreck debris (planks, barrel, anchor) | sand | Coast |
| Fallen branches | grassland, heath | under woods (Highlands, Temperate) |
| Mushrooms | grassland, peat | in woods (Highlands, Temperate) |
| Cairn | heath, gravel, bare rock | Highlands |
| Snowdrift, ice shards | snow, ice | Frozen |
| Icicle rocks | bare rock, snow | Frozen |
| Frozen bones, mammoth tusks | snow, tundra | Frozen |
| Water lilies | on shallow fluid that isn't hot (no hot spring or lava), never on a river; the one decoration on a fluid, cleared by a road | where the map type has them: Temperate |

More kinds can be added at any time. A large stump has no species: its size may be any n×n
that some species' giants may have. A stump or large stump on a ground that chars things (ash)
is drawn with its charred look, as a burnt tree is (§5).

**A used-up tree leaves a stump**, so cleared woods look cleared. A forester will take stumps for
a last bit of material, only once no standing or felled tree is left within his reach; the
details are settled once stumps exist.

## 6. Fluids

| Kind | Depths | Notes |
|---|---|---|
| Water (fresh) | shallow, deep | lakes and rivers |
| Salt water | shallow, deep | the sea; not fresh; water monsters |
| Sulfur water | shallow, deep | Volcanic; not fresh; water monsters in deep |
| Hot spring | shallow, deep | Volcanic; Frozen (round them lies its farmland); rarely a small pool elsewhere (Temperate, Highlands, Desert); not fresh; no water monsters |
| Lava | shallow, deep | both treated as impassable; burns (below) |
| Oil (tar) | shallow, deep | shallow slows walking, deep is impassable; no other effect yet |

- Every fluid has two depths, shallow and deep. A hot spring is its own kind, not water with a
  flag: not fresh, no water monsters, no water lilies; its steam is always the animation.
- Fluids lie on any level except +2 and -2. A lake is level.
- **Animations** are a note for building the game, not map data: bubbles and steam rise over
  hot springs and lava; butterflies and birds flutter over flower fields and woods, wherever
  those grow.
- **Rivers never run uphill.** One level down is **rapids**, two or more a **waterfall**. A
  river running into a chasm always ends in a waterfall. Water monsters swim through rapids,
  but not waterfalls.
- A river ends at the map edge, in a chasm, in a lake, or by drying up. Rivers can merge and
  branch.
- The same rules hold for lava and the other fluids.
- **Lava burns.** Lava is not truly closed: a unit can be on it, but every second there costs it
  fire damage, a share of its max HP (the fluid's data: `FluidData.burn_share`). Path planning
  treats lava as impassable, so only a unit pushed or knocked onto it, or a future kind that lives
  in lava and resists fire, is ever there. Molten rock never burns.
- Swamp is mud with reeds and some shallow water.

## 7. Map types

Each type picks its own levels, grounds, plants, fluids and structures from the shared model.

- **Counts scale with the map size.** A rare feature (hot springs, volcanoes, landmarks, giant
  oaks, the Volcanic's fresh lakes) has, for each map size in data, **n×p**: n rolls, each with
  chance p; the count is how many succeed. So it ranges from 0 to n, averages n·p, and n×100%
  is a fixed count. Example: 75×75: 1×60%, 100×100: 2×40%, 125×125: 2×55%.
  Other sizes (50×50 and those above 150×150, editor only) continue each row's pattern in data. The counts agreed for
  now (a site is a cluster, such as a group of ruined huts):

| Type | Feature | 75×75 | 100×100 | 125×125 | 150×150 |
|---|---|---|---|---|---|
| Temperate | hot springs (§13.4) | 1×60% | 2×40% | 2×55% | 3×50% |
| | giant oaks | 2×50% | 3×50% | 4×50% | 5×50% |
| | ruined farmstead sites | 2×40% | 3×40% | 4×40% | 5×40% |
| | ruined watermill | 1×40% | 1×60% | 2×40% | 2×50% |
| Highlands | hot springs | 1×30% | 1×50% | 2×35% | 2×45% |
| | giant oaks | 1×25% | 1×40% | 2×30% | 2×40% |
| | hill-fort ruin | 1×50% | 1×70% | 2×45% | 2×55% |
| | ruined croft sites | 2×40% | 3×40% | 4×40% | 5×40% |
| | ruined watermill | 1×25% | 1×40% | 2×30% | 2×40% |
| Coast | lighthouse ruin | 1×60% | 1×80% | 2×50% | 2×60% |
| | ruined fishing hut sites | 2×40% | 3×40% | 4×40% | 5×40% |
| | inland river | 1×30% | 1×50% | 2×35% | 2×45% |
| Desert | oases beyond the guarantee | 2×50% | 3×50% | 4×50% | 5×50% |
| | large lake | 1×20% | 1×30% | 2×20% | 2×25% |
| | river | 1×20% | 1×30% | 2×20% | 2×25% |
| | salt flat | 1×30% | 1×45% | 2×30% | 2×35% |
| | tar pools | 1×40% | 2×30% | 2×40% | 3×35% |
| | hot springs | 1×25% | 1×40% | 2×30% | 2×35% |
| Volcanic | volcanoes (§9.4) | 2×100% | 2×100% | 3×100% | 3×100% |
| | fresh lakes (§9.4; larger: 3×50%) | 1×40% | 1×60% | 2×45% | 2×60% |
| | hot springs | 2×60% | 3×60% | 4×60% | 5×60% |
| | charred ruined house sites | 2×40% | 3×40% | 4×40% | 5×40% |
| Frozen | icy sea along one edge (a per-map choice) | 1×30% | 1×30% | 1×30% | 1×30% |
| | ice-locked ship (only with the icy sea) | 1×50% | 1×60% | 1×70% | 1×80% |
| | ruined stone hut sites | 2×40% | 3×40% | 4×40% | 5×40% |
| Desert, Coast, Frozen | lone peaks (§3.1) | 2×50% | 3×50% | 4×50% | 5×50% |

- **No village lagoon** on any type: lakes just have their normal chance near a village. (The
  Coast's reef lagoon behind coral is another thing.)

Each type has a section of its own:

- **Desert:** §8.
- **Temperate:** §13.
- **Highlands:** §11.
- **Coast:** §10.
- **Volcanic:** §9.
- **Frozen:** §12.

## 8. The Desert

### 8.1 Character

Almost all sand, gravel, rock and mountains. Water is scarce, and only fresh water makes land
fertile, so finding it quickly is the map type's challenge. Sand and gravel stay barren, and
no oasis is promised next to a village.

### 8.2 Levels

| Level | Target share | Desert forms |
|---|---|---|
| Mountain | 8% | sandstone ranges (bare rock, sandstone variant) |
| Upland | 22% | **dunes** (long, soft ridges you can walk over, sloped on all sides) and **mesas** (flat tops, mostly cliffs to the lowland at their foot, one or two slopes up) |
| Plain | 54% | sand and gravel flats |
| Lowland | 14% | **canyons** (between uplands, cliffs on both sides), **dry riverbeds**, **dried-up lakes**, the rims of chasms |
| Chasm | 2% | one or two on a single-player map, away from villages |

### 8.3 Ground

| Ground | Target share |
|---|---|
| Sand | 46% |
| Gravel | 20% |
| Bare rock, mountains on bare rock included | 16% |
| Dry soil (scrubland patches) | 8% |
| River soil | 3% |
| Salt flat | 3% |
| Cracked clay | 2% |
| Fluid tiles (water, tar) | 2% |

Gravel tends to lie between the sand and the mountains, and bare rock round mountains and on
mesas.

### 8.4 Water

- **Oases** (a small lake ringed by river soil and palms) and **dry riverbeds** (winding gravel
  lowland) on most maps. A large lake, a river or a salt flat now and then.
- Following a dry riverbed sometimes leads to a lake or a dried-up one (cracked clay or salt).
- **Tar pools**: rare, a shallow rim around a deep core. No river soil beside them.
- **Hot springs**: rarely, a small pool.
- **No volcanoes** on the Desert.
- **The guarantee:** every village has fresh water in its slice, within a straight radius of
  24 tiles round its centre (height ignored; the same radius for every village in co-op), with
  room for a farm beside it (five fertile tiles in a 3×3). Once per slice. A hard map changes
  nothing about the starting resources.

### 8.5 Plants

| Plant | Grounds | Where |
|---|---|---|
| Date palm (tree) | sand, river soil | near water |
| Desert ironwood (tree) | sand, gravel, dry soil | scattered |
| Scrub | dry soil, sand, gravel | covers most dry soil, thinly elsewhere |
| Cactus | sand, gravel, dry soil | scattered; a plant that is only a look |
| Desert grass tufts | dry soil, river soil | |
| Meadow | river soil | at water |
| Flower field | river soil | rarely, at an oasis |

- Trees on about 3% of the land, half of them near water.
- Tree stages: young, grown, dead and felled. **No ancient trees on the Desert.**
- No green forest, and no oaks planted round villages: a village may start without a worker
  camp, which the game already allows.

### 8.6 Structures and map objects

- No structures at first. Desert scenery (wells, half-buried ruins) can come later.
- Map objects follow the ground (§14). On the Desert that gives crypt and cave lairs, mines
  at the sandstone ranges, and the caravan wreck, buried gems and dragon bones among the
  treasures.

## 9. The Volcanic

### 9.1 Character

The harshest map type by design. **Wood** is scarce and finite: only dead and felled trees,
and nothing grows back on its own, so foresters work ever further out, past lava. **Good
farmland is rare** too (volcanic soil, half as fertile as grassland), and molten rock and lava
break up the land for building.

### 9.2 Levels

| Level | Target share | Volcanic forms |
|---|---|---|
| Mountain | 12% | volcanoes, basalt ranges and lone peaks |
| Upland | 20% | cinder cones, cooled lava plateaus |
| Plain | 50% | ash and lava plains |
| Lowland | 15% | rift valleys, old lava channels |
| Chasm | 3% | rifts, away from villages |

### 9.3 Ground

| Ground | Target share |
|---|---|
| Ash | 26% |
| Cooled lava | 22% |
| Bare rock, mountains on bare rock included | 18% |
| Cinder | 10% |
| Volcanic soil | 8% |
| Molten rock | 4% |
| Sulfur crust | 3% |
| Fluids | 9% (lava about 6, sulfur water 2, hot springs 1) |

Molten rock lies only beside lava. Volcanic soil lies far from heat, in old, weathered patches.
Obsidian is a variant of cooled lava.

**The guarantee:** every village has room for a farm (a 3×3 with at least five volcanic-soil
tiles) within the straight radius of 24 tiles round its centre, once per slice, as the Desert
promises water.

### 9.4 Fluids and volcanoes

- **Volcanoes** are landmarks: a cone of mountain tiles on cinder and rock, the crater drawn as
  part of the landmark (not a fluid, since fluids never lie at +2). Lava flows start at the
  foot. A fixed count, so every Volcanic map has some: 75×75 and 100×100: 2×100%, 125×125
  and 150×150: 3×100% (§7). No eruptions.
- **Lava flows** follow the river rules (§6): a deep core, a shallow rim, a band of molten rock,
  then cooled lava. A road over any lava is a bridge: there are no lava fords.
- **Rivers** carry lava or sulfur water, or are dried up. No fresh rivers.
- **Fresh lakes** are extremely rare: 75×75: 1×40%, 100×100: 1×60%, 125×125: 2×45%,
  150×150: 2×60%, larger: 3×50% (§7). No guarantee: volcanic soil carries the farms.
- **Hot springs** are more common than fresh water.
- **Chasms** are drawn as a void, as everywhere.

### 9.5 Plants

- Trees: pine and oak, only **dead** or **felled**, on about 6% of the land; charred on ash,
  grey elsewhere. Pine's and oak's grounds include ash, cooled lava and cinder for this. No living trees until reforestation exists.
- Low plants: **fireweed** (ash, volcanic soil), **lava moss** (cooled lava, only far from heat:
  the mossy old lava), **ferns** (volcanic soil and cooled lava, only far from heat; grassland and mud on other
  map types), **sulfur grass tufts** (by hot springs), **meadow** (volcanic
  soil).

### 9.6 Structures and objects

- Rare **ruined houses**, charred, on ash: a village burnt long ago.
- Objects follow the ground (§14): smoking pits and caves, dragon bones, the ancient forge,
  buried gems.

## 10. The Coast

### 10.1 Character

Islands with a tropical flair: palms, coconuts, crabs, shipwrecks, and the most room for sea
monsters. Easier than the Desert or the Volcanic, since wood and food are easy to come by; the
price is tighter building space, cut up by water. The map is not empty: many small islands.

### 10.2 Islands

- Mostly sea, joined to the map edges. Deep salt water far from land may be drawn darker (a
  look worked out from the map, not a depth of its own).
- **Every village has its own home island**, big enough not to look tight but not too large.
  The rest is islands of every size: a few large **wild islands** with no village, and many
  small islets.
- The one guarantee for a home island: **at least 128 buildable tiles** (counting those the
  village's starting buildings stand on) **and at least two road connections, to two different
  islands**. Nothing about farm room or trees is promised.
- **Size:** a home island aims at 256 to 384 tiles in all, picked evenly at random.
- For the generator spec: the island comes first, then its road connections at its edge, then
  the village and its link to them, then the edges of roads and island are smoothed.
- **Links:** shallow straits anyone can wade (at a cost) and roads (bridges, or fords where the
  bed allows, §2). Every home island is on the road network, so land enemies can reach every
  village. An island ringed by deep water with no bridge is scenery: no object goes there.
- **Spawns:** every slice has at least one island touching the map edge, where the roads
  arrive. Land enemies may also come from a chasm on an island, linked to the road network.
  Amphibians come from the sea. No boats.
- **Deep water by the village:** with one or two villages, each is guaranteed a deep body that
  fits a leviathan within water-monster reach (docs/aquatic-design.md §9). With three or more,
  each has it with about 70% likelihood. Islands bring the sea close by nature, so the Coast
  has no inlets.

### 10.3 Ground and fluids

- Fresh water carries no guarantee, but now and then a river runs inland from mountains or a
  lake down to the sea.
- Sand on the beaches, red earth and grassland inland, mud on mangrove flats (drawn waterlogged,
  so mangroves need no exception to the layer rule), gravel with its shingle variant, bare rock
  with its limestone variant.
- **Salt water** in both depths; **coral** under shallow salt water makes a reef, sand
  under it a lagoon.

### 10.4 Plants

| Plant | Grounds | Where |
|---|---|---|
| Coconut palm (tree) | sand, red earth, grassland | mostly near the shore; its own species, not the date palm |
| Casuarina (tree) | sand, gravel | along beaches |
| Mangrove (tree) | mud | lowland beside salt water |
| Sea purslane | sand | by the sea |
| Beach naupaka (shrub) | sand | |
| Cactus (prickly pear) | sand, dry soil | |
| Beach morning glory (creeper) | sand | |
| Dune grass | sand | |
| Ferns, meadow, flower field | red earth, grassland | inland |

Trees grow on about 15% of the land: palm groves, casuarina lines along beaches, mangroves on
the flats; every stage but sapling, ancient included. Coconuts are decorations under the palms
(§5.1), only a look.

### 10.5 Structures and objects

- Rare **ruined fishing huts** on sand, and a **lighthouse ruin** as a landmark on a headland.
  Jetties and piers would stand on water and need an exception, so they come later.
- **No treasures and no monster camps on any home island**, and no lairs there either. Mines
  and ruined towers may stand there. Unlock sites may lie on other islands if reachable on foot
  (wading counts).
- Treasures, camps and lairs therefore go to wild islands and islets. Islands may stretch
  across slices: the generator makes no harsh cuts at slice borders, and a slice's objects may
  stand on a wild island it shares with another. Where a slice still lacks reachable wild land,
  it gets fewer objects and a soft warning; nothing is forced onto a home island.
- The shipwreck (sand by the sea) and the new **smugglers' cache** (§14.2).
- Crabs are the existing enemy; the Coast has the most water they fit in and leans on them in
  its camp rosters. Harmless beach crabs need an ambient-animals system, later. New sea monster
  kinds are a session in docs/enemies-design.md; the Coast gives them large deep bodies, and
  kinds that keep to the open sea can be placed by a rule (deep salt water joined to the map
  edge) without a depth of their own.

## 11. The Highlands

### 11.1 Character

Wooded, hilly, mountainous: **plenty of wood and no room**. Building material (from wood) is
abundant and fertile land middling (grassland, heath), but dense forest, hills, cliffs,
mountains and chasms break the land into small pockets. Clearing forest is how the player wins
space, so wood piles up on the way. Harder than the Coast, easier than the Desert.

### 11.2 Levels

| Level | Target share | Highland forms |
|---|---|---|
| Mountain | 14% | rocky ranges and lone peaks |
| Upland | 28% | rolling hills, ridges, plateaus with cliff edges |
| Plain | 34% | valley floors |
| Lowland | 20% | glens, gorges, river valleys under cliffs |
| Chasm | 4% | ravines, away from villages |

The most slopes and cliffs of any type. Mountain passes are common.

### 11.3 Ground and fluids

| Ground | Target share |
|---|---|
| Grassland | 24% |
| Bare rock, mountains on bare rock included | 20% |
| Heath | 19% |
| Gravel | 8% |
| Mud (bogs, glens) | 7% |
| Dry soil | 6% |
| Peat | 6% |
| River soil | 5% |
| Fluids | 5% |

- Peat lies among water and reeds. Mossy rock is a variant of bare rock.
- Fresh water only: many rivers, with rapids and waterfalls at the many level changes; small
  deep **tarns** on uplands; shallow **bog pools** on peat and mud; rarely a hot spring.
- No volcanoes and no lagoon (today's Highlands has both).

### 11.4 Plants

- Trees cover about **60% of the walkable land**, in large woods. Every stage but sapling;
  ancient trees are common deep in the woods. Rarely a **giant oak** (§5) in a leaf wood's
  glen.
- **Each wood is one group**, needle or leaf, never both; within it the group's species mix
  with no leading one. Needle and leaf woods may border each other. Needle woods lie mostly on
  uplands and slopes, leaf woods in glens and lowland.

| Tree | Group | Grounds |
|---|---|---|
| Pine | needle | grassland, heath, gravel, dry soil (on other map types also snow, tundra, ash, cooled lava, cinder: §9.5, §12.5) |
| Spruce | needle | grassland, heath, peat (on the Frozen also snow, tundra: §12.5) |
| Larch | needle | grassland, heath, gravel |
| Birch | leaf | grassland, heath, peat, mud |
| Rowan (mountain ash: small, red berries) | leaf | grassland, heath |
| Oak | leaf | grassland, river soil (low glens); on the Volcanic also ash, cooled lava, cinder (§9.5) |

- Low plants: **heather** (heath, peat), **bracken** (grassland, heath), **bilberry**
  (heath), **cotton grass** (peat, mud), **thistles** (grassland, dry soil), **moss** (bare
  rock, peat), **meadow** and **flower field** (grassland, river soil), **scrub** (dry soil,
  gravel), reeds by the water.

### 11.5 The village

- **Guarantee:** within the 24-tile radius round each village centre, at least a set number of
  buildable tiles free of trees, the 7×7 not counted. The number is comparatively low and goes
  in data. Nothing about farm room or fertility.
- Each of the village's three free tiles (docs/village-design.md §3.1) holds a tree with a 50%
  chance: a species of the nearest wood's group, grown or ancient. It must be cleared before
  the player builds there.

### 11.6 Structures and objects

- Rare **ruined crofts** (stone cottages with dry-stone walls) on grassland and heath; a
  **hill-fort ruin** as a landmark on an upland; now and then a **ruined watermill** on a
  river, as on the Temperate (§13.6). Stone bridges are the bridge look on bare rock.
- Objects follow the ground (§14): the most caves and mines, hollow-tree lairs, standing
  stones, overgrown ruins, shrines, and the new **hermit's hut** deep in the woods.

## 12. The Frozen

### 12.1 Character

A moderate map, about as hard as the Temperate: its identity is the look, **slippery ice**
(§12.3) and the hot springs. Food is a mild second pressure: farmland lies only
round hot springs.

### 12.2 Levels

| Level | Target share | Frozen forms |
|---|---|---|
| Mountain | 12% | glaciated ranges, rarely a lone peak |
| Upland | 20% | snowfields, moraines |
| Plain | 48% | tundra and snow plains |
| Lowland | 17% | frozen lake basins, valleys |
| Chasm | 3% | crevasses |

A crevasse is a chasm whose walls are drawn as ice; its bottom is the void, as everywhere.

### 12.3 Ice

- **Ice is ground, never fluid**: walkable, not buildable. No water monsters under it, no farm
  water bonus. A road over ice is an ordinary road: no bridge, no ford. No fluid lies on ice
  (`GroundData.no_fluid`; a load error).
- Ice lies where lakes and rivers would, following the lake and river rules (§6). The Frozen
  has more lakes than the Temperate. A frozen river one level down is a walkable ice slope; two
  or more is a **frozen waterfall**, a cliff drawn as an icefall. A frozen lake is level.
- Some frozen lakes keep **open holes** of deep fresh water; only there can water monsters
  live.
- **Ice is slippery.** On ice tiles only (a road over ice too; snow never) every unit that
  doesn't fly slides: villagers, soldiers, the hero, enemies, amphibians on ice. Flyers and
  the hero in feather boots don't. No kind is exempt.
  - **Momentum:** on ice a unit speeds up slowly, swings wide round corners and can't stop at
    once. It is kept small: the unit still follows its tile route and never leaves it or gets
    stuck; the drift is a small offset of its position. Its speed-up and drift are the
    ground's data (`GroundData.slip_speed_up_time`, `slip_drift`).
  - **Path planning** treats ice as ordinary ground, with no extra cost.
  - **Fighting:** a unit fighting on ice stands still as usual and fights as well as anywhere.
  - **Forced movement** (pushes, pulls, knock-backs) carries a unit further on ice, by a factor in
    the ground's data (`GroundData.slip_push_factor`), fighting or not. Still never onto a chasm,
    a mountain or a fluid.
- **Pack ice** is just ice: floes of ice tiles in an icy sea. On some maps such a sea lies along
  one map edge, salt water with water monsters, with no guarantee of deep water by a village.

### 12.4 Ground, hot springs and the guarantee

| Ground | Target share |
|---|---|
| Snow | 32% |
| Tundra | 24% |
| Bare rock, mountains on bare rock included | 16% |
| Ice | 14% |
| Gravel | 6% |
| River soil (round hot springs) | 3% |
| Fluids (hot springs, open holes, sea) | 5% |

- **Hot springs thaw the ground**: on the Frozen, river soil forms round them too (nowhere
  else). They are always drawn with rising bubbles and steam, so they read as hot water.
- **The guarantee:** every village has a hot spring with room for a farm beside it (five
  river-soil tiles in a 3×3) within the straight radius of 24 tiles round its centre. Once per
  slice; a spring near a slice border may count for both slices.

### 12.5 Plants

- Trees cover about **18%** of the walkable land, as needle woods (fir, spruce, pine) and
  **dwarf birch** (leaf) on tundra. Grounds: fir on snow, tundra, gravel; spruce and
  pine also on snow and tundra; dwarf birch on tundra and snow. Every stage but sapling. **Snow-laden** is a look, like
  burnt: a tree on snow is drawn with snow on it.
- Low plants: **lichen** (bare rock, tundra), **arctic moss** and **cotton grass** (tundra,
  river soil), **crowberry** (tundra), **dwarf willow** scrub (tundra, gravel), **meadow**
  (river soil), **frost grass** tufts (snow, tundra).
- Snow and ice don't slow walking.

### 12.6 Decorations, structures and objects

- Decorations: snowdrifts, ice shards, boulders, **icicle rocks** (bare rock, snow), **frozen
  bones** (snow, tundra), **mammoth tusks** (tundra, snow).
- The village's buildings use the **ice** material.
- Structures: rare **ruined stone huts** half buried in snow; an **ice-locked ship** as a
  landmark in pack ice.
- Objects follow the ground (§14): caves (the **ice cave** is a lair theme of its own, §14.3) and
  mines at mountains, the mammoth corpse, standing stones and shrines on tundra, and the new
  **frozen warrior**.

## 13. The Temperate

### 13.1 Character

The gentlest type and the default, the one the others are measured against: plenty of fertile
land, good wood in smaller woods, lots of room. No resource is a built-in shortage; the waves
are the challenge. It stays closest to today's maps, with a few nice things added (§13.5,
§13.6).

### 13.2 Levels

| Level | Target share | Temperate forms |
|---|---|---|
| Mountain | 8% | a few ranges, never lone peaks (§3.1) |
| Upland | 18% | gentle hills |
| Plain | 54% | open grassland |
| Lowland | 18% | river valleys, lake basins |
| Chasm | 2% | rare, away from villages |

Rolling and open: the fewest cliffs after the Coast.

### 13.3 Ground

| Ground | Target share |
|---|---|
| Grassland | 64% |
| Bare rock, mountains on bare rock included | 10% |
| Fluids | 10% |
| Mud (by water, swamps) | 8% |
| Heath (rare patches, mostly on uplands) | 4% |
| Gravel (rare patches: riverbeds, mountain feet, scree) | 4% |

- **Sand** may form a beach by a river or lake, as an option of the generator, with no target
  share of its own. (Today's generated beach rim goes.)
- No river soil: grassland is fertile already. No dry soil, ash or salt water.
- No steppe and no volcanoes any more, and no village lagoon: lakes simply have a chance to
  lie near a village.

### 13.4 Water

All fresh, the widest mix of any type:

- **Lakes**, deep with shallow rims, a little more often than today; **ponds**, small and
  shallow, scattered over the grassland.
- **Rivers** with rapids. **Waterfalls** only where a river drops off an upland among mountains
  or into a chasm: more common there than elsewhere on the map, but fewer than on the
  Highlands.
- **Swamps** (§6) in wet lowland by water; mud slows walking only off the road, as today.
- **Hot springs**, rare: a small pool near mountains or on an upland, no river soil, no
  monsters. 75×75: 1×60%, 100×100: 2×40%, 125×125: 2×55%, 150×150: 3×50% (§7).
- Water monsters live only in deep lakes and rivers.

### 13.5 Plants

- Trees cover about **25% of the walkable land**, in many small and medium woods plus lone
  trees in the grassland. Every stage but sapling. As on the Highlands, each wood is one group
  with no leading species; willows also stand singly along rivers.

| Tree | Group | Grounds | Where |
|---|---|---|---|
| Oak | leaf | grassland | everywhere; ancient oaks common |
| Beech | leaf | grassland | dense leaf woods |
| Birch | leaf | grassland, heath, mud | wood edges, heath |
| Willow | leaf | grassland, mud | by water, swamps |
| Wild apple | leaf | grassland | wood edges, old orchards by ruined farmsteads; wood only, no food |
| Pine | needle | grassland, heath, gravel | uplands |
| Spruce | needle | grassland | uplands, near mountains |

- **Giant oaks** (§5): a few, standing alone in open grassland.
- Low plants: **meadow** and **flower field** (grassland; flower fields common, in colour
  variants: poppy red, cornflower blue, buttercup yellow, white daisy, painted in patches),
  thistles (grassland), bracken (grassland near woods), heather (heath), scrub (gravel, heath),
  reeds (by water, swamps).

### 13.6 Decorations, structures and objects

- Decorations: boulders, fallen branches and mushrooms in and under woods, stumps, pebbles on
  gravel, now and then a cairn on heath, and **water lilies** in ponds and on lake rims.
- Structures: rare **ruined farmsteads**, with wild apples near them.
- Landmark: a **ruined watermill** (also on the Highlands), 2×2 on dry land on a river bank
  beside rapids; its wheel is drawn reaching over the river, but its tiles hold no fluid. It blocks the way, does nothing else, and no road runs through it.
- No village guarantee of any kind: the map is gentle enough.
- Objects follow the ground (§14), nothing new: overgrown ruins, shrines, buried chests and the
  lost weapon on grassland, standing stones on heath, hollow-tree lairs in woods, the sunken
  ruin in swamps, caves and mines at the mountains. Camps keep their roster; the village's
  buildings stay stone.

## 14. Map objects

### 14.1 Placement

Every object kind (treasure, lair theme, mine, unlock site, ruined tower, camp) lists in its
own data the **grounds** and **levels** it may stand on, and optionally a **near** condition:
mountain foot, cliff foot, water, sea, chasm rim, lava or woods. Map types then follow from
their grounds; nothing is listed per map type. (Today treasures list zones and lairs come from
a table by zone.)

- **In data** (`ObjectPlacement`): a treasure kind, a lair theme and an unlock site kind carry
  one in their own data; the mine, the ruined watchtower and the camp, one kind each, have theirs
  in `data/object_placements/`, each file named by its map object kind (`mine`, `ruin`,
  `camp`). An empty ground list means any ground; unlock sites add "only on buildable ground"
  (`GroundData.buildable`). A kind the tables below give no levels stands on
  any walkable level (-1 to +1); camps and ruined watchtowers, which they give no grounds, on any
  ground.
- **Near** is a list of clauses that must all hold, each a list of the fixed values of which any
  one holds: the cave's "foot of a mountain or a mesa's cliff" is one clause (mountain foot or
  cliff foot), the smugglers' cache's "cliff or mountain foot near the sea" two (mountain foot
  or cliff foot; and the sea). **Near means adjacent**: a value holds where a tile in the
  8-neighbourhood of the object's footprint (outside it) is of that kind; a cliff foot only in
  the 4-neighbourhood, since a cliff lies between tiles sharing a side (`MapModelChecks` says how
  each value is read from the layers). **Sea** is salt water and **water** fresh water; a kind
  that may stand by any water lists both in one clause (water or sea). **Woods** is a standing
  tree: any stage but sapling, felled and felled_gigantic.
- **Preferences** ("prefers upland", "deep in woods") are not part of the data: they are the
  generator's (its spec). The hermit's hut is near woods.

**Reachable:** unlock sites must be reachable on foot from their slice's village, without
crossing a cliff. Every other object must be reachable on foot once plants are cleared: a
treasure walled in by trees is fine. Feather boots are never needed. Lairs keep their road.

### 14.2 Treasures

| Treasure | Grounds | Near | Gives |
|---|---|---|---|
| Buried chest | any walkable | | gold |
| Overgrown ruins | grassland, heath, dry soil | woods | material, gold |
| Shrine | grassland, heath, tundra | | blessing |
| Standing stones | heath, gravel, bare rock, tundra | prefers upland | gold, sometimes a relic |
| Shipwreck | sand | sea | gold, food |
| Dragon bones | ash, cooled lava, cinder, sand, salt flat | | gold, sometimes a relic |
| Caravan wreck (new) | sand, gravel | | gold, food |
| Ancient forge (new) | cooled lava, bare rock | | material, gold |
| Buried gems (new) | gravel, ash, sand | | gold |
| Mammoth corpse (new) | tundra | | food |
| Hermit's hut (new) | grassland, heath | deep in woods | material, gold |
| Frozen warrior (new) | snow, ice | | one ordinary armour item for the hero, never a relic; tier 2 and 3 only |
| Smugglers' cache (new) | sand, bare rock | cliff or mountain foot near the sea | gold, sometimes a relic |
| Lost weapon (new) | any walkable | | one ordinary weapon for the hero, never a relic; tier 2 and 3 only |

Loot depends on the kind and the tier only, never on the map type. The frozen warrior and the
lost weapon hold nothing but their item and stand only at tier-2 and tier-3 spots (a treasure's
tier is its spot's). The lost weapon counts
toward the limit of items in treasures per slice, and pays gold where items are off, like other
treasures holding an item. The frozen warrior counts and pays the same. A smugglers' cache's camp, when it gets one, holds only thieves.

### 14.3 Lairs

| Lair theme | Grounds | Near |
|---|---|---|
| Cave | any | foot of a mountain or a mesa's cliff |
| Hollow tree | any | woods |
| Sunken ruin | mud | |
| Smoking pit | ash, cinder, cooled lava | |
| Crypt | sand, gravel, salt flat | |
| Ice cave | snow, ice | foot of a mountain or a cliff (the Frozen, §12.6) |

The monster kinds of each theme stay as they are; the ice cave sends and is guarded by the
cave's.

A theme comes in the sizes its data lists (`LairThemeData.sizes`; the hollow tree only 2x2), each
drawn with its own art (`LairThemeData.art_of`); a lair object names its theme and size, never an
art.

### 14.4 Mines, ruined towers, unlock sites, camps

- **Mines** only at the outer foot of mountains (+2), never at mesas, on every map type. The
  mine object stands on the mountain tile itself (level +2), its door on the walkable tile in
  front, as today; the load checks allow it there.
- **Ruined watchtowers** prefer upland; a restored one gets its level's sight bonus (§3.5).
- **Unlock sites** on any buildable ground at levels -1 to +1.
- **Monster camps** look like their ground (a camp on sand differs from one on grassland). Their
  monsters come from a roster per map type and tier in the map type's data, replacing today's
  one list: Temperate goblins, orcs, wolves and the witch; Highlands orcs, wolves, gargoyles;
  Coast goblins, crabs, a siren; Desert snakes, goblin raiders, skeletons; Volcanic orcs,
  gargoyles, ghouls; Frozen wolves, ghosts, a vampire. Checked against which enemies can
  guard when built. Until the tier lists of these rosters are set, every map type's data holds
  today's one list (`MapTypeData.camp_rosters`).

## 15. Map files and old data

Agreed, with the points left open in §16. docs/map-editor-design.md §6, docs/save-design.md
and the scenario docs are updated when this is built.

### 15.1 The new map format

- **Model rules are format errors.** A file breaking any rule of the model (§2, loading
  checks) is refused on import. Gameplay problems (a spawn that can't reach its village, a
  missing town hall) stay checks as today: the map loads and saves but can't be played. So the
  editor never lets a model rule break: its tools refuse an illegal paint and its tidy-up
  removes what no longer fits (sand painted under an oak removes the oak). Every save, even
  a half-finished map, passes the model rules.
- JSON. Exactly the top-level keys `format` (the fixed string `velirons-outpost-map`),
  `version` (an integer, formerly `format_version`), `metadata`, `layers`, `villages`,
  `objects` and `spawns`.
- `version` of this format is **9**, one step after today's 8.
- `metadata` holds `name`, `map_type`, `origin`, `description` and `author`. `map_type` must
  name a known map type, since camp rosters and other defaults follow from it. The texts have
  limits that are part of the format (`MapJson.NAME_MAX`, `AUTHOR_MAX`, `DESCRIPTION_MAX`,
  `GAME_VERSION_MAX`); a name is never empty. A map type has no limit of its own.
- **The size comes from the rows**: every layer has the same number of rows, each that many
  characters long, so every map is a square; anything else is refused. A side of 10 up to the largest of
  `Config.MAP_SIZES` is valid; the generator and the editor stick to the well-defined sizes (`Config.MAP_SIZES`),
  and the rare-feature counts (§7) exist only for the sizes the game generates.
- `origin` is `{"generator_seed": int | null, "edited": bool, "game_version": string}`; left
  out, it is `{"generator_seed": null, "edited": true, "game_version": ""}` (a hand-made map).
- **Mapping values** are the ids of the data tables (the file names in `data/<table>/`:
  `bare_rock`, `wild_apple`, `town_hall`); for `stage` and `depth` the fixed words. Export hands
  out characters in order of first appearance (row by row from the top, left to right; `a-z`,
  then `A-Z`, then `0-9`). Import accepts any assignment, but refuses a character outside
  `a-zA-Z0-9`, a character in the rows missing from the mapping, an unused entry, and two
  characters mapped to the same value.
- **Canonical layout:** keys in the order this section lists them, the layers in the order
  `level`, `ground`, `plants`, `fluid`, `structure`, `road`, `decor`, `slices`; one row string per line;
  each building, object and spawn on one line; villages, buildings and objects
  sorted by id, spawns by position (row, then column); whole numbers as `1`,
  fractions in their shortest form (`0.4`). A file gets a 2-space indent; inside a save the
  same JSON is written fully minified (one line, no whitespace).
- **Coordinates** `[x, y]` are grid space: x the column from the left, y the row from the top.
  Every building and object is anchored at its top-left tile, its footprint from its
  kind's data. A structure of several tiles is drawn into the structure layer over its whole
  footprint (§4.2). Each wall, gate and wall-tower tile is a building of its own.
- **Under buildings and objects:** their tiles keep their level and ground (the ground matters,
  e.g. a farm's fertility) but hold no plant, fluid, structure or decoration; road only under a
  gate. Objects never stand on a road; a lair's or mine's door joins the road beside it.
- **Load rules vs generator rules:** loading checks what a file shows tile by tile (kinds on
  their grounds, layers excluding each other, levels, bridges, squares, footprints, spawn
  tiles, nothing but ground and structures on +2 and -2 (a mine excepted: it stands on its
  mountain tile, §14.4), no road across a cliff, roads only on
  one-tile structures that don't block, no fluid on ice, buildings and objects wholly on the
  map and never two on one tile, buildings only on buildable ground, objects on their kind's
  placement, §14.1). Rules about the world's shape are the generator's alone and the editor may break
  them: "never on a river", "rivers never run uphill", "a lake is level", the rare-feature
  counts. In the editor water lilies may lie on any shallow fluid that isn't hot.
- **Ids:** village ids are their own numbering (0..n-1); buildings and objects share the other;
  structures and spawns have none, since nothing refers to them.
- **Import is strict:** an unknown key is refused. JSON's own freedoms are accepted (any
  whitespace and layout, keys in any order, a UTF-8 BOM, `\r\n`, whole numbers written as
  `2.0`). Export is canonical (fixed key order; the same map always gives the same bytes) and
  always writes every key. Import accepts these left out, with their default: `metadata`'s
  `description` and `author` (`""`) and `origin` (none: a hand-made map); a `variant`
  sub-layer (0 where the layer's kind is set, `.` elsewhere); the `structure` and `decor` layers (empty); `objects` and
  `spawns` (empty); a building's `flip` (false), `upgrade`, `hp` and `construction` (1).
  Everything else is required.
- A variant number too high for its kind wraps round on load (§2), never refused: a kind's
  number of variants is art and may shrink.
- Fixed codes: `level` `_` chasm, `-` lowland, `.` plain, `+` upland, `^` mountain; `road`
  `R` road, `.` none. Stages as in §5. Depths: `shallow`, `deep`.
- `layers` holds one key per layer (`structure` and `decor` may be left out, below). Every tile layer is rows of one character per tile,
  so the file still reads as a picture.
  - **Fixed-code layers** (`level`, `road`) have only `rows`:
    `"level": {"rows": ["--.....++++^^+++++...__..", ...]}`.
  - **Every other layer is split into sub-layers**, so that a tile's kind, variant, stage or
    depth each take one character and their counts add instead of multiplying (a mapping of
    whole combinations would need ~150 entries for one map's plants). Each sub-layer has a
    `mapping` (formerly `palette`) and `rows`:
    `"plants": {"species": {"mapping": {"a": "oak", "b": "birch"}, "rows": [".....aa...b.a.bb"]},
    "stage": {...}, "variant": {...}}`. Mostly the kind and its variant; kind and depth for
    fluids.
  - A mapping's characters are `a-z`, `A-Z`, `0-9` (62), enumerated in order; every value must
    be a known valid value for that sub-layer (a known species, a stage, ...), or the file is
    refused. **`.` marks a cell with no meaningful value.**
  - Sub-layers: `ground` has `kind` and `variant` (never `.`); `plants` has `species`,
    `stage` and `variant`; `fluid` has `kind` and `depth`; `structure` and `decor` have `kind`
    and `variant`. Variant values are integers (`"a": 0`).
  - **Sub-layers agree:** a tile has a value in each sub-layer exactly where its layer's kind
    (species) has one, `.` where that is `.`; only `stage` is `.` for low plants. Anything else
    is refused.
  - `slices`: one mapping layer, no sub-layers, values are village ids, never `.` (every tile
    belongs to a slice; slices can be edited by hand). A map without villages has every tile in
    slice 0: slice values run from 0 to the number of villages minus one, but 0 is always allowed.
- `objects`: a top-level list, as today plus the new kinds, with `position` instead of `tile`.
  Every field of an object is required (docs/map-editor-design.md §6.2 lists them by kind). Ids
  are whole numbers of 1 or more. A `size` must be one the kind comes in: a camp, an unlock site
  and a mine are one tile, a ruin is its building's size, a lair one its theme comes in
  (`LairThemeData.sizes`); treasures are 1 to 3 for now. A lair names its `theme` (a
  `data/lair_themes/` id), never an art; its art follows from theme and size. A camp's `guards`
  is the id of the treasure it guards, or `null` for none; no treasure is guarded by two camps.
  It holds every object still on the map: a looted treasure and a restored ruin (now a building
  of its village) are gone from it; a cleared camp, a lair (asleep or awake), a claimed mine and
  a used unlock site stay. Their state (guards and their items, a lair's sleep, a mine's owner,
  a site used) is in the save, by `id`. A looted look, if wanted later, is a decoration the
  treasure leaves (an open chest, dug-up earth).
- `spawns`: a top-level list of `{"kind": "land" | "water" | "chasm", "position": [x, y]}`,
  replacing the villages' spawn lists and `water_spawns`. A land or chasm spawn belongs to the
  village of its slice (as the generator assigns them today), a water spawn to none. The kind
  must fit the tile: land on a road tile at the map edge, chasm on a lowland road tile beside a chasm,
  water on a deep tile of any fluid (lava too: lava monsters may come later). A chasm spawn
  touches exactly one chasm (one group of chasm tiles joined by their sides); otherwise it is
  refused.
- `villages`: entries `{"id", "center", "buildings"}`, ids exactly 0..n-1, at most as many as
  the size holds (`Config.MAP_SIZE_SLOTS`). **Every building
  kind** is listed under its village (walls, gates, the town hall, huts, and farms, markets,
  barracks, the worker camp, towers...), so scenarios draw their prebuilt buildings into their
  maps and `Scenario.prebuilt` with its placement rules goes. Each building is
  `{"id", "kind", "position", "flip", "material", "upgrade", "hp", "construction"}`; `flip`,
  `upgrade`, `hp` and `construction` may be left out on import (defaults below), export
  writes them all:
  - `material`: optional. Written only for a kind that has materials today (walls, gates, wall
    towers, huts, the town hall), and then required; a kind without materials (a farm) has one
    look and no `material` key, and import refuses one there. More kinds get materials later.
  - `id`: an integer. **Buildings and objects share one id space**: no id appears twice in a
    file (the loader checks). A new id is the highest in use plus one, so a number freed by
    something removed may be used again later; a save writes its map and its game state
    together, so the two always agree. A building's game id (`nid`) is its map id.
  - `flip`: ignored for kinds that don't flip (`BuildingData.flips`: walls and gates).
  - `upgrade`: the in-game level, at least 1 (1 for a kind with no upgrades), valid for the
    kind. (Not `level`, which in this model is the height.)
  - `construction`: 0 to 1; 0 not started, 1 a finished building (most are 1), in between a
    construction site.
  - `hp`: 0 to 1, a share of the max HP (it survives balance changes); 0 is devastated.
    Ignored unless `construction` is 1.
  - **The line:** the map holds what you'd see in a screenshot, the save what you'd only learn
    by clicking (workers, stores, a tower's bench, research, offers, queue, timers), keyed by
    the building's `id`. Units are never in the map, a scenario's garrison included.
  - **No building is without an owner**: each nests under one village. Whatever anyone may
    claim is a map object (a ruin, a mine, an unlock site), never an ownerless building.
- **Structures** of several tiles (§4.2) replace today's `volcanoes`. Their tiles hold their
  level and ground and nothing else of the exclusive layers (no plant or fluid, as for every
  structure), and no road, decoration, building, object or spawn. A road may lie on a
  one-tile structure only if the structure doesn't block (a market stall, a cart), never on a
  blocking one (§4.2).
- **One map format, one reader and writer** (`MapJson`). A save carries its map as this JSON
  text in its compressed body (the header stays small for the save list); co-op sends it to
  clients the same way; the baked title maps become such files. `MapData.to_bytes` and
  `from_bytes` go. The map document says what
  stands on each tile and where things are; the save keeps the rest (how far along, how hurt,
  whose; units, resources, fog). The editor can open a save's map.
- **Tile state that changes in play is map data**, so a save's map shows it: saplings
  (allowed in files; the generator still never makes them, the editor may paint them),
  felled trees, stumps and large stumps, plants and decorations cleared by a building.
- **Not stored:** village links (whether two villages are joined follows from the roads),
  bridges, fords and chasm bridges (road over fluid or chasm), burnt and snow-laden looks.

### 15.2 Old data

- Old saves stop working (`SaveGame.FORMAT` goes up).
- **The game loads only version 9.** Older map files are converted only by the
  **editor**, for now (support for them may be dropped later; there are no players' files
  yet). The nine built-in maps are converted once and saved in the new format, without
  regenerating them: hand edits are kept (`.claude/rules/scenarios-and-maps.md`).
- The conversion: everything goes to level 0, mountains to +2. Zones become ground plus plants
  (steppe becomes sand, oak woods become grassland with oaks, and so on; heath and swamp get
  only their ground, the meadow its meadow plant). A beach becomes sand, except in a swamp,
  where it stays mud (and slows walking, as today). A city's houses on
  mountain tiles become house structures on level-0 cobbles; a volcano's tiles get cinder.
  Old decorations split: cacti and reeds become plants; boulders, lava rock, charred stumps,
  city rubble and the dry well become decorations. Charred stumps on old forest tiles (the
  ash land's woods, which block and are chopped today) become dead pines instead, drawn
  charred on the ash. Dead trees in ash land and heath become
  dead pines, in a pine forest dead pines, in oak woods, meadow and the city dead oaks, in
  steppe (sand) dead desert ironwood, in swamp (mud) dead willow. A tree on a ground its
  species can't stand on (on a beach, on old steppe) is dropped and the ground kept. Today's
  forest floors become grassland variants painted on the old forest tiles. All water becomes
  fresh water (salt water comes with the new generator and v9 files); lava is shallow on its
  rim (a lava tile with a non-lava tile on one of its four sides) and deep inside.
- The file's other parts: a village's `pieces` become `buildings` (finished, full HP, upgrade
  1 unless the old file says otherwise), the villages' spawn lists and `water_spawns` become
  `spawns`, `volcanoes` become volcano structures; `crossings`, `beach`, `village_links` and lagoons
  go (derived or dropped).

## 16. Open

- The effect of each low plant, and the farm penalty below nine fertile tiles: open,
  tried in the balancing bot once the model is being built.
- Line of sight (§3.5): a spec of its own; the step-per-level rule holds until then.
- The generator spec: the next spec, its own document.
- **Left on purpose for later specs:**
  - When and what spawns from a chasm (§3.3), and falling into one, if ever (§3.4).
  - Replanting trees by foresters (§5); how a forester takes stumps, once they exist (§5.1).
  - Desert scenery such as wells and half-buried ruins (§8.6); jetties and piers on the Coast,
    which would stand on water and need an exception (§10).
  - Ambient animals, such as harmless beach crabs (§10); new sea-monster kinds and lava
    monsters (docs/enemies-design.md).
  - Dead giants (§5) and giants of species other than oak.
  - A looted look for treasures, as a decoration they leave (§15.1).
  - The animations (§6) when the game is built: bubbles and steam over hot springs and lava,
    butterflies and birds over flower fields and woods.
