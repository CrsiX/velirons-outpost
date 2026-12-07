extends Node
## Autoload "Settings": choices made on the title screen that must survive the
## switch into the game (difficulty, map, the tutorial).

enum Difficulty { EASY, NORMAL, HARD }

const NAMES := {Difficulty.EASY: "Easy", Difficulty.NORMAL: "Normal", Difficulty.HARD: "Hard"}
## Order of the title screen's toggle: normal -> hard -> easy -> normal.
const CYCLE := {Difficulty.NORMAL: Difficulty.HARD, Difficulty.HARD: Difficulty.EASY, Difficulty.EASY: Difficulty.NORMAL}

var difficulty := Difficulty.NORMAL
## Multiplayer: this player's village name and colour (index into
## Config.VILLAGE_COLORS), remembered between sessions in user://player.cfg.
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

const PLAYER_FILE := "user://player.cfg"
## The player's UI size (one of Config.UI_SCALE_CHOICES; 1 = auto), saved
## with the name and colour. Layout applies it.
var ui_scale := 1.0
## The tactical map's layers that are on (docs/ui-design.md §12), saved with
## the name and colour.
var map_layers := {"rings": true, "hp": true, "units": true, "enemies": true}


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(PLAYER_FILE) == OK:
		player_name = str(cf.get_value("player", "name", ""))
		player_color = clampi(int(cf.get_value("player", "color", 0)), 0, Config.VILLAGE_COLORS.size() - 1)
		var u := float(cf.get_value("ui", "scale", 1.0))
		if Config.UI_SCALE_CHOICES.has(u):
			ui_scale = u
		var layers: Variant = cf.get_value("ui", "map_layers", {})
		if layers is Dictionary:
			for k: String in map_layers:
				map_layers[k] = bool((layers as Dictionary).get(k, true))
	_keep_web_storage()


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


func save_player() -> void:
	var cf := ConfigFile.new()
	cf.set_value("player", "name", player_name)
	cf.set_value("player", "color", player_color)
	cf.set_value("ui", "scale", ui_scale)
	cf.set_value("ui", "map_layers", map_layers)
	cf.save(PLAYER_FILE)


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
	var re := RegEx.create_from_string("^[\\p{L}\\p{N} '\\-]+$")
	if re.search(t) == null:
		return "Only letters, digits, spaces, ' and - please"
	return ""


## Map type for the next game (data/map_types/, or "random") and seed (0: random).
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


## The save the next game loads (then it's cleared); empty: a new game.
func take_pending_save() -> Dictionary:
	var d := pending_save
	pending_save = {}
	return d


func cycle_map_type() -> void:
	var order := MapTypeData.keys()
	order.append("random")
	map_type = order[(order.find(map_type) + 1) % order.size()]


func map_type_name(key: String = "") -> String:
	var k := map_type if key == "" else key
	if k == "random":
		return "Random"
	var t := MapTypeData.find(StringName(k))
	return t.display_name if t else k


## The actual type for a game: "random" becomes one of the types, by the seed.
static func resolve_map_type(key: String, seed_value: int) -> String:
	if MapTypeData.exists(StringName(key)):
		return key
	var order := MapTypeData.keys()
	return order[posmod(seed_value, order.size())]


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


## Supported languages (English only so far); the settings button shows the flag.
const LANGUAGES: Array[String] = ["en"]
const LANGUAGE_INFO := {"en": {"name": "English", "flag": "flag_gb"}}
var language := "en"


## Steps the UI size on (wrapping round), saves it and applies it at once.
func cycle_ui_scale() -> void:
	var c: Array = Config.UI_SCALE_CHOICES
	ui_scale = float(c[(c.find(ui_scale) + 1) % c.size()])
	save_player()
	Layout.refresh()


func ui_scale_name() -> String:
	return "Auto" if is_equal_approx(ui_scale, 1.0) else "%d %%" % roundi(ui_scale * 100.0)


func cycle_language() -> void:
	language = LANGUAGES[(LANGUAGES.find(language) + 1) % LANGUAGES.size()]


func language_name() -> String:
	return LANGUAGE_INFO[language]["name"]


func language_flag() -> String:
	return LANGUAGE_INFO[language]["flag"]


## "easy" / "normal" / "hard", for string-keyed config tables.
func difficulty_key() -> String:
	return NAMES[difficulty].to_lower()


## What the enemy field `field` that difficulty scales (EnemyData's scaled_*
## getters: hp, speed, damage, spell_damage, gold_on_kill, collect) is
## multiplied by: the difficulty's (Config.DIFFICULTY_MULTIPLIERS), unless a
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
	return Config.difficulty_multiplier(difficulty_key(), field)
