# Neue Magics: Objekte, Werte je Objekt, Punkte, Film (N3m, N3a, N3s, N2v)

Für den Einstieg in MATLAB. Stand 2026-12-11, Branch `claude/admiring-maxwell-khfx2g`. Die bisherigen Magics (`S`, `V`, `C`, `P`) bleiben unverändert ([MATLAB.md](MATLAB.md)). Anwendung mit echten Neuronen: [NEURONS.md](NEURONS.md).

## Inhalt

- [Worum es geht](#worum-es-geht)
- [Wofür in MATLAB](#wofür-in-matlab)
- [Schnellstart in MATLAB](#schnellstart-in-matlab)
- [Die Magics im Einzelnen](#die-magics-im-einzelnen)
- [Paketformat](#paketformat)
- [Regeln und Stolperstellen](#regeln-und-stolperstellen)
- [Vorhandene 3D-Modelle (GLB, OBJ, STL)](#vorhandene-3d-modelle-glb-obj-stl)
- [Große Dateien per HTTP (Magic U)](#große-dateien-per-http-magic-u)
- [Dateien](#dateien)
- [Geprüft](#geprüft)
- [Offen: Heatmap auf Flächen (Topographie)](#offen-heatmap-auf-flächen-topographie)

## Worum es geht

Bisher schickt MATLAB Felder und Partikel, jeden Frame komplett. Die neuen Magics trennen **Form** und **Zustand**:

1. **Formen einmal schicken** (`N3m`): beliebig viele Objekte aus Dreiecken, jedes mit einer Nummer 1..N. Zum Beispiel Nervenzellen, Gebäude, Bauteile, Organe.
2. **Pro Frame nur noch einen Wert je Objekt** (`N3a`): N Zahlen zwischen 0 und 1. Die Brillen färben jedes Objekt mit der gemeinsamen Farbtabelle (`R`, Farbmenü). Bei 1000 Objekten sind das 1000 Byte pro Frame statt Megabytes.
3. **Optional Punkte, die mit einem Objekt aufleuchten** (`N3s`), z. B. Synapsen, Sensoren, Haltestellen.
4. **Optional ein Film dazu** (`N2v`), der synchron mitläuft.

`N3a` geht auf zwei Arten:

- **Live** (ein Zeitschritt pro Frame): wie bisher, MATLAB rechnet und schickt jeden Frame.
- **Als ganze Zeitreihe** (T Zeitschritte auf einmal): Die Brillen spielen sie selbst ab, alle zur selben Zeit (Serveruhr). Am Server: `P` Abspielen/Pause, `[` und `]` 10 s zurück/vor. Gut für fertig gerechnete Läufe oder Messdaten: ruckelfrei, egal wie das Netz ist.

## Wofür in MATLAB

| Beispiel | Formen (`N3m`) | Wert je Objekt (`N3a`) |
|---|---|---|
| Neuronales Netz (LIF, Izhikevich) auf echten Zellformen | Neuronen aus MICrONS (`neurons.npz`) | Membranspannung oder Spikes |
| Epidemie in einer Stadt | Gebäude aus einem Stadtmodell (GLB) | Anteil Infizierter je Gebäude |
| Wärme oder Spannung in einer Baugruppe | Bauteile aus CAD (STL je Teil) | Temperatur je Bauteil |
| Stromnetz, Verkehrsnetz | Knoten als Kugeln oder Häuser | Last, Auslastung |
| Agenten, Zellen, Moleküle mit fester Form | je eine Form | Zustand |

Wenn sich die **Form** selbst bewegt oder ändert, sind die bisherigen Magics (`P`, `S`) besser. `N3m` ist für feste Formen gedacht.

## Schnellstart in MATLAB

Funktionen in `tools/matlab/` (in den MATLAB-Pfad legen). Sie bauen nur die Bytes, gesendet wird mit `udpport` wie bisher.

```matlab
box = [0 8 0 4 0 3];                 % Spatial Box in Metern
session = randi(2^32 - 1);           % EINE Session fuer Formen und Werte
u = udpport;

% 1. Formen einmal: V [nv x 3] in Metern, F [nf x 3] 1-basiert, id [nv x 1] = Objekt 1..N
[th, pl] = siN3m(V, F, id, N);
pk = siPackets('N3m0', session, 1, box, th, pl);
for i = 1:numel(pk), write(u, pk{i}, "uint8", "127.0.0.1", 4242); pause(0.002); end

% 2. Werte live, jeden Frame: a ist [1 x N] mit Werten 0..1
for t = 1:1000
    a = ...;                                     % Simulation
    [th, pl] = siN3a(a, 0);
    pk = siPackets('N3a0', session, t, box, th, pl);
    for i = 1:numel(pk), write(u, pk{i}, "uint8", "127.0.0.1", 4242); end
    pause(1/30);
end
```

Als ganze Zeitreihe statt live: `[th, pl] = siN3a(A, fps)` mit `A` als `[T x N]`, einmal senden. Ein lauffähiges Beispiel mit drei Würfeln, die nacheinander aufleuchten: `tools/matlab/siDemoN.m`.

## Die Magics im Einzelnen

Die Ziffer `k` am Ende (0..9) verbindet zusammengehörige Teile: `N3a0` färbt `N3m0` und `N3s0`, `N2v0` läuft im Takt von `N3a0`. Die Reihenfolge der Ankunft ist egal.

| Magic | Inhalt | MATLAB-Funktion | Typ-Header (12 Byte ab Byte 44) | Nutzdaten |
|---|---|---|---|---|
| `N3m<k>` | Formen von N Objekten | `siN3m(V, F, id, N)` | uint32 Punkte `nv`, uint32 Dreiecke `nf`, uint32 Objekte `N` | float32 Punkte `[nv x 3]`, int8 Normalen `[nv x 4]` (x y z 0, ±127), float32 Objektnummer je Punkt `[nv]` (0-basiert), uint32 Dreiecke `[nf x 3]` (0-basiert) |
| `N3a<k>` | Wert je Objekt, 1 oder T Zeitschritte | `siN3a(A, fps)` | uint32 Zeitschritte `T`, uint32 Objekte `N`, float32 Schritte pro Sekunde | uint8 `[T x N]`, erst alle Objekte von Schritt 1, dann Schritt 2 ... (0..255 = 0..1) |
| `N3s<k>` | Kugeln, die mit einem Objekt leuchten | `siN3s(P, pre, post, N, r)` | uint32 Kugeln `S`, uint32 Objekte `N`, uint32 Radius in mm | float32 Positionen `[S x 3]`, float32 Objekt, dessen Wert die Kugel leuchten lässt `[S]`, float32 zweites Objekt `[S]` (beides 0-basiert) |
| `N2v<k>` | Film | (bisher Python) | uint32 Bytes, uint32 Breite, uint32 Höhe | Ogg-Theora-Datei (`.ogv`) |

- **Positionen** sind absolut in Metern, in den Achsen von MATLAB (x, y Boden, z oben), wie bei den Partikeln. Die Box legt nur den Rahmen fest, es wird nichts umgerechnet.
- **Beim Film** ist die Box die Leinwand: x und z spannen das Bild auf, y ist die Lage (Blick in Richtung +y).
- **Farbe:** Wert 0 ist das untere Ende der Farbtabelle, 1 das obere. Leuchten tut ein Objekt ab etwa 0,1. Wertebereich und Vorlage gelten für alle Ebenen (Farbmenü `M`).

## Paketformat

Wie alle Magics (Protokoll v2): Jedes Datagramm beginnt mit 44 Byte, little-endian.

| Byte | Inhalt |
|---|---|
| 0..3 | Magic, 4 ASCII-Zeichen |
| 4..7 | Session (uint32) |
| 8..11 | Frame-ID (uint32), aufsteigend je Magic |
| 12..15 | Index dieses Datagramms (uint32, ab 0) |
| 16..19 | Anzahl Datagramme des Frames (uint32) |
| 20..43 | Box `[xmin xmax ymin ymax zmin zmax]` (6 x float32) |
| 44..55 | Typ-Header (bei allen `N`-Magics 12 Byte) |
| ab 56 | Stück der Nutzdaten |

Jedes Datagramm ist höchstens 65 000 Byte groß und trägt den vollen Kopf. `siPackets` zerlegt automatisch.

## Regeln und Stolperstellen

- **Eine Session:** Formen und Werte müssen dieselbe Session-ID haben. Eine neue Session löscht in Godot alle Ebenen. Wer `N3m` mit einem anderen Programm schickt (z. B. Python) und `N3a` aus MATLAB, braucht dieselbe Session. Am einfachsten schickt ein Programm alles.
- **Frame-IDs:** je Magic aufsteigend. Dieselbe ID noch einmal ist eine Wiederholung: Godot füllt nur fehlende Datagramme auf und zeigt nichts doppelt.
- **Große Formen** (mehrere MB): langsam senden (`pause(0.002)` bis `pause(0.01)` je Datagramm) und nach einigen Sekunden wiederholen. Godot liest UDP nur einmal pro Bild, der Puffer des Betriebssystems fasst wenige große Pakete ([UDP_EMPFANG.md](UDP_EMPFANG.md)). Für sehr große Dateien gibt es HTTP (siehe unten).
- **Dreiecke gegen den Uhrzeigersinn** von außen gesehen. Sonst sieht man die Innenseite. Bei `isosurface` und `stlread` passt das meist. Falls ein Objekt "ausgehöhlt" aussieht: `F = F(:, [1 3 2])`.
- **Kanten:** `siN3m` mittelt die Normalen an gemeinsamen Ecken, Objekte wirken dann rund. Für harte Kanten (Würfel, Gebäude) jede Fläche mit eigenen Ecken anlegen.
- **Objektnummern** in MATLAB 1-basiert, auf dem Draht 0-basiert (die Funktionen ziehen 1 ab).
- **Grenzen:** bis 16 384 Objekte, `T x N` bis 16 384², Dreiecke so viele, wie die Brille schafft (etwa 1 Million für die ganze Szene, noch nicht auf der Brille gemessen).
- **Zeitreihe und Live mischen:** Ein Frame mit `T = 1` ersetzt eine Zeitreihe und umgekehrt.

## Vorhandene 3D-Modelle (GLB, OBJ, STL)

`N3m` ist kein Dateiformat, sondern drei Listen: Eckpunkte, Dreiecke und eine Objektnummer pro Ecke. Ein vorhandenes Modell muss man also in diese Listen zerlegen. Dafür gibt es `tools/microns/send_glb.py`:

```bash
python send_glb.py stadt.glb                                  # Formen senden, in die Box einpassen
python send_glb.py stadt.glb --activity werte.csv --fps 2     # dazu eine Zeitreihe aus CSV
```

- Jedes Teilobjekt im Szenenbaum des Modells (jedes Mesh mit eigenem Namen) wird ein Objekt. Nummeriert wird nach Namen sortiert. Die Zuordnung Nummer zu Name steht in `stadt.objects.csv` (Spalten für Python 0-basiert und MATLAB 1-basiert).
- glTF hat y oben, Spatial Insights z oben. Das Skript dreht das Modell (`--no-y-up` für Modelle mit z oben, etwa viele STL aus CAD). Es wird in die Box eingepasst, oder mit `--scale 1 --offset x y z` in Metern gesetzt.
- **Modelle vorbereiten mit dem [Situs Asset Converter](https://github.com/David-Brenn/situs-asset-converter)** (David Brenn): wandelt CAD (STEP, IGES), DXF und Meshes (GLB, OBJ, STL, PLY) in GLBs, die auf der Brille gut laufen: Meter, y oben, Dreiecksbudget, doppelte Flächen entfernt, mit Prüfbericht. Danach `send_glb.py`. **Wichtig: mit `--no-merge`** (im Fenster: *Merge* abwählen). Sonst fasst der Converter alle Teile gleichen Materials zu einem Mesh zusammen, und `send_glb.py` sieht nur noch ein Objekt. Geprüft am 2026-12-11 mit Würfel, Kugel, Zylinder: mit `--no-merge` drei Objekte mit Namen, ohne eines. Da der Converter schon Meter und y oben liefert, passt `send_glb.py --scale 1` (echte Größe) oder ohne `--scale` (in die Box eingepasst).

  ```bash
  python -m situs_assets convert gelaende.step -o out/ --no-merge     # im Converter-Ordner
  python send_glb.py out/gelaende.glb --scale 1 --offset 4 2 0        # in tools/microns
  ```

- In MATLAB geht es auch direkt: STL je Bauteil mit `stlread` laden, Punkte und Dreiecke untereinanderhängen, `id` je Bauteil setzen, `siN3m`.
- Live-Werte aus MATLAB zu Formen aus Python brauchen dieselbe Session (siehe oben). Für den Anfang daher: Formen und Werte aus MATLAB, oder beides aus Python.

## Große Dateien per HTTP (Magic U)

Für sehr große, einmalige Daten (Formen ab einigen MB, Filme) können die Python-Werkzeuge statt UDP einen Verweis schicken: Magic `U` plus die Buchstaben 1, 3 und 4 des Ziels (`UNm0` für `N3m0`, `UNv0` für `N2v0`). Der Verweis enthält Adresse und Prüfsumme. Server und Brillen laden die Datei per HTTP vom sendenden Rechner und behalten sie im Cache. MATLAB braucht das für den Einstieg nicht.

## Dateien

| Datei | Inhalt |
|---|---|
| `tools/matlab/siPackets.m` | Frame in Datagramme zerlegen (gemeinsamer Kopf) |
| `tools/matlab/siN3m.m`, `siN3a.m`, `siN3s.m` | Typ-Header und Nutzdaten der neuen Magics |
| `tools/matlab/siDemoN.m` | Beispiel: drei Würfel, die nacheinander aufleuchten |
| `tools/microns/si_udp.py` | dasselbe in Python, dazu HTTP-Verweise |
| `tools/microns/send_glb.py` | vorhandene 3D-Modelle als `N3m` senden |
| [Situs Asset Converter](https://github.com/David-Brenn/situs-asset-converter) (eigenes Repo) | CAD, DXF und Meshes zu brillentauglichen GLBs aufbereiten (mit `--no-merge` für `send_glb.py`) |
| `godot/udp_receiver.gd` | Empfang (`header_neuron`) |
| `godot/neuron_view.gd`, `neuron.gdshader`, `synapse.gdshader`, `neuron_activity.gdshaderinc` | Darstellung |

## Geprüft

- Die MATLAB-Funktionen liefen in GNU Octave 8 (gleiche Sprache). Die erzeugten Datagramme sind Byte für Byte gleich mit dem Python-Sender (Formen, Zeitreihe über zwei Datagramme, Punkte).
- Die Datagramme aus Octave hat Godot 4.7.1 angezeigt: drei Würfel, die einzeln nach ihrem Wert leuchten.
- `send_glb.py` mit einem GLB aus Würfel, Kugel und Zylinder: drei Objekte, einzeln eingefärbt, richtig herum.
- **Nicht geprüft:** `udpport` in echtem MATLAB (Octave hat es nicht), `siDemoN.m` als Ganzes, die Brille.

## Offen: Heatmap auf Flächen (Topographie)

Noch nicht umgesetzt (Stand 2026-12-11).

**Anwendungsfall:** Wald- und Flächenbrände auf echtem Gelände.

- **Simulation:** MATLAB rechnet die Ausbreitung eines Feuers über verschiedene Topographien (Hang, Tal, Wind) und zeigt sie auf dem Gelände im Raum.
- **Messdaten:** einen realen Flächenbrand nachzeichnen, z. B. aus Daten in NRW. Geeignete offene Daten wären etwa Geländemodelle von OpenGeodata.NRW und Brandflächen oder Hitzepunkte aus Satellitendaten (Copernicus EMS, NASA FIRMS). Welche Daten genau, ist noch zu klären.

**Problem:** `N3m` färbt immer ein ganzes Objekt mit einem Wert. Eine Topographie aus einem Stück (z. B. ein GLB aus Blender) wäre einfarbig. Eine Heatmap über die Fläche geht heute nicht.

**Mögliche Wege:**

| Weg | Wie | Aufwand | Eignet sich für |
|---|---|---|---|
| A. Kacheln | `send_glb.py --tiles 64x64` schneidet das Gelände in ein Raster, jede Kachel ist ein Objekt, `N3a` färbt sie | klein, nur Python, Godot bleibt unverändert | grobe Heatmap (bis 16 384 Kacheln), schneller Einstieg |
| B. Wert pro Eckpunkt | jeder Eckpunkt bekommt einen eigenen Wert statt jedes Objekt | mittel (Godot und Format) | Simulation direkt auf dem Netz, z. B. FEM-Ergebnisse |
| C. Bild auf die Fläche | MATLAB schickt eine Matrix `[ny nx]` wie bei `S2s0`, Godot legt sie über die UV-Koordinaten des GLB auf die Fläche (neuer Magic, z. B. Textur zu `N3m<k>`) | mittel (Godot, neuer Magic) | Rasterdaten über Gelände, beliebig fein, flüssig animierbar |

**Empfehlung:** C für Brände. Brandsimulationen rechnen meist auf einem Raster (Zellularautomat, Ausbreitungsmodell), und auch Messdaten liegen als Raster vor. Die Matrix passt dann direkt auf das Gelände. A taugt als schneller erster Test.

**Mögliche Erweiterungen im [Situs Asset Converter](https://github.com/David-Brenn/situs-asset-converter)** (statt in `send_glb.py`), weil er Geometrie ohnehin aufbereitet:
- Weg A: Option, eine Fläche in ein Raster von Kacheln zu zerlegen (jede Kachel ein eigenes Objekt mit Namen nach Zeile und Spalte, z. B. `tile_012_034`).
- Weg C: UV-Koordinaten für Gelände aus der Draufsicht erzeugen (x, y auf 0..1 der Ausdehnung), damit eine Matrix aus MATLAB ohne Umrechnung passt.
- Eine Liste Nummer zu Name schreiben (wie `send_glb.py` mit `<modell>.objects.csv`), damit MATLAB weiß, welche Spalte welches Objekt färbt.

**Zu klären:**
- Woher kommt das Gelände: GLB aus Blender, oder direkt ein Höhenraster aus MATLAB? Ein reines Höhenraster kann MATLAB heute schon als `S2s1` schicken, dann bestimmt der Wert aber Höhe und Farbe zugleich.
- Hat das GLB UV-Koordinaten, die zum Raster der Daten passen? Sonst müsste die Zuordnung aus den Lagekoordinaten berechnet werden.
- Welche Auflösung brauchen die Daten, und wie oft ändern sie sich (live oder als Zeitreihe)?
