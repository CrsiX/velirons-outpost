class_name DragFeedback
extends Control
## A unit dragged from its post or a reserve card: its image under the pointer,
## tinted by what letting go would do, and "Release to withdraw" by the dock
## while it is over it. Never catches the pointer.

## What letting go here would do: nothing, move the unit to a free post, swap
## posts with the unit there, or (over the dock) withdraw it.
enum State { NONE, MOVE, SWAP, WITHDRAW }

## The image's tint: over a free post or a unit to swap with, over the dock
## (withdraw), over anything else (nothing would happen).
@export var target_tint := Color(0.75, 1.25, 0.75, 0.95)
@export var withdraw_tint := Color(1, 1, 1, 0.95)
@export var none_tint := Color(1, 1, 1, 0.55)
## The image sits this far above the pointer (so the finger doesn't hide it).
@export var lift := 30.0
## The hint's height, and how far from the dock's top edge: above the portrait
## sheet, inside the landscape sidebar (under its tabs).
@export var hint_height := 30.0
@export var hint_above_sheet := 36.0
@export var hint_in_sidebar := 60.0

@onready var ghost: TextureRect = %Ghost
@onready var dock_hint: Label = %DockHint


func _ready() -> void:
	# (shown in the editor; hidden until a drag)
	ghost.visible = false
	dock_hint.visible = false


## A drag of a unit drawn as `tex` begins.
func start(tex: Texture2D) -> void:
	ghost.texture = tex
	ghost.visible = true


## The image at `at` (in this control's coordinates), tinted by `state`;
## `dock` is the dock's rect, for the hint.
func show_at(tex: Texture2D, at: Vector2, state: State, dock: Rect2) -> void:
	ghost.texture = tex
	ghost.visible = true
	ghost.position = at - ghost.size / 2.0 - Vector2(0, lift)
	match state:
		State.MOVE, State.SWAP:
			ghost.modulate = target_tint
		State.WITHDRAW:
			ghost.modulate = withdraw_tint
		_:
			ghost.modulate = none_tint
	dock_hint.visible = state == State.WITHDRAW
	if dock_hint.visible:
		dock_hint.size = Vector2(dock.size.x, hint_height)
		var y := dock.position.y - hint_above_sheet if Layout.portrait else dock.position.y + hint_in_sidebar
		dock_hint.position = Vector2(dock.position.x, y)


## The drag is over.
func stop() -> void:
	ghost.visible = false
	dock_hint.visible = false
