class_name Visuals
extends Node3D
## Builds and drives the visuals. Two exist only while one dissolves into the next.

const NAMES: Array[String] = [
	"Fadenspiel", "Tunnel", "Fraktal", "Partikelgalaxie", "Lichtrenner",
	"Oszilloskop-Bänder", "Kaleidoskop", "Metaballs", "Strange Attractor", "Trance",
	"Supernova", "Chladni-Figuren", "Funkenflug",
]
## Those that already are modules; the others follow one by one.
const PACKED := {6: "kaleidoskop"}
const NOVA := 10  # from here on only for renderers with compute shaders


## One visual with everything that belongs to it.
class Stage:
	var index := -1
	var root: Node3D
	var sim: GpuSim
	var mats: Array[ShaderMaterial] = []
	var arena: Arena
	var visual: Visual  # if it is a module
	# What the hands did to it; see hold().
	var grab := Basis.IDENTITY
	var spin := Vector3.ZERO
	var pull := 0.0
	var roll := 0.0
	var slack := 0.0  # the far end of the tunnel follows the roll later
	var held := false
	var extra: Array[Dictionary] = []  # metaballs from the hands


## Desktop renderers get finer meshes, more particles and more raymarch steps.
var rich := GpuSim.supported()
var sim: GpuSim:
	get: return _now.sim if _now else null
var index: int:
	get: return _now.index if _now else -1
var worst_ms := 0.0  # longest frame of the last blend
var modules := Modules.new()
var _next := -1
var _mix := 1.0
var _warm := 0  # visuals prepared so far
var _warm_frames := 0
var _warming := false
var _kept := {}  # shaders and meshes, so that no switch has to build them again
var _now: Stage
var _old: Stage
var _s: Stage  # the one being built or stepped
var _burst := 0.0
var _balls := PackedVector4Array()
var _attractors: ArrayMesh
var _trance_time := float(OS.get_environment("KR_TRANCE"))  # start time, for tests
var _drift := 0.0
var _breath := 0.0
var _fractal_time := 0.0
var _travel := float(OS.get_environment("KR_TRAVEL"))
var _pace := 2.0
var _calm_pace := 2.0
var _now_loud := 0.0
var _usual_loud := 0.3
var _tunnel_clock := 0.0
var _tracing := -1


func _ready() -> void:
	add_child(modules)
	# Half a second of arithmetic: done ahead, so switching never stalls the headset.
	_tracing = WorkerThreadPool.add_task(_attractor_mesh)


func _exit_tree() -> void:
	if _tracing >= 0:
		WorkerThreadPool.wait_for_task_completion(_tracing)
		_tracing = -1


func show_visual(i: int) -> void:
	_next = posmod(i, count())


func count() -> int:
	return NAMES.size() if rich else NOVA


## Everything has been drawn once, so nothing stalls from here on.
func warmed_up() -> bool:
	return not rich or _warm >= NAMES.size() * 2


func shown() -> int:
	return _next if _next >= 0 else index


## Draws every visual once, invisibly and with both kinds of edge smoothing, before the
## first one appears. Otherwise the first switch to each would stall the headset.
func _prepare() -> void:
	if _warm_frames == 0:
		RenderingServer.global_shader_parameter_set("a_mix", 0.0)
		_now = Stage.new()
		_s = _now
		_build(_warm % NAMES.size())
		_side(_now, 1.0)
	_warm_frames += 1
	if _warm_frames > 3:
		_now.root.queue_free()
		_now = null
		_warm_frames = 0
		_warm += 1


## See Audio.sane.
func _mend() -> void:
	if not position.is_finite():
		position = Vector3(Audio.sane(position.x, 0.0, "Mitte x"), Audio.sane(position.y, 0.0, "Mitte y"), Audio.sane(position.z, 0.0, "Mitte z"))
	_drift = Audio.sane(_drift, 0.0, "drift")
	_breath = Audio.sane(_breath, 0.0, "breath")
	_travel = Audio.sane(_travel, 0.0, "travel")
	_pace = Audio.sane(_pace, 1.0, "pace")
	_calm_pace = Audio.sane(_calm_pace, 1.0, "calm_pace")
	_now_loud = Audio.sane(_now_loud, 0.0, "now_loud")
	_usual_loud = Audio.sane(_usual_loud, 0.1, "usual_loud")
	_mix = Audio.sane(_mix, 1.0, "mix")


func blending() -> bool:
	return _mix < 1.0


func _process(delta: float) -> void:
	_mend()
	if not warmed_up():
		_prepare()
		return
	if _next == index:
		_next = -1
	if _next >= 0 and not blending() and not _warming:
		_begin(_next)
		_next = -1
	elif blending():
		worst_ms = maxf(worst_ms, delta * 1000.0)
		# About four beats, pushed on by each of them; hurried when the next is waiting.
		var time := clampf(Audio.clock.period * 4.0, 2.0, 3.2) / (3.0 if _next >= 0 else 1.0)
		_mix = minf(_mix + minf(delta, 0.05) / time * lerpf(1.0, Audio.surge, 0.6), 1.0)
		if not blending():
			_finish()
	var rs := RenderingServer
	rs.global_shader_parameter_set("a_mix", _mix)
	rs.global_shader_parameter_set("a_centre", global_position)
	for i in 2:
		rs.global_shader_parameter_set("a_lamp%d" % i, lamps[i])
	for stage: Stage in [_old, _now]:
		if stage:
			_s = stage
			_step(delta)
			_step_hands(minf(delta, 0.05))


## Ray-traced mirror images where a visual has them: the light-cycle city and the metaballs.
var traced := false:
	set(on):
		traced = on
		_set_rays()
