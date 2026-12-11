"""Gemessene Calcium-Aktivitaet koregistrierter MICrONS-Neuronen holen.

Drei Schritte, dazwischen fetch_meshes.py:

  1. select: Neuronen eines Scans waehlen, die sowohl im EM-Volumen als auch in der
     Calcium-Messung gefunden wurden (CAVE-Tabelle coregistration_manual_v4).
     Schreibt nuclei.txt (Zellkern-IDs, die naechsten zuerst) und selection.csv.
  2. fetch_meshes.py --nuclei-file nuclei.txt --out neurons.npz
  3. traces: Fluoreszenz dieser Neuronen aus der NWB-Datei des Scans (DANDI 000402)
     lesen, nur die noetigen Teile, in der Reihenfolge von neurons.npz. Schreibt
     traces.npy [T x N] (dF/F) und traces.json (fps, Zeitfenster, Quelle).
  5. synapses (optional): Synapsen zwischen diesen Neuronen (CAVE), synapses.npz.
  4. video (optional): den Film, den die Maus sah, im selben Zeitfenster als
     stimulus.ogv (Theora, 30 Bilder pro Sekunde, Graustufen 256 x 144).

Beispiel:
  python fetch_calcium.py select --session 9 --scan 3 --count 40
  python fetch_meshes.py --nuclei-file nuclei.txt --heroes 2 --out neurons.npz
  python fetch_calcium.py traces --npz neurons.npz --start-min 10 --minutes 10
  python fetch_calcium.py video            # Film der Maus im selben Zeitfenster
  python send_neurons.py neurons.npz --activity traces.npy --fps 8.62 --video stimulus.ogv

CAVE braucht einen Token (caveclient liest ihn aus ~/.cloudvolume/secrets oder
--token; in Cloud-Umgebungen mit Proxy genuegt ein Platzhalter).
Zuordnung Unit -> Spalte: Die Unit-Nummern zaehlen ueber alle Bildebenen (fields) des
Scans durch; Spalte = unit_id - (Zellen der Ebenen davor) - 1.
"""

import argparse
import json
import sys
import time

import numpy as np

DANDISET = "000402"
DANDI_API = "https://api.dandiarchive.org/api"
NUCLEUS_VOXEL_NM = np.array([4.0, 4.0, 40.0])


def select(args) -> None:
    from caveclient import CAVEclient
    client = CAVEclient("minnie65_public", auth_token=args.token) if args.token else CAVEclient("minnie65_public")
    df = client.materialize.query_table(args.table)
    df = df[(df.session == args.session) & (df.scan_idx == args.scan)]
    if df.empty:
        sys.exit(f"Keine koregistrierten Zellen fuer Sitzung {args.session}, Scan {args.scan}.")
    # Je Zellkern die beste Zuordnung (hoechster score).
    df = df.sort_values("score", ascending=False).drop_duplicates("target_id")
    pos = np.stack(df.pt_position.to_numpy()).astype(float) * NUCLEUS_VOXEL_NM
    center = np.median(pos, axis=0) if not args.center else \
        pos[df.target_id.to_numpy() == args.center][0]
    dist = np.linalg.norm(pos - center, axis=1)
    df = df.assign(dist_um=dist / 1000.0).sort_values("dist_um").head(args.count)
    df[["target_id", "session", "scan_idx", "field", "unit_id", "score", "residual", "dist_um"]] \
        .to_csv(args.selection, index=False)
    with open(args.nuclei_out, "w", encoding="utf-8") as fh:
        fh.write("\n".join(str(int(t)) for t in df.target_id) + "\n")
    print(f"{len(df)} Neuronen aus Sitzung {args.session}, Scan {args.scan} "
          f"(Felder {sorted(df.field.unique().tolist())}), bis {df.dist_um.max():.0f} um von der Mitte. "
          f"-> {args.nuclei_out}, {args.selection}", file=sys.stderr)


