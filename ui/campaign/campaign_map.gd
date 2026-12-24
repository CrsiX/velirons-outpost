class_name CampaignMap
extends Control
## The campaign on the title screen (docs/ui-design.md): an old fantasy map of Veliron filling
## the screen (art "campaign_map", its layout in Campaign.MAP_FILE), the scenarios' places on it
## as pins (CampaignPin, Scenario.place), region names (CampaignRegion), Brenna's route along the
## roads (CampaignRoute), and a parchment scroll for the chosen place with its scenarios and Play
## (CampaignScroll). Choosing a place glides the map to it (and a little closer); the map can be
## dragged. Places not yet open aren't shown (release builds); completed places carry a wax seal;
## the next one to play pulses, and the stretch of road to it draws itself in when the map opens.
## Arrow keys step through the open scenarios, Enter plays, Esc rolls the scroll up, then closes
## the map.

signal closed
## Play scenario `n` (the title screen starts it).
signal play(n: int)

const PinScene := preload("campaign_pin.tscn")
const RegionScene := preload("campaign_region.tscn")
## How much closer the map comes to a chosen place, and how long it takes (s).
const FOCUS_ZOOM := 1.15
const GLIDE := 0.45
## Seconds the stretch to the next scenario takes to draw itself in.
const DRAW_IN := 1.6
## A press that moves less than this (px) is a tap, not a drag.
const TAP := 8.0

## The top bar's height (the title and Back): the map's free part starts under it.
@export var bar_height := 60.0

## Every scenario open, also the locked ones (debug builds; tests may change it).
var show_all := OS.is_debug_build()
## The scenario on the scroll (0: none).
var selected := 0
## The map's view: the map point in the middle of the screen, and pixels per map unit.
var center := Vector2.ZERO
var zoom := 1.0

var _specs: Array[Scenario] = []
var _done: Array[String] = []
var _next := 0
var _places := {}
## Per scenario n (from 2): the road from scenario n - 1's place, in map units.
var _routes := {}
var _pins := {}  # place id -> CampaignPin
var _regions: Array[CampaignRegion] = []
var _glide: Tween
var _pulse := 0.0
## A press on the map: where it started and was last, and whether it became a drag.
var _press := Vector2.ZERO
var _last := Vector2.ZERO
var _pressed := false
var _dragging := false

## The map's picture; a press on it drags the map or rolls the scroll up.
@onready var map_rect: TextureRect = %Map
@onready var route: CampaignRoute = %Route
@onready var scroll: CampaignScroll = %Scroll
@onready var back_button: Button = %BackButton
## Which scenarios are still to come.
@onready var note: Label = %Note
@onready var _regions_box: Control = %Regions
@onready var _pins_box: Control = %Pins


func _ready() -> void:
	visible = false
	_places = Campaign.places()
	route.map = self
	map_rect.gui_input.connect(_on_map_input)
	for r: Dictionary in Campaign.REGIONS:
		var l: CampaignRegion = RegionScene.instantiate()
		_regions_box.add_child(l)
		l.set_data(r)
		_regions.append(l)
	for id: String in _places:
		var p: CampaignPin = PinScene.instantiate()
		_pins_box.add_child(p)
		p.set_data(id, _places[id])
		p.chosen.connect(_on_pin)
		_pins[id] = p
	back_button.pressed.connect(close)
	scroll.scenario_chosen.connect(show_card)
	scroll.play_pressed.connect(_play)
	resized.connect(func() -> void:
		_layout(false)
		if selected > 0 and visible:
			glide_to(_specs[selected - 1].place))  # (a turned or resized screen: the place stays in view)


# --- opening, progress --------------------------------------------------------------------------

