extends Visual
## A ride through a city of light. The streets form a grid, and the rider turns at about every third
## crossing. All cycles ride evenly; it is the city, the sun and the stars that dance. The world is
## moved and turned around the listener, so the sun, fixed in that world, comes into view and leaves
## it again. Being turned is what makes people sick: hence wide bends without a jerk, see _heading().
## Before a drop the city ducks and the sun goes down, and the ride turns towards it in time: the
## drop sends a ring of light through the streets, where the houses rise, and lifts the sun.
## With a gentle ride nobody is turned who has not asked for it: it goes straight on towards the sun.
## Whoever goes along with the beat lays warm light over the city, wave after wave.
## Whoever takes hold with both hands has the handlebars and rides as fast as all the others, who then
## race along. Nobody steers on the grid: turned or tilted bars only say where to, and at the next
## line of the grid the cycle turns by a right angle. See _ride() for how that stays bearable.
## Now and then the houses end, and the streets run on through hills made of triangles.

const BLOCK := 36.0
const STREET := 5.0  # half width
const BEND := 28.0  # metres of road in a turn, which leaves 3 m to the next house
const EASE := 0.35  # share of them in which the turning sets in, and again in which it ends
const RADIUS := BEND * (1.0 - EASE) / (PI * 0.5)  # in the middle, where it is tightest
const SHARP := 0.1  # size of the turns of those who go their own ways
const FLOOR := -1.6
const VIEW := 4  # blocks in each direction
const NET := 8  # corners of the hills along a block
const PEAKS := 120  # of the range on the horizon
const RIVALS := 3  # they ride the same route, a little ahead
const STRAYS := 3  # these go their own ways
const LEAD := 27.0  # metres to the first of the rivals, at most
const REACH := 90.0  # length of a wall of light
const SOON := 24.0  # seconds before a drop from which on the route leads towards the sun
const RACE := 7.0  # metres per second by which those are faster who go their own ways
const LANE := 3.0  # metres from the middle of a street to the last line on which one can ride and turn
const WISH := Vector2(0.17, 0.34)  # radians: the bars are straight again, the bars are turned
const CORNER := 0.18  # seconds in which the view turns by a right angle
const GRACE := 0.4  # seconds for which the cameras may lose a fist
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
	var size := 1.0  # of its turns
	var slip := Vector2.ZERO  # what was missing to its place when they became tighter
	var chosen := false  # where to at the next crossing, in the race
	var alone := 0.0  # metres since it has lost the listener; 0 while it rides on their route
	var lead := 0.0  # how much farther ahead than usual it is on that route


## A place on the road.
class Spot:
	var at: Vector2
	var way: Vector2
	var bend := 0.0  # how tightly it turns there: -1 left, 1 right

	func _init(where: Vector2, to: Vector2, tight := 0.0) -> void:
		at = where
		way = to
		bend = tight


## A turn the listener has asked for. The road there is lit until it is taken.
class Choice:
	var crossing := Vector2.ZERO
	var into := 0
	var out := 0
	var wanted := false
	var light := 0.0


static var _parts: Array[ArrayMesh] = []
static var _nets: Array[ArrayMesh] = []  # the hills, the range
static var _road := _lay_road()  # points of a bend: metres ahead and to the side

var _world: Node3D
var _me := Rider.new()
var _others: Array[Rider] = []
var _city: MultiMesh
var _walls: MultiMesh
var _speed := 14.0
var _origin := Vector2i.ZERO  # crossing that is (0, 0) at the moment
var _time := 0.0
var _choices: Array[Choice] = [Choice.new(), Choice.new()]  # the newest first; the other one fades
var _traced: Array[ShaderMaterial] = []  # materials that trace rays
var _lots: ImageTexture
var _land: ImageTexture  # how high the hills of each block are
var _hills: Array[MeshInstance3D] = []  # and their mirror image
var _range: Array[MeshInstance3D] = []
var _wild := false  # there are hills in reach
var _kick := Vector2.ZERO  # beats: even ones, odd ones
var _dance := Vector2.ZERO  # the same with a soft start
var _beats := 0
var _delta := 0.0
var _narrow := 0.0  # how far the edge of the view has closed
var _fallen := Audio.drop
var _since := 99.0  # seconds since the last drop
var _aimed := INF  # the drop the route has been laid for
var _crouch := 0.0  # how low the city ducks
var _surge := Vector3(1e3, 0.0, 0.0)  # the ring of the last drop: radius, how low the city was, light
var _high := 0.15  # of the sun
var _rising := 0.0
var _lift := 0.0
var _joy := 0.0  # follows the groove of the listener over seconds
var _bars := false  # the listener steers
var _bars_at := 0.0  # how far ahead of the head the hands were when they took hold
var _lost := 0.0  # seconds since both fists were seen
var _gas := 0.0
var _race := 0.0  # 0 to 1: how far they have caught up with the others' speed
var _spot := Spot.new(Vector2.ZERO, Vector2(0, -1))  # where they are then
var _way := 0  # along which street
var _corner := Vector2.ZERO  # the crossing it is about
var _wish := 0  # where to at the next line: -1 left, 1 right
var _straightened := true  # the bars were straight since the last wish
var _turns := false  # the corner has begun: the view turns already
var _looks := 0  # the way the view turns to
var _askew := 0.0  # radians it was away from that when it began
var _turned := 1.0  # how much of that is done
var _takes := CORNER
var _rear := 99.0  # metres since the last corner
var _near := 0.0  # 1 when a corner is about to come
var _view := Vector2(0, -1)
var _home := 1.0  # 0 to 1: how far they have come back to the route
var _off := Vector2.ZERO  # what was missing to it, in place and in direction
var _twist := 0.0
var _straight := false  # the route has been laid for a gentle ride


