class_name Gestures
extends RefCounted
## Reads bare hands: pinches, a fist, a double clap. Knows nothing of the headset; main.gd
## feeds it joints once a frame and asks what is going on.
## A palm turned to the face with thumb and index finger belongs to the headset (left: SteamVR's
## menu, right: probably that of the Quest), and an app cannot switch that off. So this one pinch never
## begins while a palm faces the head. All others may: most people look at their fingers.

const NAMES := {"index": "Daumen und Zeigefinger", "middle": "Daumen und Mittelfinger", "ring": "Daumen und Ringfinger",
	"pinky": "Daumen und kleiner Finger", "fist": "Faust", "clap": "Zweimal klatschen", "": "Aus"}
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const ACTIONS: Array[Array] = [["trigger", "Auswählen, Licht"], ["grab", "Greifen"], ["menu", "Menü (kurz halten)"], ["next", "Nächstes Visual"],
	["back", "Voriges Visual (kurz halten)"]]

# In lengths of the hand, wrist to middle knuckle: about nine centimetres.
# Measured on a Quest 3 through Steam Link: pinches 0.18 to 0.27, relaxed hands 0.45 and more,
# fists 0.35 to 0.70.
const TOUCH := 0.28  # thumb and fingertip meet
const PART := 0.42  # and let go
const CLEAR := 0.06  # by so much the next finger is farther off, or it is no pinch but a loose fist
# With the hand open the middle finger often only seems to stop short of the thumb, at 0.29 to 0.34, and
# its neighbour comes along. No fist looks like that, so there it may be less exact.
const SPREAD := 0.80  # how far the fingertips are from the palm then, on average
const NEARLY := 0.35
const CURLED := 0.72  # fingertips on average this near the middle of the palm make a fist
const STRAIGHT := 0.90  # but not with one of them stretched
const OUTSIDE := 0.70
const OPENED := 0.98
const STEADY := 0.05  # seconds a shape has to last before it counts
const FACING := 0.7
const HELD: Array[String] = ["menu", "back"]  # these want to be held for a moment
const OPEN := 1.05  # the same distance with fingers stretched, and in a fist: measured in the headset
const SHUT := 0.42
const FAN := Vector2(1.1, 2.1)  # from index to little fingertip, in widths of the knuckles
const TAPPED := 0.36  # near enough for a click when the headset sees a pinch too
const LIFTED := 0.09  # fingers apart again by this much end it
const HOLD := 0.38
# Metres, and metres per second.
const CLAP_NEAR := 0.18  # the cameras rarely see clapping palms nearer than 0.16
const CLAP_APART := 0.05  # farther than at the last clap
const CLAP_LOST := 0.30
const CLAP_SPEED := 1.0
# Two quick claps and then silence mean something. Who claps along goes on, and that belongs to the music.
const CLAP_PAIR := 0.75  # seconds between the two at most
const CLAP_REST := Vector2(0.75, 1.3)  # the silence: at least, and in lengths of a beat
const CLAP_ROW := 2.5  # beats of silence after which claps are a new row; the cameras miss some
const LEAP := 7.0  # faster than any hand: the cameras found it somewhere else

var uses := {"trigger": "index", "grab": "fist", "menu": "middle", "next": "clap", "back": "pinky"}
var bare: Array[bool] = [false, false]
var tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # of the index fingers
var shape: Array[String] = ["", ""]
var facing: Array[float] = [0.0, 0.0]  # 1: the palm looks at the head
var gap: Array[float] = [1.0, 1.0]  # from the thumb to the index finger, in lengths of the hand
var tap: Array[bool] = [false, false]  # a pinch as a click, see _click
var curl: Array[float] = [0.0, 0.0]  # 0: fingers stretched, 1: a fist, and everything between
var fan: Array[float] = [0.0, 0.0]  # 0: stretched fingers side by side, 1: spread wide
var spots: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where the shape is: between the fingers, or in the fist
var claps := 0

var _age: Array[float] = [0.0, 0.0]
var _low_gap: Array[float] = [1.0, 1.0]  # the nearest they came during this click
var _apart_for: Array[float] = [0.0, 0.0]
var _void: Array[bool] = [false, false]  # began while facing the head: counts for nothing until let go
var _coming: Array[String] = ["", ""]
var _coming_for: Array[float] = [0.0, 0.0]
var _told := {}  # shape and hand that has already done its single deed
var _fired := {}
var _palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _apart := -1.0  # between the palms, -1 when not both are seen
var _rush := 0.0  # how fast they came together lately
var _armed := true
var _low := 0.0  # how near they came
var _last_clap := 10.0
var _row := 0  # claps in a row
var _gap := 0.0  # between its first two


