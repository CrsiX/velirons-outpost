class_name Dock
extends Control
## The dock (docs/ui-design.md §4): the Build, Village and Army pages
## (DockPage) under their tabs. In landscape a sidebar on the right with a
## button beside it that folds it away; in portrait a bottom sheet whose
## handle, tabs and chevron open it, fold it or pull it along with the finger.
## It scrolls by finger from anywhere on its entries, and a press that became
## a scroll is no tap. A Build entry or a reserve card pressed and dragged off
## the dock goes onto the map: the building is placed, the unit stationed
## where it is let go; a tap picks it. The root covers the HUD and lets the
## mouse through: `panel` is the sidebar / sheet, `toggle_button` its button.

## The dock changed its size or opened / folded by itself: the Hud lays out
## what keeps clear of it.
signal layout_changed
## The sheet's height settled without a new layout (a page that grew): the
## info panel and the placing controls follow it.
signal sheet_moved
## The sheet is being pulled by the finger: the placing controls follow it.
signal sheet_dragged
## A reserve card's press became a drag onto the map: the Hud shows the unit
## under the pointer.
signal unit_drag_started(unit: MilitaryUnit)
## A reserve card dragged onto the map was let go at `screen_pos`: the Hud
## stations the unit there unless the pointer is over the HUD.
signal unit_dropped(unit: MilitaryUnit, screen_pos: Vector2)

## Width of the landscape sidebar.
@export var sidebar_width := 320.0
## The open sheet is at most this share of the screen (its entries scroll)...
## (constants: the map editor's sheet behaves the same)
const SHEET_MAX := 0.5
## ...and shows at least this much of its page.
const SHEET_MIN_CONTENT := 150.0
## A sheet let go faster than this (px/s) goes where it was flicked, whatever
## its height; slower, it goes to the nearer end.
const SHEET_FLICK := 600.0
## Tint of the dock while a unit dragged over it would be withdrawn.
const WITHDRAW_TINT := Color(0.8, 1.2, 0.8)
const NO_POS := Vector2(-1e9, -1e9)

var game: Game
## Tab -> its page (DockPage).
var pages := {}
## Tab -> its button.
var tab_buttons := {}
var current_tab := "build"
## The landscape sidebar is shown.
var side_open := true
## The portrait sheet is open.
var sheet_open := false
## The sheet's height on screen (portrait; 0 in landscape).
var sheet_h := 0.0
## Portrait: the dock is a bottom sheet.
var portrait := false
## The game is over: the button does nothing, and a unit's press or drag ends
## (the Hud sets it).
var frozen := false:
	set(on):
		frozen = on
		if on:
			_cancel_unit_press()

var _top_h := 0.0
var _auto_closed := false  # sheet folded away for a placement / drag, reopen after
var _press_y := 0.0
var _start_h := 0.0
var _dragging := false
var _last := Vector2.ZERO  # (y, time in s) of the last move, for the speed
var _speed := 0.0  # px/s, + downwards
var _slide: Tween  # (the glide after a drag; stopped by any new layout)
var _clock := 0.0  # real seconds (frame time, without the game speed)
var _scroll_from := NO_POS
var _scrolled := false
## A Build entry pressed (its kind), whether it is being dragged onto the map,
## and whether the press just ended as a drag (its tap then does nothing).
var _press_build := ""
var _dragging_build := false
var _build_dragged := false
## The unit whose reserve card is pressed, and whether it is being dragged.
var _press_unit: MilitaryUnit = null
var _dragging_unit := false
var _press_pos := Vector2.ZERO

@onready var panel: PanelContainer = %Panel
@onready var handle: Control = %Handle
@onready var tabs_row: HBoxContainer = %Tabs
@onready var scroll: ScrollContainer = %Scroll
@onready var toggle_button: Button = %Toggle
@onready var build_page: BuildPage = %BuildPage
@onready var village_page: VillagePage = %VillagePage
@onready var army_page: ArmyPage = %ArmyPage


