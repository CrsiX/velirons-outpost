class_name TitleScreen
extends Control

const EDITOR_SCENE := "res://scenes/map_editor.tscn"
const SaveListScene := preload("res://ui/title/save_list.tscn")
## Title screen: a game playing itself behind (TitleBackdrop), game name and a menu in pages:
##   main         - Campaign, Singleplayer, Multiplayer, Tutorial, Library, Map Editor, Exit;
##   Campaign     - the campaign's map of Veliron (CampaignMap, over the whole screen);
##   Singleplayer - Continue (the newest single-player save, when there is one),
##                  Play, Load..., Difficulty, Map (a type, or a map file: Custom...),
##                  the village (a map file with several), seed, Back;
##   Multiplayer  - village name and colour, host / join, lobby (MultiplayerMenu).
## The save list (Load..., the lobby's Saved game...) and the map picker (Custom...) ask
## through the scene's ConfirmDialog.

## Sizes that follow the orientation and the window's height (the rest is in the scene).
@export var title_size_landscape := 84
@export var title_size_portrait := 64
## The title's top, as a share of the screen's height.
@export var title_top_landscape := 0.08
@export var title_top_portrait := 0.1
## The menu's half width: the main and Singleplayer pages, the multiplayer pages, the lobby's two panes.
@export var menu_half_width := 160.0
@export var multiplayer_half_width := 200.0
@export var lobby_half_width := 420.0
## Menu buttons and the gaps between them, on a screen tall enough and on a short one.
@export var button_height := 64.0
@export var short_button_height := 52.0
@export var page_separation := 14
@export var short_page_separation := 8

@onready var campaign_button: Button = %CampaignButton
@onready var singleplayer_button: Button = %SingleplayerButton
@onready var multiplayer_button: Button = %MultiplayerButton
@onready var tutorial_button: Button = %TutorialButton
@onready var library_button: Button = %LibraryButton
@onready var editor_button: Button = %EditorButton
@onready var exit_button: Button = %ExitButton
@onready var play_button: Button = %PlayButton
## The newest single-player save (docs/save-design.md §4.1), and what it is.
@onready var continue_button: Button = %ContinueButton
@onready var continue_label: Label = %ContinueLabel
@onready var load_button: Button = %LoadButton
@onready var difficulty_button: Button = %DifficultyButton
@onready var map_button: Button = %MapButton
@onready var seed_edit: LineEdit = %SeedEdit
@onready var village_button: Button = %VillageButton
@onready var back_button: Button = %BackButton
## The game playing behind the menu (TitleBackdrop).
@onready var backdrop: TitleBackdrop = %Backdrop
## The game's name over the menu.
@onready var title_label: Label = %TitleLabel
## The menu: its pages, one shown at a time (show_page).
@onready var menu: VBoxContainer = %Menu
@onready var main_page: VBoxContainer = %MainPage
@onready var singleplayer_page: VBoxContainer = %SingleplayerPage
## The build's version and commit, small in the bottom right (BuildInfo); hidden when unknown.
@onready var version_label: Label = %VersionLabel
## Web only, left of the version: reloads the page with its files fetched anew (hard_reload).
@onready var refresh_link: Button = %RefreshLink
## Why the last start gave up, fading out (Loading.notice).
@onready var start_notice: Label = %StartNotice
## The campaign's map of Veliron (Campaign opens it).
@onready var campaign_map: CampaignMap = %CampaignMap
@onready var mp_menu: MultiplayerMenu = %MultiplayerMenu
## Asks before the save list deletes a save.
@onready var confirm_dialog: ConfirmDialog = %ConfirmDialog
var save_list: SaveList
## Picks a map file for Singleplayer and the lobby (docs/map-editor-design.md §8).
@onready var picker: MapPicker = %MapPicker
@onready var library: Library = %Library
## The save Continue loads ("": none); read from disk only by refresh_continue.
var continue_path := ""
## What that save is (its summary line under Continue).
var _continue_summary := ""


