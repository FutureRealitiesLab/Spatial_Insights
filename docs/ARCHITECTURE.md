# Architektur: Entscheidungen und Messungen

Vertiefung zur [README](../README.md) (dort steht das Systemdiagramm). Hier steht, **warum** der Datenweg so gebaut ist und was gemessen wurde. Offene Arbeit steht in [plan.md](plan.md).

## Inhalt

- [Grundentscheidung](#grundentscheidung)
- [Warum der Server als Relay](#warum-der-server-als-relay)
- [Bandbreite](#bandbreite)
- [Designpunkte](#designpunkte)
- [Messungen](#messungen)
- [Godot-Seite: Autoloads, Kanäle, Zustand](#godot-seite-autoloads-kanäle-zustand)
- [Situs Core und dieses Projekt](#situs-core-und-dieses-projekt)
- [Alpha und Transparenz](#alpha-und-transparenz)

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

## Godot-Seite: Autoloads, Kanäle, Zustand

| Autoload | Aufgabe |
|---|---|
| `GameState`, `NetworkManager`, `SceneManager` | Situs Core: Modus, ENet, Szenen |
| `SketchManager` | Situs-Modul: gemeinsames Zeichnen (ENet-Kanal 2) |
| `DataChannel` | `modul_data_channel`: Simulationsframes Server → Clients (ENet-Kanal 1) |
| `SimulationRelay` | Quelle aller Frames, Rollen Server/Client/Direct, Freeze, Clear, **View-Settings** |

**View-Settings** (`SimulationRelay.view_settings`) sind der Zustand, den der Server für alle vorgibt und der beim Late Join mitgeschickt wird. Schlüssel: `show_boxes`, `preset`, `gradient`, `palette`, `range`, `room_offset`, `room_yaw`. Der Server setzt sie über `set_view_setting()`, der Client bekommt sie per RPC (`view_setting_changed`), die Szene (`simulation_scene.gd`) wendet sie an `scene_view.gd` an. Neue gemeinsame Einstellung: Schlüssel hier eintragen, in `_on_view_setting_changed` behandeln, Server-Bedienung in `simulation_scene.gd`.

**Eigene RPCs und Signale** in `SimulationRelay`: `_rpc_frozen` (Freeze), `_rpc_clear` (Clear, Signal `frames_cleared`), `_rpc_view_settings`. Frames laufen nicht über RPCs, sondern über `DataChannel`.

**Raum und Daten:** `scene_view.gd` setzt den Knoten `Plot` (dreht MATLAB-z nach oben, wendet `room_rotation_deg` und die Server-Lage `room_offset`/`room_yaw` an). Boden, Rahmen und alle Ebenen hängen unter `Plot`, bewegen sich also gemeinsam. Die Position der Daten im Raum kommt aus der Spatial Box des Absenders.

**Server-Bedienung** (`simulation_scene.gd`): Tasten und Buttons für Freeze (F), Boxen (B), Clear (C), Farbvorlage (R), Farbmenü (M, `color_panel.gd`), Raum-Menü (T, `room_panel.gd`).

## Situs Core und dieses Projekt

Situs Core (Repo [Situs-Core](https://github.com/FutureRealitiesLab/Situs-Core), Subtree `godot/addons/situs_core` aus dem Branch `dist`) liefert Server, Clients, Avatare, Spieler, Boost-Sprung, Raum-Settings und Serversuche. Dieses Projekt ergänzt die Simulationsszene, `SimulationRelay` und den Datenkanal. Der Datenkanal ist generisch und soll später als Modul nach Situs wandern. Änderungen an Situs gehören ins Situs-Repo, danach `git subtree pull`.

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
