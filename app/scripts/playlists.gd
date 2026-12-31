class_name Playlists
extends RefCounted
## Lines of visuals, each with a name, an order and music of its own. One of them runs.
## What is saved are ids of modules and the numbers of Audius tracks. More than the numbers
## must not be kept, see audius.gd.

const FREE := "frei"  # whatever one listens to
const TRACKS := "titel"  # the tracks in the list; any other word is a genre, see Audius.SHELVES
const MOST := 6
# Offered once, and then a playlist like any other: whoever deletes it is not offered it again.
const REST := {"name": "Ruhe", "line": ["quallen", "partikelgalaxie", "trance", "metaballs", "supernova"], "music": "Ambient"}
const DIVE := {"name": "Abtauchen", "line": ["supernova", "quallen", "strange-attractor", "tunnel", "trance", "kaleidoskop", "fraktal", "partikelgalaxie"],
	"shuffle": true, "music": "Trance"}
const LONGEST := 18  # letters of a name
const MOST_TRACKS := 100  # as many as Audius tells about in one answer

var all: Array[Dictionary] = []
var at := 0
var now: Dictionary:
	get: return all[at]


## Until the end of 2026 there was a single line. It becomes the first list, the only one that
## takes in new visuals by itself.
func read(cfg: ConfigFile, ids: Array[String], names: Array[String]) -> void:
	all.clear()
	var saved: Variant = cfg.get_value("playlists", "alle", [])
	if saved is Array:
		for p: Variant in saved:
			if p is Dictionary and all.size() < MOST:
				all.append(_sound(p))
	if all.is_empty():
		var id := func(word: String) -> String:  # even older ones hold names
			return ids[names.find(word)] if word in names else word
		all.append(_sound({"name": "Meine Linie", "grows": true,
			"line": cfg.get_value("visuals", "strecke", []).map(id), "off": cfg.get_value("visuals", "aus", []).map(id)}))
	at = clampi(int(cfg.get_value("playlists", "jetzt", 0)), 0, all.size() - 1)
	for gift: Array in [["ruhe", REST], ["abtauchen", DIVE]]:
		if cfg.get_value("playlists", gift[0], false) != true and all.size() < MOST:
			all.append(_sound(gift[1]))


func write(cfg: ConfigFile) -> void:
	cfg.set_value("playlists", "alle", all.duplicate())
	cfg.set_value("playlists", "jetzt", at)
	cfg.set_value("playlists", "ruhe", true)
	cfg.set_value("playlists", "abtauchen", true)


## Where the calm one is, -1 if somebody has deleted it.
func calm() -> int:
	return all.find_custom(func(p: Dictionary) -> bool: return p.name == REST.name)


## With every entry there and of the right kind, whatever the file says.
static func _sound(p: Dictionary) -> Dictionary:
	var words := func(key: String) -> Array[String]:
		var out: Array[String] = []
		if p.get(key) is Array:
			for word: Variant in p[key]:
				if word is String and word not in out:
					out.append(word)
		return out
	var music := str(p.get("music", FREE))
	if music not in [FREE, TRACKS] and genre(music) < 0:
		music = FREE
	var name := str(p.get("name", "")).strip_edges().left(LONGEST)
	return {"name": name if name != "" else "Playlist", "line": words.call("line"), "off": words.call("off"),
		"grows": p.get("grows") == true, "shuffle": p.get("shuffle") == true, "by_track": p.get("by_track") == true,
		"music": music, "tracks": words.call("tracks")}


## Place of a genre among the shelves, -1 if the word is none.
static func genre(word: String) -> int:
	return Audius.SHELVES.find_custom(func(s: Array) -> bool: return s[0] == word)


## The visuals of the list that runs, by their places in `ids`. Never empty: that leads nowhere.
func line(ids: Array[String]) -> Array[int]:
	var out: Array[int] = []
	for id: String in now.line:
		if id in ids:
			out.append(ids.find(id))
	if now.grows:
		for i in ids.size():
			if i not in out and ids[i] not in now.off:
				out.append(i)
	if out.is_empty():
		out.append(ids.size() - 1)
	return out


## Modules that are not there today keep their places: they may be back tomorrow.
func lay(places: Array[int], ids: Array[String]) -> void:
	var on: Array[String] = []
	for i in places:
		on.append(ids[i])
	for i in now.line.size():
		if now.line[i] not in ids:
			on.insert(mini(i, on.size()), now.line[i])
	var off: Array[String] = []
	off.assign(now.off.filter(func(id: String) -> bool: return id not in ids) + ids.filter(func(id: String) -> bool: return id not in on))
	now.line = on
	now.off = off


## A new one starts out as a copy, with music and name of its own.
func add(ids: Array[String]) -> void:
	if all.size() >= MOST:
		return
	var n := all.size() + 1
	while all.any(func(p: Dictionary) -> bool: return p.name == "Playlist %d" % n):
		n += 1
	var fresh := _sound({"name": "Playlist %d" % n, "line": line(ids).map(func(i: int) -> String: return ids[i]),
		"shuffle": now.shuffle, "by_track": now.by_track})
	all.append(fresh)
	at = all.size() - 1


func remove() -> void:
	if all.size() > 1:
		all.remove_at(at)
		at = maxi(at - 1, 0)


## Puts a track into the list that runs, or takes it out. Its music follows.
func toggle(track: String) -> void:
	if track in now.tracks:
		now.tracks.erase(track)
		if now.tracks.is_empty() and now.music == TRACKS:
			now.music = FREE
	elif now.tracks.size() < MOST_TRACKS:
		now.tracks.append(track)
		now.music = TRACKS
