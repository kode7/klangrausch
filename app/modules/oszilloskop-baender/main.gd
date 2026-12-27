extends Visual
## Ribbons that carry the wave form, in a room like a fullerene. Before a drop they are drawn
## together into one taut cord, and when that falls they swing out wide. Hands pluck them: they
## gather at the hand, follow it a little way, slip off and swing.

const KNOTS: Array[Vector2] = [Vector2(2, 3), Vector2(3, 4), Vector2(2, 5), Vector2(3, 2)]  # turns around the listener, waves up and down
const TAKES := 3  # for each hand: while one place still swings, it takes hold of the next
const SLIP := 0.55  # radians they can be drawn along
const RING := 1.5 * TAU  # how fast they swing
const DAMP := 0.9


## A place where a hand holds the ribbons, or has let go of them.
class Pluck:
	var at := Vector3.FORWARD  # its direction from the middle
	var drawn := Vector3.ZERO  # how far from there, as a share of the distance
	var speed := Vector3.ZERO
	var tight := 0.0  # drawn together
	var tight_speed := 0.0
	var free := 1.0  # 0 while it is held
	var stir := 0.0  # how much it has moved of late: what swings shines less, or it would flicker
	var held := false

	func swings() -> bool:
		return drawn.length() + speed.length() / RING + absf(tight) + absf(tight_speed) / RING > 0.06


var _plucks: Array[Pluck] = []
var _pulls: Array[bool] = [false, false]  # that hand had its trigger pulled
var _lets_go: Array[float] = [0.0, 0.0]  # seconds until it may take hold again
var _dance := 0.0  # moves along with the beat, unhurried
var _taut := 0.0
var _loose := 0.0  # how far the last drop has let them go
var _spread := 1.0  # their distance from each other: 0 a cord
var _speed := 0.0  # of that


func build() -> void:
	whole = true
	peaks = true
	mesh(once("strips", _strips.bind(900 if rich else 400, 80 if rich else 28)), "scope").get_surface_override_material(0) \
		.set_shader_parameter("N", 80.0 if rich else 28.0)
	mesh(once("fullerene", _fullerene), "comb")
	mats[0].set_shader_parameter("knot", KNOTS[int(chance * KNOTS.size())])
	mats[0].set_shader_parameter("start", chance)
	for i in TAKES * 2:
		_plucks.append(Pluck.new())


func step(delta: float) -> void:
	delta = minf(delta, 0.05)
	var much := 0.5 if gentle else 1.0
	var fell := Audio.drop * much
	var goal := Audio.tension * much * (1.0 - fell)
	# When the drop does not come after all, they part slowly.
	_taut = lerpf(_taut, goal, 1.0 - exp(-delta / (0.25 if goal > _taut or Audio.drop > 0.1 else 1.6)))
	_loose = lerpf(_loose, fell, 1.0 - exp(-delta / (0.15 if fell > _loose else 1.0)))
	_speed += ((lerpf(1.0 + _loose * (0.4 + 0.5 * Audio.wide), 0.0, minf(_taut * 1.1, 1.0)) - _spread) * 16.0 - _speed * 4.0) * delta
	_spread += _speed * delta
	mats[0].set_shader_parameter("spread", _spread)
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-delta / 2.5))
	mats[0].set_shader_parameter("dance", _dance)
	mats[0].set_shader_parameter("sway", (1.0 - 0.6 * _taut + 1.1 * _loose) * (1.0 + 0.5 * _dance))
	_pluck(delta)


func _pluck(delta: float) -> void:
	for i in GpuSim.hands.size():
		_reach(i, GpuSim.hands[i], _plucks.slice(i * TAKES, (i + 1) * TAKES), delta)
	var place := PackedVector4Array()
	var drawn := PackedVector4Array()
	var echo := PackedVector4Array()
	for p in _plucks:
		if not p.held:
			p.speed -= (p.drawn * RING * RING + p.speed * 2.0 * DAMP) * delta
			p.drawn += p.speed * delta
			p.tight_speed -= (p.tight * RING * RING + p.tight_speed * 2.0 * DAMP) * delta
			p.tight += p.tight_speed * delta
		var moves := minf(p.speed.length() / RING * 2.0 + absf(p.tight_speed) / RING, 1.0)
		p.stir = lerpf(p.stir, moves, 1.0 - exp(-delta / (0.2 if moves > p.stir else 1.5)))
		p.free = move_toward(p.free, float(not p.held), delta * 5.0)
		place.append(Vector4(p.at.x, p.at.y, p.at.z, p.tight))
		drawn.append(Vector4(p.drawn.x, p.drawn.y, p.drawn.z, p.free))
		echo.append(Vector4(p.speed.x / RING, p.speed.y / RING, p.speed.z / RING, p.stir))
	mats[0].set_shader_parameter("place", place)
	mats[0].set_shader_parameter("drawn", drawn)
	mats[0].set_shader_parameter("echo", echo)


## What one hand does with its places. A pulled trigger holds on, and so does a hand that moves.
func _reach(i: int, hand: Dictionary, mine: Array[Pluck], delta: float) -> void:
	var pulls: bool = hand.grab > 0.5
	_lets_go[i] = 0.7 if _pulls[i] and not pulls else _lets_go[i] - delta
	_pulls[i] = pulls
	var holds: bool = hand.on > 0.0 and host.leading(self) and (pulls or (_lets_go[i] < 0.0 and host.lamps[i].w > 0.1))
	var to := (global_basis.inverse() * ((hand.to as Vector3) - global_position)).normalized()
	var taken := false
	for p in mine:
		if p.held and holds and to.distance_to(p.at) < SLIP:
			var before := p.drawn
			p.drawn = p.drawn.lerp(to - p.at, 1.0 - exp(-delta / 0.07))
			p.speed = p.speed.lerp((p.drawn - before) / delta, 1.0 - exp(-delta / 0.05)).limit_length(3.0)
			p.tight = lerpf(p.tight, 1.0, 1.0 - exp(-delta / 0.18))
			p.tight_speed = 0.0
			taken = true
		p.held = taken and p.held and holds and to.distance_to(p.at) < SLIP
	if holds and not taken:
		for p in mine:
			if not p.swings():
				p.at = to
				p.held = true
				return


static func _strips(nu: int, layers: int) -> ArrayMesh:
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


## A room like a fullerene: the cage of carbon C180, twelve pentagons among eighty hexagons,
## as a football continued. Plates close the faces, atoms and bonds shine behind the seams.
## CUSTOM0 holds the middle of the plate and the part: 0 face, 1 bevel, 2 side, 3 bond, 4 atom.
static func _fullerene() -> ArrayMesh:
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
	return mesh
