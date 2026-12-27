extends Visual
## A round hall of glowing lines. One stands and dances on black glass, around it six windows like the
## roses of a cathedral, and a seventh above. Each is made of five layers that hang one in front of the
## other, so that they shift against each other wherever one looks from. Circles spread in all of them
## from the middles of the petals. A stroke of the bass drum sends light across the floor, up the walls
## and together again under the ceiling.
## Hands far apart draw the layers apart, turned like a wheel they wind them into a spiral. A grip takes
## the window it points at and stretches it into the hall, and lets it snap back.
## Before a drop all the roses close to buds and become flat; when it falls they spring open, deep into
## the hall, in a new form.

const WINDOWS := 6
const LAYERS := 5
const WALL := 7.2  # as in hall.gdshaderinc
const TOP := 7.8
const HEIGHT := 3.05  # of the middle of a window
const SIZES: Array[float] = [1.0, 0.93, 0.80, 0.62, 0.42]
const COLOURS: Array[Array] = [  # three that go round, and the night
	[Color(0.22, 0.62, 1.00), Color(1.00, 0.24, 0.62), Color(1.00, 0.70, 0.30), Color(0.050, 0.060, 0.150)],
	[Color(0.20, 0.95, 0.85), Color(0.46, 0.50, 1.00), Color(1.00, 0.50, 0.92), Color(0.035, 0.080, 0.130)],
	[Color(1.00, 0.46, 0.34), Color(1.00, 0.78, 0.40), Color(0.72, 0.46, 1.00), Color(0.130, 0.045, 0.080)],
	[Color(0.66, 0.50, 1.00), Color(0.36, 0.88, 1.00), Color(0.70, 1.00, 0.60), Color(0.070, 0.045, 0.150)],
]
const FORMS: Array[Array] = [  # per layer: petals, how far out they are, those in between, circles per unit
	[Vector4(12, 0.80, 0.56, 9.0), Vector4(6, 0.56, 0.86, 6.0), Vector4(12, 0.50, 0.74, 7.0), Vector4(6, 0.42, 0.72, 5.5), Vector4(6, 0.55, 0.30, 5.0)],
	[Vector4(16, 0.83, 0.64, 10.0), Vector4(8, 0.62, 0.40, 6.0), Vector4(8, 0.74, 0.46, 6.0), Vector4(8, 0.52, 0.80, 6.0), Vector4(4, 0.52, 0.52, 5.0)],
	[Vector4(10, 0.72, 0.88, 8.0), Vector4(5, 0.50, 0.72, 5.0), Vector4(10, 0.66, 0.42, 7.0), Vector4(5, 0.60, 0.30, 5.0), Vector4(10, 0.62, 0.40, 6.0)],
	[Vector4(18, 0.84, 0.70, 10.0), Vector4(9, 0.46, 0.76, 6.5), Vector4(6, 0.70, 0.40, 5.0), Vector4(12, 0.62, 0.40, 7.0), Vector4(6, 0.40, 0.68, 6.0)],
]

var spread := 1.0  # hands apart
var twist := 0.0  # hands turned like a wheel
var _hall := Node3D.new()
var _roses := MultiMesh.new()
var _drag: Array[Vector3] = []  # how far the front of each window has been pulled into the hall
var _drag_v: Array[Vector3] = []
var _held: Array[int] = [-1, -1]  # the window each hand holds
var _reach := 5.0
var _grasp := Vector3.ZERO
var _pulses: Array[Vector2] = []  # metres on their way, strength
var _struck := 0.0
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _gap := 0.40  # metres from layer to layer
var _gap_v := 0.0
var _size := 1.0
var _size_v := 0.0
var _flow := 0.0
var _push := 0.0
var _sway := 0.0
var _wind := 0.0
var _full := 0.4
var _joy := 0.0
var _part := Audio.part
var _since := 0.0
var _form := 0
var _next_form := 0
var _grown := 0.0
var _haste := 3.0  # seconds the new form takes
var _tints: Array[Color] = []
var _turn := 0.0
var _time := 0.0


func _init() -> void:
	peaks = true
	lasting = ["_flow", "_wind"]


