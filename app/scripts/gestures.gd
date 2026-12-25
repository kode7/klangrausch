class_name Gestures
extends RefCounted
## Reads bare hands: pinches, a fist, a double clap. Knows nothing of the headset; main.gd
## feeds it joints once a frame and asks what is going on.
## A palm turned to the face with a pinch belongs to SteamVR (its own menu), and an app cannot
## switch that off. So nothing ever begins while a palm faces the head.

const NAMES := {"index": "Daumen und Zeigefinger", "middle": "Daumen und Mittelfinger", "ring": "Daumen und Ringfinger",
	"pinky": "Daumen und kleiner Finger", "fist": "Faust", "clap": "Zweimal klatschen", "": "Aus"}
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const ACTIONS: Array[Array] = [["trigger", "Auswählen, Licht"], ["grab", "Greifen"], ["menu", "Menü (kurz halten)"], ["next", "Nächstes Visual"]]

# In lengths of the hand, wrist to middle knuckle: about nine centimetres.
const TOUCH := 0.22  # thumb and fingertip meet
const PART := 0.40  # and let go
const CURLED := 0.68  # fingertips this near the middle of the palm make a fist
const OPENED := 0.98
const STEADY := 0.05  # seconds a shape has to last before it counts
const FACING := 0.55
const MENU_HOLD := 0.5
# Metres, and metres per second.
const CLAP_NEAR := 0.13
const CLAP_APART := 0.17
const CLAP_SPEED := 0.7
const CLAP_PAIR := 1.0  # seconds between the two

var uses := {"trigger": "index", "grab": "fist", "menu": "middle", "next": "clap"}
var bare: Array[bool] = [false, false]
var tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # of the index fingers
var shape: Array[String] = ["", ""]
var facing: Array[float] = [0.0, 0.0]  # 1: the palm looks at the head

var _age: Array[float] = [0.0, 0.0]
var _void: Array[bool] = [false, false]  # began while facing the head: counts for nothing until let go
var _coming: Array[String] = ["", ""]
var _coming_for: Array[float] = [0.0, 0.0]
var _told := {}  # shape and hand that has already done its single deed
var _fired := {}
var _palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _apart := -1.0  # between the palms, -1 when not both are seen
var _rush := 0.0  # how fast they came together lately
var _armed := true
var _last_clap := 10.0


## The joints of one hand, or {} when it is not seen as a bare hand: wrist, palm, thumb (tip),
## tips and knuckles from the index to the little finger.
func feed(i: int, hand: Dictionary, head: Vector3, delta: float) -> void:
	bare[i] = not hand.is_empty()
	if not bare[i]:
		shape[i] = ""
		_coming[i] = ""
		_told.erase(i)
		return
	_palms[i] = hand.palm
	tips[i] = hand.tips[0]
	facing[i] = outward(i, hand).dot((head - (hand.palm as Vector3)).normalized())
	var now := _look(i, hand)
	if now != _coming[i]:
		_coming[i] = now
		_coming_for[i] = 0.0
	_coming_for[i] += delta
	_age[i] += delta
	if now != shape[i] and _coming_for[i] >= STEADY:
		shape[i] = now
		_age[i] = 0.0
		_void[i] = facing[i] > FACING
		_told.erase(i)


## Out of the palm: along the hand times across it.
static func outward(i: int, hand: Dictionary) -> Vector3:
	var across: Vector3 = (hand.knuckles[0] as Vector3) - (hand.knuckles[3] as Vector3)
	return across.cross((hand.palm as Vector3) - (hand.wrist as Vector3)).normalized() * (-1.0 if i == 0 else 1.0)


func _look(i: int, hand: Dictionary) -> String:
	var size := clampf((hand.wrist as Vector3).distance_to(hand.knuckles[1]), 0.06, 0.13)
	var most := 0.0
	var best := 0
	var gaps: Array[float] = []
	for f in 4:
		most = maxf(most, (hand.tips[f] as Vector3).distance_to(hand.palm) / size)
		gaps.append((hand.tips[f] as Vector3).distance_to(hand.thumb) / size)
		if gaps[f] < gaps[best]:
			best = f
	if most < (OPENED if shape[i] == "fist" else CURLED):
		return "fist"
	var held := FINGERS.find(shape[i])
	if held >= 0 and gaps[held] < PART:
		return shape[i]  # stays with its finger, though a neighbour may come nearer
	return FINGERS[best] if gaps[best] < TOUCH else ""


## Call after both hands were fed.
func settle(delta: float) -> void:
	_fired.clear()
	_clap(delta)
	for i in 2:
		if shape[i] == "" or _void[i] or _told.has(i):
			continue
		if shape[i] == uses.menu and _age[i] >= MENU_HOLD:
			_told[i] = true
			_fired.menu = true
		elif shape[i] == uses.next:
			_told[i] = true
			_fired.next = true


## Hands that touch hide each other from the cameras, so losing them in mid-rush counts too.
func _clap(delta: float) -> void:
	_last_clap += delta
	var before := _apart
	_apart = _palms[0].distance_to(_palms[1]) if bare[0] and bare[1] else -1.0
	if _apart >= 0.0 and before >= 0.0:
		_rush = maxf((before - _apart) / maxf(delta, 0.004), _rush - delta * 8.0)
	elif _apart < 0.0 and before < 0.0:
		_rush = 0.0
	var met := (_apart >= 0.0 and _apart < CLAP_NEAR) or (_apart < 0.0 and before >= 0.0 and before < CLAP_NEAR * 2.0)
	if met and _armed and _rush > CLAP_SPEED:
		_armed = false
		if _last_clap < CLAP_PAIR:
			_last_clap = 10.0
			for action: String in ["next", "menu"]:
				if uses[action] == "clap":
					_fired[action] = true
		else:
			_last_clap = 0.0
	elif _apart > CLAP_APART:
		_armed = true


## Is this hand doing it right now? For what lasts: trigger and grab.
func on(action: String, i: int) -> bool:
	return bare[i] and shape[i] != "" and shape[i] == uses[action] and not _void[i]


## Does SteamVR see its own gesture in this hand?
func ceded(i: int) -> bool:
	return bare[i] and shape[i] != "" and _void[i]


## Did it happen in this very frame? For what happens once: menu and next.
func fired(action: String) -> bool:
	return _fired.has(action)


# --- Choosing

## The next gesture that is still free. "Aus" is always among them.
func change(action: String) -> void:
	var all: Array = NAMES.keys()
	var at := all.find(uses[action])
	for step in range(1, all.size() + 1):
		var other: String = all[(at + step) % all.size()]
		if other == "" or (other not in uses.values() and not (other == "clap" and action in ["trigger", "grab"])):
			uses[action] = other
			return


func read(from: ConfigFile) -> void:
	var taken: Array[String] = []
	for action: String in uses:
		var word: Variant = from.get_value("gesten", action, uses[action])
		uses[action] = word if word is String and NAMES.has(word) and word not in taken and not (word == "clap" and action in ["trigger", "grab"]) else ""
		if uses[action] != "":
			taken.append(uses[action])
