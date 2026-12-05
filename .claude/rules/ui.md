---
paths:
  - "scripts/core/camera_controller.gd"
  - "ui/**"
  - "scripts/core/screen_layout.gd"
  - "scripts/core/settings.gd"
  - "scripts/tutorial/**"
  - "tests/hud_bot.*"
  - "tests/build_bot.*"
  - "tests/title_bot.*"
  - "tests/library_bot.*"
  - "tests/stats_bot.*"
  - "tests/tutorial_bot.*"
---

# UI, HUD, controls

Design reasoning: `docs/ui-design.md`, `docs/tutorial-design.md`, `docs/statistics-design.md`. Screenshots: ui-screenshots skill.

## Scenes (the UI is moving from code into scenes: `docs/ui-scenes-plan.md`)

Every UI piece that is moved, and every new one, follows these; reasoning in `docs/ui-design.md` §0.

- **A scene per thing the player sees as one thing**: a screen, panel, dialog, or a repeated row / card. Scene and script side by side under `ui/<feature>/`, same base name; the root's script has a `class_name`.
- **The look comes from the project theme** (`ui/common/outpost_theme.tres`, `gui/theme/custom`) and its type variations, set in the scene (`theme_type_variation`); a recurring new look is a new variation there, not code. Never assign `theme =` at run time. No colours, font sizes or style boxes set in code, except states that change at run time (good / bad, affordable), which use `UiTheme`'s constants.
- **Nodes the script touches have unique names**: `@onready var mode_word: Label = %ModeWord`. Never walk the tree by index. What other code (or a bot) may reach is a public typed member; the rest is private.
- **Lists:** `const RowScene := preload("x_row.tscn")`, `instantiate()`, `add_child` (theme lookups need the tree), then `set_data(...)`. The row script owns its own look and state (`UpgradeCard.set_state`); it signals what the player picked.
- **Dialogs inherit the base dialog scene** (`ui/common/dialog.tscn`, `class_name Dialog`): the inherited scene adds its content under `%Body`, its script `extends Dialog` and uses `title` / `close_button`. It joins `PopupStack` by itself (Esc), is visible in the editor and hides itself in `_ready`, centres in its parent and refits when the parent resizes. With `dims_screen` it dims the rest of the screen and takes its clicks while open (a `ScreenDim`, `ui/common/screen_dim.tscn`, just under it; the save list). An override of `close()` or `_fit()` calls `super()`. No Godot `Window` / `AcceptDialog`. Example: `ui/dialogs/upgrade_dialog.tscn`.
- **Shared pieces** in `ui/common/`: `ConfirmDialog` (asks before something final: `ask(...)`, its `yes` closes it; `Hud.confirm_dialog`), `RichButton` (words with icon tokens; set `rich_text`, `set_bad()` for a red price; its label is `Rich`), `OrientationBox` (row in one orientation, column in the other, per-orientation separation), `grayscale.tscn` (greys what is drawn before it; `Hud.grayscale_rect()` instances it), `GamePause` (a screen that pauses the game holds one: `hold(game)` on open, `release()` on close), theme variations `Rule`, `CardRuleH/V`, `IconText`, `TrainingBar`, `XpBar` (the hero's training progress), `CountLabel` (a number beside its icon), `TopBarButton` (an icon and a count), `BodyLabel` (16 px body text: the info panel's lines), `ToastLabel`, `WarningLabel` (the red warnings under the top bar), `LogLabel` (an event log line), `HotkeyLabel` (a key in F1's list), `DockEntryPanel` / `EntryTitleLabel` (a dock entry, `DockEntry`), `SmallIconText` (small muted lines with icon tokens), `SheetGrip` (the bottom sheet's grip), `ReasonLabel` (small red text: why something can't be done now), `ResearchNode` / `ResearchNodeSelected` / `ResearchBar` (the research dialog's tree nodes and progress), `MarketTile` / `MarketTileSelected` / `MarketTileEmpty` / `MarketTileEmptySelected` (the market dialog's round tiles), `MarketBadge` / `PriceBadgePay` / `PriceBadgeGet` with `BadgeLabel` (a tile's badges: amount, price to pay in red, to get in green), `TileGroupRule` (the thin line between a shelf's groups), `MarketStatusPanel` (the market's state line), `SmallButton` (14 px words: the asking price's steps), `GameTitleLabel` (the game's name on the title screen), `TitleMenuButton` / `TitleMenuPrimaryButton` (the title menu's big buttons), `NoticeLabel` (why a start gave up), `VersionLabel` (the build's version), `LoadingBar` (the start screen's bar), `LibrarySectionLabel` / `LibraryTextLabel` / `LibraryFactsLabel` (a library page's section title, an entry's words and its facts), `StatsSectionButton` (a statistics Summary section's fold button), `StatsVillageLabel` (a village's name over its Summary column; its colour set in code), `StatsLoadingLabel` ("Loading…" while a client waits), `MetricNameLabel` (the Timeline metric's name), `MetricPickerPanel` (the metric picker's box), `CampaignTitleLabel` (the campaign map's title), `CampaignPinLabel` / `CampaignRegionLabel` (ink on the campaign map: a place's name, a region's name), `ParchmentPanel` / `ParchmentTitleLabel` / `ParchmentLabel` (the campaign's parchment scroll and its dark ink).
- **Call down, signal up.** The parent hands its children the game / village (`bind(game)`, after `add_child`); children issue player actions through `Commands` and signal the parent for UI coordination only (the upgrade dialog's `library_requested`, `failed` (a toast), `upgraded`).
- **Each component refreshes itself** (its own `refresh()`): a tick in its own `_process` while visible and the signals of what it shows (the upgrade dialog: its unit's village's `economy.changed`); it is not pushed by a central refresh.
- **Orientation:** a component connects `Layout.changed` in its own `_ready()` and rearranges itself; containers and anchors do the rest. Layout sizes and margins live in the scene (or an `@export` on its script), not as consts in code.
- **Hand-written `.tscn`:** a `uid="uid://..."` in the header and ` unique_id=<positive 31-bit int>` at the end of every `[node ...]` line (`tests/lint.sh` checks tracked scenes; reproducible builds). Don't re-save scenes with a headless `-s` script: without autoloads their scripts fail to compile and the save drops them.
- Split by architecture (one component per thing the player sees as one thing), not by line counts.
- Bots reach the UI through public members and `%UniqueName`s; a refactor may change how a bot reaches a node, never what it checks.

## Behaviour

- **Hotkeys are InputMap actions** in `project.godot`, by keycode; code asks `event.is_action_pressed(...)` (or `Input.is_action_pressed` for held keys), never `KEY_*`. Esc is `ui_cancel`, dialog arrows `ui_left/right/up/down`; Space and Enter are our own (`toggle_pause`, `confirm`, `cutscene_next`), never `ui_accept`. Ask a Shift action before its plain one (the plain one matches with Shift held). A new key is an action plus a row in `Hotkeys.GAME_HELP` (or `EDITOR_HELP`), which F1 shows with the key text read from the InputMap; hero-mode actions are `Hotkeys.HERO_MODES`, actions that close the tactical map first `Hotkeys.MAP_CLOSING`. Don't copy the table into docs. Bots press keys with events that set `keycode`.
- **Esc and popups.** Esc closes the newest open popup like its Close / Cancel (never its OK). Every popup is on the `PopupStack` autoload (dialogs join by themselves; other panels call `PopupStack.register`; `PopupStack.top()` is the newest); with none open, Esc pauses and opens settings (in a game; the title screen goes back a page). The library and statistics close themselves.
- **Pausing screens.** Settings, library and statistics pause the game in single player (greyscale behind them), go back to the earlier speed when closed, and never pause in networked co-op (the settings pause for the co-op host too). Each pauses itself (`GamePause`), not the `Hud`.
- **Stretch and layout.** `canvas_items`, aspect expand; `Layout` switches content scale for portrait and, on desktop, scales the UI by `Config.UI_SCALE` and the user's *UI size* setting. The map does not shrink with it: cameras zoom by `Layout.world_scale` (`CameraController.set_view_zoom`, clamp with `zoom_limits()`). A SubViewport shown in the UI must be sized by the final transform's scale or it is blurry (see `TitleBackdrop._fit`).
- **Portrait and landscape** switch automatically; the UI keeps the same physical size. In portrait the dock becomes a bottom sheet. HUD code mixing screen positions with its own uses `Hud.to_ui`; on phones the HUD keeps clear of cutouts (`Layout.insets`) while the map fills the screen (`Layout.inset` / `Layout.bleed`).
- **Touch vs mouse.** A mouse hovers a placement preview and a click builds; a finger shows the preview with Build / Cancel under it. Never pan or drag by `relative` (see gdscript-gotchas). Check/cross use icons, not characters (mobile browsers lack them).
- **Picking** is by the art's pixels, front-most first, tap again for what is behind (`Config.PICK`, `docs/ui-design.md` §7).
- **The pause menu (settings) is above every other menu.** A dialog that raises itself when it opens goes through `Hud.move_to_top`, which keeps it under the settings; only what the settings open themselves, or a confirmation asked from them, goes over them.
- **Costs and popups** follow resources while open (each its own refresh: its village's `economy.changed` and a tick; there is no central refresh in the `Hud`). Costs show with icons.
- **The library is built from Config** (every kind has an entry; library_bot checks). New kinds and categories need entries.
- **Statistics** count on the host through hooks and the Economy signals; nothing counts before `Stats.start`, after game over, or in the backdrop. Co-op clients ask the host.
- **Title backdrop** is a real game played in slow motion on baked maps; no input, raids, fog or defeat there. New game-wide rules must respect it.
- **Debug builds** (`OS.is_debug_build()`, so the bots too, never a release export) add *Debug...* to the settings. Debug actions are commands. Release hosts refuse them.
- **Tutorial** is a guided game on a fixed map with waves that wait; steps end when done, nothing is blocked. Keep a new step in the design doc's order.
- **F2** saves a screenshot; **F3** steps the log level. The log keeps everything regardless of the level shown.
- **Game log file, co-op.** `Game.log_all` writes a message once for every village: `GameLog.begin_all` mutes the villages' own copies while it runs. Keep that when adding log calls that address all villages.
