extends Visual
## String art: straight threads between two rings tie themselves into one figure after the
## other, on black while the music is quiet and before a deep glowing sky when it is loud.
## Before a drop the threads are drawn into tight strands; it lets them go, so that they swing,
## and breaks the day. A fist takes hold of the threads it points at and pulls them close or pushes
## them away, and they swing when it lets go. A pinch spins new ones out of the hand.
## One stands on a frame like that of an embroidery: a hoop with pins, glass, and three pictures of
## threads below it, one deeper than the other. From the pins a wreath of threads leans out to the
## figures, twisted into a bowl, with as many petals as the figure has corners. Every step sends a
## ring of light over the glass, past the hoop and out along these threads. Before a drop the
## wreath is wrung tight.

const FIGURES := 6
const STAY := 9.0  # seconds a figure stands
const WEAVE := 11.0  # seconds to tie the next one
const ANGLES := [120.0, 144.0, 108.0, 72.0, 90.0, 135.0]  # degrees, a new one every eight beats
const NIGHT := 28.0  # neon on black, as long as the music stays as it is
const DAY := 20.0  # before a coloured sky
const SWEEP := 7.0  # seconds for the border to travel around the listener
const HOOP := 2.2  # metres to the pins, as in frame.gdshaderinc
const AHEAD := 14.0  # seconds before a drop from which on the night waits for it
var _time := 0.0
var _loud := Audio.energy
var _usual := 0.5  # how loud this piece mostly is
var _over := 0.0  # how much of this night or day has passed, 0 to 1
var _swept := 1.0  # how far the border has come
var _day := false  # it is day, or dawns
var _breaks := false  # a drop has brought it
var _dawns := false  # and will, as soon as night has fallen
var _axis := Vector3.FORWARD  # along which the border travels
var _fallen := Audio.drop
var _since := 99.0  # seconds since the last drop
var _hard := 0.0  # how hard it was
var _tied := 0.0  # seconds spent on the figures
var _taut := 0.0  # how far the threads are drawn together into strands
var _taut_speed := 0.0
var _dance := 0.0  # follows the groove of the listener over seconds
var _plucks: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # how far each hand has drawn them, and the speed of that
var _fists: Array[bool] = [false, false]
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where they closed
var _near := Vector2.ONE  # how much closer they bring the threads
var _drum := Node3D.new()
var _tint := 0.0
var _turns := 0
var _clock := 0.0
var _angle := 2.0
var _loose := 0.0
var _span := 1.0  # beats from one run of light to the next
var _soft := 0.0  # broad and faint instead of thin and bright: whatever sweeps past would flicker


func build() -> void:
	room = true
	peaks = true
	whole = true
	lasting = ["_clock", "_angle", "_loose", "_span", "_usual"]
	var threads := 1536 if rich else 768
	_tied = floorf(chance * FIGURES) * (STAY + WEAVE)
	_tint = chance
	hand_light = 0.25  # more of it, and thin threads flicker past a head that sways
	mesh(ball(40.0), "threads_ground", -10)
	mesh(once("ribbons", ribbons.bind(threads + threads / 8, 10)), "threads").get_surface_override_material(0) \
		.set_shader_parameter("N", float(threads))
	add_child(_drum)
	mesh(once("frame", _frame), "drum").reparent(_drum, false)
	mesh(once("strings", ribbons.bind(440 + 288 + 24 + 72, 6)), "strings", 1).reparent(_drum, false)
	mesh(once("pane", _pane), "glass", 2).reparent(_drum, false)
	while _time < float(OS.get_environment("KR_THREADS")):  # for tests
		_time += 0.1
		_tie(0.1)
		_pass_the_day(0.1)


