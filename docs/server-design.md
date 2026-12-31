# Veliron's Outpost: dedicated server design

Status: agreed, not built · Scope: the game server; the management server is
out of scope · Builds on docs/multiplayer-design.md

The numbers (timeouts, intervals, ports) will live in `scripts/core/config.gd`
and `scripts/net/`; the messages' exact fields in the one script that declares
them (§7.5), the close codes in their enum (§6.4). Until then §6.4 and §7 list
what was agreed; once built, this document keeps only the reasons and points
at the code.

## 1. Summary

A **dedicated server** is a host with no player: one process, started from
the command line, with no screen, that runs a co-op game for players who all
join as clients. A **management server** (outside the game, not part of this
design) starts dedicated servers, gives them their settings and talks to each
over a **control channel** (§7). Players reach a server over the internet
through a TLS proxy (§6).

LAN play doesn't change: a host on a player's device is still that player's
app, and that player keeps every power the host's player has now.

## 2. Host, player, operator

"Host" names the process, never the person at it (docs/GLOSSARY.md):

- **Host**: the game's server process. It runs the only simulation, owns the
  session and answers commands (docs/multiplayer-design.md §8.1). It may or
  may not have a player.
- **Player**: anyone taking part in the game, playing one village, at the host
  or at a client.
- **Operator**: a player allowed to run the game itself: the lobby settings,
  *Start*, speed and pause, debug commands on a debug build.

Who is an operator:

- **LAN play:** the player at the host, and only them: exactly the powers
  "the host" has today.
- **Dedicated server:** every player, for now, for simplicity. Later the
  server's start-up assigns the role (§3), and more than one player may hold
  it; the role is a per-player flag from the start so that needs no new model.

Powers follow the role, never a village: the speed command checks that its
sender is an operator, not that it comes from "the host's village". A host
without a player has no village, so nothing may assume the host has one
(`Game.player_village` is null there; the HUD, camera, fog view and sounds
don't exist).

The map's **first village** (`villages[0]` in the generator, lairs and map
objects) is a fact about the map, not about who hosts, and is left as it is.

## 3. Starting a server

The server is the **game's own binary** with a server switch, so a server and
its clients can't run different protocols:

```
outpost --headless --log-file DIR/godot.log -- --server --name=NAME --data-dir=DIR --control=URL [options]
```

