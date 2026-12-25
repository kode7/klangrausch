# Klangrausch

Musik-Visuals für PC-VR in der Tradition von MilkDrop: SteamVR unter Linux und SteamOS, gebaut mit Godot 4.8 und OpenXR.
Eine schlankere Fassung läuft auch ohne PC direkt auf der Quest 3. Das Projekt hieß bis Dezember 2026 QuestDrop.

**Warnung:** Die App zeigt bewegte Muster und pulsierendes Licht im ganzen Blickfeld. Bei Photosensitivität oder
Epilepsie nicht benutzen. `tools/flash.sh` prüft die Visuals grob gegen die WCAG-Grenze von drei Blitzen pro Sekunde, ersetzt aber keine zertifizierte Prüfung.

## SteamVR (SteamOS)

1. Einmalig `tools/setup.sh` (siehe unten). `./deploy-steamos.sh [user@host]` baut auf dem Mac und kopiert per ssh nach `~/Games/Klangrausch`. Eigene Adresse dauerhaft: `PC=user@host` in `tools/pc.env`.
2. Quest per Steam Link verbinden, SteamVR starten, dann Klangrausch aus der VR-Bibliothek (`tools/register.py` meldet es dort an, das Deploy ruft es auf).
   **Radio:** im Menü unter Musik (`app/scripts/radio.gd`, Test: `tools/radiotest.sh`).
   **Audius:** ebenfalls unter Musik. Charts nach Genre, Suche und ganze Titel aus dem offenen Netzwerk [Audius](https://audius.co), ohne Anmeldung.
   Braucht `ffmpeg` (auf SteamOS vorhanden), deshalb bisher nur am PC, nicht in der Quest-Fassung.
3. Unter Musik öffnet **SoundCloud** die Webseite auf einer Tafel in VR (unsichtbares Chromium: `flatpak install --user flathub org.chromium.Chromium`; eigenes Profil in `~/.var/app/org.chromium.Chromium/data/klangrausch`; Test: `tools/webtest.sh`). **PC-Ton** hört auf alles, was der PC abspielt.

Am PC läuft Vulkan mit GPU-Simulation (Visuals "Supernova" und "Chladni-Figuren") und feineren Details.
Startet kein Bild in der Brille: `./klangrausch.sh --rendering-method gl_compatibility` nutzt die leichte OpenGL-Fassung.
Das Log liegt in `~/Games/Klangrausch/klangrausch.log`.

## Quest direkt und Entwicklung

- `./build.sh` baut `build/klangrausch.apk`, `./build.sh --install` spielt sie zusätzlich auf die Quest und startet sie.
- `tools/setup.sh` lädt die komplette Toolchain nach `.tools/`. Ordner löschen entfernt alles. Voraussetzung: Homebrew `openjdk@21`.
- Vorschau am Mac: `.tools/godot/Godot.app/Contents/MacOS/Godot --path app` (Pfeiltasten: Visual, M: Menü, Leertaste: Pause).
- Blitzfrequenz messen: `SHOT_DIR=… Godot --path app --xr-mode off --fixed-fps 60 -- --flash`, dann `tools/flashcheck.py …/*.lum`.
- Screenshots aller Visuals: dasselbe mit `-- --shots`, Ausgabe in `shots/`.

## Intro

Fertige Fassungen (`--export-release`, also auch `./deploy-steamos.sh`) beginnen mit einem Intro von zwölf Sekunden. Jede Taste überspringt es.
Beim Entwickeln fehlt es: aus dem Editor heraus, in Debug-Fassungen, in allen Tests und beim Neustart mit `tools/pcrun.sh`. `KR_INTRO=1` zeigt es trotzdem, `KR_INTRO=0` lässt es weg.

- `app/scripts/intro.gd`: Ablauf in Schlägen, `app/shaders/intro.gdshader`: 81 Linien, aus denen der Name tritt
- `tools/make_intro.py app/intro`: erzeugt Klang und Schriftrelief, `tools/introtest.sh`: Bilder und Blitztest

## Steuerung

| Taste | Wirkung |
|---|---|
| Trigger | Klicken / Ziehen |
| Stick links/rechts | Visual wechseln |
| Eine Griff-Taste kurz drücken | Nächstes Visual |
| Eine Griff-Taste halten und die Hand bewegen | Visual greifen, drehen, heranholen; Attractor und Metaballs drehen sich dabei um ihre eigene Mitte; im Lichtrenner die nächste Abzweigung wählen; in der Supernova Teilchen einsammeln; eine Metaball-Kugel nehmen und werfen |
| Trigger halten | Etwas hinzufügen: Teilchen, Fäden, Licht in den Spiegeln, eine neue Metaball-Kugel an der Hand; im Funkenflug den Funken locken |
| Stick hoch/runter | Scrollen |
| A / X | Play / Pause |
| Auf Supernova oder Galaxie zeigen, schwenken | Wind, Partikel wegwischen |
| Dabei Trigger halten | Partikel ausstoßen |
| B / Y | Menü ein-/ausblenden |
| Beide Griff-Tasten 1 Sekunde halten | Verborgenes Menü öffnen |

Das Menü erscheint immer am unteren Rand des Blickfelds, auch im Liegen. Ist es offen, aber außer Sicht, holt B / Y es her.
Es verschwindet nach 6 Sekunden, wenn niemand darauf zeigt.

## Menü

Eine schmale Leiste zeigt, welche Musik und welches Visual läuft. Musik, Visuals und Einstellungen klappen daraus auf, immer nur eins.
Unter Visuals liegen die eingeschalteten auf einer Linie, in dieser Reihenfolge laufen sie. „Ändern“: antippen schaltet aus oder ein, ziehen verschiebt. „Mischen“ würfelt neu.
Zwei Themen (Einstellungen, Menü-Stil): Klavierlack und Tokyo Neon. Gespeichert in `user://klangrausch.cfg`.

- `app/scripts/menu.gd`: Aufbau, `ui.gd`: Bausteine, `look.gd`: Themen, `app/shaders/panel.gdshader`: Lack und Neonröhren
- `tools/menutest.sh` klickt alles durch, `tools/uitest.sh` macht Bilder nach `shots/ui_*.png`
- Schriften in `app/fonts` (M PLUS 1, Chakra Petch, Tilt Neon), alle unter der OFL

## Musik

MP3, OGG oder WAV in den Ordner `Music` der Quest:
`.tools/sdk/platform-tools/adb push titel.mp3 /sdcard/Music/`

Quest-Version: SoundCloud läuft als normale Website in einem WebView. Die App liest nur Spektrum und
Wellenform des laufenden Tons mit und speichert kein Audio.

### Audius

- `app/scripts/audius.gd`: Listen, Suche und Reihenfolge, `net_player.gd`: spielt Titel ab, während sie noch laden, `audius_shelf.gd`: das Feld im Menü
- `tools/audiustest.sh` prüft Listen, Ton, Pause, Verbindungsabbruch und Titelwechsel gegen das echte Netzwerk
- Gesendet werden nur Genre, Suchwort oder Titelnummer und der App-Name „Klangrausch“. Listen und Musik bleiben im Arbeitsspeicher, nichts landet auf der Platte.
- Wer Audius darüber nutzt, für den gelten dessen [API-Bedingungen](https://audius.co/legal/api-terms) und [Datenschutzhinweise](https://audius.co/legal/privacy-policy).

## Aufbau

- `app/scripts/audio.gd`: Quelle zu 64 Bändern, Wellenform, Beat, Shader-Werte
- `app/scripts/visuals.gd`, `app/shaders/`: die 13 Visuals (OpenGL-Fassung: zehn)
- `app/scripts/arena.gd`, `app/shaders/arena_*`: "Lichtrenner", Fahrt durch die Neonstadt, Abbiegen am Taktanfang
- `app/shaders/threads*.gdshader*`, `Visuals._step_threads`: "Fadenspiel", sechs Figuren aus geraden Fäden, abwechselnd hell auf dunkel und dunkel auf hell
- `app/shaders/story.gdshader`, `Visuals._step_story`: "Funkenflug", eine Geschichte in fünf Kapiteln und 32 Sekunden nach Art der 64K-Demos
- `app/shaders/arena_rays.gdshaderinc`: Raytracing im Lichtrenner (im Shader gerechnet, ohne die RT-Kerne der Karte); in den Metaballs steht es in deren Shader
- Einstellungen "Effektstärke" (Auflösung, Rechenschritte, Teilchenzahl) und "Raytracing": `Visuals.level`, `Visuals.traced`
- `tools/icon.py`: zeichnet das Logo `app/icon.png`; `tools/gputest.sh`: Grafiklast am PC ohne Brille
- `app/scripts/chladni.gd`, `app/compute/chladni_sand.glsl`: "Chladni-Figuren", die Tonhöhe wählt das Muster
- `app/scripts/browser.gd`, `android/`: SoundCloud-Panel (WebView auf OpenXR-Fläche)

## Lizenz

MIT, siehe `LICENSE`. Ausgenommen sind die Schriften in `app/fonts` (SIL Open Font License 1.1, Texte liegen daneben).
Godot und das Plugin Godot OpenXR Vendors gehören nicht zum Repo, `tools/setup.sh` lädt sie herunter.
Kein Bezug zu MilkDrop, Winamp, Meta, Valve, SoundCloud oder Audius.