## The bowl under the glass and the hoop around it, turned from one outline. uv.x is 1 on the hoop.
static func _frame() -> ArrayMesh:
	var line: Array[Vector3] = [Vector3(0.0, -0.86, 0), Vector3(0.8, -0.84, 0), Vector3(1.4, -0.72, 0), Vector3(1.85, -0.46, 0), Vector3(2.1, -0.16, 0), Vector3(HOOP - 0.03, 0.0, 0)]
	for i in 13:
		var a := PI - TAU * i / 12.0
		line.append(Vector3(HOOP + 0.02 + cos(a) * 0.058, sin(a) * 0.058, 1))
	const PARTS := 120
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size():
		for k in PARTS + 1:
			var way := Vector3(sin(TAU * k / PARTS), 0, cos(TAU * k / PARTS))
			var out := cos(PI - TAU * (i - 6) / 12.0) if line[i].z > 0.5 else 0.0
			var up := sin(PI - TAU * (i - 6) / 12.0) if line[i].z > 0.5 else 1.0
			st.set_uv(Vector2(line[i].z, 0))
			st.set_normal(way * out + Vector3.UP * up)
			st.add_vertex(way * line[i].x + Vector3.UP * line[i].y)
	for i in line.size() - 1:
		if line[i].z != line[i + 1].z:
			continue
		for k in PARTS:
			var a := i * (PARTS + 1) + k
			for n: int in [a, a + 1, a + PARTS + 1, a + 1, a + PARTS + 2, a + PARTS + 1]:
				st.add_index(n)
	return st.commit()


static func _pane() -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = HOOP
	c.bottom_radius = HOOP
	c.height = 0.002  # with none at all its normals would be undefined
	c.cap_bottom = false
	c.radial_segments = 96
	c.rings = 0
	return c


## Loud music brings the day and keeps it, quiet music the night. While nothing changes, the
## clock does it. The border crosses every spot once and slowly, along a new axis each time.
## A drop breaks the day, from the horizon ahead: so if there is time it is night before.
func _pass_the_day(delta: float) -> void:
	_loud = Audio.sane(lerpf(_loud, Audio.energy, 1.0 - exp(-delta / 4.0)), 0.0, "loud")
	_usual = Audio.sane(lerpf(_usual, Audio.energy, 1.0 - exp(-delta / 40.0)), 0.0, "usual")
	_since += delta
	if Audio.drop > _fallen + 0.05:
		_since = 0.0
		_hard = Audio.drop
		_dawns = true
	_fallen = Audio.drop
	_swept = minf(_swept + delta / SWEEP, 1.0)
	if _swept < 1.0:
		return
	if _dawns:
		_dawns = false
		if not _day:
			_turn(true)
		return
	if _till_drop() < AHEAD:
		if _day and _till_drop() > SWEEP and _since > 15.0:
			_turn()
		return
	var wish := clampf((_loud / maxf(_usual, 0.05) - 1.0) * 4.0, -1.0, 1.0) * (-1.0 if _day else 1.0)
	_over += delta / (DAY if _day else NIGHT) * (1.0 + wish * absf(wish) * (5.0 if wish > 0.0 else 1.0))
	if _over >= 1.0:
		_turn()


func _turn(breaks := false) -> void:
	_over = 0.0
	_swept = 0.0
	_day = not _day
	_breaks = breaks
	_turns += 1
	_axis = Vector3(sin(_turns * 1.9), 0.55 * cos(_turns * 0.85), -cos(_turns * 1.9)).normalized()
	if breaks:
		var looks: Vector3 = Body.read("head.looks") if Body.on("head.looks") else Vector3.FORWARD
		looks.y = -0.2
		_axis = looks.normalized() if Vector2(looks.x, looks.z).length() > 0.2 else Vector3.FORWARD


static func _till_drop() -> float:
	return Audio.score.coming(Score.DROP, Audio.clock.time + Audio.offset)


## No new figure is begun that a drop would find half tied, nor while one rings out.
func _tie(delta: float) -> void:
	var on := fposmod(_tied, STAY + WEAVE)
	if on < STAY and on + delta >= STAY and (_till_drop() < WEAVE + 3.0 or _since < 6.0):
		return
	_tied += delta