func _init() -> void:
	peaks = true


func build() -> void:
	room = true
	_origin = Vector2i(int(chance * 997.0), int(chance * 631.0))  # another part of the city
	_time = chance * 100.0
	_world = Node3D.new()
	add_child(_world)
	var sky := _add(_sphere(235.0), material("arena_sky"), -10)
	sky.reparent(self, false)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 470.0
	_add(plane, material("arena_floor"), -5).position.y = FLOOR
	_city = _crowd(BoxMesh.new(), (VIEW * 2 + 1) * (VIEW * 2 + 1) * 8, material("arena_city"), false)
	_walls = _crowd(_sheet(), 1400, material("arena_wall"), true)
	mats[3].set_shader_parameter("reach", REACH)
	var shell: ShaderMaterial = material("arena_cycle")
	var light: ShaderMaterial = material("arena_cycle")
	light.set_shader_parameter("burning", 1.0)
	var hills: ShaderMaterial = material("arena_hills")
	var far: ShaderMaterial = material("arena_range")
	if _nets.is_empty():
		_nets = [_net(Rect2i(Vector2i.ONE * -VIEW * NET, Vector2i.ONE * (VIEW * 2 + 1) * NET), true), _net(Rect2i(0, 0, PEAKS, 5), false)]
	for flip: float in [1.0, -1.0]:
		_hills.append(_add(_nets[0], hills, 0))
		_range.append(_add(_nets[1], far, 0))
		_range[-1].reparent(self, false)
		for mi: MeshInstance3D in [_hills[-1], _range[-1]]:
			mi.position.y = FLOOR
			mi.scale.y = flip
	_traced = [mats[1], mats[2], shell, hills]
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
	return mm


static func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return s


