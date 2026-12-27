class_name PanKeys
extends RefCounted
## The pan keys held down on one view of the map (the game's camera, the
## tactical map). The view gives it the events that reach its
## `_unhandled_input` and pans by `direction()` every frame: a key the UI took
## (typed into a text field, a dialog's arrows, Godot's focus navigation) never
## pans, not even while it stays held.

## The actions that pan (WASD and the arrows; a gamepad's d-pad and left stick
## are ui_left ... too) and their directions.
const DIRECTIONS: Dictionary[StringName, Vector2] = {
	&"pan_left": Vector2.LEFT, &"pan_right": Vector2.RIGHT, &"pan_up": Vector2.UP, &"pan_down": Vector2.DOWN,
	&"ui_left": Vector2.LEFT, &"ui_right": Vector2.RIGHT, &"ui_up": Vector2.UP, &"ui_down": Vector2.DOWN,
}

var _held: Array[StringName] = []


## Takes the event's pan key, if it is a press of one.
func press(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).is_command_or_control_pressed():
		# A shortcut (the map editor's Ctrl+S), never a pan key. Shift with a pan key still pans.
		return
	for a: StringName in DIRECTIONS:
		if event.is_action_pressed(a) and not a in _held:
			_held.append(a)


## Where the keys still held pan the view: a unit vector, zero for nowhere.
func direction() -> Vector2:
	# A release may go to the UI, so ask Input for it.
	_held.assign(_held.filter(func(a: StringName) -> bool: return Input.is_action_pressed(a)))
	var dir := Vector2.ZERO
	for a in _held:
		dir += DIRECTIONS[a]
	# Sign: A and Left together pan as fast as one of them.
	return dir.sign().normalized()


## Forgets the held keys: only the next press pans again.
func clear() -> void:
	_held.clear()