func step(delta: float) -> void:
	_time += delta
	_pass_the_day(delta)
	_tie(delta)
	# Drawn tight before a drop, they spring apart and swing for a while. With a dancer they
	# draw together and let go in time. Swinging sideways, a web like this one would flicker.
	var dt := minf(delta, 0.05)
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-delta / 3.0))
	var sway := 0.32 * _dance * (0.5 - 0.5 * cos(Audio.clock.position * TAU / 4.0))
	var goal := maxf(pow(Audio.tension, 0.7), sway) * (0.5 if gentle else 0.85)
	_taut_speed += ((goal - _taut) * 25.0 - _taut_speed * (5.5 if gentle else 1.8)) * dt
	_taut += _taut_speed * dt
	for i in 2:
		var goal_of := 0.5 * host.lamps[i].w
		var close := 1.0
		if _fists[i]:
			if not host.grips[i] or GpuSim.hands[i].on == 0.0:
				_fists[i] = false
				host.plopped.emit(i)
			else:
				var pulled := (GpuSim.hands[i].from as Vector3).distance_to(global_position) - _from[i].distance_to(global_position)
				goal_of = 1.5
				close = clampf(0.62 + pulled * 1.6, 0.28, 1.35)
		_near[i] = lerpf(_near[i], close, 1.0 - exp(-dt / 0.12))
		_plucks[i].y += ((goal_of - _plucks[i].x) * 34.0 - _plucks[i].y * 2.2) * dt
		_plucks[i].x += _plucks[i].y * dt
	_clock += delta * (1.0 - 0.75 * Audio.tension) * (0.5 + 1.2 * Audio.energy) * lerpf(1.0, Audio.surge, 0.6)
	var at := fposmod(_tied / (STAY + WEAVE), FIGURES)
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
	var gaps: float = 0.0 if Audio.tension > 0.05 or _since < 8.0 else [0.0, 0.5, 0.0, 0.38][int(_time / 11.0) % 4]
	_loose = lerpf(_loose, gaps, 1.0 - exp(-delta * 0.6))
	# In fast music the light runs on every other beat only: three times a second would be a flicker.
	if fposmod(clock.position, 2.0) < 0.12:
		_span = 2.0 if clock.period < (0.45 if _span > 1.5 else 0.43) else 1.0
	var moves := maxf(smoothstep(0.08, 0.35, Body.read("head.speed") as float), maxf(host.lamps[0].w, host.lamps[1].w))
	_soft = lerpf(_soft, moves, 1.0 - exp(-delta / (0.3 if moves > _soft else 1.5)))
	var where := 1.24 - 0.4 * sqrt(_swept) - 2.08 * _swept * _swept if _breaks else lerpf(1.25, -1.25, _swept)  # a dawn is slow where one looks
	_drum.transform = Transform3D(basis.inverse(), basis.inverse() * Vector3(0, Body.ground, 0))
	for mat in mats:
		mat.set_shader_parameter("nearer", _near)
		mat.set_shader_parameter("steps", Body.steps)
		mat.set_shader_parameter("ground", Body.ground)
		mat.set_shader_parameter("burst", _since)
		mat.set_shader_parameter("burst_hard", _hard * (0.5 if gentle else 1.0))
		for i in 2:
			var to := host.lamps[i]
			mat.set_shader_parameter("pluck%d" % i, Vector4(to.x, to.y, to.z, _plucks[i].x))
		for p: Array in [["border", Vector4(_axis.x, _axis.y, _axis.z, where)],
				["sides", Vector2(1.0, 0.0) if _day else Vector2(0.0, 1.0)], ["hue", _tint + Audio.phase * 0.006 + (figure + weave) * 0.17],
				["figures", Vector2(figure, (figure + 1) % FIGURES)], ["weave", weave], ["clock", _clock], ["angle", _angle],
				["times", 2.0 + floorf(m) + part], ["gaps", _loose], ["soft", _soft], ["taut", _taut], ["melts", 0.24 if _breaks else 0.13],
				["ring", fposmod(clock.position / _span, 1.0) if steady else 1.0 - Audio.beat]]:
			mat.set_shader_parameter(p[0], p[1])


## In a window the mouse turns the whole figure instead.
func catch(hand: int) -> bool:
	if not host.worn or not host.leading(self) or GpuSim.hands[hand].on == 0.0:
		return false
	_fists[hand] = true
	_from[hand] = GpuSim.hands[hand].from
	return true


func holding(hand: int) -> bool:
	return _fists[hand]
