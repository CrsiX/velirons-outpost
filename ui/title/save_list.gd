class_name SaveList
extends Dialog
## The saved games (docs/save-design.md §4.3), newest first: name, Autosave
## or Saved, wave, map, difficulty, villages, play time and date; the
## selected one with its map's preview. Load (Use in the lobby), Delete
## (after a confirmation), Cancel / Esc. Saves that can't be loaded are
## listed greyed out with the reason (they can still be deleted). Used by the
## Singleplayer menu (single-player saves), the settings dialog in a game and
## the lobby (co-op saves). Sized to the screen, up to `max_size`, over a dim.

const EntryScene := preload("res://ui/title/save_entry.tscn")

## The largest it gets on a big screen.
@export var max_size := Vector2(1400, 900)

var _entries: Array[Dictionary] = []
var _selected := -1
var _coop := false
## Called with the path when one is chosen; `_on_cancel` if it closes without.
var _callback := Callable()
var _on_cancel := Callable()
## Asked before a choice counts (Leave this game?); empty title: no question.
var _confirm_title := ""
var _confirm_text := ""
## Asks before Delete and before a choice that needs it (bind()).
var _confirm: ConfirmDialog

## The selected save's map, through its fog.
@onready var preview: MapPreview = %Preview
@onready var load_button: Button = %LoadButton
@onready var delete_button: Button = %DeleteButton
@onready var cancel_button: Button = %CancelButton
@onready var _list: VBoxContainer = %List
@onready var _empty_label: Label = %EmptyLabel
@onready var _info: Label = %Info
@onready var _problems: Label = %Problems


func _ready() -> void:
	super()
	load_button.pressed.connect(_choose)
	delete_button.pressed.connect(_ask_delete)
	cancel_button.pressed.connect(close)


## `confirm` asks before Delete and before a choice that needs it.
func bind(confirm: ConfirmDialog) -> void:
	_confirm = confirm


## Shows the saves (`coop`: the co-op ones, else the single-player ones);
## `cb` gets the chosen file's path, `cancelled` runs if it closes without;
## with a `confirm_title`, that (and `confirm_text`) is asked first.
func choose(coop: bool, cb: Callable, cancelled: Callable = Callable(), title_text: String = "Load a game", ok_text: String = "Load", confirm_title: String = "", confirm_text: String = "") -> void:
	_coop = coop
	_confirm_title = confirm_title
	_confirm_text = confirm_text
	_callback = cb
	_on_cancel = cancelled
	title.text = title_text
	load_button.text = ok_text
	refresh()
	open_dialog()
	if not get_tree().process_frame.is_connected(refit):  # (its wrapped labels know their width a frame later)
		get_tree().process_frame.connect(refit, CONNECT_ONE_SHOT)


func close() -> void:
	if not visible:
		return
	var cb := _on_cancel
	_on_cancel = Callable()
	_callback = Callable()
	super()
	if cb.is_valid():
		cb.call()


## Lists the saves again (the first one selected).
func refresh() -> void:
	_entries = SaveGame.list(_coop)
	for c in _list.get_children():
		if c is SaveEntry:
			_list.remove_child(c)
			c.queue_free()
	_empty_label.visible = _entries.is_empty()
	_empty_label.text = ("No saved co-op games yet. The host saves between waves; every game also saves itself after each wave." if _coop
		else "No saved games yet. Save between waves (Settings: Save...); every game also saves itself after each wave.")
	for i in _entries.size():
		var b: SaveEntry = EntryScene.instantiate()
		_list.add_child(b)
		b.set_data(i, _entries[i])
		b.pressed.connect(select.bind(i))
	select(0 if not _entries.is_empty() else -1)


## Shows entry `i`: what it is, and its map.
func select(i: int) -> void:
	_selected = i
	for c in _list.get_children():
		if c is SaveEntry:
			(c as SaveEntry).set_selected((c as SaveEntry).index == i)
	_problems.text = ""
	if i < 0 or i >= _entries.size():
		preview.show_map(null)
		_info.text = ""
		load_button.disabled = true
		delete_button.visible = false
		return
	var e := _entries[i]
	delete_button.visible = true
	if e["error"] != "":
		preview.show_map(null)
		_info.text = str(e["path"]).get_file()
		_problems.text = "It can't be loaded: %s." % str(e["error"]).to_lower()
		load_button.disabled = true
		return
	var r := SaveGame.read(str(e["path"]))
	if r["error"] != "":
		preview.show_map(null)
		_problems.text = "It can't be loaded: %s." % str(r["error"]).to_lower()
		load_button.disabled = true
		return
	var h: Dictionary = r["header"]
	preview.show_map(SaveGame.saved_map(r["body"]), SaveGame.seen(r["body"]))
	preview.labels.clear()
	var names := PackedStringArray()
	var vs: Array = h.get("villages", [])
	for k in vs.size():
		preview.labels[k] = str(vs[k]["name"])
		names.append(str(vs[k]["name"]))
	preview.queue_redraw()
	_info.text = "%s\n%s · %s\n%s\nPlayed %s · saved %s" % [str(h.get("name", "")), "Autosave" if h.get("auto", false) else "Saved",
		SaveGame.summary(h), ", ".join(names), _duration(float(h.get("play_time", 0.0))),
		Time.get_datetime_string_from_unix_time(int(h.get("saved_at", 0)) + _tz_bias(), true)]
	load_button.disabled = false


func selected_path() -> String:
	return str(_entries[_selected]["path"]) if _selected >= 0 and _selected < _entries.size() else ""


## As big as the screen allows, up to `max_size`.
func _fit() -> void:
	custom_minimum_size = room().min(max_size)
	super()


static func _duration(seconds: float) -> String:
	var m := int(seconds) / 60
	return "%d h %02d min" % [m / 60, m % 60] if m >= 60 else "%d min" % m


static func _tz_bias() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func _choose() -> void:
	var p := selected_path()
	if p == "":
		return
	if _confirm_title != "":
		_ask(_confirm_title, _confirm_text, load_button.text, _emit.bind(p))
		return
	_emit(p)


## Closes (`closed` fires, not `_on_cancel`), then gives `p` to the callback
## (in that order, so a callback's own state, such as the title's load error,
## isn't overwritten by a `closed` listener).
func _emit(p: String) -> void:
	var cb := _callback
	_on_cancel = Callable()
	close()
	if cb.is_valid():
		cb.call(p)


func _ask_delete() -> void:
	var p := selected_path()
	if p == "":
		return
	var h: Dictionary = _entries[_selected]["header"]
	_ask("Delete \"%s\"?" % str(h.get("name", p.get_file())), "This can't be undone.", "Delete", func() -> void:
		SaveGame.delete(p)
		refresh())


## Asks `question` under `title_text` (red); `yes` runs on `yes_text`.
func _ask(title_text: String, question: String, yes_text: String, yes: Callable) -> void:
	if _confirm == null:
		yes.call()
		return
	var request := ConfirmRequest.new(title_text, question, yes_text, func() -> void:
		_confirm.close()
		yes.call())
	request.title_color = UiTheme.BAD
	request.danger = true
	_confirm.ask(request)
