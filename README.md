# Klangrausch

Musik-Visuals für PC-VR in der Tradition von MilkDrop: SteamVR unter Windows, Linux und SteamOS, gebaut mit Godot 4.8 und OpenXR.
Ohne Brille läuft es als Player im Fenster, mit der Maus als Hand.
Webseite mit Download: <https://kode7.github.io/klangrausch/>
Eine schlankere Fassung läuft auch ohne PC direkt auf der Quest 3, sie ist ein Versuch. Das Projekt hieß bis Dezember 2026 QuestDrop.

**Warnung:** Die App zeigt bewegte Muster und pulsierendes Licht im ganzen Blickfeld. Bei Photosensitivität oder
Epilepsie nicht benutzen. `tools/flash.sh` prüft die Visuals grob gegen die WCAG-Grenze von drei Blitzen pro Sekunde, ersetzt aber keine zertifizierte Prüfung.

## Installieren

Alles liegt unter [Releases](https://github.com/kode7/klangrausch/releases). Keine der Fassungen ist bei Microsoft, Apple oder Meta angemeldet, deshalb warnen die Systeme beim ersten Start.

### Windows

1. `Klangrausch-Setup.exe` öffnen. Windows warnt: „Weitere Informationen“, dann „Trotzdem ausführen“.
2. Brille mit SteamVR verbinden, zum Beispiel eine Quest 3 über Steam Link.
3. In der Brille die SteamVR-Bibliothek öffnen und Klangrausch starten.

Das Symbol auf dem Desktop öffnet Klangrausch [im Fenster](#im-fenster), dafür braucht es weder Brille noch SteamVR. Von dort führt *Einstellungen → In die VR-Brille* hinüber: Die App startet neu und spielt an derselben Stelle weiter. Im Startmenü gibt es außerdem „Klangrausch in der Brille“.

Der Installer braucht keine Administratorrechte und bringt alles mit, auch `ffmpeg` für Radio und Audius. Die ZIP-Datei daneben ist dasselbe ohne Installation.

**Neue Fassung:** Klangrausch beenden und auf jedem System einfach die neue über die alte installieren oder entpacken. Einstellungen, Playlists und eigene Module liegen woanders und bleiben.

### Linux

1. `klangrausch-…-linux.tar.gz` dorthin entpacken, wo der Ordner bleiben soll, und darin einmal `./einrichten.sh` ausführen.
2. Im Startmenü stehen danach „Klangrausch“ fürs Fenster und „Klangrausch in der Brille“. Läuft SteamVR beim Einrichten, steht es auch in der SteamVR-Bibliothek.

Radio und Audius brauchen `ffmpeg` aus der Paketverwaltung, auf SteamOS ist es schon da. `./einrichten.sh --weg` nimmt die Einträge wieder heraus, den in der SteamVR-Bibliothek nur, wenn SteamVR läuft.

### macOS

1. `klangrausch-…-mac.zip` entpacken, die App in den Ordner „Programme“ ziehen und öffnen. macOS hält sie auf: Meldung schließen.
2. *Systemeinstellungen → Datenschutz & Sicherheit*, unten bei Klangrausch „Dennoch öffnen“.

Radio und Audius brauchen `ffmpeg` (`brew install ffmpeg`). Auf Intel-Macs übersetzt Homebrew es selbst, das kann weit über eine Viertelstunde dauern. SteamVR gibt es am Mac nicht, nur [das Fenster](#im-fenster) und [3D-Brillen](#3d-brille).

### Quest 3 ohne PC

1. Einmalig bei [Meta](https://developers.meta.com/horizon/) als Entwickler registrieren, das ist kostenlos. Danach in der Handy-App Meta Horizon den Entwicklermodus der Brille einschalten.
2. `klangrausch-…-quest.apk` mit [SideQuest](https://sidequestvr.com) oder `adb install` auf die Brille spielen. Klangrausch liegt dann unter „Unbekannte Quellen“.
3. Eigene Titel (MP3, OGG, WAV) in den Ordner `Music` der Brille legen. Radio und Audius gibt es dort nicht.

Das ist ein Versuch: 18 der 21 Visuals in einfacherer Grafik, und diese Fassung lief bisher auf keiner echten Quest. Schöner ist es vom PC aus.

### Eine neue Fassung herausgeben

Zuerst die Nummer in `app/project.godot` erhöhen, für die Quest auch `version/code` in `app/export_presets.cfg`, und in `NEUES.md` schreiben, was neu ist. `tools/release.sh` baut auf dem Mac alle vier Pakete nach `build/release`, sie kommen in einen Release-Entwurf. Dann laufen zwei Prüfungen bei GitHub:

- `gh workflow run windows.yml -f tag=<tag>` ergänzt in der ZIP-Datei `ffmpeg`, baut den Installer und probiert beides auf einem Windows-Rechner aus (Installation, SteamVR-Bibliothek, Radio, ohne Brille).
- `gh workflow run packages.yml -f tag=<tag>` probiert Linux (Einrichten, Radio, ein Bild) und den Mac (Signatur, Radio).

Beide lassen das Paket auch sich selbst erneuern. Ist der Entwurf veröffentlicht, folgt `tools/pages.sh`: Erst damit erfahren die Apps draußen von der neuen Fassung.

## Entwickeln für SteamVR auf SteamOS

1. Einmalig `tools/setup.sh` (siehe unten). `./deploy-steamos.sh [user@host]` baut auf dem Mac und kopiert per ssh nach `~/Games/Klangrausch`. Eigene Adresse dauerhaft: `PC=user@host` in `tools/pc.env`.
2. Quest per Steam Link verbinden, SteamVR starten, dann Klangrausch aus der VR-Bibliothek (`tools/register.py` meldet es dort an, das Deploy ruft es auf).
3. Musik kommt aus dem Menü: **Radio** (sechzehn Sender) und **Audius** (Charts nach Genre, Suche und ganze Titel aus dem offenen Netzwerk [Audius](https://audius.co), ohne Anmeldung). Beides braucht `ffmpeg`, das auf SteamOS schon da ist.

Am PC läuft Vulkan mit GPU-Simulation (Visuals "Supernova" und "Chladni-Figuren") und feineren Details.
Startet kein Bild in der Brille: `./klangrausch.sh --rendering-method gl_compatibility` nutzt die leichte OpenGL-Fassung.
Das Log liegt in `~/Games/Klangrausch/klangrausch.log`.

## Entwickeln

- `./build.sh` baut `build/klangrausch.apk` für die Quest, `./build.sh --install` spielt sie zusätzlich auf die Quest und startet sie.
- `tools/setup.sh` lädt die komplette Toolchain nach `.tools/`. Ordner löschen entfernt alles. Voraussetzung: Homebrew `openjdk@21`.
- Vorschau am Mac: `.tools/godot/Godot.app/Contents/MacOS/Godot --path app` (Tasten stehen unter [Im Fenster](#im-fenster)), nach dem Herunterladen einmal vorher dasselbe mit `--headless --import`.
- Blitzfrequenz messen: `SHOT_DIR=… Godot --path app --xr-mode off --fixed-fps 60 -- --flash`, dann `tools/flashcheck.py …/*.lum`.
- Screenshots aller Visuals: dasselbe mit `-- --shots`, Ausgabe in `shots/`.

## Intro

Fertige Fassungen (`--export-release`, also auch `./deploy-steamos.sh`) beginnen mit einem Intro von zwölf Sekunden, im Fenster nur beim ersten Mal. Jede Taste und jeder Klick überspringt es.
Beim Entwickeln fehlt es: aus dem Editor heraus, in Debug-Fassungen, in allen Tests und beim Neustart mit `tools/pcrun.sh`. `KR_INTRO=1` zeigt es trotzdem, `KR_INTRO=0` lässt es weg.

- `app/scripts/intro.gd`: Ablauf in Schlägen, `app/shaders/intro.gdshader`: 81 Linien, aus denen der Name tritt
- `tools/make_intro.py app/intro [song.wav]`: erzeugt das Schriftrelief und schneidet die Musik zu, `tools/introtest.sh`: Bilder und Blitztest
- Musik: „junglone“ von cinameng, [CC0](https://opengameart.org/content/junglone), gekürzt und mit weniger Bass

## Steuerung

| Taste | Wirkung |
|---|---|
| Trigger | Klicken / Ziehen |
| Stick links/rechts | Visual wechseln |
| Eine Griff-Taste kurz drücken | Nächstes Visual |
| Griff-Taste halten | **Greifen**: festhalten, worauf die Hand zeigt, heranziehen, wegschieben, loslassen. Eine Qualle, eine Säule, ein Mond, ein Feuer, die Fäden; mit beiden Händen der Lenker im Lichtrenner. Der Raum, in dem man steht, dreht sich dabei nie |
| Die Hände bewegen, ohne zu drücken | Ein schwächeres Handlicht: Fäden, Quallen und Muster folgen der Hand |
| Trigger halten | **Energie geben**: Teilchen, Licht, neue Fäden, eine Metaball-Kugel, eine größere Flamme; im Mondmeer springen zwei Delfine über dich hinweg |
| Stick hoch/runter | Scrollen |
| A / X | Play / Pause |
| Auf Supernova oder Galaxie zeigen, schwenken | Wind, Partikel wegwischen |
| Dabei Trigger halten | Partikel ausstoßen |
| B / Y | Menü ein-/ausblenden |
| Beide Griff-Tasten 1 Sekunde halten, Hände unten und ruhig | Verborgenes Menü öffnen |

Die Bassdrum ist in den Controllern zu spüren, kurz und leise, beim Drop einmal lang, in Pausen der Musik gar nicht. *Einstellungen → Puls in den Händen*: aus, sanft oder kräftig.

### Bloße Hände

Alles geht auch ganz ohne Controller:

| Geste | Wirkung |
| --- | --- |
| Daumen und Zeigefinger kneifen | Energie geben, wie der Trigger |
| Faust | greifen, heranziehen, wegschieben |
| Daumen und Mittelfinger eine halbe Sekunde kneifen | Menü ein-/ausblenden |
| Zweimal schnell klatschen, dann kurz still | Nächstes Visual. Wer im Takt mitklatscht, schaltet nichts |
| Daumen und kleinen Finger eine halbe Sekunde kneifen | Voriges Visual |
| Im Menü | zeigen und kneifen, oder mit dem Zeigefinger antippen. Es zählt, worauf der Strahl vor dem Kneifen zeigte |
| Im Menü kneifen und ziehen, oder mit dem Finger wischen | Listen bewegen (oder mit den Pfeilen daneben) |

Welche Geste was tut, lässt sich unter *Einstellungen → Handgesten* ändern oder abschalten, nur das Menü behält immer eine. Jede Hand trägt einen Lichtpunkt, der im Takt atmet, auch mit Controller. Er leuchtet auf, sobald eine Geste erkannt ist, und bei denen zum Halten schließt sich ein Ring darum. Zeigt die Handfläche zum Gesicht, gehören Daumen und Zeigefinger der Brille: links öffnen sie das Menü von SteamVR.

Was man greift, hängt wie an einem Gummiband: Es kommt in Schwung, holt nach, schwingt etwas über und legt den halben Weg der Hand zurück. Losgelassen läuft es von selbst aus.

Den Strange Attractor halten zwei erhobene Hände zwischen sich: auseinander wird er größer, zusammen kleiner, das geht auch mit Controllern. Im Tunnel fliegt in die Kurve, wer sich zur Seite lehnt, duckt oder streckt. Mit der Faust zieht man sich an seinen Wänden voran. Im Kaleidoskop verdrehen erhobene Hände die Spiegel gegeneinander: links die großen Formen, rechts die feinen. Die Faust zieht das Relief heran oder drückt es weg.

Im Lichtrenner nehmen zwei Fäuste den Lenker. Dann fährt man so schnell wie die anderen und biegt nur im rechten Winkel ab: kurz drehen oder neigen, an der nächsten Kreuzung geht es herum. In Trance formen die Finger das Muster vor der Hand: gestreckt weite Arme, gespreizt eine Blüte, als Faust ein Strudel. Controller melden kein Spreizen, dort fehlt die Blüte. In der Partikelgalaxie zieht eine Faust die Sterne an wie eine eigene Masse.

Wer im Takt mitgeht, mit dem Kopf oder den Händen, verändert manche Visuals: In der Partikelgalaxie öffnen sich die Arme, die Quallen tanzen mit, die Supernova bekommt mehr Farben. Das wächst über Sekunden und klingt ebenso langsam wieder ab. Still sitzen kostet nichts.

### Stehen und Sitzen

*Einstellungen → Haltung*: Im **Stehen** (6 DOF) bleiben die Visuals im Raum, und man kann in ihnen umhergehen. Im **Sitzen** (3 DOF) zählt nur die Drehung des Kopfes, das Bild kommt mit.

Das Menü erscheint immer am unteren Rand des Blickfelds, auch im Liegen. Ist es offen, aber außer Sicht, holt B / Y es her.
Es verschwindet nach 6 Sekunden, wenn niemand darauf zeigt. Solange es in der Brille offen ist, wechselt kein Visual von selbst. Sind die Einstellungen länger als das Blatt, lassen sie sich ziehen wie die Titelliste. Von selbst geht es nur auf, wenn nach dem Start keine Musik kommt. Was die Hände noch nie getan haben, sagt eine Zeile am unteren Bildrand: Menü, greifen, Energie geben, nächstes Visual. Jede kommt einmal, die fürs Menü höchstens zweimal, dann ist Ruhe.

Wer nach dem Aufsetzen erst an seinen Platz geht, nimmt die Visuals mit. Sobald man steht, bleiben sie im Raum.

### Eigener Körper

*Einstellungen → Eigener Körper*: nur die Hände (so ist es eingestellt), Arme und Hände, der Oberkörper, ganz mit Beinen oder gar nichts. Die Hände folgen Gelenk für Gelenk der Brille, in der eigenen Größe. Kneifen lässt Daumen und Zeigefinger leuchten, die Faust die ganze Hand. Ellbogen, Knie und Füße berechnet die App aus Kopf und Handgelenken, sie sind also geschätzt.

### Brille absetzen

Wer die Brille absetzt, dem blendet die Musik in zwei Sekunden aus und wartet, Bild und Takt stehen so lange still. Beim Aufsetzen geht es an derselben Stelle weiter. Ein Sender läuft inzwischen weiter: Nach mehr als 20 Sekunden steigt die App neu ein. Kurzes Verrutschen zählt nicht, und wer vorher selbst auf Pause gedrückt hat, bekommt auch danach keine Musik. Play (A / X, am PC die Leertaste) spielt trotzdem. Meldet eine Laufzeit nicht, ob jemand die Brille trägt, läuft alles weiter wie immer.

- `app/scripts/off_head.gd` entscheidet, `main.gd` führt es aus. `tools/offtest.sh` spielt alle Fälle ohne Brille durch

### Der erste Start

Beim allerersten Start fragt die App, bevor das erste Bild kommt: „Los“ oder „Lieber ruhig“. „Lieber ruhig“ beginnt mit der Playlist „Ruhe“, gedämpftem Licht und sanfterer Fahrt. Alles lässt sich einzeln ändern: *Einstellungen → Ruhige Fahrt* (sanftere Kurven, nichts rast vorbei) und *Einstellungen → Licht* (voll, gedämpft, dunkel).

## Im Fenster

Das Visual füllt das Fenster, unten liegt ein Pult mit Titel, Fortschritt, Lautstärke und den drei Blättern des Menüs. Ruht die Maus drei Sekunden, verschwinden Pult und Mauszeiger. Was man im Katalog anklickt, läuft sofort hinter dem Blatt.

| Maus | Wirkung |
|---|---|
| Linke Taste halten und ziehen | greifen, drehen, werfen |
| Rechte Taste (oder Alt und linke) | wie der Trigger: Licht, Teilchen, Kugeln |
| Mausrad | näher und weiter |
| Umschalt halten | beide Hände heben, gespiegelt um die Mitte |
| Mittlere Taste (oder Strg und linke) | umsehen, Pos1 schaut wieder geradeaus |
| Doppelklick | Vollbild |

| Taste | Wirkung |
|---|---|
| Leertaste | Pause |
| Links, Rechts | Visual wechseln, mit Umschalt 10 Sekunden springen |
| N, P | nächster, voriger Titel. Die Medientasten gehen auch, solange das Fenster vorn ist |
| Hoch, Runter, 0 | Lautstärke, stumm |
| 1, 2, 3 | Musik, Visuals, Einstellungen |
| Strg F oder / | suchen, in der eigenen Musik oder bei Audius |
| Strg O | eigene Dateien öffnen, mit Umschalt einen ganzen Ordner |
| F, F11 | Vollbild |
| A | automatisch weiter an und aus |
| M | Pult festhalten oder wegschicken |
| B | 3D-Brille an und aus |
| Strg +, Strg –, Strg 0 | Größe von Pult und Blatt, auch unter *Einstellungen* |
| H | diese Liste in der App |
| Esc | Blatt schließen, dann Vollbild verlassen. Auf der 3D-Brille: Maus freigeben und zurückholen |

- `app/scripts/desk.gd`: Pult, Blatt, Tasten und Fenster, `desk_bar.gd`: das Pult selbst, `pane_flat.gd`: das Blatt, `mouse_hand.gd`: die Maus als Hand. Sie bewegt dieselben Knoten wie die Controller, Module merken keinen Unterschied
- `quality.gd`: wie fein ein Visual gezeichnet wird, wie Kanten geglättet werden und wie viele Teilchen es gibt, so viel eben, wie die Grafikkarte pünktlich schafft. In der Brille wird der Rand des Blickfelds gröber gerechnet, am stärksten, während ein Visual ins nächste übergeht. `thrift.gd` rechnet ein einzelnes Visual gröber, wenn das nicht reicht. Im Fenster wird es mit MetalFX auf dem Mac hochgerechnet, sonst mit FSR
- `tools/perftest.sh` misst, was ein Bild mit jedem Visual kostet, `tools/perftest.sh pc` in der Auflösung der Brille auf dem Gaming-PC, mit `BLEND=1` die Übergänge
- `handover.gd`: der Wechsel in die Brille. Eigene Dateien gehen nicht mit, dort spielt weiter, was zuletzt von Radio oder Audius lief
- `tools/windowtest.sh` probiert alles mit künstlicher Maus und Tastatur und macht Bilder nach `shots/window_*.png`. `tools/windowtest.sh files` nur den Teil mit den eigenen Dateien, so geht es mit jedem
- `--xr-mode off --fenster` startet unter Windows immer im Fenster, auch wenn SteamVR läuft

### 3D-Brille

Display-Brillen wie die XREAL One und 1S zeigen Klangrausch räumlich, ohne SteamVR. Das geht auch mit 3D-Beamern und 3D-Fernsehern.

1. Brille als eigenen Bildschirm anschließen, nicht als Spiegelung.
2. An der Brille den 3D-Modus einschalten, bei XREAL im Menü unter *Spatial Screen → 3D Mode → Full SBS*.
3. In Klangrausch B drücken. Das Fenster wechselt von selbst auf den Bildschirm der Brille und füllt ihn. Zieht man sie ab, ist es wieder ein Bild, bis sie zurück ist.
4. Die Maus bleibt in der Brille, damit sie nicht auf den anderen Bildschirm rutscht. Esc gibt sie frei und holt sie zurück, ein Wechsel zu einem anderen Programm gibt sie auch frei.

Unter *Einstellungen → 3D-Brille wie XREAL* lässt sich die Tiefe in drei Stufen wählen. Umsehen geht mit der mittleren Maustaste, am Trackpad mit Strg und Ziehen. Die Kopfbewegung der Brille liest Klangrausch nicht aus.

- `app/scripts/side_by_side.gd`: zwei Kameras, zwei Bilder nebeneinander, links das fürs linke Auge. Ein doppelt breiter Bildschirm (3840x1080) zeigt sie unverzerrt (Full SBS), auf einem gewöhnlichen sind sie gestaucht (Half SBS). Pult, Blatt und Mauszeiger liegen auf einer Bühne, die beide Augen sehen
- `KR_SBS=1` beginnt gleich mit zwei Bildern
- `tools/twintest.sh` prüft die festgehaltene Maus, ohne Brille und ohne Fenster

### Auf dem Mac

`tools/mac.sh --start` baut `build/mac/Klangrausch.app` und öffnet sie. Für Radio und Audius braucht es `ffmpeg` (`brew install ffmpeg`). Beim ersten Start kann das Fenster bis zu eine halbe Minute schwarz bleiben, weil der Mac die Shader übersetzt. SteamVR gibt es auf dem Mac nicht.

## Menü

Eine schmale Leiste zeigt, welche Musik und welches Visual läuft. Musik, Visuals und Einstellungen klappen daraus auf, immer nur eins.
Unter Visuals liegen die eingeschalteten auf einer Linie, in dieser Reihenfolge laufen sie. „Ändern“: antippen schaltet aus oder ein, ziehen verschiebt. „Mischen“ würfelt neu. „Katalog“ zeigt alle Module mit Bild und Beschreibung, auch neue von der [Webseite](https://kode7.github.io/klangrausch/module.html): „Ansehen“ holt sie bei Bedarf und zeigt sie sofort.

Über der Linie stehen die **Playlists**, bis zu sechs. Jede hat eine eigene Linie. Antippen startet eine, noch einmal antippen öffnet ihre Seite:

- *Reihenfolge*: wie auf der Linie oder zufällig. Zufällig heißt passend zu den nächsten Sekunden der Musik, höchstens zwei treibende Visuals hintereinander und keins unter den letzten fünf
- *Nächstes Visual*: von Hand, nach Zeit oder mit jedem neuen Titel. Sender ohne Titelanzeige wechseln nach der Zeit. Die steht unter *Einstellungen → Automatisch weiter*: 30 Sekunden, 1, 2 oder 4 Minuten
- *Musik*: frei gewählt, zufällig aus einem Genre von Audius oder feste Titel. Einen Titel legt das Plus daneben in die laufende Playlist, das Fach „Playlist“ zeigt sie alle (höchstens 100).

„Ruhe“ und „Abtauchen“ liegen schon bereit und lassen sich löschen wie jede andere. Neue Module kommen von selbst nur in die erste Playlist. Abgelaufene werden übersprungen.

Die Zeit ist nur ein Richtwert, den Augenblick bestimmt die Musik: Das neue Bild steht genau mit dem nächsten Drop oder kommt am Anfang einer Phrase, ohne Takt sanft ein paar Sekunden später. Die Visuals antworten selbst auf den Drop und bleiben, bis er vorbei ist, Funkenflug bis zum Ende seiner Geschichte. Solange eine Hand etwas hält, wartet der Wechsel.

Beim Start geht es weiter, wo man aufgehört hat: gleicher Sender, Titel oder eigene Datei, gleiche Lautstärke, Sets ab 20 Minuten an derselben Stelle. Beim Beenden blenden Bild und Ton aus, noch ein Druck beendet sofort. Läuft Klangrausch schon, sagt ein zweites es und beendet sich.

Beim Start sieht Klangrausch auf seiner Webseite nach, ob es eine neue Fassung gibt, und fragt dann: „Jetzt einspielen“ oder „Später“. Es lädt das Paket von GitHub, prüft Unterschrift und Prüfsumme, startet die neue Fassung einmal unsichtbar zur Probe und tauscht erst dann. Geht etwas schief, läuft die alte weiter. „Später“ gilt drei Tage. Unter *Einstellungen → Version* geht es jederzeit, *Nach Updates fragen* schaltet die Frage ab. Auf der Quest übernimmt das Einspielen der Installer der Brille. Fassungen bis 0.3.0 können das noch nicht, dort muss die neue einmal von Hand geladen werden.

- `app/scripts/updater.gd`: sieht nach, lädt, prüft und tauscht, `update_notice.gd`: die Frage. Was in der neuen Fassung neu ist, steht in `NEUES.md`
- `python3 tools/updatetest.py <Paket>` spielt mit einem fertigen Paket den ganzen Weg durch, mit acht untauglichen Angeboten davor. Bei GitHub läuft das für Windows, Linux und Mac. `tools/updatertest.sh` prüft in einer Sekunde, dass ein abgebrochener Tausch die alte Fassung heil lässt

Der Stil ist Neon. Einstellungen liegen in `user://klangrausch.cfg`.

- `app/scripts/playlists.gd`: was eine Playlist ist und wie sie gespeichert wird, `playlist_page.gd`: ihre Seite
- `app/scripts/director.gd`: wann das nächste Visual kommt, `tour.gd`: welches, `last_time.gd`: was beim letzten Mal lief. `tools/regietest.sh` prüft alles mit gemachten Stücken, in unter einer Minute
- `app/scripts/menu.gd`: Aufbau, `ui.gd`: Bausteine, `look.gd`: Farben, Schriften, Linien, `app/shaders/panel.gdshader`: Tafel und Neonröhren
- `app/scripts/pointer.gd`: Strahl und Fingerspitze, mit denen man Tafeln im Raum bedient, `grips.gd`: was ein Griff oder eine Faust bedeutet, `puppet.gd`: gemachte Hände für Tests
- `tools/losttest.sh` prüft, was geschieht, wenn Hände oder Controller verloren gehen, und dass kein Griff den Raum dreht, in dem man steht
- `tools/gesturetest.sh` prüft die Handgesten mit künstlichen Händen, dazu das Kneifen im Menü und den ruhigen Strahl (`app/scripts/steady.gd`)
- `tools/make_body.sh` modelliert Hand und Arm neu (`app/meshes`, braucht Python mit numpy), `app/scripts/hand.gd` legt sie um die Gelenke der Brille
- `tools/ridetest.sh` misst, wie schnell und wie weich der Lichtrenner seinen Fahrer dreht
- `tools/formtest.sh` spielt Trance, Fadenspiel, Funkenflug und Supernova laute, leise und neue Teile und Drops vor und prüft, was sie daraus machen
- `tools/visualtest.sh` prüft, was einzelne Visuals aus Musik und Händen machen
- `tools/menutest.sh` klickt alles durch, `tools/uitest.sh` macht Bilder nach `shots/ui_*.png`
- Schriften in `app/fonts` (M PLUS 1, Chakra Petch, Tilt Neon), alle unter der OFL

## Musik

Radio und Audius laufen über denselben Player: ffmpeg lädt und entschlüsselt, die App spielt ab und hört dabei selbst mit. So bleiben Bild und Takt zusammen.

- `app/scripts/jukebox.gd`: was gerade läuft und was als Nächstes, egal ob Sender, Audius, eigene Datei oder das eingebaute Stück
- `app/scripts/net_player.gd`: spielt ein Stück ab, während es noch lädt, aus dem Netz oder von der Platte, und verbindet nach einem Abriss neu. ffmpeg nimmt dabei nur reine Tonformate an und folgt keinen Playlists zu fremden Adressen
- `app/scripts/deck.gd`: reiht die Stücke ohne Loch aneinander. 20 Sekunden vor Schluss lädt das nächste schon mit und wird eingeblendet. Nach „Weiter“ und nach einem Sprung läuft der alte Ton, bis der neue da ist
- `app/scripts/level.gd`: spielt alle Titel gleich laut (-14 LUFS, gemessen von ffmpeg nach EBU R 128). Die Visuals sehen den ausgeglichenen Pegel, aber nicht den Lautstärkeregler
- Fällt das Netz aus, versucht es die App nach 4, 8, 15 und dann alle 30 Sekunden wieder und macht an derselben Stelle weiter
- Während des Intros lädt der erste Titel schon, danach ist er sofort da
- `tools/playertest.sh` prüft das alles in einer knappen Minute mit einem eigenen kleinen Webserver, der auf Befehl ausfällt
- `app/scripts/score.gd`: schreibt mit, was gleich zu hören ist: Bassdrum, Snare, Hi-Hat, einsetzende Flächen, Drops, dazu Weite und Helligkeit des Klangs. Titel von Audius sind dafür bis zu 30 Sekunden im Voraus geladen, beim Radio sind es je nach Sender 2 bis 30. `beat_clock.gd` zählt damit den Takt mit, `audio.gd` gibt alles an die Visuals. `tools/scoretest.sh` prüft es mit einem künstlichen Stück
- Alle Visuals nutzen das: Weite Klänge öffnen den Raum, helle hellen die Farben auf, dunkle dämpfen sie, und vor einem Drop zieht sich alles zusammen
- `app/scripts/radio.gd`: die Sender. `tools/radiotest.sh` spielt jeden kurz und stumm an

**Quest ohne PC:** Dort gibt es kein ffmpeg, also stattdessen eigene Titel (MP3, OGG, WAV) im Ordner `Music`:
`.tools/sdk/platform-tools/adb push titel.mp3 /sdcard/Music/`

### Eigene Musik

Nur [im Fenster](#im-fenster): Dateien, ganze Ordner oder Listen (M3U, M3U8) hineinziehen, das erste Stück spielt sofort, der Rest hängt sich an. Läuft schon eigene Musik, kommen neue Stücke hinten in die Liste und das Lied läuft weiter. Oder mit Strg O (am Mac auch Cmd O) auswählen. Gespielt wird MP3, OGG, WAV, FLAC, M4A, AAC und Opus, ohne `ffmpeg` nur die ersten drei, mit derselben Vorausschau wie bei Audius. *Musik → Eigene Musik* zeigt die Liste mit Titel, Künstler, Album und Länge: anklicken spielt, das Minus nimmt ein Stück heraus, „Alles leeren“ alle. Ein Klick auf eine Überschrift sortiert, und in dieser Reihenfolge wird auch gespielt. Strg F sucht darin, solange eigene Musik läuft oder ihre Liste offen ist, „ue“ findet auch „ü“. Ist nichts dabei, sucht die Eingabetaste bei Audius weiter. *Zufällig* spielt jedes Stück einmal, bevor eines wiederkommt, und „zurück“ führt zum vorigen. *Wiederholen* geht für die Liste, einen Titel oder gar nicht. Beides bleibt über Neustarts. Die Dateien selbst bleiben, wo sie sind. Ordner werden bis in die zwölfte Ebene durchsucht, danach steht da, was hinzukam und wie viel nicht abspielbar oder nicht zu finden war. Was später fehlt, steht so in der Liste und wird übergangen.

- `app/scripts/own_music.gd`: merkt sich die Pfade in `user://eigene.json`, liest Titel, Künstler, Album und Länge aus dem, was ffmpeg über die Dateien sagt (3000 in rund 4 s, nebenher, sobald jemand die Liste öffnet), sortiert und sucht. `own_shelf.gd`: das Feld im Menü
- `haul.gd`: sucht in Ordnern und Listen zusammen, was gespielt werden kann
- Abspielen: `Audio.own`, `Audio.play_own()`. In welcher Reihenfolge: `own_line.gd`

### Audius

Je Genre bis zu 300 Titel, eine Zeile je Titel. Ein Druck auf eine Spalte sortiert: Wiedergaben, Herzen, Kommentare, Tempo, Länge, Datum. Noch einmal dreht die Reihenfolge um, beim dritten Mal gilt wieder die von Audius. „Filter“ grenzt nach Zeitraum, Länge, Tempo, Wiedergaben, Herzen und Kommentaren ein. Sterne oder Noten gibt es bei Audius nicht, am nächsten kommen die Herzen. Für Psytrance führt Audius kein Genre. Dieses Fach sucht das Wort bei den Trance-Titeln, die beliebtesten zuerst, deshalb gibt es dort keinen Zeitraum.

- `app/scripts/audius.gd`: Listen, Suche, Sortieren und Filtern, `audius_shelf.gd`: das Feld im Menü, `track_table.gd`: die Tabelle darin
- `tools/audiustest.sh` prüft Listen, Ton, Pause, Verbindungsabbruch und Titelwechsel gegen das echte Netzwerk
- Gesendet werden nur Genre, Suchwort oder Titelnummer und der App-Name „Klangrausch“. Listen und Musik bleiben im Arbeitsspeicher. Auf der Platte stehen nur Nummern: die der Titel in den Playlists und die des zuletzt gehörten.
- Wer Audius darüber nutzt, für den gelten dessen [API-Bedingungen](https://audius.co/legal/api-terms) und [Datenschutzhinweise](https://audius.co/legal/privacy-policy).

## Module

Jedes Visual ist ein Modul: ein kleines Paket (9 bis 78 KB), das die App laden kann, ohne neu gebaut zu werden.

**Einspielen:** *Visuals → Katalog* zeigt alles von der [Webseite](https://kode7.github.io/klangrausch/module.html), „Ansehen“ holt es. Ein Modul von anderen kommt als ZIP-Datei: im Fenster hineinziehen und bestätigen, danach läuft es auch in der Brille.

**Selbst bauen:** *Visuals → Katalog → Eigene Module → Neues Modul* legt eins an, das schon läuft. Jedes Speichern ist sofort zu sehen, Fehler stehen mit Datei und Zeile da, „Weitergeben“ packt die ZIP-Datei für andere. Die [Anleitung](docs/module.md) erklärt alles.

- `app/modules/<id>/`: Quelltext eines Moduls. `module.json` nennt Name, Beschreibung, Autor, Version, Datum und Ablaufdatum (`null` = nie), dazu kommen `main.gd`, Shader und `preview.png`. Diese Module liegen auch der App bei.
- `app/scripts/visual.gd`: worauf ein Modul aufbaut, `app/scripts/modules.gd`: findet, holt und lädt sie. Die neueste passende Version gewinnt. Startet sie nicht, springt die davor ein.
- `tools/modules.sh serve` packt alle Module nach `build/modules` und bietet sie zum Entwickeln unter `127.0.0.1:8750` an, nur für diesen Rechner und ohne Unterschrift. Die App nimmt sie von dort mit `KR_SHOP=http://127.0.0.1:8750/`, der Browser zeigt sie unter <http://localhost:8750/module.html>.
- `app/scripts/workshop.gd`: der Ordner mit eigenen Modulen. Er wird jede Sekunde angesehen, was neu ist, wird gepackt (`module_pack.gd`), probeweise geladen und erst dann gezeigt. Stürzt die App dabei ab, ruht das Modul beim nächsten Start. `workshop_page.gd` ist die Seite dazu, `app/vorlage` die Vorlage, `tools/workshoptest.sh` prüft den ganzen Weg, auch mit Abstürzen und bösartigen ZIP-Dateien.
- Im Repo: `tools/modul.sh neu mein-modul "Mein Modul"` legt ein Modul in `app/modules` an, `tools/modul.sh test mein-modul` prüft es, auch auf Blitze. Für Claude Code liegt ein Skill bei (`.claude/skills/klangrausch-modul`), der nach einer Beschreibung ein Modul baut.
- `tools/pages.sh` veröffentlicht `web/` als Webseite unter <https://kode7.github.io/klangrausch/>: Startseite mit Download, dazu alle Module mit unterschriebenem Katalog. `tools/pages.sh probe` macht alles bis auf den letzten Schritt. Es geht erst, wenn der Installer zur Version in `app/project.godot` öffentlich ist, sonst ginge der Knopf ins Leere.
- Eine veröffentlichte Version ändert sich nicht mehr: Wer etwas ändert, erhöht die Versionsnummer. `tools/pages.sh` prüft das.
- Module legen selbst fest, was Hände und Kopf an ihnen verändern: `app/scripts/body.gd` liest den Körper, `app/scripts/link.gd` verknüpft ihn, die [Anleitung](docs/module.md#der-körper-steuert) nennt alle Quellen und Algorithmen. `tools/linktest.sh` prüft beides.
- `tools/moduletest.sh` prüft den ganzen Weg, auch mit kaputten, veränderten und falsch unterschriebenen Paketen.

Ein Modul ist Programmcode und darf alles, was die App darf. Was jemand ins Fenster zieht, kommt deshalb erst nach einer Rückfrage. Von der Webseite nimmt die App nur einen Katalog, der unterschrieben ist. Darin steht die Prüfsumme jedes Pakets und Bildes, also kann auch jemand, der die Webseite übernimmt, nichts unterschieben.

- Der öffentliche Schlüssel steht in `app/scripts/modules.gd`, der geheime liegt außerhalb des Repos in `~/.config/klangrausch/unterschrift.pem`. Geht er verloren, braucht es einen neuen und eine neue Fassung der App. Wird er gestohlen, ebenso.
- Module anderer kommen als Pull Request. Erst lesen, dann aufnehmen: Mit der Unterschrift bürgt der Herausgeber dafür.
- Die App fragt die Webseite erst, wenn jemand den Katalog öffnet.

## Aufbau

- `app/scripts/audio.gd`: Quelle zu 64 Bändern, Wellenform, Beat, Shader-Werte
- `app/scripts/figure.gd`: der eigene Körper aus Kopf und Händen
- `app/scripts/visuals.gd`: zeigt die Visuals, blendet zwischen ihnen und gibt die Hände weiter. Die 21 Visuals selbst liegen in `app/modules` (OpenGL-Fassung: 18)
- `app/modules/lichtrenner`: "Lichtrenner", Fahrt durch die Neonstadt, weite Kurven an etwa jeder dritten Kreuzung, mit „Ruhige Fahrt“ nur geradeaus, mit eigenem Lenker rechtwinklig
- `app/modules/fadenspiel`: "Fadenspiel", sechs Figuren aus geraden Fäden, die in lauter Musik vor einem Neonhimmel leuchten und nachschwingen, wenn man sie loslässt
- `app/modules/funkenflug`: "Funkenflug", eine Geschichte in fünf Kapiteln nach Art der 64K-Demos, deren Herz bis zum Drop brennt
- `app/modules/lichtrenner/arena_rays.gdshaderinc`: Raytracing im Lichtrenner (im Shader gerechnet, ohne die RT-Kerne der Karte); in den Metaballs steht es in deren Shader
- Einstellungen "Bildqualität" (Auflösung, Rechenschritte, Teilchenzahl) und "Echte Spiegelungen": `Visuals.level`, `Visuals.traced`
- `tools/icon.py`: zeichnet das Logo `app/icon.png`; `tools/gputest.sh`: Grafiklast am PC ohne Brille
- `app/modules/chladni-figuren`: "Chladni-Figuren", die Tonhöhe wählt das Muster, oder die Höhe einer Hand, die zugreift
- Sieben Visuals sind um den Platz herum gebaut, an dem man steht und tanzt, und der Boden antwortet dort auf Schritte:
  - `app/modules/mondmeer`: "Mondmeer", Flug auf einem Gleiter übers nächtliche Meer
  - `app/modules/basalt`: "Basalt", eine Halle aus sechseckigen Säulen, die man in Trauben hochzieht, auch die unter den eigenen Füßen
  - `app/modules/lichtnetz`: "Lichtnetz", ein Netz aus Licht, dessen Knoten man in die Hand holt und durch dessen Fäden man Licht schickt
  - `app/modules/drei-monde`: "Drei Monde", ein Eisplanet, auf dem Schneeflocken und Kristalle mit der Musik wachsen
  - `app/modules/urwelle`: "Urwelle", ein Schwarm aus einem einzigen, tausendfach gefalteten Kristall, von dem Lichtkugeln durch einen hindurchlaufen
  - `app/modules/fensterrose`: "Fensterrose", eine runde Halle mit Rosenfenstern aus Neonlinien, die man zu sich heranziehen kann
  - `app/modules/feuerkreis`: "Feuerkreis", ein Ring aus Feuer auf schwarzem Glas, aus dem man Flammen zieht und den man mit einem Feuerstrahl anfacht

## Lizenz

MIT, siehe `LICENSE`. Ausgenommen sind die Schriften in `app/fonts` (SIL Open Font License 1.1, Texte liegen daneben) und die Intro-Musik `app/intro/intro.mp3` (CC0, siehe [Intro](#intro)).
Godot und das Plugin Godot OpenXR Vendors gehören nicht zum Repo, `tools/setup.sh` lädt sie herunter.
Kein Bezug zu MilkDrop, Winamp, Meta, Valve oder Audius.
