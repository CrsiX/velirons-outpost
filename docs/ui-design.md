# Veliron's Outpost: the interface (design)

Status: **built; describes the current code**.
Scope: everything the player sees and touches outside the map simulation. That covers the
title screen, the HUD (top bar, dock, panels, dialogs, warnings, log), placing buildings,
stationing units, the camera, the speed and pause rules, and the portrait / landscape layouts.
The tutorial card and its highlights are in docs/tutorial-design.md. The multiplayer join page,
lobby and co-op dialogs are in docs/multiplayer-design.md.

The UI is built from scenes under `ui/`, grouped by feature, each scene beside its script: the
game's HUD is `ui/hud/hud.tscn` (class `Hud`, a CanvasLayer, which `scenes/main.tscn` instances
and which composes the HUD's components), the title is `ui/title/title.tscn` (`TitleScreen`), the
map editor's panels are `ui/editor/editor_ui.tscn`; the other files are named below. Layout sizes
and margins live in the scenes (or as exports on their scripts); balance numbers live in
`scripts/core/config.gd` (single values) and `data/` (tables). This document does not copy either: it says why.

## 0. How the UI is built

The UI is built the way a typical Godot 4 project builds it, so a Godot developer finds what they
expect: each screen, panel, dialog and repeated row is a scene they can open, see and tweak in the
editor, and change without reading the rest. It used to be built in code, which made layout
invisible outside a running game, left nothing to tweak in the inspector, and grew `hud.gd` into
one file that owned every panel. What stays code is drawing that follows the view or the data (the
tactical map, the campaign route, the research tree's lines, the statistics graph, the tutorial's
highlight) and the colours that come from data (`UiTheme.tint`: a village's colour swatch, the map
editor's slices; the boxes' shape is the theme's).

- **A project theme resource with type variations** instead of a theme built at run time: scenes
  only look right in the editor if the editor can see the theme, and a variation set in the
  inspector replaces the helper calls that each picked a size and colour.
- **Scenes grouped by feature under `ui/`**, scene and script side by side, because that is where
  a Godot developer looks; `scripts/` keeps the simulation.
- **Custom dialogs, not Godot `Window`s.** Embedded windows bring their own scaling, input and
  focus rules, which fight the portrait / landscape content scale, touch, the safe-area insets and
  the web build. One base dialog scene (`ui/common/dialog.tscn`), inherited, carries the title
  row, the close button, centring in its parent, and joins the popup stack (Esc closes the
  newest). A dialog that must keep the screen behind it out of reach (the save list) sets
  `dims_screen`: a dim just under it in its parent, rather than a full-screen wrapper around the
  dialog, so it stays one dialog with the same entry points. The stack is an autoload (`PopupStack`), not the HUD's, so dialogs outside a game (the
  title screen, the editor) can use it too; the HUD's other panels register there as well.
