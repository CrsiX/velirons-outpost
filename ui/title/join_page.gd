class_name JoinPage
extends VBoxContainer
## The multiplayer menu's first page (docs/multiplayer-design.md §3): your
## village's name and colour, Host game, the games found on the local network
## (lobbies, and running games someone dropped out of: rejoin under your
## village name), join by address, Back.

## Back: to the title's main page.
signal back_pressed
## Hosting began (the menu shows the lobby).
signal hosted

const GameButtonScene := preload("res://ui/title/network_game_button.tscn")

@onready var identity: VillageIdentity = %Identity
@onready var host_button: Button = %HostButton
@onready var games_box: VBoxContainer = %GamesBox
@onready var address_edit: LineEdit = %AddressEdit
@onready var join_button: Button = %JoinButton
@onready var status_label: Label = %StatusLabel
@onready var back_button: Button = %BackButton
@onready var _no_games: Label = %NoGamesLabel


func _ready() -> void:
	host_button.pressed.connect(func() -> void:
		status_label.text = Net.host(identity.name_edit.text, identity.color)
		hosted.emit())
	join_button.pressed.connect(func() -> void: join(address_edit.text))
	back_button.pressed.connect(func() -> void:
		Net.leave()
		back_pressed.emit())
	identity.name_changed.connect(func(_t: String) -> void: refresh_games())  # (a running game opens up to a missing player's name)
	Net.discovery.games_changed.connect(refresh_games)
	Net.lobby_message.connect(func(t: String) -> void: status_label.text = t)
	refresh_games()


func join(address: String) -> void:
	var a := address.strip_edges()
	if a == "":
		status_label.text = "Type the host's address, or pick a game from the list"
		return
	status_label.text = Net.join(a, identity.name_edit.text, identity.color)
	if status_label.text == "":
		status_label.text = "Connecting to %s..." % a


## A button for game `g` of the list (LanDiscovery.games()), for the name typed.
func game_button(g: Dictionary) -> NetworkGameButton:
	var b: NetworkGameButton = GameButtonScene.instantiate()
	b.set_data(g, identity.name_edit.text)
	return b


## The games heard on the network, each once.
func refresh_games() -> void:
	for c in games_box.get_children():
		games_box.remove_child(c)
		c.queue_free()
	var seen := {}
	for g in Net.discovery.games():
		var key := "%s:%d" % [g["name"], g["port"]]
		if seen.has(key):
			continue  # (the same game heard via loopback and the network)
		seen[key] = true
		var b := game_button(g)
		var addr := Net.join_address(g["address"], g["port"])
		b.pressed.connect(func() -> void: join(addr))
		games_box.add_child(b)
	games_box.visible = games_box.get_child_count() > 0
	_no_games.visible = not games_box.visible
