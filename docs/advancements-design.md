# Veliron's Outpost: advancements (design)

Status: **built**. Tested by tests/advancement_bot.gd. Every number
lives in the data, never here: each advancement is an `AdvancementData` in
`data/advancements/<id>.tres` (its conditions and effects documented in the class), the tiers
and category names in `scripts/core/config.gd` (`ADVANCEMENT_TIERS`, `ADVANCEMENT_CATEGORIES`,
`TARGETING_*`; Better targeting's rule per kind is `targeting_better` in `data/military/` and
`data/summons/`). The research is `Research` (one per village), the effects are read where they
apply through `Village` (`adv_bonus` for the shares, summed by field name like the relics'
`relic_bonus`; `adv_with` for the rest; `max_piece_level`, `walk_bonus`, `targeting`,
`kill_gold`, `crit`, `recruit_cost`).
Scope: what advancements are, how they are researched and unlocked, exclusive choices, the
targeting advancements, the list, and the categories and the research dialog (§8,
`ResearchDialog`). The town hall (where research happens) is in
docs/village-design.md.

## 1. Why

- **Mid and late game have little new to decide.** Once the walls stand and the army is
  specialised, the game asks the same questions. Advancements give a long-term goal and
  village-wide choices: lasting upgrades, some of them real forks.
- **Within one game only.** Advancements are unlocked during a game and gone when it ends.
  No meta-progression: it would change the balance of every scenario and every bot baseline,
  and a co-op game would mix players with different unlocks. Statistics across games may come
  later, but they never change gameplay.

## 2. Research

- At the **town hall**, one research at a time, paid with **gold plus research time**
  (`Config`, per advancement). A single queue is easy to read. The gold is paid when it starts;
  cancelling gives back what is left of it by the research done, as for a construction site.
- **Food and building material** may be part of the price too, beside
  the gold (any mix of the three, per advancement). Paid together when the research starts; a
  research that can't pay all of it can't start. Cancelling gives back the same share of each.
