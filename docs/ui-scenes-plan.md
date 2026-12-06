# Moving the UI into scenes (plan)

Status: **in progress**. A working plan, followed over several sessions on branch `refactor-ui`
(worktree `../velirons-outpost-ui-scenes`). Delete this file when the last step is done; what
stays true afterwards lives in `docs/ui-design.md` §0 and `.claude/rules/ui.md`.

## Goal

The UI is built the way a typical Godot 4 project builds it, so that a senior Godot developer can
open the project, see each screen, panel and dialog as a scene in the editor, tweak it in the
inspector, and change one piece without reading the rest. Today almost everything is built in
code with `X.new()` (`ui/hud/hud.gd` alone builds the whole HUD), the look comes from
`UiTheme.build()` at run time, and nothing shows in the editor.

A behaviour-preserving refactor: the game looks and behaves the same (best effort, not pixel
perfect). Simulation code does not change in this stage (one exception, the user's choice: the
pause's resume memory moved into `Game` in 2.6).

## Decisions (settled with the user)

1. **UI first; entities later.** Enemies, buildings, the hero and soldiers stay code-built
   `Node2D`s for now; they are a second stage after this one.
2. **Refactoring wins over keeping tests unchanged.** Tests may change **how** they reach things
   (members, node paths), never **what** they check: the same checks, the same messages. No
   "bot access" layer, no forwarding properties kept only for tests: the architecture must not
   depend on the test framework.
3. **One project theme resource** with type variations, set as the project's custom theme, so
   scenes look right in the editor. First step.
4. **Folder layout:** a top-level `ui/` grouped by feature, scene and script side by side
   (`ui/hud/hero_panel.tscn` + `hero_panel.gd`). `scripts/` keeps the simulation.
5. **Repeated rows and cards are small scenes** (preload, `instantiate()`, `set_data(...)`).
6. **Responsive layout:** containers and anchors do what they can; what's left lives in the
   component that owns it, which listens to `Layout.changed` itself. A small reusable
   `OrientationBox` flips a box between row and column.
7. **Checking a step:** bots green, lint clean, the new scenes open in the editor, and before /
   after screenshots of every touched element (landscape and portrait, with its interactions)
   look the same.
8. **One branch `refactor-ui`**; the user commits between steps.
9. **Tests reach components through public typed members** (`hud.hero_panel.mode_word`);
   index walks (`get_child(0).get_child(0)`) become `%UniqueName` lookups. `Hud.control_named`
   stays (the tutorial and scenario hints point at controls through it).
10. **Order of work:** see Steps.
11. **Dialogs are custom panels, not Godot `Window`s** (embedded windows fight the scaling, touch,
    safe-area insets and the web build). One base dialog scene, inherited; the popup stack
    (Esc, `top_popup`) is the base dialog's job.
12. **Call down, signal up.** `Hud` hands each component the game / village (`bind(game)`);
    components issue player actions through `Commands` as today and emit signals only for UI
    coordination, which `Hud` connects.
13. **Each component refreshes itself.** No new simulation signals in this stage.
14. **No line-count rule.** Split by sane architecture: one component per thing the player
    sees as one thing.
15. **Hotkeys move to InputMap actions in this flow** (step 0c, before the HUD split), every key
    including the editor's; the F1 help is built from the InputMap.
16. **No key-rebinding page in this flow**; a separate ticket.

## How every step is done

1. Read the code being moved; grep `tests/` and `tools/` for every member and node it exposes.
2. **Before shots.** Add a mode to `tools/ui_shots` (`--only=<step>`, e.g. `hud_hero`) that drives
   the element the way a player does (clicks, keys, touch; open, hover, pressed, error states) in
   landscape and portrait, through stable entry points only (`hud.open_settings()`,
   `control_named(...)`, input events), never through the component's insides, so the same mode
   runs before and after. Shoot on the old code into `shots/ui-scenes/<step>/before/`
   (gitignored). See the ui-screenshots skill.
3. Build the scene(s) and script(s) following `.claude/rules/ui.md` ("Scenes"); delete the old
   code. Write `.tscn` files as text, with a `uid=` in the header and a `unique_id=` ending every
   `[node]` line (`tests/lint.sh` checks); give new `class_name`s an import
   (`gd --headless --path . --import`).
4. Change the tests' **how** where needed; never their checks or messages.
5. Lint; run the affected bots one at a time (run-bots skill); before handing over, `tests/run_all.sh`.
6. Open each new scene in the editor on the X display and take a screenshot: it opens without
   errors, it is laid out and themed in the 2D view.
7. **After shots** into `shots/ui-scenes/<step>/after/`; look at them beside the before shots and
   fix what differs (layout, sizes, colours, states).
8. Update `docs/ui-design.md` / `.claude/rules/ui.md` / CLAUDE.md where a fact changed (paths,
   names); tick the step below with a one-line note. Leave the changes uncommitted and tell the
   user what is ready.

Bot couplings known today (each step checks the ones in its area): bots call many private `hud._*`
members; index walks are in `tests/build_bot.gd`,
node names bots look up: `"Rich"` (the rich-text label `Hud.set_rich_text` puts in a button),
`"Icon"`, `"Progress"`, `"Action"` (research). `hud._unhandled_key_input` is how bots press keys (events with `keycode`
set).

## Steps

Each step leaves every bot green. Sizes are rough; split a step when it runs long.

### 0. Foundations
- [x] **0a Theme resource.** `ui/common/outpost_theme.tres` is `gui/theme/custom`; no code sets
  `theme =` any more. Variations: `PrimaryButton`, `GoodButton`, `DangerButton`, `SelectedButton`,
  `TitleLabel`, `HeadingLabel`, `SubheadingLabel`, `MutedLabel`, `SmallMutedLabel`, `DialogPanel`,
  `CardPanel`, `OpaquePanel`, `FloatingCard`; `UiTheme.style_*` and the matching panels use them,
  the label helpers are left for the component steps. A variation applies from the next frame.
- [x] **0b Move to `ui/`.** `scripts/ui/*` is in `ui/common/` (`ui_theme`), `ui/hud/`,
  `ui/dialogs/` (upgrade, research, market), `ui/title/` (title screen and `title.tscn`, backdrop,
  loading, multiplayer menu, save list), `ui/library/`, `ui/stats/`, `ui/campaign/`,
  `ui/tactical_map/`; the camera controller is in `scripts/core/`. `tests/lint.sh` lints `ui/`.
- [x] **0c Hotkeys as InputMap actions.** Done: `project.godot` `[input]`, `ui/common/hotkeys.gd`
  (help rows, `HERO_MODES`, `MAP_CLOSING`, key text); Esc `ui_cancel`, arrows `ui_*`, Space / Enter
  own; the editor has its own F1. Plan as it was: Every hotkey in the game and the UI, the map editor's
  included, becomes a named action in `project.godot` (`input/...`); code asks
  `event.is_action_pressed(...)` instead of matching `KEY_*`. Actions are defined by **keycode**
  (as today: W is the letter W on any layout; the bots' key events set `keycode` and keep
  matching). Context stays in code (R: withdraw the selected unit, else the hero rests; arrows and
  Enter inside the research and market dialogs). The F1 help is built from the InputMap plus one
  description per action instead of the hand-kept `KEYS_HELP`; `MAP_CLOSING_KEYS` and
  `HERO_MODE_KEYS` become action lists. No rebinding page in this flow (a separate ticket; easy once
  the settings are a scene, 2.3). Shots: F1 help, landscape and portrait. Before the HUD split, so
  each component takes over the actions it owns.

### 1. Pattern-setter: the upgrade dialog
- [x] **1 Upgrade dialog.** Done: `ui/common/dialog.tscn` (`Dialog`), `PopupStack` autoload (Hud's
  stack moved there; `Hud.register_popup` / `top_popup` are gone), `RichButton` (only the upgrade
  dialog uses it; `Hud.set_rich_text` goes as each component moves), `OrientationBox`,
  `ui/dialogs/upgrade_dialog.tscn` + `upgrade_card.tscn`; conventions in `.claude/rules/ui.md`.
  Shots: `--only=upgrade_dialog`. Plan as it was: build the shared pieces on something small and
  self-contained, then use them everywhere after: `ui/common/dialog.tscn` (base: title row, close
  button, body; registers with the popup stack when shown), a rich-text button
  (`RichButton`, the `"Rich"` label as a scene part instead of `Hud.set_rich_text` adding it),
  `OrientationBox`, and the unit card as a row scene. Settle the `%Name` / `bind` / `refresh`
  conventions in `.claude/rules/ui.md` from what worked.

### 2. The HUD (`hud.gd`), one component at a time
`main.tscn`'s bare `HUD` node becomes an instance of `ui/hud/hud.tscn` in the first step; each step
moves one component out of `hud.gd` into its own scene under `ui/hud/`.
- [x] **2.1 Overlay.** Done: `ui/hud/hud.tscn` (main.tscn instances it), `ui/hud/end_screen.tscn`
  (`EndScreen`: game over, won, session ended), `ui/hud/pause_veil.tscn` (`PauseVeil`: co-op grey
  and banner), `ui/common/grayscale.tscn` + `grayscale.gdshader`; `Hud.show_game_over`,
  `show_session_ended`, `set_host_paused` stay as entry points. Shots: `--only=hud_overlay`.
  Hand-written scenes need a `uid=` header and a `unique_id` on every `[node]` (`tests/lint.sh`).
- [x] **2.2 Confirm dialog.** Done: `ui/common/confirm_dialog.tscn` (`ConfirmDialog`: the base
  dialog with its X hidden and the opaque frame, `OpaquePanel`; `Hud.confirm_dialog`); its
  `ask(...)` / `close()` replace `Hud.ask` / `close_confirm`; it handles its own Enter and keeps its
  confirm button up to date itself. Shots: `--only=confirm_dialog`.
- [x] **2.3 Settings.** Done: `ui/hud/settings/` (`SettingsMenu`: own look, the pause menu;
  `SaveDialog`, `DebugDialog`, `DebugListDialog` (spawn enemy / give item, rows `DebugPick`) inherit
  the base dialog; `Hud.settings`); `ask_back_to_title` moved into it. Pausing is the screen's own
  (`ui/common/game_pause.gd`, `GamePause`), the library and statistics too (their `gray`).
  `Hud.open_settings` / `close_settings` stay as entry points. Shots: `--only=settings`.
- [x] **2.4 Hero panel.** Done: `ui/hud/hero_panel.tscn` (`HeroPanel`, `Hud.hero_panel`: refreshes
  itself, joins `PopupStack`, signals `armoury_requested`, `go_to_hero_requested`, `failed`) and
  `ui/hud/hero_button.tscn` (`HeroButton`, a `RichButton` with the health bar; `Hud.hero_button`);
  `Hud.other_villages` / `next_other_village` / `village_text` are statics; theme variation `XpBar`.
  `toggle_hero_panel` stays as the entry point. Shots: `--only=hero_panel`.
- [x] **2.5 People panel.** Done: `ui/hud/people_panel.tscn` (`PeoplePanel`, `Hud.people_panel`:
  refreshes itself, joins `PopupStack`, `people()`, `go_to_person`, `ask_retire` (moved from `Hud`),
  `fit(top, room)` from the Hud's relayout; signals `failed`, `retired`) and its rows
  `ui/hud/person_row.tscn` (`PersonRow`: `view_button`, `retire_button`, `status_text`).
  `toggle_people` stays as the entry point. Shots: `--only=people_panel`.
- [x] **2.6 Top bar.** Done: `ui/hud/top_bar.tscn` (`TopBar`, `Hud.top_bar`: refreshes itself,
  arranges and fits itself, holds the `HeroButton` (`Hud.hero_button` is now `top_bar.hero_button`),
  `call_wave()` (also the . key), `stats_available()`, `ended`; signals `trade_requested`,
  `people_requested`, `hero_requested`, `map_requested`, `library_requested`, `stats_requested`,
  `settings_requested`, `failed`); theme variations `CountLabel`, `TopBarButton`. The speed is the
  game's: the button sends `set_speed` and follows `Game.speed_changed`; Space's resume memory moved
  into `Game` (`toggle_pause`, `resume_index`; the user's choice, the one simulation change in this
  stage) and `Hud._speed_index` is gone (bots read `game.speed_index`). `Hud.set_speed_index` /
  `toggle_pause` stay as the keys' entry points. Shots: `--only=top_bar`.
- [x] **2.7 Info panel and placing.** Done: `ui/hud/info_panel.tscn` (`InfoPanel`,
  `Hud.info_panel`: `show_info` / `hide_info` / `reshow`, `fit(top, bottom)`, joins `PopupStack`
  (Esc deselects), signals `placed` for the log; `title`, `actions`, `scroll`),
  `ui/hud/mode_controls.tscn` (`ModeControls`, `Hud.mode_controls`: the hint, Cancel and touch's
  Build / cross, `fit(top, right, bottom)`, follows the pending building itself, signals
  `hint_toggled`; `hint_panel`, `hint_label`, `cancel_button`, `place_bar`, `build_button`,
  `no_button`) and `ui/hud/drag_feedback.tscn` (`DragFeedback`, `Hud.drag_feedback`: `ghost`,
  `dock_hint`; the dock's green is `Dock.show_withdraw` since 2.13); theme variation `BodyLabel`.
  `Hud.show_info`, `hide_info`, `set_mode_hint`, `show_place_confirm`, `hide_place_confirm`,
  `show_drag_feedback`, `hide_drag_feedback` stay as the game's entry points (`show_info` folds the
  sheet for a new selection). The game still pushes the info on its tick (`Game._info_timer`).
  Shots: `--only=info_placing`.
- [x] **2.8 Toasts and warnings.** Done: `ui/hud/toasts.tscn` (`Toasts`, `Hud.toasts`: `add`,
  `fit(top, right)`) with its rows `ui/hud/toast.tscn` (`Toast`: fades and frees itself), and
  `ui/hud/warnings.tscn` (`Warnings`, `Hud.warnings`: checks itself every `interval`, `refresh(game_delta)`,
  `fit(top, right)`, `nobody_builds` / `food_warning_due` / `food_warning_text` / `stand_warning_text`
  moved from `Hud`; `stand_warning`, `builder_warning`, `food_warning`, `no_builder_for`; a
  VBoxContainer stacks them); theme variations `ToastLabel`, `WarningLabel`. `Hud.toast` stays as
  the entry point. Shots: `--only=toasts_warnings`.
- [x] **2.9 Trade and send dialogs.** Done: `ui/hud/trade_dialog.tscn` (`TradeDialog`,
  `Hud.trade_dialog`: `toggle(good)`, `good`, `bundle_buttons`, follows the gold itself),
  `ui/hud/send_dialog.tscn` (`SendDialog`, `Hud.send_dialog`: `amounts`, `target`, `rows` of
  `ui/hud/send_row.tscn` (`SendRow`: `step_buttons`), `target_button`, `tax_label`, `send_button`)
  and `ui/hud/send_unit_dialog.tscn` (`SendUnitDialog`, `Hud.send_unit_dialog`: `open(unit)`,
  `target_button`, `go_button`), all inheriting the base dialog. The user's choice: they are
  centred dialogs now, no longer top-left panels; the trade dialog left `Hud.corner_panel_rect`, so
  the tutorial and scenario cards stay in the corner (tutorial_bot checks they don't overlap).
  `Hud.toggle_trade`, `open_send_dialog`, `open_send_unit_dialog` stay as entry points.
  Shots: `--only=trade_send`.
- [x] **2.10 Armoury dialog.** Done: `ui/hud/armoury_dialog.tscn` (`ArmouryDialog`,
  `Hud.armoury_dialog`: `open(slot)`, `slot`, `tabs`, `sell_error(id)` (was `Hud._armoury_sell_error`),
  follows her, the armoury and a tick itself; signals `failed`, `sell_requested`) with its rows
  `ui/hud/armoury_row.tscn` (`ArmouryRow`: `action_button`, `sell_button`, still named `Action` /
  `Sell`); the base dialog's X replaces the old Close button. `Hud.open_armoury` stays as the entry
  point (it raises the dialog with `move_to_top`). Shots: `--only=armoury`.
- [x] **2.11 Log and keys help.** Done: `ui/hud/log_view.tscn` (`LogView`, `Hud.log_view`:
  `fit(left, right, top, bottom)` from `Hud._place_log`, `refresh()`, `lines()` (was
  `Hud.log_lines`), follows its village's log itself) and `ui/hud/keys_dialog.tscn` (`KeysDialog`,
  `Hud.keys_dialog`, a base dialog; it now scrolls where the old panel ran off a small screen);
  theme variations `LogLabel`, `HotkeyLabel`. `Hud.toggle_keys_help` stays as the entry point.
  Shots: `--only=log_keys`.
- [x] **2.12 Dock pages.** Done: `ui/hud/build_page.tscn` (`BuildPage`, `Hud.build_page`:
  `entries`, `buttons`, `grid`; signals `build_pressed`, `build_down`, which the Hud turns into a
  pick or a drag), `ui/hud/village_page.tscn` (`VillagePage`, `Hud.village_page`: `entries` by
  role, `send_entry`; signal `send_requested`) and `ui/hud/army_page.tscn` (`ArmyPage`,
  `Hud.army_page`: `cards`, `reserve_grid`, `selected_unit`, `held` (no rebuild under the finger),
  `recruit_buttons`, `entries`, `send_button`, `rebuild_cards()`; signals `card_down`,
  `upgrade_requested`, `send_requested`), all extending `DockPage` (`ui/hud/dock_page.gd`: binds,
  follows the village, the waves and the corpses and refreshes itself, once a frame; `failed` is a
  toast). Rows: `ui/hud/dock_entry.tscn` (`DockEntry`) and `ui/hud/reserve_card.tscn`
  (`ReserveCard`, `hurt`). Theme variations `DockEntryPanel`, `EntryTitleLabel`, `SmallIconText`.
  The pages leave the Hud's central refresh; `Hud.refresh_soon` still queues theirs. The tabs and
  the container stay in the Hud until 2.13 (`_tab_pages`). Shots: `--only=dock_pages`.
- [x] **2.13 Dock container.** Done: `ui/hud/dock.tscn` (`Dock`, `Hud.dock`: `panel` (was
  `Hud._sidebar`), `toggle_button`, `handle`, `tabs_row`, `tab_buttons`, `scroll`, `pages` (the three
  pages are instanced in it; `Hud.build_page` etc. still point at them), `current_tab`,
  `side_open`, `sheet_open`, `sheet_h`, `select_tab`, `press_tab` (was `_on_tab_pressed`),
  `set_sheet_open`, `sheet_open_height`, `folded_height` (was `_handle_and_tabs_height`),
  `arrange(portrait, top_h, size)` from `Hud._relayout`, `scroll_guard(event, dragging)` from
  `Hud._input`, `auto_collapse` / `auto_restore`, `show_withdraw`, `frozen` (game over); signals
  `layout_changed`, `sheet_moved`, `sheet_dragged`). `SHEET_MAX`, `SHEET_MIN_CONTENT`,
  `SHEET_FLICK` moved from `Hud` to `Dock` (the map editor reads them); `sidebar_width` is an export.
  The handle's grip is the theme variation `SheetGrip`. `Hud.show_tab`, `dock_open`,
  `set_dock_open`, `scroll_to`, `dock_clip`, `is_over_dock` stay as entry points. Shots:
  `--only=dock`.
- [ ] **2.14 What remains of `hud.gd`:** composition, the popup stack (if not all in the base
  dialog), and the game-wide actions no component owns (each component handles its own since 0c).

### 3. The other game dialogs
- [x] **3a Research dialog.** Done: `ui/dialogs/research_dialog.tscn` (`ResearchDialog`,
  `Hud.research_dialog`: inherits the base dialog, the tabs in its title row (`tabs`, rows
  `ResearchTab`), `bind(game, confirm)`, `bind_village`, follows its village's research and
  economy and a tick itself, `step(dir)` / `next_tab(by)` (were `_step` / `_next_tab`), signals
  `failed`, `acted` (the Hud's `refresh_soon`)), its tree `ResearchTree` (`ui/dialogs/research_tree.gd`
  on the scene's `%Tree`: the static `layout` (was `ResearchDialog.layout`), `nodes`, `centres`,
  `node_state`, `step_from`, draws the lines and the halo; nodes `ui/dialogs/research_node.tscn`
  (`ResearchNode`, still with its `Icon`; grey by `research_grey.gdshader`)) and its details
  `ui/dialogs/research_details.tscn` (`ResearchDetails`: `progress`, `action_button` (a
  `RichButton`, still named `Progress` / `Action`), rows `ResearchCondition`). Theme variations
  `ResearchNode`, `ResearchNodeSelected`, `ResearchBar`, `ReasonLabel`. `Hud.open_research` stays
  the entry point (it raises the dialog with `move_to_top`). Shots: `--only=research_dialog`.
- [x] **3b Market dialog.** Done: `ui/dialogs/market_dialog.tscn` (`MarketDialog`,
  `Hud.market_dialog`: inherits the base dialog, its Upgrade (`upgrade_button`, a `RichButton`)
  beside the X and the market's state line (`status`) under the title row, `bind(game)`,
  `bind_village`, follows its village's economy and a tick itself, `open(key)`, `select`,
  `press_button`, `tiles` (key -> `MarketTile`), `selected`, `price`; signals `failed`, `acted`
  (the Hud's `refresh_soon`), `armoury_requested` (the "..." tile)), its shelves
  `ui/dialogs/market_shelf.tscn` (`MarketShelf`, an `OrientationBox`: the name beside the tiles in
  landscape, above them in portrait), tiles `ui/dialogs/market_tile.tscn` (`MarketTile`:
  `price_label`, `amount_label`, `price_badge`; the bot reads them instead of `Price/Text` and
  `Amount/Text`) and details `ui/dialogs/market_details.tscn` (`MarketDetails`: `buttons`, the
  asking price's steps; signals `action_pressed`, `price_stepped`, `guild_price_pressed`). Theme
  variations `MarketTile`, `MarketTileSelected`, `MarketTileEmpty`, `MarketTileEmptySelected`,
  `MarketBadge`, `PriceBadgePay`, `PriceBadgeGet`, `BadgeLabel`, `TileGroupRule`,
  `MarketStatusPanel`, `SmallButton`; `MarketDialog.PAY` / `GET` are gone (market_bot compares
  with `PriceBadgeGet`'s colour). The Hud's central refresh (`_queue_refresh`, `_refresh`,
  `_refresh_dialogs`) went with it, its last user; `refresh_soon` queues the dock pages (game.gd and
  the replicator call it on an unlock). `Hud.open_market` / `toggle_market` stay the entry points
  (it raises the dialog with `move_to_top`). Shots: `--only=market_dialog`.

### 4. Full screens
- [x] **4a Title screen** and the loading screen. Done: `ui/title/title.tscn` (`TitleScreen`: the
  backdrop (`TitleBackdrop`, still code-built inside, a node of the scene), `title_label`, `menu` with
  `main_page` and `singleplayer_page` and every button, `version_label` (always there, hidden when
  unknown), `start_notice`; were `_title`, `_menu`, `_main_page`, `_sp_page`, `_continue_path`
  (`continue_path`), `_update_sp_buttons` (`update_sp_buttons`), `_cycle_map` (`cycle_map`); sizes
  that follow the orientation and the window's height are exports), `ui/title/loading_screen.tscn`
  (the `Loading` autoload is the scene). The multiplayer menu, save list, map picker, library and
  campaign map are still made in code (their own steps). Theme variations `GameTitleLabel`,
  `TitleMenuButton`, `TitleMenuPrimaryButton`, `NoticeLabel`, `VersionLabel`, `LoadingBar`.
  Shots: `--only=title_screen`.
- [x] **4b Multiplayer menu** (join page, lobby) and the save list. Done: `ui/title/multiplayer_menu.tscn`
  (`MultiplayerMenu`, `%MultiplayerMenu` in `title.tscn`: `join_page`, `lobby`, `bind(picker,
  save_list)`; shows the page that fits the session and listens for games while shown), its pages
  `ui/title/join_page.tscn` (`JoinPage`: `identity`, `host_button`, `games_box`, `address_edit`,
  `join_button`, `status_label`, `back_button`, `join`, `game_button(g)`, `refresh_games`;
  signals `back_pressed`, `hosted`) and `ui/title/lobby.tscn` (`Lobby`: `panes` (an
  `OrientationBox`), `players_pane`, `players_box`, `address_label`, `preview`, `settings_pane`,
  `identity`, the buttons, `seed_edit`, `status_label` (was `lobby_status`); static `is_open()`,
  `host_address_text` (was on `MultiplayerMenu`); signal `left`), the name and colour
  `ui/title/village_identity.tscn` (`VillageIdentity`: `name_edit`, `swatches`, `color`,
  `show_settings()`; one per page instead of one pair moved between them), rows
  `colour_swatch.tscn` (`ColourSwatch`), `network_game_button.tscn` (`NetworkGameButton`),
  `lobby_player_row.tscn` (`LobbyPlayerRow`). The save list `ui/title/save_list.tscn` (`SaveList`)
  inherits the base dialog (`dims_screen`, new: a `ScreenDim` under it; sized to the room up to
  `max_size`; `preview` (was `_preview`), `load_button`, `delete_button`, `cancel_button`,
  `bind(confirm)`), rows `save_entry.tscn` (`SaveEntry`); Delete and loading over a game ask with
  the shared `ConfirmDialog` (`choose(...)` takes a confirm title and text; the title screen has
  `%ConfirmDialog`, the settings pass the Hud's); Esc on the title goes through
  `PopupStack.close_top()`. Shots: `--only=multiplayer_menu`.
- [x] **4c Library.** Done: `ui/library/library.tscn` (`Library`: its own dim and `gray`, not a base
  dialog (it keeps its *Close* and its own Esc); `panel`, `close_button`, `note`, `scroll`, `list`
  (were `_panel`, `_note`, `_scroll`, `_list`), `tab_buttons` (was `_tab_buttons`); the panel's
  `max_size` and `margin` are exports; the title screen has it as `%Library`, the Hud instances it),
  rows `library_tab.tscn` (`LibraryTab`), `library_entry.tscn` (`LibraryEntry`: `entry_name`, which
  `shown_names()` reads instead of a meta) and `library_heading.tscn` (`LibraryHeading`, a
  section's title). The pages' contents (`entries`, `tab_note`, `item_facts`, `_n`) stay static
  code in `Library`. Theme variations `LibrarySectionLabel`, `LibraryTextLabel`,
  `LibraryFactsLabel`. Shots: `--only=library`.
- [x] **4d Statistics.** Done: `ui/stats/stats_screen.tscn` (`StatsScreen`: its own dim and `gray`
  like the library, not a base dialog; `bind(game)` (was `setup`), `panel`, `close_button`,
  `tab_buttons` (in the scene now), `loading` (was a row), `scroll`, the three pages `summary`,
  `timeline`, `awards_box` (one shown; were rows of `_list`), `picker` (was `_picker` /
  `_picker_box`); `last_metric` (was `_last_metric`), `timeline_data` (was `_timeline_data`);
  `max_size` and `margin` are exports; the Hud instances it), the Timeline
  `ui/stats/stats_timeline.tscn` (`StatsTimeline`: `pick_button`, `metric_label`, `graph` (the
  `StatsGraph`, still drawing itself), `legend`; signal `pick_pressed`), the picker
  `metric_picker.tscn` (`MetricPicker`: `box`, `buttons`, `open(anchor_rect, selected)`; signal
  `picked`; was `open_picker` / `close_picker`) with icons `metric_button.tscn` (`MetricButton`,
  `metric`), rows `stats_section_button.tscn` (`StatsSectionButton`, `section`),
  `stats_grid.tscn`, `stats_row_name.tscn` (`StatsRowName`, `row_name`), `stats_value.tscn`
  (`StatsValue`, `best`), `stats_village_label.tscn` (`StatsVillageLabel`: a column's village),
  `stats_legend_entry.tscn` (`StatsLegendEntry`) and `award_card.tscn` (`AwardCard`, `award_title`); the bot reads these members
  instead of the metas `row`, `section`, `best`, `award`, `metric*`. The Summary's and Awards'
  contents (`summary_sections`, `awards`) stay code in `StatsScreen`. Theme variations
  `StatsSectionButton`, `StatsVillageLabel`, `StatsLoadingLabel`, `MetricNameLabel`,
  `MetricPickerPanel`. Shots: `--only=stats`.
- [x] **4e Campaign map.** Done: `ui/campaign/campaign_map.tscn` (`CampaignMap`, `%CampaignMap` in
  `title.tscn`: `map_rect` (the picture; its `gui_input` drags and taps), `route`, `scroll`,
  `back_button`, `note`, `pin(id)` (now the `CampaignPin`), `free_rect()` (was `_free_rect`);
  `bar_height` is an export), its pins `ui/campaign/campaign_pin.tscn` (`CampaignPin`: `button`,
  `seal`, `label`, `show_progress`, `pulse`; signal `chosen`), region names `campaign_region.tscn`
  (`CampaignRegion`), the route `campaign_route.gd` (`CampaignRoute` on the scene's `%Route`:
  `stretches`, `draw_in`, still drawn in code), the scroll `campaign_scroll.tscn` (`CampaignScroll`:
  `rows`, `play_button` (were on the map), `show_scenario`, `roll_up`, `unroll`, `fit`, `taken`;
  `width` and margins are exports; signals `scenario_chosen`, `play_pressed`) with rows
  `campaign_row.tscn` (`CampaignRow`). Theme variations `CampaignTitleLabel`, `CampaignPinLabel`,
  `CampaignRegionLabel`, `ParchmentPanel`, `ParchmentTitleLabel`, `ParchmentLabel`. Shots:
  `--only=campaign_map`.
- [x] **4f Tactical map.** Done: `ui/tactical_map/tactical_map.tscn` (`TacticalMap`, the Hud
  instances it: `bind(game)` (was `setup`), the background (`%Background`; its colour moved from
  `Config.TACTICAL_MAP` into the scene, the user's choice), the toggles `%RingsToggle`, `%HpToggle`,
  `%UnitsToggle`, `%EnemiesToggle` (still `buttons` by layer key; the `LAYERS` table is gone, icons
  and tooltips are in the scene), `close_button`; `bar_gap` is an export). The map drawing stays
  code. Shots: `--only=tactical_map`.

### 5. The rest
- [x] **5a Map editor UI.** Done: `ui/editor/editor_ui.tscn` (`EditorUi`, `MapEditor.ui`, loaded
  at run time (its scripts name `MapEditor`): `bind(editor)` (was `setup`), `relayout()` (was
  `_fit`), `portrait`, `status_label`, `open_height()`, `generate(st)` (was `_generate`), the File
  tab's actions; `narrow`, `status_height`, `margin` are exports), its side panels inheriting
  `ui/editor/side_panel.tscn` (`EditorSidePanel`: `heading`, `scroll`, `content`, `open`, `width`,
  `cols()`, finger scrolling and the scroll guard): `tools_panel.tscn` (`EditorToolsPanel`,
  `ui.tools_panel`: `undo_button`, `redo_button`, `view_button`, `tool_grid`, `options`,
  `save_button`, `TOOL_NAMES` and the hints, static `slice_color` (was `EditorUi`); signals
  `file_action`, `tool_changed`) and `inspector_panel.tscn` (`MapInspector`, `ui.inspector`:
  `selection` (was `_inspect`), `tile_box`, `layers`, `problems`, `tile_text`, `water_text`,
  static `relic_choice_name`; rows `problem_button.tscn` (`ProblemButton`); signal `failed`), the
  portrait sheet `editor_sheet.tscn` (`EditorSheet`, `ui.sheet`: `handle`, `tabs`, `tab`, `open`,
  `h`, `press_tab` (was `_on_tab_pressed`), drags itself; signal `moved`), the choices
  `choice_grid.tscn` (`ChoiceGrid`: `set_items`, `buttons`, signal `picked`) with rows
  `choice_button.tscn` (`ChoiceButton`), and the dialogs (base dialogs now, with an X; Esc goes
  through `PopupStack`) `new_map_dialog.tscn` (`NewMapDialog`), `map_properties_dialog.tscn`
  (`MapPropertiesDialog`), `play_map_dialog.tscn` (`PlayMapDialog`). Messages, questions and F1
  use the shared `ui/common/message_dialog.tscn` (`MessageDialog`, new), `ConfirmDialog` and
  `KeysDialog` (moved from `ui/hud/`; `editor_keys`). The map picker moved to
  `ui/common/map_picker.tscn` (`MapPicker`, a base dialog with `dims_screen` like the save list:
  `ok_button`, `delete_button`, `import_button`, `cancel_button`, `info_label`,
  `problems_label`, `bind(confirm)` (Delete and a big map ask with the `ConfirmDialog`); rows
  `map_picker_entry.tscn` (`MapPickerEntry`); the title has it as `%MapPicker`) with
  `MapPreview` (`ui/common/map_preview.gd`). Theme variations `EditorPanel`, `EditorSheetPanel`,
  `EditorHeadingButton`, `EditorButton`, `EditorGoodButton`, `EditorDangerButton`,
  `EditorCheckBox`, `EditorLabel`, `EditorSmallLabel`, `EditorGoldLabel`, `EditorProblemButton`,
  `EditorStatusLabel`; `UiTheme.WARN`. Shots: `--only=map_editor`.
- [x] **5b Scenario cards, cutscene, journal.** Done: in `ui/scenarios/` (the scripts moved there
  from `scripts/scenarios/`; `ScenarioRunner` instances the scenes): `scenario_card.tscn`
  (`ScenarioCard`, `sc.card`: `bind(hud, heading)` (was `build`), `head`, `body`, `lesson` (was
  `_lesson`), `rows` (was `_rows`: objective id -> `ObjectiveRow` instead of a dictionary of its
  parts); the widths and gaps are exports) with rows `objective_row.tscn` (`ObjectiveRow`:
  `tick`, `cross`, `dot`, `text_label`, `set_data`, `set_state`), `cutscene.tscn` (`Cutscene`, a
  `CanvasLayer`: instance it and `play(...)` (bots too); the bars' share is the scene's anchors,
  the box's and the narrow screen's sizes are exports) with choices `cutscene_choice.tscn`, and
  `journal.tscn` (`Journal`: `bind(game)` (was `setup`), added by the runner to the HUD, its grey
  (`gray`) inside it, `close_button`, `max_width` and `margin` exports; it still pauses with
  `apply_speed` as before). Theme variations `CardHeadingButton`, `CardTitleLabel`,
  `CardSectionLabel`, `HintLabel`, `ObjectiveLabel`, `ObjectiveDotLabel`, `CutsceneBox`,
  `CutsceneTitleLabel`, `CutsceneSubLabel`, `CutsceneNameLabel`, `CutsceneLineLabel`,
  `CutsceneButton`, `CutsceneChoiceButton`, `JournalPanel`, `JournalTitleLabel`,
  `JournalTextLabel`. Shots: `--only=scenario_ui`.
- [x] **5c Tutorial card and highlights.** Done: `ui/tutorial/tutorial_card.tscn` (`TutorialCard`,
  `tut.card`: `bind(hud)`, `show_step(...)`, `show_done()`, places itself every frame; `title_label`,
  `text_label`, `progress_label`, `go_button`, `end_row`, `play_on_button`, `title_button`,
  `skip_button` (were `Tutorial._title`, `_text`, `_progress`, `_go`, `_end_row`, `_skip`); signals
  `go_pressed`, `skip_pressed`, `finish_pressed`), `ui/tutorial/skip_dialog.tscn`
  (`TutorialSkipDialog`, `tut.skip_dialog`: a base dialog, X hidden, `dims_screen` (the user's
  choice: the game dims behind it now); signal `finish_pressed`) and the highlight
  `ui/common/highlight.tscn` (`TutorialHighlight`, moved from `scripts/tutorial/`, the scenarios use
  it too: `bind(game)` (was `_init`), `map_layer` (was `_map_layer`), its colours and sizes are
  exports; still drawn in code). Both cards place themselves with `Hud.corner_card_position` (was
  duplicated). `tutorial.gd` and `road_spots.gd` stay in `scripts/tutorial/` (the steps). Shots:
  `--only=tutorial_ui`.

### Later (after this plan; the user's note)
- **Look values in `config.gd`.** A data refactoring of `config.gd` should move the colour
  palettes out of it too, the tactical map's (`Config.TACTICAL_MAP`: buildings, units, enemies,
  rings, rumours) first; its background already moved into its scene in 4f. Suggested: a text
  resource (a small `Resource` class with `@export` colours, saved as a `.tres`), not exports on
  the scene: it is data, not a node; it opens in the inspector and diffs as text; and code outside
  the scene can load it too (`MapPlan.OBJECT_COLORS` is shared by the tactical map, the map editor's
  overlay and `tools/map_shot.gd`). Not decided yet.

### 6. Closing
- [ ] Rewrite the intro of `docs/ui-design.md` (the UI is in scenes now), check CLAUDE.md and the
  rules, delete this plan.
