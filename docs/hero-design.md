# Veliron's Outpost: the hero (design)

Status: **built; describes the current code**. Tested by tests/sim_bot.gd (modes, XP, levels,
training, downing), tests/world_bot.gd (Explore claims and loot) and tests/coop_bot.gd (Support).
Scope: why the hero works the way she does: her panel, her modes, healing, XP, levels, being
downed. Her numbers are in `data/hero/hero.tres` (`HeroData`: stats, levels, XP per action, her look),
the shared ones in `scripts/core/config.gd` (`UNIT_REVEAL`, `TRAIN_XP_DIFFICULTY`); the behaviour is in
`scripts/units/hero.gd`. See docs/military-design.md for units and training grounds,
docs/world-objects-design.md §9 for the special objects she claims and loots.

## 1. Summary

- **Half villager, half soldier**, with a sword. One per village; she starts in its centre.
- **Her post** (`Hero.home()`) is the village centre (in Support mode the supported village's).
  The centre is the path crossing of the 7×7 village; idle, she stands there. Her **home** is
  the **town hall** beside it (docs/village-design.md §3a): in Rest mode she goes inside and
  heals fast (§4.7, §5). She changes equipment there, only while idle at her post (§9a).
  A campaign scenario can give her another (`Hero.home_override`, scenario 7: her tent outside
  the walls until she is let in); everything below about "the centre" (standing guard, the leash,
  resting, healing, reviving) is then about her tent.
- **No hut, no upkeep:** she eats nothing, doesn't count as a villager or towards the hut cap,
  and isn't in the villager list. She is the player's one flexible agent, not a population
  unit, so losing her never starves or shrinks the village.
- **The player picks her mode**; she carries it out on her own. Seven modes: Protect (default),
  Build, Explore, Gather, Train, Rest, Support (co-op only). An order to attack a monster camp
  overrides the mode until the camp is cleared.
- **XP** comes from fighting, building, exploring, looting and gathering. She spends it on her
  own levels, or passes it to a unit at the training grounds: the one decision that makes her
  XP a real trade-off.
- **Downed** at 0 HP: she loses her unspent XP (never her levels) and comes back when the wave is
  over, or, downed between waves, when the next one begins.

## 2. Base stats (`HeroData`)

`data/hero/hero.tres` holds her base stats and the tunables of each mode (speed, sword, sight, alert
radius, leash, build efficiency, reveal radius, gather capacity, training rate and pause, rest
regeneration). The design points behind them:

- Her HP and damage at level 1 are the start of the level curves (§7).
- In the villager jobs she is deliberately a little worse than the specialist (half a builder's
  speed, a smaller reveal radius than an explorer, a smaller load than a gatherer). She can fill
  a gap, but never replaces the villagers.
- `leash` bounds how far Protect chases, so she can't be lured across the map; `alert_radius`
  makes her react to the walls, not just the gates.

## 2.1 Her look in a game of several villages

- Alone, she wears a crimson cape and plume (`unit_hero`). With more than one village (co-op, or a
  local multi-village test game) each hero wears her own village's colour instead
  (`Hero.art_name`, art `unit_hero_c<i>` per `Config.VILLAGE_COLORS` entry): eight heroes on one
  map are otherwise identical, and a player must find their own at a glance.
- The plume takes the colour itself; the cape a darker shade of it, so it still reads as cloth
  among the dark art (the UI colours are bright).
- Every peer derives the art from the village's colour, which the lobby fixes for all of them, so
  the same hero looks the same on every device without replicating anything new.

## 3. The top-bar button and the panel

- **Top-bar button:** the hero icon and her XP. A health bar runs along its bottom (green, yellow,
  red by share; empty while downed), and it is tinted red while she is downed, so her state is
  readable without opening anything.
- **The panel**, top to bottom: a title with her mode's icon and word; level, HP and XP; one icon
  button per mode, the current one framed (Support only with more than one village; in Support a
  second button names the village she helps and cycles); *Level up* (disabled without XP, and for
  a village you aren't playing); "Now: ..." (what she is doing right now) with a one-line hint for
  the mode; for Train, the unit, its progress and her leftover XP and the pause countdown; *Go to
  hero* (the H key), which goes to where she fell while she is downed.
- **Mode icons** (`HeroModeData.icon`, `data/hero_modes/`) are wordless on purpose: shield,
  crossed hammer and saw, globe, wheelbarrow with bones, straw dummy, "Zzz", handshake.

## 4. Modes

Changing the mode drops whatever she was doing: the old job, any training, any fight. Explore and
Gather put down loot she is carrying (§4.3, §4.4). The new mode starts at once, wherever she is,
with no rest first, so a mode button is always an immediate command:

- **While she flees** (Build / Explore / Gather) she stops running and takes up the new mode
  out there. Protect fights the enemy she ran from if it is in sight, else she walks back and takes
  on what comes her way (even beyond the leash). Only a switch to another of the three villager
  modes with an enemy still close keeps her running (`Hero._stop_evading`). A camp order stops the
  running too.
- **Her sword's cooldown** runs in every mode, also while she flees, and no mode change resets it:
  switching modes back and forth must never give an extra blow (an exploit that would otherwise
  be the best way to fight).
- **Build / Explore / Gather out in the field** with nothing to do yet: she walks back to the centre
  and starts work as soon as there is some (`CivilianJob.is_idle`).

### 4.1 Protect (default)

- She waits in the village centre. The choice of enemy is rethought often (`Hero._pick_enemy`).
- **Who counts:** any enemy her weapon can hit that is within her reach, wherever it stands (even
  past the leash or where she can't walk): she strikes it from where she is, so it can't lure
  her. Further off, ground enemies within the leash of the centre that are inside the walls, near
  the wall ring (docs/siege-design.md §6) or within her sight while she is outside. Beyond the
  leash herself (another mode took her out there) enemies in sight count wherever they are, so
  she fights her way back instead of standing helpless.
- **Priority:** inside the walls first (a breach is the worst case); otherwise one score in tiles
  of walking (`Hero._target_cost`, weights in `HeroData`): close beats far, and an enemy in a group
  beats one alone by a little. Close counts most, because walking time is time not fighting; a
  group counts per enemy near it, because cutting into a pack slows the part of the wave that does
  the most damage together, but only a little: a stronger pull drew her into fights she lost. Max
  HP doesn't count: preferring strong enemies (traced games, easy) made her go down more and kill
  less than going for the nearest.
- **She sticks to her target.** She keeps it while it is still one she would pick, and leaves it
  only for one clearly better (`switch_margin`; an enemy inside the walls always is), and never
  for anything while she can strike it. Without that, near-equal enemies won in turn at every
  rethink and she turned back and forth between them without landing a blow.
- **A target that gets out of her reach past the leash** while she is inside it is let go at once
  (`Hero._slipped_away`): she doesn't step over the line after it. Rats on her
  village's farms are the exception.
- **When her target falls** she looks for the next one at once, and only walks home when there is
  none: otherwise she would turn towards home for a moment after every kill.
- **She chases on a path planned for where the enemy is**, and plans again only once it has moved
  well away from there (`chase_drift`, at most every `chase_replan_every`), when the path is
  walked or when the target is a new one: each plan turns her a little, and an enemy steps onto a
  new tile all the time.
- **Enemies out of her reach that she can't get to are not picked** (a wrathwood in the
  forest, a monster in deep water with no shore close enough): she would stand at the edge forever.
- **Last priority: rats on farms.** With nothing else to fight she goes for rats on her village's
  farms, however far out, because nobody else would and they eat the food the village lives on.
- **Flyers** are never chosen while her weapon can't reach them (the default sword can't; the lance
  and throwing axes can, `Hero.reaches_flyers`, docs/items-design.md §6). When one hits her and her
  blow is ready she strikes back once (`counter_strike`), so she isn't a punching bag but is no anti-air.
- With no target she walks back on a real path from where she stands (never teleports, never a
  step back to her tile's centre first) and keeps looking on the way.
- She doesn't flee in this mode: Protect is the mode where she is meant to be in danger.

### 4.2 Build

- Like a builder (the shared `BuildJob`) at reduced efficiency: next site, upgrade or tear-down,
  then home. She runs from enemies like a villager. Her value is as a second builder when the
  village is short of one.
- On a site she puts her weapon away and her arm hammers, while her body stands still
  (`Hero.build_motion`; docs/items-design.md §6.1).

### 4.3 Explore (`HeroExploreJob`, docs/world-objects-design.md §9.1)

She runs from enemies like a villager. She re-picks her task often: highest priority first, then
the nearest, from what her village has found and she can walk to. The ordering is about what only
she can do and what is most valuable first:

1. **Claims:** awakened unit-unlock sites and unclaimed ruined watchtowers. A site unlocks its unit
   for every village; a ruin becomes her village's, to be restored by a builder. These come first
   because they unlock whole parts of the game.
2. **Unguarded treasures,** first come, first served, so co-op villages race for them. She carries
   the loot home and is paid there (a shrine's blessing gives XP); other villages get an Info
   message.
   - Dropped loot counts as a treasure too, without paying XP again (no farming a drop).
   - **Dropping:** downed on the way, or a changed mode, leaves it on her tile for the hero or a
     gatherer to pick up; on the nearest free one if hers has a building on it or nobody can walk
     there (`CivilianJob._put_down`). A camp order keeps it. Fleeing doesn't drop it: running
     home is where she was going anyway.
3. **Exploring** unknown land like an explorer (the shared `ExploreJob`), with a smaller reveal
   radius.
- **Sites she fled from** (`HeroExploreJob._blocked_sites`): she sets a site aside together with
  the enemies she fled from and goes for another; with every site set aside she explores near
  them (fog near them counts extra, `Config.EXPLORE_*`) so she stays close, and looks again from
  time to time. Once none of those enemies is alive near the site it is wanted again. This keeps
  her from either suiciding at a site or abandoning it forever. A site set aside is remembered by
  its instance id, not the object: someone else may loot or remove it meanwhile, and a freed
  object is no safe dictionary key (`gdscript-gotchas.md`), so a freed site is simply forgotten.
- A task that is no longer wanted (looted, guarded, unlocked, claimed) is dropped.

### 4.4 Gather

- Like a gatherer (the shared `GatherJob`) with a smaller load. She only goes for safe corpses on
  explored land and picks up dropped loot first. XP is paid when a corpse is picked up, while the
  gold and food are paid at home as for any gatherer. She runs from enemies like a villager.
- She also carries **salvage** (a robbed or destroyed trade caravan's cargo) back to her
  village's marketplace like a gatherer, and earns extra XP for it (`HeroData.xp_salvage`,
  docs/market-design.md). Only Gather does this; exploring leaves salvage alone.
- **Dropping:** downed or with her mode changed she puts down the dropped loot, item or salvage she
  carries, as in Explore (§4.3), to be picked up again. Corpses, the fallen and the stolen gold
  found on corpses are lost. The same holds for a gatherer who is killed or retires. A camp order
  keeps her whole load (§4.5).

### 4.5 Attack a camp (an order, not a mode)

- Given from a monster camp's panel (*Attack with the hero*, command `attack_camp`); the camp must
  be found by her village and attackable, and she must not be downed. It is an order, not a mode,
  because it is a one-off goal with an end: she goes back to her mode afterwards.
- It overrides whatever mode she is in. She fights the camp's monsters, nearest first, and
  doesn't flee meanwhile. Hurt monsters don't heal, so retreating is not punished (the player can
  wear a camp down in steps; towers and barracks do it on their own once in range, so only the
  hero needs the order).
- Her mode's job lets go of its task as the order starts (`CivilianJob.reset`): the site, corpse
  or treasure she had claimed is free at once, so nobody waits for her while she is away. What
  she carries stays with her. Leaving a site for a camp doesn't count as fleeing from it.
- When the order ends, her job starts over from where she stands. If she carries something, she
  goes on as in a loaded game (`CivilianJob.resume`): exploring, she carries her loot home first;
  gathering, she collects more if there is room and something safe to fetch, else takes the
  fallen to the graveyard or salvage to the market and the rest home, and is paid as she arrives.
- A mode button is a new order: any mode (her current one too) cancels the camp order at once.
  The player is never trapped in an order.
- She gives the order up by herself when she can't get at any monster for a short time
  (`HeroData.camp_give_up`), so she never stands stuck on it.

### 4.6 Train

- **Needs** training grounds of her village with a unit stationed there that isn't at max level.
  **Without** she protects instead and drops any fight the moment a unit becomes ready, so
  selecting Train never leaves her idle and defenceless.
- **At the grounds** she walks to their work tile and passes on XP at a steady rate, never past
  what the unit's next level needs. XP needed is the kind's `train_xp` curve (`data/military/<kind>.tres`),
  scaled by the game's difficulty (`Game.difficulty`, `TRAIN_XP_DIFFICULTY`).
- When the progress is full the unit **levels up for free** (no gold).
- **The pause:** after each level-up, if she still has XP, she stops for `HeroData.train_pause` in
  **real** time, whatever the game speed, so the player has time to switch her mode and keep the
  rest of her XP. Without it the XP would drain into the next level whether the player wanted it
  or not.
- **Gold and XP mix 1:1:** the share of the next level's XP the unit already has comes off that
  level's gold price (`TRAIN_GOLD_DISCOUNT`; `MilitaryUnit.upgrade_cost`), so partial training is
  never wasted. Specialising costs its full price (training can't pay for a branch choice). A
  gold upgrade resets the unit's training progress. Training never specialises a unit.

### 4.7 Rest

- She walks back to the village centre, then to the hall's door and into the **town hall** (`Hero.in_hall`), fighting
  nobody and fleeing from nobody, healing fast (§5) until the player changes the mode. It is the
  "keep her safe" button. Inside she is out of sight and out of every enemy's reach (off the
  `melee_defenders` list, `Hero.IN_PLAY_GROUPS`, as when downed), like a villager in a hut.
  She is never in `villagers`: enemies that look at both lists must see her once.
- **Why inside:** the hall gives Rest a real trade-off against idling in Protect: she heals much
  faster but takes no part in anything, while in the centre she heals slowly and keeps watch.
- Any other mode, an order (a camp to attack) or a devastated hall brings her out at once, out
  of the door, and her mode walks her on from the path in front of it; with the hall devastated
  she rests in the centre at the slow rate. **The door** (`TownHall.door_spot`) is the middle of
  the hall's two front tiles, the face the porch and the big door are drawn on: walking in and
  out there reads as entering a building, where vanishing in the centre looked like a glitch.
  Inside, her place is still her post (the centre): resting and swapping equipment count there.
  A new or loaded game starts her inside at once. Her own village's
  hall only: in Support mode or with a scenario's `home_override` she rests where she stands.
- **Snoring:** a rising "z" (every third bigger) shows she is resting, from the hall's roof while
  she is inside, else over her where she rests (by the centre when the hall is devastated or a
  scenario has none, docs/village-design.md §3c), a cheap readable cue (co-op clients show it too).

### 4.8 Support (co-op only)

- Only with more than one village. Picking it without a target sends her to the nearest other
  village; the second panel button (`hero_support`) changes which.
- She walks there and **protects it exactly as in Protect mode**, relative to its centre and walls
  (`base()`), including rats on its farms. She heals idling in its centre and keeps earning XP.
- The village she helps can't give her orders, so help can't be turned into a hijack.
- **Downed** there, she revives in her own village after the wave and walks back.
- **Swift aid** (an advancement, docs/advancements-design.md §6): on her way to a post she may
  walk into an open town hall and come straight out of the one in the post's village, when that
  is shorter than walking (`Hero._passage_way`). Only her way to a post, never her other modes'
  trips.

## 5. Healing

- **Resting idle** at the centre of the village she guards, in any mode, heals her: idle means at
  home, not fleeing, no target, near the centre; after a short delay (`HeroData.rest_delay`) she
  regenerates up to max HP: slowly in the centre (`HeroData.rest_regen`), fast inside the town hall
  in Rest mode (`Hero.hall_regen`: a share of her max HP per second with a floor,
  `hall_regen_share`, `hall_regen_min`, so it keeps pace as she levels). The delay stops her
  healing in the middle of a fight she merely paused. Relics add to both
  (`data/relics/hearth.tres`, `hero_rest`).
- **Healing mages** heal her (every village's hero), by their tower's range or their own radius.
- Beyond that only a shrine's blessing (§6) and the Cleaver (docs/items-design.md §6) heal her;
  she doesn't use the villagers' home healing, so the village centre is the place that matters.

## 6. XP (`HeroData.XpAction`)

XP comes from every kind of work she does (a sword hit, with a bonus for the killing blow;
seconds of building; reveals of fog; claims; corpses picked up; treasures looted), so every
mode makes her stronger and Explore, Gather and Build are not a sacrifice. The weights are in
`HeroData` (`xp_<action>`, one per `XpAction`; library_bot checks they match).

- **XP is a fraction, shown whole.** Every amount is a float, so small rates and factors
  add up exactly instead of being rounded away per action. Everything the player sees
  shows it rounded down, so the *Level up* button only lights up once the full cost is there.
  Co-op clients only get the rounded-down value: they only show it.
- **Fighting hurt pays more** (`HeroData.low_hp_xp_below`, `low_hp_xp_top`): below a share of her
  max HP, her `hit` and `kill` XP is multiplied, rising in a straight line from x1 at that share
  to the top factor at 0 HP (`Hero.combat_xp_factor`). Why: being downed loses all unspent XP,
  so keeping her in the fight while badly hurt is a gamble the player can choose to take,
  and this makes the gamble pay. Only fighting gets it: uncovering fog or picking up corpses
  while hurt is not a risk worth rewarding.
- **Uncovering fog, always:** whenever she uncovers new tiles she earns `explore` XP, in every
  mode and whatever she is doing. Like every unit outside she explores the fog around her
  (`UNIT_REVEAL`, `FogLayer._unit_reveal`); in Explore her job reveals as well. A tile is new only
  once, so nothing is paid twice.
- Corpse XP is paid on pick-up, not at home; loot XP when the looting is done and not for
  picking up dropped loot again.
- **Shrines:** looting a shrine pays a bigger XP lump when she gets home, or instead heals every
  unit and her fully (`data/treasures/shrine.tres`).
- Training earns nothing. No other unit ever gains XP.
- Salvage brought back to the marketplace pays XP (§4.4).
- Debug builds: *+1000 XP* in the Debug dialog (command `_debug` "xp").

## 7. Levels (`HeroData` levels group)

- She spends her own XP in her panel (*Level up*, command `hero_level_up`), one level at a time:
  the player decides when, and whether to keep XP for the training grounds instead.
- **HP and damage** grow linearly across the levels (`HeroData.hp_at`, `damage_at`: `hp_levels` / `damage_levels`, from level 1 to `max_level`), and a level-up adds the
  max HP difference at once. **The XP cost** per step also grows linearly
  (`HeroData.level_cost`, `level_costs`). Linear, not exponential, so a late level is always within reach and
  the choice between levels and training stays alive. The per-level table is derived from these
  curves; read it off the functions rather than keeping a copy.
- **The effect:** glowing green chevrons rise over her head and she lights up for a moment (a hit
  meanwhile still flashes and doesn't cut the glow short), the log and a floating "Level N!" say
  so; co-op clients play it too.

## 8. The High Priest's blessing

- Inside a High Priest's aura her sword deals extra damage (the strongest aura counts):
  `Combat.holy_bonus(game, grid_pos)` in `Hero._strike`. See docs/acolyte-design.md §6. A tiny
  still halo shows over her while blessed. Her sword stays *melee* damage, so the bonus never
  turns it into holy damage.

## 9. Downed and revival

- **At 0 HP** she is downed: the log says who struck her down and how much XP was lost
  (Important); all unspent XP is gone, her levels stay (the penalty stings without erasing long
  progress); she drops any camp order and her mode's work, loot she carries is left on the spot
  (§4.3, §4.4); she leaves no corpse.
- **Revival:** when the wave is finished, or when the next begins (so one downed between waves,
  say at a camp, doesn't sit out a whole wave), she is back in her own village's centre at full
  HP, in the same mode. The panel says which. Campaign scenarios can turn revival off
  (`hero_revives`: away from home downed is a defeat).
- Commands that need her (attacking a camp) are refused while she is down.

## 9a. Equipment

Four slots (weapon, armour, accessory, movement), each with a default item that is exactly
today's hero; items change her by modifiers, never flat stats, so they stay worth having at
every level (`Hero.eq`: worn items' factors multiply). Items stay when she is downed. Only the
hero wears equipment. Her blade's reach, category and flyer rule come from her weapon
(`Hero.reach_to`, `weapon_category`, `reaches_flyers`, `can_hit`), so code that asks what she
can fight goes through those, not `HeroData` directly. What she wields shows in her hand
and in how she swings (docs/items-design.md §6.1). Everything else: docs/items-design.md.

## 10. The tutorial

- The guided tutorial sets her to **Rest** at the start, so she snores in the town hall until the
  "Your hero" step asks the player to send her exploring. Later steps have her level up and
  mention passing XP on at the grounds; the tutorial tops her XP up to the next level's cost if
  she has less. See docs/tutorial-design.md.