- **Small shared pieces** in `ui/common/`: `RichButton` (a button whose words carry icon tokens,
  its `Rich` label part of the scene), `OrientationBox` (a box that is a row in one orientation
  and a column in the other), so a component's portrait layout is a property, not code, and
  `grayscale.tscn` (a full-rect rect whose shader, `grayscale.gdshader`, turns everything drawn
  before it grey: the pausing screens' backdrop), a shader file rather than shader code in a
  script, so the editor shows it. `IconTokens` (the icon tokens' art, their BBCode, plain words and size) is a
  static class in `ui/common/` rather than part of the `Hud`: the world's floating text, the dialogs and the
  bots draw or read icon-token text without a HUD.
- **Call down, signal up; each component refreshes itself.** `Hud` composes the game's components
  and hands them the game; a component issues player actions through `Commands` like every other
  input path (co-op), and signals its parent only to coordinate the UI.
- **Orientation** is announced by the `Layout` autoload (`Layout.changed`); each component
  listens and rearranges itself. The `Hud` only tells the pieces that share the screen where they
  may go (their `fit(...)`: below the top bar, beside the dock, above the info panel), since that
  depends on the others.
- **Tests reach the UI through public typed members and `%UniqueName`s**, never by walking the
  tree by index or through a layer kept for them: the architecture must not depend on the test
  framework. Moving a piece may change how a bot reaches a node, never what it checks.
- **Map entities are not UI.** Enemies, buildings, the hero and soldiers are `Node2D`s that draw
  themselves from generated art and their data (`data/`, `Config`). Whether and how they become scenes is a later,
  separate stage.

## 1. Principles

- **One UI for mouse, keyboard and touch.** Targets are finger-sized everywhere, so the same
  controls work on a phone and on a desktop. A press only counts as a drag after it moves
  `Config.DRAG_THRESHOLD` (`Game`, `CameraController` and so the map editor, `Dock` and
  `TacticalMap` all use it), so a tap is a tap everywhere. A press that turns into a scroll or a
  drag never fires a button.
- **Scroll bars** show wherever a list doesn't fit, so the player sees that there is more. Vertical
  ones are thin (8 px, the theme's `VScrollBar`). The upgrade dialog and the research tree have
  finger-thick ones (`FingerVScrollBar`, `FingerHScrollBar`).
- **Two layouts, chosen by shape, not device** (§11): landscape and portrait. A narrow desktop
  window should behave like a phone, and a tablet like a desktop. Every screen listens to
  `Layout.changed` or the viewport's `size_changed` and rearranges.
- **Costs and XP as icons.** Texts hold tokens (e.g. `{gold}`, `{xp}`, `{hp}`, `{item:<id>}`; the list is
  `IconTokens.ART` and `IconTokens.ID_TAGS`)
  that a `RichButton` / `IconTokens.bbcode` draw as icons: players read the icon faster than the
  word, and the text stays translatable. Plain words stay readable through `IconTokens.plain(b)`
  (tests use it). "HP" stays a word in sentences.
- **Theme:** `ui/common/outpost_theme.tres`, the project's custom theme (`gui/theme/custom`), so every
  Control and the editor see it without a `theme =` anywhere. Its type variations name the looks that
  recur (buttons for go-ahead / leave / selected, gold headings, muted hints, dialog and card panels)
  so a scene picks one in the inspector instead of setting sizes and colours. `UiTheme`
  (`ui/common/ui_theme.gd`) keeps the colours code needs for states and `tint()`, which
  shows a variation's box in a colour from the data (each colour's box is made once and shared, as
  a lobby change refreshes every swatch); `style_selected` sets the selected look (the
  theme's `SelectedButton` box as an override, so it doesn't clobber another variation).

## 2. Title screen (`title.tscn`, `title_backdrop.gd`)

The screen is a scene: the backdrop, the game's name, the version and the menu's two pages
(`main_page`, `singleplayer_page`) with their buttons are in it, and so is the multiplayer menu
(`multiplayer_menu.tscn`: its join page and lobby are scenes of their own) and the confirmation
the save list asks with; the save list (`save_list.tscn`, a base dialog over a dim) is instanced
by the title screen and the settings; so is the library (`ui/library/library.tscn`, §9); the map
picker (`%MapPicker`, `ui/common/map_picker.tscn`) and the campaign map (`%CampaignMap`, below)
are in the title scene. The title's size, its height and the
menu buttons' heights for short screens are exports of `TitleScreen`, since they change with the
orientation and the window's height.

- **Main page:** one button per entry (Campaign, Singleplayer, Multiplayer, Tutorial, Library, Map
  Editor, Exit), each with its own icon at the same size. Exit is hidden in the browser, since a
  page can't close its tab.
- **Singleplayer page:** Continue comes first and is the primary button when a save exists, with a
  line saying what it would load, because coming back to a game is the common case. Without a save,
  Play is primary. Difficulty and map type cycle on one button each (a fixed small set); a map file
  is chosen from the map picker. The choices live in the `Settings` autoload: they carry over into
  the game and back but last only until the app closes. Only the multiplayer name and colour are
  saved to disk. Saves: docs/save-design.md.
- **Multiplayer page:** `MultiplayerMenu` (docs/multiplayer-design.md), two pages: `JoinPage` and
  `Lobby`. Each has its own `VillageIdentity` (name and colour), filled from the settings when its
  page comes up, rather than one pair of controls moved between them: the settings already hold
  the last name and colour, and a page that owns its controls can be opened in the editor whole.
  The title screen opens on it when a LAN session is still open (coming back from a game).
- **Campaign map** (`CampaignMap`, `ui/campaign/campaign_map.tscn`, `%CampaignMap` in the title
  scene): *Campaign* opens an old fantasy map of the kingdom filling the whole screen, so the
  campaign scales to any number of scenarios and any screen without a list of cards. The geography
  is in docs/story-design.md §4a. Its pieces are scenes: a place's pin with its name and seal
  (`CampaignPin`), a region's name (`CampaignRegion`), the scroll (`CampaignScroll`, rows
  `CampaignRow`); the map's view (zoom, glide, drag) stays in `CampaignMap`, and the route draws
  itself in code (`CampaignRoute`) because it follows the view.
  - *One layout file serves picture and route* (`data/campaign_map.json`, `Campaign.layout()` /
    `places()` / `route()`), so the drawn roads and the route Brenna walks always match. The
    picture (`campaign_map`) is made by `tools/art/campaign_map.py` from it. The file is checked
    once when first read (`Campaign.read_layout`: known keys, points, every road between known
    places, towns or junctions), as `MapJson` checks a map: a broken file is reported with every
    problem (`push_error`) and an empty map of the picture's size stands in, and a place the map
    lacks simply has no pin, so a slip in hand-edited data never turns into a script error in the
    menu. The places and the road graph are worked out once with it.
  - *The picture has no writing.* Region names are labels laid over it (`Campaign.REGIONS`), so they
    stay sharp at any zoom and can be translated. A name is set in the font size the zoom asks for,
    not scaled (that blurs it), and shaped again only when that size changes, so a drag only moves it.
  - *The view* always covers the screen, so no edge ever shows. Choosing a place glides the map to
    it, a drag pans it (by position differences, as the game's camera), a tap on the map rolls the
    scroll up, and a turned or resized screen keeps the chosen place in view.
  - *Places, not scenarios, are the pins:* scenarios on the same map share a place (`Scenario.place`).
    A pin is at least a finger's size.
  - *Brenna's route* runs along the roads from each scenario's place to the next one's
    (`Campaign.route`): a trail where done, dashes ahead, and the stretch to the next scenario draws
    itself in when the map opens, so the player sees where the story goes next.
  - *Progress on the map:* places not yet open aren't shown at all (no pin, no hint of a spoiler);
    a place whose scenarios are all completed carries a wax seal; the next one pulses.
  - *Choosing:* a tap on a pin unrolls a parchment scroll (landscape: on the right; portrait: a
    sheet along the bottom) with the place's scenarios, the chosen one's portrait and line, and
    **Play**. It opens on the next scenario to play. Arrow keys step, Enter plays, Esc rolls the
    scroll up, then closes the map.
  - **Progress** (`Campaign.completed`, `user://campaign.json`) is remembered by scenario *title*,
    on this device. Release builds open a scenario only once unlocked (the first, one after a
    completed one, or one before a completed one, so a scenario added later never locks out what was
    already played); debug builds open them all. The file carries a format number, and another format
    is read as no progress rather than migrated. It is written atomically (docs/scenario-system-design.md).
- **In a scenario** (docs/scenario-system-design.md): its **card** sits top left where the tutorial's
  does (`ScenarioCard`, `ui/scenarios/scenario_card.tscn`, rows `ObjectiveRow`): a heading that folds the card, the teaching card, an orange hint when one
  comes up, and the objectives with their progress. The scenario places it when the HUD says that
  its corner changed (`Hud.corner_changed`), not every frame. The highlight is the tutorial's
  (`TutorialHighlight`, `ui/common/highlight.tscn`). **Cutscenes**
  (`Cutscene`, `ui/scenarios/cutscene.tscn`, a layer over everything) hide the HUD and use black bars and a dialogue box at the
  bottom so they read as film, with *Skip* always at hand. A **journal page** (`Journal`, `ui/scenarios/journal.tscn`) is a
  parchment panel over a dimmed, paused game (single player) with *Close* (a HUD popup, so Esc too).
  The **trade stall's panel** shows its goods, whether the merchant is there, rats, and one *Buy*
  per lot.
- **Tutorial** sets `Settings.tutorial_next` and starts the game scene (docs/tutorial-design.md).
- **Library** opens the same `Library` scene the game uses (§9). There is no game to pause here.
- **Keys:** Enter opens the Singleplayer page, and on it continues the newest save (or, without
  one, starts a new game). Esc goes back to the main page, or leaves the online session from the
  multiplayer pages. F11 does nothing here (it only works in the game, §11).
- **Layout:** in landscape the title is on top and the menu sits on the left over the backdrop. In
  portrait the title is smaller and the menu is centred lower down. The menu moves up so it never
  runs off the bottom, but never over the title; on short screens the buttons shrink.
- **The backdrop** (`TitleBackdrop`, settings in `Config.TITLE_BACKDROP_*`): a real game plays itself
  behind the menu, so the title screen shows what the game is rather than a still picture.
  - Each scene is a fresh `Game` with `backdrop = true` on a fixed map, with its own posts, manned
    units, timed enemy groups and a drifting camera; each scene is a `TitleSceneData` in
    `data/title_scenes/`, what they share is `Config.TITLE_BACKDROP_*`. With
    `TITLE_BACKDROP_RANDOM` on, each next scene is random, never the one just played.
  - **Timing:** slow motion, faded in from and out to black, shaded so the menu reads. The screen is
    black until the first scene is made.
  - **Making a scene must never freeze the menu.** The menu shows first, over black; only then is
    the first scene made. Between two scenes it fades to black, frees the old game, makes the next
    one and fades in.
    - The map is baked (`tools/bake_title_maps.tscn` into `data/title_maps/`, `BakedMap`) because
      generating one takes seconds. `prepare` hands it over as `Game.preset_map`; a missing bake is
      generated. title_bot checks that the bake matches the generator.
    - The game is built over many frames: `Game.build_step()` (called from `Game._ready`,
      `World.setup`, `GroundLayer.setup`, `Hud.setup`) yields to the next frame once the current one
      has spent `build_slice`; for any other game it returns at once. Meanwhile the game is
      `PROCESS_MODE_DISABLED` and its SubViewport doesn't render.
      The HUD itself doesn't process until `Hud.setup` ends, and its pieces either wait for their
      `bind` or guard their own `_process`, so nothing leans on the game being held still. A game freed mid-build just ends: Godot drops the
      coroutines of a freed object, so `Hud.setup` never resumes on it.
    - Placing the posts (`start`) runs in one call, so it is kept cheap: the road is looked up in
      a set, and each tile's fit is worked out once even though the searched stretches overlap.
    - A `play(i)` while a scene is still being made waits for it, then makes scene `i`.
  - **What is off:** the game renders into its own SubViewport with `gui_disable_input`, so it gets
    no input (Space doesn't pause it). It has no HUD, fog, sound, raids or defeat. Its clock and
    tweens run in real time, whatever `Engine.time_scale` is.
  - Leaving the title screen ends the backdrop and puts speed and sound back to normal.
  - The SubViewport is sized by the final canvas transform (`_fit`), or it would be blurry.
- **Build version** (`BuildInfo`): shown small in the bottom right, only the part that is known
  (nothing in the editor and in any build made without `tools/export.sh` or CI); the numbers come
  from a stamp file written while a build is exported.
- **Refresh** (web only): a small link left of the version that reloads past every cache, the
  service worker's and the browser's, so a new build is picked up without Shift+F5 (a game key).
  It lives on the title screen only, where nothing unsaved can be lost; IndexedDB (saves,
  settings) is kept.

## 2a. The start screen (`loading_screen.tscn`, the autoload `Loading`)

Free play's *Play*, a loaded save and a co-op start go **black at once**, before the level scene
even loads. Once the game's first frame is drawn the bar goes, the screen stays **plain black** for
`Config.LOADING_BLACK`, and the game **fades in** over `LOADING_FADE`. The game never fades in over the
bar: a half-faded bar on top of the map looks broken.
Why: a level takes a moment to make, and a black screen that fades into the map reads as a
deliberate start instead of a frozen menu. Scenarios, the tutorial and the map editor's Play have
their own starts and don't use it. The black catches clicks and keys, so nothing reaches the game
under it.

- **The bar** shows only when a map is generated (not for a map from a file or a save, which have
  nothing to make). The generator pauses for a frame after each stage (`generate_async`), which is
  what lets the bar move on the web build, which has no threads. Try *n* (from 1) fills the bar to
  *n* / (*n* + 1), each stage by its weight (`Config.MAP_STAGE_WEIGHTS`). A map that passes jumps
  it to full; a failed one starts the next try from where the bar is, so it only ever goes
  forward. It stays full while the level is built.
- **Giving up:** after `MAP_TRIES` failed tries the start stops and goes back to the title (free
  play) with a toast naming the seed, or for co-op everyone goes back to the lobby with that line
  and presses Ready again. The title shows the toast for `LOADING_NOTICE_TIME`.
- **Co-op:** the host's start makes every client black too, and sends them its bar. Built, the host
  waits **paused** until every connected client has built the level too, at most
  `LOADING_WAIT_CLIENTS` real seconds, with *Waiting for clients...* under the bar on every screen that
  waits. Then one "go" makes everyone fade in together. A client that is later still gets "go"
  as soon as it is ready.
- **One start at a time:** asked for again before the level scene loads, it is still one start.
  Called off before then (`Loading.cancel`: a co-op game that ends or goes back to the lobby), the
  game doesn't open at all.

## 3. The top bar

- **Contents.** The left group holds the resources and the hero; the right group the wave controls
  and the buttons for map, library, statistics and settings. It is `ui/hud/top_bar.tscn`
  (`TopBar`, `Hud.top_bar`): it refreshes itself, sends Call now and the speed button's changes to
  the game as commands, and signals the Hud to open the panels its buttons stand for.
  - Food shows its rate next to the amount and turns red while the village starves: the rate is the
    number the player manages, the colour says it is too late.
  - The food and material counters are buttons that open emergency trading for their good, since
    "I need food / material" is when the player looks at them. One panel, showing the good whose
    counter was tapped; tapping that counter again closes it.
  - The hero's button carries her health bar along its bottom edge (`HERO_HP_BAR`), so she can be
    watched without opening her panel.
  - The wave text and call button say what the wave is doing ("Fighting...", "Not yet" while the
    tutorial holds the wave).
- **Landscape:** one row. If it doesn't fit the width, `TopBar.fit` gives up the least useful
  things first: spacing, then the wave text (the call button and enemy count still say enough),
  then the food rate. It refits whenever its content grows, not only on a resize.
- **Portrait:** two rows: the wave controls on top, the resources and hero below. The top bar
  arranges itself on `Layout.changed`; the Hud lays the rest out below its `height()`.
- **The top-left panels** (hero panel, villager list) share a corner. Opening one closes the
  other, so they never stack over each other; emergency trading, a dialog in the middle, closes
  them too (and they close it).

## 4. The dock: sidebar and bottom sheet

- The dock has three tabs, Build, Village and Army. Army shows the units in stock on top and the
  units to recruit below, because stationing is the frequent action; locked kinds stay hidden until
  unlocked. Each entry has an icon, a title, a description and an action button.
- **The pages** are scenes of their own (`BuildPage`, `VillagePage`, `ArmyPage`, all `DockPage`s),
  made of entry rows (`DockEntry`) and, in the Army tab, reserve cards (`ReserveCard`). Each page
  follows the village it shows and the game itself and refreshes once a frame at most, because the
  same costs and counts change from many places (resources, people, army, buildings, waves,
  corpses, research). The Army page doesn't remake its cards while one is pressed or dragged
  (`ArmyPage.held`): that would free the card under the finger. If that unit leaves the reserve
  meanwhile (a co-op client's order the host answers late), or the game ends, the press or drag ends
  at once with no tap and no drop (`ArmyPage.held_left`, `Dock.frozen`), and the cards are remade.
- **Landscape: the sidebar** on the right, with a toggle that folds it to the edge for more map.
- **Portrait: the bottom sheet.** The tabs always show along the bottom edge, where the thumb is; a
  page slides up above them.
  - **Height:** as tall as the page needs, but at most about half the screen (`Dock.SHEET_MAX`), so the
    map stays visible, and never so short that it shows less than a few entries
    (`Dock.SHEET_MIN_CONTENT`).
  - **Tap:** a tab or the chevron opens the sheet. Tapping the open tab, the chevron or the handle
    folds it. A tap on another tab only switches the tab.
  - **Drag:** the handle, any tab, the gaps between tabs and the chevron all pull the sheet along
    with the finger, because a thumb doesn't aim at one small handle. On release a flick
    (`Dock.SHEET_FLICK`) decides the direction, otherwise the nearer end wins.
  - **Scrolling:** entries scroll by finger from anywhere on them. Buttons pass drags on to the
    scroll container, and a press that became a scroll doesn't fire its button on release.
  - **Folding by itself:** the sheet folds away while you place a building, station a unit or drag a
    unit card, and comes back afterwards (`Dock.auto_collapse` / `auto_restore`), so it never covers
    where you are working. A new selection folds it too, so the info panel has room above it.
- The dock is one scene (`ui/hud/dock.tscn`, `Dock`): the panel (sidebar or sheet) with its handle,
  tabs and pages, and the button beside it, which moves into the tab row in portrait. It lays
  itself out when the Hud tells it the orientation and the top bar's height (`arrange`) and signals
  when it opened, folded or changed height, so the Hud can move what keeps clear of it. Its scroll
  guard sees every input event (the dock's own `_input`), because a press that became a scroll must
  not fire its button.
- **Dragging out of the dock is the dock's** (`Dock._input`): a press on a Build entry or a reserve
  card, the drag past `DRAG_THRESHOLD` once the pointer has left the dock, and the drop. It needs
  only the dock and the game (`Game.drag_build` / `drop_build`, `preview_drag`, `begin_station`),
  so the Hud is not in the way. It signals the Hud only for what is the HUD's: a card's drag
  starting (`unit_drag_started`: the unit's image under the pointer, `Hud.drag_feedback`) and its
  drop (`unit_dropped`: the Hud stations it unless the pointer is over the HUD, `Hud.is_over_ui`).
- **What covers the map** (`Hud.is_over_ui`) is every shown control in the HUD that doesn't ignore
  the mouse, plus the placing hint, which lets taps through but takes no drop. There is no list to
  keep: a new panel or dialog counts by itself, and whatever only shows something over the map
  (toasts, warnings, the event log) must have `mouse_filter` *Ignore*.
- The layout constants are in the dock (`Dock`), not `config.gd`, because they aren't balance
  numbers; the sheet's are constants because the map editor's sheet behaves the same. The
  warning delays are tunables, so they are in config (`NO_BUILDER_DELAY`, `STARVATION_WARNING`).

## 5. Placing buildings (`Game.begin_build` and friends)

- **One building per pick.** Tapping a Build entry picks it, and tapping the same entry again puts
  it away (`Game.toggle_build`). Once a building is placed, build mode ends: a stuck mode is the
  worst mistake on touch.
- While picking, a hint names the building, and a big red Cancel button sits in the bottom corner,
  where the thumb is. The hint, Cancel and touch's Build / cross are one scene,
  `ui/hud/mode_controls.tscn` (`ModeControls`, `Hud.mode_controls`), which places them itself
  (the Hud tells it the room the top bar and the dock take, `fit`) and signals `hint_toggled` so the
  Hud folds the portrait sheet meanwhile.
- **Cancel paths:** the Cancel button, the picked entry again, Esc, right-click, and Android's back
  button (while placing or stationing, `quit_on_go_back` is off and the back request cancels
  instead of quitting).
- **Mouse** (`Layout.touch` false): the building follows the pointer, green where it can go and red
  where it can't. A click builds it. A refusal shows as a toast and it stays picked.
- **Touch** (`Layout.touch` true: the last press came from a finger): there is no hover, so the
  first tap shows the building there with **Build** and a cross under it
  (`Hud.show_place_confirm`). A finger can't preview and commit in one touch without fat-finger
  mistakes. Build is disabled where it can't go, with the reason as its tooltip and in the hint.
  Tapping Build or the building builds it; tapping elsewhere moves it. The buttons follow the
  building when the map pans and stay on screen.
- Check and cross are icons (`icon_yes`, `icon_no`), not the characters, which mobile browsers'
  fonts lack.
- **Drag from the Build tab:** pull an entry out of the dock onto the map and let go to build it
  there. Under a finger it shows a little above the finger, so the finger doesn't hide it. Let go
  over the dock to put it away. A drag inside the dock only scrolls, or you could never scroll a
  list of entries. If it can't go where it was dropped, it stays picked.

## 6. Stationing and moving units

- **From the reserve:** tap a unit card, then a finished post (`Game.begin_station`), or drag the
  card onto a post (the dock follows the press, §4). Free posts are highlighted and a hint names the
  unit. A refusal shows as a toast.
- **Stationed units:** tapping a unit's figure on its tower selects it (`Game.select_unit`). The
  camera's `press_filter` (`Game._claim_press`) gives such a press to the unit, so the map doesn't
  pan when the finger meant the unit (§7, Picking).
- **Dragging a unit off its post:** the figure on the old post is ghosted and a copy follows the
  pointer, offset above it so a finger doesn't hide it. Every post the unit could go to (or swap
  with a unit on) lights up, the one under the pointer turns green, and a dashed arrow runs from the
  old post, so the player sees the move before committing.
  - **Dropped on a free post:** the unit walks straight over (`move_unit`).
  - **Dropped on another unit:** the two swap posts (`swap_units`, `Army.swap`) if each fits the
    other's post (an archer on a tower and an acolyte in barracks can; a shield bearer in barracks
    and a healing mage on a tower can't), they are on different posts, neither is out on a sortie
    (its figure isn't on the bench then, so it can't be grabbed or dropped on) and a path joins
    them. The partner (`Game._drop_at`) is the unit whose figure is under the pointer; on a post
    with no free slot, the nearest figure there. While a drop would swap, the single arrow becomes
    two curved arrows, one each way (`WorldOverlay._curved_arrow`), so swap and move look different
    before the drop. Arrows are drawn over the buildings with a dark rim so they read on stone.
  - **Dropped on the dock:** it is withdrawn. The dock turns green and a hint says so, because
    "let go over the menu" is otherwise not discoverable. The image under the pointer and that hint
    are `ui/hud/drag_feedback.tscn` (`DragFeedback`, `Hud.drag_feedback`).
  - **Dropped anywhere else:** nothing happens. A slip of the finger must never move an army.

## 7. Panels and dialogs

- **Info panel** (`ui/hud/info_panel.tscn`, `InfoPanel`, `Hud.info_panel`): opens when you tap a
  building, a stationed unit or a map object, with title, lines and action buttons; the game sends
  it the selection's info on a short tick (`Hud.show_info`), and unchanged info keeps its buttons
  so a press isn't cut off. It sits just above the bottom edge (in
  portrait above the sheet) and grows upwards, away from the thumb.
  - A panel stays short: lines and a few buttons. What needs more (research, a unit's
    upgrades, trading) opens a dialog of its own from a button on the panel. Its body
    **scrolls** once it would reach the top bar (a large UI size, a short screen).
  - Towers and barracks also draw their range on the map.
  - Tapping the selected thing again where nothing else is behind it deselects it (Picking, below).
  - Other villages' buildings can be looked at but not ordered.
  - Every building's panel (not huts) shows HP and, when hurt, *Repair* with its cost; gates and
    walls have panels of their own with level and *Upgrade*. A hurt building also shows a thin HP bar
    on the map (docs/siege-design.md §7).
- **Upgrade dialog** (`ui/dialogs/upgrade_dialog.tscn` on the base dialog, opened by
  `Hud.open_upgrade`): one card (`upgrade_card.tscn`) per `MilitaryUnit.upgrade_options()`, so the dialog and the rules can't disagree about what is offered.
  - **Cards, not sentences.** Each card has the name, a square picture (`unit_card_<kind>`), a few
    facts with icons and a buy button with the price, so options compare at a glance; the long
    explanations live in the library, which the card's **?** opens (on the units tab for now; a
    "?" next to other UI elements is meant to follow). The picture buys too: it is the biggest target.
  - **The level-up first** (its button "+1 level" and the price), then the specialisations. A
    level-up shows what it **adds**; a specialisation shows **its own level 1** and its few words
    (`short_desc`), because it starts over and a difference to the old kind would mislead. An
    attacker shows its damage per hit beside its damage per second, so a faster attack (more DPS,
    the same hit) reads as what it is.
  - **Specialisations not reached yet** (`MilitaryUnit.locked_branches`) are shown greyed out under
    a lock with "After level N": the player sees the tree long before the choice.
  - **The title names the unit as it is now** ("Archer 5"); "Downed:" or "Unavailable:" (away in
    co-op) before it greys everything out.
  - **Fast levelling:** after an upgrade the dialog shows the unit as it is now and stays open while
    something more can be bought, so level 4 to 7 is three clicks. It follows the unit (training,
    revival, a co-op client's news of the upgrade) on its own refresh tick (`Config.UI_REFRESH`)
    and its village's resources as they change; a client's buttons wait for that news,
    so a double click can't pay twice.
  - **Landscape:** cards side by side, one fact per line; **portrait:** stacked, the numbers on one
    line beside the picture, split by middle dots (the food on a second line when they don't fit, never split in the
    middle) and the short description under them. No frames: a rule under the title and thin rules
    between the cards keep it compact. A scrollbar appears only when they don't fit (a large UI
    size, a phone's cutout).
  - **Every card the same size** (the biggest one's), so names, pictures and buttons line up.
  - A square **X** beside the title closes it; Esc too, like every popup.
- **Confirmations** (`ConfirmDialog`, `ui/common/confirm_dialog.tscn`, one per HUD as
  `Hud.confirm_dialog`): used where an action can't be undone cheaply (retiring a villager, leaving a
  game, a final research choice). The confirm button is red when dangerous; Cancel (or No) is always
  there and is the only way out besides Esc, so the base dialog's X is hidden: two buttons that do
  the same thing would be one too many. Its frame is the opaque one (`OpaquePanel`): it often opens
  over another dialog, whose words would show through the usual see-through frame. It shows over every other menu, the settings too, since it
  answers something asked there. The caller's action closes it when it went through, so a refusal
  (a toast) leaves the question open. What is behind it stays in reach, so a second question can be
  asked while one is open (*Retire* on another villager): it takes the first one's place, and the
  first counts as cancelled.
- **Buttons that cost something follow the resources while their popup is open:** what can't be paid
  is greyed out and turns on as soon as enough is earned. A dialog that only checked the money when
  it opened would make the player close and reopen it. Each dialog checks itself: its village's
  economy signal and a short tick of its own while open (the confirmation every frame); the info
  panel follows the game's push on its tick.
- **Hero panel** (top-left; `ui/hud/hero_panel.tscn`, opened by the top bar's hero button,
  `ui/hud/hero_button.tscn`, which shows her XP and her health along its bottom): its title names
  the mode with the mode's icon, then level, HP and XP, her equipment (a slot each, which opens the
  armoury there), one icon button per mode (the current one framed; Support only in co-op), a hint
  for the mode (`HeroModeData.hint`), *Level up* and a status line, training progress, and *Go
  to hero*, which also works while she is down (the view goes to where she fell). It shows
  the hero of the village it is bound to (`bind_village`) and refreshes itself (her and the
  armoury's `changed`, a tick while open); the `Hud` places it under the top
  bar and keeps one corner panel open at a time. While she rests, her `changed` comes with each
  whole HP, since rebuilding the words every frame is costly; only the button's health bar follows
  every frame (`Hero.rest_healed`).
- **Villager list** (the people button, V; `ui/hud/people_panel.tscn`, a row each,
  `ui/hud/person_row.tscn`): every villager by role with what they are doing (and their HP when
  hurt), *View* (moves the camera to them) and *Retire* (after a confirmation; frees the hut; the
  last villager can't retire). With ruined huts it offers *Rebuild all huts*. Like the hero panel it
  refreshes itself (the village's people, buildings and economy, a tick while open) and the `Hud`
  places it.
- **Emergency trading** (the food or material button; `ui/hud/trade_dialog.tscn`, `TradeDialog`,
  `Hud.trade_dialog`, a base dialog): buy that good with gold, in the bundles `EMERGENCY_TRADE_BUNDLES`
  sets, dearer than a marketplace (docs/village-design.md §2). Tapping the same counter again
  closes it; its buttons follow the gold.
- **Co-op help** (`ui/hud/send_dialog.tscn`, `SendDialog`, a row per resource `SendRow`; and
  `ui/hud/send_unit_dialog.tscn`, `SendUnitDialog`; `Hud.send_dialog`, `Hud.send_unit_dialog`):
  base dialogs opened from the Village tab's *Send resources...* and the Army tab's *Send...*
  (docs/multiplayer-design.md §7).
- **Toasts** (`ui/hud/toasts.tscn`, `Toasts`, `Hud.toasts`; each a `Toast`, `ui/hud/toast.tscn`;
  `Hud.toast` is the entry point): short coloured messages under the top bar for refusals and
  notices, a few at most, each fading by itself in real time (readable at any game speed). They
  never catch taps, so they can't block play. Their colour says what kind of message it is and
  should be one of `UiTheme`'s state colours (a refusal `BAD`, good news `GOLD`, a plain notice
  `MUTED`, danger in the village `ALARM`, a threat to its buildings `THREAT`, relief `RELIEF`,
  water news `WATER`, something taken `LOSS`; floating text over the map the same, with a few of
  its own such as `CRITICAL`) rather than a colour written at the call. The colour itself is
  passed, not a message kind, because a co-op host sends it to the client as is
  (`Replicator.toast`).
- **Picking** (`World.pick_all`, `Game._tap_select`, `Config.PICK_*`): what is under a tap, front to
  back (the y-sorted drawing order), is every stationed unit's figure (just before its post) and
  every building and found map object whose picture has an opaque pixel there
  (`Building.covers`) or whose footprint the tap is on. No bounding boxes: a tap on the visible
  part of a gate behind a church picks the gate, as the player expects.
  - **Tapping through:** a tap selects the front-most; a tap on the selection selects the one behind
    it, and after the last one nothing. So everything is reachable, also what is hidden behind a
    tall building. While the same things are under the taps, they keep the order of the first tap
    (`Game._stack`), though what was in front turns see-through meanwhile. With several there, the
    panel's last line says so ("2 of 3 here").
  - **See-through:** a building or map object drawn in front of the selection that hides enough of
    its picture is drawn see-through (`World.show_through`, `Building.see_through`) and comes last
    in the picking order, so what shows through it can be tapped directly. The thresholds are in
    `Config.PICK_*`.
  - Stationing a unit and dropping one onto a post take the front-most post there
    (`World.pick_post`), not whatever is in front of it.

### 7.1 Panels for the new features

- **Hero panel** (built): a row with her four slots (weapon, armour, accessory, movement), each
  showing the icon of what she wears; hidden where there is no equipment (`Game.items_enabled`).
  A tap opens the **armoury dialog** (`Hud.open_armoury`; `ui/hud/armoury_dialog.tscn`,
  `ArmouryDialog`, `Hud.armoury_dialog`, a base dialog with a row scene per item or relic,
  `ui/hud/armoury_row.tscn`, `ArmouryRow`, named by section, `Worn_`, `Item_` or `Relic_` and the id,
  since the worn item and a copy of it in the armoury show together; it follows her and the armoury itself) on that slot, with a tab per slot:
  what she wears (*Take off*, unless it is the default) and the armoury's items for the slot,
  copies as one row (*Put on*); a last tab, *Relics*, lists the relics the village has (village-wide,
  map-wide; a duplicate with its count). An item in the armoury and a relic also have *Sell...*,
  which opens the market dialog on it (greyed out, saying why, without a working market or a
  trader). Its status line says how full the
  armoury is (items and relics together) and, when she
  can't change now, why (`Hero.swap_error`); the buttons are greyed out meanwhile. A swap is a
  command (docs/items-design.md §3). The debug page has *Give item...*.
- **Town hall panel** (built: `TownHall.info`): its level and upgrade, the last stand's seconds
  left, its tower post and its bench (unit, *Upgrade*, *Withdraw*), and research: the one under
  way as a plain line (its icon and name), and *Research...* (also at hall level 1) opening the
  **research dialog** (`ResearchDialog`, `Hud.open_research`): a tab per advancement category,
  the category's tree (icons only) and the selected advancement's details with *Research* or,
  under its progress bar, *Cancel*; exclusive choices ask before they are taken, saying what
  they lock for good. Its layout, node looks, keys and where it opens:
  docs/advancements-design.md §8.3.
- **Marketplace panel and market dialog** (built: `Market._work_info`, `MarketDialog` in
  `ui/dialogs/market_dialog.tscn` with its shelves `MarketShelf`, tiles `MarketTile` and details
  `MarketDetails`, `Hud.open_market`): the panel shows the trader, the guild's next caravan, what is on sale and
  the next level, with *Open the market...* and the upgrade. The **market dialog** (also the K
  key and the armoury's *Sell...*) is where all trading is: the market's state in one line, then
  round tiles on shelves (what the guild sells, what we sell, the other players' items in co-op;
  of our items and relics only the few with the most copies, the rest behind a "..." tile that
  opens the armoury),
  each with at most two badges (amount or time left; the price, red to pay, green to get), and
  the selected tile's details with every button there is for it; selling an item in co-op sets
  the asking price there (steps of `Config.MARKET_PRICE_STEPS`, a button back to the guild's price, a
  line saying what happens at that price). Its reasoning: docs/market-design.md §11.
- **Tower panel:** with the manual-targeting advancement, a targeting switch per tower (nearest
  the village centre, weakest, strongest, fastest, support first): its current rule and a button
  to the next (`Tower.add_targeting_info`).

## 8. Warnings

- The warnings (`ui/hud/warnings.tscn`, `Warnings`, `Hud.warnings`; it checks itself a few times a
  second) are red text, centred under the top bar, stacked when several show. They never catch taps.
- **No builder:** something waits in the build queue, there is no builder, and the hero is alive but
  not in Build mode. A silent queue that never moves is the most confusing state in the game, so
  after a delay (`NO_BUILDER_DELAY`) the warning says what to do.
- **Food shortage:** a countdown over the last seconds before a villager starves while the food is
  at 0 (`STARVATION_WARNING`; docs/village-design.md §2a), so a starvation is never a surprise. It
  sits right under the no-builder warning when that shows. `Warnings.food_warning_text()` picks a tip for
  what is missing (no farm, a farm but no farmer, unassigned workers); when every farm is worked, the
  warning stands alone, since there is nothing to advise.
- **Last stand** (`Warnings.stand_warning_text`): shown for the whole of a town hall's last stand, a
  countdown above the other warnings, saying when the repair can't be paid (docs/village-design.md
  §3b).
- They count **game seconds** (4x runs them 4x as fast) and paused time doesn't count, so they match
  what the simulation is doing.

## 9. Settings and the library

- **Settings** (gear; `ui/hud/settings/settings_menu.tscn`): pauses the game (single player, or
  the co-op host) and greys the game out behind the dialog, so it reads as a different mode. It
  keeps its own centred box with the gear and no close button, the pause menu's own look; what it
  opens (Save, Debug and the Debug lists) are base dialogs in its place, so Esc steps back one at a
  time.
  - **Continue** goes back to the speed it had before (Esc does the same).
  - **Save... / Load...** (docs/save-design.md §4.2): Save only between waves (else greyed out, the
    label says why), a name in use asks first; Load asks before leaving the game. Neither in the
    tutorial; a co-op client has neither, the host only Save; a game from the map editor's Play only
    Save.
  - **Log level** (F3 does the same), **UI size** (a factor on the automatic size, saved on the
    device, applied at once), **Language** (built but hidden: there is no other language yet; at
    first the device's own if supported, else English; saved on the device and set as the engine's
    locale, so translations only need adding), the map's type and seed (so the map can be played
    again).
  - **Back to editor:** only in a game the map editor's Play started; it returns to the editor with
    its map, unsaved changes and undo.
  - **Back to title:** red, asks first; "Leave game" in a networked game.
  - **Co-op client:** the dialog doesn't pause, and a note says so. **Co-op host:** pausing greys
    everything below the top bar for all players (`ui/hud/pause_veil.tscn`; clients also see
    "Paused by the host" over everything).
  - **Debug:** only in a debug build, never a release export; cheats are commands
    (`Commands._debug`), so they also work for a co-op client. On the web it also downloads the
    game log (see *Game log file*).
- **Library** (`ui/library/library.tscn`; also on the title screen): tabs of reference pages (see
  `Library.TAB_NAMES`), each entry with its picture, a short text and its real numbers. Every entry
  is built from Config when its tab opens, so the numbers never go out of date, and it shows
  everything, including what hasn't been found yet. Design: docs/tutorial-design.md §4. The screen
  is a scene (its own dim and the grey for a paused game, not a base dialog: it keeps its *Close*
  and closes itself on Esc); its rows are scenes too (`LibraryTab`, `LibraryEntry`,
  `LibraryHeading`), and the pages' contents stay code in `Library` (`entries`, `tab_note`), since
  they are built from Config.
  - In single player it pauses and greys the game; closing returns to the earlier speed (paused
    before: stays paused). Not after game over; in co-op nobody pauses. Space does nothing while
    it is open.
- **Statistics** (`ui/stats/stats_screen.tscn`; design: docs/statistics-design.md): filled from
  `Game.stats`. Like the library, a scene with its own dim and grey, not a base dialog (it keeps
  its *Close* and closes itself on Esc or T). Its rows and cards are scenes (`StatsSectionButton`,
  `StatsRowName`, `StatsValue`, `StatsVillageLabel`, `StatsLegendEntry`, `AwardCard`), so are the Timeline
  (`StatsTimeline`) and the metric picker (`MetricPicker`, icons `MetricButton`); what the
  Summary and the Awards say stays code in `StatsScreen` (`summary_sections`, `awards`), and the
  graph (`StatsGraph`) still draws itself, with the colours, font sizes and spacing of the theme's
  `StatsGraph` variation. The Timeline's metrics and the number and time formats are in
  `StatsFormat`, so the screen's pieces don't depend on the screen.
  - Greyed out before `Config.STATS_FROM_WAVE` (the tooltip says so, a tap only toasts).
  - The game-over screen (`ui/hud/end_screen.tscn`, also the co-op "session ended" screen) stacks the retry / continue actions and *Statistics* under each other (a
    won scenario's offers *Next scenario*, or after the campaign's last one *Show campaign map*;
    docs/scenario-system-design.md).
  - Pauses like the library and the settings, with the same exceptions.
- **The three top-right buttons behave alike:** settings, library and statistics each pause a
  single-player game, grey it out behind them, and go back to the speed before when closed. One
  rule is easier to learn than three. Each screen pauses itself (`GamePause`, `ui/common/`)
  rather than the HUD doing it for them: the screen knows when it opens and closes, whoever
  opened it.

## 10. Speed and pause

- `Game.SPEEDS` is the cycle the one speed button steps through, ending in pause. Every change is a
  `set_speed` command, so a co-op host's speed goes through the same path as everything else.
- **Applying:** `Game.apply_speed` sets `Engine.time_scale` for a running speed. Speed 0 pauses the
  scene tree (`get_tree().paused`) and leaves `time_scale` as it was, so un-pausing returns to the
  speed before.
- **Space** pauses and remembers the speed; pressed again it goes back to it, or to 1x if the game
  was paused with the button. The memory is the game's (`Game.toggle_pause`, `resume_index`), not
  the HUD's: it belongs with the speed it remembers. Number keys set the speeds directly. Both are ignored while the
  settings, library, statistics or game-over screen are open.
- **Co-op:** only the host sets the speed or pauses (`Game.is_host_player()`). A client's speed
  button shows the host's speed and is disabled.
- **Real time:** code that must run in real time (UI animations: toasts, the dock's and the
  editor sheet's glides, the guided cards' pointer, a cutscene's camera, lines and fades, the
  campaign map over the slower title backdrop; `train_pause`, the title backdrop, the event log's
  lifetime) divides by `time_scale` or ignores it (`Tween.set_ignore_time_scale(true)`); see
  CLAUDE.md.

## 11. Camera, layout and full screen

- **Camera** (`scripts/core/camera_controller.gd`):
  - **Pan:** drag with the left button or one finger past `Config.DRAG_THRESHOLD`; keys and trackpad
    gestures pan too, independent of game speed and zoom. **Zoom:** wheel (towards the pointer),
    pinch, trackpad magnify, and +/- keys (towards the middle of the screen), within
    `Config.CAMERA_MIN_ZOOM` .. `CAMERA_MAX_ZOOM`. Every step, speed and the game's opening zoom
    are the `Config.CAMERA_*` values, so the keys, the wheel and the gestures are tuned in one place.
  - **Pan keys** (WASD and the arrows) pan only while held after a press that reached the camera
    unhandled (`PanKeys`, which the tactical map uses too): a key the UI takes first (typed into a
    text field, a dialog's own arrows, Godot's focus navigation) never moves the view, not even
    while it stays held. The camera reads them in `_unhandled_input`, after every
    `_unhandled_key_input`, so it needs no list of the dialogs that use keys. A dialog with arrows
    of its own keeps them while another popup (a question, F1) covers it too
    (`Dialog.swallow_arrows`). A press with Ctrl (Cmd on a Mac) held is a shortcut (the map
    editor's Ctrl+S) and doesn't pan; one with Shift does.
  - **Over the dock** (open or folded) the wheel and trackpad gestures belong to the dock: they
    scroll its list, and at either end nothing happens. They never zoom or pan the map there
    (`CameraController.wheel_filter`, set by `Game` to `Hud.is_over_dock`), or scrolling a list
    would swing the map.
  - **Tap:** a short press without a drag emits `tapped`. Right-click emits `cancelled`.
  - **Firefox rule:** panning goes by the change of the pointer's position since the last event
    (`_last_pos`), never by the event's `relative`. Firefox reports `movementX/Y` wrongly for
    touch-made mouse events, which used to fling the map away. After a pinch, the next motion only
    re-anchors the pointer (`_repoint`), because it may be another finger.
  - **Lost releases:** losing the window's or the app's focus, an app pause (Android) and a touch
    the OS cancels (a system swipe, a browser's pointer cancel) may swallow a release. The camera
    then forgets every press, drag and finger (`_release_pointers`, as `set_active` does), and a
    cancelled release is no tap; otherwise a stale finger would turn the next one into a pinch, or
    a stale press would pan the map on mere hover. build_bot checks it.
- **Esc** (`Hud.escape`): the `PopupStack` autoload keeps a stack of the open popups (dialogs on
  the base dialog join by themselves, other panels call `PopupStack.register`); Esc closes the
  newest one the way its Close / Cancel does (a confirmation is cancelled, never accepted). The
  library and the statistics close themselves. With no popup open, Esc pauses and opens the
  settings; Esc again closes them and the game goes on at its speed before. On the game-over screen
  Esc does nothing.
- **Hotkeys.** Every key is an InputMap action in `project.godot`, defined by keycode (W is the
  letter W on any layout, and synthetic key events with only `keycode` set match). Code asks
  `is_action_pressed`, never a `KEY_*`; what a key does in context stays in code (R withdraws the
  selected unit, else the hero rests). The game's keys are one node, `GameKeys`
  (`ui/hud/game_keys.gd`, `Hud.game_keys`, a node of the HUD's scene), not the `Hud` itself: they
  are input handling, not a panel, and one place shows what every key does and when it does
  nothing. It acts on the game through commands like the buttons it mirrors, and opens and closes
  panels through the `Hud`'s entry points, which know what may be open together. Keys that belong
  to one dialog or screen (its arrows and Enter, Esc in the library) are that component's own; the
  HUD's components come later in the tree, so they see a key first. Esc is Godot's `ui_cancel` and the dialogs' arrows are
  `ui_left` / `ui_right` / `ui_up` / `ui_down` (same meaning, and they keep Godot's focus
  navigation as it was); Space and Enter are our own actions (`toggle_pause`, `confirm`,
  `cutscene_next`), because `ui_accept` holds both and Space is pause. An action without modifiers
  matches with Shift held too, so the Shift action is asked first. F1 (`ui/common/keys_dialog.tscn`,
  `KeysDialog`, `Hud.keys_dialog`, a base dialog that scrolls when the screen is too small) is built from the InputMap
  (`Hotkeys.GAME_HELP`, `Hotkeys.EDITOR_HELP`: a description per row, the key text read from the
  actions), so it follows the bindings; a new key is an action plus a row there. No rebinding page
  yet. The design rules behind the keys:
  - Hero modes have one key each, mirroring her panel's buttons (their tooltips name the key);
    Support has none, being co-op only.
  - Keys that act on a selection (upgrade, repair, withdraw) mirror the panel buttons and toast why
    they refuse. The why is the command's refusal, not a check of the key's own: the key only
    picks what the selection is (U: a unit's upgrade dialog, or the `upgrade_tower` command for a
    building whose `Building.is_upgradable` says it levels up), so the key, the market dialog
    (which toasts the same refusal) and a co-op client (answered by the host) can't give
    different reasons.
  - Shift turns a key into its bulk or "at once" form: Shift+Q repairs every damaged building and
    destroyed hut (`GameKeys.repair_all`, one `repair_all` command: the host orders them by the
    build queue's bucket, then nearest the village centre, so short material goes to the most
    urgent; one it can't afford is skipped for a cheaper one further down), Shift+X
    levels the hero up when she has the XP (her panel's *Level up*).
  - Keys that find things (Tab through posted units, N for a workplace without its worker, H for the
    hero, Z for the village) move the view as well as selecting, because finding is the point. Tab
    order is clockwise round the village from the north so it is predictable. What they find is
    the game's answer, not the keys' (`Army.posted`, `Village.idle_workplaces`,
    `MilitaryUnit.seen_position`).
  - **H** held down follows the hero every frame (`GameKeys.follow_hero`).
  - F2 saves a screenshot (`Screenshot`, `Config.SCREENSHOT_*`; the web build downloads it), F3 steps
    the log level, a key calls the next wave like *Call now*.
  - Keys that open a dialog mirror the panel button that opens it and close it again.
  - The game keys do nothing while the settings or game-over screen are open (`GameKeys._game_key`).
- **Layout autoload** (`scripts/core/screen_layout.gd`, "Layout"):
  - **Orientation:** the window is portrait while it is taller than wide. The logical canvas then
    becomes portrait-shaped (`content_scale_size`, stretch `canvas_items`, aspect `expand`), so the
    UI keeps the same physical size in both orientations.
  - **UI scale** (`Layout.ui_scale`, `Config.UI_SCALE_*`): phones and tablets stretch the base canvas
    over the screen so the UI fills it at finger size. A desktop sizes it by its screen instead (a
    fixed number of canvas rows per screen height, bounded below, times the player's UI size, never
    more than the plain stretch), so Full HD isn't drawn at a blown-up 1.5x. Headless runs (the
    bots) keep the plain base canvas.
  - **The map ignores the UI size:** `Layout.world_scale` multiplies the map cameras' zoom and
    limits (`CameraController.set_view_zoom`, `zoom_limits`), and a change of the UI size rescales
    the zoom (`Layout.ui_rescaled`), so the map looks and zooms as at the plain stretch. Code that
    sets `camera.zoom` directly sets the real zoom (bots, `ui_shots`).
  - **Rotation:** Android follows the rotation sensor; browsers and desktop windows just resize.
  - **Touch flag:** `Layout.touch` is true after a finger press and false after a real mouse click.
    It decides the touch way of placing (§5); a device with both works either way.
- **Full screen:** turned to landscape, a phone or tablet goes full screen: the Android app at once,
  a mobile browser on the next tap (browsers only allow it in answer to a gesture); iOS Safari has
  no full screen for pages. It happens once per turn to landscape, so leaving full screen sticks
  until the next turn. F11 toggles it in the game (also while the library or statistics are open),
  not on the title screen.
- **Camera cutouts and notches:** on a phone the parts of the screen a front camera or notch takes
  away (the safe area) stay free of controls. `Layout.insets` holds them in canvas units; they are
  read again on every resize and periodically (`SAFE_AREA_POLL`), since Android may report the new
  ones a moment after a turn, and a change emits `Layout.safe_area_changed`.
  - `Layout.inset(c)` keeps a full-rect control inside the safe area: the HUD's root (so the top
    bar, dock, panels, dialogs, log and tutorial card) and the map editor's root.
  - `Layout.bleed(c)` spreads a background inside such a control over the whole screen again: the
    greys, dims and veils, and the tutorial's highlight layer (it draws at screen positions). A dim
    that stopped at the cutout would look broken.
  - Registering is all a screen does: Layout keeps the controls by instance id and drops the
    freed ones itself (many registered screens are short-lived), so nothing unregisters.
  - The map itself always fills the screen, cutout included.
  - HUD code mixing screen positions with its own uses `Hud.to_ui` and `Hud.ui_size`;
    `Hud.map_rect` is the safe area's map part.
  - The title screen and the lobby are centred with margins and need nothing. In the browser the
    page has no `viewport-fit=cover`, so the browser keeps it out of a cutout itself.

## 12. The tactical map (`ui/tactical_map/tactical_map.tscn`, class `TacticalMap`)

An overview of the whole map from above, to read the situation at a glance: where the land is
watched, where the enemies are, which posts are manned and what is hurt. It is only an overview:
nothing is placed, stationed or upgraded on it, so it can never be a second, worse way to play.
Its chrome (the background, the toggles and Close) is the scene; the map itself is drawn in code
(`TacticalMap._draw`), because it follows the view and the game every frame.

- **Opening:** the map key or the map icon in the top bar; the same, Esc, the close button or a click
  on the map closes it. It is a popup (`PopupStack`), so Esc closes it before anything
  opened under it. Opening it ends placing a building or stationing a unit (`Game.cancel_mode`).
  Not in the title backdrop.
- **Live:** the game keeps running under it at its speed (nobody pauses; paused stays paused),
  because it is for watching a wave.
- **Where:** it covers the screen below the top bar, which stays visible and usable (speed, call
  wave). The dock, info panel and hero / villager panels are under it. Toasts, warnings, the log,
  the game-over screen, the settings, the library and the statistics are above it. Opening any other
  HUD popup closes the map, so two big overlays never fight.
- **Drawn as the game is:** the same isometric diamond, turned the same way, so up on the map is up
  on the screen. It opens on the land the village has explored (never smaller than the whole map
  fitted to its area); wheel, pinch and +/- zoom it, a drag or WASD / arrows pan it. A drag never
  counts as a click.
- **A click or tap** on a spot centres the game's view there (`CameraController.focus`) and closes
  the map. A building on that tile (a post rather than the unit on it) or a found map object is
  selected too, its panel open (`TacticalMap.building_on`). Shift+click, or a long press with a
  finger (`TACTICAL_MAP_LONG_PRESS`), centres the view and keeps the map open, selecting nothing:
  that is how to look around without leaving. There is no outline of the view on the map.
- **Layers**, bottom to top, all from the local player's village (co-op: its own fog):
  1. *Ground* per tile, drawn when the map opens; a felled tree changes its tile at once.
  2. *Fog:* the game's three states (unexplored black, explored dimmed, watched clear), so the map
     never shows what the village doesn't know.
  3. *Buildings* on explored land, coloured by kind (another village's in its village colour),
     devastated ones dark red, sites lighter. Every post shows one dot per slot: filled while its
     unit sits there, an empty ring while the slot is free or its unit is away, so manned and empty
     posts are readable at a glance.
  4. *Map objects* found by the village. With a Cartographer's chart (docs/items-design.md §7),
     a *rumour* over the fog: a "?" over every place not found yet, never what it is. It is the
     one thing the map shows past the fog, and only because a relic says so.
  5. *Range rings* (toggle): every manned tower's range and every barracks' activation range with a
     unit on its benches.
  6. *Our people* (toggle): units in the field, summons, villagers outside the walls and the hero,
     in distinct colours; co-op allies' in their own (violet, lavender); downed, the hero's mark
     where she fell is grey.
  7. *Enemies* (toggle): only on watched land (`WarningLights.spots` as pulsing marks), because the
     fog rule holds here too.
  8. *HP bars* (toggle): over hurt units and heroes in the field, over a hurt unit's slot, and over
     every damaged building.
- **Toggles:** four icon buttons along the top edge (range rings, HP bars, our people, enemies),
  framed when on. All are on at first; their state is remembered on the device
  (`Settings.map_layers`).
- **Keys while it is open:** the game's hotkeys keep working where they don't need the view (speed,
  Space, hero modes, withdraw, call wave, F1 to F3, F11, Esc). +/- and WASD act on the map, not the
  game's camera (`CameraController.set_active`). A pan key already held when the map opens or closes
  pans neither view until it is pressed again. The keys that move the view or open something
  close the map first (`Hotkeys.MAP_CLOSING` plus H, T).
- **Numbers:** `Config.TACTICAL_MAP_*` (colours, sizes, refresh times, zoom limits).

## 13. Event log and floating texts

- **Event log** (`scripts/systems/event_log.gd` for the data; the view is `ui/hud/log_view.tscn`,
  `LogView`, `Hud.log_view`, its lines of the theme's `LogLabel` and its variations,
  placed by the `Hud`):
  - **Levels:** Important (deaths, destroyed huts, with the cause), Info (waves, returns, finished
    buildings, training, finds, unlocks) and Debug (every action and event). The game starts at
    Info.
  - **Retention:** every message is kept whatever level is shown, so changing the level re-filters
    old ones too. Each level keeps its newest few and a message is dropped after a while in real
    time (`EventLog` constants), so the log stays short and current.
  - **View:** plain, slightly see-through text without a box, coloured by level, bottom left in
    landscape and across the bottom in portrait. It sits above the info panel when one is open,
    stays clear of the hero panel, and never catches taps. The lines are filled in only when the log
    changes; each frame only tints them for the fade at the end of their life.
- **Game log file** (`scripts/systems/game_log.gd`, `Config.GAME_LOG_*`): for debugging, every message
  at every level goes into one file per game in `user://game_logs` (not on the web, in the tutorial,
  the title backdrop or on a co-op client). Each line has fixed fields (in-game time, level, wave)
  so the files can be cut and searched by offset; co-op adds the village, and the host notes other
  players' refused commands (`multiplayer-design.md` §8.3), to the file only. A game loaded from a save
  appends to its own file and writes a "Game resumed" line and a snapshot per village, to the file
  only. The header and line format are in `GameLog`. The file stays open for the whole game, since
  opening it for every line is slow in a busy wave, and every line is flushed at once: Godot writes
  out an open file's buffer only on a normal exit, and after a crash the last lines matter most.
  On the web there is no file; a debug build keeps the lines in memory instead, up to a limit past
  which the oldest go (`Config.GAME_LOG_WEB_LINES`), and the Debug page has *Download game log*,
  which hands the browser the header and the kept lines of the running game (since the load, for a
  loaded game).
- **Floating texts** (`World.float_text`, `Unit.float_text`): a short text rises from a spot and
  fades ("+2 gold +8 food" as icons, "Level 4!", "Hero down!"), to show where a thing happened
  without a log line. The co-op host replicates them to clients.

