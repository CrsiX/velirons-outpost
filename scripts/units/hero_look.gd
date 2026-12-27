class_name HeroLook
extends RefCounted
## The hero's figure (docs/items-design.md §6.1): her shadow, her armless body
## (Unit.sprite) and an arm holding what she wields, shown in frames
## (HeroData.look, data/hero/hero.tres; the art: tools/art/hero_look.py). The arm walks, swings
## and hammers. Only a picture: it reads her blows (Hero.blow_in,
## blow_foreseen, on_blow) and never times them, so the swing's wind-up starts
## when her cooldown is about to run out and the strike frame meets the blow.
## Co-op clients play the swings the host sends (Replicator.hero_swing).

const SHADOW := "hero_shadow"
## Cropped still pieces for dress_rect, by art name.
static var _crops := {}

var hero: Hero
var arm: Sprite2D
var shadow: Sprite2D
## Co-op client: the host says she is hammering (Replicator, "hm").
var net_hammering := false

## The swing being played: seconds into it (haste-scaled); -1: none.
var _t := -1.0
## A client's swing runs at the host's haste for it.
var _net_rate := 1.0
var _weapon := ""
## Her blow came (the strike frame is earned), or the wind-up is going back.
var _struck := false
var _abort := false
var _walked := 0.0
var _last_pos := Vector2.INF
var _hammer_t := 0.0
## What the arm shows now: _show_arm builds the art name only when one changes.
var _arm_weapon := ""
var _arm_pose := ""
var _arm_frame := -1


func _init(h: Hero) -> void:
	hero = h
	shadow = Art.sprite(SHADOW)
	shadow.show_behind_parent = true
	hero.add_child(shadow)
	hero.move_child(shadow, 0)
	arm = Art.sprite(arm_art(hero.worn(ItemData.Slot.WEAPON), "walk", 0))
	arm.scale = Vector2.ONE  # (inside her body's sprite, which is drawn at half scale)
	hero.sprite.add_child(arm)


## The arm picture for `weapon` (an item id, data/items/, or "hammer") in `pose`
## ("walk", "swing"; the hammer has its frames alone), frame `i`.
static func arm_art(weapon: String, pose: String, i: int) -> String:
	if weapon == "hammer":
		return "hero_arm_hammer_%d" % i
	return "hero_arm_%s_%s_%d" % [weapon, pose, i]


# --- every frame -------------------------------------------------------------------------------

func update(delta: float) -> void:
	var look := HeroData.instance().look
	if _t >= 0.0:
		_swing(delta)
	if _t >= 0.0:
		_show_arm(_weapon, "swing", swing_frame(_t))
	elif hero.hammering():
		_hammer_t += delta
		_show_arm("hammer", "", int(_hammer_t / look.hammer_frame_time) % look.hammer_frames)
	else:
		_hammer_t = 0.0
		_show_arm(hero.worn(ItemData.Slot.WEAPON), "walk", _walk_frame())
	arm.flip_h = hero.sprite.flip_h
	if not hero.game.is_client and _t < 0.0 and hero.blow_foreseen():
		var lead := look.wind_up
		if hero.blow_in() > 0.0 and hero.blow_in() <= lead:
			_start(lead - hero.blow_in())


## Shows the arm picture arm_art names, unless the arm shows it already.
func _show_arm(weapon: String, pose: String, frame: int) -> void:
	if frame == _arm_frame and weapon == _arm_weapon and pose == _arm_pose:
		return
	_arm_weapon = weapon
	_arm_pose = pose
	_arm_frame = frame
	Art.apply(arm, arm_art(weapon, pose, frame))
	arm.scale = Vector2.ONE


## The walking frame: 0 standing; walking, by the distance walked (0, 1, 0, 2, ...).
func _walk_frame() -> int:
	var p := hero.grid_pos
	if _last_pos != Vector2.INF and hero.moving:
		_walked += p.distance_to(_last_pos)
	_last_pos = p
	if not hero.moving:
		_walked = 0.0
		return 0
	var n := HeroData.instance().look.walk_frames
	var k := int(_walked / HeroData.instance().look.walk_step) % (2 * (n - 1))
	return 0 if k % 2 == 0 else k / 2 + 1


