extends Node

## sketch_manager.gd – Autoload "SketchManager" (modul_sketch): gemeinsames Zeichnen im Raum.
##
## Jede Brille zeichnet mit dem Trigger (siehe sketch_tool.gd). Der eigene Strich erscheint sofort
## lokal, der Server verteilt ihn an alle anderen und hält den Bestand für späte Beitritte.
## Netz: eigener ENet-Kanal 2 (reliable), Punkte als 7-Byte-Differenzen (stroke_codec.gd).

const Codec := preload("res://addons/situs_core/modules/modul_sketch/stroke_codec.gd")
const StrokeScript := preload("res://addons/situs_core/modules/modul_sketch/stroke.gd")
const SketchTool := preload("res://addons/situs_core/modules/modul_sketch/sketch_tool.gd")
const BandShader := preload("res://addons/situs_core/modules/modul_sketch/sketch_band.gdshader")

const CHANNEL := 2
const SEND_INTERVAL := 0.05     # Sekunden zwischen Punktpaketen
const MIN_STEP := 0.008         # neuer Punkt erst nach 8 mm
const CELL := 0.1               # Rastergröße des Trefferindex (Meter)
const SNAPSHOT_BATCH := 1000    # Punkte je Paket beim Late Join
const HIGHLIGHT := Color(1.0, 0.1, 0.1)

## Obergrenze aller Punkte; darüber fällt der älteste fertige Strich weg (Server).
var max_points: int = 80000

var strokes: Dictionary = {}    # id → Stroke
var order: Array = []           # ids in Reihenfolge der Entstehung
var total_points: int = 0

var _root := Node3D.new()
var _grid: Dictionary = {}      # Vector3i → Array von [id, Punktindex]
var _materials: Dictionary = {}
var _red_material: ShaderMaterial = null
var _counter: int = 0
var _local: Dictionary = {}     # id → {sent_q: Vector3i, last_q: Vector3i, pending: Array}
var _timer: float = 0.0
var _clear_button: Button = null

signal strokes_changed


## Liest die Obergrenze, legt die Wurzel für alle Striche an und hängt sich an die Netzsignale.
func _ready() -> void:
	max_points = int(ProjectSettings.get_setting("situs_core/sketch/max_points", max_points))
	add_child(_root)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connected_to_server.connect(_clear_local)


## Wird vom XR-Spieler für jeden Controller aufgerufen.
func attach_hand(controller: XRController3D, player: Node) -> void:
	var tool := SketchTool.new()
	controller.add_child(tool)
	tool.setup(controller, player, self)


# ── Zeichnen (lokal) ─────────────────────────────────────────────

## true, wenn eine Verbindung besteht (Server oder Client); sonst wird nur lokal gezeichnet.
func _online() -> bool:
	return multiplayer.has_multiplayer_peer() \
			and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Beginnt einen eigenen Strich (sofort lokal sichtbar). Die ID enthält die Peer-ID im oberen Teil. Gibt die ID zurück.
func begin_local(pos: Vector3, color: Color, width: float) -> int:
	_counter += 1
	var me := multiplayer.get_unique_id() if _online() else 0
	var id := (me << 24) | _counter
	var q := Codec.quantize(pos)
	_create(id, me, color, width, q)
	_local[id] = {"sent_q": q, "last_q": q, "pending": []}
	if _online() and not multiplayer.is_server():
		_srv_begin.rpc_id(1, id, color, width, q)
	return id


## Fügt einen Punkt hinzu, wenn die Spitze weit genug gewandert ist. Gibt true zurück, wenn ja.
func add_local(id: int, pos: Vector3, width: float) -> bool:
	if not _local.has(id):
		return false
	var info: Dictionary = _local[id]
	var q := Codec.quantize(pos)
	var last: Vector3i = info.last_q
	if Vector3(q - last).length() * Codec.UNIT < MIN_STEP or not Codec.fits(last, q):
		return false
	info.last_q = q
	var p := Codec.point(q, width)
	info.pending.append(p)
	_append(id, [p])
	return true


