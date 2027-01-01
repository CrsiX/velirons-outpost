---
paths:
  - "**/*.gd"
  - "**/*.tscn"
  - "**/*.tres"
---

# GDScript style and project structure

The official Godot GDScript style guide and its "Project organization" page, plus what a senior Godot developer expects on top. `.gdlintrc` enforces what a linter can; the rest is review. Engine traps are in `gdscript-gotchas.md`, UI scene rules in `ui.md`. New code and code you rework follow this; don't reformat untouched files just to comply (it buries real changes in the diff).

## Project structure

- **Group by feature, not by file type.** A scene, its script and its own resources sit side by side under one feature folder (`ui/hud/dock.tscn` + `dock.gd`), not in `scenes/`, `scripts/`, `textures/` trees. The simulation (`scripts/`) has one scene of its own, the scenarios' ruin smoke (`scripts/scenarios/ruin_smoke.tscn`); when map entities become scenes they go into feature folders the same way.
- **File and folder names are `snake_case`**, the file named after its `class_name` (`TownHall` → `town_hall.gd`). Godot exports are case-sensitive on Linux, Android and the web.
- **Data is Resources.** A table of kinds is a `Resource` class (`XxxData`, typed `@export`s, documented in its header) with one `.tres` per kind under `data/<table>/`. Never a `Dictionary` literal standing in for a typed record.
- **Autoloads are few** and only for truly global services (`Settings`, `Layout`, `Net`, `PopupStack`, `Loading`, ...). Game state belongs to `Game` and its `Village`s, reached by passing references (`bind(game)`), not by a new autoload.
- **`.gd.uid` and scene `uid=` / `unique_id=` are committed** (reproducible builds, `build.md`). Never hand-edit a scene the editor can save; if you must, see `ui.md` ("Hand-written `.tscn`").

## Naming

| Thing | Style | Example |
|---|---|---|
| `class_name`, inner class, enum name, node in a scene | `PascalCase` | `class_name ScreenDim`, `%ModeWord` |
| function, variable, signal, file | `snake_case` | `func refresh()`, `var unit_count` |
| constant, enum member | `CONSTANT_CASE` | `const DRAG_THRESHOLD`, `State.IDLE` |
| preloaded scene / script, type alias | `PascalCase` | `const RowScene := preload(...)`, `const State = BuildJob.State` |
| private member | leading `_` | `var _root`, `func _fit()` |
| bool | reads as a question | `is_open`, `can_afford`, `has_hero` |

- **Signals are past tense** (`died`, `upgraded`, `layout_changed`) or `<thing>_requested` for a child asking its parent to act (`library_requested`). Not `on_x` / `do_x`.
- **Handlers are `_on_<emitter>_<signal>`** (`_on_close_button_pressed`), the name the editor generates.
- **`_` means private and is honoured**: no other script, nor a bot, calls or reads a `_member`. If a bot needs it, prefer checking public behaviour; else make the game's own step public (`MountedBehavior.leave_be`) or add a small public, documented member: a read-only one for state (`MountedBehavior.skip_count`), or, where a check must set state up, a test hook named and documented as one (`Campaign.use_layout_for_test`). Older bots still reach into privates; new checks don't.
- Leading-underscore for an unused parameter (`_delta`) as the linter asks.

## Order inside a script

The style guide's [code order](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html#code-order); lint does not enforce it (`.gdlintrc` leaves `class-definitions-order` off for the large older files), so keep it by hand in every new script and in every member you add to an old one. The one file exempt by design is `scripts/core/config.gd`, grouped by topic (each lookup beside the constants it reads), with a `# gdlint: disable=class-definitions-order` at its top for when the check is switched on:

