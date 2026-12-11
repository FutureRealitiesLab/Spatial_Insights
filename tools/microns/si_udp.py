"""Python-Sender fuer Spatial Insights (Protokoll v2, wie udpOpen/udpSend in MATLAB).

Bisher nur die Neuronen-Magics:

  N3m<k>  Neuronen-Meshes, einmal senden. Header: uint32 Punkte, Dreiecke, Neuronen.
          Payload: float32 Punkte [nv x 3] (Einheiten der Box, x y z, z oben)
                   int8 Normalen [nv x 4] (x y z 0, -127..127)
                   float32 Neuronen-Index je Punkt [nv] (0 .. Neuronen-1)
                   uint32 Dreiecke [nf x 3] (Punkt-Indizes)
  N3a<k>  Aktivitaet je Neuron als Zeitreihe. Header: uint32 Schritte T, uint32 Neuronen N,
          float32 Schritte pro Sekunde. Payload: uint8 [T x N], zeitschrittweise
          (erst alle Neuronen von Schritt 0, dann Schritt 1, ...), 0..255 = 0..1.
          T = 1 ist ein Live-Frame (z. B. aus einer Simulation), T > 1 spielen die
          Brillen selbst ab, im Takt des Servers. Gehoert zum Mesh N3m<k> mit gleichem k.
  N3s<k>  Synapsen als Kugeln. Header: uint32 Synapsen S, uint32 Neuronen N, uint32 Radius in mm.
          Payload: float32 Positionen [S x 3], float32 sendende Zelle [S], float32 empfangende
          Zelle [S] (Indizes wie in N3m<k>). Leuchten mit der Aktivitaet der sendenden Zelle.
  N2v<k>  Film zur Zeitreihe N3a<k> (z. B. was die Maus sah), einmal senden.
          Header: uint32 Bytes, uint32 Breite, uint32 Hoehe. Payload: Ogg-Theora-Datei.
          Die Box ist die Leinwand: x und z spannen das Bild auf, y ist die Lage
          (Blick in Richtung +y, x nach rechts, z nach oben). Zeit 0 = Schritt 0 von N3a<k>.

Grosse Dateien per HTTP (statt UDP):

  U<t><d><k>  Verweis auf ein Frame, das sich die Empfaenger per HTTP holen, z. B. UNm0 fuer
          N3m0, UNv0 fuer N2v0 (Buchstaben 1, 3 und 4 des Ziel-Magics). Header: uint32 Laenge
          des JSON. Payload: JSON {"magic", "url", "sha256", "size", "dims", "fps"}. Die Box
          des Verweises gilt fuer das Ziel. Server und Brillen laden die Datei selbst und
          legen sie nach sha256 im Cache ab; ein zweites Mal wird nichts geladen.

Gemeinsamer Header (44 Byte, little-endian): Magic (4 ASCII), Session, Frame, Chunk,
Chunk-Anzahl (uint32), Box [xmin xmax ymin ymax zmin zmax] (float32). Jedes Datagramm
traegt den vollen Header, danach seinen Teil der Nutzdaten.
"""

import hashlib
import http.server
import json
import random
import socket
import struct
import threading
import time

import numpy as np

MAX_DATAGRAM = 65000


