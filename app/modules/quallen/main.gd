extends Visual
## A forest of glowing jellyfish, with the listener floating in the middle of it. Each animal swims
## on its own: it squeezes its bell, shoots up, glides. A beat runs outwards through the forest, and
## whoever is rested answers it with a stroke. The light of a hand warms them. A grip calls the one the
## hand points at: it comes swimming, slowly, and follows the hand; pushed, it drifts off, let go it swims home.
## Before a drop they all pause and sink a little; it falls, and they strike as one, while a slow
## light spreads through the water from where the listener looks. When the listener dances, more and
## more of them strike together in the same time.

const TOP := 6.5  # they leave the water here and come back as deep below
const WAVE := 5.5  # metres per second at which a beat runs outwards
const GLOW := 8.0  # seconds the light of a drop spreads and fades
const PACE := 1.3  # seconds a stroke needs at least, for those who follow a dancer
const PAINTS: Array[Array] = [
	[Color(0.05, 0.55, 1.0), Color(0.85, 0.15, 0.80)],
	[Color(0.45, 0.20, 1.0), Color(1.0, 0.35, 0.40)],
	[Color(0.0, 0.80, 0.65), Color(0.25, 0.35, 1.0)],
	[Color(0.10, 0.35, 1.0), Color(1.0, 0.55, 0.20)],
]
const PAINT_TIME := 55.0  # seconds from one pair of colours to the next


class Jelly:
	var home := Vector2.ZERO
	var y := 0.0
	var rise := 0.0
	var size := 0.5
	var own := 0.0
	var stroke := 0.0  # 0 begins to squeeze, from about 0.75 on it rests
	var squeeze := 0.0
	var light := 0.4
	var hand := 0.0
	var lure := 0.0  # how far it has come to the light
	var drag := Vector3.ZERO
	var off := Vector3.ZERO  # how far a hand has called it from its way
	var speed := Vector3.ZERO
	var kept := 0.0  # 1: a hand has it, or it is still on its way home


const CALL := 1.0  # metres per second at most, when it comes
const HOMEWARD := 0.8

var _time := 0.0
var _mine: Array[Jelly] = [null, null]  # which one each hand has called
var _reach: Array[float] = [3.0, 3.0]  # metres in front of the hand where it is to be
var _palm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _jellies: Array[Jelly] = []
var _waves := PackedFloat32Array()
var _last := 0.0
var _hush := 0.0  # before a drop: 1 is a held breath
var _fell := Audio.drop
var _groove := 0.0  # what share of them follows the dancer
var _bar := 0  # counts their common strokes
var _glows: Array[Vector4] = [Vector4(0, 0, -1, GLOW), Vector4(0, 0, -1, GLOW)]  # where each began, and how long ago
var _place := PackedVector4Array()
var _crown := PackedVector4Array()
var _mood := PackedVector4Array()
var _drag := PackedVector4Array()


func _count() -> int:
	return 64 if rich else 36


func _threads() -> int:
	return 24 if rich else 12


func _bells() -> ArrayMesh:
	return _crowd(_count(), 48 if rich else 24, 18 if rich else 9)


func _strings() -> ArrayMesh:
	return ribbons(_count() * _threads(), 48 if rich else 20)


func ahead() -> Dictionary:
	return {"bell_mesh": _bells(), "thread_mesh": _strings()}


