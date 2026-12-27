class_name Hotkeys
extends RefCounted
## The hotkeys. Every key is an InputMap action in project.godot (`input/...`),
## defined by keycode (W is the letter W on any layout); code asks
## `event.is_action_pressed(...)`. Esc is Godot's `ui_cancel` and the dialogs'
## arrows are `ui_left` / `ui_right` / `ui_up` / `ui_down`; Space and Enter are
## our own (`toggle_pause`, `confirm`, `cutscene_next`), as `ui_accept` holds both.
## An action without modifiers also matches the key with Shift or Ctrl held, so
## code asks for the Shift one (`repair_all`) before the plain one (`repair`).
##
## The F1 help is built from the InputMap: each row is a description and one
## or more groups of actions; a group's keys are joined by " / ", groups by ", ".

## The hero's modes by action (Support has none: pick it in her panel).
const HERO_MODES: Dictionary[StringName, Hero.Mode] = {
	&"hero_protect": Hero.Mode.PROTECT, &"hero_build": Hero.Mode.BUILD, &"hero_explore": Hero.Mode.EXPLORE,
	&"hero_gather": Hero.Mode.GATHER, &"hero_train": Hero.Mode.TRAIN, &"hero_rest": Hero.Mode.REST,
}
## Actions that need the game's view (or open a panel): they close the tactical map first.
const MAP_CLOSING: Array[StringName] = [
	&"view_village", &"upgrade", &"repair", &"repair_all", &"next_idle_workplace",
	&"next_unit", &"previous_unit", &"toggle_people", &"toggle_hero_panel", &"hero_level_up",
]
const PAN: Array[StringName] = [&"pan_up", &"pan_left", &"pan_down", &"pan_right"]
const ARROWS: Array[StringName] = [&"ui_up", &"ui_left", &"ui_down", &"ui_right"]

## The game's F1 help.
const GAME_HELP: Array[Array] = [
	["Pause/resume game", [&"toggle_pause"]],
	["Speed 1x / 2x / 4x", [&"speed_1", &"speed_2", &"speed_3"]],
	["Move the view", PAN, ARROWS],
	["Zoom (or the mouse wheel)", [&"zoom_in", &"zoom_out"]],
	["View to the hero (hold to follow)", [&"view_hero"]],
	["View to the village centre", [&"view_village"]],
	["Next / previous unit on a post", [&"next_unit", &"previous_unit"]],
	["Research dialog: pick an advancement, next category, research or cancel",
		ARROWS, [&"next_tab"], [&"confirm"]],
	["Next production building without its worker", [&"next_idle_workplace"]],
	["Upgrade the selected unit or building", [&"upgrade"]],
	["Withdraw the selected unit (otherwise: hero rests)", [&"withdraw_unit"]],
	["Repair the selected building", [&"repair"]],
	["Repair all damaged buildings", [&"repair_all"]],
	["Hero: Protect, Build, Explore, Gather, Train, Rest",
		[&"hero_protect", &"hero_build", &"hero_explore", &"hero_gather", &"hero_train", &"hero_rest"]],
	["Hero panel", [&"toggle_hero_panel"]],
	["Hero: level up now", [&"hero_level_up"]],
	["Villager list", [&"toggle_people"]],
	["Market (once one is built)", [&"toggle_market"]],
	["Market dialog: pick a tile, press its first button", ARROWS, [&"confirm"]],
	["Statistics", [&"open_stats"]],
	["Map", [&"toggle_map"]],
	["Call the next wave now", [&"call_wave"]],
	["Close the newest popup/dialog, or open settings", [&"ui_cancel"]],
	["Shortcut help", [&"keys_help"]],
	["Screenshot", [&"screenshot"]],
	["Change log level", [&"cycle_log_level"]],
	["Full screen", [&"toggle_fullscreen"]],
]

## The map editor's F1 help (shown only there).
const EDITOR_HELP: Array[Array] = [
	["Move the view", PAN, ARROWS],
	["Undo", [&"editor_undo"]],
	["Redo", [&"editor_redo"]],
	["Save", [&"editor_save"]],
	["Isometric / top-down view", [&"editor_toggle_view"]],
	["Delete the selected piece", [&"editor_delete"]],
	["Close the dialog, cancel picking or drawing, deselect, or leave", [&"ui_cancel"]],
	["Shortcut help", [&"keys_help"]],
]

## Short names where Godot's are words.
const KEY_NAMES: Dictionary[Key, String] = {
	KEY_ESCAPE: "Esc", KEY_PERIOD: ".", KEY_PLUS: "+", KEY_MINUS: "-", KEY_EQUAL: "=",
}


## `rows` (GAME_HELP, EDITOR_HELP) as [keys, description] pairs, keys from the InputMap.
static func help_lines(rows: Array[Array]) -> Array[PackedStringArray]:
	var lines: Array[PackedStringArray] = []
	for row in rows:
		var groups := PackedStringArray()
		for i in range(1, row.size()):
			groups.append(group_text(row[i]))
		lines.append(PackedStringArray([", ".join(groups), row[0]]))
	return lines


## The keys of `actions`, joined by " / "; all four arrows are "Arrows".
static func group_text(actions: Array) -> String:
	var keys := PackedStringArray()
	for a: StringName in actions:
		var t := key_text(a)
		if t != "":
			keys.append(t)
	var sorted := keys.duplicate()
	sorted.sort()
	if sorted == PackedStringArray(["Down", "Left", "Right", "Up"]):
		return "Arrows"
	return " / ".join(keys)


## The keys bound to `action` (keypad copies left out), joined by " / ".
static func key_text(action: StringName) -> String:
	var names := PackedStringArray()
	for e in InputMap.action_get_events(action):
		var k := e as InputEventKey
		if k == null or OS.get_keycode_string(k.keycode).begins_with("Kp "):
			continue
		var t: String = KEY_NAMES.get(k.keycode, OS.get_keycode_string(k.keycode))
		if k.shift_pressed:
			t = "Shift+" + t
		if k.command_or_control_autoremap:
			t = ("Cmd+" if OS.has_feature("macos") else "Ctrl+") + t
		elif k.ctrl_pressed:
			t = "Ctrl+" + t
		names.append(t)
	return " / ".join(names)