func _ready() -> void:
	pages = {"build": build_page, "village": village_page, "army": army_page}
	tab_buttons = {"build": %BuildTab, "village": %VillageTab, "army": %ArmyTab}
	handle.gui_input.connect(_on_sheet_drag.bind(handle))
	tabs_row.gui_input.connect(_on_sheet_drag.bind(tabs_row))  # (the gaps between the tabs drag the sheet too)
	for tab: String in tab_buttons:
		var b: Button = tab_buttons[tab]
		b.pressed.connect(press_tab.bind(tab))
		b.gui_input.connect(_on_sheet_drag.bind(b))  # (a tap switches the tab, a drag moves the sheet)
	toggle_button.pressed.connect(toggle)
	toggle_button.gui_input.connect(_on_sheet_drag.bind(toggle_button))
	build_page.build_pressed.connect(_on_build_page_build_pressed)
	build_page.build_down.connect(_on_build_page_build_down)
	army_page.card_down.connect(_on_army_page_card_down)
	army_page.held_left.connect(_cancel_unit_press)
	panel.resized.connect(_place_toggle)
	%Pages.minimum_size_changed.connect(func() -> void: _fit_sheet.call_deferred())
	# A finger scrolls the dock from anywhere on it (as in the library):
	# its boxes let the touch through, its buttons pass it on.
	_touch_scrollable(%Pages)
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is Control and scroll.is_ancestor_of(n):
			_touch_scrollable.call_deferred(n))
	select_tab(current_tab)


## Builds the pages' entries, a frame apart (the title backdrop makes the HUD
## over several frames).
func bind(p_game: Game) -> void:
	game = p_game
	for p: DockPage in pages.values():
		p.bind(game)
		await game.build_step()


func bind_village(v: Village) -> void:
	for p: DockPage in pages.values():
		p.bind_village(v)


func _process(delta: float) -> void:
	_clock += delta / maxf(Engine.time_scale, 0.001)


## Follows a press on a Build entry or a reserve card (every input event, so
## the pointer is followed off the dock), and guards the scroll.
func _input(event: InputEvent) -> void:
	_scroll_guard(event, _dragging_build or _dragging_unit)
	if _press_build != "":
		_build_drag_input(event)
	elif _press_unit != null:
		_unit_drag_input(event)


# --- layout ------------------------------------------------------------------------------

## Lays the dock out for the orientation, below a top bar `top_h` high, on a
## screen `vp` big (the Hud's relayout).
func arrange(p_portrait: bool, top_h: float, vp: Vector2) -> void:
	portrait = p_portrait
	_top_h = top_h
	var cols := 2 if portrait and vp.x >= 640.0 else 1
	for p: DockPage in pages.values():
		p.set_columns(cols)
	army_page.set_reserve_columns(maxi(4, int((vp.x - 40.0) / 68.0)) if portrait else 4)

	handle.visible = portrait
	if portrait:
		panel.visible = true
		panel.anchor_left = 0.0
		panel.anchor_right = 1.0
		panel.anchor_top = 1.0
		panel.anchor_bottom = 1.0
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		scroll.visible = sheet_open
		panel.offset_left = 0.0
		panel.offset_right = 0.0
		panel.offset_bottom = 0.0
		_fit_sheet()
		if toggle_button.get_parent() != tabs_row:
			toggle_button.reparent(tabs_row, false)
		toggle_button.custom_minimum_size = Vector2(56, 48)
		toggle_button.icon = Art.tex("icon_sheet_down" if sheet_open else "icon_sheet_up")
		toggle_button.tooltip_text = "Close the panel" if sheet_open else "Open the panel"
	else:
		panel.visible = side_open
		scroll.visible = true
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.anchor_top = 0.0
		panel.anchor_bottom = 1.0
		# Grow towards the left so the panel always hugs the right screen edge,
		# even if its content ever wants more than sidebar_width.
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		panel.grow_vertical = Control.GROW_DIRECTION_END
		panel.offset_left = -sidebar_width
		panel.offset_right = 0.0
		panel.offset_top = top_h + 6.0
		panel.offset_bottom = 0.0
		sheet_h = 0.0
		if toggle_button.get_parent() != self:
			toggle_button.reparent(self, false)
		toggle_button.custom_minimum_size = Vector2(40, 64)
		toggle_button.icon = Art.tex("icon_collapse" if side_open else "icon_expand")
		toggle_button.tooltip_text = "Hide / show the sidebar"
		_place_toggle()


