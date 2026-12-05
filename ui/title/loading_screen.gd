class_name LoadingScreen
extends CanvasLayer
## The start screen (autoload "Loading"; docs/ui-design.md §2a): black over
## everything from the moment a game is started (free play's Play, a loaded
## save, a co-op start), a bar while a map is generated, "Waiting for
## clients..." while a co-op start waits for everyone, then plain black for a
## moment (Config.LOADING "black") and a fade into the game (LOADING "fade",
## real time), so the game never fades in over the bar. It lives across the scene change
## from the title to the game. Clicks and keys don't reach the game under it.
## The scene (loading_screen.tscn) is the autoload; it shows the bar and the
## waiting line in the editor.

## Black, and not yet fading in.
var active := false
## What the next title screen tells the player (a start that gave up): "" for nothing.
var notice := ""
@onready var _black: ColorRect = %Black
@onready var _bar: ProgressBar = %Bar
@onready var _waiting: Label = %Waiting
var _fade: Tween


func _ready() -> void:
	_hide()


## Black at once; with `bar` (a map to generate) the bar at 0.
func begin(bar: bool) -> void:
	if _fade:
		_fade.kill()
	active = true
	visible = true
	_black.modulate.a = 1.0
	_bar.visible = bar
	_bar.value = 0.0
	_waiting.visible = false


## Black at once, then `path` from the next frame on (so the black is drawn
## before the scene loads).
func change_scene(path: String, bar: bool) -> void:
	begin(bar)
	var tree := get_tree()
	tree.process_frame.connect(func() -> void: tree.change_scene_to_file(path), CONNECT_ONE_SHOT)


## The bar's share (0..1); it never goes back.
func progress(f: float) -> void:
	if active:
		_bar.value = maxf(_bar.value, clampf(f, 0.0, 1.0))


func value() -> float:
	return _bar.value if _bar.visible else -1.0


func set_waiting(on: bool) -> void:
	_waiting.visible = on and active


## The game is ready: the bar goes, plain black for Config.LOADING "black",
## then a fade into the game over LOADING "fade" (real seconds).
func finish() -> void:
	if not active:
		return
	active = false
	_bar.visible = false
	_waiting.visible = false
	_fade = create_tween()
	_fade.set_ignore_time_scale(true)
	_fade.tween_interval(float(Config.LOADING["black"]))
	_fade.tween_property(_black, "modulate:a", 0.0, float(Config.LOADING["fade"]))
	_fade.tween_callback(_hide)


## Gone at once (a start given up, or a session that ended meanwhile).
func cancel() -> void:
	if _fade:
		_fade.kill()
	active = false
	_hide()


## Whether the black (or its fade) still covers the screen.
func covering() -> bool:
	return visible


func _hide() -> void:
	visible = false
	_bar.visible = false
	_waiting.visible = false


func _input(event: InputEvent) -> void:
	if visible and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch):
		get_viewport().set_input_as_handled()