## Shows the map with the progress as it is now, the scroll on the next scenario to play.
func open() -> void:
	_specs.clear()
	for n in range(1, Campaign.count() + 1):
		_specs.append(Campaign.scenario(n))
	_routes.clear()
	for n in range(2, _specs.size() + 1):
		if _specs[n - 2].place != _specs[n - 1].place:
			_routes[n] = Campaign.route(_specs[n - 2].place, _specs[n - 1].place)
	_done = Campaign.completed()
	_next = Campaign.next_to_play(_done)
	note.text = "Scenarios %d to %d are still to come." % [Campaign.count() + 1, Campaign.PLANNED] if Campaign.count() < Campaign.PLANNED else ""
	for id: String in _places:
		var list := scenarios_at(id)
		var nums: Array = list.filter(func(n: int) -> bool: return is_open(n)).map(func(n: int) -> String: return str(n))
		(_pins[id] as CampaignPin).show_progress(str(_places[id]["name"]), nums, list.all(func(n: int) -> bool: return Campaign.is_completed(n, _done)))
	var stretches: Array[Dictionary] = []
	for n: int in _routes:
		if not unknown(_specs[n - 2].place) and not unknown(_specs[n - 1].place):
			stretches.append({"points": _routes[n], "done": Campaign.is_completed(n, _done), "next": n == _next})
	route.stretches = stretches
	visible = true
	zoom = _cover()
	center = Campaign.map_size() / 2.0
	route.draw_in = 0.0 if _routes.has(_next) else 1.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(0.3)
	tw.tween_property(route, "draw_in", 1.0, DRAW_IN)
	show_card(_next if _next > 0 else 1)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## Scenario `n` can be played now (unlocked; every one with show_all).
func is_open(n: int) -> bool:
	return Campaign.unlocked(n, _done, show_all)


## The scenarios at place `id`, in order.
func scenarios_at(id: String) -> Array[int]:
	var out: Array[int] = []
	for i in _specs.size():
		if _specs[i].place == id:
			out.append(i + 1)
	return out


## Map units -> this control's pixels (and back).
func to_screen(p: Vector2) -> Vector2:
	return (p - center) * zoom + size / 2.0


## Where place `id`'s pin stands (its centre, in this control); the middle when the map lacks it.
func place_point(id: String) -> Vector2:
	return to_screen(_places[id]["at"]) if _places.has(id) else size / 2.0


func pin(id: String) -> CampaignPin:
	return _pins[id]


## Place `id` isn't open yet, or the map lacks it (Campaign.layout): not shown (no pin, no name, no route to it).
func unknown(id: String) -> bool:
	return not _pins.has(id) or not (_pins[id] as CampaignPin).visible


func sealed(id: String) -> bool:
	return _pins.has(id) and (_pins[id] as CampaignPin).seal.visible


func card_open() -> bool:
	return scroll.is_open()


## The route to scenario `n` (from the one before), in map units ([] if both are at one place).
func route_to(n: int) -> PackedVector2Array:
	return _routes.get(n, PackedVector2Array())


# --- the scroll ---------------------------------------------------------------------------------

func _on_pin(id: String) -> void:
	var list := scenarios_at(id)
	var pick := 0
	for n in list:
		if is_open(n) and (pick == 0 or n == _next):
			pick = n
	show_card(pick if pick > 0 else list[0])


## The scroll for scenario `n` (and its place's other scenarios), the map
## gliding to its place; 0 rolls it up.
func show_card(n: int) -> void:
	selected = n
	if n <= 0:
		scroll.roll_up()
		return
	var spec := _specs[n - 1]
	var entries: Array[Dictionary] = []
	for k in scenarios_at(spec.place):
		entries.append({"n": k, "title": _specs[k - 1].title, "open": is_open(k), "done": Campaign.is_completed(k, _done)})
	var text := spec.blurb if is_open(n) else "Complete the scenario before it to open this one."
	scroll.show_scenario(n, str((_places.get(spec.place, {}) as Dictionary).get("name", "")), entries, Art.tex(spec.portrait), text, is_open(n), Campaign.is_completed(n, _done))
	_unroll.call_deferred()


func _play() -> void:
	if selected > 0 and is_open(selected):
		play.emit(selected)


