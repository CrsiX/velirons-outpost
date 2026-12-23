class_name CampaignScroll
extends Control
## The campaign map's parchment scroll for the chosen place, between two wooden rods: the place's
## name, its scenarios (CampaignRow), the chosen one's portrait and line, and Play. Landscape: it
## stands on the right, unrolling down from its top rod; portrait: a sheet along the bottom,
## unrolling up from its bottom rod. The map fills it (show_scenario) and places it (fit).

## A scenario's row was tapped.
signal scenario_chosen(n: int)
signal play_pressed

const RowScene := preload("campaign_row.tscn")

## The scroll's width in landscape, and its distance from the screen's right edge.
@export var width := 330.0
@export var side_margin := 12.0
## Portrait: its distance from the screen's edges.
@export var sheet_margin := 8.0
## Seconds it takes to unroll.
@export var unroll_time := 0.25

## The scenario shown (0: rolled up).
var shown := 0
## Scenario number -> its row (the shown place's only).
var rows := {}

## 0..1: how far it is unrolled.
var _roll := 1.0

@onready var parchment: PanelContainer = %Parchment
@onready var place_name: Label = %PlaceName
@onready var portrait: TextureRect = %Portrait
@onready var blurb: Label = %Blurb
@onready var play_button: Button = %PlayButton
@onready var _rows_box: VBoxContainer = %Rows
@onready var _rods: Array[ColorRect] = [%TopRod, %BottomRod]


func _ready() -> void:
	roll_up()
	play_button.pressed.connect(play_pressed.emit)


func is_open() -> bool:
	return parchment.visible


## Scenario `n` at place `place`, with the place's scenarios (`entries`: n, title, open, done).
func show_scenario(n: int, place: String, entries: Array[Dictionary], picture: Texture2D, text: String, can_play: bool, replay: bool) -> void:
	shown = n
	_set_shown(true)
	place_name.text = place
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	rows.clear()
	for e in entries:
		var k: int = e["n"]
		var row: CampaignRow = RowScene.instantiate()
		_rows_box.add_child(row)
		row.set_data(k, str(e["title"]), bool(e["open"]), bool(e["done"]), k == n)
		row.pressed.connect(scenario_chosen.emit.bind(k))
		rows[k] = row
	portrait.texture = picture
	blurb.text = text
	play_button.disabled = not can_play
	play_button.text = "Play again" if replay else "Play"


func roll_up() -> void:
	shown = 0
	_set_shown(false)


## Unrolls it, placed under a top bar of height `bar`.
func unroll(bar: float) -> void:
	if not is_open():
		return
	parchment.reset_size()
	fit(bar)
	var tw := parchment.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void:
		_roll = v
		_roll_rods(), 0.05, 1.0, unroll_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Placed for this control's size, under a top bar of height `bar`.
func fit(bar: float) -> void:
	if not is_open():
		return
	var vp := size
	var sz := parchment.get_combined_minimum_size()
	if Layout.portrait:
		parchment.size = Vector2(vp.x - 2.0 * sheet_margin, sz.y)
		parchment.position = Vector2(sheet_margin, vp.y - sz.y - sheet_margin)
	else:
		parchment.size = Vector2(width, sz.y)
		parchment.position = Vector2(vp.x - width - side_margin, clampf((vp.y + bar - sz.y) / 2.0, bar + 10.0, maxf(bar + 10.0, vp.y - sz.y - 14.0)))
	_roll_rods()


## How much of the screen it takes: its width beside the map (landscape) or its height over the
## bottom (portrait); 0 when rolled up.
func taken() -> float:
	if not is_open():
		return 0.0
	if Layout.portrait:
		return parchment.get_combined_minimum_size().y + 2.0 * sheet_margin
	return width + 2.0 * side_margin


func _set_shown(on: bool) -> void:
	parchment.visible = on
	for rod in _rods:
		rod.visible = on


## The parchment as far as it is unrolled, the rods at its two edges.
func _roll_rods() -> void:
	var up := Layout.portrait
	parchment.pivot_offset = Vector2(parchment.size.x / 2.0, parchment.size.y if up else 0.0)
	parchment.scale = Vector2(1, _roll)
	var shown_h := parchment.size.y * _roll
	var top := parchment.position.y + (parchment.size.y - shown_h if up else 0.0)
	for i in 2:
		var rod := _rods[i]
		rod.size = Vector2(parchment.size.x + 14.0, 10.0)
		rod.position = Vector2(parchment.position.x - 7.0, top - 6.0 if i == 0 else top + shown_h - 4.0)
