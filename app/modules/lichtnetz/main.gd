extends Visual
## A web of light, and the listener stands in it as on a trampoline. Every line is a string with a
## tone of its own, long ones low and short ones high, and trembles as loud as that is. The bass
## sends waves of light from the feet up into the web, and so does every step.
## The knot a hand means glows a little. A fist takes it, however far away it is: drawing the arm
## back fetches it all the way into the hand, where it stays, and the web comes along. Let go, it
## snaps back, and all of it rings. A hand that merely passes brushes the knots aside.
## Thumb and index finger on a line, or pointing at it, send a light from that very spot, which
## runs along the lines and parts at every knot.
## Before a drop the web draws together around the listener and goes dark. When it falls the lines
## shoot out from the feet and weave a new, much wider one.

enum { FLOOR, SHELL, INNER }
const MOST := 256  # knots, as in web.gdshaderinc
const FRONTS := 10
const MIDDLE := 1.55  # metres above the floor: what the web draws together around
const RUNS := 4  # lights on their way at once
const RUN := 4.6  # metres per second along the lines, as in web.gdshaderinc
const AGAIN := 0.55  # seconds between them while the fingers stay together
const CLOSING := 0.45  # so far closed, a hand has made its choice: what it means no longer changes
const CLEAR := 0.75  # metres that stay free around the head
const COLOURS: Array[Array] = [  # the strings, their other end of the scale, waves and strain, the night
	[Color(0.10, 0.62, 1.00), Color(0.42, 0.22, 1.00), Color(1.00, 0.62, 0.30), Color(0.012, 0.020, 0.055)],
	[Color(1.00, 0.24, 0.52), Color(0.30, 0.36, 1.00), Color(0.45, 1.00, 0.90), Color(0.040, 0.012, 0.045)],
	[Color(0.12, 0.95, 0.62), Color(0.10, 0.45, 1.00), Color(1.00, 0.42, 0.72), Color(0.008, 0.034, 0.036)],
	[Color(1.00, 0.56, 0.16), Color(1.00, 0.18, 0.34), Color(0.40, 0.80, 1.00), Color(0.040, 0.016, 0.012)],
]


class Front:
	var at: Vector3
	var age := 0.0
	var hard := 0.0
	var speed := 6.0


var size := 1.0  # both arms widen the web
var _net := {}
var _off := PackedVector3Array()  # how far each knot is out of its place
var _v := PackedVector3Array()
var _now := PackedVector3Array()
var _glow := PackedFloat32Array()
var _held: Array[int] = [-1, -1]  # the knot each hand has
var _reach: Array[float] = [0.0, 0.0]  # and how far from the hand
var _far: Array[float] = [0.0, 0.0]  # how far that was when it was taken
var _arm: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]  # and where the hand was then, from the shoulder
var _bent: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]  # which way the arm goes now
var _toward: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]  # from the hand to the knot, then
var _mine: Array[bool] = [false, false]  # it has come all the way into the hand
var _means: Array[int] = [-1, -1]  # the knot each hand would take
var _points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where to, without its trembling
var _pinched: Array[float] = [-1.0, -1.0]  # seconds since the last light it sent, -1 with open fingers
var _paths := PackedFloat32Array()  # from every knot to every other along the lines
var _spread := PackedVector4Array()  # how far each knot is from where those lights began
var _ages := Vector4.ONE * 99.0
var _might := Vector4.ZERO
var _next := 0
var _awake := 0.0
var _fronts: Array[Front] = []
var _struck := 0.0
var _snared := 0.0
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _rise := 0.0
var _woven := 99.0
var _trod := 99.0
var _joy := 0.0
var _part := Audio.part
var _since := 0.0
var _look := 0
var _tints: Array[Color] = []
var _time := 0.0
var _turn := 0.0
var _last_beat := 0


func _init() -> void:
	peaks = true


func ahead() -> Dictionary:
	var net := _weave()
	return {"net": net, "paths": _measure(net), "lines": _lines(net.links, 12), "films": _films(net)}


