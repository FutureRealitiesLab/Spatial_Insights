"""Ein vorhandenes 3D-Modell (GLB/glTF, OBJ, STL, ...) als Formen N3m0 an Spatial Insights senden.

Jedes Teilobjekt des Modells (jedes Mesh im Szenenbaum) wird ein Objekt mit eigener Nummer,
sortiert nach Namen. Die Nummern stehen in der Ausgabe und in <modell>.objects.csv. Danach
kann eine Aktivitaet je Objekt (N3a0) die Teile einfaerben: aus einer CSV-Datei hier oder
live aus MATLAB (siN3a.m, gleiche Session noetig: dann besser alles aus MATLAB senden).

glTF hat y oben, Spatial Insights z oben; das Modell wird gedreht und in die Box eingepasst
(--scale 1 behaelt Meter, --offset verschiebt).

Beispiele:
  python send_glb.py haus.glb
  python send_glb.py haus.glb --activity werte.csv --fps 2      # CSV: Zeilen = Zeit, Spalten = Objekte
  python send_glb.py haus.glb --scale 1 --offset 4 2 0
"""

import argparse
import csv
import sys
import time

import numpy as np

from si_udp import AssetServer, Sender, lan_address, mesh_payload


def load_objects(path: str):
    """Liste (Name, Eckpunkte [n x 3], Dreiecke [m x 3], Normalen [n x 3]) in Weltkoordinaten."""
    import trimesh
    scene = trimesh.load(path, force="scene")
    objects = []
    for node in scene.graph.nodes_geometry:
        transform, geom_name = scene.graph[node]
        mesh = scene.geometry[geom_name]
        if not hasattr(mesh, "faces") or len(mesh.faces) == 0:
            continue
        m = mesh.copy()
        m.apply_transform(transform)
        objects.append((str(node), np.asarray(m.vertices, np.float64), np.asarray(m.faces, np.int64),
                        np.asarray(m.vertex_normals, np.float32)))
    objects.sort(key=lambda o: o[0])
    return objects


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("model", help="GLB, glTF, OBJ, STL, PLY ...")
    ap.add_argument("--address", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=4242)
    ap.add_argument("--box", type=float, nargs=6, default=[0, 8, 0, 4, 0, 3])
    ap.add_argument("--scale", type=float, default=0.0, help="Meter je Modelleinheit (0 = in die Box einpassen)")
    ap.add_argument("--offset", type=float, nargs=3, default=None, help="Verschiebung in m (mit --scale)")
    ap.add_argument("--y-up", action=argparse.BooleanOptionalAction, default=True,
                    help="Modell hat y oben (glTF); --no-y-up fuer z oben (viele STL/CAD)")
    ap.add_argument("--activity", help="CSV mit Werten 0..1: Zeilen = Zeitschritte, Spalten = Objekte")
    ap.add_argument("--fps", type=float, default=1.0)
    ap.add_argument("--transfer", choices=["http", "udp"], default="http")
    ap.add_argument("--http-port", type=int, default=8765)
    ap.add_argument("--http-host", default="")
    ap.add_argument("--repeat", type=float, default=10.0)
    args = ap.parse_args()

    objects = load_objects(args.model)
    if not objects:
        sys.exit("Keine Dreiecke im Modell gefunden.")
    verts, faces, normals, ids = [], [], [], []
    offset = 0
    for i, (name, v, f, n) in enumerate(objects):
        verts.append(v)
        faces.append(f + offset)
        normals.append(n)
        ids.append(np.full(len(v), i, np.float32))
        offset += len(v)
    v = np.concatenate(verts)
    nrm = np.concatenate(normals)
    if args.y_up:   # (x, y, z) mit y oben -> (x, -z, y) mit z oben, ohne Spiegelung
        v = np.stack([v[:, 0], -v[:, 2], v[:, 1]], axis=1)
        nrm = np.stack([nrm[:, 0], -nrm[:, 2], nrm[:, 1]], axis=1)
    box = np.array(args.box, np.float64)
    lo, hi = v.min(0), v.max(0)
    size = box[1::2] - box[0::2]
    if args.scale > 0:
        v = v * args.scale + (np.array(args.offset) if args.offset else 0.0)
    else:
        s = 0.9 * float(np.min(size / np.maximum(hi - lo, 1e-9)))
        v = (v - (lo + hi) / 2) * s + (box[0::2] + box[1::2]) / 2
    f = np.concatenate(faces)

    listing = args.model.rsplit(".", 1)[0] + ".objects.csv"
    with open(listing, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["index_python", "index_matlab", "name", "punkte", "dreiecke"])
        for i, (name, ov, of, _) in enumerate(objects):
            w.writerow([i, i + 1, name, len(ov), len(of)])
    print(f"{len(objects)} Objekte, {len(v)} Punkte, {len(f)} Dreiecke. Nummern: {listing}", file=sys.stderr)
    for i, (name, *_rest) in enumerate(objects[:20]):
        print(f"  {i + 1:4d}  {name}", file=sys.stderr)
    if len(objects) > 20:
        print("  ...", file=sys.stderr)

    values = None
    if args.activity:
        values = np.loadtxt(args.activity, delimiter=",", ndmin=2)
        if values.shape[1] != len(objects):
            sys.exit(f"{args.activity} hat {values.shape[1]} Spalten, das Modell {len(objects)} Objekte.")

    snd = Sender(args.address, args.port, args.box)
    dims, payload = mesh_payload(v.astype(np.float32), nrm, np.concatenate(ids), f, len(objects))
    assets = None
    if args.transfer == "http":
        assets = AssetServer(args.http_port, args.http_host or lan_address(args.address))
        url = assets.add(payload)
    try:
        while True:
            if assets is not None:
                snd.send_ref("N3m0", url, payload, dims, frame_id=1)
            else:
                import struct
                snd._send("N3m0", struct.pack("<3I", *dims), payload, 1)
            if values is not None:
                snd.send_activity(0, values, args.fps, frame_id=1)
            print(f"gesendet an {args.address}:{args.port}", file=sys.stderr)
            if args.repeat <= 0:
                break
            time.sleep(args.repeat)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