var level := 1:  # effect strength: 0 low, 1 medium, 2 ultra
	set(i):
		level = clampi(i, 0, 2)
		_set_rays()


func _set_rays() -> void:
	Arena.rays = traced and rich
	Arena.bounces = [1, 2, 3][level]
	for stage: Stage in [_old, _now]:
		if stage and stage.index in [7, 12]:
			stage.mats[0].set_shader_parameter("rays", traced and rich)
			stage.mats[0].set_shader_parameter("bounces", [2, 3, 5][level])


# --- Hands --------------------------------------------------------------------------------

## Where hands with a pulled trigger point (seen from the listener) and how strongly.
var lamps: Array[Vector4] = [Vector4(0, 0, -1, 0), Vector4(0, 0, -1, 0)]


## Slow on and off, so that hammering the trigger cannot turn into flashes.
func shine(i: int, dir: Vector3, on: float, delta: float) -> void:
	if not dir.is_finite() or dir.length_squared() < 0.01:
		return
	var old := Vector3(lamps[i].x, lamps[i].y, lamps[i].z)
	var now := dir.normalized() if lamps[i].w < 0.02 else old.lerp(dir.normalized(), 1.0 - exp(-delta * 18.0)).normalized()
	if not now.is_finite() or now == Vector3.ZERO:
		now = dir.normalized()
	lamps[i] = Vector4(now.x, now.y, now.z, lerpf(lamps[i].w, on, 1.0 - exp(-delta / 0.28)))


## A held grip moves what is in front, as if it sat on the end of a stick. `by` is this
## frame's rotation in radians, `nearer` how far the hand came towards the listener in metres.
func hold(by: Vector3, nearer: float, delta: float) -> void:
	if _now == null or not by.is_finite() or not is_finite(nearer):
		return
	_now.held = true
	_now.spin = _now.spin.lerp((by / maxf(delta, 0.004)).limit_length(6.0), 1.0 - exp(-delta * 25.0))
	_now.pull = clampf(_now.pull + nearer * 3.0, -1.0, 1.0)


## These stay where they are and turn around their own middle, like a globe on its stand.
const PINNED := [7, 8]


func pinned() -> bool:
	return _now != null and _now.index in PINNED


func middle() -> Vector3:
	return (_now.root.get_child(0) as Node3D).global_position


## In the ride a held grip chooses the way: -1 left, 1 right. True once it is accepted.
func steer(side: int) -> bool:
	return _now != null and _now.arena != null and _now.arena.steer(side)


func _step_hands(delta: float) -> void:
	var lone: bool = _s.index in [3, 7, 8, 11]  # a single thing, not the whole surroundings
	if not _s.held:
		_s.spin *= exp(-delta * (1.2 if _s.index in PINNED else (2.6 if lone else 0.7)))
		_s.pull *= exp(-delta / 6.0)
	_s.held = false
	if _s.spin.length() > 0.0005:
		_s.grab = (Basis(_s.spin.normalized(), _s.spin.length() * delta) * _s.grab).orthonormalized()
		if not _s.grab.is_finite():
			_s.grab = Basis.IDENTITY
			_s.spin = Vector3.ZERO
	for m in _s.mats:
		m.set_shader_parameter("grab", _s.grab)
		m.set_shader_parameter("pull", _s.pull)
	match _s.index:
		1 when rich:
			var by := (_s.spin.z - 0.6 * _s.spin.y) * delta
			_s.roll = fposmod(_s.roll + by, TAU)
			_s.slack = (_s.slack + by) * exp(-delta / 1.6)
			_s.mats[0].set_shader_parameter("roll", _s.roll)
			_s.mats[0].set_shader_parameter("coil", clampf(-_s.slack / 14.0, -0.12, 0.12))
		0, 3, 5, 11: _s.root.basis = _s.grab
		7, 8: (_s.root.get_child(0) as Node3D).basis = _s.grab


# Balls from the hands. A pulled trigger blows one up at the hand; let go, it hovers there. A
# grip takes it, the swing of the arm throws it. The cluster draws it in, and it merges.
enum Ball { GROWS, HOVERS, HELD, FLIES, MERGED }
signal plopped(hand: int)
const BALLS := 8
var grips: Array[bool] = [false, false]
var _dent := PackedVector3Array()  # how far each ball of the cluster is knocked away
var _dent_v := PackedVector3Array()
var _swell := 0.0


## Where a ball sits at a hand, seen from the middle of the cluster.
func _tip(hand: int, size: float) -> Vector3:
	var h := GpuSim.hands[hand]
	var from: Vector3 = h.from
	return from + ((h.to as Vector3) - from).normalized() * (0.12 + maxf(size, 0.0)) - middle()


## A fresh grip: is there a ball at this hand, or in its line of sight?
func catch_ball(hand: int) -> bool:
	if _now == null or _now.index != 7 or GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0:
		return false
	var from := (GpuSim.hands[hand].from as Vector3) - middle()
	var dir := ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()
	var best := {}
	var least := 1.0
	for b in _now.extra:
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
	return _now != null and _now.extra.any(func(b: Dictionary) -> bool: return b.state == Ball.HELD and b.hand == hand)


