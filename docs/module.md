# Eigene Module bauen und einspielen

Ein Modul ist ein Visual: ein Ordner mit etwas GDScript, Shadern und einem Vorschaubild. Zum Bauen genügt Klangrausch selbst und ein Texteditor, unter Windows, Linux und macOS.
Diese Anleitung gilt für Schnittstelle 5 (`"api": 5`) und Godot 4.8. Ältere Module laufen weiter. Schnittstelle 2 brachte `link()`, Schnittstelle 3 die Vorausschau und die Stimmung, Schnittstelle 4 `room`, Schnittstelle 5 `made_of`.

## Ein Modul einspielen

1. Klangrausch im Fenster öffnen.
2. Die ZIP-Datei oder den Ordner des Moduls hineinziehen. Oder *Visuals → Katalog → Eigene Module → ZIP öffnen*.
3. Auf „Einspielen“ klicken. Das Modul läuft sofort und steht danach auch in der Brille auf der Linie.

**Ein Modul ist ein Programm und darf alles, was die App darf**, auch Dateien lesen und ins Netz gehen. Nimm es nur von Leuten, denen du vertraust. Die App nennt vorher Autor und Lizenz und sagt, wenn der Code nach Dateien oder dem Netz greift. Das ist nur ein Hinweis, denn Code kann verbergen, was er tut. Ob ein Modul zu stark blitzt, prüft beim Einspielen niemand.

„Entfernen“ legt es in den Papierkorb. Heißt es wie ein mitgeliefertes, läuft es an dessen Stelle, bis du es entfernst.

