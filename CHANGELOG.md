# Changelog

Format nach [Keep a Changelog](https://keepachangelog.com/de/1.1.0/). Der Branch `feature/situs-core` ist am 2026-10-30 nach `main` gemergt und gelöscht.

## [Unreleased]

### Neuronen in `main` (2026-12-16)
- Branch `neuron` per Squash-Merge übernommen (ein Commit, ausführlicher Verlauf bleibt im Branch). Die Einträge darunter beschreiben die einzelnen Schritte.

### Rahmen im Simulations-Menü (2026-12-16)
- Häkchen *Frame (bounding boxes, B)* im Simulations-Menü (`G`): blendet die Rahmen der Spatial Boxes für alle ein oder aus, gleicher Zustand wie Taste `B` und Knopf *Boxes*. Im Bild geprüft.

### Neuronen abstrakter, APK 1.261216.2 (2026-12-16)
- Nach dem Brillentest (Netz zu dicht, Flimmern): `fetch_meshes.py` mit 60 000 Dreiecken je Hero und 8 000 je übrigem Neuron (vorher 150 000 / 20 000), zusammen 424 000 statt 1,06 Millionen. Danach Taubin-Glättung (eigene Umsetzung, `trimesh.smoothing.filter_taubin` verschob Punkte um Hunderte µm). `mesh_version` in `neurons.npz`, `send_neurons.py` weist auf alte Dateien hin.
- 4-fache Kantenglättung (MSAA 3D) in `project.godot` gegen Flimmern dünner Linien. Gilt für alle Darstellungen; auf der Brille Bildrate prüfen.
- APK `1.261216.2`.

### Versionsanzeige, HUD-Schrift (2026-12-16)
- **Version an einer Stelle:** `application/config/version` in `project.godot`, `version/name` im Preset `Vive_LBE` leer (der Export nimmt die Projektversion, geprüft mit `aapt2`).
- **Autoload `AppShell`** (`godot/app_shell.gd`, ohne Situs Core zu ändern): Version im Titel des Startbildschirms ("Spatial Insights 1.261216.2"), in VR nach dem Start 5 s mittig vor den Augen, dann 1 s ausblenden.
- **Controller-HUD mit mitgelieferter Monospace-Schrift** (`godot/fonts/DejaVuSansMono.ttf`, Lizenz daneben). Das HUD von Situs Core rechnet mit einem Zeichenraster; ohne Monospace-Systemschrift (z. B. auf der Brille) fiel Godot auf eine Proportionalschrift zurück, Rahmen und Zeilen liefen auseinander. Im Bild verglichen.

### APK 1.261216.1 vom Branch `neuron` (2026-12-16)
- Erste APK mit Neuronen-Prototyp (Magics `N3m`, `N3a`, `N3s`, `N2v`, `U`), Serveruhr, HTTP-Download mit Cache, Simulations-Menü (`G`) und dem neuen Controller-HUD aus Situs Core. Für den Brillentest am 2026-12-16. Alle Brillen und der Server brauchen diesen Stand (neue RPCs der Serveruhr).
- Gebaut in der Cloud-Sitzung mit Godot 4.7.2 (Linux), Export-Vorlagen 4.7.2, JDK 17, Android-SDK (Platform 36, Build-Tools 36.1.0), OpenXR-Vendors 5.1.0, gemeinsamer Debug-Schlüssel aus `tools/debug.keystore`.

### Simulations-Menü (2026-12-11, noch keine APK)
- **Menü `G` am Server** ("Simulation (G)"): verschiebt (X, Y, Z in m, Y oben), dreht (um Y) und skaliert nur die Daten innerhalb des Raums. Drehung und Skalierung um die Mitte des Raumvolumens, Boden und Raumrahmen bleiben. Über `view_settings` (`sim_offset`, `sim_yaw`, `sim_scale`) an alle, auch beim Late Join. Das Raum-Menü `T` bewegt weiterhin Raum und Daten zusammen.
- `room_panel.gd` dient für beide Menüs (Option `with_scale`). `scene_view.set_sim_transform()` setzt die Lage der Node `View` innerhalb von `Plot`.
- Selbsttest: Mitte bleibt, Skalierung, Verschiebung, Drehung, Raum unverändert. Am PC im Bild geprüft, auf der Brille ungetestet.

### Neuronen doppelt so groß (2026-12-11)
- `send_neurons.py --zoom` (Standard 2): Faktor auf den eingepassten Maßstab, die Mitte der Zellkörper liegt in der Raummitte. Maßstab 7,1 statt 3,55 mm/µm, Zellkörper etwa 10 cm. 95 % der Punkte in der Box, lange Fortsätze ragen hinaus. `--zoom 1` ist der alte Stand.

### Synapsen wieder 12 mm (2026-12-11)
- Kugelradius der Synapsen zurück auf 12 mm (25 mm war zu groß). Türkis und die Meldung in der Godot-Ausgabe bleiben. Der Radius steht im Magic `N3s` (dritter Wert im Typ-Header), `send_neurons.py --synapse-radius-mm`.

### Reihenfolge beim Senden, Situs Asset Converter (2026-12-11)
- `send_neurons.py` sendet die kleinen Frames (Aktivität, Synapsen) vor den Verweisen auf Mesh und Film. Vorher ging die Aktivität oft verloren, während Godot das Mesh aufbaute. Godot nach dem Skript gestartet: alle Ebenen nach 4 bis 8 s (vorher Aktivität erst nach 15 s).
- Hinweis im Startskript und in `NEURONS.md`: zuerst Godot starten.
- `MAGICS_N.md`: [Situs Asset Converter](https://github.com/David-Brenn/situs-asset-converter) zum Vorbereiten von Modellen, mit `--no-merge` (geprüft), mögliche Erweiterungen dort für die Heatmap-Aufgabe.

### Startskript: Token abfragen, Synapsen optional (2026-12-11)
- `fetch_calcium.py token`: findet einen gespeicherten CAVE-Token, sonst fragt es danach und speichert ihn. `start_neurons.bat`/`.sh` rufen das auf, wenn Auswahl oder Synapsen fehlen. Ohne Token läuft alles ohne Synapsen weiter, statt abzubrechen. `.sh` mit allen drei Fällen getestet, `.bat` ungetestet.
- Synapsen besser sichtbar: Radius 25 mm, türkis, Meldung in der Godot-Ausgabe.

### Synapsen, MATLAB-Funktionen, GLB senden (2026-12-11, noch keine APK)
- **Neuer Magic `N3s<k>`:** Kugeln, die mit der Aktivität eines Objekts leuchten und wachsen (`synapse.gdshader`, `MultiMesh`, ein Zeichenaufruf). `fetch_calcium.py synapses` holt die Synapsen zwischen den gewählten Neuronen (CAVE, v1300): 27 zwischen 40 Neuronen, 234 Selbstverbindungen verworfen. `send_neurons.py --synapses`, im Startskript als Schritt 7.
- Gemeinsame Shader-Funktion `neuron_activity.gdshaderinc` für Neuronen und Synapsen.
- **MATLAB:** `tools/matlab/siPackets.m`, `siN3m.m`, `siN3a.m`, `siN3s.m`, Beispiel `siDemoN.m`. In Octave 8.4 Byte für Byte gleich mit dem Python-Sender, in Godot angezeigt. `udpport` in MATLAB ungetestet.
- `si_udp.py`: Aktivität rundet wie MATLAB (double, x,5 aufrunden), damit beide dieselben Bytes senden.
- **`send_glb.py`:** vorhandenes 3D-Modell (GLB, OBJ, STL) als `N3m0`, jedes Teilobjekt eine Nummer, Liste in `<modell>.objects.csv`, Drehung y oben auf z oben. Getestet mit Würfel, Kugel, Zylinder.
- Doku: [docs/MAGICS_N.md](docs/MAGICS_N.md) (für den Einstieg in MATLAB), `NEURONS.md`: "Was man sieht, und was nicht", Synapsen.

### Startskript, schnellerer Film, Doku (2026-12-11)
- `tools/microns/start_neurons.bat` (Windows) und `start_neurons.sh`: Umgebung anlegen, jeden Schritt nur bei fehlendem Ergebnis, dann senden. Mit vorhandenen Dateien (z. B. von einem anderen Rechner kopiert) kein Download und kein Token nötig. `.bat` ungetestet (kein Windows zur Hand), `.sh` getestet.
- `fetch_calcium.py video`: 8 Prozesse statt Threads (h5py erlaubt pro Prozess nur einen Zugriff), Fortschrittsanzeige. Hier 68 s statt 4,5 min, dekodierte Bilder identisch.
- `send_neurons.py`: Bildrate aus `traces.json`, `--fps` nicht mehr nötig. `venv/` in `.gitignore`.
- `docs/NEURONS.md`: "Einfach erklärt" (Datensatz, warum er sich anbietet, wie wir ihn zeigen), Inspiration (neuro3dmodels), Startskript und Datenpaket.

### Große Dateien per HTTP mit Cache (2026-12-11, noch keine APK)
- **Neuer Magic `U...`** (Verweis): `send_neurons.py` startet einen HTTP-Server (Port 8765) und sendet für Mesh und Film nur kurze Verweise mit URL und sha256. `asset_loader.gd` (Kind von `scene_view.gd`) lädt per `HTTPRequest`, prüft die Prüfsumme, legt die Datei in `user://asset_cache` ab und zeigt sie wie ein normales Frame. Zweiter Start, Neustart oder Late Join: aus dem Cache, ohne Download. Fehler: neuer Versuch alle 5 s.
- Getestet mit Server und Client ohne Grafik auf einem Rechner (beide geladen, zweiter Lauf aus dem Cache) und mit Darstellung (Mesh, Film, Aktivität als Ebenen). Auf Brillen ungetestet (Firewall, LAN-Adresse, HTTP unter Android).
- `--transfer udp` behält den alten Weg.
- Abspielzustand ohne Anker bedeutet jetzt "Schlüssel fehlt" statt 0 (mit der Serveruhr ist 0 ein gültiger Zeitpunkt).

### Gemeinsame Serveruhr (2026-12-11, noch keine APK)
- `SimulationRelay.server_time_ms()`: Clients messen per Ping (RPC `_rpc_clock_ping`/`_rpc_clock_pong`, alle 2 s, anfangs 8-mal schnell) den Abstand ihrer Uhr zur Serveruhr, die Messung mit der kürzesten Laufzeit zählt. Das Abspielen der Zeitreihen und des Films nutzt diese Zeit statt der Systemuhr der Brillen. Test mit Server und Client auf einem Rechner: wenige Millisekunden Abweichung. Overlay am Client: "Server clock".
- Neue RPCs: Alle Brillen brauchen denselben Stand (neue APK).

### Windows: fetch_calcium.py ohne curl (2026-12-11)
- `fetch_calcium.py traces` und `video` riefen `curl -o /dev/null` auf, das gibt es unter Windows nicht (Abbruch mit Exit-Code 23). Die Download-Adresse von DANDI wird jetzt in Python gelesen. Ergebnis unverändert.
- `docs/NEURONS.md`: Befehle für Windows, Token speichern, wie man Godot dazu startet.

### Film der Maus auf einer Leinwand (2026-12-10, noch keine APK)
- **Neuer Magic `N2v<k>`:** Ogg-Theora-Film, einmal gesendet, die Spatial Box ist die Leinwand. Läuft synchron zur Zeitreihe `N3a<k>` (gleiche Abspielzeit, Pause, Springen, Schleife), gemessen 0,1 s Abweichung. `neuron_view.gd` (`build_video`, `sync_video`).
- **`fetch_calcium.py video`:** schneidet den Film aus der NWB-Datei passend zum Zeitfenster der Kurven aus (gleiche Uhr), 30 Hz, Theora, 10 min etwa 16 MB. `send_neurons.py --video`, `--screen-box`.
- **Sender gebremst:** `--pace` (Standard 10 ms je Paket), weil Godot den UDP-Socket nur einmal pro Bild liest und der Empfangspuffer des Betriebssystems nur wenige große Pakete fasst. Wiederholungen füllen Lücken auf.

### Neuronen aus MICrONS, Prototyp (2026-12-10, noch keine APK)
- **Neuer Datentyp `N`:** `N3m<k>` Neuronen-Meshes (einmal gesendet, Late Join über den Server), `N3a<k>` Aktivität je Neuron als Zeitreihe (`T > 1`, jede Brille spielt selbst ab) oder live (`T = 1`). Modul `neuron_view.gd` und `neuron.gdshader`, Empfang in `udp_receiver.gd`, Verteilung in `scene_view.gd`.
- **Abspielen für alle:** `view_settings.playback` (Anker in Unix-Zeit, Position, Geschwindigkeit). Server: `P` Abspielen/Pause, `[` / `]` 10 s zurück/vor. Neue Zeitreihe startet für alle von vorn.
- **Python-Werkzeuge `tools/microns`:** `fetch_meshes.py` (Neuronen um einen Zellkern oder per Zellkern-ID, Meshes der Segmentierung v1300 ohne Anmeldung, Hero-Neuronen fein), `send_neurons.py` (Lage im Raum, Normierung, synthetisches Testsignal, Wiederholung gegen Paketverlust), `si_udp.py` (Python-Sender des Protokolls).
- **Selbsttest** um Neuronen erweitert (Mesh, Verknüpfung, Abspielzeit, Live-Wert, lange Zeitreihen). Mit Godot 4.7.1 `selftest: OK`, Bild in Software-Rendering geprüft. Auf der Brille ungetestet.
- **Gemessene Calcium-Aktivität:** `fetch_calcium.py` wählt koregistrierte Neuronen eines Scans (CAVE) und liest ihre Kurven aus DANDI 000402, nur den nötigen Ausschnitt. Zuordnung Unit zu Spalte gegen die Positionen in der NWB-Datei geprüft (365 von 388 passen). Abgespielt mit 40 Neuronen aus Sitzung 9, Scan 3. Doku: [docs/NEURONS.md](docs/NEURONS.md).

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
