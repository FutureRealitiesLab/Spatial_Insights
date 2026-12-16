# MATLAB-Seite: Senden, Magics, Demos

Vertiefung zur [README](../README.md). Hier steht, wie eine Simulation Daten an Godot schickt und welche Demos es gibt. Die Darstellung in Godot steht in [VIEWER.md](VIEWER.md).

## Inhalt

- [Wo der MATLAB-Code liegt](#wo-der-matlab-code-liegt)
- [Eine Simulation senden](#eine-simulation-senden)
- [Magics und Eingabeformate](#magics-und-eingabeformate)
- [Regeln für Daten](#regeln-für-daten)
- [Paketformat](#paketformat)
- [Demos](#demos)
- [udpDemo: Steuerfenster](#udpdemo-steuerfenster)
- [Eine eigene Simulation anlegen](#eine-eigene-simulation-anlegen)
- [Datenrate und Auflösung](#datenrate-und-auflösung)

## Wo der MATLAB-Code liegt

Der MATLAB-Code ist **nicht im Repo**. Er liegt in der HTW-Cloud unter *Spatial Insights / Simulation VR Workshop / vr-session-2026-11-25 / matlab-udp* (ein `demo/`-Ordner im Repo steht noch aus, siehe [plan.md](plan.md)).

```text
matlab-udp/
  udp/                 Sender und Werkzeuge
    udpOpen.m, udpSend.m       Sender (öffentliche Funktionen)
    udpListen.m, udpReceive.m  Empfang zum Testen (nicht gleichzeitig mit Godot auf Port 4242)
    udpDrawnow.m               Vorschau der empfangenen Frames
    udpTest.m, udpDemo.m       alle Magics bzw. alle Demos nacheinander
    PROTOCOL.md                vollständiges Paketformat
    HEADER_SESSION.md, README.md
  agg2d agg3d diff2d diff3d fhp gol hpp lbm2d lbm3d lsm2d-dyn lsm3d-dyn
  md2d md3d mycel3d nasch-map planet3d      je ein Ordner pro Simulation
  bitoperations                             Bit-Hilfen
```

Mindestens `udp/` muss im MATLAB-Pfad sein. MATLAB 2024b oder neuer (`arguments`-Blöcke, `udpport`).

## Eine Simulation senden

```matlab
u = udpOpen(magic="S3v0", address="127.0.0.1", port=4242, vspan=[0 1]);
for t = 1:1000
    field = ...;              % [ny nx nz], Werte im Bereich vspan
    udpSend(u, field, t);     % t = aufsteigende Frame-ID
    pause(1/20);
end
```

- `address`: `127.0.0.1`, wenn Godot auf demselben Rechner läuft, sonst die IPv4 des Server-PCs. Für eine einzelne Brille ohne Server die IP der Brille ([VIEWER.md](VIEWER.md#rollen-und-netzwerk)).
- `port`: muss zu `sim/udp_port` in Godot passen (Standard 4242).
- `box=[xmin xmax ymin ymax zmin zmax]` setzt die Ebene in den Raum (Meter, Standard `[0 8 0 4 0 3]`).
- `udpOpen` erzeugt pro Lauf eine neue Session-ID, ein Neustart der Simulation wird in Godot sofort erkannt.
- Mehrere Magics gleichzeitig: pro Magic ein eigenes `u` öffnen.

## Magics und Eingabeformate

Das Protokoll ist typisiert. Der vierstellige Magic wählt Datenformat **und** Darstellung. Stelle 1 Datentyp (S Skalar, V Vektor, C Zellularautomat, P Partikel, N Neuronen, T reserviert), Stelle 2 Dimension (2 oder 3), Stelle 3 Darstellung (`s` Fläche oder Schnitte, `v` Volumen, `p` Punkte, `q` Pfeile), Stelle 4 eine Zusatzziffer.

| `magic` | Darstellung | MATLAB-Eingabe |
|---|---|---|
| `S2s<m>` / `C2s<m>` | Skalarfeld bzw. Automat, `m`: 0 Ebene, 1 Höhenfläche, 2 Kugel, 3 Torus | `[ny nx]` |
| `S3s<n>` / `C3s<n>` | `n` xy-Schnitte (`0`: drei Mittelschnitte) | `[ny nx nz]` |
| `S3v<a>` / `C3v<a>` | Volumen (Raymarching), `a`: 0 Standard, 1..9 Deckkraft 0,1..0,9 | `[ny nx nz]` |
| `V2p<k>` / `V3p<k>` | Gitterpunkte, um den Vektor verschoben (`k`=1 autoskaliert, 0 Originallänge) | `[ny nx 1 2]` / `[ny nx nz 3]` |
| `V2q<c>` / `V3q<c>` | Pfeile mit exakter Länge (`c`=0 Farbe nach Betrag, 1..9 feste Farbe) | wie `V2p` |
| `P2p<c>` / `P3p<c>` | Partikel (`c`=0 Farbe nach Geschwindigkeit, 1..9 feste Farbe) | `[N nd]` oder `[N 2*nd]` mit Geschwindigkeit |
| `P2q<c>` / `P3q<c>` | Partikelvektoren (auch Straßen), Verschiebung in Box-Einheiten | `[N 2*nd]` |
| `N3m<k>` / `N3a<k>` | Neuronen-Meshes bzw. Aktivität je Neuron (Zeitreihe oder live) | bisher nur Python-Sender, siehe [NEURONS.md](NEURONS.md) |
| `T...` | reserviert (Verkehr) | nicht umgesetzt |

## Regeln für Daten

- **Achsen:** Dimension 1 = y (`ny`), 2 = x (`nx`), 3 = z, wie bei `imagesc`. Gesendet wird spaltenweise (`data(:)`).
- **Wertebereich:** `vspan=[vmin vmax]` gilt für alle S/V-Komponenten, Werte werden abgeschnitten und auf 0..255 quantisiert.
- **Partikel:** unquantisiert als `float32`, absolute Positionen in den Einheiten der Box. Der Sender skaliert und platziert selbst. Ein leerer P-Frame (0 Partikel) wird von Godot derzeit verworfen.
- **Automaten:** 1, 2, 4 oder 8 Bit pro Zustand gepackt (`nostates`).
- **Ebenen:** Das vollständige Magic ist der Ebenenschlüssel. Mehrere Magics dürfen dieselbe Frame-ID haben.
- **Spatial Box:** Die Box des ersten Frames eines Magics gilt für die ganze Session. 2D-Daten liegen bei `zmin`, Höhenflächen reichen von `zmin` bis `zmax`, Kugel und Torus sitzen in der Boxmitte. Die Daten füllen genau die Box, es wird nicht verzerrt.

## Paketformat

Jedes Datagramm beginnt mit 44 Byte (little-endian): Magic (4 Byte ASCII), Session-ID, Frame-ID, Chunk-Index, Chunk-Anzahl (je uint32) und die Spatial Box (6 x float32). Danach folgt ein Zusatz-Header (S/V 76 Byte gesamt, P 52, C 57) und die Nutzdaten. Vollständig: `udp/PROTOCOL.md` im MATLAB-Ordner.

- **Frame-ID:** Innerhalb einer Session gilt ein Frame nur, wenn seine ID größer ist als die des letzten fertigen.
- **Chunking:** `udpSend` baut alle Datagramme in einem Puffer und schreibt in Stücken zu zwei Datagrammen mit 2 ms Pause. `datagramSize` (Standard 65000, 1000..65000) ist die gesamte UDP-Nutzlast mit Header.

## Demos

Jeder Ordner hat ein `demo.m` (mit den Hilfen `myInit`, `myUpdate`, `mySendnow`, `myDrawnow`). Alle Demos laufen mit `udpDemo` nacheinander, einzeln mit `cd <Ordner>; demo`.

| Ordner | Inhalt (Kurzfassung) |
|---|---|
| `gol` | Game of Life (Zellularautomat) |
| `hpp`, `fhp` | Gittergas-Automat (HPP bzw. FHP), Strömung aus Teilchen auf dem Gitter |
| `lbm2d`, `lbm3d` | Lattice-Boltzmann-Strömung (Luftstrom), Skalar- bzw. Vektorfeld |
| `diff2d`, `diff3d` | Diffusion als bitweiser Automat |
| `agg2d`, `agg3d` | Aggregation (Cluster wachsen), bitweiser Automat |
| `lsm2d-dyn`, `lsm3d-dyn` | dynamische Partikelsimulation (gedämpftes Velocity Verlet) |
| `md2d`, `md3d` | Molekulardynamik (Lennard-Jones), Partikel |
| `nasch-map` | Nagel-Schreckenberg-Verkehr auf einer Karte |
| `planet3d` | Sonnensystem als N-Körper-Problem |
| `mycel3d` | Pilzmyzel im Boden (siehe unten) |

**`mycel3d`** (neu, 2026-11-25): Space-Colonization-Wachstum, Magic `P3p0`. 3000 Nährstoffpunkte liegen im Raum, das Myzel wächst von der Deckenmitte ("wie Pilz im Boden") in die Tiefe, bis zu 8000 Knoten, Farbe nach Alter. Ablauf je Schritt: jeder Nährstoff wird dem nächsten Knoten in Reichweite zugeordnet, jeder Knoten mit Zuordnung bekommt einen neuen Knoten in gemittelter Richtung plus Rauschen, erreichte Nährstoffe werden verbraucht. 10 Frames/s, in etwa 20 s ist der Raum durchwachsen. Parameter in `myInit.m` (`nFood`, `step`, `reach`, `kill`, `noise`, `maxNew`, `nMax`). Beschreibung: `mycel3d/README.md`.

## udpDemo: Steuerfenster

`udpDemo` startet alle Demos in einer Schleife und öffnet ein schmales Steuerfenster (Größe frei änderbar, die Spalten passen sich an):

- **Anzeige:** `k/N` und Name der laufenden Simulation.
- **Weiter:** Leertaste (Fenster im Fokus) oder Klick auf den Demo-Button springt direkt dorthin.
- **Rotation:** Der Schalter neben jedem Button nimmt die Demo aus der Schleife oder wieder hinein. Ein Klick auf den Button startet sie trotzdem.
- **Auto-Weiter:** an/aus. Aus bleibt die laufende Demo, bis Leertaste oder Klick sie wechselt.
- **Dauer je Demo:** mit `-` und `+` in 5-s-Schritten (5 bis 600 s, Start 20 s). Die Zeit zählt ab dem ersten gesendeten Frame.

Technik: `udpSend` prüft bei jedem Aufruf die Flags im Root-Objekt (`setappdata(0,...)`) und wirft bei Wechsel den Fehler `udpDemo:skip`, den `udpDemo` abfängt. Dadurch braucht keine Demo eigenen Code. Die Buttons sind `Enable inactive` mit `ButtonDownFcn`, damit sie den Tastaturfokus nicht an sich ziehen. Erweiterung samt Code: `udp/udpDemo_Erweiterung.md`. Bekannte Folge: `agg2d` und `agg3d` zeigen ihr Endbild nicht mehr, weil `demo(inf)` bis zum Wechsel läuft.

## Eine eigene Simulation anlegen

1. Ordner kopieren (z. B. `mycel3d`) und umbenennen, `demo.m` bleibt der Einstieg.
2. `myInit` legt Parameter und Zustand an, `myUpdate` rechnet einen Schritt, `mySendnow` ruft `udpSend` mit dem gewünschten Magic, `myDrawnow` ist die optionale lokale Vorschau.
3. Magic und Box wählen ([Tabelle oben](#magics-und-eingabeformate)). Partikelpositionen liegen in Box-Einheiten.
4. Mit `udpDemo` zeigt sich der neue Ordner automatisch in der Liste (er braucht nur `demo.m` auf oberster Ebene).

## Datenrate und Auflösung

Begrenzend ist meist der MATLAB-Sender: Ein `write()` kostet etwa 10 ms je Datagramm von bis zu 65 kB. Große Datagramme werden im WLAN in ~1500-Byte-Fragmente zerlegt, geht eines verloren, ist das ganze Datagramm weg. Bei vielen "Verworfen" im Overlay `datagramSize` senken, das Gitter verkleinern oder die Sendefrequenz senken. Richtwerte (uint8, 1 Byte/Voxel): 32³ = 32 KB/Frame, 64³ = 256 KB, 128³ = 2 MB. Die gemessenen Werte für den Weg zu den Brillen stehen in [ARCHITECTURE.md](ARCHITECTURE.md#messungen).