func _ready() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if Settings.editor_play:  # (back from a game the map editor started: its map isn't the menu's)
		Settings.editor_play = false
		Settings.custom_map = null
	Layout.inset(%SafeArea)
	show_version()
	refresh_link.visible = OS.has_feature("web")
	refresh_link.pressed.connect(hard_reload)

	campaign_button.pressed.connect(open_campaign)
	singleplayer_button.pressed.connect(func() -> void: show_page(singleplayer_page))
	multiplayer_button.pressed.connect(func() -> void: show_page(mp_menu))
	tutorial_button.pressed.connect(play_tutorial)
	library_button.pressed.connect(func() -> void: library.open())
	editor_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(EDITOR_SCENE))
	exit_button.pressed.connect(func() -> void: get_tree().quit())
	exit_button.visible = not OS.has_feature("web")  # browsers can't close the tab
	continue_button.pressed.connect(continue_game)
	play_button.pressed.connect(_play)
	load_button.pressed.connect(func() -> void:
		save_list.choose(false, func(path: String) -> void: _start_save(path)))
	difficulty_button.pressed.connect(_cycle_difficulty)
	map_button.pressed.connect(cycle_map)
	village_button.pressed.connect(func() -> void:
		Settings.custom_village = (Settings.custom_village + 1) % Settings.custom_map.villages.size()
		update_sp_buttons())
	back_button.pressed.connect(func() -> void: show_page(main_page))
	seed_edit.text = str(Settings.map_seed) if Settings.map_seed != 0 else ""
	seed_edit.text_changed.connect(func(t: String) -> void: Settings.map_seed = Settings.parse_seed(t))
	mp_menu.back_pressed.connect(func() -> void: show_page(main_page))

	if Net.is_online() and not Net.in_game:
		show_page(mp_menu)
	else:
		show_page(main_page)

	refresh_continue()
	picker.bind(confirm_dialog)
	save_list = SaveListScene.instantiate()
	add_child(save_list)
	save_list.bind(confirm_dialog)
	save_list.closed.connect(refresh_continue)  # (saves may have been deleted)
	campaign_map.play.connect(play_scenario)
	campaign_map.closed.connect(func() -> void:
		title_label.visible = true
		menu.visible = true)
	mp_menu.bind(picker, save_list)
	get_viewport().size_changed.connect(_layout)
	# Pages change height (Singleplayer, the multiplayer join page and lobby): fit again.
	menu.minimum_size_changed.connect(func() -> void: _layout.call_deferred())
	_layout()
	if Settings.take_campaign():  # (the campaign's last scenario won: Show campaign map)
		open_campaign()
	_after_start_screen()


## Back from a start that gave up (docs/ui-design.md §2a): no more black, and
## why, in the lobby's status line or as a toast.
func _after_start_screen() -> void:
	if Loading.active:
		Loading.cancel()
	var text: String = Loading.notice
	Loading.notice = ""
	if text == "":
		return
	if mp_menu.visible:
		mp_menu.lobby.status_label.text = text
		return
	move_child(start_notice, -1)  # (over the screens made in code)
	start_notice.text = text
	start_notice.modulate.a = 1.0
	start_notice.visible = true
	var tw := start_notice.create_tween().set_ignore_time_scale(true)
	tw.tween_interval(Config.LOADING_NOTICE_TIME)
	tw.tween_property(start_notice, "modulate:a", 0.0, 0.8)
	tw.tween_callback(start_notice.hide)


## The version in small letters, right-aligned in the very bottom right (inside
## a camera cutout's safe area): "v5.2.1 (abc123de)". Hidden when neither is known.
func show_version() -> void:
	var text := BuildInfo.display_text()
	version_label.text = text
	version_label.visible = text != ""


