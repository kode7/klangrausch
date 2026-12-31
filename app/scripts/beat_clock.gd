class_name BeatClock
extends RefCounted
## Counts along with the music: finds the tempo in the eight seconds around now and predicts
## the next beat, so motion lands on it instead of trailing behind a detected kick. If the
## score does not reach that far ahead, the last eight seconds have to do.

const HOPS := 100.0  # envelope values per second
const KEEP := 800
const ATTACK := 0.007  # the envelope shows a kick this much after it starts
const STEADY := 6  # that many results in a row that agree are worth as much as a clear beat

var position := 0.0  # beats so far; whole numbers are beats
var confidence := 0.0  # 0 no clear beat, 1 steady
var period := 0.5  # seconds per beat
var lead := 0.0  # seconds; positive moves everything earlier
var threaded := true

var time := 0.0  # the place in the track that is being heard, running smoothly
var _next_job := 0.0
var _task := -1
var _result := {}
var _start := 0.0  # where the score begins that is being worked on
var _origin := 0.0  # place of one beat in the track
var _found := false
var _misses := 0
var _last := {}
var _agreed := 0
var _drums := false


## `heard` is the place in the track that is being heard; it may move in steps.
func advance(delta: float, heard: float, score: Score) -> void:
	time += delta
	var off := heard - time
	time = heard if absf(off) > 0.25 else time + off * minf(delta * 3.0, 1.0)
	_next_job -= delta
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish()
	if _task < 0 and _next_job <= 0.0:
		var now := int((time - score.start) * HOPS)
		var to := mini(score.first + score.low.size(), now + KEEP / 2)
		var from := maxi(to - KEEP, score.first)
		if to - from >= 300:
			_next_job = 0.5
			_start = score.start
			_drums = score.struck(time - 4.0, time + 4.0).filter(func(e: Vector3) -> bool:
				return int(e.y) in [Score.KICK, Score.SNARE, Score.THUMP]).size() >= 4 and score.is_deep(time - 4.0, time + 4.0)
			var job := _analyse.bind(score.low.slice(from - score.first, to - score.first), score.snap.slice(from - score.first, to - score.first),
				from, clampi(now - from, 0, to - from - 1), period * HOPS if _found else 0.0)
			if threaded:
				_task = WorkerThreadPool.add_task(job, true)  # first in line, see Score
			else:
				job.call()
				_apply()
	# Follow the measured grid by running a little faster or slower, never backwards.
	var step := delta / period
	if _found:
		var goal := (time + lead + ATTACK - _origin) / period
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
	_found = false
	_last = {}
	_agreed = 0
	_next_job = 0.0
	confidence = 0.0


func _apply() -> void:
	# A rolling bass hides the beat among its strokes. But whoever finds the same tempo at the
	# same place again and again is right, unless nothing is being struck at all.
	var apart := 1.0
	if _last:
		apart = maxf(absf(_result.period / _last.period - 1.0) * 5.0, absf(wrapf((_result.beat - _last.beat) / _result.period, -0.5, 0.5)))
	_agreed = mini(_agreed + 1, STEADY) if _drums and apart < 0.1 else 0
	_last = _result
	var sure := maxf(_result.sure, 0.6 * smoothstep(2.0, STEADY, _agreed))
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
	_origin = _start + _result.beat / HOPS


## How suddenly the lows get louder, for each hop.
static func attacks(power: PackedFloat32Array) -> PackedFloat32Array:
	var env := PackedFloat32Array()
	env.resize(power.size())
	var peak := 1e-7
	for i in mini(200, power.size()):
		peak = maxf(peak, power[i])
	var last := 0.0
	for i in power.size():
		peak = maxf(peak * 0.9985, maxf(power[i], 1e-7))
		var now := log(power[i] / peak + 0.02)
		env[i] = maxf(now - last, 0.0) if i > 0 else 0.0
		last = lerpf(last, now, 0.6) if i > 0 else now
	return env


## Runs on a worker thread; touches nothing but its arguments and _result. `begin` is the hop
## of the first value, `now` the one that is being heard: there the grid has to fit best.
func _analyse(power: PackedFloat32Array, snap: PackedFloat32Array, begin: int, now: int, old: float) -> void:
	var env := attacks(power)
	var snares := attacks(snap)
	var n := env.size()
	for i in n:
		env[i] += maxf(snares[i] - 0.7, 0.0) * 0.5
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
	var weighed := PackedFloat32Array()
	weighed.resize(n)
	for i in n:
		weighed[i] = x[i] * pow(0.93, absf(i - now) / best)
	var beat := 0.0
	var hit := -1e9
	var o := 0.0
	while o < best:
		var s := 0.0
		var at := fposmod(now - o, best)
		while at < n - 1.0:
			var i := int(at)
			s += lerpf(weighed[i], weighed[i + 1], at - i)
			at += best
		if s > hit:
			hit = s
			beat = now - o
		o += 0.5
	# How much of all attack sits on the grid, compared with chance.
	var on := 0.0
	var all := 1e-6
	for i in n:
		all += env[i]
		if absf(wrapf(beat - i, -best * 0.5, best * 0.5)) <= 4.0:
			on += env[i]
	var chance := 9.0 / best
	_result = {"period": best, "beat": begin + beat,
		"sure": clampf((on / all - chance) / (1.0 - chance) * 2.2, 0.0, 1.0) if mean > 0.003 else 0.0}
