# Neuronen: MICrONS-Daten im Raum (Prototyp)

Vertiefung zur [README](../README.md). Hier steht, wie echte Neuronen aus dem MICrONS-Datensatz (1 mm³ Maus-Sehrinde, Elektronenmikroskopie und Calcium-Messungen) in Spatial Insights kommen und wie ihre Aktivität abgespielt wird. Stand 2026-12-11: Meshes, gemessene Calcium-Aktivität und Film funktionieren am PC, auf der Brille ist es noch nicht getestet.

> [!TIP]
> **Einfach erklärt**
>
> **Der Datensatz.** Das Gehirn besteht aus Nervenzellen, die über hauchdünne Fortsätze miteinander verbunden sind. Forschende (MICrONS-Konsortium: Allen Institute, Baylor College of Medicine, Princeton) haben ein Stück Gehirn einer Maus untersucht, so groß wie ein Sandkorn: 1 mm³ aus dem Teil, der für das Sehen zuständig ist.
>
> 1. **Zuschauen, wer aktiv ist:** Zuerst sah die Maus Filme, während ein spezielles Mikroskop filmte, welche Zellen gerade arbeiten. Aktive Zellen leuchten dabei kurz auf (Calcium-Messung). So kennt man für Zehntausende Zellen, wann sie aktiv waren.
> 2. **Die Form vermessen:** Danach wurde dasselbe Stück in über 20 000 hauchdünne Scheiben geschnitten und jede mit einem Elektronenmikroskop fotografiert, so fein, dass ein Bildpunkt 4 Nanometer misst. Ein Computer hat daraus jede Zelle in 3D nachgezeichnet: rund 200 000 Zellen, davon etwa 80 000 Nervenzellen, und über 500 Millionen Kontaktstellen (Synapsen).
> 3. **Beides verbinden:** Für viele Zellen weiß man, welche leuchtende Zelle aus Schritt 1 welche 3D-Form aus Schritt 2 ist.
>
> **Warum er sich anbietet.** Es sind echte Messungen, kein Modell. Man hat für dieselben Zellen **Form und Aktivität**, dazu den Film, den die Maus sah. Alles ist frei verfügbar (CC BY 4.0) und gut dokumentiert (Nature, 2025). Und die Formen sind schön: Sie zeigen, wie dicht und verzweigt Gehirngewebe wirklich ist.
>
> **Wie wir es zeigen.** Wir wählen 40 Nervenzellen, für die Form und Aktivität bekannt sind, und holen ihre 3D-Formen. Zwei davon zeigen wir sehr fein, die anderen etwas gröber, damit die Brille flüssig bleibt. Im Raum sind die Zellen etwa 7000-mal vergrößert: Ein Zellkörper ist so groß wie eine Orange und schwebt auf Augenhöhe, und man kann zwischen den Fortsätzen umhergehen. Die längsten Fortsätze reichen über den Raum hinaus. Dann spielen wir 10 Minuten der echten Messung ab: Jede Zelle leuchtet auf, wenn sie damals aktiv war. Dahinter läuft auf einer Leinwand der Film, den die Maus in genau diesem Moment sah. Die 27 Synapsen, über die diese 40 Zellen direkt verbunden sind, sind kleine Kugeln, die aufleuchten, wenn die sendende Zelle aktiv ist. Der Server gibt die Zeit vor, alle Brillen sehen dasselbe im selben Augenblick.
>
> **Was man sieht, und was nicht.**
>
> - **Film und Leuchten gehören zusammen.** Beide stammen aus derselben Aufnahme mit derselben Uhr. Leuchtet eine Zelle, war sie in genau diesem Moment des Films aktiv (auf etwa 0,1 s genau). Das ist kein Zufall und keine Animation.
> - **Aber man sieht keinen einfachen Zusammenhang.** Jede Zelle reagiert nur auf bestimmte Dinge in einem kleinen Teil des Blickfelds, etwa eine Kante in einer bestimmten Richtung, die sich bewegt. Viele Zellen sind auch ohne Bild aktiv oder reagieren darauf, ob die Maus läuft. Ein heller Film lässt deshalb nicht alles aufleuchten. Und das Leuchten kommt leicht verzögert: Die Zelle braucht etwa 0,1 s, der Leuchtstoff noch einige Zehntelsekunden mehr.
> - **Es leuchtet immer die ganze Zelle.** Gemessen wurde nur ein Wert pro Zelle, am Zellkörper, etwa 9-mal pro Sekunde. Wohin ein Signal in der Zelle läuft, zeigt die Messung nicht: Ein Nervenimpuls durchläuft die Zelle in wenigen Millisekunden, viel schneller als ein Messbild. Wandernde "Datenpakete" wären deshalb eine erfundene Veranschaulichung. Wir färben die ganze Zelle, weil sie als Ganzes gemessen wurde.
> - **Der Unterschied zu einer Animation** liegt nicht im Aussehen, sondern darin, dass es stimmt: Es sind echte Zellen mit ihrer echten Form an ihrem echten Ort, und sie leuchten genau dann, wenn sie in der Messung aktiv waren. Man kann daran echte Dinge beobachten: Die meisten Zellen sind die meiste Zeit still, wenige sind sehr aktiv. Direkte Nachbarn verhalten sich oft verschieden. Manche Gruppen werden gemeinsam aktiv. Bei manchen Szenenwechseln im Film reagieren viele Zellen zugleich. Mit bloßem Auge ist das von Zufallsfarben schwer zu unterscheiden. Darum braucht die Darstellung eine Erklärung, und es hilft, einzelne Zellen hervorzuheben (siehe [Offen](#offen)).

![40 koregistrierte Neuronen mit gemessener Aktivität, Blick aus der Nähe](img/neurons_calcium_near.png)

*40 Neuronen aus Sitzung 9, Scan 3, deren Calcium-Signal gemessen und deren Form im EM rekonstruiert wurde. Farbe: gemessene Aktivität (dF/F, Farbvorlage `hot`), Zeitpunkt 2:45 im Fenster ab Minute 10. Godot 4.7.1, Software-Rendering.*

| 0:30 | 1:15 |
|---|---|
| ![viele Neuronen aktiv](img/neurons_calcium_t30.png) | ![wenige Neuronen aktiv](img/neurons_calcium_t75.png) |

![Leinwand mit dem Film, den die Maus sah, hinter den Neuronen](img/neurons_film.png)

*Dahinter auf einer Leinwand der Film, den die Maus während der Messung sah, synchron zur Aktivität (Blick von vorn in den Raum).*

![Synapsen als Kugeln zwischen den Neuronen](img/neurons_synapses.png)

*Die 27 Synapsen zwischen den 40 Neuronen als Kugeln. Ist die sendende Zelle aktiv, leuchten sie und werden größer (hier unten links orange).*

## Inhalt

- [Inspiration](#inspiration)
- [Idee](#idee)
- [Ablauf](#ablauf)
- [Magics N3m, N3a, N3s und N2v](#magics-n3m-n3a-n3s-und-n2v)
- [Abspielen](#abspielen)
- [Werkzeuge in tools/microns](#werkzeuge-in-toolsmicrons)
- [Detail und Leistung](#detail-und-leistung)
- [Datenzugang](#datenzugang)
- [Calcium-Daten im Detail](#calcium-daten-im-detail)
- [Offen](#offen)

## Inspiration

Angeregt durch die Animationen von [neuro3dmodels](https://www.instagram.com/neuro3dmodels) (Instagram) und deren [Beitrag auf Reddit](https://www.reddit.com/r/visualization/comments/1yholfv/i_rendered_different_types_of_real_neurons_from/) ("I rendered different types of real neurons from ..."). Dort werden echte, digital rekonstruierte Neuronen aus MICrONS (und Purkinje- und Körnerzellen aus Park et al. 2023) als Animation gezeigt.

Aus dem Beitrag zur Größenordnung: Schon ein kleiner Ausschnitt von MICrONS musste für eine Animation in x und y um den Faktor 32 und in z um den Faktor 20 verkleinert werden. Zu den Rohbildern kommt dieselbe Datenmenge an Segmentierung, und jede rekonstruierte Zelle hat Millionen Dreiecke, bei Zehntausenden Zellen. Ein menschliches Gehirn hat über 1000 cm³, sechs Größenordnungen mehr. Francis Crick hielt es einmal für unmöglich, "the exact wiring diagram for a cubic millimetre of brain tissue and the way all its neurons are firing" zu kennen. Genau das liefert MICrONS. Für Spatial Insights heißt das: wenige Zellen auswählen und vereinfachen (Hero-Neuronen fein, die übrigen gröber).

Wir nutzen nur die öffentlichen MICrONS-Daten selbst, keine Animationen oder Modelle von neuro3dmodels (deren Videos stehen unter CC BY-NC-SA 4.0).

Quellen: The MICrONS Consortium, Nature 2025, [doi.org/10.1038/s41586-025-08790-w](https://doi.org/10.1038/s41586-025-08790-w), Daten unter CC BY 4.0, [microns-explorer.org](https://www.microns-explorer.org). Park, C., et al. (2023): A cerebellar disinhibitory circuit supports synaptic plasticity. bioRxiv.

## Idee

Spatial Insights bleibt die Basis, die Neuronen sind ein weiteres Darstellungsmodul. Der Magic bleibt das gemeinsame Protokoll und bekommt den Datentyp `N`:

- **Geometrie einmal** (`N3m<k>`): die Meshes vieler Neuronen in einem Frame. Der Server hält ihn im Late-Join-Cache, neue Brillen bekommen ihn automatisch.
- **Aktivität als Zeitreihe** (`N3a<k>`): eine Matrix Zeit x Neuronen, einmal gesendet. Jede Brille spielt sie selbst ab, im Takt des Servers. Pro Frame geht nichts mehr übers Netz.
- **Synapsen** (`N3s<k>`): Kugeln an den Kontaktstellen zwischen den gewählten Zellen, die mit der sendenden Zelle aufleuchten.
- **Film dazu** (`N2v<k>`): was die Maus während der Messung sah, auf einer Leinwand im Raum, synchron zur Zeitreihe.
- **Aktivität live** (`N3a<k>` mit einem Zeitschritt): ein Wert pro Neuron und Frame, z. B. aus einer MATLAB-Simulation auf denselben Meshes.

Die Daten kommen von einem Python-Sender (`tools/microns`), der dasselbe UDP-Protokoll spricht wie `udpSend` in MATLAB. Für die bestehenden MATLAB-Simulationen ändert sich nichts.

## Ablauf

```mermaid
flowchart LR
  subgraph PY["Python (einmal, vor der Sitzung)"]
    NUC["Zellkern-Tabelle<br/>(oeffentlich)"] --> FM["fetch_meshes.py<br/>Auswahl, Meshes,<br/>vereinfachen"]
    SEG["Segmentierung v1300<br/>Meshes (oeffentlich)"] --> FM
    FM --> NPZ["neurons.npz"]
    CO["Koregistrierung<br/>(CAVE, Token)"] --> SEL["fetch_calcium.py select"]
    SEL --> FM
    CA["Calcium-Daten<br/>(DANDI, offen)"] --> TR["fetch_calcium.py traces<br/>traces.npy [T x N]"]
    NPZ --> TR
  end
  NPZ --> SN["send_neurons.py"]
  TR --> SN
  CA --> VID["fetch_calcium.py video<br/>stimulus.ogv"]
  VID --> SN
  SN -- "UDP 4242<br/>N3m0, N3a0, N2v0" --> SRV["Server<br/>(Godot)"]
  SRV -- "ENet, Late Join" --> HMD["Brillen<br/>neuron_view.gd<br/>neuron.gdshader"]
```

1. `fetch_meshes.py` wählt Neuronen aus (um einen Zellkern oder per Liste von Zellkern-IDs), sucht ihre Zelle in der Segmentierung v1300, lädt die Meshes und vereinfacht sie: Hero-Neuronen fein, die übrigen gröber.
2. `send_neurons.py` dreht die Daten in den Raum (Hirnoberfläche oben), passt sie in die Spatial Box ein und sendet Mesh und Aktivität.
3. Der Server verteilt beides wie jeden anderen Frame. Die Brillen bauen das Mesh einmal und legen die Zeitreihe als Textur auf die GPU. Der Shader färbt jedes Neuron nach seinem Wert zur aktuellen Zeit.

## Magics N3m, N3a, N3s und N2v

Allgemeine Beschreibung mit MATLAB-Funktionen und Beispielen: [MAGICS_N.md](MAGICS_N.md). Hier die Einzelheiten für die Neuronen.

Gemeinsamer Header wie bei allen Magics (44 Byte, siehe [MATLAB.md](MATLAB.md#paketformat)), dann 12 Byte Typ-Header, dann die Nutzdaten. Gesamtkopf 56 Byte, little-endian.

| Magic | Typ-Header (ab Byte 44) | Nutzdaten |
|---|---|---|
| `N3m<k>` (Formen vieler Objekte, kein GLB, sondern drei Listen: Punkte, Dreiecke, Objektnummer je Punkt; ein GLB wandelt `send_glb.py` um) | uint32 Punkte `nv`, uint32 Dreiecke `nf`, uint32 Neuronen `nn` | float32 Punkte `[nv x 3]` (absolut in Box-Einheiten, x y z, z oben), int8 Normalen `[nv x 4]` (x y z 0, ±127), float32 Neuronen-Index je Punkt `[nv]` (0 .. nn-1), uint32 Dreiecke `[nf x 3]` (gegen den Uhrzeigersinn von außen) |
| `N3a<k>` | uint32 Zeitschritte `T`, uint32 Neuronen `N`, float32 Schritte pro Sekunde | uint8 `[T x N]` zeitschrittweise (erst alle Neuronen von Schritt 0, dann Schritt 1, ...), 0..255 entspricht 0..1 |
| `N3s<k>` | uint32 Synapsen `S`, uint32 Neuronen `nn`, uint32 Kugelradius in mm | float32 Positionen `[S x 3]`, float32 sendende Zelle `[S]`, float32 empfangende Zelle `[S]` (Indizes wie in `N3m<k>`). Die Kugel leuchtet und wächst mit der Aktivität der sendenden Zelle |
| `N2v<k>` | uint32 Bytes, uint32 Breite, uint32 Höhe | Ogg-Theora-Datei (`.ogv`). Die Spatial Box ist die Leinwand: x und z spannen das Bild auf, y ist die Lage (Blick in Richtung +y, x nach rechts, z nach oben). Zeit 0 des Films = Schritt 0 von `N3a<k>` |

- Mesh, Aktivität und Film mit gleicher Ziffer `k` gehören zusammen, die Reihenfolge der Ankunft ist egal.
- **Verweis per HTTP** (`U<t><d><k>`, z. B. `UNm0` für `N3m0`, `UNv0` für `N2v0`): Typ-Header uint32 Länge, Nutzdaten JSON `{"magic", "url", "sha256", "size", "dims", "fps"}`. Die Box des Verweises gilt für das Ziel. `asset_loader.gd` lädt die Datei (oder nimmt sie aus dem Cache), prüft die Prüfsumme und gibt sie wie ein normales Frame an `scene_view.gd`. Bei Fehlern versucht es alle 5 s erneut. Das Prinzip ist nicht an Neuronen gebunden und taugt für jede große, einmalige Datei.
- Film: Godot spielt Theora nur aus Dateien, die Brille legt ihn unter `user://neuron_video_<k>.ogv` ab. Ein unsichtbarer `VideoStreamPlayer` liefert die Textur der Leinwand. Weicht der Film beim Abspielen mehr als 0,3 s von der Abspielzeit ab, springt er (angehalten: genau auf das Bild). Er läuft in derselben Schleife wie die Zeitreihe. Gemessen am 2026-12-10: 0,1 s Abweichung beim Abspielen, angehalten genau.
- `T = 1` ist ein Live-Wert und wird sofort gezeigt. `T > 1` ist eine Zeitreihe, die abgespielt wird.
- Grenzen: `N` bis 16384, `T * N` bis 16384² (lange Zeitreihen liegen in Blöcken nebeneinander in einer Textur).
- Farbe: gemeinsame Farbtabelle (`R`, Farbmenü), Wertebereich wie bei den Feldern.
- Code: `udp_receiver.gd` (`header_neuron`), `scene_view.gd` (`_neurons`), `neuron_view.gd` (Mesh, Textur, Zeit), `neuron.gdshader`.

**Aus MATLAB:** `udpSend` kennt `N` noch nicht (der MATLAB-Code liegt in der HTW-Cloud). Für eine eigene Simulation auf den MICrONS-Meshes reicht es, `N3a0` mit `T = 1` nach obigem Format zu senden: Header plus `uint8`-Werte `[N]` je Frame. Das Mesh schickt vorher einmal `send_neurons.py` in derselben Session, oder MATLAB übernimmt beides.

## Abspielen

Der Server gibt den Abspielzustand vor (`SimulationRelay.view_settings["playback"]`: Anker in Serverzeit in ms, Position in s, Geschwindigkeit, läuft oder steht). Jede Brille rechnet die aktuelle Position selbst aus. Kommt eine neue Zeitreihe (neue Session), startet sie für alle von vorn.

| Taste (Server oder Direkt-Instanz) | Wirkung |
|---|---|
| `P` | Abspielen / Pause für alle |
| `[` / `]` | 10 s zurück / vor |

**Serverzeit statt Systemuhr:** Die Uhren der Brillen gehen nicht zuverlässig gleich. Deshalb misst jeder Client per Ping regelmäßig (alle 2 s, anfangs 8-mal schnell), wie weit seine Uhr von der des Servers abweicht, und nimmt die Messung mit der kürzesten Laufzeit (wie NTP). `SimulationRelay.server_time_ms()` liefert dann auf allen Geräten dieselbe Zeit. Gemessen am 2026-12-11 mit Server und Client auf einem Rechner: Abweichung wenige Millisekunden, Laufzeit etwa 7 ms. Das Overlay (`F3`) zeigt am Client "Server clock: offset, rtt". Im WLAN ist die Genauigkeit etwa die halbe Laufzeit, also einige Millisekunden, für Calcium-Daten und Film mehr als genug.

## Werkzeuge in tools/microns

**Gemessene Aktivität** (Standardweg):

```bash
cd tools/microns
python -m venv venv && venv/bin/pip install -r requirements.txt

# 1. 40 koregistrierte Neuronen aus Sitzung 9, Scan 3 (die naechsten zur Mitte zuerst)
venv/bin/python fetch_calcium.py select --session 9 --scan 3 --count 40 --token DEIN_TOKEN
# 2. ihre Meshes, die ersten 2 fein
venv/bin/python fetch_meshes.py --nuclei-file nuclei.txt --heroes 2 --out neurons.npz
# 3. ihre Calcium-Kurven, 10 Minuten ab Minute 10 (nur dieser Ausschnitt wird geladen, ca. 20 s)
venv/bin/python fetch_calcium.py traces --npz neurons.npz --start-min 10 --minutes 10
# 4. der Film, den die Maus sah, im selben Fenster (Theora, 30 Hz, etwa 16 MB fuer 10 min, ca. 4 min)
venv/bin/python fetch_calcium.py video
# 5. senden (fps kommt aus traces.json); --screen-box legt die Leinwand fest
venv/bin/python send_neurons.py neurons.npz --activity traces.npy --video stimulus.ogv --address 192.168.x.y
```

> [!IMPORTANT]
> **Zuerst Godot starten** (F5, *SERVER*, oder `simulation_scene.tscn` mit F6), **dann** das Startskript. Läuft Godot noch nicht, erscheinen die Daten erst mit der nächsten Wiederholung (alle 10 s). Gemessen: Godot 13 bis 15 s nach dem Skript gestartet, alles nach 4 bis 8 s da.

**Unter Windows am einfachsten: `start_neurons.bat`** (Doppelklick oder in der Eingabeaufforderung). Es legt die Python-Umgebung an, installiert die Pakete und führt jeden Schritt nur aus, wenn sein Ergebnis noch fehlt. Danach sendet es. Beim zweiten Start geht es also sofort ans Senden. Zum Neuerstellen die jeweilige Datei löschen (`nuclei.txt`, `neurons.npz`, `traces.npy`, `stimulus.ogv`). Weitere Angaben gehen an `send_neurons.py`, z. B. `start_neurons.bat --address 192.168.50.185`. Unter Linux und macOS: `start_neurons.sh`.

Einzeln von Hand (Eingabeaufforderung, jede Zeile einzeln mit Enter):

```bat
cd tools\microns
python -m venv venv
venv\Scripts\pip install -r requirements.txt
venv\Scripts\python fetch_calcium.py select --session 9 --scan 3 --count 40 --token DEIN_TOKEN
venv\Scripts\python fetch_meshes.py --nuclei-file nuclei.txt --heroes 2 --out neurons.npz
venv\Scripts\python fetch_calcium.py traces --npz neurons.npz
venv\Scripts\python fetch_calcium.py video
venv\Scripts\python send_neurons.py neurons.npz --activity traces.npy --video stimulus.ogv
```

- **CAVE-Token:** Für die Auswahl (`select`) und die Synapsen nötig. `start_neurons.bat` fragt beim ersten Mal danach und speichert ihn (`%USERPROFILE%\.cloudvolume\secrets`), danach nicht mehr. Leer lassen geht: Dann fehlen nur die Synapsen (die Auswahl braucht den Token zwingend, außer die Dateien sind schon da). Von Hand: `venv\Scripts\python fetch_calcium.py token`. Den Token gibt es unter `https://global.daf-apis.com/auth/api/v1/create_token`, einmal die Nutzungsbedingungen unter `https://global.daf-apis.com/sticky_auth/api/v1/tos/2/accept` akzeptieren.
- **Godot vorher starten:** F5 und *SERVER* (oder `simulation_scene.tscn` mit F6, Direktmodus). Es gibt keine eigene Neuronen-Szene: Die Neuronen erscheinen in der Simulationsszene, sobald `send_neurons.py` sendet. Ohne `--address` geht es an `127.0.0.1` (Godot auf demselben Rechner).
- **Laufzeit:** Meshes etwa 15 s, Kurven etwa 20 s, Film etwa 1 bis 5 min (8 parallele Prozesse, mit Fortschrittsanzeige; hängt von der Verbindung in die USA ab). Die Dateien bleiben liegen, beim nächsten Mal reicht `send_neurons.py`. Es sendet alle 10 s erneut, beenden mit Strg+C.
- **Auf einem anderen Rechner ohne Download:** die sechs Dateien `neurons.npz`, `traces.npy`, `traces.json`, `nuclei.txt`, `stimulus.ogv` und `synapses.npz` (zusammen etwa 32 MB) in dessen `tools\microns` kopieren, z. B. über die HTW-Cloud. `start_neurons.bat` überspringt dann alle Schritte, braucht keinen Token und installiert nur `numpy`.

**Ohne CAVE-Token** (nur Form, Testsignal):

```bash
# 40 Neuronen um die Mitte des Volumens, die ersten 2 fein (Hero)
venv/bin/python fetch_meshes.py --count 40 --heroes 2 --out neurons.npz

# bestimmte Zellen (Zellkern-IDs, z. B. aus der Koregistrierung), die ersten 2 als Hero
venv/bin/python fetch_meshes.py --nuclei 365788,365796,365787 --heroes 2 --out auswahl.npz

# senden: Testsignal (synthetisch) oder eigene Zeitreihe [T x N] als .npy
venv/bin/python send_neurons.py neurons.npz --test-signal --address 127.0.0.1
venv/bin/python send_neurons.py neurons.npz --activity traces.npy --fps 6.3 --address 192.168.x.y
```

| Datei | Aufgabe |
|---|---|
| `fetch_calcium.py` | `select`: koregistrierte Neuronen eines Scans (CAVE `coregistration_manual_v4`, je Zellkern die beste Zuordnung, die nächsten zur Mitte). `traces`: Fluoreszenz aus der NWB-Datei (DANDI, nur der Ausschnitt), dF/F mit dem 10. Perzentil als Grundlinie, über 3 Bilder geglättet, in der Reihenfolge von `neurons.npz`. `video`: Film im selben Zeitfenster (gleiche Uhr wie die Messung), jedes 2. Bild, Theora-Qualität 4. `synapses`: Synapsen zwischen den Neuronen (CAVE `synapses_pni_2`, Datenstand v1300 wie die Meshes, ohne Selbstverbindungen) |
| `send_glb.py` | vorhandenes 3D-Modell (GLB, OBJ, STL) als `N3m0` senden, jedes Teilobjekt eine Nummer ([MAGICS_N.md](MAGICS_N.md#vorhandene-3d-modelle-glb-obj-stl)) |
| `fetch_meshes.py` | Auswahl, Meshes holen (gröbste Server-Stufe, die reicht), Bruchstücke verschmelzen, lose Teile entfernen, vereinfachen, Normalen |
| `send_neurons.py` | Lage im Raum, Normierung der Aktivität (je Neuron 1. bis 99,5. Perzentil), Testsignal, Senden mit Wiederholung |
| `si_udp.py` | Python-Sender des Protokolls (bisher nur `N3m`, `N3a`) |

- **Große Dateien per HTTP (Standard):** Mesh und Film haben je 15 bis 25 MB. `send_neurons.py` startet dafür einen kleinen HTTP-Server (Port 8765) und schickt über UDP nur kurze Verweise (Magic `U`, siehe unten). Server und Brillen laden die Dateien selbst und legen sie nach Prüfsumme im Cache ab (`user://asset_cache`, die 12 neuesten bleiben). Beim nächsten Start, nach einem Neustart der Brille oder beim späten Beitreten wird nichts mehr geladen, solange sich die Daten nicht ändern. Voraussetzungen: Die Brillen erreichen den Python-Rechner im LAN, und dessen Firewall erlaubt TCP 8765 eingehend (Windows fragt beim ersten Start, "Private Netzwerke" erlauben). Die Adresse findet das Skript selbst, sonst `--http-host`. Das Skript muss laufen, solange Brillen laden. Es wiederholt alle 10 s die Verweise und die Aktivität (`--repeat`, Strg+C beendet).
- **Alter Weg per UDP** (`--transfer udp`): Godot liest den UDP-Socket nur einmal pro Bild, der Empfangspuffer des Betriebssystems fasst nur wenige Pakete à 65 KB. Darum sendet das Skript dann gebremst (`--pace`, 10 ms je Paket), und Wiederholungen füllen Lücken. Hintergrund: [UDP_EMPFANG.md](UDP_EMPFANG.md).
- **Testsignal:** zufällige, Calcium-artige Ausschläge (schneller Anstieg, Abklingen etwa 1 s, gelegentlich Gruppen). Nur zum Prüfen der Darstellung. Die Ausgabe warnt jedes Mal.
- **Erzeugte Dateien** (`*.npz`, `*.npy`, `*.csv`, `*.ogv`, `venv/`) sind nicht im Repo.

## Detail und Leistung

| Stufe | Dreiecke je Neuron | Eindruck |
|---|---|---|
| Hero (`--hero-faces`, Standard 150 000) | 150 000 | Zellkörper, Dendriten und Dornen klar, aus 20 cm kaum von 1 Million Dreiecken zu unterscheiden |
| Umgebung (`--faces`, Standard 20 000) | 20 000 | Röhren gut erkennbar; bei 6 000 zerfallen sie in Splitter |

40 Neuronen mit 2 Heroes sind etwa 1,06 Millionen Dreiecke und 24 MB. Das ist für die Brillen (Compatibility-Renderer, Stereo) die obere Grenze und auf der Brille noch nicht gemessen. Weniger Umgebung oder `--faces 10000` hilft. **Größe im Raum:** `send_neurons.py` passt den ganzen Umriss in die 8 x 4 x 3 m-Box ein und vergrößert dann um `--zoom` (Standard 2), mit der Mitte der Zellkörper in der Raummitte auf 1,5 m Höhe. Dann ist 1 µm etwa 7 mm, ein Zellkörper etwa 10 cm groß, die feinsten Fortsätze 1 bis 2 cm. 95 % der Punkte liegen in der Box, einzelne lange Fortsätze reichen bis etwa 1,8 m unter den Boden und 3,6 m hoch. `--zoom 1` passt alles in die Box (Zellkörper etwa 5 cm), `--scale` setzt den Maßstab direkt (Meter pro µm). Die Synapsen-Kugeln behalten ihren Radius in mm.

Der Shader braucht keine Lichtquelle: Flächen, die zur Kamera zeigen, sind hell, Ränder dunkler. Das ist billig und wirkt plastisch. Aktive Neuronen nehmen die Farbe der Farbtabelle an und leuchten.

## Datenzugang

| Quelle | Inhalt | Zugang |
|---|---|---|
| `storage.googleapis.com/iarpa_microns/minnie/minnie65` | Zellkern-Tabelle, Segmentierung v1300 mit Meshes | offen, ohne Anmeldung |
| DANDI, Datensatz 000402 | Calcium-Messungen (NWB, etwa 1,3 TB, einzelne Dateien ladbar) | offen |
| CAVE (`global.daf-apis.com`, `minnie.microns-daf.com`) | Tabellen, Koregistrierung Calcium zu EM-Zellen, Skelette | persönlicher Token und Zustimmung zu den Nutzungsbedingungen |

Lizenz der MICrONS-Daten: CC-BY 4.0, bei Veröffentlichungen den MICrONS-Datensatz nennen.

## Calcium-Daten im Detail

- **Messung:** 14 Scans einer Maus (sub-17797), je 6 Bildebenen (fields) mit etwa 1450 Zellen, 8,6 Bilder pro Sekunde, etwa 97 Minuten. Pro Scan eine NWB-Datei von 60 bis 95 GB (mit Rohbildern); gelesen werden nur die Kurven im Zeitfenster.
- **Koregistrierung:** `coregistration_manual_v4` hat 19 181 Einträge. Am meisten: Sitzung 9 Scan 3 (1709), Sitzung 8 Scan 5 (1626), Sitzung 7 Scan 4 (1529). In Sitzung 9 Scan 3 sind nur die Ebenen 2, 4 und 6 zugeordnet.
- **Unit zu Spalte:** `unit_id` zählt über alle Ebenen durch. Spalte = `unit_id` minus Zellen der Ebenen davor minus 1. Geprüft am 2026-12-10: Die NWB-Datei speichert für einen Teil der Zellen die Position der zugeordneten EM-Zelle. Bei 365 von 388 liegt sie weniger als 5 µm von der Position in `coregistration_manual_v4` entfernt (die übrigen vermutlich spätere Korrekturen der Tabelle).
- **Was man sieht:** Calcium ist langsam (Anstieg und Abklingen über etwa eine Sekunde). Es zeigt, welche Zellen gemeinsam aktiv werden, keine einzelnen Spikes und keine Signalwege über Synapsen. Ausführlich im Kasten "Was man sieht, und was nicht" oben.
- **Reiz:** Laut MICrONS-Veröffentlichung bestehen die Filme aus kurzen Ausschnitten aus Kinofilmen, Sportvideos (Sports-1M) und gerenderten Szenen, dazu künstliche Muster (bewegtes Rauschen mit Richtung). Welche Filme genau, steht nicht in der NWB-Datei. Die Datei enthält auch den Film, den die Maus sah (`acquisition/Video: stimulus_...`, 144 x 256 Pixel, etwa 60 Bilder pro Sekunde, mit Zeitstempeln) sowie Pupille und Laufband.

## Offen

1. **Auf der Brille messen:** Bildrate mit 1 Million Dreiecken, ggf. Detailstufen nach Abstand.
2. **Erklären im Raum:** eine Hero-Zelle hervorheben und ihre Kurve auf einer Tafel mitlaufen lassen (sieht man, dass sie zu bestimmten Filmszenen feuert?), Szenenwechsel markieren. Das macht den Unterschied zu einer Zufallsanimation sichtbar.
3. **Mehr Synapsen:** Zwischen den 40 Zellen gibt es nur 27. Alle Eingänge einer Hero-Zelle (einige tausend, die sendenden Zellen meist ohne Messung, also grau) würden zeigen, wie dicht sie besetzt ist.
4. **UDP-Empfang in einem eigenen Thread:** Damit große Frames (auch aus MATLAB) nicht von der Bildrate abhängen ([UDP_EMPFANG.md](UDP_EMPFANG.md)).
5. **MATLAB:** Die neuen Magics in `udpOpen`/`udpSend` aufnehmen. Bis dahin bauen `tools/matlab/siN3m.m`, `siN3a.m`, `siN3s.m` und `siPackets.m` die Pakete ([MAGICS_N.md](MAGICS_N.md)).