1. `@tool`, `@icon`, `@static_unload`
2. `class_name`, then `extends`
3. `##` doc comment of the class
4. `signal`s
5. `enum`s
6. `const`s (preloaded scenes included)
7. static variables
8. `@export` variables
9. remaining public variables, then private (`_`) ones
10. `@onready` variables
11. `_static_init()`, then other static functions
12. built-in virtuals in lifecycle order: `_init`, `_enter_tree`, `_ready`, `_process`, `_physics_process`, `_input`, `_unhandled_input`, `_unhandled_key_input`, `_notification`, `_exit_tree`, other overrides (`_draw`, `_get_property_list`, ...)
13. overridden methods of a project base class (a `Building` kind's own `tick`, ...)
14. public methods, then private methods
15. signal handlers (`_on_*`) last
16. inner classes

Inside each group public comes before private. Don't interleave constants with variables (a `preload` beside the `var` that holds its instance is the common slip): group them.

## Formatting

- **Tabs** for indentation; continuation lines get two indent levels, except a call's arguments and a literal's elements (one level, below). One statement per line.
- **Two blank lines** between functions and between top-level blocks; one inside a function to separate steps.
- **At most 120 characters per line**, comments and doc comments included, a tab counted as 4. Written for a human reader: break a line well before the limit when that reads easier. Lint doesn't check it yet (`.gdlintrc` turns `max-line-length` off because of the older code); the plan is to switch it on at 120 later, so new code must already pass. Older lines over the limit are wrapped when you change them anyway, not file-wide.
- **Wrapping a long condition**: put it in parentheses, one logical group per line, each continuation line indented two levels, the operator (`and` / `or`) leading the line, and the closing `):` on a line of its own at the statement's indentation:

  ```gdscript
  if (
  		position.x > 200 and position.x < 400
  		and position.y > 300 and position.y < 400
  ):
  	pass
  ```

  When the parts have meaning of their own, naming them in locals first (`var inside_x := ...`) is often clearer still. A long call or array/dictionary literal goes one argument or element per line with a trailing comma, the closing bracket on its own line. Both indent their arguments or elements one level (older code indents a call's two):

  ```gdscript
  check(
  	g.dead and hero.xp - xp0 == per_hit + bonus,
  	"the last hit: %d + %d XP" % [per_hit, bonus],
  )
  ```
- Double quotes. `and` / `or` / `not`, not `&&` / `||` / `!`. No parentheses around a one-line `if` / `while` condition (they are only for wrapping, above). Spaces around operators and after commas, none inside brackets.
- Number literals: `0.5` not `.5`, `1.0` not `1.`; underscores in long numbers (`1_000_000`); lowercase hex.
- `##` doc comments on every `class_name` and every public member whose name doesn't say it all; they show in the editor's help. `#` for notes inside code. Comments say *why*; numbers stay in the code (CLAUDE.md).
- **Comments go on their own line above the code they explain**, at its indentation. An end-of-line comment is only for three words or fewer (`# in tiles`); anything longer goes on the line above. Never wrap a comment in parentheses: `# keeps the button's press`, not `# (keeps the button's press)`. Older code still uses `# (...)` at line ends: convert the comments in lines you touch anyway, not whole files.

## Static typing (always)

- **Type everything**: variables, parameters, return values (`-> void` too), typed arrays and dictionaries (`Array[Unit]`, `Dictionary[StringName, int]`). **Prefer `:=` to an explicit type wherever the type is clear** from the right-hand side: a literal, a constructor (`Foo.new()`, `Vector2i(...)`), `preload`, an `as` cast, a call whose name or well-known return type says what it gives. Write the type out when the right-hand side is a `Variant` (a dictionary lookup, an untyped array element, `get()`, `min`/`max` on mixed values: inferring from it is a warning, and warnings are errors here, `gdscript-gotchas.md`), or when a reader couldn't tell the type from the line. Parameters, return values and member variables without an initialiser are always typed explicitly.
- Cast with `as` and check for `null` where a value may be another type; prefer `is` checks to duck-typed `has_method`.
- `StringName` (`&"name"`) for action names, groups (the game's are always the `Groups` constants, in tools and bots too; a bot's own group is a `const` in that bot; `tests/lint.sh` fails on a quoted name in a group call), animation and meta keys, and for the ids of kinds and of every table's entries, like the registries' ids (`BuildingData.find(kind)`, no conversion): `kind` on `Building`, `Enemy`, `MilitaryUnit` and `Corpse`, `Civilian.role`, `Game.build_kind`, an item, relic or advancement id the game holds (`Armoury.items`, `Village.relics`, `Research.done`), and an id field of a data class (`MilitaryData.branch_of`, `MountedData.mount`). A list of ids is `Array[StringName]` (in data files too: `Array[StringName]([&"orc"])`), a dict keyed by them `Dictionary[StringName, ...]`. The edges hold plain strings and convert where they are read: saves, snapshots, command arguments, map files and the map's own dicts (`MapData`), `Settings` and the lobby (a map type there may be "random"); see `gdscript-gotchas.md`. `NodePath` (`^"path"`) where a path is the parameter type.
- No `Variant` unless it is truly any value (or the freed-node case in `gdscript-gotchas.md`).

## Nodes, scenes and communication

- **Call down, signal up.** A parent calls methods on its children and passes them their dependencies; a child never reaches up to call into its parent's logic (`get_parent().do_x()`, `owner` chains, absolute paths like `/root/...`) and never assumes what its parent is; reading the parent's geometry to place itself (`Dialog` centring, `ScreenDim`) is fine. Siblings talk through their common parent. Large decoupled events go through a signal on the object that owns the state (`economy.changed`), not a global event bus.
- **Only the owner emits its signals.** Outside code calls a method of the owner that changes the state and emits (`Hero.add_xp`, `Armoury.add_relic`, `Army.remove_unit`; `notify_restored()` once a load has put everything back), never `other.changed.emit()`. Some older code still does; don't add to it.
- **Reach nodes by `%UniqueName`** in `@onready` typed vars. No `get_node("A/B/C")`, `$A/B/C` chains or `get_child(i)`.
- **A scene is self-contained**: it runs when opened alone in the editor (F6) without errors, its dependencies are injected (`bind(...)`) or `@export`ed, and it never needs a specific place in the tree.
- **Compose in scenes, not code**, where the structure is static: nodes, layout, theme variations and signal connections between a scene's own nodes belong in the `.tscn`. Instance and `add_child` in code only for what is dynamic (list rows, things built from data). Connect in code with `signal.connect(callable)`, never string-based `connect("name", ...)`.
- **Configure with `@export`**, not magic values in `_ready`: a layout margin or a colour a designer would tweak is an export or a theme item; a game tunable is in `data/` or `Config`.
- **`@export` typed node references** (`@export var target: Node2D`) or injected references, rather than node paths in strings.
- **`_ready` order is children first.** Don't rely on a sibling's `_ready` having run; have the parent wire them.
- **Process only when needed**: `set_process(false)` while hidden or idle, prefer signals and `Timer`s / `create_tween()` to polling in `_process`.
- Free with `queue_free()`; a node that can outlive its target checks `is_instance_valid`.

## Resources and data

- Resources loaded from `data/` are shared and read-only at runtime (`gdscript-gotchas.md`); `duplicate()` before changing one for a single unit.
- `preload` (a `const`) for what a script always needs; `load` / `ResourceLoader` only for what is chosen at runtime.
- Custom resources get a `class_name`, typed `@export`s and a header doc; they open in the inspector and diff as text (`.tres`). Binary `.res` only for generated bulk data nobody edits by hand (the baked title maps, `data/title_maps/`).
- Shaders are `.gdshader` files beside the feature that uses them (`ui/common/grayscale.gdshader`, `scripts/world/water.gdshader`), never code in a string: the editor checks and highlights them and every user shares one compiled shader. A shader's looks are `ShaderMaterial` `.tres` files next to it (`water_material.tres`, `lava_material.tres`) whose parameters are those looks' tunables; they are shared (`gdscript-gotchas.md`).

## What review looks for beyond lint

- Readable over clever or short: plain steps and named locals beat a dense one-liner, a long ternary chain or a trick that saves a few lines. If a line needs a second read, split it.
- One responsibility per script; a script that is really several things is split by architecture (what the player or the simulation sees as one thing), not by line count.
- Public API is small, typed and documented; everything else is `_`.
- No hard-coded tunables, colours or font sizes in code (CLAUDE.md, `ui.md`).
- No `print` in game code except deliberate debug output behind a flag: use the game log (`GameLog`) or `push_warning` / `push_error`.
- Every player action is a `Commands` entry (co-op), every saved field has its `SaveGame` line.
