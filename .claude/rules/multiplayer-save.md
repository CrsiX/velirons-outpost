---
paths:
  - "scripts/net/**"
  - "scripts/systems/save_game.gd"
  - "ui/title/save_list.*"
  - "ui/title/save_entry.*"
  - "ui/title/multiplayer_menu.*"
  - "ui/title/join_page.*"
  - "ui/title/lobby.*"
  - "ui/title/lobby_player_row.*"
  - "ui/title/village_identity.*"
  - "ui/title/network_game_button.*"
  - "tests/net_bot.*"
  - "tests/save_bot.*"
  - "tests/coop_bot.*"
  - "tests/run_net_test.sh"
---

# Multiplayer and saving

Design reasoning: `docs/multiplayer-design.md`, `docs/save-design.md`.

- **Host simulates; clients send commands and receive snapshots** of what their village sees (plus every village's huts and name). Anything a client needs to see goes through the replicator; anything a client does goes through a command.
- **A client may send anything.** `Commands.submit` checks a command's arguments against `Commands.ARGS` before anything reads them, for local commands too, so a handler or a scenario's rule never needs to check a type (a listener of `applied` does: it hears of refused commands too, whose arguments may be anything), but still checks what a value names or how large it is. The host writes refused remote commands to the game log file with the sender's peer id, rate-limited (`GameLog.note_refused`).
- **A village id of -1 means none** in a snapshot (an ownerless building, a wild monster); 0 is the first village.
- **Only the host sets speed and pauses.** A client's dialogs don't pause the game.
- **Durable state.** A field that must survive a load needs a line in `SaveGame.capture` and its `_restore_*`. save_bot's round trip (save, load, save again: same body) catches most misses. **Changing the body's layout means bumping `SaveGame.FORMAT`**: old saves are refused, not migrated. Ids are written as plain strings (`String(b.kind)`, a list through `DataTable.plain`; an id is a `StringName` in the game), in snapshots and command arguments too, and read back with `StringName(str(...))`. What goes into the map (its objects' and pieces' dicts, `MapData.map_type`) is the map's stored form and holds plain strings too.
- **What goes over the wire stays untyped** (snapshots, `Net.setup`, RPC arguments: `Array`, `Dictionary`): a typed array or dictionary encodes its element type too, so typing one changes the bytes sent (and what the other side gets back is typed).
- **The map is part of a save**, so a change to the map's stored form (new per-tile or per-object data, such as water spawns) also bumps `SaveGame.FORMAT` (and `Net.PROTOCOL`, as co-op sends it) and means rebaking the title maps (rebake-title-maps skill).
- **Restoring.** Label counters (the numbers in "archer 5") are set last so new entities don't reuse names. A unit's HP is clamped to its new max, since balance numbers aren't part of the format. Never restore through the gameplay mutators (`recruit`, `place`, `kill`, `Economy.add`...).
- **Where saves load:** a single-player save (one village) only from the single-player places (Continue, Load...); a co-op save (two or more villages) only in the lobby.
- **Saving only happens between waves.** Nothing of a running wave is ever stored: a game left mid-wave resumes from the end of the wave before. After a load, whatever anything was doing restarts: whoever is out in the field asks once what to do (`Civilian.resume_work`); units on a sortie are back on their bench.
- **Whether it can be saved now:** `Game.save_block()` gives the reason as a `Game.SaveBlock`; `Game.save_error()` is only its words for the player. Code that picks something by the reason (the settings' *Save... (between waves)*) asks `save_block`, never the words.
- Scenarios can't be saved. Co-op saves load only in the lobby (the host assigns each player a saved village).
- Co-op map rules: each village has its own slice, spawns and fog; a village falls and can stand again; help is sent by caravan (resources) or walking units, with a tax.
- **Never `.rpc()` from the host**: it reaches every connected device, also one that never said `_hello` or was refused. Send to each of `Net.player_peers()` by `rpc_id` (`client_peers()`: only those that have loaded), and an `any_peer` RPC that answers checks that the sender is in `players`.
- **What the host picks in the lobby stays on `Net`** (`difficulty`, `map_type`, `map_seed`) and reaches the game through `Net.setup`: nothing in the lobby or `Net` writes them to `Settings`, which holds the title's own choices.
- **Lobby RPCs:** one lobby change sends `_lobby_state` once (helpers that undo a map file or a save, `_clear_custom_map` / `_clear_resume`, send only their own RPC and leave the broadcast to their caller); a `set_map` that changes nothing sends nothing. A client can hear a map or save before the slots that go with it, so the lobby never indexes a save's villages by a slot unchecked. RPC functions take no default arguments.
- Net tests: `tests/run_net_test.sh <path to gd>` runs generated, custom-map and resumed-save variants. It prints both sides' whole logs after each, also when it is stopped, and leaves them in run_all's `OUT` folder as `net_<mode>_<side>.txt`. It runs without `--fixed-fps`: the two processes' clocks would drift apart. With `NET_DEBUG` set in the environment, `Replicator` prints each snapshot's size (host) and how long applying it took (client); the flag is read once, when the script loads.