## Schließt den eigenen Strich ab (restliche Punkte senden, Mesh zu einer Fläche vereinen).
func end_local(id: int) -> void:
	if not _local.has(id):
		return
	_flush(id)
	_local.erase(id)
	var s: Node3D = strokes.get(id)
	if s != null:
		s.finish()
	if _online() and not multiplayer.is_server():
		_srv_end.rpc_id(1, id)


## Löscht einen Strich für alle: Server direkt, Client über den Server, offline lokal.
func request_delete(id: int) -> void:
	if not strokes.has(id):
		return
	if not _online():
		_delete(id)
	elif multiplayer.is_server():
		_delete(id)
		_cl_delete.rpc(id)
	else:
		_srv_delete.rpc_id(1, id)


## Nur Server: alle Skizzen löschen.
func clear_all() -> void:
	if _online() and not multiplayer.is_server():
		return
	_clear_local()
	if _online():
		_cl_clear.rpc()


## Sendet gesammelte Punkte alle SEND_INTERVAL Sekunden; hängt am Server den Button ein.
func _process(delta: float) -> void:
	_timer += delta
	if _timer >= SEND_INTERVAL:
		_timer = 0.0
		for id: int in _local.keys():
			_flush(id)
	if GameState.mode == GameState.Mode.SERVER and _clear_button == null:
		_add_server_button()


## Schickt die noch nicht gesendeten Punkte eines eigenen Strichs an den Server.
func _flush(id: int) -> void:
	var info: Dictionary = _local[id]
	if info.pending.is_empty():
		return
	if _online() and not multiplayer.is_server():
		_srv_points.rpc_id(1, id, Codec.encode(info.sent_q, info.pending))
	info.sent_q = Codec.xyz(info.pending[info.pending.size() - 1])
	info.pending = []


# ── Bestand ──────────────────────────────────────────────────────

## Legt einen Strich mit seinem ersten Punkt an (lokal, vom Server oder aus dem Snapshot).
func _create(id: int, owner: int, color: Color, width: float, q0: Vector3i) -> void:
	if strokes.has(id):
		return
	var s: Node3D = StrokeScript.new()
	_root.add_child(s)
	s.setup(id, owner, color, width, _material_for(color))
	strokes[id] = s
	order.append(id)
	_append(id, [Codec.point(q0, width)])


## Hängt Punkte (Vector4i, Rasterwerte) an einen Strich, aktualisiert Mesh und Trefferindex.
func _append(id: int, qs: Array) -> void:
	var s: Node3D = strokes.get(id)
	if s == null:
		return
	var add := PackedVector3Array()
	var widths := PackedFloat32Array()
	for p: Vector4i in qs:
		add.append(Codec.to_world(Codec.xyz(p)))
		widths.append(Codec.width_of(p.w))
	var first: int = s.pts.size()
	s.add_points(add, widths)
	total_points += add.size()
	for i in range(first, s.pts.size()):
		_index_point(s, i)
	strokes_changed.emit()


## Entfernt einen Strich lokal samt Trefferindex.
func _delete(id: int) -> void:
	var s: Node3D = strokes.get(id)
	if s == null:
		return
	for cell: Vector3i in s.cells:
		var arr: Array = _grid.get(cell, [])
		for k in range(arr.size() - 1, -1, -1):
			if arr[k][0] == id:
				arr.remove_at(k)
		if arr.is_empty():
			_grid.erase(cell)
	total_points -= s.pts.size()
	strokes.erase(id)
	order.erase(id)
	_local.erase(id)
	s.queue_free()
	strokes_changed.emit()


## Entfernt alle Striche lokal (kein Netz).
func _clear_local() -> void:
	for id: int in strokes.keys():
		_delete(id)
	_local.clear()