class Sender:
    def __init__(self, address: str = "127.0.0.1", port: int = 4242,
                 box=(0.0, 8.0, 0.0, 4.0, 0.0, 3.0), pace_s: float = 0.01):
        self.addr = (address, port)
        self.box = tuple(float(b) for b in box)
        self.session = random.getrandbits(32)
        self.pace_s = pace_s
        self.frames: dict[str, int] = {}
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4 * 1024 * 1024)

    def _send(self, magic: str, type_header: bytes, payload: bytes, frame_id: int | None = None,
              box=None) -> int:
        box = tuple(float(b) for b in box) if box is not None else self.box
        if frame_id is None:
            frame_id = self.frames.get(magic, 0) + 1
        self.frames[magic] = frame_id
        head_len = 44 + len(type_header)
        step = MAX_DATAGRAM - head_len
        count = max(1, -(-len(payload) // step))
        for i in range(count):
            head = (magic.encode("ascii") + struct.pack("<4I", self.session, frame_id, i, count)
                    + struct.pack("<6f", *box) + type_header)
            self.sock.sendto(head + payload[i * step:(i + 1) * step], self.addr)
            if self.pace_s:
                # Godot liest den Socket einmal pro Bild, der Puffer des Betriebssystems fasst
                # nur wenige Pakete (Linux ~208 KB). 10 ms je Paket (~6,5 MB/s) schafft ein
                # Server mit 60 Bildern pro Sekunde.
                time.sleep(self.pace_s)
        return frame_id

    def send_mesh(self, k: int, points: np.ndarray, normals: np.ndarray, neuron: np.ndarray,
                  faces: np.ndarray, neuron_count: int, frame_id: int | None = None) -> int:
        dims, payload = mesh_payload(points, normals, neuron, faces, neuron_count)
        return self._send(f"N3m{k}", struct.pack("<3I", *dims), payload, frame_id)

    def send_ref(self, magic: str, url: str, payload: bytes, dims, fps: float = 0.0, box=None,
                 frame_id: int | None = None) -> int:
        """Verweis U... auf ein Frame `magic`, das unter `url` per HTTP liegt."""
        ref = json.dumps({"magic": magic, "url": url, "sha256": hashlib.sha256(payload).hexdigest(),
                          "size": len(payload), "dims": [int(d) for d in dims], "fps": fps}).encode()
        return self._send(ref_magic(magic), struct.pack("<I", len(ref)), ref, frame_id, box)

    def send_activity(self, k: int, values01: np.ndarray, fps: float, frame_id: int | None = None) -> int:
        """values01: [T x N] oder [N], Werte 0..1."""
        a = np.atleast_2d(np.asarray(values01, np.float64))
        # Wie MATLAB round(): in double rechnen, x,5 aufrunden (gleiche Bytes wie siN3a.m)
        q = np.floor(np.clip(a, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
        t, n = q.shape
        return self._send(f"N3a{k}", struct.pack("<2If", t, n, fps), q.tobytes(), frame_id)

    def send_synapses(self, k: int, points: np.ndarray, pre: np.ndarray, post: np.ndarray,
                      neuron_count: int, radius_mm: int = 12, frame_id: int | None = None) -> int:
        payload = (np.ascontiguousarray(points, "<f4").tobytes() + np.asarray(pre, "<f4").tobytes()
                   + np.asarray(post, "<f4").tobytes())
        return self._send(f"N3s{k}", struct.pack("<3I", len(points), neuron_count, radius_mm), payload, frame_id)

    def send_video_ref(self, k: int, url: str, ogv: bytes, width: int, height: int, screen_box,
                       frame_id: int | None = None) -> int:
        return self.send_ref(f"N2v{k}", url, ogv, [len(ogv), width, height], 0.0, screen_box, frame_id)

    def send_video(self, k: int, ogv: bytes, width: int, height: int, screen_box,
                   frame_id: int | None = None) -> int:
        return self._send(f"N2v{k}", struct.pack("<3I", len(ogv), width, height), ogv, frame_id, screen_box)


def ref_magic(magic: str) -> str:
    """Magic des HTTP-Verweises: U plus Buchstaben 1, 3 und 4 des Ziels (N3m0 -> UNm0)."""
    return "U" + magic[0] + magic[2] + magic[3]


def mesh_payload(points, normals, neuron, faces, neuron_count) -> tuple[list[int], bytes]:
    nv, nf = len(points), len(faces)
    nrm = np.zeros((nv, 4), np.int8)
    nrm[:, :3] = np.clip(np.round(normals * 127.0), -127, 127)
    payload = (np.ascontiguousarray(points, "<f4").tobytes() + nrm.tobytes()
               + np.ascontiguousarray(neuron, "<f4").tobytes()
               + np.ascontiguousarray(faces, "<u4").tobytes())
    return [nv, nf, neuron_count], payload


class AssetServer:
    """Kleiner HTTP-Server fuer grosse, einmalige Daten (Meshes, Filme), in einem Thread.

    Liefert jede abgelegte Datei unter /<sha256>.bin aus. Die Empfaenger brauchen die
    Adresse dieses Rechners im LAN (host) und einen offenen TCP-Port (Firewall)."""

    def __init__(self, port: int = 8765, host: str = ""):
        self.files: dict[str, bytes] = {}
        files = self.files

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                data = files.get(self.path.lstrip("/").removesuffix(".bin"))
                if data is None:
                    self.send_error(404)
                    return
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                try:
                    self.wfile.write(data)
                except (BrokenPipeError, ConnectionResetError):
                    pass

            def log_message(self, fmt, *args):
                print(f"  HTTP {self.client_address[0]}: {fmt % args}", flush=True)

        self.httpd = http.server.ThreadingHTTPServer(("0.0.0.0", port), Handler)
        self.port = self.httpd.server_address[1]
        self.host = host
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def add(self, payload: bytes) -> str:
        sha = hashlib.sha256(payload).hexdigest()
        self.files[sha] = payload
        return f"http://{self.host}:{self.port}/{sha}.bin"


def lan_address(target: str) -> str:
    """IPv4 dieses Rechners, unter der ihn `target` (oder, bei 127.0.0.1, das LAN) erreicht.
    Es wird nichts gesendet, nur die Route abgefragt."""
    for probe in ([target] if not target.startswith("127.") else []) + ["192.168.0.1", "10.0.0.1", "8.8.8.8"]:
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
                s.connect((probe, 9))
                ip = s.getsockname()[0]
                if not ip.startswith("127."):
                    return ip
        except OSError:
            continue
    return "127.0.0.1"
