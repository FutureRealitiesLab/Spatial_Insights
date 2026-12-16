@echo off
rem Neuronen aus MICrONS vorbereiten und an Spatial Insights senden (Windows).
rem Jeder Schritt laeuft nur, wenn sein Ergebnis noch fehlt. Zum Neuerstellen die Datei loeschen:
rem   nuclei.txt (Auswahl), neurons.npz (Meshes), traces.npy (Kurven), stimulus.ogv (Film),
rem   synapses.npz (Synapsen).
rem Weitere Angaben gehen an send_neurons.py, z. B.:  start_neurons.bat --address 192.168.50.185
rem CAVE-Token (nur fuer Auswahl und Synapsen): wird beim ersten Mal abgefragt und gespeichert,
rem oder vorher  set CAVE_TOKEN=...
setlocal
cd /d "%~dp0"
echo Zuerst Godot starten (F5, SERVER), dann dieses Skript. Laeuft Godot noch nicht, erscheinen
echo die Daten erst mit der naechsten Wiederholung (alle 10 s).
echo.

if not exist venv\Scripts\python.exe (
  echo [1/7] Python-Umgebung anlegen ...
  python -m venv venv || goto :fehler
  venv\Scripts\python -m pip install --quiet --disable-pip-version-check --upgrade pip
)
set PY=venv\Scripts\python

rem Nur fuers Senden reicht numpy; alles andere nur, wenn etwas geholt werden muss.
set NEED_FETCH=0
if not exist neurons.npz set NEED_FETCH=1
if not exist traces.npy set NEED_FETCH=1
if not exist stimulus.ogv set NEED_FETCH=1
if not exist synapses.npz set NEED_FETCH=1
if %NEED_FETCH%==1 (
  echo [2/7] Pakete installieren, beim ersten Mal einige Minuten ...
  %PY% -m pip install --quiet --disable-pip-version-check -r requirements.txt || goto :fehler
) else (
  %PY% -m pip install --quiet --disable-pip-version-check numpy || goto :fehler
)

rem CAVE-Token nur, wenn Auswahl oder Synapsen fehlen.
set HAVE_TOKEN=1
set NEED_TOKEN=0
if not exist nuclei.txt set NEED_TOKEN=1
if not exist synapses.npz set NEED_TOKEN=1
set TOKEN_ARG=
if defined CAVE_TOKEN set TOKEN_ARG=--token %CAVE_TOKEN%
if %NEED_TOKEN%==1 (
  %PY% fetch_calcium.py token %TOKEN_ARG%
  if errorlevel 1 set HAVE_TOKEN=0
)

if not exist nuclei.txt (
  if %HAVE_TOKEN%==0 (
    echo Ohne CAVE-Token keine Auswahl moeglich. Alternativ die Dateien von einem anderen Rechner kopieren.
    goto :fehler
  )
  echo [3/7] Neuronen auswaehlen ...
  %PY% fetch_calcium.py select --session 9 --scan 3 --count 40 || goto :fehler
)
if not exist neurons.npz (
  echo [4/7] Meshes holen, etwa 15 s ...
  %PY% fetch_meshes.py --nuclei-file nuclei.txt --heroes 2 --out neurons.npz || goto :fehler
)
if not exist traces.npy (
  echo [5/7] Calcium-Kurven holen, etwa 20 s ...
  %PY% fetch_calcium.py traces --npz neurons.npz || goto :fehler
)
if not exist stimulus.ogv (
  echo [6/7] Film holen, einige Minuten ...
  %PY% fetch_calcium.py video || goto :fehler
)
if not exist synapses.npz (
  if %HAVE_TOKEN%==1 (
    echo [7/7] Synapsen holen ...
    %PY% fetch_calcium.py synapses || echo Achtung: Synapsen nicht geholt, weiter ohne.
  ) else (
    echo [7/7] Synapsen uebersprungen, kein CAVE-Token.
  )
)

set SYN=
if exist synapses.npz set SYN=--synapses synapses.npz
echo Senden ... Godot sollte schon laufen (F5, SERVER). Wiederholt alle 10 s. Beenden mit Strg+C.
%PY% send_neurons.py neurons.npz --activity traces.npy --video stimulus.ogv %SYN% %*
goto :eof

:fehler
echo.
echo Fehler, siehe oben. Abgebrochen.
pause
exit /b 1
