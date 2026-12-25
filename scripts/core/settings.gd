extends Node
## Autoload "Settings": choices made on the title screen that must survive the
## switch into the game (difficulty, map, the tutorial).

enum Difficulty { EASY, NORMAL, HARD }

const NAMES: Dictionary[Difficulty, String] = {
	Difficulty.EASY: "Easy", Difficulty.NORMAL: "Normal", Difficulty.HARD: "Hard",
}
## Order of the title screen's toggle: normal -> hard -> easy -> normal.
const CYCLE: Dictionary[Difficulty, Difficulty] = {
	Difficulty.NORMAL: Difficulty.HARD, Difficulty.HARD: Difficulty.EASY, Difficulty.EASY: Difficulty.NORMAL,
}
## The device's own choices (name, colour, UI size, map layers, language),
## written crash-safe (AtomicFile).
const PLAYER_FILE := "user://player.cfg"
## Supported languages (English only so far; locale codes for
## TranslationServer); the settings button shows the flag.
const LANGUAGES: Array[String] = ["en"]
const LANGUAGE_INFO: Dictionary[String, Dictionary] = {"en": {"name": "English", "flag": "flag_gb"}}

## What a village name may hold (name_error), compiled once.
static var _name_chars := RegEx.create_from_string("^[\\p{L}\\p{N} '\\-]+$")

var difficulty := Difficulty.NORMAL
## Multiplayer: this player's village name and colour (index into
## Config.VILLAGE_COLORS), remembered between sessions in PLAYER_FILE.
var player_name := ""
var player_color := 0
## The next game is the guided tutorial (set by the title screen, taken by Game).
var tutorial_next := false
## The next game is this scenario of the campaign (Campaign; 0: none; set by
## the title screen's campaign page, taken by Game).
var scenario_next := 0
## The title screen opens on the campaign map (set by a won last scenario's
## Show campaign map, taken by TitleScreen).
var campaign_next := false
## While a scenario runs: its own enemy strength (Scenario.enemy_scale;
## null: the difficulty's multipliers for everything).
var enemy_scale: EnemyScale = null
## The player's UI size (one of Config.UI_SCALE_CHOICES; 1 = auto), saved
## with the name and colour. Layout applies it.
var ui_scale := 1.0
## The tactical map's layers that are on (docs/ui-design.md §12), saved with
## the name and colour.
var map_layers := {"rings": true, "hp": true, "units": true, "enemies": true}
## The UI's language (one of LANGUAGES; at first the device's, if supported,
## else the first), saved with the name and colour and set as
## TranslationServer's locale.
var language := "en"
## The title's map type (data/map_types/, or MapTypeData.RANDOM) and seed (0:
## random): the next single-player game's, and what a new lobby starts with
## (Net.map_type, Net.map_seed: what is picked there stays there).
var map_type := "temperate"
var map_seed := 0
## A map from a file for the next single-player games instead of a generated
## one (docs/map-editor-design.md §8), and which of its villages is played.
var custom_map: MapData = null
var custom_village := 0
## The map editor's state while a game runs from its Play (or after leaving
## it): {"map", "path", "dirty", ...}; the editor picks it up again. Empty: none.
var editor_session: Dictionary = {}
## The game was started by the editor's Play: its settings offer Back to editor.
var editor_play := false
## A saved game to load as the next game (SaveGame's body; docs/save-design.md),
## taken by Game.
var pending_save: Dictionary = {}


func _ready() -> void:
	load_player()
	_keep_web_storage()


## Reads the device's choices from PLAYER_FILE; without the file they are the defaults.
func load_player() -> void:
	var cf := ConfigFile.new()
	if cf.parse(AtomicFile.read_text(PLAYER_FILE)) == OK:
		player_name = str(cf.get_value("player", "name", ""))
		player_color = clampi(int(cf.get_value("player", "color", 0)), 0, Config.VILLAGE_COLORS.size() - 1)
		var u := float(cf.get_value("ui", "scale", 1.0))
		if Config.UI_SCALE_CHOICES.has(u):
			ui_scale = u
		var layers: Variant = cf.get_value("ui", "map_layers", {})
		if layers is Dictionary:
			for k: String in map_layers:
				map_layers[k] = bool((layers as Dictionary).get(k, true))
	# (No language saved yet: the device's own, if supported.)
	var lang := str(cf.get_value("ui", "language", OS.get_locale_language()))
	language = lang if LANGUAGES.has(lang) else LANGUAGES[0]
	TranslationServer.set_locale(language)