func build() -> void:
	room = true
	hand_light = 0.35
	roam = 1.4
	_look = int(chance * 7.99) % COLOURS.size()
	_tints.assign(COLOURS[_look])
	_time = chance * 300.0
	_net = once("net", _weave)
	_paths = once("paths", func() -> PackedFloat32Array: return _measure(_net))
	_spread.resize(MOST)
	_spread.fill(Vector4.ONE * 999.0)
	_off.resize(MOST)
	_off.fill(Vector3.ZERO)
	_v = _off.duplicate()
	_now.resize(MOST)
	_now.fill(Vector3(0, -50, 0))
	_glow.resize(MOST)
	_glow.fill(0.0)
	var lines: ArrayMesh = once("lines", func() -> ArrayMesh: return _lines(_net.links, 12))
	mesh(ball(90.0), "sky", -10)
	mesh(_skin(), "skin", 1)
	mesh(once("films", func() -> ArrayMesh: return _films(_net)), "film", 1)
	if rich:
		mesh(lines, "lines", 2).get_surface_override_material(0).set_shader_parameter("far_one", 1.0)
	mesh(lines, "lines", 3)
	mesh(once("dots", ribbons.bind((_net.homes as PackedVector3Array).size(), 1)), "knots", 4)
	var homes := PackedVector4Array()
	for i in MOST:
		var there: bool = i < _net.homes.size()
		homes.append(Vector4(_net.homes[i].x, _net.homes[i].y, _net.homes[i].z, _net.kinds[i]) if there else Vector4.ZERO)
	for m in mats:
		m.set_shader_parameter("homes", homes)
	link("hands.apart").span(0.5, 1.5, 0.92, 1.30).only("hands.raised").smooth(0.6).back().to("size")


# --- The web

## Knots in three kinds: the net one stands on, a shell all around, and loose ones at arm's
## length. Heights are measured from the floor.
static func _weave() -> Dictionary:
	var homes := PackedVector3Array()
	var kinds := PackedInt32Array()
	var luck := RandomNumberGenerator.new()
	luck.seed = 7
	homes.append(Vector3.ZERO)
	kinds.append(FLOOR)
	var radii: Array[float] = [0.52, 1.05, 1.62, 2.30, 3.15]
	for ring in 5:
		for i in 6 * (ring + 1):
			var a := TAU * (i + 0.5 * (ring % 2)) / (6.0 * (ring + 1))
			homes.append(Vector3(sin(a) * radii[ring], [0.0, 0.0, 0.0, 0.06, 0.42][ring], cos(a) * radii[ring]))
			kinds.append(FLOOR)
	for i in 122:
		var y := 1.0 - 2.0 * (i + 0.5) / 122.0
		var a := i * 2.399963
		var r := sqrt(1.0 - y * y)
		var p := Vector3(cos(a) * r, y, sin(a) * r) + Vector3(luck.randf_range(-1, 1), luck.randf_range(-1, 1), luck.randf_range(-1, 1)) * 0.075
		homes.append(p * Vector3(4.9, 3.9, 4.9) * luck.randf_range(0.90, 1.12) + Vector3(0, 1.55, 0))
		kinds.append(SHELL)
	for i in 40:
		var a := i * 2.399963
		homes.append(Vector3(sin(a) * luck.randf_range(1.45, 2.7), lerpf(0.55, 3.3, (i + 0.5) / 40.0), cos(a) * luck.randf_range(1.45, 2.7)))
		kinds.append(INNER)
	var pairs := {}
	var tie := func(a: int, kind: int, many: int, farthest: float) -> void:
		var near: Array[Vector2] = []
		for b in homes.size():
			if b != a and kinds[b] == kind:
				near.append(Vector2(homes[a].distance_to(homes[b]), b))
		near.sort()
		for k in mini(many, near.size()):
			if near[k].x < farthest:
				pairs[Vector2i(mini(a, int(near[k].y)), maxi(a, int(near[k].y)))] = true
	for a in homes.size():
		match kinds[a]:
			FLOOR:
				tie.call(a, FLOOR, 6 if homes[a].length() < 2.9 else 3, 0.98)
				if homes[a].length() > 2.9:
					tie.call(a, SHELL, 2, 4.0)
			SHELL:
				tie.call(a, SHELL, 5, 3.0)
			INNER:
				tie.call(a, INNER, 3, 2.4)
				tie.call(a, SHELL, 3, 4.0)
				if homes[a].y < 1.4:
					tie.call(a, FLOOR, 1, 3.0)
	var links := PackedInt32Array()
	var rests := PackedFloat32Array()
	for p: Vector2i in pairs:
		links.append_array([p.x, p.y])
		rests.append(homes[p.x].distance_to(homes[p.y]))
	return {"homes": homes, "kinds": kinds, "links": links, "rests": rests}