func _hand_balls(delta: float) -> void:
	for i in GpuSim.hands.size():
		var pulled: float = GpuSim.hands[i].grab
		var own := _s.extra.filter(func(b: Dictionary) -> bool: return b.hand == i and b.state in [Ball.GROWS, Ball.HELD])
		if _s == _now and pulled > 0.5 and own.is_empty():
			if _s.extra.size() < BALLS:
				_s.extra.append({"state": Ball.GROWS, "hand": i, "at": _tip(i, 0.0), "v": Vector3.ZERO, "size": -0.05, "age": 0.0, "own": randf() * TAU})
			else:
				for b in _s.extra:  # no room: the oldest one in the cluster dissolves
					if b.state == Ball.MERGED:
						b.age = 1000.0
						break
	for b in _s.extra:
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
				elif b.state == Ball.HELD and not grips[b.hand]:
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
					plopped.emit(b.hand)
			Ball.MERGED:
				var f: float = b.own
				var t := Audio.phase * 0.5 + f
				var home := _s.grab * (Vector3(sin(t * 0.9 + f), sin(t * 0.7 + f * 2.0), cos(t * 0.8 + f * 3.0)) * 0.72)
				v = (v.limit_length(3.0) + (home - at) * 5.0 * delta) * exp(-delta * 1.5)
				at = (at + v * delta).limit_length(1.4)
				if b.age < 30.0:
					b.size = minf(b.size + delta * 0.10, 0.30)
				else:
					b.size -= delta * (0.5 if b.age > 900.0 else 0.08)
		b.at = at
		b.v = v
	_s.extra = _s.extra.filter(func(b: Dictionary) -> bool: return b.size > -0.4 and (b.at as Vector3).is_finite() and (b.at as Vector3).length() < 13.0)


## A ball hits the cluster: everything near is pushed aside, wobbles, and swells for a moment.
func _splash(at: Vector3, v: Vector3) -> void:
	_swell = 1.0
	for i in 8:
		var own := Vector3(_balls[i].x, _balls[i].y, _balls[i].z)
		var away := own - at * _s.grab
		_dent_v[i] += (away.normalized() * 1.6 + v * _s.grab * 0.35).limit_length(3.5) * exp(-away.length() * 0.9)


func _begin(i: int) -> void:
	_old = _now
	_now = Stage.new()
	_s = _now
	_build(i)
	_mix = 0.0
	worst_ms = 0.0
	_side(_now, 1.0)
	if _old:
		_side(_old, -1.0)
		# Both share the graphics card for a moment, so both bring fewer particles.
		if _old.sim:
			_old.sim.thin_out(maxi(_old.sim.chunks / 2, 1))
		if sim:
			sim.thin_out(2)


func _finish() -> void:
	_side(_now, 0.0)
	if _old:
		print("BLENDE %s -> %s, laengstes Bild %.1f ms" % [NAMES[_old.index], NAMES[index], worst_ms])
		_old.root.queue_free()
		_old = null


## Makes a module that has just been fetched ready, while another visual goes on: the graphics
## card gets its shaders and has time to translate them, then it is drawn once unseen.
func ready_up(id: String) -> void:
	if PACKED.find_key(id) == null:
		return
	for path in modules.shaders(id):
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		_kept[path] = ResourceLoader.load_threaded_get(path)
	await get_tree().create_timer(2.0).timeout
	while blending() or _now == null:
		await get_tree().process_frame
	_warming = true
	var stage := Stage.new()
	_s = stage
	_build(PACKED.find_key(id))
	_side(stage, -1.0)  # as if it had already left
	for i in 4:
		await get_tree().process_frame
	stage.root.queue_free()
	_warming = false


func _side(stage: Stage, side: float) -> void:
	for m in stage.mats:
		m.set_shader_parameter("mix_side", side)
	if stage.sim:
		stage.sim.mix_side(side)


func _step(delta: float) -> void:
	if _s.visual:
		_s.visual.step(delta)
	match _s.index:
		0: _step_threads(delta)
		1 when rich: _step_tunnel(delta)
		3 when not rich:
			_burst += (Audio.beat * 0.9 - _burst) * (1.0 - exp(-delta * 8.0))
			_s.mats[0].set_shader_parameter("burst", _burst)
		2: _step_fractal(delta)
		7: _step_balls(delta)
		9: _step_trance(delta)
		12: _step_story(delta)
		8:
			var cycle := pingpong(Audio.phase * 0.045, 1.0)
			_s.mats[0].set_shader_parameter("morph", clampf(cycle * 1.8 - 0.4, 0.0, 1.0))


func _build(i: int) -> void:
	_s.index = i
	if PACKED.has(i):
		_s.visual = modules.make(PACKED[i])
	if _s.visual:
		_s.root = _s.visual
		add_child(_s.root)
		_s.visual.rich = rich
		_s.visual.kept = _kept
		_s.visual.build()
		_s.mats = _s.visual.mats
		return
	_s.root = Node3D.new()
	add_child(_s.root)
	match i:
		0:
			var threads := 1536 if rich else 768
			_mesh(Visual.ball(40.0), "threads_ground", -10)
			_mesh(_threads(threads + threads / 8, 10), "threads").get_surface_override_material(0) \
				.set_shader_parameter("N", float(threads))
			_thread_time = float(OS.get_environment("KR_THREADS"))
			_day_time = _thread_time
		1:
			if rich:
				_mesh(Visual.ball(40.0), "tunnel_deep").get_surface_override_material(0) \
					.set_shader_parameter("history", Audio.history)
			else:
				_mesh(_grid(144, 200), "tunnel")
		2:
			_mesh(Visual.ball(40.0), "fractal")
			_fractal_time = float(OS.get_environment("KR_FRACTAL"))
		3:
			if rich:
				_s.sim = Galaxy.new()
				_s.root.add_child(_s.sim)
			else:
				_mesh(_quads(14000), "galaxy").transform = Transform3D(
					Basis(Vector3.RIGHT, 0.5), Vector3(0, -0.6, -3.8))
		4:
			var arena := Arena.new()
			_s.root.add_child(arena)
			_s.arena = arena
			arena.build(_material)
			_s.mats.append_array(arena.mats)
		5:
			_mesh(_strips(900 if rich else 400, 80 if rich else 28), "scope").get_surface_override_material(0) \
				.set_shader_parameter("N", 80.0 if rich else 28.0)
			_mesh(_fullerene(), "comb")
		7:
			_mesh(Visual.ball(14.0), "metaballs").position = Vector3(0, 0, -2.5)
			_set_rays()
		8:
			if _tracing >= 0:
				WorkerThreadPool.wait_for_task_completion(_tracing)
				_tracing = -1
			_mesh(_attractor_mesh(), "attractor").position = Vector3(0, 0, -2.2)
			_s.mats[0].set_shader_parameter("thin", 0.55 if rich else 1.0)
		9:
			_mesh(Visual.ball(40.0), "trance").get_surface_override_material(0) \
				.set_shader_parameter("shells", 14.0 if rich else 5.0)
		10:
			_s.sim = Fluid.new()
			_s.root.add_child(_s.sim)
		11:
			_s.sim = Chladni.new()
			_s.root.add_child(_s.sim)
		12:
			_mesh(Visual.ball(40.0), "story")
			_open_story()


