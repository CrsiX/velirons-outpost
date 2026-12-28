class_name SummonerBehavior
extends MilitaryBehavior
## Summons elementals (earth, fire or a druid's thornlings, SummonData; the unit's "summon")
## next to its post while enemies are within the post's range or sight: a tower,
## or the summoner itself standing outside its barracks. Level-ups speed up
## summoning, raise the cap and make *newly* summoned elementals stronger
## (existing ones keep their stats). The summoner has no attack of its own.

const SUMMON_SCRIPT := preload("res://scripts/units/summon.gd")

var summons: Array[Summon] = []
var _timer := Cooldown.new(1.0)


func tick(post: Node, unit: MilitaryUnit, delta: float) -> void:
	_prune()
	_timer.tick(delta * unit.rate(post.game, post.act_center()))
	if not _timer.is_ready():
		return
	if summons.size() >= roundi(unit.stat(MilitaryData.Stat.MAX_SUMMONS)):
		return
	var sight := maxf(post.act_range(), post.sight_radius())
	var threats := enemies_near(post, sight, unit)
	if threats.is_empty():
		return
	_timer.restart(unit.stat(MilitaryData.Stat.INTERVAL))
	post.face(threats[0].grid_pos)
	var kind := String((unit.data() as SummonerData).summon)
	var sm := SummonData.find(StringName(kind))
	var e: Summon = SUMMON_SCRIPT.new()
	e.village = post.village
	var home := Vector2i(Vector2(post.act_center()).round())
	e.setup(post.game, home, post.outer_tile(), unit.stat(MilitaryData.Stat.SUMMON_HP) * sm.hp, unit.stat(MilitaryData.Stat.SUMMON_DAMAGE) * sm.damage, kind)
	if unit.has_stat(MilitaryData.Stat.ROOT):
		e.root_time = unit.stat(MilitaryData.Stat.ROOT)
	e.tower = post if post is Tower else null
	e.uid = post.game.next_id("elemental")
	e.nid = post.game.register(e)
	post.village.events.debug("summoned %s by %s on %s" % [e.label(), unit.label(), post.label()])
	post.game.world.objects.add_child(e)
	summons.append(e)
	post.recoil()
	post.village.sound("recruit", 0.2)


## Drops dead or freed elementals. The lambda parameter is deliberately
## untyped: a freed object can't be passed as a Summon, which would
## make filter() fail (this happened when summons died while the tower was
## bewitched and not ticking).
func _prune() -> void:
	summons = summons.filter(func(s) -> bool: return is_instance_valid(s) and not s.dead)


func on_leave(post: Node, unit: MilitaryUnit) -> void:
	# Without their summoner the elementals crumble back into the earth.
	for s in summons:
		if is_instance_valid(s) and not s.dead:
			if post and is_instance_valid(post):
				post.village.events.debug("%s crumbles: %s left %s" % [s.label(), unit.label(), post.label()])
			s.crumble()
	summons.clear()
	_timer = Cooldown.new(1.0)


func info_lines(unit: MilitaryUnit) -> Array[String]:
	_prune()
	var sm := SummonData.find((unit.data() as SummonerData).summon)
	return [
		"Summons every %.1f s, up to %d at once (%d active)" % [unit.stat(MilitaryData.Stat.INTERVAL), roundi(unit.stat(MilitaryData.Stat.MAX_SUMMONS)), summons.size()],
		"New %ss: %.0f hp, %.0f damage%s" % [sm.display_name.to_lower(), unit.stat(MilitaryData.Stat.SUMMON_HP) * sm.hp, unit.stat(MilitaryData.Stat.SUMMON_DAMAGE) * sm.damage,
			", each blow roots for %.1f s" % unit.stat(MilitaryData.Stat.ROOT) if unit.has_stat(MilitaryData.Stat.ROOT) else ""],
	]
