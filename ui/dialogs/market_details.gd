class_name MarketDetails
extends VBoxContainer
## The market dialog's details of the selected tile (docs/market-design.md
## §11): its art, name and kind, what it is, in co-op the asking price for an
## item to sell (its steps and the guild's price), a muted note, and at the
## bottom why the first button can't be pressed and the buttons (at most two:
## `buttons`). Filled from MarketDialog.details.

## Button `i` was pressed (the dialog runs the spec's action).
signal action_pressed(i: int)
## A step of the asking price was pressed (`by` gold), or the guild's price.
signal price_stepped(by: int)
signal guild_price_pressed

## The details' buttons, in order (the first is the bigger one).
var buttons: Array[RichButton] = []

@onready var art: TextureRect = %Art
@onready var name_label: Label = %Name
@onready var sub_label: Label = %Sub
@onready var desc_label: Label = %Desc
## The asking price's part (co-op, an item to sell).
@onready var price_box: VBoxContainer = %PriceBox
@onready var price_label: Label = %Price
@onready var price_row: HBoxContainer = %PriceRow
@onready var guild_price_button: Button = %GuildPrice
@onready var note_label: Label = %Note
@onready var reason_label: Label = %Reason


func _ready() -> void:
	buttons.assign([%Action, %Action2])
	for i in buttons.size():
		buttons[i].pressed.connect(func() -> void: action_pressed.emit(i))
	for step: int in Config.MARKET["price_steps"]:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = &"SmallButton"
		b.text = "%+d" % step
		b.custom_minimum_size = guild_price_button.custom_minimum_size
		b.pressed.connect(func() -> void: price_stepped.emit(step))
		price_row.add_child(b)
		price_row.move_child(b, guild_price_button.get_index())
	guild_price_button.pressed.connect(guild_price_pressed.emit)


## Shows `spec` (MarketDialog.details) at width `w`; `price` is the asking
## price being set (shown when the spec asks for it).
func set_data(spec: Dictionary, price: int, w: float) -> void:
	var a := str(spec["art"])
	art.visible = a != ""
	if a != "":
		art.texture = Art.tex(a)
	var names_w := w - art.custom_minimum_size.x - float((art.get_parent() as BoxContainer).get_theme_constant("separation"))
	_text(name_label, str(spec["name"]), names_w)
	_text(sub_label, str(spec["sub"]), names_w)
	sub_label.visible = str(spec["sub"]) != ""
	_text(desc_label, str(spec["desc"]), w)
	price_box.visible = bool(spec["price"])
	price_label.text = str(price)
	_text(note_label, str(spec["note"]).strip_edges(), w)
	note_label.visible = str(spec["note"]) != ""
	var why := ""
	var specs: Array = spec["buttons"]
	for i in buttons.size():
		var b := buttons[i]
		b.visible = i < specs.size()
		if not b.visible:
			continue
		var bs: Dictionary = specs[i]
		if b.rich_text != str(bs["text"]):
			b.rich_text = str(bs["text"])
		match str(bs["style"]):
			"primary":
				b.theme_type_variation = &"PrimaryButton"
			"good":
				b.theme_type_variation = &"GoodButton"
			_:
				b.theme_type_variation = &""
		b.disabled = bool(bs["disabled"])
		b.tooltip_text = str(bs["why"])
		if why == "" and bool(bs["disabled"]):
			why = str(bs["why"])
	_text(reason_label, why, w)
	reason_label.visible = why != ""


## A wrapping label's words and width.
static func _text(l: Label, t: String, w: float) -> void:
	if l.text != t:
		l.text = t
	l.custom_minimum_size.x = w
