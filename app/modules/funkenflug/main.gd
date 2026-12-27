extends Visual
## A story in five chapters: a spark falls into the water, crystals grow, a tunnel closes, a
## heart beats and bursts into stars. With a drop if one is near: the story hurries or waits for it.
## The burning heart stays for most of a minute, and the crystals around it dance. A grip pulls it
## closer or pushes it away, and a pinch feeds it: with enough of that it bursts at once.

const CHAPTERS := [0.0, SPLASH, 11.5, 19.0, BURST]  # spark, crystals, geode, heart, stars
const STORY := 29.0  # seconds
const SPLASH := 5.2  # the spark sinks
const LIT := 25.0  # the heart burns and could burst
const BURST := 26.0
const STAY := 50.0  # seconds the heart burns, unless a drop comes
const FEED := 5.0  # seconds of light from a hand until it has had enough
const AGAIN := 3.2  # told once more it begins here, shortly before the spark falls
const TUBE := 3.4  # radius of the geode
const MOODS := [[Color(0.30, 0.55, 1.0), Color(0.85, 0.92, 1.0)], [Color(0.05, 0.75, 0.80), Color(1.0, 0.62, 0.15)],
	[Color(0.35, 0.16, 1.0), Color(1.0, 0.16, 0.50)], [Color(0.55, 0.05, 0.35), Color(1.0, 0.36, 0.08)], [Color(0.35, 0.55, 1.0), Color(1.0, 0.70, 0.40)]]
var _story := float(OS.get_environment("KR_STORY"))  # seconds into it
var _told := 0  # how often it has come to its end
var _pace := 1.0  # how fast it is told
var _fallen := Audio.drop
var _burnt := 0.0  # seconds the heart has burned
var _fed := 0.0  # 0 to 1
var _holder := -1  # the hand that holds the heart
var _palm := Vector3.ZERO
var _near := 0.0  # how far it has pulled it, in metres of the hand
var _nears := 0.0
var _tight := 0.0  # how far the heart draws together before a drop
var _force := 0.0  # a drop has thrown the spark into the water
var _travel := 0.0
var _beats := Vector2(9.0, 9.0)  # seconds since the last two
var _counted := Audio.beat_count
var _leap := 0.0  # how much the crystals follow them
var _fall := 0.0  # how far the seeds of light have drifted
var _trail := PackedVector4Array()
var _title: Label3D
var _title_time := 0.0


func build() -> void:
	room = true
	sharpness = 0.55
	tells = true
	mesh(ball(40.0), "story")
	# One title at the very beginning, none between the chapters.
	_title = Label3D.new()
	_title.text = title.to_upper()
	_title.font = Look.now.title
	_title.font_size = 80
	_title.pixel_size = 0.0022
	_title.outline_size = 0
	_title.no_depth_test = true
	_title.render_priority = 5
	_title.position = Vector3(0, -0.62, -2.7)
	_title.rotation.x = -0.22
	_title.visible = false
	add_child(_title)


func light() -> void:
	mats[0].set_shader_parameter("rays", rays)
	mats[0].set_shader_parameter("bounces", [2, 3, 5][level])


func ended() -> bool:
	return _told > 0


static func _ease(from: float, to: float, t: float) -> float:
	return smoothstep(from, to, t)


## Where the spark waits before it falls.
static func _hover(t: float) -> Vector3:
	var p := Vector3(0.55 * sin(t * 1.1), 0.22 + 0.16 * sin(t * 1.7), -2.2 + 0.3 * cos(t * 0.9))
	return p.lerp(Vector3(0, 0.3, -2.6), _ease(3.0, 4.3, t))


func _heart_is_there() -> bool:
	return _story >= 21.0 and _story < BURST


func _aims_at_heart(hand: int, wide: float) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0 or not host.leading(self):
		return false
	var way := ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()
	return way.angle_to(Vector3(0, 0.25, -7.0) - (GpuSim.hands[hand].from as Vector3) + global_position) < wide


func catch(hand: int) -> bool:
	if _holder >= 0 or not _heart_is_there() or not _aims_at_heart(hand, 0.6):
		return false
	_holder = hand
	_palm = GpuSim.hands[hand].from
	return true


func holding(hand: int) -> bool:
	return _holder == hand


