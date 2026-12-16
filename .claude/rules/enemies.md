---
paths:
  - "scripts/units/enemy.gd"
  - "scripts/units/enemies/**"
  - "scripts/systems/waves.gd"
  - "scripts/systems/siege.gd"
  - "scripts/systems/aqua.gd"
  - "scripts/systems/wrathwoods.gd"
  - "scripts/systems/corpses.gd"
  - "tests/enemy_bot.*"
  - "tests/siege_bot.*"
  - "tests/aqua_bot.*"
---

# Enemies, waves, sieges

Design reasoning: `docs/enemies-design.md`, `docs/siege-design.md`, `docs/aquatic-design.md`.

- **Every enemy kind is one data file, `data/enemies/<id>.tres`** (`EnemyData`, or the subclass of its behaviour: `WitchData`, `GhoulData`, ...; registry `EnemyData.find/ids/exists`); its `wave_mix` (a `WaveMix`) says from which wave and in what share it joins, its `packs` (a `PackSpawn`) whether it comes in packs. Ids stay strings in saves, messages and scenarios; scenario_bot checks every id a scenario names, library_bot the lair themes'. Data is never written at runtime. Don't put kind stats in scripts, and never ask an enemy's id: a property is a data field (`legion`, `aqua_first_level`), a behaviour its data subclass or behaviour (`is RatData`, `is WitchData`). A new kind needs its library entry, its family (`data/enemy_families/`: a description only, never a number), its holy/poison/damage factors, its art, and a check in enemy_bot.
- **Read strength and loot through the `EnemyData.scaled_*` getters** (`scaled_hp`, `scaled_speed`, `scaled_damage`, `scaled_spell_damage`, `scaled_gold_on_kill`, `scaled_collect`), and an enemy's blows through `Enemy.hit_damage()` / `spell_damage()` (a boss's `power` too); every other field is read as it is (`enemy.data().<field>`).
- **Difficulty scales strength and loot** (the `scaled_*` getters, `Config.difficulty_multiplier`, or a scenario's `EnemyScale` through `Settings.enemy_multiplier`), never cooldowns or ranges. Summoned elementals are not scaled by difficulty.
- **Damage categories.** Resists live in the kind's `resist` (read through `Enemy.damage_factor`); "unholy" kinds and anything raised or undead take extra holy damage and no poison. Keep these in the data so the library's Damage tab stays right. Every enemy blow on one of ours goes through `Enemy.blow` (a poisoner's blow is a `Poison` dose); every blow on a building passes its category (defence classes, `data/defense_classes/`, `Building.defense_class`).
- **What counts for a wave.** Camp guards and wild enemies (wrathwood) don't. Vultures, spider eggs, raised and added-to-wave enemies do. When counting a wave's enemies in tests or code, filter camp guards.
- **Siege.** Ground enemies near a village follow the village's siege field to the cheapest way in and break barriers on the way; kinds that can't siege, flyers, rats and thieves have their own rules (`entry`, `siege` in the kind's file). Mounted enemies never break barriers; they ride in through a breach. A barrier is a building with a `BarrierPart` (`Building.barrier`, from its data's `barrier`): ask that, never its kind.
- **A held wall loses no hut to ground enemies.** Kinds with `siege` 0 lurk outside until a breach (`Enemy.lurker`, `Config.LURK_*`) and leave with the wave's other leftovers; nothing on foot gets through intact walls, and an enemy whose road ends short of the village never "reaches the gate" for free. Keep new ways in (and new raised or spawned enemies inside the walls) to that rule.
- **Raids.** An enemy that gets in burns the nearest intact hut, except the kinds whose file names another outcome (`raid`).
- **Water monsters** only join waves where water lets them reach the village (`Aqua.eligibility`, using the kind's `reach`, which has no usable default: a kind whose wave mix needs water or whose behaviour is an `AquaBehavior` sets it, aqua_bot checks); they dive on deep water and some leave again when only they remain (rules in the `AQUA_*` constants).
- **Faded enemies and immunities.** A faded ghost is untargetable and takes no damage (`Enemy.faded`, `targetable()`), and a unit only targets an enemy its damage category can hurt (`MilitaryUnit.can_face`, `Enemy.hurt_by`). New targeting code (towers, sorties, elementals, the hero, splash) must go through these; villager fear goes through `Enemy.scary()`, and `Siege` skips faded enemies.
- **The hero's net** (`Enemy.net`, docs/items-design.md §6): a netted enemy skips its behaviour and walking until it wears off (fx "net" shows it on every machine). Bosses are `pin_proof` in their file; named and water-only enemies are never netted (`can_be_netted`). A new boss kind gets `pin_proof`.
- **Carriers** (docs/items-design.md §5): an enemy may carry an item (`Enemy.carried_item`, glint `fx` "glint"), given only through `ItemDrops.give` (never water-only, flying, `pin_proof` or named kinds: `ItemDrops.can_carry`). Every way an enemy dies with a reward (`Waves._on_enemy_killed`, `MonsterCamp._on_killed`) calls `ItemDrops.drop_carried`; a new death path must too.
- **Map-wide relics touch enemies** (items-design §7): the Sun disc in `Enemy.damage_factor` (holy on the undead), the Stormglass in a hurt dive's length (`Relics.dive_time`, siren and octopus). A new hurt-dive or holy-resist path goes through them.
- **Holy auras and necromancers.** A High Priest's aura makes a necromancer's cast take longer (when it or the corpse is inside the aura): it slows, never shuts the spell off (`Combat.necro_slow`, `NecromancerBehavior`); a downed ghoul's wake timer is slowed the same way (`Corpse._wake_tick`). Any change to either must keep that link.
- **Raised enemies** (necromancer, `Enemy.is_raised`) are unholy, drain away, pay reduced gold and leave no corpse; keep any new "raisable" kind consistent with that. The drain is a component (`Enemy.decay`, an `EnemyDecay` made by `make_raised`): null for enemies undead from the start (`is_undead`) and for a co-op client's raised ones, so check for null; ask `Enemy.has_decayed()` whether it crumbled.
- **How an enemy gets in is a component** (`Enemy.siege`, an `EnemySiege`: breaching, lurking, the raid inside the walls, `Raid` for whether it raids): null for kinds with entry "none" and the water-bound ones, so check for null (`Enemy.lurker()` is true for water monsters too). Its course is `Enemy.course`: EnemySiege changes it only through `Enemy.start_siege` / `start_lurk`. `EnemyData.is_lurker()` says whether a kind lurks.
- **A concern several kinds share is a component** (`scripts/units/enemies/components/`): a child `Node` without `_process`, null on enemies that don't have it; `Enemy._process` calls its `tick` at its place in the frame.
- **Ghouls** (docs/enemies-design.md §10.17) rise again from their own corpse (`Corpse` downed state, `Waves.rise_ghoul`): a risen ghoul is a new enemy that counts for its waker's wave and pays full kill gold. Packs of a kind come from its `packs` (rats, ghouls), never a `wave_mix`; tests that compare a share with `wave_composition` filter pack kinds out.
- Campaign-only enemies (Dread Legion kinds, Legion cavalry, named captains) are used through the scenario's wave queue entries; some are released when they fall and leave no corpse.
- **Co-op replication.** An enemy's dive state and its `fx` (the siren's song ring, the leviathan's water column, the octopus's arms) travel in the enemy's replicated state, and arms are enemies themselves, so they reach clients automatically. A new behaviour visual must go through `fx` or clients won't see it. A ghoul corpse's twitch travels as its `downed` flag in the corpse's state.
- Wolves, riders, mounts: a mounted kind is a `MountedData` (`mount`, `mount_hp`, `rider`); the ridden animal's own file has `ridden_hp`/`ridden_speed`, the riding rules are the `MOUNTED_*` constants; hits land on the mount until it falls.
- First appearance of a kind per game is logged where the code does so; keep new special kinds consistent.