Module aus dem Katalog der [Webseite](https://kode7.github.io/klangrausch/module.html) brauchen das alles nicht: *Visuals → Katalog → Ansehen* holt sie, auch mit der Brille auf dem Kopf. Sie sind gelesen, geprüft und unterschrieben.

## Schnellstart

1. *Visuals → Katalog → Eigene Module → Neues Modul*. Das Modul läuft sofort, und sein Ordner geht auf.
2. Öffne `look.gdshader` oder `main.gd` in einem Texteditor, ändere etwas und speichere. Eine Sekunde später packt die App das Modul neu und zeigt es.
3. Geht etwas schief, steht auf der Seite „Eigene Module“, wo: `main.gd, Zeile 18: …`. So lange läuft die Fassung davor weiter.

| Taste | Wirkung |
| --- | --- |
| Ansehen | zeigt es sofort |
| Bild machen | nimmt das Vorschaubild auf, so wie es gerade aussieht |
| Weitergeben | packt eine ZIP-Datei für andere und zeigt sie im Ordner. Vorher muss dein Name bei `author` stehen und ein Bild da sein |
| Entfernen | in den Papierkorb, nach einem zweiten Klick |

„Ordner zeigen“ öffnet den Ordner, in dem alle liegen. Was dort hineinkopiert wird, läuft ohne Rückfrage:

| System | Ordner |
| --- | --- |
| Windows | `%APPDATA%\Godot\app_userdata\Klangrausch\eigene-module` |
| Linux, SteamOS | `~/.local/share/godot/app_userdata/Klangrausch/eigene-module` |
| macOS | `~/Library/Application Support/Godot/app_userdata/Klangrausch/eigene-module` |

- **Stürzt Klangrausch ab**, während dein Modul läuft, ruht es beim nächsten Start. Es läuft wieder, sobald du etwas änderst oder „Nochmal“ drückst.
- **Fehler beim Laufen** nennt die fertige App nicht: Ein Zugriff hinter das Ende einer Liste liefert still `null`, ein Aufruf auf `null` beendet sie. Prüfe deshalb, was fehlen kann. Was `print()` ausgibt, steht in `logs/godot.log`, neben dem Ordner `eigene-module`.

### Mit dem Quelltext, auf dem Mac

Wer mehr will, holt sich das [Repo](https://github.com/kode7/klangrausch). Dort meldet Godot auch Fehler beim Laufen, und ein Test sucht nach Blitzen. Einmalig `tools/setup.sh`, danach:

```
tools/modul.sh neu mein-modul "Mein Modul"
tools/modul.sh test mein-modul
```

`neu` legt `app/modules/mein-modul` aus derselben Vorlage an. `test` prüft das Modul als fertiges Paket und legt Bilder nach `shots/mein-modul/`:

| Bild | Was es zeigt |
| --- | --- |
| `voll.png` | die volle Fassung am PC |
| `hand.png` | dieselbe, während eine Hand sie dreht |
| `koerper.png` | dieselbe mit einem künstlichen Körper, wenn das Modul Verknüpfungen hat |
| `leicht.png` | die leichte OpenGL-Fassung, wie auf der Quest |

Am Ende steht `ALLES OK` oder was zu beheben ist. Die Meldungen der App liegen als `.log` daneben. Fehlt das Vorschaubild, entsteht es dabei. `tools/modul.sh bild mein-modul 8` macht es neu, acht Sekunden nach dem Start des Visuals.

Die Skripte laufen nur auf dem Mac. Unter Windows und Linux lässt sich `app` mit [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/) öffnen und starten, der Ordner deines Moduls gehört dann nach `app/modules`.

## Wohin damit

- **An Freunde:** „Weitergeben“ in der App. Sie ziehen die ZIP-Datei in ihr Fenster.
- **In den Katalog für alle:** Schick es als [Pull Request](https://github.com/kode7/klangrausch/pulls). Es wird gelesen, unterschrieben und steht danach auf der [Webseite](https://kode7.github.io/klangrausch/module.html).
- **Auf den eigenen Gaming-PC, vom Mac aus:** `tools/modul.sh pc mein-modul`, ohne die App neu zu bauen. Es erscheint beim nächsten Start.
- **Fest eingebaut:** `./deploy-steamos.sh` und `./build.sh` nehmen alles aus `app/modules` mit.
- **Als Paket ausprobieren:** `tools/modules.sh serve` packt alle Module und zeigt sie unter <http://localhost:8750/module.html>. Mit `KR_SHOP=http://127.0.0.1:8750/` holt die App sie von dort.

## Dateien

| Datei | Aufgabe |
| --- | --- |
| `module.json` | Name, Beschreibung, Version und so weiter |
| `main.gd` | baut das Visual, beginnt mit `extends Visual` |
| `*.gdshader`, `*.gdshaderinc` | Shader |
| `*.glsl` | Compute-Shader, nur am PC |
| `preview.png` | Vorschaubild, 512 × 320 |

Andere Dateien kommen nicht ins Paket. Formen und Muster entstehen also im Code, nicht aus Bildern oder 3D-Modellen. Unterordner gehen nicht.

### module.json

| Feld | Inhalt |
| --- | --- |
| `id` | wie der Ordner: Kleinbuchstaben, Ziffern, Bindestrich, vorn ein Buchstabe, 2 bis 40 Zeichen |
| `name`, `description`, `author` | was Menü und Katalog zeigen |
| `license` | unter welcher Lizenz dein Modul steht, zum Beispiel `"MIT"` oder `"CC-BY-SA-4.0"`, siehe „Lizenz und Vorlagen“ |
| `sources` | wessen Arbeit darin steckt, sonst `[]` |
| `version` | drei Zahlen, zum Beispiel `1.0.0`. Jede Änderung an etwas Veröffentlichtem braucht eine höhere |
| `published` | Datum als `2026-12-25` |
| `expires` | letzter Tag, an dem es gilt, oder `null` für unbegrenzt |
| `api`, `engine` | `4` und `"4.8"`. Passen sie nicht, übergeht die App das Modul |
| `needs` | `["compute"]`, wenn es ohne Compute-Shader nicht geht, sonst `[]`. Auch mit Compute-Shadern leer, wenn `main.gd` über `rich` eine einfache Fassung mitbringt |
| `mood` | `"ruhig"` oder `"treibend"`. Danach sucht die zufällige Reihenfolge aus, was zur Musik passt. Darf fehlen |

### Lizenz und Vorlagen

Steckt fremde Arbeit im Modul, steht sie in `sources`:

```json
"license": "CC-BY-NC-SA-3.0",
"sources": [{
	"title": "Name der Vorlage", "author": "Wer sie gemacht hat", "url": "https://…",
	"license": "CC-BY-NC-SA-3.0", "use": "code"
}]
```

- `"use": "code"`: Code übernommen, übersetzt oder Zeile für Zeile nachgebaut. Dann gelten die Bedingungen der Vorlage.
- `"use": "idea"`: nur angesehen und alles selbst geschrieben. Dann wird sie genannt, ihre Lizenz bindet dich nicht.

Erscheint das Visual, nennt die App unten im Bild ein paar Sekunden lang Vorlage, Urheber und Bedingungen. Bei eigenem Code unter MIT und Ähnlichem steht dort nichts. Im Katalog und auf der Webseite steht die Lizenz immer.

**Was die Lizenz nicht erlaubt, kommt nicht hinein.** `tools/modules.sh` und `tools/modul.sh test` packen ein Modul nicht, wenn

- `license` fehlt, unbekannt ist oder keine Weitergabe erlaubt,
- eine Vorlage mit `"use": "code"` nicht verändert oder nicht weitergegeben werden darf (`CC-BY-ND`, `CC-BY-NC-ND`, `proprietary`),
- eine Vorlage dieselbe Lizenz verlangt (`…-SA`, `GPL-3.0`) und dein Modul eine andere hat,
- eine Vorlage Kommerzielles verbietet (`…-NC`) und dein Modul es erlaubt.

Bei Shadertoy steht die Lizenz oben im Code. Steht dort keine, gilt nach den [Regeln von Shadertoy](https://www.shadertoy.com/terms) CC BY-NC-SA 3.0. Bekannte Lizenzen: `MIT`, `BSD-2-Clause`, `BSD-3-Clause`, `Apache-2.0`, `Unlicense`, `CC0-1.0`, `GPL-3.0`, `CC-BY`, `CC-BY-SA`, `CC-BY-NC` und `CC-BY-NC-SA`, bei CC mit Versionsnummer dahinter. Das ist eine Hilfe und keine Rechtsberatung.

## main.gd

```gdscript
extends Visual

func build() -> void:
	mesh(ball(40.0), "look")   # eine Kugel um den Betrachter, gezeichnet von look.gdshader
```

Diese Funktionen kannst du überschreiben:

| Funktion | Wann sie läuft |
| --- | --- |
| `build()` | einmal, wenn das Visual erscheint. Muss schnell sein |
| `ahead() -> Dictionary` | lange vorher in einem anderen Thread, für langsame Rechnungen. Das Ergebnis liegt später in `kept` |
| `step(delta)` | in jedem Bild |
| `turned(delta)` | in jedem Bild nach `step`, wenn die Drehung durch die Hände schon in `grab` steht |
| `light()` | nach `build()` und wenn sich `level` oder `rays` ändern |
| `steer(side)`, `catch(hand)`, `holding(hand)` | wenn die Hände etwas Eigenes tun sollen, siehe `lichtrenner` und `metaballs` |
| `ended()` | bei einer Geschichte mit Ende, zusammen mit `tells = true`, siehe `funkenflug` |

Diese Werte setzt du in `build()`:

| Wert | Bedeutung |
| --- | --- |
| `sharpness` | Anteil der vollen Auflösung. Weiche Bilder kommen mit 0.7 aus und laufen schneller. In der Brille bleibt dafür die Mitte scharf und der Rand wird gröber. Unter 1 gibt es keine Kantenglättung an Dreiecken, dünne Linien brauchen also 1 |
| `made_of` | woraus das Bild besteht, danach spart die App in der Brille. `LINES` (so ist es, wenn nichts dasteht): dünne Linien und Punkte, alles wird voll gezeichnet. `SOLIDS`: Körper mit ruhigen Flächen, am Rand des Blickfelds dürfen sie gröber sein. `PIXELS`: Alles entsteht im Shader einer Kugel um dich herum, das spart zusätzlich die Kantenglättung an Dreiecken. Braucht `"api": 5` |
| `edges` | `true`: Kanten entstehen erst im Shader, wie bei Kugeln aus Raymarching. Dann glättet ein Filter (SMAA) das fertige Bild. In der Brille bisher aus. Nicht für dünne Linien und Punkte |
| `lasting` | Namen von Variablen, die weiterlaufen, wenn das Visual wiederkommt |
| `peaks` | `true`, wenn das Visual selbst sichtbar auf Drops antwortet. Dann wechselt die App nicht kurz davor, sondern erst danach |
| `whole` | `true`: Die Hände drehen das ganze Visual. Sonst drehen die Shader selbst mit `grab` |
| `pinned` | dieser Teil bleibt an seinem Platz und dreht sich um die eigene Mitte |
| `hand_light` | wie stark das Handlicht einer Hand wird, die sich nur bewegt, sonst 0.5. Kleiner setzen, wenn der Blitztest mit `KR_BODY=2` nicht hält |
| `roam` | wie viele Meter man sich im Stehmodus von der Mitte entfernen kann, bevor das Visual mitkommt, sonst 2. Kleiner setzen, wenn es von der Seite zerfällt. Prüfen mit `KR_HEAD=1.1,-0.35,-0.9` vor dem Bildtest |
| `feels_grip` | `true`: Eine Simulation (`sim.gd`) erfährt vom gehaltenen Griff, `GpuSim.hands[i].on` ist dann 2 |
| `settles` | wie schnell ein Schubs der Hände ausläuft |
| `room` | `true`, sobald man mitten in der Szene steht: In der Brille dreht dann kein Griff mehr den Raum. Braucht `"api": 4` |

Diese Werte bekommst du:

| Wert | Bedeutung |
| --- | --- |
| `chance` | 0 bis 1, bei jedem Auftritt gewürfelt: Lass das Visual damit anders beginnen, mit anderem Startpunkt, anderer Anordnung oder Farbe. In `ahead()` steht der Wert noch nicht fest. Beim Prüfen hält ihn `KR_CHANCE=0.4` fest |
| `rich`, `level`, `rays` | volle Fassung am PC, Bildqualität 0 bis 2, echte Spiegelungen gewünscht |
| `mats` | alle Materialien in der Reihenfolge, in der sie entstanden sind |
| `kept` | was `ahead()` und `once()` aufgehoben haben |
| `gentle` | die Einstellung „Ruhige Fahrt“: Wem leicht übel wird, der bekommt weniger und langsamere Bewegung |
| `grab`, `pull` | Drehung und Abstand durch die Hände, wie an einem Gummiband und um den halben Weg der Hand. In `step()` noch vom Bild davor, in `turned()` aktuell |
| `spin`, `held` | Drehtempo und ob gerade jemand festhält |

Diese Bausteine helfen:

- `mesh(form, "look", reihenfolge)` zeigt eine Form mit einem Shader und gibt sie zurück. Höhere Reihenfolge wird später gezeichnet. Vertices dürfen im Shader beliebig weit wandern, die Form verschwindet deshalb nicht.
- `material("look")` liefert nur das Material. Musik und Hände kommen in beiden Fällen automatisch an.
- `ball(radius)` ist eine Kugel. `grid(nu, nv)` ist ein Gitter, `VERTEX.x` und `VERTEX.y` laufen von 0 bis 1.
- `ribbons(anzahl, teile)` sind viele Bänder in einer Form: `VERTEX.x` läuft von 0 bis 1 am Band entlang, `VERTEX.y` ist -1 oder 1 für die beiden Kanten, `VERTEX.z` die Nummer. Der Vertex-Shader legt sie in den Raum. Das ist auch der einfachste Weg zu vielen gleichen Dingen.
- `CORNERS` und `quad_indices(n)` helfen bei Formen aus lauter kleinen Vierecken, siehe `strange-attractor`.
- `once("name", funktion)` baut etwas Teures nur einmal und hebt es auf.
- `simulate(...)` startet eine Simulation mit Millionen Teilchen, siehe `sim.gd` in `chladni-figuren`.

### Musik in GDScript

| Wert | Bedeutung |
| --- | --- |
| `Audio.bass`, `mid`, `treb`, `energy` | wie im Shader |
| `Audio.calm` | langsamer Bass, wie `a_calm` im Shader. Für Helligkeit diesen nehmen |
| `Audio.bands` | 64 Bänder von tief nach hoch |
| `Audio.wave` | die Wellenform, Werte um 0 |
| `Audio.beat` | springt beim Schlag auf 1 und klingt ab |
| `Audio.beat_count` | zählt die Schläge. Hat sich die Zahl geändert, war gerade einer |
| `Audio.phase` | Zeit, die mit der Musik schneller läuft |
| `Audio.surge` | Tempofaktor um 1: schnell auf dem Schlag, ruhig davor |
| `Audio.clock.period` | Sekunden je Schlag |
| `Audio.kick`, `snare`, `hat`, `pad`, `tension`, `drop`, `wide`, `bright` | wie im Shader, siehe „Vorausschau und Stimmung“ |
| `Audio.part` | Nummer des Abschnitts. Geht hoch, wenn ein Drop fällt, eine Fläche einsetzt oder eine Phrase von 32 Schlägen beginnt, im Mittel drei- bis viermal je Minute. Der richtige Moment für neue Formen und Farben |
| `Audio.phrase()` | Schläge bis zum nächsten Abschnitt, also bis zur nächsten Phrase oder zum Drop davor. `INF` ohne sicheren Takt |
| `Audio.score.coming(Score.DROP, Audio.clock.time + Audio.offset)` | Sekunden bis zum nächsten Drop, `INF`, wenn keiner in Sicht ist. Ebenso `Score.KICK`, `SNARE`, `HAT` und `PAD` |

### Hände in GDScript

Meistens reichen Verknüpfungen, siehe „Der Körper steuert“. Für mehr:

| Wert | Bedeutung |
| --- | --- |
| `host.lamps[i]` | das Handlicht: `xyz` ist die Richtung, in die die Hand zeigt, `w` die geglättete Stärke. Mit gedrücktem Trigger bis 1, bei einer Hand, die sich nur bewegt, bis `hand_light` |
| `host.grips[i]` | ob der Griff gedrückt ist |
| `GpuSim.hands` | Strahl jeder Hand: `from`, `to`, `on`, und `grab` für den Trigger. Kann leer sein |
| `host.leading(self)` | falsch, wenn das Visual gerade verschwindet. Dann nicht mehr auf Hände reagieren |

## Der Platz zum Tanzen

Klangrausch ist zuerst für die Brille da. Überleg dir deshalb als Erstes, **wo man steht**: auf einem Deck, einer Säule, einem Netz. Ein Bild, das nur vorn hängt, ist ein Fenster und kein Ort.

| Wert | Bedeutung |
| --- | --- |
| `Body.ground` | Höhe des wirklichen Fußbodens, von der Mitte des Visuals aus, etwa -1.65. Leg die Standfläche in `step()` genau dorthin, dann stehen die Füße auf ihr. Auch im Sitzen stimmt er |
| `Body.steps` | Die letzten sechs Schritte für `uniform vec4 steps[6]`: `x` und `z` von der Mitte aus, Sekunden seither, Stärke (0: keiner). Auch Wippen auf der Stelle zählt |
| `Body.groove` | Wie sehr jemand mittanzt, 0 bis 1 |

- Der Boden unter den Füßen bleibt ruhig: Er darf leuchten und klingen, aber nicht kippen, steigen oder wegfahren. Sonst wird einem schlecht.
- Im Umkreis von etwa zwei Metern steht nichts, wogegen man tanzen würde.
- Ringsum gibt es etwas zu sehen, auch hinten, oben und unten.
- Beides ist ein Angebot. Im Sitzen und im Fenster gibt es keine Schritte, dann muss die Szene genauso gut sein.

## Die Sprache der Hände

In allen Visuals bedeuten die Gesten dasselbe. Nur was sie bewegen, ist jedes Mal etwas anderes:

- **Greifen** hält ein einzelnes Ding fest: heranziehen, wegschubsen, loslassen, dann federt es zurück. Dafür gibt es `catch(hand)`, `holding(hand)` und `host.grips`, siehe `fensterrose` und `lichtnetz`.
- **Kneifen** (der Trigger) gibt Energie hinein: Licht, Teilchen, Wachstum, Wärme. `GpuSim.hands[i].grab` und `host.lamps[i]` sagen, wo und wie stark.
- **Bewegen** wirkt auch ohne Taste, siehe „Der Körper steuert“.

**Nie dreht oder kippt eine Hand den Raum, in dem man steht.** Davon wird fast jedem sofort schlecht. Setz `room = true`, dann lässt die App es in der Brille nicht zu. Drehen darf man nur ein Ding vor sich, mit `pinned` oder `whole`, wenn ringsum fast nichts ist. Im Fenster dreht die Maus auch Räume, dort ersetzt das den Kopf.

## Der Körper steuert

Ein Modul kann festlegen, was Hände und Kopf an ihm verändern. Dafür verknüpft es in `build()` eine Quelle über Algorithmen mit einem Ziel:

```gdscript
link("hands.apart").span(0.2, 1.4).curve(2.0).smooth(0.3).to("size")
```

Der Abstand der Hände wird von 0,2 bis 1,4 Meter auf 0 bis 1 umgerechnet, bekommt eine Kurve und gleitet dann in den Shader-Wert `size`.

**Ohne Verknüpfung wirkt nichts vom Körper.** Drehen mit dem Griff und Licht mit dem Trigger bleiben, wie sie sind, bis ein Modul sie selbst belegt. Dafür braucht `module.json` mindestens `"api": 2`.

### Quellen

`right.` hat dieselben Werte wie `left.`. Controller und bloße Hände liefern das Gleiche.

| Quelle | Bedeutung |
| --- | --- |
| `left.x` | Rechts vom Kopf |
| `left.y` | Über dem Kopf |
| `left.z` | Hinter dem Kopf, davor ist negativ |
| `left.at` | Alle drei zusammen (Vektor) |
| `left.points` | Richtung, in die sie zeigt (Vektor) |
| `left.roll` | Drehung im Handgelenk: 0 Daumen oben, rechtsherum positiv |
| `left.pitch` | Zeigt nach oben (+) oder unten (-) |
| `left.yaw` | Zeigt nach rechts (+) oder links (-) |
| `left.spin` | Wie schnell und um welche Achse sie sich dreht (Vektor) |
| `left.speed` | Wie schnell sie sich bewegt |
| `left.trigger` | Trigger oder die Geste dafür, 0 bis 1 |
| `left.grip` | Griff oder die Geste dafür, 0 bis 1 |
| `left.curl` | Finger: 0 ausgestreckt, 1 zur Faust geschlossen, stufenlos. Am Controller der Griff |
| `left.fan` | Finger: 0 nebeneinander, 1 weit gespreizt. Am Controller 0.5 |
| `left.raised` | 0 im Schoß, 1 erhoben |
| `hands.apart` | Abstand der Hände |
| `hands.ahead` | Wie weit ihre Mitte vom Kopf entfernt ist |
| `hands.tilt` | Rechte Hand höher (+) oder tiefer (-) als die linke |
| `hands.turn` | Rechte Hand weiter vorn (+) oder hinten (-) als die linke |
| `hands.angle` | Winkel zwischen ihren Richtungen: 0 gleich, 3.14 entgegengesetzt |
| `hands.middle` | Mitte zwischen ihnen, vom Kopf aus (Vektor) |
| `hands.line` | Von der linken zur rechten (Vektor) |
| `hands.spin` | Wie schnell und um welche Achse sich diese Linie dreht (Vektor) |
| `hands.raised` | 1, wenn beide erhoben sind |
| `head.x` | Nach rechts gelehnt |
| `head.y` | Gestreckt (+) oder geduckt (-) |
| `head.z` | Zurückgelehnt (+) oder vorgebeugt (-) |
| `head.lean` | Alle drei zusammen (Vektor) |
| `head.place` | Ort im Visual, von dessen Mitte aus (Vektor) |
| `head.looks` | Blickrichtung (Vektor) |
| `head.roll` | Zur Schulter geneigt, rechts positiv |
| `head.pitch` | Blick nach oben (+) oder unten (-) |
| `head.yaw` | Blick nach rechts (+) oder links (-) |
| `head.spin` | Wie schnell und um welche Achse er sich dreht (Vektor) |
| `head.speed` | Wie schnell er sich bewegt |
| `trigger` | Der stärker gedrückte Trigger |
| `grip` | Der stärker gedrückte Griff |
| `groove` | Wie sehr Kopf und Hände im Takt mitgehen, 0 bis 1 |

- Einheiten sind Meter, Sekunden und Radiant. Richtungen gelten im Raum wie beim Visual: x rechts, y oben, -z vorn. Wohin man gerade schaut, ändert daran nichts.
- `head.x`, `y` und `z` messen von der gewohnten Haltung aus. Wer sich setzt oder einen Schritt macht, steht nach etwa 20 Sekunden wieder bei 0. Das klappt deshalb auch im Sitzmodus. `head.place` ist der wirkliche Ort.

### Mehrere Quellen und eigene Formeln

```gdscript
link(["hands.apart", "head.y"], func(apart: float, up: float) -> float:
	return apart * (1.0 + up)).to("size")
link("right.at").then(func(at: Vector3) -> Color: return Color.from_hsv(fposmod(at.x, 1.0), 0.8, 1.0)).smooth(1.0).to("tint")
```

Eine Formel darf Zahlen, Vektoren und Farben liefern. `Body.read("head.x")` liest eine Quelle auch direkt im Code, `Body.on("head.x")` sagt, ob sie gerade da ist.

### Algorithmen

Sie wirken in der Reihenfolge, in der sie dastehen.

| Schritt | Wirkung |
| --- | --- |
| `span(von, bis, klein, gross)` | rechnet einen Bereich in einen anderen um, ohne Angabe in 0 bis 1 |
| `curve(k)` | über 1 erst zögernd, dann schneller, unter 1 umgekehrt. Für Werte bis 1 |
| `dead(breite)` | kleine Bewegungen um 0 zählen nicht |
| `snap(an, aus)` | 1, sobald `an` überschritten ist, bis `aus` unterschritten wird |
| `sum(tempo)` | zählt auf: Der Wert wird zur Geschwindigkeit |
| `then(formel)` | eigene Formel an dieser Stelle |

So bewegt sich das Ziel dorthin:

| Schritt | Wirkung |
| --- | --- |
| `smooth(sekunden)` | gleitet. Ohne Angabe 0,12 Sekunden, ganz ohne geht es nicht |
| `spring(hertz, daempfung)` | federt. Bei 0.3 schwingt es lange nach, bei 1 gar nicht |
| `light()` | **Pflicht für alles, was heller oder dunkler macht.** So langsam, dass nichts blitzen kann |

Und wann:

| Schritt | Wirkung |
| --- | --- |
| `only(quelle)` | nur so weit, wie diese Quelle über 0 ist. Fast immer sinnvoll: `only("hands.raised")`, damit Hände im Schoß nichts tun. Auch eine Funktion, die 0 bis 1 liefert, geht |
| `unless_held()` | nicht, während ein Griff das ganze Visual dreht |
| `back()` | kehrt zum Anfang zurück, wenn die Quelle fehlt. Sonst bleibt der letzte Stand |

`to(ziel)` nimmt eine Variable des Moduls, einen `uniform` seiner Shader oder eine Funktion, die den Wert bekommt. Variablen und Uniforms beginnen dort, wo sie stehen, Funktionen bei 0.

Bei offenem Menü, abgesetzter Brille oder wenn SteamVR seine eigene Geste erkennt, ruhen die Verknüpfungen.

Ohne Brille ist die Maus die rechte Hand, mit Umschalt kommt die linke gespiegelt dazu. Dort wirken die Verknüpfungen nur, solange eine Maustaste oder Umschalt gedrückt ist, damit nicht jede Bewegung der Maus am Bild zieht.

### Trigger und Griff belegen

Wer `left.trigger`, `right.trigger` oder `trigger` verknüpft, bekommt an dieser Hand kein Handlicht mehr. Wer einen Griff verknüpft, schaltet dort das Drehen und den kurzen Druck für „nächstes Visual“ ab. Beide Griffe öffnen dann auch nicht mehr das Menü. Stick, Menütaste und Klatschen gehen weiter.

### Prüfen

`tools/modul.sh test` lässt einen künstlichen Körper alles bewegen und auf die Tasten hämmern. Es meldet, welche Verknüpfung ihr Ziel wie weit bewegt, und wiederholt damit den Blitztest. Das Bild dazu ist `koerper.png`. Eine bestimmte Haltung zeigst du so:

```
KR_POSE=head.x=0.3,right.roll=1.2,right.raised=1 tools/modul.sh bild mein-modul 6
```

Das erneuert auch das Vorschaubild, also danach ohne `KR_POSE` wiederholen.

## Shader

Jeder Shader bindet `res://shaders/common.gdshaderinc` ein. Dort stehen:

| Name | Bedeutung |
| --- | --- |
| `a_bass`, `a_mid`, `a_treb`, `a_energy` | Lautstärke der Bereiche, etwa 0 bis 1 |
| `a_calm` | langsamer Bass. Für Helligkeit diesen nehmen, `a_bass` nur für Bewegung |
| `a_beat` | springt beim Schlag hoch und klingt ab |
| `a_phase` | Zeit, die mit der Musik schneller läuft |
| `spec(x)`, `spec_calm(x)`, `wav(x)` | Spektrum, geglättetes Spektrum und Wellenform, `x` von 0 bis 1 |
| `a_centre` | Mitte des Visuals. Positionen im Raum relativ dazu rechnen |
| `grab` | Drehung durch die Hände. Vom Muster in die Welt: `grab * p`, von der Welt ins Muster: `p * grab` |
| `pull` | herangezogen (1) oder weggeschoben (-1) |
| `lit_by_hand(richtung, schaerfe)` | Licht der Hand, wenn der Trigger gedrückt ist |
| `a_quality`, `fineness()` | über 1.5 ist es die volle Fassung. `fineness()` skaliert Rechenschritte mit der Bildqualität |
| `bump(x)` | weicher Buckel: 1 bei 0, ab 2 fast weg |
| `pal(t)`, `rot(w)`, `noise2`, `noise3`, `hash1` bis `hash3` | Farben, Drehung, Rauschen, Zufall |
| `display(farbe)` | rechnet die Farbe für den jeweiligen Renderer um |

### Vorausschau und Stimmung

Titel von Audius sind schon viele Sekunden vorher geladen. Die App hört sie im Voraus ab und weiß, was kommt. Beim Radio sind es je nach Sender 2 bis 30 Sekunden: Reicht es nur für 2, steigt `a_tension` erst kurz vor dem Drop, und zwar steil. Nur ohne `ffmpeg`, etwa auf der Quest ohne PC, reicht der Blick nicht voraus: Schlagzeug und Stimmung gibt es auch dort, `a_tension`, `a_drop` und `a_pad` bleiben bei 0.

| Name | Bedeutung |
| --- | --- |
| `a_kick`, `a_snare`, `a_hat` | Bassdrum, Snare und Hi-Hat: springen genau beim Anschlag hoch und sind nach ein paar Zehntelsekunden weg. Nur für Bewegung |
| `a_pad` | eine Fläche hat eingesetzt, klingt über Sekunden ab |
| `a_tension` | steigt in den letzten acht Sekunden vor einem Drop auf 1. Gut, um etwas zusammenzuziehen oder den Atem anzuhalten |
| `a_drop` | 1, wenn der Drop fällt, klingt über Sekunden ab |
| `a_wide` | 0 eng und trocken, 1 weit und offen. Für Größe und Abstand |
| `a_bright` | 0 dunkel, 1 hell |
| `a_groove` | wie sehr Kopf und Hände im Takt mitgehen, 0 bis 1. Darf das Bild reicher machen, nie nötig sein |
| `attuned(farbe)` | passt die fertige Farbe an `a_bright` an: dunkel und gedämpft oder hell und leicht. Direkt vor `display()` aufrufen |
| `attuned(farbe, weiß)` | dasselbe mit eigenem Weißanteil bei hellem Klang, sonst 0.17. Was leuchtet und sich überlagert, nimmt weniger, etwa 0.05, sonst wird es weiß |

In GDScript liegt der Titel selbst offen: `Audio.score.events` sind alle Schläge mit Zeit, Art und Stärke, `Audio.score.tones` die Lautstärke von Bass, Körper, Snare-Bereich und Höhen in Dezibel, 100 Werte je Sekunde, beides bis `Audio.score.until`. `Audio.title` ist sein Name, und gehört wird gerade die Stelle `Audio.clock.time + Audio.offset`. Ohne Vorausschau ist das alles leer, dann braucht es einen Ersatz.

`a_wide` und `a_bright` ändern sich langsam und stehen ohne Musik auf 0.5. Dort soll das Visual so aussehen wie ohne sie.

Ohne Musik testen: `KR_WIDE=1 KR_BRIGHT=1 KR_TENSION=0 KR_DROP=0 tools/modul.sh bild mein-modul`. Mit `KR_SHOW=1` läuft alle sechs Sekunden ein Drop mit vollem Stimmungswechsel durch, das ist der strengste Blitztest.

### Einen Höhepunkt bauen

Der Drop ist der Moment, auf den die Musik hinläuft. Ein Visual bekommt dafür **eine** große Geste: Mit `tension` zieht sich etwas zusammen oder hält still, mit `drop` öffnet es sich. In den Quallen halten alle Tiere inne und sinken, dann schlagen sie zugleich. Bei den Chladni-Figuren sammelt sich der Sand auf wenigen Linien und wirbelt auf.

Beides gleitet in eigene Werte und wird nicht direkt verwendet. So steht es in `chladni-figuren/sim.gd`, gekürzt:

```gdscript
var _hush := 0.0  # vor dem Drop: 1 ist der angehaltene Atem
var _fell := Audio.drop
var _fall := INF  # Sekunden seit dem letzten Drop
var _air := 0.0  # wie viel Sand in der Luft ist

func _follow_drop(dt: float) -> void:
	# Ein Drop löst sofort. Bleibt er aus, lockert sich die Figur nur langsam.
	var ease := 0.4 if Audio.tension > _hush else (0.3 if Audio.drop > 0.1 else 1.5)
	_hush = lerpf(_hush, Audio.tension, 1.0 - exp(-dt / ease))
	_fall += dt
	if Audio.drop > _fell + 0.05:  # gesprungen, also ist gerade einer gefallen
		_fall = 0.0
	_fell = Audio.drop
	_air = lerpf(_air, 1.0 - smoothstep(0.5, 2.6, _fall), 1.0 - exp(-dt / 0.12))
```

Worauf es ankommt:

- **Form, Ort und Bewegung tragen die Geste, nicht die Helligkeit.** Auf Standbildern kurz vor und kurz nach dem Drop muss man sie ohne Erklärung erkennen. Weich beginnen, und den Raum um den Kopf nie ruckartig bewegen. Bei `gentle` schwächer.
- **Der Drop kann ausbleiben.** Dann fällt `tension` in Zehntelsekunden auf 0, ohne dass `drop` springt. Nichts darf dabei zurückschnellen, und nichts darf sich aufstauen: Wer viele Dinge warten lässt, lässt sie danach einzeln weitermachen und nicht alle zugleich.
- **Der Drop kann fast ohne Anlauf kommen**, etwa bei einem Radiosender, der nur 2 Sekunden voraus ist, und schon sechs Sekunden später der nächste. `drop` springt je nach Wucht auf 0.2 bis 1, deshalb den Sprung erkennen und keine feste Schwelle nehmen.
- **Ohne Vorausschau bleiben beide auf 0.** Das Visual muss dann genauso gut aussehen.
- **`peaks = true`** setzen, wenn die Geste den Drop wirklich trägt. Sonst wechselt die App gern genau auf den Drop zum nächsten Visual, und die Geste geht in der Überblendung unter.
- Braucht etwas länger als acht Sekunden, frag `Audio.score.coming(Score.DROP, …)`. `trance` beginnt so zwölf Sekunden vorher mit der nächsten Form, damit sie am Drop fertig ist.

`Body.groove` und `a_groove` sind der Höhepunkt, den der Nutzer selbst macht: Geht er im Takt mit, wird das Bild reicher. In den Quallen schlagen dann immer mehr Tiere gemeinsam, in der Partikelgalaxie öffnen und färben sich die Arme. Über mehrere Sekunden gleiten lassen, und immer etwas dazugeben: Wer still sitzt, sieht das Visual wie sonst. Prüfen mit `KR_BODY=2`, damit tanzt ein künstlicher Körper im Takt.

### Überblenden

Zwei Visuals teilen sich beim Wechsel den Raum. Damit das klappt, braucht jeder `fragment()` zwei Zeilen:

```glsl
void fragment() {
	if (gone(WHERE)) discard;
	vec3 c = ...;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}
```

## Was in der Brille anders ist

- **Zwei Augen:** Jedes Auge braucht seinen eigenen Strahl. `(INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz` ist der Ort des Auges. Ohne ihn wirkt alles flach wie eine Tapete.
- **Tiefe:** Muster auf mehreren Schalen oder echte Oberflächen wirken räumlich, eine einzelne Kugel mit Muster nicht.
- **Rundum:** Man kann sich umdrehen. Pole und Nähte dürfen nirgends auffallen.
- **Keine Bilder flach vor dem Gesicht**, und die Kamera bewegt sich nie von allein ruckartig.
- **Tempo:** Die Brille braucht 72 bis 120 Bilder pro Sekunde für zwei Augen. Die Zahl aus `test` stammt vom Mac und einem Auge, sie ist nur ein Anhalt.

## Keine Blitze

Mehr als drei Blitze pro Sekunde können Anfälle auslösen. Helligkeit folgt deshalb nie direkt dem Schlag:

- Bewegung darf auf den Takt reagieren, Helligkeit nur auf `a_calm`, `spec_calm` oder selbst geglättete Werte.
- `tools/modul.sh test` misst bei 90, 128 und 174 Schlägen pro Minute. Gefilmt werden sechs Sekunden kurz nach dem Erscheinen, ohne Hände und bei Verknüpfungen noch einmal mit bewegtem Körper samt Handlicht. Ohne Verknüpfungen geht das mit `KR_BODY=1 tools/flash.sh nummer` (hämmert auf den Trigger) und `KR_BODY=2` (tanzt nur mit). Was später kommt, musst du selbst im Blick haben. Gefilmt wird mit einem künstlichen Takt ohne Vorausschau: Ein Visual, das `Audio.score` zeichnet, zeigt dort nur einen Teil von sich, also sieh es dir auch mit echter Musik an. Das ist eine grobe Prüfung und kein Zertifikat.

## Häufige Fehler

- **`class_name` in einem Modul:** geht nicht, weil zwei Versionen denselben Namen hätten.
- **`res://modules/…` im eigenen Code:** Im Paket liegen die Dateien woanders. `preload("sim.gd")`, `#include "teil.gdshaderinc"` und `folder()` stimmen immer.
- **Das ganze Bild ist schwarz, ohne Meldung:** Meist hat ein Pixel keine gültige Zahl, und die breitet sich aus. `sqrt`, `pow` und `log` mit `max(x, 0.0001)` absichern, `normalize` nie auf einen Nullvektor. Am Rand von Formen können Werte auch knapp unter 0 oder über 1 liegen.
- **Am Mac zu sehen, auf dem PC nicht:** `pow` einer negativen Zahl ist nicht definiert, auch bei `pow(x, 2.0)`. AMD-Karten lassen dann ganze Formen verschwinden. `x * x` oder `bump(x)` nehmen, sonst `pow(max(x, 0.0), …)`.
- **In der leichten Fassung schwarz oder zu langsam:** Mit `rich` und `a_quality` weniger Schritte rechnen.
- **Eine Verknüpfung tut nichts:** Die App nennt den Grund als Warnung in der `.log`, die fertige App in `logs/godot.log`: Quelle oder Ziel gibt es nicht, oder eine Zahl trifft auf einen Vektor. Bei einem Uniform kann auch der Shader selbst einen Fehler haben.
- **Etwas ruckelt beim Erscheinen:** Langsames nach `ahead()` verlegen oder mit `once()` aufheben.

Gute Vorbilder zum Abschauen: `kaleidoskop` (ein Shader), `trance` (geglättete Musik), `strange-attractor` (Form aus dem Code), `lichtrenner` (viele Dinge im Raum), `metaballs` (Greifen und Werfen), `tunnel` und `strange-attractor` (Verknüpfungen), `chladni-figuren` (Teilchen).
