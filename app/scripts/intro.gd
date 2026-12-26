class_name Intro
extends Node3D
## The opening of released builds: a drop of light, a line around the listener, the name out
## of 81 lines. Counts in beats of its music (tools/make_intro.py). Any button skips it.

signal handover  # the first visual may come up behind the last lines
signal over

const BEAT := 60.0 / 122.0
const LEAVE := 20.0
const LAST := 24.0

var t := 0.0
var _lines := ShaderMaterial.new()
var _drop := ShaderMaterial.new()
var _drop_node := MeshInstance3D.new()
var _handed := false
var _done := false
var _heard := false  # follows the sound


## Not while developing, and not if one has `seen` enough of it. KR_INTRO=1 shows it anyway,
## KR_INTRO=0 leaves it out.
static func wanted(seen: bool) -> bool:
	if OS.has_environment("KR_INTRO"):
		return OS.get_environment("KR_INTRO") == "1"
	return OS.has_feature("template_release") and not seen


func _init(rich: bool) -> void:
	var count := 81 if rich else 49
	_lines.shader = load("res://shaders/intro.gdshader")
	_lines.set_shader_parameter("name_tex", load("res://intro/name.png"))
	_lines.set_shader_parameter("lines", float(count))
	_add(MeshInstance3D.new(), Visual.ribbons(count, 900 if rich else 460), _lines)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 1.5
	_drop.shader = load("res://shaders/intro_drop.gdshader")
	_add(_drop_node, quad, _drop)
	_show()


func _add(node: MeshInstance3D, mesh: Mesh, m: ShaderMaterial) -> void:
	node.mesh = mesh
	node.material_override = m
	node.custom_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
	add_child(node)


func begin(sound: bool) -> void:
	_heard = sound
	if sound:
		Audio.play_opening(load("res://intro/intro.mp3"))


func skip() -> void:
	t = maxf(t, LEAVE)
	_heard = false
	Audio.end_opening()


func _process(delta: float) -> void:
	if _done:
		return
	t += minf(delta, 0.1) / BEAT
	if _heard and Audio.player.playing:
		var off := (Audio.player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) / BEAT - t
		if absf(off) < 2.0:  # a hitch at the start must not separate picture and sound
			t += off * minf(delta * 4.0, 1.0)
	_show()
	if t >= LEAVE and not _handed:
		_handed = true
		handover.emit()
	if t >= LAST:
		_done = true
		visible = false
		over.emit()


func _show() -> void:
	_lines.set_shader_parameter("t", t)
	_drop.set_shader_parameter("t", t)
	# It hovers for two beats and falls for two.
	var fall := clampf((t - 2.0) / 2.0, 0.0, 1.0)
	_drop.set_shader_parameter("light", smoothstep(0.0, 1.4, t) * (1.0 - smoothstep(3.9, 4.15, t)))
	_drop_node.position = Vector3(0, lerpf(0.75 + 0.03 * sin(t * 2.0), 0.0, fall * fall), -4.9)
	_drop_node.scale = Vector3(1.0 - 0.75 * fall * fall, 1.0 - 0.55 * fall * fall, 1.0)
	_drop_node.visible = t < 4.2
