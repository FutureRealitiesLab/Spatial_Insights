extends Node
## Laedt grosse, einmalige Frames per HTTP (Magic U..., siehe udp_receiver.gd und
## tools/microns/si_udp.py) und legt sie nach sha256 im Cache ab.
##
## Ein Verweis-Frame traegt JSON {"magic", "url", "sha256", "size", "dims", "fps"}. Liegt die
## Datei schon im Cache (user://asset_cache/<sha256>.bin, Pruefsumme stimmt), wird nichts
## geladen. Sonst holt ein HTTPRequest sie direkt in eine Datei, prueft die Pruefsumme und
## versucht es bei Fehlern alle RETRY_S Sekunden erneut, solange der Verweis gilt.
## Fertig: `loaded(magic, info, payload)` mit dem Ziel-Magic und den Infos fuer show_frame().

signal loaded(magic: String, info: Dictionary, payload: PackedByteArray)

const CACHE_DIR := "user://asset_cache"
const RETRY_S := 5.0
const TIMEOUT_S := 300.0
## So viele Dateien bleiben im Cache, aeltere werden geloescht.
const CACHE_KEEP := 12

## Ziel-Magic -> {ref, info, request (HTTPRequest oder null), retry_at}
var _jobs: Dictionary = {}
## Fuer Anzeigen: Ziel-Magic -> "cache", "laedt 37 %", "fertig", "Fehler ..."
var status: Dictionary = {}


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)


## Verweis annehmen. `info` ist das Info-Dictionary des Verweis-Frames (Box, Session).
func request(info: Dictionary, payload: PackedByteArray) -> bool:
	var ref: Variant = JSON.parse_string(payload.get_string_from_utf8())
	if not ref is Dictionary or not (ref as Dictionary).has_all(["magic", "url", "sha256", "size", "dims"]):
		push_warning("Verweis ohne gueltiges JSON.")
		return false
	var target: String = ref.magic
	var job: Dictionary = _jobs.get(target, {})
	if not job.is_empty() and job.ref.sha256 == ref.sha256 and job.info.session_id == info.session_id:
		return true   # derselbe Verweis laeuft schon
	cancel(target)
	var dims: Array = []
	for d: Variant in ref.dims:
		dims.append(int(d))   # JSON liefert Zahlen als float
	var target_info := {"magic": target, "session_id": info.session_id, "frame_id": info.get("frame_id", 0),
			"box": info.box, "dims": dims, "fps": float(ref.get("fps", 0.0)), "vspan": [], "nostates": 0}
	job = {"ref": ref, "info": target_info, "request": null, "retry_at": 0.0}
	_jobs[target] = job
	_start(target)
	return true


## Laufende Ladevorgaenge abbrechen (z. B. bei neuer Session).
func cancel(target: String = "") -> void:
	for key: String in _jobs.keys():
		if target == "" or key == target:
			var req: HTTPRequest = _jobs[key].request
			if req != null:
				req.cancel_request()
				req.queue_free()
			_jobs.erase(key)


func _path(sha: String) -> String:
	return "%s/%s.bin" % [CACHE_DIR, sha]


func _part(sha: String) -> String:
	return "%s.%d.part" % [_path(sha), OS.get_process_id()]


func _start(target: String) -> void:
	var job: Dictionary = _jobs[target]
	var sha: String = job.ref.sha256
	var cached := _read_checked(_path(sha), sha)
	if not cached.is_empty():
		status[target] = "cache"
		_finish(target, cached)
		return
	var req := HTTPRequest.new()
	# Eigene Teildatei je Prozess: Server und Client auf einem Rechner teilen sich user://.
	req.download_file = _part(sha)
	req.timeout = TIMEOUT_S
	req.use_threads = true
	add_child(req)
	req.request_completed.connect(_on_done.bind(target, req))
	job.request = req
	var err := req.request(job.ref.url)
	if err != OK:
		_fail(target, "Anfrage nicht moeglich (%s)" % error_string(err))
	else:
		status[target] = "laedt"
		print("[Assets] lade %s von %s (%.1f MB)" % [target, job.ref.url, float(job.ref.size) / 1048576.0])


func _on_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray,
		target: String, req: HTTPRequest) -> void:
	req.queue_free()
	var job: Dictionary = _jobs.get(target, {})
	if job.is_empty() or job.request != req:
		return   # inzwischen abgebrochen oder ersetzt
	job.request = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail(target, "HTTP-Fehler (Ergebnis %d, Code %d)" % [result, code])
		return
	var sha: String = job.ref.sha256
	var part := _part(sha)
	var data := _read_checked(part, sha)
	if data.is_empty():
		DirAccess.remove_absolute(part)
		_fail(target, "Pruefsumme falsch")
		return
	if FileAccess.file_exists(_path(sha)):
		DirAccess.remove_absolute(part)   # ein anderer Prozess war schneller
	else:
		DirAccess.rename_absolute(part, _path(sha))
	_prune()
	status[target] = "fertig"
	_finish(target, data)


func _fail(target: String, why: String) -> void:
	status[target] = "Fehler: " + why
	push_warning("[Assets] %s: %s, neuer Versuch in %d s" % [target, why, int(RETRY_S)])
	if _jobs.has(target):
		_jobs[target].retry_at = Time.get_ticks_msec() / 1000.0 + RETRY_S


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for target: String in _jobs.keys():
		var job: Dictionary = _jobs[target]
		if job.request == null and job.retry_at > 0.0 and now >= job.retry_at:
			job.retry_at = 0.0
			_start(target)


func _finish(target: String, data: PackedByteArray) -> void:
	var job: Dictionary = _jobs[target]
	print("[Assets] %s bereit (%s, %.1f MB)" % [target, status.get(target, ""), data.size() / 1048576.0])
	_jobs.erase(target)
	loaded.emit(target, job.info, data)


## Datei lesen, wenn sie existiert und die Pruefsumme stimmt, sonst leer.
func _read_checked(path: String, sha: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var data := FileAccess.get_file_as_bytes(path)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	if ctx.finish().hex_encode() != sha:
		return PackedByteArray()
	return data


## Nur die neuesten CACHE_KEEP Dateien behalten.
func _prune() -> void:
	var files: Array = []
	var dir := DirAccess.open(CACHE_DIR)
	if dir == null:
		return
	for name in dir.get_files():
		if name.ends_with(".bin"):
			var path := "%s/%s" % [CACHE_DIR, name]
			files.append([FileAccess.get_modified_time(path), path])
	files.sort()
	while files.size() > CACHE_KEEP:
		DirAccess.remove_absolute(files.pop_front()[1])
