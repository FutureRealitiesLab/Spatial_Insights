# modul_sketch: gemeinsames Zeichnen im Raum

Alle Brillen zeichnen mit dem Trigger in ihrer Spielerfarbe, alle sehen alle Striche. Der Server hält den Bestand (Late Join).

## Bedienung (VR)

| Eingabe | Wirkung |
|---|---|
| Trigger halten | zeichnen (beide Hände) |
| Thumbstick links/rechts | Strichstärke 2 bis 50 mm (Kugel an der Spitze zeigt sie, HUD zeigt mm) |
| Kugel berührt Strich | Strich wird rot, "press grip button for delete" |
| Grip | berührten Strich für alle löschen |
| Server-Button *Delete all sketches* | alle Skizzen löschen |

Mit dem Modul sind Thumbstick-Drehung und -Fliegen (nur Standalone) geparkt.

## Dateien

| Datei | Aufgabe |
|---|---|
| `sketch_manager.gd` | Autoload `SketchManager`: Bestand, Netz (ENet-Kanal 2, reliable), Late Join, Obergrenze, Trefferindex |
| `sketch_tool.gd` | Werkzeug je Controller: Kugel, Zeichnen, Stärke, Löschen |
| `stroke.gd` | Ein Strich als Band, wächst in Blöcken zu 96 Punkten, danach ein Drawcall |
| `sketch_band.gdshader` | Unbeleuchtetes Band zur Kamera gedreht (pro Auge), Querverlauf Mitte hell, Rand dunkel |
| `stroke_codec.gd` | Punkte auf 0,5-mm-Raster, Differenzen als `int16` (6 Byte je Punkt) |

## Netz

`begin(id, color, width, q0)`, `points(id, bytes)` alle 50 ms, `end(id)`, `delete(id)`, `clear`. Die ID enthält die Peer-ID des Zeichners (`peer << 24 | Zähler`), der Server prüft sie. Der eigene Strich erscheint sofort lokal. Obergrenze `situs_core/sketch/max_points` (Standard 80000), darüber fällt der älteste fertige Strich weg.

## Einbinden

Autoload `SketchManager` (`plugin.gd` trägt ihn ein, solange der Ordner existiert, abschaltbar mit `situs_core/modules/modul_sketch=false`). Der XR-Spieler hängt das Werkzeug selbst an beide Controller.

## Test

Der Ablauf Zeichnen, Server, Late Join, Treffertest und Löschen ist headless mit drei Prozessen geprüft (Server, Zeichner, später Beitretender). Die Darstellung auf der Brille ist noch nicht geprüft: Bandbreite des Shaders, Lage der Spitze (`TIP_OFFSET` in `sketch_tool.gd`), Framerate bei vielen Strichen.
