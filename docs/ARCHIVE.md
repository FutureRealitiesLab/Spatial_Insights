# Archiv: Veraltetes und Erledigtes

Hier steht, was nicht mehr aktuell ist, aber nachvollziehbar bleiben soll. Der aktuelle Stand steht in der [README](../README.md).

## Inhalt

- [Alter Betrachter ohne Situs (SteamVR)](#alter-betrachter-ohne-situs-steamvr)
- [Abgeschlossene Meilensteine](#abgeschlossene-meilensteine)
- [Alte Testergebnisse](#alte-testergebnisse)
- [Verworfene Ideen](#verworfene-ideen)
- [Altes Protokoll-Layout](#altes-protokoll-layout)

## Alter Betrachter ohne Situs (SteamVR)

`godot/main.tscn` mit `orbit_camera.gd` und `xr_rig.gd` war der eigenständige Betrachter vor Situs Core und ist nicht mehr die Startszene. Er bleibt im Repo, auch der `selftest` nutzt ihn.

- Das Projekt startete automatisch in VR, wenn SteamVR lief (OpenXR). Ohne Headset blieb die Desktop-Ansicht mit Orbit-Kamera.
- SteamVR musste als OpenXR-Runtime gesetzt sein.
- Steuerung als Flug ohne Schritte: linker Stick fliegt in Zeigerichtung des linken Controllers, rechter Stick x dreht, rechter Stick y steigt oder sinkt. Controller als kleine Quader. Start 1,5 m vor der Längskante der 4 x 8 m großen Fläche. Parameter an der Node `XRRig` (`fly_speed`, `turn_speed_deg`, `deadzone`).
- Eingaben aus der Standard-Action-Map von Godot, `xr/openxr/enabled` und `xr/shaders/enabled` gesetzt.

## Abgeschlossene Meilensteine

- 2026-10-30: Umbenennung `MatLab_CommTest` in `Spatial_Insights` (Repo, App-Name, `package/unique_name` `org.spatialinsights.viewer`). Alte App `org.matlabcommtest.viewer*` muss auf den Brillen deinstalliert werden.
- 2026-10-30: Server, Brillen, Datenkanal, Ack-Flusskontrolle, Late Join auf Hardware bestätigt. Branch `feature/situs-core` nach `main` gemergt. Stephans Altstand (`godot-stephan/`) nur noch in der Git-Historie.
- Freeze für alle Brillen, Avatar-Paket aus Situs (Kopfkugel, Controller, Schleppe, Boost-Sprung).
- Protokoll v2 mit Spatial Box, Raumrotation `-90`, Serversuche per Broadcast.
- Farbmenü, Rahmen je Ebene, PC-Export mit Startmenü (umgesetzt, Test offen).
- `desktop_main.tscn` entfiel zugunsten des Einzelspielers als zwei Instanzen.
- Messung mit 7 Brillen am Kabel (2026-11-25), zwei Frames in Flight.

## Alte Testergebnisse

**2026-10-30:** APK läuft, Verbindung über die LAN-IP, MATLAB-Daten kommen an, die andere Brille ist sichtbar. Controller als Quader, lineare Schleppe, Körpersprung, Freeze am Server.

**2026-11-11, 3 Brillen, APK 1.261111.01:** Drei Brillen gleichzeitig, Late Join, Raumrotation korrekt. Alle Magics erscheinen, zwei gleichzeitig. Boost-Sprung durch Hinknien und Aufstehen löst aus, Freeze funktioniert. Sprungtaste: das Profil `touch_controller` liefert nur `ax_touch`, `by_touch`, `trigger_click`, `grip_click`, `primary_click`. Mit 7 Brillen über WLAN Paketverlust teils über 12 %.

## Verworfene Ideen

- **Deckkraft auf Höhen- und 2D-Flächen (2026-12-09, APK .3 bis .6):** siehe [ARCHITECTURE.md, Alpha und Transparenz](ARCHITECTURE.md#alpha-und-transparenz). Alpha-Hash, Alpha-Blending, `depth_prepass_alpha` und ein Seiten-Schalter (`S`) wurden gebaut und wieder zurückgenommen (Rollback .7).

- Scheinkugeln (Impostor) für Partikel: gleiche FPS, aber Darstellungsfehler (2026-11-25).
- Gebündeltes Übergeben der Partikelpositionen in GDScript: kein Gewinn.
- Nur Änderungen statt Vollbild senden, einmal senden und zweimal darstellen: bewusst nicht gewollt.
- Vorgefärbte RGBA-Texturen oder Videostreams zu den Brillen.
- Eigene `desktop_main.tscn` für den PC-Einzelspieler.
- Meta Quest: wird nicht mehr unterstützt.

## Altes Protokoll-Layout

Frühere Layouts (Box am Ende, Header ohne Box) werden nicht erkannt. Sender und Empfänger müssen das 44-Byte-Layout aus [MATLAB.md](MATLAB.md#paketformat) nutzen.