## Web: user:// lives in the site's IndexedDB, which browsers may clear when
## space runs low (Safari after 7 days without a visit). Ask once per start
## for persistent storage so saves, maps and progress stay; Chrome decides
## silently, Firefox may ask the player. Already granted: nothing is asked.
func _keep_web_storage() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""
		if (navigator.storage && navigator.storage.persist) {
			navigator.storage.persisted().then(function (kept) {
				if (!kept) return navigator.storage.persist();
			}).catch(function () {});
		}
	""", true)


## Writes the device's choices to PLAYER_FILE; returns "" or why it failed
## (a failure also shows as a warning in the console).
func save_player() -> String:
	var cf := ConfigFile.new()
	cf.set_value("player", "name", player_name)
	cf.set_value("player", "color", player_color)
	cf.set_value("ui", "scale", ui_scale)
	cf.set_value("ui", "map_layers", map_layers)
	cf.set_value("ui", "language", language)
	var err := AtomicFile.write_text(PLAYER_FILE, cf.encode_to_text())
	if err != "":
		push_warning("Settings: can't write %s: %s" % [PLAYER_FILE, err])
	return err


## True once if the title screen asked for the tutorial (then it's cleared).
func take_tutorial() -> bool:
	var t := tutorial_next
	tutorial_next = false
	return t


## The scenario the title screen asked for, once (then it's cleared); 0: none.
func take_scenario() -> int:
	var n := scenario_next
	scenario_next = 0
	return n


## Whether the title screen should open on the campaign map, once (then it's cleared).
func take_campaign() -> bool:
	var c := campaign_next
	campaign_next = false
	return c


## The Difficulty for "easy" / "normal" / "hard".
static func difficulty_of(key: String) -> Difficulty:
	for d in NAMES:
		if NAMES[d].to_lower() == key:
			return d
	return Difficulty.NORMAL


## "" if `n` is a valid village name (2-20 letters, digits, spaces, ' and -), else why not.
static func name_error(n: String) -> String:
	var t := n.strip_edges()
	if t.length() < 2 or t.length() > 20:
		return "The village name needs 2 to 20 characters"
	if _name_chars.search(t) == null:
		return "Only letters, digits, spaces, ' and - please"
	return ""


## The save the next game loads (then it's cleared); empty: a new game.
func take_pending_save() -> Dictionary:
	var d := pending_save
	pending_save = {}
	return d


## The Map button's next choice after `key` (the title's and the lobby's): the
## types in random in turn, then Random, then the first type again.
static func next_map_type(key: String) -> String:
	var order := MapTypeData.random_keys()
	order.append(MapTypeData.RANDOM)
	return order[(order.find(key) + 1) % order.size()]


func map_type_name(key: String = "") -> String:
	var k := map_type if key == "" else key
	if k == MapTypeData.RANDOM:
		return "Random"
	var t := MapTypeData.find(StringName(k))
	return t.display_name if t else k


## The actual type for a game (MapTypeData.resolve): a known type as it is,
## "random" one of the types in random by the seed, an unknown one the default.
static func resolve_map_type(key: String, seed_value: int) -> String:
	return MapTypeData.resolve(key, seed_value)


## A typed-in seed: digits as they are, any other text hashed; "" = random (0).
static func parse_seed(text: String) -> int:
	var t := text.strip_edges()
	if t == "":
		return 0
	if t.is_valid_int():
		return absi(t.to_int())
	return absi(hash(t))


func cycle_difficulty() -> void:
	difficulty = CYCLE[difficulty]


func difficulty_name() -> String:
	return NAMES[difficulty]


## Steps the UI size on (wrapping round), saves it and applies it at once.
func cycle_ui_scale() -> void:
	var c: Array = Config.UI_SCALE_CHOICES
	ui_scale = float(c[(c.find(ui_scale) + 1) % c.size()])
	save_player()
	Layout.refresh()


func ui_scale_name() -> String:
	return "Auto" if is_equal_approx(ui_scale, 1.0) else "%d %%" % roundi(ui_scale * 100.0)


## Steps the language on (wrapping round); a new one is saved and applied at once.
func cycle_language() -> void:
	var next := LANGUAGES[(LANGUAGES.find(language) + 1) % LANGUAGES.size()]
	if next == language:
		return
	language = next
	TranslationServer.set_locale(language)
	save_player()


func language_name() -> String:
	return LANGUAGE_INFO[language]["name"]


func language_flag() -> String:
	return LANGUAGE_INFO[language]["flag"]


## What the enemy field `field` that difficulty scales (EnemyData's scaled_*
## getters: hp, speed, damage, spell_damage, gold_on_kill, collect) is
## multiplied by: the difficulty's (Config.difficulty_multiplier), unless a
## scenario sets its own hp, damage and spell damage (enemy_scale).
func enemy_multiplier(field: StringName) -> float:
	if enemy_scale != null:
		match field:
			&"hp":
				return enemy_scale.hp
			&"damage":
				return enemy_scale.damage
			&"spell_damage":
				return enemy_scale.spell_damage
	return Config.difficulty_multiplier(difficulty, field)
