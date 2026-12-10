# Neuronen: MICrONS-Daten im Raum (Prototyp)

Vertiefung zur [README](../README.md). Hier steht, wie echte Neuronen aus dem MICrONS-Datensatz (1 mm³ Maus-Sehrinde, Elektronenmikroskopie und Calcium-Messungen) in Spatial Insights kommen und wie ihre Aktivität abgespielt wird. Stand 2026-12-10: Meshes und Darstellung funktionieren, die echten Calcium-Daten sind noch nicht angebunden (siehe [Offen](#offen)).

![Neuronen mit Testsignal, Blick aus der Mitte](img/neurons_testsignal.png)

*40 Neuronen um die Mitte des Volumens, 2 davon fein (Hero). Die Farbe zeigt ein **synthetisches Testsignal**, keine Messdaten. Aufgenommen mit Godot 4.7.1 in Software-Rendering.*

## Inhalt

- [Idee](#idee)
- [Ablauf](#ablauf)
- [Magics N3m und N3a](#magics-n3m-und-n3a)
- [Abspielen](#abspielen)
- [Werkzeuge in tools/microns](#werkzeuge-in-toolsmicrons)
- [Detail und Leistung](#detail-und-leistung)
- [Datenzugang](#datenzugang)
- [Offen](#offen)

## Idee

Spatial Insights bleibt die Basis, die Neuronen sind ein weiteres Darstellungsmodul. Der Magic bleibt das gemeinsame Protokoll und bekommt den Datentyp `N`:

- **Geometrie einmal** (`N3m<k>`): die Meshes vieler Neuronen in einem Frame. Der Server hält ihn im Late-Join-Cache, neue Brillen bekommen ihn automatisch.
- **Aktivität als Zeitreihe** (`N3a<k>`): eine Matrix Zeit x Neuronen, einmal gesendet. Jede Brille spielt sie selbst ab, im Takt des Servers. Pro Frame geht nichts mehr übers Netz.
- **Aktivität live** (`N3a<k>` mit einem Zeitschritt): ein Wert pro Neuron und Frame, z. B. aus einer MATLAB-Simulation auf denselben Meshes.

Die Daten kommen von einem Python-Sender (`tools/microns`), der dasselbe UDP-Protokoll spricht wie `udpSend` in MATLAB. Für die bestehenden MATLAB-Simulationen ändert sich nichts.

## Ablauf

```mermaid
flowchart LR
  subgraph PY["Python (einmal, vor der Sitzung)"]
    NUC["Zellkern-Tabelle<br/>(oeffentlich)"] --> FM["fetch_meshes.py<br/>Auswahl, Meshes,<br/>vereinfachen"]
    SEG["Segmentierung v1300<br/>Meshes (oeffentlich)"] --> FM
    FM --> NPZ["neurons.npz"]
    CA["Calcium-Daten<br/>(DANDI, offen)"] -.-> TR["traces.npy<br/>[T x N]"]
  end
  NPZ --> SN["send_neurons.py"]
  TR --> SN
  SN -- "UDP 4242<br/>N3m0, N3a0" --> SRV["Server<br/>(Godot)"]
  SRV -- "ENet, Late Join" --> HMD["Brillen<br/>neuron_view.gd<br/>neuron.gdshader"]
```

1. `fetch_meshes.py` wählt Neuronen aus (um einen Zellkern oder per Liste von Zellkern-IDs), sucht ihre Zelle in der Segmentierung v1300, lädt die Meshes und vereinfacht sie: Hero-Neuronen fein, die übrigen gröber.
2. `send_neurons.py` dreht die Daten in den Raum (Hirnoberfläche oben), passt sie in die Spatial Box ein und sendet Mesh und Aktivität.
3. Der Server verteilt beides wie jeden anderen Frame. Die Brillen bauen das Mesh einmal und legen die Zeitreihe als Textur auf die GPU. Der Shader färbt jedes Neuron nach seinem Wert zur aktuellen Zeit.

## Magics N3m und N3a

Gemeinsamer Header wie bei allen Magics (44 Byte, siehe [MATLAB.md](MATLAB.md#paketformat)), dann 12 Byte Typ-Header, dann die Nutzdaten. Gesamtkopf 56 Byte, little-endian.

| Magic | Typ-Header (ab Byte 44) | Nutzdaten |
|---|---|---|
| `N3m<k>` | uint32 Punkte `nv`, uint32 Dreiecke `nf`, uint32 Neuronen `nn` | float32 Punkte `[nv x 3]` (absolut in Box-Einheiten, x y z, z oben), int8 Normalen `[nv x 4]` (x y z 0, ±127), float32 Neuronen-Index je Punkt `[nv]` (0 .. nn-1), uint32 Dreiecke `[nf x 3]` (gegen den Uhrzeigersinn von außen) |
| `N3a<k>` | uint32 Zeitschritte `T`, uint32 Neuronen `N`, float32 Schritte pro Sekunde | uint8 `[T x N]` zeitschrittweise (erst alle Neuronen von Schritt 0, dann Schritt 1, ...), 0..255 entspricht 0..1 |

- Mesh und Aktivität mit gleicher Ziffer `k` gehören zusammen, die Reihenfolge der Ankunft ist egal.
- `T = 1` ist ein Live-Wert und wird sofort gezeigt. `T > 1` ist eine Zeitreihe, die abgespielt wird.
- Grenzen: `N` bis 16384, `T * N` bis 16384² (lange Zeitreihen liegen in Blöcken nebeneinander in einer Textur).
- Farbe: gemeinsame Farbtabelle (`R`, Farbmenü), Wertebereich wie bei den Feldern.
- Code: `udp_receiver.gd` (`header_neuron`), `scene_view.gd` (`_neurons`), `neuron_view.gd` (Mesh, Textur, Zeit), `neuron.gdshader`.

**Aus MATLAB:** `udpSend` kennt `N` noch nicht (der MATLAB-Code liegt in der HTW-Cloud). Für eine eigene Simulation auf den MICrONS-Meshes reicht es, `N3a0` mit `T = 1` nach obigem Format zu senden: Header plus `uint8`-Werte `[N]` je Frame. Das Mesh schickt vorher einmal `send_neurons.py` in derselben Session, oder MATLAB übernimmt beides.

## Abspielen

Der Server gibt den Abspielzustand vor (`SimulationRelay.view_settings["playback"]`: Anker als Unix-Zeit in ms, Position in s, Geschwindigkeit, läuft oder steht). Jede Brille rechnet die aktuelle Position selbst aus. Kommt eine neue Zeitreihe (neue Session), startet sie für alle von vorn.

| Taste (Server oder Direkt-Instanz) | Wirkung |
|---|---|
| `P` | Abspielen / Pause für alle |
| `[` / `]` | 10 s zurück / vor |

Die Brillen müssen dafür ungefähr dieselbe Uhrzeit haben (Netzwerkzeit, NTP). Bei Calcium-Daten mit wenigen Bildern pro Sekunde fallen einige zehn Millisekunden Abweichung nicht auf.

## Werkzeuge in tools/microns

```bash
cd tools/microns
python -m venv venv && venv/bin/pip install -r requirements.txt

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
| `fetch_meshes.py` | Auswahl, Meshes holen (gröbste Server-Stufe, die reicht), Bruchstücke verschmelzen, lose Teile entfernen, vereinfachen, Normalen |
| `send_neurons.py` | Lage im Raum, Normierung der Aktivität (je Neuron 1. bis 99,5. Perzentil), Testsignal, Senden mit Wiederholung |
| `si_udp.py` | Python-Sender des Protokolls (bisher nur `N3m`, `N3a`) |

- **Wiederholung:** UDP verliert bei großen Frames (das Mesh hat 10 bis 25 MB) gelegentlich Pakete. `send_neurons.py` sendet deshalb alle 10 s erneut (`--repeat`, Strg+C beendet). Godot verwirft schon vollständige Frames, und Brillen im Direktmodus, die später starten, bekommen die Daten so auch.
- **Testsignal:** zufällige, Calcium-artige Ausschläge (schneller Anstieg, Abklingen etwa 1 s, gelegentlich Gruppen). Nur zum Prüfen der Darstellung. Die Ausgabe warnt jedes Mal.
- **Erzeugte Dateien** (`*.npz`, `*.npy`, `*.csv`) sind nicht im Repo.

## Detail und Leistung

| Stufe | Dreiecke je Neuron | Eindruck |
|---|---|---|
| Hero (`--hero-faces`, Standard 150 000) | 150 000 | Zellkörper, Dendriten und Dornen klar, aus 20 cm kaum von 1 Million Dreiecken zu unterscheiden |
| Umgebung (`--faces`, Standard 20 000) | 20 000 | Röhren gut erkennbar; bei 6 000 zerfallen sie in Splitter |

40 Neuronen mit 2 Heroes sind etwa 1,06 Millionen Dreiecke und 24 MB. Das ist für die Brillen (Compatibility-Renderer, Stereo) die obere Grenze und auf der Brille noch nicht gemessen. Weniger Umgebung oder `--faces 10000` hilft. Beim Einpassen in die 8 x 4 x 3 m-Box ist 1 µm etwa 4 mm: Ein Zellkörper ist dann etwa 6 cm groß, die feinsten Fortsätze wenige Millimeter.

Der Shader braucht keine Lichtquelle: Flächen, die zur Kamera zeigen, sind hell, Ränder dunkler. Das ist billig und wirkt plastisch. Aktive Neuronen nehmen die Farbe der Farbtabelle an und leuchten.

## Datenzugang

| Quelle | Inhalt | Zugang |
|---|---|---|
| `storage.googleapis.com/iarpa_microns/minnie/minnie65` | Zellkern-Tabelle, Segmentierung v1300 mit Meshes | offen, ohne Anmeldung |
| DANDI, Datensatz 000402 | Calcium-Messungen (NWB, etwa 1,3 TB, einzelne Dateien ladbar) | offen |
| CAVE (`global.daf-apis.com`, `minnie.microns-daf.com`) | Tabellen, Koregistrierung Calcium zu EM-Zellen, Skelette | persönlicher Token und Zustimmung zu den Nutzungsbedingungen |

Lizenz der MICrONS-Daten: CC-BY 4.0, bei Veröffentlichungen den MICrONS-Datensatz nennen.

## Offen

1. **Echte Calcium-Daten:** Koregistrierung aus CAVE holen (welche EM-Zelle zu welcher Calcium-Unit gehört), einen Scan wählen, Kurven aus den DANDI-Dateien lesen, als `traces.npy` in der Reihenfolge der Neuronen speichern. Am 2026-12-10 war DANDI gestört (503) und `minnie.microns-daf.com` lehnte den Token ab.
2. **Reiz zeigen:** den Film, den die Maus gesehen hat, auf einer Leinwand im Raum synchron abspielen.
3. **Auf der Brille messen:** Bildrate mit 1 Million Dreiecken, ggf. Detailstufen nach Abstand.
4. **Verbindungen:** Synapsen zwischen den gewählten Neuronen als Punkte (`P3p`) oder Linien.
5. **MATLAB:** `N3a` in `udpSend` aufnehmen.
