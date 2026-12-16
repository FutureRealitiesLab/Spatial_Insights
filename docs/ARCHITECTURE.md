# Architektur: Entscheidungen und Messungen

Vertiefung zur [README](../README.md) (dort stehen das Systemdiagramm und die Anwendungsszenarien). Hier steht, **warum** der Datenweg so gebaut ist, wie ein neues Szenario angebunden wird und was gemessen wurde. Offene Arbeit steht in [plan.md](plan.md).

## Inhalt

- [Universell: Quellen, Magics, Module](#universell-quellen-magics-module)
- [Grundentscheidung](#grundentscheidung)
- [Warum der Server als Relay](#warum-der-server-als-relay)
- [Bandbreite](#bandbreite)
- [Designpunkte](#designpunkte)
- [Messungen](#messungen)
- [Strom und einmalige Daten](#strom-und-einmalige-daten)
- [Gemeinsame Zeit](#gemeinsame-zeit)
- [Godot-Seite: Autoloads, Kanäle, Zustand](#godot-seite-autoloads-kanäle-zustand)
- [Ein neues Szenario anbinden](#ein-neues-szenario-anbinden)
- [Situs Core und dieses Projekt](#situs-core-und-dieses-projekt)
- [Alpha und Transparenz](#alpha-und-transparenz)

## Universell: Quellen, Magics, Module

Spatial Insights ist nicht an MATLAB gebunden. Die Anwendung kennt nur **typisierte Frames**: Ein vierstelliger Magic sagt, welches Datenformat ankommt und wie es aussieht. Wer diese Frames erzeugt, ist egal.

```text
Quelle (MATLAB, Python, ...)  --Magic + Spatial Box + Daten-->  Server  -->  Brillen
                                                                        scene_view.gd verteilt nach magic[0]
                                                                        auf ein Darstellungsmodul
```

| Schicht | Aufgabe | Beispiele |
|---|---|---|
| Quelle | Daten erzeugen oder laden, auf das Format eines Magics bringen, senden | MATLAB (`udpSend`, `tools/matlab/siN3*.m`), Python (`tools/microns/si_udp.py`) |
| Protokoll | 44-Byte-Kopf (Magic, Session, Frame, Paket, Box), Typ-Header, Nutzdaten | [MATLAB.md](MATLAB.md#paketformat), [MAGICS_N.md](MAGICS_N.md#paketformat) |
| Verteilung | Server setzt zusammen, verteilt per ENet, Late Join, Freeze, View-Settings, Serveruhr | `udp_receiver.gd`, `SimulationRelay`, `DataChannel` |
| Darstellung | ein Modul je Datentyp, Rendering auf der Brille | `scene_view.gd` (S, V, C, P), `neuron_view.gd` (N), `asset_loader.gd` (U) |

Die Anwendungsszenarien (MATLAB-Simulationen, Neuronen, weitere) unterscheiden sich vor allem in der Quelle. Ein neuer Magic oder ein neues Modul ist nur nötig, wenn eine Darstellung fehlt (siehe [Ein neues Szenario anbinden](#ein-neues-szenario-anbinden)).

## Grundentscheidung

**Kabel-Hop reich, WLAN-Hop budgetiert. Der Server ist die einzige Datenquelle, die Brillen rendern selbst.**

```text
MATLAB (Kabel) --UDP, typisiertes Protokoll--> Server-PC (Kabel)
   Server: Empfang, Frame-Zusammenbau, optional zstd
   Server --ENet Kanal 1, Ack-Flusskontrolle--> Brillen (WLAN)
   Brille: Textur oder Instanzen + Shader lokal
```

- Gesendet werden **Rohdaten** (Skalarfeld mit 1 Byte pro Voxel, Partikel als `float32`, Automaten bitgepackt). Farbe, Transferfunktion und Raymarching laufen auf der Brille.
- Nicht gesendet werden vorgefärbte RGBA-Texturen (4x größer, Farbskala nicht mehr interaktiv) und keine Videostreams (blickpunktabhängig pro Auge, Latenz).
- Das Volumen muss ohnehin pro Auge auf der Brille gerendert werden. Der Server kann das nicht vorab erledigen.

## Warum der Server als Relay

- Ein MATLAB-`write` kostet etwa 10 ms je Datagramm, acht Empfänger wären achtmal teurer. MATLAB kennt keine Client-IPs, Reconnects oder späte Beitritte.
- Broadcast und Multicast im WLAN laufen meist mit niedrigster Rate, ohne Ack, und werden oft geblockt.
- Der Server ist durch Situs Core schon zentral (Peer-IDs, Reconnect, Szenensignal) und hält Zustand wie Freeze und Farbeinstellungen für alle.

## Bandbreite

WLAN ist ein geteiltes Medium, der Server sendet an jede Brille einzeln.

| Feld (uint8) | KB/Frame | Hz | je Brille | 8 Brillen gesamt |
|---|---:|---:|---:|---|
| 32³ | 32 | 20 | 0,6 MB/s | 5 MB/s (~41 Mbit/s) |
| 64³ | 256 | 10 | 2,6 MB/s | 21 MB/s (~168 Mbit/s), grenzwertig |
| 64³ | 256 | 20 | 5,1 MB/s | 41 MB/s (~330 Mbit/s), unrealistisch |

Hebel: Auflösung senken, Sende-Hz senken, zstd (Felder komprimieren oft 2 bis 5x), später Delta oder ROI. Wichtig ist **Geschwindigkeit, nicht Vollständigkeit**: Verlorene Frames sind egal, ein Rückstau ist das Problem. Bewusst keine Optionen: nur Änderungen senden und dieselben Daten einmal senden und zweimal darstellen. Die Datenmenge pro Frame bleibt, wie MATLAB sie liefert.

## Designpunkte

1. **Eigener ENet-Kanal** (1) für Simulationsdaten, damit Kopf- und Avatarposen (Kanal 0) nicht hinter großen Frames hängen.
2. **Ack-Flusskontrolle je Client**, "neuester Frame gewinnt". Seit 2026-11-25 sind zwei Frames gleichzeitig unterwegs (`sim/frames_in_flight`).
3. **Late Join:** Bei `peer_connected` gehen Session-ID, letzter Frame je Magic und der View-Zustand an den Neuen.
4. **Renderer GL Compatibility** (Brille und PC). Float-Texturen mit linearem Filter sind auf Mobile nicht garantiert, daher R8. Raymarching mit höchstens 128 Schritten, frühem Abbruch und Pixel-Jitter.
5. **Platzierung** im Raum macht der Absender per Spatial Box, nicht Godot.
6. **WLAN:** eigenes 5/6-GHz-Netz, WiFi-6-AP, Energiesparmodus der Brillen aus, Client-Isolation aus, Server und MATLAB-PC per Kabel.
7. **Serversuche:** UDP-Broadcast (Port 7778), feste IP als Rückfall.

## Messungen

**2026-11-11, 3 Brillen** (APK 1.261111.01, Game-of-Life-Demos): Late Join, Raumrotation und Protokoll v2 in Ordnung, zwei Magics gleichzeitig. Mit 7 Brillen über WLAN am Router teils über 12 % Paketverlust, Simulation ruckelt, Bewegung flüssig.

**2026-11-25, 7 Brillen, Kabel am Server:** deutlich besser.

| Größe | Wert |
|---|---|
| MATLAB-Quelle | 16,9 Frames/s (2 Magics, 117 KB) |
| Ankunft je Brille | 15,8 Frames/s (etwa 93 %) |
| Datenrate | 3,4 MB/s komprimiert |
| Ack-Zeit | 16 bis 66 ms, ein Ausreißer mit 237 ms |

Danach eingebaut: zwei Frames in Flight je Client. Neu messen steht in [plan.md](plan.md).

**Kugeln (20 000 Partikel, PC):** Scheinkugeln brachten dieselben FPS wie Netzkugeln und führten zu Darstellungsfehlern, wurden entfernt. Gebündeltes Übergeben der Positionen brachte nichts (1,2 ms gegen 0,9 ms). Farben werden nur bei Änderung übergeben (1,6 auf 0,9 ms).

## Strom und einmalige Daten

Es gibt zwei Arten von Daten, und sie gehen verschiedene Wege:

| | Strom | Einmalige Daten |
|---|---|---|
| Beispiele | Felder und Partikel aus MATLAB, Werte je Objekt live (`N3a` mit einem Schritt) | Formen (`N3m`, 10 bis 25 MB), Filme (`N2v`, 16 MB), ganze Zeitreihen (`N3a` mit T Schritten) |
| Weg | UDP an den Server, ENet an die Brillen, "neuester Frame gewinnt" | Python bietet die Datei per HTTP an (Port 8765) und sendet über UDP nur einen Verweis `U...` mit Adresse und sha256. Server und Brillen laden selbst (`asset_loader.gd`) und legen die Datei im Cache ab (`user://asset_cache`) |
| Verlust | egal, der nächste Frame kommt | darf nicht passieren: HTTP ist zuverlässig, Prüfsumme, neuer Versuch alle 5 s |
| Wiederholung | nicht nötig | aus dem Cache, ohne Download (Neustart, Late Join, zweiter Start) |

Warum nicht alles über UDP: Godot liest den Socket einmal pro Bild, der Empfangspuffer des Betriebssystems fasst nur wenige große Pakete. Große Frames verlieren deshalb Pakete, sobald die Bildrate sinkt ([UDP_EMPFANG.md](UDP_EMPFANG.md)). ENet hat außerdem eine Grenze von 32 MB je Paket. Kleinere Zeitreihen (einige hundert KB) gehen weiter über UDP.

## Gemeinsame Zeit

Zeitreihen und Filme laufen auf jeder Brille selbst ab, im Takt einer **gemeinsamen Serveruhr** (`SimulationRelay.server_time_ms()`). Die Uhren der Brillen gehen nicht zuverlässig gleich, deshalb misst jeder Client per Ping (`_rpc_clock_ping` und `_rpc_clock_pong`, alle 2 s, anfangs 8-mal schnell) den Abstand zur Serveruhr und nimmt die Messung mit der kürzesten Laufzeit (wie NTP). Gemessen: wenige Millisekunden Abweichung auf einem Rechner. Overlay am Client: "Server clock".

Der Abspielzustand ist ein View-Setting (`playback`: Anker in Serverzeit, Position, Geschwindigkeit, läuft oder steht). Pro Frame geht dafür nichts übers Netz. Der Film folgt der Zeit und springt bei mehr als 0,3 s Abweichung.

## Godot-Seite: Autoloads, Kanäle, Zustand

| Autoload | Aufgabe |
|---|---|
| `GameState`, `NetworkManager`, `SceneManager` | Situs Core: Modus, ENet, Szenen |
| `SketchManager` | Situs-Modul: gemeinsames Zeichnen (ENet-Kanal 2) |
| `DataChannel` | `modul_data_channel`: Simulationsframes Server → Clients (ENet-Kanal 1) |
| `SimulationRelay` | Quelle aller Frames, Rollen Server/Client/Direct, Freeze, Clear, **View-Settings**, **Serveruhr** |
| `AppShell` | Version im Titel und in VR (aus `application/config/version`), Monospace-Schrift für das Controller-HUD von Situs Core |

**View-Settings** (`SimulationRelay.view_settings`) sind der Zustand, den der Server für alle vorgibt und der beim Late Join mitgeschickt wird. Schlüssel: `show_boxes`, `preset`, `gradient`, `palette`, `range`, `room_offset`, `room_yaw`, `sim_offset`, `sim_yaw`, `sim_scale`, `playback`. Der Server setzt sie über `set_view_setting()`, der Client bekommt sie per RPC (`view_setting_changed`), die Szene (`simulation_scene.gd`) wendet sie an `scene_view.gd` an. Neue gemeinsame Einstellung: Schlüssel hier eintragen, in `_on_view_setting_changed` behandeln, Server-Bedienung in `simulation_scene.gd`.

**Eigene RPCs und Signale** in `SimulationRelay`: `_rpc_frozen` (Freeze), `_rpc_clear` (Clear, Signal `frames_cleared`), `_rpc_view_settings`, `_rpc_clock_ping`/`_rpc_clock_pong` (Serveruhr). Neue RPCs verlangen, dass alle Brillen dieselbe APK haben. Frames laufen nicht über RPCs, sondern über `DataChannel`.

**Raum und Daten:** `scene_view.gd` setzt den Knoten `Plot` (dreht MATLAB-z nach oben, wendet `room_rotation_deg` und die Server-Lage `room_offset`/`room_yaw` an). Boden, Rahmen und alle Ebenen hängen unter `Plot`, bewegen sich also gemeinsam (Menü `T`). Innerhalb des Raums verschiebt, dreht und skaliert das Menü `G` nur die Daten: Es setzt die Lage des Knotens `View` unter `Plot`, um die Mitte des Raumvolumens (`sim_offset`, `sim_yaw`, `sim_scale`). Die Position der Daten im Raum kommt aus der Spatial Box des Absenders.

**Server-Bedienung** (`simulation_scene.gd`): Tasten und Buttons für Freeze (F), Boxen (B), Clear (C), Farbvorlage (R), Farbmenü (M, `color_panel.gd`), Raum-Menü (T) und Simulations-Menü (G, beide `room_panel.gd`), Abspielen (P, [, ]).

## Ein neues Szenario anbinden

1. **Passt ein vorhandener Magic?** Meist ja: Felder und Volumen (`S`), Vektoren (`V`), Zustände (`C`), Punkte (`P`), feste Formen mit Werten je Objekt (`N3m` + `N3a`), Punkte, die mit einem Objekt leuchten (`N3s`), Film (`N2v`). Dann braucht es nur einen **Sender**: in MATLAB `udpSend` oder `tools/matlab/siN3*.m`, in Python `tools/microns/si_udp.py`. Vorhandene 3D-Modelle: `send_glb.py`, vorher ggf. [Situs Asset Converter](https://github.com/David-Brenn/situs-asset-converter) mit `--no-merge`.
2. **Fehlt eine Darstellung**, kommt ein neuer Magic dazu:
   - `udp_receiver.gd`: Länge des Typ-Headers (`_header_size`) und Lesen des Kopfs (`_read_header`), daraus `required_bytes`.
   - `scene_view.gd`: in `show_frame` nach `magic[0]` auf das Modul verteilen.
   - ein eigenes Modul (wie `neuron_view.gd`) mit `build_...` und ggf. eigenem Shader.
   - Selbsttest in `selftest.gd`, Format in einer Doku-Seite, Sender in MATLAB und/oder Python.
3. **Große Dateien** nicht über UDP, sondern als Verweis `U...` (HTTP mit Cache), siehe oben.
4. **Zeitabhängiges** über die Serveruhr und `playback`, nicht über Frames je Zeitschritt.
5. Die Doku des Szenarios als eigene Seite (wie [NEURONS.md](NEURONS.md)), im README in die Tabelle der Anwendungsszenarien.

## Situs Core und dieses Projekt

Situs Core (Repo [Situs-Core](https://github.com/FutureRealitiesLab/Situs-Core), Subtree `godot/addons/situs_core` aus dem Branch `dist`) liefert Server, Clients, Avatare, Spieler, Boost-Sprung, Raum-Settings und Serversuche. Dieses Projekt ergänzt die Simulationsszene, `SimulationRelay`, den Datenkanal, die Darstellungsmodule und `AppShell`. Der Datenkanal ist generisch und soll später als Modul nach Situs wandern. Änderungen an Situs gehören ins Situs-Repo, danach `git subtree pull`.

## Alpha und Transparenz

**Wunsch:** Die Deckkraft (Alpha) der Farbverlaufspunkte soll auf allen Darstellungen wirken, auch auf Höhenflächen (`S2s1`) und 2D-Flächen (Bild, Kugel, Torus). Aktuell ist die Deckkraft im Farbmenü **abgeschaltet** (Verläufe immer deckend, `color_panel.gd`).

**Stand im Code:**
- Volumen (`volume_raymarch.gdshader`, Absorption je Schritt) und Schnittebenen (`field_slice.gdshader`, `ALPHA = alpha * c.a`) werten das Alpha der Farbtabelle (`lut`, 256 x 1 RGBA8) aus. Mit Alpha immer 1 bleibt das wirkungslos.
- Höhenfläche (`field_height.gdshader`) und 2D-Flächen (`field_image.gdshader`) geben absichtlich kein `ALPHA` aus: Das Material wäre sonst transparent, schreibt keine Tiefe und die Rückseiten verdecken Vorderseiten falsch (Kugel, Torus, Hügel).

**Versuche am 2026-12-09 (alle verworfen, Rollback in APK 1.261209.7):**
1. **Alpha-Hash** (`ALPHA = c.a; ALPHA_HASH_SCALE = 1.0`): kein Sortierproblem, aber im Test wurden transparente Bereiche hell verwaschen statt durchsichtig, kein erkennbares Dithering.
2. **Normales Alpha-Blending**: Transparenz sieht richtig aus, aber Höhenflächen haben Sortier- und Clipping-Fehler (Rückseite, Bodenfläche, aus manchen Blickrichtungen eine falsche Überdeckung).
3. **`depth_prepass_alpha`** (deckende Teile vorab in den Tiefenpuffer): Kugel und Torus gut, Höhenfläche behielt Fehler aus einer Blickseite. Ein Versuch, die Rückseite per `NORMAL = -NORMAL` heller zu beleuchten, machte sie dunkler.
4. **Seiten-Schalter `S`** am Server (beide Seiten, nur Vorderseite, nur Rückseite, per `discard` mit `FRONT_FACING`): löste das Problem nach Test nicht.

**Offene Ideen für später (TODO):**
- Eigene Behandlung der Höhenfläche: Tiefenvorpass nur mit dem Schwellwert "Alpha > 0,5", der Rest ohne Tiefe, und die Fläche von hinten nach vorn nach Blickrichtung sortieren (zwei Meshes, vorne und hinten, mit `cull_front` und danach `cull_back`).
- `ALPHA_TO_COVERAGE` (MSAA nötig, auf der Brille Kosten prüfen).
- Transparenz statt als Alpha als Wert im Volumen darstellen (Höhenfläche als dünnes Volumen).
- Vorher klären, welche Darstellung wirklich Transparenz braucht (Höhenfläche, Ebene, Kugel) und ob ein Stufen-Alpha (ein Schwellwert, `discard`) reicht.
