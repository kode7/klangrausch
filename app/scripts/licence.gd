class_name Licence
## Whose work is in a module, and what they ask for. module.json says it: "license" for the module
## itself, "sources" for what came from others, each with title, author, url, license and use: "code"
## for something taken over or rebuilt line by line, "idea" for what was only looked at. A listener
## reads it when the visual appears; what may not be passed on is not even packed.
## A rule of thumb for honest people, no legal advice.

const NONE := ""
const KINDS := {  # name to show, what to say about it, and may a changed version be passed on?
	"MIT": ["MIT", NONE, true], "BSD-2-Clause": ["BSD", NONE, true], "BSD-3-Clause": ["BSD", NONE, true],
	"Apache-2.0": ["Apache 2.0", NONE, true], "Unlicense": ["gemeinfrei", NONE, true], "CC0": ["CC0, gemeinfrei", NONE, true],
	"GPL-3.0": ["GPL 3", "Weitergabe nur mit offenem Quelltext", true],
	"CC-BY": ["CC BY", "Nennung des Urhebers", true],
	"CC-BY-SA": ["CC BY-SA", "Weitergabe nur unter derselben Lizenz", true],
	"CC-BY-NC": ["CC BY-NC", "nicht für Kommerzielles", true],
	"CC-BY-NC-SA": ["CC BY-NC-SA", "nicht für Kommerzielles, Weitergabe nur unter derselben Lizenz", true],
	"CC-BY-ND": ["CC BY-ND", "darf nicht verändert werden", false],
	"CC-BY-NC-ND": ["CC BY-NC-ND", "darf nicht verändert werden", false],
	"proprietary": ["alle Rechte vorbehalten", "darf nicht weitergegeben werden", false],
}


## "CC-BY-NC-SA-3.0" -> ["CC-BY-NC-SA", "3.0"]. Of the others the version is part of the name.
static func _parts(id: String) -> PackedStringArray:
	if id.begins_with("CC") and id.contains("."):
		return [id.left(id.rfind("-")), id.get_slice("-", id.get_slice_count("-") - 1)]
	return [id, ""]


static func name_of(id: String) -> String:
	var p := _parts(id)
	if id == "":
		return "Lizenz nicht angegeben"
	return ("%s %s" % [KINDS[p[0]][0], p[1] if p[0] != "CC0" else ""]).strip_edges() if KINDS.has(p[0]) else "Lizenz unbekannt"


static func _asks(id: String) -> String:
	return KINDS[_parts(id)[0]][1] if KINDS.has(_parts(id)[0]) else "nicht weitergeben"


## Two short lines for the moment in which the visual appears. Empty if nobody has to be named.
static func lines(m: Dictionary) -> PackedStringArray:
	var who: PackedStringArray = []
	var terms: PackedStringArray = []
	for s: Dictionary in m.get("sources", []):
		who.append("%s „%s“ von %s" % ["Idee nach" if s.use == "idea" else "Nach", s.title, s.author])
		if s.use == "code":
			_add(terms, s.license)
	var own: String = m.get("license", "")
	if who.is_empty():
		if own == "" or _asks(own) == NONE:
			return []
		who.append("%s von %s" % [m.name, m.author])
	if terms.is_empty() and own != "":
		terms.append(("eigener Code unter " if not m.get("sources", []).is_empty() else "") + name_of(own) + ("" if _asks(own) == NONE else ", " + _asks(own)))
	return [" und ".join(who.slice(0, 2)) + (" und anderen" if who.size() > 2 else ""), "   ·   ".join(terms)]


## Who made it, in a word or two: "kode7, Idee: Inigo Quilez".
static func by(m: Dictionary) -> String:
	var out: String = m.author
	for s: Dictionary in m.get("sources", []):
		out += ", %s: %s" % ["Idee" if s.use == "idea" else "nach", s.author]
	return out


static func _add(terms: PackedStringArray, id: String) -> void:
	var said := name_of(id) + ("" if _asks(id) == NONE else ", " + _asks(id))
	if said not in terms:
		terms.append(said)


## Are the fields what they should be? Modules older than this have none of them.
static func sound(m: Dictionary) -> bool:
	if not m.get("license", "") is String or not m.get("sources", []) is Array or m.get("sources", []).size() > 8:
		return false
	for s: Variant in m.get("sources", []):
		if not s is Dictionary or ["title", "author", "url", "license", "use"].any(func(key: String) -> bool: return not s.get(key) is String or s[key].length() > 200):
			return false
		if s.use not in ["code", "idea"] or not s.url.begins_with("https://"):
			return false
	return true


## Why it must not be passed on, "" if it may. Asked before anything is packed.
static func trouble(m: Dictionary) -> String:
	var own := _parts(m.get("license", ""))
	if not KINDS.has(own[0]) or not KINDS[own[0]][2]:
		return "license ist „%s“: fehlt, unbekannt, oder sie erlaubt keine Weitergabe" % m.get("license", "")
	for s: Dictionary in m.get("sources", []):
		if s.use == "idea":
			continue
		var of := _parts(s.license)
		if not KINDS.has(of[0]) or not KINDS[of[0]][2]:
			return "„%s“ (%s) darf nicht verändert weitergegeben werden" % [s.title, name_of(s.license)]
		var alike := of[0].ends_with("-SA") or of[0] == "GPL-3.0"
		if alike and (own[0] != of[0] or float(own[1]) < float(of[1])):
			return "„%s“ verlangt für das ganze Modul dieselbe Lizenz: %s" % [s.title, s.license]
		if "-NC" in of[0] and not "-NC" in own[0]:
			return "„%s“ verbietet Kommerzielles, license erlaubt es" % s.title
	return ""
