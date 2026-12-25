# Veliron's Outpost: enemies (design)

Status: **built; describes the current code**. Tested by tests/enemy_bot.gd (thief, gargoyle,
necromancer, vampire, slimes, spiders, the wrathwood, vultures, ghosts, wolves and riders,
poison, the snake, ghouls), tests/siege_bot.gd (lurking, leaving, the held wall), tests/rat_bot.gd
(rats, packs), tests/library_bot.gd (families) and tests/sim_bot.gd (waves, raids, corpses).
Scope: every enemy kind, how waves are put together and escalate, difficulty, damage
categories, flyers, corpses and raids, and how an enemy is built (§13). **Every number lives in the data**: one
file per kind in `data/enemies/` (`EnemyData` and its subclasses, with the kind's `wave_mix`
and `packs`), the single tunables in `scripts/core/config.gd` (`WAVE_*`, `MOUNTED_*`,
`DIFFICULTY_MULTIPLIERS`, `DIFFICULTY_SPEED_MULTIPLIERS`, ...); this doc keeps the reasoning and points at the symbols.

## 1. Wave flow

- **Timing:** a generous delay before wave 1 (`FIRST_WAVE_DELAY`) so the player can set up; later
  waves start a buffer (`WAVE_BUFFER`) after the last enemy of the previous one is gone (killed,
  through a gate, vanished; debug spawns don't count, nor whatever they raise, lay, hatch or split
  into, nor the dead a ghoul of theirs wakes). *Call now* skips the countdown and pays gold for
  the time saved, to every village: the reward for confidence, and never while a wave runs. In
  the tutorial the player calls wave 1; after that calling is locked until *Play on*.
  Enemies spawn a gap apart (shorter in co-op, by the village count), the rats of a pack closer.
- **Size and strength:** `Config.wave_size(n)` grows linearly (`WAVE_SIZE_*`). Only HP grows
  with the waves (`WAVE_HP_GROWTH`); damage, speed and loot don't, so a late enemy is a tougher
  target for the towers, not a different kind of threat, and the player's economy isn't swamped.
- **Spawn points:** a growing number of edge spawns (`Config.wave_spawn_points`,
  `WAVE_SPAWN_POINTS_*`; picked at random each wave, capped), plus every awake lair of the
  village's slice. Kinds are shuffled and dealt round-robin over them so every road gets a mixed
  group.
- **Make-up** (`Config.wave_composition`): each kind with a `wave_mix` joins from its `from_wave`
  with a `share` that grows per wave up to `max_share`; each present kind gets at least 1;
  `max_count` / `max_count_every` cap a kind (`Config.wave_max_count`). The shares are capped
  together (`WAVE_MIX_CAP`) before rounding, so the special kinds can end up a little above the
  cap after rounding; `WAVE_FILLER` (goblin) fills the rest. The table of who joins when is
  `wave_mix.order`; the order is a teaching curve: skeletons first, then orcs and slimes, then
  witches and wolves, then thieves and raiders, flyers, and the necromancer line.
- **Packs** (a kind's `packs`: rats, ghouls): per kind a chance per wave, more packs as waves
  go on, each from one spawn, inserted as a block into the queue (never inside another pack).
  Not part of the wave mix because a pack is a different threat: rats go for the food, and a
  ghoul (§10.17) needs others of its kind near to rise again.
- **Lairs** (docs/world-design.md): from `LAIR_FROM_WAVE`, one lair per village area wakes, the
  next every `LAIR_EVERY` waves. An awake lair is one more spawn point for its slice's share
  (it adds no enemies, so waking one changes where they come from, not how many). It sends only
  its theme's kinds (`data/lair_themes/`, those whose `from_wave` has come, else goblins): a lair
  entry of another kind swaps with a fitting edge entry or turns into a fitting kind. Its
  guards have that wave's HP scale. Cleared by the hero, it sleeps `LAIR_QUIET_WAVES`.
- **Co-op** (LAN): one wave for the whole game. Every village gets the single-player wave from
  its own home spawns, plus an extra scaled by `WAVE_EXTRA_PER_PLAYER` and the village count
  (kinds drawn from the wave's make-up, from random edge spawns, no rat packs) whose target is
  the standing village nearest to where they spawn. The shares are interleaved so all villages
  are attacked at once. A fallen village's enemies turn to the nearest standing one
  (`Enemy.retarget`).
- **Leftovers:** once only enemies that can't get in are left (rats, and lurkers that have
  lurked a while, §9; and only such are still to come), they leave after `LURK_LINGER`
  (`Waves._check_leftovers`, `leftovers_leave`): otherwise a rat idling on an empty farm or a
  necromancer at a held wall would stall the wave.
- **Warning lights** (Easy and Normal only): in the first `WARNING_LIGHT_WAVES` waves a soft red
  light marks where a hidden enemy's road enters watched land; later, in a wave in which a lair
  woke, the hidden enemies coming from lairs get one. Hard has none: surprise is part of it.
- **Scripted waves** (`Waves.scripted`, the tutorial and scenarios) are used up before the
  normal rules.

## 2. Difficulty

- `Config.DIFFICULTY_MULTIPLIERS` for strength and loot, `DIFFICULTY_SPEED_MULTIPLIERS` for speed
  (both keyed by `Settings.Difficulty`; `Config.difficulty_multiplier`). Hard's speed multiplier is
  deliberately milder than its others: speed and HP together decide how long an enemy stays in
  a tower's range, so scaling both fully made Hard far steeper than Easy is gentle.
- It multiplies exactly the values `EnemyData`'s `scaled_*` getters return (strength and loot:
  HP, speed, damage, spell damage, kill gold, what a corpse yields). Whole-number values
  (loot) are rounded and never drop below 1, unless they are 0 to begin with
  (`EnemyData.scaled_loot`). A scenario replaces the difficulty's factors for HP and damage
  with its own `EnemyScale`.
- Nothing else is scaled: not cooldowns, ranges and timings (a longer cooldown would make Hard
  easier), nor shares and rates such as `drain`, `gate_eat`, `steal_share`, `bat_speed` or
  `bat_gate_heal`.
- The one stated exception is a town hall's last-stand countdown
  (docs/village-design.md §3b): it isn't enemy strength, and it is named here so nobody reads
  it as a precedent.
- Each enemy also rolls a small spread on its speed so a group doesn't march in lockstep.

## 3. Damage categories and resistances

