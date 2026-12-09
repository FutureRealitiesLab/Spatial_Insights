# Entwicklungsprotokoll (KI-Chats)

Zusammenfassungen der Arbeitssitzungen mit Claude: was besprochen, entschieden und erreicht wurde. Keine Mitschrift. Neueste Einträge unten. Technische Änderungen stehen zusätzlich im [Changelog](../CHANGELOG.md). Die Situs-Seite hat ein eigenes Protokoll im Repo Situs-Core.

## 2026-10-29: Situs Core in MatLab_CommTest integrieren

**Ausgangslage:** Die Godot-Anwendung lief im Singleplayer, Shader waren auf der Vive Focus Vision im Standalone-Modus getestet. Gewünscht: Server empfängt MATLAB-UDP und verteilt die Daten an mehrere Brillen.

**Entschieden**
- Arbeitsordner ist `godot/`, `godot-stephan` wird ignoriert und später entfernt.
- Datenkanal wird im Projekt gebaut, aber als gekapseltes Modul, damit er später nach Situs wandern kann.
- Server-IP, Raumgröße (4 × 8 m) und Rotation gehören zu Situs und liegen in den Project Settings, nicht in einer Datei. Settings stecken beim Export in der APK.
- Rotation wirkt auf den XR-Ursprung, damit alle Szenen folgen und die Brillen nicht neu ausgerichtet werden müssen.

**Erreicht:** Plugin per subtree, Datenkanal mit Flusskontrolle und Late Join, Relay mit Rollen, Maussteuerung in der Serveransicht. Ende-zu-Ende headless mit synthetischen MATLAB-Paketen geprüft.

**Erklärt:** `sim/udp_port` legt den Port fest, auf dem der Server MATLAB-Pakete annimmt. `sim/udp_on_clients` lässt Clients selbst UDP empfangen (Direkt-Modus ohne Server).

## 2026-10-29/30: Export und Dokumentation

**Erreicht:** `docs/INSTALL.md` und `tools/setup_android.ps1` mit Schritten für einen neuen Rechner, Inhalt des Skripts und manuellen Punkten. Presets `Vive_Stationaer` und `Vive_LBE` (im Situs-Betrieb gleich, `Vive_LBE` verwenden). README und Firewall-Hinweise angepasst. Fehlermeldung zu `build-tools` verschwand nach dem Skript.

## 2026-10-30: Meilenstein

**Ereignis:** Die Brille zeigte „keine Verbindung“ bei `127.0.0.1:7777`. Server-IP war nicht gesetzt. Nach LAN-IP in den Project Settings und neuem Export läuft MATLAB im Netzwerk, und die andere Brille ist sichtbar.

**Erreicht:** `export_presets.cfg` committet, Branch gepusht, Plan, README und INSTALL auf den Stand gebracht.

**Offen:** siehe [plan.md](plan.md): Tests mit 4 und 8 Brillen, Rotationsvorzeichen, Messwerte, Greifen und Skalieren der Simulationskörper, kollaboratives Sketching.

## 2026-11-25 bis 2026-12-02: MATLAB-Demo, Dokumentation

**Erreicht:** Neue Simulation `mycel3d` und erweitertes `udpDemo` (Steuerfenster, Rotation, Auto-Weiter, Dauer). Serversuche per Broadcast erklärt, Pipeline je Magic nachgezeichnet (Felder über Shader, Punkte und Partikel über MultiMesh). Dokumentation neu gegliedert: README als Überblick, Vertiefungen in `docs/MATLAB.md`, `VIEWER.md`, `ARCHITECTURE.md`, `ARCHIVE.md`, `plan.md` nur noch offen.

**Offen:** leere P-Frames in Godot, Endbild von `agg2d`/`agg3d`, MATLAB-Ordner ins Repo.

## 2026-12-02: Phase 1 (Interface, Sketching, Serversuche)

**Ausgangslage:** Abgleich Repo und Notion-Todos, danach Phase 1 für den Tag: Interface am Controller, kollaboratives Sketching wie Tilt Brush, kleine Änderungen.

**Entschieden**
- Sketching als Modul `modul_sketch` in Situs Core: unbeleuchtetes Band mit Querverlauf statt Röhre, jeder darf jeden Strich löschen, Server-Button *Delete all sketches*, Stick nur für die Strichstärke, Speichern erst mit dem Buffer-File.
- Controller-Stab und Interface-Schilder sind Nodes in `xr_player.tscn` und werden im 3D-Editor eingestellt. Bearbeitet wird nur in Situs-Core, nie in der Subtree-Kopie.
- Tasten: X/A = Super Jump (Long-Press), Y/B = neue Farbe. Server: `C` Clear (letzten Frame löschen), `R` Farbvorlage.
- Serversuche: der erste gefundene Server gewinnt, die feste IP ist nur der Rückfall.

**Erreicht:** Mehrere Brillentest-Runden mit je neuer APK (bis 1.261202.10). Doku aktualisiert.

**Danach:** Raum-Menü (`T`, Raum samt Daten verschieben und drehen, APK 1.261202.11) auf dem Server bestätigt.

**Offen:** Test mit mehreren Brillen, Push beider Repos, mehrere Server im LAN (nur Plan), Speichern der Skizzen. Nächste Aufgaben: Raum neu einmessen (physisch, kein Code), Serverauswahl mit letztem Server, Elevator als Variante zum Super Jump (siehe [plan.md](plan.md)).

## 2026-12-09: Serverauswahl

Mehrere Server im LAN: Controller-Interface zeigt alle Server (Name, IP), Y/B lange halten wechselt zum nächsten, die Wahl wird in user://situs_servers.cfg gemerkt. Servername beim Serverstart. PC-Startmenü aufgeräumt (CLIENT, SERVER, SERVER + CLIENT). APK 1.261202.12 exportiert, **auf der Brille und mit zwei Servern noch ungetestet**.

## 2026-12-09: Passthrough, Deckkraft-Rollback, Doku

Passthrough-Test pro Brille (Grip lang): "not supported", weil `XR_HTC_passthrough` im Vendors-Plugin ausgeschaltet war. In der Plugin-Binärdatei den Einstellungsnamen gefunden, `openxr/extensions/htc/passthrough=true` gesetzt (APK .2, auf der Brille noch zu prüfen). Deckkraft auf Höhen- und 2D-Flächen versucht (Alpha-Hash, Blending, `depth_prepass_alpha`, Seiten-Schalter `S`), alles verworfen und zurückgenommen (APK .7), Deckkraft im Farbmenü abgeschaltet. Details und Ideen: ARCHITECTURE.md, Abschnitt Alpha und Transparenz. Versionsschema `1.YYMMDD.N` (N ab 1 je Tag) festgehalten. **Nächster Schritt laut Plan: Interface überarbeiten.** Offen: Test von Serverauswahl und Passthrough auf den Brillen, Notion.
