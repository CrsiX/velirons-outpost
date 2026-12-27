class_name HeroButton
extends RichButton
## The top bar's hero button (docs/ui-design.md): her XP, and her health along
## its bottom, green from half up, yellow down to a fifth, then red; reddened
## while she is down. A tap opens her panel (the Hud connects `pressed`).

## The button's tint while she is down.
const DOWN_TINT := Color(1, 0.55, 0.5)

var _hero: Hero
## Seconds until the next refresh while shown (XP and health change all the time).
var _tick := 0.0

## Her health, drawn along the bottom of the button.
@onready var health_bar: Control = %HealthBar


func _ready() -> void:
	super()
	health_bar.draw.connect(_draw_health)


## Shows `v`'s hero (the local player's village).
func bind_village(v: Village) -> void:
	if _hero:
		_hero.changed.disconnect(refresh)
		_hero.rest_healed.disconnect(health_bar.queue_redraw)
	_hero = v.hero
	_hero.changed.connect(refresh)
	_hero.rest_healed.connect(health_bar.queue_redraw)
	refresh()


func refresh() -> void:
	if _hero == null:
		return
	rich_text = "{xp} %d" % _hero.xp
	modulate = DOWN_TINT if _hero.dead else Color.WHITE
	health_bar.queue_redraw()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0 and is_visible_in_tree():
		_tick = Config.UI_REFRESH
		refresh()


## Green from half health up, yellow down to a fifth, then red.
static func hp_color(share: float) -> Color:
	if share >= 0.5:
		return Color("6fc24a")
	return Color("e8c23a") if share >= 0.2 else Color("e0503a")


## Her share of HP (0 while she is down).
func hp_share() -> float:
	return 0.0 if _hero.dead else clampf(_hero.hp / maxf(_hero.max_hp(), 1.0), 0.0, 1.0)


func _draw_health() -> void:
	if _hero == null:
		return
	var r := Rect2(Vector2.ZERO, health_bar.size)
	var share := hp_share()
	var radius := int(r.size.y / 2.0) + 1
	health_bar.draw_style_box(_bar_box(Color("3a2a10"), radius, Color("15110d")), r.grow(1.5))
	if share > 0.0:
		var fill := Rect2(r.position, Vector2(r.size.x * share, r.size.y))
		health_bar.draw_style_box(_bar_box(hp_color(share), mini(radius - 1, int(fill.size.x / 2.0))), fill)


static func _bar_box(color: Color, radius: int, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(2)
	return sb