def nwb_url(session: int, scan: int) -> tuple[str, str]:
    import urllib.error
    import urllib.parse
    import urllib.request
    path = f"sub-17797/sub-17797_ses-{session}-scan-{scan}_behavior+image+ophys.nwb"
    q = f"{DANDI_API}/dandisets/{DANDISET}/versions/draft/assets/?path={urllib.parse.quote(path)}"
    assets = json.load(urllib.request.urlopen(q, timeout=120))["results"]
    if not assets:
        sys.exit(f"Keine NWB-Datei {path} in DANDI {DANDISET}.")
    # DANDI leitet auf eine signierte S3-Adresse um, die nur GET erlaubt (kein HEAD). Die
    # Umleitung nicht folgen, nur ihr Ziel lesen (laeuft unter Windows, Linux und macOS).
    class _Stop(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None
    try:
        urllib.request.build_opener(_Stop).open(
            f"{DANDI_API}/assets/{assets[0]['asset_id']}/download/", timeout=120)
    except urllib.error.HTTPError as err:
        if err.code in (301, 302, 303, 307, 308) and err.headers.get("Location"):
            return err.headers["Location"], path
        raise
    sys.exit("DANDI hat keine Download-Adresse geliefert.")


def traces(args) -> None:
    import csv
    import h5py
    import remfile
    sel = {int(r["target_id"]): r for r in csv.DictReader(open(args.selection, encoding="utf-8"))}
    d = np.load(args.npz)
    order = [int(n) for n in d["nucleus"]]
    missing = [n for n in order if n not in sel]
    if missing:
        sys.exit(f"Zellkerne ohne Auswahl-Eintrag: {missing[:5]} ...")
    session, scan = int(sel[order[0]]["session"]), int(sel[order[0]]["scan_idx"])
    url, path = nwb_url(session, scan)
    print(f"Lese {path} (nur Ausschnitte) ...", file=sys.stderr)
    f = h5py.File(remfile.File(url), "r")
    fluo = f["processing/ophys/Fluorescence"]
    segm = f["processing/ophys/ImageSegmentation"]
    fields = sorted(int(k.replace("PlaneSegmentation", "")) for k in segm.keys())
    offset, acc = {}, 0
    for fld in fields:
        offset[fld] = acc
        acc += len(segm[f"PlaneSegmentation{fld}/id"])

    ts = fluo[f"RoiResponseSeries{fields[0]}/timestamps"]
    fps = float(1.0 / np.median(np.diff(ts[:500])))
    first = int(args.start_min * 60 * fps)
    count = min(int(args.minutes * 60 * fps), ts.shape[0] - first)
    out = np.zeros((count, len(order)), np.float32)
    by_field: dict[int, list[tuple[int, int]]] = {}
    for i, nuc in enumerate(order):
        fld = int(sel[nuc]["field"])
        col = int(sel[nuc]["unit_id"]) - offset[fld] - 1
        by_field.setdefault(fld, []).append((i, col))
    for fld, pairs in by_field.items():
        data = fluo[f"RoiResponseSeries{fld}/data"]
        block = data[first:first + count, :]          # Zeitfenster aller Zellen dieser Ebene
        for i, col in pairs:
            out[:, i] = block[:, col]
        print(f"  Ebene {fld}: {len(pairs)} Neuronen", file=sys.stderr)

    # dF/F mit dem 10. Perzentil als Grundlinie, leicht geglaettet (3 Bilder).
    f0 = np.percentile(out, 10, axis=0)
    dff = (out - f0) / np.maximum(np.abs(f0), 1e-6)
    kernel = np.ones(3, np.float32) / 3
    dff = np.stack([np.convolve(dff[:, i], kernel, mode="same") for i in range(dff.shape[1])], axis=1)
    np.save(args.out, dff.astype(np.float32))
    meta = {"source": f"DANDI {DANDISET} {path}", "session": session, "scan": scan, "fps": fps,
            "start_s": first / fps, "frames": count, "nuclei": order,
            # Uhrzeit der Messung (gleiche Uhr wie der Film): Beginn und Ende des Fensters
            "t_start": float(ts[first]), "t_end": float(ts[first + count - 1]) + 1.0 / fps,
            "note": "dF/F, Grundlinie 10. Perzentil im Fenster, gleitender Mittelwert ueber 3 Bilder"}
    json.dump(meta, open(args.out.replace(".npy", "") + ".json", "w", encoding="utf-8"), indent=1)
    print(f"{args.out}: {count} Bilder ({count / fps / 60:.1f} min ab {first / fps / 60:.1f} min) "
          f"x {len(order)} Neuronen, {fps:.2f} Hz", file=sys.stderr)


_VIDEO = {}


def token(args) -> None:
    """CAVE-Token sicherstellen: --token speichern, sonst gespeicherten nehmen, sonst fragen.
    Exit-Code 0 = Token vorhanden, 1 = keiner (leer gelassen)."""
    from caveclient import CAVEclient
    client = CAVEclient(server_address="https://global.daf-apis.com")
    value = args.token.strip()
    if not value and client.auth.token:
        print("CAVE-Token gefunden.", file=sys.stderr)
        return
    if not value:
        print("\nFuer die Auswahl der Neuronen und die Synapsen braucht es einmalig einen CAVE-Token:\n"
              "  1. https://global.daf-apis.com/auth/api/v1/create_token  (mit Google anmelden)\n"
              "  2. einmal die Nutzungsbedingungen akzeptieren:\n"
              "     https://global.daf-apis.com/sticky_auth/api/v1/tos/2/accept\n", file=sys.stderr)
        try:
            value = input("Token eingeben (leer = ohne): ").strip()
        except EOFError:
            value = ""
    if not value:
        print("Kein Token, Schritte mit CAVE werden uebersprungen.", file=sys.stderr)
        sys.exit(1)
    client.auth.save_token(token=value, overwrite=True)
    print("Token gespeichert, beim naechsten Mal nicht mehr noetig.", file=sys.stderr)


def synapses(args) -> None:
    """Synapsen zwischen den Neuronen von neurons.npz (CAVE, Datenstand v1300 wie die Meshes)."""
    from caveclient import CAVEclient
    client = CAVEclient("minnie65_public", auth_token=args.token) if args.token else CAVEclient("minnie65_public")
    d = np.load(args.npz)
    segs = [int(s) for s in d["segment"]]
    index = {s: i for i, s in enumerate(segs)}
    df = client.materialize.query_table(args.table, filter_in_dict={"pre_pt_root_id": segs, "post_pt_root_id": segs},
                                        materialization_version=args.version)
    loops = int((df.pre_pt_root_id == df.post_pt_root_id).sum())
    df = df[df.pre_pt_root_id != df.post_pt_root_id]   # Zelle mit sich selbst: meist Fehler der Segmentierung
    pos = np.stack(df.ctr_pt_position.to_numpy()).astype(np.float32) * (NUCLEUS_VOXEL_NM / 1000.0).astype(np.float32)
    np.savez_compressed(args.out, nucleus=d["nucleus"], pos_um=pos,
                        pre=np.array([index[int(s)] for s in df.pre_pt_root_id], np.float32),
                        post=np.array([index[int(s)] for s in df.post_pt_root_id], np.float32),
                        size=df["size"].to_numpy().astype(np.float32))
    pairs = df.groupby(["pre_pt_root_id", "post_pt_root_id"]).ngroups
    print(f"{args.out}: {len(df)} Synapsen zwischen {len(segs)} Neuronen ({pairs} Paare), "
          f"{loops} Selbstverbindungen verworfen", file=sys.stderr)


def _read_frames(job):
    """Ein Block Filmbilder (laeuft in einem eigenen Prozess, Datei bleibt je Prozess offen)."""
    import h5py
    import remfile
    url, name, first, last, step = job
    if _VIDEO.get("url") != url:
        _VIDEO["url"] = url
        _VIDEO["data"] = h5py.File(remfile.File(url), "r")[f"acquisition/{name}/data"]
    return _VIDEO["data"][first:last + 1:step, :, :, 0]


def video(args) -> None:
    """Den Film, den die Maus sah, im Zeitfenster von traces.json als Theora (.ogv) speichern."""
    import h5py
    import imageio_ffmpeg
    import remfile
    meta = json.load(open(args.meta, encoding="utf-8"))
    url, path = nwb_url(meta["session"], meta["scan"])
    f = h5py.File(remfile.File(url), "r")
    name = next(k for k in f["acquisition"].keys() if k.startswith("Video: stimulus"))
    vt = f[f"acquisition/{name}/timestamps"][:]
    src_fps = float(1.0 / np.median(np.diff(vt)))
    step = max(1, round(src_fps / args.fps))
    first = int(np.searchsorted(vt, meta["t_start"]))
    last = int(np.searchsorted(vt, meta["t_end"]))
    idx = np.arange(first, last, step)
    shape = f[f"acquisition/{name}/data"].shape   # [n, h, w, 3], Graustufen in allen Kanaelen
    h, w = shape[1], shape[2]
    print(f"Lese {len(idx)} Filmbilder ({src_fps:.0f} Hz, jedes {step}.) aus {path} ...", file=sys.stderr)

    # Bloecke von 200 Bildern, verteilt auf mehrere Prozesse (h5py laesst in einem Prozess nur
    # einen Zugriff gleichzeitig zu, Threads helfen daher nicht).
    from concurrent.futures import ProcessPoolExecutor
    blocks = [(url, name, int(idx[i]), int(idx[min(i + 200, len(idx)) - 1]), step)
              for i in range(0, len(idx), 200)]
    t0 = time.time()
    parts = []
    with ProcessPoolExecutor(args.processes) as pool:
        for part in pool.map(_read_frames, blocks):
            parts.append(part)
            got = sum(len(p) for p in parts)
            rate = got / max(time.time() - t0, 1e-3)
            print(f"\r  {got} / {len(idx)} Bilder, noch etwa {(len(idx) - got) / rate / 60:.1f} min   ",
                  end="", file=sys.stderr, flush=True)
    frames = np.concatenate(parts)
    print(file=sys.stderr)
    out_fps = src_fps / step
    # Theora mit Schluesselbild jede Sekunde (schnelles Springen beim Abspielen).
    tmp = args.out + ".part.ogv"   # erst am Ende umbenennen: Abbruch hinterlaesst kein halbes Video
    writer = imageio_ffmpeg.write_frames(tmp, (w, h), pix_fmt_in="gray", fps=out_fps,
                                         codec="libtheora", quality=None,
                                         output_params=["-q:v", str(args.quality), "-g", str(round(out_fps))],
                                         macro_block_size=1)
    writer.send(None)
    for fr in frames:
        writer.send(np.ascontiguousarray(fr))
    writer.close()
    import os
    os.replace(tmp, args.out)
    print(f"{args.out}: {len(frames)} Bilder, {w} x {h}, {out_fps:.1f} Hz, "
          f"{len(frames) / out_fps / 60:.1f} min, {os.path.getsize(args.out) / 1e6:.1f} MB", file=sys.stderr)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("select", help="Neuronen eines Scans waehlen")
    s.add_argument("--session", type=int, default=9)
    s.add_argument("--scan", type=int, default=3)
    s.add_argument("--count", type=int, default=40)
    s.add_argument("--center", type=int, default=0, help="Zellkern-ID als Mitte (Standard: Median)")
    s.add_argument("--table", default="coregistration_manual_v4")
    s.add_argument("--token", default="", help="CAVE-Token (sonst gespeicherter Token)")
    s.add_argument("--nuclei-out", default="nuclei.txt")
    s.add_argument("--selection", default="selection.csv")
    t = sub.add_parser("traces", help="Calcium-Kurven der gewaehlten Neuronen lesen")
    t.add_argument("--npz", default="neurons.npz")
    t.add_argument("--selection", default="selection.csv")
    t.add_argument("--start-min", type=float, default=10.0)
    t.add_argument("--minutes", type=float, default=10.0)
    t.add_argument("--out", default="traces.npy")
    v = sub.add_parser("video", help="Film der Maus im Zeitfenster als .ogv")
    v.add_argument("--meta", default="traces.json", help="Zeitfenster aus dem traces-Schritt")
    v.add_argument("--fps", type=float, default=30.0, help="Bilder pro Sekunde (Quelle: 60)")
    v.add_argument("--quality", type=int, default=4, help="Theora-Qualitaet 0..10 (4: 10 min etwa 16 MB)")
    v.add_argument("--processes", type=int, default=8, help="parallele Prozesse (je eine Verbindung)")
    v.add_argument("--out", default="stimulus.ogv")
    y = sub.add_parser("synapses", help="Synapsen zwischen den gewaehlten Neuronen")
    y.add_argument("--npz", default="neurons.npz")
    y.add_argument("--table", default="synapses_pni_2")
    y.add_argument("--version", type=int, default=1300, help="Datenstand, passend zu den Meshes (v1300)")
    y.add_argument("--token", default="", help="CAVE-Token (sonst gespeicherter Token)")
    y.add_argument("--out", default="synapses.npz")
    k = sub.add_parser("token", help="CAVE-Token pruefen, sonst abfragen und speichern")
    k.add_argument("--token", default="", help="diesen Token speichern")
    args = ap.parse_args()
    {"select": select, "traces": traces, "video": video, "synapses": synapses, "token": token}[args.cmd](args)


if __name__ == "__main__":
    main()
