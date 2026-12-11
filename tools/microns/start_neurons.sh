#!/usr/bin/env bash
# Neuronen aus MICrONS vorbereiten und an Spatial Insights senden (Linux, macOS).
# Wie start_neurons.bat: jeder Schritt nur, wenn sein Ergebnis fehlt; Argumente gehen an
# send_neurons.py. CAVE-Token: gespeichert oder per Umgebungsvariable CAVE_TOKEN.
set -euo pipefail
cd "$(dirname "$0")"
[ -x venv/bin/python ] || { echo "[1/6] Python-Umgebung anlegen ..."; python3 -m venv venv; }
PY=venv/bin/python
if [ ! -f neurons.npz ] || [ ! -f traces.npy ] || [ ! -f stimulus.ogv ]; then
  echo "[2/6] Pakete installieren ..."; $PY -m pip install --quiet --disable-pip-version-check -r requirements.txt
else
  $PY -m pip install --quiet --disable-pip-version-check numpy
fi
if [ ! -f nuclei.txt ]; then
  echo "[3/6] Neuronen auswaehlen (CAVE-Token) ..."
  $PY fetch_calcium.py select --session 9 --scan 3 --count 40 ${CAVE_TOKEN:+--token "$CAVE_TOKEN"}
fi
[ -f neurons.npz ] || { echo "[4/6] Meshes holen ..."; $PY fetch_meshes.py --nuclei-file nuclei.txt --heroes 2 --out neurons.npz; }
[ -f traces.npy ] || { echo "[5/6] Calcium-Kurven holen ..."; $PY fetch_calcium.py traces --npz neurons.npz; }
[ -f stimulus.ogv ] || { echo "[6/6] Film holen ..."; $PY fetch_calcium.py video; }
echo "Senden ... Godot muss laufen (F5, SERVER). Beenden mit Strg+C."
exec $PY send_neurons.py neurons.npz --activity traces.npy --video stimulus.ogv "$@"
