class_name SpellBolt
extends Node2D
## A witch's whirling pink bolt. Homes in on its target: a tower's unit gets
## enchanted (no damage); a melee defender or a villager takes damage.

var target: Node
## The witch who cast it (may be gone by the time it hits; left untyped).
var witch = null
var damage := 0.0
var enchant := 0.0
var speed_px := 400.0
## Cast at a wall, gate or wall tower in her way: it takes `damage`.
var at_building := false
var _game: Game
var _sprite: Sprite2D
var _t := 0.0


func launch(p_witch: Enemy, p_target: Node) -> void:
	target = p_target
	witch = p_witch
	_game = p_witch.game
	damage = p_witch.spell_damage()
	var w := p_witch.data() as WitchData
	enchant = w.spell_cooldown * w.enchant_ratio
	speed_px = w.spell_speed * Iso.HALF_W * 1.4
	global_position = p_witch.hit_point() + Vector2(8, -6)
	_sprite = Art.sprite("spell_bolt")
	add_child(_sprite)
	if p_witch.target_village:
		p_witch.target_village.sound("hit", 0.4)


func _aim() -> Vector2:
	if at_building:
		return target.global_position + Vector2(0, -30)
	if target is Tower:
		return (target as Tower).muzzle_position()
	return target.global_position + Vector2(0, -18)


func _process(delta: float) -> void:
	if not is_instance_valid(target):
		queue_free()
		return
	_t += delta
	_sprite.rotation += delta * 9.0  # whirl
	_sprite.scale = Vector2.ONE * 0.5 * (1.0 + 0.15 * sin(_t * 18.0))
	var to := _aim() - global_position
	var step := speed_px * delta
	if to.length() <= step:
		_hit()
		return
	global_position += to.normalized() * step


func _hit() -> void:
	var source: Node = witch if is_instance_valid(witch) else null
	if at_building:
		(target as Building).take_damage(damage, source, Damage.Category.MAGICAL)
	elif target is Tower:
		var t := target as Tower
		if t.garrison:
			t.game.log_for(t, EventLog.Level.DEBUG, "%s bewitched by %s" % [t.game.who(t), t.game.who(source)])
		t.enchant(enchant)
	elif (target.is_in_group(Groups.MELEE_DEFENDERS) or target.is_in_group(Groups.VILLAGERS)) and not target.dead:
		target.take_damage(damage, source, Damage.Category.MAGICAL)  # elementals, the hero, units, villagers
		_game.stats.count(_game.village_of(target), Stats.WITCH_DAMAGE, damage)
	queue_free()
