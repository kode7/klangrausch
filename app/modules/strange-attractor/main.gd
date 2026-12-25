extends Visual
## The paths of Lorenz and Aizawa, one changing into the other. Raised hands hold the ball
## between them: apart they draw it out, together they press it small, and it turns with them.
## It stays an arm's length beyond the hands, so that it keeps its depth. Let go, it stays
## where it is, and one can walk around it.

const FAR := 1.5  # metres from the listener to its middle
const REACH := 1.5  # its radius as the mesh is made
const LEAST := 0.2
const MOST := 3.3

var _radius := 1.0
var _place := Vector3(0, 0, -FAR)
var _hold := 0.0  # 0 hands down, 1 it is held
var _line := Vector3.ZERO  # from the left hand to the right
var _twist := Quaternion.IDENTITY  # still to be turned


## Half a second of arithmetic.
func ahead() -> Dictionary:
	return {"paths": _attractor_mesh()}


func build() -> void:
	settles = 1.2
	lasting = ["_radius", "_place"]
	pinned = mesh(once("paths", _attractor_mesh), "attractor")
	_put()
	mats[0].set_shader_parameter("thin", 0.55 if rich else 1.0)


func step(delta: float) -> void:
	_between_hands(minf(delta, 0.05))
	var cycle := pingpong(Audio.phase * 0.045, 1.0)
	mats[0].set_shader_parameter("morph", clampf(cycle * 1.8 - 0.4, 0.0, 1.0))


func _between_hands(delta: float) -> void:
	var h := GpuSim.hands
	var both: bool = h.size() == 2 and h[0].on > 0.0 and h[1].on > 0.0 and host.leading(self)
	var eyes := get_viewport().get_camera_3d()
	var head := eyes.global_position if eyes else host.global_position
	var a: Vector3 = h[0].from - head if both else Vector3.ZERO
	var b: Vector3 = h[1].from - head if both else Vector3.ZERO
	# Hands in the lap hold nothing.
	var raised := smoothstep(-0.55, -0.42, minf(a.y, b.y)) if both else 0.0
	_hold = lerpf(_hold, raised, 1.0 - exp(-delta * 8.0))
	if raised < 0.05 or not (a + b).is_finite():
		_line = Vector3.ZERO
		return
	var middle := (a + b) * 0.5
	var ease: float = raised * _hold
	# As large as it has to be to fill the gap between the hands, seen from here.
	var goal := clampf(a.distance_to(b) * 0.5 * FAR / maxf(middle.length(), 0.35), LEAST, MOST)
	_radius = lerpf(_radius, goal, (1.0 - exp(-delta * 9.0)) * ease)
	# Arms spread wide have their middle in the chest: then it keeps its direction.
	var ahead := smoothstep(0.15, 0.35, Vector2(middle.x, middle.z).length())
	_place = _place.lerp(head - host.global_position + middle.normalized() * FAR, (1.0 - exp(-delta * 5.0)) * ease * ahead)
	var line := b - a
	if line.length() > 0.1 and _line.length() > 0.1 and not (host.grips[0] or host.grips[1]):
		_twist = Quaternion(_line.normalized(), line.normalized()) * _twist
	_line = line


func turned(delta: float) -> void:
	var part := Quaternion.IDENTITY.slerp(_twist, 1.0 - exp(-delta * 14.0))
	_twist = (part.inverse() * _twist).normalized()
	grab = (Basis(part) * grab).orthonormalized()
	_put()


func _put() -> void:
	pinned.transform = Transform3D(grab.scaled(Vector3.ONE * _radius / REACH), _place)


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
