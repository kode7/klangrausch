extends GpuSim
## Two galaxies on a bound orbit. Every star is integrated in the summed gravity of
## both, so arms, bridges and tidal tails are physics, not painted shapes.
## The constants here must match galaxy_stars.glsl.

const GM_A := 0.12
const GM_B := 0.06
const V_A := 0.55
const SOFT := 0.05
const PATTERN := 0.24  # spiral wave speed, rad/s

var _b_pos := Vector3(3.3, 0.55, 0.4)
var _b_vel := Vector3(0.02, 0.10, 0.33)
var _wave := 0.0
# Waves that run outwards: two places for the kicks, from the middle of the large galaxy, two for
# the snares, from the small one.
var _shocks := [9.0, 9.0, 9.0, 9.0]
var _powers := [0.0, 0.0, 0.0, 0.0]
var fills := 1.0  # the more of the view it fills, the weaker its waves and the slower its light, or it would flash
var groove := 0.0  # how far the arms have unwound for a dancer
var _turn := [0, 0]
var _last := [0.0, 0.0]
var _fallen := 0.0


func _init() -> void:
	draw_shader = "galaxy_stars"
	params_size = 16 * 33
	render_scale = 0.9
	brightness = 3.4
	transform = Transform3D(Basis(Vector3.RIGHT, 0.42) * Basis(Vector3.BACK, 0.16), Vector3(0, -0.75, -3.3))


## The small one comes from the left or the right, never from where one stands.
func begin(chance: float) -> void:
	var by := Basis(Vector3.UP, fmod(chance * 2.0, 1.0) * 0.6 + (PI if chance >= 0.5 else 0.0))
	_b_pos = by * _b_pos
	_b_vel = by * _b_vel


func _build() -> void:
	var pos := _sheet(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	# Half floats would round away most of each frame's tiny velocity change.
	var vel := _sheet(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	_pipeline("galaxy_stars")
	_bind("stars", "galaxy_stars", [], [pos, vel])
	_pos_tex.texture_rd_rid = pos
	_look_tex.texture_rd_rid = vel


func _dispatch(list: int, n: int) -> void:
	_run(list, "galaxy_stars", "stars", 4096 / 64, CHUNK / 4096 * n / 4, 1)


func _pack(dt: float) -> PackedByteArray:
	# Music sets the pace of the whole system.
	var step := dt * (0.55 + 1.1 * Audio.energy + 0.5 * Audio.tension) * lerpf(1.0, Audio.surge, 0.5)
	_wave += step * PATTERN
	_mat.set_shader_parameter("groove", groove)
	var r2 := _b_pos.length_squared()
	_b_vel -= _b_pos * step * (GM_A * pow(r2 + SOFT, -1.5) + V_A * V_A / (r2 + 0.16))
	_b_pos += _b_vel * step
	for kind in 2:
		var now: float = [Audio.kick, Audio.snare][kind]
		var broke: bool = kind == 0 and Audio.drop > _fallen + 0.05
		if now > _last[kind] + 0.2 or broke:
			_turn[kind] = 1 - _turn[kind]
			var i: int = kind * 2 + _turn[kind]
			_shocks[i] = 0.0
			_powers[i] = (0.4 + Audio.bass) * now if kind == 0 else 0.35 * now
			if broke:
				_powers[i] = 1.5
		_last[kind] = now
	_fallen = Audio.drop
	var f := PackedFloat32Array([step, _time, Audio.beat, Audio.energy,
		Audio.bass, Audio.mid, Audio.treb, _frame, _wave, 0.8 * pow(fills, -2.0), pow(fills, -3.0), groove,
		_b_pos.x, _b_pos.y, _b_pos.z, 0, _b_vel.x, _b_vel.y, _b_vel.z, 0])
	for i in 4:
		_shocks[i] += dt
		f.append_array([_shocks[i] * 2.4, _powers[i] * 0.85 * pow(fills, -2.5) * exp(-_shocks[i] * 1.5), i / 2, 0])
	f.append_array(Audio.bands)
	# Hands that dance only stroke the stars, or there would soon be no arms left.
	f.append_array(_pack_hands(lerpf(1.8, 0.4, groove), lerpf(0.9, 0.2, groove), 1.6))
	return f.to_byte_array()
