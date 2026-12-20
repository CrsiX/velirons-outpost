extends Node2D
## A short effect drawn in code: an exploding fireball (flash, fire ring and
## sparks), an ice mage's frost blast (a pale blue ring), a healing ring, a
## warp blink, a puff of dark smoke, an acolyte's beam of light from straight
## above, a flash of holy light from a blow, a
## warrior's war cry (red-orange rings rushing out to its reach), a water
## monster's splash as it dives or comes up, leaves flying off a tree that
## wakes up as a wrathwood, a Legion soldier's last breath (release), or
## the crown's curse breaking loose (curse: dark tendrils creeping out and a
## shadow rising, slower), or dust kicked up (a charging rider's hooves, a
## mount falling), or stakes of wood shooting up from the ground (Murder
## holes), or what a hero's weapon leaves where its blow lands (blow_*: small
## and quick, ItemData.blow_fx). Fades out on its own.

const LIFE := 0.55
## Kinds that last longer than LIFE.
const LIVES := {"curse": 2.4, "blow_flame": 0.3, "blow_holy": 0.3, "blow_poison": 0.4, "blow_cleave": 0.35,
	"blow_thud": 0.35, "blow_thrust": 0.22, "blow_sweep": 0.3, "blow_chips": 0.35}

var kind := "explosion"
var radius := 1.0
## Which way it points (radians, on screen): the lance's thrust.
var angle := 0.0
var _t := 0.0
var _life := LIFE
var _sparks: Array[Vector2] = []


func setup(p_kind: String, p_radius: float, p_angle := 0.0) -> void:
	kind = p_kind
	radius = p_radius
	angle = p_angle
	_life = float(LIVES.get(kind, LIFE))
	z_index = 6
	# A hero's blow effect rolls its own dice: the game's random sequence (her
	# blocks, critical hits) stays as it was without it.
	var rng := RandomNumberGenerator.new() if kind.begins_with("blow_") else null
	for i in 14:
		var jitter := rng.randf() if rng else randf()
		var length := rng.randf_range(0.6, 1.0) if rng else randf_range(0.6, 1.0)
		_sparks.append(Vector2.from_angle(TAU * i / 14.0 + jitter * 0.3) * length)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _t >= _life:
		queue_free()


