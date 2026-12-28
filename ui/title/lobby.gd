class_name Lobby
extends VBoxContainer
## The multiplayer menu's lobby (docs/multiplayer-design.md §3), two panes: on
## the left everyone's village (name in its colour, ready or not); on the
## right your name and colour (changeable until you're ready), the game's
## settings (the host picks the difficulty, map type and seed, or a map file:
## Custom...) and Ready / Start / Leave. With a map file the players pane
## shows its preview and which village each player has; the host assigns them
## (docs/map-editor-design.md §8). Or a saved co-op game (Saved game...):
## exactly as many players as it has villages, each on one of them, assigned
## by the host (docs/save-design.md §6). Under the players the host sees the
## addresses others can join at. In portrait the panes are stacked.

const PlayerRowScene := preload("res://ui/title/lobby_player_row.tscn")

## The title screen's map picker (Custom...) and save list (Saved game...).
var _picker: MapPicker
var _save_list: SaveList
## The session was in a lobby at the last refresh.
var _was_open := false

@onready var panes: OrientationBox = %Panes
@onready var players_pane: VBoxContainer = %PlayersPane
@onready var players_box: VBoxContainer = %PlayersBox
## Host: "Others can join at ..." (this device's local network addresses).
@onready var address_label: Label = %AddressLabel
@onready var preview: MapPreview = %Preview
@onready var settings_pane: VBoxContainer = %SettingsPane
@onready var identity: VillageIdentity = %Identity
@onready var apply_button: Button = %ApplyButton
@onready var difficulty_button: Button = %DifficultyButton
@onready var map_button: Button = %MapButton
## Host: Saved game... / New game (next to the Map button).
@onready var resume_button: Button = %ResumeButton
@onready var seed_edit: LineEdit = %SeedEdit
@onready var ready_button: Button = %ReadyButton
@onready var start_button: Button = %StartButton
@onready var status_label: Label = %StatusLabel
@onready var leave_button: Button = %LeaveButton


func _ready() -> void:
	apply_button.pressed.connect(func() -> void: Net.set_identity(identity.name_edit.text, identity.color))
	difficulty_button.pressed.connect(func() -> void: Net.set_difficulty(Settings.CYCLE[Net.difficulty]))
	map_button.pressed.connect(_cycle_map)
	resume_button.pressed.connect(_toggle_resume)
	seed_edit.text_submitted.connect(func(t: String) -> void: Net.set_map(Net.map_type, Settings.parse_seed(t)))
	seed_edit.focus_exited.connect(func() -> void: Net.set_map(Net.map_type, Settings.parse_seed(seed_edit.text)))
	ready_button.toggled.connect(func(on: bool) -> void:
		Net.set_ready(on)
		_show_ready(on))
	start_button.pressed.connect(func() -> void: Net.start_game())
	leave_button.pressed.connect(func() -> void: Net.leave())
	Net.lobby_changed.connect(refresh)
	Net.lobby_message.connect(func(t: String) -> void: status_label.text = t)
	refresh()


## `picker` chooses a map file (Custom...), `save_list` a saved co-op game.
func bind(picker: MapPicker, save_list: SaveList) -> void:
	_picker = picker
	_save_list = save_list


## Whether the session is in a lobby (hosting, or joined and let in).
static func is_open() -> bool:
	return Net.is_online() and (Net.is_host() or not Net.players.is_empty())


