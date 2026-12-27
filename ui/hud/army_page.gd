class_name ArmyPage
extends DockPage
## The dock's Army tab: the units in stock first (the reserve, a card each,
## ReserveCard; units downed away from the barracks greyed out with their
## countdown), the picked card's unit with *Upgrade selected* and, in co-op,
## *Send...*; then an entry per unit kind to recruit (MilitaryData.recruitable),
## hidden while locked.

## A reserve card was pressed (the Dock follows it: a tap or a drag).
signal card_down(unit: MilitaryUnit)
## The unit whose card is held left the reserve (the Dock ends the press).
signal held_left
## *Upgrade selected* (the Hud opens the upgrade dialog).
signal upgrade_requested(unit: MilitaryUnit)
## *Send...* (the Hud opens the send-unit dialog).
signal send_requested(unit: MilitaryUnit)

const CardScene := preload("res://ui/hud/reserve_card.tscn")

## The reserve card picked (a tap), or null.
var selected_unit: MilitaryUnit
## The unit whose card is being pressed or dragged: the cards are not rebuilt
## meanwhile (that would free the card under the finger).
var held: MilitaryUnit
## The cards shown, in order.
var cards: Array[ReserveCard] = []
## Kind -> its entry.
var entries: Dictionary[StringName, DockEntry] = {}
## Kind -> its entry's Recruit button.
var recruit_buttons: Dictionary[StringName, RichButton] = {}

var _signature := ""
## Seconds until the next refresh while units lie downed (their countdowns).
var _tick := 0.0

@onready var reserve_label: Label = %ReserveLabel
@onready var reserve_grid: GridContainer = %ReserveGrid
@onready var info: RichTextLabel = %Info
@onready var upgrade_button: RichButton = %Upgrade
@onready var send_button: Button = %Send
@onready var grid: GridContainer = %Grid


func _ready() -> void:
	upgrade_button.pressed.connect(func() -> void:
		if selected_unit:
			upgrade_requested.emit(selected_unit))
	send_button.pressed.connect(func() -> void:
		if selected_unit:
			send_requested.emit(selected_unit))


func set_columns(n: int) -> void:
	grid.columns = n


func set_reserve_columns(n: int) -> void:
	reserve_grid.columns = n


func bind_village(v: Village) -> void:
	selected_unit = null
	_signature = ""
	super(v)


## The cards made again even if the reserve looks the same.
func rebuild_cards() -> void:
	_signature = ""
	refresh()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0 and village != null:
		_tick = Config.UI_REFRESH
		if not village.army.downed().is_empty():
			refresh()  # (downed countdowns)


func _build() -> void:
	for kind in MilitaryData.recruitable():
		var md := MilitaryData.find(kind)
		var eats := md.upkeep_at(0) * MilitaryUnit.upkeep_factor(game) * 60.0
		var desc := md.description + (" Eats %.1f food a minute." % eats if eats > 0.0 else "")
		var e := _entry(grid)
		e.set_data(Art.tex("unit_" + String(kind)), md.display_name, desc, "Recruit  (%s)" % md.cost.icons())
		e.pressed.connect(_recruit.bind(kind))
		entries[kind] = e
		recruit_buttons[kind] = e.button


func _refresh() -> void:
	_refresh_reserve()
	for kind: StringName in entries:
		var cost := village.recruit_cost(kind)  # (cheaper base units)
		var b := recruit_buttons[kind]
		b.rich_text = "Recruit  (%s)" % cost.icons()
		b.disabled = not village.economy.can_afford_cost(cost)
		entries[kind].visible = game.available(kind)


func _refresh_reserve() -> void:
	var army := village.army
	var reserve := army.reserve()
	if selected_unit and not reserve.has(selected_unit):
		selected_unit = null
	if held and not reserve.has(held):
		held_left.emit()
	reserve_label.text = "Reserve: %d   Walking: %d   On duty: %d\nDrag a unit onto a tower or the training grounds, or tap it and then tap the building. Units walk there, and walk back when withdrawn." % [reserve.size(), army.walking().size(), army.stationed().size()]
	upgrade_button.visible = selected_unit != null
	send_button.visible = selected_unit != null and game.villages.size() > 1
	info.visible = selected_unit != null
	if selected_unit:
		var opts := selected_unit.upgrade_options()
		upgrade_button.disabled = opts.is_empty()
		upgrade_button.rich_text = "Selected %s is max level" % selected_unit.display_name().to_lower() if opts.is_empty() else ("Upgrade selected..." if opts.size() > 1 else "Upgrade selected  (%s)" % (opts[0]["cost"] as Cost).icons())
		var lines: Array[String] = ["%s, level %d: {hp} %d / %d" % [selected_unit.display_name(), selected_unit.level + 1, ceili(selected_unit.hp), ceili(selected_unit.max_hp())]]
		lines.append_array(selected_unit.behavior.info_lines(selected_unit))
		lines.append_array(selected_unit.food_lines())
		info.text = IconTokens.bbcode("\n".join(lines), info.get_theme_font_size("normal_font_size"))
	# Units downed away from barracks come back here: shown greyed, with a countdown.
	var shown: Array[MilitaryUnit] = reserve.duplicate()
	for u in army.downed():
		if not u.revive_at_post:
			shown.append(u)
	# Only rebuild the cards when the reserve really changed, and never while a
	# card is being pressed or dragged.
	var parts := shown.map(func(u: MilitaryUnit) -> String:
		return "%d:%s:%d:%d:%d" % [u.nid, u.kind, u.level, ceili(u.hp), ceili(u.revive_left)])
	var sig := "%s|%d" % [",".join(parts), game.id_of(selected_unit)]
	if sig == _signature or held != null:
		return
	_signature = sig
	cards.clear()
	for c in reserve_grid.get_children():
		reserve_grid.remove_child(c)
		c.queue_free()
	for u in shown:
		var card: ReserveCard = CardScene.instantiate()
		reserve_grid.add_child(card)
		card.set_data(u, u == selected_unit)
		card.pressed_down.connect(func(unit: MilitaryUnit) -> void: card_down.emit(unit))
		cards.append(card)


func _recruit(kind: StringName) -> void:
	var r := game.command("recruit_unit", {"kind": String(kind)})
	if not r["ok"]:
		failed.emit(str(r["error"]))
