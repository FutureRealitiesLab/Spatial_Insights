"""Neuronen-Meshes aus MICrONS (minnie65, Segmentierung v1300) holen und vereinfachen.

Ohne Anmeldung: Die Zellkern-Tabelle und die Meshes liegen oeffentlich im Google-
Cloud-Speicher (gs://iarpa_microns). Ein Zellkern wird ueber seine Position in der
Segmentierung v1300 der Zelle zugeordnet, so passen auch Zellkern-IDs aus anderen
Tabellen (z. B. der Koregistrierung mit den Calcium-Daten).

Auswahl:
  --nuclei 365788,365796      bestimmte Zellkerne (die ersten --heroes werden fein)
  --nuclei-file ids.txt       eine ID pro Zeile
  sonst                       die --count Neuronen um --center (Zellkern-ID oder Mitte)

Ausgabe: eine .npz-Datei, die send_neurons.py liest. Koordinaten in Mikrometern
(MICrONS-Achsen: x, y = Tiefe von der Hirnoberflaeche nach unten, z = Schnittrichtung).

Beispiel:
  python fetch_meshes.py --count 60 --heroes 2 --out neurons.npz
"""

import argparse
import csv
import io
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import numpy as np

BUCKET = "https://storage.googleapis.com/iarpa_microns/minnie/minnie65"
NUCLEUS_CSV = BUCKET + "/nucleus_neuron_classification/nucleus_neuron_svm.csv"
SEG = "precomputed://gs://iarpa_microns/minnie/minnie65/seg_m1300"
NUCLEUS_VOXEL_NM = np.array([4.0, 4.0, 40.0])   # Einheit der Positionen in der Tabelle


def load_nuclei(cache: str) -> dict:
    """Zellkern-ID -> (Position in nm, ist Neuron)."""
    try:
        text = open(cache, encoding="utf-8").read()
    except OSError:
        print("Lade Zellkern-Tabelle ...", file=sys.stderr)
        text = urllib.request.urlopen(NUCLEUS_CSV, timeout=120).read().decode()
        open(cache, "w", encoding="utf-8").write(text)
    nuclei = {}
    for row in csv.reader(io.StringIO(text)):
        # id, valid, supervoxel, root_id (alt), x, y, z, Spalte, Klasse
        pos = np.array([float(row[4]), float(row[5]), float(row[6])]) * NUCLEUS_VOXEL_NM
        nuclei[int(row[0])] = (pos, row[8] == "neuron")
    return nuclei


def pick_around(nuclei: dict, center_id: int, count: int) -> list[int]:
    ids = np.array([k for k, (_, neuron) in nuclei.items() if neuron])
    pos = np.array([nuclei[k][0] for k in ids])
    center = nuclei[center_id][0] if center_id else np.median(pos, axis=0)
    order = np.argsort(np.linalg.norm(pos - center, axis=1))
    return [int(i) for i in ids[order[:count]]]


def segment_at(cv, pos_nm: np.ndarray) -> int:
    """Segment-ID der Segmentierung v1300 am Punkt (mip 0, 8 x 8 x 40 nm)."""
    v = (pos_nm / np.array(cv.resolution)).astype(int)
    return int(cv[v[0], v[1], v[2]][0, 0, 0, 0])


def load_mesh(cv, seg: int, max_faces: int):
    """Groebste Detailstufe des Servers, die noch genug Dreiecke hat (spart Zeit)."""
    mesh = None
    for lod in (3, 2, 1, 0):
        try:
            candidate = cv.mesh.get(seg, lod=lod)[seg]
        except Exception:   # Stufe fehlt fuer dieses Segment
            continue
        mesh = candidate
        if len(mesh.faces) >= 2 * max_faces:
            break
    return mesh


MESH_VERSION = 2   # 2: weniger Dreiecke, geglaettet (Brillentest 2026-12-16: zu dicht, flimmert)


def taubin(v: np.ndarray, f: np.ndarray, iterations: int = 10, lamb: float = 0.5, mu: float = -0.53):
    """Taubin-Glaettung: abwechselnd zum Mittel der Nachbarn hin (lamb) und davon weg (mu), so
    werden Knicke weicher, ohne dass die Roehren schrumpfen. Nachbarn direkt aus den Dreiecken
    (trimesh.smoothing.filter_taubin verschob Punkte hier um Hunderte Mikrometer)."""
    import scipy.sparse as sp
    n = len(v)
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    e = np.concatenate([e, e[:, ::-1]])
    a = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)).tocsr()
    a.data[:] = 1.0                      # doppelte Kanten nur einmal
    deg = np.asarray(a.sum(1)).ravel()
    deg[deg == 0] = 1.0
    w = sp.diags(1.0 / deg) @ a          # Mittel der Nachbarn
    x = v.astype(np.float64).copy()
    for i in range(iterations):
        x += (lamb if i % 2 == 0 else mu) * (w @ x - x)
    return x.astype(np.float32)