## The shortest way from each knot to each other one along the lines.
static func _measure(net: Dictionary) -> PackedFloat32Array:
	var many: int = net.homes.size()
	var beside: Array[PackedInt32Array] = []
	var long: Array[PackedFloat32Array] = []
	for i in many:
		beside.append(PackedInt32Array())
		long.append(PackedFloat32Array())
	for k in net.rests.size():
		for way: Array in [[net.links[k * 2], net.links[k * 2 + 1]], [net.links[k * 2 + 1], net.links[k * 2]]]:
			beside[way[0]].append(way[1])
			long[way[0]].append(net.rests[k])
	var out := PackedFloat32Array()
	for start in many:
		var ways := PackedFloat32Array()
		ways.resize(many)
		ways.fill(999.0)
		ways[start] = 0.0
		var open := PackedInt32Array([start])
		var at := 0
		while at < open.size():
			var a := open[at]
			at += 1
			for k in beside[a].size():
				var through := ways[a] + long[a][k]
				if through < ways[beside[a][k]] - 0.0001:
					ways[beside[a][k]] = through
					open.append(beside[a][k])
		out.append_array(ways)
	return out


## A band for each line; uv holds the numbers of the two knots.
static func _lines(links: PackedInt32Array, parts: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in links.size() / 2:
		var base := v.size()
		for x in parts + 1:
			for side: float in [-1.0, 1.0]:
				v.append(Vector3(float(x) / parts, side, i))
				uv.append(Vector2(links[i * 2], links[i * 2 + 1]))
		for x in parts:
			var a := base + x * 2
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Where three lines close a triangle, a film hangs between them, thin as that of a soap bubble.
static func _films(net: Dictionary) -> ArrayMesh:
	var beside := {}
	for k in net.links.size() / 2:
		for p: Vector2i in [Vector2i(net.links[k * 2], net.links[k * 2 + 1]), Vector2i(net.links[k * 2 + 1], net.links[k * 2])]:
			if not beside.has(p.x):
				beside[p.x] = {}
			beside[p.x][p.y] = true
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var own := PackedVector2Array()
	for a: int in beside:
		for b: int in beside[a]:
			for c: int in beside[a]:
				if a < b and b < c and a >= 61 and beside[b].has(c) and (hash(a * 7 + b * 131 + c) % 10) < 6:
					for corner in 3:
						v.append(Vector3(1.0 if corner == 0 else 0.0, 1.0 if corner == 1 else 0.0, c))
						uv.append(Vector2(a, b))
						own.append(Vector2(v.size() / 3, 0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = own
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## The cloth between the lines of the floor.
static func _skin() -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2(5.0, 5.0)
	p.subdivide_width = 40
	p.subdivide_depth = 40
	return p


# --- What moves it

func step(delta: float) -> void:
	var dt := minf(delta, 0.04)
	_time += dt
	_breathe(dt)
	_strike(dt)
	_aim(dt)
	_pinch(dt)
	_pull(dt)
	_swing(dt)
	_paint()


func _breathe(dt: float) -> void:
	var much := 0.6 if gentle else 1.0
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.5 if Audio.tension * much > _hush else (0.12 if Audio.drop > 0.1 else 1.6))))
	_fall += dt
	_woven += dt * (9.0 if _woven < 12.0 else 100.0)
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_woven = 0.9
		_send(Vector3.ZERO, 2.4 * _hard * much, 9.0)
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(6.0, 16.0, _fall)) if _fall < 16.0 else 0.0
	_rise += ((goal - _open) * (22.0 if goal > _open else 0.6) - _rise * (5.0 if goal > _open else 1.6)) * dt
	_open = clampf(_open + _rise * dt, 0.0, 1.3)
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	_since += dt
	if Audio.part != _part and _since > 24.0:
		_part = Audio.part
		_since = 0.0
		_look = (_look + 1) % COLOURS.size()
	for i in 4:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 5.0))


func _send(at: Vector3, hard: float, speed := 6.0) -> void:
	var f := Front.new()
	f.at = at
	f.hard = hard
	f.speed = speed
	_fronts.push_front(f)
	if _fronts.size() > FRONTS:
		_fronts.pop_back()