## Everyone's village and the game's settings as the session has them now. On
## entering a lobby your name and colour start as the ones last used.
func refresh() -> void:
	var in_lobby := is_open()
	if in_lobby and not _was_open:
		identity.show_settings()
	_was_open = in_lobby
	for c in players_box.get_children():
		players_box.remove_child(c)
		c.queue_free()
	var ids := Net.players.keys()
	ids.sort()
	var mine: Dictionary = Net.players.get(Net.my_id(), {})
	for id: int in ids:
		var row: LobbyPlayerRow = PlayerRowScene.instantiate()
		players_box.add_child(row)
		row.set_data(id, Net.players[id])
	var ready_now: bool = mine.get("ready", false)
	identity.name_edit.editable = not ready_now or Net.is_host()
	apply_button.visible = in_lobby and not ready_now
	ready_button.visible = Net.is_client()
	ready_button.set_pressed_no_signal(ready_now)
	_show_ready(ready_now)
	var resuming := not Net.resume.is_empty()
	difficulty_button.visible = Net.is_host()
	difficulty_button.disabled = resuming  # (the save's)
	difficulty_button.text = "Difficulty: %s" % Settings.NAMES[Net.difficulty]
	# Everyone sees the map settings; only the host changes them.
	map_button.disabled = not Net.is_host()
	var custom := Net.custom_map
	var by_host := "" if Net.is_host() else "  (host)"
	if resuming:
		map_button.text = "Saved: %s · %s" % [str(Net.resume.get("name", "")), SaveGame.wave_text(int(Net.resume.get("wave", 0))).to_lower()] + by_host
	elif custom:
		map_button.text = "Map: %s (%d villages)" % [MapJson.map_name(custom), custom.villages.size()] + by_host
	else:
		map_button.text = "Map: %s" % Settings.map_type_name(Net.map_type) + by_host
	map_button.visible = in_lobby
	seed_edit.visible = in_lobby and Net.is_host() and custom == null and not resuming
	resume_button.visible = in_lobby and Net.is_host()
	resume_button.text = "New game" if resuming else "Saved game..."
	var shown: MapData = Net.resume_map if resuming else custom
	preview.visible = in_lobby and shown != null
	if preview.visible:
		if preview.map != shown:
			preview.show_map(shown, Net.resume_seen if resuming else PackedByteArray())
		preview.labels.clear()
		for id: int in Net.players:
			var s := int(Net.players[id].get("slot", -1))
			if s >= 0:
				preview.labels[s] = str(Net.players[id]["name"])
		preview.queue_redraw()
	if Net.is_host() and not seed_edit.has_focus():
		seed_edit.text = str(Net.map_seed) if Net.map_seed != 0 else ""
	address_label.visible = in_lobby and Net.is_host()
	if address_label.visible:
		address_label.text = host_address_text(LanDiscovery.local_addresses())
	start_button.visible = Net.is_host()
	start_button.disabled = not Net.can_start()
	start_button.text = "Start" if Net.can_start() else "Start (waiting for everyone to be ready)"
	if resuming and Net.players.size() != Net.resume_villages():
		start_button.text = "This save needs %d players; %d are here" % [Net.resume_villages(), Net.players.size()]
	if not mine.is_empty():
		identity.color = int(mine["color"])
	identity.refresh_swatches()


## The host's line under the players: where others can join (with the port when it
## isn't the usual one), or that this device isn't on a network.
static func host_address_text(addresses: PackedStringArray) -> String:
	if addresses.is_empty():
		return "Not connected to a network: only players on this device can join"
	var port := "" if Net.game_port == Net.GAME_PORT else ":%d" % Net.game_port
	var shown := PackedStringArray()
	for a in addresses:
		shown.append(a + port)
	return "Others can join at " + " or ".join(shown)


## "Ready", with a check icon after it once ticked (art: mobile browsers'
## fonts lack the ✓ character).
func _show_ready(on: bool) -> void:
	ready_button.icon = Art.tex("icon_yes") if on else null


## Host: a saved co-op game instead of a new one (docs/save-design.md §6.2),
## or (while one is picked) a new game again.
func _toggle_resume() -> void:
	if not Net.resume.is_empty():
		Net.set_resume("")
		return
	if _save_list == null:
		return
	_save_list.choose(true, func(path: String) -> void:
		status_label.text = Net.set_resume(path),
		Callable(), "Resume a co-op game", "Use this game")


## The types in turn, then Random, then Custom... (a map file), then the first type again.
func _cycle_map() -> void:
	if not Net.resume.is_empty() or Net.custom_map:
		Settings.map_type = MapTypeData.first()
		Net.set_map(Settings.map_type, Net.map_seed)
	elif Net.map_type == MapTypeData.RANDOM and _picker:
		_picker.choose(func(m: MapData, _p: String) -> void: Net.set_custom_map(m),
			func() -> void:
				Settings.map_type = MapTypeData.first()
				Net.set_map(Settings.map_type, Net.map_seed),
			"A map for this game", "Use this map")
	else:
		Settings.cycle_map_type()
		Net.set_map(Settings.map_type, Net.map_seed)
