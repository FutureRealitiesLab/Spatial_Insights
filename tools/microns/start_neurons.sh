#!/usr/bin/env bash
# Neuronen aus MICrONS vorbereiten und an Spatial Insights senden (Linux, macOS).
# Wie start_neurons.bat: jeder Schritt nur, wenn sein Ergebnis fehlt; Argumente gehen an
# send_neurons.py. CAVE-Token: wird beim ersten Mal abgefragt und gespeichert (oder CAVE_TOKEN).
set -euo pipefail
cd "$(dirname "$0")"
[ -x venv/bin/python ] || { echo "[1/7] Python-Umgebung anlegen ..."; python3 -m venv venv; }
PY=venv/bin/python
if [ ! -f neurons.npz ] || [ ! -f traces.npy ] || [ ! -f stimulus.ogv ] || [ ! -f synapses.npz ]; then
  echo "[2/7] Pakete installieren ..."; $PY -m pip install --quiet --disable-pip-version-check -r requirements.txt
else
  $PY -m pip install --quiet --disable-pip-version-check numpy
fi
HAVE_TOKEN=1
if [ ! -f nuclei.txt ] || [ ! -f synapses.npz ]; then
  $PY fetch_calcium.py token ${CAVE_TOKEN:+--token "$CAVE_TOKEN"} || HAVE_TOKEN=0
fi
if [ ! -f nuclei.txt ]; then
  [ $HAVE_TOKEN = 1 ] || { echo "Ohne CAVE-Token keine Auswahl moeglich."; exit 1; }
  echo "[3/7] Neuronen auswaehlen ..."; $PY fetch_calcium.py select --session 9 --scan 3 --count 40
fi
[ -f neurons.npz ] || { echo "[4/7] Meshes holen ..."; $PY fetch_meshes.py --nuclei-file nuclei.txt --heroes 2 --out neurons.npz; }
[ -f traces.npy ] || { echo "[5/7] Calcium-Kurven holen ..."; $PY fetch_calcium.py traces --npz neurons.npz; }
[ -f stimulus.ogv ] || { echo "[6/7] Film holen ..."; $PY fetch_calcium.py video; }
if [ ! -f synapses.npz ]; then
  if [ $HAVE_TOKEN = 1 ]; then
    echo "[7/7] Synapsen holen ..."; $PY fetch_calcium.py synapses || echo "Achtung: Synapsen nicht geholt, weiter ohne."
  else
    echo "[7/7] Synapsen uebersprungen, kein CAVE-Token."
  fi
fi
SYN=()
[ -f synapses.npz ] && SYN=(--synapses synapses.npz)
echo "Senden ... Godot sollte schon laufen (F5, SERVER). Wiederholt alle 10 s. Beenden mit Strg+C."
exec $PY send_neurons.py neurons.npz --activity traces.npy --video stimulus.ogv "${SYN[@]}" "$@"