- While research runs, a **golden bar** over the town hall fills with it (like a construction
  site's progress bar), so it can be followed without opening the hall's panel.
- The hall's panel shows the research under way and opens the research dialog
  (*Research...*, §8.3): every advancement with what it does, its conditions (met or not),
  its cost and time.
- **Icons:** every advancement has its own (`Config.advancement_icon`, drawn by
  `tools/art/icons.py`, `ADV_ICONS`), shown in the research dialog, the library and the
  hall's panel (the `{adv:<id>}` text token). One badge for all, its ring telling the tier
  (iron: tier 1, gold: tier 2), so a new advancement needs a sign in `ADV_ICONS`
  (advancement_bot checks every one has its icon).
- **Town hall levels are the tiers:** level 1 has no advancements, level 2 opens tier 1,
  level 3 opens tier 2. Upgrading the hall is the gate to the second half.
- **A devastated town hall pauses research.**
- **Unlock conditions**, any mix of:
  - a wave reached;
  - prerequisites (other advancements): this makes it a tree;
  - the town hall's level;
  - **deeds**: counts from the in-game statistics of *this* game ("X melee kills", "explore
    half the map", "find a volcano", "gold earned" from any source: `earn.gold`). Deeds never
    read statistics from earlier games.
- **Bonuses add up** with relics and other sources; the same advancement can't be had twice
  (Drill I and Drill II are two advancements).

## 3. Exclusive choices

- The tree is mostly open: everything can eventually be researched; cost, time and
  conditions decide the order.
- A few pairs are **exclusive**: researching one locks the other **for good**. They are rare,
  only where two options contradict each other, and the town hall's panel says clearly before
  research starts that the choice is final (a confirmation naming what it locks).

## 4. Whose advancement

- **Each player has their own.** An advancement helps only the village that researched it,
  unless it says explicitly that it is for all players.
- **Shared vision** is one way: the researcher sees the other players' surveillance; they
  don't see theirs unless they research it too. What it sees there it also knows (it is explored).
  It is offered only with more than one village.

## 5. Targeting: better or manual (exclusive, tier 1)

The default for every unit is "nearest the village centre" (docs/military-design.md): an enemy
that broke in comes before one standing outside a gate. Scenario rules that override targeting
(an octopus arm holding one of ours first) stay above both advancements.

### Better targeting

No control per tower; every tower in the village uses a better rule **chosen by its stationed
unit's kind**:

| Unit | Rule |
|---|---|
| Archer | the default (the baseline) |
| Swiftbowman | weakest first |
| Crossbowman | strongest first |
| Apprentice | weakest first (small hits finish things off) |
| Fire mage | the biggest group, for the most damage on impact |
| Ice mage | the most slow gained (below) |
| Spatial mage | the enemies its throw-back affects first |
| Acolyte, inquisitor | unholy first, then the default |
| Death Priest | strongest first, only when he picks (his ray stays on its enemy) |
| Earth elemental | strongest first (it is the tank) |
| Fire elemental | groups first |
| Thornling | fastest first |
| Healing mage, high priest | no change (they don't target enemies) |

**The ice mage's rule: the most slow gained.** Its frost blast slows an area
(docs/military-design.md §3c), so the best target is the one whose blast adds the most slow, not
the fastest enemy. For each candidate, every enemy that would be in its blast (what the blast
can reach: never the dead or a faded ghost) counts the slowdown it would get there minus the one
it already walks with (never below 0), times its unslowed walking speed: slowing a fast enemy
counts for more, as "fastest first" meant. The candidate with the highest sum goes first; ties,
nearest the centre as always. Only strength counts, not a running slow's time left: simpler, and
the mage shoots often enough that a slow about to wear off is renewed soon anyway. The old
"fastest first" spread the frost only by accident (it reads the current speed, so a slowed enemy
sinks down the list, but a slowed fast one can still outrank an unslowed slow one); this rule
spreads it on purpose. Thornlings keep "fastest first".

The sum is dear (every candidate against every enemy near it), so the mage works it out only
when it is about to shoot, and between shots keeps facing its last target. It looks only at
enemies within its tower's range plus the blast's radius: no enemy further out can be in the
blast of a target in range, so nothing is lost. (`Targeting.slow_gained`, `picks_on_shot`; the
rule is "frost" in `targeting_better`.)

### Manual targeting

Every **tower** (wall towers, watchtowers, the town hall's tower; not barracks sorties) gets a
switch: **nearest the village centre** (the default), **weakest first**, **strongest first**,
**fastest first**, **support first**.

- "Support first" goes for the back line of a wave: enemy kinds with the `support` flag in
  the enemy files (`EnemyData.support`, a hand-kept list: witch, necromancer, spider mother, siren, Legion
  banner-bearer, Legion marshal, the Crowned King; docs/enemies-design.md §12), then falls
  back to the default.
- The setting belongs to the **tower**, not the unit: it stays when the unit changes, and for
  some units (a healing mage) it changes nothing. The tower's panel shows it with a button to the
  next rule (command `set_targeting`).
- A summoner's elementals follow their tower's setting (Better targeting: their own kind's rule).
- Barracks sorties keep the default under both.
- **How it is built:** `Targeting` gives the rule (by kind or by the tower's switch) and sort
  keys; `MilitaryBehavior.enemies_near` and the elementals' target choice use them, below the
  scenario overrides and spider eggs last, with nearest-the-centre breaking ties.

## 6. The list

This is the starting list; amounts, costs and
conditions are data values (`data/advancements/`), agreed when built.

### Tier 1 (town hall level 2)

- **Walls, gates, wall towers and watchtowers to level 4** (one advancement for all four
  kinds). New art per material from `tools/gen_art.py`, a real cost: seven materials.
- **Better targeting *or* manual targeting** (§5).
- **Faster attacks** for every unit (a share). "Every unit" is the army, not the hero.
- **Forester, farmer, gatherer and builder walk faster.**
- **Thick-skinned:** +100 % max HP for every villager, never the hero or the army. Only the
  max rises: a hurt villager keeps its HP and heals the rest at home at the usual rate.
  Costs food as well as gold (§2): it is about the villagers.
- **Raised platforms:** a share more range for every **tower**: the
  watchtowers, the wall towers and the town hall's tower post (the Field Command's too). What the
  tower's unit reaches grows (its shots, a healer's or High Priest's reach there), and with it what
  the tower sees (sight is range plus `TOWER_SIGHT_BONUS`). Never barracks sorties, units in the
  field or the hall's bench: the range is the tower's, built higher, not the unit's. It adds to
  the Hawk-eye relic (same effect, `tower_range`). Not exclusive. It is one of the strongest of
  the tier (every manned tower shoots earlier, every wave), so it is priced and gated like
  Faster attacks or dearer.
- **Drill I:** a unit's level-up (e.g. level 3 to 4) costs a share less, both the gold and the
  XP needed at the training grounds. Never a specialisation (that is §6 tier 2's own choice).
- **Caravan rights:** one more trade caravan in transit at once (docs/market-design.md). No
  condition beyond the tier.
- **Butchery *or* Tanning:** a corpse brought home (by a gatherer, or the hero in Gather mode:
  both deliver through `GatherJob`) gives a share more food, or a share more **corpse gold**
  (docs/GLOSSARY.md: kill gold vs corpse gold). Both are the same share, at least 1 more, and
  nothing on a corpse that gives none of it: the enemy files (`data/enemies/`,
  `collect.gold` / `collect.food`) decide which half pays. Food corpses are the common
  kinds (goblins, orcs, wolves, ghouls); gold corpses are fewer and richer (vampires, spider
  mothers, witches), so the choice depends on what a map sends. They are a pair because they
  are two trades on the same corpse, and either opens Skilled looting. Tanning keeps its name
  on a skeleton or a thief too: the pair reads better than an exact word. No condition beyond
  the tier: the only way into Skilled looting must not come late.
- **Shared vision** (co-op, one way, §4).
- **Eye for vital points:** melee units, and the hero while she fights with a melee weapon
  (`Hero.has_melee_weapon`), sometimes strike critically; a deed condition: melee kills, the
  hero's included (`kill_by.melee`).

### Tier 2 (town hall level 3)

- **Walls, gates, wall towers and watchtowers to level 5.**
- **More damage** for every unit (a share).
- **Drill II:** as Drill I, adding to it.
- **Master builders** (faster building) ***or*** **cheaper repairs.**
- **Cheaper specialising *or* cheaper base units** (recruiting).
- **Hall quarters:** the town hall becomes a home for **one villager**,
  so the population cap is one higher (docs/village-design.md §3a). Needs Thick-skinned. Costs
  food as well as gold (§2), a lot of it: a villager more is a lasting gain, paid in what grows
  villagers. Any role lives there; new villagers fill the huts first and the hall last, with no
  choice for the player: the hall is the safer home (it takes many blows, a hut one), and letting
  the newest recruits pick it would empty the huts and quietly take away the risk of a burning
  hut. A **devastated** hall kills its resident wherever they are, as a burning hut does; once the
  hall is repaired the room is free again. Not exclusive.
- **Skilled looting** (needs Butchery or Tanning): more **kill gold** (what it is: better at
  taking what the fallen carry), the step after making the most of the corpses. A deed as
  well: gold earned this game, so it comes to a village whose economy already runs, not as
  an early gold engine.
- **Guild partners** (a lower guild tax, adding to a Toll charter) ***or*** **Camouflaged carts**
  (needs Caravan rights). With Camouflaged carts, most enemies don't
  notice the village's own trade caravans on any trip, home included. They don't hold a cart at
  the market, don't make it turn back and never go for it, so it drives past a wave untouched.
  Harm meant for something else still lands (a cleave, splash, a blast): not being noticed isn't
  being invulnerable. Thieves are the exception because robbing caravans is what they are for;
  they keep every rule of docs/market-design.md §5. The guild's own carts are nobody's and get
  nothing from it. It replaced *One more caravan* (old saves load that as this, the same slot):
  one caravan more was a number, this changes how trading between waves feels. Both need a deed: sales delivered, of any kind (`trade.sold`: goods or
  an item, to the guild or to a player; buying doesn't count), so they come to a village that
  trades. Guild partners needs Caravan rights too: both halves of a pair need the same
  (§8.2).
- **Swift aid** (co-op, needs Shared vision; costs food as well as gold). Between villages the
  hero walks into one town hall and out of another at once. In co-op she mostly travels between
  villages to help, and the walk across the map is what makes help come too late; this
  shortens that walk without making her faster anywhere else. A hall is open while its village
  stands and has researched it, and the hall is at the advancement's level or higher and not
  devastated (`Village.hall_open`). Every open hall connects to every other: there are no
  links between pairs to keep track of. She may use them only while her own village's hall is
  open, so the research is what opens the way to her, and two allies' halls are no use to a
  hero whose village didn't pay for it. Only her trips to a post use it (to the village she
  supports, and home when she leaves Support), and only when walking to one open hall's door
  and on from the other's is shorter than walking; one passage per trip (`Hero._passage_way`).
  The passage is instant, with no cooldown or charge: the price is the research and two
  halls at that level. If a hall closes while she walks to its door, she plans again. Nothing
  new on the map: she goes in at one door and comes out of the other, and the log says so.

- **Murder holes** (needs Raised platforms): the barriers (walls, gates and wall towers) now
  and then strike back at an enemy hitting them in melee, costing it a share of its own max
  HP. Every barrier, the pieces enemies stand at and hack: a wall tower is part of the ring
  like the wall beside it, and the player reads "the walls strike back" as the whole ring
  (`BarrierPart.strike_back`). Only melee blows (damage category
  `melee`, an octopus's arm too): an archer or a caster stands off and is out of reach. A share
  of the attacker's max HP rather than a number, so it keeps pace with the waves and difficulty
  on its own, and the big ones lose the most; the chance stays small so it is a bonus, not a
  defence plan. What the player sees is stakes of wood shooting out of the ground under the
  attacker (the same for every material), as big as the attacker so they fit a rat and a
  rider alike (`Config.SPIKES_FX_*`); no log line. A kill pays its gold and counts under
  the statistics' *by fortifications*, a source meant to hold any later kills by the walls
  themselves.
- **Clean woodcutting *or* Crop rotation** (both need Quick feet): the village's economy leans
  towards wood or towards food, a contradiction of focus like the other pairs. Clean
  woodcutting gives a forester's trip a chance of one more building material; the
  Woodcutter's axe relic chops faster, which mostly fells trees sooner, so this is the one that
  raises the yield. Crop rotation makes farms yield a share more, adding to good ground and
  the Harvest idol. The two are tuned to about the same gain.
- **Fearless** (needs Thick-skinned): everyone who flees from enemies (villagers, explorers,
  the hero in Build, Explore or Gather) runs only from an enemy right next to them, and is
  clear sooner, both distances shrunk by one share. Planning around danger (explorers and the
  hero choosing a route away from camps, the build queue skipping sites near enemies) keeps its
  distances: it is about not panicking, not about walking into camps. A deed: a villager has
  died this game, of any cause (the statistics' `lost.*`); a retirement doesn't count. The
  village has seen death and stops running from it.

The market's three (Caravan rights and this pair) are there exactly where a marketplace can be built (`Game.market_enabled`):
always in free play and co-op, in a scenario only if it allows a marketplace. Elsewhere they
are left out of the list, not shown locked.

## 7. Scope and other modes

- **Campaign:** off unless a scenario switches it on (`Scenario.advancements`) and has a town hall
  (`Scenario.town_hall`, docs/village-design.md §3c). Never in the title backdrop.
- **Save:** researched advancements, the research in progress (with what was paid for it, every
  resource: format 10), exclusive locks and the manual targeting setting of every tower
  (`SaveGame.FORMAT` 7), and the town hall's resident (a villager's home is its hut or the hall). The deed counters are the statistics',
  which the save holds already.
- **Co-op:** the host researches; a client sees its own village's research (the snapshot) and
  its towers' settings.
- **Commands:** `research`, `cancel_research`, `set_targeting`.
- **Library:** an Advancements tab, a section per tier, by category within it, built from
  `Config`.
- **Tests:** `advancement_bot` (conditions, research and cancelling, a devastated hall pausing
  it, exclusive locks, each effect, both targeting modes, the save, shared vision, a food price paid
  and refunded, the hall's resident, its death and its save; the tree's rules and its layout; the
  research dialog: tabs, selection, Research and Cancel, where it opens, the hall's panel; library_bot
  the library's order). The balancing
  bot's `research` policy researches at random (docs/balance-bot-design.md §3).

## 8. Categories and the research dialog

The categories are `AdvancementData.Category` (each advancement's `category`; names in
`Config.ADVANCEMENT_CATEGORIES`), the
dialog is `ResearchDialog` (ui/dialogs/research_dialog.tscn: its tabs `ResearchTab`, the tree
`ResearchTree` with its nodes `ResearchNode`, the details `ResearchDetails` with their
`ResearchCondition` rows). The dependencies between the
advancements are being reorganised to fit the tree's rules below; new advancements come
after that.

### 8.1 Categories

Every advancement belongs to one of four **categories**, by what it improves:

- **Arms**: the army in a fight (targeting, attack speed, damage, crits, Drill, recruiting and
  specialising costs).
- **Stronghold**: walls, towers, building and repairs (Fortifications, Raised platforms, Murder
  holes, Master builders / Cheaper repairs).
- **Hearth**: villagers, food, materials, population (Quick feet, Thick-skinned, Hall quarters,
  Fearless, Clean woodcutting / Crop rotation).
- **Frontier**: everything outside the walls: trade and caravans, loot, vision and exploring
  (Caravan rights, Guild partners / Camouflaged carts, Butchery / Tanning, Skilled looting,
  Shared vision, Swift aid).

- **Only a grouping.** A category changes nothing in play: no queue per category, no gating
  between categories, no building of its own. The one research queue of §2 stays.
- **Not for the hero.** Advancements are for the village; one that also helps the hero (a crit
  with a melee weapon, building) does so on the side. There is no hero category.
- **Chosen for the tree as a whole**, never to fill a category in a particular mode or
  scenario. The filters of §6 (market-only, co-op-only) stay: an advancement whose effect can't
  happen would be research wasted.
- **Look:** each category has an emblem (Arms crossed blades, Stronghold a crenellated tower,
  Hearth a hearth fire, Frontier a compass rose) and tints the inner disc of its advancements'
  badges (Arms dark crimson, Stronghold cold slate, Hearth warm umber, Frontier deep moss), so
  the category shows wherever the icon does; the ring still tells the tier.
- Still two tiers (town hall levels 2 and 3); a third tier is not planned for now.

### 8.2 The tree and its rules

Each category's advancements form a small tree, drawn from `needs` and `excludes` alone (no
positions in `Config`): **tier 1 is the bottom row, tier 2 the top row**, a dotted line between
them, lines going upwards from what is needed to what needs it. Each connected group gets its own
columns, in `Config` order. The edges come in these shapes:

- **I:** B needs A.
- **Λ:** D and E both need C; both can be researched.
- **T:** G and H both need F and exclude each other; the bar between them is the exclusion,
  its stem goes down to F.
- **Bar alone:** an exclusive pair with no parent (e.g. a tier-1 pair, which has no row below).
- **Upside-down T:** a node above a pair's bar needs *either* half. In `Config` its `needs`
  names both halves; a `needs` naming both halves of a pair is met by either (both can never
  be had). Every other `needs` means all of them.

Rules, checked by advancement_bot, so the tree can always be drawn. A need also stays within
its category, one tree per tab:

- A `needs` runs from tier 1 to tier 2 only, never within a tier.
- Both halves of a pair have the same `needs` (Guild partners needs Caravan rights, like
  Camouflaged carts).
- A `needs` names both halves of a pair or neither, never one half alone.
- **Every advancement has an edge** (it needs something, is needed, or is half of a pair).
- An advancement hidden by a filter (market, co-op) is linked only to others hidden by the same
  filter, so no shown node loses an edge or needs something never offered.

### 8.3 The research dialog

Opened by *Research...* in the town hall's panel (also at hall level 1: everything greyed out,
the conditions saying what is missing, for planning ahead). A HUD popup: the X or Esc closes it.

- **Heading:** one tab per category (emblem and name; on a narrow screen the emblems only, the
  selected tab's name below the bar) and a square X. The selected tab is highlighted. A tab
  with nothing offered in this game is hidden. No marks on tabs.
- **Tree:** the selected category's tree, icons only. A node looks:
  - can be researched: normal;
  - researched: normal, a green tick over it;
  - not yet (conditions unmet): greyscale;
  - locked for good (the other half chosen): greyscale, a lock over it;
  - under way: normal, a golden pulse behind it as a halo; no progress shown on the node;
  - selected: the tab's highlight (with the halo too when it is the research under way).
  A line is bright once its parent is researched, dim before; a pair's bar is bright once a half
  is chosen; an upside-down T's stem once either half is researched.
- **Details:** below the tree in portrait, beside it in landscape (`Layout.portrait`): name,
  icon, description, the conditions (each met or not), then at the bottom the reason it can't
  start now ("Needs: Wave 10", "Another research is under way"), and one button: *Research*
  (with cost and time) when it can start; for the research under way its progress bar above
  *Cancel*; otherwise disabled ("Researched", "Locked by Manual targeting"). The confirmation of
  §3 for a final choice stays. The details are as tall as the tallest of every advancement
  offered (with room for its longest possible reason, which `Research.possible_errors` builds
  from the same texts its refusals use, so a reworded refusal can't make the dialog jump), so
  the dialog keeps its size while you click or tab through them.
- **Selecting:** a tap or click on a node; no hover tooltips (the same for touch).
- **Opening:** on the tab of the research under way, else the tab last open in this game (not
  saved), else Arms; selected is the research under way, else the tab's first that can be
  researched, else its first node.
- **Keys:** left and right step through the selected node's tier, up and down go to the other
  tier, to the node nearest across (straight over or under if there is one, else diagonally);
  the arrows are the dialog's, so they don't move the view while it is open (WASD still do; docs/ui-design.md §11); Tab / Shift+Tab switch tabs (skipping hidden ones), Enter presses the button, Esc closes. The dialog stays open after *Research* or *Cancel*.
- **Town hall panel:** *Research...* always reads so; the research under way is a plain text
  line (its icon and name, no time, not clickable; "paused" while the hall is devastated). The panel has no *Cancel research* any more:
  cancelling is in the dialog. The golden bar over the hall stays.
- **Library:** the Advancements tab keeps tiers as its sections, sorted by category within each.
