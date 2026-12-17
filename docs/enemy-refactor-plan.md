# Plan: split `Enemy` (the god class)

> For the agents that carry it out. This is phase 3 of `docs/data-refactor-plan.md`, in
> detail. Delete this file when the last step is done and what stays true has moved to the
> design docs and rules.

Status: **steps 0 to 13 done**. The table in "Steps" holds each step's status.

## Goal

`scripts/units/enemy.gd` is about 2,000 lines with 87 member variables, 19 of them booleans.
Most serve one kind or one concern. After this plan:

- `Enemy` keeps what every enemy has: identity, HP, speed and path, target village, death,
  damage, the order of a frame, and the questions anyone may ask of any enemy.
- A concern several kinds share is a **component**, null on enemies that don't have it.
- State of one kind is in its **behaviour**.
- Booleans that can't be true together are an **enum**.

**The game plays exactly as before.** No rule, number, log text, save key or network message
changes. An oddity you find is noted under "Found on the way", not fixed here.

## Decisions (the user's; don't reopen)

1. **Access: queries and components.** `Enemy` keeps questions and commands that make sense for
   any enemy (`targetable()`, `flies()`, `is_retreating()`, `slow()`). Everything else is reached
   through the component or behaviour, null-checked (`e.siege != null and e.siege.breach == b`).
   **No forwarding properties**: callers and bots are updated in the step that moves the member.
2. **Commits: one per green step**, with exactly the message in the table: a single line, **no
   `Co-Authored-By` or other trailer**. This is the user's exception to "never commit", for this
   plan only. Never push.
3. **`Enemy.BEHAVIORS` moves into the data** (last code step), **for enemies only**.
   `MilitaryUnit.BEHAVIORS` stays.
4. **The user merges `main` first** (it carries the v0.2.1 release and a higher
   `SaveGame.FORMAT`). Step 0 checks it and stops if it isn't merged. Never merge it yourself.

Taken from the existing docs: components are child `Node`s, like `BarrierPart`; save and network
keys stay, so neither `SaveGame.FORMAT` nor `Net.PROTOCOL` is bumped.

## How to run it

One subagent per step, **strictly one after another** (the reviewer of "Every step" 6 too): they
all edit `enemy.gd`, and the bots must run one at a time. Give each one: "Read `docs/enemy-refactor-plan.md` up to and including
'Traps', then your step, and carry out step N." The next starts only after the commit.
The agents that carry out a step run on Sonnet, the reviewers on Opus.

**Stop and ask instead of guessing** when a step needs a behaviour change, a caller fits none of
the rules, an enum's exclusivity turns out false, or a bot fails for a reason you can't explain.
Leave the tree as it is and report.

### Every step

1. Check the tree is clean and the previous step is committed (`git status --short`,
   `git log -3 --oneline`). Read the rules files for the area: `enemies.md`, `gdscript-style.md`,
   `gdscript-gotchas.md`, `tests-and-bots.md`, and `multiplayer-save.md` when the replicator changes.
2. For each member you move or rename, search afresh, `enemy.gd`'s neighbours included:
   `grep -rnwE '<name>' scripts ui tools tests --include=*.gd`. The caller lists below are a
   start, not the whole. Many receivers are untyped (`node.dead`, `a["node"]`): those fail only
   at run time, so read every hit.
