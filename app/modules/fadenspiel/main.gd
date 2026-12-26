extends Visual
## String art: straight threads between two rings tie themselves into one figure after the
## other, by turns bright on dark and dark on bright.

const FIGURES := 6
const STAY := 9.0  # seconds a figure stands
const WEAVE := 11.0  # seconds to tie the next one
const ANGLES := [120.0, 144.0, 108.0, 72.0, 90.0, 135.0]  # degrees, a new one every eight beats
const NIGHT := 20.0  # neon on black
const DAY := 13.0  # dark on a glowing ground
const SWEEP := 7.0  # seconds for the border to travel around the listener
var _time := 0.0
var _day_time := 0.0
var _clock := 0.0
var _angle := 2.0
var _loose := 0.0
var _span := 1.0  # beats from one run of light to the next


func build() -> void:
	whole = true
	lasting = ["_clock", "_angle", "_loose", "_span"]
	var threads := 1536 if rich else 768
	hand_light = 0.25  # more of it, and thin threads flicker past a head that sways
	mesh(ball(40.0), "threads_ground", -10)
	mesh(once("ribbons", ribbons.bind(threads + threads / 8, 10)), "threads").get_surface_override_material(0) \
		.set_shader_parameter("N", float(threads))
	_time = float(OS.get_environment("KR_THREADS"))
	_day_time = _time


func step(delta: float) -> void:
	_time += delta
	_day_time += delta
	_clock += delta * (0.5 + 1.2 * Audio.energy) * lerpf(1.0, Audio.surge, 0.6)
	var at := fposmod(_time / (STAY + WEAVE), FIGURES)
	var figure := int(at)
	var weave := clampf(((at - figure) * (STAY + WEAVE) - STAY) / WEAVE, 0.0, 1.0)
	var clock := Audio.clock
	var steady := clock.confidence > 0.35
	var bar := int(clock.position / (8.0 * _span)) if steady else int(_time / 5.0)
	# It turns every thread at once, so it may only creep (see threads.gdshader).
	var ahead := deg_to_rad(ANGLES[posmod(bar, ANGLES.size())]) - _angle
	_angle = Audio.sane(_angle + clampf(ahead * 0.5, -0.09, 0.09) * delta, 2.0, "angle")
	# The multiplier rests on whole numbers, where the figure closes.
	var m := pingpong(_time * 0.045, 5.0)
	var part := smoothstep(0.15, 1.0, fposmod(m, 1.0))
	_loose = lerpf(_loose, [0.0, 0.5, 0.0, 0.38][int(_time / 11.0) % 4], 1.0 - exp(-delta * 0.6))
	# In fast music the light runs on every other beat only: three times a second would be a flicker.
	if fposmod(clock.position, 2.0) < 0.12:
		_span = 2.0 if clock.period < (0.45 if _span > 1.5 else 0.43) else 1.0
	# Night and day. The border runs along a new axis each time.
	var round_time := NIGHT + DAY + 2.0 * SWEEP
	var turns := int(_day_time / round_time)
	var t := fposmod(_day_time, round_time)
	var dawn := t < NIGHT + SWEEP + DAY * 0.5
	var done := clampf((t - NIGHT) / SWEEP if dawn else (t - NIGHT - SWEEP - DAY) / SWEEP, 0.0, 1.0)
	var axis := Vector3(sin(turns * 2.4 + (0.0 if dawn else 1.9)), 0.55 * cos(turns * 1.7), -cos(turns * 2.4 + (0.0 if dawn else 1.9))).normalized()
	for mat in mats:
		for p: Array in [["border", Vector4(axis.x, axis.y, axis.z, lerpf(1.25, -1.25, done))],
				["sides", Vector2(1.0, 0.0) if dawn else Vector2(0.0, 1.0)], ["hue", Audio.phase * 0.006 + (figure + weave) * 0.17],
				["figures", Vector2(figure, (figure + 1) % FIGURES)], ["weave", weave], ["clock", _clock], ["angle", _angle],
				["times", 2.0 + floorf(m) + part], ["gaps", _loose],
				["ring", fposmod(clock.position / _span, 1.0) if steady else 1.0 - Audio.beat]]:
			mat.set_shader_parameter(p[0], p[1])
