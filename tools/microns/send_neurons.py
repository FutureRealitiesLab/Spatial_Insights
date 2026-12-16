"""Neuronen (aus fetch_meshes.py) und ihre Aktivitaet an Spatial Insights senden.

Das Mesh geht als N3m0, die Aktivitaet als N3a0. Die Brillen spielen die Zeitreihe
selbst ab (Server: P Abspielen/Pause, [ und ] 10 s zurueck/vor).

Aktivitaet:
  --activity traces.npy   Matrix [T x N] in der Reihenfolge der Neuronen in der .npz
                          (z. B. Calcium dF/F). Wird je Neuron auf 0..1 normiert
                          (1. bis 99,5. Perzentil).
  --test-signal           synthetisches Testsignal (zufaellige Calcium-artige Ausschlaege),
                          nur zum Pruefen der Darstellung, keine Messdaten.

Film: --video stimulus.ogv (aus fetch_calcium.py video) zeigt auf einer Leinwand, was
die Maus sah, synchron zur Aktivitaet. Die Leinwand liegt in --screen-box (Standard:
hinten im Raum, 3,2 x 1,8 m, Blick in Richtung +y).

Lage im Raum: Die Hirnoberflaeche ist oben (MICrONS-y zeigt in die Tiefe). Die Neuronen
fuellen die Box, ohne Verzerrung. --scale setzt stattdessen Meter pro Mikrometer.

Beispiel:
  python send_neurons.py neurons.npz --test-signal --address 127.0.0.1

Mesh und Film (je 10 bis 25 MB) gehen standardmaessig per HTTP: Das Skript startet einen
kleinen HTTP-Server (Port 8765) und schickt ueber UDP nur kurze Verweise. Server und Brillen
laden die Dateien selbst und behalten sie im Cache (user://asset_cache), beim naechsten Start
wird nichts mehr geladen. Die Firewall dieses Rechners muss TCP 8765 eingehend erlauben.
Mit --transfer udp geht alles per UDP (gebremst mit --pace, Wiederholung fuellt Luecken).
Das Skript sendet alle --repeat Sekunden erneut (fuer spaeter gestartete Empfaenger) und muss
laufen bleiben, solange Brillen laden.
"""

import argparse
import json
import os
import sys
import time

import numpy as np

from si_udp import AssetServer, Sender, lan_address, mesh_payload


def to_room(verts_um: np.ndarray, box: list[float], scale: float, margin: float = 0.05, extra=(),
            zoom: float = 1.0, center_um=None):
    """MICrONS (x, y nach unten, z) -> Raum (x, y, z nach oben), in die Box eingepasst.
    `extra`: weitere Punktmengen in um (z. B. Synapsen), mit derselben Abbildung.
    `zoom`: Faktor auf den eingepassten Massstab (> 1: groesser, ragt ueber die Box hinaus).
    `center_um`: dieser Punkt kommt in die Boxmitte (z. B. Mitte der Zellkoerper), sonst die
    Mitte des Umrisses."""
    def turn(q):
        return np.stack([q[:, 0], q[:, 2], -q[:, 1]], axis=1).astype(np.float64)
    p = turn(verts_um)
    lo, hi = p.min(0), p.max(0)
    size = np.array([box[1] - box[0], box[3] - box[2], box[5] - box[4]])
    if scale <= 0:
        scale = (1.0 - 2 * margin) * float(np.min(size / np.maximum(hi - lo, 1e-9))) * zoom
    center_box = np.array([(box[0] + box[1]) / 2, (box[2] + box[3]) / 2, (box[4] + box[5]) / 2])
    center = (lo + hi) / 2 if center_um is None else turn(np.atleast_2d(center_um))[0]
    out = [((turn(q) - center) * scale + center_box).astype(np.float32) for q in extra]
    return ((p - center) * scale + center_box).astype(np.float32), scale, *out


def normalize(traces: np.ndarray) -> np.ndarray:
    lo = np.percentile(traces, 1.0, axis=0)
    hi = np.percentile(traces, 99.5, axis=0)
    return np.clip((traces - lo) / np.maximum(hi - lo, 1e-9), 0.0, 1.0)


