class_name MultiplayerMenu
extends VBoxContainer
## The title screen's Multiplayer pages (docs/multiplayer-design.md §3), one
## shown at a time: the join page (JoinPage: your village, Host game, games
## found on the local network, join by address, Back) and, once the session
## is in one, the lobby (Lobby). While the menu is shown it listens for games
## on the network; hiding it or freeing it (the game starting) stops that.

## Back: to the title's main page.
signal back_pressed

@onready var join_page: JoinPage = %JoinPage
@onready var lobby: Lobby = %Lobby


func _ready() -> void:
	join_page.back_pressed.connect(back_pressed.emit)
	join_page.hosted.connect(refresh)
	lobby.left.connect(refresh)
	Net.lobby_changed.connect(refresh)
	visibility_changed.connect(_on_shown)
	refresh()


# Freeing a shown menu (the scene changing to the game) emits no
# visibility_changed, and the listener belongs to the Net autoload.
func _exit_tree() -> void:
	Net.discovery.stop_listening()


## `picker` chooses a map file (Custom...), `save_list` a saved co-op game.
func bind(picker: MapPicker, save_list: SaveList) -> void:
	lobby.bind(picker, save_list)


## Shows the join page or the lobby, whichever fits the session. The page
## shown takes the name and colour last used.
func refresh() -> void:
	var in_lobby := Lobby.is_open()
	var switched := lobby.visible != in_lobby
	join_page.visible = not in_lobby
	lobby.visible = in_lobby
	if switched:
		(lobby.identity if in_lobby else join_page.identity).show_settings()
	lobby.refresh()


func _on_shown() -> void:
	if is_visible_in_tree():
		join_page.status_label.text = ""
		if not Net.discovery.is_listening() and not Net.is_host():
			var err := Net.discovery.start_listening()
			if err != "":
				join_page.status_label.text = err
		join_page.refresh_games()
	else:
		Net.discovery.stop_listening()