def prepare(verts: np.ndarray, faces: np.ndarray, max_faces: int, min_share: float = 0.002,
            smooth: int = 10):
    """Bruchstuecke verschmelzen, kleine lose Teile entfernen, vereinfachen, glaetten, Normalen.
    `smooth`: Durchgaenge Taubin-Glaettung (weniger Knicke, ohne zu schrumpfen), 0 = aus."""
    import fast_simplification as fs
    import trimesh
    mesh = trimesh.Trimesh(verts, faces, process=False)
    mesh.merge_vertices()
    parts = trimesh.graph.connected_components(mesh.face_adjacency, min_len=1)
    limit = max(1, int(min_share * len(mesh.faces)))
    keep = np.concatenate([p for p in parts if len(p) >= limit] or [max(parts, key=len)])
    mesh = trimesh.Trimesh(mesh.vertices, mesh.faces[np.sort(keep)], process=False)
    mesh.remove_unreferenced_vertices()
    if len(mesh.faces) > max_faces:
        v, f = fs.simplify(np.asarray(mesh.vertices, np.float32), np.asarray(mesh.faces, np.int32),
                           target_reduction=1.0 - max_faces / len(mesh.faces))
        mesh = trimesh.Trimesh(v, f, process=False)
    if smooth > 0:
        mesh = trimesh.Trimesh(taubin(np.asarray(mesh.vertices), np.asarray(mesh.faces), smooth),
                               mesh.faces, process=False)
    return (np.asarray(mesh.vertices, np.float32), np.asarray(mesh.faces, np.uint32),
            np.asarray(mesh.vertex_normals, np.float32))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--nuclei", help="Zellkern-IDs, mit Komma getrennt")
    ap.add_argument("--nuclei-file", help="Datei mit einer Zellkern-ID pro Zeile")
    ap.add_argument("--center", type=int, default=0, help="Zellkern-ID als Mitte der Auswahl")
    ap.add_argument("--count", type=int, default=40, help="Anzahl Neuronen ohne --nuclei")
    ap.add_argument("--heroes", type=int, default=2, help="so viele der ersten Neuronen fein")
    ap.add_argument("--hero-faces", type=int, default=60_000)
    ap.add_argument("--faces", type=int, default=8_000, help="Dreiecke je uebrigem Neuron")
    ap.add_argument("--smooth", type=int, default=10, help="Durchgaenge Glaettung (0 = aus)")
    ap.add_argument("--threads", type=int, default=8)
    ap.add_argument("--nucleus-cache", default="nucleus_neuron_svm.csv")
    ap.add_argument("--out", default="neurons.npz")
    args = ap.parse_args()

    from cloudvolume import CloudVolume
    nuclei = load_nuclei(args.nucleus_cache)
    if args.nuclei or args.nuclei_file:
        text = args.nuclei if args.nuclei else open(args.nuclei_file, encoding="utf-8").read()
        chosen = [int(t) for t in text.replace(",", " ").split()]
        missing = [n for n in chosen if n not in nuclei]
        if missing:
            print("Unbekannte Zellkern-IDs:", missing, file=sys.stderr)
        chosen = [n for n in chosen if n in nuclei]
    else:
        chosen = pick_around(nuclei, args.center, args.count)

    cv = CloudVolume(SEG, use_https=True, mip=0, progress=False, fill_missing=True)

    def fetch(i_nuc):
        i, nuc = i_nuc
        hero = i < args.heroes
        t = time.time()
        seg = segment_at(cv, nuclei[nuc][0])
        if seg == 0:
            return None
        budget = args.hero_faces if hero else args.faces
        mesh = load_mesh(cv, seg, budget)
        if mesh is None:
            return None
        verts = np.asarray(mesh.vertices, np.float32) / 1000.0   # nm -> um
        v, f, n = prepare(verts, np.asarray(mesh.faces), budget, smooth=args.smooth)
        print(f"  {nuc}: Segment {seg}, {len(mesh.faces)} -> {len(f)} Dreiecke"
              f"{' (Hero)' if hero else ''}, {time.time() - t:.1f} s", file=sys.stderr)
        return dict(nucleus=nuc, segment=seg, hero=hero, soma=nuclei[nuc][0] / 1000.0,
                    verts=v, faces=f, normals=n)

    print(f"Hole {len(chosen)} Neuronen ...", file=sys.stderr)
    with ThreadPoolExecutor(args.threads) as pool:
        results = [r for r in pool.map(fetch, enumerate(chosen)) if r is not None]

    # Doppelte Segmente (zwei Zellkerne in einer Zelle, Fehler der Segmentierung) nur einmal.
    seen, cells = set(), []
    for r in results:
        if r["segment"] not in seen:
            seen.add(r["segment"])
            cells.append(r)

    out = {
        "mesh_version": np.array(MESH_VERSION),
        "nucleus": np.array([c["nucleus"] for c in cells], np.int64),
        "segment": np.array([c["segment"] for c in cells], np.uint64),
        "hero": np.array([c["hero"] for c in cells], bool),
        "soma_um": np.array([c["soma"] for c in cells], np.float32),
        "vert_count": np.array([len(c["verts"]) for c in cells], np.int64),
        "face_count": np.array([len(c["faces"]) for c in cells], np.int64),
        "verts_um": np.concatenate([c["verts"] for c in cells]),
        "normals": np.concatenate([c["normals"] for c in cells]),
        "faces": np.concatenate([c["faces"] for c in cells]),   # je Neuron ab 0
    }
    np.savez_compressed(args.out, **out)
    print(f"{args.out}: {len(cells)} Neuronen, {out['verts_um'].shape[0]} Punkte, "
          f"{out['faces'].shape[0]} Dreiecke", file=sys.stderr)


if __name__ == "__main__":
    main()
