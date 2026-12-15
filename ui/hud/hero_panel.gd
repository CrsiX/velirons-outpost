class_name HeroPanel
extends PanelContainer
## The hero's panel, top left (docs/ui-design.md): her mode in the title, level,
## HP and XP, her equipment (a slot each; a tap opens the armoury there), one
## icon button per mode (the current one framed; Support only in co-op), the
## village she supports, Level up, what she is doing, a hint for the mode,
## training progress and Go to hero. The Hud places it below the top bar and
## keeps it apart from the other corner panels.

## A slot was tapped: the armoury for it.
signal armoury_requested(slot: ItemData.Slot)
## A command was refused (the Hud shows a toast).
signal failed(error: String)
## Go to hero: the view moves to her (Hud.go_to_hero).
signal go_to_hero_requested

## What each mode does (Hero.Mode order), under the status line.
const MODE_HINTS: Array[String] = [
	"Waits in the village centre and fights enemies that come near a gate.",
	"Builds like a builder, at half speed.",
	"Explores like an explorer, with a shorter sight range.",
	"Gathers corpses like a gatherer, 2 at a time.",
	"Passes her XP on to the unit at the Training Grounds (free level-ups). Only useful with Training Grounds and a unit stationed there; otherwise she protects the village.",
	"Walks back to the village centre and rests there, fighting nobody, healing as she idles.",
	"Walks to another village and protects it like at home: its gates, its centre. She keeps her XP and heals there. That village can't give her orders.",
]
## Seconds between refreshes while open (HP, status and training change all the time).
const TICK := 0.25

## One button per mode, in Hero.Mode order.
var mode_buttons: Array[Button] = []
## ItemData.Slot -> its button.
var slot_buttons: Dictionary[ItemData.Slot, Button] = {}

var _game: Game
var _village: Village
var _tick := 0.0

@onready var name_label: Label = %NameLabel
@onready var mode_icon: TextureRect = %ModeIcon
@onready var mode_word: Label = %ModeWord
@onready var close_button: Button = %CloseButton
@onready var stats: RichTextLabel = %Stats
## Her four slots (hidden where there is no equipment).
@onready var equipment: HBoxContainer = %Equipment
@onready var support_button: Button = %SupportButton
@onready var level_button: RichButton = %LevelButton
@onready var status: Label = %Status
@onready var mode_hint: Label = %ModeHint
@onready var train_label: Label = %TrainLabel
@onready var train_bar: ProgressBar = %TrainBar
@onready var goto_button: Button = %GotoButton


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	PopupStack.register(self, close)
	mode_buttons.assign([%ProtectButton, %BuildButton, %ExploreButton, %GatherButton, %TrainButton, %RestButton, %SupportModeButton])
	for i in mode_buttons.size():
		var b := mode_buttons[i]
		b.tooltip_text = Hero.MODE_NAMES[i]
		for a: StringName in Hotkeys.HERO_MODES:
			if Hotkeys.HERO_MODES[a] == i:
				b.tooltip_text += " (%s)" % Hotkeys.key_text(a)
		b.pressed.connect(func() -> void: _do("hero_mode", {"mode": i}))
	slot_buttons = {ItemData.Slot.WEAPON: %WeaponSlot, ItemData.Slot.ARMOUR: %ArmourSlot, ItemData.Slot.ACCESSORY: %AccessorySlot, ItemData.Slot.MOVEMENT: %MovementSlot}
	for slot: ItemData.Slot in slot_buttons:
		slot_buttons[slot].pressed.connect(func() -> void: armoury_requested.emit(slot))
	close_button.pressed.connect(close)
	support_button.pressed.connect(func() -> void:
		var cur: Village = _game.hero.support_target
		_do("hero_support", {"target": _game.player_village.next_other(cur.id if cur else -1)}))
	level_button.pressed.connect(func() -> void: _do("hero_level_up"))
	goto_button.pressed.connect(go_to_hero_requested.emit)
	visibility_changed.connect(refresh)


func bind(game: Game) -> void:
	_game = game


## Shows `v`'s hero (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		_village.hero.changed.disconnect(refresh)
		_village.armoury.changed.disconnect(refresh)
	_village = v
	v.hero.changed.connect(refresh)
	v.armoury.changed.connect(refresh)
	refresh()


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0 and visible:
		_tick = TICK
		refresh()


func _do(action: String, args := {}) -> void:
	var r := _game.command(action, args)
	if not r["ok"]:
		failed.emit(str(r["error"]))
	refresh()


func refresh() -> void:
	if not visible or _game == null:
		return
	var h: Hero = _game.hero
	stats.text = IconTokens.bbcode("Level %d     {hp} %d / %d     {xp} %d" % [h.level + 1, int(h.hp), int(h.max_hp), h.xp], 17)
	var top := h.level >= HeroData.instance().max_level - 1
	level_button.rich_text = "Highest level" if top else "Level up to %d  (%d {xp})" % [h.level + 2, h.level_up_cost()]
	level_button.disabled = top or not h.can_level_up() or h.village != _game.player_village
	status.text = "Now: " + h.status_text()
	mode_icon.texture = Art.tex(Hero.MODE_ICONS[h.mode])
	mode_word.text = Hero.MODE_WORDS[h.mode]
	name_label.text = "%s:" % h.display_name()
	for i in mode_buttons.size():
		var b := mode_buttons[i]
		b.visible = i != Hero.Mode.SUPPORT or _game.villages.size() > 1  # (single player: nobody to support)
		UiTheme.style_selected(b, i == h.mode)
	mode_hint.text = MODE_HINTS[h.mode]
	equipment.visible = _game.items_enabled()
	for slot: ItemData.Slot in slot_buttons:
		var sb := slot_buttons[slot]
		var id := h.worn(slot)
		sb.icon = Art.tex(Config.item_icon(id))
		sb.tooltip_text = "%s: %s (tap to change)" % [Config.ITEM_SLOT_NAMES[slot], ItemData.find(id).display_name]
	support_button.visible = h.mode == Hero.Mode.SUPPORT
	if h.support_target:
		support_button.text = "Support: %s   (tap to change)" % Hud.village_text(_game, h.support_target.id)
	var g := h.ready_grounds()
	var u: MilitaryUnit = g.trainable_unit() if g else null
	train_label.visible = h.mode == Hero.Mode.TRAIN
	train_bar.visible = h.mode == Hero.Mode.TRAIN and u != null
	if h.mode == Hero.Mode.TRAIN:
		if u == null:
			train_label.text = "No unit ready at any Training Grounds: protecting instead."
		else:
			train_label.text = "%s level %d -> %d: %d / %d XP needed. Hero has %d XP to give." % [u.display_name(), u.level + 1, u.level + 2, int(u.train_xp), int(u.train_xp_needed()), h.xp]
			if h.train_pause > 0.0:
				train_label.text += "\nLevel up! Training goes on in %d s: change her mode now to keep her XP." % ceili(h.train_pause)
			train_bar.max_value = u.train_xp_needed()
			train_bar.value = u.train_xp