func build() -> void:
	room = true
	peaks = true
	lasting = ["_time"]
	settles = 0.9
	mesh(ball(40.0), "water", -10)
	mesh(once("specks", ribbons.bind(1400 if rich else 400, 1)), "plankton")
	mesh(once("thread_mesh", _strings), "threads")
	mesh(once("bell_mesh", _bells), "bells")
	mats[2].set_shader_parameter("each", float(_threads()))
	for list: PackedVector4Array in [_place, _crown, _mood, _drag]:
		list.resize(64)
	_waves.resize(6)
	_waves.fill(100.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = 11 + int(chance * 1000.0)
	for i in _count():
		var j := Jelly.new()
		var far := 2.1 + 8.2 * sqrt((i + 0.5) / _count())
		j.home = Vector2.from_angle(i * 2.39996 - 1.2) * far
		j.y = dice.randf_range(-TOP, TOP)
		j.size = lerpf(0.24, 0.90, dice.randf() ** 1.7) * lerpf(0.65, 1.30, far / 9.0)
		if i == 0:  # the mother of them all, far enough away to be seen whole
			j.home = Vector2(3.5, -8.5)
			j.y = 1.2
			j.size = 2.3
		j.own = dice.randf()
		j.stroke = dice.randf()
		_jellies.append(j)


## Animals in one mesh: x runs around the bell, y from crown to rim, z is the number.
static func _crowd(count: int, around: int, down: int) -> ArrayMesh:
	var one := grid(around, down).surface_get_arrays(0)
	var points: PackedVector3Array = one[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = one[Mesh.ARRAY_INDEX]
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in count:
		var base := v.size()
		for p in points:
			v.append(Vector3(p.x, p.y, i))
		for c in corners:
			idx.append(base + c)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# --- The hands

func _way(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()


## The one nearest to where the hand points. In open water nobody aims well.
func catch(hand: int) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0:
		return false
	var from := (GpuSim.hands[hand].from as Vector3) - global_position
	var best := 0.45
	for i in _jellies.size():
		var to := Vector3(_place[i].x, _place[i].y, _place[i].z) - from
		var off := to.angle_to(_way(hand)) - atan(_jellies[i].size / maxf(to.length(), 0.3)) + 0.012 * to.length()
		if off < best and _drag[i].w > 0.25 and _jellies[i] not in _mine:
			best = off
			_mine[hand] = _jellies[i]
			_reach[hand] = to.length()
	_palm[hand] = from
	return _mine[hand] != null


func holding(hand: int) -> bool:
	return _mine[hand] != null


## A called one swims to a place before the hand. Pulling the hand back brings it nearer at once,
## pushing it forward sends it away.
func _call(dt: float) -> void:
	for i in 2:
		var j := _mine[i]
		if j == null:
			continue
		if GpuSim.hands.size() <= i or GpuSim.hands[i].on == 0.0 or not host.grips[i] or not host.leading(self):
			_mine[i] = null
			host.plopped.emit(i)
			continue
		var from := (GpuSim.hands[i].from as Vector3) - global_position
		var along := (from - _palm[i]).dot(_way(i))
		_palm[i] = from
		var near := 0.9 + 1.5 * j.size
		_reach[i] = clampf(_reach[i] + along * 7.0 - 0.75 * dt * smoothstep(near, near + 0.6, _reach[i]), minf(near, _reach[i]), 11.0)
	for n in _jellies.size():
		var j := _jellies[n]
		var hand := _mine.find(j)
		j.kept = lerpf(j.kept, 1.0 if hand >= 0 or j.off.length() > 0.25 else 0.0, 1.0 - exp(-dt / 0.5))
		if hand < 0 and j.off == Vector3.ZERO:
			continue
		var here := Vector3(_place[n].x, _place[n].y, _place[n].z)
		var to := -j.off
		if hand >= 0:
			to = (GpuSim.hands[hand].from as Vector3) - global_position + _way(hand) * _reach[hand] - here
		var most := (CALL if hand >= 0 else HOMEWARD) * (0.6 + 0.7 * j.squeeze) + 1.6 * maxf(to.length() - 1.5, 0.0) * float(hand >= 0)
		j.speed = j.speed.lerp((to * 1.6).limit_length(most), 1.0 - exp(-dt / 0.35))
		j.off += j.speed * dt
		if hand < 0 and j.off.length() < 0.02:
			j.off = Vector3.ZERO
			j.speed = Vector3.ZERO


func step(delta: float) -> void:
	_time += delta
	for i in _waves.size():
		_waves[i] += WAVE * delta
	if Audio.beat > _last + 0.25:
		var oldest := 0
		for i in _waves.size():
			if _waves[i] > _waves[oldest]:
				oldest = i
		_waves[oldest] = 0.0
	_last = Audio.beat
	_groove = lerpf(_groove, Body.groove, 1.0 - exp(-delta / 2.5))
	var ease := 0.4 if Audio.tension > _hush else (0.15 if Audio.drop > 0.1 else 1.2)
	_hush = lerpf(_hush, Audio.tension, 1.0 - exp(-delta / ease))
	for i in 2:
		_glows[i].w += delta
	if Audio.drop > _fell + 0.05:
		_strike(Audio.drop)
	_fell = Audio.drop


## All of them at once, each from where its bell happens to be.
func _strike(hard: float) -> void:
	for j in _jellies:
		j.stroke = 0.16 * (0.5 - sin(asin(1.0 - 2.0 * clampf(j.squeeze, 0.0, 1.0)) / 3.0))
		j.rise += (0.4 if gentle else 1.0) * hard * sqrt(j.size)
	var looks: Vector3 = Body.read("head.looks")
	_glows.reverse()
	_glows[0] = Vector4(looks.x, looks.y, looks.z, 0.0) if looks.length() > 0.5 else Vector4(0, 0, -1, 0)


## How bright a drop makes it in this direction. The water has the same, see water.gdshader.
func _glow(way: Vector3) -> float:
	var sum := 0.0
	for g in _glows:
		var x := way.angle_to(Vector3(g.x, g.y, g.z)) - PI * g.w / GLOW
		sum += smoothstep(0.5, 0.0, x) * smoothstep(-1.3, 0.0, x) * smoothstep(0.0, 1.0, g.w) * smoothstep(GLOW, GLOW * 0.4, g.w)
	return sum


## Here `grab` is already the one of this frame.
func turned(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var nearer := pow(2.0, -0.8 * pull)
	var beats := 1.0  # from one common stroke to the next: 1, 2 or 4
	while beats * Audio.clock.period < PACE:
		beats *= 2.0
	var bar := floori((Audio.clock.position + 0.15 / Audio.clock.period) / beats)  # it takes a moment to squeeze
	var together := bar != _bar
	_bar = bar
	var current := Vector3(sin(_time * 0.13), 0, cos(_time * 0.09))
	_call(dt)
	for i in _jellies.size():
		var j := _jellies[i]
		var slow := sqrt(0.5 / j.size)  # large ones take their time
		var sway := Vector2(sin(_time * 0.11 + j.own * 40.0), cos(_time * 0.09 + j.own * 70.0)) * 0.7
		var own := Vector3(j.home.x + sway.x, j.y, j.home.y + sway.y)
		var far := own.length()

		# The stroke. A beat passing by wakes whoever has rested; without music they swim on slowly.
		var follows := j.own < _groove * 1.05
		var waits := _hush > 0.15 and j.stroke > 0.75
		if not waits:  # and nobody makes up for it, or they would all strike when no drop comes
			var pace := 0.55 * slow * (0.55 + 0.9 * Audio.energy) * (1.0 + 0.8 * j.kept)
			j.stroke += dt * (maxf(pace, 0.9 / (beats * Audio.clock.period)) if follows else pace)
		var called := follows and together
		for w in _waves:
			called = called or (not follows and w >= far and w - WAVE * delta < far)
		if not waits and (j.stroke > 1.5 or (called and j.stroke > 0.72)):
			j.stroke = 0.0
		var goal := smoothstep(0.0, 0.16, j.stroke) * (1.0 - smoothstep(0.20, 0.75, j.stroke))
		goal -= 0.4 * _hush  # they draw breath: wide open
		j.squeeze += (goal - j.squeeze) * (1.0 - exp(-dt / 0.05))
		if j.stroke < 0.18:
			j.rise += dt * 2.6 * sqrt(j.size) * (0.7 + 0.6 * Audio.bass)
		j.rise *= exp(-dt * 1.3)
		j.y += (j.rise + 0.04 - 0.30 * _hush) * dt * (1.0 - j.kept)
		if j.y > TOP:
			j.y -= 2.0 * TOP

		# Light follows its part of the spectrum, but slowly: nothing here may flash.
		var band := 2 + (i * 7) % 52
		var glow := _glow(grab * own)
		j.light += (clampf(Audio.bands[band] * 1.2, 0.0, 1.0) + glow - j.light) * (1.0 - exp(-dt / 0.7))

		# The light of a hand: they warm up first, then come nearer.
		var to := (grab * own).normalized()
		var hand := 0.0
		for lamp in host.lamps:
			hand += lamp.w * exp(-to.distance_squared_to(Vector3(lamp.x, lamp.y, lamp.z)) * 9.0)
		j.hand += (maxf(minf(hand, 1.0), 0.3 * float(j in _mine)) - j.hand) * (1.0 - exp(-dt / 0.35))
		j.lure += (minf(hand, 1.0) * (1.0 - j.kept) - j.lure) * (1.0 - exp(-dt / 1.6))
		own *= lerpf(nearer, minf(nearer, (1.5 + 2.0 * j.size) / maxf(far, 0.1)), 0.75 * j.lure)

		var at := grab * own + j.off
		var lean := Vector3(sin(_time * 0.23 + j.own * 50.0) * 0.28, 1.0, cos(_time * 0.19 + j.own * 30.0) * 0.28)
		lean += grab.inverse() * (j.speed * Vector3(0.9, 0.3, 0.9)).limit_length(0.9)  # crown first, where it swims
		var pull_back := (-spin.cross(at) * 0.55).limit_length(3.5 * j.size + 0.6) + grab * current * 0.9 * j.size - (j.speed * 0.5).limit_length(1.2 * j.size)
		pull_back.y += 0.8 * j.size * _hush  # sinking, the threads float up
		j.drag += (pull_back - j.drag) * (1.0 - exp(-dt / 0.45))
		var there := maxf(smoothstep(TOP, TOP - 2.5, absf(j.y)), j.kept)
		_place[i] = Vector4(at.x, at.y, at.z, j.size)
		var crown := (grab * lean).normalized()
		_crown[i] = Vector4(crown.x, crown.y, crown.z, j.squeeze)
		# Half the light, as from a hand that only moves, already warms them for all to see.
		_mood[i] = Vector4(j.light, smoothstep(0.25, 0.85, j.own), smoothstep(0.0, 0.5, j.hand), j.stroke)
		_drag[i] = Vector4(j.drag.x, j.drag.y, j.drag.z, there)

	var turn := fposmod(_time / PAINT_TIME, PAINTS.size())
	var part := smoothstep(0.45, 1.0, fposmod(turn, 1.0))
	var paint := PAINTS[int(turn)]
	var next := PAINTS[(int(turn) + 1) % PAINTS.size()]
	for m in mats:
		m.set_shader_parameter("clock", _time)
		m.set_shader_parameter("tone_a", _rgb((paint[0] as Color).lerp(next[0], part)))
		m.set_shader_parameter("tone_b", _rgb((paint[1] as Color).lerp(next[1], part)))
	mats[0].set_shader_parameter("glows", _glows)
	mats[1].set_shader_parameter("waves", _waves)
	for m: ShaderMaterial in [mats[2], mats[3]]:
		m.set_shader_parameter("place", _place)
		m.set_shader_parameter("crown", _crown)
		m.set_shader_parameter("mood", _mood)
		m.set_shader_parameter("drag", _drag)


## A Color would be converted on its way into the shader.
static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