## The width the open sidebar takes from the screen (0 in portrait or folded).
func side_width() -> float:
	return sidebar_width if not portrait and side_open else 0.0


## Portrait sheet height. Open: as tall as the page needs, at most
## SHEET_MAX of the screen (its entries scroll). Re-run when the page's size
## settles, because wrapped text only knows its height once it has been laid out.
func _fit_sheet() -> void:
	if not portrait or _dragging:
		return
	if _slide:
		_slide.kill()
		_slide = null
	sheet_h = sheet_open_height() if sheet_open else folded_height()
	panel.offset_top = -sheet_h
	sheet_moved.emit()


## The open sheet's height.
func sheet_open_height() -> float:
	var folded := folded_height()
	var content: float = (%Pages as Control).get_combined_minimum_size().y + 8.0
	return folded + minf(content, maxf(size.y * SHEET_MAX - folded, SHEET_MIN_CONTENT))


## The folded sheet's height: the handle and the tabs.
func folded_height() -> float:
	var style := panel.get_theme_stylebox("panel")
	var sep := float(handle.get_parent().get_theme_constant("separation"))
	return handle.get_combined_minimum_size().y + sep + tabs_row.get_combined_minimum_size().y + style.get_minimum_size().y


func _place_toggle() -> void:
	if portrait or toggle_button.get_parent() != self:
		return
	var right := -maxf(panel.size.x, sidebar_width) - 4.0 if panel.visible else -4.0
	toggle_button.anchor_left = 1.0
	toggle_button.anchor_right = 1.0
	toggle_button.anchor_top = 0.0
	toggle_button.anchor_bottom = 0.0
	toggle_button.offset_left = right - 40.0
	toggle_button.offset_right = right
	toggle_button.offset_top = _top_h + 12.0
	toggle_button.offset_bottom = _top_h + 76.0


# --- open, fold, tabs ----------------------------------------------------------------------

## The button: beside the sidebar in landscape, in the sheet's tab row in portrait.
func toggle() -> void:
	if frozen:
		return  # (the game is over)
	if portrait:
		set_sheet_open(not sheet_open)
	else:
		side_open = not side_open
		layout_changed.emit()


func set_sheet_open(open: bool, manual: bool = true) -> void:
	if manual:
		_auto_closed = false
	if open == sheet_open:
		return
	sheet_open = open
	if open and portrait and game.selected:
		game.deselect()  # the sheet and the info panel share the bottom of the screen
	layout_changed.emit()


## The dock is shown (the sidebar in landscape, the open sheet in portrait).
func is_open() -> bool:
	return sheet_open if portrait else side_open


## Shows or folds both the sidebar and the sheet (whichever the screen uses).
func set_open(open: bool) -> void:
	side_open = open
	set_sheet_open(open)
	layout_changed.emit()


## Opens the dock on `tab`; `open` false: only picks the tab.
func show_tab(tab: String, open := true) -> void:
	select_tab(tab)
	if not open:
		return
	if portrait:
		set_sheet_open(true)
		layout_changed.emit()
	elif not side_open:
		side_open = true
		layout_changed.emit()


## A tab tapped: in portrait it also opens the sheet, or folds it if it is
## the open tab.
func press_tab(tab: String) -> void:
	if portrait:
		if not sheet_open:
			set_sheet_open(true)
		elif tab == current_tab:
			set_sheet_open(false)  # tapping the open tab folds the sheet
	select_tab(tab)
	if portrait:
		layout_changed.emit()  # the sheet fits the new page's height


func select_tab(tab: String) -> void:
	current_tab = tab
	for k: String in pages:
		(pages[k] as Control).visible = k == tab
		UiTheme.style_selected(tab_buttons[k], k == tab)


