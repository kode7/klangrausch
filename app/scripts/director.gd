class_name Director
extends RefCounted
## Finds the moment for the next visual. The music decides, the clock only says from when on: a new
## picture stands when a drop falls, or comes with a new phrase. Nothing changes while a drop rings
## out, or while hands hold on to something.

enum Wish { NONE, MAYBE, SOON, NOW }  # MAYBE: only for a drop; NOW: whatever the music does
const PACES: Array[float] = [30.0, 60.0, 120.0, 240.0]  # seconds to choose from
const SOONEST := 25.0
const SIGHT := 14.0  # a drop this near is worth waiting for
const RINGS := 7.0  # seconds it takes to die away
const PATIENCE := 6.0  # without a beat there is no phrase to wait for
const PHRASE := 32.0  # beats
const STEADY := 0.35  # below that the beat is only a guess
const HANDS := 90.0  # seconds that hands can put it off by holding something
const DANCE := 20.0  # and by merely moving; who dances never stops
const ENOUGH := 40.0  # where one drop follows the other, not even a visual made for them stays longer
const BUSY := 4.5  # strokes per second from which music drives; measured with 30 tracks from nine genres

var pace := 60.0
var lands := 0.0  # seconds until the new one has to stand, 0 if nothing is coming
var why := ""  # for the log
var _late := 0.0  # seconds the next one has been waited for
var _held := 0.0  # seconds that hands have put it off
var _drop := 0.0
var _since := INF  # seconds since the last drop
var _from := 0.0  # the beat that phrases are counted from
var _phrase := 0
var _part := 0


## What the clock says after so many seconds with the same visual.
func wish(seconds: float) -> Wish:
	if seconds > pace:
		return Wish.SOON
	return Wish.MAYBE if seconds > maxf(SOONEST, pace * 0.4) else Wish.NONE


## Once a frame: is this the moment?
func due(visuals: Visuals, want: Wish, delta: float) -> bool:
	var turned := _listen(delta)
	lands = 0.0
	_late = _late + delta if want >= Wish.SOON else 0.0
	if _late == 0.0:
		_held = 0.0
	if want == Wish.NONE:
		return false
	if _held < (HANDS if visuals.gripped() else DANCE if Body.busy() else 0.0):
		_held += delta
		return false
	if want == Wish.NOW:
		why = "neuer Titel"
		return true
	var wait := Audio.score.coming(Score.DROP, Audio.clock.time + Audio.offset)
	if wait < SIGHT:
		var blend := Visuals.blend_time()
		if wait > blend or wait < blend * 0.6 or (visuals.peaks() and _late < ENOUGH):
			return false
		lands = wait
		why = "Drop in %.1f s" % wait
		return true
	if want == Wish.MAYBE or _since < RINGS:
		return false
	why = "neue Phrase" if turned else "kein Takt"
	return turned or (Audio.clock.confidence <= STEADY and _late > PATIENCE)


## Keeps count of drops and phrases. True when a new phrase or part begins.
func _listen(delta: float) -> bool:
	_since += delta
	if Audio.drop > _drop + 0.05:
		_since = 0.0
		_from = roundf(Audio.clock.position)
	_drop = Audio.drop
	var page := Audio.part > _part
	_part = Audio.part
	if page:
		_from = roundf(Audio.clock.position)
	var before := _phrase
	_phrase = floori((Audio.clock.position - _from) / PHRASE)
	return page or (_phrase != before and Audio.clock.confidence > STEADY)


## How the next seconds sound: Tour.DRIVING, Tour.CALM, or nothing if too little is known of them.
static func sound() -> String:
	var score := Audio.score
	var from := Audio.clock.time + Audio.offset + 2.0
	var to := minf(from + 15.0, score.until)
	if to - from < 6.0:  # a station: then what was just heard has to do
		from = to - 8.0
	if from < score.start or score.until <= 0.0:
		return ""
	var strokes := score.struck(from, to).filter(func(e: Vector3) -> bool: return e.y <= Score.HAT).size()
	return Tour.DRIVING if strokes / (to - from) > BUSY else Tour.CALM
