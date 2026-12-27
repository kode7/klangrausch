extends Visual
## The arrangement of the track that is playing, as an audio workstation would show it, only that
## one stands in it. Its lanes line a tunnel: bass drum left and right of the feet, above them the
## bass, snare, voices, hats, air and width, and the sum of it all overhead. What is still to come
## drifts in from ahead: clips with their waves as ridges, every stroke a block. They reach the
## playhead exactly when they are heard and run on below the glass the listener dances on.
## Steps are recorded, as white blocks on the lane in the middle, and sixteen beats later they come
## back from ahead as a loop. Raised hands pulled apart zoom in; the lane a hand points at with the
## trigger pulled plays solo: it grows, and the others step back.
## A drop is a gate one sees coming from afar. The tunnel narrows as it nears and springs open when
## one passes through.

enum { YOU, KICK, BASS, SNARE, BODY, HATS, AIR, WIDE, MASTER }
const HOPS := 50.0  # places on the tape per second
const LONG := 2048  # of them, as in tape.gdshaderinc; what is older gets written over
const ROWS := 5
const NOTES := 256
const GATES := 4
const HEAD := -1.7  # metres ahead: here things are heard
const LOOP := 16.0  # beats until a recorded step comes back
const COLOURS: Array[Array] = [  # from the lowest lane to the highest, the playhead, the night
	[Color(1.00, 0.20, 0.36), Color(0.98, 0.62, 0.14), Color(0.10, 0.72, 1.00), Color(0.75, 1.00, 0.92), Color(0.020, 0.022, 0.045)],
	[Color(0.30, 0.28, 1.00), Color(0.90, 0.20, 0.78), Color(1.00, 0.62, 0.36), Color(1.00, 0.92, 0.70), Color(0.026, 0.014, 0.045)],
	[Color(0.06, 0.80, 0.56), Color(0.16, 0.50, 1.00), Color(0.86, 0.34, 1.00), Color(0.90, 1.00, 0.60), Color(0.010, 0.026, 0.040)],
	[Color(1.00, 0.36, 0.10), Color(0.92, 0.16, 0.30), Color(0.98, 0.86, 0.36), Color(0.60, 0.95, 1.00), Color(0.036, 0.016, 0.014)],
]
const NAMES: Array[String] = ["REC", "KICK", "BASS", "SNARE", "BODY", "HATS", "AIR", "WIDE", "MASTER"]

var zoom := 1.0  # both raised hands pull it wider
var _tape := PackedByteArray()
var _picture: Image
var _texture: ImageTexture
var _written := -1  # up to this place
var _of: Score  # that this tape is of
var _begun := 0.0
var _now := 0.0
var _last_now := 0.0
var _peaks := Vector4(-20, -24, -26, -30)
var _sums := Vector4.ZERO
var _recent: Array[Vector4] = []
var _own: Array[Vector4] = []  # steps: time, lane, strength, a number
var _trod := 99.0
var _solo := PackedFloat32Array()
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _rise := 0.0
var _speed := 1.7
var _joy := 0.0
var _throb := 9.0
var _last_beat := 0
var _part := Audio.part
var _since := 0.0
var _look := 0
var _tints: Array[Color] = []
var _time := 0.0
var _turn := 0.0
var _title: TextMesh
var _said := ""


func _init() -> void:
	peaks = true


func ahead() -> Dictionary:
	return {"lanes": _lanes(rich)}


func build() -> void:
	hand_light = 0.2
	roam = 1.4
	_look = int(chance * 7.99) % COLOURS.size()
	_tints.assign(COLOURS[_look])
	_solo.resize(9)
	_solo.fill(0.0)
	_tape.resize(LONG * ROWS * 4)
	_tape.fill(0)
	_picture = Image.create_from_data(LONG, ROWS, false, Image.FORMAT_RGBA8, _tape)
	_texture = ImageTexture.create_from_image(_picture)
	mesh(ball(110.0), "sky", -10)
	mesh(once("lanes", _lanes.bind(rich)), "lanes")
	mesh(once("notes", _notes), "notes")
	mesh(once("arch", _arch), "arch", 2)
	mesh(_square(3.2), "glass", 3)
	mesh(once("screen", _screen), "screen")
	for lane in range(1, 9):  # the name of each lane stands on the playhead, on both sides
		for side: float in ([1.0, -1.0] if lane < 8 else [1.0]):
			var sign_ := mesh(once("name%d" % lane, _word.bind(NAMES[lane], 0.15)), "word", 1)
			sign_.set_meta("lane", lane * side)
			_mat(sign_).set_shader_parameter("lane", float(lane))
	_title = _word(" ", 0.058)
	_mat(mesh(_title, "word", 1)).set_shader_parameter("lane", -1.0)
	for m in mats:
		m.set_shader_parameter("tape", _texture)
	link("hands.apart").span(0.35, 1.5, 0.65, 2.0).only("hands.raised").smooth(0.4).back().to("zoom")