## Folds the sheet away while the player needs the map (placing, stationing,
## dragging a unit); `auto_restore` brings it back afterwards. `keep` false:
## it stays folded (a new selection's panel takes the room).
func auto_collapse(keep := true) -> void:
	if portrait and sheet_open:
		set_sheet_open(false, false)
		_auto_closed = keep
	elif not keep:
		_auto_closed = false


func auto_restore() -> void:
	if _auto_closed:
		_auto_closed = false
		set_sheet_open(true, false)


## While a unit is dragged: green over the dock (letting go withdraws it).
func show_withdraw(on: bool) -> void:
	panel.modulate = WITHDRAW_TINT if on else Color.WHITE


func is_over(screen_pos: Vector2) -> bool:
	return panel.is_visible_in_tree() and panel.get_global_rect().has_point(screen_pos)


## Scrolls the dock so that `c` (an entry in it) is in view.
func scroll_to(c: Control) -> void:
	if is_instance_valid(c) and c.is_visible_in_tree() and scroll.is_ancestor_of(c):
		scroll.ensure_control_visible(c)


## The dock's scroll area on screen, if `c` is in it; else an empty rect.
func clip(c: Control) -> Rect2:
	return scroll.get_global_rect() if is_instance_valid(c) and scroll.is_ancestor_of(c) else Rect2()


# --- dragging the sheet --------------------------------------------------------------------

## Dragging the sheet (portrait) by its handle, a tab, the gaps between the
## tabs or the open / close button: the sheet follows the finger, and on
## letting go a flick (SHEET_FLICK) or else the nearer end decides. A tap
## does what it always did: the handle opens / closes, a tab switches, the
## button opens / closes at once.
func _on_sheet_drag(event: InputEvent, source: Control) -> void:
	if not portrait:
		return
	var now := _clock
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var y: float = event.global_position.y
		if event.pressed:
			_press_y = y
			_start_h = sheet_h
			_dragging = false
			_speed = 0.0
			_last = Vector2(y, now)
		elif _dragging:
			_dragging = false
			var lo := folded_height()
			var hi := sheet_open_height()
			var open := sheet_h > (lo + hi) / 2.0
			if absf(_speed) > SHEET_FLICK:
				open = _speed < 0.0
			var from := sheet_h
			set_sheet_open(open)
			layout_changed.emit()
			_slide_sheet(from)
			source.accept_event()  # (a drag is no tap)
		elif source == handle:
			set_sheet_open(not sheet_open)
		if source == handle:
			source.accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var y: float = event.global_position.y
		if not _dragging and absf(y - _press_y) > Config.DRAG_THRESHOLD:
			_dragging = true
			scroll.visible = true  # (the entries show while it's pulled up)
			if source is BaseButton:
				source.disabled = true  # (drops its press: letting go won't tap it)
				source.disabled = false
		if _dragging:
			var dt := now - _last.y
			if dt > 0.0:
				_speed = lerpf(_speed, (y - _last.x) / dt, 0.6)
			_last = Vector2(y, now)
			sheet_h = clampf(_start_h - (y - _press_y), folded_height(), sheet_open_height())
			panel.offset_top = -sheet_h
			sheet_dragged.emit()
			source.accept_event()