# --- swings ------------------------------------------------------------------------------------

## A swing is being played (its wind-up, strike or way back).
func swinging() -> bool:
	return _t >= 0.0


## Ends a swing at once: her figure whole again, the arm at rest.
func stop() -> void:
	_t = -1.0
	_spin(0.0)
	_show_arm(hero.worn(ItemData.Slot.WEAPON), "walk", 0)


## A swing's three parts: before the strike frame, the strike frame, after it.
static func _parts() -> Array[float]:
	var look := HeroData.instance().look
	return [look.wind_up, look.strike, look.recover]


## A swing starts `t` seconds in (the host; the clients hear of it).
func _start(t: float) -> void:
	_t = t
	_struck = false
	_abort = false
	_weapon = hero.worn(ItemData.Slot.WEAPON)
	if hero.game.replicator and hero.game.replicator.hosting:
		hero.game.replicator.hero_swing(hero, [_weapon, snappedf(t, 0.01), snappedf(hero.blow_rate(), 0.01), hero.sprite.flip_h])


## Her blow lands now (Hero._strike): the strike frame, whether or not a
## wind-up saw it coming.
func on_blow() -> void:
	var w := _parts()[0]
	if _t < 0.0 or _abort or _t > w:
		_start(w)  # (unforeseen: straight from the strike frame)
	_t = w
	_struck = true
	_lunge()


## Co-op client: the host's swing [weapon, start, haste, facing left].
func net_swing(d: Array) -> void:
	if d.size() < 4:
		_t = -1.0  # (the host's wind-up went back)
		return
	_weapon = str(d[0])
	_t = float(d[1])
	_net_rate = float(d[2])
	_struck = true  # (a client plays it through)
	_abort = false
	hero.sprite.flip_h = bool(d[3])
	if _t >= _parts()[0]:
		_lunge()


## Moves the swing on by one frame; _t is -1 once it is over.
func _swing(delta: float) -> void:
	var p := _parts()
	var rate := _net_rate if hero.game.is_client else hero.blow_rate()
	var before := _t
	_t += delta * rate * (-1.0 if _abort else 1.0)
	if not hero.game.is_client and not _struck and not _abort and _t >= p[0]:
		if hero.blow_foreseen():
			_t = p[0] - 0.001  # (her blow is due: hold until it lands)
		else:
			_abort = true  # (no blow after all: back through the wind-up)
			if hero.game.replicator and hero.game.replicator.hosting:
				hero.game.replicator.hero_swing(hero, [])
	if hero.game.is_client and before < p[0] and _t >= p[0]:
		_lunge()
	var total := p[0] + p[1] + p[2]
	if _t < 0.0 or _t >= total:
		_t = -1.0
		_spin(0.0)
		return
	_spin(_t / total if ItemData.find(_weapon).has_effect(&"circle_radius") else 0.0)


## The swing frame `t` seconds in: the wind-up's frames, the strike frame
## (HeroLookData.strike_frame, the same for every weapon), the way back.
static func swing_frame(t: float) -> int:
	var p := _parts()
	var s := HeroData.instance().look.strike_frame
	var after := HeroData.instance().look.swing_frames - s - 1
	if t < p[0]:
		return mini(int(t / p[0] * s), s - 1)
	if t < p[0] + p[1]:
		return s
	return s + 1 + mini(int((t - p[0] - p[1]) / p[2] * after), after - 1)


## The great axe's whirl: her figure narrows to nothing, turns and widens
## again, twice over the swing (`k`: how far into it; 0: none).
func _spin(k: float) -> void:
	var w := cos(TAU * k)
	var sx := signf(w) * maxf(absf(w), 0.03) if k > 0.0 else 1.0
	hero.sprite.scale = Vector2(0.5 * sx, 0.5)


