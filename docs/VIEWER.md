# Godot-Seite: Viewer, Visualisierungspipeline und Betrieb

Vertiefung zur [README](../README.md). Hier steht, wie Godot die Frames empfängt, verteilt und je Magic darstellt, außerdem Bedienung, Rollen und Einstellungen. Das MATLAB-Protokoll steht in [MATLAB.md](MATLAB.md).

## Inhalt

- [Datenweg im Überblick](#datenweg-im-überblick)
- [Visualisierungspipeline je Magic](#visualisierungspipeline-je-magic)
- [Läuft alles über Shader?](#läuft-alles-über-shader)
- [Farben](#farben)
- [Rollen und Netzwerk](#rollen-und-netzwerk)
- [Bedienung](#bedienung)
- [Einstellungen](#einstellungen)
- [Raum und Ausrichtung](#raum-und-ausrichtung)
- [PC-Version](#pc-version)
- [Tests](#tests)
- [Dateien](#dateien)

## Datenweg im Überblick

```mermaid
flowchart LR
  UDP["UDP 4242<br/>typisierte Frames"] --> RX["udp_receiver.gd"]
  RX -->|"frame_received"| RELAY["SimulationRelay<br/>(Autoload)"]
  RELAY -->|"Server"| DC["DataChannel<br/>ENet Kanal 1"]
  DC -->|"Brillen, PC-Clients"| RELAY2["SimulationRelay<br/>auf dem Client"]
  RELAY -->|"frame_received"| SV["scene_view.gd"]
  RELAY2 -->|"frame_received"| SV
  SV --> L1["Ebene je Magic"]
```

Stichpunkte:

- **Empfang** (`udp_receiver.gd`): Datagramme bis 65 kB, 44-Byte-Basisheader plus Typ-Header. Chunks werden je Magic zusammengesetzt. Eine neue Session-ID verwirft den alten Zustand, späte Pakete alter Sessions werden ignoriert. Unvollständige Frames fallen weg, sobald ein neuerer Frame desselben Magics kommt.
- **Warteschlange:** pro Magic bleibt nur der neueste fertige Frame. Pro Godot-Frame wird ein Frame ausgeliefert.
- **Relay** (`simulation_relay.gd`, Autoload): Server veröffentlicht jeden Frame über den `DataChannel` an alle Clients und zeigt ihn selbst an. Clients bekommen dieselben Frames vom Datenkanal. Im Direktmodus empfängt die Instanz selbst per UDP.
- **Datenkanal** (`modul_data_channel/`): eigener ENet-Kanal 1, höchstens `sim/frames_in_flight` (Standard 2) Frames ohne Ack je Client, neuester Frame gewinnt, Frames ab 4 KB mit zstd, Late Join bekommt den letzten Frame je Magic. Details: [README des Moduls](../godot/modul_data_channel/README.md).
- **Darstellung** (`scene_view.gd`): `show_frame(magic, info, payload)` legt je vollständigem Magic eine Ebene an (`layers`).

## Visualisierungspipeline je Magic

Gemeinsamer Ablauf in `scene_view.show_frame`:

1. Neue Session-ID: alle Ebenen werden verworfen.
2. Die Spatial Box des Frames (`info.box`) legt Ursprung und Ausdehnung der Ebene fest. Die erste Box eines Magics gilt für die ganze Session.
3. Eine Ebene wird nur **neu gebaut**, wenn sich ihre Signatur ändert (Dimensionen, bei C auch die Zahl der Zustände). Sonst werden nur Texturinhalt oder Instanzdaten aktualisiert.
4. Dann verzweigt der Code nach `magic[0]` (Datentyp) und `magic[2]` (Darstellung).

| Magic | Daten auf der GPU | Darstellung | Schritte auf der CPU |
|---|---|---|---|
| `S2s0`, `C2s0` (Ebene) | R8-Textur `ny` x `nx` | Fläche mit `field_image.gdshader` | keine, bei C wird bitgepackt hochgeladen |
| `S2s1`, `C2s1` (Höhe) | R8-Textur | Gitter mit `field_height.gdshader`, Höhe im Vertex-Shader | bei C werden die Zustände entpackt |
| `S2s2`, `C2s2` (Kugel), `S2s3`, `C2s3` (Torus) | R8-Textur | Kugel- bzw. Torusnetz mit `field_image.gdshader` | wie Ebene |
| `S3s<n>`, `C3s<n>` (Schnitte) | `ImageTexture3D` R8, eine Image je z-Schicht | Quads mit `field_slice.gdshader`, `n` Schichten oder drei Mittelschnitte | bei C Zustände entpacken und auf 0..255 skalieren, harte Zellen |
| `S3v<a>`, `C3v<a>` (Volumen) | `ImageTexture3D` R8 | Raymarching in `volume_raymarch.gdshader` auf einem `BoxMesh` | wie Schnitte, Deckkraft aus der Ziffer `a` |
| `V2p`/`V3p<k>` (Punkte) | keine Textur | Kugeln per `MultiMesh`, um den Vektor verschoben | Raster ausdünnen, dequantisieren, Instanzen setzen |
| `V2q`/`V3q<c>` (Pfeile) | keine Textur | Pfeil-`MultiMesh` (Schaft und Kegel) | wie oben, Länge = Betrag |
| `P2p`/`P3p<c>` (Partikel) | keine Textur | Kugel-`MultiMesh`, Farbe je Instanz | `float32`-Positionen lesen, Instanz-Transform und Farbe setzen |
| `P2q`/`P3q<c>` (Partikelvektoren) | keine Textur | Pfeil-`MultiMesh` | Position plus Verschiebung |
| `N3m<k>` (Neuronen) | Mesh mit Normalen, Neuronen-Index als `CUSTOM0` | `neuron.gdshader`, Licht aus Blickrichtung | Punkte und Normalen einmal in Arrays umsetzen (`neuron_view.gd`) |
| `N3a<k>` (Aktivität) | R8-Textur Neuronen x Zeitschritte | färbt `N3m<k>`, Zeit aus `view_settings.playback` | keine, Payload geht direkt in die Textur |
| `N2v<k>` (Film) | Videotextur eines unsichtbaren `VideoStreamPlayer` | Leinwand in der Spatial Box, synchron zu `N3a<k>` | Theora-Datei nach `user://` schreiben, bei Abweichung springen |

Weitere Punkte:

- **Texturachsen:** Die Textur hat die Breite `ny` und die Höhe `nx` (MATLAB-Spaltenreihenfolge), die Shader vertauschen x und y beim Abtasten.
- **Bitgepackte Zellularautomaten (2D):** Die Payload-Bytes gehen unverändert in eine Textur der Breite 2048, der Shader holt Byte und Bit der Zelle selbst (`packed_states`). Das spart CPU-Zeit bei großen Gittern.
- **Volumen:** Rückseiten werden gezeichnet, damit es auch mit der Kamera im Volumen funktioniert. Schrittzahl höchstens 128, bei Automaten 64 bis 128. Absorption pro Schritt, Pixel-Jitter gegen Banding, frühes Abbrechen bei hoher Deckkraft.
- **Ausdünnen:** Vektorfelder werden auf etwa 25 Pfeile je Achse (2D) bzw. 12 x 12 x 8 (3D) reduziert.
- **Kugelqualität:** Die Kugeln werden gröber, je mehr Partikel es insgesamt gibt (Stufen bei 500, 2000 und 8000), damit die Brille mithält.
- **Parent-Node `Plot`:** dreht MATLAB (z oben) auf Godot (y oben) und wendet die Raumrotation an.

```mermaid
flowchart TD
  F["show_frame(magic, info, payload)"] --> T{"magic[0]"}
  T -->|"S"| S{"magic[1..2]"}
  T -->|"C"| C["entpacken oder bitgepackt hochladen"]
  C --> S
  T -->|"V"| V["ausduennen und dequantisieren"]
  T -->|"P"| P["float32 lesen"]
  S -->|"2s"| F2["R8-Textur + field_image / field_height"]
  S -->|"3s"| F3["Texture3D + field_slice"]
  S -->|"3v"| F4["Texture3D + volume_raymarch"]
  V --> M["MultiMesh Kugeln oder Pfeile"]
  P --> M
```

## Läuft alles über Shader?

**Nein.** Es sind zwei Wege:

- **Felder (S und C):** ja. Die Daten liegen als R8-Textur (2D oder 3D) auf der GPU, Farbe, Interpolation und bei 2D auch das Entpacken der Zellzustände passieren im Shader. Die CPU lädt nur die Bytes hoch.
- **Punkte, Partikel und Pfeile (V und P):** nein. Sie laufen über `MultiMesh`-Instanzen mit Standardmaterial. Position und Farbe jeder Instanz setzt GDScript auf der CPU (`set_instance_transform`, `set_instance_color`), auch das Ausdünnen und Entquantisieren geschieht dort. Das kostet bei vielen Partikeln Zeit. Gegenmaßnahmen: Farben werden nur bei Änderung übergeben, die Kugeldetailstufe sinkt mit der Anzahl.
- Alle Materialien laufen im Renderer **GL Compatibility** (PC und Brille), Float-Texturen sind dort nicht garantiert, deshalb **R8**.

## Farben

- **Felder:** Der Verlauf liegt als 256 x 1 RGBA-Textur (`lut`), der Shader bildet den Wert über `value_range` darauf ab. Die Deckkraft im Verlauf ist nicht mehr einstellbar (siehe [Alpha-Problematik](ARCHITECTURE.md#alpha-und-transparenz)): Verläufe sind immer deckend.
- **Partikel, Pfeile, Gitterpunkte:** Das vierte Magic-Zeichen wählt die Farbe. `0` färbt nach Betrag aus dem Verlauf (bei Partikeln nach der Länge der Geschwindigkeit, Skala bis `max(1, größter Betrag)`). `1` bis `9` sind feste Farben aus der Palette, im Farbmenü änderbar.
- **Farbmenü am Server (Taste `M`):** Verlauf mit 2 bis 5 Punkten (Farbe, Position), Vorlagen (`rainbow`, `hot`, `gray`, `viridis`, `turbo`), Wertebereich, feste Farben. Alles geht über `SimulationRelay.view_settings` an alle Clients, auch beim Late Join.

## Rollen und Netzwerk

| Rolle | Wann | Datenquelle |
|---|---|---|
| **Server** | PC, Menü *Als Server starten* | MATLAB per UDP 4242, verteilt über `DataChannel` |
| **Client** | Brille (automatisch bei OpenXR) oder PC-Spieler | `DataChannel` |
| **Direkt** | Brille findet keinen Server (Trigger), `sim/udp_on_clients=true` oder F6 auf der Szene | selbst per UDP, ohne Weitergabe |

- Brillen und PC-Clients **suchen den Server im LAN selbst** (UDP-Broadcast, Port 7778). Eine feste IP (`situs_core/network/server_ip`) wird bevorzugt, wenn sie antwortet, und ist der Rückfall.
- **Firewall am Server-PC:** UDP 7777 (ENet) und 7778 (Suche), dazu 4242, wenn MATLAB auf einem anderen Rechner läuft. Befehle: [INSTALL.md](INSTALL.md).
- **Freeze** (`F`) hält die Simulation für alle an. Der Server verteilt keine neuen Frames, alle Brillen behalten das letzte Bild, Neuankömmlinge bekommen Zustand und letzten Frame. **Clear** (`C`) löscht das aktuelle Bild bei allen.
- **Skizzen** (Modul `modul_sketch` in Situs Core): Striche laufen über ENet-Kanal 2, der Server hält sie und liefert sie beim Beitritt nach. Details: Situs-Core, `modules/modul_sketch/README.md`.
- Mehrere Absender auf demselben UDP-Port sind nicht vorgesehen, `udpListen` (MATLAB) und der Godot-Empfänger können nicht gleichzeitig auf 4242 hören.

## Bedienung

| Eingabe | Wirkung |
|---|---|
| Maus links ziehen / rechts ziehen / Rad (Serveransicht) | drehen / verschieben / zoomen |
| `F` | Freeze für alle (Server und Direkt-Instanz) |
| `B` | Rahmen der Spatial Boxes für alle ein oder aus |
| `C` | Clear: den aktuellen letzten Frame bei allen löschen (Server und Direkt-Instanz) |
| `R` | nächste Farbvorlage für alle |
| `M` | Farbmenü (Server) |
| `P`, `[`, `]` | Zeitreihen (`N3a`) für alle abspielen/anhalten, 10 s zurück/vor ([NEURONS.md](NEURONS.md#abspielen)) |
| `T` | Raum-Menü (Server): Boden, Rahmen und Daten verschieben (X, Y, Z in m) und um Y drehen, je mit - / + und Zahlenfeld, Reset. Gilt für alle Brillen |
| `G` | Simulations-Menü (Server): nur die Daten (alle Ebenen mit ihren Rahmen) innerhalb des Raums verschieben (X, Y, Z in m, Y oben), um Y drehen und skalieren (Faktor), Drehung und Skalierung um die Mitte des Raumvolumens. Boden und Raumrahmen bleiben. Häkchen *Frame* blendet die Rahmen der Spatial Boxes ein oder aus (wie `B`). Reset, gilt für alle Brillen (`view_settings`: `sim_offset`, `sim_yaw`, `sim_scale`, `show_boxes`) |
| `F3` | Overlay mit Pakete/s, Frames/s, Frame-Größe, Verworfen, Session, Magic, Ebenen, Rolle, Relay |
| `Tab` | Netzwerk-Diagnose (Situs Core) |
| Y/B antippen (Brille) | neue zufällige Spielerfarbe |
| Y/B lange halten (Brille) | nächster Server der Liste, mehrfach für weitere; die Brille merkt sich die Wahl |
| Grip lange halten (Brille) | Passthrough an/aus, nur diese Brille (Test, Grip löscht sonst Skizzen beim Berühren) |
| X/A lange halten (Brille) | Super Jump freischalten oder ausschalten (Balken im HUD, rote Warnung solange er an ist) |
| Leertaste (PC-Spieler) | Boost-Sprung |
| Hinknien und schnell aufstehen (Brille) | Boost-Sprung, nach Freischalten (die Taste springt nicht) |
| Trigger halten (Brille, beide Hände) | zeichnen in der Spielerfarbe |
| Stick links/rechts, Grip (Brille) | Strichstärke (Kugel an der Stabspitze), berührten Strich für alle löschen |

Der Server hat außerdem Buttons für Freeze, Boxen, Clear, Farbvorlage, Farbmenü, Raum und Simulation sowie *Delete all sketches* (HUD). Die HUD-Zeilen an den Controllern (Super Jump, FPS, Farbe, Strichstärke, Warnung) sind Nodes in `xr_player.tscn` von Situs Core.
- **Clear** (`C`) löscht den Stand aller Ebenen bei Server und allen Clients und im Late-Join-Cache. Der nächste Frame von MATLAB baut die Ebenen neu auf. Es ist kein Freeze: läuft der Strom weiter, ist das Bild gleich wieder da. Für ein leeres Bild vorher Freeze einschalten.

## Einstellungen

Project Settings, Abschnitt **Situs Core** (liegen in `project.godot` und damit in der APK, nach Änderung neu exportieren):

| Setting | Bedeutung |
|---|---|
| `network/server_ip` | feste Server-IP, Rückfall der Serversuche |
| `network/discovery` | Serversuche im LAN an oder aus |
| `room/width_m`, `room/length_m` | Raum, Standard 4 x 8 m |
| `room/rotation_deg` | Drehung des Tracking-Raums der Brillen (hier `-90`) |
| `jump/*` | Boost-Sprung: Höhe, Anstieg, Gleitzeit, Taste, Freischalten per Long-Press |

Eigene Settings dieses Projekts (Abschnitt `[sim]` in `godot/project.godot`, nicht im Editor-Dialog; fehlen sie, gelten die Standardwerte):

| Setting | Standard | Bedeutung |
|---|---|---|
| `sim/udp_port` | `4242` | UDP-Port für MATLAB, muss zu `udpOpen(port=...)` passen |
| `sim/udp_on_clients` | `false` | `true`: jede Instanz empfängt selbst per UDP (eine einzelne Brille ohne Server) |
| `sim/frames_in_flight` | `2` | Frames ohne Ack je Client |

```ini
[sim]
udp_port=4242
udp_on_clients=false
```

Alle Situs-Einstellungen im Detail: Situs-Core-README.

## Raum und Ausrichtung

- Betrachtervolumen 8 m (MATLAB-x) x 4 m (MATLAB-y) x 3 m (MATLAB-z), z zeigt nach oben. Die lange Seite liegt entlang der Godot-z-Achse.
- Die Rotation wirkt auf den XR-Ursprung der Brillen, nicht auf den Inhalt. `-90` entspricht der alten Inhaltsdrehung `90`. Ein Wert gilt für alle Brillen.
- Auf 3 Brillen im Test bestätigt: Raumrotation korrekt.
- Der **Absender platziert** die Ebenen im Raum (Spatial Box), Godot skaliert nicht und verzerrt nicht.

## PC-Version

Windows-Export (Preset `PC`) mit Startmenü, OpenXR per Feature-Override aus. Drei Einstiege: PC-Client (FPS), Einzelspieler (Server und Spieler als zwei Instanzen auf localhost), Server only. Startparameter: `--server`, `--client=<IP>`, `--solo`. Plan und Entscheidungen: [plan_pc_versionen.md](plan_pc_versionen.md), Exportbefehl: [INSTALL.md](INSTALL.md).

## Tests

- **Ohne Netzwerk:** prüft Empfänger (Chunks, Warteschlange, Session, ungültige Header, Bit-Packen) und zeichnet jedes Magic zweimal (Neuaufbau und Update):
  ```powershell
  Godot --headless --path godot --script res://selftest.gd
  ```
- **Zusammenspiel:** Godot starten, in MATLAB `udpDemo` oder `udpTest` ausführen und im Overlay (`F3`) Magic und Ebenen beobachten.

## Dateien

| Datei | Aufgabe |
|---|---|
| `godot/simulation_scene.tscn/.gd` | Startszene der Simulation (läuft in Situs), HUD-Buttons, Tasten |
| `godot/simulation_relay.gd` | Autoload: Quelle der Frames, Rollen, Freeze, View-Settings |
| `godot/udp_receiver.gd` | UDP-Empfang, Session, Chunk-Zusammenbau, Warteschlange |
| `godot/scene_view.gd` | Darstellung je Magic (Ebenen), Farben |
| `godot/neuron_view.gd`, `godot/neuron.gdshader` | Modul Neuronen: Mesh, Aktivitätstextur, Abspielzeit ([NEURONS.md](NEURONS.md)) |
| `godot/field_image.gdshader`, `field_height.gdshader`, `field_slice.gdshader`, `volume_raymarch.gdshader` | Feld-Shader |
| `godot/colormap.gdshaderinc`, `colormaps.gd`, `color_panel.gd` | Farbtabelle, Vorlagen, Farbmenü |
| `godot/room_panel.gd` | Raum-Menü (`T`) und Simulations-Menü (`G`, mit Skalierung) |
| `godot/box_outline.gd`, `debug_overlay.gd` | Rahmen, Overlay |
| `godot/modul_data_channel/` | Datenkanal Server zu Clients |
| `godot/selftest.gd` | Test ohne Netzwerk |
| `godot/addons/situs_core/` | Situs Core (git subtree, nicht hier ändern) |

Der alte eigenständige Betrachter ohne Situs (`main.tscn`, `orbit_camera.gd`, `xr_rig.gd`) ist in [ARCHIVE.md](ARCHIVE.md) beschrieben.