## A net of triangles whose corners a shader moves. `streets`: leave out what stays flat. UV is a
## place inside the triangle.
static func _net(area: Rect2i, streets: bool) -> ArrayMesh:
	var at := PackedVector3Array()
	var inside := PackedVector2Array()
	for x in range(area.position.x, area.end.x):
		for z in range(area.position.y, area.end.y):
			var c: Array[Vector2] = [Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)]
			for t: Array in [[0, 1, 2], [0, 2, 3]] if posmod(x + z, 2) == 0 else [[0, 1, 3], [1, 2, 3]]:
				var flat := true
				for i: int in t:
					var m := c[i].posmod(NET)
					flat = flat and (minf(m.x, NET - m.x) < 1.5 or minf(m.y, NET - m.y) < 1.5)
				if flat and streets:
					continue
				for i: int in t:
					at.append(Vector3(c[i].x, 0, c[i].y))
					inside.append((c[t[0]] + c[t[1]] + c[t[2]]) / 3.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = at
	arr[Mesh.ARRAY_TEX_UV] = inside
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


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
		if r == _me and not gentle:
			var since := 0  # crossings since the last turn
			while since < r.legs.size() - 1 and r.legs[-1 - since].z == r.legs[-2 - since].z:
				since += 1
			if since >= 3 or since >= 1 and randf() < 0.3:
				turn = 1 if randf() < 0.5 else -1
				if randf() < 0.7:  # rather towards the sun than away from it
					turn = {1: -1, 3: 1}.get(leg.z, turn)
		elif r != _me:
			turn = [-1, 1, 0, 0][randi() % 4]
		var step := Vector2i(WAYS[leg.z])
		r.legs.append(Vector3i(leg.x + step.x, leg.y + step.y, posmod(leg.z + turn, 4)))


## The first street that nobody on the route has reached yet, not even the bend into it.
func _free() -> int:
	var first := 1
	var ahead := _length(_me.legs, _me.before, 0) - _me.along
	while ahead < LEAD + _road[-1].x:
		ahead += _length(_me.legs, _me.before, first)
		first += 1
	return first


## The first one that may still be laid anew: the way the listener has chosen stays.
func _open() -> int:
	var first := _free()
	if _choices[0].wanted:
		for i in range(first, _me.legs.size()):
			if Vector2(_me.legs[i].x, _me.legs[i].y) == _choices[0].crossing:
				first = i + 1
	return first


## Lays the route so that the last bend before a drop leads towards the sun, and then goes straight on
## for a while. Of some routes made as always it takes the one that turns last. If there is none,
## nothing changes.
func _aim(till: float) -> void:
	var first := _open()
	var until := maxi(ceili(till * _speed / BLOCK), first)  # where the drop falls, at the latest
	var old := _me.legs
	var best := old
	var latest := 0.0
	for n in 40:
		_me.legs = old.duplicate() if n == 0 else old.slice(0, first)
		if n > 0:
			_plan(_me, randi_range(first, until))
		while _me.legs.size() < until + 4:
			var leg := _me.legs[-1]
			_me.legs.append(leg + Vector3i(int(WAYS[leg.z].x), int(WAYS[leg.z].y), 0))
		var last := _last_bend(till)
		if last > latest:
			latest = last + (3.0 if n == 0 else 0.0)
			best = _me.legs
	_me.legs = best


## Seconds to the last bend of the route before a drop, 0 if it does not lead towards the sun then.
func _last_bend(till: float) -> float:
	var at := -_me.along / _speed
	var slower := (BEND / _pace(1.0) - BEND / _speed) * 0.7  # what a bend costs
	var last := 0.01
	var way := _me.before
	var after := 0
	for i in _me.legs.size() - 1:
		if _me.legs[i].z != way:
			if i > 0 and at + slower + BEND * 0.5 / _speed > till - 2.5:
				return 0.0
			last = maxf(at, last)
			at += slower
		way = _me.legs[i].z
		at += _length(_me.legs, _me.before, i) / _speed
		after += int(at > till)
		if after > 3:
			break
	return last if way == 0 else 0.0


## Chooses the next turn that nobody on the route has reached yet, and lights the way there.
func steer(side: int) -> bool:
	if _bars:
		return false
	var first := _free()
	var leg := _me.legs[first - 1]
	var way := posmod(leg.z + side, 4)
	var step := Vector2i(WAYS[leg.z])
	var crossing := Vector2i(leg.x, leg.y) + step
	if _me.legs[first].z != way:
		_me.legs.resize(first)
		_me.legs.append(Vector3i(crossing.x, crossing.y, way))
		_plan(_me, 6)
	_light_way(Vector2(crossing), leg.z, way)
	return true


## The road round this corner lights up; the one chosen before goes dark.
func _light_way(crossing: Vector2, into: int, out: int) -> void:
	if _choices[0].wanted and _choices[0].crossing == crossing and _choices[0].out == out:
		return
	_choices.reverse()
	_choices[1].wanted = false
	_choices[0].crossing = crossing
	_choices[0].into = into
	_choices[0].out = out
	_choices[0].wanted = true
	_choices[0].light = 0.0


func _stray(r: Rider) -> void:
	var a := randi() % 4
	r.legs = [Vector3i(randi_range(-3, 3), randi_range(-3, 3), a)]
	r.before = a
	r.along = 0.0
	r.trail = PackedVector2Array()
	_plan(r, 4)


## How far a turn has come after `q` of its road, both 0 to 1. The turning rises and falls gently.
static func _heading(q: float) -> float:
	if q > 0.5:
		return 1.0 - _heading(1.0 - q)
	var x := minf(q / EASE, 1.0)
	return (EASE * x * x * x * (1.0 - 0.5 * x) + maxf(q - EASE, 0.0)) / (1.0 - EASE)


static func _lay_road() -> PackedVector2Array:
	const PARTS := 112
	var road := PackedVector2Array([Vector2.ZERO])
	for i in PARTS:
		road.append(road[-1] + Vector2.from_angle(_heading((i + 0.5) / PARTS) * PI * 0.5) * BEND / PARTS)
	return road


## Metres of road from the k-th crossing to the next, bends being shorter than corners.
func _length(legs: Array[Vector3i], before: int, k: int, size := 1.0) -> float:
	var last := before if k == 0 else legs[k - 1].z
	var bends := int(last != legs[k].z) + (int(legs[k + 1].z != legs[k].z) if k + 1 < legs.size() else 0)
	return BLOCK - bends * (_road[-1].x - BEND * 0.5) * size


## The place `along` metres into the chain of streets.
func _pose(legs: Array[Vector3i], before: int, along: float, size := 1.0) -> Spot:
	var k := 0
	while k < legs.size() - 2 and along >= _length(legs, before, k, size):
		along -= _length(legs, before, k, size)
		k += 1
	var leg := legs[k]
	var from := Vector2(leg.x, leg.y) * BLOCK
	var last := before if k == 0 else legs[k - 1].z
	var next := legs[k + 1].z
	var rest := _length(legs, before, k, size) - along
	var long := BEND * size
	if last != leg.z and along < long * 0.5:
		return _bend(from, last, leg.z, 0.5 + along / long, size)
	if next != leg.z and rest < long * 0.5:
		return _bend(from + WAYS[leg.z] * BLOCK, leg.z, next, 0.5 - rest / long, size)
	return Spot.new(from + WAYS[leg.z] * (BLOCK - rest - (_road[-1].x * size - long * 0.5 if next != leg.z else 0.0)), WAYS[leg.z])


static func _bend(crossing: Vector2, into: int, out: int, q: float, size: float) -> Spot:
	var at := clampf(q, 0.0, 1.0) * (_road.size() - 1)
	var i := mini(int(at), _road.size() - 2)
	var p := _road[i].lerp(_road[i + 1], at - i)
	var turn := _heading(q) * PI * 0.5
	return Spot.new(crossing + (WAYS[into] * (p.x - _road[-1].x) + WAYS[out] * p.y) * size, WAYS[into] * cos(turn) + WAYS[out] * sin(turn),
		smoothstep(0.0, EASE, minf(q, 1.0 - q)) * (1.0 if posmod(out - into, 4) == 1 else -1.0))


## In a bend all of them slow down as far as it takes to never turn faster than this.
func _pace(bend: float, speed := _speed) -> float:
	var turning := speed / RADIUS * bend / deg_to_rad(30.0 if gentle else 60.0)
	return speed * pow(1.0 + turning * turning * turning * turning, -0.25)


func _follow(r: Rider, pose: Spot) -> void:
	var right := Vector2(-pose.way.y, pose.way.x)
	# Whoever rides on the inner side comes to the middle in a bend, or a house would be in the way.
	var place := pose.at + right * r.side * (1.0 - 0.4 * maxf(pose.bend * signf(r.side), 0.0))
	var at := place - pose.way * (minf(_rear, 1.25) if r == _me and _bars else 1.25)  # the wall starts at the rear wheel
	var bend := clampf(r.facing.angle_to(pose.way) / maxf(_delta, 0.004), -2.0, 2.0)
	if r == _me and _bars:
		bend = _wish * 1.2  # it leans to where it will turn
	r.lean = lerpf(r.lean, bend * 0.4, 1.0 - exp(-_delta * (lerpf(5.0, 2.0, _joy) if r == _me else 5.0)))
	r.facing = pose.way
	if r.trail.size() < 2:
		r.trail = PackedVector2Array([at, at])
		r.fixed = r.facing
	r.trail[-1] = at
	if r.facing.angle_to(r.fixed) != 0.0 and absf(r.facing.angle_to(r.fixed)) > 0.10 or r.trail[-2].distance_to(at) > BLOCK:
		r.fixed = r.facing
		r.trail.append(at)
	for node: Node3D in [r.cycle, r.mirror]:
		if node and r != _me:
			node.transform = Transform3D(Basis(Vector3.UP, atan2(-r.facing.x, -r.facing.y)) * Basis(Vector3.BACK, -r.lean), Vector3(place.x, FLOOR, place.y))
			if node == r.mirror:
				node.transform.basis = Basis.from_scale(Vector3(1, -1, 1)) * node.transform.basis


## The city holds its breath before a drop. When it falls, a ring runs out from the rider. Houses
## rise where it passes, and the sun swings up; all of that works as well without any notice.
func _breathe(dt: float) -> void:
	var force := 0.5 if gentle else 1.0
	_since += dt
	_surge.x += 45.0 * dt
	_surge.z = smoothstep(0.0, 0.3, _since) * exp(-_since / 3.0) * force
	if Audio.drop > _fallen + 0.05:
		_lift = Audio.drop * force
		if _surge.x > 130.0:  # or the first ring is still on its way
			_since = 0.0
			_surge = Vector3(0.0, _crouch, 0.0)
			_crouch = 0.0
	_fallen = Audio.drop
	_crouch = lerpf(_crouch, 0.75 * Audio.tension * force if _since > 1.0 else 0.0, 1.0 - exp(-dt / 0.35))
	_lift *= exp(-dt / 8.0)
	_rising += ((0.15 - 0.36 * _crouch + 0.20 * _lift - _high) * 5.0 - _rising * 4.0) * dt
	_high += _rising * dt
	for m in mats:
		m.set_shader_parameter("high", _high)
		m.set_shader_parameter("crouch", _crouch)
		m.set_shader_parameter("surge", _surge)
	var till := Audio.score.coming(Score.DROP, Audio.clock.time + Audio.offset)
	if not gentle and not _bars and till < SOON and absf(till + Audio.clock.time - _aimed) > 0.5:
		_aimed = till + Audio.clock.time
		_aim(till)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_delta = dt
	_breathe(dt)
	_joy = lerpf(_joy, Body.groove * (0.5 if gentle else 1.0), 1.0 - exp(-dt / 3.0))
	if gentle != _straight and not _bars:
		_straight = gentle
		_me.legs.resize(_open())
		_plan(_me, 6)
	var clock := Audio.clock
	# An even pace. Louder music only makes it a little faster over several seconds.
	var wish := 9.0 + 3.0 * Audio.energy if gentle else 12.0 + 7.0 * Audio.energy
	_speed = Audio.sane(lerpf(_speed, wish, 1.0 - exp(-dt * 0.25)), 14.0, "speed")
	_take_bars(dt)
	_race = move_toward(_race, float(_bars), dt / 1.2)
	var fast := _speed + RACE * _race * (0.4 if gentle else 1.0)
	var pace := _pace(absf(_pose(_me.legs, _me.before, _me.along).bend), fast)
	var pose: Spot
	if _bars:
		pose = _ride(dt, fast)
	else:
		_me.along += pace * dt
		if _me.along >= _length(_me.legs, _me.before, 0):
			_next_street()
		pose = _pose(_me.legs, _me.before, _me.along)
		if _home < 1.0:
			_home = minf(_home + dt / 1.8, 1.0)
			var left := 1.0 - smoothstep(0.0, 1.0, _home)
			pose = Spot.new(pose.at + _off * left, pose.way.rotated(_twist * left), pose.bend)
	if not _bars:
		_view = pose.way
		_spot = pose
	_follow(_me, pose)
	for i in _others.size():
		var r := _others[i]
		if i < RIVALS and r.alone > 0.0:
			r.alone += dt * _speed
			# Without a trail when the bars are taken in the very first moment, or it was just sent ahead.
			var far := 0.0 if r.trail.is_empty() or _me.trail.is_empty() else r.trail[-1].distance_to(_me.trail[-1])
			# As fast as the listener. Only who has lost them and is out of sight hurries.
			r.along += dt * lerpf(_speed * 1.1, fast, _race) * (1.0 + 0.05 * sin(_time * 0.4 + i * 2.1) + 0.6 * _race * smoothstep(45.0, 80.0, far))
			if _bars and not r.chosen and _length(r.legs, r.before, 0, r.size) - r.along < 8.0:
				_chase(r, i)
			while r.along >= _length(r.legs, r.before, 0, r.size):
				r.along -= _length(r.legs, r.before, 0, r.size)
				r.before = r.legs[0].z
				r.legs.remove_at(0)
				r.chosen = false
				_plan(r, 6)
			r.slip *= exp(-dt / 0.25)
			var there := _pose(r.legs, r.before, r.along, r.size)
			there.at += r.slip
			_follow(r, there)
			if not _bars and _home >= 1.0 and r.trail[-1].distance_to(pose.at) > 75.0:
				r.alone = 0.0  # out of sight: it waits far ahead on the route
				r.size = 1.0
				r.lead = 70.0
				r.trail = PackedVector2Array()
		elif i < RIVALS:
			r.lead = maxf(r.lead - dt * 5.0, 0.0)
			var lead := 7.5 + 8.0 * i + 3.0 * sin(_time * 0.31 + i * 2.1) + r.lead
			_follow(r, _pose(_me.legs, _me.before, _me.along + lead))
		else:
			r.along += dt * lerpf(_speed + RACE, fast, _race)
			if r.along >= _length(r.legs, r.before, 0, SHARP):
				r.along -= _length(r.legs, r.before, 0, SHARP)
				r.before = r.legs[0].z
				r.legs.remove_at(0)
				_plan(r, 4)
				if maxi(absi(r.legs[0].x), absi(r.legs[0].y)) > VIEW:
					_stray(r)
			_follow(r, _pose(r.legs, r.before, r.along, SHARP))
	# The world turns and slides, the rider stays.
	var yaw := atan2(-_view.x, -_view.y)
	_world.basis = Basis(Vector3.UP, -yaw)
	_world.position = -(_world.basis * Vector3(pose.at.x, 0, pose.at.y))
	_me.cycle.basis = Basis(Vector3.BACK, -_me.lean * lerpf(0.4, 0.75, _joy))
	var steady := clock.confidence > 0.35
	var ring := fposmod(clock.position, 1.0) if steady else 1.0 - Audio.beat
	var beats := int(clock.position) if steady else Audio.beat_count
	if beats != _beats:
		_beats = beats
		_kick[posmod(beats, 2)] = 1.0
	_kick *= exp(-dt * 4.5)
	_dance = _dance.lerp(_kick, 1.0 - exp(-dt * 26.0))
	var sun := _world.basis * Vector3(0, 0, -1)
	for i in 2:
		_range[i].basis = _world.basis * Basis.from_scale(Vector3(1, 1 - 2 * i, 1))
		_hills[i].visible = _wild and (i == 0 or not rays)
	_range[1].visible = not rays
	# The edge of the view closes a little before the turning begins.
	var tight := maxf(absf(pose.bend), absf(_pose(_me.legs, _me.before, _me.along + pace * 0.6).bend)) if gentle else 0.0
	if _bars:
		tight = _near * (1.0 if gentle else 0.85)
	_narrow = lerpf(_narrow, tight, 1.0 - exp(-dt / (0.07 if tight > _narrow and _bars else 0.3)))
	for m in mats:
		m.set_shader_parameter("sun", Vector2(sun.x, sun.z).normalized())
		m.set_shader_parameter("ring", ring)
		m.set_shader_parameter("dance", _dance)
		m.set_shader_parameter("narrow", _narrow)
		m.set_shader_parameter("joy", _joy)
		m.set_shader_parameter("rider", pose.at)
		m.set_shader_parameter("dusk", 0.5 - 0.5 * cos(_time * 0.035))
	_draw_walls()
	var goals := PackedVector3Array()
	var turns := PackedVector4Array()
	for c in _choices:
		c.light = lerpf(c.light, float(c.wanted), 1.0 - exp(-dt / (0.25 if c.wanted else 0.8)))
		goals.append(Vector3(c.crossing.x * BLOCK, c.crossing.y * BLOCK, c.light))
		turns.append(Vector4(WAYS[c.into].x, WAYS[c.into].y, WAYS[c.out].x, WAYS[c.out].y))
	var inward := (_world.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, FLOOR, 0))).affine_inverse()
	for m in _traced:
		m.set_shader_parameter("rays", rays)
		m.set_shader_parameter("hilly", _wild)
		m.set_shader_parameter("inward", inward)
		m.set_shader_parameter("goals", goals)
		m.set_shader_parameter("turns", turns)
	if rays:
		_feed_rays()
	if OS.has_environment("KR_BIKE"):  # a close look, for tests
		var a := float(OS.get_environment("KR_BIKE"))
		_others[0].cycle.transform = _world.transform.affine_inverse() * Transform3D(Basis(Vector3.UP, a), Vector3(0.1, FLOOR + 0.45, -2.6))


