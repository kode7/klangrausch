---
name: klangrausch-modul
description: Baut ein neues Visual-Modul für Klangrausch (Musik-Visuals in VR, Godot 4.8) oder ändert ein bestehendes, von der Idee bis zum geprüften Paket. Nutzen bei "neues Modul", "neues Visual", "bau mir ein Visual, das …", "Modul ändern" oder wenn jemand ein eigenes Pack für Klangrausch erstellen will.
---

# Modul für Klangrausch bauen

Aus einer Beschreibung wird ein Ordner in `app/modules/<id>`, der die Prüfung besteht und gut aussieht. Alle Befehle laufen im Hauptordner des Repos, die Skripte nur auf dem Mac.

Ohne Repo oder auf einem anderen System entsteht das Modul in der App: *Visuals → Katalog → Eigene Module → Neues Modul*. Dann bearbeitest du den Ordner in `eigene-module` (Pfade in `docs/module.md`), und die App zeigt jedes Speichern sofort. Der Blitztest fehlt dort, sag das dazu.

## Ablauf

1. **Lies `docs/module.md` ganz.** Dort stehen Dateien, Funktionen, Shader-Werte und Regeln.
2. **Kläre die Idee.** Fehlt etwas Wesentliches (was man sieht, was die Musik bewegt, was Hände und Kopf verändern), wähle selbst etwas Passendes und nenne es am Ende. Frage nur nach, wenn du gar kein Bild vor Augen hast.
3. **Lies ein Vorbild** unter `app/modules`, das der Idee nahekommt:
   - ein Shader rundum: `kaleidoskop`, `trance`
   - Formen aus dem Code: `strange-attractor`, `oszilloskop-baender`
   - Viele Dinge im Raum: `lichtrenner`
   - Greifen und Werfen: `metaballs`
   - Der Körper steuert: `strange-attractor` (Hände), `tunnel` (Lehnen), `kaleidoskop` (Handgelenke)
   - Teilchen mit Compute-Shader: `chladni-figuren`, `supernova` (nur am PC, deutlich mehr Arbeit)
4. **Lege es an:** `tools/modul.sh neu <id> "<Name>"`. Schreib `description` in `module.json`: ein bis zwei Sätze, was man sieht und was die Hände tun.
5. **Bau es** in kleinen Schritten und prüfe nach jedem größeren: `tools/modul.sh test <id>`. Das dauert höchstens eine Minute und öffnet kurz Fenster.
6. **Sieh dir die Bilder an** (`shots/<id>/voll.png`, `hand.png`, `koerper.png`, `leicht.png`). `ALLES OK` heißt nur, dass es läuft, nicht dass es gut aussieht. Verbessere, was nicht zur Idee passt. Was erst nach Minuten passiert, siehst du mit `tools/modul.sh bild <id> 60` oder indem du die Startzeit im Code kurz veränderst.
7. **Erneuere das Vorschaubild:** `tools/modul.sh bild <id> <Sekunden>` zu einem Zeitpunkt, der das Modul gut zeigt. Sieh es dir an.
8. **Zeig das Ergebnis:** Bild, was man sieht, was die Hände tun, was du selbst entschieden hast und was nicht geprüft ist. Wie es sich in der Brille anfühlt und wie schnell es dort läuft, weißt du nicht. Sag auch, wie es zu anderen kommt: Ordner nach `eigene-module` kopieren, dann in der App „Weitergeben“, oder ein Pull Request für den Katalog.

## Woran gute Module zu erkennen sind

- Man steht an einem Ort: Der Platz zum Tanzen liegt auf `Body.ground`, antwortet auf `Body.steps`, und ringsum ist etwas zu sehen. Siehe „Der Platz zum Tanzen“ in `docs/module.md`. Damit fängt der Entwurf an.
- Es hat Tiefe: mehrere Schalen, echte Flächen oder Strahlen aus beiden Augen. Ein flaches Muster auf einer Kugel reicht nicht.
- Die Musik ist ohne Erklärung zu sehen, aber vor allem in der Bewegung.
- Es verändert sich über Minuten und nicht nur im Takt.
- Es hat einen Höhepunkt: eine einzige große Geste, die mit `tension` den Atem anhält und sich mit `drop` öffnet, getragen von Form und Bewegung, nicht von Helligkeit. Dann `peaks = true`. Sie hält es aus, wenn der Drop ausbleibt oder ohne Anlauf kommt, siehe „Einen Höhepunkt bauen“ in `docs/module.md`.
- Dunkle Flächen lassen die hellen wirken. Farben sind gewählt und nicht der ganze Regenbogen auf einmal.
- Der Körper verändert etwas, das zur Bewegung passt: auseinander macht größer, lehnen lenkt, drehen dreht. Lieber eine Verknüpfung, die man sofort versteht, als fünf.
- Es ist etwas Eigenes und kein Abklatsch eines Vorbilds.

## Feste Regeln

- Helligkeit folgt nie direkt `a_beat` oder `a_bass`. Besteht der Blitztest nicht, ändere das Visual und nie die Prüfung.
- Alles vom Körper läuft über `link()`, siehe „Der Körper steuert“ in `docs/module.md`. Verknüpfungen, die heller oder dunkler machen, brauchen `.light()`. Hände brauchen fast immer `.only("…raised")`.
- Die Gesten bedeuten überall dasselbe, siehe „Die Sprache der Hände“ in `docs/module.md`: Greifen hält, zieht und schubst ein einzelnes Ding (`catch()`), Kneifen gibt Energie hinein. Steht man mitten in der Szene, setz `room = true`: Den Raum darf nie eine Hand drehen, davon wird einem sofort schlecht.
- Trigger und Griff nur mit `link()` belegen, wenn die Idee es braucht: Damit fallen Handlicht und der kurze Griffdruck an dieser Hand weg.
- Ändere nichts außerhalb von `app/modules/<id>`. Fehlt etwas in `Visual` oder `common.gdshaderinc`, sag es, statt es dort einzubauen: Davon hängen alle Module ab.
- Kein `class_name`, keine Pfade mit `res://modules/`, keine Zugriffe auf Dateien, Netz oder andere Programme.
- Shader und Code selbst schreiben. Diente etwas Fremdes als Anregung, steht es mit `"use": "idea"` in `sources`. Fremder Code nur, wenn der Nutzer das will und die Lizenz es erlaubt, siehe „Lizenz und Vorlagen“ in `docs/module.md`. Verbietet sie Änderung oder Weitergabe, wird er nicht benutzt.
- Bei einem Modul, das schon veröffentlicht ist, erhöhe `version`.
- Installieren auf dem Gaming-PC (`tools/modul.sh pc <id>`), Commit und Veröffentlichen nur, wenn danach gefragt wurde.
