---
paths:
  - "tests/**"
  - "tools/**"
---

# Tests, bots and tools

The procedure for running them is the `run-bots` skill. Rules for writing them:

- **No failing bots.** CI allows none, so a fix that breaks a bot is fixed in the same change. The one local exception is title_bot's frame-time check on this slow sandbox; it passes with `CI` set. Anything else failing is new. Don't record per-bot check counts anywhere: the bots print their own.
- **No private members of game scripts** in a new check (gdscript-style: `_` is private): check what the game does, make the game's own step public (`MountedBehavior.leave_be`), or add a documented read-only member or a `..._for_test` hook on the game script.
- **A bot or tool that plays the game never touches the player's own files**: its `_ready` starts with `ThrowawayUserDir.use` (`tools/throwaway_user_dir.gd`; `bot_base.gd` does it for its bots), which gives it an empty `user://` in the system's temp folder, deleted when it ends, and the default device settings. Anything to keep (a trace, a picture, a save) goes to a path outside `user://`. Only the engine's own files from before the first script (its `logs`) are still in the real folder.
- **Run bots one at a time**, never in parallel (the user's rule). `tests/run_all.sh` runs them in sequence.
- **"ObjectDB instances were leaked at exit"** at the end of a bot is known and harmless: a sound still playing as the program quit (seen with `--verbose`). A leaked Node would be new.
- **Judge timings relatively.** The sandbox runs GDScript roughly an order of magnitude slower than a normal PC. Machine-dependent timing checks are skipped when `CI` is set; set `CI=true` for local runs.
- **`await` every coroutine helper.** Keep waits shorter than whatever frees the game (the title backdrop swaps games on a timer).
- **A test that frees units** (`Army.unstation`, a post torn down) waits until they are home (`Army.walking()` empty) before it measures a rat or an enemy: walkers passing by draw them off (rats chase within `bite_range`).
- **Things that may be freed:** wait with `wait_until(when_gone(x, ...))` (bot_base holds a weak reference); compare instance ids.
- **A bot's `_run()` ends with `finish()`** (`bot_base.gd`; net_bot calls its static `end_bot`): it resets the game speed and the pause, prints the `CHECKS: / FAILURES:` line that `tests/summarize.py` reads and quits with the exit code. Undo anything else the bot changed before that call.
- **A script error ends a bot at once**, as a failure (bot_base's `ScriptErrorWatch`, net_bot's too): an error in `_run()` itself stops it before its `finish()`, and the bot would idle until its timeout. No check may provoke one on purpose. A bot whose own script doesn't parse never starts the watch and still hangs until its timeout.
- **An engine error (`ERROR:`) doesn't fail a bot**; only a `SCRIPT ERROR` or `Parse Error` does (`run_all.sh`). A check that one doesn't happen catches them with a `Logger` added for its span (`OS.add_logger`; bot_base's `ErrorLog`).
- **"Real seconds" are frame time** (`get_process_delta_time() / Engine.time_scale`), as the game counts them, never the wall clock: headless frames come much faster than real time.
- **Fixed offsets from the village centre** can land in a clearing the woods close in. A bot that puts someone out there picks a tile the village can walk to (`find_spot`, rat_bot's `reachable_near`). Keep the other villagers home when a test needs one particular target (a raider hunts anyone outside).
- **A new scenario needs its `_scenario_<n>` in scenario_bot's `scenario_tests`**; CI's job for it (`scenario-<n>`, the name `run_all.sh` takes too) comes from `Campaign.SCENARIOS` by itself and fails while the test is missing.
- **Scenario tests** (`scenario_bot`) check the hand-edited maps' layout: see the scenarios-and-maps rules before editing a map.
- **Monster-camp guards** are enemies: filter them when counting a wave.
- **Library bot** checks that every kind has a library entry and every damage category has its `data/damage_categories/` file and its `Resistances` field (read by `factor`), every `Hero.Mode` its `data/hero_modes/` file (none more), and that unknown art is reported by name, never cached (it prints six `Art:` errors on purpose); **editor_bot** makes a map's save, export and import fail and checks the warning each logs (three `MapLibrary: can't ...` warnings on purpose; any other is a real fault); **map_format_bot** unpacks broken maps (its `A packed map is broken` errors are on purpose); **military_bot** checks the specialisation rule; **save_bot**'s round trip catches missed save state; **sim_bot** checks at the end that no data resource was written (`data_changed` in `bot_base.gd` compares every loaded `data/**.tres` with its file; a new table needs nothing more); **title_bot** fails while the baked title maps are stale.
- **`scripts_bot`** compiles every script under `scripts/`, `ui/`, `tools/` and `tests/` in seconds: run it after a rename or any change to several scripts, since most tools are loaded by no other bot. It fails on what Godot treats as an error, the warnings that `project.godot` makes errors included (`gdscript-gotchas.md`). Those need the editor's binary: CI's stripped run, whose bots play an export, runs it once more on the stock editor (`bots.yml`, the job warnings).
- **The balancing bot** plays whole games and writes a JSON line each; see the balance-sweep skill and `docs/balance-bot-design.md`. Its tunables are in `tools/balance/balance_config.gd` (`BalanceConfig.BOT`, `PROFILES`, ...), not in `config.gd`.
- **Screenshots** of the UI: the ui-screenshots skill.
- **A tool's command line goes through `CliArgs`** (`tools/cli_args.gd`; net_bot's too): it declares its options, so an unknown or misspelt one, a missing or malformed value, or a stray word is refused with exit code 2 instead of being ignored, and `--help` lists them. A tool exits 1 when it can't write what it makes (a file, a picture, a baked map), so a script or CI sees the failure.
- **A new bot needs no list entry**: `tests/run_all.sh` and CI (`.github/workflows/bots.yml`, one job per bot, for `scenario_bot` one per scenario; `mapgen` has its own) find every `tests/*_bot.tscn`. A bot missing from `run_all.sh`'s `all` runs last, so add a cheap one there; a renamed or removed bot must be changed there too, or its run fails as missing.
