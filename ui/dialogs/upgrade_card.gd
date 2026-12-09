class_name UpgradeCard
extends OrientationBox
## One card of the upgrade dialog (UpgradeDialog): an upgrade option of a
## military unit, its name, picture, facts, the buy button with its price, "?"
## for the library, and a level-up's training bar. In landscape the picture is
## above the facts and a rule left of the card divides it from the one before;
## in portrait the picture is beside the facts and the rule is above.

## The buy button or the picture was pressed: `to` is the specialisation, ""
## the level-up.
signal picked(to: StringName)
## "?" was pressed.
signal help_requested

## Between the numbers on a portrait card's one line: a middle dot.
const FACT_GAP := "  ·  "

## A landscape card's width at least.
@export var card_width := 200.0
## The picture's side in landscape and in portrait.
@export var picture_side := 128.0
@export var picture_side_portrait := 96.0
## Between a portrait card's picture and its facts (the facts' room).
@export var picture_gap := 12.0

## The kind it upgrades to (the unit's own kind for the level-up).
var to: StringName = &""
## Not reached yet (shown greyed out under a lock).
var locked := false
var level_up := false
var cost: Cost = Cost.new()

## The card without its rule (what the dialog sizes the same for all).
@onready var content: OrientationBox = %Content
@onready var buy: RichButton = %Buy
@onready var picture: Button = %Picture
@onready var help: Button = %Help
## The level-up's training; hidden when there is none.
@onready var bar: ProgressBar = %Bar
@onready var _name_label: Label = %NameLabel
@onready var _art: TextureRect = %Art
@onready var _lock: TextureRect = %Lock
@onready var _lines: RichTextLabel = %Lines
@onready var _bar_slot: Control = %BarSlot
@onready var _v_rule: Control = %VRule
@onready var _h_rule: Control = %HRule


func _ready() -> void:
	super()
	buy.pressed.connect(_on_pick)
	picture.pressed.connect(_on_pick)
	help.pressed.connect(help_requested.emit)


## Shows option `opt` of `unit` (UpgradeDialog.facts); `factor` the game's
## upkeep factor; `first`: no rule before it; `width`: a portrait card's width.
func set_data(unit: MilitaryUnit, opt: Dictionary, factor: float, first: bool, width: float) -> void:
	var portrait := Layout.portrait
	to = opt["to"]
	locked = opt.get("locked", false)
	level_up = to == unit.kind
	cost = opt["cost"]
	_v_rule.visible = not first and not portrait
	_h_rule.visible = not first and portrait
	var nm := MilitaryData.find(to).display_name
	_name_label.text = nm
	var side := picture_side_portrait if portrait else picture_side
	picture.custom_minimum_size = Vector2(side, side)
	picture.tooltip_text = nm
	_art.texture = Art.tex("unit_card_" + to)
	_lock.visible = locked
	var f := UpgradeDialog.facts(unit.kind, unit.level, opt, factor)
	var lines: Array[String] = []
	if portrait:
		lines = _number_lines(f, width - side - picture_gap)
		lines.append_array(f["desc"])
	else:
		lines = UpgradeDialog.fact_lines(f)
	var size_px := _lines.get_theme_font_size("normal_font_size")
	var shown := PackedStringArray()
	for t in lines:
		shown.append(IconTokens.bbcode(t, size_px))
	_lines.text = "\n".join(shown)
	content.custom_minimum_size = Vector2(0.0 if portrait else card_width, 0.0)
	if not level_up and not locked:
		buy.theme_type_variation = &"PrimaryButton"
	buy.rich_text = UpgradeDialog.price_text(opt, level_up)
	help.tooltip_text = "%s in the library" % nm
	var training := level_up and unit.train_xp > 0.0
	bar.visible = training
	_bar_slot.visible = not training and not portrait  # (the buttons stay in line)
	if training:
		bar.value = unit.trained_share()
		bar.tooltip_text = "%d%% trained" % floori(100.0 * unit.trained_share())
	var grey := Color(0.55, 0.55, 0.55) if locked or not unit.is_available() else Color.WHITE
	for c: CanvasItem in [_name_label, picture, _lines]:
		c.modulate = grey


## The buttons for the unit's state: `ok` the unit can be upgraded now,
## `afford` the village can pay. A price it can't pay is red.
func set_state(ok: bool, afford: bool) -> void:
	var on := ok and not locked and afford
	buy.disabled = not on
	picture.disabled = not on
	buy.set_bad(not locked and not afford)


func _on_pick() -> void:
	picked.emit(&"" if level_up else to)


## A portrait card's numbers: on one line if they fit in `width`, else the
## food on a line of its own.
func _number_lines(f: Dictionary, width: float) -> Array[String]:
	var stats := FACT_GAP.join(f["stats"])
	var out: Array[String] = []
	if f["food"] == "":
		out.append(stats)
	elif _text_width(stats + FACT_GAP + f["food"]) <= width:
		out.append(stats + FACT_GAP + f["food"])
	else:
		out.append_array([stats, f["food"]])
	return out


## How wide `text` (icon tokens drawn as icons) is in the facts' font.
func _text_width(text: String) -> float:
	var font := _lines.get_theme_font("normal_font")
	var size_px := _lines.get_theme_font_size("normal_font_size")
	var px := int(size_px * 1.15)
	var w := 0.0
	var words := text
	for tok: String in IconTokens.ART:
		var n := words.count(tok)
		w += n * (int(px * float(IconTokens.SCALE.get(tok, 1.0))) + 2)
		words = words.replace(tok, "")
	return w + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