def test_signal(n: int, seconds: float, fps: float, seed: int = 1) -> np.ndarray:
    """Zufaellige Ausschlaege mit schnellem Anstieg und Abklingen (~1 s), kein Messsignal."""
    rng = np.random.default_rng(seed)
    t = int(seconds * fps)
    spikes = rng.random((t, n)) < (0.08 / fps)   # ca. 0,08 Ereignisse pro Sekunde und Neuron
    # gemeinsame Ereignisse, damit Gruppen zusammen aufleuchten
    for start in rng.integers(0, t, size=int(seconds / 8)):
        spikes[start, rng.random(n) < 0.3] = True
    kernel_t = np.arange(int(4 * fps)) / fps
    kernel = (1 - np.exp(-kernel_t / 0.1)) * np.exp(-kernel_t / 0.9)
    out = np.zeros((t, n), np.float32)
    for i in range(n):
        out[:, i] = np.convolve(spikes[:, i].astype(np.float32), kernel)[:t]
    return np.clip(out / max(kernel.max(), 1e-9) * 0.8, 0.0, 1.0)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("npz", help="Ausgabe von fetch_meshes.py")
    ap.add_argument("--address", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=4242)
    ap.add_argument("--box", type=float, nargs=6, default=[0, 8, 0, 4, 0, 3],
                    metavar=("XMIN", "XMAX", "YMIN", "YMAX", "ZMIN", "ZMAX"))
    ap.add_argument("--scale", type=float, default=0.0, help="Meter pro Mikrometer (0 = einpassen)")
    ap.add_argument("--zoom", type=float, default=2.0,
                    help="Faktor auf den eingepassten Massstab; die Mitte der Zellkoerper liegt in der "
                         "Boxmitte, lange Fortsaetze ragen bei > 1 ueber die Box hinaus (1 = alles passt)")
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--activity", help=".npy [T x N]")
    src.add_argument("--test-signal", action="store_true")
    ap.add_argument("--video", help=".ogv (Theora), laeuft synchron zur Aktivitaet")
    ap.add_argument("--synapses", help="synapses.npz (fetch_calcium.py synapses): Kugeln, die mit der "
                                       "sendenden Zelle aufleuchten")
    ap.add_argument("--synapse-radius-mm", type=int, default=12, help="Kugelradius der Synapsen in mm (geht im Magic N3s mit)")
    ap.add_argument("--screen-box", type=float, nargs=6, default=[2.4, 5.6, 3.9, 3.95, 1.0, 2.8],
                    metavar=("XMIN", "XMAX", "YMIN", "YMAX", "ZMIN", "ZMAX"),
                    help="Leinwand: x und z spannen das Bild auf, y ist die Lage")
    ap.add_argument("--fps", type=float, default=0.0,
                    help="Zeitschritte pro Sekunde der Aktivitaet (Standard: aus traces.json neben "
                         "--activity, sonst 6.3)")
    ap.add_argument("--seconds", type=float, default=120.0, help="Laenge des Testsignals")
    ap.add_argument("--transfer", choices=["http", "udp"], default="http",
                    help="Mesh und Film: http (Empfaenger laden selbst, mit Cache) oder udp (alt)")
    ap.add_argument("--http-port", type=int, default=8765, help="TCP-Port des HTTP-Servers")
    ap.add_argument("--http-host", default="",
                    help="Adresse dieses Rechners fuer die Brillen (Standard: automatisch im LAN)")
    ap.add_argument("--pace", type=float, default=0.01,
                    help="Pause je UDP-Paket in s (langsamer bei langsamem Empfaenger)")
    ap.add_argument("--repeat", type=float, default=10.0,
                    help="alle so viele Sekunden erneut senden (gegen verlorene Pakete und fuer "
                         "spaeter gestartete Empfaenger), 0 = einmal. Beenden mit Strg+C")
    args = ap.parse_args()

    d = np.load(args.npz)
    if (int(d["mesh_version"]) if "mesh_version" in d else 1) < 2:
        print(f"Hinweis: {args.npz} hat die alte, dichtere Aufloesung. Fuer die neue: Datei loeschen "
              f"und start_neurons.bat neu starten (holt nur die Meshes neu).", file=sys.stderr)
    counts = d["vert_count"]
    n = len(counts)
    neuron = np.repeat(np.arange(n, dtype=np.float32), counts)
    offsets = np.concatenate([[0], np.cumsum(counts)[:-1]])
    faces = d["faces"].astype(np.int64)
    faces += np.repeat(offsets, d["face_count"])[:, None]
    syn = None
    if args.synapses:
        syn = np.load(args.synapses)
        if list(syn["nucleus"]) != list(d["nucleus"]):
            sys.exit(f"{args.synapses} passt nicht zu {args.npz} (andere Neuronen). Neu erzeugen.")
    points, scale, *syn_pos = to_room(d["verts_um"], args.box, args.scale, zoom=args.zoom,
                                     center_um=np.median(d["soma_um"], axis=0) if args.zoom != 1.0 else None,
                                     extra=[syn["pos_um"]] if syn is not None else [])

    if args.fps <= 0:
        meta = os.path.splitext(args.activity or "")[0] + ".json"
        args.fps = float(json.load(open(meta, encoding="utf-8"))["fps"]) if os.path.exists(meta) else 6.3
    if args.activity:
        traces = np.load(args.activity).astype(np.float32)
        if traces.ndim != 2 or traces.shape[1] != n:
            sys.exit(f"Aktivitaet hat Form {traces.shape}, erwartet [T x {n}]")
        values = normalize(traces)
    else:
        print("Achtung: synthetisches Testsignal, keine Messdaten.", file=sys.stderr)
        values = test_signal(n, args.seconds, args.fps)

    video = None
    if args.video:
        video = (open(args.video, "rb").read(), *video_size(args.video))
        print(f"Film {args.video}: {len(video[0]) / 1e6:.1f} MB, {video[1]} x {video[2]}", file=sys.stderr)
    snd = Sender(args.address, args.port, args.box, pace_s=args.pace)
    assets = None
    if args.transfer == "http":
        host = args.http_host or lan_address(args.address)
        assets = AssetServer(args.http_port, host)
        print(f"HTTP-Server: http://{host}:{assets.port}/ (Firewall: TCP {assets.port} eingehend erlauben)",
              file=sys.stderr)
        if host.startswith("127."):
            print("Achtung: keine LAN-Adresse gefunden, Brillen erreichen 127.0.0.1 nicht. --http-host setzen.",
                  file=sys.stderr)
    if syn is not None:
        print(f"{len(syn['pre'])} Synapsen zwischen den Neuronen", file=sys.stderr)
    print(f"{n} Neuronen, {len(points)} Punkte, {len(faces)} Dreiecke, Massstab {scale * 1000:.2f} mm/um, "
          f"Aktivitaet {values.shape[0]} Schritte bei {args.fps:.2f} Hz", file=sys.stderr)
    try:
        synapses = (syn_pos[0], syn["pre"], syn["post"]) if syn is not None else None
        loop(snd, assets, args, points, d["normals"], neuron, faces, n, values, video, synapses)
    except KeyboardInterrupt:
        pass


