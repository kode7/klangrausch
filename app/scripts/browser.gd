class_name Browser
extends Node3D
## SoundCloud's own website on a panel. On Quest an OpenXR quad layer fed by the Android
## WebView, on the PC a texture fed by a hidden Chromium.

const SIZE := Vector2i(1280, 800)
const QUAD := Vector2(1.76, 1.1)
const SOUNDCLOUD := "https://soundcloud.com/discover"

var available := false
var home := SOUNDCLOUD
var _layer: OpenXRCompositionLayerQuad
var _web: Object  # the Android plugin or a WebDesktop: same methods
var _desktop: WebDesktop
var _started := false
var _down := false
var _last := Vector2.ZERO


func _ready() -> void:
	visible = false
	if Engine.has_singleton("KlangrauschAndroid"):
		_web = Engine.get_singleton("KlangrauschAndroid")
		_layer = OpenXRCompositionLayerQuad.new()
		_layer.quad_size = QUAD
		_layer.android_surface_size = SIZE
		_layer.use_android_surface = true
		# Behind the scene with a hole punched, so the pointer can draw on top.
		_layer.sort_order = -1
		_layer.enable_hole_punch = true
		add_child(_layer)
	elif WebDesktop.installed():
		_desktop = WebDesktop.new()
		_web = _desktop
		add_child(_desktop)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = QUAD
		mi.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = _desktop.texture
		m.albedo_color = Color(0.92, 0.92, 0.92)  # page white would glow
		m.render_priority = 99
		m.no_depth_test = true
		mi.material_override = m
		add_child(mi)
	available = _web != null


func open(url := SOUNDCLOUD) -> void:
	visible = true
	if _started and url != home:
		_web.loadUrl(url)
	home = url


func _process(_delta: float) -> void:
	if _desktop:
		_desktop.set_shown(is_visible_in_tree())
	if not available or _started or not visible:
		return
	if _desktop:
		_started = true
		_desktop.start(SIZE, home)
		return
	var surface: Object = _layer.get_android_surface()
	if surface:
		_started = true
		_web.start(surface, SIZE.x, SIZE.y, home)


func started() -> bool:
	return _started


func call_web(method: String, args := []) -> void:
	if _started:
		_web.callv(method, args)


func status() -> String:
	return _web.getTitle() if _started else ""


## Where a ray meets the panel, 0..1 from the top left, or (-1, -1).
func _meets(origin: Vector3, dir: Vector3) -> Vector2:
	if _layer:
		return _layer.intersects_ray(origin, dir)
	var o := global_transform.affine_inverse() * origin
	var d := global_basis.inverse() * dir
	var t := -o.z / d.z if absf(d.z) > 1e-5 else -1.0
	var p := o + d * t
	if t <= 0.0 or absf(p.x) > QUAD.x * 0.5 or absf(p.y) > QUAD.y * 0.5:
		return -Vector2.ONE
	return Vector2(p.x / QUAD.x + 0.5, 0.5 - p.y / QUAD.y)


func leave() -> void:
	if _down:
		_down = false
		_web.touch(3, 0.0, 0.0)


## Returns the hit point on the panel in metres along the ray, or -1.
func point(origin: Vector3, dir: Vector3, pressed: bool, scroll: float) -> float:
	if not _started or not is_visible_in_tree():
		return -1.0
	var uv := _meets(origin, dir)
	if uv.x < 0.0:
		leave()
		return -1.0
	var px := uv * Vector2(SIZE)
	if pressed != _down:
		_web.touch(0 if pressed else 1, px.x, px.y)
		_down = pressed
	elif pressed or (_desktop and px.distance_to(_last) > 1.0):
		_web.touch(2, px.x, px.y)
		_last = px
	if absf(scroll) > 0.15:
		_web.scroll(px.x, px.y, scroll)
	var n := global_basis.z.normalized()
	return (global_position - origin).dot(n) / dir.dot(n)
