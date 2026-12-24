class_name ArmouryDialog
extends Dialog
## The armoury (docs/items-design.md §3, docs/ui-design.md §7.1): one of the
## hero's slots at a time (a tab each, and one for the relics), what she
## wears there and the armoury's items for it, a row each (ArmouryRow) with
## Put on / Take off and *Sell...*. The Relics tab lists the village-wide and
## map-wide relics the village has. Opened from the hero panel's slot buttons
## and the market dialog's "..."; it follows her and the armoury while open.

## A command was refused (the Hud shows a toast).
signal failed(error: String)
## *Sell...* on `id`: the Hud opens the market dialog on it.
signal sell_requested(id: StringName)

const RowScene := preload("res://ui/hud/armoury_row.tscn")
## Seconds between refreshes while open (whether she can change now).
const TICK := 0.25
## The Relics tab, beside one per ItemData.Slot.
const RELICS_TAB := -1

## The content's width at most; less on a narrow screen.
@export var max_width := 480.0
## The list's height: the screen's height less this, between these two.
@export var chrome_height := 300.0
@export var min_list_height := 160.0
@export var max_list_height := 460.0

## The tab shown: an ItemData.Slot, or RELICS_TAB.
var slot: int = ItemData.Slot.WEAPON
## ItemData.Slot (or RELICS_TAB) -> its tab button.
var tabs: Dictionary[int, Button] = {}

var _game: Game
var _village: Village
var _shown := ""  # what the list was built from (_state)
var _tick := 0.0

@onready var status_label: Label = %Status
@onready var scroll: ScrollContainer = %Scroll
@onready var list: VBoxContainer = %List


func _ready() -> void:
	super()
	tabs = {ItemData.Slot.WEAPON: %WeaponTab, ItemData.Slot.ARMOUR: %ArmourTab, ItemData.Slot.ACCESSORY: %AccessoryTab, ItemData.Slot.MOVEMENT: %MovementTab, RELICS_TAB: %RelicsTab}
	for s: int in tabs:
		var b := tabs[s]
		b.text = Config.ITEM_SLOT_NAMES[s] if s != RELICS_TAB else "Relics"
		b.pressed.connect(open.bind(s))


func bind(game: Game) -> void:
	_game = game


## Shows `v`'s hero and armoury (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		_village.hero.changed.disconnect(refresh)
		_village.armoury.changed.disconnect(refresh)
	_village = v
	v.hero.changed.connect(refresh)
	v.armoury.changed.connect(refresh)
	close()


## Opens it on `p_slot` (an ItemData.Slot, or RELICS_TAB).
func open(p_slot: int) -> void:
	slot = p_slot
	_shown = ""
	open_dialog()
	refresh()


func close() -> void:
	_shown = ""
	super()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0 and visible:
		_tick = TICK
		refresh()


## Why `id` can't be sold from the armoury now (no working market, no trader...), or "".
func sell_error(id: StringName) -> String:
	var why := MarketDialog.open_error(_village)
	if why != "":
		return why
	return _village.market().sell_item_error(id, 0)


## The status line, and the list again when what it shows changed.
func refresh() -> void:
	if not visible or _village == null:
		return
	var h: Hero = _village.hero
	var arm := _village.armoury
	var err := h.swap_error()
	status_label.text = "Armoury: %d / %d items and relics.  %s" % [arm.count(), arm.cap(), err if err != "" else "She can change now."]
	var state := "|".join([str(slot), str(h.equipped), str(arm.items), str(_village.relics), err, sell_error(&"")])
	if state == _shown:
		return
	_shown = state
	for s: int in tabs:
		UiTheme.style_selected(tabs[s], s == slot)
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if slot == RELICS_TAB:
		_relics()
	else:
		_items(h, arm, err)
	refit()


func _items(h: Hero, arm: Armoury, err: String) -> void:
	var slot_now := slot as ItemData.Slot
	_heading("Wearing")
	var take_off := ""
	if h.equipped.has(slot_now):
		take_off = "Take off" if not arm.full() else "Take off (the armoury is full)"
	var worn := _row("Worn_", h.worn(slot_now), 1, take_off, err != "" or arm.full(), err, false)
	worn.action_pressed.connect(func(_id: StringName) -> void: _command("unequip", {"slot": slot_now}))
	_heading("In the armoury")
	var items := arm.for_slot(slot_now)
	if items.is_empty():
		_note("Nothing for this slot yet.", &"MutedLabel")
	var seen := {}
	for id in items:
		if seen.has(id):
			continue  # (copies: one row, its count in the name)
		seen[id] = true
		var row := _row("Item_", id, items.count(id), "Put on", err != "", err, true)
		row.action_pressed.connect(func(item: StringName) -> void: _command("equip", {"item": String(item)}))


## The village-wide and map-wide relics the village has (a duplicate: its
## count, doing nothing more).
func _relics() -> void:
	for reach: RelicData.Reach in [RelicData.Reach.VILLAGE, RelicData.Reach.MAP]:
		_heading("Village-wide: for the village" if reach == RelicData.Reach.VILLAGE else "Map-wide: for everyone")
		var seen := {}
		for id in _village.relics:
			if seen.has(id) or Relics.reach(id) != reach:
				continue
			seen[id] = true
			_row("Relic_", id, _village.relics.count(id), "", false, "", true)
		if seen.is_empty():
			_note("None yet.", &"MutedLabel")
	_note("A relic works just by being here; a second of the same does nothing more.", &"SmallMutedLabel")


## A row named `section` + `id` (Worn_, Item_ or Relic_: the worn item and a
## copy of it in the armoury are both shown, so the section keeps names unique).
func _row(section: String, id: StringName, copies: int, action: String, off: bool, why: String, sell: bool) -> ArmouryRow:
	var row: ArmouryRow = RowScene.instantiate()
	row.name = section + String(id)
	list.add_child(row)
	row.set_data(id, copies, action, off, why, sell, sell_error(id) if sell else "")
	row.sell_pressed.connect(func(item: StringName) -> void:
		close()
		sell_requested.emit(item))
	return row


func _heading(text: String) -> void:
	var l := Label.new()
	l.theme_type_variation = &"SubheadingLabel"
	l.text = text
	list.add_child(l)


func _note(text: String, variation: StringName) -> void:
	var l := Label.new()
	l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = text
	list.add_child(l)


func _command(type: String, args: Dictionary) -> void:
	var r := _game.command(type, args)
	if not r["ok"]:
		failed.emit(str(r["error"]))
	refresh()


## The content as wide as the screen allows (at most max_width), the list as
## tall; then sized and centred.
func _fit() -> void:
	var area := get_parent_area_size()
	var w := minf(max_width, area.x - 4.0)
	status_label.custom_minimum_size.x = w
	scroll.custom_minimum_size = Vector2(w + 12.0, clampf(area.y - chrome_height, min_list_height, max_list_height))
	for c in list.get_children():
		if c is ArmouryRow:
			(c as ArmouryRow).set_width(w - 58.0)
		elif c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
			(c as Label).custom_minimum_size.x = w
	super()
