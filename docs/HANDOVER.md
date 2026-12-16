# Übergabe: Stand, Arbeitsweise, Einrichtung

Für einen neuen Rechner oder einen neuen KI-Chat. Zuerst diese Datei lesen, dann [README](../README.md), [plan.md](plan.md) und [plan_phase1.md](plan_phase1.md). Stand 2026-12-11, letzte APK `1.261209.8`.

## Inhalt

- [Worum es geht](#worum-es-geht)
- [Repos und Orte](#repos-und-orte)
- [Neuer Rechner in 10 Schritten](#neuer-rechner-in-10-schritten)
- [Arbeitsweise (wichtig)](#arbeitsweise-wichtig)
- [Build und APK](#build-und-apk)
- [Signierschlüssel](#signierschlüssel)
- [Stolperstellen](#stolperstellen)
- [Was fertig ist](#was-fertig-ist)
- [Was offen ist](#was-offen-ist)
- [Hinweise für den KI-Chat](#hinweise-für-den-ki-chat)

## Worum es geht

**Spatial Insights** ist ein universelles Werkzeug, um Daten gemeinsam im Raum zu zeigen, auf bis zu 8 VR-Brillen (HTC Vive Focus Vision). Eine Quelle sendet typisierte Frames (Magics) per UDP an einen Server-PC (Godot 4.7), der Server verteilt per ENet an die Brillen. Anwendungsszenarien bisher: Simulationen aus MATLAB und Neuronen aus dem MICrONS-Datensatz (Python, `tools/microns`), siehe README. Zusätzlich gibt es gemeinsames Zeichnen, einen Super Jump und ein Interface an den Controllern. Projektleitung Prof. Pablo Dornhege, HTW Berlin. Workshop am **13.01.2027**, Raum h006.

## Repos und Orte

| Was | Wo |
|---|---|
| Dieses Repo (Anwendung) | `github.com/FutureRealitiesLab/Spatial_Insights` |
| Situs Core (Plugin: Netz, Spieler, Avatare, Module) | `github.com/FutureRealitiesLab/Situs-Core`, in diesem Repo als **git subtree** unter `godot/addons/situs_core` |
| MATLAB-Code (`udp/`, Demos) | **nicht im Repo**, HTW-Cloud: *Spatial Insights / Simulation VR Workshop / vr-session-2026-11-25 / matlab-udp* |
| Projektseite, Todos | Notion, Seite *Spatial Insights* (mit Unterseiten *PC features*, *SITUS_CORE_REFACTOR_PLAN*, *HTC Vive Focus LBE VO with Marker-Based Location Sharing*) |
| Geplant, nicht gebaut | Marker-Ausrichtung: `docs/plan_marker_ausrichtung.md` im Situs-Repo |

Beide Repos liegen nebeneinander, z. B. `Documents\GitHub\Spatial_Insights` und `Documents\GitHub\Situs-Core`.

**Branches** (Stand 2026-12-11):

| Branch | Inhalt |
|---|---|
| `main` | Stand der Anwendung, daraus werden die APKs gebaut |
| `neuron` | ausführlicher Verlauf des Neuronen-Prototyps. Am 2026-12-16 per Squash-Merge in `main` übernommen, kann bleiben oder gelöscht werden. Weiterarbeit in `main` |
| `claude/admiring-maxwell-khfx2g` | alter Name von `neuron`, vollständig enthalten, kann gelöscht werden |
| `claude/festive-thompson-fy4md0` | veraltet (1.11., alte Git-Historie, altes MATLAB-Protokoll), kann gelöscht werden |

`tools/microns/venv/` und die mit `start_neurons.bat` erzeugten Daten (`*.npz`, `*.npy`, `*.ogv`, ...) liegen nur lokal, die oberste `.gitignore` schließt sie aus. Nicht committen. Zum Weitergeben an einen anderen Rechner: HTW-Cloud (siehe `docs/NEURONS.md`).

## Neuer Rechner in 10 Schritten

1. Godot **4.7.2** (Standard, nicht .NET) laden, einmal starten und schließen.
2. Git installieren. Identität setzen: `git config --global user.name "..."` und `user.email` (das `git subtree pull` verlangt sie).
3. Beide Repos klonen (siehe Tabelle).
4. `powershell -ExecutionPolicy Bypass -File tools\setup_android.ps1` im Spatial-Ordner (Godot geschlossen). Das richtet JDK, Android-SDK, Export-Vorlagen, Build-Vorlage, OpenXR-Vendors-Plugin, den **gemeinsamen Debug-Keystore** und die Editor-Einstellungen ein. Details: [INSTALL.md](INSTALL.md).
5. Godot starten, `godot/` importieren.
6. Server-IP prüfen: *Project Settings → Situs Core → Network → Server Ip* (nur Rückfall, die Brillen finden den Server per Broadcast).
7. Firewall am Server-PC: UDP 7777, 7778, 4242 ([INSTALL.md](INSTALL.md)).
8. MATLAB: `udp/` aus der HTW-Cloud in den Pfad.
9. Test: F5, *Als Server starten*, in MATLAB `udpTest`.
10. Brille: Entwicklermodus, `adb devices`, APK exportieren und installieren (nächster Abschnitt).

## Arbeitsweise (wichtig)

- **Code und Szenen von Situs Core nur im Situs-Core-Repo ändern**, nie in `godot/addons/situs_core` hier. Ein `git subtree pull` überschreibt diese Kopie. Das gilt auch für `xr_player.tscn` (Controller, Interface-Schilder): im Situs-Repo im 3D-Editor bearbeiten.
- **Ablauf einer Änderung an Situs:**
  1. In `Situs-Core` ändern und committen.
  2. `dist` neu bauen: `git branch -D dist` und `git subtree split --prefix=addons/situs_core -b dist`.
  3. In Spatial: Arbeitsbaum sauber (Rauschdateien `godot/icon.svg.import` und `godot/project.godot` vorher `git stash`), dann `git subtree pull --prefix=godot/addons/situs_core ../Situs-Core dist --squash -m "..."`, danach `git stash pop`.
  4. Version erhöhen (unten), committen, APK exportieren.
- **Projektspezifisches** (Simulation, Relay, Server-Shortcuts, Raum-Menü, Farben) liegt direkt in `godot/` und wird hier geändert.
- **Version:** nur an einer Stelle, `godot/project.godot`, `application/config/version` (im Editor: *Projekt → Projekteinstellungen → Application → Config → Version*). `version/name` im Export-Preset `Vive_LBE` bleibt leer, dann nimmt der Export diese Nummer. Die App zeigt sie im Titel des Startbildschirms und in VR 5 s mittig nach dem Start (`godot/app_shell.gd`). Schema `1.YYMMDD.N` (Datum des Exporttags, dann die Tagesnummer: der erste Export eines Tages ist `.1`, danach hochzählen; neuer Tag = neues Datum, Zähler zurück auf 1, z. B. `1.261209.1`). Das Datum immer auf heute setzen, nicht nur die Nummer erhöhen. Bei jeder neuen APK erhöhen und dieselbe Nummer in README, CHANGELOG nennen.
- **Sprache:** Doku und Kommentare auf Deutsch, UI-Texte der Brille auf Englisch. Keine Gedankenstriche (Em-Dashes) schreiben.
- **Commits:** lokal committen, **erst auf Zuruf pushen**. Commit-Nachricht endet mit der Zeile `Co-Authored-By: Claude ...` wenn Claude schreibt.
- **Brillentest:** nach jeder Änderung neue APK, alle Brillen müssen denselben Stand haben (RPC-Signaturen ändern sich).

## Build und APK

```powershell
$env:JAVA_HOME = "C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot"   # Pfad des Rechners
& "$HOME\Desktop\Godot_v4.7.2-stable_win64.exe" --headless --path godot --export-debug "Vive_LBE" build/spatial_insights_lbe.apk
adb install -r godot/build/spatial_insights_lbe.apk
```

- Ausgabe: `godot/build/` (nicht im Repo). Der Ordner `godot/build` muss existieren.
- Vor einem Export ohne Editor muss `export/android/java_sdk_path` in `%APPDATA%\Godot\editor_settings-4.7.tres` gesetzt sein (das Setup-Skript trägt ihn ein, Godot leert ihn manchmal).
- Tests ohne Brille: `Godot --headless --path godot --import` (Parsefehler), `Godot --headless --path godot --script res://selftest.gd` (Empfänger und alle Magics, Ausgabe `selftest: OK`).
- PC-Export: `--export-release "PC" build/spatial_insights_pc.exe`.

## Signierschlüssel

Eine APK lässt sich per `adb install -r` nur überinstallieren, wenn sie mit **demselben Schlüssel** signiert ist. Jeder Rechner erzeugte früher seinen eigenen Debug-Schlüssel, deshalb schlug das Update von einem anderen Rechner fehl (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).

Lösung: Der Debug-Keystore liegt im Repo unter `tools/debug.keystore` (Alias `androiddebugkey`, Passwort `android`). `setup_android.ps1` kopiert ihn nach `%APPDATA%\Godot\keystores\debug.keystore` und trägt ihn in die Editor-Einstellungen ein. Es ist ein reiner Debug-Schlüssel, kein Geheimnis. Für eine Veröffentlichung im Store wäre ein eigener Release-Schlüssel nötig, der nicht ins Repo gehört.

Hat eine Brille bereits eine APK mit einem anderen Schlüssel: einmalig `adb uninstall org.spatialinsights.viewer.lbe`, dann installieren.

## Stolperstellen

- Leerer Java-Pfad in den Editor-Einstellungen: Export bricht ab. Pfad neu setzen.
- `godot/icon.svg.import` und `godot/project.godot` zeigen oft Änderungen durch den Editor (Zeilenenden, Rauschen). Nicht committen, vor einem Subtree-Pull stashen.
- Zeilenenden: Git meldet LF/CRLF-Warnungen, harmlos.
- Passthrough braucht in `godot/project.godot` die Zeile `openxr/extensions/htc/passthrough=true` (Abschnitt `[xr]`), sonst meldet die Brille "not supported". Beim Bearbeiten von `export_presets.cfg` mit PowerShell `Set-Content -Encoding utf8` entsteht ein BOM, danach entfernen.
- Szene im falschen Repo bearbeitet: wird beim Pull überschrieben. Vorher die Werte nach Situs übernehmen.
- Das Skript `setup_android.ps1` gibt es in beiden Repos. Die Spatial-Fassung ist die neuere (gemeinsamer Keystore).
- Für den Direktmodus und PC-Solo gelten andere Rollen in `SimulationRelay` (Server, Client, Direct).

## Was fertig ist

Datenweg MATLAB → Server → Brillen (Protokoll v2, Spatial Box, 2 Frames in Flight, zstd, Late Join), Freeze, Clear, Farbmenü, Raum-Menü, Rahmen je Ebene, Serversuche per Broadcast (dauerhaft), Serverauswahl in VR (Y/B lang, gemerkter Server, Servername), Passthrough pro Brille (Grip lang, ungetestet), aufgeräumtes PC-Startmenü (CLIENT, SERVER, SERVER + CLIENT), Avatare, Super Jump nur nach Freischalten (X/A halten) mit roter Warnung, Controller-Interface als Szene, Farbwechsel auf Y/B, kollaboratives Sketching, PC-Versionen (umgesetzt, nicht getestet). Funktionsbeschreibung: [VIEWER.md](VIEWER.md), Aufbau: [ARCHITECTURE.md](ARCHITECTURE.md).

## Was offen ist

Aktuelle Liste: [plan.md](plan.md). Kurz: **Interface überarbeiten (nächster Schritt)**, Test von Serverauswahl und Passthrough auf den Brillen (APK 1.261209.7), Elevator als Variante zum Super Jump, Test mit mehreren Brillen (Sketching, Serversuche, Clear), Messung mit 8 Brillen, Buffer-File, Simulationskörper greifen, MATLAB-Ordner ins Repo, Tags `v1.0.0` und `v1.1.0`. Das physische Einmessen des Raums ist eine Aufgabe ohne Code. Die Deckkraft (Alpha) auf Flächen ist zurückgestellt, Versuche und Ideen in ARCHITECTURE.md (Abschnitt Alpha und Transparenz).

## Hinweise für den KI-Chat

- Zuerst lesen: diese Datei, README, `plan.md`, `plan_phase1.md`, `VIEWER.md`, bei Situs-Themen die README und `docs/plan.md` im Situs-Repo.
- Vor einer Änderung klären, in welchem Repo sie liegt (Tabelle oben und Arbeitsweise).
- Nicht pushen, nicht löschen, nichts Äußeres tun ohne ausdrückliche Anweisung.
- Der Verlauf der Arbeit steht in `docs/ai-chat-log.md` (beide Repos) und im [CHANGELOG](../CHANGELOG.md).
