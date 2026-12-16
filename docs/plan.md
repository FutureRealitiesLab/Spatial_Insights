# Plan: offene Aufgaben

Stand 2026-12-11. Nur Offenes. Begründungen und Messwerte: [ARCHITECTURE.md](ARCHITECTURE.md). Erledigtes und Verworfenes: [ARCHIVE.md](ARCHIVE.md). Zurück zur [README](../README.md).

## Inhalt

- [Tests auf Hardware](#tests-auf-hardware)
- [Datenverteilung](#datenverteilung)
- [Nächste Aufgaben](#nächste-aufgaben-stand-2026-12-09)
- [Neue Funktionen](#neue-funktionen)
- [Aufräumen und Veröffentlichen](#aufräumen-und-veröffentlichen)
- [Situs-Seite](#situs-seite)
- [Bekannte Fehler](#bekannte-fehler)

## Tests auf Hardware

- [x] **Brillentest 2026-12-16 mit Neuronen** (APK 1.261216.1): lief. Netz zu dicht und flimmernd, HUD auseinandergelaufen. Behoben in APK 1.261216.2 (weniger Dreiecke, Glättung, MSAA, Monospace-Schrift), Squash-Merge in `main`.
- [ ] **Neuronen auf der Brille nachtesten** (APK 1.261216.2): Flimmern und Bildrate mit MSAA, HUD-Schrift, Versionseinblendung, Synapsen, Film, Download per HTTP (Firewall TCP 8765), Serveruhr (Overlay "Server clock").
- [ ] **Simulations-Menü (`G`)**: Verschieben, Drehen und Skalieren der Daten auf allen Brillen gleich, auch Late Join.

- [ ] Messung mit 7 Brillen und `sim/frames_in_flight=2` wiederholen (ersetzt, Frames/s, Ack). Danach 8 Brillen.
- [ ] MATLAB-Quelle messen (`myUpdate` und `udpSend`), sie begrenzt die Rate.
- [ ] Direktmodus auf der Brille: Trigger ohne Server, IP-Hinweis im Raum, MATLAB an die Brillen-IP.
- [ ] Phase 1 mit mehreren Brillen ([plan_phase1.md](plan_phase1.md)): Sketching gleichzeitig und Late Join, Löschen fremder Striche, Framerate bei vielen Strichen, Serversuche ohne feste IP, Clear (`C`) auf allen Brillen. Mit einer Brille ist Phase 1 bereits geprüft und nachgebessert.
- [ ] Super Jump: Freischalten per Long-Press auf X/A (Standard `ax_touch`, Profil `touch_controller`), Y/B ist die Farbe.
- [ ] **Serverauswahl (APK 1.261209.7):** zwei Server mit Namen im LAN starten (PC-Menü SERVER oder `--server --name=<Name>`), Brille zeigt beide in der HUD-Zeile "Server (hold Y/B to select)", Y/B lange halten wechselt und verbindet neu, Wahl bleibt nach Neustart der Brille, Start mit ausgeschaltetem gemerkten Server nimmt den ersten gefundenen.
- [ ] **Passthrough (APK 1.261209.8, Super Jump ist dabei gesperrt):** Grip lange halten schaltet den Hintergrund durchsichtig (Einstellung `xr/openxr/extensions/htc/passthrough=true`). Zeigt das HUD "not supported (modes ...)", die Modi notieren (Wave-Version mindestens 2.5.0, VBMS-Berechtigung). Auch prüfen: Super Jump gesperrt, solange Passthrough an ist. Bekannt: Grip löscht auch Skizzen, wenn ein Strich berührt wird.
- [ ] **PC-Startmenü neu:** CLIENT (ohne IP: Suche, gemerkter Server zuerst), SERVER (mit Servername), SERVER + CLIENT (immer offen fürs LAN).
- [ ] Spatial Box: Rahmen deckungsgleich mit den Daten?
- [ ] Boost-Sprung: Verlauf (Wurf auf 4 m in 1,2 s, Sinken über 6,8 s) realistisch? Ringsäule bei der zweiten Brille.
- [ ] Freeze auf mehreren Brillen, auch Late Join während Freeze.
- [ ] Rotationsrichtung bei Android-Override der Server-IP und GPU-Zeit des Raymarchings messen.
- [ ] Alle Brillen zeigen nahezu dasselbe Bild, Beitritt und Verlassen zur Laufzeit.
- [ ] MATLAB neu starten (neue Session-ID): Server und Clients setzen sich zurück.
- [ ] Neu exportieren, wenn sich RPC-Signaturen ändern: alle Brillen brauchen denselben Stand.
- [ ] **PC-Versionen** ([plan_pc_versionen.md](plan_pc_versionen.md)): Windows-Export `PC`, Menü, Einzelspieler, PC-Client mit IP-Feld, Sprung auf Leertaste, Freeze auf `F`. Alles umgesetzt, nichts getestet. Windows-Export-Vorlagen installieren ([INSTALL.md](INSTALL.md)).

## Datenverteilung

Ziel: ruckelfreie Simulation auf allen Brillen. Wichtig ist Geschwindigkeit, nicht Vollständigkeit.

- [ ] **Hardware:** Server und MATLAB-PC per Kabel, Router 5 GHz mit breitem Kanal, Client-Isolation aus, am besten eigener Access Point. Router-Modell notieren (Multicast-Rate, "multicast to unicast").
- [ ] **Maximalrate** am Server (`sim/max_hz`).
- [ ] **Ohne Empfangsbestätigung:** Frames unzuverlässig an alle, Pakete von etwa 1400 Byte mit Frame-ID und Position, entweder unvollständige Frames verwerfen oder fehlende Streifen stehen lassen.
- [ ] **Stream an alle** (Broadcast/Multicast): Server zerlegt neu auf etwa 1400 Byte, Steuerung und Late Join bleiben auf ENet, einstellbar (`enet` oder `broadcast`). Risiken: niedrige Multicast-Rate im WLAN, Android filtert Multicast ohne Lock.
- [ ] **Entscheidung** nach den Messungen: Einzelstreams mit Kabel reichen, oder unzuverlässig, oder Stream an alle.
- [ ] Optional: Jitter-Puffer von einem Frame (Serverzeit liegt im Frame), `ACK_TIMEOUT_MS` anpassen, Daten von P und C gesondert prüfen.
- [ ] **UDP-Empfang in einem eigenen Thread** (möglich, zuerst messen): `udp_receiver.gd` liest den Socket nur einmal pro Bild, der Puffer des Betriebssystems fasst nur wenige große Pakete. Große Frames verlieren so Pakete, sobald die Bildrate sinkt. Problem, Lösung, Risiken und Messplan: [UDP_EMPFANG.md](UDP_EMPFANG.md).

## Nächste Aufgaben (Stand 2026-12-09)

- [ ] **Physischen Raum neu einmessen** (rein physische Aufgabe, kein Code): Raum ausmessen, Ausrichtung zum echten Raum prüfen. Die Werte können danach über das Raum-Menü (`T`) und die Settings `situs_core/room/*` eingetragen werden. Marker-Ausrichtung (Situs `docs/plan_marker_ausrichtung.md`) ist ein späteres, eigenes Thema.
- [x] **Serverauswahl im Interface mit Gedächtnis:** gefundene Server als Liste (Name, IP) in VR und am PC, Auswahl per Controller, **letzter Server** wird gemerkt und beim nächsten Start bevorzugt. Baut auf `NetworkManager.found_servers()` auf. Entwurf: [plan_phase1.md](plan_phase1.md#später-mehrere-server-im-lan). Heute gewinnt der erste gefundene Server.
- [ ] **Interface überarbeiten** (nächster Schritt): Controller-HUD (FPS, Farbe, Server, Passthrough, Super Jump, Warnung) und die Server-Menüs (Farben `M`, Raum `T`, Buttons unten rechts) einheitlich und übersichtlich gestalten. Zuerst klären: welche Zeilen am Controller dauerhaft, welche nur auf Abruf, Platz am Stab, Lesbarkeit in VR, Bedienung der Menüs mit Maus und Tastatur sowie evtl. am Controller. Controller-Interface liegt als Szene in Situs-Core (`xr_player.tscn`), Server-Menüs in `godot/`.
- [ ] **Deckkraft (Alpha) auf Höhen- und 2D-Flächen** (zurückgestellt): Versuche und Ideen in [ARCHITECTURE.md](ARCHITECTURE.md#alpha-und-transparenz). Die Deckkraft ist im Farbmenü derzeit abgeschaltet.
- [ ] **Elevator:** Alternative oder Variante zum Super Jump, um in der Höhe zu fahren. Noch zu klären: Bedienung (Controller-Taste oder Körper), Höhe und Geschwindigkeit, ob für alle oder nur für die eigene Sicht, Verhältnis zur Freischaltung per X/A (heute `jump/requires_activation`). Setzt auf `jump_boost.gd` und den Settings `jump/*` in Situs Core auf.

## Neue Funktionen

- [ ] **Buffer-File (Offline-Playmode):** MATLAB-Frames aufzeichnen und ohne MATLAB abspielen. Record-Button am Server mit Speichern-Dialog, Quelle *Livestream* oder *Buffer-File*, Wiedergabe speist `SimulationRelay` wie UDP, Brillen merken nichts. Soll auch im PC-Solo laufen.
- [ ] **Simulationskörper greifen, skalieren, rotieren, verschieben**, synchron für alle Brillen, ohne den MATLAB-Strom zu stören.
- [ ] **Sketching ausbauen:** Speichern der Skizzen (kommt mit dem Buffer-File), Farbwahl je Strich, Radiergummi-Modus, Serverliste bei mehreren Servern im LAN ([plan_phase1.md](plan_phase1.md#später-mehrere-server-im-lan)). Das Grundmodul ist umgesetzt.
- [ ] **PC-Solo als lokaler Server mit First-Person-Ansicht** prüfen ([plan_pc_versionen.md](plan_pc_versionen.md)).
- [ ] Aggregat-Endbild bei `agg2d`/`agg3d` unter `udpDemo` wiederherstellen.
- [ ] **Gemeinsame Serveruhr:** Clients schätzen den Abstand ihrer Uhr zur Serveruhr (Ping per RPC, Median), Zeitangaben gehen dann in Serverzeit. Die Uhren der Brillen gehen nicht zuverlässig gleich. Nötig, sobald etwas zeitlich synchron laufen soll (Buffer-File abspielen, Jitter-Puffer, Zeitreihen im Neuronen-Prototyp, dort umgesetzt).

## Aufräumen und Veröffentlichen

- [ ] MATLAB-Simulationen und `udp/` als `demo/`-Ordner ins Repo holen (bisher HTW-Cloud, siehe [MATLAB.md](MATLAB.md)).
- [ ] **Alte Branches löschen** (auf GitHub, *Branches*): `claude/admiring-maxwell-khfx2g` (alter Name von `neuron`) und `claude/festive-thompson-fy4md0` (veraltet). Aus der Cloud-Sitzung ist das Löschen nicht erlaubt.
- [ ] **`godot/` aufräumen:** Im Wurzelordner liegen über 40 Dateien (Skripte, Shader, Szenen, `.uid`) nebeneinander. Vorschlag: `godot/sim/` (Empfang, Relay, Szene), `godot/view/` (Darstellung, Shader, Farben), `godot/ui/` (Menüs, Overlay), `godot/archive/` (alter Betrachter `main.tscn`, `orbit_camera.gd`, `xr_rig.gd`), `godot/tests/` (`selftest.gd`). Verschieben im Godot-Editor (Dateisystem-Dock), damit Pfade und UIDs mitgezogen werden; danach `preload`-Pfade, Autoloads in `project.godot`, Exportfilter (`selftest`, [INSTALL.md](INSTALL.md)) und Pfade in der Doku prüfen, Selbsttest laufen lassen. Am besten, wenn kein anderer Branch offen ist (Konflikte).
- [ ] Alte App `org.matlabcommtest.viewer*` auf allen Brillen deinstallieren.
- [ ] Lokale Klone: `git remote set-url origin https://github.com/FutureRealitiesLab/Spatial_Insights.git`.
- [ ] Tags `v1.0.0` und `v1.1.0` im Situs-Repo setzen, `dist` neu bauen.
- [ ] Beide Repos pushen (Situs-Core und Spatial_Insights liegen lokal vor GitHub), auch `dist` im Situs-Repo.
- [ ] WLAN-Setup dokumentieren (eigenes 5/6-GHz-Netz, Energiesparmodus aus).

## Situs-Seite

Siehe `docs/plan.md` im Situs-Core-Repo.

- [ ] `modul_data_channel` als Modul nach Situs übernehmen.
- [ ] `sim/*`-Einstellungen im Editor sichtbar machen.
- [ ] Explodierender Ring (Situs-Plan), danach `git subtree pull`.
- [ ] Avatar-Ringe doppelseitig: `CULL_DISABLED` ist jetzt für alle Ringe gesetzt (`avatar_dynamic_cone.gd`), auf der Brille bestätigt? Sonst Ursache klären.

## Bekannte Fehler

- Header-only P-Frames (0 Partikel) werden in `udp_receiver.gd` verworfen, die Ebene bleibt auf dem letzten Stand.
- Ein Frame, der beim Einfrieren noch unterwegs ist, kann auf einzelnen Brillen um einen Frame abweichen.
- Deckkraft (Alpha) wirkt nur in Volumen und Schnitten und ist im Farbmenü abgeschaltet, siehe [Alpha und Transparenz](ARCHITECTURE.md#alpha-und-transparenz).
- Passthrough: Ob die Focus Vision über `XR_HTC_passthrough` den Alpha-Blend-Modus anbietet, ist ungetestet.
- `udpDemo` zeigt das Endbild von `agg2d`/`agg3d` nicht (siehe oben).
