class_name EditorSidePanel
extends PanelContainer
## One of the map editor's side panels (docs/map-editor-design.md §4.1): its
## heading, which folds it to its edge in landscape (the heading stays, at the
## top), and its entries in a scroll. In portrait the bottom sheet
## (EditorSheet) shows it under its tabs and the heading hides. A finger
## scrolls it from anywhere (as in the game's dock), and a press that turned
## into a scroll fires no button. The tools (EditorToolsPanel) and the
## inspector (MapInspector) inherit its scene.

## Its heading was pressed (EditorUi folds or opens it).
signal heading_pressed

const NO_POS := Vector2(-1e9, -1e9)
## A grid's cells in the wide bottom sheet are at least this wide (more columns fit).
const SHEET_CELL := 150.0

## Its width when open in landscape.
@export var width := 330.0
## The left panel (its chevron points left to fold), else the right one.
@export var left := true
## The heading's tooltip while open and while folded.
@export var fold_tip := "Fold it away"
@export var show_tip := "Show it"

## Open in landscape (else only its heading shows).
var open := true
## The width its entries get (EditorUi's layout: its own, or the sheet's in portrait).
var content_width := 300.0
## Laid out in the bottom sheet (portrait): its grids get more columns.
var in_sheet := false
## A press in the entries (screen position; NO_POS: none), and whether it became a scroll.
var _scroll_from := NO_POS
var _scrolled := false

@onready var heading: Button = %Heading
@onready var scroll: ScrollContainer = %Scroll
@onready var content: VBoxContainer = %Content


func _ready() -> void:
	heading.pressed.connect(heading_pressed.emit)
	_touch_scrollable(content)


## How many columns a grid of `n` cells gets: `base` in the side panel; in
## the wide bottom sheet as many as fit at `cell` px each (at most `n`).
func cols(base: int, n: int, cell: float = SHEET_CELL) -> int:
	if not in_sheet:
		return base
	return clampi(floori(content_width / cell), base, maxi(base, n))


## Landscape: open at `h` px high, or folded to its heading (the scroll hidden).
func show_side(h: float) -> void:
	heading.visible = true
	scroll.visible = open
	var chevron_out := open == left  # (the chevron points to the edge it folds to)
	heading.icon = Art.tex("icon_expand" if chevron_out else "icon_collapse")
	heading.tooltip_text = fold_tip if open else show_tip
	size = Vector2(width, h) if open else folded_size()


## Portrait: a page of the bottom sheet, without its heading.
func show_in_sheet() -> void:
	heading.visible = false
	scroll.visible = true


## Folded: just its heading.
func folded_size() -> Vector2:
	return heading.get_combined_minimum_size() + get_theme_stylebox("panel").get_minimum_size()


## The height its entries want (the sheet opens that far, at most).
func wanted_height() -> float:
	return content.get_combined_minimum_size().y + get_theme_stylebox("panel").get_minimum_size().y + 4.0


## A finger scrolls the panel from anywhere: its boxes let the touch through,
## its buttons pass it on. A box does the same for what is added to it later,
## deferred so that an entry's tooltip and children are set by then.
## `n` is a Variant because a deferred call may get a freed node.
func _touch_scrollable(n: Variant) -> void:
	if not is_instance_valid(n) or not n is Control:
		return
	var c := n as Control
	if c is Range or c is LineEdit or c is TextEdit or c is ScrollContainer:
		pass  # (they need the drag themselves)
	elif c is BaseButton or c.tooltip_text != "":
		c.mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if c is Container and not c.child_entered_tree.is_connected(_touch_scrollable):
		c.child_entered_tree.connect(_touch_scrollable, CONNECT_DEFERRED)
	for k in c.get_children():
		_touch_scrollable(k)


## A press in the entries that turns into a scroll is no tap: its button
## doesn't fire on release.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var inside := scroll.is_visible_in_tree() and scroll.get_global_rect().has_point(event.position)
			_scroll_from = event.position if inside else NO_POS
			_scrolled = false
		else:
			if _scrolled:
				_cancel_presses(scroll)
			_scroll_from = NO_POS
			_scrolled = false
	elif event is InputEventMouseMotion and _scroll_from != NO_POS and not _scrolled:
		if absf(event.position.y - _scroll_from.y) > CameraController.DRAG_THRESHOLD:
			_scrolled = true


func _cancel_presses(n: Node) -> void:
	for k in n.get_children():
		if k is BaseButton and not k.toggle_mode and k.is_pressed() and not k.disabled:
			k.disabled = true  # (resets the press)
			k.disabled = false
		_cancel_presses(k)


## A label for the entries, in the theme variation `variation`, wrapping.
static func make_label(text: String, variation: StringName) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A check box for the entries.
static func make_toggle(text: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.theme_type_variation = &"EditorCheckBox"
	c.toggled.connect(cb)
	return c


## A button for the entries.
static func make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = &"EditorButton"
	return b


static func clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