def video_size(path: str) -> tuple[int, int]:
    """Breite und Hoehe aus dem Theora-Kopf (erste Ogg-Seite)."""
    head = open(path, "rb").read(4096)
    i = head.find(b"\x80theora")
    if i < 0:
        sys.exit(f"{path} ist kein Theora-Video (.ogv).")
    w = int.from_bytes(head[i + 14:i + 17], "big")   # Bildbreite (Pixel)
    h = int.from_bytes(head[i + 17:i + 20], "big")
    return w, h


def loop(snd, assets, args, points, normals, neuron, faces, n, values, video, synapses=None) -> None:
    refs = []
    if assets is not None:
        # Grosse Daten einmal ablegen; ueber UDP gehen nur kurze Verweise.
        dims, mesh = mesh_payload(points, normals, neuron, faces, n)
        mesh_url = assets.add(mesh)
        refs.append(lambda: snd.send_ref("N3m0", mesh_url, mesh, dims, frame_id=1))
        if video:
            url = assets.add(video[0])
            refs.append(lambda: snd.send_video_ref(0, url, video[0], video[1], video[2], args.screen_box,
                                                   frame_id=1))
    while True:
        t = time.time()
        # Kleine Frames zuerst: Waehrend Godot danach das grosse Mesh aufbaut, liest es kein UDP,
        # und was dann ankommt, geht verloren (bis zur naechsten Wiederholung).
        snd.send_activity(0, values, args.fps, frame_id=1)
        if synapses is not None:
            snd.send_synapses(0, *synapses, n, args.synapse_radius_mm, frame_id=1)
        if assets is not None:
            for send in refs:
                send()
        else:
            snd.send_mesh(0, points, normals, neuron, faces, n, frame_id=1)
            if video:
                snd.send_video(0, video[0], video[1], video[2], args.screen_box, frame_id=1)
        print(f"gesendet an {args.address}:{args.port} ({time.time() - t:.1f} s)", file=sys.stderr)
        if args.repeat <= 0:
            break
        time.sleep(args.repeat)


if __name__ == "__main__":
    main()
