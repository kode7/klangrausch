class_name Visual
extends Node3D
## What a visual module builds on. Its main.gd extends this class, fills build(), and step()
## if something has to move from frame to frame. What the shaders get by themselves (music,
## hands, blending) is listed in shaders/common.gdshaderinc. Changing what is here breaks
## modules that are already out: then raise Modules.API.

var rich := false  # the desktop renderer: finer meshes, compute shaders
var sharpness := 1.0  # share of the full resolution it needs; soft pictures get by with less
var mats: Array[ShaderMaterial] = []  # all of these hear the music and feel the hands
var kept := {}  # shaders and meshes that outlive the visual, so that no switch builds them again


func build() -> void:
	pass


func step(_delta: float) -> void:
	pass


## A shader of this module, by file name without ending.
func material(shader: String) -> ShaderMaterial:
	var path := (get_script() as Script).resource_path.get_base_dir().path_join(shader + ".gdshader")
	var m := ShaderMaterial.new()
	m.shader = load(path)
	kept[path] = m.shader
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


static func ball(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 48
	s.rings = 24
	return s