static func _mat(mi: MeshInstance3D) -> ShaderMaterial:
	return mi.get_surface_override_material(0) as ShaderMaterial


# --- Shapes

static func _word(what: String, high: float) -> TextMesh:
	var t := TextMesh.new()
	var letters := FontVariation.new()
	letters.base_font = load("res://fonts/ChakraPetch-SemiBold.ttf")
	letters.fallbacks = [load("res://fonts/MPLUS1.ttf")]
	t.font = letters
	t.font_size = 32
	t.pixel_size = high / 32.0
	t.depth = high * 0.12
	t.curve_step = 1.0
	t.text = what
	return t


static func _square(size: float) -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2(size, size)
	return p


## Sixteen lanes around, and lengthwise finer the nearer it is. x is where across all lanes, y
## where in its own (-1 to 1), z metres.
static func _lanes(fine: bool) -> ArrayMesh:
	var across: Array[float] = [-1.0, -0.955, -0.93, -0.62, -0.42, -0.25, -0.12, 0.0, 0.12, 0.25, 0.42, 0.62, 0.93, 0.955, 1.0]
	var zs: Array[float] = []
	for side: float in [1.0, -1.0]:
		var z := 0.0
		var part: Array[float] = []
		while z < (14.0 if side > 0.0 else 58.0):
			part.append(z * side)
			z += (0.026 if fine else 0.05) + z * (0.010 if fine else 0.022)
		if side > 0.0:
			part.reverse()
			part.pop_back()
		zs.append_array(part)
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for lane in 16:
		var base := v.size()
		for z in zs:
			for u in across:
				v.append(Vector3(lane, u, z))
		for a in zs.size() - 1:
			for b in across.size() - 1:
				var i := base + a * across.size() + b
				idx.append_array([i, i + 1, i + across.size(), i + 1, i + across.size() + 1, i + across.size()])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## A block for each stroke, once for the left and once for the right; uv is its number and the side.
static func _notes() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in NOTES:
		for side: float in [1.0, -1.0]:
			st.set_uv(Vector2(i, side))
			for face: Array in [[Vector3.UP, Vector3.RIGHT], [Vector3.RIGHT, Vector3.BACK], [Vector3.LEFT, Vector3.FORWARD], [Vector3.BACK, Vector3.LEFT], [Vector3.FORWARD, Vector3.RIGHT]]:
				var n: Vector3 = face[0]
				var a: Vector3 = face[1]
				var b := n.cross(a)
				st.set_normal(n)
				for c: Array in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
					st.set_uv(Vector2(i, side))
					st.add_vertex(n + a * c[0] + b * c[1])
	return st.commit()


## A band all around the tunnel, for the playhead and for each gate. z is which of them.
static func _arch() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	const PARTS := 160
	for which in GATES + 1:
		for ring in 2:  # one lies flat on the lanes, one stands up
			var base := v.size()
			for i in PARTS + 1:
				for side: float in [-1.0, 1.0]:
					v.append(Vector3(float(i) / PARTS, side + 4.0 * ring, which))
			for i in PARTS:
				var a := base + i * 2
				idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _screen() -> ArrayMesh:
	var b := BoxMesh.new()
	b.size = Vector3(1.24, 0.17, 0.02)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.get_mesh_arrays())
	return m


# --- The tape