## After a drag: the sheet glides from height `from` to where it settled.
func _slide_sheet(from: float) -> void:
	var to := panel.offset_top
	if is_equal_approx(-from, to):
		return
	panel.offset_top = -from
	_slide = create_tween().set_ignore_time_scale(true)
	_slide.tween_property(panel, "offset_top", to, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# --- scrolling by finger -------------------------------------------------------------------

## Lets drags anywhere on `n` (and below it) reach the scroll container:
## buttons (and anything with a tooltip) pass them on, the rest ignores the
## mouse; sliders and text fields keep theirs.
func _touch_scrollable(n: Variant) -> void:  # Variant: a deferred call may get a freed node
	if not is_instance_valid(n) or not n is Control:
		return
	var c := n as Control
	if c is Range or c is LineEdit or c is TextEdit or c is ScrollContainer:
		pass  # (they need the drag themselves)
	elif c is BaseButton or c.tooltip_text != "":
		c.mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		_touch_scrollable(k)


## A press in the dock that turns into a scroll is no tap: its button doesn't
## fire on release. Every input event passes here first; `dragging`: an entry
## or a card is being dragged out onto the map (no scroll).
func _scroll_guard(event: InputEvent, dragging: bool) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var inside := scroll.is_visible_in_tree() and scroll.get_global_rect().has_point(event.position)
			_scroll_from = event.position if inside else NO_POS
			_scrolled = false
		else:
			if _scrolled and not dragging:
				_cancel_presses(scroll)
			_scroll_from = NO_POS
			_scrolled = false
	elif event is InputEventMouseMotion and _scroll_from != NO_POS and not _scrolled:
		if absf(event.position.y - _scroll_from.y) > Config.DRAG_THRESHOLD and is_over(event.position):
			_scrolled = true


func _cancel_presses(n: Node) -> void:
	for k in n.get_children():
		if k is BaseButton and not k.toggle_mode and k.is_pressed() and not k.disabled:
			k.disabled = true  # (resets the press)
			k.disabled = false
		_cancel_presses(k)


# --- dragging out onto the map -------------------------------------------------------------

## A pressed Build entry: dragged off the dock it becomes the building to
## place, following the pointer, and is placed where it is let go
## (Game.drag_build, Game.drop_build).
func _build_drag_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		if not _dragging_build and pos.distance_to(_press_pos) > Config.DRAG_THRESHOLD and not is_over(pos):
			_dragging_build = true  # (inside the dock a drag still scrolls it)
		if _dragging_build:
			game.drag_build(_press_build, pos)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_press_build = ""
		if _dragging_build:
			_dragging_build = false
			_build_dragged = true  # (let go on the entry: that's no tap)
			game.drop_build(event.position)
			auto_restore()


## A pressed reserve card: dragged off the dock the unit follows the pointer
## over the map (Game.preview_drag) and the Hud is told where it is let go;
## a tap picks the card and starts stationing it (Game.begin_station). A unit
## that leaves the reserve meanwhile ends the press (ArmyPage.held_left).
func _unit_drag_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		if not _dragging_unit and pos.distance_to(_press_pos) > Config.DRAG_THRESHOLD and not is_over(pos):  # (inside the dock it scrolls)
			_dragging_unit = true
			unit_drag_started.emit(_press_unit)
			auto_collapse()  # uncover the map to drop onto
		if _dragging_unit:
			game.preview_drag(_press_unit, pos)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var unit := _press_unit
		var dragged := _dragging_unit
		_end_unit_press()
		# The release is left unhandled on purpose so the card button resets.
		if dragged:
			unit_dropped.emit(unit, event.position)
			auto_restore()
		else:
			army_page.selected_unit = unit
			army_page.queue_refresh()
			game.begin_station(unit)


## Forgets the pressed reserve card and takes the drag's marks away.
func _end_unit_press() -> void:
	_press_unit = null
	_dragging_unit = false
	army_page.held = null
	game.end_drag_preview()
	# Catch up on any reserve change deferred during the press.
	army_page.queue_refresh()


## Ends a press or drag of a reserve card with no tap and no drop.
func _cancel_unit_press() -> void:
	if _press_unit == null:
		return
	var dragged := _dragging_unit
	_end_unit_press()
	if dragged:
		auto_restore()


# --- signal handlers -----------------------------------------------------------------------

func _on_build_page_build_down(kind: StringName) -> void:
	_press_build = kind
	_dragging_build = false
	_build_dragged = false
	_press_pos = get_viewport().get_mouse_position()


## A tap picks the building to place (Game.toggle_build); the release that
## ends a drag is no tap.
func _on_build_page_build_pressed(kind: StringName) -> void:
	if _build_dragged:
		_build_dragged = false
		return
	game.toggle_build(kind)


func _on_army_page_card_down(unit: MilitaryUnit) -> void:
	_press_unit = unit
	army_page.held = unit
	_dragging_unit = false
	_press_pos = get_viewport().get_mouse_position()
