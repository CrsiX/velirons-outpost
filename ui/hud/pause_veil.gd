class_name PauseVeil
extends Control
## Co-op only (docs/ui-design.md): while the game is paused, the map and the HUD
## below the top bar turn grey (%Gray: everything drawn before it), and a
## client sees "Paused by the host" (%Banner). The Hud decides when it covers
## and where the top bar ends, and keeps it under the toasts and dialogs; the
## banner draws over everything in the HUD (z_index), so it stays in colour.

## Room between the top bar and the banner.
@export var banner_gap := 60.0

## A client: the host paused the game (its snapshots say so).
var host_paused := false

@onready var gray: ColorRect = %Gray
@onready var banner: Label = %Banner


func _ready() -> void:
	gray.visible = false
	banner.visible = false
	Layout.bleed(gray)


## The host paused or went on (clients).
func set_host_paused(v: bool) -> void:
	host_paused = v
	banner.visible = v


## Greys out what lies below `top` (the top bar's lower edge, in the HUD's coordinates), or not.
func cover(on: bool, top: float) -> void:
	gray.visible = on
	if on:
		gray.offset_top = top
		banner.offset_top = top + banner_gap