func _material(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	_kept[shader] = m.shader
	m.set_shader_parameter("audio_tex", Audio.texture)
	return m


func _mesh(mesh: Mesh, shader: String, priority := 0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := _material(shader)
	m.render_priority = priority
	mi.set_surface_override_material(0, m)
	# Shaders move the vertices, so the mesh bounds say nothing about visibility.
	mi.custom_aabb = AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_s.root.add_child(mi)
	_s.mats.append(m)
	return mi


## Many copies of one mesh, drawn in one go.
## A room like a fullerene: the cage of carbon C180, twelve pentagons among eighty hexagons,
## as a football continued. Plates close the faces, atoms and bonds shine behind the seams.
## CUSTOM0 holds the middle of the plate and the part: 0 face, 1 bevel, 2 side, 3 bond, 4 atom.
func _fullerene() -> ArrayMesh:
	if _kept.has("fullerene"):
		return _kept["fullerene"]
	const RADIUS := 9.0
	const FINE := 3
	var g := (1.0 + sqrt(5.0)) / 2.0
	var tips: Array[Vector3] = []
	for a: float in [-1.0, 1.0]:
		for b: float in [-g, g]:
			tips.append_array([Vector3(a, 0, b).normalized(), Vector3(b, a, 0).normalized(), Vector3(0, b, a).normalized()])
	# Every face of the icosahedron is cut into nine triangles. Their corners become the
	# middles of the plates, and their own middles the atoms.
	var middles: Array[Vector3] = []
	var atoms: Array[Vector3] = []
	var around: Array[Array] = []
	var near := func(p: Vector3) -> int:
		for i in middles.size():
			if middles[i].distance_squared_to(p) < 1e-4:
				return i
		middles.append(p)
		around.append([])
		return middles.size() - 1
	for a in 12:
		for b in range(a + 1, 12):
			for c in range(b + 1, 12):
				if maxf(tips[a].distance_to(tips[b]), maxf(tips[b].distance_to(tips[c]), tips[a].distance_to(tips[c]))) > 1.2:
					continue
				var at := func(u: int, v: int) -> Vector3:
					return (tips[a] * (FINE - u - v) + tips[b] * u + tips[c] * v).normalized()
				for u in FINE:
					for v in FINE - u:
						for turned in (2 if u + v < FINE - 1 else 1):
							var corners: Array[Vector3] = [at.call(u + turned, v + turned), at.call(u + 1, v), at.call(u, v + 1)]
							atoms.append((corners[0] + corners[1] + corners[2]).normalized())
							for corner in corners:
								around[near.call(corner)].append(atoms.size() - 1)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var info := PackedFloat32Array()
	var tone := PackedColorArray()
	var add := func(points: Array[Vector3], normals: Array[Vector3], middle: Vector3, part: float, own: Color) -> void:
		for i in 3:
			v.append(points[i])
			n.append(normals[i])
			info.append_array([middle.x, middle.y, middle.z, part])
			tone.append(own)
	var bonds := {}
	for i in middles.size():
		var middle := middles[i] * RADIUS
		var x := middles[i].cross(Vector3(0.3, 0.8, 0.52)).normalized()
		var y := middles[i].cross(x)
		var ring := around[i]
		ring.sort_custom(func(p: int, q: int) -> bool:
			return atan2(atoms[p].dot(y), atoms[p].dot(x)) < atan2(atoms[q].dot(y), atoms[q].dot(x)))
		var own := Color(fposmod(sin(i * 12.9898) * 43758.5, 1.0), 1.0 if ring.size() == 5 else 0.0, 0)
		var flat := Vector3.ZERO  # the middle of the corners: plates are flat, not domes
		for q: int in ring:
			flat += atoms[q] * RADIUS / ring.size()
		for q in ring.size():
			var a := atoms[ring[q]] * RADIUS
			var b := atoms[ring[(q + 1) % ring.size()]] * RADIUS
			var key := Vector2i(mini(ring[q], ring[(q + 1) % ring.size()]), maxi(ring[q], ring[(q + 1) % ring.size()]))
			bonds[key] = true
			# Each step outwards also moves away from the centre of the room, so every plate
			# stays within its own cone and can never touch its neighbours.
			var edge: Array = []
			for step: Array in [[0.86, 1.0], [0.955, 1.010], [0.955, 1.09]]:
				edge.append([flat.lerp(a, step[0]) * step[1], flat.lerp(b, step[0]) * step[1]])
			var inward := -middles[i]
			add.call([flat, edge[0][0], edge[0][1]] as Array[Vector3], [inward, inward, inward] as Array[Vector3], middle, 0.0, own)
			for part in 2:
				var p: Vector3 = edge[part][0]
				var o: Vector3 = edge[part + 1][0]
				var r: Vector3 = edge[part][1]
				var s: Vector3 = edge[part + 1][1]
				var face := (r - p).cross(o - p).normalized()
				if face.dot((p + r) * 0.5 - flat + inward) < 0.0:
					face = -face
				add.call([p, o, s] as Array[Vector3], [face, face, face] as Array[Vector3], middle, 1.0 + part, own)
				add.call([p, s, r] as Array[Vector3], [face, face, face] as Array[Vector3], middle, 1.0 + part, own)
	const BEHIND := RADIUS * 1.035
	for bond: Vector2i in bonds:
		var a := atoms[bond.x] * BEHIND
		var b := atoms[bond.y] * BEHIND
		var x := (b - a).cross(a).normalized()
		var y := (b - a).cross(x).normalized()
		for q in 6:
			var p := (x * cos(q * TAU / 6.0) + y * sin(q * TAU / 6.0))
			var o := (x * cos((q + 1) * TAU / 6.0) + y * sin((q + 1) * TAU / 6.0))
			add.call([a + p * 0.05, a + o * 0.05, b + o * 0.05] as Array[Vector3], [p, o, o] as Array[Vector3], (a + b) * 0.5, 3.0, Color())
			add.call([a + p * 0.05, b + o * 0.05, b + p * 0.05] as Array[Vector3], [p, o, p] as Array[Vector3], (a + b) * 0.5, 3.0, Color())
	var ball := SphereMesh.new()
	ball.radius = 0.17
	ball.height = 0.34
	ball.radial_segments = 14
	ball.rings = 7
	var round_mesh := ball.get_mesh_arrays()
	for i in atoms.size():
		var own := Color(fposmod(sin(i * 78.233) * 43758.5, 1.0), 0, 0)
		for q: int in round_mesh[Mesh.ARRAY_INDEX]:
			v.append(atoms[i] * BEHIND + (round_mesh[Mesh.ARRAY_VERTEX] as PackedVector3Array)[q])
			n.append((round_mesh[Mesh.ARRAY_NORMAL] as PackedVector3Array)[q])
			info.append_array([atoms[i].x * BEHIND, atoms[i].y * BEHIND, atoms[i].z * BEHIND, 4.0])
			tone.append(own)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_CUSTOM0] = info
	arr[Mesh.ARRAY_COLOR] = tone
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.custom_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
	print("FULLEREN %d Platten, davon %d Fünfecke, %d Atome, %d Bindungen" % [middles.size(),
		around.filter(func(r: Array) -> bool: return r.size() == 5).size(), atoms.size(), bonds.size()])
	_kept["fullerene"] = mesh
	return mesh


## Unit grid in x/y; the vertex shaders bend it into tunnels, ribbons, terrain.
func _grid(nu: int, nv: int) -> ArrayMesh:
	var key := "grid%s" % str([nu, nv])
	if not _kept.has(key):
		_kept[key] = _make_grid(nu, nv)
	return _kept[key]


func _make_grid(nu: int, nv: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for y in nv + 1:
		for x in nu + 1:
			v.append(Vector3(float(x) / nu, float(y) / nv, 0.0))
	for y in nv:
		for x in nu:
			var a := y * (nu + 1) + x
			idx.append_array([a, a + 1, a + nu + 1, a + 1, a + nu + 2, a + nu + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Separate thin bands: `layers` rows, each two vertices high.
func _strips(nu: int, layers: int) -> ArrayMesh:
	var key := "strips%s" % str([nu, layers])
	if not _kept.has(key):
		_kept[key] = _make_strips(nu, layers)
	return _kept[key]


func _make_strips(nu: int, layers: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for l in layers:
		var base := v.size()
		for x in nu + 1:
			v.append(Vector3(float(x) / nu, (l + 0.25) / layers, 0.0))
			v.append(Vector3(float(x) / nu, (l + 0.75) / layers, 0.0))
		for x in nu:
			var a := base + x * 2
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]


func _quad_indices(n: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	for i in n:
		var a := i * 4
		idx.append_array([a, a + 1, a + 2, a, a + 2, a + 3])
	return idx


func _quads(n: int) -> ArrayMesh:
	var key := "quads%s" % str([n])
	if not _kept.has(key):
		_kept[key] = _make_quads(n)
	return _kept[key]


func _make_quads(n: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in n:
		var p := Vector3(float(i) / n, rng.randf(), rng.randf())
		for c in CORNERS:
			v.append(p)
			uv.append(c)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = _quad_indices(n)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _attractor_mesh() -> ArrayMesh:
	if _attractors:
		return _attractors
	var n := 60000 if rich else 12000
	var fineness := 3.0 if rich else 1.0
	var a := _trace(n, 0.006 / fineness, Vector3(0.1, 0, 0), func(p: Vector3) -> Vector3:  # Lorenz
		return Vector3(10.0 * (p.y - p.x), p.x * (28.0 - p.z) - p.y, p.x * p.y - 8.0 / 3.0 * p.z))
	var b := _trace(n, 0.012 / fineness, Vector3(0.1, 0, 0), func(p: Vector3) -> Vector3:  # Aizawa
		return Vector3((p.z - 0.7) * p.x - 3.5 * p.y, 3.5 * p.x + (p.z - 0.7) * p.y,
			0.6 + 0.95 * p.z - p.z ** 3 / 3.0 - (p.x * p.x + p.y * p.y) * (1.0 + 0.25 * p.z)
			+ 0.1 * p.z * p.x ** 3))
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom := PackedFloat32Array()
	for i in n:
		for c in CORNERS:
			v.append(a[i])
			uv.append(c)
			uv2.append(Vector2(float(i) / n, 0))
			custom.append_array([b[i].x, b[i].y, b[i].z])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_INDEX] = _quad_indices(n)
	_attractors = ArrayMesh.new()
	_attractors.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return _attractors


## Integrates a flow (RK2), then centres and scales it to a radius of about 1.5 m.
func _trace(n: int, h: float, p: Vector3, f: Callable) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var centre := Vector3.ZERO
	for i in n + 500:
		p += h * (f.call(p + h * 0.5 * f.call(p)) as Vector3)
		if i >= 500:
			pts.append(p)
			centre += p / n
	var reach := 0.0
	for q in pts:
		reach = maxf(reach, q.distance_to(centre))
	for i in n:
		var q := (pts[i] - centre) * 1.5 / reach
		pts[i] = Vector3(q.x, q.z, q.y)
	return pts


## Flat strips for straight threads: x along, y across, z the number of the thread.
func _threads(count: int, parts: int) -> ArrayMesh:
	var key := "threads%d" % count
	if not _kept.has(key):
		_kept[key] = ribbons(count, parts)
	return _kept[key]


## Bands for a shader to lay out: x runs 0..1 along each, y is its two edges, z its number.
static func ribbons(count: int, parts: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in count:
		var base := v.size()
		for x in parts + 1:
			v.append(Vector3(float(x) / parts, -1.0, i))
			v.append(Vector3(float(x) / parts, 1.0, i))
		for x in parts:
			var a := base + x * 2
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


# --- Threads ------------------------------------------------------------------------------

const FIGURES := 6
const STAY := 9.0  # seconds a figure stands
const WEAVE := 11.0  # seconds to tie the next one
const ANGLES := [120.0, 144.0, 108.0, 72.0, 90.0, 135.0]  # degrees, a new one every eight beats
const NIGHT := 20.0  # neon on black
const DAY := 13.0  # dark on a glowing ground
const SWEEP := 7.0  # seconds for the border to travel around the listener
var _thread_time := 0.0
var _day_time := 0.0
var _thread_clock := 0.0
var _angle := 2.0
var _loose := 0.0
var _span := 1.0  # beats from one run of light to the next


func _step_threads(delta: float) -> void:
	_thread_time += delta
	_day_time += delta
	_thread_clock += delta * (0.5 + 1.2 * Audio.energy) * lerpf(1.0, Audio.surge, 0.6)
	var at := fposmod(_thread_time / (STAY + WEAVE), FIGURES)
	var figure := int(at)
	var weave := clampf(((at - figure) * (STAY + WEAVE) - STAY) / WEAVE, 0.0, 1.0)
	var clock := Audio.clock
	var steady := clock.confidence > 0.35
	var bar := int(clock.position / (8.0 * _span)) if steady else int(_thread_time / 5.0)
	# It turns every thread at once, so it may only creep (see threads.gdshader).
	var ahead := deg_to_rad(ANGLES[posmod(bar, ANGLES.size())]) - _angle
	_angle = Audio.sane(_angle + clampf(ahead * 0.5, -0.09, 0.09) * delta, 2.0, "angle")
	# The multiplier rests on whole numbers, where the figure closes.
	var m := pingpong(_thread_time * 0.045, 5.0)
	var part := smoothstep(0.15, 1.0, fposmod(m, 1.0))
	_loose = lerpf(_loose, [0.0, 0.5, 0.0, 0.38][int(_thread_time / 11.0) % 4], 1.0 - exp(-delta * 0.6))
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
	for mat in _s.mats:
		for p: Array in [["border", Vector4(axis.x, axis.y, axis.z, lerpf(1.25, -1.25, done))],
				["sides", Vector2(1.0, 0.0) if dawn else Vector2(0.0, 1.0)], ["hue", Audio.phase * 0.006 + (figure + weave) * 0.17],
				["figures", Vector2(figure, (figure + 1) % FIGURES)], ["weave", weave], ["clock", _thread_clock], ["angle", _angle],
				["times", 2.0 + floorf(m) + part], ["gaps", _loose],
				["ring", fposmod(clock.position / _span, 1.0) if steady else 1.0 - Audio.beat]]:
			mat.set_shader_parameter(p[0], p[1])


## One ball at first; after a few seconds mirrors close in from all sides until twelve of
## them, merging and parting, surround the listener. They stay, withdraw and come back.
func _step_fractal(delta: float) -> void:
	_fractal_time += delta
	var t := fposmod(_fractal_time, 60.0)
	var shut := smoothstep(4.0, 11.0, t) * (1.0 - smoothstep(44.0, 54.0, t))
	_s.mats[0].set_shader_parameter("mirror", shut)
	_s.mats[0].set_shader_parameter("clock", _fractal_time)


## Music may only push slowly here: the smoothing (time constant 0.9 s) keeps every
## brightness change far below three per second, whatever is playing.
func _step_trance(delta: float) -> void:
	_breath += (clampf(Audio.energy * 1.3, 0.0, 1.0) - _breath) * (1.0 - exp(-delta / 0.9))
	_trance_time += delta
	_drift += delta * (0.05 + 0.13 * _breath) * lerpf(1.0, Audio.surge, 0.5)
	var place := fposmod(_trance_time / 22.0, 4.0)
	var form := Vector4.ZERO
	form[int(place)] = 1.0 - smoothstep(0.45, 1.0, fposmod(place, 1.0))
	form[(int(place) + 1) % 4] = 1.0 - form[int(place)]
	for p: Array in [["form", form], ["drift", _drift], ["breath", _breath], ["clock", _trance_time]]:
		_s.mats[0].set_shader_parameter(p[0], p[1])


## Flight speed follows how the music compares with its own last seconds: breakdowns
## drift, drops surge, and every kick gives a small push.
# --- The story ----------------------------------------------------------------------------

const CHAPTERS := [0.0, 5.2, 11.5, 19.0, 26.0]  # spark, crystals, geode, heart, stars
const STORY := 32.0  # seconds
const TUBE := 3.4  # radius of the geode
const MOODS := [[Color(0.30, 0.55, 1.0), Color(0.85, 0.92, 1.0)], [Color(0.05, 0.75, 0.80), Color(1.0, 0.62, 0.15)],
	[Color(0.35, 0.16, 1.0), Color(1.0, 0.16, 0.50)], [Color(0.55, 0.05, 0.35), Color(1.0, 0.36, 0.08)], [Color(0.35, 0.55, 1.0), Color(1.0, 0.70, 0.40)]]
var story := float(OS.get_environment("KR_STORY"))  # seconds into it
var told := 0  # how often it has come to its end
var _story_travel := 0.0
var _trail := PackedVector4Array()
var _title: Label3D
var _title_time := 0.0


func _open_story() -> void:
	story = float(OS.get_environment("KR_STORY"))
	told = 0
	_story_travel = 0.0
	_trail.clear()
	_set_rays()
	# One title at the very beginning, none between the chapters.
	_title = Label3D.new()
	_title.text = NAMES[12].to_upper()
	_title.font = Look.now.title
	_title.font_size = 80
	_title.pixel_size = 0.0022
	_title.outline_size = 0
	_title.no_depth_test = true
	_title.render_priority = 5
	_title.position = Vector3(0, -0.62, -2.7)
	_title.rotation.x = -0.22
	_title.visible = false
	_title_time = 0.0
	_s.root.add_child(_title)


static func _ease(from: float, to: float, t: float) -> float:
	return smoothstep(from, to, t)


## Tells the story. It runs a little faster or slower, so that every chapter begins on a beat.
func _step_story(delta: float) -> void:
	var clock := Audio.clock
	var next := STORY
	for start: float in CHAPTERS:
		if start > story + 0.001:
			next = start
			break
	var rate := 1.0
	var rest := next - story
	if clock.confidence > 0.35 and rest > 0.02:
		var first := (1.0 - fposmod(clock.position, 1.0)) * clock.period
		var real := first + maxf(roundf((rest - first) / clock.period), 0.0) * clock.period
		rate = clampf(rest / maxf(real, 0.02), 0.8, 1.25)
	if blending() and _title_time == 0.0:
		rate *= 0.3  # the title comes after the blend, and the spark must not fall before it is gone
	story += delta * rate
	if story >= STORY:
		story -= STORY
		told += 1
		_story_travel = 0.0
	var t := story
	var at := 0
	for i in CHAPTERS.size():
		if t >= CHAPTERS[i]:
			at = i
	# The world: flat water, rolled into a tube, widened into a hall.
	var roll := _ease(11.5, 15.0, t)
	var radius := 1.0 / lerpf(1.0 / 200.0, 1.0 / TUBE, roll * roll * (3.0 - 2.0 * roll) if roll < 1.0 else 1.0)
	var closed := _ease(13.0, 15.0, t)
	var down := lerpf(1.6, TUBE, _ease(12.5, 15.0, t))
	var hall := _ease(19.0, 22.0, t)
	if t >= 15.0:
		radius = lerpf(TUBE, 10.0, hall)
		down = radius
	var places := 20.0 if t >= 15.0 else TAU * radius / (TAU * TUBE / 20.0)
	var long := TAU * radius / places if t >= 15.0 else TAU * TUBE / 20.0
	_story_travel += delta / long * lerpf(0.35 * _ease(5.2, 9.0, t), 4.0, _ease(13.0, 16.0, t)) * (1.0 - 0.86 * _ease(18.5, 21.5, t)) * lerpf(1.0, Audio.surge, 0.35)
	# The spark: it hovers, falls, rises again, flies ahead, enters the heart.
	var p := Vector3(0.55 * sin(t * 1.1), 0.22 + 0.16 * sin(t * 1.7), -2.2 + 0.3 * cos(t * 0.9))
	p = p.lerp(Vector3(0, 0.3, -2.6), _ease(3.0, 4.3, t))
	p.y -= 1.9 * pow(clampf((t - 4.3) / 0.9, 0.0, 1.0), 2.0)
	var bright := _ease(0.0, 1.2, t)
	if t >= 5.2:
		var up := _ease(6.0, 9.0, t)
		p = Vector3(0.5 * sin(t * 0.8) * up, lerpf(-1.75, 0.15, up), lerpf(-2.6, -4.2, up))
		bright = lerpf(0.35, 1.15, _ease(5.8, 8.0, t))
		var ahead := _ease(12.0, 16.0, t) * (1.0 - _ease(18.5, 21.0, t))
		p += Vector3(0.95 * sin(t * 1.9), 0.75 * cos(t * 1.4), -3.4 - 0.9 * Audio.beat) * ahead
	var far := lerpf(27.0, 7.0, _ease(19.0, 22.5, t))
	var centre := Vector3(0, 0.25, -far)
	if t >= 21.0:
		p = p.lerp(centre, _ease(21.0, 23.4, t))
		bright *= 1.0 - _ease(23.2, 23.8, t)
	var lit := _ease(23.2, 25.0, t)
	var burst := clampf((t - 26.0) / 2.4, 0.0, 1.0)
	var size := 2.1 * (1.0 + 0.05 * Audio.beat * lit) + 24.0 * burst * burst
	if t >= 26.0:  # one of the stars is the next spark
		p = Vector3(0, 0.22 + 0.05 * (STORY - t), -1.9).lerp(Vector3(0.6, 2.2, -4.5), 1.0 - _ease(27.5, 31.5, t))
		bright = _ease(28.5, 31.5, t) * (1.0 if t < STORY else 0.0)
	else:
		bright *= 1.0
	if told > 0 and t < 1.2:
		bright = 1.0
	# A hand with a pulled trigger lures it.
	for l in lamps:
		if l.w > 0.02:
			p = p.lerp(Vector3(l.x, l.y, l.z) * maxf(p.length(), 1.2), l.w * 0.75)
	if _trail.is_empty() or Vector3(_trail[0].x, _trail[0].y, _trail[0].z).distance_to(p) > 1.5:
		_trail.resize(12)
		_trail.fill(Vector4(p.x, p.y, p.z, 0.0))
	for i in range(11, 0, -1):  # every point runs after the one before it
		_trail[i] = _trail[i].lerp(_trail[i - 1], 1.0 - exp(-delta * 16.0))
	_trail[0] = Vector4(p.x, p.y, p.z, bright)
	var mood := func(which: int) -> Vector3:
		var now: Color = MOODS[at][which]
		var before: Color = MOODS[posmod(at - 1, 5)][which]
		var c := before.lerp(now, _ease(0.0, 2.0, t - CHAPTERS[at]) if at > 0 or told > 0 else 1.0)
		return Vector3(c.r, c.g, c.b)
	for v: Array in [["radius", radius], ["down", down], ["lot", TAU * radius / places], ["around", roundf(places)], ["closed", closed],
			["grow", 0.0 if t < 5.2 else (t - 5.2) * 1.7 + pow(maxf(t - 7.5, 0.0), 2.0) * 1.2 + 200.0 * closed], ["tall", 1.0 - _ease(27.0, 29.8, t)],
			["ground", _ease(0.0, 2.0, t) * (1.0 - _ease(28.0, 30.5, t))], ["travel", _story_travel], ["long_lot", long], ["ripple", t - 5.2 if t >= 5.2 and t < 15.0 else -1.0],
			["spark", _trail[0]], ["trail", _trail], ["heart", Vector4(far, size, lit, burst)], ["stars", _ease(26.0, 28.0, t) * (1.0 - _ease(30.5, 32.0, t))],
			["fall", t * 0.16], ["cool", mood.call(0)], ["warm", mood.call(1)]]:
		_s.mats[0].set_shader_parameter(v[0], v[1])
	# Text cannot crumble like the visuals do, so it waits for the blend to end.
	if not blending():
		_title_time += delta
	if is_instance_valid(_title):
		var show := _ease(0.2, 1.2, _title_time) * (1.0 - _ease(2.3, 3.3, _title_time)) * (0.0 if blending() else 1.0)
		_title.modulate = Color(1, 1, 1, 0.8 * show)
		_title.visible = show > 0.01


func _step_tunnel(delta: float) -> void:
	_now_loud = lerpf(_now_loud, Audio.energy, 1.0 - exp(-delta / 0.25))
	_usual_loud = lerpf(_usual_loud, Audio.energy, 1.0 - exp(-delta / 9.0))
	var drive := clampf(_now_loud + (_now_loud / maxf(_usual_loud, 0.06) - 1.0) * 0.5, 0.0, 1.2)
	var goal := 0.7 + 4.0 * pow(drive, 1.4)
	_pace = lerpf(_pace, goal, 1.0 - exp(-delta / (0.45 if goal > _pace else 0.9)))
	_travel = fposmod(_travel + delta * _pace * lerpf(1.0, Audio.surge, 0.7), 1024.0)
	_calm_pace = lerpf(_calm_pace, _pace, 1.0 - exp(-delta / 0.8))
	_tunnel_clock += delta
	for p: Array in [["travel", _travel], ["speed", _pace], ["calm_speed", _calm_pace],
			["clock", _tunnel_clock]]:
		_s.mats[0].set_shader_parameter(p[0], p[1])


## Heavy pixel shaders without hard edges look the same at a lower resolution.
func render_scale() -> float:
	if rich and _warm < NAMES.size() * 2:
		return 0.7 if _warm < NAMES.size() else 1.0
	var least := 1.0
	for stage: Stage in [_old, _now]:
		if stage:
			var own := (0.55 if stage.index == 12 else 0.7) if stage.index in [1, 2, 12] and rich else 1.0
			least = minf(least, stage.visual.sharpness if stage.visual else (stage.sim.render_scale if stage.sim else own))
	return least


func _step_balls(delta: float) -> void:
	_balls.resize(8 + BALLS)
	_dent.resize(8)
	_dent_v.resize(8)
	var dt := minf(delta, 0.03)
	_swell *= exp(-dt * 3.0)
	var t := Audio.phase * 0.6
	for i in 8:
		var f := float(i)
		_dent_v[i] = (_dent_v[i] - _dent[i] * 32.0 * dt) * exp(-dt * 2.4)
		_dent[i] += _dent_v[i] * dt
		var p := Vector3(sin(t * (0.7 + f * 0.09) + f * 2.4), sin(t * (0.9 - f * 0.05) + f * 1.7),
			cos(t * (0.6 + f * 0.07) + f * 3.1)) * 0.68 + _dent[i]
		var s := Audio.bands[4 + i * 6]
		_balls[i] = Vector4(p.x, p.y, p.z, 0.20 + 0.20 * s + 0.07 * Audio.beat + 0.07 * _swell)
	_hand_balls(dt)
	for i in _s.extra.size():
		var at: Vector3 = (_s.extra[i].at as Vector3) * _s.grab
		_balls[8 + i] = Vector4(at.x, at.y, at.z, (_s.extra[i].size as float) + 0.05 * Audio.beat + 0.10 * Audio.bands[6 + i * 5])
	_s.mats[0].set_shader_parameter("many", 8 + _s.extra.size())
	_s.mats[0].set_shader_parameter("balls", _balls)