## Gemeinsames Band-Material je Farbe (Cache), damit gleiche Farben dieselbe Materialinstanz teilen.
func _material_for(color: Color) -> ShaderMaterial:
	var key := color.to_html(false)
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = BandShader
		m.set_shader_parameter("albedo", Vector3(color.r, color.g, color.b))
		_materials[key] = m
	return _materials[key]


## Rotes Material für den berührten Strich (lokale Markierung).
func _highlight_material() -> ShaderMaterial:
	if _red_material == null:
		_red_material = ShaderMaterial.new()
		_red_material.shader = BandShader
		_red_material.set_shader_parameter("albedo", Vector3(HIGHLIGHT.r, HIGHLIGHT.g, HIGHLIGHT.b))
	return _red_material


## Strich rot (lokal) oder wieder in seiner Farbe.
func set_highlight(id: int, on: bool) -> void:
	var s: Node3D = strokes.get(id)
	if s != null:
		s.set_material(_highlight_material() if on else _material_for(s.color))


# ── Treffertest (Löschen) ────────────────────────────────────────

## Rasterzelle (10 cm) eines Weltpunkts im Trefferindex.
func _cell_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


## Trägt das Segment i-1..i in die Rasterzellen ein, die es durchläuft.
func _index_point(s: Node3D, i: int) -> void:
	var b: Vector3 = s.pts[i]
	var cells: Array = [_cell_of(b)]
	if i > 0:
		var a: Vector3 = s.pts[i - 1]
		var steps := ceili(a.distance_to(b) / (CELL * 0.5))
		for k in range(1, steps):
			cells.append(_cell_of(a.lerp(b, float(k) / steps)))
	for cell: Vector3i in cells:
		if not _grid.has(cell):
			_grid[cell] = []
		var arr: Array = _grid[cell]
		if arr.is_empty() or arr[arr.size() - 1][0] != s.id or arr[arr.size() - 1][1] != i:
			arr.append([s.id, i])
		s.cells[cell] = true


## Nächster Strich, den die Kugel (Mitte pos, Radius radius) berührt, sonst 0.
func query(pos: Vector3, radius: float) -> int:
	var reach := radius + 0.05
	var lo := _cell_of(pos - Vector3.ONE * reach)
	var hi := _cell_of(pos + Vector3.ONE * reach)
	var best_id := 0
	var best := INF
	var seen: Dictionary = {}
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				for entry: Array in _grid.get(Vector3i(x, y, z), []):
					var key := str(entry[0], ":", entry[1])
					if seen.has(key):
						continue
					seen[key] = true
					var s: Node3D = strokes.get(entry[0])
					if s == null or entry[1] >= s.pts.size():
						continue
					var i: int = entry[1]
					var b: Vector3 = s.pts[i]
					var a: Vector3 = s.pts[i - 1] if i > 0 else b
					var closest := Geometry3D.get_closest_point_to_segment(pos, a, b)
					var gap: float = pos.distance_to(closest) - radius - s.widths[i] * 0.5
					if gap <= 0.0 and gap < best:
						best = gap
						best_id = entry[0]
	return best_id


# ── Netz ─────────────────────────────────────────────────────────

@rpc("any_peer", "reliable", "call_remote", CHANNEL)
## Client → Server: neuer Strich. Der Server prüft, dass die ID zur Peer-ID des Absenders passt, und verteilt weiter.
func _srv_begin(id: int, color: Color, width: float, q0: Vector3i) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if (id >> 24) != sender:
		return
	_create(id, sender, color, width, q0)
	for peer: int in multiplayer.get_peers():
		if peer != sender:
			_cl_begin.rpc_id(peer, id, sender, color, width, q0)


@rpc("any_peer", "reliable", "call_remote", CHANNEL)
## Client → Server: Punktpaket (Differenzen). Nur der Besitzer darf an einen offenen Strich anhängen.
func _srv_points(id: int, bytes: PackedByteArray) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var s: Node3D = strokes.get(id)
	if s == null or s.owner_id != sender or s.finished:
		return
	_append(id, Codec.decode(Codec.quantize(s.pts[s.pts.size() - 1]), bytes))
	for peer: int in multiplayer.get_peers():
		if peer != sender:
			_cl_points.rpc_id(peer, id, bytes)


