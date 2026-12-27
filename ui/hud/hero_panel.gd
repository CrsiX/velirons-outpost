class_name HeroPanel
extends PanelContainer
## The hero's panel, top left (docs/ui-design.md): her mode in the title, level,
## HP and XP, her equipment (a slot each; a tap opens the armoury there), one
## icon button per mode (the current one framed; Support only in co-op), the
## village she supports, Level up, what she is doing, a hint for the mode,
## training progress and Go to hero. It shows the hero of the village it is
## bound to (bind_village). How each mode is shown is its HeroModeData. The Hud
## places it below the top bar and keeps it apart from the other corner panels.

## A slot was tapped: the armoury for it.
signal armoury_requested(slot: ItemData.Slot)
## A command was refused (the Hud shows a toast).
signal failed(error: String)
## Go to hero: the view moves to her (Hud.go_to_hero).
signal go_to_hero_requested

## Hero.Mode -> its button (keyed, so a new or reordered mode can't pick another's).
var mode_buttons: Dictionary[Hero.Mode, Button] = {}
## ItemData.Slot -> its button.
var slot_buttons: Dictionary[ItemData.Slot, Button] = {}

var _game: Game
var _village: Village
## Seconds until the next refresh while open (HP, status and training change all
## the time).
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
	mode_buttons = {Hero.Mode.PROTECT: %ProtectButton, Hero.Mode.BUILD: %BuildButton, Hero.Mode.EXPLORE: %ExploreButton, Hero.Mode.GATHER: %GatherButton,
		Hero.Mode.TRAIN: %TrainButton, Hero.Mode.REST: %RestButton, Hero.Mode.SUPPORT: %SupportModeButton}
	for mode: Hero.Mode in mode_buttons:
		var b := mode_buttons[mode]
		b.icon = Art.tex(HeroModeData.of(mode).icon)  # (the scene's icons are the editor's preview)
		b.tooltip_text = HeroModeData.of(mode).display_name
		for a: StringName in Hotkeys.HERO_MODES:
			if Hotkeys.HERO_MODES[a] == mode:
				b.tooltip_text += " (%s)" % Hotkeys.key_text(a)
		b.pressed.connect(func() -> void: _do("hero_mode", {"mode": mode}))
	slot_buttons = {ItemData.Slot.WEAPON: %WeaponSlot, ItemData.Slot.ARMOUR: %ArmourSlot, ItemData.Slot.ACCESSORY: %AccessorySlot, ItemData.Slot.MOVEMENT: %MovementSlot}
	for slot: ItemData.Slot in slot_buttons:
		slot_buttons[slot].pressed.connect(func() -> void: armoury_requested.emit(slot))
	close_button.pressed.connect(close)
	support_button.pressed.connect(func() -> void:
		var cur: Village = _village.hero.support_target
		_do("hero_support", {"target": _village.next_other(cur.id if cur else -1)}))
	level_button.pressed.connect(func() -> void: _do("hero_level_up"))
	goto_button.pressed.connect(go_to_hero_requested.emit)
	visibility_changed.connect(refresh)


func bind(game: Game) -> void:
	_game = game


## Shows `v`'s hero (the local player's village). Its buttons' commands always
## go to the player's village (Game.command), whichever village it shows.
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
		_tick = Config.UI_REFRESH
		refresh()


func _do(action: String, args := {}) -> void:
	var r := _game.command(action, args)
	if not r["ok"]:
		failed.emit(str(r["error"]))
	refresh()


func refresh() -> void:
	if not visible or _game == null or _village == null:
		return
	var h := _village.hero
	var stats_words := "Level %d     {hp} %d / %d     {xp} %d" % [h.level + 1, int(h.hp), int(h.max_hp()), h.xp]
	stats.text = IconTokens.bbcode(stats_words, stats.get_theme_font_size("normal_font_size"))
	var top := h.level >= HeroData.instance().max_level - 1
	level_button.rich_text = "Highest level" if top else "Level up to %d  (%d {xp})" % [h.level + 2, h.level_up_cost()]
	level_button.disabled = top or not h.can_level_up() or h.village != _game.player_village
	status.text = "Now: " + h.status_text()
	var md := HeroModeData.of(h.mode)
	mode_icon.texture = Art.tex(md.icon)
	mode_word.text = md.word
	name_label.text = "%s:" % h.display_name()
	for mode: Hero.Mode in mode_buttons:
		var b := mode_buttons[mode]
		b.visible = mode != Hero.Mode.SUPPORT or _game.villages.size() > 1  # (single player: nobody to support)
		UiTheme.style_selected(b, mode == h.mode)
	mode_hint.text = md.hint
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
