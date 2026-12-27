extends GpuSim
## Chladni's figures around the listener. The leading note of the music picks the figure:
## low notes make few wide lines, high notes many fine ones. Figures change on a beat. Before a
## drop the sand gathers on a few lines and lies still; the drop whirls it up into the next figure.
## A hand wipes the sand aside, and a hand that holds on tunes the ball instead of the music:
## upwards to more and finer lines, downwards to few.

## n, m, l and how strongly the mirrored half is taken off; sorted from low to high.
const FIGURES: Array[Vector4] = [
	Vector4(2, 3, 1, 0.45), Vector4(3, 4, 1, 0.7), Vector4(2, 5, 3, 0.35), Vector4(4, 5, 2, 0.6), Vector4(3, 6, 1, 0.8),
	Vector4(4, 6, 2, 0.4), Vector4(5, 6, 2, 0.65), Vector4(4, 7, 3, 0.35), Vector4(3, 8, 4, 0.6), Vector4(6, 8, 1, 0.75),
]
const PLAIN := 3  # so many of them have few lines
const LOW := 8  # spectrum bands that count as melody: about 75 Hz to 2.4 kHz
const HIGH := 45
const NOTCH := 0.09  # metres up or down from one figure to the next
const LISTENS := 5.0  # seconds after that until the music chooses again

var figure := 3
var pitch := 0.4  # 0 low, 1 high
var _tint := 0.4  # the same, unhurried
var _old := 3
var _change := 1.0
var _takes := 1.0  # seconds from one to the next
var _flip := 1.0  # every change also turns the mirrored share around, so repeats differ
var _old_flip := 1.0
var _seen_beats := 0
var _since := 0
var _wait := 0.0
var _spin := 0.0
var _tones := PackedFloat32Array()
var _start := 0.0  # another one each time: which colours come first
var _dance := 0.0  # moves along with the beat, unhurried
var _dial := 0.0  # the figure a hand has tuned it to, or a place between two
var _tuner := ""  # which hand
var _held_at := 0.0  # where it would have to be for figure 0
var _hush := 0.0  # before a drop: 1 is breathless
var _fell := Audio.drop
var _fall := INF  # seconds since the last one
var _air := 0.0  # how much of the sand it has whirled up
var _high := 0.0  # and how many metres


func _init() -> void:
	draw_shader = "chladni_sand"
	params_size = 16 * 14
	render_scale = 0.9
	brightness = 6.2
	_tones.resize(Audio.BANDS)
	if OS.has_environment("KR_FIGURE"):  # for tests
		figure = int(OS.get_environment("KR_FIGURE"))
		_wait = -1e6


func begin(chance: float) -> void:
	figure = (figure + int(chance * FIGURES.size())) % FIGURES.size()
	_start = chance
	_spin = chance * TAU
	_time = chance * 60.0


