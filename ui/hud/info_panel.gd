class_name InfoPanel
extends PanelContainer
## What is selected (a building, a unit, a map object; docs/ui-design.md): its
## name, its lines (icon tokens drawn as icons) and its actions. Bottom left in
## landscape, across the bottom in portrait, above the bottom sheet; it grows
## upwards and its body scrolls once it would reach the top bar. The game hands
## it the selection's info (Game.building_info / unit_info) through Hud.show_info.

## The panel was placed anew (the Hud keeps the log above it).
signal placed

const RichButtonScene := preload("res://ui/common/rich_button.tscn")

## Width in landscape (portrait: the screen's width less the margins).
@export var landscape_width := 360.0
## From the screen's edges (and the top bar, the bottom sheet).
@export var margin := 10.0
## The body is never shorter than this, even on a very short screen.
@export var min_body_height := 60.0
@export var action_height := 50.0

var _game: Game
## What the panel shows now (title, lines, actions): unchanged info keeps its
## buttons alive, so a press isn't interrupted by the refresh.
var _signature := ""
var _top := 0.0
var _bottom := 0.0

@onready var title: Label = %Title
@onready var close_button: Button = %CloseButton
@onready var scroll: ScrollContainer = %Scroll
@onready var body: VBoxContainer = %Body
@onready var lines: VBoxContainer = %Lines
@onready var actions: HFlowContainer = %Actions


func _ready() -> void:
	visible = false  # (shown in the editor, with a sample line and action; closed until something is selected)
	scroll.get_v_scroll_bar().theme_type_variation = &"SlimVScrollBar"  # (the scroll container's own bar)
	PopupStack.register(self, close)
	close_button.pressed.connect(close)
	visibility_changed.connect(func() -> void:
		if not visible:
			_signature = ""
		placed.emit())
	Layout.changed.connect(func(_p: bool) -> void: _place.call_deferred())


func bind(game: Game) -> void:
	_game = game


## The player closes it: nothing is selected any more.
func close() -> void:
	_game.deselect()


## Shows `data` (`title`, `lines`, `actions`: [{label, action, disabled}]).
func show_info(data: Dictionary) -> void:
	var sig := str(data["title"]) + "|" + "|".join(data["lines"])
	for a in data["actions"]:
		sig += "|%s:%s" % [a["label"], a.get("disabled", false)]
	visible = true
	if sig == _signature:
		return
	_signature = sig
	title.text = data["title"]
	for c in lines.get_children():
		lines.remove_child(c)
		c.queue_free()
	for line: String in data["lines"]:
		_add_line(line)
	for c in actions.get_children():
		actions.remove_child(c)
		c.queue_free()
	for a: Dictionary in data["actions"]:
		var b: RichButton = RichButtonScene.instantiate()
		b.custom_minimum_size = Vector2(0, action_height)
		actions.add_child(b)
		b.rich_text = a["label"]
		b.disabled = a.get("disabled", false)
		var cb: Callable = a["action"]
		b.pressed.connect(func() -> void:
			cb.call()
			reshow())
	_place.call_deferred()


## Hides it (the selection went away); show_info shows it again.
func hide_info() -> void:
	visible = false


## Shows the selection's info again at once (after an action changed it).
func reshow() -> void:
	_signature = ""
	if _game.selected_unit:
		show_info(_game.unit_info(_game.selected_unit))
	elif _game.selected:
		show_info(_game.building_info(_game.selected))


## Its room: `top` the top bar's height, `bottom` what the dock takes at the
## bottom of the screen (the portrait sheet's height, else 0).
func fit(top: float, bottom: float) -> void:
	_top = top
	_bottom = bottom
	_place()


## A line; with icon tokens a rich-text label draws them.
func _add_line(text: String) -> void:
	if not "{" in text:
		var l := Label.new()
		l.theme_type_variation = &"BodyLabel"
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text = text
		lines.add_child(l)
		return
	var rt := RichTextLabel.new()
	rt.theme_type_variation = &"IconText"
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(rt)  # (the icons' size follows its font size: a theme lookup)
	rt.text = IconTokens.bbcode(text, rt.get_theme_font_size("normal_font_size"))


## Bottom edge `margin` above the screen's bottom (portrait: above the sheet),
## growing upwards; the body scrolls once the panel would reach the top bar.
func _place() -> void:
	var portrait := Layout.portrait
	anchor_right = 1.0 if portrait else 0.0
	offset_left = margin
	offset_right = -margin if portrait else margin + landscape_width
	custom_minimum_size = Vector2.ZERO if portrait else Vector2(landscape_width, 0)
	var parent := get_parent_control()
	if parent == null:
		return
	var bottom := -margin - _bottom
	var content := body.get_combined_minimum_size()
	var room := parent.size.y - _top - 2.0 * margin + bottom - (get_combined_minimum_size().y - scroll.custom_minimum_size.y)
	var h_room := clampf(content.y, min_body_height, maxf(room, min_body_height))
	scroll.custom_minimum_size = Vector2(content.x + (scroll.get_v_scroll_bar().get_combined_minimum_size().x + 6.0 if content.y > h_room else 0.0), h_room)
	var h := get_combined_minimum_size().y
	offset_top = bottom - h
	offset_bottom = bottom
	placed.emit()
