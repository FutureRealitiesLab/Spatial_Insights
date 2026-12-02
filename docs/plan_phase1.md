# Plan Phase 1: Interface, Sketching, Kleinigkeiten

Stand 2026-12-02, **umgesetzt, auf der Brille mit einer Person getestet und nachgebessert (APK 1.261202.11), mit mehreren Brillen noch offen.** Der Rest dieser Datei ist der ursprüngliche Entwurf, die Abschnitte "Entscheidungen" und "Stand" gelten. Code liegt im Repo [Situs-Core](https://github.com/FutureRealitiesLab/Situs-Core) (Sketching als Modul `modules/modul_sketch/`), danach `dist` neu bauen und hier `git subtree pull`. Zurück zu [plan.md](plan.md).

## Reihenfolge

1. Kleinigkeiten und Interface (Situs, etwa 2 bis 3 h), dann auf der Brille prüfen.
2. Sketching (Situs-Modul, etwa 5 bis 7 h), danach Brillentest mit 2 Brillen.
3. `dist` bauen, Subtree in Spatial Insights ziehen, neu exportieren, alle Brillen auf denselben Stand.

## 1. Interface (`player/hand_hud.gd`, `player/xr_player.gd`)

| Änderung | Umsetzung |
|---|---|
| Interface an beiden Controllern identisch | `HandHud` an beide Hände hängen, ein gemeinsamer Eintragsspeicher |
| Text linksbündig | `horizontal_alignment = LEFT` |
| Lage: aus der Längsachse, unter dem Controller | `position` unter den Controller, `billboard` aus, Label entlang der Controller-Achse. Man sieht es erst, wenn man den Controller seitlich dreht. Exportvariablen für Position und Rotation, damit die Lage ohne Neubau auf der Brille einstellbar ist |
| Sprung nur physisch | Taste löst keinen Sprung mehr aus. Der Long-Press (`ax_touch` = X/A, 1,2 s, Balken `#`) schaltet nur noch frei, ausgelöst wird per Hocke und Hochspringen. Setting `jump/requires_activation` bleibt |
| Rote Warnung beim Aktivieren | rote Zeile unten im HUD, solange der Sprung an ist: "WARNING: Super Jump may cause dizziness or fear of heights. Crouch, then jump." (Text anpassbar, auf Deutsch oder Englisch festlegen) |
| Y/B im Interface | Zeile "Y/B: new color" (`by_touch` → `request_random_color` → Server → alle). X/A ist seit 2026-12-02 der Super Jump (getauscht) |
| Kugel-Switch (Fake) | im aktuellen Code nicht vorhanden (entfernt in `af0c86e`), nur alte APKs zeigen ihn |

## 2. Serversuche (`networking/network_manager.gd`)

**Umgesetzt (noch ungetestet, ungecommittet in Situs-Core):** `_finish_search` nimmt den ersten im LAN gefundenen Server, die feste IP gilt nur als Rückfall. Das Schild im Raum zeigt bei aktiver Suche nur "No connection / Searching for server ..." und nicht mehr die feste IP. Optional später die Serverliste in VR.

## 3. Avatar-Ringe doppelseitig (`avatar/variants/avatar_dynamic_cone.gd`)

**Umgesetzt (ungetestet):** `CULL_DISABLED` für alle Ringe in `_apply_ring_colors`.

## 4. Kollaboratives Sketching: Entwurf

### Bedienung

- **Trigger** (jede Hand) zeichnet an der Spitze des Controllers, Strich in der Spielerfarbe.
- **Kugel am Controllerende:** Durchmesser = aktuelle Strichstärke. Thumbstick **links/rechts** ändert sie (etwa 2 mm bis 5 cm, stufenlos, im HUD als Zahl). Der Stick dieser Hand dreht dann nicht mehr (im Co-Located-Betrieb kaum nötig, als Setting abschaltbar).
- **Löschen:** Berührt die Kugel einen Strich, färbt er sich (nur lokal, für diese Person) rot, und an der Kugel erscheint "press grip button for delete". **Grip** löscht den Strich für alle. Zeichnen und Löschen schließen sich nicht aus: beim Zeichnen wird nicht gelöscht.
- Der Trigger startet im Direktmodus ohne Server noch den Standalone-Modus. Das gilt nur ohne Verbindung und stört nicht, sobald verbunden.

### Datenmodell und Netz

- Strich = `{id, owner, color, width, points}`. `id = peer_id << 20 | Zähler`. Punkte in Weltkoordinaten (alle Brillen teilen denselben Raum, die Raumrotation wirkt auf den XR-Ursprung und ist schon in den Koordinaten enthalten).
- **Erfassung:** neuer Punkt, wenn die Spitze mindestens 8 mm vom letzten Punkt entfernt ist. Leichte Glättung gegen Zittern.
- **Übertragung:** eigener reliable-Kanal (ENet Kanal 2), damit Posen (Kanal 0) und die Simulationsdaten (Kanal 1) nicht blockieren. Nachrichten: `stroke_begin(id, farbe, breite, startpunkt)`, `stroke_points(id, bytes)` (alle etwa 50 ms), `stroke_end(id)`, `stroke_delete(id)`. Punkte als Differenzen zum Vorgänger, je Achse `int16` in 0,5 mm, also **6 Byte je Punkt**. Ein Strich mit 500 Punkten sind etwa 3 KB.
- **Wege:** Client → Server → alle anderen. Der Server hält den Bestand (Strichliste) und schickt ihn beim Beitritt (Late Join), in Paketen. Löschen läuft über den Server als Autorität. Eigene Striche zeigt die Brille sofort lokal, ohne auf das Echo zu warten.
- Die Farbe ist die Spielerfarbe zur Zeit des Zeichnens. Ein späterer Farbwechsel (X/A) ändert alte Striche nicht.
- Obergrenzen als Settings (z. B. 600 Striche, 150 000 Punkte). Beim Überschreiten fällt der älteste Strich weg.

### Darstellung (performant)

- **Ein Mesh je Strich**, als Röhre mit 5 Seiten (kein Billboard nötig, von allen Seiten gleich lesbar). Beim Zeichnen wird nur der Schwanz in Blöcken zu 32 Punkten neu gebaut, fertige Blöcke bleiben unverändert. Beim Abschluss wird der Strich zu einem einzigen `ArrayMesh` vereinigt.
- **Material:** ein gemeinsames `StandardMaterial3D` je Spielerfarbe, im Cache. Unbeleuchtet, die Farbe wird um 20 % aufgehellt (entspricht der gewünschten Emission, nur zur besseren Sichtbarkeit). Keine Schatten, keine Beleuchtungseffekte, kein Alpha, damit der Renderer auf der Brille günstig bleibt.
- **Drawcalls:** Ein Strich ein Drawcall. Bei 600 Strichen ist das noch im Rahmen für die Focus Vision. Wird es eng, werden fertige Striche je Spieler zu einem Mesh vereinigt (Treffertest bleibt über die Punktliste, das Löschen baut das Sammelmesh dann neu).
- **Treffertest** (Löschen): Raster mit 10 cm Zellen über alle Punkte, Abstand der Kugelmitte zu den Segmenten, Treffer wenn Abstand ≤ Kugelradius + halbe Strichstärke. Läuft nur für eine Hand, die gerade ihre Kugel zeigt, und nur über die Nachbarzellen.

### Dateien (Situs-Core)

```text
addons/situs_core/modules/modul_sketch/
  README.md
  sketch_manager.gd     Autoload: Bestand, Netz (RPCs), Late Join, Obergrenzen
  sketch_tool.gd        an jeder Hand: Kugel, Zeichnen, Stärke, Löschen
  stroke_mesh.gd        Röhre bauen, Blöcke, Rot-Anzeige
  stroke_codec.gd       Punkte komprimieren und lesen
```

Einträge in `MODULE_AUTOLOADS` (`plugin.gd`), Settings `situs_core/sketch/*` (Stärke min und max, Obergrenzen, Stick-Drehung aus).

### Tests

- Headless: Codec (Roundtrip), Late Join mit Server und Client, Löschen über den Server.
- Brille: zwei Brillen zeichnen gleichzeitig, Beitritt während des Zeichnens, Löschen eines fremden Strichs, Framerate bei 600 Strichen.

### Entscheidungen (2026-12-02)

1. **Material:** beleuchtet (`StandardMaterial3D`), Emission 20 % in der Strichfarbe, keine Schatten. Emission leuchtet nur den Strich selbst auf, andere Objekte werden im Compatibility-Renderer nicht beleuchtet (kein GI). Kosten gering, weil Striche wenige Pixel füllen.
2. **Form:** Röhre mit 4 Seiten und geteilten Eckpunkten (4 Eckpunkte je Punkt). Ein kamerazugewandtes Band wäre mit 2 Eckpunkten je Punkt billiger, bräuchte aber einen eigenen Shader samt Lichtberechnung. Das bleibt eine spätere Optimierung, falls die Brille bei vielen Strichen einbricht. Obergrenze zunächst etwa 80 000 Punkte.
3. **Löschen:** jeder darf jeden Strich löschen. Am Server ein Button *Alle Skizzen löschen*.
4. **Stick:** Der Thumbstick steuert nur die Strichstärke. Drehung und Locomotion über den Stick sind geparkt (später evtl. anders eingebunden). Gezeichnet wird mit beiden Händen.
5. **Speichern:** nicht jetzt, kommt mit dem Buffer-File.

## Stand 2026-12-02 (Abend)

- **Situs-Core committet** (nicht gepusht): HUD, Sprung nur körperlich, Serversuche, Ringe, **`modul_sketch`**.
- **Sketching umgesetzt mit Band statt Röhre:** unbeleuchtetes Band zur Kamera gedreht (pro Auge), Querverlauf Mitte hell und Rand dunkel, damit sich überlagernde Striche trennen. 2 Eckpunkte je Punkt, fertige Striche ein Drawcall. Dokumentation: `modul_sketch/README.md` in Situs-Core.
- **Headless geprüft:** Zeichnen, Verteilen über den Server, Late Join, Treffertest, Löschen. **Nicht geprüft:** Framerate bei vielen Strichen, mehrere Brillen gleichzeitig.
- **Eingebaut:** Autoload `SketchManager` in `godot/project.godot`, Situs per `git subtree pull` aus `dist`, APK mit dem Preset `Vive_LBE`.

### Brillentest 2026-12-02 (eine Brille) und Änderungen danach

- Band, Trennung der Striche, Late Join und "Searching for server" funktionieren.
- **Controller und Interface sind Nodes in `xr_player.tscn`** (Situs Core): `ControllerMesh` (Stab, beide Hände exakt 12° geneigt), `Hud` und `Warning` je Hand. Lage und Text stellt man im 3D-Editor ein, nur dort, nicht in der Kopie im Subtree. Die Spitze des Zeichenwerkzeugs liest den Stab von dort.
- **Kugel** (Strichstärke) sitzt mit der Mitte Radius plus 1 cm vor dem Stabende und wandert mit der Stärke mit. Das Löschen prüft den Stab entlang seiner Länge (6 Messpunkte), nicht die Kugel.
- **Tasten:** X/A = Super Jump (Long-Press), Y/B = neue Farbe, Trigger = zeichnen, Grip = Strich löschen, Stick links/rechts = Strichstärke (auch während des Zeichnens).
- **Server:** Shortcuts `F` Freeze, `B` Boxen, `C` Clear (aktuellen letzten Frame bei allen löschen), `R` Farbvorlage, `M` Farbmenü, Button *Delete all sketches*.
- **Codec:** 7 Byte je Punkt (3 x `int16` plus Strichstärke als `uint8` in 0,25 mm).

## Später: mehrere Server im LAN

- Der Server meldet beim Discovery einen Namen (`project`/`name` steht schon im Antwortpaket). Ein Treffer: automatisch verbinden.
- Mehrere Treffer: Liste im Raum (Name, IP), Auswahl mit dem Controllerstrahl, letzte Wahl merken und beim nächsten Start bevorzugen.
- Alternative ohne Menü: feste Server-ID je Raum in den Settings (`situs_core/network/server_name`), die Brille verbindet nur mit diesem Namen.
