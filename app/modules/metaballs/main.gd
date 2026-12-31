extends Visual
## A cluster of melting metal. A pulled trigger blows up a ball at the hand; let go, it hovers
## there. A grip takes it, the swing of the arm throws it. The cluster draws it in, and it merges.
## Before a drop all of it melts into a single trembling ball, which bursts when that falls.

enum Ball { GROWS, HOVERS, HELD, FLIES, MERGED }
const BALLS := 8
const CLEAR := 0.7  # metres that stay free in front of the face
var _balls := PackedVector4Array()
var _thrown: Array[Dictionary] = []  # balls from the hands
var _dent := PackedVector3Array()  # how far each ball of the cluster is knocked away
var _dent_v := PackedVector3Array()
var _swell := 0.0
var _wide := 0.84  # metres from the middle to each ball; louder music drives them apart
var _one := 0.0  # how far they have melted into one
var _burst := 0.0  # how far the last drop drives them out
var _reach := 0.84  # _wide with both of these
var _speed := 0.0  # of that
var _clock := 0.0
var _form := 0.0  # of the lamps


func build() -> void:
	_clock = chance * 600.0
	_form = chance * 100.0
	edges = true
	made_of = PIXELS
	peaks = true
	settles = 1.2
	pinned = mesh(ball(14.0), "metaballs")
	pinned.position = Vector3(0, 0, -2.5)


func light() -> void:
	mats[0].set_shader_parameter("rays", rays)
	mats[0].set_shader_parameter("bounces", [2, 3, 5][level])


func step(delta: float) -> void:
	_balls.resize(8 + BALLS)
	_dent.resize(8)
	_dent_v.resize(8)
	var dt := minf(delta, 0.03)
	_swell *= exp(-dt * 3.0)
	_wide = lerpf(_wide, 0.84 + 0.22 * Audio.energy, 1.0 - exp(-dt / 0.8))
	_gather(dt)
	var t := Audio.phase * 0.6
	var turn := Basis.from_euler(Vector3(t * 0.23, t * 0.35, 0))
	for i in 8:
		var f := float(i)
		_dent_v[i] = (_dent_v[i] - _dent[i] * 32.0 * dt) * exp(-dt * 2.4)
		_dent[i] += _dent_v[i] * dt
		# Each has a corner of a turning cube to itself and strays from it just far enough to
		# touch a neighbour now and then.
		var home := Vector3(1 - 2 * (i & 1), 1 - (i & 2), 1 - (i & 4) / 2) / sqrt(3.0) * _reach * (1.0 + 0.25 * _burst * sin(f * 2.4))
		var p := turn * home + Vector3(sin(t * (0.7 + f * 0.09) + f * 2.4), sin(t * (0.9 - f * 0.05) + f * 1.7),
			cos(t * (0.6 + f * 0.07) + f * 3.1)) * 0.33 * (1.0 - _one) + _dent[i]
		p += home.normalized() * 0.08 * _one * _one * sin(_clock * (24.0 + f * 1.7) + f * 2.1)
		var size := 0.21 + 0.13 * Audio.bands[4 + i * 6] + 0.07 * Audio.beat + 0.07 * _swell
		p = _past_me(p, size)
		_balls[i] = Vector4(p.x, p.y, p.z, size)
	_hand_balls(dt)
	for i in _thrown.size():
		var at: Vector3 = (_thrown[i].at as Vector3) * grab
		if _thrown[i].state == Ball.MERGED:
			at = _past_me(at, _thrown[i].size)
		_balls[8 + i] = Vector4(at.x, at.y, at.z, (_thrown[i].size as float) + 0.05 * Audio.beat + 0.10 * Audio.bands[6 + i * 5])
	mats[0].set_shader_parameter("many", 8 + _thrown.size())
	mats[0].set_shader_parameter("balls", _balls)
	_form = fmod(_form + dt * (0.06 + 0.14 * Audio.energy), TAU * 100.0)
	mats[0].set_shader_parameter("form", _form)


func _gather(delta: float) -> void:
	_clock = fmod(_clock + delta, 600.0)
	var much := 0.5 if gentle else 1.0
	var fell := Audio.drop * much
	var goal := Audio.tension * much * (1.0 - fell)
	# When the drop does not come after all, they part slowly.
	_one = lerpf(_one, goal, 1.0 - exp(-delta / (0.25 if goal > _one or Audio.drop > 0.1 else 1.6)))
	_burst = lerpf(_burst, fell, 1.0 - exp(-delta / (0.1 if fell > _burst else 1.0)))
	_speed += ((lerpf(_wide + _burst * (0.3 + 0.8 * Audio.wide), 0.08, _one) - _reach) * 30.0 - _speed * 7.5) * delta
	_reach += _speed * delta


## No ball comes nearer to the listener's face than this, however far they burst.
func _past_me(p: Vector3, size: float) -> Vector3:
	if not Body.on("head.place"):
		return p
	var me := ((Body.read("head.place") as Vector3) - pinned.position) * grab
	return me + (p - me).normalized() * maxf(p.distance_to(me), maxf(size, 0.0) + CLEAR)