func _strike(dt: float) -> void:
	var much := (0.6 if gentle else 1.0) * (1.0 - 0.85 * _hush)
	for f in _fronts:
		f.age += dt
	_fronts = _fronts.filter(func(f: Front) -> bool: return f.age < 2.4)
	if Audio.kick > _struck + 0.2:
		_send(Vector3.ZERO, (0.40 + 0.45 * Audio.kick) * much * (1.0 + 0.4 * _joy))
	_struck = Audio.kick
	if Audio.snare > _snared + 0.2:  # one of the knots in the shell answers
		var n := 91 + randi() % 122
		_send(_net.homes[n], (0.25 + 0.35 * Audio.snare) * much, 4.5)
	_snared = Audio.snare
	var s := Body.steps[0]
	if s.w > 0.0 and s.z < _trod and host.leading(self):
		_send(Vector3(s.x, 0, s.y).rotated(Vector3.UP, -_turn), 0.55 * s.w, 3.6)
	_trod = s.z if s.w > 0.0 else 99.0


# --- The hands

func _from(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].from as Vector3) - global_position).rotated(Vector3.UP, -_turn) - Vector3(0, Body.ground, 0)


func _way(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized().rotated(Vector3.UP, -_turn)


func _me() -> Vector3:
	return (Body.read("head.place") as Vector3).rotated(Vector3.UP, -_turn) - Vector3(0, Body.ground, 0) if Body.on("head.place") else Vector3(0, 1.65, 0)


func _shoulder(hand: int) -> Vector3:
	var looks := (Body.read("head.looks") as Vector3).rotated(Vector3.UP, -_turn) if Body.on("head.looks") else Vector3.FORWARD
	var right := looks.cross(Vector3.UP).normalized() if absf(looks.y) < 0.95 else Vector3.ZERO
	return _me() + Vector3(0, -0.24, 0) + right * (-0.17 if hand == 0 else 0.17)


## Where a hand points. In a fist the headset is not sure of it, the whole arm tells better. But
## who sights along the hand means exactly that.
func _pointing(hand: int) -> Vector3:
	var way := _way(hand)
	if way.dot((_from(hand) - _me()).normalized()) > 0.998:
		return way
	var arm := _from(hand) - _shoulder(hand)
	return way.lerp(arm.normalized(), 0.55 * smoothstep(0.20, 0.45, arm.length())).normalized()


func _there(hand: int) -> bool:
	return GpuSim.hands.size() > hand and GpuSim.hands[hand].on > 0.0 and host.leading(self)


## The knot at the hand, or else the one nearest to where it points. There always is one, so no
## fist closes on nothing. The floor one dances on stays where it is.
func _meant(hand: int) -> int:
	var from := _from(hand)
	var way := _points[hand]
	var up: float = Body.read(["left", "right"][hand] + ".raised")
	var best := -1
	var least := 2.4 if up > 0.3 else 1.0
	for i in range(37, _net.homes.size()):
		if i in _held:
			continue
		var to := _now[i] - from
		var far := to.length()
		var off := minf(far / 0.35, 0.15 + sqrt(maxf(2.0 - 2.0 * to.dot(way) / maxf(far, 0.01), 0.0)) * 2.0 + 0.03 * far) if up > 0.3 else far / 0.35
		if i == _means[hand]:
			off -= 0.12  # it does not jump to and fro between two
		if off < least:
			least = off
			best = i
	return best


func _aim(dt: float) -> void:
	for i in 2:
		if not _there(i):
			_means[i] = -1
			_points[i] = Vector3.ZERO
			continue
		if _held[i] >= 0:
			_means[i] = -1
			continue
		_points[i] = _points[i].lerp(_pointing(i), 1.0 - exp(-dt * 12.0)).normalized() if _points[i] != Vector3.ZERO else _pointing(i)
		if _means[i] < 0 or _means[i] in _held or float(Body.read(["left", "right"][i] + ".curl")) < CLOSING:
			_means[i] = _meant(i)


func catch(hand: int) -> bool:
	if not _there(hand):
		return false
	if _points[hand] == Vector3.ZERO:
		_points[hand] = _pointing(hand)
	var n := _means[hand] if _means[hand] >= 0 and not _means[hand] in _held else _meant(hand)
	if n < 0:
		return false
	_held[hand] = n
	_mine[hand] = false
	_far[hand] = maxf(_now[n].distance_to(_from(hand)), 0.02)
	_reach[hand] = _far[hand]
	_toward[hand] = (_now[n] - _from(hand)) / _far[hand]
	_arm[hand] = _from(hand) - _shoulder(hand)
	_bent[hand] = _arm[hand].normalized()
	return true


func holding(hand: int) -> bool:
	return _held[hand] >= 0


## The way of the arm is short, that of the knot long: with the hand halfway back to the shoulder
## it has arrived, wherever it came from, and stays until the fist opens.
func _pull(dt: float) -> void:
	for i in 2:
		if _held[i] < 0:
			continue
		var n := _held[i]
		if not _there(i) or not host.grips[i]:
			var strain := _off[n].length()
			_send(_net.homes[n], clampf(strain * 0.8, 0.2, 2.0), 7.0)
			_shine(n, n, 0.0, clampf(strain, 0.3, 1.2))
			if strain > 0.25:
				host.plopped.emit(i)
			_held[i] = -1
			continue
		var arm := _from(i) - _shoulder(i)
		if arm.length() > 0.20:
			_bent[i] = _bent[i].lerp(arm.normalized(), 1.0 - exp(-dt * 10.0)).normalized()
		var share := 1.0 - (_arm[i].length() - arm.length()) / clampf(_arm[i].length() - 0.30, 0.16, 0.30)
		if share < 0.18 or share * _far[i] < 0.10:
			_mine[i] = true
		_reach[i] = lerpf(_reach[i], 0.0 if _mine[i] else _far[i] * clampf(share, 0.0, 1.5), 1.0 - exp(-dt * 11.0))
		var way := Quaternion(_arm[i].normalized(), _bent[i]) * _toward[i] if _arm[i].normalized().dot(_bent[i]) > -0.99 else _toward[i]
		var want := (_from(i) + way * _reach[i] - _place(n)).limit_length(7.0)
		var next := _off[n].lerp(want, 1.0 - exp(-dt * 20.0))
		_v[n] = ((next - _off[n]) / maxf(dt, 0.004)).limit_length(9.0)
		_off[n] = next
		_awake = 1.0


# --- Lights along the lines

func _pinch(dt: float) -> void:
	for k in RUNS:
		_ages[k] += dt
	for i in 2:
		var on: bool = _there(i) and _held[i] < 0 and GpuSim.hands[i].grab > 0.5
		if not on:
			_pinched[i] = -1.0
			continue
		if _pinched[i] < 0.0 or _pinched[i] > AGAIN:
			_pinched[i] = 0.0
			var spot := _spot(i)
			_shine(spot[0], spot[1], spot[2], 1.0)
		_pinched[i] += dt


## The spot on a line that a hand touches, or else the one it points at: both its knots, and how
## far along from the first.
func _spot(hand: int) -> Array:
	var from := _from(hand)
	var way := _points[hand]
	var links: PackedInt32Array = _net.links
	var best := [0, 0, 0.0]
	var least := INF
	for k in links.size() / 2:
		var a := _now[links[k * 2]]
		var line := _now[links[k * 2 + 1]] - a
		# Once the point nearest to the hand, once the one nearest to the beam.
		var s := clampf((from - a).dot(line) / maxf(line.length_squared(), 0.001), 0.0, 1.0)
		var near := (a + line * s).distance_to(from) / 0.35
		var flat := line - way * line.dot(way)
		var over := from - a
		var t := clampf((over - way * over.dot(way)).dot(flat) / maxf(flat.length_squared(), 0.001), 0.0, 1.0)
		var to := a + line * t - from
		var off := 0.15 + sqrt(maxf(2.0 - 2.0 * to.normalized().dot(way), 0.0)) * 2.0 + 0.03 * to.length()
		if minf(near, off) < least:
			least = minf(near, off)
			best = [links[k * 2], links[k * 2 + 1], s if near < off else t]
	return best


## A light sets out between the knots `a` and `b`, `s` of the way along. Every knot gets to know
## how far it has to run there; the shader does the rest.
func _shine(a: int, b: int, s: float, hard: float) -> void:
	var many: int = _net.homes.size()
	var long := _paths[a * many + b]
	for i in many:
		_spread[i][_next] = minf(_paths[a * many + i] + s * long, _paths[b * many + i] + (1.0 - s) * long)
	_ages[_next] = 0.0
	_might[_next] = hard * (0.7 if gentle else 1.0)
	_next = (_next + 1) % RUNS


## Where a knot is when nobody pulls: the web wanders a little, breathes, tightens and opens.
func _place(i: int) -> Vector3:
	var p: Vector3 = _net.homes[i]
	if _net.kinds[i] == FLOOR:
		return p
	p += Vector3(sin(_time * 0.21 + i * 2.1), sin(_time * 0.17 + i * 1.3), cos(_time * 0.19 + i * 2.9)) * 0.16
	var wide := (1.0 - 0.40 * _hush + 0.55 * _open) * size
	var mid := Vector3(0, MIDDLE, 0)
	return mid + (p - mid) * (wide if _net.kinds[i] == SHELL else lerpf(1.0, wide, 0.55))


## Springs along the lines and one that leads home. They only count while somebody has pulled.
func _swing(dt: float) -> void:
	var many: int = _net.homes.size()
	for i in mini(GpuSim.hands.size(), 2):  # a hand brushes the loose ones aside
		if not _there(i) or _held[i] >= 0:
			continue
		var hand := _from(i)
		for n in range(many - 40, many):
			var to := _now[n] - hand
			if to.length_squared() < 0.09 and to.length_squared() > 0.0001 and not n in _held:
				_v[n] += to.normalized() * (0.30 - to.length()) * 90.0 * dt
				_awake = maxf(_awake, 0.6)
	if _awake > 0.0:
		var links: PackedInt32Array = _net.links
		var push := PackedVector3Array()
		push.resize(MOST)
		for k in links.size() / 2:
			var a := links[k * 2]
			var b := links[k * 2 + 1]
			if a < 37 and b < 37:
				continue
			var d := (_off[b] - _off[a]) * 30.0
			push[a] += d
			push[b] -= d
		# Whoever is near a knot that is held comes along like cloth, the farther the less.
		var led := PackedVector3Array()
		led.resize(MOST)
		for n in _held:
			if n >= 0:
				for i in range(37, many):
					led[i] += _off[n] * 0.55 * exp(-_paths[n * many + i] * _paths[n * many + i] / 7.0)
		var most := 0.0
		for i in range(37, many):
			if i in _held:
				continue
			_v[i] = (_v[i] + (push[i] + (led[i] - _off[i]) * 26.0) * dt) * exp(-dt * 1.5)
			_off[i] += _v[i] * dt
			most = maxf(most, _v[i].length_squared() + _off[i].length_squared())
		_awake = minf(_awake, 1.0) if most > 0.0004 or _held[0] >= 0 or _held[1] >= 0 else 0.0
	var me := _me() if Body.on("head.place") else Vector3.INF
	for i in many:
		var p := _place(i) + _off[i]
		if me.is_finite() and i >= 91 and p.distance_squared_to(me) < CLEAR * CLEAR and not i in _held:
			p = me + (p - me).normalized() * CLEAR
		_now[i] = p
	for i in many:
		var on := 1.0 if i in _held else (0.6 if i in _means else 0.0)
		_glow[i] = lerpf(_glow[i], on, 1.0 - exp(-dt * 9.0))


## Hands turn the web around the listener, but never tilt the floor.
func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)