func _handle(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var goal := 0.0
	if _holder >= 0:
		if not host.grips[_holder] or GpuSim.hands[_holder].on == 0.0 or not _heart_is_there():
			host.plopped.emit(_holder)
			_holder = -1
		else:
			goal = clampf((GpuSim.hands[_holder].from as Vector3).z - _palm.z, -0.35, 0.40)
	_nears = (_nears + (goal - _near) * (60.0 if _holder >= 0 else 16.0) * dt) * exp(-dt * (12.0 if _holder >= 0 else 2.6))
	_near += _nears * dt
	var feeds := 0.0
	for i in 2:
		if _story >= LIT and _story < BURST and GpuSim.hands.size() > i and GpuSim.hands[i].grab > 0.5 and _aims_at_heart(i, 0.7):
			feeds += 1.0
	_fed = clampf(_fed + dt * (feeds / FEED if feeds > 0.0 else -0.08), 0.0, 1.0) if _story < BURST else maxf(_fed - dt, 0.0)


## How fast the story has to be told for a drop in `fall` seconds to be answered, 0 if it cannot be:
## best by the burst of the heart, which burns until then, else by the spark that falls into the
## water. If the drop is late, that one falls ever so slowly.
func _towards(fall: float) -> float:
	if fall > 40.0:
		return 0.0
	if _story >= LIT and _story < BURST:
		return 1.0
	var rest := fposmod(BURST - _story, STORY - AGAIN)
	if rest <= fall * 1.6:
		return maxf(rest / fall, 1.0)
	rest = SPLASH - _story + (0.0 if _story < SPLASH else STORY - AGAIN)
	if rest >= fall * 0.6 and rest <= fall * 1.6:
		return rest / fall
	var before := maxf(rest - SPLASH + 3.0, 0.0)
	if rest < fall * 0.6 and fall - before / 0.6 < 12.0:
		return 0.6 if before > 0.0 else rest / fall
	return 0.0


## Tells the _story. It runs a little faster or slower, so that every chapter begins on a beat.
func step(delta: float) -> void:
	var clock := Audio.clock
	var next := STORY
	for start: float in CHAPTERS:
		if start > _story + 0.001:
			next = start
			break
	var rate := 1.0
	var rest := next - _story
	if clock.confidence > 0.35 and rest > 0.02:
		var first := (1.0 - fposmod(clock.position, 1.0)) * clock.period
		var real := first + maxf(roundf((rest - first) / clock.period), 0.0) * clock.period
		rate = clampf(rest / maxf(real, 0.02), 0.8, 1.25)
	var fall := Audio.score.coming(Score.DROP, clock.time + Audio.offset)
	var towards := _towards(fall)
	peaks = towards > 0.0
	_pace = lerpf(_pace, towards if peaks else rate, 1.0 - exp(-delta / 0.4))
	# The title comes after the blend, and the spark must not fall before it is gone.
	var then := _story + delta * _pace * (0.3 if host.blending() and _title_time == 0.0 else 1.0)
	if Audio.drop > _fallen + 0.05:
		if _story >= LIT and _story < BURST:
			then = BURST
		elif absf(_story - SPLASH) < 0.3:
			_force = 0.5 if gentle else 1.0
	if _story >= LIT and _story < BURST:
		_burnt += delta
		if _fed >= 1.0:
			then = BURST
		elif then < BURST and (fall > BURST - _story if fall < 40.0 else _burnt < STAY):
			then = _story
	else:
		_burnt = 0.0
	_fallen = Audio.drop
	_story = then
	_handle(delta)
	_tight = lerpf(_tight, Audio.tension * (0.5 if gentle else 1.0), 1.0 - exp(-delta / 0.25))
	if _story >= STORY:
		_story += AGAIN - STORY
		_told += 1
		_force = 0.0
		_travel = 0.0
	var t := _story
	var begun := t - (AGAIN if _told > 0 else 0.0)
	var at := 0
	for i in CHAPTERS.size():
		if t >= CHAPTERS[i]:
			at = i
	# The world: flat water, rolled into a tube, widened into a hall.
	var roll := _ease(11.5, 15.0, t)
	var radius := 1.0 / lerpf(1.0 / 200.0, 1.0 / TUBE, roll * roll * (3.0 - 2.0 * roll) if roll < 1.0 else 1.0)
	var closed := _ease(13.0, 15.0, t)
	var down := lerpf(1.6, TUBE, _ease(12.5, 15.0, t))
	var hall := _ease(19.0, 22.0, t)
	if t >= 15.0:
		radius = lerpf(TUBE, 10.0, hall)
		down = radius
	var places := 20.0 if t >= 15.0 else TAU * radius / (TAU * TUBE / 20.0)
	var long := TAU * radius / places if t >= 15.0 else TAU * TUBE / 20.0
	_travel += delta / long * lerpf(0.35 * _ease(5.2, 9.0, t), 4.0, _ease(13.0, 16.0, t)) * (1.0 - 0.86 * _ease(18.5, 21.5, t)) * lerpf(1.0, Audio.surge, 0.35)
	# The spark: it hovers, falls, rises again, flies ahead, enters the heart.
	var p := _hover(t)
	p.y -= 1.9 * pow(clampf((t - 4.3) / 0.9, 0.0, 1.0), 2.0)
	var bright := _ease(0.0, 1.2, t) * (1.0 + 0.8 * _tight)
	var ember := 1.0  # the seeds of light glow like embers wherever the story is dark
	var seeds := 0.6 * _ease(0.0, 2.5, t) * (1.0 - _ease(6.5, 10.0, t))
	if t >= SPLASH:
		var up := _ease(6.0, 9.0, t)
		p = Vector3(0.5 * sin(t * 0.8) * up, lerpf(-1.75, 0.15, up), lerpf(-2.6, -4.2, up))
		bright = lerpf(0.35 + 1.4 * _force, 1.15, _ease(5.8, 8.0, t))
		var ahead := _ease(12.0, 16.0, t) * (1.0 - _ease(18.5, 21.0, t))
		p += Vector3(0.95 * sin(t * 1.9), 0.75 * cos(t * 1.4), -3.4 - 0.9 * Audio.beat) * ahead
	var far := lerpf(27.0, 7.0, _ease(19.0, 22.5, t)) * pow(2.0, clampf(-_near * 3.0, -1.0, 0.9))
	var centre := Vector3(0, 0.25, -far)
	if t >= 21.0:
		p = p.lerp(centre, _ease(21.0, 23.4, t))
		bright *= 1.0 - _ease(23.2, 23.8, t)
	var lit := _ease(23.2, 25.0, t)
	var burst := _ease(BURST, BURST + 2.4, t)
	var size := 2.1 * (1.0 + 0.08 * Audio.beat * lit + 0.16 * smoothstep(0.0, 40.0, _burnt) + 0.30 * _fed) * (1.0 - 0.4 * _tight) + 24.0 * burst
	if t >= BURST:  # one of the stars is the next spark
		p = Vector3(0.6, 2.2, -4.5).lerp(_hover(AGAIN), _ease(26.8, STORY, t))
		bright = _ease(26.8, 28.6, t)
		ember = _ease(28.0, STORY, t)
		seeds = _ease(26.0, 27.4, t) * lerpf(1.0, 0.6, ember)
	_beats += Vector2(delta, delta)
	if Audio.beat_count != _counted:
		_counted = Audio.beat_count
		_beats = Vector2(0.0, _beats.x)
	# Without a beat they stand still at their full height.
	var leap := smoothstep(0.08, 0.3, Audio.energy) * (0.5 if gentle else 1.0) if _beats.x < 1.3 else 0.0
	_leap = lerpf(_leap, leap, 1.0 - exp(-delta / (0.5 if leap > _leap else 1.2)))
	_fall += delta * lerpf(0.16, -0.20, ember)  # stars sink, embers rise
	# A hand with a pulled trigger lures it.
	for l in host.lamps:
		if l.w > 0.02:
			p = p.lerp(Vector3(l.x, l.y, l.z) * maxf(p.length(), 1.2), l.w * 0.75)
	if _trail.is_empty() or Vector3(_trail[0].x, _trail[0].y, _trail[0].z).distance_to(p) > 1.5:
		_trail.resize(12)
		_trail.fill(Vector4(p.x, p.y, p.z, 0.0))
	for i in range(11, 0, -1):  # every point runs after the one before it
		_trail[i] = _trail[i].lerp(_trail[i - 1], 1.0 - exp(-delta * 16.0))
	_trail[0] = Vector4(p.x, p.y, p.z, bright)
	var mood := func(which: int) -> Vector3:
		var now: Color = MOODS[at][which]
		var before: Color = MOODS[posmod(at - 1, 5)][which]
		var c := before.lerp(now, _ease(0.0, 2.0, t - CHAPTERS[at] if at > 0 else begun) if at > 0 or _told > 0 else 1.0)
		return Vector3(c.r, c.g, c.b)
	for v: Array in [["radius", radius], ["down", down], ["lot", TAU * radius / places], ["around", roundf(places)], ["closed", closed],
			["grow", 0.0 if t < SPLASH else (t - SPLASH) * (1.7 + 4.0 * _force) + pow(maxf(t - 7.5, 0.0), 2.0) * 1.2 + 200.0 * closed], ["tall", 1.0 - _ease(26.6, 28.8, t)],
			["ground", _ease(0.0, 2.0, begun) * (1.0 - _ease(27.0, 28.9, t))], ["travel", _travel], ["long_lot", long], ["ripple", t - SPLASH if t >= SPLASH and t < 15.0 else -1.0],
			["spark", _trail[0]], ["trail", _trail], ["heart", Vector4(far, size, lit, burst)], ["tight", _tight], ["stars", seeds],
			["ember", ember], ["fall", _fall], ["beats", _beats], ["sink", 2.6 / clampf(clock.period if clock.confidence > 0.35 else 0.5, 0.33, 0.9)], ["leap", _leap], ["cool", mood.call(0)], ["warm", mood.call(1)]]:
		mats[0].set_shader_parameter(v[0], v[1])
	# Text cannot crumble like the visuals do, so it waits for the blend to end.
	if not host.blending():
		_title_time += delta
	if is_instance_valid(_title):
		var show := _ease(0.2, 1.2, _title_time) * (1.0 - _ease(2.3, 3.3, _title_time)) * (0.0 if host.blending() else 1.0)
		_title.modulate = Color(1, 1, 1, 0.8 * show)
		_title.visible = show > 0.01
