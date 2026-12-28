class_name PeoplePanel
extends PanelContainer
## The villager list (the people button in the top bar, V; docs/ui-design.md):
## every villager by role with what they are doing, View and Retire, and
## "Rebuild all huts" at the top while huts lie destroyed. The Hud places it
## below the top bar (fit) and keeps it apart from the other corner panels.

## A command was refused (the Hud shows a toast).
signal failed(error: String)
## Someone retired (the Hud shows a toast).
signal retired(who: String)

const RowScene := preload("res://ui/hud/person_row.tscn")

## The list's height: the room below the top bar less this (the panel's own head
## and the rebuild button), between these two.
@export var chrome_height := 110.0
@export var min_list_height := 120.0
@export var max_list_height := 460.0

## Civilian -> their row.
var rows: Dictionary[Civilian, PersonRow] = {}

var _game: Game
var _village: Village
var _confirm: ConfirmDialog
## The villagers the rows were made for (instance ids); rebuilt when it changes.
var _signature := ""
## Seconds until the next refresh while open (what they do and their HP change
## all the time).
var _tick := 0.0

@onready var title: Label = %Title
@onready var close_button: Button = %CloseButton
@onready var rebuild_huts_button: RichButton = %RebuildHutsButton
@onready var scroll: ScrollContainer = %Scroll
@onready var list: VBoxContainer = %List
@onready var empty_label: Label = %Empty


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	PopupStack.register(self, close)
	close_button.pressed.connect(close)
	rebuild_huts_button.pressed.connect(_rebuild_huts)
	visibility_changed.connect(func() -> void:
		_signature = ""
		refresh())


## `confirm` asks before someone retires.
func bind(game: Game, confirm: ConfirmDialog) -> void:
	_game = game
	_confirm = confirm


## Shows `v`'s villagers (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		for sig in [_village.population.changed, _village.construction.changed, _village.economy.changed]:
			sig.disconnect(refresh)
	_village = v
	for sig in [v.population.changed, v.construction.changed, v.economy.changed]:
		sig.connect(refresh)
	_signature = ""
	refresh()


func close() -> void:
	visible = false


## Below the top bar (`top`), the list as tall as `room` (the screen's height
## left below the top bar) allows.
func fit(top: float, room: float) -> void:
	offset_top = top
	scroll.custom_minimum_size.y = clampf(room - chrome_height, min_list_height, max_list_height)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0 and visible:
		_tick = Config.UI_REFRESH
		refresh()


## Villagers of the village shown, by role (CivilianData.order) and number.
func people() -> Array[Civilian]:
	var out: Array[Civilian] = _village.population.civilians.filter(func(c: Civilian) -> bool: return is_instance_valid(c) and not c.dead)
	out.sort_custom(func(a: Civilian, b: Civilian) -> bool:
		var ra := CivilianData.find(a.role).order
		var rb := CivilianData.find(b.role).order
		return ra < rb if ra != rb else a.uid < b.uid)
	return out


func refresh() -> void:
	if not visible or _village == null:
		return
	var people_now := people()
	title.text = "Villagers  %d / %d" % [people_now.size(), _village.population.cap()]
	var ruined := _village.construction.ruined_huts()
	rebuild_huts_button.visible = not ruined.is_empty()
	if not ruined.is_empty():
		var each := Hut.rebuild_cost()
		var all := Cost.make(each.gold * ruined.size(), each.food * ruined.size(), each.materials * ruined.size())
		rebuild_huts_button.rich_text = "Rebuild all huts (%d)  (%s)" % [ruined.size(), all.icons()]
		rebuild_huts_button.disabled = not _village.economy.can_afford_cost(each)
	var sig := ",".join(people_now.map(func(c: Civilian) -> String: return str(c.get_instance_id())))
	if sig != _signature:
		_signature = sig
		rows.clear()
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		for c in people_now:
			var row: PersonRow = RowScene.instantiate()
			list.add_child(row)
			row.set_data(c)
			row.view_requested.connect(go_to_person)
			row.retire_requested.connect(ask_retire)
			rows[c] = row
		empty_label.visible = people_now.is_empty()
	for c: Civilian in rows:
		rows[c].refresh()


## Moves the camera to a villager (at home: the village centre).
func go_to_person(c: Civilian) -> void:
	if not is_instance_valid(c):
		return
	_game.events.debug("camera: go to %s" % c.label())
	_game.camera.focus(Iso.tile_to_world(c.village.center) if c.at_home else c.position)


## A villager leaves for good, freeing its hut: ask first.
func ask_retire(c: Civilian) -> void:
	if not is_instance_valid(c) or c.dead:
		return
	var err := _village.population.retire_error(c)
	if err != "":
		failed.emit(err)
		return
	var who := c.label().capitalize()
	var question := (
			"%s will leave the village for good, and their hut is free for a new villager. This can't be undone."
			% who
	)
	var request := ConfirmRequest.new(
			"Retire %s?" % c.label(), question, "Retire %s" % c.label(), _retire.bind(c.nid, who))
	request.danger = true
	_confirm.ask(request)


## The retire question's yes: the confirm button waits for the answer, which
## closes it (or, refused, says why). Takes the villager's id and name, as it
## may be gone by the time a co-op host answers.
func _retire(nid: int, who: String) -> void:
	var request := _confirm.request
	_game.command("retire_villager", {"civilian": nid}, func(r: Dictionary) -> void:
		_confirm.answered(request, r["ok"])
		if r["ok"]:
			retired.emit(who)
		else:
			failed.emit(str(r["error"]))
		refresh())


func _rebuild_huts() -> void:
	_game.command("rebuild_all_huts", {}, func(r: Dictionary) -> void:
		if not r["ok"]:
			failed.emit(str(r["error"]))
		elif int(r.get("left", 0)) > 0:
			failed.emit("Not enough building material for %d more" % int(r["left"]))
		refresh())