# --- With the handlebars in one's hands

func holding(_hand: int) -> bool:
	return _bars


func _take_bars(dt: float) -> void:
	var both: bool = GpuSim.hands.size() > 1 and GpuSim.hands[0].on > 0.0 and GpuSim.hands[1].on > 0.0 and host.grips[0] and host.grips[1] and host.leading(self)
	_lost = 0.0 if both else _lost + dt
	if both and not _bars:
		if maxf(Body.read("left.raised"), Body.read("right.raised")) < 0.2:
			return  # hands in the lap open the menu
		_bars = true
		_spot = Spot.new(_spot.at, _view)
		_way = WAYS.find(_axis(_view))
		_looks = _way
		_askew = WAYS[_way].angle_to(_view)
		_turned = 0.0
		_takes = maxf(absf(_askew) / deg_to_rad(20.0 if gentle else 40.0), 0.1)
		_wish = 0
		_straightened = false
		_turns = false
		_rear = 99.0
		_near = 0.0
		_bars_at = _reach_ahead()
		_gas = 0.0
		for i in RIVALS:
			if _others[i].alone == 0.0:
				_part(_others[i], _me.along + 7.5 + 8.0 * i + 3.0 * sin(_time * 0.31 + i * 2.1) + _others[i].lead)
		for c in _choices:
			c.wanted = false
	elif _bars and _lost > GRACE and _turned >= 1.0 and not _turns:
		_bars = false
		_find_route()
		for c in _choices:
			c.wanted = false
		host.plopped.emit(0)
		host.plopped.emit(1)