## Her body leans towards her foe for a moment.
func _lunge() -> void:
	var dx := HeroData.instance().look.lunge * (-1.0 if hero.sprite.flip_h else 1.0)
	var tw := hero.rig_tween()
	tw.tween_property(hero.rig, "position:x", dx, 0.08)
	tw.tween_property(hero.rig, "position:x", 0.0, 0.12)


# --- what a blow leaves where it lands -----------------------------------------------------

## The small effect of her weapon where a blow lands (ItemData.blow_fx;
## none for her plain sword): on `foe`, or on each of `hits` (the mace's
## two), round her (the great axe's circle), along the thrust (the lance).
func blow_fx(foe: Enemy, hits: Array) -> void:
	var kind := hero.worn_item(ItemData.Slot.WEAPON).blow_fx
	if kind == "" or not is_instance_valid(foe):
		return
	var g := hero.game
	match kind:
		"blow_sweep":
			var circle := hero.worn_with(&"circle_radius")
			Combat.burst(g, kind, hero.position, circle.circle_radius if circle != null else 1.0)
		"blow_thud":
			for e: Variant in hits:
				if is_instance_valid(e):
					Combat.burst(g, kind, (e as Enemy).global_position, 0.3)
		"blow_thrust":
			Combat.burst(g, kind, foe.hit_point(), 0.3, (foe.hit_point() - hero.global_position).angle())
		_:
			Combat.burst(g, kind, foe.hit_point(), 0.3)


## Where a thrown axe lands (Hero._throw).
func throw_fx(at: Vector2) -> void:
	var kind := hero.worn_item(ItemData.Slot.WEAPON).blow_fx
	if kind != "":
		Combat.burst(hero.game, kind, at, 0.3)


# --- still pictures (the library, the statistics, a cutscene) ---------------------------------

## Is `art` a hero's body (unit_hero, unit_hero_c<i>), shown with her shadow and arm?
static func is_body(art: String) -> bool:
	return art == "unit_hero" or art.begins_with("unit_hero_c")


## Her figure standing with her own sword: shadow, `body`, arm.
static func still_pieces(body: String) -> Array[String]:
	return [SHADOW, body, arm_art(ItemData.default_id(ItemData.Slot.WEAPON), "walk", 0)]


## `r` (a TextureRect) shows the hero `body` put together from her pieces,
## cut to her figure (HeroLookData.still_crop) so she fills it like other units.
static func dress_rect(r: TextureRect, body: String) -> void:
	var pieces := still_pieces(body)
	r.texture = _cropped(pieces[1])
	for i in [0, 2]:
		var layer := TextureRect.new()
		layer.texture = _cropped(pieces[i])
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.expand_mode = r.expand_mode
		layer.stretch_mode = r.stretch_mode
		layer.show_behind_parent = i == 0
		r.add_child(layer)


## Cut from the image, not an AtlasTexture: the stripped engine has no AtlasTexture.
static func _cropped(art: String) -> Texture2D:
	if _crops.has(art):
		return _crops[art]
	var c := HeroData.instance().look.still_crop
	var m := Art.info(art)
	var region := Rect2i(
		roundi((float(c.position.x) + float(m.ax)) * 2.0), roundi((float(c.position.y) + float(m.ay)) * 2.0),
		c.size.x * 2, c.size.y * 2)
	var t := ImageTexture.create_from_image(Art.tex(art).get_image().get_region(region))
	_crops[art] = t
	return t


## The hero `body` as a figure in the world (a cutscene's actor): her pieces
## one on another, feet at the origin.
static func still_figure(body: String) -> Node2D:
	var n := Node2D.new()
	var pieces := still_pieces(body)
	n.add_child(Art.sprite(pieces[0]))
	var b := Art.sprite(pieces[1])
	n.add_child(b)
	var a := Art.sprite(pieces[2])
	a.scale = Vector2.ONE
	b.add_child(a)
	return n