## Where a ball sits at a hand, seen from the middle of the cluster.
func _tip(hand: int, size: float) -> Vector3:
	var h := GpuSim.hands[hand]
	var from: Vector3 = h.from
	return from + ((h.to as Vector3) - from).normalized() * (0.12 + maxf(size, 0.0)) - pinned.global_position


## A fresh grip: is there a ball at this hand, or in its line of sight?
func catch(hand: int) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0:
		return false
	var from := (GpuSim.hands[hand].from as Vector3) - pinned.global_position
	var dir := ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()
	var best := {}
	var least := 1.0
	for b in _thrown:
		var at: Vector3 = b.at
		var off := at.distance_to(_tip(hand, b.size)) / (0.35 + maxf(b.size, 0.0))
		if b.state in [Ball.HOVERS, Ball.FLIES] and (at - from).dot(dir) > 0.0:
			off = minf(off, (at - from - dir * (at - from).dot(dir)).length() / (maxf(b.size, 0.0) + 0.15))
		if b.state == Ball.HELD or (b.state == Ball.GROWS and b.hand != hand):
			continue
		if off < least:
			least = off
			best = b
	if best.is_empty():
		return false
	best.state = Ball.HELD
	best.hand = hand
	best.v = Vector3.ZERO
	return true


func holding(hand: int) -> bool:
	return _thrown.any(func(b: Dictionary) -> bool: return b.state == Ball.HELD and b.hand == hand)


func _hand_balls(delta: float) -> void:
	for i in GpuSim.hands.size():
		var pulled: float = GpuSim.hands[i].grab
		var own := _thrown.filter(func(b: Dictionary) -> bool: return b.hand == i and b.state in [Ball.GROWS, Ball.HELD])
		if host.leading(self) and pulled > 0.5 and own.is_empty():
			if _thrown.size() < BALLS:
				_thrown.append({"state": Ball.GROWS, "hand": i, "at": _tip(i, 0.0), "v": Vector3.ZERO, "size": -0.05, "age": 0.0, "own": randf() * TAU})
			else:
				for b in _thrown:  # no room: the oldest one in the cluster dissolves
					if b.state == Ball.MERGED:
						b.age = 1000.0
						break
	for b in _thrown:
		var at: Vector3 = b.at
		var v: Vector3 = b.v
		b.age += delta
		match b.state:
			Ball.GROWS, Ball.HELD:
				if b.state == Ball.GROWS:
					b.size = minf(b.size + delta * 0.14, 0.17)
				var next := at.lerp(_tip(b.hand, b.size), 1.0 - exp(-delta * 22.0))
				v = v.lerp((next - at) / maxf(delta, 0.004), 1.0 - exp(-delta * 22.0))
				at = next
				if b.state == Ball.GROWS and GpuSim.hands[b.hand].grab < 0.35:
					b.state = Ball.HOVERS
					b.age = 0.0
				elif b.state == Ball.HELD and not host.grips[b.hand]:
					b.state = Ball.FLIES if v.length() > 0.7 else Ball.HOVERS
					b.age = 0.0
					v = (v * 1.5).limit_length(9.0)
			Ball.HOVERS:
				v *= exp(-delta * 1.6)
				at += v * delta + Vector3(0, sin(b.age * 1.7 + b.own) * 0.02 * delta, 0)
				if b.age > 20.0:  # forgotten: it drifts home
					b.state = Ball.FLIES
			Ball.FLIES:
				# The cluster attracts it, and bends its way so that a rough throw arrives too.
				var home := -at.normalized()
				v += home * 2.6 * delta
				v = v.lerp(home * v.length(), 1.0 - exp(-delta * (0.6 + 1.4 / maxf(at.length(), 0.5))))
				at += v * delta
				b.size = minf(b.size + delta * 0.10, 0.30)
				if at.length() < 0.95:
					b.state = Ball.MERGED
					b.age = 0.0
					_splash(at, v)
					host.plopped.emit(b.hand)
			Ball.MERGED:
				var f: float = b.own
				var t := Audio.phase * 0.5 + f
				var home := grab * (Vector3(sin(t * 0.9 + f), sin(t * 0.7 + f * 2.0), cos(t * 0.8 + f * 3.0)) * 0.72 * _reach / _wide)
				v = (v.limit_length(3.0) + (home - at) * (5.0 + 15.0 * _burst) * delta) * exp(-delta * 1.5)
				at = (at + v * delta).limit_length(1.4 + _burst)
				if b.age < 30.0:
					b.size = minf(b.size + delta * 0.10, 0.30)
				else:
					b.size -= delta * (0.5 if b.age > 900.0 else 0.08)
		b.at = at
		b.v = v
	_thrown = _thrown.filter(func(b: Dictionary) -> bool: return b.size > -0.4 and (b.at as Vector3).is_finite() and (b.at as Vector3).length() < 13.0)


## A ball hits the cluster: everything near is pushed aside, wobbles, and swells for a moment.
func _splash(at: Vector3, v: Vector3) -> void:
	_swell = 1.0
	for i in 8:
		var own := Vector3(_balls[i].x, _balls[i].y, _balls[i].z)
		var away := own - at * grab
		_dent_v[i] += (away.normalized() * 1.6 + v * grab * 0.35).limit_length(3.5) * exp(-away.length() * 0.9)
