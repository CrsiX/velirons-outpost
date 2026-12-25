# Veliron's Outpost

> **For Claude, not for humans.** Project reference for sessions that start without context. `README.md` is the user's: never read it for facts or touch it.

A dark-fantasy isometric village-defense game in Godot 4.7 (GL Compatibility renderer) for Web, Linux, Android and Windows, with mouse, keyboard and touch. The last outpost of Veliron sits on a generated map; monsters come down the roads from the map edge towards the village. Villagers work on their own; the player decides where things get built and who mans the towers. Modes: single player, a story campaign (eleven scenarios), LAN co-op (up to eight villages), a tutorial, a map editor, and a library of reference pages. The simulation runs in grid space; `Iso` projects it to the screen.

## Single source of truth (read first)

- **The code is the source of truth for every number and concrete value.** Tables of kinds live in `data/<table>/` (one `.tres` per kind, typed by its `XxxData` class, whose header documents the fields); single tunable values, and small typed lookups over a fixed list, in `scripts/core/config.gd`, documented there; the balancing bot's own tunables live in `tools/balance/balance_config.gd` (`BalanceConfig`), since they tune a tool, not the game; a campaign scenario's own content and numbers live in its own `scripts/scenarios/scenario_<n>.gd` (the user doesn't want a bloated config.gd); a shader's looks live in its `ShaderMaterial` `.tres` beside the shader (`gdscript-style.md`).
- **Never copy a number, stat table or schema into CLAUDE.md, `.claude/rules/`, `docs/` or a skill.** Point at the symbol instead (`data/enemies/goblin.tres`, `Config.WAVE_FILLER`). Docs explain *why*, never *what*.
- Where code and a doc disagree, the code wins; fix the doc in the same change.
- New design work goes into a `docs/*-design.md` first when it is big, as reasoning.

## Standing rules from the user

- Never modify anything in `exports/` (build outputs). Don't touch `README.md`.
- Never commit: the user commits themselves. Leave changes in the working tree and say what is ready.
- New player units: ask the user how each one is unlocked before building it. Work out a plan before adding new units.
- Every tunable goes into its table's data file or `config.gd` (see above), never hard-coded in scripts.
- Hand-edited scenario maps are never regenerated; see `.claude/rules/scenarios-and-maps.md` (and the edit-handmade-map skill).
- Run test bots one at a time, never in parallel.
- The memory directory (`~/.claude/projects/.../memory/`) can't be written (sandbox), so lasting notes go in the matching rules file or doc, only for very new concepts here.
- No file ever refers to Claude sessions, conversations or interviews with the user, past or ongoing, nor to when something was decided ("as agreed in the session", "decision from 2026-12-18"). A comment states what is true and why; for the reasoning behind a design it points at its doc in `docs/` (`docs/siege-design.md §4`).
- Changes to the design docs in `docs/` that alter the specified behaviour (an actual design decision) need the user's approval first. Fixing typos, reformatting, reordering, matching a doc to the code, and extending it with what was learned since are fine without asking.
- Keep this file under 150 lines; prefer rules or docs over adding here.
- Warnings are errors in this project (see `.claude/rules/gdscript-gotchas.md`).
- A change that alters a rule, a control, the code layout, a test or a working fact updates the matching place **in the same change**: this file for global facts, the matching `.claude/rules/*.md` for area rules, the matching doc for design reasoning, `docs/GLOSSARY.md` for terms. Write what is true now, not change history.

## Where things are documented

- `docs/GLOSSARY.md`: game terms (one line each; read when a term in code or docs is unfamiliar).
- `.claude/rules/*.md`: area rules, loaded when you touch matching files: gdscript-style (Godot style guide, structure, naming, member order, typing, node communication), gdscript-gotchas, other-code-styles (Python and shell), tests-and-bots, art, scenarios-and-maps, military, enemies, village-hero, ui, multiplayer-save, build.
- `docs/*-design.md`: the reasoning behind each area. Keep the matching one up to date with a change:
  - `enemies-design` (waves, difficulty, damage categories, every enemy kind, how an enemy is built), `hero-design`, `village-design` (resources, villagers, buildings, tear-down, warnings), `military-design` (units, barracks, specialising), `acolyte-design` (holy damage), `world-design` (map generator core and an index; split into `world-terrain-design` (zones, water, mountains), `world-roads-design`, `world-objects-design` (special objects, water monsters' spawns); section numbers are kept, so "world-design §9.4" resolves through the index), `multiplayer-design`, `tutorial-design`, `ui-design` (how the UI is built in scenes, title, HUD, dock, placing, dialogs, camera, log), `statistics-design`, `map-editor-design` (editor, JSON map format, maps from files), `aquatic-design` (water monsters), `save-design`, `siege-design` (building HP, repairs, enemies breaking in), `balance-bot-design`, `market-design` (marketplace, trader, trade caravans, salvage, co-op order book), `items-design` (hero equipment and relics), `advancements-design` (research at the town hall). `map-model-design` (the coming map model: levels, layers, ground, plants, decorations, variants, fluids, structures, map objects by ground, every map type, the Desert, the Volcanic, the Coast, the Highlands, the Frozen and the Temperate in full, and the map file format (JSON, also inside saves); agreed, not built). The market, items (equipment, the armoury, where items come from, relics: village-wide and map-wide, selling and trading them) and advancements are built; Pell's stall is not yet folded into the marketplace.
  - `story-design` (premise, characters, factions) and `scenarios-design` (campaign core and index, with a map from old section numbers to files; the scenarios themselves are in `scenarios-1-3-design`, `scenarios-4-6-design`, `scenarios-7-9-design`, `scenarios-10-11-design`, and how the scenario system is built in `scenario-system-design`).
- Skills (procedures): run-bots, ui-screenshots, rebake-title-maps, edit-handmade-map, balance-sweep.

## Environment

- **Godot** 4.7.2 is in `bin/Godot_v4.7.2-stable_linux.x86_64` (the sandbox can't download it). **gdlint** (gdtoolkit), **flake8** and **shellcheck** (shellcheck-py) are in `venv/`; run `GDLINT=venv/bin/gdlint FLAKE8=venv/bin/flake8 SHELLCHECK=venv/bin/shellcheck tests/lint.sh` with `HOME` set to a writable folder such as the scratchpad (it writes a cache under `~/.cache`; `$TMPDIR` may be empty here, and an empty `HOME` makes it fail with "Permission denied" on every file). If `venv/bin/gdlint` "cannot execute" (the venv's scripts name the project's old folder), point `GDLINT` at a two-line script running `venv/bin/python3 -m gdtoolkit.linter "$@"`.
- The sandbox can't write `~/.local/share/godot`: run Godot through the `gd` wrapper described in the run-bots skill.
- Headless runs can't render. Rendered runs (screenshots, a bot drawn for real) use a private virtual display, `xvfb-run -a` (works in the sandbox, software OpenGL); see the ui-screenshots and run-bots skills. The real X display (sandbox off) is only for watching.
- This sandbox runs GDScript roughly 10x slower than a normal PC: judge timings relatively.
- A sudden jump in the clock (a run that seems to have taken hours, a gap in the logs' times) always means the computer was suspended, even if the system records no suspend: don't look for another cause. Bots it hit are restarted once, and that is enough (run-bots skill).
- After adding a `class_name`, import once (`gd --headless --path . --import`) or other scripts won't find it. After changing the map generator or the title scenes' map type / seed, rebake the title maps (rebake-title-maps skill).

## Test commands

Each bot is a scene: `gd --headless --path . --fixed-fps 60 res://tests/<bot>.tscn`. Run them in a background shell, one at a time, with `CI=true`. The run-bots skill has the exact command and the filter to use.

Bots: `sim_bot` (single player end to end), `military_bot`, `rat_bot`, `hud_bot`, `enemy_bot`, `aqua_bot`, `siege_bot`, `advancement_bot`, `market_bot`, `items_bot`, `world_bot`, `tutorial_bot`, `scenario_bot` (`-- --only=N` for one scenario), `library_bot`, `stats_bot`, `save_bot`, `title_bot`, `build_bot`, `coop_bot`, `mapgen_bot`, `map_format_bot`, `editor_bot`, and the two-process net test `tests/run_net_test.sh <gd>`. `tests/run_all.sh` runs every bot in sequence. Lint: `tests/lint.sh`. Art: `python3 tools/gen_art.py`. Balancing bot: balance-sweep skill.

**Baseline:** all bots pass and gdlint is clean. flake8 and shellcheck findings are warnings only (printed, annotations in CI; they don't fail lint): the older Python and shell code still has some, and new code adds none. CI allows no failures, so a fix that breaks a bot is fixed in the same change. The one local exception is title_bot's build-frames check (machine-dependent; skipped with `CI` set). Anything else failing is new. Scenario maps may have no town hall (`Scenario.town_hall`, docs/village-design.md §3c); everywhere else a village needs exactly one.

## Code layout (by directory; look inside for the rest)

```
scripts/
  core/       config.gd (single tunable values), groups (the scene-tree group names), data_table (a data/<table>/ folder as a registry), atomic_file (crash-safe file writes: saves, campaign progress, map files, the device settings), settings (autoload), screen_layout ("Layout" autoload), iso, camera_controller, art + generated art_manifest, sfx, build_info
  world/      map data and generator (gen/), pathing, fog, layers, objects/ (treasure, camp, unlock site, ruined tower, lair, mine)
  systems/    village (one player's village; economy, population, construction, army, research, hero, event log), commands (every action as a checked command), waves, corpses, stats, siege, aqua, wrathwoods, save_game, game_log
  buildings/  building base (HP, devastation, repairs) and every kind
  units/      unit -> civilian -> roles; hero; soldier and military_unit (+ military/ behaviours); enemy (+ enemies/ behaviours, components/); jobs/
  tutorial/   the guided first game
  scenarios/  the campaign: scenario base, scenario_<n>, campaign, scenario_runner, scenario helpers
  net/        Net autoload (ENet session, lobby), lan_discovery, replicator
  editor/     the map editor (map, tools, overlays, checks, JSON; its panels are in ui/editor/)
  game.gd     composition root: villages, command entry, entity ids, speed, selection, raids, defeat; `clock`
ui/           the UI as scenes, by feature, scene and script side by side (hud/hud.tscn composes the game's HUD):
              common/ (outpost_theme.tres is the project theme; ui_theme; icon_tokens; base dialog, PopupStack autoload, shared pieces, the map picker), hud/, dialogs/ (upgrade, research, market),
              title/ (title.tscn, backdrop and its scenes' data, start screen ("Loading" autoload), multiplayer menu, save list), library/, stats/, campaign/, tactical_map/,
              scenarios/ (a scenario's card, cutscene, journal page), tutorial/ (the tutorial's card, its skip question),
              editor/ (the map editor's panels and dialogs)
tools/        gen_art.py (art entry point), art/ (the art generator, by kind), balancing bot (balance_bot.*, balance/ with its tunables in balance_config.gd), map tools, title-map baker, ui_shots, export/stamp scripts, explore_trace, cli_args (every tool's command line)
data/maps/    built-in map files; data/title_maps/ baked backdrop maps; data/<table>/ tables of kinds, one folder each
tests/        the bots, run_all.sh, lint.sh, run_net_test.sh
docs/         design docs and the glossary
scenes/       main.tscn (the game), map_editor.tscn
.github/      CI
```

## Cross-cutting facts

- `game.gd` modes: `tutorial_mode`, `scenario`, `backdrop`, `networked`; a game can be `loaded`. A new game-wide rule may need to respect all of them.
- Every player action is a command (`Commands`) so co-op clients work; the host simulates.
- Difficulty scales enemy strength and loot only (the `EnemyData.scaled_*` getters), never cooldowns or ranges. The one stated exception: a town hall's last-stand countdown (`TownHallData.last_stand`, `data/buildings/town_hall.tres`).
- Game speed is `Engine.time_scale`; real-time code must not be scaled by it.
- Save state: a field that must survive a load needs a `SaveGame.capture` / restore line; a layout change bumps `SaveGame.FORMAT`.
- The game log file (`GameLog`) goes in `user://game_logs`, never a folder named `logs` (Godot's own). It isn't written on the web, in the tutorial, the title backdrop or for a co-op client.
- The debug build adds a *Debug...* page to the settings (a debug export, the editor or the `godot` binary, so the bots too; never a release export).
- Known, not yet looked into: app start-up spends most of its time compiling scripts; the web build has no threads.