3. Make the change. New `class_name`: run the import, and `git add` the script **and its
   `.gd.uid`** (lint fails on a `.uid` that isn't in git).
4. Update what describes it: `docs/enemies-design.md`, `siege-design.md`, `aquatic-design.md`,
   `.claude/rules/enemies.md` and `military.md`, `docs/GLOSSARY.md`, and comments naming
   `Enemy.<member>`. Find them with the same grep over `docs .claude CLAUDE.md`.
5. Verify (next section): **every bot and lint, in every step**, plus the step's own checks.
   Fix what fails within the step. Never loosen a check to make it pass.
6. Set the step's status in the table and leave the change uncommitted. A **second subagent
   reviews it** (the diff against this plan and the rules); its findings are fixed and verified
   again. Only then is the step committed, with the table's message.
7. Report: what moved, the bots' summary, lint, the balance comparison, anything found.

### Verify

Follow the run-bots skill for the `gd` wrapper; `$SCRATCH` is your absolute scratchpad path.

```
gd --headless --path . --import                                    # after a new class_name
CI=true GODOT=$SCRATCH/gd OUT=$SCRATCH/bots TIMEOUT=2700 tests/run_all.sh
HOME=$SCRATCH GDLINT=$SCRATCH/gdlint tests/lint.sh
```

- `venv/bin/gdlint` may not execute (exit 127: the venv's scripts name the project's old folder).
  `$SCRATCH/gdlint` is a two-line executable script instead: `#!/bin/bash`, then
  `exec <repo>/venv/bin/python3 -m gdtoolkit.linter "$@"`.
- `run_all.sh` runs every bot and the net test in sequence. Run it **in the background** (it
  outlasts a foreground command's limit) and wait for it to finish. Earlier runs on this machine
  took roughly 15 to 25 minutes. To find errors sooner, run the step's own bots first; the full
  run still follows.
- A bot that fails to parse hangs until its timeout: look for `Parse Error` early.
- **Balance comparison**, if step 0 found it usable: the same cases as the baseline must give the
  same JSON lines. A difference means the order of dice rolls, the order within a frame, or a
  rule changed: find it. It does not replace a bot.
- **Pictures**, for steps marked "look": headless runs draw nothing. Take the named
  `tools/ui_shots.gd` sets before and after (ui-screenshots skill) and look at both.

## Target

```
Enemy (Node2D)
  course: Course                 what it is doing about its road and village
  undeath: Undeath               not, raised, or undead from the start
  behavior: EnemyBehavior        its kind's (or CampBehavior); one-kind state
  look: EnemyLook                always            art, colour, jelly, slither
  siege: EnemySiege              null: water-bound kinds, and kinds with entry "none"
  water: EnemyWater              null: habitat "land"
  mount: EnemyMount              null: on foot
  flight: EnemyFlight            null: never flew or hovered
  status: EnemyStatus            null: nothing has slowed, rooted, netted or thrown it yet
  decay: EnemyDecay              null: not draining (make_raised makes it)
  legion: EnemyLegion            null: not a `legion` kind
```

New files go to `scripts/units/enemies/components/` (`enemy_siege.gd`, ...).

```gdscript
enum Course { ROAD, SIEGE, LURK, RETREAT, LEAVE }   # on Enemy
enum Undeath { NONE, RAISED, UNDEAD }               # on Enemy
enum Raid { UNDECIDED, RAIDS, SPARES, DONE }        # on EnemySiege
enum State { GROUND, HOVERING, FLYING, BAT, LANDED } # on EnemyFlight
enum Dive { UP, DIVING, DOWN, SURFACING }           # moves to EnemyWater, same order (sent as an int)
```

Booleans that stay on `Enemy`, because they overlap with everything or last one frame: `dead`
(read untyped on every sort of unit), `spared`, `from_lair`, `self_moved`. `rises` stays too: one
number, and ghouls have no behaviour of their own to hold it.

### Rules for a component

- `class_name EnemyXxx extends Node`, header doc comment, owner passed to `_init(p_enemy: Enemy)`,
  `name` set there. Look at `scripts/buildings/barrier_part.gd`. `EnemyLook` alone is a
  `RefCounted`, like `HeroLook`: every enemy has one and it needs nothing from the tree.
- **No `_process`.** `Enemy._process` calls `tick(delta)` at exactly the point where the code
  runs today. A child's own `_process` runs after its parent's and would reorder the frame.
- Made from the **data** (`habitat`, `entry`, `legion`, `flying`, `hover`) or on first use,
  **never from the behaviour** (see Traps). Construction rolls no dice.
- Sprites and shadows stay children of `Enemy`, not of the component: a plain `Node` breaks the
  canvas parent chain. A component draws through a method `Enemy._draw` calls
  (`water.draw()`, which calls `enemy.draw_line(...)`).
- The component calls its enemy's public methods. Nothing outside `Enemy` writes `course`
  except `EnemySiege`, through the methods of step 2.

### Queries `Enemy` keeps or gains

`targetable hurt_by damage_factor melee_ok melee_reach flies hovers low_priority is_unholy scary
wild remaining hit_point lurker haste guard label data habitat is_amphibian on_deep` stay.
New: `is_sieging()` (SIEGE or LURK), `is_lurking()`, `is_retreating()`, `is_leaving()`,
`is_raised()`, `is_undead()` (UNDEAD only), `is_faded()`, `is_mounted()`, `mount_hp()` (0 on foot).
`submerged`, `is_slowed`, `is_rooted` and `is_netted` stay and ask their component.

Commands that stay, since they apply to any enemy: `slow root net push_back take_damage blow
swing give_up leave_siege retarget give_mount dismount set_walk_speed vanish make_raised
make_undead set_identity pop_in on_devastated_target`.

## Traps

Each of these was found in the code; each would pass a quick reading and break something.

1. **A behaviour isn't a kind.** A camp guard of any kind gets `CampBehavior` after `setup()`
   (`MonsterCamp.add_guard`, `restore_guard`), scenario 9's Abbot (a vampire) included. aqua_bot
   puts a bare `EnemyBehavior` on water monsters and expects diving, bridges and `fx` to work. So
   only state that *only the kind's own behaviour ever uses* may go into a behaviour. Cast with
   `as` and check for null.
2. **Clients.** A co-op client builds the kind's own behaviour even for a camp guard, runs only
   `animate`, and sets looks in `Replicator._apply_state`. `net_mount` changes the kind there
   *without* changing the behaviour. The order of the calls in `_apply_state` matters for the art.
   Keep keys, values and order.
3. **The order of dice rolls is part of the behaviour.** In `setup`: speed, slime colour, jitter
   x, jitter y, the behaviour's construction (the egg's phase), `give_mount`, then `_take_off`'s
   phase. `game.raid_rng` is drawn in `raid_roll` and in the coin flip, the latter only when both
   sorts of target exist.
4. **Reentrancy.** `dismount` can replace `behavior` while the old one is still in its `tick`.
   `take_damage` can end the wave and autosave before it returns. A blow at a barrier can call
   back `on_devastated_target` and kill the enemy. Keep every `if dead: return` that follows such
   a call, never cache `behavior` across one, and free a component with `queue_free()`.
5. **`EnemyDecay.is_crumbling` is set before `take_damage`** (ask `Enemy.has_decayed()`), because `Waves._on_enemy_killed` and `Stats` read it
   inside the `killed` signal, and taken back if a vampire saved itself as a bat.
6. **`lurker()` is true for leviathan, octopus and arm too** (entry "siege" by default, siege 0),
   though they get no `EnemySiege`, and `Waves` may call `give_up()` on them. Both must work with
   `siege == null`. At a road's end such an enemy still logs and vanishes as today.
7. **`flies()` isn't "airborne".** `_may_siege` refuses a bat but allows a gargoyle.
8. **The vampire has no data flag for its bat form**, so `set_airborne` makes `flight` on first
   use. enemy_bot checks that the shadow is the enemy's child number 0.
9. **Saves** hold only camp guards and wrathwoods, with literal keys. `WrathwoodBehavior.State` is
   saved as an int: don't reorder it.
10. **Every enemy runs this every frame.** Null checks are fine; a new allocation, dictionary or
    group query per frame isn't.

## Steps

| # | Step | Commit message | Size | Status |
|---|---|---|---|---|
| 0 | Baseline and missing tests | `Enemy refactor: baseline tests` | M | done |
| 1 | No private access from outside | `Enemy refactor: public members for outside use` | S | done |
| 2 | `Course` enum | `Enemy refactor: course enum` | M | done |
| 3 | `Undeath` enum, `EnemyDecay` | `Enemy refactor: undeath enum and decay component` | S | done |
| 4 | `EnemySiege` | `Enemy refactor: siege component` | L | done |
| 5 | `EnemyWater` | `Enemy refactor: water component` | L | done |
| 6 | `EnemyMount` | `Enemy refactor: mount component` | M | done |
| 7 | `EnemyFlight` | `Enemy refactor: flight component` | M | done |
| 8 | `EnemyStatus` | `Enemy refactor: status component` | S | done |
| 9 | `EnemyLegion` | `Enemy refactor: legion component` | S | done |
| 10 | `EnemyLook` | `Enemy refactor: look component` | M | done |
| 11 | One-kind state into behaviours | `Enemy refactor: kind state into behaviours` | L | done |
| 12 | Behaviours named in the data | `Enemy refactor: behaviours in the data` | M | done |
| 13 | Clean up and docs | `Enemy refactor: clean up and docs` | S | done |

### Step 0: baseline and missing tests

1. `git merge-base --is-ancestor main HEAD`. If that fails, stop: the user merges `main` first.
2. Run every bot and lint **before touching anything**. Anything that fails now is reported, not
   fixed, and the plan waits for the user.
3. Try the balance comparison. With `tools/balance_bot.gd` (options in its header) play a few
   short cases, such as `--map=temperate,coast --seeds=1-2 --max-waves=12`, twice, with
   `--out=$SCRATCH/...` (**`balance_runs/` isn't ignored by git**). Leave out the fields that
   hold real time, date or revision and compare. `docs/balance-bot-design.md` promises the same
   game, but the bot seeds only the global dice and `waves`' own, while camps, lairs and
   wrathwoods call `randomize()`. If the runs differ, try seeding those from the bot (tool code only, no game
   change). If that isn't small, record "not usable" here and rely on the bots.
   **Result: usable up to wave 9**, after seeding the wrathwoods, the rats and the camps' carriers
   in the bot (`_seed_dice`). Lairs, from wave 10, and a market's item offers make generators of
   their own, so longer runs differ; vampires, ghosts and lairs are left to the bots.
   So does an enemy finding its road again (`Enemy.back_to_road`, from `dismount` and
   `MountedBehavior`), and that starts with the first raiders, inside the compared waves. It only
   picks between equally short ways, which these cases' roads hardly have, so it hardly matters
   here. A lone difference there may still be dice: confirm it by running the same code again,
   don't assume it.
   `gd --headless --fixed-fps 60 --path . res://tools/balance_bot.tscn -- --map=temperate,coast --seeds=1-2 --max-waves=9 --out=$SCRATCH/balance/step.jsonl`
   (about 5 minutes; `--out` appends, so start with a new file). Compare line by line by `run_id`,
   leaving out `when`, `rev` and `result.real_seconds` (and, in a step that changes an enemy's
   data, such as 12, `config_hash`). Baseline files
   live in the scratchpad; a later session makes them again from the commit "Fixed lurking enemies walking through intact
   gates" (it changed one of the four games) in a separate
   worktree.
4. Add checks to `tests/enemy_bot.gd`, written against **today's** code:
   - A replication round trip, the way aqua_bot does it for the siren
     (`Replicator._describe`, then `_apply_state` on a fresh copy): raised, undead, bat, landed and
     fed vulture, faded ghost, rider with a hurt mount and a ready charge, thief with gold and
     with cargo, necromancer's beam, hatched shell, and a raider that became a goblin. Check state
     **and** look (texture, `modulate`, scale, sack, shadow). Nothing tests these today.
   - A camp-guard vampire hurt below `bat_below` stays on its feet and dies as a plain fighter.
   - A camp-guard slime keeps its colour through `SaveGame` (if save_bot doesn't check it).
   - Every rider kind and the kind it becomes (`MountedData.rider`) agree in `entry`, `habitat`,
     `legion`, `flying` and `hover`: later steps keep the components across that change.

### Step 1: no private access from outside

Pure renames and small accessors; no logic. The style rule forbids reading another script's `_x`.

- `_jitter` becomes `jitter` (waves, mounted_behavior, aqua_bot).
- `_set_moving` is `Unit`'s. Add a public `stand_still()` on `Enemy` for the ghost, leviathan,
  octopus and vulture behaviours (all of them pass `false`).
- `LeviathanBehavior` writes `dive` and calls `_show_dive`: add `start_under()`. It sets DOWN and
  shows it with no splash, as now.
- Bots: `_set_dive(UP)` becomes a documented `come_up_at_once()`; `_haste_at = -INF` becomes
  `refresh_lead()` (step 9: `legion.refresh()`); `_slip`, `_halt_left`, `_push_immune`, `_shadow` and `_sack` become public
  (`slip_time`, `halt_left`, `push_immune`, `shadow`, `sack`); `_walk_factor()` (enemy_bot) is
  asked through a public `walk_factor()`.

Done when no script or bot outside `enemy.gd` reads an `Enemy` member with a leading `_`.

### Step 2: `Course` enum

Replaces `sieging`, `lurking`, `retreating` and `leaving`, still in `enemy.gd`.

| From | To | Where |
|---|---|---|
| ROAD | SIEGE | `_siege_tick`, `_start_siege_at_end` |
| SIEGE | LURK | `_lurk_tick`, no open way |
| LURK | SIEGE | `_lurk_tick`, a breach opened |
| SIEGE, LURK | ROAD | `leave_siege` |
| any | RETREAT | new `start_retreat()` (captain, commander) |
| ROAD, SIEGE, LURK | LEAVE | `give_up` |

- `sieging` was true while lurking too: every old read of `sieging` becomes `is_sieging()`.
- `leave_siege()` goes back to ROAD **only from SIEGE or LURK**, and always clears `breach`. A
  retreating or leaving enemy that is retargeted keeps its course, as today.
- Captain and commander set `retreating` *before* `leave_siege()`. `start_retreat()` must call
  `leave_siege()` first, or the siege's end is never recorded.
- `_process` asks `leaving` first at a path's end; keep that order.
- Callers: the captain, commander, mounted and vampire behaviours, `waves.gd`,
  `legion_company.gd`, `scenario_5.gd`, `scenario_11.gd`, `ui_shots.gd`, and the enemy, siege,
  military and scenario bots.
- Log lines that print these flags keep their text.

Check first: siege, enemy, scenario, military.

### Step 3: `Undeath` enum and `EnemyDecay`

- `raised` and `undead` become `undeath`. They can't both be true: a raised enemy is always made
  fresh, and only eggs and spiderlings are made undead, which leave no corpse to raise.
- `make_raised` makes an `EnemyDecay` with the rate. `decayed` becomes
  `EnemyDecay.is_crumbling`, with a null-checked query `Enemy.has_decayed()` for `waves.gd` and
  `stats.gd` (trap 5). The drain stays where it is in the frame: after the ride, before the root
  timer.
- Several bots and the replicator set `raised = true` directly: no drain, no change of HP. They
  set `undeath` instead of calling `make_raised`; the replicator still sets the colour itself.
- Callers: `game.gd`, `waves.gd`, `stats.gd`, `corpse.gd`, `replicator.gd`, the flee and spider
  mother behaviours, `balance_recorder.gd`, `ui_shots.gd`, and the aqua, enemy, stats, military and
  scenario bots. `stats_screen.gd` has its own `raised`: leave it.

Check first: enemy, stats, aqua, military.

### Step 4: `EnemySiege`

The largest block: the sections "at the village", "inside the walls" and "lurking", and
`_siege_push`.

- **State:** `breach`, `lurked`, `slip_time`, `raid_hut`, `raid_target`, `raid: Raid` (replaces
  `raids` and `raid_done`), and private: blow cooldown, scan timer, lurk rest, last barrier
  broken, when it last left a siege.
- **Made** in `setup` when `entry != "none"` and the habitat isn't "water". It is kept when a
  rider becomes its rider kind.
- **Interface for `Enemy._process`:** `tick(delta) -> bool` (was `_siege_tick`),
  `held_at_gate(delta) -> bool`, `start_at_end() -> bool`. For outsiders: `in_lurk_range`,
  `tower_reach`, `push_back(tiles)`.
- **Stays on `Enemy`:** `course` and its queries, `lurker()`, `give_up()`, `leave_siege()`
  (tells `siege` if there is one), `on_devastated_target()` (passes it on), and `_get_in()`, which
  ends the enemy's life and emits `reached_gate`; make it public as `get_in(how)`.
- `lurker_kind(sp)` becomes `EnemyData.is_lurker()` (`Waves`, the library, enemy_bot).
- `game.gd`: `raids == 1 if raids >= 0 else raid_roll(g)` becomes: no `siege`, or UNDECIDED,
  rolls; RAIDS raids; SPARES doesn't; DONE returns early. Null-check `raid_hut`, also in `_maul`.
- `_log_unbroken_entry` must work without a component (trap 6).
- Callers: `game.gd`, `waves.gd`, the mounted, necromancer and snake behaviours, `ui_shots.gd`,
  and the siege, enemy and rat bots.

Check first: siege, enemy, rat, sim, coop.

### Step 5: `EnemyWater` (look)

- **State:** `state: Dive` (was `dive`), its timer, the splash timer, and `body` (here, not in
  `AquaBehavior`: aqua_bot's bare behaviours need it).
- **Moves in:** `can_submerge`, `_under_bridge_at`, `must_be_under`, `dive_down`, `surface`,
  `_set_dive`, `_tick_dive`, `_show_dive`, `_wades`, `_wade`, `net_dive`, `start_under`,
  `come_up_at_once`, and the drawing of ripples, song, jet and tentacles. The drawing is chosen
  by `fx`, as now, so it works whatever the behaviour.
- **Made** in `setup` when the habitat isn't "land".
- **Stays on `Enemy`:** `habitat`, `is_amphibian`, `on_deep`, `targetable`, `melee_ok`,
  `melee_reach`, `submerged()`, and `fx` (the glint and the net use it on land).
- `dive` is sent as an int (`dv`); on land the replicator sends 0.
- The `behavior != "arm"` test in `_wades` becomes a check for `ArmBehavior`. aqua_bot's bare
  behaviours are never on an arm; check that this is still so.
- `_process` has two entry points: the wading before `behavior.animate`, and the dive after the
  client's return. Clients advance the dive themselves.
- Callers: the leviathan, siren, octopus and aqua behaviours, `tactical_map.gd`,
  `replicator.gd`, aqua_bot.

Check first: aqua, scenario, net. Pictures: the siren, leviathan and octopus, before and after.

### Step 6: `EnemyMount` (look)

- `Enemy.mount` changes type: from the animal's id to the component, null on foot. The id is
  `mount.animal`. **Read every hit of `mount`**: `mount != ""` compiles on an untyped receiver
  and is wrong. `MountedData.mount` is another field and stays.
- **State:** `animal`, `hp`, `max_hp`, `charge_ready`, `ride_in`, `halt_left`, and private: tiles
  ridden, where from, the dust timer.
- **Moves in:** `_tick_ride`, `_charge_look`, `halt`, `spend_charge`, and the hit on the mount
  (`_hurt_mount`), which calls `enemy.dismount(source, true)` at 0 HP.
- **Stays on `Enemy`:** `give_mount`, `dismount`, `_become`, `back_to_road`, `net_mount`,
  `_run_off`, since they change the enemy itself.
- In `dismount`, set `mount = null` where `mount` is emptied today: after `mount_fell` or
  `_run_off`, before `_become` and `on_dismount`. `ride_in` goes with it: no rule reads it on
  foot, only a debug log line did, which then showed a stale value.
- `hero.gd`, `targeting.gd` and `combat.gd` add the mount's HP to the enemy's: use `mount_hp()`.
  In `combat.gd` the mount may be gone after the blow, so ask again before `halt`.
- More callers: `legion_company.gd`, `mounted_behavior.gd`, `replicator.gd` (`mt mh mm cg`,
  `""` and 0 on foot), `waves.gd`, `ui_shots.gd`, and the enemy and scenario bots.

Check first: enemy, scenario, military, net. Pictures: riders and a captain on a horse.

### Step 7: `EnemyFlight` (look)

- Replaces `airborne` and `landed` with `state`, and takes `shadow`, the flap timer and the base
  offset. `flies()` is FLYING or BAT; `hovers()` is HOVERING.
- GROUND is a vampire back on its feet. The states can't overlap: a kind is a vampire, a
  vulture, another flyer, a ghost, or none of these.
- **Made** in `setup` when the data says `flying` or `hover`, at the point where `_take_off` runs
  today (trap 3), or by `set_airborne` (trap 8).
- **Moves in:** `set_airborne`, `set_landed`, `_take_off`, `_land`, `_fly`, `_hover`. Keep
  one-line `set_airborne` and `set_landed` on `Enemy`: they make the component where needed.
- The tween in `set_airborne` reads the state again in its callback. Keep that: the state can
  change during the tween.
- `set_landed` ends by applying the meals' size, since `Art.apply` resets the scale. Keep the
  call until step 11.
- Callers: the vampire and vulture behaviours, `replicator.gd` (`air`, `ld`), `ui_shots.gd`,
  enemy_bot.

Check first: enemy, siege, net. Pictures: `vultures`, `ghosts`, a vampire as a bat.

### Step 8: `EnemyStatus`

- **State:** the slow's factor and time, the root's time and when it may come again, the push
  immunity, the net's time and sprite.
- **Made** on first use by `slow`, `root`, `net`, `push_back`, and on every machine when `fx`
  has "net" (a client shows the net but never runs the timer).
- `tick(delta) -> bool` returns whether a net holds it. One call where the root timer is now is
  enough: nothing between the push timer's place and there reads the push immunity. Check that.
- The root's and the slow's ends redraw and reset `speed` and the tint; keep both.
- `set_walk_speed` and `_walk_factor` stay on `Enemy` and ask `status`. The roots' drawing moves in.

Check first: military, items, scenario.

### Step 9: `EnemyLegion` (look)

- **State:** haste, guard, when it last looked. **Moves in:** `_lead` and its refresh.
- **Made** when `data().legion`. `haste()` and `guard()` stay on `Enemy` and return 1.0 without it.
- The rings of banner-bearers and commanders move in too. They depend on the data, not the
  behaviour, so a Legion camp guard has them. Check that every kind with a `banner_radius` and
  every `CommanderData` is a `legion` kind; if not, leave that ring on `Enemy`.
- Keep the half-second rhythm per enemy: it is what keeps the group query affordable.

Check first: scenario, enemy.

### Step 10: `EnemyLook` (look)

- **State:** `color`, `art_override`, and private: slither distance and last place.
- **Moves in:** `unit_art`, `art_base`, `_refresh_art`, `_show_art`, `set_color`, `is_jelly`,
  `slithers`, `_slither` and the jelly part of `_animate`. `Enemy._animate` and `_set_moving` stay
  as short overrides that choose.
- `given_name` stays on `Enemy`: it is in the log and the rules, not only in the picture.
- The slime's colour is rolled in `setup` between speed and jitter (trap 3). It is saved for camp
  guards (`"c"`) and sent at spawn.
- `EnemyWater`, `EnemyFlight` and `EnemyMount` now ask `look` for the art.
- Callers: `save_game.gd`, `monster_camp.gd`, `waves.gd`, `replicator.gd`, `tactical_map.gd`,
  `item_drops.gd`, scenarios, bots.

Check first: enemy, save, net, scenario. Pictures: `snakes`, slimes, a captain on a horse.

### Step 11: one-kind state into behaviours (look)

New hooks on `EnemyBehavior`, with neutral defaults: `draw(enemy)` (called from `Enemy._draw`
after the roots), `is_hidden() -> bool`, `stays_when_dead() -> bool`, `look_scale() -> float`.

| State | To | Notes |
|---|---|---|
| `loot_gold`, `loot_cargo`, `sack` | `ThiefBehavior` | `waves.gd` reads both in the `killed` signal and empties the cargo; market, enemy, scenario bots |
| `channel_to` and its beam | `NecromancerBehavior` | uses `draw`; `Enemy` redraws while `fx` is set, so the behaviour must ask for its own redraw, on clients too (`animate`) |
| `fed` | `VultureBehavior` (`meals`) | `look_scale` replaces step 7's call after landing; a client gets `fd` only when it changes |
| `faded`, its tween, `set_faded` | `GhostBehavior` | `Enemy.is_faded()` asks `behavior.is_hidden()`; `siege.gd`, `hero.gd`, `summon.gd`; enemy and military bots |
| `holding` | `ArmBehavior` | `military_behavior.gd` sorts by it, `octopus_behavior.gd` sets it |
| `post`, `post_leash` | `AquaBehavior` | override `wild()`; scenario 9 uses `set_post`; `waves.gd` already has the `AquaBehavior` at hand |
| `shell`, `hatch_out`, `net_shell` | `EggBehavior` | `_process` asks `stays_when_dead()`; the replicator sends a dead enemy only while it has a shell |

- Any of these on an enemy with another behaviour (a camp guard) reads as "none". That matches
  today, since `CampBehavior` never sets them.
- In `_apply_state`, cast the behaviour and skip on null; keep the order.
- If this grows too big for one agent, stop after a row: every row is complete by itself and may
  be committed as `Enemy refactor: kind state into behaviours (<kind>)`, each with all bots and
  lint.

Check first: enemy, market, scenario, aqua, net. Pictures: `ghosts`, `vultures`, a necromancer's
beam, a hatched egg.

### Step 12: behaviours named in the data

As `BuildingData.script_class` does it, for enemies only.

- `EnemyData.behavior` becomes `@export var behavior: Script`, and
  `make_behavior() -> EnemyBehavior` creates it. `Enemy.BEHAVIORS` goes.
- **Every** file in `data/enemies/` names its script, also those that relied on the "melee"
  default. Give `enemy_data.gd` no default: a file could then leave it out, and a save in the
  editor strips a value equal to the default.
- Comparisons with a string become a comparison with the class (`spec.behavior == ArmBehavior`):
  `commands.gd`, `item_drops.gd`, `EnemyData.is_lurker()` ("flee"), `debug_list_dialog.gd`,
  `library.gd`, and the enemy, sim and aqua bots.
  `grep -rnE 'behavior (==|!=) "' scripts ui tools tests` must come back empty.
- sim_bot's check of the table becomes: every kind's `behavior` is set and extends
  `EnemyBehavior`. A wrong path shows only at load.
- Update "Wanted later" in `data-refactor-plan.md`: enemies done, military units still open.

Check first: sim, library, aqua, enemy.

### Step 13: clean up and docs

- `enemy.gd`: member order by `gdscript-style.md`, a header comment that lists the components, dead
  code and stale comments gone.
- `docs/enemies-design.md`: a short section on how an enemy is built (what belongs on `Enemy`, in
  a component, in a behaviour; why components come from the data). The gist as one bullet in
  `.claude/rules/enemies.md`; add `components/` to its `paths` if `enemies/**` doesn't cover it. Terms
  in `docs/GLOSSARY.md`, `components/` in CLAUDE.md's code layout.
- `docs/data-refactor-plan.md`: phase 3 done.
- Ask the user about "Found on the way", and whether to delete this plan.

## Done when

- None of the variables listed as moved is left on `Enemy`, and its only booleans are `dead`,
  `spared`, `from_lair` and `self_moved`.
- `Enemy.BEHAVIORS` is gone, and no script reads an enemy's private member.
- `SaveGame.FORMAT` and `Net.PROTOCOL` are what they were after step 0.
- Every bot passes, lint is clean, and the balance comparison (if usable) shows no difference.

## Found on the way

Not fixed by this plan. Add to it; the user decides.

- Co-op clients aren't told that a commander retreats, nor an enemy's own name or art, so they
  would keep drawing a beaten commander's ring. The Legion appears only in the campaign, which is
  single player.
- `Enemy.lurker()` is true for water-bound monsters, so `Waves` may tell an octopus to give up.
- A rider that loses its mount gets a new number (`Enemy._become`), but the number (`"u"`) is only
  in an enemy's spawn data, not in its state: a client that saw the raider goes on calling the
  goblin by the raider's number, where the host's log uses the new one.
- Not a fault of a step: a bot now and then ends with "ObjectDB instances were leaked at exit". Seen
  with `--verbose`, it was a sound still playing as the program quit. A leaked Node would be new.
- A monster that dives sits lower after its first dive: `EnemyWater._show_dive` sets the sprite's
  offset to 0 when it is up again, which overwrites the art's own offset (seen on the siren).
- A lurker in a tight spot stands idle for several rests: `EnemySiege._roam_tile` doesn't ask whether
  there is a way to the tile it picks (`lurk_way`), and a pick without one costs a whole further rest.
  The check alone doesn't cure it, it also takes more tries, which changes every lurker's dice.
- A vampire that turns into a bat or lands while slowed is at full speed again, though it keeps the
  frost's tint: `VampireBehavior` sets `speed` directly, past `set_walk_speed` (by reading only).
- A fed vulture's size is `1.0 + 0.1 * meals` (`VultureBehavior.look_scale`): the 0.1 is a literal, not in `VultureData`
  (`grow` is the HP and damage share).
- For step 13: `push_back`'s doc comment in `enemy.gd` sits above `can_be_pushed`.