## The scroll unrolls, the map glides to its place.
func _unroll() -> void:
	if selected <= 0:
		return
	scroll.unroll(bar_height)
	glide_to(_specs[selected - 1].place)


## The map glides so place `id` sits in the middle of the free part of the
## screen (beside or above the scroll), a little closer.
func glide_to(id: String) -> void:
	if not _places.has(id):
		return
	var z := _cover() * FOCUS_ZOOM
	var free := free_rect()
	var want: Vector2 = _places[id]["at"] - (free.get_center() - size / 2.0) / z
	if _glide:
		_glide.kill()
	_glide = create_tween().set_parallel().set_ignore_time_scale(true)
	_glide.tween_property(self, "zoom", z, GLIDE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_glide.tween_method(func(c: Vector2) -> void:
		center = c
		_layout(false), center, _clamped(want, z), GLIDE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## The screen part the scroll leaves free (under the top bar).
func free_rect() -> Rect2:
	var top := bar_height
	if Layout.portrait:
		return Rect2(0, top, size.x, size.y - top - scroll.taken())
	return Rect2(0, top, size.x - scroll.taken(), size.y - top)


# --- the view -----------------------------------------------------------------------------------

## The zoom at which the map just covers the screen.
func _cover() -> float:
	var ms := Campaign.map_size()
	return maxf(size.x / ms.x, size.y / ms.y) if size.x > 0.0 else 1.0


## `c` moved so the map still covers the screen at zoom `z`.
func _clamped(c: Vector2, z: float) -> Vector2:
	var half := size / (2.0 * z)
	var ms := Campaign.map_size()
	return Vector2(clampf(c.x, half.x, maxf(half.x, ms.x - half.x)), clampf(c.y, half.y, maxf(half.y, ms.y - half.y)))


## Everything on the map placed for the view (`snap`: back to covering the screen first).
func _layout(snap := true) -> void:
	if not visible:
		return
	if snap or zoom < _cover():
		zoom = maxf(zoom, _cover())
	center = _clamped(center, zoom)
	map_rect.position = to_screen(Vector2.ZERO)
	map_rect.size = Campaign.map_size() * zoom
	for l in _regions:
		l.place(self)
	for id: String in _places:
		(_pins[id] as CampaignPin).position = place_point(id)
	route.queue_redraw()
	scroll.fit(bar_height)


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse += delta / maxf(Engine.time_scale, 0.001)  # (real time: the backdrop may run slower)
	for id: String in _pins:
		var on := _next > 0 and _specs[_next - 1].place == id
		(_pins[id] as CampaignPin).pulse(1.0 + 0.1 * sin(_pulse * 4.0) if on else 1.0)


# --- input --------------------------------------------------------------------------------------

## Dragging the map pans it (by position differences: see camera_controller.gd);
## a tap on it rolls the scroll up.
func _on_map_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		if mb.pressed:
			_pressed = true
			_dragging = false
			_press = mb.global_position
			_last = mb.global_position
		elif _pressed:
			_pressed = false
			if not _dragging:
				show_card(0)
	elif e is InputEventMouseMotion and _pressed:
		var pos := (e as InputEventMouseMotion).global_position
		if not _dragging and pos.distance_to(_press) > TAP:
			_dragging = true
			if _glide:
				_glide.kill()
		if _dragging:
			center = _clamped(center - (pos - _last) / zoom, zoom)
			_layout(false)
		_last = pos


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed(&"ui_cancel"):
		if card_open():
			show_card(0)
		else:
			close()
	elif event.is_action_pressed(&"confirm"):
		_play()
	elif event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_up"):
		step(-1)
	elif event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"ui_down"):
		step(1)
	else:
		return
	get_viewport().set_input_as_handled()


## The scroll on the open scenario `dir` steps from the chosen one (in the campaign's order).
func step(dir: int) -> void:
	var n := selected if selected > 0 else (_next if _next > 0 else 1)
	var k := n + dir
	while k >= 1 and k <= _specs.size():
		if is_open(k):
			show_card(k)
			return
		k += dir
