class_name EditorSheet
extends PanelContainer
## The map editor's bottom sheet in portrait (docs/map-editor-design.md §4.1):
## a grab handle over two tabs, Tools and Inspector; the open tab's panel
## shows under them (EditorUi places it). A tab opens the sheet on it, the
## open tab folds it; the handle (and a tab, and the gap between them) drags
## it up and down as the game's dock does: on letting go a flick
## (Dock.SHEET_FLICK) or else the nearer end decides. A tap on the handle
## opens or folds it.

## The sheet's top moved to `h` above the status line (EditorUi places the page).
signal moved(h: float)

## The open tab: "tools" or "info".
var tab := "tools"
## Open (else only the handle and the tabs show).
var open := false
## Where its top is now: this high above the status line.
var h := 0.0
var dragging := false
## The height it opens to (EditorUi: its page's entries, at most Dock.SHEET_MAX of the screen).
var open_height := Callable()
var _drag_from_y := 0.0
var _drag_start_h := 0.0
var _drag_last := Vector2.ZERO  # (y, time in s) of the last move, for the speed
var _drag_speed := 0.0  # px/s, + downwards
var _slide: Tween

@onready var handle: Control = %Handle
@onready var tabs: HBoxContainer = %Tabs
@onready var tools_tab: Button = %ToolsTab
@onready var info_tab: Button = %InfoTab


func _ready() -> void:
	handle.gui_input.connect(_on_drag.bind(handle))
	tabs.gui_input.connect(_on_drag.bind(tabs))
	for t: Array in [[tools_tab, "tools"], [info_tab, "info"]]:
		var b: Button = t[0]
		b.pressed.connect(press_tab.bind(t[1]))
		b.gui_input.connect(_on_drag.bind(b))  # (a tap switches the tab, a drag moves the sheet)


## A tab: opens the sheet on it; the open tab folds the sheet.
func press_tab(t: String) -> void:
	if open and t == tab:
		open = false
	else:
		open = true
		tab = t
	settle()


## Opens or folds it.
func set_open(on: bool) -> void:
	open = on
	settle()


## Where it rests now (open or folded), without a slide; the tabs show which is open.
func settle() -> void:
	if _slide:
		_slide.kill()
		_slide = null
	UiTheme.style_selected(tools_tab, open and tab == "tools")
	UiTheme.style_selected(info_tab, open and tab == "info")
	if not dragging:
		place(_open_h() if open else folded_height())


## The page's content changed size: open, it fits it again.
func refit() -> void:
	if open and not dragging and _slide == null:
		place(_open_h())


func place(p_h: float) -> void:
	h = p_h
	moved.emit(h)


## The handle and the tabs.
func folded_height() -> float:
	return get_combined_minimum_size().y


func _open_h() -> float:
	return open_height.call() if open_height.is_valid() else folded_height()


func _on_drag(event: InputEvent, source: Control) -> void:
	if not is_visible_in_tree():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var y: float = event.global_position.y
		if event.pressed:
			_drag_from_y = y
			_drag_start_h = h
			dragging = false
			_drag_speed = 0.0
			_drag_last = Vector2(y, now)
		elif dragging:
			dragging = false
			var go_open := h > (folded_height() + _open_h()) / 2.0
			if absf(_drag_speed) > Dock.SHEET_FLICK:
				go_open = _drag_speed < 0.0
			var from := h
			open = go_open
			settle()
			_slide_from(from)
			source.accept_event()  # (a drag is no tap)
		elif source == handle:
			set_open(not open)
		if source == handle:
			source.accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var y: float = event.global_position.y
		if not dragging and absf(y - _drag_from_y) > CameraController.DRAG_THRESHOLD:
			dragging = true
			if source is BaseButton:
				source.disabled = true  # (drops its press: letting go won't tap it)
				source.disabled = false
		if dragging:
			var dt := now - _drag_last.y
			if dt > 0.0:
				_drag_speed = lerpf(_drag_speed, (y - _drag_last.x) / dt, 0.6)
			_drag_last = Vector2(y, now)
			place(clampf(_drag_start_h - (y - _drag_from_y), folded_height(), _open_h()))
			source.accept_event()


## After a drag: it glides from height `from` to where it settled.
func _slide_from(from: float) -> void:
	var to := h
	if is_equal_approx(from, to):
		return
	place(from)
	_slide = create_tween().set_ignore_time_scale(true)
	_slide.tween_method(place, from, to, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_slide.finished.connect(func() -> void: _slide = null)