static func _axis(way: Vector2) -> Vector2:
	return Vector2(signf(way.x), 0) if absf(way.x) > absf(way.y) else Vector2(0, signf(way.y))


## A rival leaves the common route. From now on it turns as sharply as everybody in the race.
func _part(r: Rider, along: float) -> void:
	r.alone = 0.01
	r.legs = _me.legs.duplicate()
	r.before = _me.before
	while along >= _length(r.legs, r.before, 0) and r.legs.size() > 3:
		along -= _length(r.legs, r.before, 0)
		r.before = r.legs[0].z
		r.legs.remove_at(0)
	var here := _pose(r.legs, r.before, along)
	r.size = SHARP
	# The same place on the street, counted anew.
	var gone := clampf((here.at / BLOCK - Vector2(r.legs[0].x, r.legs[0].y)).dot(WAYS[r.legs[0].z]) * BLOCK, 0.0, BLOCK)
	r.along = clampf(_length(r.legs, r.before, 0, SHARP) - (BLOCK - gone), 0.0, _length(r.legs, r.before, 0, SHARP) - 0.01)
	r.slip = here.at - _pose(r.legs, r.before, r.along, SHARP).at


## In the race the others do not simply vanish: shortly before every crossing they take the way that
## leads to where the listener will be, each to another place.
func _chase(r: Rider, i: int) -> void:
	r.chosen = true
	r.legs.resize(1)
	var way := WAYS[_way]
	var goal := _spot.at / BLOCK + way * (0.8 + 0.5 * i)
	if _wish != 0:
		goal = _corner / BLOCK + WAYS[posmod(_way + _wish, 4)] * (0.8 + 0.5 * i)
	var leg := r.legs[0]
	var from := Vector2(leg.x, leg.y) + WAYS[leg.z]
	var best := 0
	var least := INF
	for turn: int in [0, 1, -1]:
		var far := (from + WAYS[posmod(leg.z + turn, 4)]).distance_to(goal)
		if far < least - 0.01:
			least = far
			best = turn
	r.legs.append(Vector3i(int(from.x), int(from.y), posmod(leg.z + best, 4)))
	_plan(r, 6)


