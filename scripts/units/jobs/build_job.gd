class_name BuildJob
extends CivilianJob
## Rest -> claim the next construction site -> walk there -> build -> walk home.
## `efficiency` scales the work speed (the hero builds more slowly). Several
## builders may work one site; whoever's work finishes it completes it, and
## the others go straight on to the next job near by.

enum State { RESTING, TO_SITE, BUILDING, RETURNING }

var state := State.RESTING
var site: Building = null
var efficiency := 1.0
var _work_acc := 0.0


func _init(p_efficiency: float = 1.0) -> void:
	efficiency = p_efficiency


func tick(delta: float) -> void:
	match state:
		State.RESTING:
			w.rest_timer -= delta
			if w.rest_timer > 0.0:
				return
			w.rest_timer = 1.0  # re-check for work once a second
			if _take_next():
				state = State.TO_SITE
		State.TO_SITE:
			if not _site_valid():
				_next_or_home()
				return
			if w.step_path(delta):
				state = State.BUILDING
				w._set_moving(false)
		State.BUILDING:
			if not _site_valid():
				_next_or_home()
				return
			w.build_motion(delta)
			_work_acc += delta
			if _work_acc >= 1.0:
				_work_acc -= 1.0
				w.on_action(HeroData.XpAction.BUILD_SECOND)
			if site.add_progress(delta * work_speed()):
				w.village.construction.complete(site)
				_next_or_home()
		State.RETURNING:
			if w.step_path(delta):
				w.arrive_home()
				state = State.RESTING
				w.rest_timer = Config.BUILDER_REST


## Claims the best job it can walk to (within `max_dist` tiles) and heads
## out; a job it finds no way to is given back (skipped for a while) and the
## next one tried. False if there is none.
func _take_next(max_dist := INF) -> bool:
	var c := w.village.construction
	for _i in c.queue.size():
		var s := c.claim(w, max_dist, work_speed())
		if s == null:
			return false
		if w.head_out(s.work_tile()):
			site = s
			return true
		c.release(s, w, true)
	return false


## How fast it builds: its efficiency (the hero: slower), and Master builders.
func work_speed() -> float:
	return efficiency * (1.0 + w.village.adv_bonus("build_speed"))


func _site_valid() -> bool:
	return is_instance_valid(site) and site.has_work() and site.builder_crew.has(w.get_instance_id())


## Done (or the job was finished by others): a job close by, straight on to
## it with no rest at home first; else home.
func _next_or_home() -> void:
	site = null
	w.sprite.rotation = 0.0
	if _take_next(Config.BUILD_QUEUE_CHAIN_RADIUS):
		state = State.TO_SITE
	else:
		_go_home()


func _go_home() -> void:
	site = null
	state = State.RETURNING
	w.sprite.rotation = 0.0
	w.head_home()


func status() -> String:
	match state:
		State.TO_SITE: return "walking to a site"
		State.BUILDING: return "building"
		State.RETURNING: return "returning"
	return "resting"


## Out in the field after a load: the next site from here, else home.
func resume() -> void:
	if _take_next():
		state = State.TO_SITE
		return
	_go_home()


func on_evade() -> void:
	# The site keeps its progress; any builder can pick it up again later.
	# Fled from too often, it drops a bucket (Construction.release).
	if is_instance_valid(site) and site.builder_crew.has(w.get_instance_id()):
		w.village.construction.release(site, w, false, true)
	reset()


func reset() -> void:
	if is_instance_valid(site) and site.builder_crew.has(w.get_instance_id()):
		w.village.construction.release(site, w, false)
	site = null
	state = State.RESTING
	w.sprite.rotation = 0.0


func is_idle() -> bool:
	return state == State.RESTING
