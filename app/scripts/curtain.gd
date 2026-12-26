class_name Curtain
extends MeshInstance3D
## The end: picture and sound fade together. Hangs around the head, so that it covers both eyes.

signal down

const SECONDS := 2.5

var _t := 0.0
var _cloth := StandardMaterial3D.new()


func _init() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.5
	mesh = box
	_cloth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cloth.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cloth.no_depth_test = true
	_cloth.render_priority = RenderingServer.MATERIAL_RENDER_PRIORITY_MAX
	_cloth.albedo_color = Color(0, 0, 0, 0)
	material_override = _cloth


func _process(delta: float) -> void:
	_t += delta / SECONDS
	var left := clampf(1.0 - _t, 0.0, 1.0)
	_cloth.albedo_color.a = 1.0 - left * left
	AudioServer.set_bus_volume_db(0, linear_to_db(left * left))
	if left == 0.0:
		set_process(false)
		down.emit()
