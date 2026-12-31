class_name Visual
extends Node3D
## What a visual module builds on. Its main.gd extends this class, fills build(), and
## overrides what else it needs. What the shaders get by themselves (music, hands, blending)
## is listed in shaders/common.gdshaderinc. Changing what is here can break modules that are
## already out: then raise Modules.API and Modules.OLDEST; for something new API alone.

static var gentle := false  # the listener gets sick easily: fewer and wider turns, nothing races past

# --- Given by the app, before build()
var host: Visuals  # lamps, grips, blending(), leading()
var title := ""
var rich := false  # the desktop renderer: finer meshes, compute shaders
var level := 1  # effect strength: 0 low, 1 medium, 2 ultra
var rays := false  # ray tracing is wanted
var chance := 0.0  # 0 to 1, another one each time it appears: may decide where it begins. Not in ahead()
var kept := {}  # shaders and meshes that outlive the visual, so that no switch builds them again; see once()

enum { LINES, SOLIDS, PIXELS }

# --- Chosen in build()
var made_of := LINES  # what the picture consists of, which decides where drawing can be saved: thin lines and points need
	# all of it, bodies with calm surfaces may be coarser at the rim of the view, and PIXELS, where everything
	# arises in the shader of a ball around the listener, have no edges to be smoothed either. Needs "api": 5
var sharpness := 1.0  # share of the full resolution it needs; soft pictures get by with less
var edges := false  # its outlines arise in the shader, where only a filter over the finished picture can smooth them
var lasting: Array[String] = []  # numbers that go on where they were when the visual comes back
var whole := false  # the hands turn all of it; otherwise the shaders do it with `grab`
var pinned: Node3D  # this part stays where it is and turns around its own middle, like a globe
var room := false  # one stands in the middle of it: in the headset no grip turns it, which makes sick at once. Needs "api": 4
var roam := 2.0  # metres one can walk away from the middle; farther out it comes along
var settles := 0.7  # how fast a push of the hands dies down, per second
var hand_light := 0.5  # how much light a hand gives by moving, where a pulled trigger gives 1; less where that would flicker
var feels_grip := false  # the simulation wants to know about a held grip (hands[i].on is 2 then)
var tells := false  # it has an end of its own, see ended()
var peaks := false  # it answers a drop by itself: then nobody leaves it right before one

# --- Filled by the helpers below
var mats: Array[ShaderMaterial] = []  # all of these hear the music and feel the hands
var sim: GpuSim
var links: Array[Link] = []

# --- What the hands did to it; see Visuals.hold()
var grab := Basis.IDENTITY
var spin := Vector3.ZERO
var pull := 0.0
var held := false
var band := Vector3.ZERO  # the elastic band between hand and visual: how far it still has to turn
var band_pull := 0.0
var pull_speed := 0.0


func build() -> void:
	pass


## Slow arithmetic, done on another thread long before build(). What it returns goes to `kept`.
func ahead() -> Dictionary:
	return {}


func step(_delta: float) -> void:
	pass


## Follows step(), with the turning by the hands already in `grab`.
func turned(_delta: float) -> void:
	pass


## `level` or `rays` have changed. Also called once after build().
func light() -> void:
	pass


## Lets the body change something, see link.gd; called in build(). `sources` is a name from
## body.gd or several of them, which `formula` then makes one value of. Nothing of the body has
## an effect without a link. A linked trigger or grip gives up what it otherwise does.
func link(sources: Variant, formula := Callable()) -> Link:
	var l := Link.new(self, PackedStringArray([sources] if sources is String else sources), formula)
	links.append(l)
	return l


## Has this module taken over the trigger or the grip of that hand?
func claims(what: String, hand: int) -> bool:
	for l in links:
		if what in l.names or ["left.", "right."][hand] + what in l.names:
			return true
	return false


func ended() -> bool:
	return false


## A held grip chooses the way: -1 left, 1 right. True once it is accepted.
func steer(_side: int) -> bool:
	return false


## A fresh grip: does this hand take hold of something of its own?
func catch(_hand: int) -> bool:
	return false


func holding(_hand: int) -> bool:
	return false


# --- Building blocks

func folder() -> String:
	return (get_script() as Script).resource_path.get_base_dir()


## Makes something once and keeps it.
func once(key: String, make: Callable) -> Variant:
	if not kept.has(key):
		kept[key] = make.call()
	return kept[key]


## A shader of this module, by file name without ending.
func material(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var file := shader + ".gdshader"  # with its ending, so that a mesh may be called the same in once()
	m.shader = once(file, func() -> Shader: return load(folder().path_join(file)))
	m.set_shader_parameter("audio_tex", Audio.texture)
	mats.append(m)
	return m


func mesh(shape: Mesh, shader: String, priority := 0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = shape
	var m := material(shader)
	m.render_priority = priority
	mi.set_surface_override_material(0, m)
	# Shaders move the vertices, so the mesh bounds say nothing about visibility.
	mi.custom_aabb = AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func simulate(with: GpuSim) -> void:
	sim = with
	add_child(sim)


static func ball(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 48
	s.rings = 24
	return s


## Unit grid in x/y; the vertex shaders bend it into tunnels, ribbons, terrain.
static func grid(nu: int, nv: int) -> ArrayMesh:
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

const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]


static func quad_indices(n: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	for i in n:
		var a := i * 4
		idx.append_array([a, a + 1, a + 2, a, a + 2, a + 3])
	return idx
