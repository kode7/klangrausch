class_name Deck
extends Node
## Lets one piece follow the other without a hole: while one is heard, the next one already loads
## behind it. It takes over near the end, or, after a skip or a jump, as soon as it can be heard.

signal begun(same: bool)  # from now on another piece is heard, or another place of the same one
signal soon  # the end is near and nothing is there to follow
signal moved_on  # what was prepared has taken over by itself
signal ended(how: int)  # what was wanted is over, or cannot be had; see NetPlayer
signal told(line: String)  # what ffmpeg says about the wanted one

const EARLY := 20.0  # seconds before the end at which the next one starts to load
const BLEND := 2.5  # seconds two tracks are heard together
const QUICK := 0.4  # the same after a skip
const HOP := 0.06  # and after a jump within a track
const AGAIN := 5.0  # seconds until somebody is asked again for the next one

var net: NetPlayer  # is heard, or was heard last
var next: NetPlayer  # loads, or is just coming in
var asked := false  # something else is wanted than what is heard: a skip, a jump, or what broke off
var place := 0.0  # where in it
var refused := {}  # what cannot be had
var held := false  # what is wanted loads, but is not to be heard yet

var _long := 0.0
var _url := ""  # what is wanted
var _same := false
var _meet := false  # both are heard; half way through, the next one counts as the one that is heard
var _patience := 0.0


func _init() -> void:
	net = _make()


func _make() -> NetPlayer:
	var p := NetPlayer.new()
	p.bus = "Music"
	p.ended.connect(_on_ended.bind(p))
	p.told.connect(func(line: String) -> void:
		if p == (next if asked and next else net):
			told.emit(line))
	add_child(p)
	return p


## Whatever is heard goes on until the new one is here. `over` tells that there is other music to go on.
func play(url: String, seconds: float, at := 0.0, over := false) -> void:
	_same = false
	_want(url, seconds, at)
	if not over and not net.has_begun():
		_switch(0.0)


## To another place in the same track.
func jump(to: float) -> void:
	if asked and net.is_open() and net.url == _url and net.reaches(to):  # what is still here needs no connection
		asked = false
	if asked:  # it has not come yet
		if next:
			_want(next.url, _long, to)
		else:
			place = to  # for the next try
	elif net.reaches(to):
		_drop()
		var old := net
		net = _make()
		net.leads = true
		var gain := old.level.gain
		net.take_over(old, to)
		net.start(HOP, old.stream_paused)
		net.level.gain = gain
		old.leave(HOP)
		begun.emit(true)
	else:
		_same = true
		_want(net.url, net.length(), to)


func _want(url: String, seconds: float, at: float) -> void:
	asked = true
	place = at
	_long = seconds
	_url = url
	if next == null or next.url != url or next.from != at:
		_drop()
		next = _make()
		next.open(url, seconds, at, true)


## To be heard after this one.
func prepare(url: String, seconds: float) -> void:
	if not asked and next == null:
		next = _make()
		next.open(url, seconds, 0.0, true)


func is_refused(url: String) -> bool:
	return refused.has(url)


## The order has changed: what was prepared may no longer be the next one. If it is coming in already, it is here.
func settle() -> void:
	if _meet:
		_arrive()
	elif not asked:
		_drop()
	_patience = 0.0


func toggle() -> void:
	if _meet:
		_arrive()
	for p in get_children():
		if p != net and p != next:  # on their way out
			p.queue_free()
	net.toggle()


func close() -> void:
	_drop()
	asked = false
	net.leave(0.05)
	net = _make()


## Seconds the wanted one lasts.
func length() -> float:
	return (next.length() if next else _long) if asked else net.length()


## Whether what is wanted cannot be heard yet.
func seeking() -> bool:
	return asked or net.sounding() and not net.has_begun()


func _drop() -> void:
	if next:
		next.leave(QUICK if next.has_begun() else 0.0)
		next = null
	_meet = false


func _process(delta: float) -> void:
	_patience -= delta
	if next == null:
		if not asked and net.sounding() and net.left() < EARLY and _patience <= 0.0:
			_patience = AGAIN
			soon.emit()
	elif asked:
		if not held and (next.ready_to_start() or not net.is_open()):
			_switch(HOP if _same else QUICK, net.stream_paused)
	elif _meet:
		if next.fader >= 0.5:
			_arrive()
	elif net.sounding() and next.ready_to_start():
		_blend()


## Near the end. A track that fades out by itself is left alone: the next one sets in when it is
## hardly heard any more. One that ends at full height is blended.
func _blend() -> void:
	var left := net.left()
	if left > 9.0:
		return
	var tail := minf(net.level.hushed(net.position() + left), 8.0)
	if tail > 0.5 and left <= tail:
		next.start(HOP)
		_meet = true
	elif tail <= 0.5 and left <= BLEND:
		next.start(BLEND)
		net.fade(0.0, BLEND)
		_meet = true


func _arrive() -> void:
	net.leave()
	_lead(false)
	moved_on.emit()


func _switch(seconds: float, paused := false) -> void:
	next.start(seconds, paused)
	if _same:
		next.level.gain = net.level.gain
		next.level.age = net.level.age
	net.leave(seconds)
	_lead(_same)


func _lead(same: bool) -> void:
	net = next
	net.leads = true
	next = null
	asked = false
	_meet = false
	refused.erase(net.url)
	begun.emit(same)


func _on_ended(how: int, url: String, at: float, p: NetPlayer) -> void:
	if how == NetPlayer.REFUSED:
		refused[url] = true
	if p == next:
		next = null
		_meet = false
		p.queue_free()
		if asked:
			ended.emit(how)
	elif p == net and not asked:  # otherwise it was only the rest of something nobody wants any more
		if next and (how == NetPlayer.WHOLE or next.ready_to_start()):
			_same = false
			_switch(0.0)
			moved_on.emit()
			return
		if how != NetPlayer.WHOLE:
			_drop()
			_long = p.length()
			_url = p.url
			place = at
			asked = true
		ended.emit(how)
