---
name: balance-sweep
description: Run the balancing bot (whole single-player games) over many seeds or config variants and make a report. Use for balance questions.
---

# Balancing bot sweep

Reasoning, the record's schema and the player policy: `docs/balance-bot-design.md`. Tunables: `tools/balance/balance_config.gd` (`BalanceConfig.BOT`, `PROFILES`, ...).

- Sweep: `python3 tools/balance/sweep.py --godot <gd> --jobs 3 --map temperate --seeds 1-10 --out balance_runs/base.jsonl --report balance_runs/report`
- Config variants (a project copy with numbers changed): `tools/balance/variant.py`, e.g. `--set WAVE_HP_GROWTH=1.1` (a config.gd constant), `--set enemies/goblin.hp=30` (an enemy kind's file), `--set BalanceConfig.BOT.speed=2.0` (the bot's own tables) or `--set relics/hawkeye.tower_range=0.2` (a data file's property: `data/relics/hawkeye.tres`; one built-in resource deeper: `defense_classes/wood_defense.resist.fire`); `sweep.py` takes the variants.
- One saved village at a given wave (the balanced player): `GODOT=<gd> tools/bot_save.sh <seed> <map-type> <difficulty 0-2> <last-wave> <save-file>`; it finds Godot through `$GODOT`, else `godot` / `godot4` on the PATH (the sandbox has neither, so pass the `gd` wrapper).
- Report only: `tools/balance/report.py` (tables, charts, CSVs; stdlib only).
- Debugging movement: `--logs=DIR` (each game's game log) and `--moves=DIR` (each game's movement trace) go to the bot (also through `sweep.py`); `python3 tools/balance/moves.py DIR` lists stuck units, `--run RUN --unit U` one unit's history. CI's `balance.yml` keeps both for every game (artifacts `balance-game-logs`, `balance-movement`; `moves.py` also reads the downloaded zip). Design: `docs/balance-bot-design.md` §9.
- Run one process set at a time (the user's no-parallel rule applies to bots; the sweep's own `--jobs` is the sanctioned concurrency). CI's manual `balance.yml` runs full games on many machines.