- Every hit has exactly one category (`Damage.Category`, an enum: code passes the value, never a
  string): `melee`, `projectile`, `magical`,
  `fire`, `holy`, `poison` (§4), `pure` (a raised enemy's drain; never scaled), `death`. Enemy blows
  are `melee` except a kind's `attack_category` (the witch: `magical`); every blow on one of
  ours goes through `Enemy.blow`, which makes a poisoner's blow a dose.
- `resist` maps a category to a factor on the damage taken (`Enemy.damage_factor`); missing is ×1.
  The typed form is a `Resistances` resource: one field per category, each ×1 unless set, so a
  file names only the categories that differ and a new category touches no data file.
  The library's *Damage* tab shows all of it (`Library._damage`), each category's own text from
  `data/damage_categories/<id>.tres`.
- **Fire** is its own category, not magical, so that fireballs and fire elementals can have
  their own weak and strong targets: the wrathwood (wood) burns, water monsters shrug it off,
  and the vampire keeps the resistance it had when fireballs were still magical.
- **Holy** (docs/acolyte-design.md §3): the undead and the vampire line take more, the
  Horde a little less; anything a necromancer raised, and anything undead from the start
  (`Enemy.is_undead`: a raised spider mother's eggs and spiderlings), takes another multiplier (`raised_holy`).
  The multipliers belong to the necromancer kind that raised it (`Enemy.raiser`, kept from
  `make_raised` and handed down to the eggs and spiderlings), so a second necromancer kind can
  raise with numbers of its own.
  A ghoul killed by holy damage never rises again (§10.17).
- **Unholy** (`"unholy": true`): skeleton, ghoul, necromancer, vampire, ghost; raised and undead
  enemies count too (`Enemy.is_unholy`). The Inquisitor's targeting and the Death Priest's tithe
  use it.
- **Death** (the Death Priest's ray, docs/acolyte-design.md §8): the unholy are immune, raised and
  undead ones whatever their kind (`raised_death`); everyone else takes it in full.
- Other resistances are per-kind data (vampire vs magic, the wrathwood vs projectiles, ...);
  see each kind's `resist` (`data/enemies/<id>.tres`). A factor of 0 means immune, and units whose only category it is
  can't target that enemy at all (`MilitaryUnit.can_face`, `Enemy.hurt_by`; the ghost, §10.13),
  so towers and barracks don't waste shots or sorties on it.
- Buildings take categories too, by their defence class (docs/siege-design.md §2b).

## 4. Poison

A category that works as damage over time (`Poison`, a node on the poisoned unit). It is the threat to *people*: it
burns no hut and breaks no wall (docs/siege-design.md §2b), so a poisoner is answered with
soldiers and healing, not with stone.

- **A dose, not a hit.** A poison blow puts a dose on its target. The dose hits at once and then
  again every tick interval, each tick a share smaller than the one before (decay), until a
  tick would fall below the cut-off and the dose ends. The total is a finite sum, so a dose can
  be balanced like a single blow, but its damage is spread out: the fight can be won and the
  target still be lost, which makes a poisoner dangerous after it is dead.
- **Each tick is a poison hit**, so resists apply per tick, a mount takes the ticks while it
  lives, and the hit counts for statistics like any other.
- **Data:** the first tick is the attacker's damage (so difficulty scales it like any blow);
  decay, tick interval and cut-off are `Config.POISON_DECAY`, `POISON_INTERVAL` and `POISON_CUTOFF`, which a poisoner's own `"poison"`
  entry overrides, and are never scaled (rates and timings, §2). The spider mother's interval
  is longer than her cooldown, so no tick falls between two bites: a fight with her costs
  what it did before her bite was poison, and the rest lingers after it.
- **No stacking.** A new dose replaces the running one only if it would deal more in total
  than what the running one has left. Otherwise many weak poisoners (and later the snake's
  packs) would kill anything by sheer count.
- **Immune:** a factor of 0 means no dose is put on at all (no bubbles, no ticks;
  `Poison.can_poison`). The undead (skeleton, ghoul, ghost, vampire, necromancer, and anything raised
  or undead whatever its kind: `raised_poison`) and the Aberrations (slimes, gargoyle) are
  immune: there is no blood to poison. Our units, the hero and villagers take ×1 (they have no
  resist tables).
- A dose ends when its target dies or is downed. Healing doesn't cure it; the ticks go on, also
  on a villager who got home (the poison is already in them).
- **Seen:** green bubbles rise over a poisoned unit or enemy. Co-op clients see them (the
  unit's replicated state); a running dose is saved with the hero, villagers and elementals
  (a soldier's ends when it takes its post again).
- **Who deals it:** the spider mother (§10.9) and the snake (§10.14).

## 5. Enemy families

Every enemy kind belongs to one family. A family is a **description only**: it answers "what
may attack me?" for the player ("lots of undead around" → expect skeletons, vampires,
necromancers, ...). It never sets a number: resists stay per kind (§3), so a family can't
become a second source of truth with exceptions for the vampire or the necromancer.

| Family | Kinds |
|---|---|
| The Horde | goblin, orc, goblin raider: thinking monsters, raiders and warbands |
| Beasts | wolf, rat, vulture, spider mother (with eggs and spiderlings), wrathwood, horse, snake |
| Undead | skeleton, ghoul, ghost, vampire, necromancer |
| Aquatic | crab, leviathan, siren, octopus (with its arms) |
| Humans | thief, witch, the Dread Legion (brainwashed living soldiers, not undead) |
| Aberrations | slimes, gargoyle: unnatural things |

- A raised enemy keeps its kind's family; that it is undead now is shown by its look and by
  the holy and poison rules, not by the family.
- The necromancer is a living sorcerer, but for the player it belongs with what it raises.
- **Not the story's categories.** docs/story-design.md §5 sorts kinds by faction, why each came
  (Wilderness, Renegades, Undead, Evil, Arcane, the Dread Legion), and scenario texts use those
  names. A family says what a kind is; a category says why it is here. They need not match.
- **In code:** one `family` field per kind (`EnemyData.family`) and a table of the families' names and
  "expect..." texts, one file per family in `data/enemy_families/` (`EnemyFamilyData`; its
  `order` is the library's). Nothing in the simulation reads them; the library groups
  enemies by family and names it on each enemy's page, and a scenario's text may refer to a
  family. A new kind needs a family.

## 6. Flyers

- A flyer is a kind with `"flying": true` (the gargoyle) or a vampire in bat form
  (`EnemyFlight.State.BAT`); `Enemy.flies()` covers both. The wings, the bat form, the landing and the
  shadow are a component, `Enemy.flight` (an `EnemyFlight`): made from the data for a flyer or a ghost,
  and by `Enemy.set_airborne` the first time a vampire turns into a bat; null on every other enemy.
- It keeps to the roads (so the player's defence layout still matters) but no ground slows it.
  Vultures fly their own way (§10.11), and one that has landed to eat (`EnemyFlight.State.LANDED`) is no
  flyer.
- It is drawn bobbing with beating wings (`unit_<art>_flap`) over a shadow.
- Only ranged attacks (towers, archers, mages, with their slows and pushes) and fire elementals
  can go for it; the hero, ground soldiers and earth elementals can't (the halberdier is the
  melee exception, and the hero with a weapon that reaches flyers: docs/items-design.md §6). Barracks with only melee units don't turn out for one. This is the reason
  flyers exist: they force the player to keep ranged units, not just a melee wall.
- When a flyer hits a ground melee unit whose blow is ready, that unit strikes back
  (`counter_strike`), so melee isn't helpless, only unable to hunt.

## 7. Corpses

- Killing an enemy pays `gold_on_kill` at once to the killer's village, also when the shooter is
  gone (downed, back on its bench, its tower torn down) as its shot lands; a kill that no village
  made pays nobody, whatever was killed. It leaves a corpse either way, unless its kind has
  `"corpse": false` (rats, slimes, eggs, spiderlings). Raised enemies, camp and lair guards leave
  none.
- Every kill that pays this way (a wave's enemy, a fallen mount, a wrathwood, a camp or lair
  guard) pays through one place, `KillRewards` (who is paid, kill-gold bonuses, income, floating
  text, coin), so a new bonus or counter on kill gold reaches them all at once.
- A gatherer (or the hero in Gather mode) brings safe corpses home (no living enemy within
  `CORPSE_SAFE_RADIUS`) for their kind's `collect` (gold, food): corpses are the second
  income, so enemies are tuned to pay either on kill or as a corpse. A thief's corpse also
  holds the gold it stole (`extra_gold`).
- Corpses rot after `CORPSE_LIFETIME`; all corpses of wave N and older go once wave N+1 is
  finished, so loot not collected is lost. In the tutorial they don't rot.
- Necromancers can raise corpses (§10.7), except one marked `"revivable": false`.
- A ghoul's corpse rises by itself while another ghoul is near (§10.17).
- Corpses left lying at a wave's start draw vultures (§10.11).

## 8. At the village (raids)

- Walls, gates and wall towers hold enemies back (docs/siege-design.md §5). Each kind's
  `entry` (`EnemyData.Entry`) says how it gets in:
  - `SIEGE` (default): near the village it leaves its road and follows the siege field to the
    cheapest way in, hitting the barrier in its way (`damage` × `siege`; a witch casts at it).
    Kinds with `siege` 0 (necromancer, siren, spider mother, snake) can't break anything:
    they lurk until a breach (§9).
  - `SLIP` (rats, thieves): an intact gate holds them `SIEGE_SLIP_TIME`, then they get
    through unharmed: they are sneaks, not breakers.
  - Flyers fly over walls and gates to the nearest hut.
- Inside, an enemy picks the nearest intact hut or the nearest other target (the town hall, a
  building inside) by a coin flip (docs/siege-design.md §5.3), on every difficulty. A hut it
  reaches burns: only the villager living there dies; empty huts cost no lives.
- A campaign scenario's guild warehouse (scenario 4) is no target for breaking in: only thieves
  go for it (§10.4).
- Exceptions, each explained under its kind: small slimes roll `raid_chance` and else melt away
  (`"gone"`: the log's word for it; spiderlings never raid, they scuttle off); rats eat food
  (§10.3); thieves steal gold and run (§10.4); a vampire bat heals at a gate and turns back (§10.8);
  wolves and snakes maul a villager (§10.12, §10.14).
- Then the defeat check runs: a village falls with no villagers or once its town hall has
  fallen (docs/village-design.md §3b). While an
  enemy is inside a village's walls, villagers walking in there are exposed.
- Enemies are only visible on watched tiles.
- An enemy whose road ends short of the village starts its siege (or lurks) from there
  (`EnemySiege.start_at_end`). One that can't go on at all leaves instead, logged at
  Important with its reason and the full state at Debug (`Enemy._log_unbroken_entry`): it
  never burns a hut it didn't reach (that was the rule from before walls had HP).

## 9. A held wall, lurking and leaving

**The rule: a held wall loses no hut to ground enemies.** As long as no wall, gate or wall
tower is broken, no enemy on foot burns a hut. Holding the wall must be a full answer: the
kinds that can't break anything once slipped through intact walls after a wait, so a wall the
player held could still cost a hut and a life.

- **Flyers are the deliberate exception:** the gargoyle flies over and burns a hut; it exists
  so ranged units are needed (§6). A vampire bat still turns back at a gate.
- **What gets in without a breach burns nothing:** rats eat food, thieves steal gold, a ghost
  hunts its villager (§10.13). A gate is never open: an intact gate is a barrier like a wall,
  for every enemy (villagers pass through it; enemies don't).
- **Raised enemies:** a necromancer can't raise a corpse inside the walls of a village that
  has no breach (no broken wall, gate or wall tower), since what it raised would be inside
  without having broken in. Outside the walls, or once there is a breach, it raises as before
  (`NecromancerBehavior._raisable`).

**Lurking** (`Enemy.lurker`, `EnemySiege`; numbers in the `Config.LURK_*` constants) is a shared state for
every kind on foot that can't break anything (`siege` 0, entry siege): the necromancer, the
siren, the spider mother and the snake. Waiting motionless in
front of a gate is dull and gives the player nothing to answer, so a lurker keeps busy:

- **When:** it is in its village's siege zone and there is no way in for it: the field's
  "open" layer, in which intact barriers block, reaches no tile outside the walls
  (`Siege.open_way`).
- **Moving:** it roams in short stretches outside the walls with short rests, never further
  from the village than the leash beyond the siege zone (`EnemySiege.in_lurk_range`), so it stays a
  threat to this village and doesn't wander off into the wild. Its way never leads through the
  walls: an intact gate is open to the villagers' paths but not to what can't break in, so it
  walks `EnemySiege.lurk_way` (`Pathing.find_path_outside` around the village's rect), for its goal
  and for roaming alike; a goal it has no way to outside counts as none (it roams).
- **Busy, by kind** (`EnemyBehavior.lurk_goal`: where its roaming goes; none, or a goal it has
  no way to (across woods or water), anywhere, so it never stands still staring at it):
  - *necromancer:* corpses within the leash, also away from the walls; it walks there, raises,
    and roams on;
  - *spider mother:* her clutches go on (timed and alarmed, §10.9), wherever she roams;
  - *snake:* goes for anyone of ours outside and keeps out of reach of manned towers (§10.14);
  - *siren:* sings at units in reach of her song, as on her way (docs/aquatic-design.md §6).
- **The village stays its goal:** the moment a breach opens a way in, it stops lurking and goes
  in along the open layer, and raids as its kind does (the snake mauls, the others burn a hut).
- **Leaving:** once a wave's enemies still about are all ones that can't get in (lurkers, and
  rats), and each lurker has lurked at least a minimum time (Config; so one that arrives last
  still has its moment), they turn round: they walk back along their road and vanish at the
  map edge, with no loot and no corpse (`Enemy.give_up`, `is_leaving`). On the way they can still
  be killed for their kill gold. Logged at Info ("The necromancer gives up and leaves"). The
  wave can then end. Rats leave by the same rule and timer (they vanish, §1).
- They count for the wave while they lurk; the leaving rule bounds how long they hold it up.
- The ghost (§10.13) and the vultures (§10.11) keep their own rules; they don't lurk.

## 10. Enemy kinds

Every enemy kind in its own section; one sharing a behaviour with others is grouped with them.
How a blow's cooldown keeps its rate at any frame rate: docs/military-design.md §6b.

### 10.1 Melee kinds: goblin, skeleton, orc

- `MeleeBehavior`: walks the road; when a melee defender (the hero, a soldier outside, an
  elemental) or an exposed villager is within `SUMMON_ATTACK_RANGE`, it stops, lunges and hits
  every `attack_cooldown`, then walks on. Enemies with 0 damage never stop.
- Goblin: the basic attacker and wave filler. Skeleton: goblin stats without the food, so the
  same fight pays differently and is unholy (the first target for holy damage). Orc: slower,
  tougher, hits much harder, pays its worth as food from the corpse rather than gold: it
  rewards gathering.
- A level-1 earth elemental is as strong as a Normal goblin, and as fast, by design: the
  summoner's baseline is "one goblin per elemental" (`data/summons/earth.tres`).

### 10.2 Witch

- No melee. She walks until a target is within `spell_range`, then stands and casts a whirling
  bolt every `spell_cooldown`. The range equals a level-1 watchtower's, so a tower can always
  answer her: she is frail and rich in kill gold, a priority target that must be reachable.
- **Targets:** first whoever last attacked her (a tower, or a melee defender), else the nearest
  manned tower, military unit outside (walking, or out of barracks, even a summoner) or villager
  outside.
- **Effect:** a tower's unit is bewitched for a share of the spell cooldown (`enchant_ratio`):
  no shooting, summoning or healing, a pink glow. Elementals, the hero, units and villagers
  outside take `spell_damage` (magical).
- **Anti-stall:** after `spell_ignore_after` casts at one target she ignores it, until it
  attacks her again (which resets its count). Without this she could hold a wave in front of a
  tower that can't reach her.
- At a camp (no melee damage), a witch guard hits with her `spell_damage`.

### 10.3 Rat

- Packs (§1) from `data/enemies/rat.tres`'s `packs`, no `wave_mix`. Frail, fast, and their HP grows with the
  waves like anything's. They threaten food, not the walls, which asks for a different defence:
  barracks and the hero near the farms.
- `RatBehavior` states: ROAD, TO_FARM, ON_FARM, CHASE.
  - On the road it looks for a working farm within `farm_search` and goes there off the road.
    "Farm" here is any larder (`Larder`: a farm, Pell's stall, the marketplace); the rat code
    asks `is Larder`, never a kind. On it the stock doesn't refill and each rat eats from it.
  - It goes for villagers and units within `bite_range` and bites within reach (very little
    damage).
  - Once the farm is empty and has grown nothing for `give_up_after`, each rat gives it up for
    good by chance and goes on to the next farm or the gate: an empty decoy farm holds them only
    briefly.
  - A rat on a farm that isn't attacked for `vanish_after` vanishes (no corpse, no gold).
- At a gate it burns nothing: it eats a bit of the food (a fixed amount or a share, whichever
  is larger, at most what there is) and is gone.
- Defence: the hero in Protect mode goes for rats on her village's farms when nothing is near a
  gate; barracks go for farms within `BARRACKS_FARM_RANGE_FACTOR` × their range when nothing
  else is in range, staying within `FARM_DEFENSE_LEASH` of the farm.

### 10.4 Thief

- Fights like a goblin on the way (`ThiefBehavior` extends `MeleeBehavior`), quicker.
- At a gate it burns nothing. It steals a random amount scaled by the wave, but at least a
  share of the gold (`steal_share`), never more than there is (`Game.thief_steals`), then runs
  back along its road. At the map edge it vanishes with the gold (logged). Killed on the way,
  its corpse holds the stolen gold as well: the player can win it back, which makes the chase
  worth it.
- Where its village has a standing guild warehouse (scenario 4) it goes for that instead: along
  its road to where it passes nearest, then across (never through the walls), plunders it
  (`WarehouseData.raid_damage`), steals as at a gate and runs back.
- A loaded trade caravan within `rob_reach` comes first (docs/market-design.md §5): it leaves
  its road for the cart, takes the whole cargo and runs for the nearest map edge; killed, it
  leaves the cargo as salvage. If the cart gets away first, it has no road to go back to and
  makes for the edge empty-handed. Looking for a cart (`rob_scan_every`) and finding its way
  to the one it chases (`rob_repath_every`) run on separate timers: the cart moves, so the
  way is found again often, while scanning every caravan is kept cheap.

### 10.5 Gargoyle

Grey stone, the first flyer (§6). It fights in melee like the melee kinds (`MeleeBehavior`) but
only ranged attacks and fire elementals can go for it; ground melee units only counter-strike.
Tough and slow, pays food from its corpse.

### 10.6 Slimes

- Only the big slime has a `wave_mix`. Slain, a slime splits into `split_count` of `split_into`
  (side by side, popping out of it), which walk on along its road, count for the wave and keep
  its HP scale. Each size has twice the HP and damage of the one below (stat ratios in
  `data/enemies/slime3.tres`, `slime2`, `slime1`), so killing one big slime is several smaller fights. No corpses, so
  nothing to gather or raise.
- At a gate the big one burns a hut; the smaller ones only with their `raid_chance`, else they
  melt away.
- A spawned slime rolls a pastel colour from its `colors` (`SlimeData`; sprite `unit_<art>_<colour>`),
  which its halves keep. It squashes and stretches as it moves.
- One library entry ("Slime"); the smaller sizes have `"library": false`.

### 10.7 Necromancer

- No attack. When a corpse of another kind lies within `raise_range`, and no gatherer or other
  necromancer has it, it stops and channels on it (a green beam) for `cast_time`. The corpse
  rises (`Waves.raise_corpse`) as its old kind with a share of its HP (`raise_hp`), draining to 0
  over `raise_decay` (pure damage, `EnemyDecay`), walks to the necromancer's village and counts
  for the wave (a debug necromancer's don't).
  The drain keeps raised enemies a short, bounded threat, and makes gathering corpses before
  the necromancer arrives a real defence.
  It takes the nearest corpse **it may raise** (revivable, nobody has it, not inside the walls of
  a village without a breach): a nearer one it may not is passed over, so one corpse a gatherer
  holds never keeps it from the next.
- After a raise it walks on for at least `cast_time` before the next. A corpse gone mid-spell
  ends it.
- While a fighter of any village is near (a melee defender within `raise_range`, or a manned
  tower that has it in range) it doesn't walk on: it stays and waits for its next raise. Units
  that can't hurt it don't count (`MilitaryUnit.can_hurt`: not a Healing Mage, a High Priest or
  a Death Priest), or it would wait by them for ever.
- In a High Priest's aura (it or the corpse) the spell takes `necro_slow` times as long: the
  priest slows it, never switches it off.
- A raised enemy killed pays a share of its kind's kill gold (`raise_gold`); one that decayed
  pays nothing; neither leaves a corpse. The first raise per village and game is logged at
  Info, later ones at Debug. Its own corpse yields nothing and can't be raised.
- It takes extra holy damage, and what it raised takes more again (§3).
- At intact walls it lurks (§9): it roams within the leash and goes for corpses, also away
  from the walls (`lurk_goal`). It can't raise a corpse inside the walls of a village without
  a breach.

### 10.8 Vampire

- Fights like a goblin (`VampireBehavior` extends `MeleeBehavior`), tougher, resists magic and
  fire: so it is a target for physical and holy damage.
- **Drain:** of the HP it really takes from whatever it hits (villagers, units, the hero,
  summons), it gets `drain` back, never above its max.
- **Bat:** once, the moment its HP would drop below `bat_below` (even to 0: it is never killed
  in one blow), it keeps that share and turns into a bat in a puff of smoke for `bat_time`.
  The bat flies (§6) at `bat_speed` and doesn't bite. A raised vampire turns too, and drain
  down there also triggers it. It exists so the vampire can't be simply burst down by melee.
  The change shakes off the frost, slow and tint (`EnemyStatus.end_slow`): a bat flies at
  `bat_speed`, and the vampire lands at its full walking speed. A slow it gets in the air is
  shaken off on landing too.
- A bat that reaches a gate does no harm: it gains `bat_gate_heal` and flies back the way it
  came. Landed, the vampire takes the road to the village again; only on its feet does it break
  in.
- A necromancer can raise it once.

### 10.9 Spider mother, spider eggs, spiderlings (Wilderness)

- **Spider mother:** from its `wave_mix` (capped per wave and village, one more every few waves:
  `max_count`, `max_count_every`, `Config.wave_max_count`) and out of hollow-tree lairs
  (`data/lair_themes/lair_tree.tres`; a lair's entries aren't held to `max_count`). Bigger than an orc,
  otherwise a melee fighter like it (`SpiderMotherBehavior` extends `MeleeBehavior`; breaks
  walls and gates, burns a hut when she gets in), plus her eggs. The point of her: kill her
  early and she leaves little; let her lay and the wave multiplies, so she pressures the
  player to have firepower at the edge of the defended area.
  - *On the way:* once she is within `lay_near` of a manned tower or barracks of any village
    whose units can hurt her (a unit stationed there, a barracks' out on a sortie too; not a
    Healing Mage or High Priest, nor a Death Priest once she is raised; not training grounds; `SpiderMotherBehavior.post_near`), or when she
    is first alarmed, and from then on every `lay_every`, she lays a clutch (`Waves.lay_eggs`)
    of `clutch` eggs around her without stopping. `lay_near` is a little more than a level 3
    wall tower's range, so she starts laying just before towers can hit her.
  - *Alarmed:* when a fighter of any village is within `alarm_range` (the hero, a soldier or an
    elemental; a manned tower that has her in range; units that can't hurt don't count:
    `EnemyBehavior._fighter_near`, shared with the necromancer) or she is hurt, while fewer
    than `guard_count` of her young are near, she stops, lays a clutch and waits until every
    egg of it has hatched or been smashed. Meanwhile she still fights whoever comes into reach
    (and doesn't hit walls). Then she isn't alarmed again for `alarm_cooldown`.
  - *At most `max_clutches`* per mother, timed and alarmed together. Laid out, she fights on
    like an orc. A raised mother is a new enemy and counts afresh.
  - Killed: gold, and a corpse worth gold and no food. A necromancer can raise her; raised, she
    lays a clutch at once and then every `lay_every`, but her eggs are **undead** (`Enemy.is_undead`,
    pale like the raised): unholy and extra holy damage, and so are the spiderlings out of them.
    Undead ones don't drain away (only the raised do).
  - *Poison* (§4): every bite of hers is a dose, with no exceptions. Since poison does
    nothing to buildings, she has `siege` 0: at intact walls she lurks (§9), laying as she
    roams, and comes in through a breach her spiderlings (or anyone) make. She shelters behind
    her brood. Inside she burns a hut like any enemy (a raid destroys the hut directly; it isn't
    a blow). Spiderlings stay melee.
- **Spider egg** (`spider_egg`, behaviour `EggBehavior`, entry `NONE`): `"fixed_hp"`: always 1 HP,
  never scaled. It never moves and counts for the wave (an egg of a debug mother doesn't). After
  `hatch_time` it hatches (`Waves.hatch`) into `hatch_into` (a spiderling with its mother's HP
  scale, undead from an undead egg); the spiderling is counted before the egg is let go, so the
  wave can't end in between.
  - It wobbles for the last `wobble_time`, faster towards the end, as the warning to the player
    (`EggBehavior.animate`, on every machine).
  - Hatched, it becomes its broken shell (`unit_spider_egg_shell`, `EggBehavior.hatch_out`): out of
    the `enemies` group (nothing targets or counts it), for `shell_time`, then it fades. Co-op
    clients see the shell (`"sh"` in the enemy state).
  - **Low priority** (`"low_priority"`): towers (`MilitaryBehavior.enemies_near` sorts them
    last), soldiers (the Inquisitor too), elementals and the hero go for eggs only when no other
    enemy is in reach (`Enemy.LOW_PRIORITY_TILES`): a real fight comes first, but a quiet moment
    should be spent smashing eggs.
  - Smashed: no gold, no corpse. Villagers don't flee from eggs (`"scares": false`,
    `Civilian.enemy_nearby`); once they hatch, they flee from the spiderlings.
- **Spiderling** (`melee`): about a rat's strength, quick, fights like a goblin, breaks gates and
  walls and goes round them where that is cheaper (the siege field), but `raid_chance` 0: it
  never burns a hut, it scuttles off once inside. It walks from where it hatched to the nearest
  road and on to its egg's village.
- Library: one entry for the mother (with the eggs) and one for the spiderling; eggs have
  `"library": false`.

### 10.10 Wrathwood (Wilderness, very rare)

A tree that wakes up under a forester's axe and goes after him: a rare, memorable event that
punishes clear-cutting rather than a wave kind. It never comes with a wave: it is woken on the
map (`Wrathwoods`, `scripts/systems/wrathwoods.gd`; numbers in `data/enemies/wrathwood.tres`'s waking fields), its fight is
the rest of that file (`WrathwoodData`) and `WrathwoodBehavior`. Slow, very hard-hitting, especially against
buildings; weak to fire, strong against projectiles (a tree), so it asks for fire or melee.

- **Waking up** (`Wrathwoods.on_first_blow`): when a forester starts on a tree nobody has
  chopped yet (one roll per tree), it may wake.
  - Chance: `chance` by tree kind (dead trees and charred stumps never), plus **"the forest
    remembers"**: `remember` for every tree that village's foresters have felled, up to
    `max_chance`.
  - Never before `from_wave`, never while the village already has one, and not for
    `quiet_waves` waves after its last one died (`Wrathwoods.calm_until`).
  - Only where the game allows it (`Wrathwoods.allowed`): never in the tutorial or the title
    backdrop (and not for a co-op client).
  - The tile becomes meadow at once (the sprite goes without falling,
    `World.remove_tree(t, false)`; `tree_woke` for co-op clients) and the wrathwood stands
    there, still looking like its tree, shuddering for `wake_time` (it can be hit meanwhile but
    doesn't move or strike: a warning). Then it bursts out in a shower of leaves (`leaves`
    burst). Logged at Important to its village.
  - It belongs to the forester's village (`target_village`) and counts for no wave
    (`Enemy.wild`: like camp guards, ignored by the wave's count, the rats' and water monsters'
    checks, the warning lights and the timeline's enemy count).
- **Strength:** its HP grows with the waves like a wave's enemies; difficulty scales it.
- **Walking:** its own A* paths (`Pathing.wood_path`) over walkable ground **and forest tiles**
  (not mountains, water, lava, solid buildings or solid map objects such as lairs; a forest tile
  under a map object that isn't solid stays open). It never takes a road to a gate and never
  breaks into a village (entry `NONE`).
- **Regrowth:** near trees it heals a share of its max HP per second; back home (see *Guard*) it
  heals faster for a while: it is strongest in the forest and in its own place.
- **What it does** (`WrathwoodBehavior.State`, saved with it):
  1. *Chase:* the forester who woke it, until he is dead, gone, or safe
     (`Civilian.is_exposed()` false: at home or inside the walls).
  2. *Camp:* then his worker camp, until it is devastated (skipped when gone or devastated).
  3. *Wander:* a while, near where it is.
  4. *Home:* back to its old tile.
  5. *Guard* (territorial, for good): it stays on its tile; anyone of ours within `territory` is
     attacked and chased, but no farther than `leash` from home. So the old tile becomes a
     small no-go area.
  - *Swing-by blows* in every state but Guard: whenever its blow is ready, something within
    `reach` is hit as it passes, without stopping: what it is after first, else one of ours,
    else a building of any village that isn't a hut. It never stops chasing to fight.
  - *Defending itself* (Wander, Home, Guard): whoever hurts it becomes its foe (a unit or the
    hero is chased within the leash; a tower that shoots it is walked to and smashed). The foe
    gone, out of leash, or safe, it goes on with what it was doing.
- **Root grip:** periodically, when someone of ours on the ground is close, it roots everyone
  close (they can't move but can still fight; `Unit.force_move` with no step), so melee in its
  reach is held in place with it. The hero in heavy steel boots (`Unit.immovable`) is caught
  too, but the roots only grow on and fall off at once: the player sees the grip and that it
  doesn't hold her.
- **Killed:** gold to the village that killed it (to nobody if no village did), and a corpse:
  a log of living wood (`corpse_wrathwood`) worth building material and nothing else, which a
  necromancer can't raise (`"revivable": false`). It belongs to the wave running then (or the
  last one) and rots like any corpse. `Wrathwoods.calm_until` is set.
- **Explorers** avoid it like camp guards (`ExploreJob._camp_danger`, `Enemy.wild`).
- **Debug:** *Spawn enemy...* → wrathwood wakes the explored tree nearest to one of the
  village's foresters (else the nearest to the village), whatever the odds and wave.
- **Saving** (docs/save-design.md): every wrathwood is saved with its state, HP, scale,
  position, home tile, the forester and camp it is after, timers, plus per village the trees
  its foresters felled and `calm_until`.
- Library: one entry.

### 10.11 Vultures (Wilderness, animals)

Carrion birds drawn by the dead the last wave left lying. They come for the corpses, not the
village: every corpse they eat is loot the player loses, and they leave when there is nothing
left to eat. This makes uncollected corpses a cost, not just a missed bonus. Numbers:
`data/enemies/vulture.tres` (`VultureData`); code: `VultureBehavior` (extends `MeleeBehavior`) and
`VulturePack` (the pack's shared target and mode), `Waves._vulture_packs`. They take extra
damage from projectiles and fire (frail birds).

- **When and how many** (`Waves._vulture_packs`, at a wave's start, after the wave's mix, rat
  packs and lairs: they never take a share of the wave mix): from `from_wave` (a scenario may set
  its own, `Scenario.vultures_from_wave`), per village, count the **edible corpses** lying
  nearest it; one pack per `per_corpses`, at most `max_packs`: few corpses, no vultures. Each
  pack has `pack` birds, the wave's HP scale, and counts for the wave.
- **Edible:** any corpse on the map except a vulture's and the wrathwood's log (`never_eats`)
  and one sinking in deep water. The campaign's fallen (scenario 6) are edible: an eaten one is
  lost like one that rose (logged at Important).
- **Target and spawn:** each pack gets one target corpse (different ones while there are enough).
  It comes from the open map edge tile nearest its target from which it can fly there.
- **Flight** (`Pathing.sky_path`): near-straight lines over every tile a ground unit can walk
  plus deep water and forest; never over mountains, lava, buildings or solid map objects. No
  ground slows it. A flyer (§6) in the air.
- **The pack:** every bird flies to the pack's target. When the target is gone (eaten, gathered,
  raised, rotted) the pack picks the edible corpse nearest to it. None left: **search** for
  `search_time`, spreading out; a fresh corpse ends the search. Still none: the pack **leaves**
  by the edge tile nearest by flight, and a bird is gone (`Enemy.vanish`: no corpse, no gold,
  no longer counts for the wave) once out of every village's sight for `hidden_time`, or once
  it has reached the edge. Vultures never have to be killed: a wave never stalls on them. A
  leaving pack doesn't turn back.
- **Eating:** at its corpse a bird **lands** (`EnemyFlight.State.LANDED`: a ground target now, melee can hit
  it) and eats for `eat_time`; all of the pack try the same corpse, each on its own timer.
  After a finished meal the corpse goes with `vanish_chance`, else it stays for the next bird.
  Each meal adds `grow` of its starting HP and damage (`Enemy.power`), up to `max_meals`; it is
  drawn bigger by `meal_size` of its size with each (the size is for show: nothing else reads
  it). So a pack left to feast becomes a real fight.
- **Fights only for itself and its corpse:**
  - On its corpse it fights whoever comes within reach, its meal paused meanwhile.
  - Hurt by one of ours out in the field, it flies at that one and fights back until it or the
    foe is down, or the foe is `chase` tiles from the target; then back to the pack.
  - Hurt by what it can't reach (a tower), only that bird **flees**, out of the tower's range
    plus a margin, and back once `flee_time` has passed since its last such hit: a tower alone
    scares them off rather than killing them.
  - It never breaks walls or gates, never goes for a gate, never burns a hut. Villagers run
    from it like from any enemy (gatherers keep off corpses with vultures near:
    `Corpses.is_safe`).
- **Killed:** gold, and a corpse of food and no gold; a necromancer can raise it (the raised bird
  is a pack of its own).
- Co-op: each village's packs come for the corpses nearest it; clients see the landing (`ld`) and the
  growth (`VultureBehavior.meals`) through the replicator.
- Library: its own entry.

### 10.12 Wolves and riders (mounted enemies)

Wolves hunt in packs; goblin raiders ride them. The Dread Legion has cavalry (campaign only),
and its captains and commanders ride into battle too. A mount is a second HP pool: it has to
fall before its rider can be hurt. Numbers: `data/enemies/wolf.tres`, `goblin_raider`, `legion_cavalry`,
`horse` and the `MOUNTED_*` constants; code: `Enemy` (`mount`, `mount_hp`, `dismount`, the charge),
`MountedBehavior` (extends `MeleeBehavior`; `CaptainBehavior` and `CommanderBehavior` extend
it) and `FleeBehavior` (the undead horse).

- **The wolf** (a wave mix member like the big slime) is a plain melee animal that comes in
  **packs** (`"pack"`): the wave's wolves are grouped into packs, each from one spawn, spaced
  `pack_gap`; a wave's single wolf gets a second. It breaks gates and walls only weakly. Through
  a gate (`"raid": "maul"`, `Game.on_enemy_reached_gate`) it kills the villager of the hut it got
  to (else of the nearest lived-in intact hut), leaves the hut standing and is gone: a wolf
  threatens people rather than buildings. Raised, it is an **undead wolf**.
- **Mounts** (`Enemy.mount`, an `EnemyMount` component, null on foot; its `animal` is the animal's enemy kind): a mounted kind (`MountedData`) has `mount`,
  `mount_hp` and `rider` (what it is on foot); a scenario can put any enemy on a horse (a
  queue entry's `"mount"`, `"mount_hp"`: the captains and commanders). While mounted:
  - every hit lands on the mount (scaled like HP; the animal's `resist`, a commander's
    `guard`); the rider's HP stays whole and a blow that kills the mount never carries over.
    Two HP bars: the mount's (brown) over the rider's.
  - it moves at the mounted speed and hits walls and gates only weakly, and only when it rides
    into one.
  - **Dismount** (`Enemy.dismount`): the mount falls (its kill gold to whoever killed it, a kill
    of the mounted kind, a corpse of the animal, a puff of dust), and a kind with `"rider"` turns
    into that kind in place (new number, HP, speed, behavior and look; it keeps its wave and
    target); a co-op client takes the new kind and number from the host's state, so its label
    matches the host's log. A captain or commander just goes on on foot (`on_dismount`). Either
    way it goes back to its road (`Enemy.back_to_road`, unless a retreat, an errand or a siege leads it):
    riding, its path was wherever it rode, and on foot the end of that path would count as
    the end of its road, a way in without breaking in.
- **Riding** (`MountedBehavior`, while mounted):
  - It runs to its village by road but never hits a gate, wall or wall tower: near the walls it
    **circles** the village (`approach`, `ring`). Its ways never cross an intact barrier
    (`MountedBehavior.open_way`). So cavalry is a threat to what is outside the walls, and a
    threat inside only once a wall is down.
  - **Breached:** when the way anyone on foot would break in reaches a hut with no intact
    barrier on it, it **rides in** (`EnemyMount.ride_in`) and burns a hut. A barrier turning up in
    its way sends it back to circling.
  - It **hunts**: the goblin raider anything of ours within `hunt_radius` that it can reach
    that way (not buildings); Legion riders (`hunts` `MELEE`, `MountedData.Hunts`) only melee fighters. It rides
    at the nearest, fights it, and gives up beyond `chase`.
  - Legion riders **escort** (`"escort"`): while a Legion soldier on foot is about they keep
    within `escort_radius` of the nearest one; with none left they circle like raiders.
  - **Getting off at the gate:** after `circle_time` at the village without a blow it rides to
    the nearest gate and gets off: the mount runs off the map (no corpse, no gold) and the rider
    breaks in on foot. A siege can't be stalled by cavalry that just circles.
  - **Charge:** after riding `charge_distance` without a fight (`EnemyMount.charge_ready`, dust, a
    lean), its next blow does `charge_x`.
  - **Led by a scenario** (`Enemy.errand`, `MountedBehavior._on_errand`; scenario 9's Lysa at the
    head of her `LegionCompany`): it rides where the errand sends it and fights what comes
    within reach, but never charges (`EnemyMount.tick`) and hunts, escorts and circles nobody.
    Waiting at its village it rides in through a breach, or after `circle_time` gets off.
- **Against cavalry:** the halberdier does `vs_mounted` to a mount (only to the mount: never to
  the rider on foot), and **breaks a charge** (`"breaks_charge"`): a charge on a halberdier
  gives no bonus, and its blow halts the mount for `halt_time` and spends its charge. This is
  the intended answer to riders.
- **The undead horse** (`horse`, `FleeBehavior`): there is no living horse, only a fallen
  mount's corpse. Raised, it never fights: it bolts to the quietest spot near it and dies of
  the raised drain; it counts for the wave. Villagers don't run from it (`"scares": false`).
- **Goblin raider:** a wolf rider, alone, no cap. **Legion cavalry** only where a scenario sends
  it.
- **Mounted captains and commanders** (docs/scenarios-4-6-design.md, scenarios-7-9-design.md, scenarios-10-11-design.md): Lysa and Torben ride
  (scenarios 5, 9 and 10): they escort their column like cavalry and fall back faster while
  mounted; a captain whose horse falls goes on (and falls back) on foot. Halvard rides
  (scenario 10) and keeps rallying. Rhodri (scenario 11) fights in two phases: mounted, then on
  foot once his horse falls. The mounted art is `unit_<art>_mounted`.
- Co-op: clients see the mount, its HP, the charge and the change of kind through the
  replicator.
- Library: wolf, goblin raider, Legion cavalry and the horse.

### 10.13 Ghost (a haunting)

A spirit that comes for one villager, not for the village. It is unseen and untouchable until
something reveals it or it closes in on its victim, so the answer is detection (light stones, a
High Priest) and the right damage (holy, magic, fire), not more arrows. Numbers: `data/enemies/ghost.tres`
(`GhostData`: the haunt and the body, a goblin's for now); code: `GhostBehavior` (extends
`EnemyBehavior`), `Pathing.ghost_path`. Art `unit_ghost`.

- **Damage:** melee and projectile do nothing (`resist` 0), so archers, crossbowmen, shield
  bearers and their branches, earth elementals, thornlings and the hero's sword can't target it
  (§3). Fire, magic and pure hurt it; holy most (its holy factor is final: `raised_holy` isn't
  added on top). The Inquisitor's holy melee and a fire elemental's blow count by their category.
- **Faded or solid** (`GhostBehavior.faded` / `set_faded`, asked through `Enemy.is_faded()`): faded is the default. Faded it can't be
  targeted or hurt (shots in flight fizzle, splash skips it), isn't slowed by a frost blast, can't attack, villagers don't run
  from it (`Enemy.scary()`), no warning light marks it, and it is drawn see-through
  (`faded_alpha`). It turns solid when:
  - **revealed** (`GhostBehavior._revealed`): in a working light stone's light
    (its data's `sight`), near a hero carrying a lantern (docs/items-design.md §6) or in any High Priest's aura (`Combat.in_holy_aura`, docs/acolyte-design.md
    §6), any village's; towers and their lanterns reveal nothing. Revealed wins: it is solid
    wherever it is; or
  - **hunting** within its target's reach (melee range plus `solid_margin`). So it can always
    strike, and the player can always answer it there with the right units.
- **Target:** at spawn one living villager of its village at random (not the hero), never told to
  the player, never swapped. It ignores huts, walls, gates and wall towers.
- **Journey** (`Mode`): it follows its road for `road_share` of it (so it comes from the
  expected side), then flies (`ghost_path`: like the vultures' `sky_path`, but through
  buildings and map objects such as lairs) towards where the target is now, re-planning as they
  move, with now and then a detour for flavour. If its road runs within reach of its target (a
  mine by the road), it leaves the road there, so the rules below apply wherever it meets them.
  It floats (no ground slows it) but is no flyer (`flies()` false: §6 doesn't apply, its damage
  table decides). It hovers (`"hover"`: bobbing over a shadow, no walking sway).
- **A miner as target:** standing by the mine, it drives him out (`Miner.drive_out`): he flees
  home, unassigned, so the ghost can find him. A mine is no hiding place.
- **Hunt:** within reach it strikes; the villager flees from a solid ghost like from any enemy.
  After `enrage_after` of hunting (road and search) its speed rises by `enrage_speed` for good,
  so a hunt can't stall.
- **Lurking:** when the hunted villager got home while fleeing, that is an escape
  (`GhostBehavior.retreats`); it fades and lurks (`LURK_*`): strolls a few tiles at a time near its
  target (`lurk_step`, `lurk_leash`) until they come out, then hunts again. After `retreats` escapes
  it gives up, so a ghost can't keep a villager locked in for ever. A target hiding out of sight
  away from home (`GhostBehavior._hiding`: a forester resting in his tent; a miner is driven out
  instead) is lurked for the same way, without counting an escape. All lurking adds up to
  `lurk_max`, after which it gives up, so a hidden target can't hold a ghost (and its wave) for
  ever either.
- **Target gone** (dead, retired, given up): it fades and roams (`ROAM`) for `roam_time`, then
  vanishes (`Enemy.vanish`: no gold, no corpse). Revealed and hurt meanwhile (or while
  hunting), it hits back at whoever hurt it if it can reach them, never a tower.
- **Breach:** a solid ghost inside the walls counts as a breach (`Siege.breached`: villagers in
  there are exposed); a faded one doesn't. It never damages buildings or burns a hut.
- **Waves:** a late wave mix kind, at most one per village and wave (`max_count`). It counts for
  the wave, which ends only once it is killed or has vanished. Not in the tutorial or the title
  backdrop; scenarios only when their own waves list it.
- **Killed** (only while solid): `gold_on_kill`; no corpse, so nothing for gatherers,
  necromancers or vultures. Counted under "Others" in the statistics.
- Co-op: the replicator sends `faded`; clients draw the opacity. Nothing of it is saved (a wave
  isn't).
- Library: its own entry; the Damage tab shows its immunities from Config.

### 10.14 Snake

A Beast (§5) that threatens the work outside the walls, where the spider mother threatens the
edge of the defences. It joins the waves after the slimes (its `wave_mix`).

- **Stats** (`data/enemies/snake.tres`) about a big slime's (`slime3`): HP, slow speed, and a first
  poison tick about the big slime's blow. Kill gold like the big slime; a corpse worth food (gatherers, necromancers
  and vultures can use it).
- **Only poison** (§4), with its own decay, tick interval and cut-off, apart from the spider
  mother's, so the two are balanced separately. So `siege` 0: it never hits walls, gates or
  buildings.
- **On its way** it strikes anyone of ours within reach, like a melee kind.
- **At the village it lurks** (§9): it roams outside the walls, keeps out of reach of manned
  towers (`"lurk_shy"`, `LURK_TOWER_MARGIN`), and goes for whoever is outside within
  `hunt_radius` (`SnakeBehavior.lurk_goal`): foresters, gatherers, farmers, a sortie, the hero.
  Only one it has a way to: someone across woods or water it lets be and roams on, rather than
  lying still and staring at them.
  Villagers fear it. Towers can't solve it alone; it asks for soldiers or the hero outside,
  or for keeping the work inside for a while.
- **Only a breach lets it in**, like every lurker: someone else must break a wall or gate.
- **Inside it mauls** like the wolf (`"raid": "maul"`, §10.12): it kills one villager in their hut
  and is gone, with no loot and no corpse. It never burns a hut, so it keeps the held-wall rule
  (§9).
- **Leaving:** like every lurker (§9).
- **Look:** a natural slither, no walking sway:
  - a coiled base image, head raised: at rest, striking, and in the library;
  - a slither cycle (`"slither"` frames, `unit_snake_slither_<n>`): one tapered body drawn along an S-curve whose wave
    runs back along the body while the head moves almost straight on; each frame shifts the
    curve's phase by a sixth. All frames come from the same parameters in `tools/art/enemies.py`,
    so they match exactly;
  - frames advance by the distance moved (one every `slither_step` tiles, `EnemyLook.slither`),
    not by time, so it never slides on the spot when slowed or rooted and every speed looks
    right; it shows the coiled image when it stops;
  - a corpse image. A raised snake is pale and drained like any raised enemy.
  - Co-op clients pick the frame from its movement themselves; nothing extra is sent.
- Library: its own entry; enemy_bot checks its lurking, that it gets in only through a breach,
  its maul and its poison.

### 10.15 Water monsters

The crab, the siren, the leviathan and the gigantic octopus live in water: their habitats,
diving (untargetable while under), melee reach on deep water, sinking corpses, the siren's song
and the octopus's arms, and when they join a village's waves (`wave_mix.needs_water`,
`"max_count"`, `"chance"`; `Aqua.eligibility`) are all in docs/aquatic-design.md.

### 10.16 The Dread Legion (campaign only)

Rhodri's bound soldiers (docs/story-design.md §5): `legion_footman` and `legion_captain`, with
`campaign` (no `wave_mix`: only where a scenario sends them). Every Legion kind says so in its
file (`legion`): banners and commanders lead only those, Legion riders escort them, and a camp
of only such is a Legion camp; nothing asks the id. What their leaders do to a soldier is a
component, `Enemy.legion` (an `EnemyLegion`: haste, guard, and the rings of banners and
commanders): made from `legion`, null on every other enemy (`Enemy.haste()` and
`Enemy.guard()` are then 1). A fallen one is
released (`release`: no corpse, the colour warms, a pale breath), not killed: they are
victims. The captain (`CaptainBehavior`) is never killed: below `retreat_below` it falls back,
untargetable, off the map the way it came. Named ones (Lysa, Torben) carry a name and art of
their own (`Enemy.set_identity`). Numbers and the rest: docs/scenarios-4-6-design.md.
- The **archer** (`LegionArcherBehavior`) stops to shoot our people out in the open, out-ranged
  by a level 1 watchtower; the **guardsman** takes less from projectiles; the **banner-bearer**
  hastes every Legion soldier near it (`Enemy.haste`); the **court champion** (scenario 8's
  Rurik) cleaves (`EnemyBehavior.cleave`). docs/scenarios-7-9-design.md.
- **Commanders** (`CommanderBehavior`; scenario 10's marshal Halvard, `legion_marshal`, and
  scenario 11's king Rhodri, `legion_king`): bosses whose Legion soldiers near them strike faster
  and take less damage (`command_haste`, `command_guard`; `Enemy.haste`, `Enemy.guard`), and who
  rally soldiers for the wave from an edge spawn while they live (`rally`, `rally_every`). The
  king's blows cleave, and he is `"downed"` at 0 HP: 1 HP left, untargetable, back along his road
  and gone. docs/scenarios-10-11-design.md.
- A camp of Legion soldiers only is a *Legion camp* (its own look). A scenario can set a lair's
  guards, kinds and waking wave and keep it cleared (`Scenario.lairs`).

### 10.17 Ghoul

A goblin-weak undead (Undead, unholy, no poison) that won't stay down while another ghoul is
alive near it: picking a pack off one at a time doesn't work, killing it together does. All
numbers are in `data/enemies/ghoul.tres` (`GhoulData`, its `packs`).
- **Fights like a goblin** (`MeleeBehavior`): no behaviour of its own, no staying by its
  fallen. The danger is only the revive, so the counters are burst and splash, holy damage,
  and gathering the bodies.
- **Packs** (its `packs`, §1), no `wave_mix`: a lone ghoul would have nothing to revive it.
- **Its corpse.** A slain ghoul leaves an ordinary corpse (`Corpse`). While a *living*
  ghoul (any village's, any wave's; not raised) stands within `wake_range`, the body is
  **downed**: it twitches (`corpse_ghoul_twitch` now and then, with a jolt) and a hidden timer
  runs (`wake_time` x a random `wake_jitter` factor, rolled anew each time it starts). The
  waker must stay in range the whole time: when none is, the body lies still and the timer
  starts afresh with the next ghoul to come by. That is what makes ghouls dangerous in the
  long run: a pack walks the same roads as the bodies of the last one.
- **Rising.** When the timer runs out it rises (`Waves.rise_ghoul`) at full HP, with
  `rise_hp` x its max HP of before: each life is weaker, so a ghoul can't come back for ever,
  and a late wave's ghoul (more HP) comes back more often. `min_hp` is not scaled by
  difficulty, so difficulty only adds HP (and with it, rises). It joins the waker's wave and
  village: the wave has one more enemy. A twitching body counts for no wave; the waker does.
- **At rest.** A ghoul whose next life would be below `min_hp`, or that was killed by holy
  damage, is *laid to rest*: its corpse never rises again (`Corpse.at_rest`). It looks like
  any other corpse; only the twitch tells a downed body from a still one. Fire is no
  exception.
- **A High Priest's aura** on the body makes the timer `necro_slow` x as long, as with a
  necromancer's raise (`Combat.necro_slow`).
- **Gathering.** A downed body is an ordinary corpse to a gatherer: the usual safety rule
  (§7, a living enemy near) keeps gatherers off while its waker is close, but one carried home
  is gone for good. Corpses give food only (`collect.gold` 0); every kill pays
  `gold_on_kill` and hero XP again, so a village that lets ghouls rise on purpose earns more,
  if it dares.
- Corpse rules hold otherwise: it rots and is cleared with its wave; vultures eat it, also
  while it twitches; on deep water it sinks and doesn't rise. A necromancer can't raise it
  (`revivable: false`). A downed body is a corpse, not an enemy, so nothing can target or hurt
  it.
- The first rise per village and game is logged at Info, later ones at Debug.
- **Statistics:** each kill counts (`kill.ghoul`); rises and holy kills have counters of their
  own (`ghoul.rises`, `ghoul.laid_to_rest`), and the balancing bot keeps risen ghouls apart
  (`risen_ghoul` in a wave's `by_kind`).

## 11. Monster-camp guards

- Every far treasure (and half of the middle ones) has a camp (`CAMP_CHANCE`,
  docs/world-objects-design.md §9.3) with its map type's monsters by treasure tier (`MapTypeData.camp_rosters`): a richer treasure, a harder
  camp.
- They have extra HP (`CAMP_HP_SCALE`), fixed (not wave-scaled), and use `CampBehavior` instead
  of their kind's behavior.
- They never walk a road. They attack any defender or exposed villager near the camp
  (`CAMP_AGGRO`), never follow farther than `CAMP_LEASH`, and walk back when nobody is left.
- Hurt guards don't heal (so wearing a camp down by towers works). Kill gold is paid only when
  the killer belongs to a village; they leave no corpse.
- Towers and barracks fight guards in their range without any order (build next to a camp and it
  fights). Only the hero needs the order (the camp's panel: *Attack with the hero*), so she
  doesn't wander into camps by herself. Guards also fight whoever walks close. Explorers avoid
  them.
- Lair guards (a theme's `guards`, `data/lair_themes/`) work the same way, with the waking wave's HP scale.
- Wave counts ignore guards (filter `CampBehavior`).

## 12. Support flag, trade caravans, open ideas

- **"Support" flag** (`support`): a per-kind flag (`EnemyData.support`), hand-kept, for
  the enemies that stand back and make the rest stronger or more dangerous. Manual targeting's
  "support first" switch (docs/advancements-design.md) goes for them, then falls back to
  "nearest the village centre". The list: witch, necromancer, spider mother, siren, Legion
  banner-bearer, Legion marshal, the Crowned King. Not the legion captain (it buffs nobody), nor
  vampire, octopus, snake, leviathan or wolf: dangerous, but they make nobody else stronger.
- **Trade caravans** (docs/market-design.md): no enemy hunts one; an enemy hits it only when it
  is in reach. A **thief** that gets one in reach robs it instead of heading for a gate: it takes the whole
  cargo and runs for the edge, the empty cart going home unharmed; killed on the way, its corpse
  leaves the cargo as salvage, as a thief's stolen gold does today (§10.4). Help caravans stay
  immune (docs/multiplayer-design.md §7.1).
- **Heavy siege enemies** (a `siege` factor above 1, the Legion's heavy kinds): they pick their
  raid targets like any siege enemy, the town hall included, and their extra damage makes them
  a real danger to the last stand. That is meant (docs/siege-design.md §5.6).

Open ideas, not built:

- **More invisible enemies:** the ghost (§10.13) is the first. A new one should reveal through
  the same rule (`GhostBehavior._revealed`: light stones and `Combat.in_holy_aura`).
- **Flying allied units:** the fire elemental hovers and fights flyers, a vampire's bat among
  them (docs/aquatic-design.md §15). More are an open idea.

## 13. How an enemy is built

`Enemy` (`scripts/units/enemy.gd`) is split in four places, and a change goes to the first one
that fits:

- **On `Enemy`**: what every enemy has: identity, HP, speed and path, the target village, death,
  damage, the order of a frame (`_process`), and the questions anyone may ask of any enemy
  (`targetable()`, `flies()`, `is_retreating()`, `slow()`). Its few booleans are the ones that
  overlap with everything or last one frame (`dead`, which is read untyped on every sort of unit;
  `spared`, `from_lair`, `self_moved`). What an enemy is *doing* about its road and village is the
  enum `Course`, whether it is one of the dead come back the enum `Undeath`: states that can't be
  true together are an enum, never booleans.
- **In a component** (`scripts/units/enemies/components/`): a concern several kinds share, made only
  for the enemies that have it and `null` on the rest: breaking in and lurking (`EnemySiege`),
  living in the water (`EnemyWater`), riding (`EnemyMount`), flying and hovering (`EnemyFlight`),
  what wears off (`EnemyStatus`), the drain of the raised (`EnemyDecay`), a Legion soldier's
  leaders (`EnemyLegion`). `EnemyLook` (art, a slime's colour, the squash and the slither) is
  the exception: every enemy has one and it needs nothing from the tree, so it is a `RefCounted`,
  like `HeroLook`.
- **In the behaviour** (`Enemy.behavior`): what *only that kind* does and remembers: a thief's
  loot, a necromancer's beam, a vulture's meals, a ghost's fading, an egg's shell. Hooks on
  `EnemyBehavior` with a neutral default (`draw`, `is_hidden`, `stays_when_dead`, `look_scale`)
  let `Enemy` ask without knowing the kind.
- **In the data** (`data/enemies/<id>.tres`): every number, which behaviour script the kind has
  (`EnemyData.behavior`, made by `make_behavior()`) and which components it gets.
  `Enemy.data()` is asked many times a frame (by `flies()`, `habitat()`, the look, every
  behaviour's getter), so the enemy keeps its kind's data: the `kind` setter looks it up once,
  wherever the kind changes (`setup`, `_become`, a co-op client's `net_mount`).

**Why a component comes from the data, not from the behaviour.** A behaviour is not a kind. A camp
guard of any kind (a vampire included) gets a `CampBehavior` after `setup`, the aqua bot puts a bare
`EnemyBehavior` on a water monster and expects diving to work, and a rider's kind changes in
place while its behaviour is replaced. A component that depended on the behaviour would be missing
exactly there. The data (`habitat`, `entry`, `legion`, `flying`, `hover`) says what the kind is
whatever its behaviour; the one thing the data can't say is a vampire's bat form, so
`Enemy.set_airborne` makes the flight component on first use. A rider that loses its mount
turns into its `rider` kind in place (`Enemy._become`) and keeps its components, so a mounted
kind and its rider must agree in what makes them (enemy_bot checks it). For the same reason, state of a
kind that a camp guard of that kind would still need must not go into the behaviour: it goes into
a component or stays on `Enemy`. State that only the kind's own behaviour ever uses may.

**Why the kind's ways are enums and the keys constants.** `habitat`, `entry` and a rider's `hunts`
are asked in many places; as quoted words a typo there was silently false and nothing could find
every use. As enums (`EnemyData.Habitat`, `EnemyData.Entry`, `MountedData.Hunts`) a typo doesn't
parse and the editor offers the choices. The same goes for the groups (`Groups`), the `fx` keys
(`Enemy.FX_*`) and the statistics' counter keys (`Stats.NECRO_*`, ...): one constant, found and
renamed with the tools. The counter keys stay plain Strings because they travel as they are in saves and co-op messages.
`fx` is not saved, only carried in the co-op snapshot; it stays an untyped Dictionary because a
client takes it as it comes off the wire, its keys going out as StringNames. None of the enums is
saved or sent.

**Why a component has no `_process`.** A child's `_process` runs after its parent's, so a
component that ran by itself would move its part of the frame behind everything `Enemy._process`
does, and the order within a frame is part of the game (the same seed must give the same game).
`Enemy._process` calls the component's `tick` at the place where that code always ran, and `_draw`
calls its drawing. A component has `class_name EnemyXxx extends Node`, a header doc comment, gets its
enemy in `_init(p_enemy: Enemy)` and sets its own `name`; look at `BarrierPart` for the pattern.
Sprites and shadows stay children of the `Enemy`, not of the component: a plain `Node` between them
breaks the canvas parent chain (the sprite's `rig`, `Unit.rig`, is a `Node2D` and keeps it). A component works through its enemy's public methods, never its
private members. Making a component rolls no dice (a flyer's wing phase is rolled later, when it
takes off).

**When a component is `null`**, by the kind: no siege for entry `NONE` and for water-bound kinds,
no water for habitat `LAND`, no mount on foot, no flight for kinds that never fly or hover, no
status until something slowed, rooted, netted or threw the enemy back, no decay unless `make_raised` made one (not for the undead from the start, nor a client's raised enemy), no legion for kinds that aren't a Legion's. Callers check for null
(`e.siege != null and e.siege.breach == b`); there are no forwarding properties on `Enemy`, which
would hide that. Where the answer is the same for every enemy there is a query on `Enemy` instead
(`is_mounted()`, `mount_hp()` is 0 on foot, `has_decayed()`, `haste()` is 1.0 without a legion).
Nothing outside `Enemy` writes `course` except `EnemySiege`, through `start_siege` and `start_lurk`.

Traps that remain for whoever changes enemies:

- **Dice order is part of the game.** `Enemy.setup` rolls in a fixed order (speed, a slime's colour,
  the jitter, the behaviour's construction, the mount, the flyer's first wing phase) and the
  balancing bot's comparison of runs depends on it. `game.raid_rng` is drawn only where a raid is
  decided.
- **Reentrancy.** `dismount` can replace the behaviour while the old one is still in its `tick`;
  `take_damage` can end the wave and autosave before it returns; a blow at a barrier can call back
  `on_devastated_target` and kill the enemy. Keep the `if dead: return` after such calls, never hold
  `behavior` across one, and free a component with `queue_free()`.
- **Clients.** A co-op client builds the kind's own behaviour even for a camp guard, runs only
  `animate`, and gets its look from the replicator (`Replicator._apply_state`, whose order of calls
  matters for the art); `net_mount` changes the kind there without changing the behaviour.
- **`EnemyDecay.is_crumbling` is set before `take_damage`**, because `Waves` and `Stats` read it
  inside the `killed` signal (`Enemy.has_decayed()`); it is taken back if a vampire saves itself
  as a bat.
- **`lurker()` is also true for the leviathan, octopus and arm**, which get no `EnemySiege`, and
  `Waves` may call `give_up()` on them: both work without the component.
- **`flies()` is not "airborne"**: a gargoyle may siege, a bat may not.
- **Saves** hold only camp guards and wrathwoods, with literal keys; `WrathwoodBehavior.State` is
  saved as an int, so don't reorder it. Neither the save format nor the network protocol changes with
  a component moving.
- **Every enemy runs `_process` every frame**: a null check is fine, a new allocation, dictionary or
  group query per frame is not (the legion's leader look-up is throttled for that reason).
- **What a behaviour remembers stays bounded.** An enemy may live a long time (a lurker, a siren
  holding, a guard), so a behaviour's memory of others (a rider's skipped targets, a rat's
  given-up farms, a witch's casts, the octopus's scripted holds) is keyed by instance id, since
  the others may be freed meanwhile, and pruned of the freed and the expired when it is added to
  or searched; a sampled log (the siren's and the octopus's HP, for a hurt dive) drops what is
  older than its window at each sample, not only when it is read.
