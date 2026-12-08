class_name HeroLookData
extends Resource
## How the hero looks as she walks, fights and builds (HeroLook;
## docs/items-design.md §6.1): a shadow, an armless body and an arm holding what
## she wields, one arm picture per frame (tools/art/hero_look.py reads the frame
## counts here). Only a picture: it reads her blows, it never times them.
## Built into data/hero/hero.tres (HeroData.look). Never written at runtime.

## hero_arm_<weapon>_walk_<n>; frame 0 is the resting pose.
@export var walk_frames := 0
## Tiles walked per walking frame.
@export var walk_step := 0.0
## hero_arm_<weapon>_swing_<n>.
@export var swing_frames := 0
## The swing frame her blow lands on, the same for every weapon.
@export var strike_frame := 0
## A swing's seconds at haste x1 (haste speeds a swing up as it does her
## cooldown): the frames before the strike frame, the strike frame, the frames
## after it. Together shorter than HeroData.attack_cooldown.
@export var wind_up := 0.0
@export var strike := 0.0
@export var recover := 0.0
## hero_arm_hammer_<n>: building and repairing.
@export var hammer_frames := 0
@export var hammer_frame_time := 0.0
## Pixels her body leans towards her foe on a blow.
@export var lunge := 0.0
## Still pictures of her (library, statistics): the part of her pieces' canvas
## shown, in 1x units from her feet.
@export var still_crop := Rect2i()