## The joints of one hand, or {} when it is not seen as a bare hand: wrist, palm, thumb (tip),
## tips and knuckles from the index to the little finger.
func feed(i: int, hand: Dictionary, head: Vector3, delta: float) -> void:
	bare[i] = not hand.is_empty()
	if not bare[i]:
		shape[i] = ""
		tap[i] = false
		_coming[i] = ""
		_told.erase(i)
		return
	_palms[i] = hand.palm
	tips[i] = hand.tips[0]
	_measure(i, hand, 1.0 - exp(-delta * 14.0))
	facing[i] = outward(i, hand).dot((head - (hand.palm as Vector3)).normalized())
	_click(i, hand, delta)
	var now := _look(i, hand)
	if now != _coming[i]:
		_coming[i] = now
		_coming_for[i] = 0.0
	_coming_for[i] += delta
	_age[i] += delta
	if now != shape[i] and _coming_for[i] >= STEADY:
		shape[i] = now
		_age[i] = 0.0
		_void[i] = now == "index" and facing[i] > FACING
		_told.erase(i)
	var finger := FINGERS.find(shape[i])
	spots[i] = ((hand.thumb as Vector3) + (hand.tips[finger] as Vector3)) * 0.5 if finger >= 0 else (hand.palm as Vector3)


## How far the fingers are closed and spread, for visuals that follow them all the way.
func _measure(i: int, hand: Dictionary, k: float) -> void:
	var size := clampf((hand.wrist as Vector3).distance_to(hand.knuckles[1]), 0.06, 0.13)
	var reach := 0.0
	for tip: Vector3 in hand.tips:
		reach += tip.distance_to(hand.palm) * 0.25 / size
	var wide := maxf((hand.knuckles[0] as Vector3).distance_to(hand.knuckles[3]), 0.03)
	var apart := (hand.tips[0] as Vector3).distance_to(hand.tips[3]) / wide
	var closed := clampf(inverse_lerp(OPEN, SHUT, reach), 0.0, 1.0)
	curl[i] = lerpf(curl[i], closed, k)
	fan[i] = lerpf(fan[i], smoothstep(FAN.x, FAN.y, apart) * (1.0 - closed), k)


## A pinch for the menu. Whoever points holds the fingers nearly closed all the time and parts them
## only a little between two clicks: so what counts is that they open, not how far. And often the
## middle finger comes along; then the headset has to say that it is a pinch.
func _click(i: int, hand: Dictionary, delta: float) -> void:
	var size := clampf((hand.wrist as Vector3).distance_to(hand.knuckles[1]), 0.06, 0.13)
	var thumb: Vector3 = hand.thumb
	gap[i] = (hand.tips[0] as Vector3).distance_to(thumb) / size
	var next := INF
	for f in [1, 2, 3]:
		next = minf(next, (hand.tips[f] as Vector3).distance_to(thumb) / size)
	var pinch: bool = hand.get("pinch", false)
	if not tap[i]:
		tap[i] = (gap[i] < TOUCH or pinch and gap[i] < TAPPED) and gap[i] - next < (0.03 if pinch else -CLEAR) \
			and facing[i] < FACING and shape[i] != "fist"
		_low_gap[i] = gap[i]
		_apart_for[i] = 0.0
		return
	_low_gap[i] = minf(_low_gap[i], gap[i])
	_apart_for[i] = _apart_for[i] + delta if gap[i] > maxf(_low_gap[i] + LIFTED, 0.28) and not pinch else 0.0
	if _apart_for[i] >= 0.03:
		tap[i] = false


## Out of the palm: along the hand times across it.
static func outward(i: int, hand: Dictionary) -> Vector3:
	var across: Vector3 = (hand.knuckles[0] as Vector3) - (hand.knuckles[3] as Vector3)
	return across.cross((hand.palm as Vector3) - (hand.wrist as Vector3)).normalized() * (-1.0 if i == 0 else 1.0)


func _look(i: int, hand: Dictionary) -> String:
	var size := clampf((hand.wrist as Vector3).distance_to(hand.knuckles[1]), 0.06, 0.13)
	var curls: Array[float] = []
	var gaps: Array[float] = []
	for f in 4:
		curls.append((hand.tips[f] as Vector3).distance_to(hand.palm) / size)
		gaps.append((hand.tips[f] as Vector3).distance_to(hand.thumb) / size)
	return tell(gaps, curls, shape[i], hand.get("pinch", false))


