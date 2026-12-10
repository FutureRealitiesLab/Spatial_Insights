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

Gemeinsamer Header (44 Byte, little-endian): Magic (4 ASCII), Session, Frame, Chunk,
Chunk-Anzahl (uint32), Box [xmin xmax ymin ymax zmin zmax] (float32). Jedes Datagramm
traegt den vollen Header, danach seinen Teil der Nutzdaten.
"""

import random
import socket
import struct
import time

import numpy as np

MAX_DATAGRAM = 65000


class Sender:
    def __init__(self, address: str = "127.0.0.1", port: int = 4242,
                 box=(0.0, 8.0, 0.0, 4.0, 0.0, 3.0), pace_s: float = 0.002):
        self.addr = (address, port)
        self.box = tuple(float(b) for b in box)
        self.session = random.getrandbits(32)
        self.pace_s = pace_s
        self.frames: dict[str, int] = {}
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 4 * 1024 * 1024)

    def _send(self, magic: str, type_header: bytes, payload: bytes, frame_id: int | None = None) -> int:
        if frame_id is None:
            frame_id = self.frames.get(magic, 0) + 1
        self.frames[magic] = frame_id
        head_len = 44 + len(type_header)
        step = MAX_DATAGRAM - head_len
        count = max(1, -(-len(payload) // step))
        for i in range(count):
            head = (magic.encode("ascii") + struct.pack("<4I", self.session, frame_id, i, count)
                    + struct.pack("<6f", *self.box) + type_header)
            self.sock.sendto(head + payload[i * step:(i + 1) * step], self.addr)
            if self.pace_s:
                time.sleep(self.pace_s)   # sonst laeuft der Empfangspuffer ueber
        return frame_id

    def send_mesh(self, k: int, points: np.ndarray, normals: np.ndarray, neuron: np.ndarray,
                  faces: np.ndarray, neuron_count: int, frame_id: int | None = None) -> int:
        nv, nf = len(points), len(faces)
        nrm = np.zeros((nv, 4), np.int8)
        nrm[:, :3] = np.clip(np.round(normals * 127.0), -127, 127)
        payload = (np.ascontiguousarray(points, "<f4").tobytes() + nrm.tobytes()
                   + np.ascontiguousarray(neuron, "<f4").tobytes()
                   + np.ascontiguousarray(faces, "<u4").tobytes())
        return self._send(f"N3m{k}", struct.pack("<3I", nv, nf, neuron_count), payload, frame_id)

    def send_activity(self, k: int, values01: np.ndarray, fps: float, frame_id: int | None = None) -> int:
        """values01: [T x N] oder [N], Werte 0..1."""
        a = np.atleast_2d(np.asarray(values01, np.float32))
        q = np.round(np.clip(a, 0.0, 1.0) * 255.0).astype(np.uint8)
        t, n = q.shape
        return self._send(f"N3a{k}", struct.pack("<2If", t, n, fps), q.tobytes(), frame_id)
