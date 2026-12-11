# UDP-Empfang in einem eigenen Thread (Vorschlag)

Stand 2026-12-11. Noch nicht umgesetzt, Aufgabe in [plan.md](plan.md#datenverteilung). Zurück zur [README](../README.md).

## Inhalt

- [Kurz](#kurz)
- [Problem](#problem)
- [Ursache](#ursache)
- [Lösung](#lösung)
- [Was das löst und was nicht](#was-das-löst-und-was-nicht)
- [Vorteile des bisherigen Wegs](#vorteile-des-bisherigen-wegs)
- [Risiken bei der Umsetzung](#risiken-bei-der-umsetzung)
- [Andere Wege](#andere-wege)
- [Messen vorher und nachher](#messen-vorher-und-nachher)

## Kurz

`udp_receiver.gd` liest den UDP-Socket einmal pro gerendertem Bild. Dazwischen puffert nur das Betriebssystem, und dessen Puffer fasst wenige große Pakete. Kommt zwischen zwei Bildern mehr an, gehen Pakete verloren, und das ganze Frame fehlt. Ein eigener Thread, der den Socket ständig leert, beseitigt diese Abhängigkeit von der Bildrate.

## Problem

Aufgefallen beim Neuronen-Prototyp (Branch `claude/admiring-maxwell-khfx2g`, [NEURONS.md](NEURONS.md)): Ein Mesh von 24 MB und ein Film von 16 MB kamen in Godot nicht vollständig an.

| Messung (2026-12-10, Linux, Software-Rendering) | Bildrate | Pakete pro Sekunde angekommen | Ergebnis |
|---|---|---|---|
| Godot ohne Grafik (`--headless`) | mehrere hundert | alle | alles vollständig |
| Godot mit 1 Million Dreiecken in Software | etwa 8 | 10 bis 20 | 16-MB-Film nach 150 s noch unvollständig (234 von 256 Paketen) |

Der Sender schickte Pakete à 65 KB alle 2 ms. Angekommen sind nur etwa zwei bis drei Pakete pro gerendertem Bild.

Betroffen sind nicht nur die Neuronen. Jeder Frame, der aus vielen Paketen besteht, kann es treffen:

- große Felder aus MATLAB, z. B. ein Volumen `S3v` mit 128³ Werten = 2 MB = 32 Pakete pro Frame,
- ein Server, der kurz länger für ein Bild braucht (Laden, Garbage, viele Clients),
- der Direktmodus, in dem die Brille selbst empfängt und gleichzeitig rendert.

Sichtbar wird es als Zähler `Dropped` im Overlay (`F3`) und als niedrigere Frames/s, als MATLAB sendet. Auf der echten Hardware ist das noch nicht gemessen.

## Ursache

1. `udp_receiver.gd` ruft in `_process()` `get_available_packet_count()` und `get_packet()` auf. Das passiert einmal pro Bild, also bei 60 Bildern pro Sekunde alle 16 ms, bei 8 alle 125 ms.
2. Zwischen zwei Aufrufen liegen die Pakete im Empfangspuffer des Betriebssystems (`SO_RCVBUF`). Unter Linux ist er standardmäßig etwa 208 KB groß (`net.core.rmem_default`), das sind drei volle Pakete. Unter Windows ist er je nach Version klein oder wird dynamisch angepasst (nicht gemessen).
3. Der Parameter `recv_buffer_size` von `PacketPeerUDP.bind()` (bei uns 4 MB) setzt, soweit ich den Godot-Quellcode verstehe, nur Godots eigenen Ringpuffer. In diesen wird erst beim nächsten Abfragen kopiert. Den Puffer des Betriebssystems vergrößert er nicht, und Godot bietet dafür keine Einstellung.
4. Ist der Puffer des Betriebssystems voll, verwirft es neue Pakete stillschweigend. Fehlt ein Paket eines Frames, wird das Frame nie fertig und vom nächsten ersetzt.

## Lösung

Ein Thread im Empfänger liest den Socket ständig und legt die Pakete in eine Warteschlange. Der Hauptthread verarbeitet sie wie bisher in `_process()`.

```text
Thread (dauernd)                          Hauptthread (einmal pro Bild)
  solange laufen:                           Mutex sperren
    solange Pakete da:                      Warteschlange übernehmen
      get_packet()                          Mutex freigeben
      Mutex sperren, anhängen, freigeben    handle_packet() je Paket (wie heute)
    OS.delay_usec(500)                      fertiges Frame ausgeben (wie heute)
```

- **Nur der Thread fasst den Socket an**, der Hauptthread nur die Warteschlange. Das vermeidet gleichzeitigen Zugriff auf `PacketPeerUDP`.
- **Abfragen mit kurzer Pause** (`OS.delay_usec(500)`, also 2000-mal pro Sekunde) statt blockierendem `wait()`. Damit lässt sich der Thread sauber beenden. Die Last ist gering.
- **Obergrenze der Warteschlange** (z. B. 4000 Pakete, etwa 260 MB im schlimmsten Fall, besser nach Bytes begrenzen). Ist sie voll, werden die ältesten verworfen, wie heute "latest wins".
- **Zusammenbau, Session und Statistik bleiben im Hauptthread.** Die Änderung ist klein und betrifft nur `udp_receiver.gd`.
- **Beenden:** in `_exit_tree()` ein Flag setzen, `wait_to_finish()`, dann Socket schließen.

## Was das löst und was nicht

| Frage | Antwort |
|---|---|
| Löst es den Paketverlust? | Ja, solange der Thread schneller liest, als Pakete ankommen. Das ist weitgehend unabhängig von der Bildrate. Verluste im Netz selbst (WLAN, voller Switch) bleiben. |
| Verbessert es die Render-Performance? | Nein. Die Bildrate bleibt gleich, der Hauptthread spart nur das Lesen des Sockets (sehr wenig). |
| Verbessert es die Datenrate? | Ja, bei großen Frames: Mehr Frames kommen vollständig an, `Dropped` sinkt, Frames/s nähern sich der Senderate. |
| Verringert es die Latenz? | Kaum. Ein Frame wird weiterhin erst im nächsten Bild angezeigt. |
| Braucht der Sender dann keine Bremse mehr? | Bei großen einmaligen Dateien ist eine Bremse trotzdem sinnvoll (Netz, WLAN). Bei MATLAB-Frames normaler Größe nicht. |

## Vorteile des bisherigen Wegs

- **Einfach:** ein Thread, keine Sperren, keine Wettläufe, leicht zu debuggen.
- **Automatische Lastbegrenzung:** Ist Godot überlastet, gehen Pakete verloren, und alte Frames verschwinden von selbst. Es staut sich nichts auf, die Latenz bleibt klein. Mit Thread muss man diese Grenze selbst einbauen.
- **Reicht für die bisherigen Demos:** Die MATLAB-Demos senden meist kleine Frames (wenige Pakete), dafür ist der Puffer groß genug. Die Messung mit 7 Brillen lief so.
- **Überall gleich:** Desktop, Android, Editor, Headless-Test verhalten sich gleich.

## Risiken bei der Umsetzung

- **Gleichzeitiger Zugriff:** Greift der Hauptthread doch auf den Socket oder auf gemeinsame Zähler zu, gibt es seltene, schwer reproduzierbare Fehler. Gegenmittel: klare Trennung (siehe oben), Zähler nur im Hauptthread.
- **Speicher:** Ohne Obergrenze wächst die Warteschlange, wenn der Hauptthread hängt (z. B. beim Laden einer Szene). Gegenmittel: Obergrenze nach Bytes.
- **Beenden und Neustart:** Szenenwechsel, Wechsel in den Direktmodus (`SimulationRelay._set_direct`) und Beenden müssen den Thread zuverlässig stoppen, sonst hängt der Port (Godot meldet beim nächsten `bind` "Port belegt"). Gegenmittel: Thread in `_exit_tree()` beenden und testen.
- **Mehr Arbeit im Hauptthread bei Überlast:** Kommen mehr Frames vollständig an, muss der Hauptthread mehr zusammensetzen. Heute verwirft das Betriebssystem diese Arbeit. Bei sehr hohen Raten kann das die Bildrate senken. Gegenmittel: Pakete älterer Frames schon im Thread verwerfen (Frame-ID vergleichen), oder Zusammenbau in den Thread verlegen (mehr Änderung).
- **Android:** Threads laufen dort, Energiesparen kann sie drosseln. Auf der Brille testen.
- **`selftest.gd`** speist Pakete direkt über `handle_packet()` ein und bleibt davon unberührt. Ein Test für den Thread selbst fehlt.

## Andere Wege

| Weg | Bewertung |
|---|---|
| Puffer des Betriebssystems vergrößern (`SO_RCVBUF`) | Wirksam und einfach, aber Godot bietet es nicht an. Ginge nur per GDExtension oder Engine-Änderung, unter Linux zusätzlich nur bis `net.core.rmem_max`. |
| Sender bremsen | Im Neuronen-Prototyp so gelöst (`send_neurons.py --pace`, 10 ms je Paket). Hilft, verschiebt das Problem aber zum Sender und begrenzt die Rate. |
| Kleinere Frames | Für MATLAB oft möglich (Auflösung), für Dateien nicht. |
| Große Dateien per HTTP statt UDP | Für einmalige Dateien (Meshes, Filme) der bessere Weg, im Neuronen-Prototyp geplant. Für den laufenden Strom aus MATLAB nicht geeignet. |

## Messen vorher und nachher

1. Server-PC, MATLAB auf demselben Rechner, Overlay `F3`.
2. `S3v0` mit 128³ und 160³ bei 20 Hz senden, je 60 s.
3. Notieren: Frames/s am Server, `Dropped`, Bildrate des Servers.
4. Dasselbe mit künstlich langsamem Server (z. B. `Engine.max_fps = 20`).
5. Danach mit Thread wiederholen. Ziel: `Dropped` nahe 0 und Frames/s gleich der Senderate, Bildrate unverändert.