@rpc("any_peer", "reliable", "call_remote", CHANNEL)
## Client → Server: Strich beendet. Danach gilt die Obergrenze.
func _srv_end(id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var s: Node3D = strokes.get(id)
	if s == null or s.owner_id != sender:
		return
	s.finish()
	for peer: int in multiplayer.get_peers():
		if peer != sender:
			_cl_end.rpc_id(peer, id)
	_enforce_limit()


@rpc("any_peer", "reliable", "call_remote", CHANNEL)
## Client → Server: Strich löschen (jeder darf jeden löschen).
func _srv_delete(id: int) -> void:
	if not multiplayer.is_server():
		return
	_delete(id)
	_cl_delete.rpc(id)


@rpc("authority", "reliable", "call_remote", CHANNEL)
## Server → Clients: Strich beginnt (auch für den Late-Join-Snapshot).
func _cl_begin(id: int, owner: int, color: Color, width: float, q0: Vector3i) -> void:
	_create(id, owner, color, width, q0)


@rpc("authority", "reliable", "call_remote", CHANNEL)
## Server → Clients: Punktpaket für einen Strich.
func _cl_points(id: int, bytes: PackedByteArray) -> void:
	var s: Node3D = strokes.get(id)
	if s != null and not s.pts.is_empty():
		_append(id, Codec.decode(Codec.quantize(s.pts[s.pts.size() - 1]), bytes))


@rpc("authority", "reliable", "call_remote", CHANNEL)
## Server → Clients: Strich beendet.
func _cl_end(id: int) -> void:
	var s: Node3D = strokes.get(id)
	if s != null:
		s.finish()


@rpc("authority", "reliable", "call_remote", CHANNEL)
## Server → Clients: Strich gelöscht.
func _cl_delete(id: int) -> void:
	_delete(id)


@rpc("authority", "reliable", "call_remote", CHANNEL)
## Server → Clients: alle Skizzen gelöscht.
func _cl_clear() -> void:
	_clear_local()


## Älteste fertige Striche entfernen, bis die Obergrenze eingehalten ist (nur Server).
func _enforce_limit() -> void:
	var k := 0
	while total_points > max_points and k < order.size():
		var id: int = order[k]
		var s: Node3D = strokes[id]
		if not s.finished:
			k += 1
			continue
		_delete(id)
		_cl_delete.rpc(id)


## Late Join: den ganzen Bestand an den Neuen schicken.
func _on_peer_connected(peer: int) -> void:
	if not multiplayer.is_server():
		return
	for id: int in order:
		var s: Node3D = strokes[id]
		var q0 := Codec.quantize(s.pts[0])
		_cl_begin.rpc_id(peer, id, s.owner_id, s.color, s.widths[0], q0)
		var i := 1
		var prev := q0
		while i < s.pts.size():
			var qs: Array = []
			for j in range(i, mini(i + SNAPSHOT_BATCH, s.pts.size())):
				qs.append(Codec.point(Codec.quantize(s.pts[j]), s.widths[j]))
			_cl_points.rpc_id(peer, id, Codec.encode(prev, qs))
			prev = Codec.xyz(qs[qs.size() - 1])
			i += qs.size()
		if s.finished:
			_cl_end.rpc_id(peer, id)


# ── Server-Oberfläche ────────────────────────────────────────────

## Hängt den Button "Delete all sketches" in das Server-HUD (sobald es existiert).
func _add_server_button() -> void:
	var hud := get_tree().root.find_child("ServerHUD", true, false)
	if hud == null:
		return
	var box := hud.find_child("VBox", true, false)
	if box == null:
		return
	_clear_button = Button.new()
	_clear_button.text = "Delete all sketches"
	_clear_button.pressed.connect(clear_all)
	box.add_child(_clear_button)
