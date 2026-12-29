---
paths:
  - "scripts/scenarios/**"
  - "data/maps/**"
  - "tools/*map*.gd"
  - "tools/citadel_map.gd"
  - "tools/abbey_map.gd"
  - "scripts/editor/**"
  - "ui/editor/**"
  - "tests/scenario_bot.*"
  - "tests/editor_bot.*"
  - "tests/map_format_bot.*"
---

# Scenarios, maps and the map editor

Outline and reasoning: `docs/scenarios-design.md` (index of the campaign docs; the system itself is `docs/scenario-system-design.md`), `docs/map-editor-design.md`, `docs/story-design.md`.

## Where things live
- A campaign scenario is one file, `scripts/scenarios/scenario_<n>.gd` (a `Scenario`), listed in `Campaign.SCENARIOS`; `ScenarioRunner` plays it. **Its own content and numbers (baseline, waves, texts, cards, objectives) go in that file, not in `config.gd`.** Engine-wide tunables still go in `config.gd`.
- **A text that names a value of the data or `Config` formats it in** (`scenario_9.gd`'s leviathan hint, `scenario_10.gd`'s `_rally_pace`), never copies the number. The limits in a hint's `when` are constants in the scenario's file; the one several share is on `Scenario` (`HERO_LOW_HP`).
- A scenario is a single-player game: no saving, its own map file, intro and outro cutscenes, cards, objectives. Progress is stored by title in `user://campaign.json`; release builds only open unlocked scenarios, debug builds open all.
- **Scenario code rolls with a seeded RNG** (the map's seed, `spec.number` or a fixed number in the scenario's file), never `randomize()`, an unseeded `RandomNumberGenerator` or the global `randf()` and kin, so a scenario_bot failure in it repeats (`ScenarioRunner.road_from`, `LegionCompany.road_route`). The rolls of `Waves` and of the enemies' own behaviours (`CaptainBehavior.way_back`, the vampire's) are not seeded, so only that scenario code's own picks repeat.
- The campaign map's layout is `data/campaign_map.json` (its `_about` says what each part is); `Campaign.read_layout` checks it when read and refuses a broken one with every problem logged, so a new key there needs a line in that check. scenario_bot fails while the shipped file has a problem.
- **No quoted kind ids in checks.** A scenario asks what something is by its class or data (`is WorkerCamp`, `data() is CaptainData`); where it means one kind, the id is a `StringName` const in its own file (`scenario_7.gd`'s `DRUID`), or on the data class when several files check it (`BuildingData.TOWN_HALL`). Content naming ids (waves, units, `build`, posts) stays as written (`docs/scenario-system-design.md`).
- **A cutscene's `do` step is for the scene only** (its figures, walks, dusk, a burst): Skip drops every step after it, so a log line, units, waves, an unlock or the scenario's own look go before or after `play_scene` (or in `on_start`), never in a `do` step. A picked choice's `do` always runs. scenario_bot skips the scenes that once broke this and checks the outcome (`docs/scenario-system-design.md`).
- **A cutscene's figures (`ScenarioRunner.actor`) belong to the runner:** they go when the scene ends, however it ends, so a scene never cleans them up itself (no list in `mark`, no clean-up in `on_poll`). One that leaves mid-scene is kept in a list local to the scene and goes with `drop_actors`; one that must outlive the scene is made with `keep` and removed by the scenario.
- A scenario rule that locks kinds of commands (`Scenario.command_error`) allow-lists `Commands.Category` values, never deny-lists command types, so a new command is refused until it is placed (`docs/scenario-system-design.md`).
- Maps are JSON files (`data/maps/` built in, `user://maps` the user's). The format is canonical and readable; export is strict, import tolerant but refuses anything outside the format. A format change bumps the version in `MapJson`, and older files without the new keys must still read (they get defaults, e.g. no water spawns).
- The map model's rules live in one place, `MapModelChecks`; bots and tools call it (through `tests/map_layer_rules.gd`), never re-implement a rule, and each new rule gets one breaking case in `tests/map_model_cases.gd`.
- Game code holds a plain `MapData` and reads and changes only its layers (`buildable_at`, `has_tree`, `road_at`, `is_passable`, ...; `World.remove_tree` removes a tree's plant, `World.clear_decor` the decoration). The old fields and their queries (`terrain`, `zones`, props, `get_terrain`, `is_road`, `is_forest`, `zone`, `terrain_*`, `label_water`) are `LegacyMap`'s, a `MapData` subclass for the generator, map files of format 1-8, the map editor, `MapChecks` / `MapTidy` and the map tools; a game gets its `to_map()` or `for_game`, never the LegacyMap itself.
- The scenarios' maps: `homecoming.json` for 1 and 2, `wardline.json` for 3 and 10, `guildtown.json` for 4, `old_fort.json` for 5, `battlefield.json` for 6, `refuge.json` for 7, `pale_court.json` for 8, `drowned_abbey.json` for 9, `capital.json` for 11. Some are laid out by tools (`citadel_map.gd`, `abbey_map.gd`, `make_scenario_map.gd`), not generated.

## Hand-edited maps (important)
The user edits scenario maps in the map editor. **Never regenerate those** (`tools/make_scenario_map.gd -- <n> --force`), and change them only by small, targeted edits to the file, never by rerunning the tool. Hand-edited so far: `homecoming.json`, `guildtown.json`, `old_fort.json`, `drowned_abbey.json`, `wardline.json`. The edit-handmade-map skill has the checklist of code tied to each. In short:
- `wardline.json` holds `homecoming.json` tile for tile as its inner area: an edit to one needs the same edit in the other.
- Code that depends on specific tiles (tents, roads' map-edge ends, church and quay tiles, spawns, the number and place of ruins, prebuilt offsets from the village centre) must be rechecked when the user edits a map; scenario_bot has layout checks that name what is assumed.

## Map editor
- Maps of every supported size, isometric or top-down; every edit is undoable. Live checks: errors keep a map from being played, some only warn.
- *Play* tries the map; the settings then offer a way back to the editor.
- A map file can be played in single player and co-op. `MapData.for_game` keeps every village, the played ones first in player order (`MapData.played` counts them); a village at or past `played` is built as ownerless ruins.
- Map objects and the villages' buildings are anchored at their top-left `position` in memory (format 8 files keep their centre `tile`, converted on read and write).
- In portrait the panels are a bottom sheet, like the game's dock.
- Map object kinds are `MapJson`'s constants (`MapJson.TREASURE`, `CAMP`, ...), never quoted ids, though the map's dicts keep plain strings; a new object's and the New dialog's defaults are `Config.EDITOR_NEW_*`. `EditorTools` has one function per piece edit (`place_piece`, `erase_piece`, `flip_piece`, `set_piece_material`): no parameter is both a kind and an edit; the Pieces tool offers `MapJson.PIECE_KINDS` (the building kinds with `BuildingData.placed_by_map`; editor_bot checks they match) and names its edit choices by `MapEditor.PIECE_FLIP`, `PIECE_PAINT_MATERIAL`, `PIECE_ERASE`.

## The village layout and the town hall
- Map format 6 has the `town_hall` piece. Outside the campaign a map without exactly one per village is refused for play (`MapChecks`).
- Scenario maps are hand-made, the 7×7 village or the old 5×5 one (a non-standard layout is only a warning). A scenario has a town hall only with `Scenario.town_hall` on (the default); `ScenarioRunner.hall_error` checks the map agrees both ways, and a mismatch refuses the start (`Game.refuse_start`). Every scenario has it off today, as none of the maps has a hall; flip it when a hall is added to the map. scenario_bot fails on a mismatch (docs/village-design.md §3c).
- A scenario's other map checks (`MapChecks.run(m, false)`) never stop it: they go to the event log at Debug level at the start.
- Marketplace, items and advancements are off in a scenario unless it switches them on; advancements and items also need the town hall (`docs/scenarios-design.md`).
- Nothing carries over between scenarios: a scenario hands over what the story passed on in its own setup (`Scenario.campaign_items`, campaign items such as the First King's Hand; `docs/items-design.md` §5).
