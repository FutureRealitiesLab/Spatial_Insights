# Plan: offene Aufgaben

Stand 2026-12-02. Nur Offenes. Begründungen und Messwerte: [ARCHITECTURE.md](ARCHITECTURE.md). Erledigtes und Verworfenes: [ARCHIVE.md](ARCHIVE.md). Zurück zur [README](../README.md).

## Inhalt

- [Tests auf Hardware](#tests-auf-hardware)
- [Datenverteilung](#datenverteilung)
- [Nächste Aufgaben](#nächste-aufgaben-stand-2026-12-02)
- [Neue Funktionen](#neue-funktionen)
- [Aufräumen und Veröffentlichen](#aufräumen-und-veröffentlichen)
- [Situs-Seite](#situs-seite)
- [Bekannte Fehler](#bekannte-fehler)

## Tests auf Hardware

- [ ] Messung mit 7 Brillen und `sim/frames_in_flight=2` wiederholen (ersetzt, Frames/s, Ack). Danach 8 Brillen.
- [ ] MATLAB-Quelle messen (`myUpdate` und `udpSend`), sie begrenzt die Rate.
- [ ] Direktmodus auf der Brille: Trigger ohne Server, IP-Hinweis im Raum, MATLAB an die Brillen-IP.
- [ ] Phase 1 mit mehreren Brillen ([plan_phase1.md](plan_phase1.md)): Sketching gleichzeitig und Late Join, Löschen fremder Striche, Framerate bei vielen Strichen, Serversuche ohne feste IP, Clear (`C`) auf allen Brillen. Mit einer Brille ist Phase 1 bereits geprüft und nachgebessert.
- [ ] Super Jump: Freischalten per Long-Press auf X/A (Standard `ax_touch`, Profil `touch_controller`), Y/B ist die Farbe.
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

## Nächste Aufgaben (Stand 2026-12-02)

- [ ] **Physischen Raum neu einmessen:** Ausrichtung des Tracking-Raums der Brillen zum echten Raum prüfen und festlegen (Raumgröße, Ursprung, Drehung). Grundlage: Raum-Menü am Server (`T`, Verschiebung und Drehung zur Laufzeit) und Marker-Ausrichtung im Situs-Repo (`docs/plan_marker_ausrichtung.md`). Zu klären: Messverfahren (Zollstock, Marker, zwei Klebekreuze), ob die Werte danach fest in `situs_core/room/*` und `rotation_deg` übernommen werden.
- [ ] **Serverauswahl im Interface mit Gedächtnis:** gefundene Server als Liste (Name, IP) in VR und am PC, Auswahl per Controller, **letzter Server** wird gemerkt und beim nächsten Start bevorzugt. Baut auf `NetworkManager.found_servers()` auf. Entwurf: [plan_phase1.md](plan_phase1.md#später-mehrere-server-im-lan). Heute gewinnt der erste gefundene Server.
- [ ] **Elevator:** Alternative oder Variante zum Super Jump, um in der Höhe zu fahren. Noch zu klären: Bedienung (Controller-Taste oder Körper), Höhe und Geschwindigkeit, ob für alle oder nur für die eigene Sicht, Verhältnis zur Freischaltung per X/A (heute `jump/requires_activation`). Setzt auf `jump_boost.gd` und den Settings `jump/*` in Situs Core auf.

## Neue Funktionen

- [ ] **Buffer-File (Offline-Playmode):** MATLAB-Frames aufzeichnen und ohne MATLAB abspielen. Record-Button am Server mit Speichern-Dialog, Quelle *Livestream* oder *Buffer-File*, Wiedergabe speist `SimulationRelay` wie UDP, Brillen merken nichts. Soll auch im PC-Solo laufen.
- [ ] **Simulationskörper greifen, skalieren, rotieren, verschieben**, synchron für alle Brillen, ohne den MATLAB-Strom zu stören.
- [ ] **Sketching ausbauen:** Speichern der Skizzen (kommt mit dem Buffer-File), Farbwahl je Strich, Radiergummi-Modus, Serverliste bei mehreren Servern im LAN ([plan_phase1.md](plan_phase1.md#später-mehrere-server-im-lan)). Das Grundmodul ist umgesetzt.
- [ ] **PC-Solo als lokaler Server mit First-Person-Ansicht** prüfen ([plan_pc_versionen.md](plan_pc_versionen.md)).
- [ ] Aggregat-Endbild bei `agg2d`/`agg3d` unter `udpDemo` wiederherstellen.

## Aufräumen und Veröffentlichen

- [ ] MATLAB-Simulationen und `udp/` als `demo/`-Ordner ins Repo holen (bisher HTW-Cloud, siehe [MATLAB.md](MATLAB.md)).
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
- `udpDemo` zeigt das Endbild von `agg2d`/`agg3d` nicht (siehe oben).