func build() -> void:
	room = true
	hand_light = 0.35
	_form = int(chance * 3.99)
	_next_form = _form
	_tints.assign(COLOURS[_form])
	_flow = chance * 40.0
	_time = chance * 100.0
	add_child(_hall)
	mesh(ball(45.0), "night", -10)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2.ONE * 18.5
	mesh(floor_mesh, "floor").reparent(_hall, false)
	mesh(once("ribs", func() -> Mesh: return ribbons(60, 56)), "rib").reparent(_hall, false)
	_roses.transform_format = MultiMesh.TRANSFORM_3D
	_roses.use_custom_data = true
	_roses.mesh = once("pane", _pane)
	_roses.instance_count = (WINDOWS + 1) * LAYERS * 2
	_roses.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _roses
	mi.material_override = material("rose")
	_hall.add_child(mi)
	for w in WINDOWS + 1:
		_drag.append(Vector3.ZERO)
		_drag_v.append(Vector3.ZERO)
	link("hands.apart").span(0.25, 1.4, 0.35, 2.3).only("hands.raised").smooth(0.35).back().to("spread")
	link(["hands.tilt", "hands.apart"], func(tilt: float, apart: float) -> float: return atan2(tilt, maxf(apart, 0.15))).only("hands.raised").dead(0.08).smooth(0.3).back().to("twist")
	_hang()
	_paint()


static func _pane() -> Mesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	arr[Mesh.ARRAY_INDEX] = quad_indices(1)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# --- The hands

func _here(p: Vector3) -> Vector3:
	return (p - global_position).rotated(Vector3.UP, -_turn) - Vector3(0, Body.ground, 0)


func _way(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized().rotated(Vector3.UP, -_turn)


## Middle of a window, the ceiling being the last, and which way it faces.
static func _place(w: int) -> Transform3D:
	if w == WINDOWS:
		return Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.DOWN), Vector3(0, TOP, 0))
	var a := w * TAU / WINDOWS
	var out := Vector3(sin(a), 0, -cos(a))
	return Transform3D(Basis(Vector3(cos(a), 0, sin(a)), Vector3.UP, -out), out * WALL + Vector3(0, HEIGHT, 0))


func _front(w: int) -> Vector3:
	var t := _place(w)
	return t.origin + t.basis.z * _gap * (LAYERS - 1) + _drag[w]


## Whoever points at a window takes hold of its front layer. Otherwise the grip turns the hall.
func catch(hand: int) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0:
		return false
	var best := 2.6
	for w in WINDOWS + 1:
		var to := _front(w) - _here(GpuSim.hands[hand].from)
		var along := to.dot(_way(hand))
		var off := (to - _way(hand) * along).length()
		if along > 0.0 and off < best and w not in _held:
			best = off
			_held[hand] = w
			_reach = along
			_grasp = to - _way(hand) * along
	return _held[hand] >= 0


func holding(hand: int) -> bool:
	return _held[hand] >= 0


func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)
	_hall.transform = Transform3D(Basis(Vector3.UP, _turn), Vector3(0, Body.ground, 0))


func _pull(dt: float) -> void:
	for i in 2:
		var w := _held[i]
		if w < 0:
			continue
		if GpuSim.hands.size() <= i or not host.grips[i] or not host.leading(self):
			_held[i] = -1
			if _drag[w].length() > 0.5:
				_send(clampf(_drag[w].length() * 0.3, 0.3, 1.0), WALL + HEIGHT)
				host.plopped.emit(i)
			continue
		_reach = lerpf(_reach, minf(_reach, 2.0), 1.0 - exp(-dt * 1.4))
		var rest := _front(w) - _drag[w]
		var want := _here(GpuSim.hands[i].from) + _way(i) * _reach + _grasp - rest
		var next := _drag[w].lerp(want.limit_length(5.0), 1.0 - exp(-dt * 11.0))
		_drag_v[w] = ((next - _drag[w]) / maxf(dt, 0.004)).limit_length(8.0)
		_drag[w] = next
	for w in WINDOWS + 1:
		if w in _held:
			continue
		_drag_v[w] = (_drag_v[w] - _drag[w] * 60.0 * dt) * exp(-dt * 2.4)
		_drag[w] += _drag_v[w] * dt


# --- The music

func _send(hard: float, from := 0.0) -> void:
	_pulses.push_front(Vector2(from, hard))
	if _pulses.size() > 5:
		_pulses.pop_back()


func _change(haste: float) -> void:
	_since = 0.0
	if _next_form != _form:  # the last one is not done yet
		_form = _next_form
	_next_form = (_form + 1) % FORMS.size()
	_grown = 0.001
	_haste = haste


