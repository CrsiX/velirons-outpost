# Veliron's Outpost: saving and loading games (design)

Status: **built** (decisions in §12). Tested by tests/save_bot.gd and
tests/net_bot.gd (`--resume`). Scope: save, load and continue a game, an
autosave after every wave, all stored locally; single player first, and a
co-op host can save and later resume a co-op game from a lobby. Numbers live in
`Config.SAVE_*`.

## 1. Summary

- **Save** (settings dialog) writes the running game to a save file on this
  device. **Load** (settings dialog, Singleplayer menu) opens a list of saves.
  **Continue** (Singleplayer menu) loads the newest single-player save at once.
- **Autosave:** after every finished wave the game saves itself, one autosave
  file per game, overwritten each wave.
- **When:** only **between waves** (§3). During a wave *Save* is greyed out
  with the reason. A game left mid-wave (Back to title, the app closed or
  backgrounded, a crash) goes on from the end of the wave before. Nothing of a
  running wave is ever stored (why: §12, decision 1).
- **Co-op:** only the host saves. The host resumes a co-op save in a new lobby
  with **exactly as many players as the save has villages**; who plays which
  village is picked in the lobby and may differ from last time. Clients never
  need the file.
- **View:** the camera isn't saved; every player's view starts on their own
  village.
- **Where:** `user://saves/`, which is the game's own data folder on desktop,
  the browser's storage on the web (the game asks for persistent storage at
  start-up, `Settings._keep_web_storage`, so the browser doesn't evict saves
  when space runs low) and the app's storage on Android. Nothing leaves the
  device; no import / export (§11).

## 2. Goals and non-goals

Goals:
- A game can be stopped and continued later, also after closing the app and
  after a crash (the last autosave).
- A loaded game plays on as if it had never stopped: every durable state kept.
- Small, quick files and no noticeable hitch on the autosave.
- Testable headless: saving a loaded game gives the same save again.

Non-goals:
- **Saving in the middle of a wave** (§12, decision 1), also no extra save on
  quitting.
- Exact replay: gameplay randomness isn't seeded, so the future after a load is
  not the one the save would have had. Every *state* is kept; the dice are
  rolled anew.
- Saving the tutorial, the title backdrop or the map editor's Play test (the
  editor has its own files).
- Saves that survive any change of the game: another format version is
  refused (§8.3), not migrated. A migration layer would cost more than losing
  old saves between releases of a game this young.
- Cloud saves, sync between devices, import / export of saves.

## 3. Between waves

A game is **between waves** when the waves' countdown is running (before wave 1
too) and the game isn't over. Then, from the waves' point of view, nothing is
moving on the map. Anything counted as alive by the wave (rats, thieves, bats,
raised enemies, slime halves) keeps the wave from ending, so none of those can
be in a save. This is the whole point: no enemy AI state ever needs to be
stored. What may still be there, and is saved:

- monster-camp and lair guards (their lost HP doesn't heal, so it is kept);
- wrathwoods (docs/enemies-design.md §10.10: never part of a wave);
- corpses (with their age);
- every unit of the players wherever it is and whatever it does: villagers,
  marching or travelling units, units out of barracks against camp guards,
  earth elementals, caravans, the hero (also downed, also carrying loot);
- a poison dose still running on the hero, a villager or an elemental after its
  poisoner died (docs/enemies-design.md §4): it outlasts the wave, so it is
  kept (a soldier's ends when it takes its post again). One on a camp guard or
  a wrathwood isn't.

Debug-spawned enemies aren't saved.

## 4. The player's view

### 4.1 Title screen

- The Singleplayer page gets **Continue** as its first button when a loadable
  single-player save exists. It loads the newest, autosave or manual (never a
  co-op save), and says under its label what it is. It is then the page's
  primary button (Enter); without a save, *Play* is. A load that fails (from
  Continue or the save list) says why on that line, in red (`ReasonLabel`),
  until the page is filled in again (`update_sp_buttons`: by Difficulty, Map
  or Village, or the save list closing). Which save Continue loads is looked
  up only when the title opens, when the save list closes (whether a save was
  chosen or not), and after a load failed, since the save may have gone
  outside the game (another browser tab, a file deleted by hand): only then
  can the saves have changed, and reading every save's header (IndexedDB on
  the web) on each Difficulty or Map press would be wasted. After a failed
  load the page is filled in again first, so Continue and Enter never load a
  save it doesn't name; the red line then shows the reason, with the next
  save's summary under it, or, with no save left, Continue is hidden and Enter
  starts a new game.
- The Singleplayer page also gets **Load...** (the save list, §4.3).
- The main page has no Continue: continuing is a single-player thing.

### 4.2 In a game

- The settings dialog gets **Save...** and **Load...**:
  - *Save...* asks for a name (prefilled with map and wave, length limited by
    `SAVE_NAME_MAX`). A name in use asks first before overwriting. During a
    wave the button says why it is off.
  - *Load...* opens the save list; loading asks first, since progress since
    the last save is lost.
  - Co-op: only the host sees *Save...*; nobody sees *Load...* (a co-op save is
    resumed from the lobby, §6).
  - Neither in the tutorial. A game started from the map editor's Play has
    *Save...* only, and isn't autosaved.
- **Autosave** shows a small toast; a failed write shows the reason and the game
  goes on (a full disk mustn't end a game).
- **Back to title**, closing the app or sending it to the background save
  nothing: the end-of-wave autosave is what *Continue* goes on from.
- **Loaded:** the view starts on the player's village at default zoom and 1×;
  the log starts with a "Game loaded" line.
- **Defeat screen** (single player): **Load last save** loads the newest save
  of this game (its autosave or a later manual one).

### 4.3 The save list

A dialog (`SaveList`, `ui/title/save_list.tscn`, the base dialog over a dim): the saves, newest first, each row
with name, kind, wave, map, difficulty, villages, play time and date. The
selected one shows the map preview with the villages marked, **only as far as
it was explored** (`SaveGame.seen`): the rest is black and no hidden object or
spawn is marked, so a save never gives the map away. Single player uses the
village's fog; co-op uses every village's fog together, so the players can
tell the villages apart (it shows each player what the others explored; fine
for co-op). Saves that can't be loaded (another version, broken file) are
listed greyed out with the reason, so they can still be deleted. The
single-player list shows single-player saves; the lobby's shows co-op saves.
Delete, and loading over a running game, ask first with the shared `ConfirmDialog`.

## 5. Autosave

- Runs once after each wave is finished, on the *next* frame: the signal fires
  inside the last enemy's death or gate handler and a defeat may follow in the
  same call, so the game is checked again for "not over, still between waves".
- **One autosave file per game**, overwritten every wave. Every game gets a
  random id when it starts (`Game.game_id`), kept through loads, so a loaded
  game keeps writing its own autosave, and a game loaded from a manual save
  writes the autosave of the game it came from.
- Only the newest `SAVE_KEEP_AUTOSAVES` games' autosaves are kept, so
  abandoned games don't pile up. Manual saves are never deleted by the game.
- Not in the tutorial, the title backdrop, a game from the editor's Play, or
  on a co-op client.

## 6. Co-op: saving and resuming

### 6.1 Saving

The host saves like a single player. The file holds every village, whoever
plays it, also villages whose player is offline or that have fallen. Clients
only get a toast.

### 6.2 Resuming in the lobby

1. The host hosts a game as usual.
2. Next to **Map** the host has **Saved game...**, which lists the co-op
   saves. The pick shows on the Map button, which now reads *New game*.
   Difficulty and seed are fixed by the save, so those controls are off.
3. **Exactly as many players as the save has villages.** The lobby takes at
   most that many and *Start* needs exactly that many, all ready. Who the
   players are isn't checked, only their number (a friend can stand in).
   Picking a save with fewer villages than players present is refused, as
   with a map file.
4. **Village assignment:** each player row gets a *Village* button showing the
   saved village's name in its saved colour (the host cycles it; others only
   see it), like the slots of a map file: one player per village, taking
   someone's swaps the two. At the pick, a player whose name equals a saved
   village's gets that one, the others the free ones in join order. The host
   can play any of them.
5. Everyone sees the save's preview (every village's fog together, sent with
   the save's header; each village with its name, colour and assigned player).
6. *Start*: the host builds the game from the save (§8.4), then sends every
   client the setup and the **saved map** exactly as for a new game, so the
   client path needs no resume-specific code beyond the setup.

### 6.3 Who a village is

A resumed village **takes the name of the player who now plays it** and
**keeps its saved colour** (§12, decision 3). Names are unique in the lobby,
so village names stay unique; the colour a player picked in the lobby is not
used (the *Village* button shows the one the village will have).

Each village whose name changes is logged for everyone at the start. From
then on logs, labels and the statistics (also rows and samples from before
the save) use the new name. Rejoining works as before, by the player's (and so
the village's) name. The host logs the renames while building the game, before
anyone is connected, so each client logs them itself from the save's header.

## 7. What is saved

Everything durable; what an AI is doing *right now* (path, target, cooldowns,
timers, claims) is not saved and starts afresh from the saved position and
loads. The authoritative list is `SaveGame.capture` and its `_restore_*`
(§8.4); this section only states the rule and the exceptions worth knowing.

Saved, by part: the game (id, difficulty, map type and seed, clock, entity ids
and label counters, unlocks); the map as it is now (felled trees, cleared
decor) and its objects' state; each village's fog; the waves' counter and
countdown; wrathwoods and the per-village "forest remembers" state; corpses;
every village (resources, relics, fallen), its buildings with progress,
upgrades, repairs, tear-downs, HP and devastation, and the build queue in
order; villagers; military units; earth elementals of summoners on duty; the
hero; caravans; all of the statistics.

The saved difficulty is the game's while it plays, not the player's choice: the
difficulty is still one global setting (`Settings.difficulty`, read by most of
the simulation), so `Game` sets it when a loaded game starts and puts the
player's own back when that game ends, as the tutorial and a scenario do. Each
game also notes its difficulty as it starts (`Game.difficulty`), which units
read for their training. Leaving a Hard save for the title doesn't make the next
new game Hard, and restarting a loaded game starts a new one on the player's own
difficulty (as its map falls back to the title's choice). A co-op resume works the same way: the save's difficulty
becomes the lobby's (`Net.difficulty`), and every player's `Game` plays on that
(docs/multiplayer-design.md §3.2). A saved value out of range is clamped, not
trusted.

Starts afresh: speed, selection, input mode, camera, surveillance (recomputed
every few ticks), derived layers (pathing, warning lights), tree claims, the
waves' RNG, the event log's lines, builders' claims, the replicator, and
Settings outside the game (custom map, editor session).

Rules behind the table:
- **Entities keep their ids** (`nid`), so references between them are ids, not
  objects, and the co-op replication stays consistent.
- **A villager out in the field asks once what to do** from where it stands
  (`Civilian.resume_work`, `CivilianJob.resume`), rather than every job being
  serialised. The choice mirrors what the job would do next: loaded people go
  home with their load, others go on with their task, and with nothing to do
  they go home. A miner inside his mine stays there. A villager who was
  recovering (`Civilian.recovering`, saved) walks home instead and stays until
  full, as before the save.
- **Units on a barracks sortie are back on their bench**; the barracks turn
  them out again if enemies are still in range. Elementals of a summoner out on
  a sortie crumble, as when it goes back to its bench.
- **The hero's Build / Explore / Gather job** asks what to do like a
  villager's (loot is carried home); her other modes and a camp to clear
  decide from where she stands.
- **Nothing of a running wave and no debug enemies.**
- The town hall is a village piece (its level and HP like any building's; its bench, `HallBench`,
  isn't saved on its own: the hall's state holds its id, which its unit names as its post) and each village saves
  its last stand (seconds left, whether it is a second chance, a fallen hall, no more stands,
  emptied since it fell), and the raids' random generator goes on from where it was; format 6.
- Advancements (format 7): each village saves what it researched, the research under way with
  its progress and what it was paid with (every resource; format 10), and the exclusive halves it locked; each tower its
  manual-targeting setting. The deed counters are the statistics', which the save holds already.
- The hero's slots (`equipped`) and each village's armoury are saved, and her items' timers
  (`"eqt"`: the net's cooldown) are the exception to "no
  cooldowns": they belong to the item, not to what she is doing, and a camp fight between waves
  uses them. A camp or lair guard's carried item is saved with the guard, the market's
  equipment offer with the market; dropped items are sacks on the map (format 9).
  Relics (docs/items-design.md §7) are the village's `"relics"` list, duplicates kept, and the
  market's relic offer and its trader's stationed time (`"ro"`, `"st"`, read with defaults), so
  they needed no format bump; nor did selling items (docs/market-design.md §8.1): the market's
  items on sale (`"sl"`), each armoury's slots reserved for items on the road (`"armr"`) and the
  item a trade caravan carries (`"it"`, `"ip"`) are read with defaults too.

## 8. Files

### 8.1 Layout

One self-contained file per save, so a save can be copied, deleted or listed on its own and
never depends on a second file being in step with it. Autosaves and manual saves have
disjoint names (a manual slug never begins with "auto"), so one can never overwrite the other.
The header is uncompressed so the save list never unpacks a body. The body holds only plain
Dictionaries and Arrays, no objects, so a file can't carry code and the format doesn't depend
on class layouts. It is written through `AtomicFile` (`scripts/core/atomic_file.gd`, shared with
the campaign's progress, map files and the device settings): to a temporary file (`.tmp`) and
renamed over the old one, so a crash, a kill or a failed rename at any point leaves the previous
save intact. Where a rename
replaces the target in one step (POSIX `rename`: Linux, Android's `user://`, the web's
Emscripten file system) that is all. Godot on Windows renames by deleting the target first and
then moving, which would leave a moment with no save, so there (`AtomicFile.rename_replaces`) the
old save is first renamed aside to a `.bak`, the new one renamed in, and the `.bak` deleted.
A write cut off in between leaves only the `.bak`: `read` and `list` fall back to it when the
save itself is missing, under the save's own path, so it is listed once and loads, and the next
write of that save or *Delete* clears it (*Delete* takes the `.tmp` too). It is written on the main thread because the web
build has no threads; the body is small enough that this costs no hitch.

### 8.3 Loading and refusing

A save naming a kind or an id the game no longer has (a building, unit or enemy kind, an
unlocked unit, an advancement, relic or item, also one the hero wears or one carried home) is
refused, not half-loaded: one missing piece of data would otherwise fail wherever the game
reads it, every frame. Data ids can change without a new `FORMAT`, so a renamed advancement is
read under what it became (`Research.RENAMED`) and still loads. What lies on the map is the
exception: the saved map is set up like a map file (§8.4), which already swaps a reward the
game can't use, so a treasure's or a sack's item or relic that is gone is swapped there and
salvage loses its item (`Treasure.setup_object`), rather than refusing nearly every game in
progress; the player never saw what it was. A camp guard's item that is gone is simply not
carried. A body missing a part it always holds is a broken file, as is one whose villager or
unit names a village the body doesn't have (each is restored into its village by number), and
so is a file whose header length runs past its end or whose body claims more than `Config.SAVE_BODY_MAX`
unpacked: both lengths are read from the file, so they are checked before anything that size
is made, and a damaged file fails as broken instead of asking for gigabytes. The packed map
inside a body (the map model's layers and lists), which the co-op host also sends to clients,
is bounded the same way and refused when a part is missing or of the wrong type, its size is
past the largest map, a layer is not of the map's size or a kind is past its table
(`MapData.from_bytes` gives null): a body whose map doesn't unpack is a broken file, and a
client whose map from the host arrives broken leaves the session rather than make up a map of
its own. What it holds is checked as well, so a broken one is refused with an error naming
the part, never a script error: every key there and of its type (a list holding its own type
of elements), a size of `Config.MAP_SIZES`, every layer of the map's size, a kind layer's
values in its table and a ground on every tile. `FORMAT` goes up
whenever the body's layout changes; old saves are then listed but refused. A migration layer
would cost more than losing old saves is worth (§2). Balance numbers in `Config` are not part
of the format: a save plays on with the new numbers (a unit's HP is clamped to its new
max).

A single-player save (one village) loads only from the single-player places (Continue,
Load...); a co-op save (two or more villages) only in the lobby.

### 8.4 How a game is built from a save

The order matters: the saved map is built like a map file's, but without camp guards; villages
are set up empty and then filled in dependency order; whoever is out in the field asks what to
do; statistics are restored, not started. The label counters (the numbers in "archer 5",
"tree 482") are set last, so entities created while restoring don't use up or reuse names.

Rule: restoring never goes through the gameplay mutators (`recruit`, `place`, `kill`,
`level_up`, `unlock`, `Economy.add`...), which spend, log, count statistics or assign workers.

## 11. Later (not in this design)

- Saving in the middle of a wave (left out on purpose, §12, decision 1).
- Export / import of save files (a file dialog, a download on the web, as for
  maps).
- Scenarios can start from a save-like start setup.

## 12. Decisions

1. **Only between waves.** A wave's enemies are many small AIs with paths,
   targets, spells in flight and mounts; storing them would make the format
   fragile and every new enemy kind a save-format change. Between waves none
   exists, so the format stays small and robust. A game left mid-wave goes on
   from the autosave at the end of the wave before.
2. **Manual saves by name**, several per game, the name prefilled.
3. **A resumed co-op village takes the new player's name and keeps its
   colour**, and the rename is logged.
4. **Continue** is on the Singleplayer page only and loads the newest
   single-player save, autosave or manual; never a co-op save.
5. **Autosave only at the end of each wave**: nothing extra on Back to title,
   closing the app or sending it to the background.
6. **The camera isn't saved:** every loaded or resumed game, co-op too,
   starts with each player's view on their village.
