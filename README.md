# Spatial Insights

*Daten gemeinsam begehen: ein universelles Werkzeug für Co-Located Multiuser VR, für Wissenschaftskommunikation und epistemische Datenexploration.*

<img width="1522" height="1451" alt="Screenshot 2026-11-25 140201" src="https://github.com/user-attachments/assets/29e0da9f-9cbc-4d76-b64f-486ce8b50941" />

## Inhalt

- [Übergabe an einen neuen Rechner oder Chat](docs/HANDOVER.md)
- [Worum es geht](#worum-es-geht)
- [Anwendungsszenarien](#anwendungsszenarien)
- [Systemarchitektur](#systemarchitektur)
- [Ordnerstruktur](#ordnerstruktur)
- [Schnellstart](#schnellstart)
- [Magics in Kürze](#magics-in-kürze)
- [Bedienung in Kürze](#bedienung-in-kürze)
- [Dokumentation](#dokumentation)
- [Stand](#stand)

## Worum es geht

Spatial Insights macht Daten im Raum erlebbar. Bis zu acht Personen mit VR-Brillen (HTC Vive Focus Vision) stehen im selben physischen Raum (co-located), sehen dieselben Daten, bewegen sich darin, zeigen aufeinander und sprechen miteinander.

Es ist ein **universelles Visualisierungswerkzeug**: Woher die Daten kommen, ist egal. Jede Quelle (MATLAB, Python, später weitere) schickt typisierte Frames per UDP an einen Server, der sie an alle Brillen verteilt. Ein vierstelliger **Magic** sagt, was die Daten sind und wie sie aussehen (Feld, Volumen, Partikel, Pfeile, Formen mit Werten, Film). Die Brillen rendern selbst. Für ein neues Anwendungsszenario braucht es also meist nur einen neuen Sender, keine neue App.

- **Wofür:** Forschung, Lehre, Wissenschaftskommunikation. Das Projekt fragt, wie sich Wahrnehmung und Erkenntnis verändern, wenn mehrere Personen gemeinsam in einem geteilten Datenraum arbeiten, im Vergleich zu Einzelnutzer-VR und Bildschirm.
- **Wie:** Eine Quelle sendet typisierte UDP-Frames an einen Server (Godot 4 mit Situs Core). Große, einmalige Daten (Meshes, Filme) holen sich Server und Brillen per HTTP und behalten sie im Cache. Eine gemeinsame Serveruhr hält Zeitreihen und Filme auf allen Brillen synchron.
- **Wer:** Prof. Pablo Dornhege (Projektleitung), Dr.-Ing. Stephan Kusche (Teilprojektleitung), Mariam Rafehi (Projektmitarbeit). HTW Berlin, Immersive Technologies Hub, 01.10.2026 bis 31.03.2027 ([Forschungskatalog](https://www.htw-berlin.de/forschung/online-forschungskatalog/projekte/projekt?eid=3971)).
- **Stand:** funktionsfähiger Prototyp, Messung mit 7 Brillen erfolgt, zwei Anwendungsszenarien. Im Januar 2027 folgt ein Workshop mit Kolleg:innen der TU Berlin.

## Anwendungsszenarien

| | Szenario | Quelle | Magics | Doku |
|---|---|---|---|---|
| 1 | **Simulationen aus MATLAB** (Lehre, Workshop): Strömung (Lattice Boltzmann), Diffusion, Zellularautomaten, Molekulardynamik, Myzelwachstum, Verkehr. Studierende schreiben ihre Simulationsschleife und rufen `udpSend` auf | MATLAB, live | `S`, `V`, `C`, `P` | [MATLAB.md](docs/MATLAB.md) |
| 2 | **Neuronen aus dem MICrONS-Datensatz**: echte Nervenzellen einer Maus mit ihrer gemessenen Aktivität, den Synapsen zwischen ihnen und dem Film, den die Maus dabei sah | Python (`tools/microns`), einmal vorbereitet, dann abgespielt | `N3m`, `N3a`, `N3s`, `N2v` | [NEURONS.md](docs/NEURONS.md) |
| … | weitere folgen, Ideen unten | | | |

<img src="docs/img/neurons_calcium_near.jpg" width="720" alt="Szenario 2: 40 Neuronen mit gemessener Calcium-Aktivität">

*Szenario 2: 40 Neuronen aus MICrONS, die Farbe zeigt ihre gemessene Aktivität.*

**Ideen für weitere Szenarien** (noch nicht umgesetzt; was jeweils schon passt und was fehlt):

| Idee | Daten | Passt schon | Fehlt |
|---|---|---|---|
| Wald- und Flächenbrände auf echtem Gelände (Simulation oder Messdaten, z. B. NRW) | Geländemodell, Brandausbreitung als Raster | Gelände als `N3m` (GLB), Raster als `S2s` | Heatmap auf der Geländefläche ([MAGICS_N.md, Offen](docs/MAGICS_N.md#offen-heatmap-auf-flächen-topographie)) |
| Gebäude und Stadt: Energie, Sensoren, Belegung | CAD/BIM oder Stadtmodell, Zeitreihen je Raum oder Gebäude | Modelle über den [Situs Asset Converter](https://github.com/David-Brenn/situs-asset-converter) (`--no-merge`) und `send_glb.py`, Werte je Objekt als `N3a` | nichts Grundsätzliches |
| Medizinische Bilddaten (CT, MRT, Mikroskopie) | Volumen | `S3v` (Raymarching), `S3s` (Schnitte) | Lader für DICOM/TIFF in Python |
| Moleküle und Proteine | Atompositionen, Bindungen | Atome als `P3p` oder Kugeln (`N3s`), Formen als `N3m` | Bindungen als Röhren, PDB-Lader |
| Klima und Erde | Raster auf der Kugel, Zeitreihen | `S2s2` (Kugel), Zeitreihe wie bei den Neuronen | Zeitreihe für Felder (heute nur live) |
| Netzwerke und Graphen (Verkehr, Strom, Kommunikation) | Knoten, Kanten, Werte | Knoten als `N3s`, Werte als `N3a` | Kanten als Linien oder Röhren |
| Aufgezeichnete MATLAB-Läufe abspielen | jede MATLAB-Simulation | Zeitreihen und Serveruhr sind da | Buffer-File ([plan.md](docs/plan.md#neue-funktionen)) |

## Systemarchitektur

```mermaid
flowchart LR
  subgraph SRC["Quellen (Kabel)"]
    SIM["MATLAB<br/>udpOpen / udpSend"]
    PY["Python<br/>tools/microns, send_glb.py"]
  end
  subgraph SRV["Server-PC (Godot, Situs Core)"]
    RX["udp_receiver.gd<br/>Chunks, Session"] --> RELAY["SimulationRelay<br/>Serveruhr, View-Settings"]
    RELAY --> DC["DataChannel<br/>ENet Kanal 1, Ack, zstd"]
    RELAY --> SV1["scene_view.gd<br/>Serveransicht"]
  end
  subgraph HMD["Brillen und PC-Clients (WLAN)"]
    CL["SimulationRelay<br/>(Client)"] --> SV2["scene_view.gd<br/>+ Module (neuron_view.gd)"]
    SV2 --> GPU["Shader (S, C, N)<br/>MultiMesh (V, P, N3s)"]
  end
  SIM -- "UDP 4242<br/>Frames" --> RX
  PY -- "UDP 4242<br/>Frames, Verweise U" --> RX
  PY -. "HTTP 8765<br/>Meshes, Filme (Cache)" .-> SV1
  PY -. "HTTP 8765" .-> SV2
  DC -- "ENet 7777" --> CL
  SRV -. "Broadcast 7778<br/>Serversuche" .-> HMD
  SIM -. "Direktmodus:<br/>UDP an die Brille" .-> CL
```

| Rolle | Aufgabe |
|---|---|
| **Quelle** (MATLAB, Python) | rechnet oder lädt Daten, quantisiert, zerlegt in Datagramme (bis 65 kB), sendet pro Frame und Magic. Große, einmalige Daten bietet Python per HTTP an und sendet nur einen Verweis |
| **Server** | setzt Frames zusammen, behält pro Magic den neuesten, verteilt per ENet an alle Clients, hält Freeze, Farben, Lage von Raum und Simulation, Abspielzeit (Serveruhr), Skizzen, Late-Join-Cache |
| **Brille / PC-Client** | zeigt Frames als Textur, Instanzen oder Meshes, lädt große Dateien selbst (Cache), spielt Zeitreihen im Takt der Serveruhr, bewegt sich im Raum, sieht die anderen Avatare, zeichnet gemeinsame Skizzen |
| **Direktmodus** | eine Brille ohne Server empfängt die Quelle selbst per UDP |

Begründung und Messwerte: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Ordnerstruktur

```text
Spatial_Insights/
├── README.md                    Überblick und Schnellstart (diese Datei)
├── CHANGELOG.md                 Versionen und Änderungen
├── docs/
│   ├── HANDOVER.md              Übergabe für neuen Rechner oder Chat
│   ├── INSTALL.md               Rechner einrichten, Export, Firewall
│   ├── MATLAB.md                Senden, Magics, Demos, udpDemo
│   ├── VIEWER.md                Godot: Pipeline, Bedienung, Settings
│   ├── NEURONS.md               Neuronen aus MICrONS (Prototyp)
│   ├── MAGICS_N.md              Neue Magics N3m, N3a, N3s, N2v (für MATLAB)
│   ├── ARCHITECTURE.md          Entscheidungen, Bandbreite, Messungen
│   ├── UDP_EMPFANG.md           Vorschlag: UDP-Empfang in eigenem Thread
│   ├── plan.md                  offene Aufgaben
│   ├── plan_phase1.md           Phase 1: Interface, Sketching, Serversuche (Entscheidungen, Stand)
│   ├── plan_pc_versionen.md     PC-Einstiege (Client, Einzelspieler, Server)
│   ├── ARCHIVE.md               Veraltetes, Erledigtes, Verworfenes
│   └── ai-chat-log.md           Arbeitsprotokoll mit KI
├── godot/
│   ├── project.godot, export_presets.cfg
│   ├── simulation_scene.tscn/.gd   Startszene der Simulation (in Situs)
│   ├── simulation_relay.gd         Autoload: Quelle der Frames, Rollen
│   ├── udp_receiver.gd             UDP-Empfang, Chunk-Zusammenbau
│   ├── scene_view.gd               Darstellung je Magic (verteilt auf die Module)
│   ├── neuron_view.gd              Modul Formen, Werte, Kugeln, Film (N3m, N3a, N3s, N2v)
│   ├── neuron.gdshader, synapse.gdshader, neuron_activity.gdshaderinc   Shader dazu
│   ├── asset_loader.gd             große Dateien per HTTP laden, Cache (Magic U)
│   ├── app_shell.gd                Autoload: Version im Titel und in VR, HUD-Schrift
│   ├── room_panel.gd               Menüs Raum (T) und Simulation (G)
│   ├── fonts/                      DejaVu Sans Mono (Controller-HUD)
│   ├── *.gdshader, colormap.gdshaderinc   Feld-Shader und Farbtabelle
│   ├── colormaps.gd, color_panel.gd       Farbvorlagen und Farbmenü
│   ├── box_outline.gd, debug_overlay.gd   Rahmen, Overlay (F3)
│   ├── selftest.gd                 Test ohne Netzwerk
│   ├── main.tscn, xr_rig.gd, orbit_camera.gd   alter Betrachter (Archiv)
│   ├── modul_data_channel/         Datenkanal Server zu Clients
│   └── addons/situs_core/          Situs Core (git subtree, nicht ändern)
└── tools/
    ├── microns/                 Python: Szenario Neuronen (holen, senden, start_neurons.bat), send_glb.py, si_udp.py
    ├── matlab/                  MATLAB: Pakete der Magics N3m, N3a, N3s bauen, Beispiel
    ├── setup_android.ps1        richtet einen Rechner für den APK-Export ein
    └── debug.keystore           gemeinsamer Debug-Schlüssel (alle Rechner signieren gleich)

(nicht im Repo, HTW-Cloud: Spatial Insights / Simulation VR Workshop / matlab-udp/)
├── udp/                         udpOpen, udpSend, udpDemo, PROTOCOL.md, ...
└── gol, lbm3d, md3d, mycel3d, ...   16 Simulationen, je ein Ordner mit demo.m
```

## Schnellstart

**1. Server (PC).** Godot 4.7.2 installieren, `godot/project.godot` importieren, F5, *Als Server starten*. Das Overlay (`F3`) zeigt "lauscht" auf Port 4242. Neuer Rechner, Firewall, APK: [docs/INSTALL.md](docs/INSTALL.md).

**2. MATLAB.** Den Ordner `udp/` aus der MATLAB-Sammlung zum Pfad hinzufügen und senden:

```matlab
u = udpOpen(magic="S3v0", address="127.0.0.1", port=4242, vspan=[0 1]);
for t = 1:1000
    field = ...;              % [ny nx nz], Werte im Bereich vspan
    udpSend(u, field, t);     % t = aufsteigende Frame-ID
    pause(1/20);
end
```

Alle Demos nacheinander mit Steuerfenster: `udpDemo` ([docs/MATLAB.md](docs/MATLAB.md#udpdemo-steuerfenster)). Zwei Rechner: `address` auf die IPv4 des Server-PCs setzen und UDP 4242 freigeben.

**3. Brillen.** APK mit Preset `Vive_LBE` exportieren und per `adb` installieren. Die Brillen finden den Server im LAN selbst (Broadcast), eine feste IP unter *Project Settings → Situs Core → Network → Server Ip* ist der Rückfall. Findet eine Brille keinen Server, startet der Trigger den Direktmodus.

**Szenario Neuronen statt MATLAB.** Godot wie in Schritt 1 starten, dann `tools/microns/start_neurons.bat` (holt beim ersten Mal die Daten, danach sendet es sofort). Details: [docs/NEURONS.md](docs/NEURONS.md).

**4. PC-Client oder Einzelspieler.** Windows-Export `PC` mit Startmenü oder zweite Godot-Instanz mit *Als Spieler starten*. Details: [docs/plan_pc_versionen.md](docs/plan_pc_versionen.md).

## Magics in Kürze

Ein vierstelliger Magic wählt Datenformat und Darstellung: Datentyp (`S` Skalar, `V` Vektor, `C` Automat, `P` Partikel, `N` Objekte mit Werten), Dimension (`2`, `3`), Darstellung (`s` Fläche/Schnitte, `v` Volumen, `p` Punkte, `q` Pfeile, bei `N`: `m` Formen, `a` Werte, `s` Kugeln, `v` Film), Zusatzziffer. `U...` ist ein Verweis auf eine große Datei, die per HTTP geladen wird.

| `magic` | Darstellung | MATLAB-Eingabe |
|---|---|---|
| `S2s<m>`, `C2s<m>` | Ebene, Höhe, Kugel, Torus (`m`=0..3) | `[ny nx]` |
| `S3s<n>`, `C3s<n>` | `n` Schnitte | `[ny nx nz]` |
| `S3v<a>`, `C3v<a>` | Volumen mit Deckkraft `a` | `[ny nx nz]` |
| `V2p/V3p`, `V2q/V3q` | Gitterpunkte bzw. Pfeile | `[ny nx nz 2/3]` |
| `P2p/P3p`, `P2q/P3q` | Partikel bzw. Partikelvektoren | `[N nd]` oder `[N 2*nd]` |
| `N3m<k>`, `N3a<k>`, `N3s<k>`, `N2v<k>` | Formen vieler Objekte, ein Wert je Objekt (live oder Zeitreihe), leuchtende Punkte, Film. Prototyp | `tools/matlab/siN3*.m`, [docs/MAGICS_N.md](docs/MAGICS_N.md), Neuronen: [docs/NEURONS.md](docs/NEURONS.md) |

Felder (S, C) laufen über Shader auf der GPU, Punkte, Partikel und Pfeile (V, P) über `MultiMesh`-Instanzen. Alle Details, Achsen, Wertebereich, Spatial Box: [docs/MATLAB.md](docs/MATLAB.md). Pipeline je Magic: [docs/VIEWER.md](docs/VIEWER.md#visualisierungspipeline-je-magic).

## Bedienung in Kürze

| Eingabe | Wirkung |
|---|---|
| Maus (Server): links ziehen / rechts ziehen / Rad | drehen / verschieben / zoomen |
| `F` | Freeze für alle |
| `B` | Rahmen der Spatial Boxes für alle ein oder aus |
| `C` | Clear: den aktuellen letzten Frame bei allen löschen |
| `R` | nächste Farbvorlage (Rainbow, Hot, ...) für alle |
| `M` | Farbmenü |
| `T` | Raum verschieben und drehen (Menü am Server) |
| `G` | Simulation im Raum verschieben, drehen und skalieren (Menü am Server) |
| `P`, `[`, `]` | Zeitreihen und Film für alle abspielen/anhalten, 10 s zurück/vor |
| `F3` | Overlay (Pakete/s, Frames/s, Verworfen, Magic, Ebenen, Rolle) |
| Brille: X/A lange halten | Super Jump freischalten oder ausschalten |
| Brille: Hinknien, schnell aufstehen | Boost-Sprung (nach Freischalten) |
| Brille: Y/B antippen | neue Spielerfarbe |
| Brille: Y/B lange halten | nächster Server der Liste (verbindet neu, wird gemerkt) |
| Brille: Grip lange halten | Passthrough an/aus (Hintergrund durchsichtig, nur pro Brille) |
| Brille: Trigger halten | im Raum zeichnen (Spielerfarbe, alle sehen es) |
| Brille: Stick links/rechts, Grip | Strichstärke, berührten Strich löschen |

Vollständig, mit Settings und Raumrotation: [docs/VIEWER.md](docs/VIEWER.md#bedienung).

## Dokumentation

| Dokument | Inhalt |
|---|---|
| [docs/HANDOVER.md](docs/HANDOVER.md) | **Übergabe:** Stand, Arbeitsweise, neuer Rechner, Signierschlüssel, Stolperstellen |
| [docs/INSTALL.md](docs/INSTALL.md) | Rechner einrichten, Firewall, APK-Export, PC-Start |
| [docs/MATLAB.md](docs/MATLAB.md) | Senden, Magics, Paketformat, 16 Demos, `udpDemo`, `mycel3d` |
| [docs/VIEWER.md](docs/VIEWER.md) | Godot-Pipeline, Rollen, Bedienung, Settings, Tests |
| [docs/NEURONS.md](docs/NEURONS.md) | Neuronen aus MICrONS, Calcium-Aktivität abspielen (Prototyp) |
| [docs/MAGICS_N.md](docs/MAGICS_N.md) | Neue Magics N3m, N3a, N3s, N2v: Formate, MATLAB-Funktionen, Beispiele |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Warum so gebaut, Bandbreite, Messungen |
| [docs/UDP_EMPFANG.md](docs/UDP_EMPFANG.md) | Vorschlag: UDP-Empfang in eigenem Thread (Problem, Lösung, Risiken) |
| [docs/plan.md](docs/plan.md) | offene Aufgaben |
| [docs/plan_phase1.md](docs/plan_phase1.md) | Phase 1: Interface, Sketching, Serversuche |
| [docs/plan_pc_versionen.md](docs/plan_pc_versionen.md) | PC-Versionen |
| [docs/ARCHIVE.md](docs/ARCHIVE.md) | Veraltetes (SteamVR-Betrachter, alte Tests) |
| [godot/modul_data_channel/README.md](godot/modul_data_channel/README.md) | Datenkanal |
| [CHANGELOG.md](CHANGELOG.md) | Versionen |

## Stand

Godot 4.7, GL-Compatibility-Renderer (PC und Brille), Situs Core als Host, letzte APK `1.261216.2` (Version im Titel des Startbildschirms und kurz in VR). Drei bis sieben Brillen getestet, Messung mit 7 Brillen am Kabel: 15,8 von 16,9 Frames/s je Brille bei 3,4 MB/s. Phase 1 (Interface am Controller, Super Jump nur nach Freischalten, kollaboratives Sketching, Serversuche ohne feste IP, Clear am Server) ist umgesetzt. Seit 2026-12-16: Szenario Neuronen (erster Brillentest, danach ausgedünnt), Simulations-Menü (`G`), gemeinsame Serveruhr, große Dateien per HTTP. Offen: Nachtest Neuronen auf der Brille, Test mit mehreren Brillen, Messungen mit 8 Brillen, Buffer-File (Offline-Wiedergabe), Greifen der Simulationskörper, Heatmap auf Flächen. Siehe [docs/plan.md](docs/plan.md).