func step(delta: float) -> void:
	var dt := minf(delta, 0.04)
	var much := 0.55 if gentle else 1.0
	_time += dt
	_since += dt
	_fall += dt
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.5 if Audio.tension * much > _hush else (0.10 if Audio.drop > 0.1 else 1.6))))
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_send(1.2 * _hard * much)
		_change(1.1)
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(4.0, 13.0, _fall)) if _fall < 13.0 else 0.0
	_open = lerpf(_open, goal, 1.0 - exp(-dt / (0.25 if goal > _open else 1.5)))
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	_full = lerpf(_full, clampf(Audio.energy * 1.3, 0.0, 1.0), 1.0 - exp(-dt / 1.2))
	if Audio.kick > _struck + 0.2:
		_send((0.35 + 0.35 * Audio.kick) * much * (1.0 - 0.85 * _hush))
		_push += 0.9 * Audio.kick * much * (1.0 - _hush)
	_struck = Audio.kick
	for i in _pulses.size():
		_pulses[i].x += dt * 7.5
	if Audio.part != _part:
		_part = Audio.part
		if _since > 15.0:
			_change(3.5)
	if _next_form != _form:
		_grown += dt / _haste
		if _grown >= 1.0:
			_form = _next_form
			_grown = 0.0
	for i in 4:
		_tints[i] = _tints[i].lerp(COLOURS[_next_form][i], 1.0 - exp(-dt / (0.35 * _haste)))
	# Circles spread, faster with every stroke. While all holds its breath they run back.
	_push *= exp(-dt * 3.5)
	_flow += dt * lerpf((0.10 + 0.16 * _full) * much + _push * 0.55, -0.9 * much, smoothstep(0.25, 0.9, _hush))
	_wind += dt * (0.035 + 0.05 * _joy) * much
	var beat := sin(Audio.clock.position * PI) if Audio.clock.confidence > 0.35 else 0.0
	_sway = lerpf(_sway, beat * (0.35 + 0.65 * _joy) * (0.4 + 0.6 * _full) * (1.0 - _hush) * much, 1.0 - exp(-dt / 0.09))
	# Depth and size swing on springs, so a drop overshoots a little.
	var deep := (0.40 * spread * (0.8 + 0.4 * Audio.wide) * (1.0 - _hush) + 0.03) + 0.62 * _open
	_gap_v = (_gap_v + (deep - _gap) * 55.0 * dt) * exp(-dt * 7.0)
	_gap = clampf(_gap + _gap_v * dt, 0.0, 1.35)
	var big := 1.0 - 0.45 * smoothstep(0.1, 0.95, _hush) + 0.10 * _open + 0.03 * _full
	_size_v = (_size_v + (big - _size) * 70.0 * dt) * exp(-dt * 8.0)
	_size = maxf(_size + _size_v * dt, 0.3)
	_pull(dt)
	_hang()
	_paint()


## Puts up all layers and their mirror images.
func _hang() -> void:
	var n := 0
	for w in WINDOWS + 1:
		var t := _place(w)
		var wide := 3.5 if w == WINDOWS else 2.75
		var pulled := clampf(_drag[w].length() * 0.4, 0.0, 1.0)
		for k in LAYERS:
			var way := 1.0 if k % 2 == 0 else -1.0
			var layer := float(k) / (LAYERS - 1)
			var turn_by := way * (_wind * (1.0 + 0.6 * k) + 0.11 * _sway) + twist * 1.8 * k * (0.35 + 0.65 * layer)
			var at := t.origin + t.basis.z * _gap * k + _drag[w] * pow(layer, 1.3)
			var frame := t.basis * Basis(Vector3.BACK, turn_by if k > 0 else 0.0) * Basis.from_scale(Vector3(1, 1, 1) * wide * SIZES[k] * (_size if k > 0 else lerpf(1.0, _size, 0.35)))
			for flip: float in [1.0, -1.0]:
				var m := Basis.from_scale(Vector3(1, flip, 1))
				_roses.set_instance_transform(n, Transform3D(m * frame, m * at))
				_roses.set_instance_custom_data(n, Color(w, k, 0.0 if flip > 0.0 else 1.0, pulled))
				n += 1


func _paint() -> void:
	var pulses := PackedVector4Array()
	for i in 5:
		var there := i < _pulses.size()
		pulses.append(Vector4(_pulses[i].x, _pulses[i].y * smoothstep(0.0, 1.0, _pulses[i].x + 0.3) * (1.0 - smoothstep(19.0, 23.0, _pulses[i].x)), 0, 0) if there else Vector4(-9, 0, 0, 0))
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	for m in mats:
		for p: Array in [["shapes", PackedVector4Array(FORMS[_form])], ["fresh", PackedVector4Array(FORMS[_next_form])], ["grown", _grown], ["one", _tints[0]], ["two", _tints[1]],
				["three", _tints[2]], ["night", _tints[3]], ["ground", Body.ground], ["flow", _flow], ["full", _full], ["hush", _hush], ["joy", _joy], ["pulses", pulses]]:
			m.set_shader_parameter(p[0], p[1])
		m.set_shader_parameter("turn", _turn)
	mats[1].set_shader_parameter("steps", steps)
