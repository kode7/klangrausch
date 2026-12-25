class_name BeatClock
extends RefCounted
## Counts along with the music: finds the tempo in the last eight seconds and predicts
## the next beat, so motion lands on it instead of trailing behind a detected kick.

const HOPS := 100.0  # envelope values per second
const KEEP := 800
const ATTACK := 0.007  # the envelope shows a kick this much after it starts

var position := 0.0  # beats so far; whole numbers are beats
var confidence := 0.0  # 0 no clear beat, 1 steady
var period := 0.5  # seconds per beat
var lead := 0.0  # seconds; positive moves everything earlier
var threaded := true

var _env := PackedFloat32Array()
var _hops := 0
var _low1 := 0.0
var _low2 := 0.0
var _sum := 0.0
var _filled := 0
var _peak := 1e-6
var _last_log := 0.0
var _heard := 0.0  # seconds of audio received
var _time := 0.0  # the same, but running smoothly between chunks
var _next_job := 0.0
var _task := -1
var _result := {}
var _origin := 0.0  # audio time of one beat
var _found := false
var _misses := 0


func feed(samples: PackedFloat32Array, rate: float) -> void:
	var k := 1.0 - exp(-TAU * 130.0 / rate)
	var hop := int(rate / HOPS)
	var low1 := _low1
	var low2 := _low2
	var sum := _sum
	var filled := _filled
	for s in samples:
		low1 += (s - low1) * k
		low2 += (low1 - low2) * k
		sum += low2 * low2
		filled += 1
		if filled == hop:
			_push(sum / hop)
			sum = 0.0
			filled = 0
	if not is_finite(low1 + low2 + sum):  # a broken sample must not stay in the filter
		low1 = 0.0
		low2 = 0.0
		sum = 0.0
		_peak = 1e-6
		_last_log = 0.0
		_env.clear()
	_low1 = low1
	_low2 = low2
	_sum = sum
	_filled = filled
	_heard += samples.size() / rate


func _push(power: float) -> void:
	_peak = maxf(_peak * 0.9985, maxf(power, 1e-7))
	var now := log(power / _peak + 0.02)
	_env.append(maxf(now - _last_log, 0.0))
	_last_log = lerpf(_last_log, now, 0.6)
	_hops += 1
	if _env.size() > KEEP + 200:
		_env = _env.slice(_env.size() - KEEP)


func advance(delta: float) -> void:
	_time += delta
	var off := _heard - _time
	_time = _heard if absf(off) > 0.25 else _time + off * minf(delta * 3.0, 1.0)
	_next_job -= delta
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish()
	if _task < 0 and _next_job <= 0.0 and _env.size() >= 300:
		_next_job = 0.5
		var part := _env.slice(maxi(_env.size() - KEEP, 0))
		var job := _analyse.bind(part, _hops, period * HOPS if _found else 0.0)
		if threaded:
			_task = WorkerThreadPool.add_task(job)
		else:
			job.call()
			_apply()
	# Follow the measured grid by running a little faster or slower, never backwards.
	var step := delta / period
	if _found:
		var goal := (_time + lead + ATTACK - _origin) / period
		var err := wrapf(goal - position - step, -0.5, 0.5)
		step += clampf(err * minf(delta * 6.0, 1.0), -step * 0.6, step * 1.5)
	position += step


func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_apply()


func reset() -> void:
	finish()
	_env.clear()
	_found = false
	confidence = 0.0


func _apply() -> void:
	var sure: float = _result.sure
	confidence = lerpf(confidence, sure, 0.45)
	if sure < 0.2:
		return  # a breakdown: keep counting at the old tempo
	# A different tempo must be seen three times in a row before it replaces the old one.
	if _found and confidence > 0.35 and absf(_result.period / HOPS / period - 1.0) > 0.04 and _misses < 2:
		_misses += 1
		return
	_misses = 0
	_found = true
	period = _result.period / HOPS
	_origin = _result.beat / HOPS


## Runs on a worker thread; touches nothing but its arguments and _result.
func _analyse(env: PackedFloat32Array, end: int, old: float) -> void:
	var n := env.size()
	var x := PackedFloat32Array()
	x.resize(n)
	var mean := 0.0
	for v in env:
		mean += v / n
	for i in n:
		x[i] = env[i] * 0.5 + 0.25 * (env[maxi(i - 1, 0)] + env[mini(i + 1, n - 1)]) - mean
	var lags := mini(402, n - 100)
	var r := PackedFloat32Array()
	r.resize(lags)
	for lag in range(30, lags):
		var s := 0.0
		for i in range(lag, n):
			s += x[i] * x[i - lag]
		r[lag] = s / (n - lag)
	var rate := func(p: float) -> float:
		var s := 0.0
		var w := 0.0
		for k in range(1, 5):
			var at := p * k
			if at + 1.0 < lags:
				s += lerpf(r[int(at)], r[int(at) + 1], at - floorf(at))
				w += 1.0
		var octave := log(p / 50.0) / log(2.0)  # people tap near 120 BPM
		return s / maxf(w, 1.0) * exp(-0.5 * pow(octave / 0.7, 2.0))
	var best := 50.0
	var top := -1.0
	var p := 33.0
	while p <= 100.0:
		var v: float = rate.call(p)
		if v > top:
			top = v
			best = p
		p += 0.2
	if old > 0.0:
		var near := old
		var near_top := -1.0
		for i in range(-10, 11):
			var v: float = rate.call(old * (1.0 + i * 0.002))
			if v > near_top:
				near_top = v
				near = old * (1.0 + i * 0.002)
		if near_top > top * 0.8:
			best = near
	var off := 0.0
	var hit := -1e9
	var o := 0.0
	while o < best:
		var s := 0.0
		var at := n - 1 - o
		var w := 1.0
		while at >= 1.0:
			var i := int(at)
			s += w * lerpf(x[i], x[mini(i + 1, n - 1)], at - i)
			at -= best
			w *= 0.93
		if s > hit:
			hit = s
			off = o
		o += 0.5
	# How much of all attack sits on the grid, compared with chance.
	var on := 0.0
	var all := 1e-6
	for i in n:
		all += env[i]
		if absf(wrapf(n - 1 - off - i, -best * 0.5, best * 0.5)) <= 4.0:
			on += env[i]
	var chance := 9.0 / best
	_result = {"period": best, "beat": end - 1 - off,
		"sure": clampf((on / all - chance) / (1.0 - chance) * 2.2, 0.0, 1.0) if mean > 0.003 else 0.0}