- `--headless` (Godot's) means no window and no audio device; the server
  never asks for a screen.
- Required: `--name` (the game's name, shown in the lobby instead of a host
  player's name), `--data-dir` (§4), `--control` (§7).
- Optional: `--shared-secret` (§8), `--port` (the game's WebSocket port, §6),
  `--bind` (the addresses it listens on: the loopback ones, `127.0.0.1` and
  `::1`, unless given; a container passes `0.0.0.0`), `--max-players`,
  `--idle-timeout` (§5.3), and the lobby's first settings:
  `--difficulty`, `--map-type`, `--seed`, `--map` (a map file), `--resume`
  (a co-op save). `--map` and `--resume` are paths relative to
  `--data-dir`; one that leads outside it is refused (§4).
- The switch is read at boot, before the title screen loads, through
  `CliArgs` like every tool's command line. A refused command line happens
  before any control connection exists, so it is plain text on stderr and
  exit code `CliArgs.EXIT_USAGE`.
- **Exit codes:** 0 when the server ends as planned (`server_stopped`'s
  reasons `game_over`, `idle`, `stopped`), 1 when it fails,
  `CliArgs.EXIT_USAGE` for a refused command line. They are one enum in
  `CliArgs`, whose comments are the reference.
- **Failing:** what stops a server before it can run (the first control
  connection fails, the port can't be opened, a map file or save can't be
  read) is printed to stderr and ends it with exit code 1, with no message on
  the control channel: the manager sees a server that exited without
  `server_stopped`, as after a crash, and the logs say why. A running game
  never fails this way: a script error aborts only the function it happens
  in, and a crash runs no code at all.
- **Frame cap:** Godot's main loop turns as fast as it can when nothing is
  drawn, and the simulation steps once per turn (`_process`), so the server
  caps it (`Engine.max_fps = Config.SERVER_MAX_FPS`). The cap matches what the
  bots and players' devices run, so the host steps as every tested setup
  does; snapshots go out on their own real-time interval, so the cap doesn't
  change what clients get.
- **Signals are not handled:** SIGTERM or SIGINT ends the process at once, as
  Godot does by default, with no `server_stopped` and no exit code of ours. A
  manager stops a server with `stop` (§7.4); a killed one resumes from its
  latest autosave (§5.3), as after a crash. Godot gives scripts no signal
  hook, and a launcher or native code to add one isn't worth it.
- Operators can change the lobby settings afterwards (§5.1); the command line
  only gives the first values. Resuming is server-only (`--resume`): the
  saves are on the server's disk.

Later, for deployment: a Linux export preset in Godot's dedicated-server mode
(no textures or sounds in the build). Not needed to build or test the server.

## 4. Isolation

Several servers may run on one machine, or in containers sharing a volume, so
each must be isolated from the others and from any player's data:

- Every file the server reads or writes (saves, the game log, maps) is under
  `--data-dir`, through one data-root helper that is `user://` everywhere
  else.
- The server never touches `user://`: no device settings or player profile
  are loaded or saved.
- Godot can't move its user folder from the command line (only
  `XDG_DATA_HOME` on Linux), and its own log file goes there by default;
  `--log-file` in the launch line moves it. That is the one part the game
  can't do from inside.

## 5. Phases

A server goes through five **phases**, reported to the manager (§7.3):

| Phase | What happens | Players can join |
|---|---|---|
| `setup` | Start-up: connecting to the manager, opening the port, loading a map file or save | No, not yet |
| `lobby` | The lobby is open | Yes |
| `starting` | *Start* was accepted: the map is generated (or the save / map file prepared) and sent, and the host waits for every client to load, the game held paused (docs/multiplayer-design.md §3.3 steps 1–3) | No (late joining is refused anyway) |
| `game` | Every client loaded, or the loading wait ran out: "go" is sent and the game runs at normal speed | Only to rejoin |
| `ended` | The game is over, or the server is stopping | No |

The transitions:

- `setup` → `lobby` once the port is open and the map file or save loaded.
- `lobby` → `starting` when an operator's *Start* is accepted.
- `starting` → `lobby` when the map fails every try
  (docs/multiplayer-design.md §3.3 step 4).
- `starting` → `game` when every client has loaded or the wait ran out.
- Any phase → `ended`: the game is lost, `stop`, or the idle timeout. Every
  ending goes through `ended` (`phase_changed`), then
  `server_stopped`. `stop` and the idle timeout work alike in every phase.
- `game_ended` (§7.3) is sent only for a game that reached `game`.
- Only a lost game waits in `ended`: until every client has left, at most a
  grace period (`Config`), so players can read the defeat screen and the
  statistics; then the server stops (`game_over`). Any other ending stops at
  once.

- `starting` is a phase of its own, not part of `game`, because the game is
  not running yet and the manager may see a slow or stuck load.

### 5.1 The lobby on a server

Clients that are operators get the lobby controls only the host's player has
in LAN play: difficulty, map type, seed, map file, village assignment and
*Start*. They become client → host lobby requests, which the host checks for
the operator role. When two operators change the same setting, the last change
wins: in a co-op game that needs no locking.

The lobby takes at most min(`--max-players`, the map's villages,
`Config.MAX_PLAYERS`) players: every player plays one village, and there are
no spectators. A map change that leaves fewer villages than players already
in is refused.

### 5.2 Pause and settings

- Any operator pauses and unpauses; the last command wins, as for lobby
  settings. The banner names who paused ("Paused by NAME").
- The settings dialog never pauses on a server, for operators too: it opens
  as a client's does (docs/multiplayer-design.md §8.5), with the note that the
  game keeps running. With every player an operator, a dialog that paused
  would let anyone opening it freeze the game for all; a pause is the pause
  button's, on purpose.

### 5.3 Nobody online

- With nobody online the game goes on (a paused game stays paused): the
  villages keep simulating, and when every village has fallen the game ends.
- After the **idle timeout** (`Config`, overridable with `--idle-timeout` so a
  test needn't wait) with nobody online, the server ends. It counts in every
  phase from `lobby` on (a lobby nobody ever joins, or everyone left,
  included), whether paused or not, and resets when anyone joins or comes
  back: one rule for an empty server, whatever its phase.
- Saves are only written between waves (docs/save-design.md), so an idle
  server doesn't save in the middle of a wave: the **latest autosave** is the
  resume point, and `server_stopped` names it. Nobody was playing, so the
  progress since the last wave is not worth a mid-wave save format.

## 6. Transport and discovery

### 6.1 No discovery

A server never does LAN discovery: it neither announces nor listens, and has
no option for it. `Net.host` is told whether to announce (a LAN lobby: yes; a
server: no) rather than a server switching it off afterwards. Players find a
server through the manager, or by its address in "join by address"; that
includes rejoining, so a server never shows in the LAN list. A server is
therefore not really usable for LAN play, and needn't be. It uses only its
game port, so servers on one machine need nothing but different `--port`s.

### 6.2 WebSocket, behind a TLS proxy

- A server's game transport is **WebSocket only** (`WebSocketMultiplayerPeer`,
  plain `ws://` on `--bind` / `--port`); LAN hosts keep ENet. One transport
  per kind of host. The protocol is reliable-only already
  (docs/multiplayer-design.md §8.1), so TCP changes nothing in its behaviour,
  and `wss://` is what browser clients can use (§8.2 there).
- **A TLS proxy** (the manager or something beside it) faces the internet,
  ends TLS and passes the WebSocket on unencrypted. So the hop from the
  proxy to the server must stay on a trusted network (loopback, the container
  network): plain `ws://` is never exposed publicly. That is a rule for
  deployment; the server doesn't enforce it, hence the loopback default of
  `--bind`.
- **The server trusts nothing the proxy adds:** it reads no forwarded headers,
  and checks tickets itself (§8). The connected address it sees is the
  proxy's, so it is never reported.
- **Clients pick the transport by address:** `ws://…` or `wss://…` (a full
  URL, a path included, so the proxy can route by it) joins over WebSocket,
  anything else over ENet as now. Lobbies served apart from the game server
  come later; for now a client joins the server's lobby directly.

### 6.3 Ping, latency, dropping

- The host pings every client at an interval (`Config`), in real time, so it
  goes on while paused; the client answers at once with a pong carrying the
  same id. The id is a counter per connection, from 1: it has no security
  role (a client can echo any id), and a counter shows which ping a pong
  answers and stays clear of JavaScript's integer precision limit in JSON.
  Same on ENet, so LAN games get latency too: one mechanism for both.
- The pings are also the **keepalive**: proxies close a quiet WebSocket, and a
  lobby sends nothing between changes.
- `latency` (§7.4) holds the minimum (`min`), maximum (`max`) and mean (`avg`)
  round trip of the client's last few pongs (how many: `Config`), in
  milliseconds; before that many have come, of those there are. A mean of a
  few smooths out one slow answer without hiding a lasting change for long;
  minimum and maximum show how much it varies.
- **Dropping:** a client without a pong for a timeout (`Config`) is dropped,
  and the host closes the connection (code `TIMED_OUT`, §6.4). The timeout is
  generous, one for every phase, because a client building its level in
  `starting` can't answer meanwhile (the reason ENet's peer timeout is
  generous, docs/multiplayer-design.md §3.3). Closing keeps one meaning of
  "dropped", disconnected: no half-open state whose messages every handler
  would have to judge, no late commands from a player shown as offline, and
  the player comes back through rejoin, which exists and is tested. A client
  that was only stuck pays a reload; with a generous timeout that is rare.

### 6.4 Close codes

Why a connection was refused or ended is one enum in `Net`, shared by every
transport; its comments are the reference. Each value is its number, so the
enum is the one typed mapping between the two: the control channel names a
code by its key in snake_case (`timed_out`), the WebSocket close frame carries
its number. A code is 4000 plus the HTTP status it resembles (4401
unauthorised, 4403 game already started, 4408 timed out, 4409 name taken, 4426
wrong protocol version, 4429 game full, 4400 a join request that can't be
read), so it reads without a lookup. The enum also holds WebSocket's standard
codes for the ordinary endings, a client leaving (`LEFT`, "normal closure",
1000) and a server stopping (`GOING_AWAY`, 1001), so every disconnection
carries a value from it, on every transport.

- ENet can't carry a close code (Godot's ENet peer doesn't expose one), so
  the code goes in the refusal itself, `_refused(code, reason)`: every
  transport knows why. On WebSocket the close repeats it, for tools that never
  read the game's messages.
- The reason text is for players, the code for programs.
- The game server can't answer the WebSocket handshake with an HTTP status
  (§8): every refusal comes after the socket is open, as a refusal and a
  close.

## 7. Control channel

### 7.1 Why a WebSocket

The manager may run on the same machine, in another container, or on another
host. Of the ways to send commands to a server:

- **stdin/stdout** suits a manager that starts the server as a child process
  on its own machine, but doesn't cross a container or host boundary, so it
  would be built and then replaced.
- **An HTTP API** in the game server needs an HTTP server Godot doesn't have.
- **A WebSocket** works across all three, is bidirectional, and is built into
  Godot (`WebSocketPeer`).

So the server is a **WebSocket client** of the manager (`--control=URL`).
This is not the game transport: players join over `WebSocketMultiplayerPeer`
with the server accepting connections (§6.2); the control channel is the
server connecting out.

- **The manager chooses the URL:** it puts its own UUID for the game in the
  path (`ws://HOST/game-server/<uuid>`), so it can tell which server a
  connection comes from. The server never reads the URL's parts; it only
  connects to it, and reconnects to the same URL, so after a reconnect the
  manager knows the server again without the server saying who it is. The
  UUID identifies the server but is no password: it is in the command line
  and in logs, and logging it is fine.
- **Authentication:** with a shared secret (§8), the server sends
  `Authorization: Bearer <secret>` in the handshake, on every reconnect too
  (`WebSocketPeer.handshake_headers`), and the manager checks it against the
  secret it made for that UUID, refusing a mismatch with HTTP 401 before any
  message. The manager knows the secret already, so sending it reveals
  nothing; one secret per server keeps a leak to one game. The manager is
  authenticated by TLS: `wss://` wherever the manager isn't on loopback or the
  container network, plain `ws://` only on a trusted one, as for the game
  transport (§6.2). Without a shared secret there is no authentication.
- If the first connection fails, the server fails (§3): a server nobody can
  control or stop must not run.
- It stays alive through proxies by `WebSocketPeer`'s own heartbeat
  (interval in `Config`), which any WebSocket library answers: the manager
  needs no latency figure for this channel, so its own ping would only add a
  mechanism.
- If the connection drops later, the game goes on; the server reconnects with
  backoff (capped, `Config`) for as long as it runs, and sends the events it
  held meanwhile, all of them, in order. About to exit while disconnected, it
  waits a grace period (`Config`) for a reconnect to deliver `server_stopped`,
  then exits anyway; the exit code (§3) and its log still say why.
- The manager is assumed online while a server runs, but once started the
  game needs nothing from it. Features that will (kicking and banning,
  admitting a player) may be disabled while it is away.

### 7.2 Messages

One JSON object per message, easy to read back in a statically typed language:

- Server → manager, every event:
  `{"event": NAME, "timestamp": UNIX_SECONDS, "data": {...}}`. `data`'s shape
  depends on `event` alone.
- Manager → server, a command: `{"command": NAME, "id": ID, "data": {...}}`;
  `id` is an integer (64-bit, signed) the manager chooses as it likes, echoed
  back as it came: the server only uses it to pair a `command_result` with its
  command. It is answered with the event `command_result`, whose data holds
  that `id`, whether it worked and, if not, why.
- Event names are snake_case, in the past tense. `timestamp` is integer Unix
  seconds (UTC).

### 7.3 Events

- `server_started`, always first: the control protocol (§7.5), the version and
  commit (`BuildInfo`), the name, `bind` (the addresses it listens on, a list
of IP addresses), the port and `started_at`.
  The phase is `setup` from here.
- `phase_changed` on every phase change (§5): the new phase and a full
  status (§7.4) taken at that moment, so the manager never needs a second
  call to see the new state.
- `player_connected` (id, name, whether it is a rejoin) and
  `player_disconnected` (id and close code, §6.4), so the manager needn't poll
  `status` to follow who is in.
- `connection_refused`: the close code, the reason, and the name as the join
  request gave it (possibly empty); never the ticket.
- `command_result`: the answer to every command (§7.4), once each: the
  command's `id`, `error` (an object with the reason; null when it worked) and
  `status` (the snapshot, for the `status` command only; null otherwise). A
  `stop` is answered before the `server_stopped` it leads to.
- `game_ended` whenever a started game ends, whatever the reason: the outcome
  (`lost`, `stopped`, `idle`), `game_id` and the statistics, so the manager
  has them at once without asking. Never from the lobby. For now the
  statistics are the samples over time, the part of the statistics that is
  already typed (`StatsSample`, one typed property per series, which
  `StatsSample.keys()` names; docs/statistics-design.md): the sample times,
  and per village (the index of `status`'s `game.villages`) one list of values
  per series. Every ending takes the final sample first, as a lost game does.
- `server_stopped`, always last: why (`game_over`, `idle`, `stopped`),
  `save` (an object with its path; null without one) and `game` (an
  object with `game_id`; null if no game started).

### 7.4 Commands

- `status`: one consistent snapshot of the server. One command, not several
  (a `player_info` beside it): with at most `MAX_PLAYERS` villages it stays
  small, and two calls could disagree (a village falling between them). A
  part that gets big or expensive becomes its own command later; adding one
  breaks nothing.
- `stop`: the server ends at once from any phase (§5), with reason
  `stopped`; in a game, as an idle server does (§5.3).

What `status` holds: the phase, the name, `bind`, the port, the control
protocol, the version and commit, `started_at`, and two parts, since villages
and players aren't one to one (an unplayed village on a map file, a dropped
player still owning one, players in the lobby before there are villages):

- **players**: id, name, online, operator, `last_command` (seconds since
  their last command, or since they last connected if that was later: a
  rejoin starts it again) and `latency` (§6.3: `min`, `max` and `avg` in
  milliseconds; null before the first pong);
- **game** (null until the game exists): `game_id`, `game_time` (game seconds
  since the start, `Game.clock`: faster at a higher speed, standing while
  paused; the statistics' sample times count at the same rate), the wave, the
  speed (a `Game.SPEEDS` value, 0 while paused), the number of enemies alive
  on the whole map, `generator` (`map_type` and seed; null for a map file) and
  **villages**: index, name, `player` (an object with the player's id; null if
  unplayed), alive, `hero` (xp, hp, max_hp and level; null without one), gold,
  food, materials (named as the economy names them), `army_count` (all
  military units), `town_hall` (level, hp and max_hp; null without a hall) and
  `huts` (intact huts).

A player's village is found through `villages[].player`, so a player names
none of their own.

### 7.5 One declaration

Every event and command and its `data` fields are declared in one script under
`scripts/net/`. Nothing else (this doc, a test, the manager's code) is the
source of truth for them; the manager's side reads them from the schema
exported from it (below).

- **Enums, not strings:** the events are one GDScript enum, the commands
  another; a message's name on the wire is its enum key in snake_case
  (`PLAYER_CONNECTED` → `player_connected`). The game sends an event and
  dispatches a command by its enum value; a command name that matches no
  value gets a failed `command_result`.
- **A message is a typed class:** each event and command is one class in the
  declaration script, whose typed properties are its `data` object's fields;
  nested objects and lists of them are classes too, shared parts declared once
  (`latency`, the `{game_id}` object). Serialising, checking and the schema
  all walk those properties, so the types are written once. The rules a type
  can't say (length, pattern, range) are added per class, each read from the
  code that enforces it in the game (`Config`, `Net`, `Settings`), never
  written a second time. The values of a string enum come from a GDScript enum
  (the phases, the close codes). The statistics in `game_ended` are typed too,
  never an opaque object.
- **Only objects are nullable,** never a number or a string: a value that may
  be missing is an object (`latency`, `town_hall`, `game`) or null. A
  class-typed property keeps its type in GDScript and is an `Option` of a
  struct on the manager's side; a nullable number would be neither.
- **Checked on the way out:** in a debug build every message the server sends
  is checked against the declaration, so a bot catches one that doesn't match.
- **Exported, committed:** a tool writes the declaration as JSON Schema to
  `docs/control-protocol.json`, which is committed, so the manager's repo can
  take it for any release without running Godot and generate its types from
  it. A bot fails when the committed file differs from a fresh export.

The same script holds the **control protocol**, an integer raised on every
change to its events, commands or their fields, additions included, so a
manager knows a server's exact messages from one number. It is separate from
the game's version, which changes with every release, and from `Net.PROTOCOL`,
which is between host and clients: the manager runs servers of several game
versions at once (a rollout) and needs to know only what each one says to it.

Every release that changes the control protocol is a major or minor release,
never a patch release, so a manager can tell from the version alone that a
release may speak differently to it.

### 7.6 stdout

stdout is for debugging and has no fixed format: it starts with the version,
repeats every event sent over the control channel, and carries the game's
debug output. Godot's banner may stay.

### 7.7 Game id and the manager's UUID

The manager keys a game by its own UUID; the server never needs it and never
stores it (it is in the control URL, §7.1, and nowhere else). Bans, chats,
cross-game statistics and player histories are the manager's alone.

The game's own id (`Game.game_id`, docs/save-design.md) is made when the
game starts, kept in every save and through resuming. The server reports it
(`status`, `game_ended`, `server_stopped`) so the manager can store it beside
its UUID: it links the manager's record to the game log and the autosave on
the server's disk. A resumed game is the same game for the manager: its UUID
covers every **server run** (one process) of one `game_id`, so a resume
starts a new run under the same UUID.

## 8. Authentication

The **shared secret** is a secret only the manager and one server know: the
manager makes one per server. Without it, no authentication is used. It is
never logged, put in an event or saved. Only servers have it: LAN play has no
authentication. It authenticates the server on the control channel (§7.1)
now, and will sign players' tickets later.

It comes on the command line (`--shared-secret`), where other users of the
machine (`ps`) and container inspection can read it. That is accepted: a
server runs on a machine and in containers its operator controls, and one
secret per server keeps a leak to one game.

**Tickets (later).** **Why tickets.** A single token every player of a game
presents would be the simplest scheme, but it says nothing about *who* someone
is (rejoining goes by player id, so any holder could take over an offline
player's village) and can't be withdrawn from one player. So the plan is
**signed per-player tickets**: the manager gives each player a ticket (player
id, game, expiry, an HMAC made with the shared secret, which Godot's
`HMACContext` can check); the server checks it without asking the manager; the
ticket's player id becomes the rejoin key.

- **One-time and short-lived.** The server remembers used tickets until they
  expire, so a leaked or captured ticket can't be used twice; a rejoin takes a
  fresh ticket, which is right anyway, as the manager decides who may come
  back.
- **In the join request,** as one of its arguments (empty without
  authentication), checked by the host's join handler beside every other
  join check (version, full, started, name). Not a WebSocket header: the
  server can't read handshake headers (Godot exposes only the requested URL
  and the chosen subprotocol), and browsers can't send custom ones. Not the
  URL: it would keep a secret in the proxy's access logs and in the address
  players type. In the join request it works the same over ENet and
  WebSocket and in browsers. A peer that has connected but isn't a player yet
  is the state every join already has (the host acts on nothing from a peer
  until its join is accepted), so tickets add a refusal reason, not a state.
- **A bad ticket** is refused with `UNAUTHORIZED` (§6.4) and logged to the
  manager (`connection_refused`). The server can't answer the handshake with
  an HTTP 401: Godot's WebSocket server answers every valid upgrade with 101
  and gives game code no hook before that. A real 401 would need the proxy to
  check tickets (sharing the secret, and the server trusting it) or the
  server to do the handshake and the multiplayer peer itself: much transport
  code for a different status on a refusal.
- **Encryption** is the TLS proxy's (§6.2).

**Player ids** are strings: the player's name for now (unique in a game and
already the rejoin key), a UUIDv4 from the manager's backend later.

## 9. Tests

`tests/run_net_test.sh` keeps its three LAN runs (generated map, map file,
resume) and adds server runs, in which the test plays the manager: it runs a
small WebSocket server the game server connects to, and two client processes
join. They check:

- a missing required option or an unknown one is refused with exit code
  `CliArgs.EXIT_USAGE`;
- with a shared secret, the control handshake carries it as a bearer token;
- the lobby starts with the command line's settings, both players are
  operators (either can pause), the host has no village;
- the events arrive in order with their phases, players' comings and goings
  included;
- a join that must fail (a taken name) is refused with its close code and
  gives `connection_refused`;
- a client leaves, rejoins a few seconds later with the same name and a
  command on its old village succeeds;
- `status` answers; `stop` in a game gives `game_ended` (outcome `stopped`,
  with the statistics), then `server_stopped` with reason `stopped`, exit 0;
- in a run of its own, with a short `--idle-timeout`, both clients leave and
  the server ends with reason `idle` and exit code 0.

## 10. Later

- The rest of the statistics in `game_ended` (counters, awards): first the
  statistics need one declared list of what they count; today the counter
  keys are strings built where they are counted.
- Operators assigned by the start-up instead of every player.
- Signed player tickets (§8).
- Lobbies served apart from the game server (§6.2).
- Kicking players: planned, far in the future (docs/multiplayer-design.md §1).
- A game seed separate from the map seed (raids roll from the map seed today,
  `Game.raid_rng`, the likely first user).
- The dedicated-server export preset (§3).
