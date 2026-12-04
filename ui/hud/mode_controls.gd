class_name ModeControls
extends Control
## While the player places a building or stations a unit (Game.Mode): the hint
## what to tap (centred over the map in landscape, full width under the top bar
## in portrait), a big Cancel in the bottom corner where the thumb is, and on
## touch Build / Cancel under the building shown where it would go, following
## it when the map moves. Only its buttons catch the pointer; the rest of the
## screen is the map's.

## The hint came up (`shown`) or went away: the Hud folds the portrait sheet
## out of the way meanwhile.
signal hint_toggled(shown: bool)

## The bar's distance below the building's spot, and from the screen's edges.
@export var bar_below := 34.0
@export var margin := 10.0
## Cancel from the screen's corner (and from the dock).
@export var corner_margin := 16.0

var _game: Game
var _top := 0.0
var _right := 0.0
var _bottom := 0.0

@onready var hint_panel: PanelContainer = %HintPanel
@onready var hint_label: Label = %HintLabel
@onready var cancel_button: Button = %CancelButton
@onready var place_bar: HBoxContainer = %PlaceBar
@onready var build_button: Button = %BuildButton
@onready var no_button: Button = %NoButton


func _ready() -> void:
	# (shown in the editor; hidden until a mode starts)
	hint_panel.visible = false
	cancel_button.visible = false
	place_bar.visible = false
	Layout.changed.connect(func(_p: bool) -> void: _place_hint.call_deferred())


func bind(game: Game) -> void:
	_game = game
	PopupStack.register(cancel_button, game.cancel_mode)  # (Esc cancels placing or stationing)
	cancel_button.pressed.connect(game.cancel_mode)
	no_button.pressed.connect(game.cancel_mode)
	build_button.pressed.connect(game.confirm_place)


## Shows the hint for placing / stationing, with Cancel (or hides them with "").
func set_hint(text: String) -> void:
	var was := hint_panel.visible
	hint_label.text = text
	hint_panel.visible = text != ""
	cancel_button.visible = text != ""
	_place_hint()
	if hint_panel.visible != was:
		hint_toggled.emit(hint_panel.visible)
	_place_cancel()


## Touch placing: Build (off when `error` says it can't go there) and Cancel
## under the previewed building.
func show_place_confirm(error: String) -> void:
	build_button.disabled = error != ""
	build_button.tooltip_text = error
	place_bar.visible = true
	_place_bar()


func hide_place_confirm() -> void:
	place_bar.visible = false


## Its room: `top` the top bar's height, `right` what the open landscape
## sidebar takes, `bottom` what the portrait sheet takes.
func fit(top: float, right: float, bottom: float) -> void:
	_top = top
	_right = right
	_bottom = bottom
	_place_hint()
	_place_cancel()
	_place_bar()


func _process(_delta: float) -> void:
	if place_bar.visible:
		_place_bar()  # (it follows the building when the map moves)
	if cancel_button.visible:
		_place_cancel()


func _place_hint() -> void:
	hint_panel.offset_top = _top + margin
	var portrait := Layout.portrait
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if portrait else TextServer.AUTOWRAP_OFF
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	if portrait:
		hint_panel.anchor_left = 0.0
		hint_panel.anchor_right = 1.0
		hint_panel.offset_left = margin
		hint_panel.offset_right = -margin
		return
	hint_panel.anchor_left = 0.5
	hint_panel.anchor_right = 0.5
	hint_panel.reset_size()
	var shift := _right / 2.0
	hint_panel.offset_left = -hint_panel.size.x / 2.0 - shift
	hint_panel.offset_right = hint_panel.size.x / 2.0 - shift


func _place_cancel() -> void:
	var s := cancel_button.get_combined_minimum_size()
	var right := size.x - corner_margin - _right
	var bottom := size.y - corner_margin - _bottom
	cancel_button.size = s
	cancel_button.position = Vector2(right - s.x, bottom - s.y)


func _place_bar() -> void:
	if not place_bar.visible or _game == null or _game.pending_tile == Game.NO_TILE:
		return
	var s := place_bar.get_combined_minimum_size()
	var at := (_game.pending_screen_pos() - get_global_rect().position) + Vector2(-s.x / 2.0, bar_below)
	var low := size.y - s.y - margin - _bottom
	place_bar.size = s
	place_bar.position = Vector2(clampf(at.x, margin, size.x - s.x - margin), clampf(at.y, _top + margin, maxf(_top + margin, low)))