func _reach_ahead() -> float:
	return -0.5 * ((GpuSim.hands[0].from as Vector3).z + (GpuSim.hands[1].from as Vector3).z)


## The bars are the line from the left hand to the right one. Turned once, they ask for one corner:
## the road there lights up, and at the next line across it the cycle turns by a right angle.
##
## A view that turns by itself is what makes people sick, the longer the worse. So it is over before
## the eyes can feel carried along: a fifth of a second, begun a little before the corner, so that the
## road never slides by sideways. Shortly before that the edge of the view closes, where the eyes are
## most sensitive to motion, and the cycle stands still beneath the listener all the time. With a
## gentle ride there is no turning at all, only another view from one picture to the next.
func _ride(dt: float, fast: float) -> Spot:
	if _lost == 0.0:
		var bar := (GpuSim.hands[1].from as Vector3) - (GpuSim.hands[0].from as Vector3)
		var by := atan2(bar.z, maxf(bar.x, 0.05)) + atan2(-bar.y, maxf(bar.x, 0.05)) if bar.length() > 0.08 else 0.0
		if absf(by) < WISH.x:
			_straightened = true
		elif absf(by) > WISH.y and _straightened and not _turns:
			_straightened = false
			_wish = int(signf(by))
			host.plopped.emit(0 if _wish < 0 else 1)
		_gas = lerpf(_gas, clampf((_reach_ahead() - _bars_at) * 5.0, -0.8, 1.0), 1.0 - exp(-dt / 0.3))
	var speed := fast * (1.0 + (0.35 if _gas > 0.0 else 0.6) * _gas)
	var way := WAYS[_way]
	var at := _spot.at
	# The next line to turn on: the middle of a crossing, or for late wishes one behind it.
	var gone := at.dot(way)
	var line := roundf(gone / BLOCK) * BLOCK
	if gone > line + LANE:
		line += BLOCK
	var crossing := (at / BLOCK).round()
	crossing = Vector2(roundf(line / BLOCK) * way.x, crossing.y) if way.x != 0.0 else Vector2(crossing.x, roundf(line / BLOCK) * way.y)
	if gone > line:
		line += LANE
	var left := line - gone
	_corner = crossing * BLOCK
	if _wish != 0 and not _turns:
		_light_way(crossing, _way, posmod(_way + _wish, 4))
		if left < speed * CORNER * 0.5:
			_turns = true
			_looks = posmod(_way + _wish, 4)
			_askew = WAYS[_looks].angle_to(_view)
			_turned = 0.0
			_takes = 0.001 if gentle else CORNER
	_near = float(_wish != 0 and left < speed * 0.4 or _turned < 1.0 and absf(_askew) > 0.8)
	var ahead := speed * dt
	_rear += ahead
	if _turns and ahead >= left:
		at += way * left
		ahead -= left
		_way = _looks
		way = WAYS[_way]
		_rear = ahead
		_turns = false
		_wish = 0
		_choices[0].wanted = false
		host.plopped.emit(0)
		host.plopped.emit(1)
	at += way * ahead
	# Whoever took hold in the middle of a bend is not in a lane yet.
	var across := Vector2(-way.y, way.x)
	var beside := (at - (at / BLOCK).round() * BLOCK).dot(across)
	at -= across * signf(beside) * minf(maxf(absf(beside) - LANE, 0.0), dt * 3.0)
	_turned = minf(_turned + dt / _takes, 1.0)
	_view = WAYS[_looks].rotated(_askew * (1.0 - smoothstep(0.0, 1.0, _turned)))
	_spot = Spot.new(at, way)
	var step := Vector2i((at / BLOCK).round())
	if absf(at.x) < BLOCK * 0.6:  # not to and fro
		step.x = 0
	if absf(at.y) < BLOCK * 0.6:
		step.y = 0
	if step != Vector2i.ZERO:
		_spot.at -= Vector2(step) * BLOCK
		_shift(step)
	return _spot


