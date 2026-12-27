extends SceneTree
## Which modules may be passed on, and what the listener reads: tools/licencetest.sh

var bad := 0
var L: GDScript


func expect(what: String, good: bool, seen: Variant = "") -> void:
	print("LIZENZTEST %s: %s%s" % ["ok" if good else "FEHLER", what, "" if good else " (%s)" % [seen]])
	bad += int(not good)


func made(own: String, theirs := "", use := "code") -> Dictionary:
	var m := {"name": "Probe", "author": "kode7", "license": own}
	if theirs != "":
		m.sources = [{"title": "Vorlage", "author": "Ada", "url": "https://example.org/", "license": theirs, "use": use}]
	return m


func _init() -> void:
	await process_frame
	L = load("res://scripts/licence.gd")
	for ok: Array in [["MIT"], ["CC-BY-4.0"], ["MIT", "MIT"], ["MIT", "CC-BY-3.0"], ["CC-BY-NC-SA-3.0", "CC-BY-NC-SA-3.0"],
			["CC-BY-SA-4.0", "CC-BY-SA-3.0"], ["MIT", "proprietary", "idea"], ["GPL-3.0", "GPL-3.0"], ["CC0-1.0", "CC0-1.0"]]:
		expect("Darf weitergegeben werden: %s" % [ok], L.trouble(made.callv(ok)) == "", L.trouble(made.callv(ok)))
	for no: Array in [[""], ["unfug"], ["proprietary"], ["CC-BY-ND-4.0"], ["MIT", "proprietary"], ["MIT", "unfug"], ["MIT", "CC-BY-NC-ND-3.0"],
			["MIT", "CC-BY-NC-SA-3.0"], ["CC-BY-NC-SA-3.0", "CC-BY-NC-SA-4.0"], ["CC-BY-SA-4.0", "CC-BY-NC-4.0"], ["MIT", "GPL-3.0"]]:
		expect("Wird nicht gepackt: %s" % [no], L.trouble(made.callv(no)) != "")
	expect("Eigenes unter MIT: keine Meldung", L.lines(made("MIT")).is_empty(), L.lines(made("MIT")))
	expect("Ein altes Modul ohne Angabe: keine Meldung, gültig", L.lines({"name": "Alt", "author": "x"}).is_empty() and L.sound({"name": "Alt"}))
	var taken: PackedStringArray = L.lines(made("CC-BY-NC-SA-3.0", "CC-BY-NC-SA-3.0"))
	expect("Übernommenes: Titel, Urheber, Lizenz, Bedingung", taken.size() == 2 and "Vorlage" in taken[0] and "Ada" in taken[0] and "CC BY-NC-SA 3.0" in taken[1] and "Kommerzielles" in taken[1], taken)
	var idea: PackedStringArray = L.lines(made("MIT", "proprietary", "idea"))
	expect("Nur eine Anregung: genannt, unter eigener Lizenz", "Idee nach" in idea[0] and "MIT" in idea[1] and "vorbehalten" not in idea[1], idea)
	expect("Eigenes unter CC BY-SA: genannt", "Probe von kode7" in L.lines(made("CC-BY-SA-4.0"))[0])
	for wrong: Dictionary in [{"license": 3}, {"sources": "x"}, {"sources": [3]}, {"sources": [{"title": "a"}]},
			{"sources": [{"title": "a", "author": "b", "url": "javascript:alert(1)", "license": "MIT", "use": "code"}]},
			{"sources": [{"title": "a", "author": "b", "url": "https://a", "license": "MIT", "use": "sonst"}]}]:
		expect("Ungültige Angabe erkannt: %s" % [wrong], not L.sound(wrong))
	for id in DirAccess.get_directories_at("res://modules"):
		var m: Dictionary = load("res://scripts/modules.gd").read(FileAccess.get_file_as_string("res://modules/%s/module.json" % id))
		expect("Mitgeliefert: %s" % id, not m.is_empty() and L.trouble(m) == "", L.trouble(m) if not m.is_empty() else "module.json")
	quit(mini(bad, 1))