## Web: a reload that skips every cached copy of the game, as Shift+F5 would
## (taken by the game). Empties the service worker's caches and unregisters it,
## fetches the game's files past the browser's HTTP cache, then reloads; the page
## registers the worker again. Saves and settings (IndexedDB) are left alone.
func hard_reload() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""
		(async function () {
			try {
				if (window.caches) {
					const keys = await caches.keys();
					await Promise.all(keys.map(function (k) { return caches.delete(k); }));
				}
				if (navigator.serviceWorker) {
					const regs = await navigator.serviceWorker.getRegistrations();
					await Promise.all(regs.map(function (r) { return r.unregister(); }));
				}
				const files = [location.href];
				if (typeof GODOT_CONFIG !== "undefined") {
					files.push(GODOT_CONFIG.executable + ".js");
					Object.keys(GODOT_CONFIG.fileSizes || {}).forEach(function (f) { files.push(f); });
				}
				await Promise.all(files.map(function (f) {
					return fetch(f, {cache: "reload"}).catch(function () {});
				}));
			} catch (e) {
				console.warn("Refresh:", e);
			}
			location.reload();
		})();
	""", true)


## Landscape: title on top, menu on the left over the backdrop.
## Portrait: smaller title, menu centred lower down.
func _layout() -> void:
	var portrait := Layout.portrait
	var title_size := title_size_portrait if portrait else title_size_landscape
	title_label.add_theme_font_size_override("font_size", title_size)
	title_label.anchor_top = title_top_portrait if portrait else title_top_landscape
	title_label.anchor_bottom = title_label.anchor_top
	var mp := mp_menu.visible
	var wide := mp and mp_menu.lobby.visible and not portrait  # (the lobby's two panes)
	var vp := get_viewport_rect().size
	var half := minf(vp.x / 2.0 - 16.0, lobby_half_width if wide else (multiplayer_half_width if mp else menu_half_width))
	var x := 0.5 if portrait or wide else 0.07
	menu.anchor_left = x
	menu.anchor_right = x
	menu.offset_left = -half if portrait or wide else 0.0
	menu.offset_right = half if portrait or wide else 0.0
	# Where the menu would like to start; then moved up so its bottom stays on
	# screen (never over the title). The multiplayer pages are taller.
	var want := ((0.28 if mp else 0.5) if portrait else (0.22 if mp else 0.42)) * vp.y
	var title_bottom := title_label.anchor_top * vp.y + title_size * 1.35
	# Short screens: the main and Singleplayer pages' buttons get lower, so they fit under the title.
	for page: VBoxContainer in [main_page, singleplayer_page]:
		var shown := page.get_children().filter(func(c: Node) -> bool: return (c as CanvasItem).visible).size()
		var tall := shown * (button_height + page_separation) + title_bottom + 20.0 <= vp.y
		page.add_theme_constant_override("separation", page_separation if tall else short_page_separation)
		for c in page.get_children():
			if c is Button:
				(c as Button).custom_minimum_size.y = button_height if tall else short_button_height
	var h := menu.get_combined_minimum_size().y
	var top := clampf(want, title_bottom, maxf(title_bottom, vp.y - h - 20.0))
	menu.anchor_top = 0.0
	menu.anchor_bottom = 0.0
	menu.offset_top = top
	menu.offset_bottom = top


## Shows one menu page (the main page, the Singleplayer page or the multiplayer menu).
func show_page(page: Control) -> void:
	main_page.visible = page == main_page
	singleplayer_page.visible = page == singleplayer_page
	mp_menu.visible = page == mp_menu
	_layout.call_deferred()


func in_singleplayer_page() -> bool:
	return singleplayer_page.visible


func _cycle_difficulty() -> void:
	Settings.cycle_difficulty()
	update_sp_buttons()


## Map: the types in turn, then Random, then Custom... (a map file), then the first type again.
func cycle_map() -> void:
	if Settings.custom_map:
		Settings.custom_map = null
		Settings.map_type = MapTypeData.first()
	elif Settings.map_type == "random":
		picker.choose(func(m: MapData, _p: String) -> void:
			Settings.custom_map = m
			Settings.custom_village = 0
			update_sp_buttons(),
		func() -> void:
			Settings.map_type = MapTypeData.first()
			update_sp_buttons())
	else:
		Settings.cycle_map_type()
	update_sp_buttons()


## Reads the save folder for Continue's save and its summary, then fills in
## the page: only when the saves may have changed (on opening, when the save
## list closes, after a load failed), never on a settings button.
func refresh_continue() -> void:
	var newest := SaveGame.newest_single_entry()
	continue_path = str(newest.get("path", ""))
	_continue_summary = SaveGame.summary(newest["header"]) if continue_path != "" else ""
	update_sp_buttons()


## Continue (the save found last), Play and the Singleplayer settings as they are now.
func update_sp_buttons() -> void:
	continue_button.visible = continue_path != ""
	continue_label.visible = continue_button.visible
	continue_label.theme_type_variation = &"MutedLabel"  # (red only while it says why a load failed)
	continue_label.text = _continue_summary
	play_button.theme_type_variation = &"TitleMenuButton" if continue_button.visible else &"TitleMenuPrimaryButton"
	difficulty_button.text = "Difficulty: %s" % Settings.difficulty_name()
	var custom := Settings.custom_map
	map_button.text = "Map: %s" % (MapJson.map_name(custom) if custom else Settings.map_type_name())
	village_button.visible = custom != null and custom.villages.size() > 1
	if village_button.visible:
		village_button.text = "Your village: %d of %d" % [Settings.custom_village + 1, custom.villages.size()]
	seed_edit.visible = custom == null


## Free play: the start screen first (docs/ui-design.md §2a), with its bar
## unless the map comes from a file.
func _play() -> void:
	Loading.change_scene(Net.GAME_SCENE, Settings.custom_map == null)


## A scenario or the tutorial (their own start).
func _play_story() -> void:
	get_tree().change_scene_to_file(Net.GAME_SCENE)


## The newest single-player save, autosave or manual (never a co-op save).
func continue_game() -> void:
	if continue_path != "":
		_start_save(continue_path)


func _start_save(path: String) -> void:
	var err := SaveGame.start(path, get_tree())
	if err != "":
		# The save may have gone outside the game: Continue names the save it
		# loads now (or hides), and the red line stays until the page is filled in.
		refresh_continue()
		continue_label.visible = true
		continue_label.text = err if _continue_summary == "" else "%s\n%s" % [err, _continue_summary]
		continue_label.theme_type_variation = &"ReasonLabel"


## The campaign's map, over the whole screen (the title and menu hidden meanwhile).
func open_campaign() -> void:
	title_label.visible = false
	menu.visible = false
	campaign_map.open()


## Scenario `n` of the campaign (docs/scenarios-design.md): its own map, village and story.
func play_scenario(n: int) -> void:
	Settings.scenario_next = n
	_play_story()


## The guided tutorial (docs/tutorial-design.md): its own map and village.
func play_tutorial() -> void:
	Settings.tutorial_next = true
	_play_story()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		if event.is_action(&"confirm"):
			if mp_menu.visible or picker.visible or save_list.visible:
				return
			if in_singleplayer_page():
				if continue_path != "":
					continue_game()
				else:
					_play()
			else:
				show_page(singleplayer_page)
		elif event.is_action(&"ui_cancel"):
			if PopupStack.close_top():  # (the save list, the map picker, their questions)
				get_viewport().set_input_as_handled()
				return
			if mp_menu.visible and Net.is_online():
				Net.leave()
			else:
				show_page(main_page)
