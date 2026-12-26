extends Visual
## The paths of Lorenz and Aizawa, one changing into the other. Raised hands hold the ball
## between them: apart they draw it out, together they press it small, and it turns with them.
## It stays an arm's length beyond the hands, so that it keeps its depth. Let go, it stays
## where it is, and one can walk around it. Open sounds let it grow, before a drop it draws
## together, and when that falls it bursts into the other shape.

const FAR := 1.5  # metres from the listener to its middle
const REACH := 1.5  # its radius as the mesh is made
const LEAST := 0.2
const MOST := 3.3

var _radius := 1.0
var _place := Vector3(0, 0, -FAR)
var _room := 1.0  # the music widens and narrows it on top of the hands
var _burst := 0.0  # how far drops have pushed it from one shape to the other
var _turning := Vector3.ZERO  # with the hands, radians per second


## Half a second of arithmetic.
func ahead() -> Dictionary:
	return {"paths": _attractor_mesh()}


func build() -> void:
	peaks = true
	settles = 1.2
	lasting = ["_radius", "_place", "_room", "_burst"]
	pinned = mesh(once("paths", _attractor_mesh), "attractor")
	_put()
	mats[0].set_shader_parameter("thin", 0.55 if rich else 1.0)
	# As large as it has to be to fill the gap between the hands, seen from here.
	link(["hands.apart", "hands.ahead"], func(apart: float, ahead: float) -> float:
		return clampf(apart * 0.5 * FAR / maxf(ahead, 0.35), LEAST, MOST)) \
		.only("hands.raised").smooth(0.11).to("_radius")
	# Arms spread wide have their middle in the chest: then it keeps its direction.
	link(["hands.middle", "head.place"], func(middle: Vector3, head: Vector3) -> Vector3:
		return head + middle.normalized() * FAR) \
		.only("hands.raised").only(_aims).smooth(0.2).to("_place")
	link("hands.spin").only("hands.raised").unless_held().back().smooth(0.07).to("_turning")


## Do the hands show a direction at all?
func _aims() -> float:
	var middle: Vector3 = Body.read("hands.middle")
	return smoothstep(0.15, 0.35, Vector2(middle.x, middle.z).length())


func step(delta: float) -> void:
	var goal := lerpf(0.78, 1.26, Audio.wide) * (1.0 - 0.24 * Audio.tension) * (1.0 + 0.18 * Audio.drop)
	goal = minf(goal, 1.28)  # not into the listener's face
	_room = lerpf(_room, goal, 1.0 - exp(-delta / 0.35))
	_burst = fmod(_burst + delta * Audio.drop * 0.3, 2.0)
	var cycle := pingpong(Audio.phase * 0.045 + _burst, 1.0)
	mats[0].set_shader_parameter("morph", clampf(cycle * 1.8 - 0.4, 0.0, 1.0))


func turned(delta: float) -> void:
	if _turning.length() > 0.0005:
		grab = (Basis(_turning.normalized(), _turning.length() * delta) * grab).orthonormalized()
	_put()


func _put() -> void:
	pinned.transform = Transform3D(grab.scaled(Vector3.ONE * _radius * _room / REACH), _place)


func _attractor_mesh() -> ArrayMesh:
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
	arr[Mesh.ARRAY_INDEX] = quad_indices(n)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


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