func step(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_place(delta)
	_write()
	_breathe(dt)
	_listen(dt)
	_paint(dt)


## Where in the track we are. Without a score, which is the case when nobody can listen ahead at
## all, the tape runs by itself and is written at the playhead.
func _place(delta: float) -> void:
	var score := Audio.score
	var knows: bool = score != null and score.until > score.start
	var now: float = Audio.clock.time + Audio.offset if knows else _now + delta
	if score != _of or (knows and score.start != _begun) or absf(now - _last_now) > 0.6:
		_of = score
		_begun = score.start if knows else 0.0
		_written = int(maxf(now - 4.0, _begun) * HOPS)
		_tape.fill(0)
		_recent.clear()
		_sums = Vector4.ZERO
		_own.clear()
	_now = now
	_last_now = now


func _put(row: int, hop: int, channel: int, value: float) -> void:
	_tape[(row * LONG + posmod(hop, LONG)) * 4 + channel] = int(clampf(value, 0.0, 1.0) * 255.0)


## Loudness, the same smoothed, and where a lane has a clip at all.
func _write() -> void:
	var score := Audio.score
	var knows: bool = score != null and score.until > score.start
	var last := int(score.until * HOPS) - 1 if knows else int(_now * HOPS)
	last = mini(last, int((_now + 27.0) * HOPS))
	var budget := 160
	while _written < last and budget > 0:
		_written += 1
		budget -= 1
		var hop := _written
		for row in ROWS:  # what was here a round ago
			var i := (row * LONG + posmod(hop + 60, LONG)) * 4
			for c in 4:
				_tape[i + c] = 0
		var loud := Vector4(-80, -80, -80, -80)
		var wide := Audio.wide
		if knows:
			var a := int((hop / HOPS - score.start) * Score.HOPS) - score.first
			for i in 2:
				if a + i >= 0 and a + i < score.tones.size():
					var t := score.tones[a + i]
					loud = Vector4(maxf(loud.x, t.x), maxf(loud.y, t.y), maxf(loud.z, t.z), maxf(loud.w, t.w))
			var m := int((hop / HOPS - score.start) * 10.0) - score.first_mood
			if m >= 0 and m < score.moods.size():
				wide = score.moods[m].x
		else:
			var b := Audio.bands
			loud = Vector4(maxf(b[2], b[8]), maxf(b[20], b[28]), maxf(b[36], b[44]), maxf(b[52], b[60])) * 34.0 + _peaks - Vector4.ONE * 34.0
		var now := Vector4.ZERO
		for c in 4:
			_peaks[c] = maxf(maxf(_peaks[c] - 0.012, loud[c]), -46.0)
			now[c] = pow(clampf((loud[c] - _peaks[c] + 34.0) / 34.0, 0.0, 1.0), 2.4)
			_put(0, hop, c, now[c])
		_recent.append(now)
		_sums += now
		if _recent.size() > 24:
			_sums -= _recent.pop_front()
		for c in 4:
			_put(1, hop - 12, c, _sums[c] / _recent.size())
		var total := (now.x * 0.4 + now.y * 0.3 + now.z * 0.2 + now.w * 0.1)
		var sides := clampf(total * wide * 1.9, 0.0, 1.0)
		_put(4, hop, 0, sides)
		_put(4, hop, 1, clampf(total * 1.15, 0.0, 1.0))
		_put(3, hop, 3, 1.0)
		for c: Array in [[now.x, 0.14, 2, 1], [now.y, 0.14, 2, 3], [now.w, 0.12, 3, 1], [sides, 0.16, 3, 2]]:
			if c[0] > c[1]:
				_mark(c[2], c[3], hop, 9, 11)


func _mark(row: int, channel: int, hop: int, before: int, after: int) -> void:
	for k in range(hop - before, hop + after + 1):
		_tape[(row * LONG + posmod(k, LONG)) * 4 + channel] = 255


# --- What moves it

func _breathe(dt: float) -> void:
	var much := 0.6 if gentle else 1.0
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.6 if Audio.tension * much > _hush else (0.12 if Audio.drop > 0.1 else 1.6))))
	_fall += dt
	_since += dt
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_look = (_look + 1) % COLOURS.size()
		_since = 0.0
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(5.0, 14.0, _fall)) if _fall < 14.0 else 0.0
	_rise += ((goal - _open) * (24.0 if goal > _open else 0.8) - _rise * (5.0 if goal > _open else 1.8)) * dt
	_open = clampf(_open + _rise * dt, 0.0, 1.35)
	_speed = lerpf(_speed, (1.0 if gentle else 1.7) * zoom, 1.0 - exp(-dt / 0.3))
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	_throb += dt
	if Audio.beat_count != _last_beat:
		_last_beat = Audio.beat_count
		_throb = 0.0
	if Audio.part != _part and _since > 24.0:
		_look = (_look + 1) % COLOURS.size()
		_since = 0.0
	_part = Audio.part
	for i in 5:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 1.8))
	if _said != Audio.title:
		_said = Audio.title
		_title.text = _said.left(52) if _said != "" else " "


## Records the steps, and finds the lane a hand wants to hear alone.
func _listen(dt: float) -> void:
	var s := Body.steps[0]
	if s.w > 0.0 and s.z < _trod and host.leading(self):
		var own := fposmod(_now * 7.31, 1.0)
		_own.append(Vector4(_now, YOU, s.w, own))
		if Audio.clock.confidence > 0.3:
			_own.append(Vector4(_now + LOOP * Audio.clock.period, YOU, s.w * 0.8, own))
	_trod = s.z if s.w > 0.0 else 99.0
	_own = _own.filter(func(n: Vector4) -> bool: return n.x > _now - 9.0)
	var wanted := -1
	for i in GpuSim.hands.size():
		var h := GpuSim.hands[i]
		if h.on > 0.0 and h.grab > 0.5 and host.leading(self):
			var from := (h.from as Vector3 - global_position).rotated(Vector3.UP, -_turn) - Vector3(0, Body.ground + 1.75, 0)
			var way := ((h.to as Vector3) - (h.from as Vector3)).normalized().rotated(Vector3.UP, -_turn)
			var at := from
			for k in 24:  # out to the wall in small steps
				at += way * 0.35
				if Vector2(at.x / 3.6, at.y / 2.05).length() > 1.0:
					break
			var lane := roundi(absf(atan2(at.x / 3.6, -at.y / 2.05)) / (TAU / 16.0))
			wanted = clampi(lane, 0, 8)
	for i in 9:
		_solo[i] = lerpf(_solo[i], 1.0 if i == wanted else 0.0, 1.0 - exp(-dt / (0.18 if i == wanted else 0.5)))