func _build() -> void:
	var pos := _sheet(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	var look := _sheet(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_pipeline("chladni_sand")
	_bind("sand", "chladni_sand", [], [pos, look])
	_pos_tex.texture_rd_rid = pos
	_look_tex.texture_rd_rid = look


func _dispatch(list: int, n: int) -> void:
	_run(list, "chladni_sand", "sand", 4096 / 64, CHUNK / 4096 * n / 4, 1)


## The band that stands out most against its surroundings, slowly followed.
func _listen(dt: float) -> void:
	var best := 0.0
	var at := -1
	for i in range(LOW, HIGH):
		_tones[i] = lerpf(_tones[i], Audio.bands[i], 1.0 - exp(-dt * 7.0))
	for i in range(LOW + 2, HIGH - 2):
		var alone := _tones[i] * 2.0 - _tones[i - 2] - _tones[i + 2]
		var score := _tones[i] + alone * 1.5
		if score > best:
			best = score
			at = i
	if at >= 0 and Audio.energy > 0.03:
		pitch = lerpf(pitch, float(at - LOW) / (HIGH - LOW), 1.0 - exp(-dt * 5.0))


func _choose(beat: bool, dt: float) -> void:
	_wait += dt
	if beat:
		_since += 1
	if _wait < 0.0 or _tuner != "":
		return
	if Audio.tension > 0.05:  # few lines, and they stay
		if figure >= PLAIN and _change == 1.0:
			_turn_to(figure % PLAIN, 2.5)
		return
	var goal := clampi(int(pitch * FIGURES.size()), 0, FIGURES.size() - 1)
	var far := absi(goal - figure)
	# Rather seldom: while the sand is on its way nobody can make out a figure.
	var due := beat and (_since >= 8 and far >= 2 or _since >= 16)
	if _change < 1.0 or not (due or _wait > 12.0):
		return
	_turn_to(goal, clampf(Audio.clock.period * 2.0, 0.6, 1.6))


func _tune(dt: float) -> void:
	var hand := ""
	for side: String in ["left", "right"]:
		if Body.on(side + ".grip") and Body.read(side + ".grip") > 0.5:
			hand = side
	if hand != "":
		var y: float = Body.read(hand + ".y")
		if _tuner == "":
			_dial = figure
		if hand != _tuner:
			_held_at = y - _dial * NOTCH
		_dial = lerpf(_dial, clampf((y - _held_at) / NOTCH, 0.0, FIGURES.size() - 1.0), 1.0 - exp(-dt / 0.12))
		_old = floori(_dial)
		figure = mini(_old + 1, FIGURES.size() - 1)
		_old_flip = _flip
		_change = _dial - _old
	elif _tuner != "" and _change < 0.5:  # let go: on to the nearer one
		var back := _old
		_old = figure
		figure = back
		_change = 1.0 - _change
	if hand != "" or _tuner != "":
		_takes = 0.5
		_since = 0
		_wait = -LISTENS
	_tuner = hand


func _turn_to(goal: int, seconds: float) -> void:
	_old = figure
	_old_flip = _flip
	_flip = -_flip if goal == figure else _flip
	figure = goal
	_change = 0.0
	_takes = seconds
	_since = 0
	_wait = 0.0


func _follow_drop(dt: float) -> void:
	# A drop lets go at once; where none came after all, the figure loosens slowly.
	var ease := 0.4 if Audio.tension > _hush else (0.3 if Audio.drop > 0.1 else 1.5)
	_hush = lerpf(_hush, Audio.tension, 1.0 - exp(-dt / ease))
	_fall += dt
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_high = lerpf(0.8, 2.6, Audio.wide) * lerpf(0.6, 1.0, Audio.drop) * (0.4 if Visual.gentle else 1.0)
		if _tuner == "":
			_turn_to((figure + randi_range(3, 7)) % FIGURES.size(), 0.6)
			_wait = -4.0
	_fell = Audio.drop
	var goal := 1.0 - smoothstep(0.5, 2.6, _fall)
	_air = lerpf(_air, goal, 1.0 - exp(-dt / 0.12))


func _pack(dt: float) -> PackedByteArray:
	_listen(dt)
	_follow_drop(dt)
	var beat := Audio.beat_count != _seen_beats
	_seen_beats = Audio.beat_count
	_tune(dt)
	_choose(beat, dt)
	if _tuner == "":
		_change = minf(_change + dt / _takes, 1.0)
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-dt / 3.0))
	# Squared, so that the sand comes to rest where the music is quiet.
	var drive := Audio.energy * Audio.energy * Audio.surge * (1.0 - _hush)
	_spin += dt * 0.08 * drive
	_tint = lerpf(_tint, pitch if _tuner == "" else _dial / FIGURES.size(), 1.0 - exp(-dt / (1.5 if _tuner == "" else 0.5)))
	_mat.set_shader_parameter("start", _start)
	_mat.set_shader_parameter("dance", _dance)
	_mat.set_shader_parameter("pitch", _tint)
	_mat.set_shader_parameter("air", _air)
	_mat.set_shader_parameter("lift", _air * _high * 0.5)
	# The listener slowly drifts around the middle of the figure, which is what makes its depth
	# visible, and is right in it when the breath is held.
	var middle := Vector3(sin(_time * 0.15), 0.6 * sin(_time * 0.11), cos(_time * 0.15)) * 0.6 * (1.0 - _hush)
	var a := FIGURES[_old]
	var b := FIGURES[figure]
	var f := PackedFloat32Array([dt, _frame, (0.4 + 0.9 * Audio.bass) * (1.0 - 0.8 * _hush) if beat else 0.0, 0.95 * drive,
		_spin, smoothstep(0.0, 1.0, _change), 0.001 + 0.008 * Audio.treb * (1.0 - _hush), 0.02 + 0.05 * Audio.calm,
		a.x, a.y, a.z, a.w * _old_flip, b.x, b.y, b.z, b.w * _flip,
		0.04 * (1.0 - _hush), _air, _high, _time, middle.x, middle.y, middle.z, _dance])
	var wipes := _pack_hands(3.0, 5.0, 14.0)
	if _tuner != "":
		wipes[3 if _tuner == "left" else 19] = 0.0  # it does not wipe meanwhile
	f.append_array(wipes)
	return f.to_byte_array()