func _draw() -> void:
	var k := _t / _life
	var rx := radius * Iso.HALF_W * (0.3 + 0.7 * k)
	var fade := 1.0 - k
	match kind:
		"explosion":
			draw_circle(Vector2.ZERO, rx * 0.55 * (1.0 - k * 0.5), Color(1.0, 0.95, 0.6, 0.8 * fade))
			_ellipse(rx, Color(1.0, 0.5, 0.1, 0.9 * fade), 6.0)
			_ellipse(rx * 0.7, Color(0.9, 0.2, 0.05, 0.7 * fade), 4.0)
			for s in _sparks:
				var p := Vector2(s.x * rx * 1.1, s.y * rx * 0.55 - 20.0 * k)
				draw_circle(p, 3.0 * fade + 1.0, Color(1.0, 0.8, 0.3, fade))
		"heal":
			_ellipse(rx, Color(0.4, 1.0, 0.5, 0.8 * fade), 4.0)
			_ellipse(rx * 0.6, Color(0.7, 1.0, 0.7, 0.5 * fade), 3.0)
			for s in _sparks.slice(0, 6):
				draw_string(ThemeDB.fallback_font, Vector2(s.x * rx * 0.8 - 5.0, s.y * rx * 0.4 - 30.0 * k), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.6, 1.0, 0.6, fade))
		"warp":
			_ellipse(rx * 0.5 * (1.0 - k) + 6.0, Color(0.75, 0.5, 1.0, 0.9 * fade), 4.0)
			_ellipse(rx * 0.3, Color(0.9, 0.8, 1.0, 0.6 * fade), 2.0)
		"smoke":  # a vampire changing shape: dark puffs drifting out and up
			for s in _sparks:
				var p := Vector2(s.x * rx * 0.9, s.y * rx * 0.45 - 18.0 * k)
				draw_circle(p, 7.0 + 6.0 * k, Color(0.16, 0.08, 0.14, 0.7 * fade))
			draw_circle(Vector2.ZERO, rx * 0.35 * (1.0 - k) + 4.0, Color(0.55, 0.1, 0.18, 0.5 * fade))

		"holy_beam":  # a thin golden beam falling from high above, a flash where it lands
			var w := 7.0 * (1.0 - k * 0.6)
			var top := Vector2(0.0, -260.0)
			draw_line(top, Vector2.ZERO, Color(1.0, 0.9, 0.45, 0.35 * fade), w * 2.6)
			draw_line(top, Vector2.ZERO, Color(1.0, 0.97, 0.8, 0.95 * fade), w)
			draw_circle(Vector2.ZERO, 10.0 * (1.0 - k) + 4.0, Color(1.0, 0.98, 0.85, 0.9 * fade))
			_ellipse(rx * 0.6, Color(1.0, 0.85, 0.35, 0.8 * fade), 3.0)
			for s in _sparks.slice(0, 7):
				draw_circle(Vector2(s.x * rx * 0.5, s.y * rx * 0.25 - 26.0 * k), 2.0 * fade + 1.0, Color(1.0, 0.95, 0.6, fade))
		"holy_flash":  # an Inquisitor's blow: a burst of white-gold light and a cross of rays
			draw_circle(Vector2(0.0, -14.0), rx * 0.45 * (1.0 - k * 0.4), Color(1.0, 0.97, 0.75, 0.7 * fade))
			var l := 10.0 + 22.0 * k
			draw_line(Vector2(0.0, -14.0 - l), Vector2(0.0, -14.0 + l), Color(1.0, 0.9, 0.45, fade), 3.0)
			draw_line(Vector2(-l * 0.7, -14.0), Vector2(l * 0.7, -14.0), Color(1.0, 0.9, 0.45, fade), 3.0)
			_ellipse(rx * 0.8, Color(1.0, 0.85, 0.35, 0.6 * fade), 2.5)
		"splash":  # a water monster diving or coming up: a white ring and droplets
			_ellipse(rx, Color(0.85, 0.95, 1.0, 0.8 * fade), 3.0)
			_ellipse(rx * 0.55, Color(0.6, 0.8, 1.0, 0.6 * fade), 2.0)
			for s in _sparks.slice(0, 9):
				var p := Vector2(s.x * rx * 0.8, s.y * rx * 0.4 - 30.0 * sin(k * PI))
				draw_circle(p, 2.5 * fade + 0.8, Color(0.8, 0.93, 1.0, fade))
		"release":  # a Legion soldier falls: a pale breath goes out of it and rises
			for s in _sparks.slice(0, 5):
				var p := Vector2(s.x * rx * 0.35, -26.0 * k - absf(s.y) * 8.0)
				draw_circle(p, 3.5 + 5.0 * k, Color(0.92, 0.95, 1.0, 0.55 * fade))
		"leaves":  # a tree waking up: leaves whirl out and drift down
			for i in _sparks.size():
				var s := _sparks[i]
				var p := Vector2(s.x * rx * 1.2, s.y * rx * 0.6 - 30.0 * sin(k * PI) + 24.0 * k)
				var col := Color(0.24, 0.42, 0.18, fade) if i % 3 else Color(0.55, 0.45, 0.16, fade)
				var a := k * 9.0 + i
				draw_line(p - Vector2.from_angle(a) * 4.0, p + Vector2.from_angle(a) * 4.0, col, 3.5)
		"curse":  # black-violet tendrils creeping out along the floor, a shadow rising
			var reach := radius * Iso.HALF_W * (0.2 + 0.8 * sqrt(k))
			var fade_in := minf(1.0, k * 4.0) * (1.0 - k * k)
			for i in _sparks.size():
				var s := _sparks[i]
				var pts := PackedVector2Array()
				for j in 6:
					var f := float(j) / 5.0
					var wob := sin(f * 6.0 + i + k * 5.0) * 6.0 * f
					pts.append(Vector2(s.x * reach * f + wob, s.y * reach * 0.5 * f))
				draw_polyline(pts, Color(0.16, 0.04, 0.2, 0.85 * fade_in), 4.0 - 2.0 * k, true)
				draw_polyline(pts, Color(0.45, 0.12, 0.55, 0.5 * fade_in), 1.5, true)
			draw_circle(Vector2(0.0, -30.0 * k), 14.0 + 18.0 * k, Color(0.1, 0.02, 0.12, 0.45 * fade_in))
		"frost":
			# An ice mage's frost blast: a pale blue ring out to its radius, ice shards on the ground.
			var reach := radius * Iso.HALF_W * (0.3 + 0.7 * sqrt(k))
			_ellipse_fill(reach, Color(0.7, 0.88, 1.0, 0.22 * fade))
			_ellipse(reach, Color(0.75, 0.9, 1.0, 0.85 * fade), 3.5)
			_ellipse(reach * 0.6, Color(0.55, 0.78, 1.0, 0.5 * fade), 2.0)
			for s in _sparks.slice(0, 10):
				var p := Vector2(s.x * reach * 0.85, s.y * reach * 0.42)
				draw_line(p, p + Vector2(0.0, -7.0 * (1.0 - k) - 2.0), Color(0.88, 0.96, 1.0, fade), 2.0)
		"war_cry":  # a warrior's shout: rings rushing out to the cry's reach, short strokes on the way
			var reach := radius * Iso.HALF_W * (0.15 + 0.85 * sqrt(k))
			_ellipse(reach, Color(1.0, 0.45, 0.15, 0.85 * fade), 5.0)
			_ellipse(reach * 0.7, Color(1.0, 0.7, 0.3, 0.6 * fade), 3.0)
			for s in _sparks.slice(0, 10):
				var p := Vector2(s.x * reach, s.y * reach * 0.5)
				draw_line(p * 0.82 + Vector2(0, -18), p + Vector2(0, -18), Color(1.0, 0.55, 0.2, fade), 2.5)
		"spikes":  # Murder holes: sharpened stakes of wood shoot up out of the ground, then sink back
			var rise := minf(1.0, k * 5.0) * (1.0 - maxf(0.0, k - 0.6) / 0.4)
			var spread := radius * Iso.HALF_W * 0.6
			draw_circle(Vector2.ZERO, spread * 0.8, Color(0.22, 0.15, 0.08, 0.5 * fade))
			var bases: Array[Vector2] = []
			for i in 7:
				bases.append(Vector2(_sparks[i * 2].x * spread, _sparks[i * 2].y * spread * 0.5))
			bases.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)  # (back ones first)
			for base in bases:
				var tip := base + Vector2(base.x * 0.25, -60.0 * radius * rise)  # (stakes grow with the radius)
				var side := Vector2(7.5 * radius, 0.0)
				var stake := PackedVector2Array([base - side, base + side, tip])
				draw_colored_polygon(stake, Color(0.62, 0.43, 0.22, fade))
				draw_colored_polygon(PackedVector2Array([base, base + side, tip]), Color(0.45, 0.3, 0.15, fade))
				stake.append(base - side)
				draw_polyline(stake, Color(0.1, 0.07, 0.04, fade), 2.0, true)
				draw_circle(tip, 2.5 * radius, Color(0.9, 0.8, 0.6, fade))
		"blow_flame":  # a burning blade's blow: a small flare and a few tongues of flame
			draw_circle(Vector2.ZERO, 7.0 * (1.0 - k) + 2.0, Color(1.0, 0.6, 0.15, 0.85 * fade))
			draw_circle(Vector2.ZERO, 3.5 * (1.0 - k) + 1.0, Color(1.0, 0.92, 0.55, fade))
			for s in _sparks.slice(0, 4):
				var p := Vector2(s.x * 7.0, -4.0 - 10.0 * k + s.y * 3.0)
				draw_line(p, p + Vector2(0.0, -4.0 * fade - 1.0), Color(1.0, 0.5, 0.1, fade), 2.5)
		"blow_holy":  # a blessed blade's blow: a small spark of light where it strikes
			draw_circle(Vector2.ZERO, 6.0 * (1.0 - k) + 1.5, Color(1.0, 0.97, 0.8, 0.9 * fade))
			var l := 4.0 + 7.0 * k
			for i in 4:
				var d := Vector2.from_angle(PI / 4.0 + i * PI / 2.0)
				draw_line(d * 2.0, d * l, Color(1.0, 0.9, 0.5, fade), 1.6)
		"blow_poison":  # a poisoned blade's blow: a few green drops flicked off
			for s in _sparks.slice(0, 5):
				var p := Vector2(s.x * 9.0 * k, -3.0 + 14.0 * k * k + s.y * 3.0)
				draw_circle(p, 1.8 * fade + 0.6, Color(0.5, 0.85, 0.25, fade))
		"blow_cleave":  # a cleaver's blow: a dark red spatter
			for s in _sparks.slice(0, 6):
				var p: Vector2 = s * (3.0 + 8.0 * k)
				draw_line(p * 0.6, p, Color(0.55, 0.05, 0.08, fade), 2.0)
				draw_circle(p, 1.4 * fade + 0.4, Color(0.62, 0.08, 0.1, fade))
		"blow_thud":  # a mace's blow: a thud on the ground under the one it hits
			_ellipse(5.0 + 9.0 * k, Color(0.75, 0.68, 0.55, 0.7 * fade), 2.0)
			for s in _sparks.slice(0, 4):
				draw_circle(Vector2(s.x * 9.0 * (0.4 + k), s.y * 3.0 - 3.0 * k), 2.0 + 2.5 * k, Color(0.52, 0.44, 0.34, 0.5 * fade))
		"blow_thrust":  # a lance's thrust: a short streak along it, a glint at its point
			var d := Vector2.from_angle(angle)
			draw_line(d * (-14.0 + 6.0 * k), d * 3.0, Color(1.0, 1.0, 1.0, 0.7 * fade), 2.0)
			draw_circle(d * 3.0, 2.5 * fade + 0.5, Color(1.0, 0.98, 0.9, fade))
		"blow_sweep":  # a great axe's circle: a faint ring sweeping round her
			var reach := radius * Iso.HALF_W * (0.3 + 0.12 * k)  # (close round her: a hint, not the whole circle)
			var pts := PackedVector2Array()
			for i in 25:
				var a := -PI / 2.0 + TAU * 0.85 * (float(i) / 24.0) * minf(1.0, k * 3.0)
				pts.append(Vector2(cos(a) * reach, sin(a) * reach * 0.5 - 10.0))
			draw_polyline(pts, Color(0.95, 0.95, 1.0, 0.45 * fade), 1.6, true)
		"blow_chips":  # a thrown axe striking: a few chips and a spark
			draw_circle(Vector2.ZERO, 3.0 * fade + 0.5, Color(1.0, 0.95, 0.75, fade))
			for s in _sparks.slice(0, 4):
				var p: Vector2 = s * (3.0 + 9.0 * k) + Vector2(0.0, 6.0 * k * k)
				draw_line(p, p + s * 2.5, Color(0.55, 0.42, 0.28, fade), 1.8)
		"dust":  # brown-grey puffs low on the ground, drifting out and fading
			for s in _sparks.slice(0, 8):
				var p := Vector2(s.x * rx * 0.9, s.y * rx * 0.4 - 6.0 * k)
				draw_circle(p, 4.0 + 6.0 * k, Color(0.52, 0.44, 0.34, 0.55 * fade))


func _ellipse_fill(rx: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		pts.append(Vector2(cos(a) * rx, sin(a) * rx * 0.5))
	draw_colored_polygon(pts, col)


func _ellipse(rx: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		pts.append(Vector2(cos(a) * rx, sin(a) * rx * 0.5))
	draw_polyline(pts, col, w, true)
