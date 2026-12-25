# Eigene Module bauen

Ein Modul ist ein Visual: ein Ordner mit etwas GDScript, Shadern und einem Vorschaubild. Klangrausch findet es beim Start von selbst.
Diese Anleitung gilt für Schnittstelle 1 (`"api": 1`) und Godot 4.8.

Ein Modul ist Programmcode und darf alles, was die App darf. Nimm deshalb nur Module von Leuten, denen du vertraust.

## Schnellstart

Einmalig `tools/setup.sh`, danach auf dem Mac:

```
tools/modul.sh neu mein-modul "Mein Modul"
tools/modul.sh test mein-modul
```

`neu` legt `app/modules/mein-modul` aus einer Vorlage an, die schon läuft. `test` prüft das Modul als fertiges Paket und legt Bilder nach `shots/mein-modul/`:

| Bild | Was es zeigt |
| --- | --- |
| `voll.png` | die volle Fassung am PC |
| `hand.png` | dieselbe, während eine Hand sie dreht |
| `leicht.png` | die leichte OpenGL-Fassung, wie auf der Quest |

Am Ende steht `ALLES OK` oder was zu beheben ist. Die Meldungen der App liegen als `.log` daneben. Fehlt das Vorschaubild, entsteht es dabei. `tools/modul.sh bild mein-modul 8` macht es neu, acht Sekunden nach dem Start des Visuals.

## So kommt es in die App

- **Am Mac:** Der Ordner in `app/modules` genügt. Beim nächsten Start steht das Modul auf der Linie ganz hinten.
- **Auf dem Gaming-PC:** `tools/modul.sh pc mein-modul` legt es dort ab, ohne die App neu zu bauen. Es erscheint beim nächsten Start.
- **Fest eingebaut:** `./deploy-steamos.sh` und `./build.sh` nehmen alles aus `app/modules` mit.
- **In den Katalog:** `tools/modules.sh serve` packt alle Module und zeigt sie unter <http://localhost:8750>.

Im VR-Menü lassen sich Module noch nicht aus dem Katalog holen.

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
| `id` | wie der Ordner: Kleinbuchstaben, Ziffern, Bindestrich, 2 bis 40 Zeichen |
| `name`, `description`, `author` | was Menü und Katalog zeigen |
| `version` | drei Zahlen, zum Beispiel `1.0.0`. Jede Änderung an etwas Veröffentlichtem braucht eine höhere |
| `published` | Datum als `2026-12-25` |
| `expires` | letzter Tag, an dem es gilt, oder `null` für unbegrenzt |
| `api`, `engine` | `1` und `"4.8"`. Passen sie nicht, übergeht die App das Modul |
| `needs` | `["compute"]`, wenn es Compute-Shader braucht, sonst `[]` |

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
| `sharpness` | Anteil der vollen Auflösung. Weiche Bilder kommen mit 0.7 aus und laufen schneller. Unter 1 gibt es keine Kantenglättung, dünne Linien brauchen also 1 |
| `lasting` | Namen von Variablen, die weiterlaufen, wenn das Visual wiederkommt |
| `whole` | `true`: Die Hände drehen das ganze Visual. Sonst drehen die Shader selbst mit `grab` |
| `pinned` | dieser Teil bleibt an seinem Platz und dreht sich um die eigene Mitte |
| `roam` | wie viele Meter man sich im Stehmodus von der Mitte entfernen kann, bevor das Visual mitkommt, sonst 2. Kleiner setzen, wenn es von der Seite zerfällt. Prüfen mit `KR_HEAD=1.1,-0.35,-0.9` vor dem Bildtest |
| `settles` | wie schnell ein Schubs der Hände ausläuft |

Diese Werte bekommst du:

| Wert | Bedeutung |
| --- | --- |
| `rich`, `level`, `rays` | volle Fassung am PC, Effektstärke 0 bis 2, Raytracing gewünscht |
| `mats` | alle Materialien in der Reihenfolge, in der sie entstanden sind |
| `kept` | was `ahead()` und `once()` aufgehoben haben |
| `grab`, `pull` | Drehung und Abstand durch die Hände. In `step()` noch vom Bild davor, in `turned()` aktuell |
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
| `Audio.bands` | 64 Bänder von tief nach hoch |
| `Audio.beat` | springt beim Schlag auf 1 und klingt ab |
| `Audio.beat_count` | zählt die Schläge. Hat sich die Zahl geändert, war gerade einer |
| `Audio.phase` | Zeit, die mit der Musik schneller läuft |
| `Audio.surge` | Tempofaktor um 1: schnell auf dem Schlag, ruhig davor |
| `Audio.clock.period` | Sekunden je Schlag |

### Hände in GDScript

Meistens reicht, was die Shader bekommen. Für mehr:

| Wert | Bedeutung |
| --- | --- |
| `host.lamps[i]` | `xyz` ist die Richtung, in die die Hand mit gedrücktem Trigger zeigt, `w` die geglättete Stärke |
| `host.grips[i]` | ob der Griff gedrückt ist |
| `GpuSim.hands` | Strahl jeder Hand: `from`, `to`, `on`, und `grab` für den Trigger. Kann leer sein |
| `host.leading(self)` | falsch, wenn das Visual gerade verschwindet. Dann nicht mehr auf Hände reagieren |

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
| `a_quality`, `fineness()` | über 1.5 ist es die volle Fassung. `fineness()` skaliert Rechenschritte mit der Effektstärke |
| `bump(x)` | weicher Buckel: 1 bei 0, ab 2 fast weg |
| `pal(t)`, `rot(w)`, `noise2`, `noise3`, `hash1` bis `hash3` | Farben, Drehung, Rauschen, Zufall |
| `display(farbe)` | rechnet die Farbe für den jeweiligen Renderer um |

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
- `tools/modul.sh test` misst bei 90, 128 und 174 Schlägen pro Minute. Gefilmt werden sechs Sekunden kurz nach dem Erscheinen, ohne Hände. Was später kommt oder durch den Trigger entsteht, musst du selbst im Blick haben. Das ist eine grobe Prüfung und kein Zertifikat.

## Häufige Fehler

- **`class_name` in einem Modul:** geht nicht, weil zwei Versionen denselben Namen hätten.
- **`res://modules/…` im eigenen Code:** Im Paket liegen die Dateien woanders. `preload("sim.gd")`, `#include "teil.gdshaderinc"` und `folder()` stimmen immer.
- **Das ganze Bild ist schwarz, ohne Meldung:** Meist hat ein Pixel keine gültige Zahl, und die breitet sich aus. `sqrt`, `pow` und `log` mit `max(x, 0.0001)` absichern, `normalize` nie auf einen Nullvektor. Am Rand von Formen können Werte auch knapp unter 0 oder über 1 liegen.
- **Am Mac zu sehen, auf dem PC nicht:** `pow` einer negativen Zahl ist nicht definiert, auch bei `pow(x, 2.0)`. AMD-Karten lassen dann ganze Formen verschwinden. `x * x` oder `bump(x)` nehmen, sonst `pow(max(x, 0.0), …)`.
- **In der leichten Fassung schwarz oder zu langsam:** Mit `rich` und `a_quality` weniger Schritte rechnen.
- **Etwas ruckelt beim Erscheinen:** Langsames nach `ahead()` verlegen oder mit `once()` aufheben.

Gute Vorbilder zum Abschauen: `kaleidoskop` (ein Shader), `trance` (geglättete Musik), `strange-attractor` (Form aus dem Code), `lichtrenner` (viele Dinge im Raum), `metaballs` (Hände), `chladni-figuren` (Teilchen).
