# Changelog

Format nach [Keep a Changelog](https://keepachangelog.com/de/1.1.0/). Der Branch `feature/situs-core` ist am 2026-10-30 nach `main` gemergt und gelöscht.

## [Unreleased]

### Rahmen im Simulations-Menü (2026-12-16)
- Häkchen *Frame (bounding boxes, B)* im Simulations-Menü (`G`): blendet die Rahmen der Spatial Boxes für alle ein oder aus, gleicher Zustand wie Taste `B` und Knopf *Boxes*. Im Bild geprüft.

### Versionsanzeige, HUD-Schrift (2026-12-16)
- **Version an einer Stelle:** `application/config/version` in `project.godot`, `version/name` im Preset `Vive_LBE` leer (der Export nimmt die Projektversion, geprüft mit `aapt2`).
- **Autoload `AppShell`** (`godot/app_shell.gd`, ohne Situs Core zu ändern): Version im Titel des Startbildschirms ("Spatial Insights 1.261209.8", bis zur nächsten APK), in VR nach dem Start 5 s mittig vor den Augen, dann 1 s ausblenden.
- **Controller-HUD mit mitgelieferter Monospace-Schrift** (`godot/fonts/DejaVuSansMono.ttf`, Lizenz daneben). Das HUD von Situs Core rechnet mit einem Zeichenraster; ohne Monospace-Systemschrift (z. B. auf der Brille) fiel Godot auf eine Proportionalschrift zurück, Rahmen und Zeilen liefen auseinander. Im Bild verglichen. In `main` wirkt das erst mit dem neuen HUD aus Situs Core (bisher nur im Branch `neuron`), das ältere HUD hat keine Schrift-Einstellung und bleibt unverändert.

### Simulations-Menü (2026-12-11, noch keine APK)
- **Menü `G` am Server** ("Simulation (G)"): verschiebt (X, Y, Z in m, Y oben), dreht (um Y) und skaliert nur die Daten innerhalb des Raums. Drehung und Skalierung um die Mitte des Raumvolumens, Boden und Raumrahmen bleiben. Über `view_settings` (`sim_offset`, `sim_yaw`, `sim_scale`) an alle, auch beim Late Join. Das Raum-Menü `T` bewegt weiterhin Raum und Daten zusammen.
- `room_panel.gd` dient für beide Menüs (Option `with_scale`). `scene_view.set_sim_transform()` setzt die Lage der Node `View` innerhalb von `Plot`.
- Selbsttest: Mitte bleibt, Skalierung, Verschiebung, Drehung, Raum unverändert. Am PC im Bild geprüft, auf der Brille ungetestet.

### Passthrough sperrt Super Jump (2026-12-09, APK 1.261209.8)
- Bei aktivem Passthrough ist der Super Jump gesperrt (HUD "SUPER JUMP blocked", keine Warnung). Ungetestet auf der Brille.

### Rollback Deckkraft (2026-12-09, APK 1.261209.7)
- Im Farbmenü ist die Deckkraft (Alpha) nicht mehr einstellbar, Verläufe sind immer deckend (Farbmenü ist nur am Server, keine neue APK nötig).
- Die Versuche, die Deckkraft des Verlaufs auf Höhen- und 2D-Flächen zu nutzen (Alpha-Hash, Alpha-Blending, `depth_prepass_alpha`, Seiten-Schalter `S`), sind zurückgenommen. Sie lieferten Sortierfehler bzw. verwaschene Farben. Die Flächen sind wieder deckend. Volumen und Schnitte nutzen die Deckkraft weiter. Offen: eine andere Lösung (z. B. Tiefenvorpass mit Schwellwert oder Alpha-to-Coverage).

### Passthrough (2026-12-09, APK 1.261209.2)
- **Passthrough braucht die Projekteinstellung `xr/openxr/extensions/htc/passthrough=true`** (in `godot/project.godot`, aktiviert `XR_HTC_passthrough` im Vendors-Plugin). Ohne sie meldete die Brille "not supported" (APK .1).
- **Passthrough pro Brille (Test):** Grip lange halten (mit `#`-Balken) macht den schwarzen Hintergrund durchsichtig (Alpha-Blend, sonst Additiv, `transparent_bg`, WorldEnvironment auf Clear Color). Nochmal halten schaltet zurück. Zeigt das HUD "not supported", bietet die Brille den Modus nicht an. Ungetestet auf der Brille.

### Serverauswahl (2026-12-09, APK 1.261202.12)
- **Mehrere Server im LAN:** Controller-Interface zeigt alle gefundenen Server (Name, IP, aktueller mit `*`) und die Suche läuft dauerhaft weiter. Y/B lange halten (Fortschrittsbalken `#`) wechselt zum nächsten Server und verbindet neu, kurzes Tippen bleibt neue Farbe. Der zuletzt gewählte Server wird gemerkt (`user://situs_servers.cfg`) und beim Start bevorzugt, sonst der erste gefundene.
- **Servername** beim Start des Servers (Menüfeld oder `--name=`), erscheint in der Liste der Brillen.
- **PC-Startmenü** aufgeräumt: CLIENT, SERVER, SERVER + CLIENT (immer offen fürs LAN). Titel "Spatial Insights".
- Version `1.261202.12`.

### Phase 1 (2026-12-02, APK 1.261202.11)
- **Clear:** Taste `C` und Button am Server löschen den aktuellen letzten Frame bei allen Brillen und im Late-Join-Cache (`SimulationRelay.clear_frames()`, RPC, Signal `frames_cleared`). Die Farbvorlage wechselt jetzt auf `R` (vorher `C`).
- **Situs Core:** Controller-Interface als Nodes in `xr_player.tscn`, Super Jump nur nach Freischalten (X/A halten) und nur körperlich, rote Warnung, neue Spielerfarbe auf Y/B, kollaboratives Sketching (`modul_sketch`), Serversuche nimmt den ersten gefundenen Server (feste IP nur als Rückfall), Avatar-Ringe doppelseitig. Details: `docs/plan_phase1.md`.
- **Raum-Menü (`T`):** Boden, Rahmen und Daten verschieben (X, Y, Z) und um Y drehen, per - / + oder Zahlenfeld, über `view_settings` (`room_offset`, `room_yaw`) an alle. Die Daten bleiben an ihrer Spatial Box im Raum.
- Version `1.261202.11`.

### Dokumentation (2026-12-02)
- README als Überblick und Schnellstart mit Inhaltsverzeichnis, Systemdiagramm und Ordnerstruktur. Vertiefungen ausgelagert: `docs/MATLAB.md`, `docs/VIEWER.md`, `docs/ARCHITECTURE.md`, `docs/ARCHIVE.md`. `docs/plan.md` enthält nur noch Offenes.

### MATLAB-Werkzeuge (2026-11-25, HTW-Cloud, nicht im Repo)
- Neue Simulation `mycel3d` (Pilzmyzel, Space Colonization, Magic `P3p0`).
- `udpDemo`: Steuerfenster mit Anzeige, Sprungbuttons, Rotationsschaltern, Auto-Weiter und Dauer je Demo, Leertaste springt weiter. `udpSend` prüft dafür die Skip-Flags.

### Hinzugefügt
- PC-Versionen (Details: `docs/plan_pc_versionen.md`): Windows-Export-Preset `PC` (eine Exe mit Startmenü), OpenXR am PC per Feature-Override aus (`openxr/enabled.pc=false`), Einzelspieler als zweite, minimierte Server-Instanz, MATLAB-Empfang beim lokalen Server nur an 127.0.0.1. Freeze liegt jetzt auf der Taste **F** (die Leertaste ist der Boost-Sprung der PC-Spieler).
- Freeze: Leertaste oder Button am Server hält die Simulation für alle Brillen an (`SimulationRelay.set_frozen()`, RPC, Anzeige „EINGEFROREN“).
- Situs Core 1.1.0 als Plugin (`godot/addons/situs_core/`, git subtree von `dist`). Hauptszene ist `main.tscn` des Plugins, die Simulation ist die Standardszene (`situs_core/default_scene`).
- Datenkanal `godot/modul_data_channel/`: ENet-Transferkanal 1, Ack-Flusskontrolle je Client, neuester Frame gewinnt, Late-Join-Cache, optional zstd.
- `godot/simulation_relay.gd`: Rollen Server, Client und Direct. Einstellungen `sim/udp_port` (4242) und `sim/udp_on_clients`.
- Serveransicht mit Maus: links drehen, rechts verschieben, Rad zoomen.
- `docs/INSTALL.md` und `tools/setup_android.ps1` (Einrichtung und Export), Firewall-Hinweise für UDP 7777 und 4242.
- `docs/plan.md` mit Umsetzungsstand und TODO-Liste, `docs/ai-chat-log.md`, dieser Changelog.

### Geändert
- Umbenennung MatLab_CommTest → **Spatial Insights**: Repo `Spatial_Insights`, Projekt- und App-Name, APK-Namen `spatial_insights_*.apk`, `package/unique_name` `org.spatialinsights.viewer` (alte App auf den Brillen deinstallieren).
- Raum 4 × 8 m, Rotation `-90` (entspricht der alten Content-Drehung 90, Vorzeichen auf der Brille noch zu prüfen) über die Situs-Project-Settings.
- Server-IP steht in `project.godot` (`situs_core/network/server_ip`), nicht in einer Datei.
- Presets: `Vive_LBE` als Run-Ziel, `export_presets.cfg` im Godot-4.7-Format neu geschrieben.
- README und Projektstand aktualisiert.

### Entfernt
- `godot-stephan/` (Altlast).

### Meilenstein 2026-10-30
- Auf Hardware bestätigt: APK läuft auf der Brille, Verbindung zum Server über die LAN-IP, MATLAB-Daten kommen im Netzwerk an, die zweite Brille ist sichtbar.

## Vorher
- Alter Betrachter (`main.tscn`, `udp_receiver.gd`, `scene_view.gd`, Shader) mit SteamVR und Standalone auf der Vive Focus Vision. Er bleibt im Repo.
