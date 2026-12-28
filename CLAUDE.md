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
- Doing the same thing with less code is better: fewer mechanisms, no duplication, dead code removed, not denser lines (the readability rules still apply). Old code is not sacred: remove or rewrite it when that makes the result simpler, as long as the bots still pass.
- Keep this file under 150 lines; prefer rules or docs over adding here.
- Warnings are errors in this project: `project.godot` lists which, and `scripts_bot` fails on them (see `.claude/rules/gdscript-gotchas.md`).
- A change that alters a rule, a control, the code layout, a test or a working fact updates the matching place **in the same change**: this file for global facts, the matching `.claude/rules/*.md` for area rules, the matching doc for design reasoning, `docs/GLOSSARY.md` for terms. Write what is true now, not change history.

## Where things are documented

Look with `ls` for what is there; this lists only what a name doesn't tell.

- `docs/GLOSSARY.md`: game terms (one line each; read when a term in code or docs is unfamiliar).
- `.claude/rules/*.md`: area rules, loaded when you touch matching files. Skills (`.claude/skills/`) hold procedures.
- `docs/<area>-design.md`: the reasoning behind each area, one doc per area; keep the matching one up to date with a change. `*-plan.md` are work plans. Two areas are split, with an index doc: `world-design` (map generator; terrain, roads and objects in their own docs; its section numbers resolve through it) and `scenarios-design` (the campaign; the scenarios in docs of three, how the system is built in `scenario-system-design`). `map-model-design` (the coming map model and file format) and `server-design` (the dedicated server, operators) are agreed, not built. Pell's stall is not yet folded into the marketplace.

## Environment

- **Godot** 4.7.2 is in `bin/Godot_v4.7.2-stable_linux.x86_64` (the sandbox can't download it). **gdlint** (gdtoolkit), **flake8** and **shellcheck** (shellcheck-py) are in `venv/`; run `GDLINT=venv/bin/gdlint FLAKE8=venv/bin/flake8 SHELLCHECK=venv/bin/shellcheck tests/lint.sh` with `HOME` set to a writable folder such as the scratchpad (it writes a cache under `~/.cache`; `$TMPDIR` may be empty here, and an empty `HOME` makes it fail with "Permission denied" on every file). If `venv/bin/gdlint` "cannot execute" (the venv's scripts name the project's old folder), point `GDLINT` at a two-line script running `venv/bin/python3 -m gdtoolkit.linter "$@"`.
- The sandbox can't write `~/.local/share/godot`: run Godot through the `gd` wrapper described in the run-bots skill.
- Headless runs can't render. Rendered runs (screenshots, a bot drawn for real) use a private virtual display, `xvfb-run -a` (works in the sandbox, software OpenGL); see the ui-screenshots and run-bots skills. The real X display (sandbox off) is only for watching.
- This sandbox runs GDScript roughly 10x slower than a normal PC: judge timings relatively.
- A sudden jump in the clock (a run that seems to have taken hours, a gap in the logs' times) always means the computer was suspended, even if the system records no suspend: don't look for another cause. Bots it hit are restarted once, and that is enough (run-bots skill).
- After adding a `class_name`, import once (`gd --headless --path . --import`) or other scripts won't find it. After changing the map generator or the title scenes' map type / seed, rebake the title maps (rebake-title-maps skill).

## Test commands

Each bot is a scene: `gd --headless --path . --fixed-fps 60 res://tests/<bot>.tscn`. Run them in a background shell, one at a time, with `CI=true`. The run-bots skill has the exact command and the filter to use.

Bots: one scene each in `tests/` (`ls tests/*_bot.tscn`); `scenario_bot` takes `-- --only=N` for one scenario; `net_bot` is a two-process test, run through `tests/run_net_test.sh <gd>`. `tests/run_all.sh` runs every bot in sequence (`scenario-<n>` there: one scenario). Lint: `tests/lint.sh`. Art: `python3 tools/gen_art.py`. Balancing bot: balance-sweep skill.

**Baseline:** all bots pass and gdlint, flake8 and shellcheck are clean. CI allows no failures, so a fix that breaks a bot is fixed in the same change. The one local exception is title_bot's build-frames check (machine-dependent; skipped with `CI` set). Anything else failing is new. Scenario maps may have no town hall (`Scenario.town_hall`, docs/village-design.md §3c); everywhere else a village needs exactly one.

## Code layout

Look inside with `ls`; what a name doesn't tell:

- `scripts/`: the simulation, by area (`core/`, `world/`, `systems/`, `buildings/`, `units/`, ...). `scripts/game.gd` is the composition root (villages, command entry, entity ids, speed, selection, raids, defeat; `clock`). File writes that must survive a crash (saves, campaign progress, map files, device settings) go through `core/atomic_file.gd`.
- `ui/`: the UI as scenes, by feature, scene and script side by side; `ui/hud/hud.tscn` composes the game's HUD, `ui/common/outpost_theme.tres` is the project theme.
- `data/<table>/`: tables of kinds; `data/maps/` the built-in maps, `data/title_maps/` the baked backdrop maps.
- `tools/`: art generator, balancing bot, map tools, ui_shots, export scripts; every tool's command line goes through `tools/cli_args.gd`.
- `scenes/main.tscn` is the game, `scenes/map_editor.tscn` the editor; every change between them and the title goes through `scripts/core/scene_router.gd`.

## Cross-cutting facts

- `game.gd` modes: `tutorial_mode`, `scenario`, `backdrop`, `networked`; a game can be `loaded`. A new game-wide rule may need to respect all of them.
- Every player action is a command (`Commands`) so co-op clients work; the host simulates.
- Difficulty scales enemy strength and loot only (the `EnemyData.scaled_*` getters), never cooldowns or ranges. The one stated exception: a town hall's last-stand countdown (`TownHallData.last_stand`, `data/buildings/town_hall.tres`).
- Game speed is `Engine.time_scale`; real-time code must not be scaled by it.
- Save state: a field that must survive a load needs a `SaveGame.capture` / restore line; a layout change bumps `SaveGame.FORMAT`.
- The game log file (`GameLog`) goes in `user://game_logs`, never a folder named `logs` (Godot's own). It isn't written on the web, in the tutorial, the title backdrop or for a co-op client.
- The debug build adds a *Debug...* page to the settings (a debug export, the editor or the `godot` binary, so the bots too; never a release export).
- Known, not yet looked into: app start-up spends most of its time compiling scripts; the web build has no threads.
