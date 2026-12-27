class_name CameraController
extends Camera2D
## Map navigation for mouse, touch and keyboard.
## Drag = pan, wheel / pinch / trackpad = zoom, short press = tap.

signal tapped(world_pos: Vector2)
signal hovered(world_pos: Vector2)
signal cancelled

const MIN_ZOOM := Config.CAMERA_MIN_ZOOM
const MAX_ZOOM := Config.CAMERA_MAX_ZOOM
const DRAG_THRESHOLD := Config.DRAG_THRESHOLD
const WHEEL_BUTTONS: Array[MouseButton] = [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
## The actions that pan the view (WASD and the arrows) and their directions.
const PAN_KEYS: Dictionary[StringName, Vector2] = {
	&"pan_left": Vector2.LEFT, &"pan_right": Vector2.RIGHT, &"pan_up": Vector2.UP, &"pan_down": Vector2.DOWN,
	&"ui_left": Vector2.LEFT, &"ui_right": Vector2.RIGHT, &"ui_up": Vector2.UP, &"ui_down": Vector2.DOWN,
}

var bounds := Rect2()
## Zoom limits (the map editor zooms out further than the game), at the
## plain stretch: the camera takes them times Layout.world_scale.
var min_zoom := MIN_ZOOM
var max_zoom := MAX_ZOOM
## Optional: called with the screen position of a left press on the map; if it
## returns true the press belongs to someone else (e.g. dragging a unit off a
## tower), so the camera neither pans nor reports a tap for it.
var press_filter: Callable
## Optional: called with the pointer's screen position before a wheel or
## trackpad zoom / pan; if it returns true the pointer is over the UI (the
## dock), which keeps the scroll for itself, so the map neither zooms nor pans.
var wheel_filter: Callable

var _pressing := false
var _dragging := false
var _press_pos := Vector2.ZERO
## Where the pointer was at the last press or motion event: panning goes by
## the change of the position, never by the event's `relative`. Firefox
## (mobile, and its touch simulation) reports the motion of touch-made mouse
## events (movementX / Y, Godot's `relative` on the web) far off: jumps that
## flung the map out of view. (The web build makes mouse motion of every
## pointer move, fingers too, besides the touch events.)
var _last_pos := Vector2.ZERO
## After a pinch the pointer may be another finger: the next motion only
## takes its position, without panning.
var _repoint := false
var _touches: Dictionary = {}  # index -> screen position
var _pinch_dist := 0.0
## The pan keys held down whose press reached the camera unhandled. A key the
## UI took (typed into a text field, a dialog's arrows, Godot's focus
## navigation) never pans the view, not even while it stays held.
var _pan_keys: Array[StringName] = []


func _ready() -> void:
	Layout.ui_rescaled.connect(_on_ui_rescaled)


func _on_ui_rescaled(ratio: float) -> void:
	zoom *= ratio
	_clamp()


## Sets the zoom as it would be at the plain stretch (the UI at its plain
## size), so the map looks the same at every UI size.
func set_view_zoom(z: float) -> void:
	z *= Layout.world_scale
	zoom = Vector2(z, z)


## The zoom limits as they apply now (min_zoom / max_zoom times the UI's world_scale).
func zoom_limits() -> Vector2:
	return Vector2(min_zoom, max_zoom) * Layout.world_scale


func screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


func world_to_screen(world_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world_pos


## Off: the camera takes no input at all (no pan, zoom, taps or keys), while
## something covers the map (the tactical map). On again it starts afresh.
func set_active(on: bool) -> void:
	set_process(on)
	set_process_input(on)
	set_process_unhandled_input(on)
	_release_pointers()


func focus(world_pos: Vector2) -> void:
	position = world_pos
	_clamp()


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and (event as InputEventMouseButton).button_index in WHEEL_BUTTONS) or event is InputEventGesture:
		if wheel_filter.is_valid() and wheel_filter.call(event.position):
			return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if press_filter.is_valid() and press_filter.call(mb.position):
						_pressing = false
						return
					_pressing = true
					_dragging = false
					_press_pos = mb.position
					_last_pos = mb.position
					_repoint = false
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					zoom_at(mb.position, Config.CAMERA_WHEEL_ZOOM)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					zoom_at(mb.position, 1.0 / Config.CAMERA_WHEEL_ZOOM)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					cancelled.emit()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom_at(mg.position, mg.factor)
	elif event is InputEventPanGesture:
		position += (event as InputEventPanGesture).delta * Config.CAMERA_PAN_GESTURE / zoom
		_clamp()
	elif event is InputEventKey and event.is_action_pressed(&"ui_cancel", true):
		cancelled.emit()
	elif event is InputEventKey and (event as InputEventKey).is_command_or_control_pressed():
		# A shortcut (the map editor's Ctrl+S), never a pan key. Shift with a pan key still pans.
		return
	elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# (a gamepad's d-pad and left stick are ui_left ... too)
		for a: StringName in PAN_KEYS:
			if event.is_action_pressed(a) and not a in _pan_keys:
				_pan_keys.append(a)


## Losing focus or being paused (Android) may swallow a release: forget the
## pointers, or a stale finger would make the next one a pinch, or a stale
## press would pan the map on mere hover.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_release_pointers()


func _input(event: InputEvent) -> void:
	# Pinch zoom with two fingers.
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.canceled:
			# The OS took the gesture: a system swipe, a pointer cancel.
			_release_pointers()
			return
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() == 2:
			_pinch_dist = _touch_spread()
			_dragging = true  # a pinch is never a tap
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 2:
			var d := _touch_spread()
			if _pinch_dist > 0.0 and d > 0.0:
				zoom_at(_touch_center(), d / _pinch_dist)
			_pinch_dist = d
	# Panning / tapping (mouse, or touch emulated as mouse).
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pressing:
			if not _dragging and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD:
				_dragging = true
			if _touches.size() >= 2:
				_repoint = true
			elif _dragging and not _repoint:
				position -= (mm.position - _last_pos) / zoom
				_clamp()
			else:
				_repoint = false
			_last_pos = mm.position
		else:
			hovered.emit(screen_to_world(mm.position))
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _pressing:
			if mb.canceled:
				# A cancelled touch, as a mouse: no tap.
				_release_pointers()
				return
			_pressing = false
			if not _dragging:
				tapped.emit(screen_to_world(mb.position))
			_dragging = false


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	for i in range(_pan_keys.size() - 1, -1, -1):
		if Input.is_action_pressed(_pan_keys[i]):
			dir += PAN_KEYS[_pan_keys[i]]
		else:
			_pan_keys.remove_at(i)  # (its release went wherever it went)
	if dir != Vector2.ZERO:
		# Sign: A and Left together pan as fast as one of them.
		# Real delta so panning speed ignores the game-speed setting.
		position += dir.sign().normalized() * Config.CAMERA_KEY_PAN * delta / Engine.time_scale / zoom.x
		_clamp()


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_pos)
	var lim := zoom_limits()
	var z := clampf(zoom.x * factor, lim.x, lim.y)
	zoom = Vector2(z, z)
	force_update_scroll()
	var after := screen_to_world(screen_pos)
	position += before - after
	_clamp()


## Forgets every press, drag, finger and held pan key: the next press starts afresh.
func _release_pointers() -> void:
	_pressing = false
	_dragging = false
	_repoint = false
	_touches.clear()
	_pinch_dist = 0.0
	_pan_keys.clear()


func _clamp() -> void:
	if bounds.size != Vector2.ZERO:
		position = position.clamp(bounds.position, bounds.end)


func _touch_spread() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])


func _touch_center() -> Vector2:
	var pts := _touches.values()
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) / 2.0
