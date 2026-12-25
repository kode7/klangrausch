class_name Arena
extends Node3D
## A ride through a city of light. The streets form a grid, and the rider mostly turns at the
## crossings. All cycles ride evenly; it is the city, the sun and the stars that dance. The world is moved and turned around the
## listener, so the sun, fixed in that world, comes into view and leaves it again.

const BLOCK := 36.0
const STREET := 5.0  # half width
const CORNER := 5.0  # radius of a turn
const FLOOR := -1.6
const VIEW := 4  # blocks in each direction
const RIVALS := 3  # they ride the same route, a little ahead
const STRAYS := 3  # these go their own ways
const REACH := 90.0  # length of a wall of light
const WAYS: Array[Vector2] = [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
const COLOURS: Array[Color] = [Color(0.05, 0.75, 1.0), Color(1.0, 0.33, 0.03), Color(1.0, 0.06, 0.38), Color(0.95, 0.75, 0.10),
	Color(0.35, 0.15, 1.0), Color(0.10, 1.0, 0.55), Color(1.0, 0.33, 0.03)]


## Somebody on a cycle: a chain of streets, and the wall behind.
class Rider:
	var legs: Array[Vector3i] = []  # crossing a street starts at (x, z), and its way
	var before := 0  # the way of the street before the first one
	var along := 0.0  # metres since the start of the first street
	var side := 0.0  # metres to the right of the middle
	var trail := PackedVector2Array()  # newest last; the very last one moves with the cycle
	var facing := Vector2(0, -1)
	var fixed := Vector2(0, -1)  # facing at the last fixed point
	var lean := 0.0  # into the corner, to the right
	var cycle: Node3D
	var mirror: Node3D


static var _parts: Array[ArrayMesh] = []
static var rays := false  # reflections by ray tracing, see arena_rays.gdshaderinc
static var bounces := 2

var mats: Array[ShaderMaterial] = []
var _world := Node3D.new()
var _me := Rider.new()
var _others: Array[Rider] = []
var _city: MultiMesh
var _walls: MultiMesh
var _speed := 14.0
var _origin := Vector2i.ZERO  # crossing that is (0, 0) at the moment
var _time := 0.0
var _straight := 0
var _last_turn := 0
var _same_turns := 0
var _traced: Array[ShaderMaterial] = []  # materials that trace rays
var _lots: ImageTexture
var _kick := Vector2.ZERO  # beats: even ones, odd ones
var _dance := Vector2.ZERO  # the same with a soft start
var _beats := 0
var _delta := 0.0


func build(material: Callable) -> void:
	add_child(_world)
	var sky := _add(_sphere(235.0), material.call("arena_sky"), -10)
	sky.reparent(self, false)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 470.0
	_add(plane, material.call("arena_floor"), -5).position.y = FLOOR
	_city = _crowd(BoxMesh.new(), (VIEW * 2 + 1) * (VIEW * 2 + 1) * 8, material.call("arena_city"), false)
	_walls = _crowd(_sheet(), 1400, material.call("arena_wall"), true)
	mats[3].set_shader_parameter("reach", REACH)
	var shell: ShaderMaterial = material.call("arena_cycle")
	var light: ShaderMaterial = material.call("arena_cycle")
	light.set_shader_parameter("burning", 1.0)
	mats.append_array([shell, light])
	_traced = [mats[1], mats[2], shell]
	_me.legs = [Vector3i(0, 0, 0)]
	_plan(_me, 6)
	for i in RIVALS + STRAYS:
		var r := Rider.new()
		r.side = [2.2, -2.4, 3.4, 0.0, 0.0, 0.0][i]
		if i >= RIVALS:
			_stray(r)
		_others.append(r)
	for i in _others.size() + 1:
		var r: Rider = _me if i == 0 else _others[i - 1]
		r.cycle = _cycle(shell, light, COLOURS[i], i > 0)
		if i > 0:
			r.mirror = _cycle(shell, light, COLOURS[i])
	_me.cycle.reparent(self, false)
	_me.cycle.position = Vector3(0, FLOOR, -0.35)
	_place_city()


func _add(mesh: Mesh, m: ShaderMaterial, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	m.render_priority = priority
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3.ONE * -240.0, Vector3.ONE * 480.0)
	_world.add_child(mi)
	mats.append(m)
	return mi


func _crowd(mesh: Mesh, count: int, m: ShaderMaterial, colours: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = colours
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3.ONE * -240.0, Vector3.ONE * 480.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	_world.add_child(mi)
	mats.append(m)
	return mm


static func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return s


static func _sheet() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## A light cycle of the later kind: two hubless wheels, an arched body between them and a
## rider lying along it. Faces -z, stands on y = 0. Built once and shared: doing it for
## every cycle made the change to this visual stutter. [bike, its light, rider, their light]
static func _cycle_parts() -> Array[ArrayMesh]:
	if not _parts.is_empty():
		return _parts
	var st: Array[SurfaceTool] = []
	for i in 4:
		st.append(SurfaceTool.new())
		st[i].begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [-0.90, 0.90]:
		# Broad tyres, open in the middle, with a burning ring where the hub would be.
		_turn(st[0], Vector3(0, 0.38, z), [Vector2(0.235, 0.115), Vector2(0.29, 0.14), Vector2(0.34, 0.125), Vector2(0.37, 0.085),
			Vector2(0.38, 0.03), Vector2(0.38, -0.03), Vector2(0.37, -0.085), Vector2(0.34, -0.125), Vector2(0.29, -0.14), Vector2(0.235, -0.115)])
		_turn(st[1], Vector3(0, 0.38, z), [Vector2(0.232, 0.10), Vector2(0.226, 0.0), Vector2(0.232, -0.10)])
		for x: float in [-1.0, 1.0]:
			_turn(st[1], Vector3(0, 0.38, z), [Vector2(0.312, 0.1385 * x), Vector2(0.318, 0.139 * x), Vector2(0.324, 0.135 * x)])
	# The arch from fender to fender, the belly, and the cheeks that hold the wheels.
	_sweep(st[0], [Vector3(0, 0.50, -1.36), Vector3(0, 0.74, -1.18), Vector3(0, 0.83, -0.88), Vector3(0, 0.80, -0.50), Vector3(0, 0.66, -0.05),
		Vector3(0, 0.66, 0.40), Vector3(0, 0.79, 0.80), Vector3(0, 0.80, 1.05), Vector3(0, 0.62, 1.36)],
		[Vector2(0.03, 0.012), Vector2(0.12, 0.03), Vector2(0.155, 0.045), Vector2(0.17, 0.09), Vector2(0.15, 0.12), Vector2(0.15, 0.11),
		Vector2(0.165, 0.06), Vector2(0.14, 0.04), Vector2(0.05, 0.015)])
	_sweep(st[0], [Vector3(0, 0.40, -0.50), Vector3(0, 0.36, -0.22), Vector3(0, 0.34, 0.15), Vector3(0, 0.40, 0.50)],
		[Vector2(0.05, 0.05), Vector2(0.15, 0.17), Vector2(0.16, 0.18), Vector2(0.05, 0.06)])
	for x: float in [-1.0, 1.0]:
		_sweep(st[0], [Vector3(x * 0.185, 0.40, -0.98), Vector3(x * 0.19, 0.55, -0.66), Vector3(x * 0.165, 0.58, -0.20), Vector3(x * 0.165, 0.50, 0.25),
			Vector3(x * 0.19, 0.50, 0.66), Vector3(x * 0.185, 0.40, 0.98)],
			[Vector2(0.018, 0.05), Vector2(0.025, 0.085), Vector2(0.035, 0.10), Vector2(0.035, 0.09), Vector2(0.025, 0.07), Vector2(0.018, 0.045)])
		_sweep(st[1], [Vector3(x * 0.21, 0.42, -0.98), Vector3(x * 0.222, 0.59, -0.66), Vector3(x * 0.207, 0.625, -0.20), Vector3(x * 0.205, 0.545, 0.25),
			Vector3(x * 0.222, 0.535, 0.66), Vector3(x * 0.21, 0.42, 0.98)], [Vector2.ONE * 0.004, Vector2.ONE * 0.013, Vector2.ONE * 0.013,
			Vector2.ONE * 0.013, Vector2.ONE * 0.013, Vector2.ONE * 0.004], 6)
		_sweep(st[1], [Vector3(x * 0.115, 0.79, -1.16), Vector3(x * 0.145, 0.865, -0.88), Vector3(x * 0.14, 0.87, -0.60)],
			[Vector2.ONE * 0.004, Vector2.ONE * 0.010, Vector2.ONE * 0.004], 6)
		_sweep(st[0], [Vector3(x * 0.10, 0.80, -0.62), Vector3(x * 0.27, 0.80, -0.70), Vector3(x * 0.34, 0.77, -0.66)],
			[Vector2(0.03, 0.03), Vector2(0.022, 0.022), Vector2(0.02, 0.02)], 8)
		# The rider: arms and legs.
		_sweep(st[2], [Vector3(x * 0.17, 1.00, -0.20), Vector3(x * 0.27, 0.90, -0.40), Vector3(x * 0.29, 0.80, -0.66)],
			[Vector2(0.062, 0.062), Vector2(0.050, 0.050), Vector2(0.036, 0.036)], 10)
		_sweep(st[2], [Vector3(x * 0.10, 0.86, 0.50), Vector3(x * 0.22, 0.80, 0.18), Vector3(x * 0.25, 0.64, 0.02), Vector3(x * 0.24, 0.50, 0.32), Vector3(x * 0.23, 0.40, 0.60)],
			[Vector2(0.09, 0.09), Vector2(0.082, 0.085), Vector2(0.066, 0.07), Vector2(0.055, 0.055), Vector2(0.045, 0.06)], 10)
		_sweep(st[3], [Vector3(x * 0.20, 1.045, -0.20), Vector3(x * 0.315, 0.935, -0.40), Vector3(x * 0.325, 0.82, -0.64)], [Vector2.ONE * 0.006,
			Vector2.ONE * 0.008, Vector2.ONE * 0.004], 6)
		_sweep(st[3], [Vector3(x * 0.19, 0.90, 0.46), Vector3(x * 0.30, 0.84, 0.18), Vector3(x * 0.315, 0.66, 0.02)], [Vector2.ONE * 0.004,
			Vector2.ONE * 0.008, Vector2.ONE * 0.006], 6)
	_sweep(st[2], [Vector3(0, 0.80, 0.66), Vector3(0, 0.88, 0.48), Vector3(0, 0.95, 0.18), Vector3(0, 1.00, -0.12), Vector3(0, 0.98, -0.30)],
		[Vector2(0.09, 0.06), Vector2(0.16, 0.11), Vector2(0.15, 0.11), Vector2(0.20, 0.12), Vector2(0.10, 0.08)])
	_sweep(st[2], [Vector3(0, 1.02, -0.24), Vector3(0, 1.07, -0.32), Vector3(0, 1.10, -0.42), Vector3(0, 1.08, -0.55), Vector3(0, 1.04, -0.60)],
		[Vector2(0.06, 0.06), Vector2(0.112, 0.115), Vector2(0.125, 0.13), Vector2(0.095, 0.10), Vector2(0.04, 0.05)])
	# A line down the back into the disc between the shoulders, and one across the visor.
	_sweep(st[3], [Vector3(0, 1.005, 0.42), Vector3(0, 1.068, 0.18), Vector3(0, 1.128, -0.06)], [Vector2.ONE * 0.004, Vector2.ONE * 0.008, Vector2.ONE * 0.008], 6)
	_turn(st[3], Vector3(0, 1.125, -0.13), [Vector2(0.052, 0.0), Vector2(0.060, 0.008), Vector2(0.068, 0.0), Vector2(0.060, -0.008), Vector2(0.052, 0.0)],
		Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.BACK, 0.0) * Basis(Vector3.RIGHT, 0.0))
	_sweep(st[3], [Vector3(-0.118, 1.12, -0.44), Vector3(-0.08, 1.115, -0.535), Vector3(0, 1.11, -0.575), Vector3(0.08, 1.115, -0.535), Vector3(0.118, 1.12, -0.44)],
		[Vector2.ONE * 0.005, Vector2.ONE * 0.009, Vector2.ONE * 0.010, Vector2.ONE * 0.009, Vector2.ONE * 0.005], 6)
	for tool in st:
		_parts.append(tool.commit())
	return _parts


## Spins an outline, (radius, sideways), around an axle through `at`.
static func _turn(st: SurfaceTool, at: Vector3, outline: Array, tilt := Basis.IDENTITY) -> void:
	const N := 44
	for i in N:
		for k in outline.size() - 1:
			var p: Vector2 = outline[k]
			var q: Vector2 = outline[k + 1]
			var out := Vector2(p.y - q.y, q.x - p.x).normalized()  # (away from the axle, sideways)
			var corner := func(o: Vector2, turn: int) -> void:
				var a := turn * TAU / N
				st.set_normal(tilt * Vector3(out.y, cos(a) * out.x, sin(a) * out.x))
				st.add_vertex(at + tilt * Vector3(o.y, cos(a) * o.x, sin(a) * o.x))
			for c: Array in [[p, i], [q, i], [q, i + 1], [p, i], [q, i + 1], [p, i + 1]]:
				corner.call(c[0], c[1])


## A smooth body along a line, with an elliptic section given at each of its points.
static func _sweep(st: SurfaceTool, line: Array, girth: Array, sides := 16) -> void:
	const FINE := 5
	var n := line.size()
	var rings: Array[Array] = []
	for s in (n - 1) * FINE + 1:
		var k := mini(s / FINE, n - 2)
		var t := float(s - k * FINE) / FINE
		var a: Vector3 = line[maxi(k - 1, 0)]
		var b: Vector3 = line[k]
		var c: Vector3 = line[k + 1]
		var d: Vector3 = line[mini(k + 2, n - 1)]
		var at := b.cubic_interpolate(c, a, d, t)
		var ahead := (b.cubic_interpolate(c, a, d, minf(t + 0.02, 1.0)) - b.cubic_interpolate(c, a, d, maxf(t - 0.02, 0.0))).normalized()
		var wide: Vector2 = (girth[k] as Vector2).cubic_interpolate(girth[k + 1], girth[maxi(k - 1, 0)], girth[mini(k + 2, n - 1)], t).max(Vector2.ONE * 0.001)
		var side := Vector3.RIGHT.slide(ahead).normalized() if absf(ahead.x) < 0.95 else Vector3.BACK
		rings.append([at, side, side.cross(ahead).normalized(), wide])
	var spot := func(ring: Array, i: int, scale: float) -> void:
		var a := i * TAU / sides
		var wide: Vector2 = ring[3]
		st.set_normal(((ring[1] as Vector3) * cos(a) / wide.x + (ring[2] as Vector3) * sin(a) / wide.y).normalized())
		st.add_vertex((ring[0] as Vector3) + ((ring[1] as Vector3) * cos(a) * wide.x + (ring[2] as Vector3) * sin(a) * wide.y) * scale)
	for r in rings.size() - 1:
		for i in sides:
			for c: Array in [[r, i], [r + 1, i], [r + 1, i + 1], [r, i], [r + 1, i + 1], [r, i + 1]]:
				spot.call(rings[c[0]], c[1], 1.0)
	for end: Array in [rings[0], rings[-1]]:
		for i in sides:
			for c: Array in [[0, 0.0], [i, 1.0], [i + 1, 1.0]]:
				spot.call(end, c[0], c[1])


func _cycle(shell: ShaderMaterial, light: ShaderMaterial, colour: Color, rider := true) -> Node3D:
	var node := Node3D.new()
	var parts := _cycle_parts()
	for part: Array in [[parts[0], shell], [parts[1], light], [parts[2], shell], [parts[3], light]].slice(0, 4 if rider else 2):
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = part[1]
		mi.set_instance_shader_parameter("tint", colour)
		node.add_child(mi)
	_world.add_child(node)
	return node


# --- Routes -------------------------------------------------------------------------------

func _plan(r: Rider, count: int) -> void:
	while r.legs.size() < count:
		var leg := r.legs[-1]
		var turn := 0
		if r == _me:
			# Mostly corners, never the same way round three times, and the sun gets its turn.
			turn = [-1, -1, 1, 1, 0][randi() % 5]
			if _straight >= 2:
				turn = 1 if randf() < 0.5 else -1
			if turn != 0 and turn == _last_turn and _same_turns >= 2:
				turn = -turn
			if leg.z != 0 and randf() < 0.25 and posmod(leg.z + turn, 4) != 0:
				turn = {1: -1, 3: 1}.get(leg.z, turn)
			_straight = _straight + 1 if turn == 0 else 0
			if turn != 0:
				_same_turns = _same_turns + 1 if turn == _last_turn else 1
				_last_turn = turn
		else:
			turn = [-1, 1, 0, 0][randi() % 4]
		var step := Vector2i(WAYS[leg.z])
		r.legs.append(Vector3i(leg.x + step.x, leg.y + step.y, posmod(leg.z + turn, 4)))


## Chooses the next turn that nobody on the route has reached yet.
func steer(side: int) -> bool:
	var first := ceili((_me.along + 7.5 + 8.0 * RIVALS + 5.0 + CORNER) / BLOCK)
	if first >= _me.legs.size():
		return false
	var leg := _me.legs[first - 1]
	var way := posmod(leg.z + side, 4)
	if _me.legs[first].z == way:
		return true
	var step := Vector2i(WAYS[leg.z])
	_me.legs.resize(first)
	_me.legs.append(Vector3i(leg.x + step.x, leg.y + step.y, way))
	_plan(_me, 6)
	return true


func _stray(r: Rider) -> void:
	var a := randi() % 4
	r.legs = [Vector3i(randi_range(-3, 3), randi_range(-3, 3), a)]
	r.before = a
	r.along = 0.0
	r.trail = PackedVector2Array()
	_plan(r, 4)


## Position and facing, `along` metres into the chain of streets.
func _pose(legs: Array[Vector3i], before: int, along: float, corner: float) -> Array[Vector2]:
	var k := clampi(int(along / BLOCK), 0, legs.size() - 2)
	var s := along - k * BLOCK
	var leg := legs[k]
	var from := Vector2(leg.x, leg.y) * BLOCK
	var way := WAYS[leg.z]
	var next := WAYS[legs[k + 1].z]
	var last := WAYS[before if k == 0 else legs[k - 1].z]
	if s < corner and last != way:
		return _arc(from, last, way, 0.5 + 0.5 * s / corner, corner)
	if s > BLOCK - corner and next != way:
		return _arc(from + way * BLOCK, way, next, 0.5 - 0.5 * (BLOCK - s) / corner, corner)
	return [from + way * s, way]


static func _arc(crossing: Vector2, into: Vector2, out: Vector2, u: float, corner: float) -> Array[Vector2]:
	var a := u * PI * 0.5
	var middle := crossing + (out - into) * corner
	return [middle - out * corner * cos(a) + into * corner * sin(a), into * cos(a) + out * sin(a)]


func _follow(r: Rider, pose: Array[Vector2]) -> void:
	var right := Vector2(-pose[1].y, pose[1].x)
	var at := pose[0] + right * r.side - pose[1] * 1.25  # the wall starts at the rear wheel
	var bend := clampf(r.facing.angle_to(pose[1]) / maxf(_delta, 0.004), -2.0, 2.0)
	r.lean = lerpf(r.lean, bend * 0.24, 1.0 - exp(-_delta * 5.0))
	r.facing = pose[1]
	if r.trail.size() < 2:
		r.trail = PackedVector2Array([at, at])
		r.fixed = r.facing
	r.trail[-1] = at
	if r.facing.angle_to(r.fixed) != 0.0 and absf(r.facing.angle_to(r.fixed)) > 0.10 or r.trail[-2].distance_to(at) > BLOCK:
		r.fixed = r.facing
		r.trail.append(at)
	var spot := pose[0] + right * r.side
	for node: Node3D in [r.cycle, r.mirror]:
		if node and r != _me:
			node.transform = Transform3D(Basis(Vector3.UP, atan2(-r.facing.x, -r.facing.y)) * Basis(Vector3.BACK, -r.lean), Vector3(spot.x, FLOOR, spot.y))
			if node == r.mirror:
				node.transform.basis = Basis.from_scale(Vector3(1, -1, 1)) * node.transform.basis


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_delta = dt
	var clock := Audio.clock
	# An even pace. Louder music only makes it a little faster over several seconds.
	_speed = Audio.sane(lerpf(_speed, 12.0 + 7.0 * Audio.energy, 1.0 - exp(-dt * 0.25)), 14.0, "speed")
	_me.along += _speed * dt
	if _me.along >= BLOCK:
		_next_street()
	var pose := _pose(_me.legs, _me.before, _me.along, CORNER)
	_follow(_me, pose)
	for i in _others.size():
		var r := _others[i]
		if i < RIVALS:
			var lead := 7.5 + 8.0 * i + 3.0 * sin(_time * 0.31 + i * 2.1)
			_follow(r, _pose(_me.legs, _me.before, _me.along + lead, CORNER))
		else:
			r.along += dt * (_speed + 7.0)
			if r.along >= BLOCK:
				r.before = r.legs[0].z
				r.legs.remove_at(0)
				r.along -= BLOCK
				_plan(r, 4)
				if maxi(absi(r.legs[0].x), absi(r.legs[0].y)) > VIEW:
					_stray(r)
			_follow(r, _pose(r.legs, r.before, r.along, 1.2))
	# The world turns and slides, the rider stays.
	var yaw := atan2(-pose[1].x, -pose[1].y)
	_world.basis = Basis(Vector3.UP, -yaw)
	_world.position = -(_world.basis * Vector3(pose[0].x, 0, pose[0].y))
	_me.cycle.basis = Basis(Vector3.BACK, -_me.lean * 0.4)
	var steady := clock.confidence > 0.35
	var ring := fposmod(clock.position, 1.0) if steady else 1.0 - Audio.beat
	var beats := int(clock.position) if steady else Audio.beat_count
	if beats != _beats:
		_beats = beats
		_kick[posmod(beats, 2)] = 1.0
	_kick *= exp(-dt * 4.5)
	_dance = _dance.lerp(_kick, 1.0 - exp(-dt * 26.0))
	var sun := _world.basis * Vector3(0, 0, -1)
	for m in mats:
		m.set_shader_parameter("sun", Vector2(sun.x, sun.z).normalized())
		m.set_shader_parameter("ring", ring)
		m.set_shader_parameter("dance", _dance)
	_draw_walls()
	for m in _traced:
		m.set_shader_parameter("rider", pose[0])
		m.set_shader_parameter("rays", rays)
	if rays:
		_feed_rays()
	if OS.has_environment("QD_BIKE"):  # a close look, for tests
		var a := float(OS.get_environment("QD_BIKE"))
		_others[0].cycle.transform = _world.transform.affine_inverse() * Transform3D(Basis(Vector3.UP, a), Vector3(0.1, FLOOR + 0.45, -2.6))


## The crossing just passed becomes the new middle, so numbers stay small forever.
func _next_street() -> void:
	_me.along -= BLOCK
	_me.before = _me.legs[0].z
	_me.legs.remove_at(0)
	var step := Vector2i(_me.legs[0].x, _me.legs[0].y)
	_origin += step
	for r: Rider in [_me] + _others:
		for i in r.legs.size():
			r.legs[i] -= Vector3i(step.x, step.y, 0)
		for i in r.trail.size():
			r.trail[i] -= Vector2(step) * BLOCK
	_plan(_me, 6)
	_place_city()


func _place_city() -> void:
	var n := 0
	var lot := BLOCK - STREET * 2.0
	var plan := Image.create_empty((VIEW * 2 + 1) * 2, (VIEW * 2 + 1) * 2, false, Image.FORMAT_RGBAF)
	for x in range(-VIEW, VIEW + 1):
		for z in range(-VIEW, VIEW + 1):
			for q in 4:
				var id := hash(Vector3i(_origin.x + x, _origin.y + z, q))
				var a := (id & 1023) / 1023.0
				var b := ((id >> 10) & 1023) / 1023.0
				var c := ((id >> 20) & 1023) / 1023.0
				# Many low plinths, some houses, few towers: the horizon stays open.
				var high := 0.35 + b * 0.8 if a < 0.45 else (2.0 + b * 7.0 if a < 0.88 else 14.0 + b * 26.0)
				var wide := lerpf(0.22, 0.44, c) * lot
				var at := Vector3((x + 0.5) * BLOCK + (float(q & 1) - 0.5) * lot * 0.5, 0, (z + 0.5) * BLOCK + (float(q >> 1) - 0.5) * lot * 0.5)
				plan.set_pixel((x + VIEW) * 2 + (q & 1), (z + VIEW) * 2 + (q >> 1), Color(high, wide, c, 0.04 + 0.8 * b))
				for flip: float in [1.0, -1.0]:
					var t := Transform3D(Basis.from_scale(Vector3(wide, high * flip, wide)), at + Vector3(0, FLOOR + high * 0.5 * flip, 0))
					_city.set_instance_transform(n, t)
					_city.set_instance_custom_data(n, Color(high, c, 0.04 + 0.8 * b, 0.0 if flip > 0.0 else 1.0))
					n += 1
	_city.visible_instance_count = n
	if _lots:
		_lots.update(plan)
	else:
		_lots = ImageTexture.create_from_image(plan)


## Hands the scene to the rays: walls (corners simplified), cycles, and where the city lies.
func _feed_rays() -> void:
	var walls := PackedVector4Array()
	var info := PackedVector4Array()
	var bounds := PackedVector4Array()
	var spans := PackedVector4Array()
	var cycles := PackedVector4Array()
	var paints := PackedVector3Array()
	var all: Array[Rider] = [_me]
	all.append_array(_others)
	for k in all.size():
		var r := all[k]
		var first := walls.size()
		var box := Rect2(r.trail[-1], Vector2.ZERO)
		var behind := 0.0
		var from := r.trail[-1]
		var start := 0.0
		for i in range(r.trail.size() - 2, -1, -1):
			var here := r.trail[i]
			behind += r.trail[i + 1].distance_to(here)
			var last := i == 0 or behind > REACH
			var bend := 0.0 if last else absf((here - from).angle_to(r.trail[i - 1] - here))
			if last or bend > 0.19 or behind - start > 30.0:
				if walls.size() < 160 and here.distance_to(from) > 0.01:
					walls.append(Vector4(from.x, from.y, here.x, here.y))
					info.append(Vector4(start, behind, 0, 0))
					box = box.expand(here)
				from = here
				start = behind
			if last:
				break
		bounds.append(Vector4(box.position.x - 0.01, box.position.y - 0.01, box.end.x + 0.01, box.end.y + 0.01))
		spans.append(Vector4(first, walls.size() - first, 0.95 if k > 0 else 0.8, 0))
		var spot := r.trail[-1] + r.facing * 1.25
		cycles.append(Vector4(spot.x, spot.y, r.facing.x, r.facing.y))
		paints.append(Vector3(COLOURS[k].r, COLOURS[k].g, COLOURS[k].b))
	walls.resize(160)
	info.resize(160)
	var inward := (_world.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, FLOOR, 0))).affine_inverse()
	for m in _traced:
		for p: Array in [["walls", walls], ["wall_info", info], ["bounds", bounds], ["spans", spans], ["cycles", cycles], ["paints", paints],
				["inward", inward], ["lots", _lots], ["bounces", bounces]]:
			m.set_shader_parameter(p[0], p[1])


func _draw_walls() -> void:
	var n := 0
	var all: Array[Rider] = [_me]
	all.append_array(_others)
	for k in all.size():
		var r := all[k]
		var behind := 0.0
		var tall := 0.95 if k > 0 else 0.8
		for i in range(r.trail.size() - 1, 0, -1):
			var a := r.trail[i]
			var b := r.trail[i - 1]
			var long := a.distance_to(b)
			if long < 0.01:
				continue
			if behind > REACH:
				r.trail = r.trail.slice(i)
				break
			for flip: float in [1.0, -1.0]:
				if n >= _walls.instance_count:
					break
				_walls.set_instance_transform(n, Transform3D(Vector3(b.x - a.x, 0, b.y - a.y), Vector3(0, tall * flip, 0),
					Vector3(a.y - b.y, 0, b.x - a.x) / long, Vector3(a.x, FLOOR, a.y)))
				_walls.set_instance_custom_data(n, Color(behind, behind + long, 0, 0))
				_walls.set_instance_color(n, COLOURS[k])
				n += 1
			behind += long
	_walls.visible_instance_count = n