## What shape these fingers make: how far the tips are from the thumb and from the palm, in
## lengths of the hand, the shape so far, and whether the headset itself sees a pinch.
static func tell(gaps: Array[float], curls: Array[float], before := "", pinch := false) -> String:
	var best := gaps.find(gaps.min())
	var others := gaps.duplicate()
	others.remove_at(best)
	var mean := (curls[0] + curls[1] + curls[2] + curls[3]) * 0.25
	var easy := best == 1 and mean > SPREAD
	var meets: bool = gaps[best] < (PART if pinch and best == 0 else (NEARLY if easy else TOUCH)) and others.min() - gaps[best] > (0.0 if easy else CLEAR)
	var held := FINGERS.find(before)
	var stays := held >= 0 and gaps[held] < PART  # with its finger, though a neighbour may come nearer
	# Seen from behind, single fingers of a fist look straighter than they are: so all count together.
	# And one may pinch with the other fingers closed: then the pinching one is not in the palm.
	var closed: bool = curls.max() < OPENED if before == "fist" else \
		mean < CURLED and curls.max() < STRAIGHT
	if closed and not (stays and curls[held] > OUTSIDE) and not (meets and curls[best] > OUTSIDE):
		return "fist"
	if stays:
		return before
	# The middle finger comes along, and the headset says that it is a pinch all the same.
	if not meets and pinch and gaps[0] < NEARLY and gaps[0] - gaps[best] < 0.03:
		return FINGERS[0]
	return FINGERS[best] if meets else ""


## Call after both hands were fed. `beat` is how long one of the music lasts.
func settle(delta: float, beat := 0.5) -> void:
	_fired.clear()
	_clap(delta)
	_judge_claps(beat)
	for i in 2:
		if shape[i] == "" or _void[i] or _told.has(i):
			continue
		for action: String in HELD:
			if shape[i] == uses[action] and _age[i] >= HOLD:
				_told[i] = true
				_fired[action] = true
		if shape[i] == uses.next:
			_told[i] = true
			_fired.next = true


## Hands that touch hide each other from the cameras, so losing them in mid-rush counts too.
## Between two quick claps they part by a few centimetres only.
func _clap(delta: float) -> void:
	_last_clap += delta
	var before := _apart
	_apart = _palms[0].distance_to(_palms[1]) if bare[0] and bare[1] else -1.0
	if _apart >= 0.0 and before >= 0.0:
		var pace := (before - _apart) / maxf(delta, 0.004)
		# Hands that part again are no longer rushing together.
		_rush = maxf(pace, _rush - delta * 8.0) if pace > -0.3 and pace < LEAP else 0.0
	elif _apart < 0.0 and before < 0.0:
		_rush = 0.0
	if _apart >= 0.0:
		_low = minf(_low, _apart)
	var met := (_apart >= 0.0 and _apart < CLAP_NEAR) or (_apart < 0.0 and before >= 0.0 and before < CLAP_LOST)
	if met and _armed and _rush > CLAP_SPEED:
		_armed = false
		_low = maxf(_apart, 0.0)
		claps += 1
		_rush = 0.0
		_row += 1
		if _row == 2:
			_gap = _last_clap
		_last_clap = 0.0
	elif _apart > _low + CLAP_APART:
		_armed = true


func _judge_claps(beat: float) -> void:
	if _row == 2 and _gap < CLAP_PAIR and _last_clap > maxf(CLAP_REST.x, CLAP_REST.y * maxf(beat, _gap)):
		_row = 0
		for action: String in ["next", "menu", "back"]:
			if uses[action] == "clap":
				_fired[action] = true
	elif _last_clap > maxf(1.2, CLAP_ROW * beat):
		_row = 0


## How far a gesture that has to be held has got, 0 to 1.
func progress(i: int) -> float:
	return clampf(_age[i] / HOLD, 0.0, 1.0) if on("menu", i) or on("back", i) else 0.0


## Is this hand doing it right now? For what lasts: trigger and grab.
func on(action: String, i: int) -> bool:
	return bare[i] and shape[i] != "" and shape[i] == uses[action] and not _void[i]


## Does SteamVR see its own gesture in this hand?
func ceded(i: int) -> bool:
	return bare[i] and shape[i] != "" and _void[i]


## Did it happen in this very frame? For what happens once: menu, next and back.
func fired(action: String) -> bool:
	return _fired.has(action)


# --- Choosing

## The next gesture that is still free. "Aus" is among them, but not for the menu: without it
## bare hands could never get back in here.
func change(action: String) -> void:
	var all: Array = NAMES.keys()
	var at := all.find(uses[action])
	for step in range(1, all.size() + 1):
		var other: String = all[(at + step) % all.size()]
		if (other == "" and action != "menu") or (other != "" and other not in uses.values() and not (other == "clap" and action in ["trigger", "grab"])):
			uses[action] = other
			return


func read(from: ConfigFile) -> void:
	var taken: Array[String] = []
	for action: String in uses:
		var word: Variant = from.get_value("gesten", action, uses[action])
		uses[action] = word if word is String and NAMES.has(word) and word not in taken and not (word == "clap" and action in ["trigger", "grab"]) else ""
		if uses[action] != "":
			taken.append(uses[action])
	if uses.menu == "":
		uses.menu = "middle"
		if "middle" in taken:
			change("menu")
