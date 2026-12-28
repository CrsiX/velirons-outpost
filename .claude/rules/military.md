---
paths:
  - "scripts/units/military_unit.gd"
  - "scripts/units/military/**"
  - "scripts/units/soldier.gd"
  - "scripts/units/summon.gd"
  - "scripts/buildings/bench_post.gd"
  - "scripts/buildings/barracks.gd"
  - "scripts/buildings/hall_bench.gd"
  - "scripts/buildings/grove.gd"
  - "scripts/buildings/training_grounds.gd"
  - "scripts/buildings/tower.gd"
  - "scripts/buildings/watchtower.gd"
  - "tests/military_bot.*"
---

# Military units

Design reasoning: `docs/military-design.md`, `docs/acolyte-design.md`, `docs/hero-design.md`.

- **New player units: ask the user how each one is unlocked before building it.**
- **All numbers come from the data**: `data/military/<kind>.tres` (`MilitaryData` and its subclasses: curves, costs, roles), `Config` (`SUMMON_*`, upkeep), `data/attacks/` and `data/summons/`. Every unit runs on its curves only; no hand-set levels. A stat is named by `MilitaryData.Stat`; a field only some kinds have goes into the subclass of that group (`SummonerData`, ...), and its stat into that class's `range_of`.
- **Specialisation rule.** Branching from a level-`BRANCH_MIN_LEVEL` base unit into a level-1 specialisation must never lower HP or DPS (summoners: summons): a specialisation's level 1 is at least as strong as its base unit at the branch level, and its top level is stronger than the base unit's top level (a higher ceiling). In between it may fall a little short. Branching from a higher level may lose stats: that is the player's choice. `military_bot`'s `_spec_rule_breaks` checks both.
- **Damage data stays in the data.** The library's Damage tab (`Library._damage`) is built from it: who deals each category (`AttackData.category`, `SummonData.category`, `HeroData.category`, `EnemyData.attack_category`) and who resists it (`resist`). Don't hard-code damage facts in unit scripts. Every hit is exactly one category, a `Damage.Category` value (`Damage.id` gives its string id: its data file's name and its `Resistances` field). A new category is a `Damage.Category` value, a `Resistances` field (and its `factor` case) and a `data/damage_categories/` file (library_bot checks all three).
- **Bench posts** (`BenchPost`: the barracks, the grove, the town hall's bench) share benches, sorties, healing and reviving on the bench: army, combat and sortie code asks `is BenchPost`; `is Barracks` means the barracks building (the grove too), never the hall's bench, so it needs no `not b is HallBench` beside it (`is HallBench` is for what is the hall's own: saves, snapshots, raid targets, selection).
- **Who serves where is data**: `MilitaryUnit.fits` asks the unit's `MilitaryData.posts` for the post's `post_kind` (the grove's "grove" is only in `druid.tres`) and the post's `takes_anyone` (the training grounds); never a unit id in code.
- Units on towers can't be hurt; outside (walking, barracks sorties) they can. Units leaving a post walk, and only reappear in the reserve once home.
- **A tower processes only while manned** (`Tower.refresh` switches it; the town hall always does, for its research bar): whatever writes a post's `slots` calls `refresh()` after it, as `set_slot` and the `Replicator` do.
- Summons crumble when their summoner is withdrawn, downed, specialised or back on its bench.
- **A unit that stays on one enemy** (the Death Priest's focus) says so with `MilitaryBehavior.is_focused`: its soldier then stands and only ticks it. Anything that stops a unit at its post calls the behavior's `interrupt`. Holy effects on allies ask `MilitaryData.blessable`; "can it hurt this enemy" is `MilitaryUnit.can_hurt`.
- **An attack's cooldown is a `Cooldown`** (`scripts/units/cooldown.gd`; enemies too): `tick`, `is_ready`, `restart`, never a float set back to the full time, which loses up to a frame per attack (docs/military-design.md §6b).
- **A war cry's haste** is a `Haste`, the `cry` of each `MilitaryUnit`, `Hero` and `Summon`; timers read it through `Combat.haste`. A new kind that a cry can reach owns one too, with a `SaveGame` line.
- **Who can be hurt** is asked of a `Unit`: `dead` and `take_damage` are declared there. A kind that works `dead` out from something else overrides `_is_dead` (`Soldier`), never the property.
- Buffs and auras follow the "strongest counts, no stacking" principle where the docs say so; keep new ones consistent (`Combat` helpers).
- Military units eat wherever they are; `Scenario.army_upkeep` scales it. The hero and summons never eat.
- Co-op: a sent unit joins the other village's army and can't be recalled.
- **Targeting:** the default is nearest the village centre for every unit (`Enemy.remaining`); better / manual targeting are exclusive advancements (`Targeting`: a rule per unit kind, or `Tower.targeting`; `docs/military-design.md` §6a, `docs/advancements-design.md`). New targeting code goes through `Targeting`.