## Back to the route: a new one that begins in this street.
func _find_route() -> void:
	var at := _spot.at
	var beside := at - (at / BLOCK).round() * BLOCK
	var along_x := absf(_spot.way.x) > absf(_spot.way.y)
	if absf(beside.x) > LANE + 0.5:
		along_x = true  # in the middle of a street that runs this way
	elif absf(beside.y) > LANE + 0.5:
		along_x = false
	var way := (1 if _spot.way.x > 0.0 else 3) if along_x else (2 if _spot.way.y > 0.0 else 0)
	var gone := at.dot(WAYS[way]) / BLOCK
	var from := Vector2i((at / BLOCK).round())
	var start := WAYS[way] * floorf(gone)
	if along_x:
		from.x = roundi(start.x)
	else:
		from.y = roundi(start.y)
	_me.legs = [Vector3i(from.x, from.y, way), Vector3i(from.x + int(WAYS[way].x), from.y + int(WAYS[way].y), way)]
	_plan(_me, 6)
	_me.before = way
	_me.along = (gone - floorf(gone)) * BLOCK
	var now := _pose(_me.legs, _me.before, _me.along)
	_off = at - now.at
	_twist = now.way.angle_to(_view)
	_home = 0.0
	_aimed = INF


## The crossing just passed becomes the new middle, so numbers stay small forever.
func _next_street() -> void:
	_me.along -= _length(_me.legs, _me.before, 0)
	_me.before = _me.legs[0].z
	_me.legs.remove_at(0)
	_shift(Vector2i(_me.legs[0].x, _me.legs[0].y))
	_plan(_me, 6)
	_aimed = INF  # it may have come out sooner or later than reckoned