func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)


func _paint(_dt: float) -> void:
	var notes := PackedVector4Array()
	var gates := PackedVector4Array()
	var score := Audio.score
	var knows: bool = score != null and score.until > score.start
	if knows:
		for e in score.events:
			var left := e.x - _now
			if left > 27.0:
				break
			var lane: int = {Score.KICK: KICK, Score.THUMP: KICK, Score.SNARE: SNARE, Score.HAT: HATS}.get(int(e.y), -1)
			if int(e.y) == Score.DROP:
				if gates.size() < GATES:
					gates.append(Vector4(left, e.z, 0, 0))
			elif lane >= 0 and left > -5.0 and (lane != HATS or left < 13.0) and notes.size() < NOTES:
				notes.append(Vector4(left, lane, e.z, fposmod(e.x * 3.7, 1.0)))
				var hop := int(e.x * HOPS)
				var place: Array = [[2, 0], [2, 2], [3, 0]][{KICK: 0, SNARE: 1, HATS: 2}[lane]]
				if _tape[(place[0] * LONG + posmod(hop, LONG)) * 4 + place[1]] == 0 or _tape[(place[0] * LONG + posmod(hop + 13, LONG)) * 4 + place[1]] == 0:
					_mark(place[0], place[1], hop, 12, 14)
	else:  # nobody knows what is coming, but the beat goes on
		var beat := clampf(Audio.clock.period, 0.3, 1.0)
		var to_next := (1.0 - fposmod(Audio.clock.position, 1.0)) * beat
		for i in range(-8, 24):
			var n := floori(Audio.clock.position) + 1 + i
			notes.append(Vector4(to_next + i * beat, KICK, 0.7, 0.3))
			if posmod(n, 2) == 1:
				notes.append(Vector4(to_next + i * beat, SNARE, 0.6, 0.6))
			notes.append(Vector4(to_next + (i + 0.5) * beat, HATS, 0.5, 0.1))
	for n in _own:
		if notes.size() < NOTES and n.x - _now < 27.0:
			notes.append(Vector4(n.x - _now, YOU, n.z, n.w))
	notes.resize(NOTES)
	gates.resize(GATES)
	_picture.set_data(LONG, ROWS, false, Image.FORMAT_RGBA8, _tape)
	_texture.update(_picture)
	var length := Audio.length()
	var clock_ := Vector4(floorf(maxf(_now, 0.0) / 60.0), fposmod(maxf(_now, 0.0), 60.0), 60.0 / maxf(Audio.clock.period, 0.2), clampf(_now / length, 0.0, 1.0) if length > 1.0 else -1.0)
	for i in range(1, get_child_count()):
		var part := get_child(i) as Node3D
		part.rotation.y = _turn
		part.position = Vector3(0, Body.ground, 0)
	var screen := get_child(5) as Node3D
	screen.basis = Basis(Vector3.UP, _turn) * Basis(Vector3.RIGHT, -0.75)
	screen.position = Vector3(0, Body.ground + 0.40, 0) + Vector3(0, 0, -1.42).rotated(Vector3.UP, _turn)
	var name_ := get_child(get_child_count() - 1) as Node3D
	name_.basis = Basis(Vector3.UP, _turn) * Basis(Vector3.RIGHT, -0.30)
	name_.position = Vector3(0, Body.ground + 0.535, 0) + Vector3(0, 0, -1.50).rotated(Vector3.UP, _turn)
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	for i in range(6, get_child_count() - 1):  # the names stand upright on their lanes
		var lane: float = get_child(i).get_meta("lane")
		_mat(get_child(i)).set_shader_parameter("side", signf(lane))
	for m in mats:
		for p: Array in [["notes", notes], ["gates", gates], ["steps", steps], ["solo", _solo], ["ca", _tints[0]], ["cb", _tints[1]], ["cc", _tints[2]], ["head", _tints[3]], ["night", _tints[4]],
				["tape_now", fposmod(_now * HOPS / LONG, 1.0)], ["speed", _speed], ["beat_now", fposmod(Audio.clock.position, 1024.0)], ["period", clampf(Audio.clock.period, 0.25, 1.2)],
				["hush", _hush], ["open", _open], ["joy", _joy], ["throb", _throb], ["clock", _time], ["times", clock_], ["sure", Audio.clock.confidence]]:
			m.set_shader_parameter(p[0], p[1])