func _paint() -> void:
	var nodes := PackedVector4Array()
	nodes.resize(MOST)
	for i in _net.homes.size():
		nodes[i] = Vector4(_now[i].x, _now[i].y, _now[i].z, _glow[i])
	var fronts := PackedVector4Array()
	var hard := PackedVector2Array()
	for f in _fronts:
		fronts.append(Vector4(f.at.x, f.at.y, f.at.z, f.age * f.speed))
		hard.append(Vector2(f.hard * smoothstep(0.0, 0.07, f.age) * exp(-f.age * 1.5), 0.32 + 0.35 * f.age))
	fronts.resize(FRONTS)
	hard.resize(FRONTS)
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	for i in range(1, get_child_count()):
		var part := get_child(i) as Node3D
		part.position.y = Body.ground
		part.rotation.y = _turn
	for m in mats:
		for p: Array in [["nodes", nodes], ["fronts", fronts], ["hard", hard], ["steps", steps], ["low", _tints[0]], ["high", _tints[1]], ["spark", _tints[2]],
				["night", _tints[3]], ["hush", _hush], ["open", _open], ["woven", _woven], ["joy", _joy],
				["spread", _spread], ["ages", _ages], ["might", _might], ["clock", _time]]:
			m.set_shader_parameter(p[0], p[1])