func _shift(step: Vector2i) -> void:
	_origin += step
	for c in _choices:
		c.crossing -= Vector2(step)
		c.wanted = c.wanted and (_bars or c.crossing != Vector2.ZERO)  # there we are
	for r: Rider in [_me] + _others:
		for i in r.legs.size():
			r.legs[i] -= Vector3i(step.x, step.y, 0)
		for i in r.trail.size():
			r.trail[i] -= Vector2(step) * BLOCK
	_place_city()


## Where the houses end, in stretches of half a minute or so: 0 in the city, 1 far out.
func _country(x: int, z: int) -> float:
	var p := Vector2(_origin.x + x, _origin.y + z) / 9.0
	var c := Vector2i(p.floor())
	var f := p - p.floor()
	f = f * f * (Vector2.ONE * 3.0 - f * 2.0)
	var at := func(dx: int, dz: int) -> float: return (hash(Vector3i(c.x + dx, c.y + dz, 77)) & 1023) / 1023.0
	return lerpf(lerpf(at.call(0, 0), at.call(1, 0), f.x), lerpf(at.call(0, 1), at.call(1, 1), f.x), f.y)


func _place_city() -> void:
	var n := 0
	var land := Image.create_empty(VIEW * 2 + 1, VIEW * 2 + 1, false, Image.FORMAT_RF)
	_wild = false
	var lot := BLOCK - STREET * 2.0
	var plan := Image.create_empty((VIEW * 2 + 1) * 2, (VIEW * 2 + 1) * 2, false, Image.FORMAT_RGBAF)
	for x in range(-VIEW, VIEW + 1):
		for z in range(-VIEW, VIEW + 1):
			var out := _country(x, z)
			if out > 0.5:
				var some := (hash(Vector2i(_origin.x + x, _origin.y + z)) & 255) / 255.0
				land.set_pixel(x + VIEW, z + VIEW, Color(lerpf(8.0, 25.0, smoothstep(0.5, 0.8, out)) * (0.65 + 0.5 * some), 0, 0))
				_wild = true
				continue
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
		_land.update(land)
	else:
		_lots = ImageTexture.create_from_image(plan)
		_land = ImageTexture.create_from_image(land)
	for m in mats:
		m.set_shader_parameter("land", _land)
		m.set_shader_parameter("origin", Vector2(posmod(_origin.x, 32), posmod(_origin.y, 32)))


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
	for m in _traced:
		for p: Array in [["walls", walls], ["wall_info", info], ["bounds", bounds], ["spans", spans], ["cycles", cycles], ["paints", paints],
				["lots", _lots], ["bounces", [1, 2, 3][level]]]:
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
